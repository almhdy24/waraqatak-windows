import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../desktop/shell/desktop_shell.dart';
import '../desktop/features/calculator.dart';
import '../desktop/features/launch_file.dart';
import '../desktop/shell/nav_model.dart';
import '../desktop/shell/workspace_tabs.dart';
import '../desktop/widgets/panels.dart';
import '../localization/desktop_strings.dart';
import '../widgets/new_document_sheet.dart';
import '../localization/app_localizations.dart';
import '../widgets/journal_switch_prompt.dart';
import '../database/database_helper.dart';
import '../services/access/access_guard.dart';
import '../services/access/permission_registry.dart';
import '../services/access/session_manager.dart';
import '../services/access/user_session_scope.dart';
import '../services/analytics/analytics_service.dart';
import '../widgets/analytics_notice_dialog.dart';
import 'access/pin_lock_screen.dart';
import 'customers_screen.dart';
import 'documents_screen.dart';
import 'home_screen.dart';
import 'invoice_screen.dart';
import 'products_screen.dart';
import 'quick_sale_screen.dart';
import 'settings_screen.dart';
import '../widgets/sync_widgets.dart';
import '../sync/sync_service.dart';
import 'sync/sync_screen.dart';
import 'sync/join_group_screen.dart';

export '../desktop/shell/desktop_shell.dart' show DesktopNavigation;

