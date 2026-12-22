import 'dart:async';
import 'package:flutter/services.dart';
import 'invoice_screen.dart';
import 'package:flutter/material.dart';
import '../localization/app_localizations.dart';
import '../widgets/journal_switch_prompt.dart';
import '../database/database_helper.dart';
import '../services/access/access_guard.dart';
import '../services/access/permission_registry.dart';
import '../services/access/session_manager.dart';
import '../services/access/user_session_scope.dart';
import '../services/analytics/analytics_service.dart';
import '../widgets/analytics_notice_dialog.dart';
import '../widgets/responsive.dart';
import 'access/pin_lock_screen.dart';
import 'customers_screen.dart';
import 'documents_screen.dart';
import 'home_screen.dart';
import 'products_screen.dart';
import 'quick_sale_screen.dart';
import 'settings_screen.dart';
import 'reports_screen.dart';
import 'cheques_screen.dart';
import 'cash_shift_screen.dart';
import 'notifications_inbox_screen.dart';
import '../services/app_ops_service.dart';
import '../widgets/new_document_sheet.dart';
import '../widgets/sync_widgets.dart';
import '../sync/sync_service.dart';
import 'sync/sync_screen.dart';
import 'sync/join_group_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  /// Global notifier to trigger a full refresh across all tabs and session state.
  static final ValueNotifier<int> globalRefreshNotifier = ValueNotifier<int>(0);

  /// Triggers a full refresh of all IndexedStack screens, data tokens, and session state.
  static void triggerGlobalRefresh() {
    globalRefreshNotifier.value++;
  }

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final _shellFocus = FocusNode();
  final _searchNodes = List.generate(3, (_) => FocusNode());

  void _find() {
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
  }

  @override
  void initState() {
    super.initState();
    MainShell.globalRefreshNotifier.addListener(_handleGlobalRefresh);
    // Changes from linked devices were applied: reload the open lists.
    SyncService.instance.dataRevision.addListener(_handleGlobalRefresh);
    SyncHomeRoute.builder ??= () => const SyncScreen();
    _homeKey = GlobalKey<HomeScreenState>();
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

  @override
  void dispose() {
    _shellFocus.dispose();
    for (final node in _searchNodes) {
      node.dispose();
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

  bool get _canSell =>
      !SessionManager.instance.isMultiUserEnabled ||
      AccessGuard.can(PermissionRegistry.salesCreate);

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) _select(_index);
  }

  Future<void> _invoice() async {
    if (!_canSell) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const InvoiceScreen()),
    );
    if (mounted) _select(1);
  }

  Future<void> _openQuickSale() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const QuickSaleScreen()),
    );
    if (mounted && _index == 0) _homeKey.currentState?.reload();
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
                _select(i),
          if (_canSell)
            const SingleActivator(LogicalKeyboardKey.f2): _openQuickSale,
          if (_canSell)
            const SingleActivator(LogicalKeyboardKey.keyN, control: true):
                _invoice,
          const SingleActivator(LogicalKeyboardKey.f1): () =>
              showShortcutHelp(context),
          const SingleActivator(LogicalKeyboardKey.slash, control: true): () =>
              showShortcutHelp(context),
          const SingleActivator(LogicalKeyboardKey.f5): () => _select(_index),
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
      index: _index,
      onSelect: _select,
      onSale: _canSell ? _openQuickSale : null,
      onInvoice: _canSell ? _invoice : null,
      onOpen: _open,
      pages: pages,
    );
  }
}

