import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

import '../localization/app_localizations.dart';
import '../localization/sync_strings.dart';
import '../sync/sync_service.dart';
import 'app_snackbar.dart';

/// A QR code drawn from [data] (black on white, quiet zone included).
class SyncQr extends StatelessWidget {
  const SyncQr({super.key, required this.data, this.size = 240});
  final String data;
  final double size;

  @override
  Widget build(BuildContext context) {
    final image = QrImage(
      QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M),
    );
    return Semantics(
      label: AppLocalizations.of(context).linkStep2,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(12),
        child: CustomPaint(
          size: Size.square(size),
          painter: _QrPainter(image),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);
  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final n = image.moduleCount;
    final cell = size.width / n;
    final paint = Paint()..color = Colors.black;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (image.isDark(y, x)) {
          canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell + 0.3, cell + 0.3), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}

/// Status chip in the toolbar (contract 12): local network, internet,
/// offline, paused or needs attention. Hidden while sync is off.
class SyncStatusChip extends StatelessWidget {
  const SyncStatusChip({super.key, required this.onOpen, this.notifier});
  final Future<void> Function(Widget) onOpen;
  final ValueNotifier<SyncStatus>? notifier;

  static (IconData, String) describe(AppLocalizations l, SyncLink link) => switch (link) {
    SyncLink.local => (Icons.wifi, l.syncStatusLocal),
    SyncLink.internet => (Icons.cloud_done_outlined, l.syncStatusInternet),
    SyncLink.offline => (Icons.cloud_off_outlined, l.syncStatusOffline),
    SyncLink.paused => (Icons.pause_circle_outline, l.syncStatusPaused),
    SyncLink.syncing => (Icons.sync, l.syncStatusSyncing),
    SyncLink.attention => (Icons.error_outline, l.syncStatusAttention),
    SyncLink.off => (Icons.sync_disabled, ''),
  };

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: notifier ?? SyncService.instance.status,
      builder: (context, s, _) {
        if (!s.linked || s.link == SyncLink.off) return const SizedBox.shrink();
        final l = AppLocalizations.of(context);
        final (icon, text) = describe(l, s.link);
        final warn = s.link == SyncLink.attention || s.error != null;
        return Padding(
          padding: const EdgeInsetsDirectional.only(end: 4),
          child: Tooltip(
            message: s.error != null ? l.syncErrorText(s.error!) : text,
            child: ActionChip(
              key: const ValueKey('sync_status_chip'),
              avatar: Badge(
                isLabelVisible: s.conflicts > 0,
                label: Text('${s.conflicts}'),
                child: Icon(icon, size: 18, color: warn ? Theme.of(context).colorScheme.error : null),
              ),
              label: Text(text),
              onPressed: () => onOpen(const SyncHomeRoute()),
            ),
          ),
        );
      },
    );
  }
}

/// Indirection so the toolbar can open the sync screen without importing
/// screens (widgets must not depend on screens). Replaced at startup.
class SyncHomeRoute extends StatelessWidget {
  const SyncHomeRoute({super.key});

  /// Builds the sync home screen; set by the screens library.
  static Widget Function()? builder;

  @override
  Widget build(BuildContext context) => builder?.call() ?? const SizedBox.shrink();
}

/// Shown on admin-only pages (fixed assets, bank reconciliation) of a
/// linked device that is not the main one (contract 5.6).
class SyncReadOnlyBanner extends StatelessWidget {
  const SyncReadOnlyBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.secondaryContainer,
      child: ListTile(
        leading: const Icon(Icons.lock_outline),
        title: Text(AppLocalizations.of(context).adminOnlyReadOnly),
      ),
    );
  }
}

/// The documented fallback when the Windows prompt was denied. The app
/// never adds firewall rules by itself (per-user install, no elevation).
const String firewallCommand =
    'netsh advfirewall firewall add rule name="Waraqatak sync" dir=in '
    'action=allow protocol=TCP localport=${SyncService.port} profile=private';

Future<void> showFirewallHelp(BuildContext context) {
  final l = AppLocalizations.of(context);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.firewallTitle),
      scrollable: true,
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.firewallSteps),
            const SizedBox(height: 16),
            Text(l.firewallAdvanced, style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(
                firewallCommand,
                key: const ValueKey('firewall_command'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.copy),
          label: Text(l.copyCommand),
          onPressed: () async {
            await Clipboard.setData(const ClipboardData(text: firewallCommand));
            if (ctx.mounted) AppSnackBar.show(ctx, l.copied);
          },
        ),
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx),
          child: Text(l.close),
        ),
      ],
    ),
  );
}
