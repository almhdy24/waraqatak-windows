# Windows desktop UX system (UX-2)

Code lives in `lib/desktop/`; screens keep their logic and call these parts
through thin adapters (`DesktopTable`, `DocumentEditorLayout`,
`SettingsTwoPane`, `DesktopDashboard`).

## Tokens (`lib/desktop/desktop_tokens.dart`)

- Colours (from `AppTheme`): primary `#155E63`, accent `#6FC3B8` (fills and
  lines only, never text on light backgrounds), background `#F8F7F3`, surface
  `#FFFFFF`, text `#202124`, secondary text `#6B7280`, border `#E5E7EB`.
  The dark theme keeps working through the colour scheme.
- Font Tajawal, Western digits (`FormatUtils`), tabular figures in report
  tables.
- Flat: 1 px borders, radius 8 (controls) and 12 (cards), no gradients, no
  shadows except the command palette.
- Spacing grid 4/8: 4, 8, 12, 16, 20, 24, 32.
- Type scale: body 14, table 13, labels 12, titles 20, page titles 22.
- Window classes by width: compact < 1100, regular 1100-1599, wide >= 1600.
  Content is capped (1600 in the shell, 1440 for pages, 920 for forms).
- Minimum window ~1000x640 logical, capped to the monitor work area
  (1366x768 at 150% is only ~911x512, so layouts are also tested there).

## Components

| Component | File | Notes |
|---|---|---|
| Shell (`DesktopNavigation`) | `shell/desktop_shell.dart` | Sidebar + top bar + content navigator; windows open beside the sidebar |
| `SideNav` | `shell/side_nav.dart` | Start side (right in Arabic), sections, current highlight, collapse to icons (Ctrl+B, remembered) |
| Top bar | `shell/desktop_shell.dart` | Search/jump box (Ctrl+K), New menu (Ctrl+N), invoice (F2), quick sale (F4), sync chip, open-shift chip, user, shortcuts, notifications |
| `CommandPalette` | `shell/command_palette.dart` | Jump to any window, create any document, search a list |
| Shortcut sheet | `shell/shortcut_sheet.dart` | F1 / Ctrl+/ |
| `PageHeader`, `Toolbar`, `ShortcutHint` | `widgets/page_header.dart` | Breadcrumb, title, actions; keycaps always LTR |
| `AppDataTable` | `widgets/app_data_table.dart` | Sticky header, sort, resize, hover, checkbox selection with bulk bar, right-click menu, keyboard (arrows, Enter, Space, Ctrl+A, Ctrl+C, Shift+F10), density toggle (remembered), fixed row height virtualisation |
| `showSidePanel`, `DesktopDialog`, `showConfirmDialog` | `widgets/panels.dart` | Side panel slides from the start edge; confirm focuses the safe button |
| `FormGrid`, `DesktopCard`, `StatCard`, `StatusChip`, `EmptyState`, `ErrorState`, `Skeleton` | `widgets/blocks.dart` | |
| `DesktopToast` | `widgets/toast.dart` | Bottom-start notice with optional undo (UI actions only) |
| `DocumentEditorLayout` | `editor/document_editor_layout.dart` | Lines + fixed totals panel, Ctrl+S, Insert, Ctrl+Delete, expected device-series number |
| `DesktopDashboard` | `dashboard/desktop_dashboard.dart` | Real data only |
| `SettingsTwoPane` | `settings/settings_two_pane.dart` | Searchable categories + section |
| `SyncConflictMarks` | `sync_marks.dart` | Marks documents edited on two devices in lists (read-only query) |

## Keyboard

Ctrl+K palette, Ctrl+N New menu, F2 new invoice, F4 quick sale, Ctrl+R report
center, Ctrl+F search the list, Ctrl+1…5 main sections, Ctrl+B sidebar, F5
refresh, Esc close the current window (asks about unsaved changes), F1 or
Ctrl+/ shortcut sheet. Editors: Ctrl+S save, Insert add line, Ctrl+Delete
remove the current line, Tab/Enter next cell. Reports: Enter run, F5 refresh,
Ctrl+P print preview, Ctrl+E export CSV, Ctrl+C copy rows.

## Reports

- `ReportSpec` (`reports/report_model.dart`): columns, filters the report
  already supports, and a `load` that calls the report's existing function.
- `ReportScaffold`: parameter bar (presets today … this year, custom; filters;
  Run, Refresh, Reset; auto-run), KPI strip from the report's own totals,
  table with frozen first column, sticky grand total, sort, resize, column
  chooser, reorder and hide from the header menu, group-by with collapsible
  groups and subtotals, red negatives, chart panel (collapsed by default),
  compare with the previous period (same query run twice), saved presets,
  right-click (open, copy cell/row, export selection).
- Export: CSV with UTF-8 BOM through `CsvService.exportReportToCsv`. XLSX is
  not offered: no spreadsheet package is in `pubspec.yaml`.
- Print: `reports/report_pdf.dart` (A4/A3/A5/Letter, portrait/landscape,
  company name and logo, title, period, filters, printed by and time, column
  header repeated on every page, rows never split, grand total, page X of Y,
  signature lines for financial statements), then the existing print preview.
- Report Center: categories, search, favourites (reports and saved presets),
  recently opened.

## Rules

- Presentation only: no business logic, schema, accounting or sync change.
- Every new string goes through `lib/localization/*_strings.dart` and
  `docs/WINDOWS_TERMINOLOGY.md`; desktop wording («انقر», no touch gestures).
- Direction-implying icons use `AppIcons` or are chosen by direction.

## Desktop-only features

Tier A and B features (tabs workspace, paste from Excel, saved views,
cashier mode, one-click backup, quick tools, workspace persistence, system
integration, open .waraq, printing polish) are tracked in the final report
of the UX-2 task; this section lists the ones that shipped.
