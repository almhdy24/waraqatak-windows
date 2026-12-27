import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../screens/notifications_inbox_screen.dart';
import '../../services/access/session_manager.dart';
import '../../services/app_ops_service.dart';
import '../../widgets/new_document_sheet.dart';
import '../../widgets/pro_upgrade_sheet.dart';
import '../desktop_density.dart';
import '../desktop_tokens.dart';
import '../widgets/blocks.dart';
import '../widgets/page_header.dart';
import '../features/backup_now.dart';
import '../features/calculator.dart';
import '../features/palette_search.dart';
import 'command_palette.dart';
import 'nav_model.dart';
import 'shortcut_sheet.dart';
import 'side_nav.dart';
import 'status_popovers.dart';

/// Counts the windows open in the content area.
class ContentDepthObserver extends NavigatorObserver with ChangeNotifier {
  int depth = 0;
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _set(int d) {
    depth = d < 0 ? 0 : d;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(depth + 1);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(depth - 1);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(depth - 1);
}

class _PagesScope extends InheritedWidget {
  const _PagesScope({required this.pages, required super.child});
  final Widget pages;

  @override
  bool updateShouldNotify(_PagesScope old) => !identical(old.pages, pages);
}

class _PagesHost extends StatelessWidget {
  const _PagesHost();
  @override
  Widget build(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PagesScope>()!.pages;
}

/// The content area's own navigator: the main tabs are its first page and
/// every window opened from them is pushed on top, beside the sidebar.
class ContentNavigator extends StatelessWidget {
  const ContentNavigator({
    super.key,
    required this.navigatorKey,
    required this.observer,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final NavigatorObserver observer;
  final Widget child;

  @override
  Widget build(BuildContext context) => _PagesScope(
    pages: child,
    child: HeroControllerScope.none(
      child: Navigator(
        key: navigatorKey,
        observers: [observer],
        onGenerateRoute: (settings) => PageRouteBuilder<void>(
          settings: settings,
          transitionDuration: Duration.zero,
          pageBuilder: (_, _, _) => const _PagesHost(),
        ),
      ),
    ),
  );
}

/// Sidebar + top bar + content. Kept under its old name so the shell and
/// tests keep one entry point.
class DesktopNavigation extends StatefulWidget {
  const DesktopNavigation({
    super.key,
    required this.index,
    required this.onSelect,
    required this.pages,
    this.onSale,
    this.onInvoice,
    this.onOpen,
    this.onEntry,
    this.onFind,
    this.currentId,
    this.shiftOpen = false,
    this.onNewDocument,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final Widget pages;
  final VoidCallback? onSale;
  final VoidCallback? onInvoice;
  final Future<void> Function(Widget)? onOpen;
  final Future<void> Function(NavEntry)? onEntry;
  final VoidCallback? onFind;
  final String? currentId;
  final bool shiftOpen;

  /// Opens a new document (in its own workspace tab).
  final Future<void> Function(NewDocChoice choice, Widget screen)?
  onNewDocument;

  static const _prefKey = 'desktop_sidebar_collapsed';

  /// Null until the user chooses; then remembered across runs.
  static final collapsed = ValueNotifier<bool?>(null);
  static bool _loaded = false;
  static bool _lastEffective = false;

  static Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(_prefKey)) {
        collapsed.value = prefs.getBool(_prefKey);
      }
    } catch (_) {
      // Keep the automatic choice.
    }
  }

  static Future<void> toggleCollapsed() async {
    collapsed.value = !_lastEffective;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, collapsed.value!);
    } catch (_) {
      // Not remembered this time.
    }
  }

  /// Back to the automatic rail below 1100 px (forgets the pinned state).
  static Future<void> resetAuto() async {
    collapsed.value = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKey);
    } catch (_) {
      // Not remembered this time.
    }
  }

  static Future<void> showShortcuts(BuildContext context) =>
      showShortcutSheet(context);

  @override
  State<DesktopNavigation> createState() => DesktopNavigationState();
}

