// Display settings (interface size, text size, font): applied to the whole
// app by DesktopFrame, changed from Settings and with Ctrl+= / Ctrl+- /
// Ctrl+0, and the main screens still lay out without overflow.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show MemorySecrets;
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/desktop/desktop_density.dart';
import 'package:warqatek/desktop/display_settings.dart';
import 'package:warqatek/localization/desktop_strings.dart';
import 'package:warqatek/screens/main_shell.dart';
import 'package:warqatek/screens/settings_screen.dart';
import 'package:warqatek/sync/sync_service.dart';

import 'support.dart';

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

  late BuildContext inner;
  Widget probe() => Builder(
    builder: (c) {
      inner = c;
      return const Scaffold(body: Center(child: Text('نص')));
    },
  );

  testWidgets('interface size zooms the whole app; density follows', (
    tester,
  ) async {
    await pumpUx(tester, probe(), size: const Size(1920, 1080));
    expect(MediaQuery.sizeOf(inner), const Size(1920, 1080));
    expect(DesktopDensity.of(inner), Density.comfortable);
    await DisplaySettings.setUiScale(1.5);
    await tester.pump();
    expect(MediaQuery.sizeOf(inner).width, closeTo(1280, 0.5));
    expect(MediaQuery.sizeOf(inner).height, closeTo(720, 0.5));
    expect(DesktopDensity.of(inner), Density.compact);
    // The text is painted 1.5 times larger on screen.
    final r = tester.getRect(find.text('نص'));
    expect(r.center.dx, closeTo(960, 2));
    expect(r.center.dy, closeTo(540, 2));
  });

  testWidgets('Ctrl+= / Ctrl+- / Ctrl+0 step the interface size', (
    tester,
  ) async {
    await pumpUx(tester, probe(), size: const Size(1366, 768));
    Future<void> ctrl(LogicalKeyboardKey k) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(k);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    // Give focus to something inside the app.
    FocusScope.of(inner).requestFocus();
    await tester.pump();
    await ctrl(LogicalKeyboardKey.equal);
    expect(DisplaySettings.uiScale.value, 1.1);
    await ctrl(LogicalKeyboardKey.equal);
    expect(DisplaySettings.uiScale.value, 1.25);
    await ctrl(LogicalKeyboardKey.minus);
    expect(DisplaySettings.uiScale.value, 1.1);
    await ctrl(LogicalKeyboardKey.digit0);
    expect(DisplaySettings.uiScale.value, 1.0);
    for (var i = 0; i < 6; i++) {
      await ctrl(LogicalKeyboardKey.minus);
    }
    expect(DisplaySettings.uiScale.value, DisplaySettings.uiScales.first);
  });

  testWidgets('text size multiplies the Windows text scale; font choice', (
    tester,
  ) async {
    await pumpUx(tester, probe(), size: const Size(1920, 1080));
    final base = MediaQuery.textScalerOf(inner).scale(10);
    await DisplaySettings.setTextScale(1.3);
    await tester.pump();
    expect(MediaQuery.textScalerOf(inner).scale(10), closeTo(base * 1.3, 0.01));
    expect(Theme.of(inner).textTheme.bodyMedium!.fontFamily, 'Tajawal');
    await DisplaySettings.setFont(AppFont.system);
    await tester.pump();
    expect(
      Theme.of(inner).textTheme.bodyMedium!.fontFamily,
      DisplaySettings.systemFontFamily,
    );
    expect(
      Theme.of(
        inner,
      ).filledButtonTheme.style!.textStyle!.resolve({})!.fontFamily,
      DisplaySettings.systemFontFamily,
    );
    await DisplaySettings.reset();
    await tester.pump();
    expect(DisplaySettings.textScale.value, 1.0);
    expect(DisplaySettings.font.value, AppFont.tajawal);
  });

  for (final (ui, text) in const [(1.5, 1.3), (1.25, 1.15), (0.9, 0.9)]) {
    testWidgets('main screens lay out at interface $ui, text $text', (
      tester,
    ) async {
      await pumpUx(tester, const MainShell(), size: const Size(1366, 768));
      await DisplaySettings.setUiScale(ui);
      await DisplaySettings.setTextScale(text);
      await settle(tester, 4);
      expect(tester.takeException(), isNull, reason: overflowing(tester));
      await capture(tester, 'display-dashboard-ui$ui-text$text');
      for (final k in [LogicalKeyboardKey.digit2, LogicalKeyboardKey.digit5]) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(k);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await settle(tester, 4);
        expect(tester.takeException(), isNull, reason: overflowing(tester));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await settle(tester, 5);
      expect(tester.takeException(), isNull, reason: overflowing(tester));
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    });
  }

  testWidgets('settings: the display section changes the settings', (
    tester,
  ) async {
    await pumpUx(tester, const SettingsScreen(), size: const Size(1366, 768));
    // Two-pane settings: open the appearance category.
    final cat = find.descendant(
      of: find.byKey(const ValueKey('settings_categories')),
      matching: find.text('المظهر واللغة'),
    );
    if (cat.evaluate().isNotEmpty) {
      await tester.tap(cat.first);
      await settle(tester, 2);
    }
    expect(find.byKey(const ValueKey('settings_display')), findsOneWidget);
    await tester.ensureVisible(find.text('125%'));
    await tester.tap(find.text('125%'));
    await settle(tester, 2);
    expect(DisplaySettings.uiScale.value, 1.25);
    await tester.ensureVisible(find.text(ar.displayTextLarge));
    await tester.tap(find.text(ar.displayTextLarge));
    await settle(tester, 2);
    expect(DisplaySettings.textScale.value, 1.15);
    await tester.ensureVisible(find.text(ar.displayFontSystem));
    await tester.tap(find.text(ar.displayFontSystem));
    await settle(tester, 2);
    expect(DisplaySettings.font.value, AppFont.system);
    await capture(tester, 'display-settings-1366x768');
    await tester.ensureVisible(find.byKey(const ValueKey('display_reset')));
    await tester.tap(find.byKey(const ValueKey('display_reset')));
    await settle(tester, 2);
    expect(DisplaySettings.uiScale.value, 1.0);
    expect(DisplaySettings.textScale.value, 1.0);
    expect(DisplaySettings.font.value, AppFont.tajawal);
    expect(tester.takeException(), isNull);
  });
}
