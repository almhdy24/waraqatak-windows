import 'package:flutter/material.dart';

import '../../localization/app_localizations.dart';
import '../../localization/desktop_strings.dart';
import '../../localization/report_strings.dart';
import '../../localization/sync_strings.dart';
import '../../screens/accounting_tools_screen.dart';
import '../../screens/access/users_list_screen.dart';
import '../../screens/about_screen.dart';
import '../../screens/bank_reconciliation_screen.dart';
import '../../screens/batches_screen.dart';
import '../../screens/bulk_pricing_screen.dart';
import '../../screens/cash_shift_screen.dart';
import '../../screens/chart_of_accounts_screen.dart';
import '../../screens/cheques_screen.dart';
import '../../screens/installments_screen.dart';
import '../../screens/inventory_screen.dart';
import '../../screens/manual_journal_screen.dart';
import '../../screens/opening_balances_screen.dart';
import '../../screens/orders_screen.dart';
import '../../screens/quick_sale_screen.dart';
import '../../screens/reports/aging_report_screen.dart';
import '../../screens/reports/daily_closing_report_screen.dart';
import '../../screens/reports/sales_report_screen.dart';
import '../../screens/reports/supplier_report_screen.dart';
import '../../screens/reports_screen.dart';
import '../../screens/stock_movements_screen.dart';
import '../../screens/stocktake/stocktake_history_screen.dart';
import '../../screens/sync/sync_screen.dart';
import '../../screens/warehouses_screen.dart';
import '../../services/access/access_guard.dart';
import '../../services/access/permission_registry.dart';
import '../../services/access/screen_access_policy.dart';
import '../../services/access/session_manager.dart';
import '../../services/feature_access.dart';
import '../reports/report_center.dart';

/// Main tabs kept alive in the shell (index into its page stack).
abstract final class ShellTab {
  static const home = 0;
  static const documents = 1;
  static const customers = 2;
  static const products = 3;
  static const settings = 4;
}

/// One sidebar / command palette destination: a shell tab or a screen
/// opened in the content area.
class NavEntry {
  const NavEntry({
    required this.id,
    required this.icon,
    required this.label,
    this.tab,
    this.screen,
    this.pro,
    this.keys,
  }) : assert(tab != null || screen != null);

  final String id;
  final IconData icon;
  final String label;
  final int? tab;
  final Widget Function()? screen;
  final Feature? pro;
  final String? keys;
}

class NavSection {
  const NavSection(this.id, this.label, this.entries);
  final String id;

  /// Null for the top group (home) that has no heading.
  final String? label;
  final List<NavEntry> entries;
}

bool _can(String permission) =>
    !SessionManager.instance.isMultiUserEnabled || AccessGuard.can(permission);

bool _may(Type screen) => ScreenAccessPolicy.canAccess(screen);

