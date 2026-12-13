import '../../db/app_database.dart';
import '../../utils/formatters.dart';
import '../inventory/inventory_models.dart';
import '../inventory/inventory_service.dart';
import 'purchase_models.dart';

class PurchaseService {
  final AppDatabase _dbProvider;

  PurchaseService([AppDatabase? dbProvider])
      : _dbProvider = dbProvider ?? AppDatabase.instance;

  Future<List<PurchaseOrder>> listOrders({
    String? search,
    DateRangeValue? dateRange,
    String? paymentStatusFilter,
  }) async {
    final db = await _dbProvider.database;
    final where = <String>[];
    final args = <Object?>[];

    if (dateRange != null &&
        dateRange.preset != DatePreset.allTime &&
        dateRange.fromDate != null &&
        dateRange.toDate != null) {
      where.add('o.order_date >= ? AND o.order_date <= ?');
      args.addAll([dateRange.fromDate, dateRange.toDate]);
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT o.*,
             c.name AS supplier_name,
             COALESCE((SELECT SUM(p.amount) FROM purchase_payments p WHERE p.purchase_order_id = o.id), 0.0) AS paid_amount,
             COALESCE((SELECT SUM(r.grand_total) FROM purchase_returns r WHERE r.purchase_order_id = o.id), 0.0) AS returned_amount
      FROM purchase_orders o
      JOIN contacts c ON c.id = o.supplier_id
      $whereSql
      ORDER BY o.order_date DESC, o.id DESC
    ''', args);

    var list = rows.map(PurchaseOrder.fromMap).toList();
    if (search != null && search.trim().isNotEmpty) {
      final normQ = normalizeArabic(search);
      list = list.where((o) {
        final hay = normalizeArabic('${o.orderNumber} ${o.supplierName} ${o.notes}');
        return hay.contains(normQ);
      }).toList();
    }
    if (paymentStatusFilter != null && paymentStatusFilter.isNotEmpty) {
      list = list
          .where((o) => o.derivedPaymentStatus == paymentStatusFilter)
          .toList();
    }
    return list;
  }

  Future<PurchaseOrder?> getOrder(int orderId) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT o.*,
             c.name AS supplier_name,
             COALESCE((SELECT SUM(p.amount) FROM purchase_payments p WHERE p.purchase_order_id = o.id), 0.0) AS paid_amount,
             COALESCE((SELECT SUM(r.grand_total) FROM purchase_returns r WHERE r.purchase_order_id = o.id), 0.0) AS returned_amount
      FROM purchase_orders o
      JOIN contacts c ON c.id = o.supplier_id
      WHERE o.id = ?
    ''', [orderId]);
    if (rows.isEmpty) return null;
    return PurchaseOrder.fromMap(rows.first);
  }

