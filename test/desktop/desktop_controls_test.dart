import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:printing/printing.dart';
import 'package:warqatek/localization/app_localizations.dart';
import 'package:warqatek/screens/main_shell.dart';
import 'package:warqatek/widgets/desktop_pdf_preview.dart';
import 'package:warqatek/widgets/desktop_table.dart';

void main() {
  test('remembered printers must still exist and be available', () {
    const ready = Printer(url: 'hp');
    const disconnected = Printer(url: 'roll', isAvailable: false);
    expect(rememberedPrinter([ready], 'hp'), ready);
    expect(rememberedPrinter([disconnected], 'roll'), isNull);
    expect(rememberedPrinter([ready], 'unknown'), isNull);
  });

  test('desktop copy avoids touch, phone and app store instructions', () {
    final banned = RegExp(
      r'\b(tap|swipe|android|long[ -]press|camera|phones|google play|app store|share sheet|your phone|pull to refresh|shake your|mobile data)\b|هاتفك|الهواتف|كاميرا|اضغط|اسحب|مطوّ?لا|اللمس|أندرويد|اندرويد|اشترك الآن',
      caseSensitive: false,
    );
    final hits = <String>[];
    for (final dir in ['lib', 'assets']) {
      for (final file in Directory(
        dir,
      ).listSync(recursive: true).whereType<File>()) {
        if (!RegExp(r'\.(dart|json|arb|txt)$').hasMatch(file.path)) continue;
        var line = 0;
        for (final text in file.readAsLinesSync()) {
          line++;
          if (text.trimLeft().startsWith('//')) continue;
          if (file.path.endsWith('.dart') &&
              !text.contains("'") &&
              !text.contains('"'))
            continue;
          if (banned.hasMatch(text.split(' //').first))
            hits.add('${file.path}:$line');
        }
      }
    }
    expect(hits, isEmpty);
  });

  testWidgets('numeric sort and keyboard dismissal of row menu', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DesktopTable<int>(
            rows: const [11, 2],
            labels: const ['Amount'],
            values: (n) => [(n, '$n')],
            actions: (n) => {'Open': () => opened = n},
            compact: (_) => const SizedBox(),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Amount'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('2')).dy,
      lessThan(tester.getTopLeft(find.text('11')).dy),
    );
    await tester.tap(find.text('2'), buttons: 2);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(opened, 0);
    await tester.tap(find.text('11'));
    expect(opened, 11);
  });

  for (final size in [
    const Size(1024, 600),
    const Size(1366, 768),
    const Size(1920, 1080),
  ]) {
    for (final dpi in [1.0, 1.25, 1.5]) {
      testWidgets('RTL toolbar $size at $dpi', (tester) async {
        tester.view.devicePixelRatio = dpi;
        tester.view.physicalSize = size;
        addTearDown(tester.view.reset);
        final l = AppLocalizations('ar');
        var invoices = 0;
        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: DesktopNavigation(
              index: 0,
              onSelect: (_) {},
              onSale: () {},
              onInvoice: () => invoices++,
              onOpen: (_) async {},
              pages: const SizedBox.expand(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.receipt_long).first);
        expect(invoices, 1);
        await tester.tap(find.byIcon(Icons.keyboard_outlined));
        await tester.pumpAndSettle();
        expect(find.text(l.desktopKeys), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
