import '../../db/app_database.dart';
import '../../services/auth_service.dart';
import '../../services/location_service.dart';
import '../../services/sync_service.dart';
import 'visits_models.dart';

class VisitsService {
  final AppDatabase _dbProvider;

  VisitsService([AppDatabase? dbProvider])
      : _dbProvider = dbProvider ?? AppDatabase.instance;

  Future<void> seedDemoVisitsIfEmpty() async {
    final db = await _dbProvider.database;
    final countRow = await db.rawQuery('SELECT COUNT(*) AS cnt FROM daily_visits');
    final count = (countRow.first['cnt'] as num?)?.toInt() ?? 0;
    if (count > 0) return;

    final today = DateTime.now().toIso8601String().substring(0, 10);
    final nowIso = DateTime.now().toIso8601String();
    final demo = [
      {
        'customer_name': 'صيدلية الشفاء الحديثة',
        'customer_phone': '01022334455',
        'customer_address': 'شارع عباس العقاد، مدينة نصر',
        'customer_lat': 30.056100,
        'customer_lng': 31.330100,
        'scheduled_date': today,
        'status': 'pending',
        'notes': 'متابعة طلبية المضادات الحيوية وتحصيل الفاتورة',
        'is_synced': 0,
        'created_at': nowIso,
      },
      {
        'customer_name': 'صيدلية النور الكبرى',
        'customer_phone': '01133445566',
        'customer_address': 'شارع مكرم عبيد، مدينة نصر',
        'customer_lat': 30.062500,
        'customer_lng': 31.345200,
        'scheduled_date': today,
        'status': 'pending',
        'notes': 'مراجعة نواقص الصيدلية',
        'is_synced': 0,
        'created_at': nowIso,
      },
      {
        'customer_name': 'صيدلية الأمل - مصر الجديدة',
        'customer_phone': '01244556677',
        'customer_address': 'ميدان روكسي، مصر الجديدة',
        'customer_lat': 30.091200,
        'customer_lng': 31.318900,
        'scheduled_date': today,
        'status': 'pending',
        'notes': 'عرض الأصناف الجديدة',
        'is_synced': 0,
        'created_at': nowIso,
      },
    ];
    for (final row in demo) {
      await db.insert('daily_visits', row);
    }
  }

  Future<List<DailyVisit>> listVisits({String? statusFilter}) async {
    await seedDemoVisitsIfEmpty();
    final db = await _dbProvider.database;
    final rows = await db.query(
      'daily_visits',
      where: (statusFilter != null && statusFilter.isNotEmpty) ? 'status = ?' : null,
      whereArgs:
          (statusFilter != null && statusFilter.isNotEmpty) ? [statusFilter] : null,
      orderBy: 'scheduled_date DESC, id ASC',
    );
    return rows.map(DailyVisit.fromMap).toList();
  }

