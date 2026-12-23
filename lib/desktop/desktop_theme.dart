import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import '../theme.dart';
import 'desktop_density.dart';
import 'display_settings.dart';

/// Desktop variants of the brand tokens (UX-3): same teal for actions,
/// clearer surfaces and text for laptop LCDs. Every pair is checked by
/// test/desktop_ux/contrast_test.dart.
abstract final class DesktopColors {
  /// Page background, a step darker than cards so cards read clearly.
  static const page = Color(0xFFEEF1F4);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFD5DBE1);

  /// Field and outlined-button borders: 3.3:1 on white (WCAG non-text).
  static const borderStrong = Color(0xFF848F9B);
  static const text = Color(0xFF1F2328);

  /// Secondary text: 7.6:1 on white, 6.7:1 on [page].
  static const muted = Color(0xFF4B5563);
  static const primary = Color(0xFF155E63);
  static const hover = Color(0xFFE6F0F0);
  static const selected = Color(0xFFD3E6E6);
  static const sideNav = Color(0xFFF7F9FA);

  // Dark variants.
  static const darkPage = Color(0xFF0D1413);
  static const darkSurface = Color(0xFF17211F);
  static const darkBorder = Color(0xFF34423F);
  static const darkMuted = Color(0xFFB4BEBC);
}

