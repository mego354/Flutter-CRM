import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/data_table_card.dart';
import '../../widgets/filter_drawer.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import 'contact_detail_screen.dart';
import 'contact_form_screen.dart';
import 'contact_models.dart';
import 'contact_service.dart';

class ContactsListScreen extends StatefulWidget {
  const ContactsListScreen({super.key});

  @override
  State<ContactsListScreen> createState() => ContactsListScreenState();
}

class ContactsListScreenState extends State<ContactsListScreen> {
  final ContactService _service = ContactService();
  final TextEditingController _searchController = TextEditingController();

  List<Contact> _contacts = [];
  bool _loading = true;
  bool _tableMode = false;
  String? _statusFilter;
  String? _roleFilter;

  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> reload() async {
    setState(() => _loading = true);
    final data = await _service.listContacts(
      search: _searchController.text,
      statusFilter: _statusFilter,
      roleFilter: _roleFilter,
    );
    if (!mounted) return;
    setState(() {
      _contacts = data;
      _loading = false;
    });
  }

  Future<void> _openCreate({Contact? contact}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ContactFormScreen(contact: contact)),
    );
    if (saved == true) {
      await reload();
    }
  }

  Future<void> _openDetail(Contact contact) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
          builder: (_) => ContactDetailScreen(contactId: contact.id!)),
    );
    await reload();
  }

  Future<void> _deleteContact(Contact contact) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'حذف جهة الاتصال',
      message: 'هل أنت متأكد من حذف "${contact.name}"؟',
    );
    if (!confirmed) return;
    try {
      await _service.deleteContact(contact.id!);
      if (!mounted) return;
      AppToast.success(context, 'تم حذف جهة الاتصال بنجاح');
      await reload();
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  Future<void> _openFilters() async {
    final res = await showFilterDrawer(
      context,
      initialDateRange: DateRangeValue.fromPreset(DatePreset.allTime),
      showDatePresets: false,
      optionGroupTitle: 'حالة جهة الاتصال',
      options: const {
        'customer': 'عميل فعلي',
        'lead': 'عميل محتمل',
        'inactive': 'غير نشط',
      },
      initialOption: _statusFilter,
    );
    if (res != null) {
      setState(() => _statusFilter = res.selectedOption);
      await reload();
    }
  }

  BadgeTone _statusTone(String status) {
    switch (status) {
      case 'customer':
        return BadgeTone.success;
      case 'lead':
        return BadgeTone.warning;
      default:
        return BadgeTone.neutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _contacts.length;
    final activeCustomers =
        _contacts.where((c) => c.isCustomer && c.status == 'customer').length;
    final leads = _contacts.where((c) => c.status == 'lead').length;
    final suppliers = _contacts.where((c) => c.isSupplier).length;

    final activeChips = <FilterChipItem>[
      if (_statusFilter != null)
        FilterChipItem(
          label: 'الحالة: $_statusFilter',
          onRemove: () {
            setState(() => _statusFilter = null);
            reload();
          },
        ),
      if (_roleFilter != null)
        FilterChipItem(
          label: _roleFilter == 'customer' ? 'العملاء فقط' : 'الموردون فقط',
          onRemove: () {
            setState(() => _roleFilter = null);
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
                  'جهات الاتصال',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: AppColors.brand600,
                  ),
                ),
              ),
              ToggleButtons(
                isSelected: [!_tableMode, _tableMode],
                onPressed: (i) => setState(() => _tableMode = i == 1),
                borderRadius: BorderRadius.circular(8),
                selectedColor: AppColors.brand700,
                fillColor: AppColors.brand100,
                constraints: const BoxConstraints(minHeight: 36, minWidth: 36),
                children: const [
                  Icon(Icons.view_agenda_outlined, size: 18),
                  Icon(Icons.table_rows_outlined, size: 18),
                ],
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _openCreate(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('جديد'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          KpiGrid(
            items: [
              KpiCardData(
                label: 'الإجمالي',
                value: '$total',
                icon: Icons.groups_outlined,
                iconBg: AppColors.brand50,
                iconColor: AppColors.brand600,
                onTap: () {
                  setState(() {
                    _roleFilter = null;
                    _statusFilter = null;
                  });
                  reload();
                },
              ),
              KpiCardData(
                label: 'عملاء فعليون',
                value: '$activeCustomers',
                icon: Icons.verified_user_outlined,
                iconBg: AppColors.successBg,
                iconColor: AppColors.successText,
                onTap: () {
                  setState(() {
                    _roleFilter = 'customer';
                    _statusFilter = 'customer';
                  });
                  reload();
                },
              ),
              KpiCardData(
                label: 'عملاء محتملون',
                value: '$leads',
                icon: Icons.person_search_outlined,
                iconBg: AppColors.warningBg,
                iconColor: AppColors.warningText,
                onTap: () {
                  setState(() => _statusFilter = 'lead');
                  reload();
                },
              ),
              KpiCardData(
                label: 'الموردون',
                value: '$suppliers',
                icon: Icons.local_shipping_outlined,
                iconBg: AppColors.infoBg,
                iconColor: AppColors.infoText,
                onTap: () {
                  setState(() {
                    _roleFilter = 'supplier';
                    _statusFilter = null;
                  });
                  reload();
                },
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
                    controller: _searchController,
                    onChanged: (_) => reload(),
                    decoration: const InputDecoration(
                      hintText: 'ابحث بالاسم أو الكود أو الهاتف...',
                      prefixIcon: Icon(Icons.search,
                          size: 20, color: AppColors.slate400),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _openFilters,
                  icon: const Icon(Icons.filter_list, size: 18),
                  label: const Text('تصفية'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ActiveFilterChipsBar(
            chips: activeChips,
            onResetAll: () {
              setState(() {
                _statusFilter = null;
                _roleFilter = null;
              });
              reload();
            },
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_contacts.isEmpty)
            EmptyStateWidget(
              icon: Icons.contacts_outlined,
              title: 'لا توجد جهات اتصال مطابقة',
              subtitle: 'أضف عميلاً أو مورداً جديداً للبدء في الفواتير',
              action: ElevatedButton.icon(
                onPressed: () => _openCreate(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('إضافة جهة اتصال'),
              ),
            )
          else if (_tableMode)
            DataTableCard(
              minWidth: 780,
              columns: const [
                'الكود',
                'الاسم',
                'العلاقة',
                'الحالة',
                'الهاتف',
                'مديونية العميل',
                'رصيد المورد',
                '',
              ],
              rows: [
                for (final c in _contacts)
                  DataRow(
                    onSelectChanged: (_) => _openDetail(c),
                    cells: [
                      DataCell(Text('#${c.serialNum}',
                          style: AppTheme.monoStyle(
                              fontSize: 12, color: AppColors.brand700))),
                      DataCell(Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(c.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          if (c.isOverCreditLimit) ...[
                            const SizedBox(width: 6),
                            const StatusBadge(
                                label: 'تجاوز الحد', tone: BadgeTone.danger),
                          ],
                        ],
                      )),
                      DataCell(Text(c.relationLabelAr)),
                      DataCell(StatusBadge(
                          label: c.statusLabelAr, tone: _statusTone(c.status))),
                      DataCell(Text(
                        c.mobile.isNotEmpty ? c.mobile : c.phone,
                        textDirection: TextDirection.ltr,
                      )),
                      DataCell(Text(
                        formatMoney(c.receivableBalance),
                        style: AppTheme.monoStyle(
                          fontSize: 12,
                          color: c.receivableBalance > 0
                              ? AppColors.dangerText
                              : AppColors.slate700,
                        ),
                      )),
                      DataCell(Text(
                        formatMoney(c.payableBalance),
                        style: AppTheme.monoStyle(
                            fontSize: 12, color: AppColors.slate700),
                      )),
                      DataCell(IconButton(
                        icon: const Icon(Icons.more_vert, size: 18),
                        onPressed: () => showRowActionSheet(
                          context,
                          title: c.name,
                          actions: [
                            RowActionItem(
                              label: 'عرض التفاصيل',
                              icon: Icons.visibility_outlined,
                              onTap: () => _openDetail(c),
                            ),
                            RowActionItem(
                              label: 'تعديل',
                              icon: Icons.edit_outlined,
                              onTap: () => _openCreate(contact: c),
                            ),
                            RowActionItem(
                              label: 'حذف',
                              icon: Icons.delete_outline,
                              isDanger: true,
                              onTap: () => _deleteContact(c),
                            ),
                          ],
                        ),
                      )),
                    ],
                  ),
              ],
            )
          else
            Column(
              children: [
                for (final c in _contacts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openDetail(c),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.slate200),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: AppColors.brand500,
                                child: Text(
                                  c.initials,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            c.name,
                                            style: const TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.slate900,
                                            ),
                                          ),
                                        ),
                                        StatusBadge(
                                          label: c.statusLabelAr,
                                          tone: _statusTone(c.status),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          '#${c.serialNum} • ${c.relationLabelAr}',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.slate500,
                                          ),
                                        ),
                                        if (c.isOverCreditLimit)
                                          const StatusBadge(
                                            label: 'تجاوز الحد الائتماني',
                                            tone: BadgeTone.danger,
                                            icon: Icons.warning_amber_rounded,
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        if (c.isCustomer)
                                          Expanded(
                                            child: Text(
                                              'لنا: ${formatMoney(c.receivableBalance)}',
                                              style: AppTheme.monoStyle(
                                                fontSize: 12,
                                                color: c.receivableBalance > 0
                                                    ? AppColors.brand700
                                                    : AppColors.slate500,
                                              ),
                                            ),
                                          ),
                                        if (c.isSupplier)
                                          Expanded(
                                            child: Text(
                                              'علينا: ${formatMoney(c.payableBalance)}',
                                              style: AppTheme.monoStyle(
                                                fontSize: 12,
                                                color: c.payableBalance > 0
                                                    ? AppColors.warningText
                                                    : AppColors.slate500,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.more_vert,
                                    color: AppColors.slate400, size: 20),
                                onPressed: () => showRowActionSheet(
                                  context,
                                  title: c.name,
                                  actions: [
                                    RowActionItem(
                                      label: 'تعديل البيانات',
                                      icon: Icons.edit_outlined,
                                      onTap: () => _openCreate(contact: c),
                                    ),
                                    RowActionItem(
                                      label: 'حذف',
                                      icon: Icons.delete_outline,
                                      isDanger: true,
                                      onTap: () => _deleteContact(c),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
