import 'dart:async';

import 'package:flutter/material.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../desktop_tokens.dart';

/// Small desktop notification at the bottom start corner (bottom right in
/// Arabic). One at a time; an optional undo action for safe UI actions only.
class DesktopToast {
  DesktopToast._();

  static OverlayEntry? _entry;
  static Timer? _timer;

  static void hide() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }

  static void show(
    BuildContext context,
    String message, {
    bool error = false,
    VoidCallback? onUndo,
    Duration duration = const Duration(seconds: 4),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    hide();
    final l = AppLocalizations.of(context);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return PositionedDirectional(
          start: DesktopTokens.s6,
          bottom: DesktopTokens.s6,
          child: SafeArea(
            child: Material(
              key: const ValueKey('desktop_toast'),
              color: error ? cs.errorContainer : cs.inverseSurface,
              borderRadius: DesktopTokens.br,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420, minHeight: 44),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 8, 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        error
                            ? Icons.error_outline_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 18,
                        color: error
                            ? cs.onErrorContainer
                            : cs.onInverseSurface,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          message,
                          style: TextStyle(
                            color: error
                                ? cs.onErrorContainer
                                : cs.onInverseSurface,
                          ),
                        ),
                      ),
                      if (onUndo != null) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () {
                            hide();
                            onUndo();
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: error
                                ? cs.onErrorContainer
                                : cs.inversePrimary,
                          ),
                          child: Text(l.undo),
                        ),
                      ],
                      IconButton(
                        tooltip: l.close,
                        iconSize: 16,
                        visualDensity: VisualDensity.compact,
                        color: error
                            ? cs.onErrorContainer
                            : cs.onInverseSurface,
                        onPressed: hide,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(duration, () {
      if (identical(_entry, entry)) hide();
    });
  }
}
