import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/line_item_card.dart';
import '../../widgets/search_select_sheet.dart';
import '../contacts/contact_models.dart';
import '../contacts/contact_service.dart';
import '../inventory/inventory_models.dart';
import '../inventory/inventory_service.dart';
import 'purchase_models.dart';
import 'purchase_service.dart';

class PurchaseFormScreen extends StatefulWidget {
  final PurchaseOrder? existingOrder;

  const PurchaseFormScreen({super.key, this.existingOrder});

  @override
  State<PurchaseFormScreen> createState() => _PurchaseFormScreenState();
}

class _PurchaseFormScreenState extends State<PurchaseFormScreen> {
  final PurchaseService _purchaseService = PurchaseService();
  final ContactService _contactService = ContactService();
  final InventoryService _inventoryService = InventoryService();

  final TextEditingController _extraDiscountCtrl =
      TextEditingController(text: '0');
  final TextEditingController _shippingCtrl = TextEditingController(text: '0');
  final TextEditingController _notesCtrl = TextEditingController();

  List<Contact> _suppliers = [];
  List<Product> _products = [];
  Contact? _selectedSupplier;
  String _orderDate = todayIso();
  String? _dueDate;
  final List<DraftLineItem> _items = [];
  bool _loading = true;
  bool _saving = false;

