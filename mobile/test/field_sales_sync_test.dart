import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:wea_flutter_app/db/app_database.dart';
import 'package:wea_flutter_app/features/sales/sales_models.dart';
import 'package:wea_flutter_app/features/visits/visits_service.dart';
import 'package:wea_flutter_app/services/invoice_pdf_service.dart';
import 'package:wea_flutter_app/services/sync_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  test('Offline visit seeding, GPS check-in queuing, and PDF invoice generation', () async {
    final rawDb = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    final appDb = await AppDatabase.openForTesting(rawDb);

    final visitsService = VisitsService(appDb);
    final visits = await visitsService.listVisits();
    expect(visits.length, 3);
    expect(visits.first.status, 'pending');

    // Offline GPS check-in updates local visit and queues sync item
    final coords = await visitsService.checkInVisit(visits.first, notes: 'وصلت الصيدلية');
    expect(coords.latitude, isNonZero);
    expect(coords.longitude, isNonZero);

    final updated = await visitsService.listVisits();
    expect(updated.first.status, 'checked_in');
    expect(updated.first.checkInLat, isNotNull);

    final pending = await SyncService.instance.refreshPendingCount(appDb);
    expect(pending, greaterThanOrEqualTo(1));

    // Local PDF invoice generation produces valid %PDF bytes
    final order = SalesOrder(
      id: 1,
      orderNumber: 'SO-2026-0001',
      customerId: 1,
      customerName: 'Al-Shifa Pharmacy',
      orderDate: '2026-12-13',
      status: 'completed',
      subtotal: 500.0,
      discountAmount: 50.0,
      grandTotal: 450.0,
      paidAmount: 200.0,
      createdAt: '2026-12-13T09:00:00',
    );
    final pdfBytes = await InvoicePdfService.instance.buildLocalInvoicePdf(
      order: order,
      items: const [
        SalesOrderItem(
          productId: 1,
          productSku: 'MED-001',
          productName: 'Augmentin 1g',
          quantity: 5,
          unitPrice: 100.0,
          lineTotal: 500.0,
        ),
      ],
    );
    expect(pdfBytes.length, greaterThan(500));
    expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');

    await appDb.close();
  });
}
