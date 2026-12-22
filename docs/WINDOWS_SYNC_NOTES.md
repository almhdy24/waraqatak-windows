# Windows device sync (contract v1.0.0-rc.2)

Branch `feat/windows-sync`, based on `feat/windows-installer` at `f207d98`
(the newest Windows branch; it contains the desktop UX, startup/licence with
the `ImportSource` first-run extension point and the server-only trial, and
the installer; it is also the exact commit the contract cites). The package
is vendored with `tools/sync-package.sh v1.0.0-rc.2` from
`almhdy24/waraqatak-sync` commit `470f0ca` into `packages/waraqatak_sync`
(never edited here; `VENDORED_FROM.txt`). Release version unchanged.

Sync is **off by default** and needs: the owner turning it on, the remote
switches `sync_enabled` (and `sync_relay_enabled` for internet), a
`sync_min_protocol` this build meets, and a licence or trial confirmed by
the server in the last 7 days.

## Where things are

| Part | File |
|---|---|
| Migration v67 (contract 2.3, plus the cash shift index) | `lib/sync/sync_schema.dart`, hooked in `DatabaseHelper` create/upgrade/post-open |
| Row ⇄ wire codec, FK and embedded ids, natural ids | `lib/sync/sync_codec.dart` |
| `SyncStore` over sqflite | `lib/sync/sqlite_sync_store.dart` |
| Sync stock writer (reviewed second writer) | `lib/sync/sync_stock_writer.dart` |
| Paid/remaining/status, payment method account, journal | `lib/sync/sync_derived.dart`, `JournalBackfillService.rebuildInTransaction` |
| Dirty marks → ops | `lib/sync/sync_sealer.dart` |
| Founding | `lib/sync/sync_founding.dart` |
| Device key and keyring (DPAPI secure storage) | `lib/sync/sync_secrets.dart` |
| Switches and licence gate | `lib/sync/sync_gate.dart`, `AppOpsService.allowedConfigKeys` |
| LAN candidates, mDNS responder | `lib/sync/lan_discovery.dart` |
| Orchestration (LAN server, relay, pairing, unlink, restore hook, safety backups) | `lib/sync/sync_service.dart` |
| Screens | `lib/screens/sync/`, `lib/widgets/sync_widgets.dart`, strings `lib/localization/sync_strings.dart` |
| Tests | `test/sync/` (own CI job `sync`) |

## Decisions

1. **Remote revisions are applied by a reviewed sync writer, not by the UI
   edit path.** `updateDocumentWithItems` checks permissions, refuses closed
   periods, cancelled or allocated documents, clamps restored stock, checks
   availability and writes payment rows. Contract 5.2 requires the opposite
   for remote revisions (never refused, exact deltas, no clamping, payments
   are separate facts). The store writes header and lines by sync id
   (local ids stay stable) and derives the document's movements from the
   winning revision (`SyncStockWriter.syncDocument`: one movement per stock
   line, same types and costs as the app's issuance code: sale −base
   quantity at the line's `unit_cost`, purchase +, sales return +, purchase
   return −). The single-stock-writer guard exempts exactly this file, like
   the restore path.
2. **Derived values are recomputed from all facts at the end of every
   store transaction**: stock = Σ movements; average cost by deterministic
   replay; paid/remaining/payment status from payment rows; payment-method
   account through the app's own `ensurePaymentMethodAccounts`; the journal
   is rebuilt in the same transaction and `verifyParity` must pass or the
   page rolls back (5.7.6).
3. **The origin canonicalizes too.** After sealing a local document, its
   movements are brought to the canonical form (only when they differ, e.g.
   an oversold line in non-strict mode), and average cost is replayed, so
   the PC and the phones show the same numbers. With sync off nothing of
   this runs.
4. **Founding** (`foundGroup`): refuses when invoice/purchase `paid` does not
   equal its payment rows (repair first); safety backup; document movements
   made canonical; one `sync_baseline` adjustment fact per product whose
   stock is not the sum of its movements (stock on the PC does not change);
   every row sealed once.
5. **Series numbering** through one hook, `DatabaseHelper.documentSeries`
   (`INV-KM-00042`, `OB-C-KM-00001`, `ST-KM-20261222-001`). Null while sync
   is off, so numbering is byte-for-byte the old one.
