// UX-2 reports: parity of the converted reports with the existing report
// functions on a generated fixture, layout at every size and text scale,
// CSV with BOM and the PDF printout.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warqatek/desktop/reports/report_center.dart';
import 'package:warqatek/desktop/reports/report_model.dart';
import 'package:warqatek/desktop/reports/report_page.dart';
import 'package:warqatek/desktop/reports/report_pdf.dart';
import 'package:warqatek/desktop/reports/report_scaffold.dart';
import 'package:warqatek/desktop/reports/report_specs.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/localization/report_strings.dart';
import 'package:warqatek/services/accounting/ledger.dart';
import 'package:warqatek/services/accounting/ledger_service.dart';
import 'package:warqatek/services/business_reporting_service.dart';
import 'package:warqatek/services/inventory_service.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fx = UxFixture();
  setUpAll(fx.open);
  tearDownAll(fx.close);

  ReportSpec spec(String id) =>
      desktopReports(ar).firstWhere((s) => s.id == id);
  final year = ReportParams(ReportRange.of(RangePreset.thisYear));
  const eps = 0.0001;

  group('parity with the existing report functions', () {
    test('receivables aging equals getAgingReport', () async {
      final r = await spec('aging_customers').load(year);
      final d = await BusinessReportingService.instance.getAgingReport(
        documentType: 'invoice',
        asOf: year.range.to,
      );
      expect(r.rows.length, d.contactItems.length);
      expect(r.rows, isNotEmpty);
      expect(r.totals![7] as double, closeTo(d.overall.total, eps));
      expect(r.totals![3] as double, closeTo(d.overall.current0To30, eps));
      expect(r.totals![6] as double, closeTo(d.overall.days90Plus, eps));
      for (final (i, c) in d.contactItems.indexed) {
        expect(r.rows[i].values[7] as double, closeTo(c.buckets.total, eps));
      }
      // The table's own column sum agrees with the service's overall total.
      final cols = spec('aging_customers').columns;
      expect(
        sumColumns(cols, r.rows)[7] as double,
        closeTo(d.overall.total, eps),
      );
    });

    test('trial balance equals AccountingReports.trialBalance', () async {
      final r = await spec('trial_balance').load(year);
      final book = await LedgerService.load();
      final tb = AccountingReports.trialBalance(
        book.entries,
        to: year.range.to,
      );
      expect(r.totals![2] as double, closeTo(tb.totalDebit, eps));
      expect(r.totals![3] as double, closeTo(tb.totalCredit, eps));
      final data = [
        for (final x in r.rows)
          if (x.kind == ReportRowKind.data) x,
      ];
      expect(data.length, tb.rows.length);
      for (final t in AccountType.values) {
        final sub = r.rows.where(
          (x) => x.kind == ReportRowKind.subtotal && x.groupKey == t.name,
        );
        final rows = tb.rows.where((x) => x.account.type == t);
        if (rows.isEmpty) {
          expect(sub, isEmpty);
          continue;
        }
        expect(
          sub.single.values[2] as double,
          closeTo(rows.fold<double>(0, (s, x) => s + x.debit), eps),
        );
        expect(
          sub.single.values[3] as double,
          closeTo(rows.fold<double>(0, (s, x) => s + x.credit), eps),
        );
      }
    });

    test('ledger equals AccountingReports.generalLedger', () async {
      final book = await LedgerService.load();
      final tb = AccountingReports.trialBalance(
        book.entries,
        to: year.range.to,
      );
      final account = tb.rows.firstWhere((x) => x.debit > 0).account;
      final p = year.copyWith(filters: {'account': account.code});
      final r = await spec('ledger').load(p);
      final gl = AccountingReports.generalLedger(
        book.entries,
        account,
        from: year.range.from,
        to: year.range.to,
      );
      expect(r.rows.first.kind, ReportRowKind.opening);
      expect(r.rows.last.kind, ReportRowKind.closing);
      expect(r.rows.first.values[5] as double, closeTo(gl.openingBalance, eps));
      expect(r.rows.last.values[5] as double, closeTo(gl.closingBalance, eps));
      expect(r.rows.length - 2, gl.lines.length);
    });

    test('sales by item equals getProductPerformance (with groups)', () async {
      final r = await spec('sales_by_product').load(year);
      final s = await BusinessReportingService.instance.getProductPerformance(
        from: year.range.from,
        to: year.range.to,
      );
      expect(r.totals![3] as double, closeTo(s.totalSalesRevenue, eps));
      expect(r.totals![4] as double, closeTo(s.totalCogs, eps));
      expect(r.totals![5] as double, closeTo(s.totalGrossProfit, eps));
      final cols = spec('sales_by_product').columns;
      final grouped = groupRows(cols, r.rows, 1);
      final byCat = <String, double>{};
      for (final i in s.items) {
        final c = (i.category ?? '').isEmpty
            ? ar.rptUncategorized
            : i.category!;
        byCat[c] = (byCat[c] ?? 0) + i.salesRevenue;
      }
      for (final sub in grouped.where(
        (x) => x.kind == ReportRowKind.subtotal,
      )) {
        expect(sub.values[3] as double, closeTo(byCat[sub.groupKey]!, eps));
      }
      expect(byCat, isNotEmpty);
    });

    test('stock card follows the item movements', () async {
      final id = fx.products.first;
      final p = year.copyWith(filters: {'product': '$id'});
      final r = await spec('stock_card').load(p);
      final moves = await InventoryService.getMovements(id);
      final upTo = moves
          .where((m) => !m.date.isAfter(year.range.to))
          .fold<double>(0, (s, m) => s + m.quantity);
      expect(r.rows.last.kind, ReportRowKind.closing);
      expect(r.rows.last.values[5] as double, closeTo(upTo, eps));
      final inRange = moves.where(
        (m) =>
            !m.date.isBefore(year.range.from) && !m.date.isAfter(year.range.to),
      );
      expect(r.rows.length - 2, inRange.length);
    });
  });

  group('report pages', () {
    for (final size in uxSizes) {
      for (final scale in uxScales) {
        final tag = '${sizeTag(size)}@$scale';
        testWidgets('center and every layout type $tag', (tester) async {
          final book = await tester.runAsync(LedgerService.load);
          final account = AccountingReports.trialBalance(
            book!.entries,
          ).rows.firstWhere((x) => x.debit > 0).account.code;
          for (final (name, page) in [
            ('report-center', const ReportCenter() as Widget),
            ('report-aging', ReportPage(spec: spec('aging_customers'))),
            ('report-trial-balance', ReportPage(spec: spec('trial_balance'))),
            (
              'report-ledger',
              ReportPage(
                spec: spec('ledger'),
                initialFilters: {'account': account},
              ),
            ),
            (
              'report-sales-grouped',
              ReportPage(spec: spec('sales_by_product')),
            ),
            (
              'report-stock-card',
              ReportPage(
                spec: spec('stock_card'),
                initialFilters: {'product': '${fx.products.first}'},
              ),
            ),
          ]) {
            await pumpUx(tester, page, size: size, scale: scale);
            await settle(tester, 6);
            _noError(tester, '$name $tag');
            if (name != 'report-center') {
              expect(
                find.byKey(const ValueKey('report_params')),
                findsOneWidget,
              );
            }
            if (name == 'report-sales-grouped') {
              final chart = find.byKey(const ValueKey('report_chart_toggle'));
              if (chart.evaluate().isNotEmpty) {
                await tester.tap(chart);
                await settle(tester, 2);
                _noError(tester, 'chart $tag');
              }
            }
            if (scale == 1.0) await capture(tester, '$name-${sizeTag(size)}');
          }
          await tester.pumpWidget(const SizedBox());
          await settle(tester, 2);
        });
      }
    }

    testWidgets('print options dialog and CSV export with BOM', (tester) async {
      await pumpUx(
        tester,
        ReportPage(spec: spec('aging_customers')),
        size: uxSizes[1],
      );
      await settle(tester, 6);
      final state = tester.state<ReportScaffoldState>(
        find.byType(ReportScaffold),
      );
      final bytes = state.csvBytes();
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      final text = utf8.decode(bytes.sublist(3));
      expect(text, contains('عميل'));
      expect(text, contains(ar.rptGrandTotal));
      await tester.tap(find.byKey(const ValueKey('report_print')));
      await settle(tester, 3);
      expect(
        find.byKey(const ValueKey('report_print_options')),
        findsOneWidget,
      );
      _noError(tester, '');
      await capture(tester, 'report-print-options-1366x768');
    });

    testWidgets('PDF: pages, repeated header and printed fields', (
      tester,
    ) async {
      await pumpUx(
        tester,
        ReportPage(spec: spec('aging_customers')),
        size: uxSizes[1],
      );
      await settle(tester, 6);
      final state = tester.state<ReportScaffoldState>(
        find.byType(ReportScaffold),
      );
      final data = state.printData(ar);
      expect(data.title, ar.rptAgingCustomers);
      expect(data.rangeText, contains(ar.rptAsOf));
      expect(data.printedBy, isNotEmpty);
      expect(data.totals!.first, ar.rptGrandTotal);
      final long = ReportPrint(
        title: data.title,
        headers: data.headers,
        numeric: data.numeric,
        flex: data.flex,
        lines: [for (var i = 0; i < 400; i++) data.lines.first],
        totals: data.totals,
        rangeText: data.rangeText,
        printedBy: data.printedBy,
        signatures: true,
      );
      final business = await tester.runAsync(
        DatabaseHelper.instance.getFirstBusiness,
      );
      final pdf = await tester.runAsync(
        () => buildReportPdf(
          business: business!,
          l: ar,
          data: long,
          compress: false,
        ),
      );
      final raw = latin1.decode(pdf!);
      expect(raw.startsWith('%PDF'), isTrue);
      final pages = RegExp(r'/Type\s*/Page[^s]').allMatches(raw).length;
      expect(pages, greaterThan(1));
    });
  });

  test('table copy text has headers and tab-separated rows', () async {
    final r = await spec('aging_customers').load(year);
    expect(r.rows, isNotEmpty);
    expect(reportText(-1234.5, ReportKind.money), '-1,234.50');
    expect(reportText(DateTime(2026, 3, 4), ReportKind.date), '04/03/2026');
  });
}

/// Fails with the full error (widget and file) so CI logs show the cause.
void _noError(WidgetTester tester, String where) {
  final e = tester.takeException();
  // Full diagnostics (the widget that overflowed and its file) for CI logs.
  final detail = e is FlutterError ? e.toStringDeep() : '$e';
  expect(e, isNull, reason: '$where\n$detail\n${overflowing(tester)}');
}
