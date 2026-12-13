class PurchaseOrder {
  final int? id;
  final String orderNumber;
  final int supplierId;
  final String supplierName;
  final String orderDate;
  final String? dueDate;
  final String status; // 'completed' | 'cancelled'
  final double subtotal;
  final double discountAmount;
  final double taxAmount;
  final double shippingFees;
  final double grandTotal;
  final String notes;
  final int? memoId;
  final String createdAt;

  final double paidAmount;
  final double returnedAmount;

  const PurchaseOrder({
    this.id,
    required this.orderNumber,
    required this.supplierId,
    this.supplierName = '',
    required this.orderDate,
    this.dueDate,
    this.status = 'completed',
    this.subtotal = 0.0,
    this.discountAmount = 0.0,
    this.taxAmount = 0.0,
    this.shippingFees = 0.0,
    this.grandTotal = 0.0,
    this.notes = '',
    this.memoId,
    required this.createdAt,
    this.paidAmount = 0.0,
    this.returnedAmount = 0.0,
  });

  bool get isCancelled => status == 'cancelled';

  double get remainingBalance {
    if (isCancelled) return 0.0;
    final rem = grandTotal - paidAmount - returnedAmount;
    return rem < 0 ? 0.0 : rem;
  }

  String get derivedPaymentStatus {
    if (isCancelled) return 'cancelled';
    if (remainingBalance <= 0.009) return 'paid';
    if (paidAmount > 0 || returnedAmount > 0) return 'partial';
    return 'unpaid';
  }

  String get paymentStatusLabelAr {
    switch (derivedPaymentStatus) {
      case 'paid':
        return 'مسدد';
      case 'partial':
        return 'جزئي';
      case 'cancelled':
        return 'ملغى';
      default:
        return 'غير مسدد';
    }
  }

  factory PurchaseOrder.fromMap(Map<String, Object?> map) {
    return PurchaseOrder(
      id: map['id'] as int?,
      orderNumber: map['order_number'] as String,
      supplierId: (map['supplier_id'] as num).toInt(),
      supplierName: (map['supplier_name'] as String?) ?? '',
      orderDate: map['order_date'] as String,
      dueDate: map['due_date'] as String?,
      status: (map['status'] as String?) ?? 'completed',
      subtotal: ((map['subtotal'] as num?) ?? 0).toDouble(),
      discountAmount: ((map['discount_amount'] as num?) ?? 0).toDouble(),
      taxAmount: ((map['tax_amount'] as num?) ?? 0).toDouble(),
      shippingFees: ((map['shipping_fees'] as num?) ?? 0).toDouble(),
      grandTotal: ((map['grand_total'] as num?) ?? 0).toDouble(),
      notes: (map['notes'] as String?) ?? '',
      memoId: map['memo_id'] as int?,
      createdAt: (map['created_at'] as String?) ?? '',
      paidAmount: ((map['paid_amount'] as num?) ?? 0).toDouble(),
      returnedAmount: ((map['returned_amount'] as num?) ?? 0).toDouble(),
    );
  }
}

class PurchaseOrderItem {
  final int? id;
  final int? orderId;
  final int productId;
  final String productName;
  final String productSku;
  final double quantity;
  final double unitCost;
  final double discountPercentage;
  final double taxPercentage;
  final double lineTotal;

  const PurchaseOrderItem({
    this.id,
    this.orderId,
    required this.productId,
    this.productName = '',
    this.productSku = '',
    required this.quantity,
    required this.unitCost,
    this.discountPercentage = 0.0,
    this.taxPercentage = 0.0,
    required this.lineTotal,
  });

  factory PurchaseOrderItem.fromMap(Map<String, Object?> map) {
    return PurchaseOrderItem(
      id: map['id'] as int?,
      orderId: map['order_id'] as int?,
      productId: (map['product_id'] as num).toInt(),
      productName: (map['product_name'] as String?) ?? '',
      productSku: (map['product_sku'] as String?) ?? '',
      quantity: (map['quantity'] as num).toDouble(),
      unitCost: (map['unit_cost'] as num).toDouble(),
      discountPercentage: ((map['discount_percentage'] as num?) ?? 0).toDouble(),
      taxPercentage: ((map['tax_percentage'] as num?) ?? 0).toDouble(),
      lineTotal: (map['line_total'] as num).toDouble(),
    );
  }
}

class PurchasePayment {
  final int? id;
  final int supplierId;
  final String supplierName;
  final int? purchaseOrderId;
  final String? orderNumber;
  final double amount;
  final String paymentDate;
  final String paymentMethod;
  final String notes;
  final String createdAt;

  const PurchasePayment({
    this.id,
    required this.supplierId,
    this.supplierName = '',
    this.purchaseOrderId,
    this.orderNumber,
    required this.amount,
    required this.paymentDate,
    this.paymentMethod = 'cash',
    this.notes = '',
    required this.createdAt,
  });

  String get methodLabelAr {
    switch (paymentMethod) {
      case 'bank_transfer':
        return 'تحويل بنكي';
      case 'cheque':
        return 'شيك';
      default:
        return 'نقدي';
    }
  }

  factory PurchasePayment.fromMap(Map<String, Object?> map) {
    return PurchasePayment(
      id: map['id'] as int?,
      supplierId: (map['supplier_id'] as num).toInt(),
      supplierName: (map['supplier_name'] as String?) ?? '',
      purchaseOrderId: map['purchase_order_id'] as int?,
      orderNumber: map['order_number'] as String?,
      amount: (map['amount'] as num).toDouble(),
      paymentDate: map['payment_date'] as String,
      paymentMethod: (map['payment_method'] as String?) ?? 'cash',
      notes: (map['notes'] as String?) ?? '',
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }
}

class PurchaseReturn {
  final int? id;
  final String returnNumber;
  final int purchaseOrderId;
  final String orderNumber;
  final int supplierId;
  final String supplierName;
  final String returnDate;
  final double grandTotal;
  final String notes;
  final String createdAt;

  const PurchaseReturn({
    this.id,
    required this.returnNumber,
    required this.purchaseOrderId,
    this.orderNumber = '',
    required this.supplierId,
    this.supplierName = '',
    required this.returnDate,
    required this.grandTotal,
    this.notes = '',
    required this.createdAt,
  });

  factory PurchaseReturn.fromMap(Map<String, Object?> map) {
    return PurchaseReturn(
      id: map['id'] as int?,
      returnNumber: map['return_number'] as String,
      purchaseOrderId: (map['purchase_order_id'] as num).toInt(),
      orderNumber: (map['order_number'] as String?) ?? '',
      supplierId: (map['supplier_id'] as num).toInt(),
      supplierName: (map['supplier_name'] as String?) ?? '',
      returnDate: map['return_date'] as String,
      grandTotal: (map['grand_total'] as num).toDouble(),
      notes: (map['notes'] as String?) ?? '',
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }
}

class PurchaseReturnItemInput {
  final int productId;
  final double quantity;
  final double unitCost;

  const PurchaseReturnItemInput({
    required this.productId,
    required this.quantity,
    required this.unitCost,
  });
}
