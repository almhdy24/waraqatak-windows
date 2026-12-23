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

## Round 3: small laptops, density, grid, mouse (UX-3)

The audit and the "before" screenshots are in `docs/WINDOWS_UX_ROUND3_AUDIT.md`. Target windows are 1366x768 at 150% and 125%, which give 911x512 and 1092x614 logical px.

### Density (`lib/desktop/desktop_density.dart`, `lib/desktop/desktop_theme.dart`)

- `DesktopFrame` wraps the whole app in `MaterialApp.builder`.
  - It picks the density from the logical window size and the setting.
  - It applies `DesktopTheme`, clamps the Windows text scale and sets `DesktopScrollBehavior`.
- Density setting: Settings › «كثافة العرض», with three values. It is remembered per PC (pref `desktop_density`).
  - «تلقائي» (auto): comfortable only from 1440x860; compact below.
  - «مريحة» (comfortable).
  - «مضغوطة» (compact).
- Sizes per density:

| | Compact | Comfortable |
|---|---|---|
| Body text | 13.5 (weight 500, Tajawal Medium) | 14 |
| Table rows | 28 (tight) or 32 | 34 or 44 |
| Controls (buttons, fields) | 32 | 36 |
| Sidebar item | 32 | 36 |
| Top bar | 48 | 56 |
| Page side padding / card padding | 12 / 12 | 20 / 16 |
| Grid gutter | 12 | 16 |

- Text scale from the Windows setting is clamped to 0.9–1.15 in compact and 0.9–1.3 in comfortable, so fonts do not grow on top of the display scaling.
- The minimum window is 900x560. It is smaller still when the monitor work area is smaller.

### Grid and dashboard (`lib/desktop/dashboard/desktop_dashboard.dart`)

- Zone 1 holds the four period KPIs: sales, purchases, received and paid. The cards are equal in width and height, 4, 2 or 1 per row (`kpiColumns`), so a card is never alone in a row.
- Zone 2 has the recent documents (8 columns) beside the figures card (4 columns) and one uniform command grid.
  - The figures card shows today's sales, owed to you and you owe.
  - The command grid has equal cells, each with an icon, a label and its shortcut.
  - Both sides share the same top and bottom edges. Below 860 px they stack.
- Zone 3 holds the status cards (stock, alerts, device linking) at equal width and height.
- Notices use `NoticeBar`: one line that always says what it means and offers what to do. An empty message renders nothing.
- The technical licence and connection lines moved to the top-bar licence popover and to Settings › «التفعيل والترخيص».
- The period is a compact segmented control plus a custom-range button.

### Tokens (desktop variants, same teal)

| Token | Value | Contrast |
|---|---|---|
| Page | `#EEF1F4` | Cards stand out by surface and border |
| Card surface | `#FFFFFF` | |
| Card border | `#D5DBE1` | 1.23:1 on page (non-text) |
| Field and outlined-button border | `#848F9B` | 3.3:1 on white |
| Text | `#1F2328` | 13.9:1 on page |
| Secondary text | `#4B5563` | 7.6:1 on white, 6.7:1 on page |
| Primary (actions) | `#155E63` | 7.5:1 on white |
| Danger chip (light) | `#B91C1C` | 5.5:1 on its own tint |

There are no translucent, blurred or gradient surfaces. `test/desktop_ux/round3_test.dart` checks every pair.

### Mouse rules

- Buttons:
  - Rectangular with a 6 px radius, 28–36 px high.
  - Hover tint 8%, pressed 16%, and a 2 px primary ring on keyboard focus.
  - No ripple (`NoSplash`), and a hand cursor on everything clickable.
- Icon-only buttons always have an Arabic tooltip, shown after 500 ms.
- Tables:
  - A hand cursor on rows. Hovering a row reveals its menu button («خيارات الصف»).
  - Right-click shows the row actions, «فتح في تبويب جديد» and «نسخ «column»». The copy item copies the value of the cell under the mouse.
  - Ctrl+click or middle-click opens the row in a new tab. Enter opens the focused row.
  - Column edges show the resize cursor.
- Recent documents on home: right-click offers open, open in a new tab and copy number. Ctrl+click and middle-click open a new tab.
- Dashboard figures: right-click copies the value. The figures card is selectable (`SelectionArea`).
- Scrolling:
  - The mouse wheel and the trackpad scroll. Dragging with the mouse does not scroll, so it can select text.
  - Scrollbars are always visible: 6 px, widening to 10 px on hover.

