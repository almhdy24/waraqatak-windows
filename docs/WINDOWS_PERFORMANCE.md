# Windows performance

## How it is measured

- `test/perf/benchmark_test.dart` (CI job `bench`, artifact
  `benchmark-bench-x64-windows-latest/results.json`): a generated,
  anonymised store of 100,000 invoices and 500,000 lines (2,000 customers,
  5,000 items). Each scenario runs with the old SQLite settings and with
  `SqliteTuning`, in alternating order, keeping the best warm run, and the
  test fails if any result differs between the two. The journal rebuild
  uses a fresh 10,000-document store per setting.
- Mode: `flutter test` (JIT, debug asserts on), so absolute numbers are
  higher than the release build; the old/tuned comparison is on the same
  runner in the same process.
- Cold start: the build job launches the release build and times process
  start to a responsive window (`build/bench/startup.json`, step summary).
- Not measured: applying a large sync page (needs a two-device session; the
  sync parity scenarios cover its correctness).

## Budgets and results (CI run 51144773956, windows-latest x64)

| Scenario | Budget | Old | Tuned | Change | Budget met |
|---|---|---|---|---|---|
| Cold start to responsive window (release) | ~2 s | — | 2.31 s x64, 2.14 s ARM64 | — | about (slightly over on x64) |
| Database open + post-open migrations | 300 ms | 178 ms | 155 ms | -13% | yes |
| First page of documents (50 rows) | 100 ms | 2 ms | 2 ms | -1% | yes |
| Page 41 of documents | 100 ms | 2 ms | 2 ms | -1% | yes |
| Search documents by number | 100 ms | 148 ms | 148 ms | 0% | **no** |
| Search customers | 100 ms | 2 ms | 2 ms | -2% | yes |
| Search items by code | 100 ms | 5 ms | 5 ms | -5% | yes |
| Sales by item (3 years) | 1 s | 1.94 s | 1.91 s | -2% | **no** |
| Receivables aging | 1 s | 1.37 s | 1.33 s | -3% | **no** |
| Ledger load (derived books) | 2 s | 6.15 s | 6.20 s | +1% | **no** |
| Report PDF, 1,000 lines | 1 s | 395 ms | 393 ms | 0% | yes |
| CSV export, 50,000 rows | 500 ms | 88 ms | 168 ms | noise (no database work; 103 → 85 ms in the previous run) | yes |
| Save an invoice (5 lines) | 100 ms | 50 ms | 12 ms | **-76%** | yes |
| Journal rebuild, 10,000 documents | 10 s | 108 s | 65 s | **-40%** | **no** |
| Process memory at the end of the benchmark | — | — | 193 MB | — | — |

## Optimizations

| Change | Result | Kept |
|---|---|---|
| SQLite WAL journal, `temp_store=MEMORY`, 16 MB page cache (`lib/database/sqlite_tuning.dart`); `synchronous` stays FULL so a saved invoice survives a power cut | identical results; saves -76%, journal rebuild -40%, open -13% | yes |
| Release build with `--split-debug-info` (symbols in the private `debug-symbols-*` artifact) | installer + zip artifact 38 → 35.6 MB (x64), 36 → 34.3 MB (ARM64); `app.so` 15.7 MB x64, 15.1 MB ARM64 | yes |
| Indexes for the document list | already present (`idx_documents_date`, asserted by `query_plan_snapshot_test`) | no change needed |

WAL safety: the app never copies or deletes the database file (backups are
encrypted JSON exports), so the `-wal`/`-shm` files cannot be lost or
replayed into another file.

## Not changed, with options

- **Journal rebuild** (65 s per 10,000 documents even after tuning). Options:
  rebuild only the entries of documents touched by a sync page; batch
  inserts per entry instead of per line; run it in a background isolate with
  progress. Not done: each needs a parity test proving the journal is
  identical to a full rebuild on the fixture and on the sync parity
  scenarios, and touches accounting code.
- **Ledger load (6 s)** already runs off the UI isolate (`LedgerService`
  uses an isolate); speeding it up means caching the derived books with
  invalidation on every write.
- **Document search (148 ms)** scans all documents with `LIKE '%…%'` on
  normalised text; a full-text index would need a schema change.
- **Startup**: database open, session and settings load before the first
  frame (all needed by the first screen); cloud notices, entitlement refresh,
  backup cleanup and the journal backfill already run after `runApp`.
