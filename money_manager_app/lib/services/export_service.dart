import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models.dart';

final _csvDate = DateFormat('yyyy-MM-dd HH:mm');
final _pdfDate = DateFormat('dd/MM/yyyy hh:mm a');

String _csvEscape(String value) {
  if (value.contains(',') ||
      value.contains('"') ||
      value.contains('\n') ||
      value.contains('\r')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}

/// Builds a UTF-8 CSV (with BOM so Excel displays ₹ and Tamil cleanly).
String buildCsv(List<MainTransaction> transactions) {
  final sb = StringBuffer('\uFEFF');
  sb.writeln(
    'Main Title,Main Category,Main Amount,Main Date,Path,Level,Entry Title,Type,Category,Payment Mode,Entry Amount,Nested Entries,Note,Entry Date',
  );

  for (final tx in transactions) {
    final mainTitle = _csvEscape(tx.title);
    final mainCat = _csvEscape(tx.category.label);
    final mainAmt = tx.amount.toStringAsFixed(2);
    final mainDate = _csvEscape(_csvDate.format(tx.dateTime));

    if (tx.items.isEmpty) {
      sb.writeln([
        mainTitle,
        mainCat,
        mainAmt,
        mainDate,
        mainTitle,
        '0',
        '',
        'Main',
        mainCat,
        '',
        mainAmt,
        '0',
        _csvEscape(tx.note),
        mainDate,
      ].join(','));
      continue;
    }

    for (final (entry, ancestors) in walkWithAncestors(tx.items)) {
      final path = [tx.title, ...ancestors.map((a) => a.title), entry.title]
          .join(' > ');
      sb.writeln([
        mainTitle,
        mainCat,
        mainAmt,
        mainDate,
        _csvEscape(path),
        '${ancestors.length + 1}',
        _csvEscape(entry.title),
        entry.isCredit ? 'Credit' : 'Debit',
        _csvEscape(entry.category.label),
        _csvEscape(entry.paymentMode.label),
        entry.effectiveAmount.toStringAsFixed(2),
        '${entry.descendantCount}',
        _csvEscape(entry.note),
        _csvEscape(_csvDate.format(entry.dateTime)),
      ].join(','));
    }
  }
  return sb.toString();
}

/// Replaces ₹ with "Rs." and strips non-Latin1 characters so the built-in
/// Helvetica PDF font never throws on Unicode/Tamil glyphs.
String _pdfSafe(String s) {
  final replaced = s
      .replaceAll('₹', 'Rs.')
      .replaceAll('—', '-')
      .replaceAll('–', '-')
      .replaceAll('‘', "'")
      .replaceAll('’', "'")
      .replaceAll('“', '"')
      .replaceAll('”', '"');
  final buf = StringBuffer();
  for (final rune in replaced.runes) {
    if (rune == 0x0A || rune == 0x0D || rune == 0x09 || (rune >= 0x20 && rune <= 0xFF)) {
      buf.writeCharCode(rune);
    } else {
      buf.write('?');
    }
  }
  return buf.toString();
}

String _pdfMoney(double v) {
  final fmt = NumberFormat.currency(locale: 'en_IN', symbol: 'Rs. ', decimalDigits: 2);
  return fmt.format(v);
}

/// Builds a styled A4 multi-page PDF statement for [transactions].
Future<Uint8List> buildPdfBytes(
  List<MainTransaction> transactions, {
  String? reportTitle,
}) async {
  final doc = pw.Document();
  final totalCredit = transactions.fold<double>(0, (s, t) => s + t.credit);
  final totalDebit = transactions.fold<double>(0, (s, t) => s + t.debit);
  final totalBalance = transactions.fold<double>(0, (s, t) => s + t.balance);

  final primary = PdfColor.fromInt(0xFF6C2BD9);
  final accent = PdfColor.fromInt(0xFFEC4899);
  final green = PdfColor.fromInt(0xFF059669);
  final red = PdfColor.fromInt(0xFFDC2626);
  final lightBg = PdfColor.fromInt(0xFFF3F6FA);
  final border = PdfColor.fromInt(0xFFE2E8F0);
  final muted = PdfColor.fromInt(0xFF64748B);

  pw.Widget kpiCard(String label, String value, PdfColor valueColor) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          color: lightBg,
          borderRadius: pw.BorderRadius.circular(8),
          border: pw.Border.all(color: border, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(fontSize: 9, color: muted, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              value,
              style: pw.TextStyle(fontSize: 13, color: valueColor, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(28),
      footer: (ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: border, width: 0.5)),
        ),
        child: pw.Text(
          'Money Manager  |  Page ${ctx.pageNumber} of ${ctx.pagesCount}',
          style: pw.TextStyle(fontSize: 8, color: muted),
        ),
      ),
      build: (ctx) => [
        // Header Banner
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(18),
          decoration: pw.BoxDecoration(
            gradient: pw.LinearGradient(
              colors: [primary, accent],
              begin: pw.Alignment.topLeft,
              end: pw.Alignment.bottomRight,
            ),
            borderRadius: pw.BorderRadius.circular(10),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Money Manager Statement',
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (reportTitle != null && reportTitle.trim().isNotEmpty) ...[
                pw.SizedBox(height: 4),
                pw.Text(
                  _pdfSafe(reportTitle.trim()),
                  style: const pw.TextStyle(color: PdfColors.white, fontSize: 12),
                ),
              ],
              pw.SizedBox(height: 6),
              pw.Text(
                'Generated: ${_pdfDate.format(DateTime.now())}',
                style: pw.TextStyle(
                  color: PdfColor.fromInt(0xE6FFFFFF),
                  fontSize: 9,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 16),

        // KPI Row
        pw.Row(
          children: [
            kpiCard('Total Balance', _pdfMoney(totalBalance), totalBalance >= 0 ? green : red),
            pw.SizedBox(width: 10),
            kpiCard('Total Credit', _pdfMoney(totalCredit), green),
            pw.SizedBox(width: 10),
            kpiCard('Total Debit', _pdfMoney(totalDebit), red),
          ],
        ),
        pw.SizedBox(height: 18),

        if (transactions.isEmpty)
          pw.Container(
            padding: const pw.EdgeInsets.all(20),
            alignment: pw.Alignment.center,
            child: pw.Text('No transactions found.', style: pw.TextStyle(color: muted)),
          ),

        // Per-transaction sections
        for (final tx in transactions) ...[
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: pw.BoxDecoration(
              color: lightBg,
              borderRadius: const pw.BorderRadius.vertical(top: pw.Radius.circular(6)),
              border: pw.Border.all(color: border, width: 0.7),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        _pdfSafe(tx.title),
                        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        _pdfSafe(
                          '${tx.category.label}  |  ${_pdfDate.format(tx.dateTime)}${tx.note.isNotEmpty ? '  |  ${tx.note}' : ''}',
                        ),
                        style: pw.TextStyle(fontSize: 8.5, color: muted),
                      ),
                    ],
                  ),
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Base: ${_pdfMoney(tx.amount)}',
                      style: pw.TextStyle(fontSize: 8.5, color: muted),
                    ),
                    pw.Text(
                      'Bal: ${_pdfMoney(tx.balance)}',
                      style: pw.TextStyle(
                        fontSize: 10,
                        fontWeight: pw.FontWeight.bold,
                        color: tx.balance >= 0 ? green : red,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (tx.items.isNotEmpty)
            pw.TableHelper.fromTextArray(
              border: pw.TableBorder.all(color: border, width: 0.5),
              headerDecoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFE9EEF5)),
              headerStyle: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
              cellStyle: const pw.TextStyle(fontSize: 8.5),
              cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              columnWidths: {
                0: const pw.FlexColumnWidth(2.1),
                1: const pw.FlexColumnWidth(2.6),
                2: const pw.FlexColumnWidth(1.4),
                3: const pw.FlexColumnWidth(1.1),
                4: const pw.FlexColumnWidth(1.0),
                5: const pw.FlexColumnWidth(1.7),
              },
              headers: const ['Date', 'Title', 'Category', 'Mode', 'Type', 'Amount'],
              data: [
                for (final (e, ancestors) in walkWithAncestors(tx.items))
                  [
                    _pdfDate.format(e.dateTime),
                    '${'    ' * ancestors.length}${ancestors.isEmpty ? '' : '> '}${_pdfSafe(e.title)}${e.hasChildren ? ' (${e.children.length})' : ''}',
                    _pdfSafe(e.category.label),
                    _pdfSafe(e.paymentMode.label),
                    e.isCredit ? 'Credit' : 'Debit',
                    '${e.isCredit ? '+' : '-'} ${_pdfMoney(e.effectiveAmount)}',
                  ],
              ],
              cellAlignments: {
                5: pw.Alignment.centerRight,
              },
            )
          else
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(8),
              decoration: pw.BoxDecoration(
                border: pw.Border(
                  left: pw.BorderSide(color: border, width: 0.7),
                  right: pw.BorderSide(color: border, width: 0.7),
                ),
              ),
              child: pw.Text(
                'No credit/debit entries recorded.',
                style: pw.TextStyle(fontSize: 8.5, color: muted, fontStyle: pw.FontStyle.italic),
              ),
            ),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: const pw.BorderRadius.vertical(bottom: pw.Radius.circular(6)),
              border: pw.Border.all(color: border, width: 0.7),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Text(
                  'Credit: ${_pdfMoney(tx.credit)}',
                  style: pw.TextStyle(fontSize: 8.5, color: green, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(width: 14),
                pw.Text(
                  'Debit: ${_pdfMoney(tx.debit)}',
                  style: pw.TextStyle(fontSize: 8.5, color: red, fontWeight: pw.FontWeight.bold),
                ),
                pw.SizedBox(width: 14),
                pw.Text(
                  'Balance: ${_pdfMoney(tx.balance)}',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    color: tx.balance >= 0 ? green : red,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 14),
        ],
      ],
    ),
  );

  return doc.save();
}

/// Writes [bytes] to a temp file and opens the native share sheet.
Future<void> shareBytesAsFile({
  required String fileName,
  required List<int> bytes,
  required String subject,
}) async {
  final dir = await getTemporaryDirectory();
  final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final file = File(p.join(dir.path, safeName));
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path)],
      subject: subject,
    ),
  );
}