/// Applies the desktop look on top of [AppTheme]: rectangular buttons with
/// hover, pressed and focus states (no touch ripples), dense controls in
/// compact mode, 1 px borders, readable weights.
abstract final class DesktopTheme {
  static ThemeData apply(
    ThemeData base,
    Density density, {
    String fontFamily = 'Tajawal',
  }) {
    final compact = density == Density.compact;
    final m = compact ? DensityMetrics.compact : DensityMetrics.comfortable;
    final dark = base.brightness == Brightness.dark;
    final cs = base.colorScheme.copyWith(
      surface: dark ? DesktopColors.darkSurface : DesktopColors.surface,
      outlineVariant: dark ? DesktopColors.darkBorder : DesktopColors.border,
      outline: dark ? DesktopColors.darkMuted : DesktopColors.borderStrong,
      onSurfaceVariant: dark ? DesktopColors.darkMuted : DesktopColors.muted,
      onSurface: dark ? null : DesktopColors.text,
      surfaceContainerLow: dark ? null : const Color(0xFFF6F8FA),
      surfaceContainer: dark ? null : const Color(0xFFF1F4F6),
    );
    final text = cs.onSurface;
    final control = m.control;
    const radius = 6.0;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
    );
    final themed = fontFamily == 'Tajawal'
        ? base.textTheme
        : base.textTheme.apply(
            fontFamily: fontFamily,
            fontFamilyFallback: const ['Tajawal'],
          );
    final textTheme = themed.copyWith(
      titleLarge: themed.titleLarge?.copyWith(fontSize: compact ? 18 : 20),
      titleMedium: themed.titleMedium?.copyWith(fontSize: compact ? 15 : 16),
      titleSmall: themed.titleSmall?.copyWith(fontSize: compact ? 13.5 : 14),
      bodyLarge: themed.bodyLarge?.copyWith(
        fontSize: compact ? 14 : 15,
        fontWeight: FontWeight.w500,
        color: text,
      ),
      bodyMedium: themed.bodyMedium?.copyWith(
        fontSize: m.body,
        fontWeight: FontWeight.w500,
        height: 1.4,
        color: text,
      ),
      bodySmall: themed.bodySmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: cs.onSurfaceVariant,
      ),
      labelLarge: themed.labelLarge?.copyWith(fontSize: compact ? 13 : 14),
      labelMedium: themed.labelMedium?.copyWith(fontSize: 12),
      labelSmall: themed.labelSmall?.copyWith(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: cs.onSurfaceVariant,
      ),
    );

    // Hover tint, stronger when pressed, a 2 px ring on keyboard focus.
    WidgetStateProperty<Color?> overlay(Color c) =>
        WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.pressed)) return c.withValues(alpha: 0.16);
          if (s.contains(WidgetState.hovered)) return c.withValues(alpha: 0.08);
          if (s.contains(WidgetState.focused)) return c.withValues(alpha: 0.10);
          return null;
        });
    WidgetStateProperty<BorderSide?> side({BorderSide? normal}) =>
        WidgetStateProperty.resolveWith((s) {
          if (s.contains(WidgetState.focused)) {
            return BorderSide(color: cs.primary, width: 2);
          }
          return normal;
        });
    final cursor = WidgetStateProperty.resolveWith<MouseCursor?>(
      (s) => s.contains(WidgetState.disabled)
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
    );
    final pad = EdgeInsets.symmetric(horizontal: compact ? 12 : 16);
    final labelStyle = TextStyle(
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamily == 'Tajawal' ? null : const ['Tajawal'],
      fontSize: compact ? 13 : 14,
      fontWeight: FontWeight.w700,
      height: 1.2,
    );
    ButtonStyle common(Color tint, {BorderSide? border}) => ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(compact ? 56 : 64, control)),
      fixedSize: null,
      padding: WidgetStatePropertyAll(pad),
      shape: WidgetStatePropertyAll(shape),
      overlayColor: overlay(tint),
      side: side(normal: border),
      mouseCursor: cursor,
      splashFactory: NoSplash.splashFactory,
      visualDensity: VisualDensity.standard,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: WidgetStatePropertyAll(labelStyle),
      iconSize: WidgetStatePropertyAll(compact ? 18 : 20),
    );

    return base.copyWith(
      colorScheme: cs,
      scaffoldBackgroundColor: dark
          ? DesktopColors.darkPage
          : DesktopColors.page,
      canvasColor: cs.surface,
      visualDensity: compact
          ? const VisualDensity(horizontal: -2, vertical: -2)
          : VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      splashFactory: NoSplash.splashFactory,
      hoverColor: cs.primary.withValues(alpha: 0.06),
      focusColor: cs.primary.withValues(alpha: 0.12),
      highlightColor: cs.primary.withValues(alpha: 0.12),
      textTheme: textTheme,
      dividerColor: cs.outlineVariant,
      dividerTheme: base.dividerTheme.copyWith(color: cs.outlineVariant),
      filledButtonTheme: FilledButtonThemeData(style: common(cs.onPrimary)),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: common(cs.onPrimary).copyWith(
          elevation: const WidgetStatePropertyAll(0),
          // Disabled buttons must look disabled (no fixed colours).
          backgroundColor: WidgetStateProperty.resolveWith(
            (st) => st.contains(WidgetState.disabled)
                ? cs.onSurface.withValues(alpha: 0.12)
                : cs.primary,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (st) => st.contains(WidgetState.disabled)
                ? cs.onSurface.withValues(alpha: 0.38)
                : cs.onPrimary,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: common(cs.primary, border: BorderSide(color: cs.outline))
            .copyWith(
              foregroundColor: WidgetStateProperty.resolveWith(
                (st) => st.contains(WidgetState.disabled)
                    ? cs.onSurface.withValues(alpha: 0.38)
                    : cs.primary,
              ),
              backgroundColor: WidgetStatePropertyAll(cs.surface),
            ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: common(cs.primary).copyWith(
          minimumSize: WidgetStatePropertyAll(Size(40, control)),
          padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
          ),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(control, control)),
          maximumSize: WidgetStatePropertyAll(Size(control + 8, control + 8)),
          padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
          iconSize: WidgetStatePropertyAll(compact ? 20 : 22),
          shape: WidgetStatePropertyAll(shape),
          overlayColor: overlay(cs.onSurface),
          side: side(),
          mouseCursor: cursor,
          splashFactory: NoSplash.splashFactory,
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, compact ? 30 : 34)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 10),
          ),
          visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: WidgetStatePropertyAll(shape),
          side: WidgetStatePropertyAll(BorderSide(color: cs.outline)),
          overlayColor: overlay(cs.primary),
          mouseCursor: cursor,
          splashFactory: NoSplash.splashFactory,
          textStyle: WidgetStatePropertyAll(
            labelStyle.copyWith(fontSize: 12.5, fontWeight: FontWeight.w500),
          ),
        ),
      ),
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        isDense: compact,
        fillColor: cs.surface,
        contentPadding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: compact ? 9 : 12,
        ),
        border: _border(cs.outline),
        enabledBorder: _border(cs.outline),
        focusedBorder: _border(cs.primary, 2),
        errorBorder: _border(cs.error),
        focusedErrorBorder: _border(cs.error, 2),
        hintStyle: base.inputDecorationTheme.hintStyle?.copyWith(
          color: cs.onSurfaceVariant,
        ),
      ),
      cardTheme: base.cardTheme.copyWith(
        color: cs.surface,
        elevation: 0,
        margin: EdgeInsets.all(compact ? 4 : 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: cs.outlineVariant),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        padding: EdgeInsets.symmetric(horizontal: compact ? 4 : 6),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        shape: shape,
        side: BorderSide(color: cs.outline),
      ),
      listTileTheme: base.listTileTheme.copyWith(
        dense: compact,
        minVerticalPadding: compact ? 4 : 8,
        visualDensity: compact
            ? const VisualDensity(vertical: -2)
            : VisualDensity.standard,
        mouseCursor: cursor,
        shape: shape,
      ),
      popupMenuTheme: base.popupMenuTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: cs.outlineVariant),
        ),
        color: cs.surface,
        surfaceTintColor: Colors.transparent,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(cs.surface),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: BorderSide(color: cs.outlineVariant),
            ),
          ),
        ),
      ),
      menuButtonTheme: MenuButtonThemeData(
        style: ButtonStyle(
          minimumSize: WidgetStatePropertyAll(Size(0, compact ? 32 : 36)),
          overlayColor: overlay(cs.primary),
          mouseCursor: cursor,
          splashFactory: NoSplash.splashFactory,
        ),
      ),
      tooltipTheme: base.tooltipTheme.copyWith(
        waitDuration: const Duration(milliseconds: 500),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbVisibility: const WidgetStatePropertyAll(true),
        trackVisibility: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.hovered),
        ),
        thickness: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.hovered) ? 10 : 6,
        ),
        radius: const Radius.circular(4),
        interactive: true,
      ),
      dialogTheme: base.dialogTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  static OutlineInputBorder _border(Color c, [double w = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide(color: c, width: w),
      );
}

