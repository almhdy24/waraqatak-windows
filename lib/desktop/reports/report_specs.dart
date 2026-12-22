import 'package:flutter/material.dart';

import '../../database/database_helper.dart';
import '../../localization/app_localizations.dart';
import '../../localization/report_strings.dart';
import '../../screens/customer_detail_screen.dart';
import '../../screens/document_detail_screen.dart';
import '../../screens/product_form_screen.dart';
import '../../screens/reports/accounting_screen.dart';
import '../../screens/reports/aging_report_screen.dart';
import '../../screens/reports/product_report_screen.dart';
import '../../screens/stock_movements_screen.dart';
import '../../services/accounting/chart_of_accounts_service.dart';
import '../../services/accounting/ledger.dart';
import '../../services/accounting/ledger_service.dart';
import '../../services/access/permission_registry.dart';
import '../../services/access/screen_access_policy.dart';
import '../../services/business_reporting_service.dart';
import '../../services/feature_access.dart';
import '../../services/inventory_service.dart';
import 'report_model.dart';
import 'report_page.dart';

Future<void> _push(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

// Drill-down opens a screen only when this user may open that screen
// (report access does not imply access to documents, customers or items).
Future<void> openDocument(BuildContext context, int id) async {
  if (!ScreenAccessPolicy.canAccess(DocumentDetailScreen)) return;
  await _push(context, DocumentDetailScreen(documentId: id));
}

Future<void> openContact(BuildContext context, int id) async {
  if (!ScreenAccessPolicy.canAccess(CustomerDetailScreen)) return;
  final c = await DatabaseHelper.instance.getContactById(id);
  if (c != null && context.mounted) {
    await _push(context, CustomerDetailScreen(contact: c));
  }
}

Future<void> openProduct(BuildContext context, int id) async {
  if (!ScreenAccessPolicy.canAccess(ProductFormScreen)) return;
  final p = await DatabaseHelper.instance.getProductById(id);
  if (p != null && context.mounted) {
    await _push(context, ProductFormScreen(product: p));
  }
}

String accountTypeLabel(AppLocalizations l, AccountType t) => switch (t) {
  AccountType.asset => l.rptAssets,
  AccountType.liability => l.rptLiabilities,
  AccountType.equity => l.rptEquity,
  AccountType.revenue => l.rptIncome,
  AccountType.expense => l.rptExpenses,
};

// ------------------------------------------------------------------ aging

/// Receivables (invoice) or payables (purchase) aging, straight from
/// [BusinessReportingService.getAgingReport] (its own 0-30 / 31-60 / 61-90 /
/// 90+ buckets and its overall totals).
Future<ReportResult> loadAging(
  AppLocalizations l,
  String documentType,
  ReportParams p,
) async {
  final d = await BusinessReportingService.instance.getAgingReport(
    documentType: documentType,
    asOf: p.range.to,
  );
  final o = d.overall;
  return ReportResult(
    rows: [
      for (final c in d.contactItems)
        ReportRow(
          [
            c.contactName,
            c.phone ?? '',
            c.openDocumentCount,
            c.buckets.current0To30,
            c.buckets.days31To60,
            c.buckets.days61To90,
            c.buckets.days90Plus,
            c.buckets.total,
          ],
          onOpen: c.contactId == null
              ? null
              : (ctx) => openContact(ctx, c.contactId!),
        ),
    ],
    totals: [
      null,
      null,
      d.contactItems.fold<int>(0, (s, c) => s + c.openDocumentCount),
      o.current0To30,
      o.days31To60,
      o.days61To90,
      o.days90Plus,
      o.total,
    ],
    kpis: [
      ReportKpi(l.total, o.total),
      ReportKpi(l.rptBucketCurrent, o.current0To30),
      ReportKpi(l.rptBucket61, o.days61To90),
      ReportKpi(l.rptBucket90, o.days90Plus),
    ],
    chart: [for (final c in d.contactItems) (c.contactName, c.buckets.total)],
  );
}

List<ReportColumn> agingColumns(AppLocalizations l) => [
  ReportColumn('name', l.displayName, width: 220),
  ReportColumn('phone', l.phone, width: 130, visible: false),
  ReportColumn('docs', l.rptDocs, kind: ReportKind.number, width: 110),
  ReportColumn('b0', l.rptBucketCurrent, kind: ReportKind.money),
  ReportColumn('b31', l.rptBucket31, kind: ReportKind.money),
  ReportColumn('b61', l.rptBucket61, kind: ReportKind.money),
  ReportColumn('b90', l.rptBucket90, kind: ReportKind.money),
  ReportColumn('total', l.total, kind: ReportKind.money),
];

// ---------------------------------------------------------- trial balance

/// [AccountingReports.trialBalance] up to the chosen date (as the old
/// accounting screen does), shown as an account tree by type.
Future<ReportResult> loadTrialBalance(
  AppLocalizations l,
  ReportParams p,
) async {
  final book = await LedgerService.load();
  final tb = AccountingReports.trialBalance(book.entries, to: p.range.to);
  final rows = <ReportRow>[];
  for (final t in AccountType.values) {
    final group = [
      for (final r in tb.rows)
        if (r.account.type == t) r,
    ];
    if (group.isEmpty) continue;
    final key = t.name;
    rows.add(
      ReportRow(
        [accountTypeLabel(l, t), null, null, null, null],
        kind: ReportRowKind.group,
        groupKey: key,
      ),
    );
    for (final r in group) {
      rows.add(
        ReportRow(
          [
            r.account.code,
            l.accountName(r.account.code),
            r.debit,
            r.credit,
            r.balance,
          ],
          depth: 1,
          groupKey: key,
          onOpen: (ctx) => _push(
            ctx,
            ReportPage(
              spec: ledgerSpec(l),
              initialFilters: {'account': r.account.code},
            ),
          ),
        ),
      );
    }
    rows.add(
      ReportRow(
        [
          null,
          null,
          group.fold<double>(0, (s, r) => s + r.debit),
          group.fold<double>(0, (s, r) => s + r.credit),
          null,
        ],
        kind: ReportRowKind.subtotal,
        groupKey: key,
      ),
    );
  }
  return ReportResult(
    rows: rows,
    totals: [null, null, tb.totalDebit, tb.totalCredit, null],
    kpis: [
      ReportKpi(l.rptDebit, tb.totalDebit),
      ReportKpi(l.rptCredit, tb.totalCredit),
      ReportKpi(l.rptDifference, tb.totalDebit - tb.totalCredit),
    ],
    notice: tb.isBalanced ? l.rptBalanced : l.rptNotBalanced,
  );
}

// ------------------------------------------------------------------ ledger

Future<List<(String, String)>> _accountOptions(AppLocalizations l) async {
  await ChartOfAccountsService.load();
  return [
    for (final a in Accounts.chart)
      (a.code, '${a.code} · ${l.accountName(a.code)}'),
  ];
}

Future<List<(String, String)>> _contactOptions() async {
  final cs = await DatabaseHelper.instance.getAllContacts();
  return [
    for (final c in cs)
      if (c.id != null) ('${c.id}', c.name),
  ];
}

/// [AccountingReports.generalLedger] for one account (and optionally one
/// customer or supplier), with its own opening and closing balances.
Future<ReportResult> loadLedger(AppLocalizations l, ReportParams p) async {
  final code = p.filters['account'] ?? '';
  final book = await LedgerService.load();
  final account = Accounts.tryByCode(code);
  if (account == null) return const ReportResult(rows: []);
  final contact = int.tryParse(p.filters['contact'] ?? '');
  final gl = AccountingReports.generalLedger(
    book.entries,
    account,
    from: p.range.from,
    to: p.range.to,
    contactId: contact,
  );
  final debit = gl.lines.fold<double>(0, (s, x) => s + x.debit);
  final credit = gl.lines.fold<double>(0, (s, x) => s + x.credit);
  return ReportResult(
    rows: [
      ReportRow([
        p.range.from,
        null,
        l.rptOpening,
        null,
        null,
        gl.openingBalance,
      ], kind: ReportRowKind.opening),
      for (final x in gl.lines)
        ReportRow(
          [
            x.entry.date,
            x.entry.reference,
            entrySourceLabel(x.entry.source, l),
            x.debit,
            x.credit,
            x.runningBalance,
          ],
          onOpen: x.entry.documentId == null
              ? null
              : (ctx) => openDocument(ctx, x.entry.documentId!),
        ),
      ReportRow([
        p.range.to,
        null,
        l.rptClosing,
        null,
        null,
        gl.closingBalance,
      ], kind: ReportRowKind.closing),
    ],
    totals: [null, null, null, debit, credit, gl.closingBalance],
    kpis: [
      ReportKpi(l.rptOpening, gl.openingBalance),
      ReportKpi(l.rptDebit, debit),
      ReportKpi(l.rptCredit, credit),
      ReportKpi(l.rptClosing, gl.closingBalance),
    ],
  );
}

ReportSpec ledgerSpec(AppLocalizations l) => ReportSpec(
  id: 'ledger',
  title: l.rptLedger,
  description: l.rptLedgerDesc,
  icon: Icons.menu_book_outlined,
  category: ReportCategory.accounting,
  accessType: AccountingScreen,
  pro: Feature.advancedReports,
  signatures: true,
  filters: [
    ReportFilter(
      'account',
      l.rptAccount,
      () => _accountOptions(l),
      required: true,
    ),
    ReportFilter('contact', l.rptContact, _contactOptions),
  ],
  columns: [
    ReportColumn('date', l.date, kind: ReportKind.date, width: 120),
    ReportColumn('ref', l.documentNumber, width: 150),
    ReportColumn('desc', l.rptStatement, width: 200),
    ReportColumn('debit', l.rptDebit, kind: ReportKind.money),
    ReportColumn('credit', l.rptCredit, kind: ReportKind.money),
    ReportColumn(
      'balance',
      l.rptBalance,
      kind: ReportKind.money,
      summable: false,
    ),
  ],
  load: (p) => loadLedger(l, p),
);

// ---------------------------------------------------------- sales by item

/// [BusinessReportingService.getProductPerformance] with its own totals.
Future<ReportResult> loadSalesByProduct(
  AppLocalizations l,
  ReportParams p,
) async {
  final cat = p.filters['category'];
  final s = await BusinessReportingService.instance.getProductPerformance(
    from: p.range.from,
    to: p.range.to,
    category: cat == null || cat.isEmpty ? null : cat,
  );
  final items = [
    for (final i in s.items)
      if (i.salesQty != 0 || i.salesRevenue != 0) i,
  ];
  return ReportResult(
    rows: [
      for (final i in items)
        ReportRow([
          i.productName,
          (i.category ?? '').isEmpty ? l.rptUncategorized : i.category,
          i.salesQty,
          i.salesRevenue,
          i.cogs,
          i.grossProfit,
          i.profitMargin,
          i.currentStock,
        ], onOpen: (ctx) => openProduct(ctx, i.productId)),
    ],
    totals: [
      null,
      null,
      items.fold<double>(0, (t, i) => t + i.salesQty),
      s.totalSalesRevenue,
      s.totalCogs,
      s.totalGrossProfit,
      null,
      null,
    ],
    kpis: [
      ReportKpi(l.rptRevenue, s.totalSalesRevenue),
      ReportKpi(l.rptCost, s.totalCogs),
      ReportKpi(l.rptProfit, s.totalGrossProfit),
    ],
    chart: [for (final i in items) (i.productName, i.salesRevenue)],
  );
}

// -------------------------------------------------------------- stock card

Future<List<(String, String)>> _productOptions() async {
  final ps = await DatabaseHelper.instance.getAllProducts(type: 'product');
  return [
    for (final p in ps)
      if (p.id != null) ('${p.id}', p.name),
  ];
}

/// One item's movements ([InventoryService.getMovements]). Opening balance
/// is the sum of the movements before the period (stock is the sum of its
/// movements, the app's single-stock-writer rule); no other figure is
/// derived.
Future<ReportResult> loadStockCard(AppLocalizations l, ReportParams p) async {
  final id = int.tryParse(p.filters['product'] ?? '');
  if (id == null) return const ReportResult(rows: []);
  final all = (await InventoryService.getMovements(id)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  var balance = 0.0;
  for (final m in all) {
    if (m.date.isBefore(p.range.from)) balance += m.quantity;
  }
  final opening = balance;
  var inQty = 0.0;
  var outQty = 0.0;
  final rows = <ReportRow>[
    ReportRow([
      p.range.from,
      null,
      l.rptOpening,
      null,
      null,
      opening,
    ], kind: ReportRowKind.opening),
  ];
  for (final m in all) {
    if (m.date.isBefore(p.range.from) || m.date.isAfter(p.range.to)) continue;
    balance += m.quantity;
    if (m.quantity >= 0) {
      inQty += m.quantity;
    } else {
      outQty -= m.quantity;
    }
    rows.add(
      ReportRow(
        [
          m.date,
          m.referenceDocumentNumber ?? '',
          m.notes?.isNotEmpty == true ? m.notes : m.type,
          m.quantity >= 0 ? m.quantity : null,
          m.quantity < 0 ? -m.quantity : null,
          balance,
        ],
        onOpen: m.referenceDocumentId == null
            ? null
            : (ctx) => openDocument(ctx, m.referenceDocumentId!),
      ),
    );
  }
  rows.add(
    ReportRow([
      p.range.to,
      null,
      l.rptClosing,
      null,
      null,
      balance,
    ], kind: ReportRowKind.closing),
  );
  return ReportResult(
    rows: rows,
    totals: [null, null, null, inQty, outQty, balance],
    kpis: [
      ReportKpi(l.rptOpening, opening, kind: ReportKind.number),
      ReportKpi(l.rptIn, inQty, kind: ReportKind.number),
      ReportKpi(l.rptOut, outQty, kind: ReportKind.number),
      ReportKpi(l.rptClosing, balance, kind: ReportKind.number),
    ],
  );
}

/// The reports converted to the desktop report page.
List<ReportSpec> desktopReports(AppLocalizations l) => [
  ReportSpec(
    id: 'aging_customers',
    title: l.rptAgingCustomers,
    description: l.rptAgingCustomersDesc,
    icon: Icons.hourglass_bottom_rounded,
    category: ReportCategory.parties,
    accessType: AgingReportScreen,
    permission: PermissionRegistry.reportsViewReceivables,
    dateIsAsOf: true,
    columns: agingColumns(l),
    load: (p) => loadAging(l, 'invoice', p),
  ),
  ReportSpec(
    id: 'aging_suppliers',
    title: l.rptAgingSuppliers,
    description: l.rptAgingSuppliersDesc,
    icon: Icons.hourglass_top_rounded,
    category: ReportCategory.parties,
    accessType: AgingReportScreen,
    permission: PermissionRegistry.reportsViewReceivables,
    dateIsAsOf: true,
    columns: agingColumns(l),
    load: (p) => loadAging(l, 'purchase', p),
  ),
  ReportSpec(
    id: 'trial_balance',
    title: l.rptTrialBalance,
    description: l.rptTrialBalanceDesc,
    icon: Icons.balance_outlined,
    category: ReportCategory.accounting,
    accessType: AccountingScreen,
    pro: Feature.advancedReports,
    dateIsAsOf: true,
    signatures: true,
    columns: [
      ReportColumn('code', l.rptCode, width: 200),
      ReportColumn('name', l.rptAccount, width: 220),
      ReportColumn('debit', l.rptDebit, kind: ReportKind.money),
      ReportColumn('credit', l.rptCredit, kind: ReportKind.money),
      ReportColumn(
        'balance',
        l.rptBalance,
        kind: ReportKind.money,
        summable: false,
      ),
    ],
    load: (p) => loadTrialBalance(l, p),
  ),
  ledgerSpec(l),
  ReportSpec(
    id: 'sales_by_product',
    title: l.rptSalesByProduct,
    description: l.rptSalesByProductDesc,
    icon: Icons.inventory_outlined,
    category: ReportCategory.sales,
    accessType: ProductReportScreen,
    pro: Feature.advancedReports,
    comparable: true,
    landscape: true,
    filters: [
      ReportFilter(
        'category',
        l.rptCategory,
        () async => [
          for (final c in await DatabaseHelper.instance.getProductCategories())
            (c, c),
        ],
      ),
    ],
    columns: [
      ReportColumn('name', l.rptProduct, width: 220),
      ReportColumn('category', l.rptCategory, width: 140, groupable: true),
      ReportColumn('qty', l.rptQty, kind: ReportKind.number, width: 110),
      ReportColumn('revenue', l.rptRevenue, kind: ReportKind.money),
      ReportColumn('cost', l.rptCost, kind: ReportKind.money),
      ReportColumn('profit', l.rptProfit, kind: ReportKind.money),
      ReportColumn(
        'margin',
        l.rptMargin,
        kind: ReportKind.number,
        width: 110,
        summable: false,
      ),
      ReportColumn(
        'stock',
        l.rptStockNow,
        kind: ReportKind.number,
        width: 120,
        summable: false,
      ),
    ],
    load: (p) => loadSalesByProduct(l, p),
  ),
  ReportSpec(
    id: 'stock_card',
    title: l.rptStockCard,
    description: l.rptStockCardDesc,
    icon: Icons.inventory_2_outlined,
    category: ReportCategory.stock,
    accessType: StockMovementsScreen,
    pro: Feature.inventory,
    filters: [
      ReportFilter('product', l.rptProduct, _productOptions, required: true),
    ],
    columns: [
      ReportColumn('date', l.date, kind: ReportKind.date, width: 120),
      ReportColumn('ref', l.documentNumber, width: 150),
      ReportColumn('desc', l.rptStatement, width: 200),
      ReportColumn('in', l.rptIn, kind: ReportKind.number, width: 110),
      ReportColumn('out', l.rptOut, kind: ReportKind.number, width: 110),
      ReportColumn(
        'balance',
        l.rptBalance,
        kind: ReportKind.number,
        width: 120,
        summable: false,
      ),
    ],
    load: (p) => loadStockCard(l, p),
  ),
];