class DesktopNavigation extends StatelessWidget {
  const DesktopNavigation({
    super.key,
    required this.index,
    required this.onSelect,
    required this.pages,
    this.onSale,
    this.onInvoice,
    this.onOpen,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final Widget pages;
  final VoidCallback? onSale;
  final VoidCallback? onInvoice;
  final Future<void> Function(Widget)? onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final destinations = [
      (Icons.home_outlined, Icons.home, l10n.home),
      (Icons.description_outlined, Icons.description, l10n.documents),
      (Icons.people_outline, Icons.people, l10n.customers),
      (Icons.inventory_2_outlined, Icons.inventory_2, l10n.products),
      (Icons.settings_outlined, Icons.settings, l10n.settings),
    ];
    if (Breakpoints.useRail(context)) {
      bool can(String key) =>
          !SessionManager.instance.isMultiUserEnabled || AccessGuard.can(key);
      final extra = <(IconData, String, Widget)>[
        (Icons.bar_chart_rounded, l10n.reports, const ReportsScreen()),
        if (can(PermissionRegistry.shiftsOpen))
          (
            Icons.point_of_sale_outlined,
            l10n.cashShifts,
            const CashShiftScreen(),
          ),
        if (can(PermissionRegistry.chequesManage))
          (Icons.money_outlined, l10n.cheques, const ChequesScreen()),
      ];
      final extended = MediaQuery.sizeOf(context).width >= 960;
      final compact = MediaQuery.sizeOf(context).width < 810;
      Widget action(
        String title,
        String hint,
        IconData icon,
        VoidCallback run, {
        bool primary = false,
      }) {
        final text = '$title   $hint'.trim();
        if (compact)
          return IconButton(tooltip: text, onPressed: run, icon: Icon(icon));
        return Flexible(
          flex: primary ? 4 : 3,
          child: Tooltip(
            message: text,
            child: primary
                ? FilledButton.icon(
                    onPressed: run,
                    icon: Icon(icon),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(text)),
                  )
                : TextButton.icon(
                    onPressed: run,
                    icon: Icon(icon),
                    label: FittedBox(fit: BoxFit.scaleDown, child: Text(text)),
                  ),
          ),
        );
      }

      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              scrollable: true,
              selectedIndex: index,
              extended: extended,
              minExtendedWidth: 204,
              minWidth: 68,
              groupAlignment: -1,
              onDestinationSelected: (i) {
                if (i < destinations.length) {
                  onSelect(i);
                } else {
                  onOpen?.call(extra[i - destinations.length].$3);
                }
              },
              destinations: [
                for (final d in destinations)
                  NavigationRailDestination(
                    icon: Icon(d.$1),
                    selectedIcon: Icon(d.$2),
                    label: Text(d.$3),
                  ),
                for (final d in extra)
                  NavigationRailDestination(
                    icon: Icon(d.$1),
                    label: Text(d.$2),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(
              child: ResponsiveCenter(
                maxWidth: 1160,
                child: Column(
                  children: [
                    Material(
                      color: Theme.of(context).colorScheme.surface,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        child: Row(
                          children: [
                            if (onInvoice != null)
                              action(
                                l10n.createInvoice,
                                'Ctrl+N',
                                Icons.receipt_long,
                                onInvoice!,
                                primary: true,
                              ),
                            if (onSale != null)
                              action(
                                l10n.posQuickSale,
                                'F2',
                                Icons.point_of_sale,
                                onSale!,
                              ),
                            if (NewDocumentSheet.canCreateAny && onOpen != null)
                              action(
                                l10n.createDocument,
                                '',
                                Icons.add,
                                () => NewDocumentSheet.show(
                                  context,
                                  open: onOpen!,
                                  includeInvoice: true,
                                ),
                              ),
                            const Spacer(),
                            if (onOpen != null) SyncStatusChip(onOpen: onOpen!),
                            IconButton(
                              tooltip: '${l10n.desktopKeys} (F1)',
                              icon: const Icon(Icons.keyboard_outlined),
                              onPressed: () => showShortcutHelp(context),
                            ),
                            ValueListenableBuilder<int>(
                              valueListenable:
                                  AppOpsService.instance.unreadCount,
                              builder: (_, count, _) => IconButton(
                                tooltip: l10n.inboxTitle,
                                icon: Badge(
                                  isLabelVisible: count > 0,
                                  label: Text('$count'),
                                  child: const Icon(
                                    Icons.notifications_outlined,
                                  ),
                                ),
                                onPressed: () async {
                                  await onOpen?.call(
                                    const NotificationsInboxScreen(),
                                  );
                                  AppOpsService.instance.refreshUnreadCount();
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(child: pages),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      body: pages,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: onSelect,
        destinations: [
          for (final d in destinations)
            NavigationDestination(
              icon: Icon(d.$1),
              selectedIcon: Icon(d.$2),
              label: d.$3,
            ),
        ],
      ),
    );
  }
}

Future<void> showShortcutHelp(BuildContext context) {
  final l = AppLocalizations.of(context);
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.desktopKeys),
      scrollable: true,
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in [
              ('Ctrl+N', l.createInvoice),
              ('F2', l.posQuickSale),
              ('Ctrl+F', l.search),
              ('Ctrl+P', l.print),
              ('Ctrl+1–5', l.desktopTabs),
              ('F5', l.desktopReload),
              ('Tab', l.desktopNext),
              ('Enter', l.desktopActivate),
              ('Esc', l.close),
              ('F1 / Ctrl+/', l.helpCenter),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(child: Text(item.$2)),
                    Text(item.$1, textDirection: TextDirection.ltr),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(ctx),
          child: Text(l.close),
        ),
      ],
    ),
  );
}
