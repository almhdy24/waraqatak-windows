import 'package:flutter/material.dart';

import '../../localization/app_localizations.dart';
import '../../localization/report_strings.dart';
import '../../screens/reports/accounting_screen.dart';
import '../../screens/reports/advanced_inventory_analytics_screen.dart';
import '../../screens/reports/aging_report_screen.dart';
import '../../screens/reports/cash_flow_screen.dart';
import '../../screens/reports/customer_report_screen.dart';
import '../../screens/reports/daily_closing_report_screen.dart';
import '../../screens/reports/expense_categories_report_screen.dart';
import '../../screens/reports/inventory_report_screen.dart';
import '../../screens/reports/low_stock_report_screen.dart';
import '../../screens/reports/payments_report_screen.dart';
import '../../screens/reports/product_report_screen.dart';
import '../../screens/reports/purchases_report_screen.dart';
import '../../screens/reports/reports_date_scope.dart';
import '../../screens/reports/sales_report_screen.dart';
import '../../screens/reports/supplier_report_screen.dart';
import '../../screens/reports/tax_discount_report_screen.dart';
import '../../screens/reports/vat_return_screen.dart';
import '../../screens/reports_screen.dart';
import '../../screens/stock_movements_screen.dart';
import '../../services/access/access_guard.dart';
import '../../services/access/screen_access_policy.dart';
import '../../services/feature_access.dart';
import '../../utils/arabic_search_utils.dart';
import '../../widgets/new_document_sheet.dart';
import '../../widgets/pro_upgrade_sheet.dart';
import '../desktop_tokens.dart';
import '../widgets/blocks.dart';
import '../widgets/page_header.dart';
import 'report_model.dart';
import 'report_page.dart';
import 'report_specs.dart';

/// One row of the report center: a converted desktop report or an existing
/// report screen.
class ReportEntry {
  const ReportEntry({
    required this.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.category,
    required this.build,
    this.pro,
    this.desktop = false,
    this.presetName,
  });

  final String key;
  final String title;
  final String description;
  final IconData icon;
  final ReportCategory category;
  final Widget Function() build;
  final Feature? pro;
  final bool desktop;
  final String? presetName;
}

ReportCategory _categoryOf(Widget screen) => switch (screen) {
  SalesReportScreen() || ProductReportScreen() => ReportCategory.sales,
  PurchasesReportScreen() => ReportCategory.purchases,
  CustomerReportScreen() ||
  SupplierReportScreen() ||
  AgingReportScreen() => ReportCategory.parties,
  InventoryReportScreen() ||
  LowStockReportScreen() ||
  StockMovementsScreen() ||
  AdvancedInventoryAnalyticsScreen() => ReportCategory.stock,
  DailyClosingReportScreen() ||
  PaymentsReportScreen() ||
  CashFlowScreen() => ReportCategory.cash,
  TaxDiscountReportScreen() || VatReturnScreen() => ReportCategory.tax,
  ExpenseCategoriesReportScreen() ||
  AccountingScreen() => ReportCategory.accounting,
  _ => ReportCategory.accounting,
};

String categoryLabel(AppLocalizations l, ReportCategory c) => switch (c) {
  ReportCategory.sales => l.catSales,
  ReportCategory.purchases => l.catPurchases,
  ReportCategory.parties => l.catParties,
  ReportCategory.stock => l.catStock,
  ReportCategory.accounting => l.catAccounting,
  ReportCategory.cash => l.catCash,
  ReportCategory.tax => l.catTax,
};

bool _specAllowed(ReportSpec s) =>
    (s.accessType == null || ScreenAccessPolicy.canAccess(s.accessType!)) &&
    (s.permission == null || AccessGuard.can(s.permission!));

/// Every report this user may open: the converted desktop reports first,
/// then every existing report screen from the reports hub.
List<ReportEntry> reportEntries(AppLocalizations l) => [
  for (final s in desktopReports(l))
    if (_specAllowed(s))
      ReportEntry(
        key: 'd:${s.id}',
        title: s.title,
        description: s.description,
        icon: s.icon,
        category: s.category,
        pro: s.pro,
        desktop: true,
        build: () => ReportPage(spec: s),
      ),
  for (final cat in ReportsScreen.getReportCategories(l))
    for (final r in cat.reports)
      if (r.permission == null || AccessGuard.can(r.permission!))
        ReportEntry(
          key: 'l:${r.title}',
          title: r.title,
          description: r.subtitle,
          icon: r.icon,
          category: _categoryOf(r.screen),
          pro: r.proFeature,
          build: () => ReportsDateScope(
            notifier: ReportsDateNotifier.instance,
            child: r.screen,
          ),
        ),
];

/// Opens [e] in the content area (Pro reports check the entitlement first).
Future<void> openReportEntry(BuildContext context, ReportEntry e) async {
  ReportPrefs.touch(e.key);
  Future<void> open() =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => e.build()));
  if (e.pro == null) return open();
  return NewDocumentSheet.openGated(context, e.pro!, open);
}

/// Desktop report center: categories, search, favourites and recents.
class ReportCenter extends StatefulWidget {
  const ReportCenter({super.key});

  @override
  State<ReportCenter> createState() => _ReportCenterState();
}

