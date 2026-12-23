import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Font family choices for the PC app.
enum AppFont { tajawal, system }

/// Display settings of this PC (Settings › Display): interface size, text
/// size and font. Applied by DesktopFrame to the whole app; remembered per
/// PC. Ctrl+= / Ctrl+- / Ctrl+0 change the interface size.
abstract final class DisplaySettings {
  static const _scaleKey = 'display_ui_scale';
  static const _textKey = 'display_text_scale';
  static const _fontKey = 'display_font';

  /// Interface size steps (1.0 = 100%).
  static const uiScales = [0.9, 1.0, 1.1, 1.25, 1.5];

  /// Text size steps on top of the interface size.
  static const textScales = [0.9, 1.0, 1.15, 1.3];

  /// The Windows font used for «خط النظام» (Arabic is covered by Segoe UI).
  static const systemFontFamily = 'Segoe UI';

  static final uiScale = ValueNotifier<double>(1.0);
  static final textScale = ValueNotifier<double>(1.0);
  static final font = ValueNotifier<AppFont>(AppFont.tajawal);

  static Listenable get listenable =>
      Listenable.merge([uiScale, textScale, font]);

  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      uiScale.value = _nearest(p.getDouble(_scaleKey) ?? 1.0, uiScales);
      textScale.value = _nearest(p.getDouble(_textKey) ?? 1.0, textScales);
      font.value = AppFont.values.firstWhere(
        (f) => f.name == p.getString(_fontKey),
        orElse: () => AppFont.tajawal,
      );
    } catch (_) {
      // Defaults.
    }
  }

  static double _nearest(double v, List<double> steps) =>
      steps.reduce((a, b) => (a - v).abs() <= (b - v).abs() ? a : b);

  static Future<void> _save(void Function(SharedPreferences p) write) async {
    try {
      write(await SharedPreferences.getInstance());
    } catch (_) {
      // Not remembered this time.
    }
  }

  static Future<void> setUiScale(double v) async {
    uiScale.value = _nearest(v, uiScales);
    await _save((p) => p.setDouble(_scaleKey, uiScale.value));
  }

  static Future<void> setTextScale(double v) async {
    textScale.value = _nearest(v, textScales);
    await _save((p) => p.setDouble(_textKey, textScale.value));
  }

  static Future<void> setFont(AppFont f) async {
    font.value = f;
    await _save((p) => p.setString(_fontKey, f.name));
  }

  /// One interface-size step up or down (Ctrl+= / Ctrl+-).
  static Future<void> step(int direction) {
    final i = uiScales.indexOf(uiScale.value);
    final next = (i < 0 ? 1 : i + direction).clamp(0, uiScales.length - 1);
    return setUiScale(uiScales[next]);
  }

  static Future<void> reset() async {
    await setUiScale(1.0);
    await setTextScale(1.0);
    await setFont(AppFont.tajawal);
  }

  static String percent(double v) => '${(v * 100).round()}%';

  @visibleForTesting
  static void debugReset() {
    _loaded = false;
    uiScale.value = 1.0;
    textScale.value = 1.0;
    font.value = AppFont.tajawal;
  }
}
