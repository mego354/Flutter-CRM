import '../features/contacts/contact_service.dart';
import '../features/inventory/inventory_service.dart';
import '../features/purchases/purchase_models.dart';
import '../features/purchases/purchase_service.dart';
import '../features/sales/sales_models.dart';
import '../features/sales/sales_service.dart';
import 'app_database.dart';

/// Populates realistic Arabic pharma demo data ONLY when the database is empty.
Future<void> seedInitialDataIfEmpty([AppDatabase? dbProvider]) async {
  final provider = dbProvider ?? AppDatabase.instance;
  final db = await provider.database;
  final prodCount = (await db.rawQuery('SELECT COUNT(*) AS c FROM products'))
          .first['c'] as int? ??
      0;
  final contactCount = (await db.rawQuery('SELECT COUNT(*) AS c FROM contacts'))
          .first['c'] as int? ??
      0;
  if (prodCount > 0 || contactCount > 0) return;

  final contactService = ContactService(provider);
  final invService = InventoryService(provider);
  final purchaseService = PurchaseService(provider);
  final salesService = SalesService(provider);

  // Contacts
  final cust1 = await contactService.createContact(
    name: 'صيدلية الشفاء الحديثة',
    isCustomer: true,
    status: 'customer',
    mobile: '01001234567',
    address: 'مدينة نصر، القاهرة',
    creditLimit: 25000,
  );
  final cust2 = await contactService.createContact(
    name: 'صيدليات الأمل الطبية',
    isCustomer: true,
    status: 'customer',
    mobile: '01122334455',
    address: 'المعادي، القاهرة',
    creditLimit: 15000,
  );
  await contactService.createContact(
    name: 'مركز النور الطبي',
    isCustomer: true,
    status: 'lead',
    mobile: '01233445566',
    address: 'الدقي، الجيزة',
  );
  final sup1 = await contactService.createContact(
    name: 'شركة الدلتا لتوزيع الأدوية',
    isCustomer: false,
    isSupplier: true,
    status: 'customer',
    mobile: '01099887766',
    address: 'العبور، القليوبية',
  );

  // Products
  final p1 = await invService.createProduct(
    sku: 'WEA-001',
    name: 'أوجمنتين 1 جم أقراص',
    categoryName: 'مضادات حيوية',
    retailPrice: 125.00,
    costPrice: 90.00,
    lowStockThreshold: 15,
  );
  final p2 = await invService.createProduct(
    sku: 'WEA-002',
    name: 'بانادول إكسترا 24 قرص',
    categoryName: 'مسكنات',
    retailPrice: 55.00,
    costPrice: 38.00,
    lowStockThreshold: 20,
  );
  final p3 = await invService.createProduct(
    sku: 'WEA-003',
    name: 'فيتامين د3 5000 وحدة',
    categoryName: 'فيتامينات',
    retailPrice: 180.00,
    costPrice: 120.00,
    lowStockThreshold: 10,
  );

  // Initial Purchase to stock warehouse + WAC
  final po1 = await purchaseService.createOrder(
    supplierId: sup1,
    items: [
      PurchaseOrderItem(
          productId: p1, quantity: 50, unitCost: 90, lineTotal: 4500),
      PurchaseOrderItem(
          productId: p2, quantity: 80, unitCost: 38, lineTotal: 3040),
      PurchaseOrderItem(
          productId: p3, quantity: 12, unitCost: 120, lineTotal: 1440),
    ],
    notes: 'توريد أولي للمخزن الرئيسي',
  );
  await purchaseService.recordPayment(
    supplierId: sup1,
    purchaseOrderId: po1,
    amount: 5000,
    paymentMethod: 'bank_transfer',
    notes: 'دفعة تحت الحساب',
  );

  // Sample Sales
  final so1 = await salesService.createOrder(
    customerId: cust1,
    items: [
      SalesOrderItem(
          productId: p1, quantity: 20, unitPrice: 125, lineTotal: 2500),
      SalesOrderItem(
          productId: p2, quantity: 30, unitPrice: 55, lineTotal: 1650),
    ],
    notes: 'طلبية شهرية',
  );
  await salesService.recordPayment(
    customerId: cust1,
    salesOrderId: so1,
    amount: 2500,
    paymentMethod: 'cash',
    notes: 'تحصيل نقدي عند التسليم',
  );

  await salesService.createOrder(
    customerId: cust2,
    items: [
      SalesOrderItem(
          productId: p3, quantity: 5, unitPrice: 180, lineTotal: 900),
    ],
  );
}
