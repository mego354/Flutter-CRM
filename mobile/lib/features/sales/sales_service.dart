import '../../db/app_database.dart';
import '../../services/sync_service.dart';
import '../../utils/formatters.dart';
import '../inventory/inventory_models.dart';
import '../inventory/inventory_service.dart';
import 'sales_models.dart';

class SalesService {
  final AppDatabase _dbProvider;

  SalesService([AppDatabase? dbProvider])
      : _dbProvider = dbProvider ?? AppDatabase.instance;

  Future<List<SalesOrder>> listOrders({
    String? search,
    DateRangeValue? dateRange,
    String? paymentStatusFilter, // 'paid' | 'partial' | 'unpaid' | 'cancelled'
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
             c.name AS customer_name,
             COALESCE((SELECT SUM(p.amount) FROM sales_payments p WHERE p.sales_order_id = o.id), 0.0) AS paid_amount,
             COALESCE((SELECT SUM(r.grand_total) FROM sales_returns r WHERE r.sales_order_id = o.id), 0.0) AS returned_amount
      FROM sales_orders o
      JOIN contacts c ON c.id = o.customer_id
      $whereSql
      ORDER BY o.order_date DESC, o.id DESC
    ''', args);

    var list = rows.map(SalesOrder.fromMap).toList();
    if (search != null && search.trim().isNotEmpty) {
      final normQ = normalizeArabic(search);
      list = list.where((o) {
        final hay = normalizeArabic('${o.orderNumber} ${o.customerName} ${o.notes}');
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

  Future<SalesOrder?> getOrder(int orderId) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT o.*,
             c.name AS customer_name,
             COALESCE((SELECT SUM(p.amount) FROM sales_payments p WHERE p.sales_order_id = o.id), 0.0) AS paid_amount,
             COALESCE((SELECT SUM(r.grand_total) FROM sales_returns r WHERE r.sales_order_id = o.id), 0.0) AS returned_amount
      FROM sales_orders o
      JOIN contacts c ON c.id = o.customer_id
      WHERE o.id = ?
    ''', [orderId]);
    if (rows.isEmpty) return null;
    return SalesOrder.fromMap(rows.first);
  }

