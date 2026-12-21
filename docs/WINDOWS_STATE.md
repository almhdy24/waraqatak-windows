# Windows state

Separate private almhdy24/waraqatak-windows repository. Common dir .git, one worktree, unborn main with staged files, empty SSH origin. The initial windows-build.yml targeted main and tags, selected a test subset and could publish releases. Another process then populated main with eb6d14b and cf6291c. The initial docs commit was moved from local main to the feature branch before pushing. The local system SQLite hook and lock requiring Flutter 3.47 conflict with bundling and Android CI 3.41.9. CI results below supersede static predictions.

Use Android main 9e0e076 (1.6.2+38) as the source snapshot, reapply desktop changes, and keep database version 66, migrations, DAOs, goldens and encrypted envelope identical. No shared Git history or Android workflow edits.

| Initial area | Difference and port |
|---|---|
| Core, analytics, ops | Retired event queue, referrer, direct calls and Pay client. Replace with Cloud config, restricted events, diagnostics, SDK and service tests. |
| Licence | Old activation, device channel and UI. Import server trial, installation key, legacy handling, messages, fingerprint card and tests. |
| Inbox | Missing feedback form, reply cache, registry entries and pinned alert deletion logic. Import main including localization. |
| Desktop | Preserve HID input, rail shortcuts, app support paths, image conversion, native registry and mutex. Replace phone sharing and Play updates. |
| Tests | Retire old wire tests, keep desktop scanner and import current guard, accounting, cloud and screen suites. |

## Direct dependencies

Based on cached pubspec declarations and source. Dart denotes portable code without a Windows plugin requirement. CI must resolve compatible versions.

| Package | Windows status and action |
|---|---|
| flutter, flutter_localizations, flutter_test | Flutter desktop SDK and test host |
| sqflite | No native Windows plugin. Keep DAO facade with FFI factory |
| sqflite_common_ffi | Windows. Bundle sqlite3 native asset |
| image, cross_file | Dart conversion and file access |
| crypto, cryptography, unorm_dart | Dart hashing, encryption and normalization |
| cryptography_flutter | No Windows acceleration needed. Use Dart fallback |
| path | Dart paths |
| path_provider, shared_preferences | Windows implementations for support folder and settings |
| file_picker | Windows open and save dialogs |
| image_picker | Windows files only, no camera |
| pdf | Dart generation with bundled Tajawal |
| printing | Windows print and preview |
| share_plus | Windows plugin, avoid relying on file sharing. Save files directly |
| url_launcher | Windows shell links |
| flutter_svg, intl | Flutter rendering and Dart localization |
| package_info_plus | Windows version metadata |
| flutter_secure_storage | Windows implementation for installation and licence data |
| elmahdi_cloud | Dart HTTP and crypto. Replace both almhdy_analytics and elmahdi_pay_flutter |
| google_sign_in | No Windows target. Remove Drive entry points |
| googleapis, http | Dart clients. Keep Google model and client imports for dormant Drive code and mock tests. Block native initialization on Windows |
| flutter_lints, flutter_launcher_icons | Dev tooling |
| Mobile features in Android main | Omit mobile_scanner, flutter_image_compress, in_app_update and firebase_core / firebase_messaging. Firebase Core alone does not supply messaging. No push, Play updates or mobile permissions. flutter_local_notifications and permission_handler are absent from both manifests |

Phone back handling is route navigation only. Use desktop shortcuts, bounded sheets and dialogs, rail and keyboard entry. Remove system bar calls, mobile device channels and Bluetooth assumptions. Keep file export separate from printer transport.

SDK comparison against standalone v2.3.0 tree 819fb73f325638f7a179ff499d89f950db43b6e2 found identical lib blobs. Android vendors its own README, provenance and pubspec, omitting standalone tooling and tests. No Windows changes inside the SDK.

## Initial file inventory

