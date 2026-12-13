import '../../db/app_database.dart';
import '../../utils/formatters.dart';
import '../contacts/contact_models.dart';
import '../inventory/inventory_models.dart';
import '../purchases/purchase_models.dart';
import '../sales/sales_models.dart';

class SalesReportSummary {
  final int ordersCount;
  final double grossSales;
  final double returnsTotal;
  final double netSales;
  final double collectedTotal;
  final double receivablesTotal;
  final List<({String name, String sku, double qty, double total})> topProducts;

  const SalesReportSummary({
    required this.ordersCount,
    required this.grossSales,
    required this.returnsTotal,
    required this.netSales,
    required this.collectedTotal,
    required this.receivablesTotal,
    required this.topProducts,
  });
}

class PurchasesReportSummary {
  final int ordersCount;
  final double grossPurchases;
  final double returnsTotal;
  final double netPurchases;
  final double paidTotal;
  final double payablesTotal;
  final List<({String name, int ordersCount, double total})> topSuppliers;

  const PurchasesReportSummary({
    required this.ordersCount,
    required this.grossPurchases,
    required this.returnsTotal,
    required this.netPurchases,
    required this.paidTotal,
    required this.payablesTotal,
    required this.topSuppliers,
  });
}

class InventoryReportSummary {
  final int totalSkus;
  final double totalUnits;
  final int lowStockCount;
  final int outOfStockCount;
  final double totalCostValue;
  final double totalRetailValue;
  final double potentialMargin;
  final List<Product> alertProducts;

  const InventoryReportSummary({
    required this.totalSkus,
    required this.totalUnits,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.totalCostValue,
    required this.totalRetailValue,
    required this.potentialMargin,
    required this.alertProducts,
  });
}

class BalancesReportSummary {
  final double totalReceivables;
  final double totalPayables;
  final int overCreditCount;
  final List<Contact> customers;
  final List<Contact> suppliers;

  const BalancesReportSummary({
    required this.totalReceivables,
    required this.totalPayables,
    required this.overCreditCount,
    required this.customers,
    required this.suppliers,
  });
}

class DashboardSnapshot {
  final double netSales;
  final double totalPurchases;
  final double totalCollected;
  final double totalReceivables;
  final double totalPayables;
  final int lowStockCount;
  final List<SalesOrder> recentSales;
  final List<PurchaseOrder> recentPurchases;

  const DashboardSnapshot({
    required this.netSales,
    required this.totalPurchases,
    required this.totalCollected,
    required this.totalReceivables,
    required this.totalPayables,
    required this.lowStockCount,
    required this.recentSales,
    required this.recentPurchases,
  });
}

class ReportsService {
  final AppDatabase _dbProvider;

  ReportsService([AppDatabase? dbProvider])
      : _dbProvider = dbProvider ?? AppDatabase.instance;

  (String sql, List<Object?> args) _dateFilter(
    String col,
    DateRangeValue? range,
  ) {
    if (range == null ||
        range.preset == DatePreset.allTime ||
        range.fromDate == null ||
        range.toDate == null) {
      return ('1=1', const []);
    }
    return ('$col >= ? AND $col <= ?', [range.fromDate, range.toDate]);
  }

