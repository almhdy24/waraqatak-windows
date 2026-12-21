import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';

import '../localization/app_localizations.dart';
import '../models/business.dart';
import '../models/contact.dart';
import '../models/customer_statement.dart';
import '../models/document.dart';
import '../models/document_item.dart';
import '../models/digital_seal.dart';
import '../database/database_helper.dart';
import '../utils/format_utils.dart';
import '../utils/pdf_settings.dart';
import '../utils/print_settings.dart';
import 'pdf/pdf_customer_statement_builder.dart';
import 'pdf/pdf_document_builder.dart';
import 'pdf/pdf_report_builder.dart';
import 'pdf/pdf_share_file.dart';
import '../widgets/desktop_pdf_preview.dart';
import 'analytics/analytics_service.dart';

class PdfService {
  /// The test sink exercises Android-compatible PDF file validation on disk.
  @visibleForTesting
  static Directory? shareDirectoryOverride;
  @visibleForTesting
  static Future<void> Function(ShareParams params)? shareSinkOverride;

  /// Validate before opening the native dialog. On cancellation no temporary
  /// copy of the customer's document should be left on disk.
  static Future<File?> _sharePdfBytes(
    Uint8List bytes, {
    required String baseName,
    String? text,
  }) async {
    final name = PdfShareFile.fileNameFor(baseName);
    PdfShareFile.assertSharable(name, bytes);
    final sink = shareSinkOverride;
    if (sink != null) {
      final file = await PdfShareFile.write(
        bytes: bytes,
        baseName: baseName,
        directory: shareDirectoryOverride,
      );
      await sink(
        ShareParams(
          files: [
            XFile(file.path, mimeType: PdfShareFile.mimeType, name: name),
          ],
          text: text,
        ),
      );
      return file;
    }

    final saved = await FilePicker.saveFile(
      fileName: name,
      bytes: bytes,
      mimeType: PdfShareFile.mimeType,
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (saved == null) return null;
    final output = File.fromUri(saved);
    if (output.path.toLowerCase().endsWith('.pdf')) {
      try {
        await launchUrl(saved);
      } catch (_) {
        // Saving succeeded even if no PDF reader is installed.
      }
    }
    return output;
  }

  static Future<Uint8List> generateDocumentPdf({
    required Document doc,
    required Business business,
    Contact? contact,
    required List<DocumentItem> items,
    required AppLocalizations l10n,
    Document? relatedDocument,
    PaperSize? paperSize,
    PdfStyleSettings? style,
    DocumentSealSnapshot? sealSnapshot,
    (DigitalSealConfig? stamp, DigitalSealConfig? signature)?
    activeSealsPreview,
  }) async {
    final size = paperSize ?? await PrintSettings.getDefaultSize();
    final pdfStyle = style ?? await PdfSettings.load();
    DocumentSealSnapshot? resolvedSnapshot = sealSnapshot;
    if (resolvedSnapshot == null &&
        activeSealsPreview == null &&
        doc.id != null) {
      try {
        resolvedSnapshot = await DatabaseHelper.instance
            .getDocumentSealSnapshot(doc.id!);
      } catch (_) {}
    }
    return PdfDocumentBuilder.build(
      doc: doc,
      business: business,
      contact: contact,
      items: items,
      l10n: l10n,
      relatedDocument: relatedDocument,
      paperSize: size,
      style: pdfStyle,
      sealSnapshot: resolvedSnapshot,
      activeSealsPreview: activeSealsPreview,
    );
  }

  static Future<File?> sharePdf({
    required Document doc,
    required Business business,
    Contact? contact,
    required List<DocumentItem> items,
    required AppLocalizations l10n,
    Document? relatedDocument,
    PaperSize? paperSize,
    DocumentSealSnapshot? sealSnapshot,
  }) async {
    final bytes = await generateDocumentPdf(
      doc: doc,
      business: business,
      contact: contact,
      items: items,
      l10n: l10n,
      relatedDocument: relatedDocument,
      paperSize: paperSize,
      sealSnapshot: sealSnapshot,
    );
    final file = await _sharePdfBytes(bytes, baseName: doc.documentNumber);
    if (file == null) return null;
    try {
      AnalyticsService.instance.track(AnalyticsEvent.pdfShared, {
        'kind': 'document',
      });
    } catch (_) {}
    return file;
  }

  static Future<Uint8List> generateCustomerStatementPdf({
    required CustomerStatement statement,
    required Business business,
    required AppLocalizations l10n,
    PdfStyleSettings? style,
  }) async {
    final pdfStyle = style ?? await PdfSettings.load();
    return PdfCustomerStatementBuilder.build(
      statement: statement,
      business: business,
      l10n: l10n,
      style: pdfStyle,
    );
  }

  static Future<void> shareCustomerStatementPdf({
    required CustomerStatement statement,
    required Business business,
    required AppLocalizations l10n,
  }) async {
    final bytes = await generateCustomerStatementPdf(
      statement: statement,
      business: business,
      l10n: l10n,
    );

    final dateFmt = DateFormat('dd/MM/yyyy');
    final numFmt = NumberFormat('#,##0.##');
    final fromStr = dateFmt.format(statement.from);
    final toStr = dateFmt.format(statement.to);
    final balanceStr = numFmt.format(statement.closingBalance);

    final text = l10n.whatsAppStatementCaption(
      statement.contact.name,
      business.name,
      fromStr,
      toStr,
      balanceStr,
      statement.currencySymbol,
    );

    final baseName =
        'statement_${statement.contact.name}_${DateFormat('yyyyMMdd').format(statement.to)}';
    if (await _sharePdfBytes(bytes, baseName: baseName, text: text) == null)
      return;
    try {
      AnalyticsService.instance.track(AnalyticsEvent.pdfShared, {
        'kind': 'statement',
      });
    } catch (_) {}
  }

  static Future<Uint8List> generateReportPdf({
    required Business business,
    required AppLocalizations l10n,
    required PdfReportData data,
    PdfStyleSettings? style,
    PdfPageFormat? pageFormat,
  }) async {
    final pdfStyle = style ?? await PdfSettings.load();
    return PdfReportBuilder.build(
      business: business,
      l10n: l10n,
      data: data,
      style: pdfStyle,
      pageFormat: pageFormat,
    );
  }

  static Future<void> printOrShareReportPdf({
    required Business business,
    required AppLocalizations l10n,
    required PdfReportData data,
    String? fileName,
    PdfPageFormat? pageFormat,
  }) async {
    final bytes = await generateReportPdf(
      business: business,
      l10n: l10n,
      data: data,
      pageFormat: pageFormat,
    );
    final rawBase = fileName != null
        ? (fileName.endsWith('.pdf')
              ? fileName.substring(0, fileName.length - 4)
              : fileName)
        : '${data.title}_${DateFormat('yyyyMMdd').format(DateTime.now())}';
    final safeName = '${safeFileName(rawBase)}.pdf';

    await previewForPrinting(bytes, safeName);
    try {
      AnalyticsService.instance.track(AnalyticsEvent.pdfShared, {
        'kind': 'report',
      });
    } catch (_) {}
  }

  static Future<void> shareReportPdf({
    required Business business,
    required AppLocalizations l10n,
    required PdfReportData data,
    String? fileName,
    String? caption,
    PdfPageFormat? pageFormat,
  }) async {
    final bytes = await generateReportPdf(
      business: business,
      l10n: l10n,
      data: data,
      pageFormat: pageFormat,
    );
    final rawBase = fileName != null
        ? (fileName.endsWith('.pdf')
              ? fileName.substring(0, fileName.length - 4)
              : fileName)
        : '${data.title}_${DateFormat('yyyyMMdd').format(DateTime.now())}';
    if (await _sharePdfBytes(bytes, baseName: rawBase, text: caption) == null)
      return;
    try {
      AnalyticsService.instance.track(AnalyticsEvent.pdfShared, {
        'kind': 'report',
      });
    } catch (_) {}
  }

  static Future<void> shareText({required String text}) async {
    await Clipboard.setData(ClipboardData(text: text));
  }

  /// S3-14: shares several CSV files at once (accountant export pack).
  static Future<void> shareCsvFiles(Map<String, Uint8List> files) async {
    for (final entry in files.entries) {
      await shareCsv(bytes: entry.value, fileName: entry.key);
    }
  }

  static Future<void> shareCsv({
    required Uint8List bytes,
    required String fileName,
  }) async {
    final safeName = fileName.endsWith('.csv')
        ? '${safeFileName(fileName.substring(0, fileName.length - 4))}.csv'
        : '${safeFileName(fileName)}.csv';
    await FilePicker.saveFile(
      fileName: safeName,
      bytes: bytes,
      mimeType: 'text/csv',
    );
  }
}