class DesktopNavigationState extends State<DesktopNavigation> {
  final _newMenu = MenuController();

  @override
  void initState() {
    super.initState();
    DesktopNavigation._load();
  }

  static const _tabIds = [
    'home',
    'documents',
    'customers',
    'products',
    'settings',
  ];

  Future<void> _open(Widget screen) async => widget.onOpen?.call(screen);

  Future<void> _newDoc(NewDocChoice c, Widget screen) async {
    final tab = widget.onNewDocument;
    if (tab != null) return tab(c, screen);
    return _open(screen);
  }

  Future<void> _entry(NavEntry e) async {
    if (widget.onEntry != null) return widget.onEntry!(e);
    if (e.tab != null) {
      widget.onSelect(e.tab!);
      return;
    }
    final open = widget.onOpen;
    if (open == null) return;
    if (e.pro != null) {
      return NewDocumentSheet.openGated(
        context,
        e.pro!,
        () => open(e.screen!()),
      );
    }
    return open(e.screen!());
  }

  /// Closes the New menu; true when it was open.
  bool closeMenus() {
    if (!_newMenu.isOpen) return false;
    _newMenu.close();
    return true;
  }

  void openNewMenu() {
    if (_newMenu.isOpen) {
      _newMenu.close();
    } else if (NewDocumentSheet.canCreateAny) {
      _newMenu.open();
    }
  }

