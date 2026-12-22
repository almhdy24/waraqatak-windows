# Windows reports audit (UX-2, step R0)

Every report reachable from the reports hub (`ReportsScreen.getReportCategories`)
and from accounting tools. "Converted" reports open in the shared desktop
report page (`lib/desktop/reports/report_scaffold.dart`) from the Report
Center (Ctrl+R); the others still open their existing screen from the Report
Center, unchanged. No accounting formula or query was changed: every
converted report calls the same function as before.

| Report | Data source (existing) | Current layout problems | Target desktop layout | Status |
|---|---|---|---|---|
| Receivables aging (customers) | `BusinessReportingService.getAgingReport(documentType: 'invoice')` | Card per customer, buckets stacked, no totals row on screen | Aging table: 0-30, 31-60, 61-90, 90+ (the service's buckets), sticky grand total, drill to customer | Converted (`aging_customers`) |
| Payables aging (suppliers) | same, `documentType: 'purchase'` | same | same | Converted (`aging_suppliers`) |
| Trial balance (inside Accounting) | `LedgerService.load` + `AccountingReports.trialBalance(to:)` | Tab inside a phone page, flat list | Account tree by type, collapsible groups with subtotals, balanced check, drill to ledger | Converted (`trial_balance`) |
| General ledger / account statement | `AccountingReports.generalLedger` | Pushed list, no opening/closing rows in a table | Ledger: date, number, description, debit, credit, balance with opening and closing rows | Converted (`ledger`) |
| Product performance / sales by item | `BusinessReportingService.getProductPerformance` | Cards and tabs, narrow | Grouped summary (group by category), chart panel, compare with previous period | Converted (`sales_by_product`) |
| Stock card | `InventoryService.getMovements` | Movement list without opening balance | Opening, in, out, running balance, closing | Converted (`stock_card`) |
| Accounting (income statement, balance sheet, journal) | `LedgerService.load`, `AccountingReports.incomeStatement/balanceSheet` | Tabs in one long screen | Statement tree page | Left as-is: several statements share one screen with its own currency switcher; split planned |
| Sales report | `DatabaseHelper.getDocumentsInPeriod`, `InventoryCostingService.getSalesReportWithCost` | Summary cards + list | Grouped by day/customer | Left as-is (time) |
| Daily closing | `BusinessReportingService.getDailyClosingSummary` | Phone sections | Cash report with signatures | Left as-is (time) |
| Purchases report | `BusinessReportingService.getPurchasesReport` | Cards + list | Grouped by supplier | Left as-is (time) |
| Customer / supplier report | `DatabaseHelper.getContactBalances` | List of balances | Balance table | Left as-is (time) |
| Payments report | `DatabaseHelper.getPaymentReport`, `getPaymentMethodCashFlow` | Sections | Grouped by method | Left as-is (time) |
| Inventory report / valuation | `BusinessReportingService.getInventoryReport` | List with filters stacked | Grouped by category | Left as-is (time) |
| Low stock | same | List | Table | Left as-is (time) |
| Stock movements | `DatabaseHelper.getAllProducts` + movements | Long list | Covered by the stock card | Left as-is |
| Advanced inventory analytics | custom queries inside the screen | Charts | — | Left as-is (no single report function to reuse) |
| Tax and discount | `BusinessReportingService.getTaxDiscountSummary` | Summary | Table | Left as-is (time) |
| VAT return | `VatReturnService.load` | Form-like page | Statement layout | Left as-is (time) |
| Cash flow | `CashFlowService.load` | Statement list | Statement tree | Left as-is (time) |
| Expense categories | `DatabaseHelper.getExpenseTotalsByCategory` | List | Grouped summary | Left as-is (time) |
| Accountant export | `AccountantExportService.build` | Export screen, not a report | — | Not a report view |
| Cash shifts | `DatabaseHelper.getCashShifts`, `computeCashShiftTotals` | Screen, not in hub | Cash report | Left as-is |

## Suggested ERP reports that do not exist (not built)

- Sales by customer and by salesperson (user) per period.
- Profit by document (invoice margin list).
- Item movement summary for all items (opening/in/out/closing per item in one table).
- Customer statement with running balance across invoices and receipts in one ledger (today the account ledger with a contact filter covers part of it).
- Comparative income statement (month by month columns).
