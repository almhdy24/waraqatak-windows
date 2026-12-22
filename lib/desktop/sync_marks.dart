import 'package:flutter/material.dart';

import '../database/database_helper.dart';
import '../localization/app_localizations.dart';
import '../localization/desktop_strings.dart';
import '../sync/sync_service.dart';
import 'widgets/blocks.dart';

/// Marks documents that sync recorded as edited on two devices, so lists
/// show them (read-only query; resolving stays in the sync conflicts window).
class SyncConflictMarks {
  SyncConflictMarks._();

  static final ids = ValueNotifier<Set<int>>(const {});
  static bool _listening = false;

  static void ensure() {
    if (_listening) return;
    _listening = true;
    SyncService.instance.status.addListener(refresh);
    refresh();
  }

  static Future<void> refresh() async {
    final status = SyncService.instance.status.value;
    if (!status.linked || status.conflicts == 0) {
      if (ids.value.isNotEmpty) ids.value = const {};
      return;
    }
    try {
      final db = await DatabaseHelper.instance.database;
      final rows = await db.rawQuery(
        'SELECT d.id AS id FROM documents d JOIN sync_conflicts c '
        "ON c.tbl = 'documents' AND c.row_id = d.sync_id "
        'WHERE c.resolved_at IS NULL',
      );
      ids.value = {for (final r in rows) (r['id'] as num).toInt()};
    } catch (_) {
      // Lists simply show no mark.
    }
  }

  static Widget? badge(BuildContext context, int? id) {
    if (id == null || !ids.value.contains(id)) return null;
    final l = AppLocalizations.of(context);
    return Tooltip(
      message: l.syncConflictMarkHint,
      child: StatusChip(
        key: const ValueKey('sync_conflict_mark'),
        label: l.syncConflictMark,
        tone: ChipTone.warning,
        icon: Icons.devices_other_rounded,
      ),
    );
  }
}
