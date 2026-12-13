import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_toast.dart';
import 'contact_models.dart';
import 'contact_service.dart';

class ContactFormScreen extends StatefulWidget {
  final Contact? contact;

  const ContactFormScreen({super.key, this.contact});

  @override
  State<ContactFormScreen> createState() => _ContactFormScreenState();
}

class _ContactFormScreenState extends State<ContactFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final ContactService _service = ContactService();

  late final TextEditingController _nameCtrl;
  late final TextEditingController _mobileCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _creditLimitCtrl;
  late final TextEditingController _notesCtrl;

  String _contactType = 'organization';
  String _status = 'customer';
  bool _isCustomer = true;
  bool _isSupplier = false;
  bool _saving = false;

  bool get _isEdit => widget.contact != null;

  @override
  void initState() {
    super.initState();
    final c = widget.contact;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _mobileCtrl = TextEditingController(text: c?.mobile ?? '');
    _phoneCtrl = TextEditingController(text: c?.phone ?? '');
    _emailCtrl = TextEditingController(text: c?.email ?? '');
    _addressCtrl = TextEditingController(text: c?.address ?? '');
    _creditLimitCtrl = TextEditingController(
      text: c != null ? c.creditLimit.toStringAsFixed(2) : '0.00',
    );
    _notesCtrl = TextEditingController(text: c?.notes ?? '');
    if (c != null) {
      _contactType = c.contactType;
      _status = c.status;
      _isCustomer = c.isCustomer;
      _isSupplier = c.isSupplier;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _mobileCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _addressCtrl.dispose();
    _creditLimitCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_isCustomer && !_isSupplier) {
      AppToast.warning(context, 'اختر تصنيف واحد على الأقل (عميل أو مورد)');
      return;
    }
    setState(() => _saving = true);
    try {
      final creditLimit = double.tryParse(_creditLimitCtrl.text) ?? 0.0;
      if (_isEdit) {
        await _service.updateContact(
          id: widget.contact!.id!,
          name: _nameCtrl.text,
          contactType: _contactType,
          isCustomer: _isCustomer,
          isSupplier: _isSupplier,
          status: _status,
          phone: _phoneCtrl.text,
          mobile: _mobileCtrl.text,
          email: _emailCtrl.text,
          address: _addressCtrl.text,
          creditLimit: creditLimit,
          notes: _notesCtrl.text,
        );
      } else {
        await _service.createContact(
          name: _nameCtrl.text,
          contactType: _contactType,
          isCustomer: _isCustomer,
          isSupplier: _isSupplier,
          status: _status,
          phone: _phoneCtrl.text,
          mobile: _mobileCtrl.text,
          email: _emailCtrl.text,
          address: _addressCtrl.text,
          creditLimit: creditLimit,
          notes: _notesCtrl.text,
        );
      }
      if (!mounted) return;
      AppToast.success(
        context,
        _isEdit ? 'تم تحديث جهة الاتصال بنجاح' : 'تم إنشاء جهة الاتصال بنجاح',
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'تعديل جهة اتصال' : 'جهة اتصال جديدة'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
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
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'الاسم *',
                      hintText: 'مثال: صيدلية الشفاء',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'الاسم مطلوب' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _contactType,
                          decoration: const InputDecoration(labelText: 'النوع'),
                          items: const [
                            DropdownMenuItem(
                                value: 'organization', child: Text('مؤسسة')),
                            DropdownMenuItem(
                                value: 'person', child: Text('فرد')),
                          ],
                          onChanged: (v) =>
                              setState(() => _contactType = v ?? 'organization'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _status,
                          decoration: const InputDecoration(labelText: 'الحالة'),
                          items: const [
                            DropdownMenuItem(
                                value: 'customer', child: Text('عميل فعلي')),
                            DropdownMenuItem(
                                value: 'lead', child: Text('عميل محتمل')),
                            DropdownMenuItem(
                                value: 'inactive', child: Text('غير نشط')),
                          ],
                          onChanged: (v) =>
                              setState(() => _status = v ?? 'customer'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: CheckboxListTile(
                          value: _isCustomer,
                          onChanged: (v) =>
                              setState(() => _isCustomer = v ?? false),
                          title: const Text('عميل',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700)),
                          contentPadding: EdgeInsets.zero,
                          activeColor: AppColors.brand500,
                        ),
                      ),
                      Expanded(
                        child: CheckboxListTile(
                          value: _isSupplier,
                          onChanged: (v) =>
                              setState(() => _isSupplier = v ?? false),
                          title: const Text('مورد',
                              style: TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700)),
                          contentPadding: EdgeInsets.zero,
                          activeColor: AppColors.brand500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _mobileCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(labelText: 'الموبايل'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(labelText: 'الهاتف'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        const InputDecoration(labelText: 'البريد الإلكتروني'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _addressCtrl,
                    decoration: const InputDecoration(labelText: 'العنوان'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _creditLimitCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'الحد الائتماني (ج.م)',
                      helperText: '0 يعني بدون حد أقصى',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notesCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'ملاحظات'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
                    child: const Text('إلغاء'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(_saving ? 'جاري الحفظ...' : 'حفظ جهة الاتصال'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
