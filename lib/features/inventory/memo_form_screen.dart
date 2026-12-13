import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/line_item_card.dart';
import '../../widgets/search_select_sheet.dart';
import 'inventory_models.dart';
import 'inventory_service.dart';

class MemoFormScreen extends StatefulWidget {
  const MemoFormScreen({super.key});

  @override
  State<MemoFormScreen> createState() => _MemoFormScreenState();
}

class _MemoFormScreenState extends State<MemoFormScreen> {
  final InventoryService _service = InventoryService();
  final TextEditingController _statementCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  String _memoType = 'inward';
  String _memoDate = todayIso();
  List<Product> _products = [];
  final List<DraftLineItem> _items = [DraftLineItem()];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _statementCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProducts() async {
    final list = await _service.listProductsWithStock();
    if (!mounted) return;
    setState(() => _products = list);
  }

  Future<void> _pickProduct(int index) async {
    final selected = await showSearchSelectSheet<Product>(
      context,
      title: 'اختر الصنف',
      options: _products
          .map((p) => SearchSelectOption<Product>(
                value: p,
                title: p.name,
                subtitle: '${p.sku} • ${p.categoryName}',
                trailingText: 'متاح: ${formatQty(p.qtyOnHand)}',
                trailingColor: p.qtyOnHand > 0
                    ? AppColors.brand700
                    : AppColors.dangerText,
              ))
          .toList(),
    );
    if (selected != null) {
      setState(() {
        final line = _items[index];
        line.productId = selected.id;
        line.productName = selected.name;
        line.productSku = selected.sku;
        line.availableStock = selected.qtyOnHand;
        line.unitPrice = selected.productCost;
      });
    }
  }

  Future<void> _save() async {
    final validItems = _items.where((i) => i.productId != null).toList();
    if (validItems.isEmpty) {
      AppToast.warning(context, 'أضف صنفاً واحداً على الأقل');
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.createManualMemo(
        memoType: _memoType,
        statement: _statementCtrl.text,
        memoDate: _memoDate,
        notes: _notesCtrl.text,
        items: validItems
            .map((i) => InventoryMemoItem(
                  productId: i.productId!,
                  quantity: i.quantity,
                  unitCost: i.unitPrice,
                ))
            .toList(),
      );
      if (!mounted) return;
      AppToast.success(context, 'تم تسجيل الإذن المخزني وتحديث الأرصدة بنجاح');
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
    final totalQty = _items.fold<double>(0, (s, i) => s + i.quantity);
    final totalVal = _items.fold<double>(0, (s, i) => s + i.lineTotal);

    return Scaffold(
      appBar: AppBar(title: const Text('إذن مخزني جديد')),
      body: ListView(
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
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _memoType,
                        decoration:
                            const InputDecoration(labelText: 'نوع الإذن'),
                        items: const [
                          DropdownMenuItem(
                              value: 'inward', child: Text('إذن إضافة (وارد)')),
                          DropdownMenuItem(
                              value: 'outward', child: Text('إذن صرف (منصرف)')),
                        ],
                        onChanged: (v) =>
                            setState(() => _memoType = v ?? 'inward'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate:
                                DateTime.tryParse(_memoDate) ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                            locale: const Locale('ar'),
                          );
                          if (picked != null) {
                            setState(() => _memoDate = formatIsoDate(picked));
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(labelText: 'التاريخ'),
                          child: Text(_memoDate,
                              style: AppTheme.monoStyle(fontSize: 13)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _statementCtrl,
                  decoration: const InputDecoration(
                    labelText: 'البيان / السبب',
                    hintText: 'مثال: تسوية جرد أو رصيد افتتاحي',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notesCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'الأصناف',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate900,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(() => _items.add(DraftLineItem())),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('إضافة صنف'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < _items.length; i++)
            LineItemCard(
              index: i,
              item: _items[i],
              priceLabel: 'تكلفة الوحدة',
              showDiscountAndTax: false,
              checkStockLimit: _memoType == 'outward',
              onPickProduct: () => _pickProduct(i),
              onChanged: () => setState(() {}),
              onRemove: () {
                if (_items.length == 1) return;
                setState(() => _items.removeAt(i));
              },
            ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.slate200),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'إجمالي الكمية: ${formatQty(totalQty)}',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
                Text(
                  formatMoney(totalVal),
                  style: AppTheme.monoStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: AppColors.brand700,
                  ),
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
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(_saving ? 'جاري الحفظ...' : 'اعتماد الإذن'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
