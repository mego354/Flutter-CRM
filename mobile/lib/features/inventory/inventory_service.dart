import 'package:sqflite/sqflite.dart';
import '../../db/app_database.dart';
import '../../utils/formatters.dart';
import 'inventory_models.dart';

class InventoryService {
  final AppDatabase _dbProvider;

  InventoryService([AppDatabase? dbProvider])
      : _dbProvider = dbProvider ?? AppDatabase.instance;

  Future<List<Product>> listProductsWithStock({
    String? search,
    String? stockStatusFilter, // 'in_stock' | 'low' | 'out'
    bool includeInactive = false,
  }) async {
    final db = await _dbProvider.database;
    final where = includeInactive ? '' : 'WHERE p.is_active = 1';
    final rows = await db.rawQuery('''
      SELECT p.*,
             COALESCE(s.qty_on_hand, 0.0) AS qty_on_hand,
             COALESCE(s.product_cost, p.cost_price) AS product_cost
      FROM products p
      LEFT JOIN inventory_stock s ON s.product_id = p.id
      $where
      ORDER BY p.name ASC
    ''');
    var list = rows.map(Product.fromMap).toList();

    if (search != null && search.trim().isNotEmpty) {
      final normQ = normalizeArabic(search);
      list = list.where((p) {
        final hay = normalizeArabic('${p.name} ${p.sku} ${p.categoryName}');
        return hay.contains(normQ);
      }).toList();
    }
    if (stockStatusFilter != null && stockStatusFilter.isNotEmpty) {
      list = list.where((p) => p.stockStatus == stockStatusFilter).toList();
    }
    return list;
  }

