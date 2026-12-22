# Windows UX audit (UX-2)

Base: `feat/windows-sync` at `78b6c07`. Work proceeds in this order, one commit
per area with CI green between areas: shell, document entry, list screens,
dashboard, reports, settings, sync screens, everything else.

Priority: P1 = every user sees it daily; P2 = weekly; P3 = setup/tools.

## Cross-cutting phone patterns found

| Pattern | Where | Desktop replacement |
|---|---|---|
| Bottom `NavigationBar` under 600 px | `main_shell.dart` | Removed. Sidebar at every width; the runner keeps the window at least ~1000x640 (clamped to the monitor) |
| Rail with five flat items, other areas as full-screen routes covering the rail | `main_shell.dart` | Sectioned sidebar (sales, purchases, stock, customers and suppliers, accounting, reports, settings); windows open in a content navigator beside it |
| "New document" as a modal list | `new_document_sheet.dart`, home | Toolbar **New** menu (Ctrl+N), command palette (Ctrl+K), F2 invoice |
| Full-width quick-action buttons and a shortcut tile row | `home_screen.dart` (standalone) | In the shell: dashboard card grid; actions live in the top bar |
| Sticky bottom total bar with Save | invoice, purchase, quotation editors | Fixed totals/payment side panel, Ctrl+S |
| One card per line item, stacked fields | `document_item_form.dart` | Row layout (one line per item) when the lines pane is wide |
| Centred app-bar titles, shadow on scroll | theme | Start-aligned title, 1 px bottom border, no shadow |
| Hidden scrollbars, slow tooltips | theme | Always-visible scrollbars, 500 ms tooltips |
| Pull-to-refresh | home | F5 refresh (pull gesture kept harmlessly for touch screens) |
| Floating snack bars across the whole width | theme | 420 px wide notices; `DesktopToast` at the bottom start corner for new desktop code |
| Window position remembered, size/maximized not complete, min 640x360 | runner | Min ~1000x640 clamped to the work area, maximized remembered, first run maximized on small screens |

## Dialogs and sheets

No `showModalBottomSheet` remains in `lib/` (checked with ripgrep). Dialogs
already use `showDesktopDialog`/`AlertDialog`; new desktop dialogs use
`DesktopDialog`, confirmations use `showConfirmDialog` (safe button focused),
side content uses `showSidePanel` (slides from the start edge).

## Screen inventory

