import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show SyncException;

import '../../localization/app_localizations.dart';
import '../../localization/sync_strings.dart';
import '../../sync/sync_service.dart';
import '../../widgets/access/screen_access_gate.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/access/sensitive_action_gate.dart';
import '../../widgets/app_status_colors.dart';
import '../../widgets/sync_widgets.dart';
import 'sync_screen.dart' show platformLabel;

/// Once a request arrives the approval window replaces the QR deadline.
class LinkDeviceScreen extends StatefulWidget {
  const LinkDeviceScreen({super.key, this.service});
  final SyncService? service;

  @override
  State<LinkDeviceScreen> createState() => _LinkDeviceScreenState();
}

class _LinkDeviceScreenState extends State<LinkDeviceScreen> {
  late final SyncService _s = widget.service ?? SyncService.instance;
  LinkInvite? _invite;
  Timer? _tick;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _invite?.state == InviteState.waiting) {
        setState(() {});
      }
    });
    unawaited(_start());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _invite?.removeListener(_changed);
    if (_invite?.state != InviteState.approved) {
      _s.cancelInvite();
    }
    super.dispose();
  }

  void _changed() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _start() async {
    _invite?.removeListener(_changed);
    setState(() {
      _error = null;
      _invite = null;
    });
    try {
      final inv = await _s.startInvite();
      if (!mounted) {
        _s.cancelInvite();
        return;
      }
      inv.addListener(_changed);
      setState(() => _invite = inv);
    } on SyncException catch (e) {
      if (mounted) {
        setState(() => _error = e.code);
      }
    }
  }

  Future<void> _approve(LinkInvite inv) async {
    setState(() => _busy = true);
    try {
      await _s.approve(inv);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _unlink(AppLocalizations l, LinkRequest req) async {
    final confirmed = await SensitiveActionGate.confirmOrReauthenticate(
      context,
      title: l.unlinkConfirmTitle(req.name),
      message: l.unlinkExplain,
      confirmLabel: l.linkUnlinkNow,
      cancelLabel: l.cancel,
      isDestructive: true,
      requireOwner: true,
    );
    if (!mounted || !confirmed) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _s.unlink(req.id);
      if (mounted) {
        Navigator.pop(context);
      }
    } on SyncException catch (e) {
      if (mounted) {
        AppSnackBar.show(
          context,
          l.syncErrorText(e.code),
          severity: AppSnackBarSeverity.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Widget _refresh(AppLocalizations l, {required bool primary}) {
    const key = ValueKey('link_refresh');
    return primary
        ? FilledButton.icon(
            key: key,
            onPressed: _start,
            icon: const Icon(Icons.refresh),
            label: Text(l.linkNewCode),
          )
        : OutlinedButton.icon(
            key: key,
            onPressed: _start,
            icon: const Icon(Icons.refresh),
            label: Text(l.linkNewCode),
          );
  }

  Widget _body(AppLocalizations l) {
    final inv = _invite;
    if (_error != null) {
      return Column(
        children: [
          Text(l.syncErrorText(_error!), key: const ValueKey('link_error')),
          const SizedBox(height: 12),
          _refresh(l, primary: true),
        ],
      );
    }
    if (inv == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final req = inv.request;
    switch (inv.state) {
      case InviteState.request when req != null:
        return Card(
          key: const ValueKey('link_request'),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  l.linkRequestFrom(req.name, platformLabel(l, req.platform)),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                SyncVerificationCode(
                  key: const ValueKey('link_code'),
                  code: req.code,
                ),
                const SizedBox(height: 12),
                Text(l.linkCompare, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  runSpacing: 8,
                  spacing: 12,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('link_approve'),
                      onPressed: _busy ? null : () => _approve(inv),
                      icon: const Icon(Icons.check),
                      label: Text(l.linkApprove),
                    ),
                    OutlinedButton(
                      key: const ValueKey('link_reject'),
                      onPressed: _busy ? null : () => _s.reject(inv),
                      child: Text(l.linkReject),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      case InviteState.approved:
        return Column(
          key: const ValueKey('link_approved'),
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 48,
              color: AppStatusColors.fg(context, AppStatus.success),
            ),
            const SizedBox(height: 12),
            Text(l.linkApproved, textAlign: TextAlign.center),
            if (req != null) ...[
              const SizedBox(height: 12),
              SyncVerificationCode(
                key: const ValueKey('link_code'),
                code: req.code,
              ),
              const SizedBox(height: 8),
              Text(l.linkApprovedCheck, textAlign: TextAlign.center),
              TextButton(
                key: const ValueKey('link_unlink_now'),
                onPressed: _busy ? null : () => _unlink(l, req),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                child: Text(l.linkUnlinkNow),
              ),
            ],
          ],
        );
      case InviteState.rejected:
      case InviteState.expired:
      case InviteState.failed:
        return Column(
          children: [
            Text(
              inv.state == InviteState.rejected
                  ? l.linkRejected
                  : l.syncErrorText(inv.error ?? 'qr_expired'),
              key: const ValueKey('link_error'),
            ),
            const SizedBox(height: 12),
            _refresh(l, primary: true),
            if (inv.state == InviteState.failed && req != null)
              TextButton(
                onPressed: () => Navigator.maybePop(context),
                child: Text(l.linkedDevices),
              ),
          ],
        );
      case InviteState.waiting:
      case InviteState.request:
        break;
    }
    final left =
        (inv.expiresAt.difference(DateTime.now()).inMilliseconds / 1000).ceil();
    if (left <= 0) {
      return Column(
        children: [
          Text(l.linkCodeExpired, key: const ValueKey('link_countdown')),
          const SizedBox(height: 16),
          _refresh(l, primary: true),
        ],
      );
    }
    return Column(
      children: [
        Text(
          l.joinScanTitle,
          style: Theme.of(context).textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 16),
        SyncQrPanel(
          qr: SyncQr(
            key: const ValueKey('link_qr'),
            data: inv.text,
            size: MediaQuery.sizeOf(context).width >= 900 ? 300 : 240,
          ),
          instructions: [
            Text(l.linkStep1, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(l.linkStep2, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            Text(
              l.linkExpiresIn(left),
              key: const ValueKey('link_countdown'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            _refresh(l, primary: false),
          ],
        ),
        const SizedBox(height: 16),
        ExpansionTile(
          key: const ValueKey('link_alternatives'),
          title: Text(l.linkOtherMethods),
          children: [
            TextButton.icon(
              key: const ValueKey('link_copy_text'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: inv.text));
                if (mounted) {
                  AppSnackBar.show(context, l.copied);
                }
              },
              icon: const Icon(Icons.copy),
              label: Text(l.linkCopyText),
            ),
            TextButton.icon(
              key: const ValueKey('sync_lan_help'),
              onPressed: () => showFirewallHelp(context),
              icon: const Icon(Icons.wifi),
              label: Text(l.firewallTitle),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ScreenAccessGate(
      screenType: LinkDeviceScreen,
      child: SyncControls(
        child: Scaffold(
          appBar: AppBar(title: Text(l.linkDevice)),
          body: SyncLinkBody(child: _body(l)),
        ),
      ),
    );
  }
}
