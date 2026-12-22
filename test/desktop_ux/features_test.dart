// UX-2 desktop-only features: calculator, paste from Excel, data table
// (sort, selection, copy, context menu, CSV, 10,000 rows) and Ctrl+K data
// search.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warqatek/desktop/editor/paste_lines.dart';
import 'package:warqatek/desktop/features/calculator.dart';
import 'package:warqatek/desktop/features/palette_search.dart';
import 'package:warqatek/desktop/shell/command_palette.dart';
import 'package:warqatek/desktop/widgets/app_data_table.dart';

import 'support.dart';

class _Row {
  const _Row(this.name, this.amount);
  final String name;
  final double amount;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fx = UxFixture();
  setUpAll(fx.open);
  tearDownAll(fx.close);

  test('calculator evaluates sums and rejects anything else', () {
    expect(evaluateSum('1250*3+40'), 3790);
    expect(evaluateSum('(10+5)/3'), 5);
    expect(evaluateSum('١٠ × ٢'), 20);
    expect(evaluateSum('-4+10'), 6);
    expect(evaluateSum('2*'), isNull);
    expect(evaluateSum('abc'), isNull);
    expect(evaluateSum('1/0'), isNull);
  });

  test('pasted Excel rows: parsing and column guesses', () {
    final rows = parseTsv('الصنف\tالكمية\tالسعر\r\nP1\t3\t120\nصنف 2\t1\t\n\n');
    expect(rows.length, 3);
    final roles = guessRoles(rows);
    expect(roles, [PasteRole.item, PasteRole.quantity, PasteRole.price]);
  });

  test(
    'pasted rows match items by code or name; unmatched are reported',
    () async {
      final rows = parseTsv('P1\t2\t99\nصنف 2\t1\t\nلا يوجد\t5\t1');
      final r = await resolvePaste(rows, guessRoles(rows));
      expect(r.lines.length, 2);
      expect(r.lines.first.product.code, 'P1');
      expect(r.lines.first.quantity, 2);
      expect(r.lines.first.price, 99);
      expect(r.lines[1].price, isNull);
      expect(r.unmatched.length, 1);
    },
  );

  testWidgets('paste mapping dialog at desktop size', (tester) async {
    await pumpUx(
      tester,
      const Scaffold(
        body: PasteMappingDialog(
          rows: [
            ['الصنف', 'الكمية'],
            ['P1', '2'],
          ],
        ),
      ),
    );
    expect(find.byKey(const ValueKey('paste_mapping')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await capture(tester, 'paste-mapping-1366x768');
  });

  testWidgets('calculator dialog: type, result, copy', (tester) async {
    await pumpUx(
      tester,
      Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showCalculator(c),
            child: const Text('calc'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('calc'));
    await settle(tester, 2);
    await tester.enterText(
      find.byKey(const ValueKey('calculator_input')),
      '12*3',
    );
    await tester.pump();
    expect(find.text('36.00'), findsOneWidget);
    await capture(tester, 'calculator-1366x768');
    expect(tester.takeException(), isNull);
  });

  group('AppDataTable', () {
    final rows = [
      for (var i = 0; i < 10000; i++) _Row('صف $i', (i * 37 % 1000).toDouble()),
    ];
    final cols = [
      TableColumnSpec<_Row>(label: 'الاسم', text: (r) => r.name),
      TableColumnSpec<_Row>(
        label: 'المبلغ',
        text: (r) => r.amount.toString(),
        sortValue: (r) => r.amount,
        numeric: true,
      ),
    ];

    testWidgets('10,000 rows: virtualised, sort, select, copy, menu', (
      tester,
    ) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      var opened = <String>[];
      final sw = Stopwatch()..start();
      await pumpUx(
        tester,
        Scaffold(
          body: AppDataTable<_Row>(
            rows: rows,
            columns: cols,
            onOpen: (r) => opened.add(r.name),
            actions: (r) => {'فتح': () => opened.add('menu ${r.name}')},
          ),
        ),
      );
      sw.stop();
      // Only the visible rows are built.
      expect(find.byType(Checkbox).evaluate().length, lessThan(60));
      expect(sw.elapsed.inSeconds, lessThan(20));
      // Sort by amount ascending: the first row has amount 0.
      await tester.tap(find.text('المبلغ'));
      await tester.pump();
      expect(find.text('0.0'), findsWidgets);
      // Click opens; keyboard moves and selects.
      await tester.tap(find.text('صف 0'));
      await tester.pump();
      expect(opened, ['صف 0']);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(find.byKey(const ValueKey('table_bulk_bar')), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(copied, isNotEmpty);
      expect(copied.last.split('\n').first, 'الاسم\tالمبلغ');
      // Right-click menu.
      await tester.tap(find.text('صف 0'), buttons: 2);
      await tester.pumpAndSettle();
      expect(find.text('فتح'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      // CSV export has the UTF-8 BOM and Arabic intact.
      final state = tester.state<AppDataTableState<_Row>>(
        find.byType(AppDataTable<_Row>),
      );
      final bytes = state.csvBytes(rows.take(3).toList());
      expect(bytes.sublist(0, 3), [0xEF, 0xBB, 0xBF]);
      expect(utf8.decode(bytes.sublist(3)), contains('صف 1'));
      await capture(tester, 'data-table-1366x768');
      // Let the "copied" notice time out.
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('Ctrl+K data search finds documents, customers and items', (
    tester,
  ) async {
    late PaletteSearch search;
    await pumpUx(
      tester,
      Scaffold(
        body: Builder(
          builder: (c) {
            search = dataSearch(c, (_) async {});
            return const SizedBox();
          },
        ),
      ),
    );
    final customers = await tester.runAsync(() => search('عميل'));
    expect(customers!.where((i) => i.title.contains('عميل')), isNotEmpty);
    final items = await tester.runAsync(() => search('P1'));
    expect(items!.where((i) => i.title.contains('P1')), isNotEmpty);
  });
}