  /// Captures live GPS coordinates, updates local SQLite visit immediately,
  /// and sends `POST /api/visits/<id>/check-in/` (or queues offline in `sync_queue`).
  Future<CapturedCoordinates> checkInVisit(
    DailyVisit visit, {
    String notes = '',
  }) async {
    final coords = await LocationService.instance.captureCurrentLocation(
      fallbackLat: visit.customerLat,
      fallbackLng: visit.customerLng,
    );
    final nowIso = DateTime.now().toIso8601String();
    final clientUuid =
        visit.clientUuid ?? 'visit-${visit.id}-${DateTime.now().millisecondsSinceEpoch}';

    final db = await _dbProvider.database;
    bool syncedNow = false;

    if (visit.remoteId != null && await AuthService.instance.hasServerSession()) {
      try {
        final res = await AuthService.instance.authenticatedRequest(
          'POST',
          '/api/visits/${visit.remoteId}/check-in/',
          body: {
            'latitude': coords.latitude.toStringAsFixed(6),
            'longitude': coords.longitude.toStringAsFixed(6),
            'notes': notes.isNotEmpty ? notes : visit.notes,
          },
        );
        syncedNow = res.statusCode == 200;
      } catch (_) {
        syncedNow = false;
      }
    }

    await db.update(
      'daily_visits',
      {
        'status': 'checked_in',
        'check_in_lat': coords.latitude,
        'check_in_lng': coords.longitude,
        'check_in_time': nowIso,
        'notes': notes.isNotEmpty ? notes : visit.notes,
        'client_uuid': clientUuid,
        'is_synced': syncedNow ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [visit.id],
    );

    if (!syncedNow) {
      await SyncService.instance.enqueue(
        entityType: 'visit_checkin',
        entityLocalId: visit.id,
        clientUuid: clientUuid,
        payload: {
          if (visit.remoteId != null) 'id': visit.remoteId,
          if (visit.customerRemoteId != null) 'customer': visit.customerRemoteId,
          'scheduled_date': visit.scheduledDate,
          'status': 'checked_in',
          'check_in_lat': coords.latitude.toStringAsFixed(6),
          'check_in_lng': coords.longitude.toStringAsFixed(6),
          'check_in_time': nowIso,
          'notes': notes.isNotEmpty ? notes : visit.notes,
          'client_uuid': clientUuid,
        },
        dbProvider: _dbProvider,
      );
    }

    return coords;
  }

  Future<void> completeVisit(DailyVisit visit, {String notes = ''}) async {
    final nowIso = DateTime.now().toIso8601String();
    final clientUuid =
        visit.clientUuid ?? 'visit-${visit.id}-${DateTime.now().millisecondsSinceEpoch}';
    final db = await _dbProvider.database;

    bool syncedNow = false;
    if (visit.remoteId != null && await AuthService.instance.hasServerSession()) {
      try {
        final res = await AuthService.instance.authenticatedRequest(
          'POST',
          '/api/visits/${visit.remoteId}/complete/',
          body: {'notes': notes.isNotEmpty ? notes : visit.notes},
        );
        syncedNow = res.statusCode == 200;
      } catch (_) {
        syncedNow = false;
      }
    }

    await db.update(
      'daily_visits',
      {
        'status': 'completed',
        'completed_at': nowIso,
        'notes': notes.isNotEmpty ? notes : visit.notes,
        'client_uuid': clientUuid,
        'is_synced': syncedNow ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [visit.id],
    );

    if (!syncedNow) {
      await SyncService.instance.enqueue(
        entityType: 'visit_complete',
        entityLocalId: visit.id,
        clientUuid: clientUuid,
        payload: {
          if (visit.remoteId != null) 'id': visit.remoteId,
          'status': 'completed',
          'completed_at': nowIso,
          'notes': notes.isNotEmpty ? notes : visit.notes,
          'client_uuid': clientUuid,
        },
        dbProvider: _dbProvider,
      );
    }
  }

  /// Sends a live GPS location ping to POST /api/locations/ping/ or queues offline.
  Future<CapturedCoordinates> sendLocationPing() async {
    final coords = await LocationService.instance.captureCurrentLocation();
    final nowIso = DateTime.now().toIso8601String();
    bool sent = false;

    if (await AuthService.instance.hasServerSession()) {
      try {
        final res = await AuthService.instance.authenticatedRequest(
          'POST',
          '/api/locations/ping/',
          body: {
            'latitude': coords.latitude.toStringAsFixed(6),
            'longitude': coords.longitude.toStringAsFixed(6),
            'accuracy': coords.accuracy,
            'timestamp': nowIso,
          },
        );
        sent = res.statusCode == 201 || res.statusCode == 200;
      } catch (_) {
        sent = false;
      }
    }

    if (!sent) {
      await SyncService.instance.enqueue(
        entityType: 'location_ping',
        clientUuid: 'loc-${DateTime.now().millisecondsSinceEpoch}',
        payload: {
          'latitude': coords.latitude.toStringAsFixed(6),
          'longitude': coords.longitude.toStringAsFixed(6),
          'accuracy': coords.accuracy,
          'timestamp': nowIso,
        },
        dbProvider: _dbProvider,
      );
    }

    return coords;
  }
}
