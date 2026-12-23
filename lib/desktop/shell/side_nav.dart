import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../desktop_density.dart';
import '../desktop_tokens.dart';
import '../widgets/page_header.dart';
import 'nav_model.dart';

/// Remembered sidebar layout: expanded width and folded sections (UX-3).
abstract final class SideNavPrefs {
  static const _widthKey = 'desktop_sidebar_width';
  static const _foldedKey = 'desktop_sidebar_folded';
  static const minWidth = 200.0;
  static const maxWidth = 320.0;
  static const railWidth = 56.0;

  static final width = ValueNotifier<double>(DesktopTokens.sideNavWide);
  static final folded = ValueNotifier<Set<String>>({});
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final w = p.getDouble(_widthKey);
      if (w != null) width.value = w.clamp(minWidth, maxWidth);
      folded.value = {...?p.getStringList(_foldedKey)};
    } catch (_) {
      // Defaults.
    }
  }

  static void setWidth(double w) =>
      width.value = w.clamp(minWidth, maxWidth).roundToDouble();

  static Future<void> saveWidth() async {
    try {
      await (await SharedPreferences.getInstance()).setDouble(
        _widthKey,
        width.value,
      );
    } catch (_) {
      // Not remembered this time.
    }
  }

  static Future<void> toggleFold(String id) async {
    final next = {...folded.value};
    if (!next.remove(id)) next.add(id);
    folded.value = next;
    try {
      await (await SharedPreferences.getInstance()).setStringList(
        _foldedKey,
        next.toList(),
      );
    } catch (_) {
      // Not remembered this time.
    }
  }
}

/// Start-side navigation (right in Arabic). Expanded: labelled, foldable
/// sections in a scrolling list with the footer pinned. Rail: icons with
/// tooltips and a hover flyout per section. Animated between the two.
class SideNav extends StatefulWidget {
  const SideNav({
    super.key,
    required this.sections,
    required this.currentId,
    required this.collapsed,
    required this.onSelect,
    required this.onToggle,
    this.onAuto,
    this.footer,
    this.header,
  });

  final List<NavSection> sections;
  final String? currentId;
  final bool collapsed;
  final ValueChanged<NavEntry> onSelect;
  final VoidCallback onToggle;

  /// Back to the automatic choice by window width (right-click menu).
  final VoidCallback? onAuto;
  final Widget? footer;
  final Widget? header;

  static const animation = Duration(milliseconds: 180);

  @override
  State<SideNav> createState() => _SideNavState();
}

