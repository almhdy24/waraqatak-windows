import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show SyncException;

import '../../localization/app_localizations.dart';
import '../../localization/sync_strings.dart';
import '../../services/access/session_manager.dart';
import '../../sync/sync_gate.dart';
import '../../sync/sync_service.dart';
import '../../widgets/access/screen_access_gate.dart';
import '../../widgets/responsive.dart';
import '../../widgets/startup_gate.dart' show ImportSource;

/// First-run "import from phone" through the [ImportSource] extension
/// point: a new PC starts by joining the phone's group. Before the PC is
/// activated it remembers the wish and opens linking right after.
class PhoneLinkSource implements ImportSource {
  const PhoneLinkSource();

  static const pendingKey = 'sync_pending_phone_import';

  @override
  Future<bool> restore(BuildContext context, {String? path}) async {
    if (!SessionManager.instance.isOwnerSession) return false;
    final block = SyncGate.current(ownerOn: true, paused: false);
    if (block == SyncBlock.licenceNeeded || block == SyncBlock.licenceNeedsInternet) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(pendingKey, true);
      if (!context.mounted) return false;
      final l = AppLocalizations.of(context);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.importFromPhone),
          content: Text(l.joinNeedsLicence),
          actions: [
            TextButton(autofocus: true, onPressed: () => Navigator.pop(ctx), child: Text(l.close)),
          ],
        ),
      );
      return false;
    }
    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const JoinGroupScreen()),
    );
    return done == true;
  }

  /// Opens linking once after activation when it was asked for at first run.
  static Future<void> resumeIfPending(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(pendingKey) != true) return;
    await prefs.remove(pendingKey);
    if (!context.mounted || SyncService.instance.isLinked) return;
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const JoinGroupScreen()),
    );
  }
}

/// This PC joins a phone's group (contract 10.2): paste the link text,
/// approve on the phone, compare the 6 digits, done.
class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({super.key, this.service});
  final SyncService? service;

  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  SyncService get _s => widget.service ?? SyncService.instance;
  final _text = TextEditingController();
  JoinAttempt? _attempt;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _attempt?.removeListener(_changed);
    _text.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {});
    if (_attempt?.state == JoinState.done) Navigator.pop(context, true);
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final a = await _s.startJoin(_text.text);
      a.addListener(_changed);
      if (mounted) setState(() => _attempt = a);
    } on SyncException catch (e) {
      if (mounted) setState(() => _error = e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _code(String code) => Directionality(
    textDirection: TextDirection.ltr,
    child: Text(
      code.length == 6 ? '${code.substring(0, 3)} ${code.substring(3)}' : code,
      key: const ValueKey('join_code'),
      style: Theme.of(context).textTheme.displaySmall?.copyWith(
        fontWeight: FontWeight.bold,
        letterSpacing: 4,
      ),
    ),
  );

  List<Widget> _content(AppLocalizations l) {
    final a = _attempt;
    final block = SyncGate.current(ownerOn: true, paused: false);
    if (a == null) {
      final blocked = block != SyncBlock.none && block != SyncBlock.paused;
      return [
        Text(l.joinStep1),
        Text(l.joinStep2),
        Text(l.joinStep3),
        const SizedBox(height: 16),
        if (blocked)
          Text(
            block == SyncBlock.licenceNeeded ? l.joinNeedsLicence : l.syncBlockText(block),
            key: const ValueKey('join_blocked'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        TextField(
          key: const ValueKey('join_text'),
          controller: _text,
          minLines: 2,
          maxLines: 4,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: l.joinField, border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        Text(l.joinNeedsInternet, style: Theme.of(context).textTheme.bodySmall),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            l.syncErrorText(_error!),
            key: const ValueKey('join_error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const ValueKey('join_continue'),
          onPressed: _busy || blocked ? null : _go,
          child: Text(l.joinContinue),
        ),
      ];
    }
    switch (a.state) {
      case JoinState.sending:
      case JoinState.waiting:
        return [
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          Text(l.joinWaiting, textAlign: TextAlign.center),
        ];
      case JoinState.confirm:
        return [
          Text(l.joinCompare, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Center(child: _code(a.code ?? '')),
          const SizedBox(height: 12),
          Text(l.joinReplaceNote, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            children: [
              FilledButton(
                key: const ValueKey('join_confirm'),
                onPressed: () => _s.confirmJoin(a),
                child: Text(l.joinConfirm),
              ),
              OutlinedButton(
                key: const ValueKey('join_mismatch'),
                onPressed: () => _s.abandonJoin(a),
                child: Text(l.joinMismatch),
              ),
            ],
          ),
        ];
      case JoinState.joining:
        return [
          Text(l.syncImportingNote, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          const LinearProgressIndicator(),
        ];
      case JoinState.done:
        return [Text(l.joinDone, textAlign: TextAlign.center)];
      case JoinState.failed:
        return [
          Text(
            l.syncErrorText(a.error ?? 'pairing_rejected'),
            key: const ValueKey('join_error'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => setState(() => _attempt = null),
            child: Text(l.retry),
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ScreenAccessGate(
      screenType: JoinGroupScreen,
      child: Scaffold(
        appBar: AppBar(title: Text(l.joinTitle)),
        body: ResponsiveCenter(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: _content(l),
          ),
        ),
      ),
    );
  }
}