| Screen | Kind | Phone-pattern problems | Target desktop pattern | Priority |
|---|---|---|---|---|
| `screens/create_return_screen.dart` | document entry | Single scrolling column, bottom total bar (phone pattern), item cards | Two-pane editor: lines + fixed totals/payment panel, Ctrl+S, Esc, Insert | P1 |
| `screens/custom_document_screen.dart` | document entry | Single scrolling column, bottom total bar (phone pattern), item cards | Two-pane editor: lines + fixed totals/payment panel, Ctrl+S, Esc, Insert | P1 |
| `screens/customers_screen.dart` | list | Old table without selection/resize/density; detail pushed below 840 px | AppDataTable with selection, copy, context menu, density, detail pane | P1 |
| `screens/documents_screen.dart` | list | Old table without selection/resize/density; detail pushed below 840 px | AppDataTable with selection, copy, context menu, density, detail pane | P1 |
| `screens/edit_document_screen.dart` | document entry | Single scrolling column, bottom total bar (phone pattern), item cards | Two-pane editor: lines + fixed totals/payment panel, Ctrl+S, Esc, Insert | P1 |
| `screens/home_screen.dart` | dashboard | Phone column of cards, full-width quick-action buttons, shortcut tile row, pull-to-refresh | Desktop card grid with real data, recent-documents table, sync card | P1 |
| `screens/invoice_screen.dart` | document entry | Single scrolling column, bottom total bar (phone pattern), item cards | Two-pane editor: lines + fixed totals/payment panel, Ctrl+S, Esc, Insert | P1 |
| `screens/main_shell.dart` | shell | Bottom navigation bar below 600 px, rail without sections, extra items as pushed full-screen routes | Sectioned start-side sidebar, top bar, Ctrl+K palette, content navigator | P1 |
| `screens/products_screen.dart` | list | Old table without selection/resize/density; detail pushed below 840 px | AppDataTable with selection, copy, context menu, density, detail pane | P1 |
| `screens/purchase_screen.dart` | document entry | Single scrolling column, bottom total bar (phone pattern), item cards | Two-pane editor: lines + fixed totals/payment panel, Ctrl+S, Esc, Insert | P1 |
| `screens/quotation_screen.dart` | document entry | Single scrolling column, bottom total bar (phone pattern), item cards | Two-pane editor: lines + fixed totals/payment panel, Ctrl+S, Esc, Insert | P1 |
| `screens/voucher_screen.dart` | document entry | Single scrolling column, bottom total bar (phone pattern), item cards | Two-pane editor: lines + fixed totals/payment panel, Ctrl+S, Esc, Insert | P1 |
| `screens/quick_sale_screen.dart` | pos | Own two-pane layout already; cart sheet on narrow widths | Keep layout; keyboard cashier mode (addendum) | P2 |
| `screens/reports/accountant_export_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/accounting_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/advanced_inventory_analytics_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/aging_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/cash_flow_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/customer_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/daily_closing_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/expense_categories_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/inventory_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/low_stock_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/payments_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/product_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/purchases_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/report_date_filter.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/sales_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/supplier_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/tax_discount_report_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports/vat_return_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/reports_screen.dart` | report | Filters as chips/rows stacked above lists; narrow centred column | Filters in one row, wide tables, print/export in header | P2 |
| `screens/settings_screen.dart` | settings | One long scrolling list of tiles | Two panes: searchable category list + section | P2 |
| `screens/sync/join_group_screen.dart` | sync | Phone-like stacked tiles | Desktop layout: 3-step pairing, devices table, side-by-side conflicts | P2 |
| `screens/sync/link_device_screen.dart` | sync | Phone-like stacked tiles | Desktop layout: 3-step pairing, devices table, side-by-side conflicts | P2 |
| `screens/sync/sync_screen.dart` | sync | Phone-like stacked tiles | Desktop layout: 3-step pairing, devices table, side-by-side conflicts | P2 |
| `screens/about_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/access/audit_trail_screen.dart` | access | Centred narrow forms and lists | Constrained forms; dialogs desktop-sized | P3 |
| `screens/access/multi_user_wizard_screen.dart` | access | Centred narrow forms and lists | Constrained forms; dialogs desktop-sized | P3 |
| `screens/access/pin_lock_screen.dart` | access | Centred narrow forms and lists | Constrained forms; dialogs desktop-sized | P3 |
| `screens/access/recovery_screen.dart` | access | Centred narrow forms and lists | Constrained forms; dialogs desktop-sized | P3 |
| `screens/access/roles_screen.dart` | access | Centred narrow forms and lists | Constrained forms; dialogs desktop-sized | P3 |
| `screens/access/user_form_screen.dart` | access | Centred narrow forms and lists | Constrained forms; dialogs desktop-sized | P3 |
| `screens/access/users_list_screen.dart` | access | Centred narrow forms and lists | Constrained forms; dialogs desktop-sized | P3 |
| `screens/accounting_tools_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/activation_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/attachments_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/audit_history_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/bank_reconciliation_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/barcode_scanner_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/batches_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/budgets_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/bulk_pricing_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/business_alerts_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/business_setup_screen.dart` | form | Single-column form, full-screen page | FormGrid two columns, labels above, Enter submits | P3 |
| `screens/cash_shift_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/chart_of_accounts_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/cheques_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/contact_form_screen.dart` | form | Single-column form, full-screen page | FormGrid two columns, labels above, Enter submits | P3 |
| `screens/csv_import_export_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/customer_detail_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/database_diagnostic_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/document_detail_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/employees_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/exchange_rates_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/feedback_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/fifo_valuation_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/financial_settings_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/fixed_assets_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/google_drive_backup_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/insights_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/installments_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/inventory_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/journal_diff_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/license_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/locked_feature_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/manual_journal_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/notifications_inbox_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/opening_balances_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/orders_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/payment_methods_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/pdf_customize_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/period_closing_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/price_history_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/product_form_screen.dart` | form | Single-column form, full-screen page | FormGrid two columns, labels above, Enter submits | P3 |
| `screens/splash_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/stock_movements_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/stocktake/stocktake_history_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/stocktake/stocktake_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/tax_profiles_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/transparency_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/warehouses_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
| `screens/year_end_closing_screen.dart` | tool | Narrow centred list/form, AppBar back button as only navigation | Opens beside the sidebar in the content area, constrained width | P3 |
