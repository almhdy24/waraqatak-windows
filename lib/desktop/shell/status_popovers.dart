import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../localization/sync_strings.dart';
import '../../screens/license_screen.dart';
import '../../services/license_service.dart';
import '../../sync/sync_service.dart';
import '../../widgets/connection_check.dart';
import '../../widgets/sync_widgets.dart';
import '../desktop_tokens.dart';
import '../widgets/blocks.dart';

/// Top-bar status button (UX-3): an icon with an optional short label that
/// never clips (icon only when narrow), opening a details popover.
class _StatusButton extends StatelessWidget {
  const _StatusButton({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.tone,
    required this.showLabel,
    required this.panel,
    this.badge,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final ChipTone tone;
  final bool showLabel;
  final Widget Function(BuildContext context, MenuController menu) panel;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final c = StatusChip.colorFor(context, tone);
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      menuChildren: [
        Builder(
          builder: (context) => ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360, minWidth: 260),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: panel(context, MenuController()),
            ),
          ),
        ),
      ],
      builder: (context, menu, _) {
        final iconW = Badge(
          isLabelVisible: badge != null,
          label: Text(badge ?? ''),
          child: Icon(icon, size: 18, color: c),
        );
        void toggle() => menu.isOpen ? menu.close() : menu.open();
        return Tooltip(
          message: tooltip,
          child: showLabel
              ? OutlinedButton(
                  onPressed: toggle,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c,
                    side: BorderSide(color: c.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 30),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      iconW,
                      const SizedBox(width: 6),
                      // One line, never clipped mid-word: the whole label or
                      // (by the caller) the icon alone.
                      Text(label, maxLines: 1, softWrap: false),
                    ],
                  ),
                )
              : IconButton(onPressed: toggle, icon: iconW),
        );
      },
    );
  }
}

/// Sync status in the top bar (only when this PC is linked).
class SyncStatusButton extends StatelessWidget {
  const SyncStatusButton({
    super.key,
    required this.onOpen,
    required this.showLabel,
    this.notifier,
  });

  final Future<void> Function(Widget) onOpen;
  final bool showLabel;
  final ValueNotifier<SyncStatus>? notifier;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SyncStatus>(
    valueListenable: notifier ?? SyncService.instance.status,
    builder: (context, s, _) {
      if (!s.linked || s.link == SyncLink.off) return const SizedBox.shrink();
      final l = AppLocalizations.of(context);
      final (icon, text) = SyncStatusChip.describe(l, s.link);
      final warn = s.link == SyncLink.attention || s.error != null;
      final detail = s.error != null ? l.syncErrorText(s.error!) : text;
      return _StatusButton(
        key: const ValueKey('sync_status_chip'),
        icon: icon,
        label: warn ? l.syncNeedsAttentionShort : text,
        tooltip: detail,
        tone: warn ? ChipTone.danger : ChipTone.success,
        showLabel: showLabel,
        badge: s.conflicts > 0 ? '${s.conflicts}' : null,
        panel: (context, _) => Column(
          key: const ValueKey('sync_status_panel'),
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.syncTitle, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            Text(text),
            if (s.error != null) ...[
              const SizedBox(height: 4),
              Text(
                detail,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            if (s.lastSync != null) ...[
              const SizedBox(height: 4),
              Text(
                l.syncLastAt(
                  DateFormat(
                    'dd/MM/yyyy HH:mm',
                    'en_US',
                  ).format(s.lastSync!.toLocal()),
                ),
                style: TextStyle(color: DesktopTokens.mutedOf(context)),
              ),
            ],
            if (s.conflicts > 0) ...[
              const SizedBox(height: 4),
              Text('${l.syncConflicts}: ${s.conflicts}'),
            ],
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                onPressed: () => onOpen(const SyncHomeRoute()),
                child: Text(l.syncCardOpen),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Licence and server connection status: the technical lines that used to
/// sit on the home page (last server check, check again, connection check).
class LicenceStatusButton extends StatefulWidget {
  const LicenceStatusButton({
    super.key,
    required this.onOpen,
    required this.showLabel,
  });

  final Future<void> Function(Widget) onOpen;
  final bool showLabel;

  @override
  State<LicenceStatusButton> createState() => _LicenceStatusButtonState();
}

class _LicenceStatusButtonState extends State<LicenceStatusButton> {
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final service = LicenseService.instance;
    final problem =
        service.connectionFailure != null ||
        service.clockRollback ||
        service.state == DesktopAccess.offlineExpired;
    final checked = service.lastCheck != null;
    // Nothing to report and nothing to check: stay out of the way.
    if (!problem && !checked) return const SizedBox.shrink();
    return _StatusButton(
      key: const ValueKey('licence_status'),
      icon: problem ? Icons.cloud_off_outlined : Icons.verified_outlined,
      label: problem ? l.licenceNeedsCheck : l.licenseScreenTitle,
      tooltip: problem ? l.licenceNeedsCheck : l.licenseScreenTitle,
      tone: problem ? ChipTone.warning : ChipTone.success,
      showLabel: widget.showLabel && problem,
      panel: (context, _) => Column(
        key: const ValueKey('licence_status_panel'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l.licenseScreenTitle,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          VerificationActions(
            reload: () async {
              if (mounted) setState(() {});
            },
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: OutlinedButton(
              onPressed: () => widget.onOpen(const LicenseScreen()),
              child: Text(l.licenseScreenTitle),
            ),
          ),
        ],
      ),
    );
  }
}