/// The sidebar, grouped like an accounting application. Entries the user
/// may not open are left out (the screens still check access themselves).
List<NavSection> buildNavSections(AppLocalizations l) {
  NavEntry? screen(
    String id,
    IconData icon,
    String label,
    Type type,
    Widget Function() build, {
    Feature? pro,
    String? keys,
    String? permission,
  }) {
    if (!_may(type)) return null;
    if (permission != null && !_can(permission)) return null;
    return NavEntry(
      id: id,
      icon: icon,
      label: label,
      screen: build,
      pro: pro,
      keys: keys,
    );
  }

  List<NavEntry> only(List<NavEntry?> items) => [
    for (final i in items)
      if (i != null) i,
  ];

  final sections = [
    NavSection('main', null, [
      NavEntry(
        id: 'home',
        icon: Icons.space_dashboard_outlined,
        label: l.home,
        tab: ShellTab.home,
        keys: 'Ctrl+1',
      ),
    ]),
    NavSection(
      'sales',
      l.navSales,
      only([
        NavEntry(
          id: 'documents',
          icon: Icons.description_outlined,
          label: l.documents,
          tab: ShellTab.documents,
          keys: 'Ctrl+2',
        ),
        screen(
          'quick_sale',
          Icons.point_of_sale,
          l.posQuickSale,
          QuickSaleScreen,
          () => const QuickSaleScreen(),
          keys: 'F4',
          permission: PermissionRegistry.salesCreate,
        ),
        screen(
          'orders',
          Icons.assignment_outlined,
          l.ordersTitle,
          OrdersScreen,
          () => const OrdersScreen(),
        ),
        screen(
          'installments',
          Icons.event_repeat_outlined,
          l.installments,
          InstallmentsScreen,
          () => const InstallmentsScreen(),
        ),
        screen(
          'cash_shifts',
          Icons.point_of_sale_outlined,
          l.cashShifts,
          CashShiftScreen,
          () => const CashShiftScreen(),
          permission: PermissionRegistry.shiftsOpen,
        ),
        screen(
          'cheques',
          Icons.money_outlined,
          l.cheques,
          ChequesScreen,
          () => const ChequesScreen(),
          permission: PermissionRegistry.chequesManage,
        ),
      ]),
    ),
    NavSection(
      'parties',
      l.navParties,
      only([
        NavEntry(
          id: 'customers',
          icon: Icons.people_outline,
          label: l.customers,
          tab: ShellTab.customers,
          keys: 'Ctrl+3',
        ),
        screen(
          'aging',
          Icons.hourglass_bottom_rounded,
          l.agingReport,
          AgingReportScreen,
          () => const AgingReportScreen(),
        ),
        screen(
          'supplier_report',
          Icons.local_shipping_outlined,
          l.supplierReport,
          SupplierReportScreen,
          () => const SupplierReportScreen(),
          pro: Feature.advancedReports,
        ),
      ]),
    ),
    NavSection(
      'stock',
      l.navStock,
      only([
        NavEntry(
          id: 'products',
          icon: Icons.inventory_2_outlined,
          label: l.products,
          tab: ShellTab.products,
          keys: 'Ctrl+4',
        ),
        screen(
          'inventory',
          Icons.warehouse_outlined,
          l.inventory,
          InventoryScreen,
          () => const InventoryScreen(),
          pro: Feature.inventory,
        ),
        screen(
          'stock_movements',
          Icons.swap_vert_rounded,
          l.stockMovements,
          StockMovementsScreen,
          () => const StockMovementsScreen(),
          pro: Feature.inventory,
        ),
        screen(
          'stocktake',
          Icons.fact_check_outlined,
          l.stocktakeHistoryTitle,
          StocktakeHistoryScreen,
          () => const StocktakeHistoryScreen(),
          pro: Feature.stocktake,
        ),
        screen(
          'warehouses',
          Icons.store_mall_directory_outlined,
          l.warehousesTitle,
          WarehousesScreen,
          () => const WarehousesScreen(),
          pro: Feature.inventory,
        ),
        screen(
          'batches',
          Icons.qr_code_2_rounded,
          l.batchesTitle,
          BatchesScreen,
          () => const BatchesScreen(),
          pro: Feature.inventory,
        ),
        screen(
          'bulk_pricing',
          Icons.price_change_outlined,
          l.bulkPricingTitle,
          BulkPricingScreen,
          () => const BulkPricingScreen(),
          pro: Feature.bulkPriceUpdate,
          permission: PermissionRegistry.productsManage,
        ),
      ]),
    ),
    NavSection(
      'accounting',
      l.navAccounting,
      only([
        screen(
          'chart_of_accounts',
          Icons.account_tree_outlined,
          l.chartOfAccounts,
          ChartOfAccountsScreen,
          () => const ChartOfAccountsScreen(),
          permission: PermissionRegistry.accountsManage,
        ),
        screen(
          'manual_journal',
          Icons.edit_document,
          l.manualJournal,
          ManualJournalScreen,
          () => const ManualJournalScreen(),
          permission: PermissionRegistry.journalManual,
        ),
        screen(
          'opening_balances',
          Icons.start,
          l.openingBalancesTitle,
          OpeningBalancesScreen,
          () => const OpeningBalancesScreen(),
          permission: PermissionRegistry.accountsOpeningBalances,
        ),
        screen(
          'bank_reconciliation',
          Icons.account_balance_outlined,
          l.bankReconciliation,
          BankReconciliationScreen,
          () => const BankReconciliationScreen(),
          permission: PermissionRegistry.accountsReconcile,
        ),
        screen(
          'accounting_tools',
          Icons.handyman_outlined,
          l.accountingToolsTitle,
          AccountingToolsScreen,
          () => const AccountingToolsScreen(),
        ),
      ]),
    ),
    NavSection(
      'reports',
      l.navReports,
      only([
        screen(
          'reports',
          Icons.bar_chart_rounded,
          l.rptCenter,
          ReportsScreen,
          () => const ReportCenter(),
          keys: 'Ctrl+R',
        ),
        screen(
          'sales_report',
          Icons.trending_up_rounded,
          l.salesReport,
          SalesReportScreen,
          () => const SalesReportScreen(),
        ),
        screen(
          'daily_closing',
          Icons.today_outlined,
          l.dailyClosingReport,
          DailyClosingReportScreen,
          () => const DailyClosingReportScreen(),
        ),
      ]),
    ),
    NavSection(
      'system',
      l.navSystem,
      only([
        NavEntry(
          id: 'settings',
          icon: Icons.settings_outlined,
          label: l.settings,
          tab: ShellTab.settings,
          keys: 'Ctrl+5',
        ),
        screen(
          'sync',
          Icons.devices_outlined,
          l.syncTitle,
          SyncScreen,
          () => const SyncScreen(),
        ),
        screen(
          'users',
          Icons.manage_accounts_outlined,
          l.usersAndPermissions,
          UsersListScreen,
          () => const UsersListScreen(),
          permission: PermissionRegistry.usersManage,
        ),
        screen(
          'about',
          Icons.info_outline_rounded,
          l.about,
          AboutScreen,
          () => const AboutScreen(),
        ),
      ]),
    ),
  ];
  return [
    for (final s in sections)
      if (s.entries.isNotEmpty) s,
  ];
}