| Tree | Status versus Android | Files |
|---|---|---|
| lib | Windows only | retired telemetry folder → pa_contract.dart, retired telemetry folder → pa_queue.dart, retired telemetry folder → pa_referrer.dart, retired telemetry folder → product_analytics.dart |
| lib | Android only | core/constants/cloud_config.dart, localization/cloud_strings.dart, localization/license_strings.dart, screens/feedback_screen.dart, services/analytics/cloud_analytics_sink.dart, services/analytics/usage_analytics.dart, services/analytics/usage_events.dart, services/app_update_service.dart, services/cloud/cloud_clients.dart, services/cloud/config_file.dart, services/cloud/feedback_replies.dart, services/cloud/feedback_service.dart, services/cloud/firebase_push.dart, services/cloud/push_service.dart, services/inbox_presenter.dart, services/license_messages.dart, widgets/device_fingerprint_tile.dart |
| lib | Different | core/analytics/analytics_config.dart, core/constants/app_constants.dart, database/database_helper.dart, localization/app_localizations.dart, main.dart, models/app_notification.dart, screens/barcode_scanner_screen.dart, screens/business_setup_screen.dart, screens/document_detail_screen.dart, screens/home_screen.dart, screens/insights_screen.dart, screens/invoice_screen.dart, screens/license_screen.dart, screens/main_shell.dart, screens/notifications_inbox_screen.dart, screens/quick_sale_screen.dart, screens/settings_screen.dart, services/access/screen_access_policy.dart, services/activation_service.dart, services/analytics/analytics_service.dart, retired telemetry folder → pa_screens.dart, services/app_diagnostics_service.dart, services/app_ops_service.dart, services/attachment_service.dart, services/backup_service.dart, services/digital_seal_storage_service.dart, services/image_storage_service.dart, services/license_key.dart, services/license_notification_service.dart, services/license_service.dart, services/pdf_service.dart, services/thermal/printer_transport.dart, widgets/activation_key_input_widget.dart, widgets/app_empty_state.dart, widgets/app_search_bar.dart, widgets/customer_statement_dialog.dart, widgets/product_image_picker.dart |
| test | Windows only | desktop/scanner_test.dart, services/activation_detailed_test.dart, services/analytics_legacy_wire_test.dart, services/product_analytics_screens_test.dart, services/product_analytics_v2_test.dart |
| test | Android only | guards/no_old_analytics_route_guard_test.dart, guards/no_old_license_server_guard_test.dart, services/app_notification_parsing_test.dart, services/app_ops_cloud_test.dart, services/app_update_service_test.dart, services/cloud_config_file_test.dart, services/feedback_replies_test.dart, services/feedback_service_test.dart, services/inbox_presenter_test.dart, services/legacy_license_upgrade_test.dart, services/license_messages_test.dart, services/push_service_test.dart, services/support_diagnostics_test.dart, services/usage_analytics_test.dart, widgets/device_fingerprint_tile_test.dart |
| test | Different | guards/analytics_guards_test.dart, guards/analytics_screen_registry_guard_test.dart, localization/phase_5a_l10n_test.dart, screens/license_redesign_test.dart, services/activation_service_test.dart, services/analytics_instrumentation_test.dart, services/analytics_service_test.dart, services/analytics_settings_test.dart, services/app_notifications_test.dart, services/app_ops_test.dart, services/license_key_test.dart, services/license_service_test.dart, services/play_compliance_test.dart, services/server_licensing_and_trial_test.dart, widgets/activation_key_input_widget_test.dart |

## Compiler and runtime evidence

| Run | Observed result |
|---|---|
| 50756585185 on the initial main import | Flutter 3.47.9 compiled and passed selected tests. Packaging stopped before startup because the system SQLite hook supplied no DLL. |
| 50757454892 | Flutter 3.41.9 resolved packages and analyzed. Compilation failed in image 4.11.0 with archive 4.0.9. |
| 50758334257 | Pinning image 4.9.2 fixed compilation. Analysis, release, responsive window and packaging passed. Downloaded ZIP contained both Tajawal fonts, SQLite, PDFium, VC runtime and placeholder config. Full tests exposed test-case sharding across shared fixtures, CRLF, mixed path separators, stale mobile expectations, focus and offscreen controls. |

The lock was recovered from the successful build job. CI assigns entire test files to runners, preserving within-file setup and aggregate checks. No schema changes or snapshot rebaselining.

## Final platform differences from build 38

