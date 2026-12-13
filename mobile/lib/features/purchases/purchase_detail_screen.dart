import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import 'purchase_form_screen.dart';
import 'purchase_models.dart';
import 'purchase_service.dart';

class PurchaseDetailScreen extends StatefulWidget {
  final int orderId;

  const PurchaseDetailScreen({super.key, required this.orderId});

  @override
  State<PurchaseDetailScreen> createState() => _PurchaseDetailScreenState();
}

class _PurchaseDetailScreenState extends State<PurchaseDetailScreen> {
  final PurchaseService _service = PurchaseService();

  PurchaseOrder? _order;
  List<PurchaseOrderItem> _items = [];
  List<PurchasePayment> _payments = [];
  List<PurchaseReturn> _returns = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final order = await _service.getOrder(widget.orderId);
    final items = await _service.getOrderItems(widget.orderId);
    final payments = await _service.listPayments(orderId: widget.orderId);
    final returns = await _service.listReturns(orderId: widget.orderId);
    if (!mounted) return;
    setState(() {
      _order = order;
      _items = items;
      _payments = payments;
      _returns = returns;
      _loading = false;
    });
  }

  Future<void> _showPaymentSheet() async {
    if (_order == null) return;
    final amountCtrl = TextEditingController(
      text: _order!.remainingBalance.toStringAsFixed(2),
    );
    final notesCtrl = TextEditingController();
    String method = 'cash';

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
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
                Text(
                  'سداد لمورد — ${_order!.orderNumber}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'المتبقي للسداد: ${formatMoney(_order!.remainingBalance)}',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.brand700),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'المبلغ (ج.م)'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(labelText: 'طريقة السداد'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('نقدي')),
                    DropdownMenuItem(
                        value: 'bank_transfer', child: Text('تحويل بنكي')),
                    DropdownMenuItem(value: 'cheque', child: Text('شيك')),
                  ],
                  onChanged: (v) => setSheetState(() => method = v ?? 'cash'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      try {
                        await _service.recordPayment(
                          supplierId: _order!.supplierId,
                          purchaseOrderId: _order!.id,
                          amount: double.tryParse(amountCtrl.text) ?? 0,
                          paymentMethod: method,
                          notes: notesCtrl.text,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        if (ctx.mounted) {
                          AppToast.error(
                            ctx,
                            e.toString().replaceFirst('Exception: ', ''),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('تأكيد السداد'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    amountCtrl.dispose();
    notesCtrl.dispose();
    if (saved == true) {
      if (mounted) AppToast.success(context, 'تم تسجيل السداد للمورد');
      await _load();
    }
  }

  Future<void> _showReturnSheet() async {
    if (_order == null) return;
    final prevRet = await _service.getReturnedQtyByProduct(_order!.id!);
    if (!mounted) return;

    final qtyMap = <int, double>{
      for (final item in _items) item.productId: 0.0,
    };
    final notesCtrl = TextEditingController();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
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
                Text(
                  'مرتجع مشتريات — ${_order!.orderNumber}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                for (final item in _items)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.slate50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.slate200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.productName} (قابل للإرجاع: ${formatQty(item.quantity - (prevRet[item.productId] ?? 0))})',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          initialValue: '0',
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'كمية المرتجع للمورد',
                            fillColor: AppColors.surface,
                          ),
                          onChanged: (v) {
                            qtyMap[item.productId] = double.tryParse(v) ?? 0;
                          },
                        ),
                      ],
                    ),
                  ),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(labelText: 'ملاحظات'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      final retItems = <PurchaseReturnItemInput>[];
                      for (final item in _items) {
                        final q = qtyMap[item.productId] ?? 0;
                        if (q > 0) {
                          retItems.add(PurchaseReturnItemInput(
                            productId: item.productId,
                            quantity: q,
                            unitCost: item.unitCost,
                          ));
                        }
                      }
                      try {
                        await _service.createReturn(
                          purchaseOrderId: _order!.id!,
                          items: retItems,
                          notes: notesCtrl.text,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        if (ctx.mounted) {
                          AppToast.error(
                            ctx,
                            e.toString().replaceFirst('Exception: ', ''),
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.assignment_return_outlined, size: 18),
                    label: const Text('اعتماد مرتجع المشتريات'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    notesCtrl.dispose();
    if (saved == true) {
      if (mounted) AppToast.success(context, 'تم تسجيل مرتجع المشتريات');
      await _load();
    }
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_order?.orderNumber ?? 'تفاصيل فاتورة المشتريات'),
        actions: [
          if (_order != null && !_order!.isCancelled) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'تعديل',
              onPressed: () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => PurchaseFormScreen(existingOrder: _order),
                  ),
                );
                if (saved == true) await _load();
              },
            ),
            IconButton(
              icon: const Icon(Icons.cancel_outlined,
                  color: AppColors.deleteRed),
              tooltip: 'إلغاء الفاتورة',
              onPressed: () async {
                final ok = await showConfirmDialog(
                  context,
                  title: 'إلغاء فاتورة المشتريات',
                  message:
                      'سيتم خصم الكميات من المخزون وتعديل رصيد المورد. هل تريد المتابعة؟',
                  confirmLabel: 'إلغاء الفاتورة',
                );
                if (!ok) return;
                try {
                  await _service.cancelOrder(_order!.id!);
                  if (!context.mounted) return;
                  AppToast.success(context, 'تم إلغاء فاتورة المشتريات');
                  await _load();
                } catch (e) {
                  if (!context.mounted) return;
                  AppToast.error(
                      context, e.toString().replaceFirst('Exception: ', ''));
                }
              },
            ),
          ],
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _order == null
              ? const EmptyStateWidget(
                  icon: Icons.shopping_cart_outlined,
                  title: 'فاتورة المشتريات غير موجودة',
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _order!.supplierName,
                                  style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w900),
                                ),
                              ),
                              StatusBadge(
                                label: _order!.paymentStatusLabelAr,
                                tone: _payTone(_order!.derivedPaymentStatus),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'التاريخ: ${_order!.orderDate}',
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.slate500),
                          ),
                          if (!_order!.isCancelled) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                if (_order!.remainingBalance > 0)
                                  Expanded(
                                    child: ElevatedButton.icon(
                                      onPressed: _showPaymentSheet,
                                      icon: const Icon(Icons.payments_outlined,
                                          size: 18),
                                      label: const Text('سداد للمورد'),
                                    ),
                                  ),
                                if (_order!.remainingBalance > 0)
                                  const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _showReturnSheet,
                                    icon: const Icon(
                                        Icons.assignment_return_outlined,
                                        size: 18),
                                    label: const Text('مرتجع مشتريات'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    KpiGrid(
                      items: [
                        KpiCardData(
                          label: 'الإجمالي',
                          value: formatMoney(_order!.grandTotal),
                          icon: Icons.shopping_bag_outlined,
                        ),
                        KpiCardData(
                          label: 'المسدد',
                          value: formatMoney(_order!.paidAmount),
                          icon: Icons.check_circle_outline,
                          iconBg: AppColors.successBg,
                          iconColor: AppColors.successText,
                        ),
                        KpiCardData(
                          label: 'المرتجع',
                          value: formatMoney(_order!.returnedAmount),
                          icon: Icons.undo,
                          iconBg: AppColors.infoBg,
                          iconColor: AppColors.infoText,
                        ),
                        KpiCardData(
                          label: 'المتبقي',
                          value: formatMoney(_order!.remainingBalance),
                          icon: Icons.account_balance_wallet_outlined,
                          iconBg: AppColors.warningBg,
                          iconColor: AppColors.warningText,
                          valueColor: _order!.remainingBalance > 0
                              ? AppColors.dangerText
                              : AppColors.successText,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'بنود المشتريات',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _items.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (_, idx) {
                          final i = _items[idx];
                          return ListTile(
                            title: Text(i.productName,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w700)),
                            subtitle: Text(
                              '${formatQty(i.quantity)} × ${formatMoney(i.unitCost)}',
                              style: AppTheme.monoStyle(
                                  fontSize: 11, color: AppColors.slate500),
                            ),
                            trailing: Text(
                              formatMoney(i.lineTotal),
                              style: AppTheme.monoStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.brand700),
                            ),
                          );
                        },
                      ),
                    ),
                    if (_payments.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'المدفوعات للمورد',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.slate200),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _payments.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (_, idx) {
                            final p = _payments[idx];
                            return ListTile(
                              title: Text(p.methodLabelAr,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700)),
                              subtitle: Text('${p.paymentDate} ${p.notes}'),
                              trailing: Text(
                                formatMoney(p.amount),
                                style: AppTheme.monoStyle(
                                    fontSize: 13, color: AppColors.successText),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    if (_returns.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'مرتجعات المشتريات',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.slate200),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _returns.length,
                          separatorBuilder: (_, _) => const Divider(),
                          itemBuilder: (_, idx) {
                            final r = _returns[idx];
                            return ListTile(
                              title: Text(r.returnNumber,
                                  style: AppTheme.monoStyle(
                                      fontSize: 13, color: AppColors.brand700)),
                              subtitle: Text('${r.returnDate} ${r.notes}'),
                              trailing: Text(
                                formatMoney(r.grandTotal),
                                style: AppTheme.monoStyle(
                                    fontSize: 13, color: AppColors.infoText),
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
