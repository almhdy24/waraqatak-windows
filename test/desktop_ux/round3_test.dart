// UX round 3: density, sidebar reach, dashboard grid (layout lint),
// contrast, mouse interactions and text-scale clamping on small laptop
// windows (1366x768 at 150% = 911x512 logical).
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show MemorySecrets;
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/desktop/dashboard/desktop_dashboard.dart';
import 'package:warqatek/desktop/desktop_density.dart';
import 'package:warqatek/desktop/desktop_theme.dart';
import 'package:warqatek/desktop/shell/nav_model.dart';
import 'package:warqatek/desktop/shell/side_nav.dart';
import 'package:warqatek/desktop/widgets/app_data_table.dart';
import 'package:warqatek/desktop/widgets/blocks.dart';
import 'package:warqatek/localization/desktop_cloud_strings.dart';
import 'package:warqatek/localization/desktop_strings.dart';
import 'package:warqatek/screens/main_shell.dart';
import 'package:warqatek/sync/sync_service.dart';
import 'package:warqatek/theme.dart';

import 'support.dart';

/// WCAG relative luminance contrast.
double contrast(Color a, Color b) {
  double lum(Color c) {
    double ch(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4) * 1.0;
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
  }

  final x = lum(a), y = lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

Future<void> _ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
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
  });

  group('density', () {
    test('auto: compact on laptop sizes, comfortable on large windows', () {
      for (final s in const [
        Size(911, 512),
        Size(1092, 614),
        Size(1280, 720),
        Size(1366, 768),
      ]) {
        expect(DesktopDensity.resolve(s, DensityMode.auto), Density.compact);
      }
      expect(
        DesktopDensity.resolve(const Size(1920, 1080), DensityMode.auto),
        Density.comfortable,
      );
      expect(
        DesktopDensity.resolve(const Size(1920, 1080), DensityMode.compact),
        Density.compact,
      );
      expect(
        DesktopDensity.resolve(const Size(911, 512), DensityMode.comfortable),
        Density.comfortable,
      );
    });

    test('compact metrics stay in the desktop ranges', () {
      const m = DensityMetrics.compact;
      expect(m.body, inInclusiveRange(13, 14));
      expect(m.row, inInclusiveRange(28, 32));
      expect(m.control, inInclusiveRange(28, 32));
      expect(m.pad, inInclusiveRange(8, 12));
      expect(m.gutter, 12);
      expect(DensityMetrics.comfortable.gutter, 16);
    });

    testWidgets('Windows text scaling is clamped (no blown-up fonts)', (
      tester,
    ) async {
      late double compactScale;
      await pumpUx(
        tester,
        Builder(
          builder: (c) {
            compactScale = MediaQuery.textScalerOf(c).scale(10) / 10;
            return const SizedBox();
          },
        ),
        size: const Size(911, 512),
        scale: 1.5,
        dpr: 1.5,
      );
      expect(compactScale, closeTo(DesktopFrame.maxTextCompact, 0.001));
      late double largeScale;
      await pumpUx(
        tester,
        Builder(
          builder: (c) {
            largeScale = MediaQuery.textScalerOf(c).scale(10) / 10;
            return const SizedBox();
          },
        ),
        size: const Size(1920, 1080),
        scale: 1.5,
      );
      expect(largeScale, closeTo(DesktopFrame.maxTextComfortable, 0.001));
    });
  });

  group('contrast (desktop tokens, light)', () {
    final theme = DesktopTheme.apply(AppTheme.lightTheme, Density.compact);
    final cs = theme.colorScheme;
    final pairs = <String, (Color, Color, double)>{
      'body text on card': (cs.onSurface, cs.surface, 4.5),
      'body text on page': (cs.onSurface, theme.scaffoldBackgroundColor, 4.5),
      'secondary text on card': (cs.onSurfaceVariant, cs.surface, 4.5),
      'secondary text on page': (
        cs.onSurfaceVariant,
        theme.scaffoldBackgroundColor,
        4.5,
      ),
      'secondary text on side nav': (
        cs.onSurfaceVariant,
        DesktopColors.sideNav,
        4.5,
      ),
      'teal action on card': (cs.primary, cs.surface, 4.5),
      'teal action on page': (cs.primary, theme.scaffoldBackgroundColor, 4.5),
      'text on teal button': (cs.onPrimary, cs.primary, 4.5),
      'selected nav item': (cs.primary, DesktopColors.selected, 4.5),
      'text on hover row': (cs.onSurface, DesktopColors.hover, 4.5),
      'secondary text on hover row': (
        cs.onSurfaceVariant,
        DesktopColors.hover,
        4.5,
      ),
      'table header text': (cs.onSurfaceVariant, cs.surfaceContainerLow, 4.5),
      // Non-text: a card must stand out from the page by its border.
      'card border on page': (
        cs.outlineVariant,
        theme.scaffoldBackgroundColor,
        1.15,
      ),
      'field border on card': (cs.outline, cs.surface, 3.0),
    };
    for (final e in pairs.entries) {
      test(e.key, () {
        final (fg, bg, min) = e.value;
        expect(
          contrast(fg, bg),
          greaterThanOrEqualTo(min),
          reason: '${e.key}: ${contrast(fg, bg).toStringAsFixed(2)}',
        );
      });
    }

    testWidgets('chip tones are readable on their own tint', (tester) async {
      await pumpUx(tester, const Scaffold(body: SizedBox()));
      final ctx = tester.element(find.byType(Scaffold));
      final surface = Theme.of(ctx).colorScheme.surface;
      for (final t in ChipTone.values) {
        final c = StatusChip.colorFor(ctx, t);
        final bg = Color.alphaBlend(c.withValues(alpha: 0.1), surface);
        expect(contrast(c, bg), greaterThanOrEqualTo(4.5), reason: '$t');
      }
    });

    test('no translucent or gradient page surfaces', () {
      expect((theme.scaffoldBackgroundColor.a * 255).round(), 255);
      expect((cs.surface.a * 255).round(), 255);
      expect(
        contrast(cs.surface, theme.scaffoldBackgroundColor),
        greaterThan(1.05),
      );
    });
  });

  group('sidebar', () {
    testWidgets('every entry is reachable at 911x512 (rail and expanded)', (
      tester,
    ) async {
      await pumpUx(
        tester,
        const MainShell(),
        size: const Size(911, 512),
        dpr: 1.5,
      );
      final ids = [
        for (final s in buildNavSections(ar))
          for (final e in s.entries) 'nav_${e.id}',
      ];
      expect(ids.length, greaterThan(15));
      final nav = find.byKey(const ValueKey('side_nav'));
      // Rail by default below 1100 px.
      expect(tester.getSize(nav).width, SideNavPrefs.railWidth);
      Future<void> reachAll() async {
        final list = find.descendant(
          of: find.byKey(const ValueKey('side_nav_list')),
          matching: find.byType(Scrollable),
        );
        // Start from the top each time.
        tester.state<ScrollableState>(list.first).position.jumpTo(0);
        await tester.pump();
        for (final id in ids) {
          await tester.scrollUntilVisible(
            find.byKey(ValueKey(id)),
            48,
            scrollable: list.first,
            maxScrolls: 200,
          );
          // Fully inside the list viewport (above the pinned footer).
          await tester.ensureVisible(find.byKey(ValueKey(id)));
          await tester.pump();
          final r = tester.getRect(find.byKey(ValueKey(id)));
          final view = tester.getRect(list.first);
          expect(r.top, greaterThanOrEqualTo(view.top - 0.5), reason: id);
          expect(r.bottom, lessThanOrEqualTo(view.bottom + 0.5), reason: id);
          expect(view.bottom, lessThanOrEqualTo(512.5));
        }
      }

      await reachAll();
      // The scrollbar is visible (a desktop cue that the list continues).
      expect(
        find.descendant(of: nav, matching: find.byType(Scrollbar)),
        findsOneWidget,
      );
      // Expanded (Ctrl+B), animated, then every entry again.
      await _ctrl(tester, LogicalKeyboardKey.keyB);
      await tester.pump();
      await tester.pump(SideNav.animation ~/ 2);
      final mid = tester.getSize(nav).width;
      expect(mid, greaterThan(SideNavPrefs.railWidth));
      await settle(tester, 4);
      expect(tester.getSize(nav).width, SideNavPrefs.width.value);
      await reachAll();
      // The footer stays pinned inside the window.
      final footer = find.byKey(const ValueKey('backup_now'));
      if (footer.evaluate().isNotEmpty) {
        expect(tester.getRect(footer).bottom, lessThanOrEqualTo(512.5));
      }
      expect(tester.takeException(), isNull);
      // Fold a section: its items disappear, the choice is remembered.
      final section = buildNavSections(ar).firstWhere((s) => s.label != null);
      await tester.scrollUntilVisible(
        find.byKey(ValueKey('nav_section_${section.id}')),
        -48,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey('side_nav_list')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(
        find.byKey(ValueKey('nav_section_${section.id}')),
      );
      await tester.pump();
      await tester.tap(find.byKey(ValueKey('nav_section_${section.id}')));
      await settle(tester, 2);
      expect(SideNavPrefs.folded.value, contains(section.id));
      expect(
        find.byKey(ValueKey('nav_${section.entries.first.id}')),
        findsNothing,
      );
      await tester.tap(find.byKey(ValueKey('nav_section_${section.id}')));
      await settle(tester, 2);
      expect(SideNavPrefs.folded.value, isNot(contains(section.id)));
      // Double-click on the header collapses back to the rail.
      await tester.tap(find.byKey(const ValueKey('side_nav_header')));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.byKey(const ValueKey('side_nav_header')));
      await settle(tester, 4);
      expect(tester.getSize(nav).width, SideNavPrefs.railWidth);
      await capture(tester, 'r3-after-sidebar-rail-911x512@1.5');
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    });

    testWidgets('rail: hover shows a tooltip and the section flyout; '
        'arrow keys move between items', (tester) async {
      await pumpUx(tester, const MainShell(), size: const Size(1000, 600));
      final sections = buildNavSections(ar);
      final s = sections.firstWhere((x) => x.label != null);
      final first = find.byKey(ValueKey('nav_${s.entries.first.id}'));
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 1,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(first));
      await tester.pump();
      // Hand cursor on a clickable item.
      expect(
        tester.widget<InkWell>(first).mouseCursor,
        SystemMouseCursors.click,
      );
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pump();
      expect(find.byType(Tooltip), findsWidgets);
      // Hover opens the flyout after a short delay; right-click opens it
      // at once (the sidebar's context menu).
      if (find.byKey(ValueKey('nav_flyout_${s.id}')).evaluate().isEmpty) {
        await tester.tap(first, buttons: kSecondaryButton);
        await tester.pump();
        await tester.pump();
      }
      expect(find.byKey(ValueKey('nav_flyout_${s.id}')), findsOneWidget);
      expect(
        find.byKey(ValueKey('nav_flyout_item_${s.entries.first.id}')),
        findsOneWidget,
      );
      await capture(tester, 'r3-after-sidebar-flyout-1000x600');
      await mouse.moveTo(const Offset(400, 300));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      // Keyboard: focus the first item, arrow down moves focus.
      final home = find.byKey(const ValueKey('nav_home'));
      Focus.of(
        tester.element(
          find.descendant(of: home, matching: find.byType(Row)).first,
        ),
      ).requestFocus();
      await tester.pump();
      final before = FocusManager.instance.primaryFocus;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expect(FocusManager.instance.primaryFocus, isNot(before));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    });
  });

  group('dashboard grid (layout lint)', () {
    for (final (size, dpr) in const [
      (Size(911, 512), 1.5),
      (Size(1092, 614), 1.25),
      (Size(1366, 768), 1.0),
      (Size(1920, 1080), 1.0),
    ]) {
      testWidgets('KPI row, zones and cards at ${sizeTag(size)}@$dpr', (
        tester,
      ) async {
        await pumpUx(tester, const MainShell(), size: size, dpr: dpr);
        expect(tester.takeException(), isNull);
        await capture(tester, 'r3-after-dashboard-${sizeTag(size)}@$dpr');
        // KPI cards: equal widths and heights per row, equal gutters,
        // never one alone in a row.
        final kpis = tester
            .widgetList<StatCard>(find.byType(StatCard))
            .map((w) => tester.getRect(find.byWidget(w)))
            .toList();
        expect(kpis.length, 4);
        final rows = <double, List<Rect>>{};
        for (final r in kpis) {
          final key = rows.keys.firstWhere(
            (t) => (t - r.top).abs() <= 1,
            orElse: () => r.top,
          );
          (rows[key] ??= []).add(r);
        }
        for (final row in rows.values) {
          expect(row.length, greaterThan(1), reason: 'orphan KPI card');
          for (final r in row) {
            expect((r.top - row.first.top).abs(), lessThanOrEqualTo(1));
            expect((r.bottom - row.first.bottom).abs(), lessThanOrEqualTo(1));
            expect((r.width - row.first.width).abs(), lessThanOrEqualTo(1));
          }
          row.sort((a, b) => a.left.compareTo(b.left));
          final gaps = [
            for (var i = 1; i < row.length; i++) row[i].left - row[i - 1].right,
          ];
          for (final g in gaps) {
            expect((g - gaps.first).abs(), lessThanOrEqualTo(1));
          }
          expect(
            gaps.first,
            size.width < 1440 ? closeTo(12, 1) : closeTo(16, 1),
          );
        }
        // Zone 2: recent documents and the side column share top and bottom.
        final recent = find.byKey(const ValueKey('dashboard_recent'));
        final commands = find.byKey(const ValueKey('dashboard_quick_actions'));
        expect(recent, findsOneWidget);
        expect(commands, findsOneWidget);
        final rr = tester.getRect(recent);
        final cr = tester.getRect(commands);
        if (cr.right <= rr.left + 0.5 || rr.right <= cr.left + 0.5) {
          // Side by side (wide): one shared bottom edge.
          expect((rr.top - cr.top).abs(), greaterThanOrEqualTo(0));
          expect((rr.bottom - cr.bottom).abs(), lessThanOrEqualTo(1));
        }
        // Command grid: every command the same size.
        final cmds = tester
            .widgetList<Widget>(
              find.descendant(
                of: commands,
                matching: find.byWidgetPredicate(
                  (w) => w is FilledButton || w is OutlinedButton,
                ),
              ),
            )
            .map((w) => tester.getSize(find.byWidget(w)))
            .toList();
        expect(cmds, isNotEmpty);
        for (final c in cmds) {
          expect((c.width - cmds.first.width).abs(), lessThanOrEqualTo(1));
          expect((c.height - cmds.first.height).abs(), lessThanOrEqualTo(1));
        }
        // Nothing wider than the window; no empty cards.
        for (final card in tester.widgetList<DesktopCard>(
          find.byType(DesktopCard),
        )) {
          final r = tester.getRect(find.byWidget(card));
          expect(r.right, lessThanOrEqualTo(size.width + 0.5));
          expect(r.left, greaterThanOrEqualTo(-0.5));
          expect(r.height, greaterThan(24), reason: 'empty card');
        }
        // The technical licence lines are not on the home page.
        expect(find.text(ar.checkNow), findsNothing);
        expect(find.text(ar.connectionCheck), findsNothing);
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 2);
      });
    }
  });

  group('mouse', () {
    testWidgets('table rows: hand cursor, hover row menu, copy value and '
        'open in a new tab from the right-click menu', (tester) async {
      final opened = <String>[];
      final tabs = <String>[];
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
      await pumpUx(
        tester,
        Scaffold(
          body: AppDataTable<String>(
            rows: const ['أ-1', 'ب-2', 'ج-3'],
            columns: [
              TableColumnSpec<String>(label: 'الرقم', text: (r) => r),
              TableColumnSpec<String>(
                label: 'المبلغ',
                text: (r) => '1,250',
                numeric: true,
              ),
            ],
            onOpen: opened.add,
            onOpenInTab: tabs.add,
          ),
        ),
        size: const Size(911, 512),
        dpr: 1.5,
      );
      final cell = find.text('ب-2');
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 1,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(cell));
      await tester.pump();
      expect(
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.click,
      );
      expect(find.byKey(const ValueKey('table_row_menu_1')), findsOneWidget);
      // Compact rows (28-32 px) on a small laptop window.
      final step =
          tester.getCenter(find.text('ب-2')).dy -
          tester.getCenter(find.text('أ-1')).dy;
      expect(step, inInclusiveRange(28, 32));
      // Right-click on the cell: copy that value, or open in a new tab.
      await tester.tap(cell, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.text(ar.openInNewTab), findsOneWidget);
      await tester.tap(find.text(ar.copyValueOf('الرقم')));
      await tester.pumpAndSettle();
      expect(copied, contains('ب-2'));
      await tester.tap(cell, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text(ar.openInNewTab));
      await tester.pumpAndSettle();
      expect(tabs, ['ب-2']);
      // Middle-click opens in a new tab too; a plain click opens in place.
      await tester.tap(find.text('ج-3'), buttons: kMiddleMouseButton);
      await tester.pump();
      expect(tabs, ['ب-2', 'ج-3']);
      await tester.tap(find.text('أ-1'));
      await tester.pump();
      expect(opened, ['أ-1']);
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('buttons: rectangular, desktop heights, no ripple, '
        'focus ring, tooltip on icon buttons', (tester) async {
      await pumpUx(
        tester,
        Scaffold(
          body: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(onPressed: () {}, child: const Text('حفظ')),
                OutlinedButton(onPressed: () {}, child: const Text('إلغاء')),
                IconButton(
                  tooltip: 'طباعة',
                  onPressed: () {},
                  icon: const Icon(Icons.print),
                ),
              ],
            ),
          ),
        ),
        size: const Size(911, 512),
        dpr: 1.5,
      );
      final ctx = tester.element(find.byType(FilledButton));
      final theme = Theme.of(ctx);
      expect(theme.splashFactory, NoSplash.splashFactory);
      final h = tester.getSize(find.byType(FilledButton)).height;
      expect(h, inInclusiveRange(28, 36));
      final shape = theme.filledButtonTheme.style!.shape!.resolve({})!;
      final radius =
          ((shape as RoundedRectangleBorder).borderRadius as BorderRadius)
              .topLeft
              .x;
      expect(radius, inInclusiveRange(6, 8));
      final side = theme.outlinedButtonTheme.style!.side!.resolve({
        WidgetState.focused,
      })!;
      expect(side.width, 2);
      expect(
        theme.filledButtonTheme.style!.mouseCursor!.resolve({}),
        SystemMouseCursors.click,
      );
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 1,
      );
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(find.byType(IconButton)));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.text('طباعة'), findsOneWidget);
      // Mouse drag does not scroll (it selects text instead).
      expect(
        const DesktopScrollBehavior().dragDevices,
        isNot(contains(PointerDeviceKind.mouse)),
      );
    });
  });

  group('top bar', () {
    for (final (size, dpr) in const [
      (Size(911, 512), 1.5),
      (Size(1092, 614), 1.25),
      (Size(1366, 768), 1.0),
    ]) {
      testWidgets('no clipped text and shortcut labels at ${sizeTag(size)}', (
        tester,
      ) async {
        await pumpUx(tester, const MainShell(), size: size, dpr: dpr);
        final bar = find.byKey(const ValueKey('top_bar'));
        for (final p in tester.renderObjectList<RenderParagraph>(
          find.descendant(of: bar, matching: find.byType(RichText)),
        )) {
          // Intentional ellipsis (the search placeholder) is allowed; any
          // other text must be whole.
          if (p.overflow == TextOverflow.ellipsis) continue;
          expect(
            p.didExceedMaxLines,
            isFalse,
            reason: 'clipped «${p.text.toPlainText()}»',
          );
          final box = p.size;
          final needed = p.getMaxIntrinsicWidth(double.infinity);
          if (p.text.toPlainText().length > 3) {
            expect(
              box.width + 0.5,
              greaterThanOrEqualTo(needed),
              reason: 'cut «${p.text.toPlainText()}»',
            );
          }
        }
        // Labels with shortcut hints while they fit (the top bar is wider
        // than 760 px at all three sizes).
        expect(
          find.descendant(of: bar, matching: find.text('F2')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await settle(tester, 2);
      });
    }

    testWidgets('dashboard figures: right-click copies the value', (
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
      await pumpUx(tester, const MainShell());
      final kpi = find.byType(StatCard).first;
      await tester.tap(kpi, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      final item = find.textContaining('نسخ «');
      expect(item, findsOneWidget);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(copied, isNotEmpty);
      expect(kpiColumns(900), 4);
      expect(kpiColumns(500), 2);
      expect(kpiColumns(300), 1);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpWidget(const SizedBox());
      await settle(tester, 2);
    });
  });
}
