# Waraqatak for Windows 1.7.0, build 44

**Candidate only. Stable approval pending.** Build 43 already has public download checksums. This candidate uses a new build number to preserve those files. The target marketing version stays at 1.7.0, and the Windows file version advances to 1.7.0.44. Device sync remains experimental.

## Draft release notes

- Linked restores protect unsent changes and stop if safe recovery cannot be confirmed. Sync retries key rotation if secure storage fails.

- Closing the app checks open editors together. Return to work keeps your tabs open. Exit without saving discards the changes you approved.
- The app shows progress while finishing the exit backup. If the backup fails or takes too long, you can return to work or exit without a new backup.
- Backups saved to a local file are read back before success is recorded. If startup fails, the app displays recovery guidance in Arabic and English.
- The cloud client handles malformed gateway replies and server retry instructions more reliably.

## ملاحظات الإصدار المقترحة

- تحمي الاستعادة التغييرات التي لم تُرسل بعد على الأجهزة المرتبطة، وتتوقف إذا تعذّر حفظها بأمان.

- عند الإغلاق، يعرض ورقتك المستندات التي لم تُحفظ. اختر «العودة إلى العمل» لمتابعة التحرير أو «الخروج دون حفظ» لتجاهل التغييرات.
- إذا تعذّر إكمال النسخ الاحتياطي عند الإغلاق، يمكنك العودة إلى العمل أو الخروج دون نسخة جديدة.
- يتحقق ورقتك من محتوى ملف النسخة الاحتياطية بعد كتابته. وإذا تعذّر تشغيل البرنامج، تظهر إرشادات للمساعدة.
- تظلّ مزامنة الأجهزة ميزة تجريبية.

## Engineering record

Work began on feat/exit-unsaved at e6c0a28. Only the Windows checkout is in scope.

| Area | Finding and change |
|---|---|
| Close | The runner passes WM_CLOSE to Flutter and posts WM_QUIT on destruction. Flutter 3.47.9 requests an exit decision and reposts an approved close. The old shell inferred a veto from navigator depth immediately after maybePop. An asynchronous PopScope dialog can still be open at that point. Confirming discard then closed only the route. Other editors could be missed when a dirty tab triggered an early return. This explains a specific failure path. Reproduction of the reported X symptom on Windows is pending. |
| Editors and UX | DesktopExit serializes requests and checks for busy operations around confirmation and backup. EditorPopScope reads live state across the workspace. The main shell no longer pops forms to discover unsaved changes. Startup setup, account recovery and activation have exit guards. The desktop side panel accepts a narrow viewport. Deferred depth notifications check disposal. |
| Data | Guard active saves, restoration, manual export, journal backfill, and critical sync work. Cancel timers and stop the sync listener before closing SQLite. Recheck sync state after awaiting refresh. Separate local staging names and compare the entire encrypted payload. A scheduled check in progress can no longer absorb the final backup. The Windows file picker writes the selected destination directly. Read-back detects mismatches but cannot recover an overwritten file after an interrupted write. Prefer a new filename. |
| Compatibility | Database schema 67, installer ID, resource identity, logo, app support path and uninstall defaults are unchanged. No new migration. Use a separate verified backup before upgrading. Keep the previous installer and backup until acceptance is complete. |
| SDK | Flutter 3.47.9 and Dart 3.13.7. Elmahdi Cloud 2.4.1 to 2.6.0 from local elmahdi-fresh 8714abe, last SDK change e7e9d82. One Windows compatibility patch distinguishes a confirmed inactive redemption from an unreadable response. See VENDORED_FROM.txt for the upstream coordination note. Optional persisted configuration, stale fallback and strict invitation confirmation remain opt-in. Changing activation recovery requires a product decision about lost replies. Sync 1.0.0-rc.3 matches local d6960f6. No dependency range or protocol change. |

## Verification on Termux ARM64

- Passed the pure Dart exit checks in tool/test_desktop_exit.dart, including repeated decisions, duplicate requests, restore races, backup cancellation and confirmation errors.
- Passed SDK mock scripts errors.dart, redeem_retry.dart and config_cache.dart against the vendored library using the app package configuration. No live service tests.
- Passed flutter pub get --enforce-lockfile with the configured registry. The initial offline cache could not satisfy the lock. Passed the Python configuration guard, two validator tests and the C++ synthetic placement checks under Clang. Parsed the Windows workflow with the Dart YAML package. Applied Dart formatting to the new code and selected files, retaining existing formatting in large legacy files.
- The first Flutter test attempt required the offline asset fixture. Subsequent attempts ended during loading without a test result. Heavy local checks stopped at the owner's request. Windows integration, full analysis, database, backup, sync and UI suites remain unverified.

## Hosted verification history

[Initial PR run](https://github.com/almhdy24/waraqatak-windows/actions/runs/52077691297) on 44cdd7e passed both analyzer jobs and three installed startup and close cycles on both x64 images. Tests exposed an outdated build constant, direct snackbar use and a changed SDK error type for malformed activation replies. The follow-up uses build 43 throughout, the shared notification helper, and an unavailable-service result for unreadable replies. The optional wizard capture also lacked the architecture in its installer filename. Discard artifacts from this initial run. Use only a green run for the corrected revision.

[Second PR run](https://github.com/almhdy24/waraqatak-windows/actions/runs/52078463786) confirmed the malformed-response fix but exposed the SDK returning the same error for an explicit inactive reply with no grants. The Windows patch preserves a denial for this case. Both cases keep license storage unchanged.

## Windows acceptance before release

1. Require green Windows workflow jobs for this exact revision, including both architectures. Inspect the UX captures at 911×512 and 150% text, long Arabic labels, sidebar navigation, keyboard focus and dialog scrolling.
2. The updated hosted installer checks run three offline launch/close cycles using SC_CLOSE and WM_CLOSE and require zero exit codes, SQLite creation, upgrade retention and both uninstall modes. Portable startup now also requires normal close. A responsive window alone cannot establish working business operations.
3. In a disposable Windows profile, verify a fresh install and an upgrade over a beta database copy. Enter an invoice, save it, restart and compare stock, customer balance, totals and journal. Exercise X, Alt+F4, repeated clicks, cancel, explicit discard, and Windows sign-out and shutdown. Verify the process exits and the next launch acquires the mutex. Forced OS termination cannot guarantee a final backup.
4. Restore encrypted and plain backups into a disposable profile, compare records, and test an inaccessible folder, wrong password, interrupted sync and a close during restore. Verify recovery from the pre-upgrade backup before approval.

## Expected build outputs

The Windows workflow produces these files in the build job workspace and archives them as CI artifacts. No files, sizes or hashes were generated on Termux.

| Architecture | Installer | Portable bundle | Build metadata |
|---|---|---|---|
| x64 | waraqatak-windows-1.7.0+44-x64-setup.exe | waraqatak-windows-1.7.0+44-x64-portable.zip | manifest-x64.json |
| ARM64 | waraqatak-windows-1.7.0+44-arm64-setup.exe | waraqatak-windows-1.7.0+44-arm64-portable.zip | manifest-arm64.json |

Use the Windows latest x64 and Windows 11 ARM64 artifacts from the same approved run. Each manifest lists the exact filename, byte count and SHA-256. The portable app needs the extracted directory including its DLLs and data folder. Signing is disabled in the existing workflow. Website distribution and R2 are owner-managed.