| Area | Windows behavior |
|---|---|
| Application | Separate x64 runner, installer, release workflow, locked Windows resolution, session mutex, per-user size, DPI-aware bounds and keyboard activity. Android Gradle, Play updates, status bars and FCM are absent. |
| Cloud | Windows asset identity and placeholder, platform filter, no registration, inbox refresh on open. Usage and diagnostics retain Android consent and event rules. The screen registry moved beside the cloud sink. The config module now holds only cloud settings and test injection. |
| Licence | Separate app, installation key and MachineGuid-derived binding. PC-specific recovery wording. No phone entitlement transfer. |
| Persistence | FFI database under application support, path-aware cleanup and user-selected exports. Android database sources and encryption service are byte-identical. Windows secure storage holds installation credentials. |
| Files | Dart image conversion, gallery/file selection, no camera or Android recovery. Drive screen remains registered for permission and inventory parity. No navigation to it and sign-in initialization is blocked. CSV, attachments and PDFs use Save As. Text summaries use the clipboard. |
| UI | Rail, shortcuts, bounded dialogs, HID entry, print preview and file-only thermal export. The About screen links to help and copies the website. No Bluetooth or direct raw printer implementation. |
| Tests | Desktop navigation, scanner, search, licence identity and envelope cases. Removed push and update suites. Adapted platform endpoints, picker, offscreen form interactions and native paths. Original guards, database snapshots and accounting checks remain. |

Window dimensions persist in HKCU under Software/Elmahdi Dev/Waraqatak after a manual resize. Launch uses the current work area. CI smoke checks startup and window responsiveness only. The real-printer, multi-screen navigation, installer and live-console checklist is in WINDOWS_SETUP.md.

Run 50760815337 isolated a pending test timer. Run 50762672725 passed analysis, 2,281 tests, release compilation, packaging and startup. Review of 31 skipped cases identified a registration-time SQLite check in access_policy_test.dart. Windows now requires the FFI setup to succeed.

## Verified Windows build

[Run 50764361759](https://github.com/almhdy24/waraqatak-windows/actions/runs/50764361759) at ad1aa7f passed all six jobs on windows-latest. Flutter 3.41.9 resolved the enforced lock, analyzed the project with nonfatal info messages, ran all 323 test files and compiled the x64 release. The four partitions passed 634, 558, 596 and 503 tests. The 21 skips match the optional showcase group of 20 widget captures and one PDF generator. The ten additional access tests passed. The runner found a responsive window within the 45-second startup check.

[Artifact 17421104048](https://github.com/almhdy24/waraqatak-windows/actions/runs/50764361759/artifacts/17421104048) includes the lock and two unsigned packages.

| Package | SHA-256 |
|---|---|
| waraqatak-windows-1.6.2+38-portable.zip | bd7ea710d911308642ea7b044408dc53b355084327f3e5296a13e583c9f9df7a |
| waraqatak-windows-1.6.2+38-setup.exe | afcb8767036206fe9836b90c407b3a5e5b81e21f3df13f7be09daa011707c2cb |

Checked ZIP integrity, DLLs, bundled fonts, identity, version, placeholder and lock. Checked the setup file header only. GitHub reported a Node 20 deprecation warning for upload-artifact v4 and ran it on Node 24 successfully. The smoke test does not navigate, install or communicate with a live console. See WINDOWS_SETUP.md for remaining checks.

## Configured Windows rebuild

[Run 50773223890](https://github.com/almhdy24/waraqatak-windows/actions/runs/50773223890) supersedes the offline build above. [Artifact 17425966859](https://github.com/almhdy24/waraqatak-windows/actions/runs/50773223890/artifacts/17425966859) uses the same filenames and version with the supplied Windows client configuration. The release job verified the asset in the release folder and after silent installation. The downloaded portable config matched the original including its client key. Future builds default to offline unless configured. The supplied push scope remains unused.

| Package | SHA-256 |
|---|---|
| waraqatak-windows-1.6.2+38-portable.zip | 8d31b8cead4a165262f8b08f03fb3207b15fd3cf2bda219757d4522535b81b56 |
| waraqatak-windows-1.6.2+38-setup.exe | 156ec2229aeaaf45ce2ce013983e2649220747bd1b697e25003c19976f9c38b0 |