  bool get _isEdit => widget.existingOrder != null;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  @override
  void dispose() {
    _extraDiscountCtrl.dispose();
    _shippingCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _initData() async {
    final suppliers = await _contactService.listPurchaseEligibleSuppliers();
    final products = await _inventoryService.listProductsWithStock();

    if (_isEdit) {
      final order = widget.existingOrder!;
      _orderDate = order.orderDate;
      _dueDate = order.dueDate;
      _shippingCtrl.text = order.shippingFees.toStringAsFixed(2);
      _notesCtrl.text = order.notes;
      _selectedSupplier =
          suppliers.where((c) => c.id == order.supplierId).firstOrNull;
      final existingItems = await _purchaseService.getOrderItems(order.id!);
      final productMap = {for (final p in products) p.id!: p};
      for (final item in existingItems) {
        final prod = productMap[item.productId];
        _items.add(DraftLineItem(
          productId: item.productId,
          productName: item.productName,
          productSku: item.productSku,
          availableStock: prod?.qtyOnHand ?? 0,
          quantity: item.quantity,
          unitPrice: item.unitCost,
          discountPercentage: item.discountPercentage,
          taxPercentage: item.taxPercentage,
        ));
      }
    } else {
      _items.add(DraftLineItem());
    }

    if (!mounted) return;
    setState(() {
      _suppliers = suppliers;
      _products = products;
      _loading = false;
    });
  }

  Future<void> _pickSupplier() async {
    final selected = await showSearchSelectSheet<Contact>(
      context,
      title: 'اختر المورد',
      selectedValue: _selectedSupplier,
      options: _suppliers
          .map((c) => SearchSelectOption<Contact>(
                value: c,
                title: c.name,
                subtitle: '#${c.serialNum} • ${c.mobile}',
                trailingText: formatMoney(c.payableBalance),
              ))
          .toList(),
    );
    if (selected != null) {
      setState(() => _selectedSupplier = selected);
    }
  }

  Future<void> _pickProduct(int index) async {
    final selected = await showSearchSelectSheet<Product>(
      context,
      title: 'اختر الصنف',
      options: _products
          .map((p) => SearchSelectOption<Product>(
                value: p,
                title: p.name,
                subtitle: '${p.sku} • التكلفة: ${formatMoney(p.productCost)}',
                trailingText: 'متاح: ${formatQty(p.qtyOnHand)}',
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
        line.taxPercentage = selected.taxPercentage;
      });
    }
  }

  Future<void> _save() async {
    if (_selectedSupplier == null) {
      AppToast.warning(context, 'اختر المورد أولاً');
      return;
    }
    final validItems = _items.where((i) => i.productId != null).toList();
    if (validItems.isEmpty) {
      AppToast.warning(context, 'أضف صنفاً واحداً على الأقل');
      return;
    }

    setState(() => _saving = true);
    try {
      final orderItems = validItems
          .map((i) => PurchaseOrderItem(
                productId: i.productId!,
                quantity: i.quantity,
                unitCost: i.unitPrice,
                discountPercentage: i.discountPercentage,
                taxPercentage: i.taxPercentage,
                lineTotal: i.lineTotal,
              ))
          .toList();
      final extraDisc = double.tryParse(_extraDiscountCtrl.text) ?? 0;
      final shipping = double.tryParse(_shippingCtrl.text) ?? 0;

      if (_isEdit) {
        await _purchaseService.updateOrder(
          orderId: widget.existingOrder!.id!,
          supplierId: _selectedSupplier!.id!,
          newItems: orderItems,
          orderDate: _orderDate,
          dueDate: _dueDate,
          extraDiscount: extraDisc,
          shippingFees: shipping,
          notes: _notesCtrl.text,
        );
      } else {
        await _purchaseService.createOrder(
          supplierId: _selectedSupplier!.id!,
          items: orderItems,
          orderDate: _orderDate,
          dueDate: _dueDate,
          extraDiscount: extraDisc,
          shippingFees: shipping,
          notes: _notesCtrl.text,
        );
      }
      if (!mounted) return;
      AppToast.success(
        context,
        _isEdit
            ? 'تم تحديث فاتورة المشتريات بنجاح'
            : 'تم إنشاء فاتورة المشتريات وتحديث المخزون ومتوسط التكلفة',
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
    final subtotal = _items.fold<double>(0, (s, i) => s + i.gross);
    final itemsDisc = _items.fold<double>(0, (s, i) => s + i.discountAmount);
    final taxTotal = _items.fold<double>(0, (s, i) => s + i.taxAmount);
    final extraDisc = double.tryParse(_extraDiscountCtrl.text) ?? 0;
    final shipping = double.tryParse(_shippingCtrl.text) ?? 0;
    final grandTotal = roundMoney(
      (subtotal - itemsDisc - extraDisc).clamp(0, double.infinity) +
          taxTotal +
          shipping,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit
            ? 'تعديل مشتريات ${widget.existingOrder!.orderNumber}'
            : 'فاتورة مشتريات جديدة'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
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
                      const Text(
                        'بيانات فاتورة المشتريات',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: _pickSupplier,
                        borderRadius: BorderRadius.circular(8),
                        child: InputDecorator(
                          decoration:
                              const InputDecoration(labelText: 'المورد *'),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _selectedSupplier?.name ?? 'اختر مورداً...',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: _selectedSupplier == null
                                        ? FontWeight.w500
                                        : FontWeight.w700,
                                    color: _selectedSupplier == null
                                        ? AppColors.slate400
                                        : AppColors.slate900,
                                  ),
                                ),
                              ),
                              const Icon(Icons.keyboard_arrow_down,
                                  color: AppColors.slate400),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate: DateTime.tryParse(_orderDate) ??
                                      DateTime.now(),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                  locale: const Locale('ar'),
                                );
                                if (d != null) {
                                  setState(() => _orderDate = formatIsoDate(d));
                                }
                              },
                              child: InputDecorator(
                                decoration:
                                    const InputDecoration(labelText: 'التاريخ'),
                                child: Text(_orderDate,
                                    style: AppTheme.monoStyle(fontSize: 13)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: InkWell(
                              onTap: () async {
                                final d = await showDatePicker(
                                  context: context,
                                  initialDate: DateTime.tryParse(_dueDate ?? '') ??
                                      DateTime.now().add(const Duration(days: 30)),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                  locale: const Locale('ar'),
                                );
                                if (d != null) {
                                  setState(() => _dueDate = formatIsoDate(d));
                                }
                              },
                              child: InputDecorator(
                                decoration: const InputDecoration(
                                    labelText: 'تاريخ الاستحقاق'),
                                child: Text(_dueDate ?? 'اختياري',
                                    style: AppTheme.monoStyle(
                                        fontSize: 13,
                                        color: _dueDate == null
                                            ? AppColors.slate400
                                            : AppColors.slate900)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'أصناف المشتريات',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          setState(() => _items.add(DraftLineItem())),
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
                    checkStockLimit: false,
                    onPickProduct: () => _pickProduct(i),
                    onChanged: () => setState(() {}),
                    onRemove: () {
                      if (_items.length == 1) return;
                      setState(() => _items.removeAt(i));
                    },
                  ),
                const SizedBox(height: 8),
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
                            child: TextField(
                              controller: _extraDiscountCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                  labelText: 'خصم إضافي (ج.م)'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _shippingCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              onChanged: (_) => setState(() {}),
                              decoration:
                                  const InputDecoration(labelText: 'شحن (ج.م)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _notesCtrl,
                        decoration: const InputDecoration(labelText: 'ملاحظات'),
                      ),
                      const SizedBox(height: 12),
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'الإجمالي النهائي',
                              style: TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w900),
                            ),
                            Text(
                              formatMoney(grandTotal),
                              style: AppTheme.monoStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: AppColors.brand700,
                              ),
                            ),
                          ],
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
                        onPressed:
                            _saving ? null : () => Navigator.of(context).pop(),
                        child: const Text('إلغاء'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: Text(_saving ? 'جاري الحفظ...' : 'حفظ المشتريات'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}
