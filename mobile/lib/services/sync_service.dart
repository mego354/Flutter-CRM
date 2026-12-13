import 'dart:async';
import 'dart:convert';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import 'auth_service.dart';

class SyncStatusSnapshot {
  final bool isOnline;
  final bool isSyncing;
  final int pendingCount;
  final DateTime? lastSyncTime;
  final String? lastMessage;

  const SyncStatusSnapshot({
    this.isOnline = true,
    this.isSyncing = false,
    this.pendingCount = 0,
    this.lastSyncTime,
    this.lastMessage,
  });

  SyncStatusSnapshot copyWith({
    bool? isOnline,
    bool? isSyncing,
    int? pendingCount,
    DateTime? lastSyncTime,
    String? lastMessage,
  }) {
    return SyncStatusSnapshot(
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
      pendingCount: pendingCount ?? this.pendingCount,
      lastSyncTime: lastSyncTime ?? this.lastSyncTime,
      lastMessage: lastMessage ?? this.lastMessage,
    );
  }
}

class SyncResult {
  final bool success;
  final int pushedCount;
  final int pulledProducts;
  final int pulledCustomers;
  final int pulledVisits;
  final String message;

  const SyncResult({
    required this.success,
    this.pushedCount = 0,
    this.pulledProducts = 0,
    this.pulledCustomers = 0,
    this.pulledVisits = 0,
    required this.message,
  });
}