class _SideNavState extends State<SideNav> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    SideNavPrefs.load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _headerMenu(Offset at) async {
    final l = AppLocalizations.of(context);
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final p = overlay.globalToLocal(at);
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(
        p & Size.zero,
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem(
          value: 0,
          child: Text(
            withShortcut(
              widget.collapsed ? l.navExpand : l.navCollapse,
              'Ctrl+B',
            ),
          ),
        ),
        if (widget.onAuto != null)
          PopupMenuItem(value: 1, child: Text(l.navAutoWidth)),
      ],
    );
    if (picked == 0) widget.onToggle();
    if (picked == 1) widget.onAuto?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final m = DensityMetrics.of(context);
    final collapsed = widget.collapsed;
    return ValueListenableBuilder<double>(
      valueListenable: SideNavPrefs.width,
      builder: (context, expandedWidth, _) {
        final width = collapsed ? SideNavPrefs.railWidth : expandedWidth;
        return AnimatedContainer(
          key: const ValueKey('side_nav'),
          duration: SideNav.animation,
          curve: Curves.easeOutCubic,
          width: width,
          decoration: BoxDecoration(
            color: cs.surface,
            border: BorderDirectional(
              end: BorderSide(color: DesktopTokens.borderOf(context)),
            ),
          ),
          // The content is laid out at the target width and clipped while
          // the container animates, so nothing overflows mid-animation.
          child: ClipRect(
            child: OverflowBox(
              alignment: AlignmentDirectional.centerStart,
              minWidth: width,
              maxWidth: width,
              child: Stack(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      GestureDetector(
                        key: const ValueKey('side_nav_header'),
                        onDoubleTap: widget.onToggle,
                        onSecondaryTapUp: (d) => _headerMenu(d.globalPosition),
                        child: SizedBox(
                          height: m.topBar,
                          child: Row(
                            children: [
                              SizedBox(width: collapsed ? 8 : 8),
                              IconButton(
                                key: const ValueKey('side_nav_toggle'),
                                tooltip: withShortcut(
                                  collapsed ? l.navExpand : l.navCollapse,
                                  'Ctrl+B',
                                ),
                                onPressed: widget.onToggle,
                                icon: Icon(
                                  collapsed
                                      ? Icons.menu_rounded
                                      : Icons.menu_open_rounded,
                                ),
                              ),
                              if (!collapsed && widget.header != null)
                                Expanded(child: widget.header!),
                            ],
                          ),
                        ),
                      ),
                      Divider(
                        height: 1,
                        color: DesktopTokens.borderOf(context),
                      ),
                      Expanded(
                        // Keep the scrollbar clear of the resize grip on the
                        // same edge.
                        child: Padding(
                          padding: EdgeInsetsDirectional.only(
                            end: collapsed ? 0 : 6,
                          ),
                          child: FocusTraversalGroup(
                            child: Shortcuts(
                              shortcuts: const {
                                SingleActivator(LogicalKeyboardKey.arrowDown):
                                    NextFocusIntent(),
                                SingleActivator(LogicalKeyboardKey.arrowUp):
                                    PreviousFocusIntent(),
                              },
                              child: ValueListenableBuilder<Set<String>>(
                                valueListenable: SideNavPrefs.folded,
                                builder: (context, folded, _) => Scrollbar(
                                  controller: _scroll,
                                  thumbVisibility: true,
                                  child: ListView(
                                    key: const ValueKey('side_nav_list'),
                                    controller: _scroll,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    children: [
                                      for (final s in widget.sections)
                                        if (collapsed)
                                          _RailSection(
                                            section: s,
                                            currentId: widget.currentId,
                                            onSelect: widget.onSelect,
                                          )
                                        else ...[
                                          if (s.label != null)
                                            _SectionHeader(
                                              section: s,
                                              folded: folded.contains(s.id),
                                              holdsCurrent: s.entries.any(
                                                (e) => e.id == widget.currentId,
                                              ),
                                            ),
                                          if (s.label == null ||
                                              !folded.contains(s.id))
                                            for (final e in s.entries)
                                              _NavItem(
                                                entry: e,
                                                selected:
                                                    e.id == widget.currentId,
                                                collapsed: false,
                                                onTap: () => widget.onSelect(e),
                                              ),
                                        ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (widget.footer != null) ...[
                        Divider(
                          height: 1,
                          color: DesktopTokens.borderOf(context),
                        ),
                        widget.footer!,
                      ],
                    ],
                  ),
                  if (!collapsed)
                    PositionedDirectional(
                      end: 0,
                      top: 0,
                      bottom: 0,
                      width: 6,
                      child: _ResizeHandle(),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Drag the end edge to resize the expanded sidebar (200-320 px).
class _ResizeHandle extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return MouseRegion(
      key: const ValueKey('side_nav_resize'),
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: (d) => SideNavPrefs.setWidth(
          SideNavPrefs.width.value + (rtl ? -d.delta.dx : d.delta.dx),
        ),
        onHorizontalDragEnd: (_) => SideNavPrefs.saveWidth(),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.section,
    required this.folded,
    required this.holdsCurrent,
  });

  final NavSection section;
  final bool folded;
  final bool holdsCurrent;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = DesktopTokens.mutedOf(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 8, 0),
      child: Semantics(
        button: true,
        expanded: !folded,
        label: section.label,
        child: InkWell(
          key: ValueKey('nav_section_${section.id}'),
          borderRadius: BorderRadius.circular(6),
          mouseCursor: SystemMouseCursors.click,
          splashFactory: NoSplash.splashFactory,
          onTap: () => SideNavPrefs.toggleFold(section.id),
          child: Tooltip(
            message: folded ? l.navShowSection : l.navHideSection,
            child: SizedBox(
              height: 26,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      section.label!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: muted,
                      ),
                    ),
                  ),
                  if (folded && holdsCurrent)
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsetsDirectional.only(end: 6),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                  Icon(
                    folded
                        ? Icons.keyboard_arrow_left_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: muted,
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rail mode: a section's icons; hovering opens a flyout with the section's
/// labelled items.
class _RailSection extends StatefulWidget {
  const _RailSection({
    required this.section,
    required this.currentId,
    required this.onSelect,
  });

  final NavSection section;
  final String? currentId;
  final ValueChanged<NavEntry> onSelect;

  @override
  State<_RailSection> createState() => _RailSectionState();
}

class _RailSectionState extends State<_RailSection> {
  final _menu = MenuController();
  Timer? _timer;
  bool _overGroup = false;
  bool _overMenu = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _update() {
    _timer?.cancel();
    if (_overGroup && !_menu.isOpen) {
      _timer = Timer(const Duration(milliseconds: 450), () {
        if (mounted && _overGroup && !_menu.isOpen) _menu.open();
      });
    } else if (!_overGroup && !_overMenu && _menu.isOpen) {
      _timer = Timer(const Duration(milliseconds: 250), () {
        if (mounted && !_overGroup && !_overMenu) _menu.close();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.section;
    final items = [
      for (final e in s.entries)
        _NavItem(
          entry: e,
          selected: e.id == widget.currentId,
          collapsed: true,
          onTap: () {
            _menu.close();
            widget.onSelect(e);
          },
        ),
    ];
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: Offset.zero,
      // Opens beside the rail, towards the content (left in Arabic).
      style: const MenuStyle(alignment: AlignmentDirectional.topEnd),
      menuChildren: [
        MouseRegion(
          onEnter: (_) {
            _overMenu = true;
            _update();
          },
          onExit: (_) {
            _overMenu = false;
            _update();
          },
          child: Column(
            key: ValueKey('nav_flyout_${s.id}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (s.label != null)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 2),
                  child: Text(
                    s.label!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: DesktopTokens.mutedOf(context),
                    ),
                  ),
                ),
              for (final e in s.entries)
                MenuItemButton(
                  key: ValueKey('nav_flyout_item_${e.id}'),
                  leadingIcon: Icon(e.icon, size: 18),
                  trailingIcon: e.keys == null ? null : ShortcutHint(e.keys!),
                  onPressed: () => widget.onSelect(e),
                  child: Text(
                    e.label,
                    style: TextStyle(
                      fontWeight: e.id == widget.currentId
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
      // Right-click opens the same flyout (the sidebar's context menu).
      child: GestureDetector(
        onSecondaryTapUp: (_) => _menu.open(),
        child: MouseRegion(
          onEnter: (_) {
            _overGroup = true;
            _update();
          },
          onExit: (_) {
            _overGroup = false;
            _update();
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (s.label != null)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Divider(height: 1),
                ),
              ...items,
            ],
          ),
        ),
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
    final m = DensityMetrics.of(context);
    final fg = selected ? cs.primary : cs.onSurface;
    final item = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: Material(
        color: selected
            ? DesktopTokens.selectedOf(context)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          key: ValueKey('nav_${entry.id}'),
          borderRadius: BorderRadius.circular(6),
          mouseCursor: SystemMouseCursors.click,
          splashFactory: NoSplash.splashFactory,
          hoverColor: DesktopTokens.hoverOf(context),
          focusColor: cs.primary.withValues(alpha: 0.14),
          onTap: onTap,
          child: SizedBox(
            height: m.navItem,
            child: Row(
              mainAxisAlignment: collapsed
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                if (selected && !collapsed)
                  Container(
                    width: 3,
                    height: m.navItem - 12,
                    decoration: BoxDecoration(
                      color: cs.primary,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                if (!collapsed) SizedBox(width: selected ? 7 : 10),
                Icon(entry.icon, size: 19, color: fg),
                if (!collapsed) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      entry.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: fg,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (entry.keys != null && entry.keys!.length <= 6)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: Text(
                        entry.keys!,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 11,
                          color: DesktopTokens.mutedOf(context),
                        ),
                      ),
                    ),
                  const SizedBox(width: 4),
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
        waitDuration: Duration(milliseconds: collapsed ? 300 : 900),
        preferBelow: false,
        child: item,
      ),
    );
  }
}
