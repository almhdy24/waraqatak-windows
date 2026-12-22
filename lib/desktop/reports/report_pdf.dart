import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../localization/app_localizations.dart';
import '../../localization/report_strings.dart';
import '../../models/business.dart';
import '../../services/access/access_guard.dart';
import '../../services/access/permission_registry.dart';
import '../../services/pdf/pdf_font_data.dart';
import '../../services/pdf/pdf_fonts.dart';
import '../../services/pdf/pdf_text_utils.dart';

/// One printed table row.
class PdfLine {
  const PdfLine(this.cells, {this.strong = false, this.shaded = false});
  final List<String> cells;
  final bool strong;
  final bool shaded;
}

/// Everything a desktop report printout shows.
class ReportPrint {
  const ReportPrint({
    required this.title,
    required this.headers,
    required this.numeric,
    required this.flex,
    required this.lines,
    this.totals,
    this.rangeText,
    this.filters = const [],
    this.printedBy,
    this.kpis = const [],
    this.signatures = false,
  });

  final String title;
  final List<String> headers;
  final List<bool> numeric;
  final List<double> flex;
  final List<PdfLine> lines;
  final List<String>? totals;
  final String? rangeText;
  final List<String> filters;
  final String? printedBy;
  final List<(String, String)> kpis;
  final bool signatures;
}

/// A4 (or chosen) report PDF: company name and logo, title, period, every
/// active filter, printed-by and time, the column header repeated on every
/// page (rows never split), group subtotals, grand total, page X of Y and
/// optional signature lines. Tajawal is embedded; digits are Western.
Future<Uint8List> buildReportPdf({
  required Business business,
  required AppLocalizations l,
  required ReportPrint data,
  PdfPageFormat format = PdfPageFormat.a4,
  bool landscape = false,
  double margin = 28,
  bool compress = true,
}) async {
  AccessGuard.require(PermissionRegistry.reportsExportPdf);
  final (regularData, boldData) = await PdfFontData.load();
  final regular = ArabicTtfFont(regularData);
  final bold = ArabicTtfFont(boldData);
  final rtl = l.isArabic;
  final dir = rtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;
  final muted = PdfColors.grey700;
  final primary = PdfColor.fromInt(0xFF155E63);
  final now = DateFormat('dd/MM/yyyy HH:mm', 'en').format(DateTime.now());

  pw.MemoryImage? logo;
  final path = business.logoPath;
  if (path != null && path.isNotEmpty) {
    try {
      final f = File(path);
      if (await f.exists()) logo = pw.MemoryImage(await f.readAsBytes());
    } catch (_) {
      // Printed without a logo.
    }
  }

  final n = data.headers.length;
  final order = rtl
      ? [for (var i = n - 1; i >= 0; i--) i]
      : [for (var i = 0; i < n; i++) i];
  final widths = <int, pw.TableColumnWidth>{
    for (final (pos, i) in order.indexed) pos: pw.FlexColumnWidth(data.flex[i]),
  };

  pw.Widget cell(String text, int i, {bool strong = false, PdfColor? color}) =>
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
        alignment: data.numeric[i]
            ? (rtl ? pw.Alignment.centerLeft : pw.Alignment.centerRight)
            : (rtl ? pw.Alignment.centerRight : pw.Alignment.centerLeft),
        child: PdfTextUtils.directionalText(
          text,
          font: strong ? bold : regular,
          fontSize: 8,
          color: color,
          fallbackDirection: pw.TextDirection.ltr,
        ),
      );

  pw.TableRow row(List<String> cells, {bool strong = false, PdfColor? fill}) =>
      pw.TableRow(
        decoration: fill == null ? null : pw.BoxDecoration(color: fill),
        children: [
          for (final i in order)
            cell(i < cells.length ? cells[i] : '', i, strong: strong),
        ],
      );

  final headerTable = pw.Table(
    columnWidths: widths,
    border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
    children: [row(data.headers, strong: true, fill: PdfColors.grey200)],
  );

  pw.Widget text(
    String s, {
    double size = 9,
    bool strong = false,
    PdfColor? color,
  }) => PdfTextUtils.directionalText(
    s,
    font: strong ? bold : regular,
    fontSize: size,
    color: color,
    fallbackDirection: pw.TextDirection.ltr,
  );

  final doc = pw.Document(compress: compress);
  doc.addPage(
    pw.MultiPage(
      pageFormat: landscape ? format.landscape : format.portrait,
      margin: pw.EdgeInsets.all(margin),
      textDirection: dir,
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      header: (ctx) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          if (ctx.pageNumber == 1) ...[
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      text(business.name, size: 12, strong: true),
                      pw.SizedBox(height: 4),
                      text(data.title, size: 14, strong: true, color: primary),
                      if (data.rangeText != null)
                        text(data.rangeText!, size: 9, color: muted),
                      for (final f in data.filters)
                        text(f, size: 8.5, color: muted),
                      text(
                        '${l.rptPrintedBy}: ${data.printedBy ?? '-'}  ·  $now',
                        size: 8,
                        color: muted,
                      ),
                    ],
                  ),
                ),
                if (logo != null)
                  pw.SizedBox(width: 56, height: 56, child: pw.Image(logo)),
              ],
            ),
            if (data.kpis.isNotEmpty) ...[
              pw.SizedBox(height: 8),
              pw.Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final (k, v) in data.kpis)
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 3,
                      ),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(
                          color: PdfColors.grey400,
                          width: 0.5,
                        ),
                      ),
                      child: text('$k: $v', size: 8.5),
                    ),
                ],
              ),
            ],
            pw.SizedBox(height: 8),
          ],
          headerTable,
        ],
      ),
      footer: (ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 6),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            text(data.title, size: 7.5, color: muted),
            text(
              '${l.page} ${ctx.pageNumber} / ${ctx.pagesCount}',
              size: 7.5,
              color: muted,
            ),
          ],
        ),
      ),
      build: (ctx) => [
        pw.Table(
          columnWidths: widths,
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          children: [
            for (final line in data.lines)
              row(
                line.cells,
                strong: line.strong,
                fill: line.shaded ? PdfColors.grey100 : null,
              ),
            if (data.totals != null)
              row(data.totals!, strong: true, fill: PdfColors.grey200),
          ],
        ),
        if (data.signatures) ...[
          pw.SizedBox(height: 36),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
            children: [
              for (final s in [
                l.rptSignPrepared,
                l.rptSignReviewed,
                l.rptSignApproved,
              ])
                pw.Column(
                  children: [
                    pw.Container(
                      width: 120,
                      height: 0.6,
                      color: PdfColors.grey600,
                    ),
                    pw.SizedBox(height: 4),
                    text(s, size: 8.5),
                  ],
                ),
            ],
          ),
        ],
      ],
    ),
  );
  return doc.save();
}
