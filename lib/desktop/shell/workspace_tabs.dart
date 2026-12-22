import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../desktop_tokens.dart';
import '../widgets/page_header.dart';
import 'desktop_shell.dart';

/// One open document tab: its own navigator, so several documents can be
/// open at once next to the main workspace.
class WorkspaceTab {
  WorkspaceTab({
    required this.kind,
    required this.title,
    required this.icon,
    required this.screen,
  });

  /// New-document kind (invoice, purchase…), remembered across runs.
  final String kind;
  final String title;
  final IconData icon;
  final Widget screen;
  final navKey = GlobalKey<NavigatorState>();
  final observer = ContentDepthObserver();
  final dirty = ValueNotifier<bool>(false);
  final key = UniqueKey();

  void dispose() {
    observer.dispose();
    dirty.dispose();
  }
}

/// Lets an editor inside a tab mark it as having unsaved changes.
class WorkspaceTabScope extends InheritedWidget {
  const WorkspaceTabScope({super.key, required this.tab, required super.child});
  final WorkspaceTab tab;

  static void markDirty(BuildContext context) {
    final s = context.getInheritedWidgetOfExactType<WorkspaceTabScope>();
    if (s != null && !s.tab.dirty.value) s.tab.dirty.value = true;
  }

  @override
  bool updateShouldNotify(WorkspaceTabScope old) => old.tab != tab;
}

/// The navigator of one tab: a blank root under the document, so the tab
/// closes itself when the document window is closed (saved or cancelled).
class TabNavigator extends StatelessWidget {
  const TabNavigator({super.key, required this.tab});
  final WorkspaceTab tab;

  @override
  Widget build(BuildContext context) => WorkspaceTabScope(
    tab: tab,
    child: HeroControllerScope.none(
      child: Navigator(
        key: tab.navKey,
        observers: [tab.observer],
        onGenerateInitialRoutes: (_, _) => [
          PageRouteBuilder<void>(
            transitionDuration: Duration.zero,
            pageBuilder: (_, _, _) =>
                const ColoredBox(color: Colors.transparent),
          ),
          MaterialPageRoute<void>(builder: (_) => tab.screen),
        ],
      ),
    ),
  );
}

/// Tab strip under the top bar: the main workspace first, then every open
/// document with an unsaved-changes dot and a close button.
class WorkspaceTabBar extends StatelessWidget {
  const WorkspaceTabBar({
    super.key,
    required this.tabs,
    required this.current,
    required this.onSelect,
    required this.onClose,
  });

  final List<WorkspaceTab> tabs;

  /// 0 = main workspace, i + 1 = tabs[i].
  final int current;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onClose;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    Widget chip(int index, IconData icon, String title, {WorkspaceTab? tab}) {
      final selected = index == current;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 4),
        child: Material(
          color: selected ? cs.surface : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            side: selected
                ? BorderSide(color: DesktopTokens.borderOf(context))
                : BorderSide.none,
          ),
          child: InkWell(
            key: ValueKey('workspace_tab_$index'),
            onTap: () => onSelect(index),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220, minHeight: 34),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16, color: selected ? cs.primary : null),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    if (tab != null) ...[
                      ValueListenableBuilder<bool>(
                        valueListenable: tab.dirty,
                        builder: (_, dirty, _) => dirty
                            ? Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  start: 6,
                                ),
                                child: Tooltip(
                                  message: l.tabUnsaved,
                                  child: Container(
                                    key: ValueKey('workspace_tab_dirty_$index'),
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: cs.primary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox(width: 6),
                      ),
                      IconButton(
                        key: ValueKey('workspace_tab_close_$index'),
                        tooltip: withShortcut(l.tabClose, 'Ctrl+W'),
                        iconSize: 16,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => onClose(index),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ] else
                      const SizedBox(width: 8),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      key: const ValueKey('workspace_tab_bar'),
      height: 40,
      padding: const EdgeInsetsDirectional.only(start: 8, top: 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(color: DesktopTokens.borderOf(context)),
        ),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          chip(0, Icons.space_dashboard_outlined, l.tabWorkspace),
          for (final (i, t) in tabs.indexed)
            chip(i + 1, t.icon, t.title, tab: t),
        ],
      ),
    );
  }
}

/// The list of open tabs (kinds only, never unsaved content).
class WorkspaceTabsStore {
  WorkspaceTabsStore._();
  static const _key = 'desktop_open_tabs';

  static Future<List<String>> load() async {
    try {
      return (await SharedPreferences.getInstance()).getStringList(_key) ??
          const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> save(List<WorkspaceTab> tabs) async {
    try {
      await (await SharedPreferences.getInstance()).setStringList(_key, [
        for (final t in tabs) t.kind,
      ]);
    } catch (_) {
      // Not remembered this time.
    }
  }
}
