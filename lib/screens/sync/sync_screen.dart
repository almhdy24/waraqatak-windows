import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show SyncException;

import '../../desktop/widgets/blocks.dart';
import '../../localization/app_localizations.dart';
import '../../localization/sync_strings.dart';
import '../../services/backup_service.dart' show BackupException, RestoreProtectionException;
import '../../services/app_ops_service.dart';
import '../../services/license_service.dart';
import '../../sync/sync_gate.dart';
import '../../sync/sync_service.dart';
import '../../utils/format_utils.dart';
import '../../widgets/access/screen_access_gate.dart';
import '../../widgets/access/sensitive_action_gate.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/responsive.dart';
import '../../widgets/sync_presentation.dart';
import '../../widgets/sync_widgets.dart';
import '../database_diagnostic_screen.dart';
import '../license_screen.dart';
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
  List<SyncDevice>? _devices;
  int _loadId = 0;
  String? _setupError;
  bool _checking = false;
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
    final id = ++_loadId;
    if (!_s.isLinked) {
      _devices = null;
      _log = const [];
      _safety = null;
      return;
    }
    final d = await _s.devices();
    final log = await _s.recentLog();
    final safety = await _s.safetyBackupPath();
    if (!mounted || id != _loadId) {
      return;
    }
    setState(() {
      _devices = d;
      _log = log;
      _safety = safety;
    });
  }

  Future<void> _run(Future<void> Function() f) async {
    if (!mounted || _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _setupError = null;
    });
    try {
      await f();
    } on BackupException catch (e) {
      if (!mounted) return;
      final l = AppLocalizations.of(context);
      AppSnackBar.show(
        context,
        e is RestoreProtectionException ? e.localized(l) : l.operationFailed,
        severity: AppSnackBarSeverity.error,
      );
    } on SyncException catch (e) {
      if (mounted && !_s.isLinked) {
        setState(() => _setupError = e.code);
      } else if (mounted) {
        AppSnackBar.show(
          context,
          AppLocalizations.of(context).syncErrorText(e.code),
          severity: AppSnackBarSeverity.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
      await _load();
    }
  }

  Future<void> _start() async {
    final l = AppLocalizations.of(context);
    final ok = await SensitiveActionGate.confirmOrReauthenticate(
      context,
      title: l.syncStart,
      message: l.syncStartNote,
      confirmLabel: l.syncStart,
      cancelLabel: l.cancel,
      requireOwner: true,
    );
    if (!ok ||
        !mounted ||
        SyncGate.current(ownerOn: true, paused: false) != SyncBlock.none) {
      return;
    }
    await _run(() => _s.found());
    if (mounted && _s.isLinked) {
      await _openLink();
    }
  }

  Future<void> _openLink() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => LinkDeviceScreen(service: _s)),
    );
    if (mounted) {
      await _load();
    }
  }

  Future<void> _check({required bool licence}) => _run(() async {
    setState(() => _checking = true);
    try {
      if (licence) {
        await LicenseService.instance.refreshServer();
      } else {
        await AppOpsService.instance.syncRemoteConfig(force: true);
      }
      await _s.refresh();
    } finally {
      if (mounted) {
        setState(() => _checking = false);
      }
    }
  });

  Future<void> _openLicence() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => const LicenseScreen()),
    );
    if (mounted) {
      await _run(_s.refresh);
    }
  }

  void _report() {
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => SyncDiagnosticsScreen(service: _s)),
    );
  }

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
    if (ok) {
      await _run(() => _s.unlink(d.id));
    }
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
    if (ok) {
      await _run(() async {
        // leave() records offline revocation as a warning and clears membership.
        final since = DateTime.now().toUtc();
        await _s.leave();
        final log = await _s.recentLog();
        if (mounted &&
            log.any(
              (row) =>
                  row['code'] == 'leave_offline' &&
                  DateTime.tryParse('${row['at']}')?.isBefore(since) == false,
            )) {
          AppSnackBar.show(context, l.syncErrorText('leave_offline'));
        }
      });
    }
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
    if (ok) {
      await _run(_s.rollbackToSafetyBackup);
    }
  }

  Widget _action(
    String key,
    String label,
    IconData icon,
    VoidCallback? onPressed, {
    bool primary = true,
  }) {
    final action = _busy ? null : onPressed;
    if (primary) {
      return FilledButton.icon(
        key: ValueKey(key),
        onPressed: action,
        icon: Icon(icon),
        label: Text(label),
      );
    }
    return OutlinedButton.icon(
      key: ValueKey(key),
      onPressed: action,
      icon: Icon(icon),
      label: Text(label),
    );
  }

  Widget _review(AppLocalizations l, SyncStatus s, {required bool primary}) {
    void open() {
      Navigator.push<void>(
        context,
        MaterialPageRoute(builder: (_) => SyncConflictsScreen(service: _s)),
      );
    }

    final label = Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [Text(l.syncConflicts), Text('${s.conflicts}')],
    );
    const key = ValueKey('sync_conflicts_tile');
    return primary
        ? FilledButton(key: key, onPressed: open, child: label)
        : OutlinedButton(key: key, onPressed: open, child: label);
  }

  Widget _recovery(AppLocalizations l, SyncAction action, bool linked) =>
      switch (action) {
        SyncAction.retry => _action(
          'sync_flags_retry',
          l.retry,
          Icons.refresh,
          () => _check(licence: false),
        ),
        SyncAction.licence => _action(
          'sync_open_licence',
          l.syncOpenLicence,
          Icons.key,
          _openLicence,
        ),
        SyncAction.checkLicence => _action(
          'sync_check_licence',
          l.syncCheckLicence,
          Icons.key,
          () => _check(licence: true),
        ),
        SyncAction.health => _action(
          'sync_open_health',
          l.syncOpenHealth,
          Icons.health_and_safety_outlined,
          () {
            Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => const DatabaseDiagnosticScreen(),
              ),
            );
          },
        ),
        SyncAction.help => _action(
          'sync_lan_help',
          l.firewallTitle,
          Icons.wifi,
          () => showFirewallHelp(context),
        ),
        SyncAction.report => _action(
          linked ? 'sync_diagnostics_tile' : 'sync_diagnostics_button',
          l.diagEntry,
          Icons.description_outlined,
          _report,
        ),
        _ => const SizedBox.shrink(),
      };

  Widget _linkedActions(AppLocalizations l, SyncStatus s, SyncPresentation p) {
    final action = p.action;
    final running = p.state == SyncState.syncing;
    final enabled =
        !running && s.block == SyncBlock.none && p.state != SyncState.paused;
    final sync = _action(
      'sync_now',
      running ? l.syncStatusSyncing : l.syncNow,
      Icons.sync,
      enabled ? () => _run(_s.syncNow) : null,
      primary: running || action == SyncAction.sync,
    );
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        if (s.error == 'finish_disconnect')
          _action('sync_finish_disconnect', l.leaveGroup, Icons.link_off, _leave)
        else if (action == SyncAction.resume)
          _action(
            'sync_pause',
            l.syncResume,
            Icons.play_arrow,
            () => _run(_s.resume),
          )
        else if (action == SyncAction.link)
          _action('sync_link', l.linkDevice, Icons.add_link, _openLink)
        else if (action == SyncAction.review)
          _review(l, s, primary: true)
        else if (action != SyncAction.sync && action != SyncAction.none)
          _recovery(l, action, true),
        sync,
        if (s.conflicts > 0 && action != SyncAction.review)
          _review(l, s, primary: false),
      ],
    );
  }

  Widget _setupActions(
    AppLocalizations l,
    SyncBlock block,
    SyncPresentation p,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (p.action != SyncAction.setup && p.action != SyncAction.none) ...[
        _recovery(l, p.action, false),
        const SizedBox(height: 16),
      ],
      Text(l.syncIntro, style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 12),
      _action(
        'sync_start',
        l.syncStart,
        Icons.computer_outlined,
        block == SyncBlock.none ? _start : null,
        primary: p.action == SyncAction.setup || p.action == SyncAction.none,
      ),
      const SizedBox(height: 8),
      _action('sync_join', l.importFromPhone, Icons.install_mobile, () {
        Navigator.push<bool>(
          context,
          MaterialPageRoute(builder: (_) => JoinGroupScreen(service: _s)),
        );
      }, primary: false),
      const SizedBox(height: 12),
      Text(l.syncReplaceSummary),
    ],
  );

  Widget _statusCard(
    AppLocalizations l,
    SyncStatus s,
    SyncPresentation p,
    SyncBlock block,
  ) {
    final theme = Theme.of(context);
    final color = p.state.color(context);
    final transport = switch (s.link) {
      SyncLink.local => l.syncStatusLocal,
      SyncLink.internet => l.syncStatusInternet,
      _ => null,
    };
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(p.state.icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    p.title,
                    key: const ValueKey('sync_status_text'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (s.linked) ...[
              const SizedBox(height: 8),
              Text(
                s.lastSync == null
                    ? l.syncNever
                    : l.syncLastAt(FormatUtils.formatDateTime(s.lastSync)),
              ),
              if (transport != null)
                Text(transport, style: theme.textTheme.bodyMedium),
            ],
            if (p.detail != null) ...[
              const SizedBox(height: 8),
              Text(
                p.detail!,
                key: block == SyncBlock.none
                    ? null
                    : const ValueKey('sync_block_text'),
              ),
            ],
            if (p.issue != null) ...[
              const SizedBox(height: 8),
              Text(
                l.syncErrorText(p.issue!),
                key: const ValueKey('sync_error_text'),
                style: TextStyle(
                  color: p.state == SyncState.attention ? color : null,
                ),
              ),
            ],
            if (s.error == 'finish_disconnect') ...[
              const SizedBox(height: 12),
              Text(l.restoreFinishDisconnect),
            ] else if (s.needsSnapshot && s.error != 'restore_pending_edits') ...[
              const SizedBox(height: 12),
              Text(
                l.syncRestoreBanner,
                key: const ValueKey('sync_restore_notice'),
                style: TextStyle(color: SyncState.attention.color(context)),
              ),
            ],
            if (s.firstSync || _busy || p.state == SyncState.syncing) ...[
              const SizedBox(height: 12),
              if (_checking)
                Text(
                  l.syncCheckingSettings,
                  key: const ValueKey('sync_checking'),
                ),
              LinearProgressIndicator(value: s.progress),
            ],
            if (!s.firstSync) ...[
              const SizedBox(height: 16),
              if (s.linked)
                _linkedActions(l, s, p)
              else
                _setupActions(l, block, p),
            ],
          ],
        ),
      ),
    );
  }

  Widget _device(AppLocalizations l, SyncStatus s, SyncDevice d) => Padding(
    key: ValueKey('sync_device_${d.id}'),
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          d.platform == SyncService.platform
              ? Icons.computer
              : Icons.smartphone,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(d.name, style: Theme.of(context).textTheme.titleMedium),
              Text(
                [
                  platformLabel(l, d.platform),
                  if (d.me) l.thisDevice,
                  if (d.admin) l.adminBadge,
                  if (d.revoked) l.deviceRemoved,
                ].join(' · '),
              ),
              if (s.admin && !d.me && !d.revoked)
                TextButton(
                  key: ValueKey('sync_unlink_${d.id}'),
                  onPressed: _busy || s.firstSync ? null : () => _unlink(d),
                  child: Text(l.unlinkDevice),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _deviceRegion(AppLocalizations l, SyncStatus s, SyncPresentation p) {
    final roster = _devices ?? const <SyncDevice>[];
    final revoked = roster.where((d) => d.revoked);
    return DesktopCard(
      key: const ValueKey('sync_devices_table'),
      padding: const EdgeInsets.all(20),
      title: l.linkedDevices,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final d in roster.where((d) => !d.revoked)) _device(l, s, d),
          if (p.action != SyncAction.link &&
              SyncPresentation.canAddPhone(s, _devices))
            _action(
              'sync_link',
              l.linkDevice,
              Icons.add_link,
              s.block == SyncBlock.none &&
                      !s.firstSync &&
                      p.state != SyncState.paused
                  ? _openLink
                  : null,
              primary: false,
            ),
          if (revoked.isNotEmpty)
            ExpansionTile(
              key: const ValueKey('sync_revoked_devices'),
              title: Text(l.syncPreviousDevices),
              children: [for (final d in revoked) _device(l, s, d)],
            ),
        ],
      ),
    );
  }

  Widget _history(AppLocalizations l) => ExpansionTile(
    key: const ValueKey('sync_log_table'),
    title: Text(l.syncLog),
    leading: const Icon(Icons.history),
    children: [
      if (_log.isEmpty)
        ListTile(
          key: const ValueKey('sync_history_empty'),
          title: Text(l.syncHistoryEmpty),
        ),
      for (final row in _log.take(30))
        ExpansionTile(
          title: Text(l.syncLogLine('${row['level']}', '${row['code']}')),
          subtitle: Text(
            FormatUtils.formatDateTime(
              DateTime.tryParse('${row['at']}')?.toLocal(),
            ),
            textDirection: TextDirection.ltr,
          ),
          children: [
            SelectableText('${row['code']}', textDirection: TextDirection.ltr),
          ],
        ),
    ],
  );

  Widget _disclosure(String key, String title, String body) => ExpansionTile(
    key: ValueKey(key),
    title: Text(title),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    children: [Text(body)],
  );

  Widget _more(AppLocalizations l, SyncStatus s, SyncPresentation p) =>
      ExpansionTile(
        key: const ValueKey('sync_more'),
        title: Text(l.syncMoreOptions),
        children: [
          if (s.linked) ...[
            if (p.action != SyncAction.resume)
              ListTile(
                key: const ValueKey('sync_pause'),
                leading: const Icon(Icons.pause),
                title: Text(l.syncPause),
                onTap: _busy || s.firstSync || s.block != SyncBlock.none
                    ? null
                    : () => _run(_s.pause),
              ),
            if (p.state == SyncState.paused &&
                s.error != null &&
                p.issue != s.error)
              _disclosure(
                'sync_error_details',
                l.syncViewDetails,
                l.syncErrorText(s.error!),
              ),
            _history(l),
          ],
          if (p.action != SyncAction.help)
            ListTile(
              key: const ValueKey('sync_lan_help'),
              leading: const Icon(Icons.wifi),
              title: Text(l.firewallTitle),
              onTap: () => showFirewallHelp(context),
            ),
          _disclosure('sync_privacy', l.syncPrivacyTitle, l.syncPrivacy),
          if (s.linked)
            _disclosure('sync_limits', l.syncLimitsTitle, l.syncLimits),
          if (p.action != SyncAction.report)
            if (s.linked)
              ListTile(
                key: const ValueKey('sync_diagnostics_tile'),
                leading: const Icon(Icons.description_outlined),
                title: Text(l.diagEntry),
                onTap: _report,
              )
            else
              TextButton.icon(
                key: const ValueKey('sync_diagnostics_button'),
                onPressed: _report,
                icon: const Icon(Icons.description_outlined),
                label: Text(l.diagEntry),
              ),
        ],
      );

  Widget _danger(AppLocalizations l, SyncStatus s) {
    final error = Theme.of(context).colorScheme.error;
    return ExpansionTile(
      key: const ValueKey('sync_danger'),
      title: Text(l.syncDangerTitle),
      children: [
        ListTile(
          key: const ValueKey('sync_leave'),
          leading: Icon(Icons.link_off, color: error),
          title: Text(l.leaveGroup),
          subtitle: Text(l.leaveExplain),
          onTap: _busy || s.firstSync ? null : _leave,
        ),
        if (_safety?.isNotEmpty == true)
          ListTile(
            key: const ValueKey('sync_rollback'),
            leading: Icon(Icons.restore, color: error),
            title: Text(l.rollbackTitle),
            subtitle: Text(l.rollbackExplain),
            onTap: _busy || s.firstSync ? null : _rollback,
          ),
      ],
    );
  }

  Widget _home(AppLocalizations l, SyncStatus s) {
    final block = s.linked
        ? s.block
        : SyncGate.current(ownerOn: true, paused: false);
    final p = SyncPresentation.resolve(
      l,
      s,
      devices: _devices,
      setupBlock: block,
      setupError: _setupError,
      missingSettings: AppOpsService.instance.getString('sync_enabled') == null,
    );
    final status = _statusCard(l, s, p, block);
    return ResponsiveCenter(
      maxWidth: s.linked ? 1200 : 680,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (s.linked)
              LayoutBuilder(
                builder: (context, box) {
                  final devices = _deviceRegion(l, s, p);
                  const gap = SizedBox(width: 24, height: 24);
                  if (box.maxWidth < 900) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [status, gap, devices],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: status),
                      gap,
                      Expanded(flex: 2, child: devices),
                    ],
                  );
                },
              )
            else
              status,
            const SizedBox(height: 12),
            const SyncBetaNote(),
            if (!s.firstSync) ...[
              const SizedBox(height: 24),
              if (!s.linked)
                _disclosure('sync_limits', l.syncLimitsTitle, l.syncLimits),
              _more(l, s, p),
              if (s.linked) ...[const SizedBox(height: 24), _danger(l, s)],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ScreenAccessGate(
      screenType: SyncScreen,
      child: SyncControls(
        child: Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surface,
          appBar: AppBar(title: syncBetaTitle(l.syncTitle)),
          body: ValueListenableBuilder<SyncStatus>(
            valueListenable: _s.status,
            builder: (context, s, _) => ValueListenableBuilder<int>(
              valueListenable: AppOpsService.instance.configRevision,
              builder: (context, revision, child) => _home(l, s),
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
    if (mounted) {
      setState(() => _items = items);
    }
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
      if (n != null) {
        return '$n';
      }
    }
    if (d['value'] != null) {
      return '${d['value']}';
    }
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
      if (mounted) {
        setState(() => _busy = false);
      }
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
                                    key: ValueKey(
                                      'conflict_keep_${c['conflict_id']}',
                                    ),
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
                                      key: ValueKey(
                                        'conflict_reapply_${c['conflict_id']}',
                                      ),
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
