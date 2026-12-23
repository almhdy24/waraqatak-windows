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
import '../../services/app_ops_service.dart';
import '../../widgets/app_snackbar.dart';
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
    if (!SessionManager.instance.isOwnerSession) {
      return false;
    }
    final block = SyncGate.current(ownerOn: true, paused: false);
    if (block == SyncBlock.licenceNeeded ||
        block == SyncBlock.licenceNeedsInternet) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(pendingKey, true);
      if (!context.mounted) {
        return false;
      }
      final l = AppLocalizations.of(context);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l.importFromPhone),
          content: Text(l.joinNeedsLicence),
          actions: [
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(ctx),
              child: Text(l.close),
            ),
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
    if (prefs.getBool(pendingKey) != true) {
      return;
    }
    await prefs.remove(pendingKey);
    if (!context.mounted || SyncService.instance.isLinked) {
      return;
    }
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

enum _Method { ticket, code, paste }

class _JoinGroupScreenState extends State<JoinGroupScreen> {
  late final SyncService _s = widget.service ?? SyncService.instance;
  final _text = TextEditingController();
  final _codeText = TextEditingController();
  JoinAttempt? _attempt;
  String? _error;
  _Method _method = _Method.ticket;
  bool _busy = false;
  bool _manual = false;
  bool _mismatch = false;
  int _submission = 0;

  DeliveryTicket? _ticket;
  Timer? _poll;
  bool _polling = false;
  String? _ticketProblem;

  SyncBlock get _block => SyncGate.current(ownerOn: true, paused: false);
  bool get _blocked => _block != SyncBlock.none && _block != SyncBlock.paused;

