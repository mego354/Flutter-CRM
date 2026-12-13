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
import 'sales_models.dart';
import 'sales_service.dart';

class SalesFormScreen extends StatefulWidget {
  final SalesOrder? existingOrder;

  const SalesFormScreen({super.key, this.existingOrder});

  @override
  State<SalesFormScreen> createState() => _SalesFormScreenState();
}

class _SalesFormScreenState extends State<SalesFormScreen> {
  final SalesService _salesService = SalesService();
  final ContactService _contactService = ContactService();
  final InventoryService _inventoryService = InventoryService();

  final TextEditingController _extraDiscountCtrl =
      TextEditingController(text: '0');
  final TextEditingController _shippingCtrl = TextEditingController(text: '0');
  final TextEditingController _notesCtrl = TextEditingController();

  List<Contact> _customers = [];
  List<Product> _products = [];
  Contact? _selectedCustomer;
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
    final customers = await _contactService.listSalesEligibleCustomers();
    final products = await _inventoryService.listProductsWithStock();

    if (_isEdit) {
      final order = widget.existingOrder!;
      _orderDate = order.orderDate;
      _dueDate = order.dueDate;
      _shippingCtrl.text = order.shippingFees.toStringAsFixed(2);
      _notesCtrl.text = order.notes;
      _selectedCustomer = customers.where((c) => c.id == order.customerId).firstOrNull;
      final existingItems = await _salesService.getOrderItems(order.id!);
      final productMap = {for (final p in products) p.id!: p};
      for (final item in existingItems) {
        final prod = productMap[item.productId];
        // Order-aware available stock = current stock + own order qty
        final effectiveAvail = (prod?.qtyOnHand ?? 0) + item.quantity;
        _items.add(DraftLineItem(
          productId: item.productId,
          productName: item.productName,
          productSku: item.productSku,
          availableStock: effectiveAvail,
          quantity: item.quantity,
          unitPrice: item.unitPrice,
          discountPercentage: item.discountPercentage,
          taxPercentage: item.taxPercentage,
        ));
      }
    } else {
      _items.add(DraftLineItem());
    }

    if (!mounted) return;
    setState(() {
      _customers = customers;
      _products = products;
      _loading = false;
    });
  }

  Future<void> _pickCustomer() async {
    final selected = await showSearchSelectSheet<Contact>(
      context,
      title: 'اختر العميل (العملاء الفعليون فقط)',
      selectedValue: _selectedCustomer,
      options: _customers
          .map((c) => SearchSelectOption<Contact>(
                value: c,
                title: c.name,
                subtitle: '#${c.serialNum} • ${c.mobile}',
                trailingText: formatMoney(c.receivableBalance),
                trailingColor: c.isOverCreditLimit
                    ? AppColors.dangerText
                    : AppColors.brand700,
              ))
          .toList(),
    );
    if (selected != null) {
      setState(() => _selectedCustomer = selected);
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
                subtitle: '${p.sku} • ${formatMoney(p.retailPrice)}',
                trailingText: 'متاح: ${formatQty(p.qtyOnHand)}',
                trailingColor: p.qtyOnHand > 0
                    ? AppColors.successText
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
        line.unitPrice = selected.retailPrice;
        line.taxPercentage = selected.taxPercentage;
      });
    }
  }

  Future<void> _save() async {
    if (_selectedCustomer == null) {
      AppToast.warning(context, 'اختر العميل أولاً');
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
          .map((i) => SalesOrderItem(
                productId: i.productId!,
                quantity: i.quantity,
                unitPrice: i.unitPrice,
                discountPercentage: i.discountPercentage,
                taxPercentage: i.taxPercentage,
                lineTotal: i.lineTotal,
              ))
          .toList();
      final extraDisc = double.tryParse(_extraDiscountCtrl.text) ?? 0;
      final shipping = double.tryParse(_shippingCtrl.text) ?? 0;

      if (_isEdit) {
        await _salesService.updateOrder(
          orderId: widget.existingOrder!.id!,
          customerId: _selectedCustomer!.id!,
          newItems: orderItems,
          orderDate: _orderDate,
          dueDate: _dueDate,
          extraDiscount: extraDisc,
          shippingFees: shipping,
          notes: _notesCtrl.text,
        );
      } else {
        await _salesService.createOrder(
          customerId: _selectedCustomer!.id!,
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
        _isEdit ? 'تم تحديث فاتورة المبيعات بنجاح' : 'تم إنشاء فاتورة المبيعات بنجاح',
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
            ? 'تعديل فاتورة ${widget.existingOrder!.orderNumber}'
            : 'فاتورة مبيعات جديدة'),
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
                        'بيانات الفاتورة',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      InkWell(
                        onTap: _pickCustomer,
                        borderRadius: BorderRadius.circular(8),
                        child: InputDecorator(
                          decoration:
                              const InputDecoration(labelText: 'العميل *'),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _selectedCustomer?.name ?? 'اختر عميلاً...',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: _selectedCustomer == null
                                        ? FontWeight.w500
                                        : FontWeight.w700,
                                    color: _selectedCustomer == null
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
                                decoration: const InputDecoration(
                                    labelText: 'تاريخ الفاتورة'),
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
                        'أصناف الفاتورة',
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
                    priceLabel: 'سعر الوحدة',
                    checkStockLimit: true,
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
                      const SizedBox(height: 8),
                      _SummaryLine('المجموع الفرعي', formatMoney(subtotal)),
                      _SummaryLine('إجمالي الخصم',
                          formatMoney(itemsDisc + extraDisc)),
                      _SummaryLine('الضريبة', formatMoney(taxTotal)),
                      _SummaryLine('الشحن', formatMoney(shipping)),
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
                        label: Text(_saving ? 'جاري الحفظ...' : 'حفظ الفاتورة'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _SummaryLine extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryLine(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 12, color: AppColors.slate600)),
          Text(value, style: AppTheme.monoStyle(fontSize: 12)),
        ],
      ),
    );
  }
}
