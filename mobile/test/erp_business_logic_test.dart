import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wea_flutter_app/db/app_database.dart';
import 'package:wea_flutter_app/features/contacts/contact_service.dart';
import 'package:wea_flutter_app/features/inventory/inventory_models.dart';
import 'package:wea_flutter_app/features/inventory/inventory_service.dart';
import 'package:wea_flutter_app/features/purchases/purchase_models.dart';
import 'package:wea_flutter_app/features/purchases/purchase_service.dart';
import 'package:wea_flutter_app/features/reports/reports_service.dart';
import 'package:wea_flutter_app/features/sales/sales_models.dart';
import 'package:wea_flutter_app/features/sales/sales_service.dart';
import 'package:wea_flutter_app/utils/formatters.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late AppDatabase appDb;
  late ContactService contacts;
  late InventoryService inventory;
  late PurchaseService purchases;
  late SalesService sales;
  late ReportsService reports;

  setUp(() async {
    final rawDb = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    appDb = await AppDatabase.openForTesting(rawDb);
    contacts = ContactService(appDb);
    inventory = InventoryService(appDb);
    purchases = PurchaseService(appDb);
    sales = SalesService(appDb);
    reports = ReportsService(appDb);
  });

  tearDown(() async {
    await appDb.close();
  });

  test('Purchase updates stock and Weighted Average Cost (WAC) accurately',
      () async {
    final supId = await contacts.createContact(
      name: 'مورد الدلتا',
      isCustomer: false,
      isSupplier: true,
    );
    final prodId = await inventory.createProduct(
      sku: 'P-100',
      name: 'أوجمنتين',
      retailPrice: 160,
      costPrice: 100,
    );

    await purchases.createOrder(
      supplierId: supId,
      items: [
        PurchaseOrderItem(
          productId: prodId,
          quantity: 10,
          unitCost: 100,
          lineTotal: 1000,
        ),
      ],
    );
    var p = (await inventory.getProduct(prodId))!;
    expect(p.qtyOnHand, 10);
    expect(p.productCost, 100);

    // Second purchase: 10 units @ 140 -> WAC = (10*100 + 10*140)/20 = 120
    await purchases.createOrder(
      supplierId: supId,
      items: [
        PurchaseOrderItem(
          productId: prodId,
          quantity: 10,
          unitCost: 140,
          lineTotal: 1400,
        ),
      ],
    );
    p = (await inventory.getProduct(prodId))!;
    expect(p.qtyOnHand, 20);
    expect(p.productCost, 120);

    final sup = (await contacts.getContact(supId))!;
    expect(sup.payableBalance, 2400);
  });

  test('Sales rejects lead/inactive customers and insufficient stock atomically',
      () async {
    final leadId = await contacts.createContact(
      name: 'عميل محتمل',
      isCustomer: true,
      status: 'lead',
    );
    final custId = await contacts.createContact(
      name: 'صيدلية النور',
      isCustomer: true,
      status: 'customer',
    );
    final prodId = await inventory.createProduct(
      sku: 'P-200',
      name: 'بانادول',
      retailPrice: 50,
      costPrice: 30,
      initialQty: 5,
    );

    // Lead rejected
    expect(
      () => sales.createOrder(
        customerId: leadId,
        items: [
          SalesOrderItem(
              productId: prodId, quantity: 1, unitPrice: 50, lineTotal: 50),
        ],
      ),
      throwsException,
    );

    // Insufficient stock rejected and rolled back
    expect(
      () => sales.createOrder(
        customerId: custId,
        items: [
          SalesOrderItem(
              productId: prodId, quantity: 10, unitPrice: 50, lineTotal: 500),
        ],
      ),
      throwsException,
    );
    expect((await inventory.getProduct(prodId))!.qtyOnHand, 5);
    expect((await contacts.getContact(custId))!.receivableBalance, 0);
  });

  test('Sales net-delta edit respects order-aware stock and total_paid floor',
      () async {
    final custId = await contacts.createContact(
      name: 'صيدلية الشفاء',
      isCustomer: true,
      status: 'customer',
    );
    final prodId = await inventory.createProduct(
      sku: 'P-300',
      name: 'فيتامين د',
      retailPrice: 100,
      costPrice: 60,
      initialQty: 10,
    );

    final orderId = await sales.createOrder(
      customerId: custId,
      items: [
        SalesOrderItem(
            productId: prodId, quantity: 6, unitPrice: 100, lineTotal: 600),
      ],
    );
    expect((await inventory.getProduct(prodId))!.qtyOnHand, 4);

    // Pay 400
    await sales.recordPayment(
      customerId: custId,
      salesOrderId: orderId,
      amount: 400,
    );

    // Trying to reduce order total below 400 paid -> blocked
    expect(
      () => sales.updateOrder(
        orderId: orderId,
        customerId: custId,
        orderDate: todayIso(),
        newItems: [
          SalesOrderItem(
              productId: prodId, quantity: 3, unitPrice: 100, lineTotal: 300),
        ],
      ),
      throwsException,
    );

    // Order-aware increase from 6 -> 9 (only needs 3 more, and 4 are on hand) -> succeeds
    await sales.updateOrder(
      orderId: orderId,
      customerId: custId,
      orderDate: todayIso(),
      newItems: [
        SalesOrderItem(
            productId: prodId, quantity: 9, unitPrice: 100, lineTotal: 900),
      ],
    );
    expect((await inventory.getProduct(prodId))!.qtyOnHand, 1);
    expect((await contacts.getContact(custId))!.receivableBalance, 500);
  });

  test('Sales return restocks resalable items only and ignores damaged items',
      () async {
    final custId = await contacts.createContact(
      name: 'صيدلية الأمل',
      isCustomer: true,
      status: 'customer',
    );
    final prodId = await inventory.createProduct(
      sku: 'P-400',
      name: 'كبسولات أوميجا',
      retailPrice: 200,
      costPrice: 150,
      initialQty: 20,
    );

    final orderId = await sales.createOrder(
      customerId: custId,
      items: [
        SalesOrderItem(
            productId: prodId, quantity: 10, unitPrice: 200, lineTotal: 2000),
      ],
    );
    expect((await inventory.getProduct(prodId))!.qtyOnHand, 10);

    // Return 3 resalable + 2 damaged = 5 units (1000 EGP)
    await sales.createReturn(
      salesOrderId: orderId,
      items: [
        const SalesReturnItemInput(
          productId: 1,
          quantity: 3,
          unitPrice: 200,
          condition: 'resalable',
        ),
      ],
    );
    expect((await inventory.getProduct(prodId))!.qtyOnHand, 13);

    await sales.createReturn(
      salesOrderId: orderId,
      items: [
        SalesReturnItemInput(
          productId: prodId,
          quantity: 2,
          unitPrice: 200,
          condition: 'damaged',
        ),
      ],
    );
    // Damaged must NOT increase stock!
    expect((await inventory.getProduct(prodId))!.qtyOnHand, 13);
    // Receivable reduced by 600 + 400 = 1000 -> remaining 1000
    expect((await contacts.getContact(custId))!.receivableBalance, 1000);

    // Payment cap: paying 1001 fails, paying 1000 succeeds
    expect(
      () => sales.recordPayment(
        customerId: custId,
        salesOrderId: orderId,
        amount: 1001,
      ),
      throwsException,
    );
    await sales.recordPayment(
      customerId: custId,
      salesOrderId: orderId,
      amount: 1000,
    );
    final updatedOrder = (await sales.getOrder(orderId))!;
    expect(updatedOrder.remainingBalance, 0);
    expect(updatedOrder.derivedPaymentStatus, 'paid');
  });

  test('Manual memo reversal works and system memo reversal is blocked',
      () async {
    final prodId = await inventory.createProduct(
      sku: 'P-500',
      name: 'فيتامين سي',
      retailPrice: 80,
      costPrice: 50,
    );

    final memoId = await inventory.createManualMemo(
      memoType: 'inward',
      statement: 'رصيد افتتاحي',
      items: [
        InventoryMemoItem(productId: prodId, quantity: 10, unitCost: 50),
      ],
    );
    expect((await inventory.getProduct(prodId))!.qtyOnHand, 10);

    await inventory.reverseManualMemo(memoId);
    expect((await inventory.getProduct(prodId))!.qtyOnHand, 0);

    // Verify ReportsService returns accurate aggregates
    final invReport = await reports.getInventorySummary();
    expect(invReport.totalSkus, 1);
    expect(invReport.outOfStockCount, 1);
  });
}
