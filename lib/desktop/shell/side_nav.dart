import 'package:flutter/material.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../desktop_tokens.dart';
import '../widgets/page_header.dart';
import 'nav_model.dart';

/// Start-side navigation (right in Arabic): labelled sections, the current
/// destination highlighted, collapsible to icons.
class SideNav extends StatelessWidget {
  const SideNav({
    super.key,
    required this.sections,
    required this.currentId,
    required this.collapsed,
    required this.onSelect,
    required this.onToggle,
    this.footer,
    this.header,
  });

  final List<NavSection> sections;
  final String? currentId;
  final bool collapsed;
  final ValueChanged<NavEntry> onSelect;
  final VoidCallback onToggle;
  final Widget? footer;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final width = collapsed
        ? DesktopTokens.sideNavCollapsed
        : DesktopTokens.sideNavWide;
    return AnimatedContainer(
      key: const ValueKey('side_nav'),
      duration: const Duration(milliseconds: 160),
      width: width,
      decoration: BoxDecoration(
        color: cs.surface,
        border: BorderDirectional(
          end: BorderSide(color: DesktopTokens.borderOf(context)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: DesktopTokens.topBar,
            child: Row(
              children: [
                const SizedBox(width: 12),
                IconButton(
                  key: const ValueKey('side_nav_toggle'),
                  tooltip: withShortcut(
                    collapsed ? l.navExpand : l.navCollapse,
                    'Ctrl+B',
                  ),
                  onPressed: onToggle,
                  icon: Icon(
                    collapsed ? Icons.menu_rounded : Icons.menu_open_rounded,
                  ),
                ),
                if (!collapsed && header != null) Expanded(child: header!),
              ],
            ),
          ),
          Expanded(
            child: Scrollbar(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 4),
                children: [
                  for (final s in sections) ...[
                    if (s.label != null)
                      collapsed
                          ? const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 6,
                              ),
                              child: Divider(height: 1),
                            )
                          : Padding(
                              padding: const EdgeInsetsDirectional.fromSTEB(
                                20,
                                14,
                                16,
                                4,
                              ),
                              child: Text(
                                s.label!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: DesktopTokens.mutedOf(context),
                                ),
                              ),
                            ),
                    for (final e in s.entries)
                      _NavItem(
                        entry: e,
                        selected: e.id == currentId,
                        collapsed: collapsed,
                        onTap: () => onSelect(e),
                      ),
                  ],
                ],
              ),
            ),
          ),
          if (footer != null) ...[const Divider(height: 1), footer!],
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.entry,
    required this.selected,
    required this.collapsed,
    required this.onTap,
  });

  final NavEntry entry;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = selected ? cs.primary : cs.onSurface;
    final item = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      child: Material(
        color: selected
            ? DesktopTokens.selectedOf(context)
            : Colors.transparent,
        borderRadius: DesktopTokens.br,
        child: InkWell(
          key: ValueKey('nav_${entry.id}'),
          borderRadius: DesktopTokens.br,
          hoverColor: DesktopTokens.hoverOf(context),
          onTap: onTap,
          child: SizedBox(
            height: 38,
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                if (!collapsed) const SizedBox(width: 12),
                Icon(entry.icon, size: 20, color: fg),
                if (!collapsed) ...[
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      entry.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        color: fg,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return Semantics(
      selected: selected,
      button: true,
      label: entry.label,
      child: Tooltip(
        message: withShortcut(entry.label, entry.keys),
        waitDuration: Duration(milliseconds: collapsed ? 200 : 900),
        preferBelow: false,
        child: item,
      ),
    );
  }
}
