import 'package:flutter/material.dart';
import '../../services/invoice_pdf_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/formatters.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import 'sales_form_screen.dart';
import 'sales_models.dart';
import 'sales_service.dart';

class SalesDetailScreen extends StatefulWidget {
  final int orderId;

  const SalesDetailScreen({super.key, required this.orderId});

  @override
  State<SalesDetailScreen> createState() => _SalesDetailScreenState();
}

class _SalesDetailScreenState extends State<SalesDetailScreen> {
  final SalesService _service = SalesService();

  SalesOrder? _order;
  List<SalesOrderItem> _items = [];
  List<SalesPayment> _payments = [];
  List<SalesReturn> _returns = [];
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

  Future<void> _editOrder() async {
    if (_order == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
          builder: (_) => SalesFormScreen(existingOrder: _order)),
    );
    if (saved == true) await _load();
  }

  Future<void> _cancelOrder() async {
    if (_order == null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'إلغاء فاتورة المبيعات',
      message:
          'سيتم إرجاع الكميات للمخزون وخصم قيمة الفاتورة من رصيد العميل. هل تريد المتابعة؟',
      confirmLabel: 'إلغاء الفاتورة',
    );
    if (!ok) return;
    try {
      await _service.cancelOrder(_order!.id!);
      if (!mounted) return;
      AppToast.success(context, 'تم إلغاء الفاتورة وإرجاع المخزون');
      await _load();
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, e.toString().replaceFirst('Exception: ', ''));
    }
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
                  'تسجيل تحصيل — ${_order!.orderNumber}',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'المتبقي على الفاتورة: ${formatMoney(_order!.remainingBalance)}',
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
                  decoration: const InputDecoration(labelText: 'طريقة الدفع'),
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
                          customerId: _order!.customerId,
                          salesOrderId: _order!.id,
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
                    label: const Text('تأكيد التحصيل'),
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
      if (mounted) AppToast.success(context, 'تم تسجيل التحصيل بنجاح');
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
    final condMap = <int, String>{
      for (final item in _items) item.productId: 'resalable',
    };
    final notesCtrl = TextEditingController();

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
                    'مرتجع مبيعات — ${_order!.orderNumber}',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  for (final item in _items) ...[
                    Builder(builder: (_) {
                      final allowed =
                          item.quantity - (prevRet[item.productId] ?? 0);
                      return Container(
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
                              '${item.productName} (قابل للإرجاع: ${formatQty(allowed)})',
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    initialValue: '0',
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: const InputDecoration(
                                      labelText: 'كمية المرتجع',
                                      fillColor: AppColors.surface,
                                    ),
                                    onChanged: (v) {
                                      qtyMap[item.productId] =
                                          double.tryParse(v) ?? 0;
                                    },
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    initialValue: condMap[item.productId],
                                    decoration: const InputDecoration(
                                      labelText: 'الحالة',
                                      fillColor: AppColors.surface,
                                    ),
                                    items: const [
                                      DropdownMenuItem(
                                          value: 'resalable',
                                          child: Text('صالح للبيع')),
                                      DropdownMenuItem(
                                          value: 'damaged',
                                          child: Text('تالف')),
                                    ],
                                    onChanged: (v) => setSheetState(() {
                                      condMap[item.productId] =
                                          v ?? 'resalable';
                                    }),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                  TextField(
                    controller: notesCtrl,
                    decoration:
                        const InputDecoration(labelText: 'ملاحظات المرتجع'),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final retItems = <SalesReturnItemInput>[];
                        for (final item in _items) {
                          final q = qtyMap[item.productId] ?? 0;
                          if (q > 0) {
                            retItems.add(SalesReturnItemInput(
                              productId: item.productId,
                              quantity: q,
                              unitPrice: item.unitPrice,
                              condition: condMap[item.productId] ?? 'resalable',
                            ));
                          }
                        }
                        try {
                          await _service.createReturn(
                            salesOrderId: _order!.id!,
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
                      icon: const Icon(Icons.assignment_return_outlined,
                          size: 18),
                      label: const Text('اعتماد المرتجع'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    notesCtrl.dispose();
    if (saved == true) {
      if (mounted) AppToast.success(context, 'تم تسجيل مرتجع المبيعات بنجاح');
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
        title: Text(_order?.orderNumber ?? 'تفاصيل الفاتورة'),
        actions: [
          if (_order != null)
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined,
                  color: AppColors.brand700),
              tooltip: 'تحميل الفاتورة PDF',
              onPressed: () async {
                try {
                  await InvoicePdfService.instance.openOrDownloadInvoice(
                    order: _order!,
                    items: _items,
                  );
                } catch (e) {
                  if (context.mounted) {
                    AppToast.error(context, 'تعذر إنشاء الفاتورة PDF: $e');
                  }
                }
              },
            ),
          if (_order != null && !_order!.isCancelled) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'تعديل',
              onPressed: _editOrder,
            ),
            IconButton(
              icon: const Icon(Icons.cancel_outlined,
                  color: AppColors.deleteRed),
              tooltip: 'إلغاء الفاتورة',
              onPressed: _cancelOrder,
            ),
          ],
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _order == null
              ? const EmptyStateWidget(
                  icon: Icons.receipt_long_outlined,
                  title: 'الفاتورة غير موجودة',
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
                                  _order!.customerName,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                  ),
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
                            'التاريخ: ${_order!.orderDate} ${(_order!.dueDate != null) ? '• الاستحقاق: ${_order!.dueDate}' : ''}',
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
                                      label: const Text('تسجيل تحصيل'),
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
                                    label: const Text('عمل مرتجع'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  try {
                                    await InvoicePdfService.instance
                                        .openOrDownloadInvoice(
                                      order: _order!,
                                      items: _items,
                                    );
                                  } catch (e) {
                                    if (context.mounted) {
                                      AppToast.error(
                                          context, 'تعذر إنشاء الفاتورة PDF: $e');
                                    }
                                  }
                                },
                                icon: const Icon(
                                  Icons.picture_as_pdf_outlined,
                                  size: 18,
                                  color: AppColors.brand700,
                                ),
                                label: const Text('تحميل الفاتورة PDF'),
                              ),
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
                          icon: Icons.receipt_outlined,
                        ),
                        KpiCardData(
                          label: 'المحصل',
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
                      'بنود الفاتورة',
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
                        itemBuilder: (context, index) {
                          final i = _items[index];
                          return ListTile(
                            title: Text(i.productName,
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w700)),
                            subtitle: Text(
                              '${formatQty(i.quantity)} × ${formatMoney(i.unitPrice)}',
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
                        'التحصيلات المرتبطة',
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
                                    fontSize: 13,
                                    color: AppColors.successText),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                    if (_returns.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'المرتجعات المرتبطة',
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
                                      fontSize: 13,
                                      color: AppColors.brand700)),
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
