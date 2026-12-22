import 'package:flutter/material.dart';

import '../theme.dart';

/// Window size classes (UX-2). Chosen by the width the window gives the app,
/// not by the device: a 1366x768 laptop at 150% scaling is 911 logical px
/// wide and is "compact".
enum WindowClass { compact, regular, wide }

/// Desktop design tokens (docs/WINDOWS_UX_SYSTEM.md). Colours come from the
/// brand palette in [AppTheme]; this class adds the desktop spacing grid,
/// type scale, radii and breakpoints.
abstract final class DesktopTokens {
  // Brand (accent is for fills and lines only, never text on light).
  static const primary = AppTheme.primary;
  static const accent = AppTheme.accent;
  static const background = AppTheme.background;
  static const surface = AppTheme.surface;
  static const text = AppTheme.text;
  static const secondaryText = AppTheme.secondaryText;
  static const border = AppTheme.border;

  // 4/8 px spacing grid.
  static const double s1 = 4;
  static const double s2 = 8;
  static const double s3 = 12;
  static const double s4 = 16;
  static const double s5 = 20;
  static const double s6 = 24;
  static const double s8 = 32;

  // Radii 8-12, 1 px borders, no heavy shadows.
  static const double radius = 8;
  static const double radiusLarge = 12;
  static final BorderRadius br = BorderRadius.circular(radius);
  static final BorderRadius brLarge = BorderRadius.circular(radiusLarge);

  // Type scale (logical px): body 14, table 13, titles 20-22.
  static const double bodySize = 14;
  static const double tableSize = 13;
  static const double labelSize = 12;
  static const double titleSize = 20;
  static const double pageTitleSize = 22;

  // Controls and chrome.
  static const double control = 36; // buttons, fields, rows (comfortable)
  static const double rowComfortable = 44;
  static const double rowCompact = 34;
  static const double headerRow = 40;
  static const double topBar = 56;
  static const double sideNavWide = 232;
  static const double sideNavCollapsed = 64;
  static const double detailPane = 420;
  static const double sidePanel = 440;
  static const double editorSummary = 340;

  // Breakpoints (window width in logical px).
  static const double regularFrom = 1100;
  static const double wideFrom = 1600;

  /// Content never stretches past this on wide screens.
  static const double maxContent = 1440;
  static const double maxForm = 920;

  /// Minimum window the runner enforces (clamped to the monitor work area).
  static const Size minWindow = Size(1000, 640);

  static WindowClass classFor(double width) => width >= wideFrom
      ? WindowClass.wide
      : width >= regularFrom
      ? WindowClass.regular
      : WindowClass.compact;

  static WindowClass of(BuildContext context) =>
      classFor(MediaQuery.sizeOf(context).width);

  static Color borderOf(BuildContext context) =>
      Theme.of(context).colorScheme.outlineVariant;

  static Color mutedOf(BuildContext context) =>
      Theme.of(context).colorScheme.onSurfaceVariant;

  /// Hover tint for rows and nav items.
  static Color hoverOf(BuildContext context) =>
      Theme.of(context).colorScheme.primary.withValues(alpha: 0.06);

  /// Selected tint for rows and nav items.
  static Color selectedOf(BuildContext context) =>
      Theme.of(context).colorScheme.primary.withValues(alpha: 0.12);

  static TextStyle tableText(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium!.copyWith(fontSize: tableSize);

  static TextStyle tableHeader(BuildContext context) => Theme.of(context)
      .textTheme
      .labelLarge!
      .copyWith(fontSize: tableSize, color: mutedOf(context));
}

/// Caps content width on wide screens instead of stretching it, aligned to
/// the start edge's neighbour so it reads like a document, not a banner.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = DesktopTokens.maxContent,
  });
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (!box.hasBoundedWidth || box.maxWidth <= maxWidth) return child;
      return Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: maxWidth,
          height: box.hasBoundedHeight ? box.maxHeight : null,
          child: child,
        ),
      );
    },
  );
}
