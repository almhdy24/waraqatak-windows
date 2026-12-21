import 'dart:io';

/// Configuration constants and injection points for AlmHdy Analytics telemetry.
class AnalyticsConfig {
  AnalyticsConfig._();

  static const String defaultProjectKey = String.fromEnvironment('ANALYTICS_PROJECT_KEY');

  /// Maximum number of offline events retained on disk (FIFO eviction).
  static const int defaultMaxQueueSize = 500;

  static String? _injectedKey;

  /// Returns the active project key.
  ///
  /// If an explicit key was injected via [injectKey], it is returned.
  /// Otherwise, when running inside unit tests (`FLUTTER_TEST` environment variable),
  /// returns `''` (empty string) so analytics stays disabled in unit tests by default.
  /// In normal runtime environments, returns [defaultProjectKey].
  static String get projectKey {
    if (_injectedKey != null) {
      return _injectedKey!;
    }
    try {
      if (Platform.environment.containsKey('FLUTTER_TEST')) {
        return '';
      }
    } catch (_) {}
    return defaultProjectKey;
  }

  /// Injects a custom key (or empty string `''` to disable telemetry in tests).
  static void injectKey(String? key) {
    _injectedKey = key;
  }

  /// Resets any injected test key back to null.
  static void reset() {
    _injectedKey = null;
  }
}