/// Offline-first sync engine:
/// - Queues offline mutations (orders, payments, visit check-ins, GPS pings) in SQLite `sync_queue`
/// - Monitors network connectivity via `connectivity_plus`
/// - Pushes queued items to POST /api/sync/push/ and pulls fresh master data from GET /api/sync/pull/
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  final ValueNotifier<SyncStatusSnapshot> statusNotifier =
      ValueNotifier(const SyncStatusSnapshot());

  StreamSubscription<List<ConnectivityResult>>? _connSub;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    await refreshPendingCount();
    try {
      final initial = await Connectivity().checkConnectivity();
      _updateConnectivity(initial);
      _connSub = Connectivity().onConnectivityChanged.listen((results) {
        final wasOffline = !statusNotifier.value.isOnline;
        _updateConnectivity(results);
        if (wasOffline && statusNotifier.value.isOnline) {
          // Auto-sync when connectivity returns
          syncNow(silent: true);
        }
      });
    } catch (_) {
      // Fallback for platforms/tests without connectivity plugin
      statusNotifier.value = statusNotifier.value.copyWith(isOnline: true);
    }
  }

  void _updateConnectivity(List<ConnectivityResult> results) {
    final online = results.isNotEmpty &&
        !results.every((r) => r == ConnectivityResult.none);
    statusNotifier.value = statusNotifier.value.copyWith(isOnline: online);
  }

  Future<void> dispose() async {
    await _connSub?.cancel();
    _connSub = null;
    _initialized = false;
  }

  Future<int> refreshPendingCount([AppDatabase? dbProvider]) async {
    final db = await (dbProvider ?? AppDatabase.instance).database;
    final rows = await db.rawQuery(
      "SELECT COUNT(*) AS cnt FROM sync_queue WHERE status = 'pending'",
    );
    final cnt = (rows.first['cnt'] as num?)?.toInt() ?? 0;
    statusNotifier.value = statusNotifier.value.copyWith(pendingCount: cnt);
    return cnt;
  }

  Future<void> enqueue({
    required String entityType,
    required String clientUuid,
    required Map<String, dynamic> payload,
    int? entityLocalId,
    AppDatabase? dbProvider,
  }) async {
    final db = await (dbProvider ?? AppDatabase.instance).database;
    await db.insert('sync_queue', {
      'entity_type': entityType,
      'entity_local_id': entityLocalId,
      'client_uuid': clientUuid,
      'payload_json': jsonEncode(payload),
      'status': 'pending',
      'last_error': '',
      'created_at': DateTime.now().toIso8601String(),
    });
    await refreshPendingCount(dbProvider);
  }

  Future<SyncResult> syncNow({bool silent = false}) async {
    if (statusNotifier.value.isSyncing) {
      return const SyncResult(success: false, message: 'المزامنة قيد التنفيذ بالفعل');
    }

    final hasAuth = await AuthService.instance.hasServerSession();
    if (!hasAuth) {
      return const SyncResult(
        success: false,
        message: 'الوضع المحلي مفعل — سجّل الدخول للخادم للمزامنة',
      );
    }

    statusNotifier.value = statusNotifier.value.copyWith(isSyncing: true);
    try {
      final db = await AppDatabase.instance.database;

      // 1. Push pending queue items
      final pendingRows = await db.query(
        'sync_queue',
        where: "status = 'pending'",
        orderBy: 'id ASC',
      );

      int pushedCount = 0;
      if (pendingRows.isNotEmpty) {
        final visitsBatch = <Map<String, dynamic>>[];
        final ordersBatch = <Map<String, dynamic>>[];
        final paymentsBatch = <Map<String, dynamic>>[];
        final locationsBatch = <Map<String, dynamic>>[];

        for (final row in pendingRows) {
          final type = row['entity_type']?.toString() ?? '';
          final payload =
              jsonDecode(row['payload_json'].toString()) as Map<String, dynamic>;
          if (type == 'visit_checkin' || type == 'visit_complete') {
            visitsBatch.add(payload);
          } else if (type == 'sales_order') {
            ordersBatch.add(payload);
          } else if (type == 'payment') {
            paymentsBatch.add(payload);
          } else if (type == 'location_ping') {
            locationsBatch.add(payload);
          }
        }

        final pushRes = await AuthService.instance.authenticatedRequest(
          'POST',
          '/api/sync/push/',
          body: {
            'visits': visitsBatch,
            'orders': ordersBatch,
            'payments': paymentsBatch,
            'locations': locationsBatch,
          },
        );

        if (pushRes.statusCode == 200) {
          final ids = pendingRows.map((r) => r['id'] as int).toList();
          for (final id in ids) {
            await db.update(
              'sync_queue',
              {'status': 'synced', 'last_error': ''},
              where: 'id = ?',
              whereArgs: [id],
            );
          }
          pushedCount = ids.length;
        }
      }

      // 2. Pull fresh Products, Customers, and Visits from backend
      int pulledProducts = 0;
      int pulledCustomers = 0;
      int pulledVisits = 0;

      final pullRes =
          await AuthService.instance.authenticatedRequest('GET', '/api/sync/pull/');
      if (pullRes.statusCode == 200) {
        final data = jsonDecode(pullRes.body) as Map<String, dynamic>;

        // Upsert products
        final products = (data['products'] as List?) ?? [];
        for (final raw in products) {
          final p = raw as Map<String, dynamic>;
          final sku = (p['sku'] ?? '').toString();
          if (sku.isEmpty) continue;
          final existing =
              await db.query('products', where: 'sku = ?', whereArgs: [sku]);
          final retail = double.tryParse(p['retail_price'].toString()) ?? 0.0;
          final cost = double.tryParse(p['cost_price'].toString()) ?? 0.0;
          final qty = (p['stock_qty'] as num?)?.toDouble() ?? 0.0;
          final thresh = (p['low_stock_threshold'] as num?)?.toDouble() ?? 10.0;
          final nowIso = DateTime.now().toIso8601String();

          int productId;
          if (existing.isEmpty) {
            productId = await db.insert('products', {
              'sku': sku,
              'name': (p['name'] ?? sku).toString(),
              'category_name': (p['category'] ?? 'أدوية عامة').toString(),
              'unit': 'عبوة',
              'retail_price': retail,
              'cost_price': cost,
              'tax_percentage': 0.0,
              'low_stock_threshold': thresh,
              'is_active': (p['is_active'] == false) ? 0 : 1,
              'created_at': nowIso,
            });
          } else {
            productId = existing.first['id'] as int;
            await db.update(
              'products',
              {
                'name': (p['name'] ?? sku).toString(),
                'category_name': (p['category'] ?? 'أدوية عامة').toString(),
                'retail_price': retail,
                'cost_price': cost,
                'low_stock_threshold': thresh,
              },
              where: 'id = ?',
              whereArgs: [productId],
            );
          }

          await db.insert(
            'inventory_stock',
            {
              'product_id': productId,
              'qty_on_hand': qty,
              'product_cost': cost,
              'updated_at': nowIso,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          pulledProducts++;
        }

        // Upsert customers
        final customers = (data['customers'] as List?) ?? [];
        for (final raw in customers) {
          final c = raw as Map<String, dynamic>;
          final name = (c['name'] ?? '').toString();
          if (name.isEmpty) continue;
          final existing =
              await db.query('contacts', where: 'name = ?', whereArgs: [name]);
          final receivable =
              double.tryParse(c['receivable_balance'].toString()) ?? 0.0;
          final creditLimit =
              double.tryParse(c['credit_limit'].toString()) ?? 25000.0;
          if (existing.isEmpty) {
            final maxRow = await db.rawQuery(
              'SELECT COALESCE(MAX(serial_num), 1000) AS m FROM contacts',
            );
            final nextSerial = ((maxRow.first['m'] as num?)?.toInt() ?? 1000) + 1;
            await db.insert('contacts', {
              'serial_num': nextSerial,
              'name': name,
              'contact_type': 'organization',
              'is_customer': 1,
              'is_supplier': 0,
              'status': 'customer',
              'phone': (c['phone'] ?? '').toString(),
              'mobile': (c['phone'] ?? '').toString(),
              'email': '',
              'address': (c['address'] ?? '').toString(),
              'credit_limit': creditLimit,
              'receivable_balance': receivable,
              'payable_balance': 0.0,
              'notes': 'Synced from backend (${c['code'] ?? ''})',
              'created_at': DateTime.now().toIso8601String(),
            });
          } else {
            await db.update(
              'contacts',
              {
                'phone': (c['phone'] ?? '').toString(),
                'address': (c['address'] ?? '').toString(),
                'credit_limit': creditLimit,
                'receivable_balance': receivable,
              },
              where: 'id = ?',
              whereArgs: [existing.first['id']],
            );
          }
          pulledCustomers++;
        }

        // Upsert daily visits
        final visits = (data['visits'] as List?) ?? [];
        for (final raw in visits) {
          final v = raw as Map<String, dynamic>;
          final remoteId = (v['id'] as num?)?.toInt();
          if (remoteId == null) continue;
          final row = {
            'remote_id': remoteId,
            'customer_remote_id': (v['customer'] as num?)?.toInt(),
            'customer_name': (v['customer_name'] ?? 'عميل').toString(),
            'customer_phone': (v['customer_phone'] ?? '').toString(),
            'customer_address': (v['customer_address'] ?? '').toString(),
            'customer_lat': double.tryParse('${v['customer_lat'] ?? ''}'),
            'customer_lng': double.tryParse('${v['customer_lng'] ?? ''}'),
            'scheduled_date': (v['scheduled_date'] ??
                    DateTime.now().toIso8601String().substring(0, 10))
                .toString(),
            'status': (v['status'] ?? 'pending').toString(),
            'check_in_lat': double.tryParse('${v['check_in_lat'] ?? ''}'),
            'check_in_lng': double.tryParse('${v['check_in_lng'] ?? ''}'),
            'check_in_time': v['check_in_time']?.toString(),
            'completed_at': v['completed_at']?.toString(),
            'notes': (v['notes'] ?? '').toString(),
            'client_uuid': v['client_uuid']?.toString(),
            'is_synced': 1,
            'created_at': DateTime.now().toIso8601String(),
          };
          final existing = await db.query(
            'daily_visits',
            where: 'remote_id = ?',
            whereArgs: [remoteId],
          );
          if (existing.isEmpty) {
            await db.insert('daily_visits', row);
          } else {
            await db.update(
              'daily_visits',
              row,
              where: 'remote_id = ?',
              whereArgs: [remoteId],
            );
          }
          pulledVisits++;
        }
      }

      await refreshPendingCount();
      final msg =
          'تمت المزامنة (رفع $pushedCount • تحديث $pulledProducts صنف، $pulledCustomers عميل، $pulledVisits زيارة)';
      statusNotifier.value = statusNotifier.value.copyWith(
        isSyncing: false,
        isOnline: true,
        lastSyncTime: DateTime.now(),
        lastMessage: msg,
      );
      return SyncResult(
        success: true,
        pushedCount: pushedCount,
        pulledProducts: pulledProducts,
        pulledCustomers: pulledCustomers,
        pulledVisits: pulledVisits,
        message: msg,
      );
    } catch (e) {
      statusNotifier.value = statusNotifier.value.copyWith(
        isSyncing: false,
        isOnline: false,
        lastMessage: 'تعذر الاتصال بالخادم — البيانات محفوظة محلياً',
      );
      return SyncResult(
        success: false,
        message: 'تعذر الاتصال بالخادم — البيانات محفوظة محلياً',
      );
    }
  }
}
