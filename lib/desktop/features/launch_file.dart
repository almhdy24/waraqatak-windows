import 'package:flutter/widgets.dart';

import '../../widgets/startup_gate.dart';

/// A backup file passed on the command line ("Open with" or double click
/// once the installer registers .waraq). The existing restore flow asks for
/// confirmation before anything is replaced.
class LaunchFile {
  LaunchFile._();
  static String? _pending;

  static void capture(List<String> args) {
    for (final a in args) {
      if (a.toLowerCase().endsWith('.waraq')) {
        _pending = a;
        return;
      }
    }
  }

  /// Offers the restore once, in the main window.
  static Future<void> offer(BuildContext context) async {
    final path = _pending;
    if (path == null) return;
    _pending = null;
    await const LocalBackupSource().restore(context, path: path);
  }
}
