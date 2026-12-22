# Interop fixture format (contract v1.0.0-rc.2, section 15.5)

Read from `android_rc2.json` (Android, `feat/device-sync`) and used as-is
for `windows_rc2.json`. One JSON object, UTF-8, pretty-printed.

## Top level (both apps)

| Field | Type | Meaning |
|---|---|---|
| `description` | string | Human note; says the keys are test keys. |
| `contract` | string | `v1.0.0-rc.2`. A replayer refuses another version. |
| `group` | hex string (32 chars) | Group id the replayer joins. |
| `inviter_device` | hex string (32 chars) | Device id of the founding device (the snapshot's author). |
| `inviter_sign_public_hex` | hex string (64 chars) | Its Ed25519 public key, pinned before the first snapshot. |
| `test_keyring` | array of `{epoch, key_hex}` | Group content keys (32 bytes, hex). **Throwaway test keys** generated for the file; never used by a real device. |
| `snapshot_b64u` | base64url, no padding | The founder's sealed snapshot taken right after founding (contract 6.x), exactly as sent on the wire: `{"c":{"$b":…}}` ciphertext envelope. |
| `batches_b64u` | array of base64url | Every sealed batch the founder holds after that snapshot, in the order its store returns them (`batchesFor(snapshot vector)`), wire format. |
| `expected` | object | Values after replay, below. |

### `expected`

Keys are row sync ids (hex). Numbers are rounded to 4 decimals
(`round(x * 10000) / 10000`).

| Field | Value per key |
|---|---|
| `products` | `[stock_quantity, average_cost or null, cost_status]` for `products` with `type = 'product'` |
| `documents` | `[type, document_number, paid, remaining, status]` for every document |
| `journal_balances_minor` | per `account_code`: `SUM(debit_minor) - SUM(credit_minor)` over `journal_lines` (integer minor units) |

## Replay procedure

1. Fresh store with the app schema (v67), not linked.
2. `joinGroup(group, keys from test_keyring, inviter_device,
   inviter_sign_public_hex)`; clear the local dirty marks.
3. `importSnapshot(snapshot_b64u)`.
4. `receive` the batches in order (pages of 20, like a session); no batch
   may be rejected.
5. Compute the three `expected` maps with the same queries and rounding
   and compare for equality; then run journal parity
   (`JournalBackfillService.verifyParity`).

A difference is a bug in one app, never something to adapt silently.

## Windows additions (`windows_rc2.json`)

Both are optional for a replayer that only knows the fields above: the top
level of `windows_rc2.json` is the **fixed scenario** in exactly the Android
layout.

| Field | Meaning |
|---|---|
| `name`, `covers` | Scenario id and what it stresses. |
| `scenarios` | Array of scenario objects, each with every top-level field above (own group, keys, snapshot, batches, `expected`). The first is the fixed scenario. |
| `expected_extra.queries` | Results of portable SQL checks (`extraQueries` in `test/sync/interop_fixture_test.dart`), each an array of result rows (arrays of column values): stock = Σ movements (count of mismatches, must be 0), invoice/purchase paid = max(0, Σ payments), duplicate numbers, negative-stock products, `budget_lines` rows by sync id (natural key year + account + month joined with U+0000), live products, reconciliation items. |
| `expected_extra.queries.reconciliation_item_keys` | Sorted `reconciliation_items.item_key` values with the local id replaced by the referenced row's sync id (`documents`, or `manual_journal_entries` for `manual`/`closing`), `L<id>` when that row has none. |
| `expected_extra.conflicts` | Sorted `[kind, table, row sync id]` of conflict records (roster conflicts excluded). |
| `expected_extra.lan_digest` | The founder's LAN digest (`engine.digest()`: per table, hash of canonical `[row id, wire row]` sorted by id, live rows only, plus `_conflicts`). The replayer's digest must be equal. |

### Scenarios in `windows_rc2.json`

| `name` | Stresses |
|---|---|
| `fixed` | The Android scenario: sales on both, stock count, payment on the other side's invoice, an edit. |
| `average_cost_order` | Purchases of one item at different costs on both devices on the same day, then a sale: average cost replayed by (date, sync id). |
| `natural_keys_and_tombstones` | Budget lines (3-column natural key) written on both sides and rewritten (delete + insert, tombstones); a product created on one side and deleted on the other. |
| `paid_rules_and_reconciliation` | Receipt and expense voucher (paid = total) beside invoice payments (paid = Σ payments); bank reconciliation ticks whose `item_key` embeds a document id. |
| `conflict_copy_and_oversell` | Same invoice edited on both (one winner, one conflict copy); overselling offline on both (negative stock, exact deltas). |
| `numbering_series` | Invoices created offline on both devices: device series, no collision. |
| `unlink_relink` | Device revoked (later change refused), relinked with a new identity. |
| `restore_resync` | Backup restored on the phone: new replica, full resync, unsent pre-restore change delivered. |