/// Mouse dragging selects text instead of scrolling; the wheel, trackpad
/// and touch still scroll.
class DesktopScrollBehavior extends MaterialScrollBehavior {
  const DesktopScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.trackpad,
  };
}

/// Wraps the whole app (MaterialApp.builder): picks the density from the
/// window size and the setting, applies the desktop theme, clamps Windows
/// text scaling so fonts do not blow up, and sets the desktop scrolling.
class DesktopFrame extends StatelessWidget {
  const DesktopFrame({super.key, required this.child});
  final Widget child;

  /// Text scale range kept from the Windows "text size" setting.
  static const minText = 0.9;
  static const maxTextCompact = 1.15;
  static const maxTextComfortable = 1.3;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final baseTheme = Theme.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        DesktopDensity.mode,
        DisplaySettings.listenable,
      ]),
      builder: (context, _) {
        // Interface size: the app is laid out for a smaller (or larger)
        // logical window and scaled to fill the real one, like zoom in a
        // browser. Density follows the zoomed size.
        final ui = DisplaySettings.uiScale.value;
        final size = mq.size / ui;
        final density = DesktopDensity.resolve(size, DesktopDensity.mode.value);
        final system = DisplaySettings.font.value == AppFont.system;
        final family = system ? DisplaySettings.systemFontFamily : 'Tajawal';
        final fonted = !system
            ? baseTheme
            : baseTheme.brightness == Brightness.dark
            ? AppTheme.darkWith(family)
            : AppTheme.lightWith(family);
        final theme = DesktopTheme.apply(fonted, density, fontFamily: family);
        final windowsText = mq.textScaler.clamp(
          minScaleFactor: minText,
          maxScaleFactor: density == Density.compact
              ? maxTextCompact
              : maxTextComfortable,
        );
        final text = DisplaySettings.textScale.value;
        Widget app = DensityScope(
          density: density,
          child: MediaQuery(
            data: mq.copyWith(
              size: size,
              devicePixelRatio: mq.devicePixelRatio * ui,
              padding: mq.padding / ui,
              viewPadding: mq.viewPadding / ui,
              viewInsets: mq.viewInsets / ui,
              // The user's text size multiplies the (clamped) Windows one.
              textScaler: text == 1
                  ? windowsText
                  : TextScaler.linear(windowsText.scale(1) * text),
            ),
            child: Theme(
              data: theme,
              child: ScrollConfiguration(
                behavior: const DesktopScrollBehavior(),
                child: child,
              ),
            ),
          ),
        );
        if (ui != 1) app = _UiScale(scale: ui, child: app);
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(
              LogicalKeyboardKey.equal,
              control: true,
            ): () =>
                DisplaySettings.step(1),
            const SingleActivator(
              LogicalKeyboardKey.numpadAdd,
              control: true,
            ): () =>
                DisplaySettings.step(1),
            const SingleActivator(
              LogicalKeyboardKey.minus,
              control: true,
            ): () =>
                DisplaySettings.step(-1),
            const SingleActivator(
              LogicalKeyboardKey.numpadSubtract,
              control: true,
            ): () =>
                DisplaySettings.step(-1),
            const SingleActivator(
              LogicalKeyboardKey.digit0,
              control: true,
            ): () =>
                DisplaySettings.setUiScale(1),
          },
          child: app,
        );
      },
    );
  }
}

/// Lays [child] out at window size / [scale] and paints it scaled to fill
/// the window (hit testing follows the transform).
class _UiScale extends StatelessWidget {
  const _UiScale({required this.scale, required this.child});
  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => ClipRect(
      child: Transform.scale(
        scale: scale,
        alignment: Alignment.topLeft,
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: box.maxWidth / scale,
          maxWidth: box.maxWidth / scale,
          minHeight: box.maxHeight / scale,
          maxHeight: box.maxHeight / scale,
          child: child,
        ),
      ),
    ),
  );
}
