import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import 'contact_form_screen.dart';
import 'contact_models.dart';
import 'contact_service.dart';

class ContactDetailScreen extends StatefulWidget {
  final int contactId;

  const ContactDetailScreen({super.key, required this.contactId});

  @override
  State<ContactDetailScreen> createState() => _ContactDetailScreenState();
}

class _ContactDetailScreenState extends State<ContactDetailScreen> {
  final ContactService _service = ContactService();
  Contact? _contact;
  List<ContactLedgerEvent> _history = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final contact = await _service.getContact(widget.contactId);
    final history = contact != null
        ? await _service.getContactHistory(widget.contactId)
        : <ContactLedgerEvent>[];
    if (!mounted) return;
    setState(() {
      _contact = contact;
      _history = history;
      _loading = false;
    });
  }

  Future<void> _edit() async {
    if (_contact == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ContactFormScreen(contact: _contact)),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete() async {
    if (_contact == null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'حذف جهة الاتصال',
      message: 'هل أنت متأكد من حذف "${_contact!.name}"؟',
    );
    if (!ok) return;
    try {
      await _service.deleteContact(_contact!.id!);
      if (!mounted) return;
      AppToast.success(context, 'تم حذف جهة الاتصال');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_contact?.name ?? 'تفاصيل جهة الاتصال'),
        actions: [
          if (_contact != null) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'تعديل',
              onPressed: _edit,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, color: AppColors.deleteRed),
              tooltip: 'حذف',
              onPressed: _delete,
            ),
          ],
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _contact == null
              ? const EmptyStateWidget(
                  icon: Icons.person_off_outlined,
                  title: 'جهة الاتصال غير موجودة',
                )
              : ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 28,
                            backgroundColor: AppColors.brand500,
                            child: Text(
                              _contact!.initials,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '[#${_contact!.serialNum}] ${_contact!.name}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.slate900,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    StatusBadge(
                                      label: _contact!.statusLabelAr,
                                      tone: _contact!.status == 'customer'
                                          ? BadgeTone.success
                                          : _contact!.status == 'lead'
                                              ? BadgeTone.warning
                                              : BadgeTone.neutral,
                                    ),
                                    StatusBadge(
                                      label: _contact!.relationLabelAr,
                                      tone: BadgeTone.info,
                                    ),
                                    if (_contact!.isOverCreditLimit)
                                      const StatusBadge(
                                        label: 'تجاوز الحد الائتماني',
                                        tone: BadgeTone.danger,
                                        icon: Icons.warning_amber_rounded,
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    KpiGrid(
                      items: [
                        KpiCardData(
                          label: 'مديونية العميل (لنا)',
                          value: formatMoney(_contact!.receivableBalance),
                          icon: Icons.account_balance_wallet_outlined,
                          iconBg: AppColors.brand50,
                          iconColor: AppColors.brand600,
                          valueColor: _contact!.isOverCreditLimit
                              ? AppColors.dangerText
                              : AppColors.slate900,
                        ),
                        KpiCardData(
                          label: 'رصيد المورد (علينا)',
                          value: formatMoney(_contact!.payableBalance),
                          icon: Icons.payments_outlined,
                          iconBg: AppColors.warningBg,
                          iconColor: AppColors.warningText,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'البيانات الأساسية',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate900,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _InfoRow('النوع',
                              _contact!.contactType == 'organization' ? 'مؤسسة / صيدلية' : 'فرد'),
                          _InfoRow('الموبايل', _contact!.mobile.isEmpty ? '-' : _contact!.mobile),
                          _InfoRow('الهاتف', _contact!.phone.isEmpty ? '-' : _contact!.phone),
                          _InfoRow('البريد', _contact!.email.isEmpty ? '-' : _contact!.email),
                          _InfoRow('العنوان', _contact!.address.isEmpty ? '-' : _contact!.address),
                          _InfoRow(
                            'الحد الائتماني',
                            _contact!.creditLimit > 0
                                ? formatMoney(_contact!.creditLimit)
                                : 'غير محدد',
                          ),
                          if (_contact!.notes.isNotEmpty)
                            _InfoRow('ملاحظات', _contact!.notes),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'سجل الفواتير والمدفوعات',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_history.isEmpty)
                      const EmptyStateWidget(
                        icon: Icons.history,
                        title: 'لا توجد حركات مالية بعد',
                      )
                    else
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.slate200),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _history.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (context, index) {
                            final e = _history[index];
                            final isPayment = e.amount < 0;
                            return ListTile(
                              title: Text(
                                e.title,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${e.date} • ${e.subtitle}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.slate500,
                                ),
                              ),
                              trailing: Text(
                                formatMoney(e.amount.abs()),
                                style: AppTheme.monoStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: isPayment
                                      ? AppColors.successText
                                      : AppColors.slate900,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 105,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.slate500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.slate800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