  @override
  void initState() {
    super.initState();
    AppOpsService.instance.configRevision.addListener(_settingsChanged);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_startTicket()),
    );
  }

  void _settingsChanged() {
    if (_attempt == null && !_busy) {
      setState(() {});
      if (_blocked) {
        _poll?.cancel();
        _ticket = null;
      } else if (_ticket == null) {
        unawaited(_startTicket());
      }
    }
  }

  @override
  void dispose() {
    AppOpsService.instance.configRevision.removeListener(_settingsChanged);
    _poll?.cancel();
    _detach();
    _text.dispose();
    _codeText.dispose();
    super.dispose();
  }

  void _detach() {
    final a = _attempt;
    if (a == null) {
      return;
    }
    a.removeListener(_changed);
    _attempt = null;
    if (a.state == JoinState.sending ||
        a.state == JoinState.waiting ||
        a.state == JoinState.confirm) {
      _s.abandonJoin(a);
    }
  }

  void _restart() {
    _submission++;
    _detach();
    _codeText.clear();
    _text.clear();
    setState(() {
      _busy = false;
      _mismatch = false;
      _error = null;
      _ticketProblem = null;
      _ticket = null;
      _manual = _method != _Method.ticket;
    });
    unawaited(_startTicket());
  }

  /// Renew the ticket without interrupting manual entry or an active request.
  Future<void> _startTicket() async {
    _poll?.cancel();
    if (!mounted || _attempt != null || _blocked) {
      return;
    }
    final id = _submission;
    final t = await InviteDelivery.newTicket(
      nowMs: DateTime.now().millisecondsSinceEpoch,
    );
    if (!mounted || id != _submission || _attempt != null || _blocked) {
      return;
    }
    setState(() {
      _ticket = t;
      _ticketProblem = null;
    });
    _poll?.cancel();
    _poll = Timer.periodic(
      const Duration(seconds: 2),
      (_) => unawaited(_pollOnce()),
    );
  }

  Future<void> _pollOnce() async {
    final t = _ticket;
    if (t == null ||
        _polling ||
        _busy ||
        _attempt != null ||
        !mounted ||
        _blocked) {
      return;
    }
    if (DateTime.now().millisecondsSinceEpoch ~/ 1000 >= t.expiresAtSec) {
      await _startTicket();
      return;
    }
    _polling = true;
    final id = _submission;
    try {
      final link = await _s.fetchDeliveredLink(t);
      if (!mounted || _ticket != t || id != _submission) {
        return;
      }
      if (_ticketProblem != null) {
        setState(() => _ticketProblem = null);
      }
      if (link != null) {
        await _submit(_Method.ticket, delivered: link);
      }
    } on Object catch (e) {
      final code = e is SyncException ? e.code : 'transport';
      if (mounted &&
          _ticket == t &&
          id == _submission &&
          _ticketProblem != code) {
        setState(() => _ticketProblem = code);
      }
    } finally {
      _polling = false;
    }
  }

  Future<void> _submit(_Method method, {String? delivered}) async {
    if (_busy || _attempt != null || _blocked) {
      return;
    }
    final id = ++_submission;
    setState(() {
      _method = method;
      _busy = true;
      _error = null;
    });
    try {
      var link = delivered ?? _text.text;
      if (method == _Method.code) {
        final code = InviteDelivery.normaliseCode(_codeText.text);
        if (code == null) {
          throw const SyncException('code_invalid');
        }
        final ticket = await InviteDelivery.fromCode(code);
        if (!mounted || id != _submission) {
          return;
        }
        final result = await _s.fetchDeliveredLink(ticket);
        if (result == null) {
          throw const SyncException('code_not_found');
        }
        link = result;
      }
      if (link.trim().isEmpty) {
        throw const SyncException('paste_empty');
      }
      if (!mounted || id != _submission || _blocked) {
        return;
      }
      final a = await _s.startJoin(link);
      if (!mounted || id != _submission) {
        _s.abandonJoin(a);
        return;
      }
      _poll?.cancel();
      _attempt = a;
      a.addListener(_changed);
      _changed();
    } on Object catch (e) {
      if (mounted && id == _submission) {
        final code = e is SyncException ? e.code : 'transport';
        if (const {
          'qr_used',
          'pairing_slot_used',
          'qr_expired',
          'qr_invalid',
        }.contains(code)) {
          _text.clear();
          _codeText.clear();
        }
        setState(() => _error = code);
        if (method == _Method.ticket || _ticket == null) {
          unawaited(_startTicket());
        }
      }
    } finally {
      if (mounted && id == _submission) {
        setState(() => _busy = false);
      }
    }
  }

  /// Set once the screen has started closing after done or a failure past
  /// admission, so a repeated notification cannot pop twice.
  bool _closing = false;

  void _changed() {
    final a = _attempt;
    if (a == null || !mounted) {
      return;
    }
    setState(() {});
    if (a.state == JoinState.done ||
        (a.state == JoinState.failed && _s.isLinked)) {
      // The home screen reads the actual error and snapshot state. Finishing
      // the request alone doesn't guarantee receipt of the initial data.
      if (_closing) {
        return;
      }
      _closing = true;
      if (a.state == JoinState.failed) {
        AppSnackBar.show(
          context,
          AppLocalizations.of(context).joinErrorText(a.error ?? 'unknown'),
        );
      }
      // Close after the rebuild above: it releases the PopScope that blocked
      // leaving during the import (canPop is still false until then).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pop(context, true);
        }
      });
    }
  }

  Widget _errorText(AppLocalizations l, String code) => Text(
    l.joinErrorText(code),
    key: const ValueKey('join_error'),
    style: TextStyle(color: Theme.of(context).colorScheme.error),
    textAlign: TextAlign.center,
  );

  Widget _scanCard(AppLocalizations l) {
    final t = _ticket;
    return Card(
      key: const ValueKey('join_scan_card'),
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text(
              l.joinScanTitle,
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            SyncQrPanel(
              qr: t == null
                  ? const SizedBox.square(
                      dimension: 220,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : Semantics(
                      label: l.joinScanSemantics,
                      image: true,
                      excludeSemantics: true,
                      child: SyncQr(
                        key: const ValueKey('join_ticket_qr'),
                        data: t.text,
                        size: _manual
                            ? 180
                            : MediaQuery.sizeOf(context).width >= 900
                            ? 300
                            : 220,
                      ),
                    ),
              instructions: [
                Text(l.joinScanSteps, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                Text(l.joinScanRenews, textAlign: TextAlign.center),
                if (_ticketProblem != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _ticketProblem == 'qr_expired'
                        ? l.joinScanRenews
                        : l.joinErrorText(_ticketProblem!),
                    key: const ValueKey('join_ticket_problem'),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _alternatives(AppLocalizations l, bool blocked) {
    final disabled = blocked || _busy;
    return ExpansionTile(
      key: const ValueKey('join_alternatives'),
      initiallyExpanded: _manual,
      onExpansionChanged: (open) => setState(() => _manual = open),
      title: Text(l.linkOtherMethods),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      childrenPadding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        Card(
          key: const ValueKey('join_code_card'),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l.joinCodeTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(l.joinCodeNote),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('join_short_code'),
                  controller: _codeText,
                  enabled: !disabled,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  inputFormatters: [UpperCaseTextFormatter()],
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(letterSpacing: 1),
                  decoration: const InputDecoration(
                    hintText: 'XXXX-XXXX-XX',
                    hintTextDirection: TextDirection.ltr,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _submit(_Method.code),
                ),
                if (_method == _Method.code && _error != null)
                  _errorText(l, _error!),
                const SizedBox(height: 12),
                FilledButton(
                  key: const ValueKey('join_code_continue'),
                  onPressed: disabled ? null : () => _submit(_Method.code),
                  child: Text(l.joinContinue),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(l.joinPasteTitle, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('join_text'),
          controller: _text,
          enabled: !disabled,
          minLines: 2,
          maxLines: 3,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: l.joinField,
            border: const OutlineInputBorder(),
          ),
        ),
        if (_method == _Method.paste && _error != null) _errorText(l, _error!),
        const SizedBox(height: 12),
        FilledButton.tonal(
          key: const ValueKey('join_continue'),
          onPressed: disabled ? null : () => _submit(_Method.paste),
          child: Text(l.joinContinue),
        ),
      ],
    );
  }

  Widget _cancel(AppLocalizations l) => OutlinedButton(
    key: const ValueKey('join_cancel'),
    onPressed: _restart,
    child: Text(l.joinCancel),
  );

  List<Widget> _content(AppLocalizations l) {
    final a = _attempt;
    if (a == null) {
      final blocked = _blocked;
      return [
        if (blocked) ...[
          Text(l.joinStep1),
          const SizedBox(height: 12),
          Text(
            _block == SyncBlock.licenceNeeded
                ? l.joinNeedsLicence
                : l.syncBlockText(_block),
            key: const ValueKey('join_blocked'),
          ),
        ] else if (_busy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
          Text(l.joinSending, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Center(child: _cancel(l)),
        ] else
          _scanCard(l),
        if (_method == _Method.ticket && _error != null) _errorText(l, _error!),
        if (!_busy) ...[
          const SizedBox(height: 16),
          _alternatives(l, blocked),
          const SizedBox(height: 8),
          Text(l.joinNeedsInternet, textAlign: TextAlign.center),
        ],
      ];
    }
    switch (a.state) {
      case JoinState.sending:
      case JoinState.waiting:
        return [
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: 16),
          Text(
            a.state == JoinState.sending ? l.joinSending : l.joinWaiting,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Center(child: _cancel(l)),
        ];
      case JoinState.confirm:
        return [
          Text(
            l.joinCompare,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Center(
            child: SyncVerificationCode(
              key: const ValueKey('join_code'),
              code: a.code ?? '',
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l.joinReplaceNote,
            key: const ValueKey('join_import_warning'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton(
                key: const ValueKey('join_confirm'),
                onPressed: a.code == null ? null : () => _confirm(a),
                child: Text(l.joinConfirm),
              ),
              OutlinedButton(
                key: const ValueKey('join_mismatch'),
                onPressed: () {
                  _mismatch = true;
                  _s.abandonJoin(a);
                },
                child: Text(l.joinMismatch),
              ),
            ],
          ),
        ];
      case JoinState.joining:
        return [
          Text(l.syncImportingNote, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ValueListenableBuilder<SyncStatus>(
            valueListenable: _s.status,
            builder: (context, s, _) =>
                LinearProgressIndicator(value: s.progress),
          ),
        ];
      case JoinState.done:
        return [Text(l.joinDone, textAlign: TextAlign.center)];
      case JoinState.failed:
        return [
          _errorText(
            l,
            _mismatch ? 'code_mismatch' : a.error ?? 'pairing_rejected',
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const ValueKey('join_retry'),
            onPressed: _restart,
            child: Text(l.retry),
          ),
        ];
    }
  }

  Future<void> _confirm(JoinAttempt a) async {
    if (a.state != JoinState.confirm) {
      return;
    }
    try {
      await _s.confirmJoin(a);
    } on Object catch (e) {
      if (mounted) {
        final code = e is SyncException ? e.code : 'unknown';
        if (_s.isLinked) {
          AppSnackBar.show(
            context,
            AppLocalizations.of(context).joinErrorText(code),
          );
          Navigator.pop(context, true);
        } else {
          _restart();
          setState(() {
            _method = _Method.ticket;
            _error = code;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final importing = _attempt?.state == JoinState.joining;
    return ScreenAccessGate(
      screenType: JoinGroupScreen,
      child: PopScope(
        canPop: !importing,
        child: SyncControls(
          child: Scaffold(
            appBar: AppBar(
              title: Text(l.joinTitle),
              automaticallyImplyLeading: !importing,
            ),
            body: SyncLinkBody(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _content(l),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Format a complete short code without truncating invalid input. Validation
/// and character aliases continue to come from InviteDelivery.
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final upper = newValue.text.toUpperCase();
    final code = InviteDelivery.normaliseCode(upper);
    if (code == null) {
      return newValue.copyWith(text: upper);
    }
    final grouped = InviteDelivery.formatCode(code);
    return TextEditingValue(
      text: grouped,
      selection: TextSelection.collapsed(offset: grouped.length),
    );
  }
}
