# Waraqatak Windows installer

## What the user sees

Inno Setup keeps the existing application ID, native upgrade path, silent switches and per-user installation directory. The wizard uses modern styling with Windows light and dark mode and a bilingual product name. The displayed version comes from the marketing portion of pubspec. Windows file properties use the four-part build number. Artifact names retain the original plus suffix.

1. Choose Arabic (RTL, first-install default) or English. Upgrades remember the previous language.
2. The welcome page identifies Elmahdi Dev and asks the user to close other programs. An existing registration switches the welcome and ready prompts to update wording.
3. Before installing, review local storage, installation identity and hashed fingerprint, optional analytics and crash reports, and feedback. The policy button opens the product privacy page. This is informational. The app still asks for consent. See `lib/localization/desktop_cloud_strings.dart:38`, `lib/localization/cloud_strings.dart:16` and the consent and diagnostic text in `lib/localization/app_localizations.dart`.
4. Choose the folder. Installation is for the current Windows account without elevation. Each account has its own data and preferences. This version deliberately avoids machine-wide installation so one user's uninstall cannot affect other profiles or require cleanup in their registry hives.
5. Desktop and Start menu shortcuts default on. Login startup defaults off. No file association is registered. The app accepts a dropped file through the owner-confirmed restore flow. A command-line argument is not routed through that flow and an existing instance does not receive second-launch arguments. Enabling association later requires both cases and safety-backup tests.
6. Check the folder and tasks on Ready. Setup copies the files, then offers to launch the app and provides a support button. Silent installation skips launching. Setup does not force a reboot or intentionally restart the app.

See `windows/installer.iss:7`, `windows/installer.iss:54`, `windows/installer.iss:104` and `windows/installer.iss:166`. The wizard checks the application mutex from `windows/runner/main.cpp:10`. Close the running app before upgrading. Restart Manager handles files in use. The existing ID and previous directory and task choices are retained. No firewall exceptions are requested. A future pairing feature would need separate user consent and a reviewed private-network rule in its own optional task.

## Data and removal

