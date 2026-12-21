# Windows progress

1. Compared staged desktop source with main 9e0e076 and SDK tag. See WINDOWS_STATE.md.

2. Ported 1.6.2+38 and SDK 2.3.0, Windows config and MachineGuid. No push registration. Drive hidden and initialization blocked. Baseline main was populated concurrently with eb6d14b and legacy notes cf6291c.

3. Reused the Windows runner, HID and FFI changes. Added desktop exports, PDF preview, shortcuts, bounded overlays, PC licence text and inbox refresh. Baseline run 50756585185 built but failed the missing SQLite DLL check. Removed the system-only hook. Feature CI started in parallel with the remaining checks.

4. Recorded design questions only in WINDOWS_SECURITY_AND_SYNC_PLAN.md.

5. Added desktop navigation, MachineGuid, scanner and encrypted envelope tests plus Android cloud config, consent, whitelist, messages, guard and SQLite suites.

6. CI round 1, 50757454892. Analysis passed. Release failed in image 4.11.0 against archive 4.0.9. Pin image 4.9.2 and shard the full suite in round 2.

Round 2, 50758334257. Release and startup passed. Downloaded and checked both package names, portable contents and CI lock. Addressed path handling, LF, shared fixtures, camera test, viewport and focus failures.

Round 3, 50760815337. Analyzer, startup, release and three partitions passed. The remaining picker test left a warning timer pending. Added a dismissal assertion and advanced the test clock. Extended Ctrl+F to all searchable tabs, counted keyboard activity and removed temporary PDF copies on cancellation. Rechecked SDK tag and Android database parity.

Round 4, 50762672725. All six jobs passed on b048327. Verified the downloaded packages. Of 31 skips, ten access tests evaluated availability before setup. Require SQLite in those groups and rerun. The remaining skips are opt-in showcase captures.

Round 5, 50764361759 at ad1aa7f. All six jobs passed. 2,291 tests passed with only the 21 opt-in showcase cases skipped. Downloaded artifact 17421104048 and recorded SHA-256 values and limitations in WINDOWS_STATE.md. The follow-up commit updates only these two records. Next step is console provisioning and real PC acceptance in WINDOWS_SETUP.md.

Round 6, [50773223890](https://github.com/almhdy24/waraqatak-windows/actions/runs/50773223890) at 1548518. Rebuilt with the owner-supplied Windows Cloud config using a temporary Actions secret, since removed. All six jobs passed with 2,291 tests passed and 21 optional skips. Verified the client key by hash and every config field in the downloaded ZIP. CI checked the same asset after silent installation. No live activation or feedback transaction was tested.

## Desktop UX

Branched from 3c0d436. Replaced floating actions and sheets, added the shell toolbar, permission-aware navigation and shortcut help. CI uses the existing offline fallback for the UX branch.

Desktop CI 50836754000 passed test commands, analysis and packaging before cache cleanup was superseded. Run 50838949667 identified scaled toolbar overflow, duplicate help labels and a database API snapshot violation. Restored the database helper exactly, moved sorting into the screen and fixed the UI. Implemented opt-in desktop backups, position and Settings drop. See WINDOWS_UI_AUDIT.md and WINDOWS_BACKLOG.md.

Desktop run [50840582490](https://github.com/almhdy24/waraqatak-windows/actions/runs/50840582490) passed all six jobs at 989c2ab. The following commit 77b9f1e changed documentation only. The four groups passed 640, 564, 604 and 499 tests with 21 skipped. Verified ZIP integrity, placeholder, fonts, lock, runtime files, setup header and hashes. The release screenshot showed Arabic. Widget captures used placeholder glyphs, so the startup branch now loads test fonts.

## Startup and licence

Branched from 77b9f1e. Reviewed the server trial and licensing code and the SDK contracts. The Windows Cloud transport bounds requests, validates the configured endpoint, handles proxy settings and classifies failures. The activation cache uses server deadlines. The first-use gate includes owner restore, export and connection diagnostics. No SDK, schema, secret injection or Android changes.

The initial run 50842544609 was superseded. The partial logs showed an obsolete device fallback assertion, a stale paid-cache assertion and stock tests implicitly relying on a trial at first launch. The stock fixture now supplies an explicit server entitlement. Added loopback transport tests, origin and trial guards and startup widget tests. See SERVER_REQUIREMENTS.md and WINDOWS_SETUP.md for provisioning and physical checks.

## Build configuration

Run 50850754605 passed on the startup branch with the old placeholder. The release guard in 50894521278 then rejected a non-Windows configuration before compilation. After owner approval the repository secret was restored from the validated Windows artifact of 50773223890. The source ZIP matched its recorded SHA-256. See WINDOWS_BUILD_CONFIG.md for the release checks and diagnostic paths.

The configured [Windows build](https://github.com/almhdy24/waraqatak-windows/actions/runs/50895286005) at ed865eb passed all six jobs with 2,334 tests passed and 21 skipped. Verified the portable config against the schema and the installation against the injected asset. No production activation or trial requests were made.

## Branded installer

Created feat/windows-installer from ed865eb. Retained the AppId, per-user folder and executable product metadata used by path_provider. Added bilingual setup, seven artwork sizes, verified the Inno download and added install, upgrade, retained-data and explicit-removal checks. The initial compiler executable version check failed. The workflow now verifies the pinned distribution checksum and compiles the wizard without output before Flutter compilation.
