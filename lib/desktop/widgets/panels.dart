import 'package:flutter/material.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../desktop_tokens.dart';

/// Slides a panel in from the start edge (right in Arabic). Replaces phone
/// bottom sheets. Esc or a click outside closes it.
Future<T?> showSidePanel<T>({
  required BuildContext context,
  required String title,
  required WidgetBuilder builder,
  double width = DesktopTokens.sidePanel,
  List<Widget> actions = const [],
}) {
  final l = AppLocalizations.of(context);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: l.closePanel,
    barrierColor: Colors.black.withValues(alpha: 0.18),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, _, _) {
      final size = MediaQuery.sizeOf(ctx);
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Material(
          key: const ValueKey('side_panel'),
          color: Theme.of(ctx).colorScheme.surface,
          child: SizedBox(
            width: width.clamp(0.0, (size.width - 48).clamp(0.0, size.width)),
            height: size.height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: DesktopTokens.topBar,
                  padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: DesktopTokens.borderOf(ctx)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(ctx).textTheme.titleMedium,
                        ),
                      ),
                      ...actions,
                      IconButton(
                        tooltip: withEsc(l.closePanel),
                        onPressed: () => Navigator.of(ctx).maybePop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                Expanded(child: Builder(builder: builder)),
              ],
            ),
          ),
        ),
      );
    },
    transitionBuilder: (ctx, anim, _, child) {
      final rtl = Directionality.of(ctx) == TextDirection.rtl;
      return SlideTransition(
        position: Tween(
          begin: Offset(rtl ? 1 : -1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      );
    },
  );
}

String withEsc(String label) => '$label (Esc)';

/// A desktop dialog frame: title row, scrollable body, actions at the end.
class DesktopDialog extends StatelessWidget {
  const DesktopDialog({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.width = 560,
    this.icon,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final double width;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: DesktopTokens.brLarge),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 8),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: theme.colorScheme.primary),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(title, style: theme.textTheme.titleLarge),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                child: child,
              ),
            ),
            if (actions.isNotEmpty)
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(color: DesktopTokens.borderOf(context)),
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Confirmation for destructive or irreversible actions. The safe choice has
/// the initial focus, so Enter never destroys by accident.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  String? cancelLabel,
  bool destructive = true,
}) async {
  final l = AppLocalizations.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final cs = Theme.of(ctx).colorScheme;
      return DesktopDialog(
        title: title,
        width: 460,
        icon: destructive ? Icons.warning_amber_rounded : Icons.help_outline,
        actions: [
          OutlinedButton(
            autofocus: true,
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(cancelLabel ?? l.cancel),
          ),
          FilledButton(
            key: const ValueKey('confirm_dialog_ok'),
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: cs.error,
                    foregroundColor: cs.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirmLabel),
          ),
        ],
        child: Text(message),
      );
    },
  );
  return ok == true;
}