  Future<SalesReportSummary> getSalesSummary(DateRangeValue range) async {
    final db = await _dbProvider.database;
    final (oWhere, oArgs) = _dateFilter('order_date', range);
    final (rWhere, rArgs) = _dateFilter('return_date', range);
    final (pWhere, pArgs) = _dateFilter('payment_date', range);

    final orderRow = (await db.rawQuery('''
      SELECT COUNT(*) AS cnt, COALESCE(SUM(grand_total), 0.0) AS total
      FROM sales_orders
      WHERE status = 'completed' AND $oWhere
    ''', oArgs)).first;

    final retRow = (await db.rawQuery('''
      SELECT COALESCE(SUM(grand_total), 0.0) AS total
      FROM sales_returns
      WHERE $rWhere
    ''', rArgs)).first;

    final payRow = (await db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0.0) AS total
      FROM sales_payments
      WHERE $pWhere
    ''', pArgs)).first;

    final recRow = (await db.rawQuery('''
      SELECT COALESCE(SUM(receivable_balance), 0.0) AS total
      FROM contacts
      WHERE is_customer = 1 AND receivable_balance > 0
    ''')).first;

    final topRows = await db.rawQuery('''
      SELECT p.name, p.sku,
             COALESCE(SUM(i.quantity), 0.0) AS qty,
             COALESCE(SUM(i.line_total), 0.0) AS total
      FROM sales_order_items i
      JOIN sales_orders o ON o.id = i.order_id
      JOIN products p ON p.id = i.product_id
      WHERE o.status = 'completed' AND $oWhere
      GROUP BY p.id
      ORDER BY total DESC
      LIMIT 10
    ''', oArgs);

    final gross = (orderRow['total'] as num).toDouble();
    final ret = (retRow['total'] as num).toDouble();

    return SalesReportSummary(
      ordersCount: (orderRow['cnt'] as num).toInt(),
      grossSales: roundMoney(gross),
      returnsTotal: roundMoney(ret),
      netSales: roundMoney((gross - ret).clamp(0, double.infinity)),
      collectedTotal: roundMoney((payRow['total'] as num).toDouble()),
      receivablesTotal: roundMoney((recRow['total'] as num).toDouble()),
      topProducts: topRows
          .map((r) => (
                name: r['name'] as String,
                sku: r['sku'] as String,
                qty: (r['qty'] as num).toDouble(),
                total: (r['total'] as num).toDouble(),
              ))
          .toList(),
    );
  }

  Future<PurchasesReportSummary> getPurchasesSummary(DateRangeValue range) async {
    final db = await _dbProvider.database;
    final (oWhere, oArgs) = _dateFilter('order_date', range);
    final (rWhere, rArgs) = _dateFilter('return_date', range);
    final (pWhere, pArgs) = _dateFilter('payment_date', range);

    final orderRow = (await db.rawQuery('''
      SELECT COUNT(*) AS cnt, COALESCE(SUM(grand_total), 0.0) AS total
      FROM purchase_orders
      WHERE status = 'completed' AND $oWhere
    ''', oArgs)).first;

    final retRow = (await db.rawQuery('''
      SELECT COALESCE(SUM(grand_total), 0.0) AS total
      FROM purchase_returns
      WHERE $rWhere
    ''', rArgs)).first;

    final payRow = (await db.rawQuery('''
      SELECT COALESCE(SUM(amount), 0.0) AS total
      FROM purchase_payments
      WHERE $pWhere
    ''', pArgs)).first;

    final payableRow = (await db.rawQuery('''
      SELECT COALESCE(SUM(payable_balance), 0.0) AS total
      FROM contacts
      WHERE is_supplier = 1 AND payable_balance > 0
    ''')).first;

    final topRows = await db.rawQuery('''
      SELECT c.name, COUNT(o.id) AS cnt, COALESCE(SUM(o.grand_total), 0.0) AS total
      FROM purchase_orders o
      JOIN contacts c ON c.id = o.supplier_id
      WHERE o.status = 'completed' AND $oWhere
      GROUP BY c.id
      ORDER BY total DESC
      LIMIT 10
    ''', oArgs);

    final gross = (orderRow['total'] as num).toDouble();
    final ret = (retRow['total'] as num).toDouble();

    return PurchasesReportSummary(
      ordersCount: (orderRow['cnt'] as num).toInt(),
      grossPurchases: roundMoney(gross),
      returnsTotal: roundMoney(ret),
      netPurchases: roundMoney((gross - ret).clamp(0, double.infinity)),
      paidTotal: roundMoney((payRow['total'] as num).toDouble()),
      payablesTotal: roundMoney((payableRow['total'] as num).toDouble()),
      topSuppliers: topRows
          .map((r) => (
                name: r['name'] as String,
                ordersCount: (r['cnt'] as num).toInt(),
                total: (r['total'] as num).toDouble(),
              ))
          .toList(),
    );
  }

  Future<InventoryReportSummary> getInventorySummary() async {
    final db = await _dbProvider.database;
    final rows = await db.rawQuery('''
      SELECT p.*,
             COALESCE(s.qty_on_hand, 0.0) AS qty_on_hand,
             COALESCE(s.product_cost, p.cost_price) AS product_cost
      FROM products p
      LEFT JOIN inventory_stock s ON s.product_id = p.id
      WHERE p.is_active = 1
      ORDER BY qty_on_hand ASC, p.name ASC
    ''');
    final products = rows.map(Product.fromMap).toList();
    double units = 0;
    double costVal = 0;
    double retailVal = 0;
    int low = 0;
    int out = 0;
    final alerts = <Product>[];

    for (final p in products) {
      units += p.qtyOnHand;
      costVal += p.totalCostValue;
      retailVal += p.totalRetailValue;
      if (p.stockStatus == 'out') {
        out++;
        alerts.add(p);
      } else if (p.stockStatus == 'low') {
        low++;
        alerts.add(p);
      }
    }

    return InventoryReportSummary(
      totalSkus: products.length,
      totalUnits: units,
      lowStockCount: low,
      outOfStockCount: out,
      totalCostValue: roundMoney(costVal),
      totalRetailValue: roundMoney(retailVal),
      potentialMargin: roundMoney(retailVal - costVal),
      alertProducts: alerts,
    );
  }

  Future<BalancesReportSummary> getBalancesSummary() async {
    final db = await _dbProvider.database;
    final custRows = await db.query(
      'contacts',
      where: 'is_customer = 1 AND receivable_balance > 0',
      orderBy: 'receivable_balance DESC',
    );
    final supRows = await db.query(
      'contacts',
      where: 'is_supplier = 1 AND payable_balance > 0',
      orderBy: 'payable_balance DESC',
    );

    final customers = custRows.map(Contact.fromMap).toList();
    final suppliers = supRows.map(Contact.fromMap).toList();
    final totalRec =
        customers.fold<double>(0, (s, c) => s + c.receivableBalance);
    final totalPay =
        suppliers.fold<double>(0, (s, c) => s + c.payableBalance);
    final overCredit = customers.where((c) => c.isOverCreditLimit).length;

    return BalancesReportSummary(
      totalReceivables: roundMoney(totalRec),
      totalPayables: roundMoney(totalPay),
      overCreditCount: overCredit,
      customers: customers,
      suppliers: suppliers,
    );
  }

  Future<DashboardSnapshot> getDashboardSnapshot(DateRangeValue range) async {
    final sales = await getSalesSummary(range);
    final purchases = await getPurchasesSummary(range);
    final inv = await getInventorySummary();

    final db = await _dbProvider.database;
    final recentSalesRows = await db.rawQuery('''
      SELECT o.*, c.name AS customer_name,
             COALESCE((SELECT SUM(p.amount) FROM sales_payments p WHERE p.sales_order_id = o.id), 0.0) AS paid_amount,
             COALESCE((SELECT SUM(r.grand_total) FROM sales_returns r WHERE r.sales_order_id = o.id), 0.0) AS returned_amount
      FROM sales_orders o
      JOIN contacts c ON c.id = o.customer_id
      ORDER BY o.order_date DESC, o.id DESC
      LIMIT 5
    ''');
    final recentPurchaseRows = await db.rawQuery('''
      SELECT o.*, c.name AS supplier_name,
             COALESCE((SELECT SUM(p.amount) FROM purchase_payments p WHERE p.purchase_order_id = o.id), 0.0) AS paid_amount,
             COALESCE((SELECT SUM(r.grand_total) FROM purchase_returns r WHERE r.purchase_order_id = o.id), 0.0) AS returned_amount
      FROM purchase_orders o
      JOIN contacts c ON c.id = o.supplier_id
      ORDER BY o.order_date DESC, o.id DESC
      LIMIT 5
    ''');

    return DashboardSnapshot(
      netSales: sales.netSales,
      totalPurchases: purchases.netPurchases,
      totalCollected: sales.collectedTotal,
      totalReceivables: sales.receivablesTotal,
      totalPayables: purchases.payablesTotal,
      lowStockCount: inv.lowStockCount + inv.outOfStockCount,
      recentSales: recentSalesRows.map(SalesOrder.fromMap).toList(),
      recentPurchases: recentPurchaseRows.map(PurchaseOrder.fromMap).toList(),
    );
  }
}
