import 'package:flutter/material.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../localization/report_strings.dart';
import '../widgets/page_header.dart';
import '../widgets/panels.dart';

/// Every keyboard shortcut, grouped (F1 or Ctrl+/).
List<(String, List<(String, String)>)> shortcutGroups(AppLocalizations l) => [
  (
    l.keysGeneral,
    [
      ('Ctrl+K', l.keyPalette),
      ('Ctrl+N', l.keyNewMenu),
      ('F2', l.createInvoice),
      ('F4', l.posQuickSale),
      ('Ctrl+F', l.search),
      ('Ctrl+R', l.rptCenter),
      ('Ctrl+Alt+C', l.calculator),
      ('Ctrl+= / Ctrl+-', l.keyZoomIn),
      ('Ctrl+0', l.keyZoomReset),
      ('Ctrl+1 … Ctrl+5', l.keySections),
      ('Ctrl+B', l.keyToggleSidebar),
      ('Ctrl+Tab', l.keyNextTab),
      ('Ctrl+W', l.tabClose),
      ('F5', l.desktopReload),
      ('Esc', l.keyBack),
      ('F1 / Ctrl+/', l.helpCenter),
    ],
  ),
  (
    l.keysEditor,
    [
      ('Ctrl+S', l.keySaveDoc),
      ('Ctrl+P', l.print),
      ('Tab / Enter', l.keyNextCell),
      ('Insert', l.keyAddLine),
      ('Ctrl+Shift+Delete', l.keyRemoveLine),
      ('Esc', l.keyBack),
    ],
  ),
  (
    l.keysCashier,
    [
      ('Num + / Num -', l.keyQtyPlusMinus),
      ('F4', l.keyCustomer),
      ('F8', l.keyReceived),
      ('F9', l.keyCompleteSale),
      ('Esc', l.keyBack),
    ],
  ),
  (
    l.keysLists,
    [
      ('↑ ↓', l.desktopNext),
      ('Enter', l.keyOpenRow),
      ('Shift+F10', l.keyRowMenu),
      ('Space', l.keySelectRow),
      ('Ctrl+A', l.keySelectAll),
      ('Ctrl+C', l.keyCopyRows),
    ],
  ),
];

Future<void> showShortcutSheet(BuildContext context) {
  final l = AppLocalizations.of(context);
  return showDialog<void>(
    context: context,
    builder: (ctx) => DesktopDialog(
      key: const ValueKey('shortcut_sheet'),
      title: l.desktopKeys,
      icon: Icons.keyboard_outlined,
      width: 720,
      actions: [
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx),
          child: Text(l.close),
        ),
      ],
      child: LayoutBuilder(
        builder: (ctx, box) {
          final groups = shortcutGroups(l);
          final two = box.maxWidth >= 560;
          Widget group((String, List<(String, String)>) g) => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.$1, style: Theme.of(ctx).textTheme.titleSmall),
                const SizedBox(height: 6),
                for (final (keys, what) in g.$2)
                  if (what.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Expanded(child: Text(what)),
                          const SizedBox(width: 8),
                          ShortcutHint(keys),
                        ],
                      ),
                    ),
              ],
            ),
          );
          if (!two) return Column(children: [for (final g in groups) group(g)]);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: group(groups[0])),
              const SizedBox(width: 24),
              Expanded(
                child: Column(
                  children: [for (final g in groups.skip(1)) group(g)],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
