import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

import '../localization/app_localizations.dart';
import '../localization/sync_strings.dart';
import '../sync/sync_service.dart';
import 'app_snackbar.dart';
import 'sync_presentation.dart';

/// «تجريبي / Beta» label for sync titles and entries (owner decision: sync
/// is a beta feature).
class SyncBetaBadge extends StatelessWidget {
  const SyncBetaBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('sync_beta_badge'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        AppLocalizations.of(context).syncBetaBadge,
        style: Theme.of(
          context,
        ).textTheme.labelMedium?.copyWith(color: scheme.onTertiaryContainer),
      ),
    );
  }
}

/// A sync title with the Beta label beside it.
Widget syncBetaTitle(String title) => Row(
  mainAxisSize: MainAxisSize.min,
  children: [
    Flexible(child: Text(title, overflow: TextOverflow.ellipsis)),
    const SizedBox(width: 8),
    const SyncBetaBadge(),
  ],
);

/// The short Beta note under the sync status.
class SyncBetaNote extends StatelessWidget {
  const SyncBetaNote({super.key});

  @override
  Widget build(BuildContext context) => Row(
    key: const ValueKey('sync_beta_note'),
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        Icons.science_outlined,
        size: 18,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          AppLocalizations.of(context).syncBetaNote,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    ],
  );
}

/// Keep the larger sync controls local to these pages on compact desktops.
class SyncControls extends StatelessWidget {
  const SyncControls({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    ButtonStyle targets(ButtonStyle? style, double height) =>
        (style ?? const ButtonStyle()).copyWith(
          minimumSize: WidgetStatePropertyAll(Size(48, height)),
          visualDensity: VisualDensity.standard,
        );
    return Theme(
      data: theme.copyWith(
        visualDensity: VisualDensity.standard,
        filledButtonTheme: FilledButtonThemeData(
          style: targets(theme.filledButtonTheme.style, 52),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: targets(theme.outlinedButtonTheme.style, 48),
        ),
        textButtonTheme: TextButtonThemeData(
          style: targets(theme.textButtonTheme.style, 48),
        ),
        listTileTheme: theme.listTileTheme.copyWith(
          minTileHeight: 48,
          visualDensity: VisualDensity.standard,
        ),
      ),
      child: child,
    );
  }
}

/// Keep both linking routes scrollable even in short desktop windows.
class SyncLinkBody extends StatelessWidget {
  const SyncLinkBody({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      return SingleChildScrollView(
        padding: EdgeInsets.all(box.maxWidth < 600 ? 16 : 24),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: box.maxWidth >= 900 ? 960 : 600,
            ),
            child: SizedBox(width: double.infinity, child: child),
          ),
        ),
      );
    },
  );
}

/// Both directions use a PC code with instructions on the reading-order side.
class SyncQrPanel extends StatelessWidget {
  const SyncQrPanel({super.key, required this.qr, required this.instructions});
  final Widget qr;
  final List<Widget> instructions;

  @override
  Widget build(BuildContext context) {
    final guide = Column(
      mainAxisSize: MainAxisSize.min,
      children: instructions,
    );
    final image = Center(
      child: FittedBox(fit: BoxFit.scaleDown, child: qr),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 720) {
          return Row(
            children: [
              Expanded(child: guide),
              const SizedBox(width: 24),
              Expanded(child: image),
            ],
          );
        }
        return Column(children: [image, const SizedBox(height: 16), guide]);
      },
    );
  }
}

class SyncVerificationCode extends StatelessWidget {
  const SyncVerificationCode({super.key, required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    final spaced = code.length == 6
        ? '${code.substring(0, 3)} ${code.substring(3)}'
        : code;
    return Semantics(
      label: AppLocalizations.of(
        context,
      ).linkCodeSemantics(code.split('').join(' ')),
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          spaced,
          textDirection: TextDirection.ltr,
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.bold,
            letterSpacing: 4,
          ),
        ),
      ),
    );
  }
}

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
      label: AppLocalizations.of(context).linkQrSemantics,
      image: true,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(12),
        child: CustomPaint(size: Size.square(size), painter: _QrPainter(image)),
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
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell + 0.3, cell + 0.3),
            paint,
          );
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

  static (IconData, String) describe(AppLocalizations l, SyncLink link) =>
      switch (link) {
        SyncLink.local ||
        SyncLink.internet => (SyncState.active.icon, l.syncStatusActive),
        SyncLink.offline => (SyncState.waiting.icon, l.syncStatusOffline),
        SyncLink.paused => (Icons.pause_circle_outline, l.syncStatusPaused),
        SyncLink.syncing => (Icons.sync, l.syncStatusSyncing),
        SyncLink.attention => (SyncState.attention.icon, l.syncStatusAttention),
        SyncLink.off => (Icons.sync_disabled, ''),
      };

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: notifier ?? SyncService.instance.status,
      builder: (context, s, _) {
        if (!s.linked || s.link == SyncLink.off) {
          return const SizedBox.shrink();
        }
        final l = AppLocalizations.of(context);
        final status = SyncPresentation.resolve(l, s);
        return Padding(
          padding: const EdgeInsetsDirectional.only(end: 4),
          child: Tooltip(
            message: status.issue == null
                ? status.detail ?? status.title
                : l.syncErrorText(status.issue!),
            child: ActionChip(
              key: const ValueKey('sync_status_chip'),
              avatar: Badge(
                isLabelVisible: s.conflicts > 0,
                label: Text('${s.conflicts}'),
                child: Icon(
                  status.state.icon,
                  size: 18,
                  color: status.state.color(context),
                ),
              ),
              label: Text(status.title),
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
  Widget build(BuildContext context) =>
      builder?.call() ?? const SizedBox.shrink();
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
            ExpansionTile(
              key: const ValueKey('firewall_advanced'),
              title: Text(l.syncAdvanced),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.firewallAdvanced),
                const SizedBox(height: 8),
                SelectableText(
                  firewallCommand,
                  key: const ValueKey('firewall_command'),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.copy),
                  label: Text(l.copyCommand),
                  onPressed: () async {
                    await Clipboard.setData(
                      const ClipboardData(text: firewallCommand),
                    );
                    if (ctx.mounted) {
                      AppSnackBar.show(ctx, l.copied);
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx),
          child: Text(l.close),
        ),
      ],
    ),
  );
}