  Future<Product?> getProduct(int id) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT p.*,
             COALESCE(s.qty_on_hand, 0.0) AS qty_on_hand,
             COALESCE(s.product_cost, p.cost_price) AS product_cost
      FROM products p
      LEFT JOIN inventory_stock s ON s.product_id = p.id
      WHERE p.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    return Product.fromMap(rows.first);
  }

  Future<int> createProduct({
    required String sku,
    required String name,
    String categoryName = 'أدوية عامة',
    String unit = 'عبوة',
    double retailPrice = 0.0,
    double costPrice = 0.0,
    double taxPercentage = 0.0,
    double lowStockThreshold = 10.0,
    double initialQty = 0.0,
  }) async {
    if (name.trim().isEmpty || sku.trim().isEmpty) {
      throw Exception('اسم الصنف وكود الصنف (SKU) مطلوبان.');
    }
    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      final now = DateTime.now().toIso8601String();
      final productId = await txn.insert('products', {
        'sku': sku.trim(),
        'name': name.trim(),
        'category_name':
            categoryName.trim().isEmpty ? 'أدوية عامة' : categoryName.trim(),
        'unit': unit.trim().isEmpty ? 'عبوة' : unit.trim(),
        'retail_price': roundMoney(retailPrice),
        'cost_price': roundMoney(costPrice),
        'tax_percentage': taxPercentage,
        'low_stock_threshold': lowStockThreshold,
        'is_active': 1,
        'created_at': now,
      });

      await txn.insert('inventory_stock', {
        'product_id': productId,
        'qty_on_hand': initialQty > 0 ? initialQty : 0.0,
        'product_cost': roundMoney(costPrice),
        'updated_at': now,
      });

      return productId;
    });
  }

  Future<void> updateProduct({
    required int id,
    required String sku,
    required String name,
    required String categoryName,
    required String unit,
    required double retailPrice,
    required double costPrice,
    required double taxPercentage,
    required double lowStockThreshold,
    required bool isActive,
  }) async {
    if (name.trim().isEmpty || sku.trim().isEmpty) {
      throw Exception('اسم الصنف وكود الصنف (SKU) مطلوبان.');
    }
    final db = await _dbProvider.database;
    await db.update(
      'products',
      {
        'sku': sku.trim(),
        'name': name.trim(),
        'category_name':
            categoryName.trim().isEmpty ? 'أدوية عامة' : categoryName.trim(),
        'unit': unit.trim().isEmpty ? 'عبوة' : unit.trim(),
        'retail_price': roundMoney(retailPrice),
        'cost_price': roundMoney(costPrice),
        'tax_percentage': taxPercentage,
        'low_stock_threshold': lowStockThreshold,
        'is_active': isActive ? 1 : 0,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> toggleProductActive(int id, bool isActive) async {
    final db = await _dbProvider.database;
    await db.update(
      'products',
      {'is_active': isActive ? 1 : 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<InventoryMemo>> listMemos({String? memoType}) async {
    final db = await _dbProvider.database;
    final whereClause =
        (memoType != null && memoType.isNotEmpty) ? 'WHERE m.memo_type = ?' : '';
    final args =
        (memoType != null && memoType.isNotEmpty) ? [memoType] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT m.*,
             COUNT(i.id) AS items_count,
             COALESCE(SUM(i.quantity), 0.0) AS total_quantity
      FROM inventory_memos m
      LEFT JOIN inventory_memo_items i ON i.memo_id = m.id
      $whereClause
      GROUP BY m.id
      ORDER BY m.id DESC
    ''', args);
    return rows.map(InventoryMemo.fromMap).toList();
  }

  Future<List<InventoryMemoItem>> getMemoItems(int memoId) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT i.*, p.name AS product_name, p.sku AS product_sku
      FROM inventory_memo_items i
      JOIN products p ON p.id = i.product_id
      WHERE i.memo_id = ?
      ORDER BY i.id ASC
    ''', [memoId]);
    return rows.map(InventoryMemoItem.fromMap).toList();
  }

  /// Creates a manual inward or outward memo atomically.
  Future<int> createManualMemo({
    required String memoType, // 'inward' | 'outward'
    required String statement,
    required List<InventoryMemoItem> items,
    String? memoDate,
    String notes = '',
  }) async {
    if (memoType != 'inward' && memoType != 'outward') {
      throw Exception('نوع الإذن غير صالح.');
    }
    if (items.isEmpty) {
      throw Exception('يجب إضافة صنف واحد على الأقل.');
    }
    for (final item in items) {
      if (item.quantity <= 0) {
        throw Exception('الكمية يجب أن تكون أكبر من صفر.');
      }
    }

    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      return createMemoInTxn(
        txn,
        memoType: memoType,
        statement: statement.trim().isEmpty
            ? (memoType == 'inward' ? 'إذن إضافة يدوي' : 'إذن صرف يدوي')
            : statement.trim(),
        items: items,
        memoDate: memoDate ?? todayIso(),
        notes: notes,
        linkedType: 'manual',
      );
    });
  }

  /// Reverses a manual memo atomically. Blocks system-generated memos.
  Future<void> reverseManualMemo(int memoId) async {
    final db = await _dbProvider.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'inventory_memos',
        where: 'id = ?',
        whereArgs: [memoId],
      );
      if (rows.isEmpty) {
        throw Exception('الإذن المخزني غير موجود.');
      }
      final memo = InventoryMemo.fromMap(rows.first);
      if (!memo.isManual) {
        throw Exception(
            'لا يمكن عكس إذن مخزني ناتج عن فاتورة مبيعات أو مشتريات مباشرة.');
      }
      if (memo.isReversed) {
        throw Exception('هذا الإذن تم عكسه مسبقاً.');
      }

      final itemRows = await txn.query(
        'inventory_memo_items',
        where: 'memo_id = ?',
        whereArgs: [memoId],
      );

      // Aggregate per product for validation
      final aggregated = <int, double>{};
      for (final row in itemRows) {
        final pid = (row['product_id'] as num).toInt();
        final qty = (row['quantity'] as num).toDouble();
        aggregated[pid] = (aggregated[pid] ?? 0) + qty;
      }

      if (memo.memoType == 'inward') {
        // Reversing inward means deducting stock — verify availability first
        for (final entry in aggregated.entries) {
          await applyOutwardInTxn(txn, entry.key, entry.value);
        }
      } else {
        // Reversing outward restores stock without diluting WAC (unitCost = 0)
        for (final entry in aggregated.entries) {
          await applyInwardInTxn(txn, entry.key, entry.value, 0.0);
        }
      }

      await txn.update(
        'inventory_memos',
        {'status': 'reversed'},
        where: 'id = ?',
        whereArgs: [memoId],
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Shared Transactional Helpers (used by Inventory, Sales, and Purchases)
  // ---------------------------------------------------------------------------

  static Future<Map<String, double>> _getOrCreateStockRow(
    Transaction txn,
    int productId,
  ) async {
    final rows = await txn.query(
      'inventory_stock',
      where: 'product_id = ?',
      whereArgs: [productId],
    );
    if (rows.isNotEmpty) {
      return {
        'qty_on_hand': (rows.first['qty_on_hand'] as num).toDouble(),
        'product_cost': (rows.first['product_cost'] as num).toDouble(),
      };
    }
    final prodRows = await txn.query(
      'products',
      columns: ['cost_price'],
      where: 'id = ?',
      whereArgs: [productId],
    );
    final cost = prodRows.isNotEmpty
        ? ((prodRows.first['cost_price'] as num?) ?? 0).toDouble()
        : 0.0;
    await txn.insert('inventory_stock', {
      'product_id': productId,
      'qty_on_hand': 0.0,
      'product_cost': cost,
      'updated_at': DateTime.now().toIso8601String(),
    });
    return {'qty_on_hand': 0.0, 'product_cost': cost};
  }

  /// Adds stock and recalculates Weighted Average Cost (WAC) when unitCost > 0.
  static Future<double> applyInwardInTxn(
    Transaction txn,
    int productId,
    double qty,
    double unitCost,
  ) async {
    if (qty <= 0) return 0.0;
    final stock = await _getOrCreateStockRow(txn, productId);
    final oldQty = stock['qty_on_hand']!;
    final oldCost = stock['product_cost']!;
    final newQty = oldQty + qty;

    double newCost = oldCost;
    if (unitCost > 0 && newQty > 0) {
      newCost = roundMoney(((oldQty * oldCost) + (qty * unitCost)) / newQty);
    }

    await txn.update(
      'inventory_stock',
      {
        'qty_on_hand': newQty,
        'product_cost': newCost,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'product_id = ?',
      whereArgs: [productId],
    );
    if (unitCost > 0) {
      await txn.update(
        'products',
        {'cost_price': newCost},
        where: 'id = ?',
        whereArgs: [productId],
      );
    }
    return newCost;
  }

  /// Validates stock availability and deducts qty_on_hand. Returns current unit cost.
  static Future<double> applyOutwardInTxn(
    Transaction txn,
    int productId,
    double qty,
  ) async {
    if (qty <= 0) return 0.0;
    final stock = await _getOrCreateStockRow(txn, productId);
    final oldQty = stock['qty_on_hand']!;
    final oldCost = stock['product_cost']!;
    if (oldQty + 0.0001 < qty) {
      final pRows = await txn.query(
        'products',
        columns: ['name'],
        where: 'id = ?',
        whereArgs: [productId],
      );
      final name = pRows.isNotEmpty ? (pRows.first['name'] as String) : '#$productId';
      throw Exception(
        'الرصيد المتاح للصنف "$name" غير كافٍ (المتاح: ${formatQty(oldQty)}، المطلوب: ${formatQty(qty)}).',
      );
    }
    final newQty = (oldQty - qty) < 0 ? 0.0 : (oldQty - qty);
    await txn.update(
      'inventory_stock',
      {
        'qty_on_hand': newQty,
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'product_id = ?',
      whereArgs: [productId],
    );
    return oldCost;
  }

  static Future<String> _nextMemoNumber(Transaction txn, String memoType) async {
    final prefix = memoType == 'inward' ? 'MEMO-IN' : 'MEMO-OUT';
    final res = await txn
        .rawQuery('SELECT COALESCE(MAX(id), 0) AS m FROM inventory_memos');
    final nextId = ((res.first['m'] as num?)?.toInt() ?? 0) + 1;
    final padded = nextId.toString().padLeft(4, '0');
    return '$prefix-$padded';
  }

  static Future<int> createMemoInTxn(
    Transaction txn, {
    required String memoType,
    required String statement,
    required List<InventoryMemoItem> items,
    required String memoDate,
    String notes = '',
    required String linkedType,
    int? linkedId,
  }) async {
    // Aggregate quantities per product to validate duplicate lines cleanly
    final aggregated = <int, double>{};
    for (final item in items) {
      aggregated[item.productId] =
          (aggregated[item.productId] ?? 0) + item.quantity;
    }

    if (memoType == 'outward') {
      for (final entry in aggregated.entries) {
        final stock = await _getOrCreateStockRow(txn, entry.key);
        if (stock['qty_on_hand']! + 0.0001 < entry.value) {
          final pRows = await txn.query(
            'products',
            columns: ['name'],
            where: 'id = ?',
            whereArgs: [entry.key],
          );
          final name =
              pRows.isNotEmpty ? (pRows.first['name'] as String) : '#${entry.key}';
          throw Exception(
            'الرصيد المتاح للصنف "$name" غير كافٍ (المتاح: ${formatQty(stock['qty_on_hand']!)}، المطلوب: ${formatQty(entry.value)}).',
          );
        }
      }
    }

    final memoNumber = await _nextMemoNumber(txn, memoType);
    final memoId = await txn.insert('inventory_memos', {
      'memo_number': memoNumber,
      'memo_type': memoType,
      'memo_date': memoDate,
      'statement': statement,
      'notes': notes.trim(),
      'status': 'applied',
      'linked_type': linkedType,
      'linked_id': linkedId,
      'created_at': DateTime.now().toIso8601String(),
    });

    for (final item in items) {
      double recordedCost = item.unitCost;
      if (memoType == 'inward') {
        await applyInwardInTxn(txn, item.productId, item.quantity, item.unitCost);
      } else {
        recordedCost = await applyOutwardInTxn(txn, item.productId, item.quantity);
      }
      await txn.insert('inventory_memo_items', {
        'memo_id': memoId,
        'product_id': item.productId,
        'quantity': item.quantity,
        'unit_cost': roundMoney(recordedCost),
      });
    }

    return memoId;
  }
}
