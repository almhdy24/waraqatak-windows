import 'package:flutter/material.dart';

import '../desktop_density.dart';
import '../desktop_tokens.dart';

/// Page title row: optional breadcrumb above a 22 px title, actions at the
/// end edge (primary action last, so it sits in the far corner in RTL).
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.breadcrumb = const [],
    this.subtitle,
    this.actions = const [],
    this.leading,
  });

  final String title;
  final List<String> breadcrumb;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = DesktopTokens.mutedOf(context);
    final compact = DesktopDensity.compactOf(context);
    final side = DensityMetrics.of(context).pad;
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        side,
        compact ? DesktopTokens.s2 : DesktopTokens.s4,
        side,
        compact ? DesktopTokens.s2 : DesktopTokens.s3,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (leading != null) ...[
            leading!,
            const SizedBox(width: DesktopTokens.s2),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (breadcrumb.isNotEmpty)
                  Text(
                    breadcrumb.join('  ›  '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: compact ? 18 : DesktopTokens.pageTitleSize,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
              ],
            ),
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(width: DesktopTokens.s3),
            Flexible(
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: DesktopTokens.s2,
                runSpacing: DesktopTokens.s2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: actions,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One row of filters and actions above a table. Wraps to a second line
/// rather than overflowing on compact windows.
class Toolbar extends StatelessWidget {
  const Toolbar({
    super.key,
    this.leading = const [],
    this.trailing = const [],
    this.padding,
  });

  final List<Widget> leading;
  final List<Widget> trailing;

  /// Defaults to the page side padding of the current density.
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding:
        padding ??
        EdgeInsetsDirectional.fromSTEB(
          DensityMetrics.of(context).pad,
          0,
          DensityMetrics.of(context).pad,
          DesktopTokens.s2,
        ),
    child: Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: DesktopTokens.s2,
            runSpacing: DesktopTokens.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: leading,
          ),
        ),
        if (trailing.isNotEmpty) ...[
          const SizedBox(width: DesktopTokens.s2),
          Wrap(
            spacing: DesktopTokens.s2,
            runSpacing: DesktopTokens.s2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: trailing,
          ),
        ],
      ],
    ),
  );
}

/// A keycap label such as "Ctrl+S". Always left-to-right so "Ctrl+S" never
/// reads as "S+Ctrl" in Arabic.
class ShortcutHint extends StatelessWidget {
  const ShortcutHint(this.keys, {super.key, this.onDark = false});
  final String keys;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = onDark ? cs.onPrimary : DesktopTokens.mutedOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: onDark
              ? cs.onPrimary.withValues(alpha: 0.5)
              : DesktopTokens.borderOf(context),
        ),
      ),
      child: Text(
        keys,
        textDirection: TextDirection.ltr,
        style: TextStyle(fontSize: 11, height: 1.4, color: fg),
      ),
    );
  }
}

/// Tooltip text with the shortcut appended: "حفظ (Ctrl+S)".
String withShortcut(String label, String? keys) =>
    keys == null || keys.isEmpty ? label : '$label ($keys)';
