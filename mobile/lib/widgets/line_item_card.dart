import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class DraftLineItem {
  int? productId;
  String productName;
  String productSku;
  double availableStock;
  double quantity;
  double unitPrice;
  double discountPercentage;
  double taxPercentage;

  DraftLineItem({
    this.productId,
    this.productName = '',
    this.productSku = '',
    this.availableStock = 0,
    this.quantity = 1,
    this.unitPrice = 0,
    this.discountPercentage = 0,
    this.taxPercentage = 0,
  });

  double get gross => roundMoney(quantity * unitPrice);
  double get discountAmount => roundMoney(gross * (discountPercentage / 100));
  double get afterDiscount => roundMoney(gross - discountAmount);
  double get taxAmount => roundMoney(afterDiscount * (taxPercentage / 100));
  double get lineTotal => roundMoney(afterDiscount + taxAmount);
}

/// Stacked mobile card for Sales, Purchases, and Memo line items (mirrors Django's block md:table-row).
class LineItemCard extends StatelessWidget {
  final int index;
  final DraftLineItem item;
  final String priceLabel;
  final bool showDiscountAndTax;
  final bool checkStockLimit;
  final VoidCallback onPickProduct;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  const LineItemCard({
    super.key,
    required this.index,
    required this.item,
    this.priceLabel = 'السعر',
    this.showDiscountAndTax = true,
    this.checkStockLimit = false,
    required this.onPickProduct,
    required this.onChanged,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final stockExceeded = checkStockLimit &&
        item.productId != null &&
        item.quantity > item.availableStock;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: stockExceeded ? AppColors.dangerBorder : AppColors.slate200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.brand50,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'بند #${index + 1}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.brand700,
                  ),
                ),
              ),
              const Spacer(),
              if (item.productId != null)
                Text(
                  'المتاح: ${formatQty(item.availableStock)}',
                  style: AppTheme.monoStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: stockExceeded
                        ? AppColors.dangerText
                        : AppColors.slate500,
                  ),
                ),
              const SizedBox(width: 8),
              InkWell(
                onTap: onRemove,
                borderRadius: BorderRadius.circular(8),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.delete_outline,
                      size: 18, color: AppColors.deleteRed),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: onPickProduct,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.slate200),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      item.productId == null
                          ? 'اختر الصنف...'
                          : '${item.productName} (${item.productSku})',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: item.productId == null
                            ? FontWeight.w500
                            : FontWeight.w700,
                        color: item.productId == null
                            ? AppColors.slate400
                            : AppColors.slate900,
                      ),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down,
                      color: AppColors.slate400, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: ValueKey('qty_${index}_${item.productId}'),
                  initialValue: formatQty(item.quantity),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'الكمية',
                    fillColor: AppColors.surface,
                  ),
                  onChanged: (v) {
                    item.quantity = double.tryParse(v) ?? 0;
                    onChanged();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextFormField(
                  key: ValueKey('price_${index}_${item.productId}'),
                  initialValue: item.unitPrice.toStringAsFixed(2),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: priceLabel,
                    fillColor: AppColors.surface,
                  ),
                  onChanged: (v) {
                    item.unitPrice = double.tryParse(v) ?? 0;
                    onChanged();
                  },
                ),
              ),
            ],
          ),
          if (showDiscountAndTax) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    key: ValueKey('disc_${index}_${item.productId}'),
                    initialValue: formatQty(item.discountPercentage),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'خصم %',
                      fillColor: AppColors.surface,
                    ),
                    onChanged: (v) {
                      item.discountPercentage = double.tryParse(v) ?? 0;
                      onChanged();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    key: ValueKey('tax_${index}_${item.productId}'),
                    initialValue: formatQty(item.taxPercentage),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'ضريبة %',
                      fillColor: AppColors.surface,
                    ),
                    onChanged: (v) {
                      item.taxPercentage = double.tryParse(v) ?? 0;
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
          ],
          if (stockExceeded) ...[
            const SizedBox(height: 6),
            Text(
              'الكمية المطلوبة أكبر من المتاح في المخزن (${formatQty(item.availableStock)})',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.dangerText,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'إجمالي البند',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.slate500,
                ),
              ),
              Text(
                formatMoney(item.lineTotal),
                style: AppTheme.monoStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.brand700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
