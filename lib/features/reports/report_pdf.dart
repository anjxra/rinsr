import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/formatters.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../orders/orders_provider.dart';
import 'reports_screen.dart';

final NumberFormat _pdfMoneyFormat = NumberFormat('#,##0.##');

String _pdfMoney(double value) => 'PHP ${_pdfMoneyFormat.format(value)}';

/// Builds the owner sales & status PDF report from live Firestore orders.
Future<Uint8List> buildReportPdf({
  required ReportPeriod period,
  required List<Order> orders,
  required String shopLocation,
  String shopName = 'My Laundry Shop',
  DateTime? now,
}) async {
  final resolvedShop =
      shopName.trim().isEmpty ? 'My Laundry Shop' : shopName.trim();
  final doc = pw.Document();
  final generatedAt = now ?? DateTime.now();
  final totalIncome = OrdersProvider.incomeForLastDays(orders, period.days);
  final daily = OrdersProvider.dailyIncome(orders, 7);
  final statusRows = [
    for (final s in OrderStatus.values)
      [
        s.label,
        '${OrdersProvider.countForLastDays(orders, s, period.days)}',
      ],
  ];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Text(
          '$resolvedShop - ${period.label} Report',
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          'Shop location: $shopLocation  |  Generated: ${DateFormat('MMM d, yyyy h:mm a').format(generatedAt)}',
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 20),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                period.incomeLabel,
                style:
                    const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                _pdfMoney(totalIncome),
                style:
                    pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 20),
        pw.Text(
          'Orders per status (${period.label})',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.TableHelper.fromTextArray(
          headers: const ['Status', 'Orders'],
          data: statusRows,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          cellPadding: const pw.EdgeInsets.all(8),
        ),
        pw.SizedBox(height: 20),
        pw.Text(
          'Daily income, last 7 days',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 8),
        pw.TableHelper.fromTextArray(
          headers: const ['Date', 'Day', 'Income'],
          data: [
            for (final entry in daily)
              [
                longDate(entry.key),
                weekdayShort(entry.key),
                _pdfMoney(entry.value),
              ],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
          cellPadding: const pw.EdgeInsets.all(8),
        ),
      ],
    ),
  );

  return doc.save();
}
