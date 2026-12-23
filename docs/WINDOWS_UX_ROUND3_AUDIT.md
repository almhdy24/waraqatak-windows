# Windows UX round 3: audit before the fixes

Base: `feat/windows-release` at `60ea57f` (tag `v1.7.0-beta.1`). This is the newest branch that holds all the desktop work: UX-2 (`feat/windows-desktop-ux2`), multi-arch and performance, interop, and the release review fixes. `tooling/site-screenshots-170` only adds the website screenshot driver, so it is not part of the base.

Evidence:
- `test/desktop_ux/round3_audit_test.dart`, run with `R3_PREFIX=before` in CI run 51207630927 (commit `82cc045`).
- Artifact `desktop-captures-ux-x64-windows-latest`. Every capture is named `r3-before-<screen>-<size>@<dpr>.png`.
- `r3-audit-before.txt` lists the overflow, exceptions, clipped text and sidebar reach that the test recorded.

Sizes are logical window sizes:
- 911x512@1.5: a 1366x768 laptop at 150%.
- 1092x614@1.25: the same laptop at 125%.
- 1280x720, 1366x768 and 1920x1080 at 100%.

## What the test recorded

- No layout overflow and no exception on any main screen at any size. The problems are density, spacing and reach, not crashes.
- Sidebar: it builds lazily and shows 10 entries at 911x512 and 12 at 1092x614. The other entries exist but are below the fold.
  - The thin scrollbar only appears after scrolling starts. Nothing on screen says the list continues, so Accounting, Reports and Settings look unreachable. This is problem 2 in the brief.
  - At 911x512 the sidebar is an icon rail. It has no section labels and no way to see a section's items without hovering each icon.
- Top bar: no clipped text was recorded, because the sync chip only renders when the PC is linked.
  - Investigating problem 7: the chip is a Material `ActionChip` inside a `Flexible`. An `ActionChip` does not ellipsize its label. When the top bar is narrow, the label is clipped on its start side, which is the right side in Arabic. «المزامنة تحتاج انتباهك» therefore loses its first characters and reads like «…تاج انتباهك».

## Per screen at 911x512 and 1092x614

| Screen | Problems seen in the captures |
|---|---|
| Home (dashboard) | **Spacing:** KPI cards in a `Wrap` of 3 columns with different heights. The "today's sales" card is shorter than its neighbours. Seven KPIs leave an orphan (payable alone in a row at 1366x768). **Noise:** the technical licence line (connection failure text, «تحقق مرة أخرى الآن», «فحص الاتصال») sits above the content. **Wasted space:** a full-width backup card with one sentence and a text button. The period filter is four large touch chips. Only two KPI rows fit at 911x512; recent documents and quick actions are below the fold. |
| Sidebar | Touch-sized items (38 px plus padding). In the rail, no labels or flyout. The section headings can't be collapsed. The footer takes 60 px. |
| Top bar | 56 px tall. A pill-shaped 48 px «جديد» button. The quick-sale and invoice buttons are icon-only below 900 px with no label. The search box keeps 420 px. |
| Documents, customers, products | Table rows are 44 px (comfortable) or 34 px. The page header and toolbar have 24 px side padding. Rows have no hand cursor, no hover actions and no copy-a-value option. |
| Invoice editor | The date card alone takes about 140 px. The fields are 56 px touch fields. Only the date and customer are visible above the fixed footer at 911x512. |
| Report center | The title is repeated: the app bar and the page header both say «مركز التقارير». The search field is 48 px. Badges are rounded pills. |
| Settings | 72 px list rows (touch list tiles). The licence card is 76 px. About 4 settings are visible at 911x512. |
| Sync home | Large touch buttons (48 px). The intro text spans the full width. |
| Command palette, shortcuts | Fit, but use comfortable row heights. |

## Across the app (problems 1, 4, 5)

- **Density (1):** the theme uses `VisualDensity.standard` and a 48 px `minTouchTarget` on every button. Fields use 16x14 padding and body text 14–16 with regular weight. Text scale is not clamped, so at 150% text scale the fonts grow on top of the Windows scaling.
- **Contrast (4):**
  - Page `#F8F7F3` against card white differs by only 1.07:1, and the card border `#E5E7EB` is faint, so cards blend into the page.
  - Secondary text `#6B7280` is 4.8:1 on white and 4.5:1 on the page. It is too pale at 12 px on a laptop LCD.
- **Mouse (5):**
  - Ripples (`InkRipple`) instead of hover and pressed states. Buttons have a 12 px radius and are 48 px tall.
  - No hand cursor on cards. There is no focus ring beyond the Material default.
  - Mouse drag scrolls lists on some screens instead of selecting text.

## Window (problem 8)

`windows/runner/win32_window.cpp` already clamps the saved size to the work area of the monitor under the saved top-left corner. Gaps:
- If the saved corner is on a removed monitor, the window falls back to (10, 10) on the primary monitor, but the saved size is not re-clamped to that monitor first.
- `WM_DPICHANGED` applies the suggested rectangle without clamping it to the new monitor's work area.
- There is no handling of `WM_DISPLAYCHANGE` (resolution change or a monitor removed while the app runs).
- Start-maximized applies only on the first run on a small screen.
- The minimum size is 1000x640, which is larger than the whole work area at 150% (911x512 logical).
