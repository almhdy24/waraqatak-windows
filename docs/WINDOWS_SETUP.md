# Windows setup and acceptance tests

## Install

See [Windows installer](WINDOWS_INSTALLER.md) for upgrade, language selection, data retention and the signing plan.

Use a successful Windows workflow run for the intended commit. Download the artifact named after the pubspec version. Extract the download first.

- For a portable install, extract the entire inner portable ZIP to a writable folder. Keep the data directory and DLLs beside waraqatak.exe.
- For a per-user install, run the setup executable and launch Waraqatak from Start. Close the app before updates. Keep a separate encrypted backup.
- These are unsigned x64 builds. Expect a possible SmartScreen warning and an unknown publisher. Verify the source and run before using an installer.

Portable refers to the program files. The app stores warqatek_free.db and managed assets under the current user's application support directory resolved by path_provider. Moving the executable does not move the business data. The secure store is also per user.

## Configure Elmahdi Cloud

1. In the console, create the Windows app with slug waraqatak-windows, platform windows and client ID com.elmahdi.waraqatak.windows under project waraqatak, environment prod. Enable trials if wanted and issue licences with feature pro.
2. Create a public client key restricted to this app. Allow licenses.use, config.read, notices.read, events.write, crash.write and feedback.write. Include flags.read for flags. The supplied config lists push.register, which the Windows app does not use. Omit it on future keys where possible. Never grant administrative access. Never use a server key.
3. Export the complete Windows client configuration and follow [Windows build configuration](WINDOWS_BUILD_CONFIG.md). The release workflow requires the repository secret ELMAHDI_SERVICES_JSON and validates the directory, ZIP and silent installation. Never edit the installed configuration or paste it into support messages.
4. Use a new successful workflow run on this branch. A missing or invalid file prevents packaging. The optional smoke screenshot comes from a deliberately unconfigured copy.

Without a usable key the SDK clients stay disabled. New installations require an online confirmation before entering the shell. Backup import and owner backup export remain available at startup. Previously confirmed installations retain free access and valid cached entitlements. See [server requirements](SERVER_REQUIREMENTS.md). Online activation, server trial, notices, diagnostics and feedback require configuration and connectivity. Use Settings to opt into usage and diagnostics. The inbox loads cached items and requests console notices and support replies on open and manual refresh. There is no push registration.

## Activation

The PC has independent entitlements. The runner reads MachineGuid from the 64-bit HKLM Software/Microsoft/Cryptography key. Dart normalizes the GUID, hashes it with an app prefix and formats the derived identifier as a UUID. The Cloud SDK hashes the project, environment and derived identifier for pinning. The raw registry value stays local. The licence screen's copy action gives support the same fingerprint used for activation. The installation key is separate, generated once and verified in flutter_secure_storage before use. Do not share that key. If Windows is reinstalled or identity storage is lost, ask support about releasing the seat. A machine fingerprint does not authorize access to a phone.

## Test on a real PC

Use disposable data and a test licence. Record the Windows version, scaling, artifact version and any reproduction steps.

- [ ] Install, launch, reopen, try a second launch, uninstall and check the portable copy. Verify icon, version, remembered size after a manual resize and multiple DPI settings.
- [ ] Start offline with the official build in a disposable Windows profile. Verify that Retry stays on startup until the first online confirmation. Choose a .waraq backup, cancel, then try dropping one, confirm and check the safety backup. A restore must not grant access.
- [ ] Open Connection check from startup or Settings → Help, run the check and review Copy report before sharing. Confirm DNS, port 443, certificate subject, issuer, dates and trust, system proxy mode, clock, authenticated configuration read, timing, versions and short fingerprint. Try offline, then on a trusted network. Do not disable antivirus or certificate validation.
- [ ] Verify that checking availability never consumes a trial. Start one explicitly if offered. Try pasting a test activation code and submitting with Enter. Restart offline before and after expiry. Confirm the free shell, owner backup access and server check controls.
- [ ] Once confirmed, create a business, item, invoice and payment. Restart and verify balances, stock, dates, Western digits, Arabic RTL, English and scrolling. Test owner and restricted roles.
- [ ] Try Tab, Enter, Escape on dismissible dialogs, Ctrl+1 through Ctrl+5 for tabs, Ctrl+N for a new invoice, F2 for POS, Ctrl+F in POS, products, customers and documents, and Ctrl+P in document detail and preview. Scan a leading-zero barcode twice with a keyboard reader ending in Enter.
- [ ] Import a product photo and CSV. Save and open a PDF, preview Arabic A4 documents and reports, print on paper, cancel a save and test a machine without a default printer. ESC/POS is a file export only. No Bluetooth printing or raw spooler transport is enabled.
- [ ] Export an encrypted .waraq from Android build 38 and restore it into a disposable Windows profile. Check a wrong password, products, images, seals, invoices, journals and stock. Export from Windows, then restore into another test profile. Restore replaces data. Never overwrite production data for this check.
- [ ] With the configured app, verify the PC trial, copy the fingerprint, issue a pinned key, activate, restart offline and verify refusal messages for invalid or exhausted keys. Confirm analytics off by default, consent on and off, and Windows platform in the console.
- [ ] Send feedback, reply in the console and publish a notice. Reopen and refresh the inbox. Confirm title, body, date, no category chips and cached items offline. Confirm no Google Drive, camera or notification permission prompt.
