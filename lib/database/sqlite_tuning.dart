import 'package:sqflite/sqflite.dart';

/// Desktop SQLite settings (PERF). Results are unchanged; only how SQLite
/// stores its journal and caches pages:
/// - WAL journal: readers never wait for a writer and commits write less.
/// - temp_store MEMORY: sorting and temporary indexes stay in RAM.
/// - cache_size 16 MB (default is 2 MB).
/// synchronous stays at the default FULL: a committed invoice must survive a
/// power cut, which NORMAL does not promise in WAL mode.
class SqliteTuning {
  SqliteTuning._();

  /// Turned off only by the benchmark to measure the old settings.
  static bool enabled = true;

  static Future<void> apply(Database db) async {
    if (!enabled) {
      await db.rawQuery('PRAGMA journal_mode = DELETE');
      return;
    }
    await db.rawQuery('PRAGMA journal_mode = WAL');
    await db.execute('PRAGMA temp_store = MEMORY');
    await db.execute('PRAGMA cache_size = -16384');
  }
}
