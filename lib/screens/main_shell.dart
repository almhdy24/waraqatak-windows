import 'dart:async';
import 'package:flutter/services.dart';
import 'invoice_screen.dart';
import 'package:flutter/material.dart';
import '../localization/app_localizations.dart';
import '../widgets/journal_switch_prompt.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (SessionManager.instance.isLocked) return;
      _noticeChecked = true;
      AnalyticsNoticeDialog.checkAndShow(
        context,
        onOpenSettings: () => _select(4),
      );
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
    _homeKey = GlobalKey<HomeScreenState>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        JournalSwitchPrompt.maybeShow(context);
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
            const SingleActivator(
              LogicalKeyboardKey.keyN,
              control: true,
            ): () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const InvoiceScreen()),
              );
              if (mounted) _select(1);
            },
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
        HomeScreen(key: _homeKey, onViewAllDocuments: () => _select(1)),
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
        _built.contains(4) ? const SettingsScreen() : const SizedBox.shrink(),
      ],
    );

    return DesktopNavigation(
      index: _index,
      onSelect: _select,
      onSale: _canSell ? _openQuickSale : null,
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
  });

  final int index;
  final ValueChanged<int> onSelect;
  final Widget pages;
  final VoidCallback? onSale;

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
    // Tablets, foldables and landscape phones: side navigation rail.
    if (Breakpoints.useRail(context)) {
      final extended =
          MediaQuery.sizeOf(context).width >= Breakpoints.extendedRail;
      return Scaffold(
        body: Row(
          children: [
            SafeArea(
              right: false,
              left: false,
              child: NavigationRail(
                scrollable: true,
                selectedIndex: index,
                onDestinationSelected: onSelect,
                extended: extended,
                labelType: extended
                    ? NavigationRailLabelType.none
                    : NavigationRailLabelType.all,
                groupAlignment: -0.85,
                // UX-1 N-01: the cashier's main action one tap away on
                // tablets (same screen and rule as the home button).
                leading: onSale != null
                    ? Padding(
                        padding: const EdgeInsetsDirectional.only(top: 8),
                        child: extended
                            ? FloatingActionButton.extended(
                                key: const ValueKey('rail_quick_sale'),
                                heroTag: 'rail_quick_sale',
                                onPressed: onSale,
                                icon: const Icon(Icons.point_of_sale),
                                label: Text('${l10n.posQuickSale}  F2'),
                              )
                            : FloatingActionButton(
                                key: const ValueKey('rail_quick_sale'),
                                heroTag: 'rail_quick_sale',
                                tooltip: l10n.posQuickSale,
                                onPressed: onSale,
                                child: const Icon(Icons.point_of_sale),
                              ),
                      )
                    : null,
                destinations: [
                  for (final d in destinations)
                    NavigationRailDestination(
                      icon: Icon(d.$1),
                      selectedIcon: Icon(d.$2),
                      label: Text(d.$3),
                    ),
                ],
              ),
            ),
            const VerticalDivider(width: 1, thickness: 1),
            Expanded(child: pages),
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
