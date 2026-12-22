import 'package:flutter/widgets.dart';

import '../../screens/main_shell.dart';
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
    try {
      final done = await const LocalBackupSource().restore(context, path: path);
      // Same as a restore from Settings: every open list reloads.
      if (done) MainShell.triggerGlobalRefresh();
    } catch (_) {
      // A damaged file or a wrong password: the restore flow has already
      // explained it; nothing was replaced.
    }
  }
}
