import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../features/sales/sales_models.dart';
import 'auth_service.dart';

/// Downloads a PDF invoice from Django backend when online & synced,
/// or generates a clean local branded PDF invoice offline via `pdf` + `printing`.
class InvoicePdfService {
  InvoicePdfService._();
  static final InvoicePdfService instance = InvoicePdfService._();

  Future<void> openOrDownloadInvoice({
    required SalesOrder order,
    required List<SalesOrderItem> items,
    int? remoteOrderId,
  }) async {
    Uint8List? pdfBytes;

    // 1. Try downloading from Django backend if online & authenticated
    if (remoteOrderId != null && await AuthService.instance.hasServerSession()) {
      try {
        final res = await AuthService.instance.authenticatedRequest(
          'GET',
          '/api/orders/$remoteOrderId/invoice.pdf',
        );
        if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
          pdfBytes = res.bodyBytes;
        }
      } catch (_) {
        // Fallback to local offline PDF generation
      }
    }

    // 2. Offline / local PDF generation
    pdfBytes ??= await buildLocalInvoicePdf(order: order, items: items);

    await Printing.layoutPdf(
      name: 'invoice-${order.orderNumber}.pdf',
      onLayout: (_) async => pdfBytes!,
    );
  }

  Future<Uint8List> buildLocalInvoicePdf({
    required SalesOrder order,
    required List<SalesOrderItem> items,
  }) async {
    final doc = pw.Document();
    final brandTeal = PdfColor.fromHex('#27BEBE');
    final brandDark = PdfColor.fromHex('#1A8B8B');
    final slate100 = PdfColor.fromHex('#F1F5F9');
    final slate200 = PdfColor.fromHex('#E2E8F0');
    final slate600 = PdfColor.fromHex('#475569');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (context) => [
          // Branded Header
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              color: brandTeal,
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'WEA PHARMA — SALES INVOICE',
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 16,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Field Sales Rep Management System',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      order.orderNumber,
                      style: pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'Date: ${order.orderDate}',
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 9,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // Customer & Status Box
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: slate100,
              border: pw.Border.all(color: slate200),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('CUSTOMER',
                        style: pw.TextStyle(
                            fontSize: 8,
                            color: slate600,
                            fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      order.customerName.isNotEmpty
                          ? order.customerName
                          : 'Customer #${order.customerId}',
                      style: pw.TextStyle(
                          fontSize: 11, fontWeight: pw.FontWeight.bold),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('STATUS',
                        style: pw.TextStyle(
                            fontSize: 8,
                            color: slate600,
                            fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      order.status.toUpperCase(),
                      style: pw.TextStyle(
                          fontSize: 10,
                          color: brandDark,
                          fontWeight: pw.FontWeight.bold),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),

          // Items Table
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
              fontSize: 9,
            ),
            headerDecoration: pw.BoxDecoration(color: brandDark),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            headers: ['#', 'SKU', 'Item', 'Qty', 'Unit Price', 'Total (EGP)'],
            data: List.generate(items.length, (i) {
              final it = items[i];
              return [
                '${i + 1}',
                it.productSku,
                it.productName,
                it.quantity.toStringAsFixed(0),
                it.unitPrice.toStringAsFixed(2),
                it.lineTotal.toStringAsFixed(2),
              ];
            }),
          ),
          pw.SizedBox(height: 16),

          // Totals Summary
          pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Container(
              width: 220,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: slate100,
                border: pw.Border.all(color: slate200),
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Column(
                children: [
                  _summaryRow('Subtotal:', '${order.subtotal.toStringAsFixed(2)} EGP'),
                  _summaryRow('Discount:', '-${order.discountAmount.toStringAsFixed(2)} EGP'),
                  pw.Divider(color: brandTeal),
                  _summaryRow(
                    'Grand Total:',
                    '${order.grandTotal.toStringAsFixed(2)} EGP',
                    bold: true,
                    color: brandDark,
                  ),
                  _summaryRow('Paid:', '${order.paidAmount.toStringAsFixed(2)} EGP'),
                  _summaryRow(
                    'Remaining:',
                    '${order.remainingBalance.toStringAsFixed(2)} EGP',
                    bold: true,
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 24),
          pw.Center(
            child: pw.Text(
              'Generated offline by WEA Field Sales Mobile App',
              style: pw.TextStyle(fontSize: 8, color: slate600),
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  pw.Widget _summaryRow(
    String label,
    String value, {
    bool bold = false,
    PdfColor? color,
  }) {
    final style = pw.TextStyle(
      fontSize: bold ? 10 : 9,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text(value, style: style),
        ],
      ),
    );
  }
}