6. **Primary-only tables** (fixed assets, bank reconciliation) are
   read-only on a linked non-admin device (banner, disabled actions) and the
   sealer never sends them from such a device.
7. **Relay HTTP** uses a plain `http.Client` with a 30 s timeout: the app's
   `CloudTransport` caps responses at 2 MiB, below the relay's 6 MiB pages
   and 4 MiB snapshot parts. Relay sync needs the `sync.use` scope in the
   bundled config (now optional in both validators).
8. **Crypto backend**: `cryptography_flutter` has no Windows implementation
   (Android/iOS/macOS only), so `package:cryptography` runs in pure Dart.
   `test/sync/crypto_performance_test.dart` measures it on the CI runner.
9. **Firewall**: the LAN server binds all IPv4 interfaces on port 47913
   only while sync runs, which makes Windows show its standard "allow
   access" prompt. The app adds no rule and needs no elevation; the help
   dialog explains the prompt and offers a documented, copyable
   `netsh ... profile=private` command for a technician (it needs an
   administrator prompt).
10. **PC joining a phone (first-run "import from phone")** goes through the
    relay only: phones run no LAN server (contract 7.1). A PC has no camera,
    so the owner pastes the link text (`WQS1…`) the phone shows; the Android
    app must offer "copy link text" under its QR. Before activation the
    wish is remembered and linking opens right after.
11. **Leaving** clears sync bookkeeping and the keys (a new device key is
    made next time, because the relay keeps the old one as a tombstone).
    Business data stays. **Rollback** to the safety backup first leaves the
    group, so the group's state is not pulled back over the restored copy.
12. **Natural keys with several columns** are joined with `U+0000` between
    parts (FK parts as sync ids): `budget_lines` (year, account, month),
    `product_bundle_items` (bundle, component), `business_seal_configs`
    (business, seal type). Natural ids with a foreign key are backfilled
    after the random ids they reference.

## Contract ambiguities and the readings chosen

| # | Where | Problem | Reading on Windows |
|---|---|---|---|
| A1 | 6.5 | The joiner cannot show the 6-digit code before approval: the QR pins only the inviter's device id, the code needs the inviter's signing key, and neither the LAN `pair` reply nor the relay slots carry it. | The inviter (PC) shows device name, platform and code and asks to compare; after approving it shows the code again with "unlink this device now". As joiner, the PC shows the code when the answer arrives and joins only after the owner confirms. Suggest for rc.3: put the inviter's signing key in the QR or the `pair` reply. |
| A2 | 1.4 | `documents.paid` is derived, but for receipts and vouchers it is the amount itself, and for returns it is the refund. | Invoices/purchases: `max(0, Σ payments)`. Receipts/vouchers: their `total` (the app writes total = paid = amount). Other types keep paid only when payment rows exist. **Return refunds and custom-document amounts cannot travel in rc.2** (open risk R1). |
| A3 | 1.4 | Average cost replay formula and HLC order are not specified for derived document movements (they have no HLC). | Order by (date, movement or document sync id, quantity, unit cost); app weighted average for known incoming cost, incoming cost when stock ≤ 0, "unknown" when stock of unknown cost remains. Android must use the same rule. |
| A4 | 2.1 | Separator for multi-column natural keys. | `U+0000` (decision 12). |
| A5 | 2.4 | `reconciliation_items.item_key` format and targets. | `<kind>:<id>:<day>[~amount]`; `manual`/`closing` → manual entry, other kinds → document; unresolvable ids go out as `L<id>` and come back as `0`. Primary-only, so only the PC writes it. |
| A6 | 2.6 / task | "Restore creates a new device identity". | A new **replica** (sync identity, contract 2.1), as `onBackupRestored` does; the device key is kept (a new key would need re-pairing). Unsent changes are sealed before (pre-restore hook) and after (engine) the restore. |
| A7 | 10.2 | Non-empty joiner: replace or merge. | Windows offers replace only (with the mandatory safety backup). |
| A8 | 9.6 | Digest of wire-form rows is per app. | Per table: canonical JSON of `[row id, wire row]` sorted by id; ledger rows carry `_c` children sorted by child id; only live rows. Android must match for LAN verify. |
| A9 | 5.3 / task | "QR plus the 6-digit code" in step 1. | The code depends on the joiner's key, so step 1 shows the QR (and the countdown); the code appears in step 3 on both screens. |
| A10 | 11 | Missing `sync_min_protocol`. | Treated as 1 (no minimum); a present non-integer value fails closed. |

