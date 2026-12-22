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
| `DocumentEditorLayout` | `editor/document_editor_layout.dart` | Lines + fixed totals panel, Ctrl+S, Insert, Ctrl+Shift+Delete, expected device-series number |
| `DesktopDashboard` | `dashboard/desktop_dashboard.dart` | Real data only |
| `SettingsTwoPane` | `settings/settings_two_pane.dart` | Searchable categories + section |
| `SyncConflictMarks` | `sync_marks.dart` | Marks documents edited on two devices in lists (read-only query) |

## Keyboard

Ctrl+K palette, Ctrl+N New menu, F2 new invoice, F4 quick sale, Ctrl+R report
center, Ctrl+F search the list, Ctrl+1…5 main sections, Ctrl+B sidebar, F5
refresh, Esc close the current window (asks about unsaved changes), F1 or
Ctrl+/ shortcut sheet. Editors: Ctrl+S save, Insert add line, Ctrl+Shift+Delete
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

| # | Feature | Status | How to try it |
|---|---|---|---|
| 1 | Document tabs | Done (`shell/workspace_tabs.dart`). New documents (F2, New menu, Ctrl+K) open in their own tab; dot for unsaved changes; Ctrl+Tab / Ctrl+Shift+Tab; Ctrl+W asks before closing unsaved work; the list of open tab kinds is restored on launch (empty documents, never unsaved content; Pro kinds are not reopened automatically) | F2 twice, type in one, Ctrl+Tab, Ctrl+W |
| 2 | Excel copy and paste | Done for the sales invoice (`editor/paste_lines.dart`): «لصق من Excel» / Ctrl+Shift+V reads tab-separated rows, a mapping preview picks the item (barcode, code or name), quantity and price columns, lines are added through the editor's add-line path, unmatched rows are reported. Every data table: Ctrl+C copies selected rows with headers; footer button exports CSV with UTF-8 BOM. Purchase and quotation paste: not wired yet | Copy 3 rows from Excel, open a new invoice, click «لصق من Excel» |
| 3 | Saved views and favourites | Partial: column widths, row density, last section and report parameters are remembered; named report presets and report favourites (pin) exist in the Report Center; Ctrl+K searches documents (number), customers and items with recents first. Named views for the document/customer/product lists: not done (their filters live inside the existing screens) | Ctrl+K then type a customer name |
| 4 | Keyboard cashier mode | Done inside the existing quick sale screen (same save path `DocumentService.createDocument(posSale: true)`): search/barcode field, numpad + / - change the last line, F4 customer, F8 amount received, F9 complete sale, Esc asks before leaving. F4 opens it from anywhere (F2 stays "new invoice" as Step 6 asks) | F4, scan or type a code, Enter, Num +, F9 |
| 5 | One-click backup | Done (`features/backup_now.dart`): sidebar footer and Ctrl+K «نسخ احتياطي الآن» run the existing encrypted desktop backup with progress, toast, last backup time, and a dashboard reminder after 7 days. Without a configured folder it opens Settings, where the native folder picker is used | Sidebar footer button |
| 6 | Quick tools | Calculator done (Ctrl+Alt+C, copy result). Customer statement lookup: Ctrl+K, type the name, Enter opens the customer with their statement. Undo toast: component exists (`DesktopToast(onUndo:)`); removing an editor line already asks for confirmation, so no undo was added there | Ctrl+Alt+C |
| 7 | Workspace persistence | Done: window size, position and maximized state (runner), sidebar collapsed, table density and column widths, last open section, open tab list | Close and reopen the app |
| 8 | System integration | Skipped: tray icon and native notifications need a new plugin (none in `pubspec.yaml`); "start with Windows" needs native registry code and a settings switch — left for a dedicated task to keep this branch presentation-only | — |
| 9 | Open a .waraq backup | Done in the app: a `.waraq` path passed on the command line opens the existing restore confirmation once the main window is up. Limitation: while the app is already running a second launch exits (single-instance mutex) without forwarding the file. Installer snippet below | `waraqatak.exe "D:\backup.waraq"` |
| 10 | Printing polish | Existing: print preview, remembered printer (documents and receipts separately), Ctrl+P "print again" on saved documents. Paper size per document type: not added | Open a saved invoice, Ctrl+P |

### Inno Setup snippet for the .waraq association (later installer task)

```ini
[Registry]
; Per-user association, no admin rights (HKCU).
Root: HKCU; Subkey: "Software\Classes\.waraq"; ValueType: string; ValueName: ""; ValueData: "Waraqatak.Backup"; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Classes\Waraqatak.Backup"; ValueType: string; ValueName: ""; ValueData: "Waraqatak backup"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\Waraqatak.Backup\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\waraqatak.exe,0"
Root: HKCU; Subkey: "Software\Classes\Waraqatak.Backup\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\waraqatak.exe"" ""%1"""

[Setup]
ChangesAssociations=yes
```
