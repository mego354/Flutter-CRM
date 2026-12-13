import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_toast.dart';
import 'inventory_models.dart';
import 'inventory_service.dart';

class ProductFormScreen extends StatefulWidget {
  final Product? product;

  const ProductFormScreen({super.key, this.product});

  @override
  State<ProductFormScreen> createState() => _ProductFormScreenState();
}

class _ProductFormScreenState extends State<ProductFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final InventoryService _service = InventoryService();

  late final TextEditingController _skuCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _unitCtrl;
  late final TextEditingController _retailCtrl;
  late final TextEditingController _costCtrl;
  late final TextEditingController _taxCtrl;
  late final TextEditingController _lowStockCtrl;
  late final TextEditingController _initQtyCtrl;

  bool _isActive = true;
  bool _saving = false;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _skuCtrl = TextEditingController(text: p?.sku ?? '');
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _categoryCtrl = TextEditingController(text: p?.categoryName ?? 'أدوية عامة');
    _unitCtrl = TextEditingController(text: p?.unit ?? 'عبوة');
    _retailCtrl =
        TextEditingController(text: p != null ? p.retailPrice.toStringAsFixed(2) : '0.00');
    _costCtrl =
        TextEditingController(text: p != null ? p.costPrice.toStringAsFixed(2) : '0.00');
    _taxCtrl =
        TextEditingController(text: p != null ? p.taxPercentage.toStringAsFixed(0) : '0');
    _lowStockCtrl =
        TextEditingController(text: p != null ? p.lowStockThreshold.toStringAsFixed(0) : '10');
    _initQtyCtrl = TextEditingController(text: '0');
    _isActive = p?.isActive ?? true;
  }

  @override
  void dispose() {
    _skuCtrl.dispose();
    _nameCtrl.dispose();
    _categoryCtrl.dispose();
    _unitCtrl.dispose();
    _retailCtrl.dispose();
    _costCtrl.dispose();
    _taxCtrl.dispose();
    _lowStockCtrl.dispose();
    _initQtyCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await _service.updateProduct(
          id: widget.product!.id!,
          sku: _skuCtrl.text,
          name: _nameCtrl.text,
          categoryName: _categoryCtrl.text,
          unit: _unitCtrl.text,
          retailPrice: double.tryParse(_retailCtrl.text) ?? 0,
          costPrice: double.tryParse(_costCtrl.text) ?? 0,
          taxPercentage: double.tryParse(_taxCtrl.text) ?? 0,
          lowStockThreshold: double.tryParse(_lowStockCtrl.text) ?? 10,
          isActive: _isActive,
        );
      } else {
        await _service.createProduct(
          sku: _skuCtrl.text,
          name: _nameCtrl.text,
          categoryName: _categoryCtrl.text,
          unit: _unitCtrl.text,
          retailPrice: double.tryParse(_retailCtrl.text) ?? 0,
          costPrice: double.tryParse(_costCtrl.text) ?? 0,
          taxPercentage: double.tryParse(_taxCtrl.text) ?? 0,
          lowStockThreshold: double.tryParse(_lowStockCtrl.text) ?? 10,
          initialQty: double.tryParse(_initQtyCtrl.text) ?? 0,
        );
      }
      if (!mounted) return;
      AppToast.success(
        context,
        _isEdit ? 'تم تحديث الصنف بنجاح' : 'تم إضافة الصنف بنجاح',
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
        title: Text(_isEdit ? 'تعديل صنف' : 'إضافة صنف جديد'),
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
                children: [
                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الصنف *',
                      hintText: 'مثال: أوجمنتين 1 جم أقراص',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'اسم الصنف مطلوب' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _skuCtrl,
                          decoration: const InputDecoration(
                            labelText: 'كود الصنف (SKU) *',
                            hintText: 'MED-001',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'الكود مطلوب'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _unitCtrl,
                          decoration: const InputDecoration(labelText: 'الوحدة'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _categoryCtrl,
                    decoration: const InputDecoration(labelText: 'التصنيف'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _retailCtrl,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'سعر البيع (ج.م)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _costCtrl,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'التكلفة (ج.م)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _taxCtrl,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'الضريبة %'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _lowStockCtrl,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'حد التنبيه'),
                        ),
                      ),
                    ],
                  ),
                  if (!_isEdit) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _initQtyCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'الرصيد الافتتاحي (اختياري)',
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      value: _isActive,
                      onChanged: (v) => setState(() => _isActive = v),
                      title: const Text('الصنف نشط',
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700)),
                      contentPadding: EdgeInsets.zero,
                      activeThumbColor: AppColors.brand500,
                    ),
                  ],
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
                    label: Text(_saving ? 'جاري الحفظ...' : 'حفظ الصنف'),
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
