import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import '../purchases/purchase_detail_screen.dart';
import '../reports/reports_service.dart';
import '../sales/sales_detail_screen.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback onOpenInventory;
  final VoidCallback onOpenSales;
  final VoidCallback onOpenPurchases;

  const DashboardScreen({
    super.key,
    required this.onOpenInventory,
    required this.onOpenSales,
    required this.onOpenPurchases,
  });

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  final ReportsService _reportsService = ReportsService();
  DateRangeValue _range = DateRangeValue.fromPreset(DatePreset.thisMonth);
  DashboardSnapshot? _snapshot;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() => _loading = true);
    final snap = await _reportsService.getDashboardSnapshot(_range);
    if (!mounted) return;
    setState(() {
      _snapshot = snap;
      _loading = false;
    });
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

    return RefreshIndicator(
      color: AppColors.brand500,
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          const Text(
            'لوحة التحكم الرئيسية',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: AppColors.slate900,
            ),
          ),
          const SizedBox(height: 8),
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
                        setState(() => _range = DateRangeValue.fromPreset(p));
                        reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_loading || _snapshot == null)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            KpiGrid(
              items: [
                KpiCardData(
                  label: 'صافي المبيعات',
                  value: formatMoney(_snapshot!.netSales),
                  icon: Icons.trending_up,
                  iconBg: AppColors.brand50,
                  iconColor: AppColors.brand600,
                  onTap: widget.onOpenSales,
                ),
                KpiCardData(
                  label: 'التحصيلات',
                  value: formatMoney(_snapshot!.totalCollected),
                  icon: Icons.payments_outlined,
                  iconBg: AppColors.successBg,
                  iconColor: AppColors.successText,
                  onTap: widget.onOpenSales,
                ),
                KpiCardData(
                  label: 'صافي المشتريات',
                  value: formatMoney(_snapshot!.totalPurchases),
                  icon: Icons.shopping_cart_outlined,
                  iconBg: AppColors.infoBg,
                  iconColor: AppColors.infoText,
                  onTap: widget.onOpenPurchases,
                ),
                KpiCardData(
                  label: 'مديونيات العملاء',
                  value: formatMoney(_snapshot!.totalReceivables),
                  icon: Icons.account_balance_wallet_outlined,
                  iconBg: AppColors.warningBg,
                  iconColor: AppColors.warningText,
                ),
                KpiCardData(
                  label: 'مستحقات الموردين',
                  value: formatMoney(_snapshot!.totalPayables),
                  icon: Icons.local_shipping_outlined,
                  iconBg: AppColors.purpleBg,
                  iconColor: AppColors.purpleText,
                ),
                KpiCardData(
                  label: 'نواقص المخزون',
                  value: '${_snapshot!.lowStockCount}',
                  icon: Icons.warning_amber_rounded,
                  iconBg: AppColors.dangerBg,
                  iconColor: AppColors.dangerText,
                  valueColor: _snapshot!.lowStockCount > 0
                      ? AppColors.dangerText
                      : AppColors.slate900,
                  onTap: widget.onOpenInventory,
                ),
              ],
            ),
            const SizedBox(height: 16),
            _SectionHeader(
              title: 'أحدث فواتير المبيعات',
              actionLabel: 'عرض الكل',
              onAction: widget.onOpenSales,
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.slate200),
              ),
              child: _snapshot!.recentSales.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(
                        child: Text('لا توجد فواتير مبيعات بعد',
                            style: TextStyle(color: AppColors.slate400)),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _snapshot!.recentSales.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, idx) {
                        final o = _snapshot!.recentSales[idx];
                        return ListTile(
                          onTap: () async {
                            await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) =>
                                  SalesDetailScreen(orderId: o.id!),
                            ));
                            reload();
                          },
                          title: Row(
                            children: [
                              Text(o.orderNumber,
                                  style: AppTheme.monoStyle(
                                      fontSize: 12,
                                      color: AppColors.brand700)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  o.customerName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(o.orderDate,
                              style: AppTheme.monoStyle(
                                  fontSize: 11, color: AppColors.slate500)),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(formatMoney(o.grandTotal),
                                  style: AppTheme.monoStyle(fontSize: 12)),
                              const SizedBox(height: 2),
                              StatusBadge(
                                label: o.paymentStatusLabelAr,
                                tone: o.derivedPaymentStatus == 'paid'
                                    ? BadgeTone.success
                                    : o.derivedPaymentStatus == 'partial'
                                        ? BadgeTone.warning
                                        : BadgeTone.neutral,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 16),
            _SectionHeader(
              title: 'أحدث فواتير المشتريات',
              actionLabel: 'عرض الكل',
              onAction: widget.onOpenPurchases,
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.slate200),
              ),
              child: _snapshot!.recentPurchases.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(
                        child: Text('لا توجد فواتير مشتريات بعد',
                            style: TextStyle(color: AppColors.slate400)),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _snapshot!.recentPurchases.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (_, idx) {
                        final o = _snapshot!.recentPurchases[idx];
                        return ListTile(
                          onTap: () async {
                            await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) =>
                                  PurchaseDetailScreen(orderId: o.id!),
                            ));
                            reload();
                          },
                          title: Row(
                            children: [
                              Text(o.orderNumber,
                                  style: AppTheme.monoStyle(
                                      fontSize: 12,
                                      color: AppColors.brand700)),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  o.supplierName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(o.orderDate,
                              style: AppTheme.monoStyle(
                                  fontSize: 11, color: AppColors.slate500)),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(formatMoney(o.grandTotal),
                                  style: AppTheme.monoStyle(fontSize: 12)),
                              const SizedBox(height: 2),
                              StatusBadge(
                                label: o.paymentStatusLabelAr,
                                tone: o.derivedPaymentStatus == 'paid'
                                    ? BadgeTone.success
                                    : o.derivedPaymentStatus == 'partial'
                                        ? BadgeTone.warning
                                        : BadgeTone.neutral,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String actionLabel;
  final VoidCallback onAction;

  const _SectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.slate900,
            ),
          ),
        ),
        TextButton(
          onPressed: onAction,
          child: Text(
            actionLabel,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.brand600,
            ),
          ),
        ),
      ],
    );
  }
}
