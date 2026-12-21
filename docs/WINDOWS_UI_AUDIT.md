# Windows UI inventory

Static inventory by source file. Counts include builders and call sites, not every runtime branch. The rows cover screens, reusable controls and other UI presenters. Dialogs include alerts, simple choices and desktop picker routes. States count explicit empty, loading and error components. A zero can indicate inline or inherited presentation. This is not a claim of interactive coverage.

| File | Dialogs | Menus | States | Toolbar actions | Layout or follow-up |
|---|---|---|---|---|---|
| `lib/screens/about_screen.dart` | 1 | 0 | 0 | 0 | bounded width, local breakpoints, scroll view, list |
| `lib/screens/access/audit_trail_screen.dart` | 2 | 0 | 3 | 0 | bounded width, scroll view, list |
| `lib/screens/access/multi_user_wizard_screen.dart` | 1 | 0 | 1 | 0 | bounded width, scroll view |
| `lib/screens/access/pin_lock_screen.dart` | 2 | 0 | 2 | 0 | bounded width, local breakpoints, centered picker, scroll view, list |
| `lib/screens/access/recovery_screen.dart` | 0 | 0 | 1 | 0 | bounded width, scroll view |
| `lib/screens/access/roles_screen.dart` | 2 | 0 | 1 | 1 | bounded width, centered picker, list |
| `lib/screens/access/user_form_screen.dart` | 2 | 1 | 2 | 0 | bounded width, centered picker, list |
| `lib/screens/access/users_list_screen.dart` | 4 | 1 | 2 | 1 | bounded width, list |
| `lib/screens/accounting_tools_screen.dart` | 0 | 0 | 0 | 0 | bounded width, list |
| `lib/screens/activation_screen.dart` | 0 | 0 | 0 | 0 | bounded width, scroll view |
| `lib/screens/attachments_screen.dart` | 0 | 0 | 3 | 1 | bounded width, list |
| `lib/screens/audit_history_screen.dart` | 2 | 0 | 2 | 0 | bounded width, scroll view, list |
| `lib/screens/bank_reconciliation_screen.dart` | 4 | 1 | 4 | 1 | bounded width, local breakpoints, scroll view, list |
| `lib/screens/barcode_scanner_screen.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/screens/batches_screen.dart` | 3 | 2 | 2 | 1 | bounded width, scroll view, list |
| `lib/screens/budgets_screen.dart` | 1 | 2 | 2 | 1 | bounded width, list |
| `lib/screens/bulk_pricing_screen.dart` | 1 | 3 | 2 | 0 | bounded width, scroll view, list |
| `lib/screens/business_alerts_screen.dart` | 1 | 0 | 3 | 0 | bounded width, scroll view, list |
| `lib/screens/business_setup_screen.dart` | 2 | 1 | 3 | 0 | bounded width, scroll view, list |
| `lib/screens/cash_shift_screen.dart` | 1 | 0 | 2 | 0 | bounded width, scroll view, list |
| `lib/screens/chart_of_accounts_screen.dart` | 2 | 1 | 2 | 1 | bounded width, scroll view, list |
| `lib/screens/cheques_screen.dart` | 5 | 3 | 3 | 1 | bounded width, scroll view, list |
| `lib/screens/contact_form_screen.dart` | 1 | 2 | 1 | 0 | bounded width, list |
| `lib/screens/create_return_screen.dart` | 1 | 1 | 2 | 0 | bounded width, list |
| `lib/screens/csv_import_export_screen.dart` | 1 | 1 | 1 | 0 | bounded width, scroll view, list |
| `lib/screens/custom_document_screen.dart` | 2 | 0 | 1 | 0 | bounded width, list |
| `lib/screens/customer_detail_screen.dart` | 0 | 0 | 3 | 0 | bounded width, list |
| `lib/screens/customers_screen.dart` | 2 | 1 | 5 | 1 | sortable rows, bounded width, two panes, list |
| `lib/screens/database_diagnostic_screen.dart` | 10 | 0 | 1 | 0 | bounded width, centered picker, scroll view, list |
| `lib/screens/document_detail_screen.dart` | 7 | 1 | 1 | 3 | bounded width, centered picker, list |
| `lib/screens/documents_screen.dart` | 2 | 0 | 6 | 1 | sortable rows, bounded width, two panes, centered picker, scroll view, list |
| `lib/screens/edit_document_screen.dart` | 4 | 0 | 3 | 0 | bounded width, list |
| `lib/screens/employees_screen.dart` | 1 | 1 | 2 | 1 | bounded width, list |
| `lib/screens/exchange_rates_screen.dart` | 5 | 3 | 4 | 1 | bounded width, centered picker, scroll view, list |
| `lib/screens/feedback_screen.dart` | 0 | 0 | 0 | 0 | bounded width, list |
| `lib/screens/fifo_valuation_screen.dart` | 0 | 0 | 2 | 0 | bounded width, list |
| `lib/screens/financial_settings_screen.dart` | 0 | 1 | 2 | 0 | bounded width, list |
| `lib/screens/fixed_assets_screen.dart` | 6 | 3 | 3 | 1 | bounded width, scroll view, list |
| `lib/screens/google_drive_backup_screen.dart` | 3 | 1 | 1 | 0 | bounded width, local breakpoints, list |
| `lib/screens/home_screen.dart` | 0 | 0 | 3 | 1 | bounded width, local breakpoints, scroll view |
| `lib/screens/insights_screen.dart` | 0 | 0 | 2 | 0 | bounded width, list |
| `lib/screens/installments_screen.dart` | 0 | 0 | 3 | 0 | bounded width, list |
| `lib/screens/inventory_screen.dart` | 2 | 2 | 2 | 0 | bounded width, centered picker, scroll view, list |
| `lib/screens/invoice_screen.dart` | 3 | 0 | 1 | 0 | bounded width, persistent controls, list |
| `lib/screens/journal_diff_screen.dart` | 1 | 0 | 1 | 0 | bounded width, list |
| `lib/screens/license_screen.dart` | 0 | 0 | 1 | 0 | bounded width, list |
| `lib/screens/locked_feature_screen.dart` | 0 | 0 | 0 | 0 | bounded width, local breakpoints, scroll view |
| `lib/screens/main_shell.dart` | 1 | 0 | 0 | 0 | bounded width, persistent controls, sidebar |
| `lib/screens/manual_journal_screen.dart` | 3 | 0 | 3 | 1 | bounded width, centered picker, list |
| `lib/screens/notifications_inbox_screen.dart` | 4 | 1 | 1 | 0 | bounded width, centered picker, alternate input review, scroll view, list |
| `lib/screens/opening_balances_screen.dart` | 2 | 0 | 2 | 0 | bounded width, list |
| `lib/screens/orders_screen.dart` | 1 | 3 | 2 | 1 | bounded width, scroll view, list |
| `lib/screens/payment_methods_screen.dart` | 5 | 1 | 2 | 1 | bounded width, scroll view, list |
| `lib/screens/pdf_customize_screen.dart` | 1 | 0 | 1 | 0 | local breakpoints, list |
| `lib/screens/period_closing_screen.dart` | 1 | 0 | 1 | 0 | bounded width, list |
| `lib/screens/price_history_screen.dart` | 0 | 0 | 3 | 0 | bounded width, list |
| `lib/screens/product_form_screen.dart` | 5 | 1 | 1 | 0 | bounded width, local breakpoints, persistent controls, scroll view, list |
| `lib/screens/products_screen.dart` | 2 | 2 | 4 | 1 | sortable rows, bounded width, list |
| `lib/screens/purchase_screen.dart` | 2 | 0 | 1 | 0 | bounded width, persistent controls, list |
| `lib/screens/quick_sale_screen.dart` | 8 | 1 | 2 | 0 | centered picker, alternate input review, scroll view, list |
| `lib/screens/quotation_screen.dart` | 3 | 0 | 1 | 0 | bounded width, persistent controls, list |
| `lib/screens/reports/accountant_export_screen.dart` | 1 | 0 | 0 | 0 | bounded width, list |
| `lib/screens/reports/accounting_screen.dart` | 1 | 1 | 2 | 0 | bounded width, centered picker, scroll view, list |
| `lib/screens/reports/advanced_inventory_analytics_screen.dart` | 0 | 1 | 2 | 0 | bounded width, list |
| `lib/screens/reports/aging_report_screen.dart` | 0 | 0 | 3 | 0 | bounded width, local breakpoints, list |
| `lib/screens/reports/cash_flow_screen.dart` | 1 | 0 | 2 | 0 | bounded width, list |
| `lib/screens/reports/customer_report_screen.dart` | 0 | 0 | 3 | 0 | bounded width, list |
| `lib/screens/reports/daily_closing_report_screen.dart` | 0 | 0 | 3 | 0 | bounded width, local breakpoints, list |
| `lib/screens/reports/expense_categories_report_screen.dart` | 1 | 0 | 3 | 0 | bounded width, list |
| `lib/screens/reports/inventory_report_screen.dart` | 2 | 1 | 1 | 0 | bounded width, list |
| `lib/screens/reports/low_stock_report_screen.dart` | 0 | 1 | 3 | 0 | bounded width, scroll view, list |
| `lib/screens/reports/payments_report_screen.dart` | 1 | 0 | 1 | 0 | bounded width, scroll view, list |
| `lib/screens/reports/product_report_screen.dart` | 0 | 2 | 1 | 0 | bounded width, list |
| `lib/screens/reports/purchases_report_screen.dart` | 0 | 3 | 3 | 0 | bounded width, list |
| `lib/screens/reports/report_date_filter.dart` | 0 | 0 | 0 | 0 | scroll view |
| `lib/screens/reports/reports_date_scope.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/screens/reports/sales_report_screen.dart` | 0 | 0 | 4 | 0 | bounded width, list |
| `lib/screens/reports/supplier_report_screen.dart` | 0 | 0 | 4 | 0 | bounded width, list |
| `lib/screens/reports/tax_discount_report_screen.dart` | 0 | 0 | 3 | 0 | bounded width, list |
| `lib/screens/reports/vat_return_screen.dart` | 1 | 0 | 2 | 0 | bounded width, list |
| `lib/screens/reports_screen.dart` | 0 | 0 | 0 | 0 | bounded width, list |
| `lib/screens/settings_screen.dart` | 2 | 1 | 0 | 0 | bounded width, list |
| `lib/screens/splash_screen.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/screens/stock_movements_screen.dart` | 2 | 0 | 3 | 0 | bounded width, centered picker, list |
| `lib/screens/stocktake/stocktake_history_screen.dart` | 0 | 0 | 3 | 0 | bounded width, list |
| `lib/screens/stocktake/stocktake_screen.dart` | 4 | 3 | 2 | 0 | bounded width, scroll view, list |
| `lib/screens/tax_profiles_screen.dart` | 3 | 2 | 2 | 1 | bounded width, scroll view, list |
| `lib/screens/transparency_screen.dart` | 0 | 0 | 0 | 0 | bounded width, list |
| `lib/screens/voucher_screen.dart` | 2 | 1 | 2 | 0 | bounded width, list |
| `lib/screens/warehouses_screen.dart` | 2 | 4 | 2 | 1 | bounded width, list |
| `lib/screens/year_end_closing_screen.dart` | 1 | 0 | 2 | 0 | bounded width, list |
| `lib/widgets/access/access_denied_view.dart` | 0 | 0 | 0 | 0 | scroll view |
| `lib/widgets/access/permission_gate.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/access/pin_keypad.dart` | 1 | 0 | 0 | 0 | alternate input review |
| `lib/widgets/access/screen_access_gate.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/access/sensitive_action_gate.dart` | 3 | 0 | 1 | 0 | parent layout or custom presentation |
| `lib/widgets/activation_key_input_widget.dart` | 0 | 0 | 1 | 0 | parent layout or custom presentation |
| `lib/widgets/amount_field.dart` | 0 | 0 | 0 | 0 | scroll view |
| `lib/widgets/analytics_notice_dialog.dart` | 1 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_amount_text.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_confirm_dialog.dart` | 1 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_date_picker.dart` | 2 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_design_tokens.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_empty_state.dart` | 0 | 0 | 1 | 0 | scroll view |
| `lib/widgets/app_error_state.dart` | 0 | 0 | 1 | 0 | scroll view |
| `lib/widgets/app_icons.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_loading_view.dart` | 0 | 0 | 2 | 0 | parent layout or custom presentation |
| `lib/widgets/app_metric_card.dart` | 0 | 0 | 0 | 0 | local breakpoints |
| `lib/widgets/app_percentage_bar.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_search_bar.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_section_header.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_snackbar.dart` | 0 | 0 | 1 | 0 | parent layout or custom presentation |
| `lib/widgets/app_status_colors.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/app_totals_card.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/apply_deposit_dialog.dart` | 1 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/backup_password_dialog.dart` | 3 | 0 | 2 | 0 | scroll view |
| `lib/widgets/cancel_paid_document_dialog.dart` | 2 | 0 | 0 | 0 | scroll view |
| `lib/widgets/connection_check.dart` | 0 | 0 | 0 | 0 | list |
| `lib/widgets/contact_autocomplete_field.dart` | 1 | 0 | 0 | 0 | list |
| `lib/widgets/credit_limit_prompt.dart` | 2 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/customer_statement_dialog.dart` | 1 | 0 | 2 | 0 | centered picker, scroll view |
| `lib/widgets/desktop_controls.dart` | 2 | 0 | 0 | 1 | centered picker |
| `lib/widgets/desktop_pdf_preview.dart` | 1 | 1 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/desktop_table.dart` | 0 | 2 | 0 | 0 | sortable rows, local breakpoints, list |
| `lib/widgets/device_fingerprint_tile.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/discount_input_field.dart` | 0 | 1 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/document_date_field.dart` | 1 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/document_item_form.dart` | 1 | 0 | 0 | 0 | scroll view |
| `lib/widgets/full_screen_image_viewer.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/installment_plan_dialog.dart` | 2 | 1 | 0 | 0 | scroll view |
| `lib/widgets/journal_switch_prompt.dart` | 1 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/master_detail_layout.dart` | 0 | 0 | 0 | 0 | two panes, local breakpoints |
| `lib/widgets/new_document_sheet.dart` | 1 | 0 | 0 | 0 | centered picker, scroll view |
| `lib/widgets/pos_product_tile.dart` | 0 | 0 | 0 | 0 | local breakpoints, alternate input review |
| `lib/widgets/pro_upgrade_sheet.dart` | 1 | 0 | 0 | 0 | centered picker, scroll view |
| `lib/widgets/product_autocomplete_field.dart` | 0 | 0 | 0 | 0 | list |
| `lib/widgets/product_image_picker.dart` | 1 | 0 | 1 | 0 | centered picker |
| `lib/widgets/product_image_thumbnail.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/reference_pricing_widgets.dart` | 0 | 1 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/report_export_menu.dart` | 1 | 0 | 0 | 0 | centered picker |
| `lib/widgets/responsive.dart` | 0 | 0 | 0 | 0 | bounded width, local breakpoints |
| `lib/widgets/seal_editor_overlay.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/startup_gate.dart` | 0 | 0 | 0 | 0 | local breakpoints, scroll view |
| `lib/widgets/status_badge.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
| `lib/widgets/support_guidance_card.dart` | 0 | 0 | 0 | 0 | parent layout or custom presentation |