/// The PC workspace: sidebar, top bar and a content area with its own
/// navigator, so windows opened from the sidebar or a list stay beside the
/// sidebar instead of covering the whole app (UX-2).
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  /// Global notifier to trigger a full refresh across all tabs and session state.
  static final ValueNotifier<int> globalRefreshNotifier = ValueNotifier<int>(0);

  /// Triggers a full refresh of all IndexedStack screens, data tokens, and session state.
  static void triggerGlobalRefresh() {
    globalRefreshNotifier.value++;
  }

  /// Opens an existing document in a new workspace tab (Ctrl+click,
  /// middle-click, "open in a new tab"). Null outside the PC shell. These
  /// tabs are not restored on the next start.
  static Future<void> Function(String title, IconData icon, Widget screen)?
  openViewTab;

  /// Asked before the app closes (the window's X, Alt+F4): like Word or
  /// Excel, unsaved documents are named and the owner goes back to them or
  /// exits without saving. True when the app may close. Null outside the
  /// PC shell (lock screen, first run), where nothing is being edited.
  static Future<bool> Function()? confirmExit;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final _shellFocus = FocusNode();
  final _searchNodes = List.generate(3, (_) => FocusNode());
  final _contentNav = GlobalKey<NavigatorState>();
  final _navKey = GlobalKey<DesktopNavigationState>();
  final _depth = ContentDepthObserver();
  String? _screenId;
  bool _shiftOpen = false;

  /// Open document tabs; [_tab] 0 is the main workspace.
  final List<WorkspaceTab> _tabs = [];
  int _tab = 0;

  static const _tabIds = [
    'home',
    'documents',
    'customers',
    'products',
    'settings',
  ];

  bool get _atRoot => _tab == 0 && _depth.depth <= 1;

  Future<void> _find() async {
    if (!_atRoot) return;
    final destination = _index >= 1 && _index <= 3 ? _index : 1;
    if (_index != destination) _select(destination);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _index == destination &&
          !SessionManager.instance.isLocked) {
        _searchNodes[destination - 1].requestFocus();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  final Set<int> _built = {0};
  int _documentsRefreshToken = 0;
  int _customersRefreshToken = 0;
  int _productsRefreshToken = 0;
  late final GlobalKey<HomeScreenState> _homeKey;
  bool _noticeChecked = false;

  void _triggerNoticeCheck() {
    if (_noticeChecked) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (SessionManager.instance.isLocked) return;
      _noticeChecked = true;
      await AnalyticsNoticeDialog.checkAndShow(
        context,
        onOpenSettings: () => _select(4),
      );
      if (!mounted || SessionManager.instance.isLocked) return;
      // A .waraq file opened with the app: the normal restore question.
      await LaunchFile.offer(context);
      if (!mounted || _index != 0 || SessionManager.instance.isLocked) return;
      // First run asked to start from the phone: open linking now.
      if (SessionManager.instance.isOwnerSession) {
        await PhoneLinkSource.resumeIfPending(context);
        if (!mounted) return;
      }
      if (await DatabaseHelper.instance.getFirstBusiness() != null &&
          mounted &&
          ModalRoute.of(context)?.isCurrent == true) {
        await JournalSwitchPrompt.maybeShow(context);
      }
    });
  }

  void _handleGlobalRefresh() {
    if (!mounted) return;
    unawaited(SessionManager.instance.retryInit());
    setState(() {
      _documentsRefreshToken++;
      _customersRefreshToken++;
      _productsRefreshToken++;
    });
    _homeKey.currentState?.reload();
    _loadShift();
  }

  Future<void> _loadShift() async {
    try {
      final open = await DatabaseHelper.instance.getOpenCashShift() != null;
      if (mounted && open != _shiftOpen) setState(() => _shiftOpen = open);
    } catch (_) {
      // No shift information (for example before the first business).
    }
  }

  @override
  void initState() {
    super.initState();
    MainShell.openViewTab = (title, icon, screen) =>
        _openTab('view', title, icon, screen);
    MainShell.confirmExit = _confirmExit;
    MainShell.globalRefreshNotifier.addListener(_handleGlobalRefresh);
    // Changes from linked devices were applied: reload the open lists.
    SyncService.instance.dataRevision.addListener(_handleGlobalRefresh);
    SyncHomeRoute.builder ??= () => const SyncScreen();
    _homeKey = GlobalKey<HomeScreenState>();
    _depth.addListener(_onDepth);
    _loadShift();
    _restoreTab();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _restoreTabs();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          final lang = Localizations.localeOf(context).languageCode == 'ar'
              ? 'ar'
              : 'en';
          final brightness = MediaQuery.of(context).platformBrightness;
          final theme = brightness == Brightness.dark ? 'dark' : 'light';
          AnalyticsService.instance.track(AnalyticsEvent.appOpened, {
            'language': lang,
            'theme': theme,
            'multi_user': SessionManager.instance.isMultiUserEnabled,
          });
        } catch (_) {}
      }
    });
  }

  // ---------------------------------------------------------- tabs (UX-2)

  Future<void> _openTab(
    String kind,
    String title,
    IconData icon,
    Widget screen,
  ) async {
    final tab = WorkspaceTab(
      kind: kind,
      title: title,
      icon: icon,
      screen: screen,
    );
    var opened = false;
    tab.observer.addListener(() {
      if (tab.observer.depth >= 2) opened = true;
      // The document window closed (saved or cancelled): close its tab.
      if (opened && tab.observer.depth <= 1 && mounted) _removeTab(tab);
    });
    setState(() {
      _tabs.add(tab);
      _tab = _tabs.length;
    });
    WorkspaceTabsStore.save(_tabs);
  }

  void _removeTab(WorkspaceTab tab) {
    final i = _tabs.indexOf(tab);
    if (i < 0) return;
    setState(() {
      _tabs.removeAt(i);
      // Keep the selected tab selected (by position after the removal).
      if (_tab > i + 1) {
        _tab--;
      } else if (_tab == i + 1) {
        _tab = i;
      }
      if (_tab > _tabs.length) _tab = _tabs.length;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => tab.dispose());
    WorkspaceTabsStore.save(_tabs);
    if (_tab == 0) _select(_index);
  }

  Future<void> _closeTab(int index) async {
    if (index <= 0 || index > _tabs.length) return;
    final tab = _tabs[index - 1];
    if (tab.dirty.value) {
      final l = AppLocalizations.of(context);
      final ok = await showConfirmDialog(
        context,
        title: l.tabCloseTitle,
        message: l.tabCloseMessage,
        confirmLabel: l.tabCloseConfirm,
      );
      if (!ok || !mounted) return;
      _removeTab(tab);
      return;
    }
    // Not marked by the shared editor layout (vouchers, custom documents):
    // close through the window itself so its own unsaved-changes question
    // runs; the tab closes when its document window is gone.
    final nav = tab.navKey.currentState;
    if (nav == null) {
      _removeTab(tab);
      return;
    }
    while (nav.canPop() && tab.observer.depth > 1) {
      final before = tab.observer.depth;
      await nav.maybePop();
      if (!mounted || tab.observer.depth >= before) return;
    }
  }

  void _cycleTab(int delta) {
    final n = _tabs.length + 1;
    if (n <= 1) return;
    setState(() => _tab = (_tab + delta) % n);
  }

  /// Reopens the tabs that were open last time (empty documents of the same
  /// kinds; unsaved content is never stored).
  Future<void> _restoreTabs() async {
    final kinds = await WorkspaceTabsStore.load();
    if (kinds.isEmpty || !mounted) return;
    final choices = {
      for (final c in NewDocumentSheet.choices(context))
        if (c.pro == null) c.id: c,
    };
    for (final k in kinds) {
      final c = choices[k];
      if (c != null && mounted)
        await _openTab(c.id, c.title, c.icon, c.build());
    }
    if (mounted) setState(() => _tab = 0);
  }

  static const _lastTabKey = 'desktop_last_tab';

  /// Workspace persistence: reopen the last main section.
  Future<void> _restoreTab() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final i = prefs.getInt(_lastTabKey);
      if (i != null && i > 0 && i < 5 && mounted && _index == 0) _select(i);
    } catch (_) {
      // Start on the home page.
    }
  }

  void _onDepth() {
    if (!mounted) return;
    if (_atRoot && _screenId != null) setState(() => _screenId = null);
  }

  @override
  void dispose() {
    MainShell.openViewTab = null;
    if (MainShell.confirmExit == _confirmExit) MainShell.confirmExit = null;
    _shellFocus.dispose();
    for (final node in _searchNodes) {
      node.dispose();
    }
    _depth.removeListener(_onDepth);
    _depth.dispose();
    for (final t in _tabs) {
      t.dispose();
    }
    MainShell.globalRefreshNotifier.removeListener(_handleGlobalRefresh);
    SyncService.instance.dataRevision.removeListener(_handleGlobalRefresh);
    super.dispose();
  }

  void _select(int i) {
    if (_index != i) _shellFocus.requestFocus();
    _built.add(i);
    setState(() {
      _index = i;
      switch (i) {
        case 1:
          _documentsRefreshToken++;
        case 2:
          _customersRefreshToken++;
        case 3:
          _productsRefreshToken++;
      }
    });
    SharedPreferences.getInstance()
        .then((p) => p.setInt(_lastTabKey, i))
        .catchError((_) => false);
    const screens = ['home', 'invoices', 'customers', 'products', 'settings'];
    if (i >= 0 && i < screens.length) {
      try {
        AnalyticsService.instance.track(AnalyticsEvent.screenViewed, {
          'screen': screens[i],
        });
      } catch (_) {}
    }
    if (i == 0) {
      _homeKey.currentState?.reload();
    }
  }

  /// Before the app closes. Tabs marked unsaved (the dot) are listed in one
  /// question; "Back to my work" shows the first of them and keeps the app
  /// open. Windows in the main area and in unmarked tabs then close one by
  /// one through their own unsaved-changes question; one kept open keeps
  /// the app open.
  Future<bool> _confirmExit() async {
    if (!mounted) return true;
    final unsaved = [for (final t in _tabs) if (t.dirty.value) t];
    if (unsaved.isNotEmpty) {
      final l = AppLocalizations.of(context);
      final leave = await showConfirmDialog(
        context,
        title: l.exitUnsavedTitle,
        message: l.exitUnsavedMessage(
          [for (final t in unsaved) '• ${t.title}'].join('\n'),
        ),
        confirmLabel: l.exitWithoutSaving,
        cancelLabel: l.exitBackToWork,
      );
      if (!mounted) return false;
      if (!leave) {
        final i = _tabs.indexOf(unsaved.first);
        if (i >= 0) setState(() => _tab = i + 1);
        return false;
      }
      return true;
    }
    for (var i = 0; i < _tabs.length; i++) {
      final nav = _tabs[i].navKey.currentState;
      if (nav == null) continue;
      while (nav.canPop() && _tabs[i].observer.depth > 1) {
        final before = _tabs[i].observer.depth;
        setState(() => _tab = i + 1);
        await nav.maybePop();
        if (!mounted) return false;
        if (_tabs[i].observer.depth >= before) return false;
      }
    }
    if (_tab != 0) setState(() => _tab = 0);
    return _unwind();
  }

  /// Closes the windows open in the content area, asking about unsaved
  /// changes. False when a window stayed open.
  Future<bool> _unwind() async {
    final nav = _contentNav.currentState;
    if (nav == null) return true;
    while (nav.canPop()) {
      final before = _depth.depth;
      await nav.maybePop();
      if (!mounted || _depth.depth >= before) return false;
    }
    return true;
  }

  Future<void> _goTab(int i) async {
    if (_tab != 0) setState(() => _tab = 0);
    if (!await _unwind()) return;
    if (mounted) _select(i);
  }

  bool get _canSell =>
      !SessionManager.instance.isMultiUserEnabled ||
      AccessGuard.can(PermissionRegistry.salesCreate);

  /// Opens [screen] in the content area beside the sidebar.
  Future<void> _open(Widget screen, {String? id}) async {
    if (_tab != 0) setState(() => _tab = 0);
    final nav = _contentNav.currentState;
    if (nav == null) {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    } else {
      setState(() => _screenId = id);
      await nav.push(MaterialPageRoute(builder: (_) => screen));
    }
    if (mounted) _select(_index);
  }

  Future<void> _openEntry(NavEntry e) async {
    if (e.tab != null) return _goTab(e.tab!);
    if (_tab != 0) setState(() => _tab = 0);
    if (!await _unwind() || !mounted) return;
    final pro = e.pro;
    if (pro != null) {
      await NewDocumentSheet.openGated(
        context,
        pro,
        () => _open(e.screen!(), id: e.id),
      );
      return;
    }
    await _open(e.screen!(), id: e.id);
  }

  Future<void> _invoice() async {
    if (!_canSell) return;
    final l = AppLocalizations.of(context);
    await _openTab(
      'invoice',
      l.invoice,
      Icons.receipt_long,
      const InvoiceScreen(),
    );
  }

  Future<void> _openQuickSale() async {
    if (!_canSell) return;
    await _open(const QuickSaleScreen(), id: 'quick_sale');
    if (mounted && _index == 0) _homeKey.currentState?.reload();
  }

  void _openReports() {
    final l = AppLocalizations.of(context);
    for (final s in buildNavSections(l)) {
      for (final e in s.entries) {
        if (e.id == 'reports') {
          _openEntry(e);
          return;
        }
      }
    }
  }

  void _back() {
    if (_navKey.currentState?.closeMenus() == true) return;
    if (_tab > 0) {
      _tabs[_tab - 1].navKey.currentState?.maybePop();
      return;
    }
    final nav = _contentNav.currentState;
    if (nav != null && nav.canPop()) nav.maybePop();
  }

  void _reload() {
    if (_atRoot) _select(_index);
  }

  @override
  Widget build(BuildContext context) {
    final session = UserSessionScope.of(context);
    if (session.isLocked) {
      return const PinLockScreen();
    }

    _triggerNoticeCheck();

    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _index != 0) _select(0);
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyF, control: true): _find,
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
              _navKey.currentState?.openPalette(),
          const SingleActivator(
            LogicalKeyboardKey.keyC,
            control: true,
            alt: true,
          ): () =>
              showCalculator(context),
          const SingleActivator(LogicalKeyboardKey.tab, control: true): () =>
              _cycleTab(1),
          const SingleActivator(
            LogicalKeyboardKey.tab,
            control: true,
            shift: true,
          ): () =>
              _cycleTab(-1),
          const SingleActivator(LogicalKeyboardKey.keyW, control: true): () =>
              _closeTab(_tab),
          const SingleActivator(LogicalKeyboardKey.keyR, control: true):
              _openReports,
          const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
              DesktopNavigation.toggleCollapsed(),
          for (var i = 0; i < 5; i++)
            SingleActivator(
              [
                LogicalKeyboardKey.digit1,
                LogicalKeyboardKey.digit2,
                LogicalKeyboardKey.digit3,
                LogicalKeyboardKey.digit4,
                LogicalKeyboardKey.digit5,
              ][i],
              control: true,
            ): () =>
                _goTab(i),
          if (_canSell) const SingleActivator(LogicalKeyboardKey.f2): _invoice,
          if (_canSell)
            const SingleActivator(LogicalKeyboardKey.f4): _openQuickSale,
          const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
              _navKey.currentState?.openNewMenu(),
          const SingleActivator(LogicalKeyboardKey.f1): () =>
              showShortcutHelp(context),
          const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
              showShortcutHelp(context),
          const SingleActivator(LogicalKeyboardKey.f5): _reload,
          const SingleActivator(LogicalKeyboardKey.escape): _back,
        },
        child: Focus(
          focusNode: _shellFocus,
          autofocus: true,
          child: _buildShell(context),
        ),
      ),
    );
  }

  Widget _buildShell(BuildContext context) {
    final pages = IndexedStack(
      index: _index,
      children: [
        HomeScreen(
          inShell: true,
          key: _homeKey,
          onViewAllDocuments: () => _select(1),
        ),
        _built.contains(1)
            ? DocumentsScreen(
                searchFocus: _searchNodes[0],
                refreshToken: _documentsRefreshToken,
              )
            : const SizedBox.shrink(),
        _built.contains(2)
            ? CustomersScreen(
                searchFocus: _searchNodes[1],
                refreshToken: _customersRefreshToken,
              )
            : const SizedBox.shrink(),
        _built.contains(3)
            ? ProductsScreen(
                searchFocus: _searchNodes[2],
                refreshToken: _productsRefreshToken,
              )
            : const SizedBox.shrink(),
        _built.contains(4)
            ? SettingsScreen(active: _index == 4)
            : const SizedBox.shrink(),
      ],
    );

    return DesktopNavigation(
      key: _navKey,
      index: _index,
      currentId: _screenId ?? _tabIds[_index],
      onSelect: (i) => _goTab(i),
      onEntry: _openEntry,
      onSale: _canSell ? _openQuickSale : null,
      onInvoice: _canSell ? _invoice : null,
      onOpen: (screen) => _open(screen),
      onFind: _find,
      shiftOpen: _shiftOpen,
      onNewDocument: (c, screen) => _openTab(c.id, c.title, c.icon, screen),
      pages: Column(
        children: [
          if (_tabs.isNotEmpty)
            WorkspaceTabBar(
              tabs: _tabs,
              current: _tab,
              onSelect: (i) => setState(() => _tab = i),
              onClose: _closeTab,
            ),
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                ContentNavigator(
                  navigatorKey: _contentNav,
                  observer: _depth,
                  child: pages,
                ),
                for (final t in _tabs) TabNavigator(key: t.key, tab: t),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showShortcutHelp(BuildContext context) =>
    DesktopNavigation.showShortcuts(context);