  Future<void> openPalette() async {
    final l = AppLocalizations.of(context);
    final items = <PaletteItem>[
      for (final c in NewDocumentSheet.choices(context))
        PaletteItem(
          icon: c.icon,
          title: c.title,
          group: l.paletteGroupCreate,
          keys: c.keys,
          run: () => NewDocumentSheet.openChoice(
            context,
            c,
            (screen) => _newDoc(c, screen),
          ),
        ),
      for (final s in buildNavSections(l))
        for (final e in s.entries)
          PaletteItem(
            icon: e.icon,
            title: e.label,
            subtitle: s.label,
            group: l.paletteGroupGo,
            keys: e.keys,
            run: () => _entry(e),
          ),
      for (final (tab, label) in [
        (ShellTab.documents, l.documents),
        (ShellTab.customers, l.customers),
        (ShellTab.products, l.products),
      ])
        PaletteItem(
          icon: Icons.manage_search_rounded,
          title: l.paletteSearchIn(label),
          group: l.paletteGroupSearch,
          keys: 'Ctrl+F',
          run: () {
            widget.onSelect(tab);
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => widget.onFind?.call(),
            );
          },
        ),
      PaletteItem(
        icon: Icons.calculate_outlined,
        title: l.calculator,
        group: l.paletteGroupGo,
        keys: 'Ctrl+Alt+C',
        run: () => showCalculator(context),
      ),
      if (BackupNow.available)
        PaletteItem(
          icon: Icons.backup_outlined,
          title: l.backupNow,
          group: l.paletteGroupGo,
          run: () => BackupNow.run(
            context,
            openSettings: () => widget.onSelect(ShellTab.settings),
          ),
        ),
      PaletteItem(
        icon: Icons.keyboard_outlined,
        title: l.desktopKeys,
        group: l.paletteGroupGo,
        keys: 'F1',
        run: () => showShortcutSheet(context),
      ),
    ];
    final open = widget.onOpen;
    await showCommandPalette(
      context,
      items: items,
      search: open == null ? null : dataSearch(context, open),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final cls = DesktopTokens.classFor(width);
    return ValueListenableBuilder<bool?>(
      valueListenable: DesktopNavigation.collapsed,
      builder: (context, chosen, _) {
        final collapsed = chosen ?? cls == WindowClass.compact;
        DesktopNavigation._lastEffective = collapsed;
        return Scaffold(
          body: Row(
            children: [
              SideNav(
                sections: buildNavSections(l),
                currentId: widget.currentId ?? _tabIds[widget.index],
                collapsed: collapsed,
                onSelect: _entry,
                onToggle: DesktopNavigation.toggleCollapsed,
                onAuto: DesktopNavigation.resetAuto,
                footer: BackupFooter(
                  collapsed: collapsed,
                  openSettings: () => widget.onSelect(ShellTab.settings),
                ),
                header: Text(
                  l.appTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    _topBar(context, l),
                    Expanded(
                      child: ContentWidth(maxWidth: 1600, child: widget.pages),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _topBar(BuildContext context, AppLocalizations l) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('top_bar'),
      height: DensityMetrics.of(context).topBar,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(
          bottom: BorderSide(color: DesktopTokens.borderOf(context)),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final w = box.maxWidth;
          // UX-3: labels with shortcut hints while they fit, icons with
          // tooltips when narrow. Nothing is clipped mid-word.
          final roomy = w >= 900;
          final tight = w < 640;
          final invoiceLabel = w >= 760;
          final saleLabel = w >= 860;
          final statusLabel = w >= 1040;
          final session = SessionManager.instance;
          final user = session.isMultiUserEnabled ? session.currentUser : null;
          return Row(
            children: [
              Flexible(
                flex: 3,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 360),
                  child: tight
                      ? IconButton(
                          tooltip: withShortcut(l.searchOrJump, 'Ctrl+K'),
                          onPressed: openPalette,
                          icon: const Icon(Icons.search_rounded),
                        )
                      : _SearchBox(onTap: openPalette),
                ),
              ),
              const SizedBox(width: 8),
              if (NewDocumentSheet.canCreateAny && widget.onOpen != null)
                _newButton(context, l, showHint: roomy, iconOnly: tight),
              if (widget.onInvoice != null) ...[
                const SizedBox(width: 4),
                invoiceLabel
                    ? Tooltip(
                        message: withShortcut(l.createInvoice, 'F2'),
                        child: TextButton.icon(
                          key: const ValueKey('top_new_invoice'),
                          onPressed: widget.onInvoice,
                          icon: const Icon(Icons.receipt_long),
                          label: _LabelWithKey(l.invoice, 'F2'),
                        ),
                      )
                    : IconButton(
                        key: const ValueKey('top_new_invoice'),
                        tooltip: withShortcut(l.createInvoice, 'F2'),
                        onPressed: widget.onInvoice,
                        icon: const Icon(Icons.receipt_long),
                      ),
              ],
              if (widget.onSale != null)
                saleLabel
                    ? Tooltip(
                        message: withShortcut(l.posQuickSale, 'F4'),
                        child: TextButton.icon(
                          key: const ValueKey('top_quick_sale'),
                          onPressed: widget.onSale,
                          icon: const Icon(Icons.point_of_sale),
                          label: _LabelWithKey(l.posQuickSale, 'F4'),
                        ),
                      )
                    : IconButton(
                        key: const ValueKey('top_quick_sale'),
                        tooltip: withShortcut(l.posQuickSale, 'F4'),
                        onPressed: widget.onSale,
                        icon: const Icon(Icons.point_of_sale),
                      ),
              const Spacer(),
              if (widget.onOpen != null) ...[
                SyncStatusButton(
                  onOpen: widget.onOpen!,
                  showLabel: statusLabel,
                ),
                LicenceStatusButton(
                  onOpen: widget.onOpen!,
                  showLabel: statusLabel,
                ),
              ],
              // Narrow: the shift and the operator stay visible as icons.
              if (!roomy && widget.shiftOpen)
                Tooltip(
                  message: l.shiftOpen,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      Icons.lock_open_rounded,
                      size: 18,
                      color: StatusChip.colorFor(context, ChipTone.success),
                    ),
                  ),
                ),
              if (!roomy && user != null)
                Tooltip(
                  message: user.displayName,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.person_outline, size: 18),
                  ),
                ),
              if (roomy && widget.shiftOpen)
                const Padding(
                  padding: EdgeInsetsDirectional.only(end: 4),
                  child: _ShiftChip(),
                ),
              if (roomy && user != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: Tooltip(
                    message: user.displayName,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 140),
                      child: StatusChip(
                        label: user.displayName,
                        icon: Icons.person_outline,
                      ),
                    ),
                  ),
                ),
              IconButton(
                tooltip: withShortcut(l.desktopKeys, 'F1'),
                icon: const Icon(Icons.keyboard_outlined),
                onPressed: () => showShortcutSheet(context),
              ),
              ValueListenableBuilder<int>(
                valueListenable: AppOpsService.instance.unreadCount,
                builder: (_, count, _) => IconButton(
                  tooltip: l.inboxTitle,
                  icon: Badge(
                    isLabelVisible: count > 0,
                    label: Text('$count'),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                  onPressed: () async {
                    await widget.onOpen?.call(const NotificationsInboxScreen());
                    AppOpsService.instance.refreshUnreadCount();
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _newButton(
    BuildContext context,
    AppLocalizations l, {
    required bool showHint,
    required bool iconOnly,
  }) {
    final choices = NewDocumentSheet.choices(context);
    return MenuAnchor(
      controller: _newMenu,
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        for (final c in choices)
          MenuItemButton(
            key: ValueKey('new_doc_${c.id}'),
            leadingIcon: Icon(c.icon, size: 20),
            trailingIcon: c.keys != null
                ? ShortcutHint(c.keys!)
                : c.pro != null
                ? const ProBadge()
                : null,
            onPressed: () => NewDocumentSheet.openChoice(
              context,
              c,
              (screen) => _newDoc(c, screen),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 180),
              child: Text(c.title),
            ),
          ),
      ],
      builder: (context, controller, _) => Tooltip(
        message: l.newMenuTooltip,
        child: iconOnly
            ? IconButton.filled(
                key: const ValueKey('top_new_menu'),
                onPressed: openNewMenu,
                icon: const Icon(Icons.add_rounded),
              )
            : FilledButton.icon(
                key: const ValueKey('top_new_menu'),
                onPressed: openNewMenu,
                icon: const Icon(Icons.add_rounded, size: 20),
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(l.newMenu),
                    if (showHint) ...[
                      const SizedBox(width: 8),
                      const ShortcutHint('Ctrl+N', onDark: true),
                    ],
                    const SizedBox(width: 2),
                    const Icon(Icons.arrow_drop_down_rounded, size: 20),
                  ],
                ),
              ),
      ),
    );
  }
}

/// A button label with its shortcut, for example «فاتورة  F2».
class _LabelWithKey extends StatelessWidget {
  const _LabelWithKey(this.label, this.keys);
  final String label;
  final String keys;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, maxLines: 1, softWrap: false),
      const SizedBox(width: 6),
      ShortcutHint(keys),
    ],
  );
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: l.searchOrJump,
      child: Material(
        color: cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: DesktopTokens.br,
          side: BorderSide(color: DesktopTokens.borderOf(context)),
        ),
        child: InkWell(
          key: const ValueKey('top_search'),
          borderRadius: DesktopTokens.br,
          onTap: onTap,
          child: SizedBox(
            height: DensityMetrics.of(context).control,
            child: Row(
              children: [
                const SizedBox(width: 10),
                Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: DesktopTokens.mutedOf(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.searchOrJump,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: DesktopTokens.mutedOf(context)),
                  ),
                ),
                const ShortcutHint('Ctrl+K'),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShiftChip extends StatelessWidget {
  const _ShiftChip();
  @override
  Widget build(BuildContext context) => StatusChip(
    label: AppLocalizations.of(context).shiftOpen,
    tone: ChipTone.success,
    icon: Icons.lock_open_rounded,
  );
}
