@Timeout(Duration(seconds: 90))
library;

// UX round 3, step 1: reproduce on small laptop windows. Records (does not
// fail on) overflow, exceptions, clipped top-bar text and sidebar entries a
// user cannot reach, at the effective sizes of a 1366x768 laptop at 100%,
// 125% and 150% scaling and larger. Writes build/ux/r3-audit.txt and PNGs
// named r3-<prefix>-<screen>-<size>@<dpr>.png (prefix from R3_PREFIX,
// "before" or "after").
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show MemorySecrets;
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/desktop/reports/report_center.dart';
import 'package:warqatek/screens/main_shell.dart';
import 'package:warqatek/screens/settings_screen.dart';
import 'package:warqatek/screens/sync/sync_screen.dart';
import 'package:warqatek/sync/sync_service.dart';

import 'support.dart';
import 'sync_fixture.dart';

/// (logical size, device pixel ratio): 1366x768 at 150% / 125% / 100%,
/// 1280x720, 1920x1080.
const r3Cases = [
  (Size(911, 512), 1.5),
  (Size(1092, 614), 1.25),
  (Size(1280, 720), 1.0),
  (Size(1366, 768), 1.0),
  (Size(1920, 1080), 1.0),
];

final _log = <String>[];

void _note(String s) {
  _log.add(s);
  debugPrint('R3 $s');
}

String get _prefix => Platform.environment['R3_PREFIX'] ?? 'after';

Future<void> _shot(WidgetTester tester, String name, Size s, double dpr) =>
    capture(tester, 'r3-$_prefix-$name-${sizeTag(s)}@$dpr');

/// Collects every pending exception (overflow, assertion) as text.
void _errors(WidgetTester tester, String where) {
  Object? e;
  var n = 0;
  while ((e = tester.takeException()) != null && n < 20) {
    n++;
    final first = e.toString().split('\n').first;
    _note('$where: EXCEPTION $first');
  }
  final over = overflowing(tester);
  if (over.isNotEmpty) {
    _note('$where: OVERFLOW $over');
  }
}

/// Text that was cut (ellipsis or clipped) inside [root].
void _clipped(WidgetTester tester, Finder root, String where) {
  for (final r in tester.renderObjectList<RenderParagraph>(
    find.descendant(of: root, matching: find.byType(RichText)),
  )) {
    if (r.didExceedMaxLines) {
      _note('$where: CLIPPED «${r.text.toPlainText()}»');
    }
  }
}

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
    final dir = Directory('build/ux')..createSync(recursive: true);
    File(
      '${dir.path}/r3-audit-$_prefix.txt',
    ).writeAsStringSync('${_log.join('\n')}\n');
  });

  for (final (size, dpr) in r3Cases) {
    final tag = '${sizeTag(size)}@$dpr';
    testWidgets('audit shell $tag', (tester) async {
      await pumpUx(tester, const MainShell(), size: size, dpr: dpr);
      _errors(tester, 'home $tag');
      _clipped(tester, find.byKey(const ValueKey('top_bar')), 'top bar $tag');
      await _shot(tester, 'home', size, dpr);
      // Sidebar: which entries are on screen, which only after scrolling,
      // which never.
      final nav = find.byKey(const ValueKey('side_nav'));
      final navBox = tester.getRect(nav);
      final ids = <String>[
        for (final w in tester.widgetList<Widget>(
          find.descendant(
            of: nav,
            matching: find.byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith('nav_'),
            ),
          ),
        ))
          (w.key! as ValueKey<String>).value,
      ];
      final hidden = <String>[];
      for (final id in ids) {
        final r = tester.getRect(find.byKey(ValueKey(id)));
        if (r.bottom > navBox.bottom || r.top < navBox.top) {
          hidden.add(id);
        }
      }
      _note(
        'sidebar $tag: ${ids.length} built, ${hidden.length} below the fold'
        ' (${hidden.join(', ')}); nav height ${navBox.height.round()}',
      );
      final list = find.descendant(of: nav, matching: find.byType(Scrollable));
      if (list.evaluate().isEmpty) {
        _note('sidebar $tag: NOT SCROLLABLE');
      } else {
        for (final id in hidden) {
          try {
            await tester.scrollUntilVisible(
              find.byKey(ValueKey(id)),
              60,
              scrollable: list.first,
              maxScrolls: 80,
            );
          } catch (_) {
            _note('sidebar $tag: UNREACHABLE $id');
          }
        }
      }
      await _shot(tester, 'sidebar-scrolled', size, dpr);
      _errors(tester, 'sidebar $tag');
      for (final (i, id) in [
        'documents',
        'customers',
        'products',
        'settings',
      ].indexed) {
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
        _errors(tester, '$id $tag');
        await _shot(tester, id, size, dpr);
      }
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle(tester, 3);
      _errors(tester, 'palette $tag');
      await _shot(tester, 'palette', size, dpr);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await settle(tester, 5);
      _errors(tester, 'invoice editor $tag');
      await _shot(tester, 'invoice', size, dpr);
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
      tester.takeException();
    });

    testWidgets('audit pages $tag', (tester) async {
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
        await pumpUx(tester, screen, size: size, dpr: dpr);
        _errors(tester, '$name $tag');
        await _shot(tester, name, size, dpr);
      }
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
      tester.takeException();
    });
  }
}
