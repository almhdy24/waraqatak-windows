import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show SyncException;

import '../../localization/app_localizations.dart';
import '../../localization/sync_strings.dart';
import '../../services/access/session_manager.dart';
import '../../sync/invite_delivery.dart';
import '../../sync/sync_gate.dart';
import '../../sync/sync_service.dart';
import '../../widgets/access/screen_access_gate.dart';
import '../../widgets/responsive.dart';
import '../../widgets/sync_widgets.dart';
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

/// This PC joins a phone's group (contract 10.2). The phone's link arrives
/// without copying (docs/LINK_DELIVERY.md): the phone scans the code shown
/// here, or the owner types the phone's short code; pasting the link text
/// stays as a last resort. Then: approve on the phone, compare the 6 digits.
class JoinGroupScreen extends StatefulWidget {
  const JoinGroupScreen({super.key, this.service});
  final SyncService? service;

  @override
  State<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  SyncService get _s => widget.service ?? SyncService.instance;
  final _text = TextEditingController();
  final _codeText = TextEditingController();
  JoinAttempt? _attempt;
  String? _error;
  bool _busy = false;

  /// The ticket shown as a QR, and the slot poll waiting for the phone.
  DeliveryTicket? _ticket;
  Timer? _poll;
  bool _polling = false;
  String? _ticketProblem;

  static bool _isBlocked(SyncBlock b) => b != SyncBlock.none && b != SyncBlock.paused;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_startTicket()));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _attempt?.removeListener(_changed);
    _text.dispose();
    _codeText.dispose();
    super.dispose();
  }

  /// A fresh ticket and its poll; renewed silently when it expires.
  Future<void> _startTicket() async {
    _poll?.cancel();
    if (!mounted || _attempt != null || _isBlocked(SyncGate.current(ownerOn: true, paused: false))) return;
    final t = await InviteDelivery.newTicket(nowMs: DateTime.now().millisecondsSinceEpoch);
    if (!mounted) return;
    setState(() => _ticket = t);
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(_pollOnce()));
  }

  Future<void> _pollOnce() async {
    final t = _ticket;
    if (t == null || _polling || _busy || _attempt != null || !mounted) return;
    if (DateTime.now().millisecondsSinceEpoch ~/ 1000 >= t.expiresAtSec) {
      await _startTicket();
      return;
    }
    _polling = true;
    try {
      final link = await _s.fetchDeliveredLink(t);
      if (!mounted) return;
      if (link == null) {
        if (_ticketProblem != null) setState(() => _ticketProblem = null);
        return;
      }
      _poll?.cancel();
      _text.text = link;
      setState(() => _ticketProblem = null);
      await _go();
    } on SyncException catch (e) {
      if (mounted && _ticketProblem != e.code) setState(() => _ticketProblem = e.code);
    } on Object {
      if (mounted && _ticketProblem != 'transport') setState(() => _ticketProblem = 'transport');
    } finally {
      _polling = false;
    }
  }

  /// The owner typed the phone's short code.
  Future<void> _goCode() async {
    final code = InviteDelivery.normaliseCode(_codeText.text);
    if (code == null) {
      setState(() => _error = 'code_invalid');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? link;
    try {
      link = await _s.fetchDeliveredLink(await InviteDelivery.fromCode(code));
      if (link == null && mounted) setState(() => _error = 'code_not_found');
    } on SyncException catch (e) {
      if (mounted) setState(() => _error = e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (link == null || !mounted) return;
    _poll?.cancel();
    _text.text = link;
    await _go();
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
      // Keep the scan way open for the next try.
      unawaited(_startTicket());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _card({required IconData icon, required String title, required List<Widget> children, Key? key}) => Card(
    key: key,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );

  Widget _scanCard(AppLocalizations l) {
    final t = _ticket;
    final muted = Theme.of(context).textTheme.bodySmall;
    return _card(
      key: const ValueKey('join_scan_card'),
      icon: Icons.qr_code_2,
      title: l.joinScanTitle,
      children: [
        Center(
          child: t == null
              ? const SizedBox(width: 220, height: 220, child: Center(child: CircularProgressIndicator()))
              : Semantics(
                  label: l.joinScanSemantics,
                  image: true,
                  excludeSemantics: true,
                  child: SyncQr(key: const ValueKey('join_ticket_qr'), data: t.text, size: 220),
                ),
        ),
        const SizedBox(height: 12),
        Text(l.joinScanSteps, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(l.joinScanRenews, textAlign: TextAlign.center, style: muted),
        if (_ticketProblem != null) ...[
          const SizedBox(height: 8),
          Text(l.syncErrorText(_ticketProblem!), key: const ValueKey('join_ticket_problem'),
              textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ],
    );
  }

  Widget _codeCard(AppLocalizations l, bool blocked) => _card(
    key: const ValueKey('join_code_card'),
    icon: Icons.keyboard_outlined,
    title: l.joinCodeTitle,
    children: [
      Text(l.joinCodeNote, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      Directionality(
        textDirection: TextDirection.ltr,
        child: TextField(
          key: const ValueKey('join_short_code'),
          controller: _codeText,
          textAlign: TextAlign.center,
          textCapitalization: TextCapitalization.characters,
          maxLength: 14,
          inputFormatters: [UpperCaseTextFormatter()],
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(letterSpacing: 2, fontWeight: FontWeight.bold),
          decoration: const InputDecoration(hintText: 'XXXX-XXXX-XX', counterText: '', border: OutlineInputBorder()),
          onSubmitted: (_) => _busy || blocked ? null : _goCode(),
        ),
      ),
      const SizedBox(height: 12),
      FilledButton(
        key: const ValueKey('join_code_continue'),
        onPressed: _busy || blocked ? null : _goCode,
        child: Text(l.joinContinue),
      ),
    ],
  );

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
        if (blocked) ...[
          Text(
            block == SyncBlock.licenceNeeded ? l.joinNeedsLicence : l.syncBlockText(block),
            key: const ValueKey('join_blocked'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 12),
        ],
        if (_error != null) ...[
          Text(
            l.syncErrorText(_error!),
            key: const ValueKey('join_error'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          const SizedBox(height: 12),
        ],
        if (_busy) ...[const LinearProgressIndicator(), const SizedBox(height: 12)],
        // The two ways side by side on a wide window, stacked when narrow.
        LayoutBuilder(
          builder: (context, c) => c.maxWidth >= 720
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: blocked ? const SizedBox.shrink() : _scanCard(l)),
                      const SizedBox(width: 16),
                      Expanded(child: _codeCard(l, blocked)),
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!blocked) _scanCard(l),
                    const SizedBox(height: 16),
                    _codeCard(l, blocked),
                  ],
                ),
        ),
        const SizedBox(height: 16),
        // Last resort: the long link text.
        _card(
          icon: Icons.content_paste,
          title: l.joinPasteTitle,
          children: [
            TextField(
              key: const ValueKey('join_text'),
              controller: _text,
              minLines: 2,
              maxLines: 3,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(labelText: l.joinField, border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.tonal(
                key: const ValueKey('join_continue'),
                onPressed: _busy || blocked ? null : _go,
                child: Text(l.joinContinue),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(l.joinNeedsInternet, style: Theme.of(context).textTheme.bodySmall),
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
            onPressed: () {
              _attempt?.removeListener(_changed);
              setState(() => _attempt = null);
              unawaited(_startTicket());
            },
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

/// Upper-cases what is typed (short codes are shown in capitals).
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) =>
      newValue.copyWith(text: newValue.text.toUpperCase());
}
