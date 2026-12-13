class Product {
  final int? id;
  final String sku;
  final String name;
  final String categoryName;
  final String unit;
  final double retailPrice;
  final double costPrice;
  final double taxPercentage;
  final double lowStockThreshold;
  final bool isActive;
  final String createdAt;

  // Joined stock info when fetched with inventory_stock
  final double qtyOnHand;
  final double productCost;

  const Product({
    this.id,
    required this.sku,
    required this.name,
    this.categoryName = 'أدوية عامة',
    this.unit = 'عبوة',
    this.retailPrice = 0.0,
    this.costPrice = 0.0,
    this.taxPercentage = 0.0,
    this.lowStockThreshold = 10.0,
    this.isActive = true,
    required this.createdAt,
    this.qtyOnHand = 0.0,
    this.productCost = 0.0,
  });

  double get totalCostValue => qtyOnHand * productCost;
  double get totalRetailValue => qtyOnHand * retailPrice;

  String get stockStatus {
    if (qtyOnHand <= 0) return 'out';
    if (qtyOnHand <= lowStockThreshold) return 'low';
    return 'in_stock';
  }

  String get stockStatusLabelAr {
    switch (stockStatus) {
      case 'out':
        return 'نفد المخزون';
      case 'low':
        return 'رصيد منخفض';
      default:
        return 'متوفر';
    }
  }

  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      id: map['id'] as int?,
      sku: map['sku'] as String,
      name: map['name'] as String,
      categoryName: (map['category_name'] as String?) ?? 'أدوية عامة',
      unit: (map['unit'] as String?) ?? 'عبوة',
      retailPrice: ((map['retail_price'] as num?) ?? 0).toDouble(),
      costPrice: ((map['cost_price'] as num?) ?? 0).toDouble(),
      taxPercentage: ((map['tax_percentage'] as num?) ?? 0).toDouble(),
      lowStockThreshold: ((map['low_stock_threshold'] as num?) ?? 10).toDouble(),
      isActive: ((map['is_active'] as num?) ?? 1) == 1,
      createdAt: (map['created_at'] as String?) ?? '',
      qtyOnHand: ((map['qty_on_hand'] as num?) ?? 0).toDouble(),
      productCost:
          ((map['product_cost'] as num?) ?? (map['cost_price'] as num?) ?? 0)
              .toDouble(),
    );
  }
}

class InventoryMemo {
  final int? id;
  final String memoNumber;
  final String memoType; // 'inward' | 'outward'
  final String memoDate;
  final String statement;
  final String notes;
  final String status; // 'applied' | 'reversed'
  final String linkedType; // 'manual' | 'sale' | 'sale_return' | 'purchase' | 'purchase_return'
  final int? linkedId;
  final String createdAt;
  final int itemsCount;
  final double totalQuantity;

  const InventoryMemo({
    this.id,
    required this.memoNumber,
    required this.memoType,
    required this.memoDate,
    required this.statement,
    this.notes = '',
    this.status = 'applied',
    this.linkedType = 'manual',
    this.linkedId,
    required this.createdAt,
    this.itemsCount = 0,
    this.totalQuantity = 0.0,
  });

  bool get isManual => linkedType == 'manual';
  bool get isReversed => status == 'reversed';

  String get typeLabelAr => memoType == 'inward' ? 'إذن إضافة' : 'إذن صرف';

  String get sourceLabelAr {
    switch (linkedType) {
      case 'sale':
        return 'فاتورة مبيعات';
      case 'sale_return':
        return 'مرتجع مبيعات';
      case 'purchase':
        return 'فاتورة مشتريات';
      case 'purchase_return':
        return 'مرتجع مشتريات';
      default:
        return 'يدوي';
    }
  }

  factory InventoryMemo.fromMap(Map<String, Object?> map) {
    return InventoryMemo(
      id: map['id'] as int?,
      memoNumber: map['memo_number'] as String,
      memoType: map['memo_type'] as String,
      memoDate: map['memo_date'] as String,
      statement: map['statement'] as String,
      notes: (map['notes'] as String?) ?? '',
      status: (map['status'] as String?) ?? 'applied',
      linkedType: (map['linked_type'] as String?) ?? 'manual',
      linkedId: map['linked_id'] as int?,
      createdAt: (map['created_at'] as String?) ?? '',
      itemsCount: ((map['items_count'] as num?) ?? 0).toInt(),
      totalQuantity: ((map['total_quantity'] as num?) ?? 0).toDouble(),
    );
  }
}

class InventoryMemoItem {
  final int? id;
  final int? memoId;
  final int productId;
  final String productName;
  final String productSku;
  final double quantity;
  final double unitCost;

  const InventoryMemoItem({
    this.id,
    this.memoId,
    required this.productId,
    this.productName = '',
    this.productSku = '',
    required this.quantity,
    required this.unitCost,
  });

  factory InventoryMemoItem.fromMap(Map<String, Object?> map) {
    return InventoryMemoItem(
      id: map['id'] as int?,
      memoId: map['memo_id'] as int?,
      productId: (map['product_id'] as num).toInt(),
      productName: (map['product_name'] as String?) ?? '',
      productSku: (map['product_sku'] as String?) ?? '',
      quantity: (map['quantity'] as num).toDouble(),
      unitCost: ((map['unit_cost'] as num?) ?? 0).toDouble(),
    );
  }
}
