# Windows builds: x64 and ARM64

## Supported systems

| | Minimum | Notes |
|---|---|---|
| Windows | Windows 10 version 1809 (build 17763), 64-bit; Windows 11 | The installer refuses older systems and 32-bit Windows with an Arabic or English message (`MinVersion=10.0.17763`, `ArchitecturesAllowed`). Windows 7, 8 and 8.1 are not supported (Flutter supports Windows 10 and 11 only). |
| x64 | Intel or AMD 64-bit | `waraqatak-windows-<version>-x64-setup.exe` |
| ARM64 | Windows on ARM (for example Snapdragon laptops) | `waraqatak-windows-<version>-arm64-setup.exe`, native ARM64 |

**Which one to install.** On an ARM laptop install the ARM64 edition: it
runs natively. The x64 edition also installs and runs there through
Windows' x64 emulation (slower, more battery). On Intel and AMD PCs only the
x64 edition installs; the ARM64 setup refuses with a clear message.

## Artifacts (CI)

Per architecture, uploaded by the `build` jobs:

- `waraqatak-windows-<version>-<arch>-setup.exe` (Inno Setup, per-user, no
  admin rights; upgrade and uninstall unchanged)
- `waraqatak-windows-<version>-<arch>-portable.zip`
- `<file>.sha256` for both (SHA-256, lowercase hex)

No code signing: SmartScreen may show "Windows protected your PC" on first
run; choose "More info" then "Run anyway". Sign both files before
publishing when a certificate is available.

## Why the Flutter version changed

The project was pinned to Flutter 3.41.9. On the `windows-11-arm` runner
that version prints "The current channel's Dart SDK does not support
Windows Arm64, falling back to Windows x64" and its x64 release build fails
there at link time (`jni` plugin). Native Windows ARM64 engine and Dart
artifacts first shipped in Flutter 3.44.0 (flutter/flutter#62597). With
Flutter 3.47.9 on the ARM64 runner, after the documented opt-in (remove
`bin/cache/engine-dart-sdk.stamp`, then `flutter precache --windows`), the
Dart SDK reports `windows_arm64`, `flutter build windows` writes
`build\windows\arm64\runner\Release\waraqatak.exe` with PE machine `0xAA64`,
and every native DLL is ARM64: `flutter_windows`, `sqlite3`, `pdfium`,
printing, secure storage, file selector, share, URL launcher and `jni`.
Cross-compiling ARM64 from an x64 host is not used.

## CI matrix

| Runner | Arch | Jobs |
|---|---|---|
| `windows-latest` | x64 | analyze, build + installer + silent install/upgrade/uninstall + smoke launch, sync, desktop UX matrix, benchmark, test shards 0-3 |
| `windows-11-arm` | ARM64 | analyze, build + installer + silent install/upgrade/uninstall + smoke launch, sync, test shards 0-3 |
| `windows-2022` | x64 | build + installer checks, sync, test shards 0-3 |

`windows-2022` is Windows Server 2022 (build 20348, the Windows 10
generation); there is no hosted Windows 10 client image, so a real Windows 10
machine remains a manual check.

## Windows 10 fallbacks in the runner

- DPI: PerMonitorV2 manifest (Windows 10 1703+), `GetDpiForWindow` (1607+),
  `EnableNonClientDpiScaling` loaded dynamically.
- Dark title bar: `DWMWA_USE_IMMERSIVE_DARK_MODE` is ignored by builds that
  do not know it; no failure path.
- Minimum window size is capped to the monitor work area.
- No Windows 11-only API is called (no Mica, no rounded-corner attributes,
  no Windows 11 notifications).

## Proven combinations (CI run 51144773956, commit 191f737)

| Runner image | OS | Arch | analyze | unit/widget tests | sync (67) | build + installer install/upgrade/uninstall + launch |
|---|---|---|---|---|---|---|
| windows-latest | Windows Server 2025 | x64 | pass | pass (4 shards + UX matrix) | pass | pass |
| windows-11-arm | Windows 11 Enterprise | ARM64 (native) | pass | pass (4 shards) | pass | pass |
| windows-2022 | Windows Server 2022 (build 20348) | x64 | — | pass (4 shards) | pass | pass |

Release sizes (version 1.6.2+38):

| Arch | `app.so` | Release folder | Setup + portable zip + checksums (artifact) | Cold start |
|---|---|---|---|---|
| x64 | 15.7 MB | 44.1 MB | 35.6 MB | 2.31 s |
| ARM64 | 15.1 MB | 41.4 MB | 34.3 MB | 2.14 s |

All CI jobs run in the UTC time zone (`tzutil /s UTC`): the ARM64 image
defaults to a US zone, where 1 November 2026 has 25 hours.