  Future<List<PurchaseOrderItem>> getOrderItems(int orderId) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT i.*, p.name AS product_name, p.sku AS product_sku
      FROM purchase_order_items i
      JOIN products p ON p.id = i.product_id
      WHERE i.order_id = ?
      ORDER BY i.id ASC
    ''', [orderId]);
    return rows.map(PurchaseOrderItem.fromMap).toList();
  }

  Future<List<PurchasePayment>> listPayments({int? orderId}) async {
    final db = await _dbProvider.database;
    final where = orderId != null ? 'WHERE p.purchase_order_id = ?' : '';
    final args = orderId != null ? [orderId] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT p.*, c.name AS supplier_name, o.order_number
      FROM purchase_payments p
      JOIN contacts c ON c.id = p.supplier_id
      LEFT JOIN purchase_orders o ON o.id = p.purchase_order_id
      $where
      ORDER BY p.payment_date DESC, p.id DESC
    ''', args);
    return rows.map(PurchasePayment.fromMap).toList();
  }

  Future<List<PurchaseReturn>> listReturns({int? orderId}) async {
    final db = await _dbProvider.database;
    final where = orderId != null ? 'WHERE r.purchase_order_id = ?' : '';
    final args = orderId != null ? [orderId] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT r.*, c.name AS supplier_name, o.order_number
      FROM purchase_returns r
      JOIN contacts c ON c.id = r.supplier_id
      JOIN purchase_orders o ON o.id = r.purchase_order_id
      $where
      ORDER BY r.return_date DESC, r.id DESC
    ''', args);
    return rows.map(PurchaseReturn.fromMap).toList();
  }

  Future<Map<int, double>> getReturnedQtyByProduct(int orderId) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT ri.product_id, COALESCE(SUM(ri.quantity), 0.0) AS qty
      FROM purchase_return_items ri
      JOIN purchase_returns r ON r.id = ri.return_id
      WHERE r.purchase_order_id = ?
      GROUP BY ri.product_id
    ''', [orderId]);
    return {
      for (final r in rows)
        (r['product_id'] as num).toInt(): (r['qty'] as num).toDouble(),
    };
  }

  ({
    double subtotal,
    double discountTotal,
    double taxTotal,
    double grandTotal,
  }) _calculateTotals(
    List<PurchaseOrderItem> items,
    double extraDiscount,
    double shippingFees,
  ) {
    double subtotal = 0;
    double itemsDiscount = 0;
    double taxTotal = 0;
    for (final i in items) {
      final gross = roundMoney(i.quantity * i.unitCost);
      final disc = roundMoney(gross * (i.discountPercentage / 100));
      final afterDisc = roundMoney(gross - disc);
      final tax = roundMoney(afterDisc * (i.taxPercentage / 100));
      subtotal += gross;
      itemsDiscount += disc;
      taxTotal += tax;
    }
    final totalDiscount = roundMoney(itemsDiscount + extraDiscount);
    final grand = roundMoney(
      (subtotal - totalDiscount).clamp(0, double.infinity) +
          taxTotal +
          shippingFees,
    );
    return (
      subtotal: roundMoney(subtotal),
      discountTotal: totalDiscount,
      taxTotal: roundMoney(taxTotal),
      grandTotal: grand,
    );
  }

  /// Creates a Purchase Order atomically:
  /// adds stock + recalculates WAC -> inward memo -> increases supplier.payable_balance.
  Future<int> createOrder({
    required int supplierId,
    required List<PurchaseOrderItem> items,
    String? orderDate,
    String? dueDate,
    double extraDiscount = 0.0,
    double shippingFees = 0.0,
    String notes = '',
  }) async {
    if (items.isEmpty) {
      throw Exception('يجب إضافة صنف واحد على الأقل لفاتورة المشتريات.');
    }
    for (final item in items) {
      if (item.quantity <= 0) {
        throw Exception('الكمية يجب أن تكون أكبر من صفر.');
      }
    }

    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      final cRows = await txn.query(
        'contacts',
        where: 'id = ?',
        whereArgs: [supplierId],
      );
      if (cRows.isEmpty) throw Exception('المورد غير موجود.');
      final isSupplier = ((cRows.first['is_supplier'] as num?) ?? 0) == 1;
      if (!isSupplier || cRows.first['status'] == 'inactive') {
        throw Exception('لا يمكن إنشاء فاتورة مشتريات إلا لمورد نشط.');
      }

      final totals = _calculateTotals(items, extraDiscount, shippingFees);
      final maxRes = await txn
          .rawQuery('SELECT COALESCE(MAX(id), 0) AS m FROM purchase_orders');
      final nextNum = 101 + ((maxRes.first['m'] as num?)?.toInt() ?? 0);
      final orderNumber = 'PO-$nextNum';
      final dateStr = orderDate ?? todayIso();

      final orderId = await txn.insert('purchase_orders', {
        'order_number': orderNumber,
        'supplier_id': supplierId,
        'order_date': dateStr,
        'due_date': dueDate,
        'status': 'completed',
        'subtotal': totals.subtotal,
        'discount_amount': totals.discountTotal,
        'tax_amount': totals.taxTotal,
        'shipping_fees': roundMoney(shippingFees),
        'grand_total': totals.grandTotal,
        'notes': notes.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });

      for (final item in items) {
        await txn.insert('purchase_order_items', {
          'order_id': orderId,
          'product_id': item.productId,
          'quantity': item.quantity,
          'unit_cost': roundMoney(item.unitCost),
          'discount_percentage': item.discountPercentage,
          'tax_percentage': item.taxPercentage,
          'line_total': roundMoney(item.lineTotal),
        });
      }

      final memoId = await InventoryService.createMemoInTxn(
        txn,
        memoType: 'inward',
        statement: 'استلام مشتريات $orderNumber',
        items: items
            .map((i) => InventoryMemoItem(
                  productId: i.productId,
                  quantity: i.quantity,
                  unitCost: i.unitCost,
                ))
            .toList(),
        memoDate: dateStr,
        linkedType: 'purchase',
        linkedId: orderId,
      );

      await txn.update(
        'purchase_orders',
        {'memo_id': memoId},
        where: 'id = ?',
        whereArgs: [orderId],
      );

      await txn.rawUpdate(
        'UPDATE contacts SET payable_balance = ROUND(payable_balance + ?, 2) WHERE id = ?',
        [totals.grandTotal, supplierId],
      );

      return orderId;
    });
  }

  /// Edits a Purchase Order with net-delta stock & WAC reconciliation.
  Future<void> updateOrder({
    required int orderId,
    required int supplierId,
    required List<PurchaseOrderItem> newItems,
    required String orderDate,
    String? dueDate,
    double extraDiscount = 0.0,
    double shippingFees = 0.0,
    String notes = '',
  }) async {
    if (newItems.isEmpty) {
      throw Exception('يجب إضافة صنف واحد على الأقل للفاتورة.');
    }

    final db = await _dbProvider.database;
    await db.transaction((txn) async {
      final orderRows = await txn.query(
        'purchase_orders',
        where: 'id = ?',
        whereArgs: [orderId],
      );
      if (orderRows.isEmpty) throw Exception('الفاتورة غير موجودة.');
      final oldOrder = orderRows.first;
      if (oldOrder['status'] == 'cancelled') {
        throw Exception('لا يمكن تعديل فاتورة ملغاة.');
      }

      final oldSupplierId = (oldOrder['supplier_id'] as num).toInt();
      final oldGrandTotal = (oldOrder['grand_total'] as num).toDouble();

      final paidRes = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0.0) AS s FROM purchase_payments WHERE purchase_order_id = ?',
        [orderId],
      );
      final totalPaid = (paidRes.first['s'] as num).toDouble();

      final retRes = await txn.rawQuery(
        'SELECT COALESCE(SUM(grand_total), 0.0) AS s FROM purchase_returns WHERE purchase_order_id = ?',
        [orderId],
      );
      final totalReturned = (retRes.first['s'] as num).toDouble();

      if (supplierId != oldSupplierId && (totalPaid > 0 || totalReturned > 0)) {
        throw Exception(
            'لا يمكن تغيير المورد لوجود مدفوعات أو مرتجعات مرتبطة بالفاتورة.');
      }

      final totals = _calculateTotals(newItems, extraDiscount, shippingFees);
      if (totals.grandTotal + 0.009 < totalPaid) {
        throw Exception(
            'لا يمكن تقليل إجمالي الفاتورة (${formatMoney(totals.grandTotal)}) عن إجمالي المسدد (${formatMoney(totalPaid)}).');
      }

      final retItemRows = await txn.rawQuery('''
        SELECT ri.product_id, COALESCE(SUM(ri.quantity), 0.0) AS qty
        FROM purchase_return_items ri
        JOIN purchase_returns r ON r.id = ri.return_id
        WHERE r.purchase_order_id = ?
        GROUP BY ri.product_id
      ''', [orderId]);
      final returnedByProd = <int, double>{
        for (final r in retItemRows)
          (r['product_id'] as num).toInt(): (r['qty'] as num).toDouble(),
      };

      final oldItemRows = await txn.query(
        'purchase_order_items',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      final oldQtyByProd = <int, double>{};
      for (final r in oldItemRows) {
        final pid = (r['product_id'] as num).toInt();
        oldQtyByProd[pid] =
            (oldQtyByProd[pid] ?? 0) + (r['quantity'] as num).toDouble();
      }

      final newQtyByProd = <int, double>{};
      final newCostByProd = <int, double>{};
      for (final i in newItems) {
        newQtyByProd[i.productId] =
            (newQtyByProd[i.productId] ?? 0) + i.quantity;
        newCostByProd[i.productId] = i.unitCost;
      }

      final allPids = {...oldQtyByProd.keys, ...newQtyByProd.keys};
      for (final pid in allPids) {
        final oldQ = oldQtyByProd[pid] ?? 0;
        final newQ = newQtyByProd[pid] ?? 0;
        final retQ = returnedByProd[pid] ?? 0;
        if (newQ + 0.0001 < retQ) {
          throw Exception(
              'لا يمكن تقليل كمية الصنف عن الكمية المرتجعة للمورد (${formatQty(retQ)}).');
        }
        final delta = newQ - oldQ;
        if (delta > 0.0001) {
          await InventoryService.applyInwardInTxn(
            txn,
            pid,
            delta,
            newCostByProd[pid] ?? 0.0,
          );
        } else if (delta < -0.0001) {
          await InventoryService.applyOutwardInTxn(txn, pid, -delta);
        }
      }

      await txn.delete(
        'purchase_order_items',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      for (final item in newItems) {
        await txn.insert('purchase_order_items', {
          'order_id': orderId,
          'product_id': item.productId,
          'quantity': item.quantity,
          'unit_cost': roundMoney(item.unitCost),
          'discount_percentage': item.discountPercentage,
          'tax_percentage': item.taxPercentage,
          'line_total': roundMoney(item.lineTotal),
        });
      }

      await txn.update(
        'purchase_orders',
        {
          'supplier_id': supplierId,
          'order_date': orderDate,
          'due_date': dueDate,
          'subtotal': totals.subtotal,
          'discount_amount': totals.discountTotal,
          'tax_amount': totals.taxTotal,
          'shipping_fees': roundMoney(shippingFees),
          'grand_total': totals.grandTotal,
          'notes': notes.trim(),
        },
        where: 'id = ?',
        whereArgs: [orderId],
      );

      if (supplierId == oldSupplierId) {
        final diff = roundMoney(totals.grandTotal - oldGrandTotal);
        if (diff != 0) {
          await txn.rawUpdate(
            'UPDATE contacts SET payable_balance = ROUND(payable_balance + ?, 2) WHERE id = ?',
            [diff, supplierId],
          );
        }
      } else {
        await txn.rawUpdate(
          'UPDATE contacts SET payable_balance = ROUND(payable_balance - ?, 2) WHERE id = ?',
          [oldGrandTotal, oldSupplierId],
        );
        await txn.rawUpdate(
          'UPDATE contacts SET payable_balance = ROUND(payable_balance + ?, 2) WHERE id = ?',
          [totals.grandTotal, supplierId],
        );
      }
    });
  }

  /// Cancels a Purchase Order if no payments/returns exist and stock is available to deduct.
  Future<void> cancelOrder(int orderId) async {
    final db = await _dbProvider.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'purchase_orders',
        where: 'id = ?',
        whereArgs: [orderId],
      );
      if (rows.isEmpty) throw Exception('الفاتورة غير موجودة.');
      final order = rows.first;
      if (order['status'] == 'cancelled') {
        throw Exception('الفاتورة ملغاة بالفعل.');
      }

      final payCount = (await txn.rawQuery(
                  'SELECT COUNT(*) AS c FROM purchase_payments WHERE purchase_order_id = ?',
                  [orderId]))
              .first['c'] as int? ??
          0;
      final retCount = (await txn.rawQuery(
                  'SELECT COUNT(*) AS c FROM purchase_returns WHERE purchase_order_id = ?',
                  [orderId]))
              .first['c'] as int? ??
          0;
      if (payCount > 0 || retCount > 0) {
        throw Exception(
            'لا يمكن إلغاء الفاتورة لوجود مدفوعات أو مرتجعات مرتبطة بها.');
      }

      final items = await txn.query(
        'purchase_order_items',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      for (final item in items) {
        await InventoryService.applyOutwardInTxn(
          txn,
          (item['product_id'] as num).toInt(),
          (item['quantity'] as num).toDouble(),
        );
      }

      final memoId = order['memo_id'] as int?;
      if (memoId != null) {
        await txn.update(
          'inventory_memos',
          {'status': 'reversed'},
          where: 'id = ?',
          whereArgs: [memoId],
        );
      }

      await txn.rawUpdate(
        'UPDATE contacts SET payable_balance = ROUND(payable_balance - ?, 2) WHERE id = ?',
        [(order['grand_total'] as num).toDouble(), order['supplier_id']],
      );

      await txn.update(
        'purchase_orders',
        {'status': 'cancelled'},
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  /// Records a supplier payment, capping order-linked payments at remaining balance.
  Future<int> recordPayment({
    required int supplierId,
    int? purchaseOrderId,
    required double amount,
    String? paymentDate,
    String paymentMethod = 'cash',
    String notes = '',
  }) async {
    final rounded = roundMoney(amount);
    if (rounded <= 0) {
      throw Exception('مبلغ السداد يجب أن يكون أكبر من صفر.');
    }

    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      final cRows = await txn.query(
        'contacts',
        where: 'id = ?',
        whereArgs: [supplierId],
      );
      if (cRows.isEmpty) throw Exception('المورد غير موجود.');
      if (cRows.first['status'] == 'inactive') {
        throw Exception('لا يمكن تسجيل سداد لمورد غير نشط.');
      }

      if (purchaseOrderId != null) {
        final oRows = await txn.rawQuery('''
          SELECT o.grand_total, o.status,
                 COALESCE((SELECT SUM(p.amount) FROM purchase_payments p WHERE p.purchase_order_id = o.id), 0.0) AS paid,
                 COALESCE((SELECT SUM(r.grand_total) FROM purchase_returns r WHERE r.purchase_order_id = o.id), 0.0) AS returned
          FROM purchase_orders o
          WHERE o.id = ?
        ''', [purchaseOrderId]);
        if (oRows.isEmpty) throw Exception('فاتورة المشتريات غير موجودة.');
        if (oRows.first['status'] == 'cancelled') {
          throw Exception('لا يمكن السداد على فاتورة ملغاة.');
        }
        final grand = (oRows.first['grand_total'] as num).toDouble();
        final paid = (oRows.first['paid'] as num).toDouble();
        final returned = (oRows.first['returned'] as num).toDouble();
        final remaining = roundMoney((grand - paid - returned).clamp(0, double.infinity));
        if (rounded > remaining + 0.009) {
          throw Exception(
              'المبلغ (${formatMoney(rounded)}) يتجاوز المتبقي على الفاتورة (${formatMoney(remaining)}).');
        }
      }

      final id = await txn.insert('purchase_payments', {
        'supplier_id': supplierId,
        'purchase_order_id': purchaseOrderId,
        'amount': rounded,
        'payment_date': paymentDate ?? todayIso(),
        'payment_method': paymentMethod,
        'notes': notes.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });

      await txn.rawUpdate(
        'UPDATE contacts SET payable_balance = ROUND(payable_balance - ?, 2) WHERE id = ?',
        [rounded, supplierId],
      );
      return id;
    });
  }

  /// Creates a Purchase Return atomically: validates qty & stock -> deducts stock -> decrements payable_balance.
  Future<int> createReturn({
    required int purchaseOrderId,
    required List<PurchaseReturnItemInput> items,
    String? returnDate,
    String notes = '',
  }) async {
    if (items.isEmpty) {
      throw Exception('يجب اختيار صنف واحد على الأقل للمرتجع.');
    }

    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      final orderRows = await txn.query(
        'purchase_orders',
        where: 'id = ?',
        whereArgs: [purchaseOrderId],
      );
      if (orderRows.isEmpty) throw Exception('فاتورة المشتريات غير موجودة.');
      if (orderRows.first['status'] == 'cancelled') {
        throw Exception('لا يمكن عمل مرتجع لفاتورة ملغاة.');
      }
      final supplierId = (orderRows.first['supplier_id'] as num).toInt();

      final origRows = await txn.query(
        'purchase_order_items',
        where: 'order_id = ?',
        whereArgs: [purchaseOrderId],
      );
      final origQty = <int, double>{};
      for (final r in origRows) {
        final pid = (r['product_id'] as num).toInt();
        origQty[pid] = (origQty[pid] ?? 0) + (r['quantity'] as num).toDouble();
      }

      final prevRetRows = await txn.rawQuery('''
        SELECT ri.product_id, COALESCE(SUM(ri.quantity), 0.0) AS qty
        FROM purchase_return_items ri
        JOIN purchase_returns r ON r.id = ri.return_id
        WHERE r.purchase_order_id = ?
        GROUP BY ri.product_id
      ''', [purchaseOrderId]);
      final prevRet = <int, double>{
        for (final r in prevRetRows)
          (r['product_id'] as num).toInt(): (r['qty'] as num).toDouble(),
      };

      double grandTotal = 0;
      for (final item in items) {
        if (item.quantity <= 0) {
          throw Exception('كمية المرتجع يجب أن تكون أكبر من صفر.');
        }
        final allowed = (origQty[item.productId] ?? 0) - (prevRet[item.productId] ?? 0);
        if (item.quantity > allowed + 0.0001) {
          throw Exception(
              'الكمية المرتجعة تتجاوز الكمية المسموح بإرجاعها (${formatQty(allowed)}).');
        }
        grandTotal += roundMoney(item.quantity * item.unitCost);
      }
      grandTotal = roundMoney(grandTotal);

      final maxRes = await txn
          .rawQuery('SELECT COALESCE(MAX(id), 0) AS m FROM purchase_returns');
      final nextNum = 101 + ((maxRes.first['m'] as num?)?.toInt() ?? 0);
      final returnNumber = 'PRET-$nextNum';
      final dateStr = returnDate ?? todayIso();

      final returnId = await txn.insert('purchase_returns', {
        'return_number': returnNumber,
        'purchase_order_id': purchaseOrderId,
        'supplier_id': supplierId,
        'return_date': dateStr,
        'grand_total': grandTotal,
        'notes': notes.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });

      for (final item in items) {
        await txn.insert('purchase_return_items', {
          'return_id': returnId,
          'product_id': item.productId,
          'quantity': item.quantity,
          'unit_cost': roundMoney(item.unitCost),
          'line_total': roundMoney(item.quantity * item.unitCost),
        });
      }

      final memoId = await InventoryService.createMemoInTxn(
        txn,
        memoType: 'outward',
        statement: 'مرتجع مشتريات $returnNumber',
        items: items
            .map((i) => InventoryMemoItem(
                  productId: i.productId,
                  quantity: i.quantity,
                  unitCost: i.unitCost,
                ))
            .toList(),
        memoDate: dateStr,
        linkedType: 'purchase_return',
        linkedId: returnId,
      );

      await txn.update(
        'purchase_returns',
        {'memo_id': memoId},
        where: 'id = ?',
        whereArgs: [returnId],
      );

      await txn.rawUpdate(
        'UPDATE contacts SET payable_balance = ROUND(payable_balance - ?, 2) WHERE id = ?',
        [grandTotal, supplierId],
      );

      return returnId;
    });
  }
}
