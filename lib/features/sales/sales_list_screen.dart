import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/data_table_card.dart';
import '../../widgets/filter_drawer.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import 'sales_detail_screen.dart';
import 'sales_form_screen.dart';
import 'sales_models.dart';
import 'sales_service.dart';

class SalesListScreen extends StatefulWidget {
  const SalesListScreen({super.key});

  @override
  State<SalesListScreen> createState() => SalesListScreenState();
}

class SalesListScreenState extends State<SalesListScreen> {
  final SalesService _service = SalesService();
  final TextEditingController _searchCtrl = TextEditingController();

  DateRangeValue _dateRange = DateRangeValue.fromPreset(DatePreset.allTime);
  String? _paymentStatusFilter;
  List<SalesOrder> _orders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    setState(() => _loading = true);
    final orders = await _service.listOrders(
      search: _searchCtrl.text,
      dateRange: _dateRange,
      paymentStatusFilter: _paymentStatusFilter,
    );
    if (!mounted) return;
    setState(() {
      _orders = orders;
      _loading = false;
    });
  }

  Future<void> openCreateOrder() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const SalesFormScreen()),
    );
    if (saved == true) await reload();
  }

  Future<void> _openDetail(SalesOrder order) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SalesDetailScreen(orderId: order.id!)),
    );
    await reload();
  }

  BadgeTone _payTone(String st) {
    switch (st) {
      case 'paid':
        return BadgeTone.success;
      case 'partial':
        return BadgeTone.warning;
      case 'cancelled':
        return BadgeTone.danger;
      default:
        return BadgeTone.neutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _orders.where((o) => !o.isCancelled).toList();
    final totalValue = active.fold<double>(0, (s, o) => s + o.grandTotal);
    final totalPaid = active.fold<double>(0, (s, o) => s + o.paidAmount);
    final totalRemaining =
        active.fold<double>(0, (s, o) => s + o.remainingBalance);

    final chips = <FilterChipItem>[
      if (_dateRange.preset != DatePreset.allTime)
        FilterChipItem(
          label: 'الفترة: ${_dateRange.displayLabel}',
          onRemove: () {
            setState(() =>
                _dateRange = DateRangeValue.fromPreset(DatePreset.allTime));
            reload();
          },
        ),
      if (_paymentStatusFilter != null)
        FilterChipItem(
          label: 'الدفع: $_paymentStatusFilter',
          onRemove: () {
            setState(() => _paymentStatusFilter = null);
            reload();
          },
        ),
    ];

    return RefreshIndicator(
      color: AppColors.brand500,
      onRefresh: reload,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'فواتير المبيعات',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppColors.slate900),
                ),
              ),
              ElevatedButton.icon(
                onPressed: openCreateOrder,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('فاتورة جديدة'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          KpiGrid(
            items: [
              KpiCardData(
                label: 'عدد الفواتير',
                value: '${active.length}',
                icon: Icons.receipt_long_outlined,
              ),
              KpiCardData(
                label: 'إجمالي المبيعات',
                value: formatMoney(totalValue),
                icon: Icons.trending_up,
                iconBg: AppColors.infoBg,
                iconColor: AppColors.infoText,
              ),
              KpiCardData(
                label: 'إجمالي المحصل',
                value: formatMoney(totalPaid),
                icon: Icons.payments_outlined,
                iconBg: AppColors.successBg,
                iconColor: AppColors.successText,
              ),
              KpiCardData(
                label: 'المتبقي للتحصيل',
                value: formatMoney(totalRemaining),
                icon: Icons.account_balance_wallet_outlined,
                iconBg: AppColors.warningBg,
                iconColor: AppColors.warningText,
                valueColor: totalRemaining > 0
                    ? AppColors.dangerText
                    : AppColors.slate900,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => reload(),
                    decoration: const InputDecoration(
                      hintText: 'ابحث برقم الفاتورة أو اسم العميل...',
                      prefixIcon: Icon(Icons.search,
                          size: 20, color: AppColors.slate400),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final res = await showFilterDrawer(
                      context,
                      initialDateRange: _dateRange,
                      optionGroupTitle: 'حالة الدفع',
                      options: const {
                        'paid': 'مدفوع',
                        'partial': 'جزئي',
                        'unpaid': 'غير مدفوع',
                        'cancelled': 'ملغى',
                      },
                      initialOption: _paymentStatusFilter,
                    );
                    if (res != null) {
                      setState(() {
                        _dateRange = res.dateRange;
                        _paymentStatusFilter = res.selectedOption;
                      });
                      reload();
                    }
                  },
                  icon: const Icon(Icons.filter_list, size: 18),
                  label: const Text('تصفية'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ActiveFilterChipsBar(
            chips: chips,
            onResetAll: () {
              setState(() {
                _dateRange = DateRangeValue.fromPreset(DatePreset.allTime);
                _paymentStatusFilter = null;
              });
              reload();
            },
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_orders.isEmpty)
            EmptyStateWidget(
              icon: Icons.receipt_long_outlined,
              title: 'لا توجد فواتير مبيعات',
              action: ElevatedButton.icon(
                onPressed: openCreateOrder,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('إنشاء فاتورة مبيعات'),
              ),
            )
          else
            DataTableCard(
              minWidth: 780,
              columns: const [
                'رقم الفاتورة',
                'العميل',
                'التاريخ',
                'الإجمالي',
                'المتبقي',
                'حالة الدفع',
                '',
              ],
              rows: [
                for (final o in _orders)
                  DataRow(
                    onSelectChanged: (_) => _openDetail(o),
                    cells: [
                      DataCell(Text(o.orderNumber,
                          style: AppTheme.monoStyle(
                              fontSize: 12, color: AppColors.brand700))),
                      DataCell(Text(o.customerName,
                          style: const TextStyle(fontWeight: FontWeight.w700))),
                      DataCell(Text(o.orderDate,
                          style: AppTheme.monoStyle(fontSize: 12))),
                      DataCell(Text(formatMoney(o.grandTotal),
                          style: AppTheme.monoStyle(fontSize: 12))),
                      DataCell(Text(
                        formatMoney(o.remainingBalance),
                        style: AppTheme.monoStyle(
                          fontSize: 12,
                          color: o.remainingBalance > 0
                              ? AppColors.dangerText
                              : AppColors.successText,
                        ),
                      )),
                      DataCell(StatusBadge(
                        label: o.paymentStatusLabelAr,
                        tone: _payTone(o.derivedPaymentStatus),
                      )),
                      DataCell(IconButton(
                        icon: const Icon(Icons.more_vert, size: 18),
                        onPressed: () => showRowActionSheet(
                          context,
                          title: o.orderNumber,
                          actions: [
                            RowActionItem(
                              label: 'عرض التفاصيل / تحصيل / مرتجع',
                              icon: Icons.visibility_outlined,
                              onTap: () => _openDetail(o),
                            ),
                            if (!o.isCancelled)
                              RowActionItem(
                                label: 'تعديل الفاتورة',
                                icon: Icons.edit_outlined,
                                onTap: () async {
                                  final saved =
                                      await Navigator.of(context).push<bool>(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          SalesFormScreen(existingOrder: o),
                                    ),
                                  );
                                  if (saved == true) reload();
                                },
                              ),
                            if (!o.isCancelled)
                              RowActionItem(
                                label: 'إلغاء الفاتورة',
                                icon: Icons.cancel_outlined,
                                isDanger: true,
                                onTap: () async {
                                  final ok = await showConfirmDialog(
                                    context,
                                    title: 'إلغاء الفاتورة',
                                    message: 'إلغاء ${o.orderNumber}؟',
                                    confirmLabel: 'إلغاء الفاتورة',
                                  );
                                  if (!ok) return;
                                  try {
                                    await _service.cancelOrder(o.id!);
                                    if (!context.mounted) return;
                                    AppToast.success(
                                        context, 'تم إلغاء الفاتورة');
                                    reload();
                                  } catch (e) {
                                    if (!context.mounted) return;
                                    AppToast.error(
                                      context,
                                      e
                                          .toString()
                                          .replaceFirst('Exception: ', ''),
                                    );
                                  }
                                },
                              ),
                          ],
                        ),
                      )),
                    ],
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
