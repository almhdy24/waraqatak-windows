import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's Density setting (UX-3): automatic by window size, or forced.
enum DensityMode { auto, comfortable, compact }

/// The density in effect for the current window.
enum Density { compact, comfortable }

/// Density chosen by window size and the setting. Compact for small laptop
/// windows (1366x768 at 125-150% is 1092x614 or 911x512 logical);
/// comfortable only for large windows.
abstract final class DesktopDensity {
  static const _prefKey = 'desktop_density';

  /// Comfortable from this logical width and height up (auto mode).
  static const Size comfortableFrom = Size(1440, 860);

  static final mode = ValueNotifier<DensityMode>(DensityMode.auto);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(_prefKey);
      mode.value = DensityMode.values.firstWhere(
        (m) => m.name == v,
        orElse: () => DensityMode.auto,
      );
    } catch (_) {
      // Automatic.
    }
  }

  static Future<void> set(DensityMode m) async {
    mode.value = m;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, m.name);
    } catch (_) {
      // Not remembered this time.
    }
  }

  @visibleForTesting
  static void debugReset() {
    _loaded = false;
    mode.value = DensityMode.auto;
  }

  static Density resolve(Size window, DensityMode m) => switch (m) {
    DensityMode.compact => Density.compact,
    DensityMode.comfortable => Density.comfortable,
    DensityMode.auto =>
      window.width >= comfortableFrom.width &&
              window.height >= comfortableFrom.height
          ? Density.comfortable
          : Density.compact,
  };

  static Density of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DensityScope>()?.density ??
      Density.comfortable;

  static bool compactOf(BuildContext context) => of(context) == Density.compact;

  /// True inside the PC app frame ([DensityScope] present): shared widgets
  /// pick their desktop form (rows and buttons instead of phone cards).
  static bool inDesktop(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DensityScope>() != null;
}

class DensityScope extends InheritedWidget {
  const DensityScope({super.key, required this.density, required super.child});
  final Density density;

  @override
  bool updateShouldNotify(DensityScope old) => old.density != density;
}

/// Sizes that change with the density (logical px).
class DensityMetrics {
  const DensityMetrics._({
    required this.body,
    required this.table,
    required this.row,
    required this.header,
    required this.control,
    required this.navItem,
    required this.topBar,
    required this.gutter,
    required this.pad,
    required this.cardPad,
  });

  final double body;
  final double table;
  final double row;
  final double header;
  final double control;
  final double navItem;
  final double topBar;
  final double gutter;
  final double pad;
  final double cardPad;

  static const compact = DensityMetrics._(
    body: 13.5,
    table: 13,
    row: 30,
    header: 32,
    control: 32,
    navItem: 32,
    topBar: 48,
    gutter: 12,
    pad: 12,
    cardPad: 12,
  );

  static const comfortable = DensityMetrics._(
    body: 14,
    table: 13.5,
    row: 38,
    header: 38,
    control: 36,
    navItem: 36,
    topBar: 56,
    gutter: 16,
    pad: 20,
    cardPad: 16,
  );

  static DensityMetrics of(BuildContext context) =>
      DesktopDensity.compactOf(context) ? compact : comfortable;
}
