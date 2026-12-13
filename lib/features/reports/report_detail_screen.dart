import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/data_table_card.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import 'reports_service.dart';

enum ReportType { sales, purchases, inventory, balances }

class ReportDetailScreen extends StatefulWidget {
  final ReportType reportType;

  const ReportDetailScreen({super.key, required this.reportType});

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  final ReportsService _service = ReportsService();
  DateRangeValue _range = DateRangeValue.fromPreset(DatePreset.thisMonth);
  bool _loading = true;

  SalesReportSummary? _sales;
  PurchasesReportSummary? _purchases;
  InventoryReportSummary? _inventory;
  BalancesReportSummary? _balances;

  String get _title {
    switch (widget.reportType) {
      case ReportType.sales:
        return 'تقرير ملخص المبيعات';
      case ReportType.purchases:
        return 'تقرير ملخص المشتريات';
      case ReportType.inventory:
        return 'تقرير ملخص المخزون';
      case ReportType.balances:
        return 'تقرير أرصدة العملاء والموردين';
    }
  }

  bool get _usesDateRange =>
      widget.reportType == ReportType.sales ||
      widget.reportType == ReportType.purchases;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    switch (widget.reportType) {
      case ReportType.sales:
        _sales = await _service.getSalesSummary(_range);
      case ReportType.purchases:
        _purchases = await _service.getPurchasesSummary(_range);
      case ReportType.inventory:
        _inventory = await _service.getInventorySummary();
      case ReportType.balances:
        _balances = await _service.getBalancesSummary();
    }
    if (!mounted) return;
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final presets = [
      DatePreset.today,
      DatePreset.thisWeek,
      DatePreset.thisMonth,
      DatePreset.lastMonth,
      DatePreset.allTime,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.brand500,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (_usesDateRange) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final p in presets)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: ChoiceChip(
                          label: Text(p.labelAr),
                          selected: _range.preset == p,
                          selectedColor: AppColors.brand50,
                          side: BorderSide(
                            color: _range.preset == p
                                ? AppColors.brand500
                                : AppColors.slate200,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _range.preset == p
                                ? AppColors.brand700
                                : AppColors.slate700,
                          ),
                          onSelected: (_) {
                            setState(
                                () => _range = DateRangeValue.fromPreset(p));
                            _load();
                          },
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              switch (widget.reportType) {
                ReportType.sales => _buildSalesBody(_sales!),
                ReportType.purchases => _buildPurchasesBody(_purchases!),
                ReportType.inventory => _buildInventoryBody(_inventory!),
                ReportType.balances => _buildBalancesBody(_balances!),
              },
          ],
        ),
      ),
    );
  }

  Widget _buildSalesBody(SalesReportSummary s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KpiGrid(
          items: [
            KpiCardData(
              label: 'إجمالي المبيعات',
              value: formatMoney(s.grossSales),
              subtitle: '${s.ordersCount} فاتورة',
              icon: Icons.receipt_long_outlined,
            ),
            KpiCardData(
              label: 'المرتجعات',
              value: formatMoney(s.returnsTotal),
              icon: Icons.undo,
              iconBg: AppColors.warningBg,
              iconColor: AppColors.warningText,
            ),
            KpiCardData(
              label: 'صافي المبيعات',
              value: formatMoney(s.netSales),
              icon: Icons.trending_up,
              iconBg: AppColors.infoBg,
              iconColor: AppColors.infoText,
            ),
            KpiCardData(
              label: 'إجمالي المحصل',
              value: formatMoney(s.collectedTotal),
              icon: Icons.payments_outlined,
              iconBg: AppColors.successBg,
              iconColor: AppColors.successText,
            ),
            KpiCardData(
              label: 'إجمالي المديونيات',
              value: formatMoney(s.receivablesTotal),
              icon: Icons.account_balance_wallet_outlined,
              iconBg: AppColors.dangerBg,
              iconColor: AppColors.dangerText,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'الأصناف الأكثر مبيعاً',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (s.topProducts.isEmpty)
          const EmptyStateWidget(
            icon: Icons.bar_chart,
            title: 'لا توجد مبيعات في هذه الفترة',
          )
        else
          DataTableCard(
            minWidth: 500,
            columns: const ['SKU', 'الصنف', 'الكمية المباعة', 'الإجمالي'],
            rows: [
              for (final p in s.topProducts)
                DataRow(cells: [
                  DataCell(Text(p.sku,
                      style: AppTheme.monoStyle(
                          fontSize: 12, color: AppColors.brand700))),
                  DataCell(Text(p.name,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
                  DataCell(Text(formatQty(p.qty),
                      style: AppTheme.monoStyle(fontSize: 12))),
                  DataCell(Text(formatMoney(p.total),
                      style: AppTheme.monoStyle(
                          fontSize: 12, color: AppColors.brand700))),
                ]),
            ],
          ),
      ],
    );
  }

  Widget _buildPurchasesBody(PurchasesReportSummary p) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KpiGrid(
          items: [
            KpiCardData(
              label: 'إجمالي المشتريات',
              value: formatMoney(p.grossPurchases),
              subtitle: '${p.ordersCount} فاتورة',
              icon: Icons.shopping_cart_outlined,
            ),
            KpiCardData(
              label: 'مرتجعات المشتريات',
              value: formatMoney(p.returnsTotal),
              icon: Icons.undo,
              iconBg: AppColors.warningBg,
              iconColor: AppColors.warningText,
            ),
            KpiCardData(
              label: 'صافي المشتريات',
              value: formatMoney(p.netPurchases),
              icon: Icons.shopping_bag_outlined,
              iconBg: AppColors.infoBg,
              iconColor: AppColors.infoText,
            ),
            KpiCardData(
              label: 'المسدد للموردين',
              value: formatMoney(p.paidTotal),
              icon: Icons.payments_outlined,
              iconBg: AppColors.successBg,
              iconColor: AppColors.successText,
            ),
            KpiCardData(
              label: 'إجمالي مستحقات الموردين',
              value: formatMoney(p.payablesTotal),
              icon: Icons.account_balance_wallet_outlined,
              iconBg: AppColors.dangerBg,
              iconColor: AppColors.dangerText,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'أكبر الموردين',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (p.topSuppliers.isEmpty)
          const EmptyStateWidget(
            icon: Icons.local_shipping_outlined,
            title: 'لا توجد مشتريات في هذه الفترة',
          )
        else
          DataTableCard(
            minWidth: 460,
            columns: const ['المورد', 'عدد الفواتير', 'الإجمالي'],
            rows: [
              for (final s in p.topSuppliers)
                DataRow(cells: [
                  DataCell(Text(s.name,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
                  DataCell(Text('${s.ordersCount}',
                      style: AppTheme.monoStyle(fontSize: 12))),
                  DataCell(Text(formatMoney(s.total),
                      style: AppTheme.monoStyle(
                          fontSize: 12, color: AppColors.brand700))),
                ]),
            ],
          ),
      ],
    );
  }

  Widget _buildInventoryBody(InventoryReportSummary inv) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KpiGrid(
          items: [
            KpiCardData(
              label: 'الأصناف النشطة',
              value: '${inv.totalSkus}',
              subtitle: '${formatQty(inv.totalUnits)} وحدة',
              icon: Icons.inventory_2_outlined,
            ),
            KpiCardData(
              label: 'منخفض / نافد',
              value: '${inv.lowStockCount + inv.outOfStockCount}',
              subtitle:
                  'منخفض: ${inv.lowStockCount} • نافد: ${inv.outOfStockCount}',
              icon: Icons.warning_amber_rounded,
              iconBg: AppColors.warningBg,
              iconColor: AppColors.warningText,
            ),
            KpiCardData(
              label: 'القيمة بالتكلفة (WAC)',
              value: formatMoney(inv.totalCostValue),
              icon: Icons.monetization_on_outlined,
              iconBg: AppColors.purpleBg,
              iconColor: AppColors.purpleText,
            ),
            KpiCardData(
              label: 'القيمة بسعر البيع',
              value: formatMoney(inv.totalRetailValue),
              subtitle: 'الهامش المتوقع: ${formatMoney(inv.potentialMargin)}',
              icon: Icons.sell_outlined,
              iconBg: AppColors.successBg,
              iconColor: AppColors.successText,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'النواقص والأصناف المنخفضة',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (inv.alertProducts.isEmpty)
          const EmptyStateWidget(
            icon: Icons.check_circle_outline,
            title: 'جميع الأصناف فوق حد التنبيه',
          )
        else
          DataTableCard(
            minWidth: 520,
            columns: const ['SKU', 'الصنف', 'المتاح', 'حد التنبيه', 'الحالة'],
            rows: [
              for (final p in inv.alertProducts)
                DataRow(cells: [
                  DataCell(Text(p.sku,
                      style: AppTheme.monoStyle(
                          fontSize: 12, color: AppColors.brand700))),
                  DataCell(Text(p.name,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
                  DataCell(Text(formatQty(p.qtyOnHand),
                      style: AppTheme.monoStyle(
                          fontSize: 12, color: AppColors.dangerText))),
                  DataCell(Text(formatQty(p.lowStockThreshold),
                      style: AppTheme.monoStyle(fontSize: 12))),
                  DataCell(StatusBadge(
                    label: p.stockStatusLabelAr,
                    tone: p.stockStatus == 'out'
                        ? BadgeTone.danger
                        : BadgeTone.warning,
                  )),
                ]),
            ],
          ),
      ],
    );
  }

  Widget _buildBalancesBody(BalancesReportSummary b) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KpiGrid(
          items: [
            KpiCardData(
              label: 'إجمالي مديونيات العملاء',
              value: formatMoney(b.totalReceivables),
              subtitle: '${b.customers.length} عميل',
              icon: Icons.account_balance_wallet_outlined,
            ),
            KpiCardData(
              label: 'إجمالي مستحقات الموردين',
              value: formatMoney(b.totalPayables),
              subtitle: '${b.suppliers.length} مورد',
              icon: Icons.payments_outlined,
              iconBg: AppColors.warningBg,
              iconColor: AppColors.warningText,
            ),
            KpiCardData(
              label: 'تجاوز الحد الائتماني',
              value: '${b.overCreditCount}',
              icon: Icons.warning_amber_rounded,
              iconBg: AppColors.dangerBg,
              iconColor: AppColors.dangerText,
              valueColor: b.overCreditCount > 0
                  ? AppColors.dangerText
                  : AppColors.slate900,
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'أرصدة العملاء (لنا)',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (b.customers.isEmpty)
          const EmptyStateWidget(
            icon: Icons.check_circle_outline,
            title: 'لا توجد مديونيات عملاء حالياً',
          )
        else
          DataTableCard(
            minWidth: 520,
            columns: const ['العميل', 'الرصيد المستحق', 'الحد الائتماني', 'الحالة'],
            rows: [
              for (final c in b.customers)
                DataRow(cells: [
                  DataCell(Text(c.name,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
                  DataCell(Text(formatMoney(c.receivableBalance),
                      style: AppTheme.monoStyle(
                        fontSize: 12,
                        color: c.isOverCreditLimit
                            ? AppColors.dangerText
                            : AppColors.brand700,
                      ))),
                  DataCell(Text(
                    c.creditLimit > 0 ? formatMoney(c.creditLimit) : '-',
                    style: AppTheme.monoStyle(fontSize: 12),
                  )),
                  DataCell(c.isOverCreditLimit
                      ? const StatusBadge(
                          label: 'تجاوز الحد', tone: BadgeTone.danger)
                      : const StatusBadge(
                          label: 'ضمن الحد', tone: BadgeTone.success)),
                ]),
            ],
          ),
        const SizedBox(height: 14),
        const Text(
          'أرصدة الموردين (علينا)',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (b.suppliers.isEmpty)
          const EmptyStateWidget(
            icon: Icons.check_circle_outline,
            title: 'لا توجد مستحقات موردين حالياً',
          )
        else
          DataTableCard(
            minWidth: 440,
            columns: const ['المورد', 'المستحق للمورد'],
            rows: [
              for (final s in b.suppliers)
                DataRow(cells: [
                  DataCell(Text(s.name,
                      style: const TextStyle(fontWeight: FontWeight.w700))),
                  DataCell(Text(formatMoney(s.payableBalance),
                      style: AppTheme.monoStyle(
                          fontSize: 12, color: AppColors.warningText))),
                ]),
            ],
          ),
      ],
    );
  }
}
