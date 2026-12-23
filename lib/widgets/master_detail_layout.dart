import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../desktop/desktop_density.dart';
import 'responsive.dart';

/// UX-1 D-02: list on the start side, the selected item's detail beside it,
/// when the available width allows. Below [Breakpoints.masterDetail] only
/// [master] is shown and the caller pushes the detail as a route (phones and
/// portrait small tablets keep their current behaviour).
class MasterDetailLayout extends StatelessWidget {
  final Widget Function(BuildContext context, bool twoPane) masterBuilder;

  /// Detail of the selected item; null shows [placeholder].
  final Widget? detail;
  final Widget placeholder;

  const MasterDetailLayout({
    super.key,
    required this.masterBuilder,
    required this.detail,
    required this.placeholder,
    this.onClose,
    this.closeTooltip,
  });

  /// Closes the detail (UX-3): a slim bar with a close button above the
  /// pane, and Esc while focus is inside it. Leave null when the detail
  /// has its own close action.
  final VoidCallback? onClose;
  final String? closeTooltip;

  static const double listWidth = 380;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoPane = constraints.maxWidth >= Breakpoints.masterDetail;
        if (!twoPane) return masterBuilder(context, false);
        // UX-3: on small desktop windows the list takes the full width
        // until something is selected (no empty "select an item" pane).
        // The list keeps the same place in the tree either way, so its
        // search field and scroll position survive the switch.
        final listOnly = detail == null && DesktopDensity.compactOf(context);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: listOnly
                  ? constraints.maxWidth
                  : detail == null
                  ? constraints.maxWidth - 282
                  : listWidth,
              child: masterBuilder(context, true),
            ),
            if (!listOnly) ...[
              const VerticalDivider(width: 1),
              Expanded(
                child: KeyedSubtree(
                  key: const ValueKey('master_detail_pane'),
                  child: detail == null || onClose == null
                      ? (detail ?? placeholder)
                      : CallbackShortcuts(
                          bindings: {
                            const SingleActivator(LogicalKeyboardKey.escape):
                                onClose!,
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                height: 36,
                                alignment: AlignmentDirectional.centerEnd,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                                    ),
                                  ),
                                ),
                                child: IconButton(
                                  key: const ValueKey('master_detail_close'),
                                  tooltip: closeTooltip == null
                                      ? 'Esc'
                                      : '$closeTooltip (Esc)',
                                  iconSize: 18,
                                  onPressed: onClose,
                                  icon: const Icon(Icons.close_rounded),
                                ),
                              ),
                              Expanded(child: detail!),
                            ],
                          ),
                        ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