  Future<List<SalesOrderItem>> getOrderItems(int orderId) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT i.*, p.name AS product_name, p.sku AS product_sku
      FROM sales_order_items i
      JOIN products p ON p.id = i.product_id
      WHERE i.order_id = ?
      ORDER BY i.id ASC
    ''', [orderId]);
    return rows.map(SalesOrderItem.fromMap).toList();
  }

  Future<List<SalesPayment>> listPayments({int? orderId}) async {
    final db = await _dbProvider.database;
    final where = orderId != null ? 'WHERE p.sales_order_id = ?' : '';
    final args = orderId != null ? [orderId] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT p.*, c.name AS customer_name, o.order_number
      FROM sales_payments p
      JOIN contacts c ON c.id = p.customer_id
      LEFT JOIN sales_orders o ON o.id = p.sales_order_id
      $where
      ORDER BY p.payment_date DESC, p.id DESC
    ''', args);
    return rows.map(SalesPayment.fromMap).toList();
  }

  Future<List<SalesReturn>> listReturns({int? orderId}) async {
    final db = await _dbProvider.database;
    final where = orderId != null ? 'WHERE r.sales_order_id = ?' : '';
    final args = orderId != null ? [orderId] : <Object?>[];
    final rows = await db.rawQuery('''
      SELECT r.*, c.name AS customer_name, o.order_number
      FROM sales_returns r
      JOIN contacts c ON c.id = r.customer_id
      JOIN sales_orders o ON o.id = r.sales_order_id
      $where
      ORDER BY r.return_date DESC, r.id DESC
    ''', args);
    return rows.map(SalesReturn.fromMap).toList();
  }

  Future<Map<int, double>> getReturnedQtyByProduct(int orderId) async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT ri.product_id, COALESCE(SUM(ri.quantity), 0.0) AS qty
      FROM sales_return_items ri
      JOIN sales_returns r ON r.id = ri.return_id
      WHERE r.sales_order_id = ?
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
    List<SalesOrderItem> items,
    double extraDiscount,
    double shippingFees,
  ) {
    double subtotal = 0;
    double itemsDiscount = 0;
    double taxTotal = 0;
    for (final i in items) {
      final gross = roundMoney(i.quantity * i.unitPrice);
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

  /// Creates a Sales Order atomically:
  /// validates customer eligibility + stock -> deducts stock -> outward memo -> increases receivable_balance.
  Future<int> createOrder({
    required int customerId,
    required List<SalesOrderItem> items,
    String? orderDate,
    String? dueDate,
    double extraDiscount = 0.0,
    double shippingFees = 0.0,
    String notes = '',
  }) async {
    if (items.isEmpty) {
      throw Exception('يجب إضافة صنف واحد على الأقل للفاتورة.');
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
        whereArgs: [customerId],
      );
      if (cRows.isEmpty) throw Exception('العميل غير موجود.');
      final isCustomer = ((cRows.first['is_customer'] as num?) ?? 0) == 1;
      final status = cRows.first['status'] as String?;
      if (!isCustomer || status != 'customer') {
        throw Exception(
            'لا يمكن إنشاء فاتورة مبيعات إلا لعميل فعلي (Customer) نشط.');
      }

      final totals = _calculateTotals(items, extraDiscount, shippingFees);
      final maxRes = await txn
          .rawQuery('SELECT COALESCE(MAX(id), 0) AS m FROM sales_orders');
      final nextNum = 501 + ((maxRes.first['m'] as num?)?.toInt() ?? 0);
      final orderNumber = 'SO-$nextNum';
      final dateStr = orderDate ?? todayIso();

      final orderId = await txn.insert('sales_orders', {
        'order_number': orderNumber,
        'customer_id': customerId,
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
        await txn.insert('sales_order_items', {
          'order_id': orderId,
          'product_id': item.productId,
          'quantity': item.quantity,
          'unit_price': roundMoney(item.unitPrice),
          'discount_percentage': item.discountPercentage,
          'tax_percentage': item.taxPercentage,
          'line_total': roundMoney(item.lineTotal),
        });
      }

      final memoId = await InventoryService.createMemoInTxn(
        txn,
        memoType: 'outward',
        statement: 'صرف مبيعات $orderNumber',
        items: items
            .map((i) => InventoryMemoItem(
                  productId: i.productId,
                  quantity: i.quantity,
                  unitCost: 0,
                ))
            .toList(),
        memoDate: dateStr,
        linkedType: 'sale',
        linkedId: orderId,
      );

      await txn.update(
        'sales_orders',
        {'memo_id': memoId},
        where: 'id = ?',
        whereArgs: [orderId],
      );

      await txn.rawUpdate(
        'UPDATE contacts SET receivable_balance = ROUND(receivable_balance + ?, 2) WHERE id = ?',
        [totals.grandTotal, customerId],
      );

      return orderId;
    }).then((orderId) async {
      await SyncService.instance.enqueue(
        entityType: 'sales_order',
        entityLocalId: orderId,
        clientUuid: 'so-$orderId-${DateTime.now().millisecondsSinceEpoch}',
        payload: {
          'customer': customerId,
          'discount': roundMoney(extraDiscount),
          'notes': notes.trim(),
          'client_uuid': 'so-$orderId-${DateTime.now().millisecondsSinceEpoch}',
          'created_at': DateTime.now().toIso8601String(),
          'items': items
              .map((i) => {
                    'product_id': i.productId,
                    'quantity': i.quantity.round(),
                    'unit_price': roundMoney(i.unitPrice),
                  })
              .toList(),
        },
        dbProvider: _dbProvider,
      );
      return orderId;
    });
  }

  /// Edits a Sales Order using net-delta stock & balance reconciliation.
  Future<void> updateOrder({
    required int orderId,
    required int customerId,
    required List<SalesOrderItem> newItems,
    required String orderDate,
    String? dueDate,
    double extraDiscount = 0.0,
    double shippingFees = 0.0,
    String notes = '',
  }) async {
    if (newItems.isEmpty) {
      throw Exception('يجب إضافة صنف واحد على الأقل للفاتورة.');
    }
    for (final item in newItems) {
      if (item.quantity <= 0) {
        throw Exception('الكمية يجب أن تكون أكبر من صفر.');
      }
    }

    final db = await _dbProvider.database;
    await db.transaction((txn) async {
      final orderRows = await txn.query(
        'sales_orders',
        where: 'id = ?',
        whereArgs: [orderId],
      );
      if (orderRows.isEmpty) throw Exception('الفاتورة غير موجودة.');
      final oldOrder = orderRows.first;
      if (oldOrder['status'] == 'cancelled') {
        throw Exception('لا يمكن تعديل فاتورة ملغاة.');
      }

      final oldCustomerId = (oldOrder['customer_id'] as num).toInt();
      final oldGrandTotal = (oldOrder['grand_total'] as num).toDouble();

      final paidRes = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount), 0.0) AS s FROM sales_payments WHERE sales_order_id = ?',
        [orderId],
      );
      final totalPaid = (paidRes.first['s'] as num).toDouble();

      final retRes = await txn.rawQuery(
        'SELECT COALESCE(SUM(grand_total), 0.0) AS s FROM sales_returns WHERE sales_order_id = ?',
        [orderId],
      );
      final totalReturned = (retRes.first['s'] as num).toDouble();

      if (customerId != oldCustomerId && (totalPaid > 0 || totalReturned > 0)) {
        throw Exception(
            'لا يمكن تغيير العميل لوجود مدفوعات أو مرتجعات مرتبطة بالفاتورة.');
      }

      final totals = _calculateTotals(newItems, extraDiscount, shippingFees);
      if (totals.grandTotal + 0.009 < totalPaid) {
        throw Exception(
            'لا يمكن تقليل إجمالي الفاتورة (${formatMoney(totals.grandTotal)}) عن إجمالي المدفوع (${formatMoney(totalPaid)}).');
      }

      // Check already returned quantities per product
      final retItemRows = await txn.rawQuery('''
        SELECT ri.product_id, COALESCE(SUM(ri.quantity), 0.0) AS qty
        FROM sales_return_items ri
        JOIN sales_returns r ON r.id = ri.return_id
        WHERE r.sales_order_id = ?
        GROUP BY ri.product_id
      ''', [orderId]);
      final returnedByProd = <int, double>{
        for (final r in retItemRows)
          (r['product_id'] as num).toInt(): (r['qty'] as num).toDouble(),
      };

      final oldItemRows = await txn.query(
        'sales_order_items',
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
      for (final i in newItems) {
        newQtyByProd[i.productId] =
            (newQtyByProd[i.productId] ?? 0) + i.quantity;
      }

      final allProductIds = {...oldQtyByProd.keys, ...newQtyByProd.keys};
      for (final pid in allProductIds) {
        final oldQ = oldQtyByProd[pid] ?? 0;
        final newQ = newQtyByProd[pid] ?? 0;
        final retQ = returnedByProd[pid] ?? 0;
        if (newQ + 0.0001 < retQ) {
          throw Exception(
              'لا يمكن تقليل كمية الصنف عن الكمية المرتجعة سابقاً (${formatQty(retQ)}).');
        }
        final delta = newQ - oldQ;
        if (delta > 0.0001) {
          // Need additional stock (order-aware: current stock already had oldQ deducted)
          await InventoryService.applyOutwardInTxn(txn, pid, delta);
        } else if (delta < -0.0001) {
          // Returning unused qty back to stock without diluting WAC
          await InventoryService.applyInwardInTxn(txn, pid, -delta, 0.0);
        }
      }

      await txn.delete(
        'sales_order_items',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      for (final item in newItems) {
        await txn.insert('sales_order_items', {
          'order_id': orderId,
          'product_id': item.productId,
          'quantity': item.quantity,
          'unit_price': roundMoney(item.unitPrice),
          'discount_percentage': item.discountPercentage,
          'tax_percentage': item.taxPercentage,
          'line_total': roundMoney(item.lineTotal),
        });
      }

      await txn.update(
        'sales_orders',
        {
          'customer_id': customerId,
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

      if (customerId == oldCustomerId) {
        final diff = roundMoney(totals.grandTotal - oldGrandTotal);
        if (diff != 0) {
          await txn.rawUpdate(
            'UPDATE contacts SET receivable_balance = ROUND(receivable_balance + ?, 2) WHERE id = ?',
            [diff, customerId],
          );
        }
      } else {
        await txn.rawUpdate(
          'UPDATE contacts SET receivable_balance = ROUND(receivable_balance - ?, 2) WHERE id = ?',
          [oldGrandTotal, oldCustomerId],
        );
        await txn.rawUpdate(
          'UPDATE contacts SET receivable_balance = ROUND(receivable_balance + ?, 2) WHERE id = ?',
          [totals.grandTotal, customerId],
        );
      }
    });
  }

  /// Cancels a Sales Order atomically if no payments or returns exist.
  Future<void> cancelOrder(int orderId) async {
    final db = await _dbProvider.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'sales_orders',
        where: 'id = ?',
        whereArgs: [orderId],
      );
      if (rows.isEmpty) throw Exception('الفاتورة غير موجودة.');
      final order = rows.first;
      if (order['status'] == 'cancelled') {
        throw Exception('الفاتورة ملغاة بالفعل.');
      }

      final payCount = (await txn.rawQuery(
                  'SELECT COUNT(*) AS c FROM sales_payments WHERE sales_order_id = ?',
                  [orderId]))
              .first['c'] as int? ??
          0;
      final retCount = (await txn.rawQuery(
                  'SELECT COUNT(*) AS c FROM sales_returns WHERE sales_order_id = ?',
                  [orderId]))
              .first['c'] as int? ??
          0;
      if (payCount > 0 || retCount > 0) {
        throw Exception(
            'لا يمكن إلغاء الفاتورة لوجود مدفوعات أو مرتجعات مرتبطة بها.');
      }

      final items = await txn.query(
        'sales_order_items',
        where: 'order_id = ?',
        whereArgs: [orderId],
      );
      for (final item in items) {
        await InventoryService.applyInwardInTxn(
          txn,
          (item['product_id'] as num).toInt(),
          (item['quantity'] as num).toDouble(),
          0.0,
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
        'UPDATE contacts SET receivable_balance = ROUND(receivable_balance - ?, 2) WHERE id = ?',
        [(order['grand_total'] as num).toDouble(), order['customer_id']],
      );

      await txn.update(
        'sales_orders',
        {'status': 'cancelled'},
        where: 'id = ?',
        whereArgs: [orderId],
      );
    });
  }

  /// Records a customer payment, capping order-linked payments at remaining balance.
  Future<int> recordPayment({
    required int customerId,
    int? salesOrderId,
    required double amount,
    String? paymentDate,
    String paymentMethod = 'cash',
    String notes = '',
  }) async {
    final rounded = roundMoney(amount);
    if (rounded <= 0) {
      throw Exception('مبلغ التحصيل يجب أن يكون أكبر من صفر.');
    }

    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      final cRows = await txn.query(
        'contacts',
        where: 'id = ?',
        whereArgs: [customerId],
      );
      if (cRows.isEmpty) throw Exception('العميل غير موجود.');
      if (cRows.first['status'] == 'inactive') {
        throw Exception('لا يمكن تسجيل تحصيل لعميل غير نشط.');
      }

      if (salesOrderId != null) {
        final oRows = await txn.rawQuery('''
          SELECT o.grand_total, o.status, o.customer_id,
                 COALESCE((SELECT SUM(p.amount) FROM sales_payments p WHERE p.sales_order_id = o.id), 0.0) AS paid,
                 COALESCE((SELECT SUM(r.grand_total) FROM sales_returns r WHERE r.sales_order_id = o.id), 0.0) AS returned
          FROM sales_orders o
          WHERE o.id = ?
        ''', [salesOrderId]);
        if (oRows.isEmpty) throw Exception('الفاتورة غير موجودة.');
        if (oRows.first['status'] == 'cancelled') {
          throw Exception('لا يمكن تسجيل تحصيل على فاتورة ملغاة.');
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

      final id = await txn.insert('sales_payments', {
        'customer_id': customerId,
        'sales_order_id': salesOrderId,
        'amount': rounded,
        'payment_date': paymentDate ?? todayIso(),
        'payment_method': paymentMethod,
        'notes': notes.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });

      await txn.rawUpdate(
        'UPDATE contacts SET receivable_balance = ROUND(receivable_balance - ?, 2) WHERE id = ?',
        [rounded, customerId],
      );
      return id;
    }).then((payId) async {
      final mappedMethod = paymentMethod == 'cheque' ? 'check' : paymentMethod;
      await SyncService.instance.enqueue(
        entityType: 'payment',
        entityLocalId: payId,
        clientUuid: 'pay-$payId-${DateTime.now().millisecondsSinceEpoch}',
        payload: {
          'customer': customerId,
          'sales_order': ?salesOrderId,
          'amount': rounded,
          'payment_method': mappedMethod,
          'notes': notes.trim(),
          'client_uuid': 'pay-$payId-${DateTime.now().millisecondsSinceEpoch}',
          'collected_at': DateTime.now().toIso8601String(),
        },
        dbProvider: _dbProvider,
      );
      return payId;
    });
  }

  /// Creates a Sales Return atomically:
  /// restocks ONLY items where condition == 'resalable'; ignores stock for 'damaged'.
  Future<int> createReturn({
    required int salesOrderId,
    required List<SalesReturnItemInput> items,
    String? returnDate,
    String notes = '',
  }) async {
    if (items.isEmpty) {
      throw Exception('يجب اختيار صنف واحد على الأقل للمرتجع.');
    }
    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      final orderRows = await txn.query(
        'sales_orders',
        where: 'id = ?',
        whereArgs: [salesOrderId],
      );
      if (orderRows.isEmpty) throw Exception('فاتورة المبيعات غير موجودة.');
      if (orderRows.first['status'] == 'cancelled') {
        throw Exception('لا يمكن عمل مرتجع لفاتورة ملغاة.');
      }
      final customerId = (orderRows.first['customer_id'] as num).toInt();

      final origRows = await txn.query(
        'sales_order_items',
        where: 'order_id = ?',
        whereArgs: [salesOrderId],
      );
      final origQty = <int, double>{};
      for (final r in origRows) {
        final pid = (r['product_id'] as num).toInt();
        origQty[pid] = (origQty[pid] ?? 0) + (r['quantity'] as num).toDouble();
      }

      final prevRetRows = await txn.rawQuery('''
        SELECT ri.product_id, COALESCE(SUM(ri.quantity), 0.0) AS qty
        FROM sales_return_items ri
        JOIN sales_returns r ON r.id = ri.return_id
        WHERE r.sales_order_id = ?
        GROUP BY ri.product_id
      ''', [salesOrderId]);
      final prevRet = <int, double>{
        for (final r in prevRetRows)
          (r['product_id'] as num).toInt(): (r['qty'] as num).toDouble(),
      };

      double grandTotal = 0;
      final resalableMemoItems = <InventoryMemoItem>[];

      for (final item in items) {
        if (item.quantity <= 0) {
          throw Exception('كمية المرتجع يجب أن تكون أكبر من صفر.');
        }
        final allowed = (origQty[item.productId] ?? 0) - (prevRet[item.productId] ?? 0);
        if (item.quantity > allowed + 0.0001) {
          throw Exception(
              'الكمية المرتجعة تتجاوز الكمية المسموح بإرجاعها (${formatQty(allowed)}).');
        }
        grandTotal += roundMoney(item.quantity * item.unitPrice);
        if (item.condition == 'resalable') {
          resalableMemoItems.add(InventoryMemoItem(
            productId: item.productId,
            quantity: item.quantity,
            unitCost: 0.0, // Keep WAC unchanged
          ));
        }
      }
      grandTotal = roundMoney(grandTotal);

      final maxRes = await txn
          .rawQuery('SELECT COALESCE(MAX(id), 0) AS m FROM sales_returns');
      final nextNum = 101 + ((maxRes.first['m'] as num?)?.toInt() ?? 0);
      final returnNumber = 'SRET-$nextNum';
      final dateStr = returnDate ?? todayIso();

      final returnId = await txn.insert('sales_returns', {
        'return_number': returnNumber,
        'sales_order_id': salesOrderId,
        'customer_id': customerId,
        'return_date': dateStr,
        'grand_total': grandTotal,
        'notes': notes.trim(),
        'created_at': DateTime.now().toIso8601String(),
      });

      for (final item in items) {
        await txn.insert('sales_return_items', {
          'return_id': returnId,
          'product_id': item.productId,
          'quantity': item.quantity,
          'unit_price': roundMoney(item.unitPrice),
          'condition': item.condition,
          'line_total': roundMoney(item.quantity * item.unitPrice),
        });
      }

      if (resalableMemoItems.isNotEmpty) {
        final memoId = await InventoryService.createMemoInTxn(
          txn,
          memoType: 'inward',
          statement: 'مرتجع مبيعات صالح للبيع $returnNumber',
          items: resalableMemoItems,
          memoDate: dateStr,
          linkedType: 'sale_return',
          linkedId: returnId,
        );
        await txn.update(
          'sales_returns',
          {'memo_id': memoId},
          where: 'id = ?',
          whereArgs: [returnId],
        );
      }

      await txn.rawUpdate(
        'UPDATE contacts SET receivable_balance = ROUND(receivable_balance - ?, 2) WHERE id = ?',
        [grandTotal, customerId],
      );

      return returnId;
    });
  }
}