The app uses the per-user application support directory for SQLite at `lib/main.dart:67`. The [Windows path provider](https://github.com/flutter/packages/blob/path_provider_windows-v2.3.0/packages/path_provider/path_provider_windows/lib/src/path_provider_windows_real.dart#L119) derives that directory from roaming AppData, company and product resource fields. Keep both resource strings byte-for-byte compatible with the previous executable. Changing the product spelling in those fields can hide an existing database.

Installation rejects the data path and overlapping directories. Ordinary upgrades install only program files. Uninstall removes the installation, shortcuts, registered startup value and Apps and features entry. Default uninstall preserves data. Interactive removal requires declining retention and separately confirming permanent deletion. The deletion target is the fixed Waraqatak application support directory for the current user. The code refuses reparse points in the publisher folder or data tree. Other user profiles, separately saved backups, exported files, Windows credential storage and application preferences outside that folder are outside the deletion scope. See `windows/installer.iss:131`, `windows/installer.iss:186`, `windows/installer.iss:200` and `windows/installer.iss:229`.

## Unattended use

From a Windows command prompt in the download directory, for example

```bat
waraqatak-windows-1.6.2+38-setup.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /LANG=ar /TASKS=desktop,startmenu
```

Use /LANG=en for English. Add autostart to the comma-separated list to enable it. Use /DIR="C:\path to program" for a custom destination. Omit /DIR and /TASKS on an upgrade to reuse previous settings.

From the installation folder, keep data with `unins000.exe /VERYSILENT /SUPPRESSMSGBOXES /NORESTART`. To deliberately delete the current account's app data, make a separate verified backup first. Both /REMOVEUSERDATA=1 and /CONFIRMREMOVEUSERDATA=1 are required in addition to those uninstall switches. Do not use those switches for upgrades.

## Rebuild and verification

- Use [Inno Setup 6.7.1](https://github.com/jrsoftware/issrc/releases/tag/is-6_7_1). The CI script `installer/compiler.ps1:2` checks the release SHA-256 before running the compiler installer. The Arabic translation is official in this release. Its exact source, attribution, checksum and license are in [installer/languages](../installer/languages/README.md). Keep custom product text in the wizard script.
- Rebuild the icon when the launcher changes with `python installer/icon.py` using Pillow 13.0.0. Rebuild the artwork at the repository root with `pwsh -File installer/artwork.ps1` on Windows. The script checks seven transparent icon sizes, uses the logo and teal palette from `lib/theme.dart:5`, and renders PNGs using Windows GDI+ and Segoe UI. The [pinned help source](https://github.com/jrsoftware/issrc/blob/484a38a681f41ced5f8f0eb9890f7932ca6a244c/ISHelp/isetup.xml#L5606) specifies the following default image areas. Both PNG and BMP are supported.

| DPI | Side | Header |
|---|---|---|
| 100% | 202 × 386 | 58 × 58 |
| 125% | 269 × 515 | 77 × 77 |
| 150% | 336 × 643 | 97 × 97 |
| 175% | 403 × 772 | 116 × 116 |
| 200% | 430 × 824 | 124 × 124 |
| 225% | 498 × 953 | 143 × 143 |
| 250% | 534 × 1022 | 159 × 159 |

- The minimum target is x64-compatible Windows 10. The runner declares per-monitor V2 DPI awareness in `windows/runner/runner.exe.manifest`. Setup includes the x64 Microsoft VC runtime DLLs already copied into the release directory from the Visual Studio Redist CRT folder. This avoids a separate download and system-wide runtime installation. Distribution requires the applicable Visual Studio license and [Microsoft redistributable list](https://learn.microsoft.com/en-us/visualstudio/releases/2026/redistribution). Use released toolsets only. Refresh the app-local runtime in subsequent builds.
- CI runs the compiler with output disabled before Flutter compilation, then checks the real compilation for errors and warnings. It checks the bundled config, ZIP and silent install, then `installer/verify.ps1` verifies version resources, app-local runtime files, shortcuts, startup registration, upgrade, marker retention and explicit removal on a disposable hosted runner. The smoke launch uses a separate unconfigured copy to avoid contacting production. Screenshots are optional. Look for installer-artwork, installer-wizard-preview when available, and the versioned package artifact containing the installer, portable ZIP, checksum files and lockfile.
- On a physical PC check both languages and contrast at 100%, 125% and 150%, the privacy and support links, keyboard focus, long paths, upgrade over the previous public installer with a separate backup, an open app, login startup and both removal choices using disposable data. Test unsupported Windows versions only in disposable VMs.

## SmartScreen and signing

The artifacts are unsigned. An unknown-publisher or SmartScreen warning may appear. Version metadata identifies the intended publisher but does not authenticate it. Keep the name consistent, distribute through a trusted HTTPS page and publish both SHA-256 digests there. On Windows, compare `Get-FileHash -Algorithm SHA256` against the independently obtained digest. Do not instruct users to disable security protections.

[Microsoft's Windows signing comparison](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options) estimates OV certificates at USD 150–300 per year and EV at USD 400 or more. Hardware or managed key storage and provider fees can add cost. Neither guarantees instant SmartScreen reputation. [Azure Artifact Signing](https://azure.microsoft.com/en-us/products/artifact-signing/) (formerly Trusted Signing) starts at USD 9.99 per month. [Public trust eligibility](https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart) depends on entity type and country. Sudan is not on the published eligibility list. Confirm the actual publisher's eligibility before budgeting. [SignPath Foundation](https://signpath.org/terms.html) covers approved open-source projects. A private repository should budget for a commercial quote instead of assuming a free certificate.

The disabled comments in `.github/workflows/windows.yml:91` and `.github/workflows/windows.yml:101` mark the two signing stages. Sign and timestamp the app before packaging, then sign and timestamp the compiled installer before verification and final hashes. Configure Inno's SignTool and SignedUninstaller separately to sign the embedded uninstaller at compile time. Keep key material out of the checkout.
