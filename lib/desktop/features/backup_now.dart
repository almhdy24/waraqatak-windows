import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../services/desktop_backup.dart';
import '../widgets/page_header.dart';
import '../widgets/toast.dart';

/// Newest automatic backup file in the configured folder (null when none).
Future<DateTime?> lastBackupTime() async {
  try {
    final folder = await DesktopBackup.folder();
    if (folder == null) return null;
    final dir = Directory(folder);
    if (!await dir.exists()) return null;
    DateTime? newest;
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.waraq')) continue;
      final t = (await f.stat()).modified;
      if (newest == null || t.isAfter(newest)) newest = t;
    }
    return newest;
  } catch (_) {
    return null;
  }
}

/// "Back up now" with progress, using the existing encrypted desktop backup
/// (same folder and password the owner chose in Settings).
class BackupNow {
  BackupNow._();
  static final running = ValueNotifier<bool>(false);
  static final last = ValueNotifier<DateTime?>(null);

  static Future<void> refresh() async => last.value = await lastBackupTime();

  static bool get available => DesktopBackup.authorized;

  /// [openSettings] is used when no backup folder is configured yet.
  static Future<void> run(
    BuildContext context, {
    VoidCallback? openSettings,
  }) async {
    if (running.value) return;
    final l = AppLocalizations.of(context);
    if (await DesktopBackup.folder() == null) {
      if (context.mounted) DesktopToast.show(context, l.backupSetupFirst);
      openSettings?.call();
      return;
    }
    running.value = true;
    try {
      await DesktopBackup.run(force: true);
    } finally {
      running.value = false;
    }
    await refresh();
    if (!context.mounted) return;
    DesktopToast.show(
      context,
      DesktopBackup.failed.value ? l.backupFailedToast : l.backupDone,
      error: DesktopBackup.failed.value,
    );
  }

  static bool get stale {
    final t = last.value;
    return t == null || DateTime.now().difference(t).inDays >= 7;
  }
}

/// Sidebar footer: backup button, progress and last backup time.
class BackupFooter extends StatefulWidget {
  const BackupFooter({super.key, required this.collapsed, this.openSettings});
  final bool collapsed;
  final VoidCallback? openSettings;

  @override
  State<BackupFooter> createState() => _BackupFooterState();
}

class _BackupFooterState extends State<BackupFooter> {
  @override
  void initState() {
    super.initState();
    BackupNow.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (!BackupNow.available) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: BackupNow.running,
      builder: (context, busy, _) => ValueListenableBuilder<DateTime?>(
        valueListenable: BackupNow.last,
        builder: (context, last, _) {
          final when = last == null
              ? l.backupNever
              : l.backupLast(DateFormat('dd/MM HH:mm', 'en_US').format(last));
          final icon = busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  Icons.backup_outlined,
                  size: 20,
                  color: BackupNow.stale
                      ? Theme.of(context).colorScheme.error
                      : null,
                );
          void run() =>
              BackupNow.run(context, openSettings: widget.openSettings);
          if (widget.collapsed) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: IconButton(
                key: const ValueKey('backup_now'),
                tooltip: '${l.backupNow}\n$when',
                onPressed: busy ? null : run,
                icon: icon,
              ),
            );
          }
          return Padding(
            padding: const EdgeInsets.all(8),
            child: Tooltip(
              message: withShortcut(l.backupNow, null),
              child: TextButton(
                key: const ValueKey('backup_now'),
                onPressed: busy ? null : run,
                style: TextButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                ),
                child: Row(
                  children: [
                    icon,
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            busy ? l.backupRunning : l.backupNow,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            when,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
