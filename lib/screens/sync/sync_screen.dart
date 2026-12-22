import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../../desktop/widgets/blocks.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show SyncException;

import '../../localization/app_localizations.dart';
import '../../localization/sync_strings.dart';
import '../../sync/sync_gate.dart';
import '../../sync/sync_service.dart';
import '../../utils/format_utils.dart';
import '../../widgets/access/screen_access_gate.dart';
import '../../widgets/access/sensitive_action_gate.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/responsive.dart';
import '../../widgets/sync_widgets.dart';
import 'join_group_screen.dart';
import 'link_device_screen.dart';
import 'sync_diagnostics_screen.dart';

String platformLabel(AppLocalizations l, String p) =>
    p == SyncService.platform ? l.platformWindows : l.platformPhone;

/// Sync home (contract 12): status, last sync, "Sync now", pause, linked
/// devices, conflicts, log, firewall help, privacy and rollback.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key, this.service});
  final SyncService? service;

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  SyncService get _s => widget.service ?? SyncService.instance;
  List<SyncDevice> _devices = const [];
  List<Map<String, Object?>> _log = const [];
  String? _safety;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _s.status.addListener(_load);
    unawaited(_load());
  }

  @override
  void dispose() {
    _s.status.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    if (!_s.isLinked) {
      if (mounted) setState(() => _devices = const []);
      return;
    }
    final d = await _s.devices();
    final log = await _s.recentLog();
    final safety = await _s.safetyBackupPath();
    if (!mounted) return;
    setState(() {
      _devices = d;
      _log = log;
      _safety = safety;
    });
  }

  Future<void> _run(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
    } on SyncException catch (e) {
      if (mounted) {
        AppSnackBar.show(
          context,
          AppLocalizations.of(context).syncErrorText(e.code),
          severity: AppSnackBarSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  Future<void> _start() async {
    final l = AppLocalizations.of(context);
    final ok = await SensitiveActionGate.confirmOrReauthenticate(
      context,
      title: l.syncStart,
      message: '${l.syncStartNote}\n\n${l.syncPrivacy}',
      confirmLabel: l.syncStart,
      cancelLabel: l.cancel,
      requireOwner: true,
    );
    if (!ok || !mounted) return;
    await _run(() => _s.found());
    if (mounted && _s.isLinked) await _openLink();
  }

  Future<void> _openLink() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => LinkDeviceScreen(service: _s)),
  );

  Future<void> _unlink(SyncDevice d) async {
    final l = AppLocalizations.of(context);
    final ok = await SensitiveActionGate.confirmOrReauthenticate(
      context,
      title: l.unlinkConfirmTitle(d.name),
      message: l.unlinkExplain,
      confirmLabel: l.unlinkDevice,
      cancelLabel: l.cancel,
      isDestructive: true,
      requireOwner: true,
    );
    if (ok) await _run(() => _s.unlink(d.id));
  }

  Future<void> _leave() async {
    final l = AppLocalizations.of(context);
    final ok = await SensitiveActionGate.confirmOrReauthenticate(
      context,
      title: l.leaveGroup,
      message: l.leaveExplain,
      confirmLabel: l.leaveGroup,
      cancelLabel: l.cancel,
      isDestructive: true,
      requireOwner: true,
    );
    if (ok) await _run(_s.leave);
  }

  Future<void> _rollback() async {
    final l = AppLocalizations.of(context);
    final ok = await SensitiveActionGate.confirmOrReauthenticate(
      context,
      title: l.rollbackTitle,
      message: l.rollbackExplain,
      confirmLabel: l.rollbackTitle,
      cancelLabel: l.cancel,
      isDestructive: true,
      requireOwner: true,
    );
    if (ok) await _run(_s.rollbackToSafetyBackup);
  }

  Widget _statusCard(AppLocalizations l, SyncStatus s) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, text) = SyncStatusChip.describe(l, s.link);
    final blockText = l.syncBlockText(s.block);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text.isEmpty ? blockText : text,
                    key: const ValueKey('sync_status_text'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              s.lastSync == null
                  ? l.syncNever
                  : l.syncLastAt(FormatUtils.formatDateTime(s.lastSync)),
            ),
            if (s.block != SyncBlock.none && text.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(blockText),
            ],
            if (s.link == SyncLink.offline) ...[
              const SizedBox(height: 8),
              Text(l.syncWaitingPhone),
            ],
            if (s.error != null) ...[
              const SizedBox(height: 8),
              Text(
                l.syncErrorText(s.error!),
                key: const ValueKey('sync_error_text'),
                style: TextStyle(color: scheme.error),
              ),
            ],
            if (s.needsSnapshot) ...[
              const SizedBox(height: 8),
              Text(l.syncRestoreBanner, style: TextStyle(color: scheme.error)),
            ],
            if (s.firstSync) ...[
              const SizedBox(height: 12),
              Text(s.needsSnapshot ? l.syncImportingNote : l.syncFirstProgress),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: s.progress),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _notLinked(AppLocalizations l, SyncStatus s) {
    final block = SyncGate.current(ownerOn: true, paused: false);
    final canStart = block == SyncBlock.none;
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.syncIntro, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              Text(l.syncStartNote),
              if (!canStart) ...[
                const SizedBox(height: 12),
                Text(
                  l.syncBlockText(block),
                  key: const ValueKey('sync_block_text'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              if (s.firstSync) ...[
                const SizedBox(height: 12),
                Text(l.syncFirstProgress),
                LinearProgressIndicator(value: s.progress),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const ValueKey('sync_start'),
                onPressed: _busy || !canStart ? null : _start,
                icon: const Icon(Icons.phonelink_ring),
                label: Text(l.syncStart),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('sync_join'),
                onPressed: _busy
                    ? null
                    : () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => JoinGroupScreen(service: _s),
                        ),
                      ),
                icon: const Icon(Icons.install_mobile),
                label: Text(l.importFromPhone),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _linked(AppLocalizations l, SyncStatus s) {
    final paused = s.block == SyncBlock.paused;
    final all = <Widget>[
      _statusCard(l, s),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            key: const ValueKey('sync_now'),
            onPressed: _busy || s.block != SyncBlock.none
                ? null
                : () => _run(_s.syncNow),
            icon: const Icon(Icons.sync),
            label: Text(l.syncNow),
          ),
          if (s.admin)
            OutlinedButton.icon(
              key: const ValueKey('sync_link'),
              onPressed: _busy || s.block != SyncBlock.none ? null : _openLink,
              icon: const Icon(Icons.qr_code_2),
              label: Text(l.linkDevice),
            ),
          OutlinedButton.icon(
            key: const ValueKey('sync_pause'),
            onPressed: _busy ? null : () => _run(paused ? _s.resume : _s.pause),
            icon: Icon(paused ? Icons.play_arrow : Icons.pause),
            label: Text(paused ? l.syncResume : l.syncPause),
          ),
        ],
      ),
      const SizedBox(height: 16),
      DesktopCard(
        key: const ValueKey('sync_devices_table'),
        title: l.linkedDevices,
        child: Column(
          children: [
            for (final d in _devices)
              Container(
                key: ValueKey('sync_device_${d.id}'),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      d.platform == SyncService.platform
                          ? Icons.computer
                          : Icons.phone_android,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 3,
                      child: Text(
                        d.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        platformLabel(l, d.platform),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          if (d.me)
                            StatusChip(
                              label: l.thisDevice,
                              tone: ChipTone.info,
                            ),
                          if (d.admin)
                            StatusChip(
                              label: l.adminBadge,
                              tone: ChipTone.success,
                            ),
                          if (d.revoked)
                            StatusChip(
                              label: l.deviceRemoved,
                              tone: ChipTone.danger,
                            ),
                        ],
                      ),
                    ),
                    if (s.admin && !d.me && !d.revoked)
                      TextButton(
                        onPressed: _busy ? null : () => _unlink(d),
                        child: Text(l.unlinkDevice),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      ListTile(
        key: const ValueKey('sync_conflicts_tile'),
        leading: Badge(
          isLabelVisible: s.conflicts > 0,
          label: Text('${s.conflicts}'),
          child: const Icon(Icons.call_split),
        ),
        title: Text(l.syncConflicts),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SyncConflictsScreen(service: _s)),
        ),
      ),
      ExpansionTile(
        key: const ValueKey('sync_log_table'),
        leading: const Icon(Icons.history),
        title: Text(l.syncLog),
        children: [
          for (final r in _log.take(30))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 150,
                    child: Text(
                      FormatUtils.formatDateTime(
                        DateTime.tryParse('${r['at']}')?.toLocal(),
                      ),
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Expanded(child: Text(l.syncErrorText('${r['code']}'))),
                ],
              ),
            ),
        ],
      ),
      ListTile(
        leading: const Icon(Icons.shield_outlined),
        title: Text(l.firewallTitle),
        onTap: () => showFirewallHelp(context),
      ),
      ListTile(
        leading: const Icon(Icons.lock_outline),
        title: Text(l.syncPrivacy),
      ),
      if (_safety != null)
        ListTile(
          key: const ValueKey('sync_rollback'),
          leading: const Icon(Icons.restore),
          title: Text(l.rollbackTitle),
          subtitle: Text(l.rollbackExplain),
          onTap: _busy ? null : _rollback,
        ),
      ListTile(
        key: const ValueKey('sync_leave'),
        leading: const Icon(Icons.link_off),
        title: Text(l.leaveGroup),
        subtitle: Text(l.leaveExplain),
        onTap: _busy ? null : _leave,
      ),
      ListTile(
        key: const ValueKey('sync_diagnostics_tile'),
        leading: const Icon(Icons.bug_report_outlined),
        title: Text(l.diagEntry),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => SyncDiagnosticsScreen(service: _s)),
        ),
      ),
    ];
    // UX-2: status, actions and devices on the start side; conflicts, log,
    // firewall help and leave on the end side when the window is wide.
    final split = all.indexWhere(
      (w) => w.key == const ValueKey('sync_conflicts_tile'),
    );
    return [
      LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < 900 || split < 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: all,
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: all.sublist(0, split),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 2,
                child: DesktopCard(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: all.sublist(split),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ScreenAccessGate(
      screenType: SyncScreen,
      child: Scaffold(
        appBar: AppBar(title: Text(l.syncTitle)),
        body: ResponsiveCenter(
          maxWidth: 1200,
          child: ValueListenableBuilder<SyncStatus>(
            valueListenable: _s.status,
            builder: (context, s, _) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_busy) const LinearProgressIndicator(),
                ...(s.linked ? _linked(l, s) : _notLinked(l, s)),
                if (!s.linked) ...[
                  const SizedBox(height: 12),
                  Text(l.syncPrivacy, style: Theme.of(context).textTheme.bodySmall),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      key: const ValueKey('sync_diagnostics_button'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => SyncDiagnosticsScreen(service: _s)),
                      ),
                      icon: const Icon(Icons.bug_report_outlined),
                      label: Text(l.diagEntry),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Documents edited on two devices, numbers issued twice, and other
/// changes that were kept aside (contract 5.2, 5.3, 12).
class SyncConflictsScreen extends StatefulWidget {
  const SyncConflictsScreen({super.key, this.service});
  final SyncService? service;

  @override
  State<SyncConflictsScreen> createState() => _SyncConflictsScreenState();
}

class _SyncConflictsScreenState extends State<SyncConflictsScreen> {
  SyncService get _s => widget.service ?? SyncService.instance;
  List<Map<String, Object?>>? _items;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final items = await _s.openConflicts();
    if (mounted) setState(() => _items = items);
  }

  static Map<String, Object?> _detail(Map<String, Object?> c) {
    try {
      return (jsonDecode('${c['detail']}') as Map).cast<String, Object?>();
    } on FormatException {
      return const {};
    }
  }

  String _kind(AppLocalizations l, String kind) => switch (kind) {
    'concurrent_edit' => l.conflictKindEdit,
    'edit_after_delete' || 'update_after_delete' => l.conflictKindAfterDelete,
    'unique_collision' => l.conflictKindNumber,
    'posted_in_closed_period' => l.conflictKindClosed,
    _ => l.conflictKindOther,
  };

  String _number(Map<String, Object?> c) {
    final d = _detail(c);
    final loser = d['loser'];
    if (loser is Map && loser['f'] is Map) {
      final n = (loser['f'] as Map)['document_number'];
      if (n != null) return '$n';
    }
    if (d['value'] != null) return '${d['value']}';
    final id = '${c['row_id']}';
    return id.length > 6 ? id.substring(0, 6) : id;
  }

  Future<void> _act(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } on SyncException catch (e) {
      if (mounted) {
        AppSnackBar.show(
          context,
          AppLocalizations.of(context).syncErrorText(e.code),
          severity: AppSnackBarSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final items = _items;
    return ScreenAccessGate(
      screenType: SyncConflictsScreen,
      child: Scaffold(
        appBar: AppBar(title: Text(l.syncConflicts)),
        body: ResponsiveCenter(
          maxWidth: 1000,
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(l.conflictsExplain),
                    const SizedBox(height: 12),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l.conflictsEmpty,
                          key: const ValueKey('conflicts_empty'),
                        ),
                      ),
                    for (final c in items)
                      Card(
                        key: ValueKey('conflict_${c['conflict_id']}'),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.conflictDocument(_number(c)),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(_kind(l, '${c['kind']}')),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                children: [
                                  OutlinedButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _act(
                                            () => _s.keepCurrent(
                                              '${c['conflict_id']}',
                                            ),
                                          ),
                                    child: Text(l.conflictKeep),
                                  ),
                                  if (c['kind'] == 'concurrent_edit' ||
                                      c['kind'] == 'edit_after_delete')
                                    FilledButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _act(
                                              () => _s.reapplyCopy(
                                                '${c['conflict_id']}',
                                              ),
                                            ),
                                      child: Text(l.conflictReapply),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }
}