class _ReportCenterState extends State<ReportCenter> {
  final _search = TextEditingController();
  List<String> _favorites = const [];
  List<String> _recents = const [];

  @override
  void initState() {
    super.initState();
    ReportsDateNotifier.instance.restore();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final f = await ReportPrefs.favorites();
    final r = await ReportPrefs.recents();
    if (mounted) {
      setState(() {
        _favorites = f;
        _recents = r;
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(ReportEntry e) async {
    await openReportEntry(context, e);
    _loadPrefs();
  }

  Future<void> _toggle(String key) async {
    await ReportPrefs.toggleFavorite(key);
    _loadPrefs();
  }

  /// Favourite keys are report keys, or "<spec id>|<preset name>".
  List<ReportEntry> _favoriteEntries(
    AppLocalizations l,
    List<ReportEntry> all,
  ) {
    final specs = {for (final s in desktopReports(l)) s.id: s};
    final out = <ReportEntry>[];
    for (final k in _favorites) {
      if (k.contains('|')) {
        final i = k.indexOf('|');
        final s = specs[k.substring(0, i)];
        if (s == null || !_specAllowed(s)) continue;
        final preset = k.substring(i + 1);
        out.add(
          ReportEntry(
            key: k,
            title: '${s.title} — $preset',
            description: s.description,
            icon: Icons.bookmark_outline,
            category: s.category,
            pro: s.pro,
            desktop: true,
            presetName: preset,
            build: () => ReportPage(spec: s, presetName: preset),
          ),
        );
      } else {
        final e = all.where((e) => e.key == k).firstOrNull;
        if (e != null) out.add(e);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final all = reportEntries(l);
    final q = _search.text.trim();
    final shown = q.isEmpty
        ? all
        : [
            for (final e in all)
              if (ArabicSearchUtils.matches('${e.title} ${e.description}', q))
                e,
          ];
    final favs = _favoriteEntries(l, all);
    final recents = [
      for (final k in _recents)
        if (all.where((e) => e.key == k).firstOrNull case final e?) e,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l.rptCenter)),
      body: ContentWidth(
        child: ListView(
          key: const ValueKey('report_center'),
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            PageHeader(
              title: l.rptCenter,
              actions: [
                SizedBox(
                  width: 320,
                  child: TextField(
                    key: const ValueKey('report_center_search'),
                    controller: _search,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: l.rptCenterHint,
                      prefixIcon: const Icon(Icons.search_rounded),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: LayoutBuilder(
                builder: (context, box) {
                  final cols = box.maxWidth >= 1200
                      ? 3
                      : box.maxWidth >= 760
                      ? 2
                      : 1;
                  const gap = 16.0;
                  final w = (box.maxWidth - gap * (cols - 1)) / cols;
                  if (shown.isEmpty) {
                    return EmptyState(
                      icon: Icons.search_off,
                      title: l.rptNoMatch,
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (q.isEmpty && (favs.isNotEmpty || recents.isNotEmpty))
                        Padding(
                          padding: const EdgeInsets.only(bottom: gap),
                          child: Wrap(
                            spacing: gap,
                            runSpacing: gap,
                            children: [
                              if (favs.isNotEmpty)
                                SizedBox(
                                  width: cols == 1
                                      ? w
                                      : (box.maxWidth - gap) / 2,
                                  child: _card(
                                    context,
                                    l,
                                    l.rptFavorites,
                                    favs,
                                    Icons.star_rounded,
                                  ),
                                ),
                              if (recents.isNotEmpty)
                                SizedBox(
                                  width: cols == 1
                                      ? w
                                      : (box.maxWidth - gap) / 2,
                                  child: _card(
                                    context,
                                    l,
                                    l.rptRecent,
                                    recents.take(5).toList(),
                                    Icons.history,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final c in ReportCategory.values)
                            if (shown.any((e) => e.category == c))
                              SizedBox(
                                width: w,
                                child: _card(context, l, categoryLabel(l, c), [
                                  for (final e in shown)
                                    if (e.category == c) e,
                                ], null),
                              ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(
    BuildContext context,
    AppLocalizations l,
    String title,
    List<ReportEntry> entries,
    IconData? icon,
  ) {
    final cs = Theme.of(context).colorScheme;
    return DesktopCard(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 8, bottom: 6),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: cs.primary),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
          for (final e in entries)
            InkWell(
              key: ValueKey('report_entry_${e.key}'),
              borderRadius: DesktopTokens.br,
              hoverColor: DesktopTokens.hoverOf(context),
              onTap: () => _open(e),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    Icon(e.icon, size: 20, color: cs.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  e.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (e.desktop) ...[
                                const SizedBox(width: 6),
                                StatusChip(
                                  label: l.rptDesktopLayout,
                                  tone: ChipTone.info,
                                ),
                              ],
                              if (e.pro != null) ...[
                                const SizedBox(width: 6),
                                const ProBadge(),
                              ],
                            ],
                          ),
                          Text(
                            e.description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: DesktopTokens.mutedOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: _favorites.contains(e.key)
                          ? l.rptUnpin
                          : l.rptPin,
                      onPressed: () => _toggle(e.key),
                      icon: Icon(
                        _favorites.contains(e.key)
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        size: 20,
                        color: _favorites.contains(e.key) ? cs.primary : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
