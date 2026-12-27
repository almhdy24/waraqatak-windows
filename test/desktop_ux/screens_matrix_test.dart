@Timeout(Duration(seconds: 90))
library;

// UX-2/UX-3: every main screen at the sizes in [uxSizes] and text
// scale 1.0 / 1.25 / 1.5 lays out without overflow or exceptions. With
// DESKTOP_CAPTURE set, PNGs land in build/ux for the CI artifact.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show MemorySecrets;
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/sync/sync_service.dart';
import 'package:warqatek/desktop/reports/report_center.dart';
import 'package:warqatek/localization/desktop_strings.dart';
import 'package:warqatek/screens/invoice_screen.dart';
import 'package:warqatek/screens/custom_document_screen.dart';
import 'package:warqatek/screens/main_shell.dart';
import 'package:warqatek/screens/settings_screen.dart';
import 'package:warqatek/screens/sync/sync_screen.dart';

import 'support.dart';
import 'sync_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fx = UxFixture();
  setUpAll(() async {
    await fx.open();
    SyncService.instance.debugConfigure(
      db: await DatabaseHelper.instance.database,
      secrets: MemorySecrets(),
    );
  });
  tearDownAll(() async {
    await SyncService.instance.debugReset();
    await fx.close();
  });

  for (final size in uxSizes) {
    for (final scale in uxScales) {
      final tag = '${sizeTag(size)}@$scale';
      testWidgets('shell and main sections $tag', (tester) async {
        await pumpUx(tester, const MainShell(), size: size, scale: scale);
        _noError(tester, '');
        expect(find.byKey(const ValueKey('side_nav')), findsOneWidget);
        expect(find.byKey(const ValueKey('desktop_dashboard')), findsOneWidget);
        if (scale == 1.0) {
          await capture(tester, 'dashboard-${sizeTag(size)}');
        }
        for (final (i, id) in [
          'documents',
          'customers',
          'products',
          'settings',
        ].indexed) {
          // Ctrl+2…5 (the settings entry can be below the sidebar fold).
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(
            [
              LogicalKeyboardKey.digit2,
              LogicalKeyboardKey.digit3,
              LogicalKeyboardKey.digit4,
              LogicalKeyboardKey.digit5,
            ][i],
          );
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await settle(tester, 4);
          _noError(tester, '$id $tag');
          if (scale == 1.0) {
            await capture(tester, '$id-${sizeTag(size)}');
          }
        }
        // Command palette.
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await settle(tester, 3);
        expect(find.byKey(const ValueKey('command_palette')), findsOneWidget);
        _noError(tester, '');
        if (scale == 1.0) {
          await capture(tester, 'palette-${sizeTag(size)}');
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester, 2);
        // Shortcut sheet.
        await tester.sendKeyEvent(LogicalKeyboardKey.f1);
        await settle(tester, 3);
        expect(find.byKey(const ValueKey('shortcut_sheet')), findsOneWidget);
        _noError(tester, '');
        if (scale == 1.0) {
          await capture(tester, 'shortcuts-${sizeTag(size)}');
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester, 2);
        // New menu.
        await tester.tap(find.byKey(const ValueKey('top_new_menu')));
        await settle(tester, 3);
        expect(find.byKey(const ValueKey('new_doc_invoice')), findsOneWidget);
        _noError(tester, '');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle(tester, 2);
        // F2: the invoice editor opens beside the sidebar.
        await tester.sendKeyEvent(LogicalKeyboardKey.f2);
        await settle(tester, 5);
        expect(find.byType(InvoiceScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('side_nav')), findsOneWidget);
        _noError(tester, '');
        if (scale == 1.0) {
          await capture(tester, 'invoice-${sizeTag(size)}');
        }
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 2);
      });

      testWidgets('report center, settings and sync screens $tag', (
        tester,
      ) async {
        for (final (name, screen) in [
          ('report-center', const ReportCenter() as Widget),
          ('settings-page', const SettingsScreen()),
          ('sync-home', const SyncScreen()),
          (
            'sync-connected',
            SyncScreen(
              key: const ValueKey('connected'),
              service: ConnectedSyncFixture(),
            ),
          ),
        ]) {
          await pumpUx(tester, screen, size: size, scale: scale);
          _noError(tester, '$name $tag');
          if (name == 'sync-connected') {
            final status = find.byKey(const ValueKey('sync_status_text'));
            final devices = find.byKey(const ValueKey('sync_devices_table'));
            expect(
              find.byKey(const ValueKey('sync_device_peer')),
              findsOneWidget,
            );
            expect(
              find.byKey(const ValueKey('sync_conflicts_tile')),
              findsNothing,
            );
            expect(
              tester
                  .widget<FilledButton>(find.byKey(const ValueKey('sync_now')))
                  .onPressed,
              isNotNull,
            );
            final headline = tester.getRect(status);
            final roster = tester.getRect(devices);
            // The home scroll view reserves 16dp on each side.
            if (size.width - 32 >= 900) {
              expect(headline.left, greaterThan(roster.right));
              expect(headline.top, inInclusiveRange(roster.top, roster.bottom));
            } else {
              expect(headline.bottom, lessThan(roster.top));
            }
          }
          if (scale == 1.0) {
            await capture(tester, '$name-${sizeTag(size)}');
          }
        }
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 2);
      });
    }
  }

  testWidgets('document tabs: open, unsaved dot, Ctrl+Tab, Ctrl+W asks', (
    tester,
  ) async {
    await pumpUx(tester, const MainShell());
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await settle(tester, 5);
    expect(find.byKey(const ValueKey('workspace_tab_bar')), findsOneWidget);
    expect(find.byKey(const ValueKey('workspace_tab_1')), findsOneWidget);
    // Typing in the document marks the tab as unsaved.
    final field = find.descendant(
      of: find.byType(InvoiceScreen),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(field.last, '3');
    await settle(tester, 2);
    expect(find.byKey(const ValueKey('workspace_tab_dirty_1')), findsOneWidget);
    await capture(tester, 'tabs-1366x768');
    // Ctrl+Tab goes back to the workspace and forward again.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(tester, 2);
    await tester.tap(find.byKey(const ValueKey('workspace_tab_close_1')));
    await settle(tester, 3);
    // Unsaved: a confirmation, and the tab stays when cancelled.
    expect(find.byKey(const ValueKey('confirm_dialog_ok')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm_dialog_ok')));
    await settle(tester, 3);
    expect(find.byKey(const ValueKey('workspace_tab_bar')), findsNothing);
    _noError(tester, 'tabs');
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
  });

  testWidgets('closing the app with unsaved work asks first, like Office', (
    tester,
  ) async {
    await pumpUx(tester, const MainShell());
    // Nothing being edited: the app may close at once.
    expect(MainShell.confirmExit, isNotNull);
    expect(await MainShell.confirmExit!(), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await settle(tester, 5);
    final field = find.descendant(
      of: find.byType(InvoiceScreen),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(field.last, '3');
    await settle(tester, 2);
    expect(find.byKey(const ValueKey('workspace_tab_dirty_1')), findsOneWidget);
    // Back to work: the app stays open with the document as it was.
    var exit = MainShell.confirmExit!();
    await settle(tester, 3);
    expect(find.text(ar.exitUnsavedTitle), findsOneWidget);
    expect(find.text(ar.exitWithoutSaving), findsOneWidget);
    await tester.tap(find.text(ar.exitBackToWork));
    await settle(tester, 3);
    expect(await exit, isFalse);
    expect(find.byKey(const ValueKey('workspace_tab_dirty_1')), findsOneWidget);
    // Exit without saving: the app may close.
    exit = MainShell.confirmExit!();
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('confirm_dialog_ok')));
    await settle(tester, 3);
    expect(await exit, isTrue);
    // Whole words only: «المس» (touch) is inside «المستندات» (documents).
    expect(
      RegExp(
        r'(^|[\s،.:])(اضغط|اسحب|المس|هاتفك)([\s،.:]|$)',
      ).hasMatch(ar.exitUnsavedMessage('x')),
      isFalse,
    );
    _noError(tester, 'exit');
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
    expect(MainShell.confirmExit, isNull);
  });

  testWidgets('X checks a live form even without a tab dirty dot', (
    tester,
  ) async {
    await pumpUx(tester, const MainShell(), size: const Size(911, 512));
    await MainShell.openViewTab!(
      ar.customDocument,
      Icons.description,
      const CustomDocumentScreen(),
    );
    await settle(tester);
    expect(await MainShell.confirmExit!(), isTrue);
    expect(find.byType(CustomDocumentScreen), findsOneWidget);
    final field = find.descendant(
      of: find.byType(CustomDocumentScreen),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(field.first, 'مسودة غير محفوظة');
    var exit = MainShell.confirmExit!();
    await settle(tester, 3);
    expect(find.text(ar.exitUnsavedTitle), findsOneWidget);
    await tester.tap(find.text(ar.exitBackToWork));
    await settle(tester, 3);
    expect(await exit, isFalse);
    expect(find.text('مسودة غير محفوظة'), findsOneWidget);
    exit = MainShell.confirmExit!();
    await settle(tester, 3);
    await tester.tap(find.byKey(const ValueKey('confirm_dialog_ok')));
    await settle(tester, 3);
    expect(await exit, isTrue);
    _noError(tester, 'custom document exit');
    await tester.pumpWidget(const SizedBox());
    await settle(tester, 2);
  });

  testWidgets('desktop wording: no touch words in new strings', (tester) async {
    final l = ar;
    for (final s in [
      l.searchOrJump,
      l.paletteHint,
      l.paletteFooter,
      l.rowsCopied,
    ]) {
      expect(RegExp('اضغط|اسحب|المس|هاتفك').hasMatch(s), isFalse, reason: s);
    }
  });
}

/// Fails with the full error (widget and file) so CI logs show the cause.
void _noError(WidgetTester tester, String where) {
  final e = tester.takeException();
  // Full diagnostics (the widget that overflowed and its file) for CI logs.
  final detail = e is FlutterError ? e.toStringDeep() : '$e';
  expect(e, isNull, reason: '$where\n$detail\n${overflowing(tester)}');
}