## Security pass

* **Secrets**: device key and keyring only in `flutter_secure_storage`
  (DPAPI, per Windows user). Not in SQLite, backups, the sync log or crash
  reports (test `keys never reach the database, the sync log or a backup`).
  The sync log stores codes and short id prefixes only.
* **QR replay / photo of an old QR**: single use, 2 minutes by the PC
  clock, approval window 5 minutes, joiner refuses an expired QR, only the
  pinned inviter can answer (tested). Pairing frames are refused when no QR
  is on screen.
* **Unlink while offline**: revocation and key rotation happen locally and
  travel in the batch stream; the relay revoke and key deliveries are
  retried at the next relay session (`app_pending_revoke`). A revoked
  device's later batches are quarantined; it cannot open a LAN session
  (tested) nor read batches sealed after rotation (tested).
* **Clock skew**: sessions are refused beyond 5 minutes and nothing is
  applied (tested); the app says "fix the date and time".
* **LAN listener**: runs only while sync is on and linked; every session
  is authenticated by roster keys (signed ephemeral X25519, ChaCha20-
  Poly1305 frames); unknown devices are refused before any data (tested).
  The unauthenticated `ping` reveals only that a Waraqatak sync server is
  there. mDNS advertises a generic instance name, never the business name.
* **Log and crash-report leakage**: no payloads, keys, tokens or codes are
  logged; restore-hook failures log only the exception type.
* **Deep links / file import**: none added. The only import path is the
  pasted link text, parsed by `QrPayload.decode` (fixed length, base32).
* **Unverified remote changes**: every envelope is signature-checked
  against the roster and AEAD-opened before apply; tampered and other-group
  envelopes are rejected with nothing applied (tested). Snapshots are
  accepted only from a roster author or the pinned inviter.

## Open risks

* R1 (A2): return refunds and custom-document `paid` do not reach other
  devices; needs a contract change.
* R2: The journal is rebuilt after each applied page; on a very large
  database this costs seconds per page.
* R3: Writes made between a restore and the snapshot import are replaced
  by the group's state (a banner asks to sync first).
* R4: The PC cannot join a phone's group without the relay (phones have no
  LAN server), and needs "copy link text" on Android.
* R5: Attachments (images, logos, seal files) are not transferred (blob
  routes are reserved in rc.2); rows show without the file.
* R6: FIFO valuation (`fifo_costing_enabled`) is not recomputed by sync.
* R7: Founding replays average cost for every product; a PC whose stored
  averages came from manual reconciliation may show slightly different
  averages afterwards (safety backup made first).

## End-to-end test with the deployed relay (manual)

1. Console → project Waraqatak → apps `waraqatak` and `waraqatak-windows`:
   tick `sync.use` on both (existing keys do not gain it).
2. API keys: a **public** key for `waraqatak-windows` with `config.read`,
   `licenses.use`, `sync.use` (plus the current scopes). Put its services
   JSON into the repository secret `ELMAHDI_SERVICES_JSON` (done for this
   branch) and build.
3. Sync page → app Waraqatak Windows → **Sync link** → link to `waraqatak`
   **before** any Windows device creates a group.
4. Sync page → **Edit switches**: Sync on, Relay on, minimum protocol 1 →
   publish. (Remote config keys `sync_enabled`, `sync_relay_enabled`,
   `sync_min_protocol`.)
5. Licences/trials must exist in **both** apps (each device is checked in
   its own app).
6. On the PC (activated, online once): Settings → "ربط هاتف بهذا
   الكمبيوتر" → "تشغيل المزامنة وربط هاتف" → allow the Windows firewall
   prompt on private networks → QR appears.
7. On the phone: Settings → Link a device → scan → compare the 6 digits →
   approve on the PC. Watch the chip: "متصل عبر الشبكة المحلية"; turn the
   phone's Wi-Fi off and edit: "متصل عبر الإنترنت".
8. Kill switches: turn Relay off → internet sync stops with a plain
   message, LAN continues; turn Sync off → everything stops, nothing lost.
9. Unlink the phone from the PC; check the phone is refused and the
   console shows it revoked; delete the test group in the console.
