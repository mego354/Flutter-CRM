import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/data_table_card.dart';
import '../../widgets/filter_drawer.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import 'inventory_models.dart';
import 'inventory_service.dart';
import 'memo_form_screen.dart';
import 'product_form_screen.dart';

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => InventoryScreenState();
}

class InventoryScreenState extends State<InventoryScreen> {
  final InventoryService _service = InventoryService();
  final TextEditingController _searchCtrl = TextEditingController();

  int _tabIndex = 0; // 0 = Stock, 1 = Products, 2 = Memos
  String? _stockStatusFilter;
  List<Product> _products = [];
  List<InventoryMemo> _memos = [];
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
    final products = await _service.listProductsWithStock(
      search: _searchCtrl.text,
      stockStatusFilter: _tabIndex == 0 ? _stockStatusFilter : null,
      includeInactive: _tabIndex == 1,
    );
    final memos = await _service.listMemos();
    if (!mounted) return;
    setState(() {
      _products = products;
      _memos = memos;
      _loading = false;
    });
  }

  Future<void> openCreateProduct({Product? product}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ProductFormScreen(product: product)),
    );
    if (saved == true) await reload();
  }

  Future<void> openCreateMemo() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const MemoFormScreen()),
    );
    if (saved == true) await reload();
  }

  Future<void> _reverseMemo(InventoryMemo memo) async {
    final ok = await showConfirmDialog(
      context,
      title: 'عكس الإذن المخزني',
      message: 'هل تريد عكس الإذن "${memo.memoNumber}" وإرجاع الأرصدة؟',
      confirmLabel: 'عكس الإذن',
    );
    if (!ok) return;
    try {
      await _service.reverseManualMemo(memo.id!);
      if (!mounted) return;
      AppToast.success(context, 'تم عكس الإذن وتحديث المخزون بنجاح');
      await reload();
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _showMemoDetail(InventoryMemo memo) async {
    final items = await _service.getMemoItems(memo.id!);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 6,
                  decoration: BoxDecoration(
                    color: AppColors.slate200,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      memo.memoNumber,
                      style: AppTheme.monoStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: AppColors.brand700,
                      ),
                    ),
                  ),
                  StatusBadge(
                    label: memo.typeLabelAr,
                    tone: memo.memoType == 'inward'
                        ? BadgeTone.success
                        : BadgeTone.warning,
                  ),
                  const SizedBox(width: 6),
                  StatusBadge(
                    label: memo.isReversed ? 'معكوس' : 'مطبق',
                    tone: memo.isReversed ? BadgeTone.danger : BadgeTone.info,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${memo.statement} • ${memo.memoDate} (${memo.sourceLabelAr})',
                style:
                    const TextStyle(fontSize: 12, color: AppColors.slate600),
              ),
              const SizedBox(height: 10),
              const Divider(),
              for (final item in items)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.productName,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  subtitle: Text(item.productSku,
                      style: AppTheme.monoStyle(
                          fontSize: 11, color: AppColors.slate500)),
                  trailing: Text(
                    '${formatQty(item.quantity)} × ${formatMoney(item.unitCost)}',
                    style: AppTheme.monoStyle(fontSize: 12),
                  ),
                ),
              if (memo.isManual && !memo.isReversed) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.deleteRed,
                      side: const BorderSide(color: AppColors.dangerBorder),
                    ),
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _reverseMemo(memo);
                    },
                    icon: const Icon(Icons.undo, size: 18),
                    label: const Text('عكس الإذن المخزني'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  BadgeTone _stockTone(String status) {
    switch (status) {
      case 'out':
        return BadgeTone.danger;
      case 'low':
        return BadgeTone.warning;
      default:
        return BadgeTone.success;
    }
  }

  @override
  Widget build(BuildContext context) {
    final activeProducts = _products.where((p) => p.isActive).toList();
    final totalUnits =
        activeProducts.fold<double>(0, (s, p) => s + p.qtyOnHand);
    final lowCount =
        activeProducts.where((p) => p.stockStatus != 'in_stock').length;
    final totalCostVal =
        activeProducts.fold<double>(0, (s, p) => s + p.totalCostValue);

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
                  'المخزون والمنتجات',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.slate900,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: openCreateMemo,
                icon: const Icon(Icons.swap_vert, size: 18),
                label: const Text('إذن'),
              ),
              const SizedBox(width: 6),
              ElevatedButton.icon(
                onPressed: () => openCreateProduct(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('صنف'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          KpiGrid(
            items: [
              KpiCardData(
                label: 'عدد الأصناف',
                value: '${activeProducts.length}',
                icon: Icons.category_outlined,
                iconBg: AppColors.brand50,
                iconColor: AppColors.brand600,
              ),
              KpiCardData(
                label: 'إجمالي الوحدات',
                value: formatQty(totalUnits),
                icon: Icons.inventory_2_outlined,
                iconBg: AppColors.infoBg,
                iconColor: AppColors.infoText,
              ),
              KpiCardData(
                label: 'منخفض / نافد',
                value: '$lowCount',
                icon: Icons.warning_amber_rounded,
                iconBg: AppColors.warningBg,
                iconColor: AppColors.warningText,
                valueColor:
                    lowCount > 0 ? AppColors.dangerText : AppColors.slate900,
              ),
              KpiCardData(
                label: 'قيمة المخزون (تكلفة)',
                value: formatMoney(totalCostVal),
                icon: Icons.monetization_on_outlined,
                iconBg: AppColors.purpleBg,
                iconColor: AppColors.purpleText,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              children: [
                _SegmentTab(
                  label: 'أرصدة المخزون',
                  active: _tabIndex == 0,
                  onTap: () {
                    setState(() => _tabIndex = 0);
                    reload();
                  },
                ),
                _SegmentTab(
                  label: 'المنتجات',
                  active: _tabIndex == 1,
                  onTap: () {
                    setState(() => _tabIndex = 1);
                    reload();
                  },
                ),
                _SegmentTab(
                  label: 'الأذون المخزنية',
                  active: _tabIndex == 2,
                  onTap: () {
                    setState(() => _tabIndex = 2);
                    reload();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_tabIndex != 2)
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 10),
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
                        hintText: 'ابحث باسم الصنف أو SKU...',
                        prefixIcon: Icon(Icons.search,
                            size: 20, color: AppColors.slate400),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (_tabIndex == 0) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final res = await showFilterDrawer(
                          context,
                          initialDateRange:
                              DateRangeValue.fromPreset(DatePreset.allTime),
                          showDatePresets: false,
                          optionGroupTitle: 'حالة المخزون',
                          options: const {
                            'in_stock': 'متوفر',
                            'low': 'رصيد منخفض',
                            'out': 'نفد المخزون',
                          },
                          initialOption: _stockStatusFilter,
                        );
                        if (res != null) {
                          setState(
                              () => _stockStatusFilter = res.selectedOption);
                          reload();
                        }
                      },
                      icon: const Icon(Icons.filter_list, size: 18),
                      label: const Text('تصفية'),
                    ),
                  ],
                ],
              ),
            ),
          if (_tabIndex == 0 && _stockStatusFilter != null)
            ActiveFilterChipsBar(
              chips: [
                FilterChipItem(
                  label: 'الحالة: $_stockStatusFilter',
                  onRemove: () {
                    setState(() => _stockStatusFilter = null);
                    reload();
                  },
                ),
              ],
              onResetAll: () {
                setState(() => _stockStatusFilter = null);
                reload();
              },
            ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_tabIndex == 0)
            _products.isEmpty
                ? const EmptyStateWidget(
                    icon: Icons.inventory_2_outlined,
                    title: 'لا توجد أرصدة مخزون مطابقة',
                  )
                : DataTableCard(
                    minWidth: 760,
                    columns: const [
                      'SKU',
                      'الصنف',
                      'المتاح',
                      'متوسط التكلفة',
                      'سعر البيع',
                      'القيمة',
                      'الحالة',
                    ],
                    rows: [
                      for (final p in _products)
                        DataRow(
                          cells: [
                            DataCell(Text(p.sku,
                                style: AppTheme.monoStyle(
                                    fontSize: 12, color: AppColors.brand700))),
                            DataCell(Text(p.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700))),
                            DataCell(Text(formatQty(p.qtyOnHand),
                                style: AppTheme.monoStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800))),
                            DataCell(Text(formatMoney(p.productCost),
                                style: AppTheme.monoStyle(fontSize: 12))),
                            DataCell(Text(formatMoney(p.retailPrice),
                                style: AppTheme.monoStyle(fontSize: 12))),
                            DataCell(Text(formatMoney(p.totalCostValue),
                                style: AppTheme.monoStyle(
                                    fontSize: 12, color: AppColors.brand700))),
                            DataCell(StatusBadge(
                              label: p.stockStatusLabelAr,
                              tone: _stockTone(p.stockStatus),
                            )),
                          ],
                        ),
                    ],
                  )
          else if (_tabIndex == 1)
            _products.isEmpty
                ? EmptyStateWidget(
                    icon: Icons.medication_outlined,
                    title: 'لا توجد أصناف بعد',
                    action: ElevatedButton.icon(
                      onPressed: () => openCreateProduct(),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إضافة صنف'),
                    ),
                  )
                : DataTableCard(
                    minWidth: 760,
                    columns: const [
                      'SKU',
                      'الصنف',
                      'التصنيف',
                      'الوحدة',
                      'سعر البيع',
                      'الحالة',
                      '',
                    ],
                    rows: [
                      for (final p in _products)
                        DataRow(
                          cells: [
                            DataCell(Text(p.sku,
                                style: AppTheme.monoStyle(
                                    fontSize: 12, color: AppColors.brand700))),
                            DataCell(Text(p.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700))),
                            DataCell(Text(p.categoryName)),
                            DataCell(Text(p.unit)),
                            DataCell(Text(formatMoney(p.retailPrice),
                                style: AppTheme.monoStyle(fontSize: 12))),
                            DataCell(StatusBadge(
                              label: p.isActive ? 'نشط' : 'مؤرشف',
                              tone: p.isActive
                                  ? BadgeTone.success
                                  : BadgeTone.neutral,
                            )),
                            DataCell(IconButton(
                              icon: const Icon(Icons.more_vert, size: 18),
                              onPressed: () => showRowActionSheet(
                                context,
                                title: p.name,
                                actions: [
                                  RowActionItem(
                                    label: 'تعديل الصنف',
                                    icon: Icons.edit_outlined,
                                    onTap: () => openCreateProduct(product: p),
                                  ),
                                  RowActionItem(
                                    label: p.isActive ? 'أرشفة' : 'تفعيل',
                                    icon: p.isActive
                                        ? Icons.archive_outlined
                                        : Icons.unarchive_outlined,
                                    onTap: () async {
                                      await _service.toggleProductActive(
                                          p.id!, !p.isActive);
                                      reload();
                                    },
                                  ),
                                ],
                              ),
                            )),
                          ],
                        ),
                    ],
                  )
          else
            _memos.isEmpty
                ? EmptyStateWidget(
                    icon: Icons.swap_vert,
                    title: 'لا توجد أذون مخزنية',
                    action: ElevatedButton.icon(
                      onPressed: openCreateMemo,
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('إذن مخزني جديد'),
                    ),
                  )
                : DataTableCard(
                    minWidth: 760,
                    columns: const [
                      'رقم الإذن',
                      'النوع',
                      'التاريخ',
                      'البيان',
                      'المصدر',
                      'الحالة',
                      '',
                    ],
                    rows: [
                      for (final m in _memos)
                        DataRow(
                          onSelectChanged: (_) => _showMemoDetail(m),
                          cells: [
                            DataCell(Text(m.memoNumber,
                                style: AppTheme.monoStyle(
                                    fontSize: 12, color: AppColors.brand700))),
                            DataCell(StatusBadge(
                              label: m.typeLabelAr,
                              tone: m.memoType == 'inward'
                                  ? BadgeTone.success
                                  : BadgeTone.warning,
                            )),
                            DataCell(Text(m.memoDate,
                                style: AppTheme.monoStyle(fontSize: 12))),
                            DataCell(Text(m.statement)),
                            DataCell(Text(m.sourceLabelAr)),
                            DataCell(StatusBadge(
                              label: m.isReversed ? 'معكوس' : 'مطبق',
                              tone: m.isReversed
                                  ? BadgeTone.danger
                                  : BadgeTone.info,
                            )),
                            DataCell(IconButton(
                              icon: const Icon(Icons.more_vert, size: 18),
                              onPressed: () => showRowActionSheet(
                                context,
                                title: m.memoNumber,
                                actions: [
                                  RowActionItem(
                                    label: 'عرض التفاصيل',
                                    icon: Icons.visibility_outlined,
                                    onTap: () => _showMemoDetail(m),
                                  ),
                                  if (m.isManual && !m.isReversed)
                                    RowActionItem(
                                      label: 'عكس الإذن',
                                      icon: Icons.undo,
                                      isDanger: true,
                                      onTap: () => _reverseMemo(m),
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

class _SegmentTab extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SegmentTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: active ? AppColors.brand50 : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: active ? Border.all(color: AppColors.brand200) : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? AppColors.brand700 : AppColors.slate600,
            ),
          ),
        ),
      ),
    );
  }
}
