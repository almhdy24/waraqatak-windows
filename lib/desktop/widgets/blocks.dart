import 'package:flutter/material.dart';

import '../../localization/app_localizations.dart';
import '../desktop_density.dart';
import '../desktop_tokens.dart';

/// Lays form fields out in two or three columns on regular and wide windows,
/// one column on compact ones. Children keep their order, so Tab follows the
/// visual reading order (start to end, then down) in RTL and LTR.
class FormGrid extends StatelessWidget {
  const FormGrid({
    super.key,
    required this.children,
    this.maxColumns = 2,
    this.minFieldWidth = 280,
    this.spacing = DesktopTokens.s4,
  });

  final List<Widget> children;
  final int maxColumns;
  final double minFieldWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      var cols = (box.maxWidth / (minFieldWidth + spacing)).floor();
      cols = cols.clamp(1, maxColumns);
      final w = (box.maxWidth - spacing * (cols - 1)) / cols;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final c in children)
            SizedBox(width: c is FormGridWide ? box.maxWidth : w, child: c),
        ],
      );
    },
  );
}

/// A field that spans the whole [FormGrid] row (notes, addresses).
class FormGridWide extends StatelessWidget {
  const FormGridWide({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

/// Bordered surface card, flat (no shadow).
class DesktopCard extends StatelessWidget {
  const DesktopCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.title,
    this.action,
    this.onSecondaryTapDown,
    this.expand = false,
  });

  final Widget child;

  /// Defaults to the card padding of the current density.
  final EdgeInsetsGeometry? padding;

  /// Right-click (context menu) on the whole card.
  final GestureTapDownCallback? onSecondaryTapDown;

  /// Fills the height it is given (cards in one grid row share a height).
  final bool expand;
  final VoidCallback? onTap;
  final String? title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final m = DensityMetrics.of(context);
    final body = Padding(
      padding: padding ?? EdgeInsets.all(m.cardPad),
      child: title == null
          ? child
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    ?action,
                  ],
                ),
                SizedBox(height: m.gutter == 12 ? 8 : 12),
                if (expand) Expanded(child: child) else child,
              ],
            ),
    );
    final card = Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: DesktopTokens.br,
        side: BorderSide(color: DesktopTokens.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? body
          : InkWell(
              onTap: onTap,
              mouseCursor: SystemMouseCursors.click,
              splashFactory: NoSplash.splashFactory,
              hoverColor: DesktopTokens.hoverOf(context),
              child: body,
            ),
    );
    if (onSecondaryTapDown == null) return card;
    return GestureDetector(onSecondaryTapDown: onSecondaryTapDown, child: card);
  }
}

/// Metric card: label, big value, optional note. Uses real data only.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color,
    this.note,
    this.onTap,
    this.expand = false,
    this.onSecondaryTapDown,
  });

  final bool expand;
  final GestureTapDownCallback? onSecondaryTapDown;
  final String label;
  final String value;
  final IconData? icon;
  final Color? color;
  final String? note;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.primary;
    final compact = DesktopDensity.compactOf(context);
    final box = compact ? 32.0 : 40.0;
    return DesktopCard(
      onTap: onTap,
      expand: expand,
      onSecondaryTapDown: onSecondaryTapDown,
      child: Row(
        children: [
          if (icon != null) ...[
            Container(
              width: box,
              height: box,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.1),
                borderRadius: DesktopTokens.br,
              ),
              child: Icon(icon, color: tint, size: compact ? 18 : 22),
            ),
            const SizedBox(width: DesktopTokens.s3),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: DesktopTokens.mutedOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value,
                    maxLines: 1,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: compact ? 17 : 20,
                    ),
                  ),
                ),
                if (note != null)
                  Text(
                    note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum ChipTone { neutral, success, warning, danger, info }

/// Compact status pill with a text label (never colour alone).
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.tone = ChipTone.neutral,
    this.icon,
  });

  final String label;
  final ChipTone tone;
  final IconData? icon;

  static Color colorFor(BuildContext context, ChipTone tone) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (tone) {
      ChipTone.success =>
        dark ? const Color(0xFF6FC3B8) : const Color(0xFF0F766E),
      ChipTone.warning =>
        dark ? const Color(0xFFFBBF24) : const Color(0xFF92400E),
      ChipTone.danger => dark ? cs.error : const Color(0xFFB91C1C),
      ChipTone.info => dark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
      ChipTone.neutral => cs.onSurfaceVariant,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = colorFor(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: c.withValues(alpha: 0.45)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: c),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: c,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Empty list or page with one primary action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(DesktopTokens.s6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: DesktopTokens.mutedOf(context)),
              const SizedBox(height: DesktopTokens.s3),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
              if (message != null) ...[
                const SizedBox(height: DesktopTokens.s1),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: DesktopTokens.mutedOf(context),
                  ),
                ),
              ],
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: DesktopTokens.s4),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Error with a retry button; never raw exception text.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return EmptyState(
      icon: Icons.error_outline_rounded,
      title: message,
      actionLabel: onRetry == null ? null : l.retry,
      onAction: onRetry,
    );
  }
}

/// Grey placeholder blocks while a page loads.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.rows = 6, this.height = 16});
  final int rows;
  final double height;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.surfaceContainerHighest;
    // UX-3: never overflows a short window (the rows past the bottom are
    // simply cut off).
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(DesktopTokens.s6),
          child: Column(
            key: const ValueKey('skeleton'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < widget.rows; i++)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  height: widget.height,
                  width: i.isEven ? double.infinity : 240,
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One-line notice (UX-3): always says what it means and offers what to do.
/// Renders nothing when [message] is empty, so a banner is never blank.
class NoticeBar extends StatelessWidget {
  const NoticeBar({
    super.key,
    required this.message,
    this.icon = Icons.info_outline,
    this.tone = ChipTone.info,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
    this.dismissTooltip,
  });

  final String message;
  final IconData icon;
  final ChipTone tone;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;
  final String? dismissTooltip;

  @override
  Widget build(BuildContext context) {
    if (message.trim().isEmpty) return const SizedBox.shrink();
    final c = StatusChip.colorFor(context, tone);
    final cs = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: Color.alphaBlend(c.withValues(alpha: 0.07), cs.surface),
        borderRadius: DesktopTokens.br,
        border: Border.all(color: c.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: c),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: cs.onSurface, fontSize: 13),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          if (onDismiss != null)
            IconButton(
              tooltip: dismissTooltip,
              iconSize: 18,
              onPressed: onDismiss,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }
}