### Sidebar (`lib/desktop/shell/side_nav.dart`)

- It animates (180 ms) between the full list and a 56 px icon rail.
  - Toggle with its button, Ctrl+B or a double-click on the header.
  - Right-click the header for «تلقائي حسب عرض النافذة».
- Below 1100 px it shows the rail automatically, unless the user pinned a state. Pinned is remembered.
- The list scrolls with a visible scrollbar and the footer (backup) stays pinned. Every entry is reachable at 911x512, which is tested.
- Section headings fold and unfold their items, and the folded sections are remembered.
- The expanded width can be dragged between 200 and 320 px and is remembered.
- In rail mode, each icon has a tooltip with its label and shortcut. Hovering a section opens a flyout with its labelled items.
- Arrow keys move between items and Enter opens one.

### Top bar

- «فاتورة F2» and «بيع سريع F4» show their labels and shortcut hints while the bar is at least 760 or 860 px wide. When narrower they become icons with tooltips.
- The sync status and licence status are buttons that open popovers with the details. The sync status shows either the whole label or the icon only, so a label is never clipped. This replaces the `ActionChip` that clipped «المزامنة تحتاج انتباهك» on narrow bars.

### Window (`windows/runner/window_placement.h`)

- On startup the saved rectangle is placed on the monitor it overlaps most. If it overlaps none (for example, its monitor was removed), it goes to the nearest monitor, or the primary one.
- It is then clamped inside that monitor's work area, without dropping below the minimum unless the work area itself is smaller.
- Work areas under 1280x760 logical always start maximized.
- `WM_DPICHANGED` and `WM_DISPLAYCHANGE` re-clamp the window.
- Unit tests in `windows/runner/test/window_placement_test.cpp` run in CI (x64 build jobs).

### Round 3 follow-ups (after the deep review)

- **Document editors** (invoice, purchase, quotation):
  - Two panes from 900 px. On small windows the lines stay table rows, using narrower quantity, price and total columns (72, 100 and 96 px) and 12 px padding.
  - The grand total is pinned above Save.
  - The date is one row: a date button plus «اليوم» / «أمس».
  - The barcode scan button sits beside the product field in row mode.
- **Lists with a detail pane:**
  - On compact windows the list takes the full width until an item is selected. The list keeps its place in the widget tree, so its search text and scroll position survive.
  - The customer detail has a close bar and closes with Esc.
  - Documents open in a new tab with Ctrl+click, middle-click or «فتح في تبويب جديد».
- **Tables:** the hover row-menu button has a 32 px column of its own.
- **Settings:** two panes (search and categories) from 760 px. While searching, a clicked category is shown alone.
- **Reports:** on windows too short for the chart, a notice («الرسم البياني يحتاج نافذة أطول…») replaces it and the table keeps the height.
- **Status colours in the top bar:**
  - Sync: red when it needs attention, amber when paused or offline, green when working.
  - Licence: amber for any state that limits the app.
- **Disabled buttons** use the Material disabled colours.

### Display settings (`lib/desktop/display_settings.dart`)

Settings › Appearance › Display. These are remembered per PC.

| Setting | Values | Effect |
|---|---|---|
| «حجم الواجهة» (interface size) | 90%, 100%, 110%, 125%, 150% | The app is laid out at window size ÷ zoom and scaled to fill the window, like browser zoom. Density follows the zoomed size, so 150% on a 1366x768 window lays out as 911x512 compact. Shortcuts: Ctrl+= or Ctrl+Num+ (larger), Ctrl+- or Ctrl+Num- (smaller), Ctrl+0 (100%). |
| «حجم الخط» (text size) | 90%, 100%, 115%, 130% | Multiplies the Windows text scale after the density clamp. |
| «نوع الخط» (font) | Tajawal (default), Windows font (Segoe UI) | Rebuilds the theme with the chosen family. |

«استعادة الإعدادات الافتراضية» resets all three. `test/desktop_ux/display_settings_test.dart` covers:
- the zoom geometry and density;
- the keyboard steps;
- the text and font choices;
- the main screens at 150% with 130% text, at 125% with 115% text, and at 90% with 90% text;
- the settings section.
