// PERF benchmark: a generated, anonymised store with 100,000 documents and
// 500,000 lines. Every scenario runs twice on the same runner, first with
// the old SQLite settings and then with SqliteTuning, and checks that both
// return the same results. Writes build/bench/results.json and prints a
// table. Run in CI only (job "bench").
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/database/sqlite_tuning.dart';
import 'package:warqatek/desktop/reports/report_pdf.dart';
import 'package:warqatek/localization/app_localizations.dart';
import 'package:warqatek/models/business.dart';
import 'package:warqatek/services/access/session_manager.dart';
import 'package:warqatek/services/accounting/journal_backfill_service.dart';
import 'package:warqatek/services/accounting/ledger_service.dart';
import 'package:warqatek/services/business_reporting_service.dart';
import 'package:warqatek/services/csv_service.dart';
import 'package:warqatek/services/document_service.dart';

const docs = 100000;
const linesPerDoc = 5;
const contacts = 2000;
const products = 5000;

/// Median of [runs] timings in milliseconds; also returns the last result.
Future<(double, Object?)> time(
  Future<Object?> Function() f, {
  int runs = 3,
}) async {
  final t = <double>[];
  Object? last;
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    last = await f();
    sw.stop();
    t.add(sw.elapsedMicroseconds / 1000);
  }
  t.sort();
  return (t[t.length ~/ 2], last);
}

Future<void> generate(Database db, {int count = docs}) async {
  final rnd = math.Random(42);
  await db.transaction((txn) async {
    final b = txn.batch();
    for (var i = 1; i <= contacts; i++) {
      b.rawInsert(
        "INSERT INTO contacts (name, phone, type) VALUES (?, ?, 'customer')",
        ['عميل $i', '09${(10000000 + i)}'],
      );
    }
    for (var i = 1; i <= products; i++) {
      b.rawInsert(
        'INSERT INTO products (name, code, sale_price, purchase_price, '
        "stock_quantity, category, type) VALUES (?, ?, ?, ?, 0, ?, 'product')",
        ['صنف $i', 'C$i', 10.0 + i % 300, 6.0 + i % 200, 'فئة ${i % 40}'],
      );
    }
    await b.commit(noResult: true);
  });
  final start = DateTime(2024, 1, 1);
  for (var chunk = 0; chunk < count; chunk += 5000) {
    await db.transaction((txn) async {
      final b = txn.batch();
      for (var i = chunk; i < chunk + 5000 && i < count; i++) {
        final id = i + 1;
        final date = start.add(Duration(minutes: i * 9)).toIso8601String();
        var total = 0.0;
        final items = <List<Object>>[];
        for (var j = 0; j < linesPerDoc; j++) {
          final q = 1 + rnd.nextInt(5).toDouble();
          final p = 10.0 + rnd.nextInt(300);
          total += q * p;
          items.add([id, 1 + rnd.nextInt(products), 'صنف', q, p, q * p]);
        }
        final paid = i.isEven ? total : 0.0;
        b.rawInsert(
          'INSERT INTO documents (id, type, document_number, date, contact_id, '
          'recipient_name, subtotal, total, paid, remaining, status, currency_code) '
          "VALUES (?, 'invoice', ?, ?, ?, ?, ?, ?, ?, ?, ?, 'SDG')",
          [
            id,
            'INV-${id.toString().padLeft(6, '0')}',
            date,
            1 + i % contacts,
            'عميل ${1 + i % contacts}',
            total,
            total,
            paid,
            total - paid,
            paid == total ? 'paid' : 'issued',
          ],
        );
        for (final it in items) {
          b.rawInsert(
            'INSERT INTO document_items (document_id, product_id, description, '
            'quantity, price, total) VALUES (?, ?, ?, ?, ?, ?)',
            it,
          );
        }
      }
      await b.commit(noResult: true);
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final results = <String, Map<String, double>>{};

  test('benchmark old vs tuned SQLite settings', () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    SessionManager.instance.setMultiUserEnabledForTesting(false);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('bench_');
    await databaseFactory.setDatabasesPath(dir.path);
    final h = DatabaseHelper.instance;
    await h.closeDatabase();
    SqliteTuning.enabled = false;
    final db = await h.database;
    await h.insertBusiness(
      const Business(
        name: 'متجر',
        ownerName: 'م',
        phone: '1',
        address: 'x',
        currencyCode: 'SDG',
      ),
    );
    final gen = Stopwatch()..start();
    await generate(db);
    gen.stop();
    debugPrint('generated in ${gen.elapsed.inSeconds}s');
    final business = (await h.getFirstBusiness())!;
    final l = AppLocalizations('ar');
    final expected = <String, Object?>{};

    // Alternating order; each metric keeps its best (warm) run, so neither
    // setting profits from running second.
    for (final tuned in [false, true, true, false]) {
      final label = tuned ? 'tuned' : 'old';
      await h.closeDatabase();
      SqliteTuning.enabled = tuned;
      void put(String k, double ms) {
        final m = results[k] ??= {};
        m[label] = math.min(m[label] ?? double.infinity, ms);
      }

      void same(String k, Object? v) {
        final s = jsonEncode(v);
        if (expected.containsKey(k)) {
          expect(s, expected[k], reason: '$k differs with tuned settings');
        } else {
          expected[k] = s;
        }
      }

      final (open, _) = await time(() async {
        await h.closeDatabase();
        return (await h.database).isOpen;
      });
      put('db_open_ms', open);

      final (page, p) = await time(
        () async => [
          for (final d in await h.getDocumentsPage(limit: 50)) d.documentNumber,
        ],
      );
      put('list_first_page_ms', page);
      same('page', p);

      final (page200, p2) = await time(
        () async => [
          for (final d in await h.getDocumentsPage(limit: 50, offset: 2000))
            d.documentNumber,
        ],
      );
      put('list_page_41_ms', page200);
      same('page41', p2);

      final (sDoc, r1) = await time(
        () async => [for (final d in await h.searchDocuments('INV-0543')) d.id],
      );
      put('search_document_ms', sDoc);
      same('sdoc', r1);
      final (sCon, r2) = await time(
        () async => [for (final c in await h.searchContacts('عميل 17')) c.id],
      );
      put('search_contact_ms', sCon);
      same('scon', r2);
      final (sPro, r3) = await time(
        () async => [
          for (final p in await h.searchProducts('C123', limit: 20)) p.id,
        ],
      );
      put('search_product_ms', sPro);
      same('spro', r3);

      final (perf, r4) = await time(() async {
        final s = await BusinessReportingService.instance.getProductPerformance(
          from: DateTime(2024),
          to: DateTime(2026, 12, 31),
        );
        return [s.items.length, s.totalSalesRevenue.toStringAsFixed(2)];
      }, runs: 1);
      put('report_sales_by_item_ms', perf);
      same('perf', r4);

      final (aging, r5) = await time(() async {
        final a = await BusinessReportingService.instance.getAgingReport(
          documentType: 'invoice',
          asOf: DateTime(2026, 12, 31),
        );
        return [a.contactItems.length, a.overall.total.toStringAsFixed(2)];
      }, runs: 1);
      put('report_aging_ms', aging);
      same('aging', r5);

      final (ledger, r6) = await time(() async {
        final b = await LedgerService.load();
        return b.entries.length;
      }, runs: 1);
      put('report_ledger_load_ms', ledger);
      same('ledger', r6);

      final (csv, _) = await time(
        () async => CsvService.instance
            .exportReportToCsv(
              headers: const ['a', 'b', 'c', 'd', 'e', 'f'],
              rows: [
                for (var i = 0; i < 50000; i++)
                  ['INV-$i', 'عميل $i', i, i * 1.5, '2026-01-01', 'paid'],
              ],
            )
            .length,
        runs: 1,
      );
      put('export_csv_50k_ms', csv);

      final (pdf, _) = await time(
        () async => (await buildReportPdf(
          business: business,
          l: l,
          data: ReportPrint(
            title: 'تقرير',
            headers: const ['رقم', 'عميل', 'مبلغ'],
            numeric: const [false, false, true],
            flex: const [1, 2, 1],
            lines: [
              for (var i = 0; i < 1000; i++)
                PdfLine(['INV-$i', 'عميل $i', '$i.00']),
            ],
          ),
        )).length,
        runs: 1,
      );
      put('pdf_1000_lines_ms', pdf);
    }

    // Saving changes the data, so it is timed after every comparison.
    for (final tuned in [false, true, true, false]) {
      await h.closeDatabase();
      SqliteTuning.enabled = tuned;
      final label = tuned ? 'tuned' : 'old';
      void put(String k, double ms) {
        final m = results[k] ??= {};
        m[label] = math.min(m[label] ?? double.infinity, ms);
      }

      final (save, _) = await time(
        () async => DocumentService.createDocument(
          type: 'invoice',
          business: business,
          strictStock: false,
          items: [
            for (var j = 0; j < 5; j++)
              DocumentItemInput(description: 'b$j', quantity: 1, price: 10),
          ],
        ),
      );
      put('document_save_ms', save);
    }

    // Journal rebuild on a fresh 10,000-document store per setting (tuned
    // first, so the old settings are not favoured by order); the resulting
    // journal must be identical.
    for (final tuned in [true, false]) {
      await h.closeDatabase();
      final small = Directory.systemTemp.createTempSync('bench_small_');
      await databaseFactory.setDatabasesPath(small.path);
      SqliteTuning.enabled = tuned;
      final sdb = await h.database;
      await h.insertBusiness(
        const Business(
          name: 'متجر',
          ownerName: 'م',
          phone: '1',
          address: 'x',
          currencyCode: 'SDG',
        ),
      );
      await generate(sdb, count: 10000);
      final sw = Stopwatch()..start();
      final n = await JournalBackfillService.rebuildJournal();
      sw.stop();
      (results['journal_rebuild_10k_ms'] ??= {})[tuned ? 'tuned' : 'old'] =
          sw.elapsedMicroseconds / 1000;
      final lines = (await (await h.database).rawQuery(
        'SELECT COUNT(*) n, SUM(debit_minor) d, SUM(credit_minor) c FROM journal_lines',
      )).first;
      final v = jsonEncode([n, lines]);
      if (expected.containsKey('journal')) {
        expect(
          v,
          expected['journal'],
          reason: 'journal differs with tuned settings',
        );
      } else {
        expected['journal'] = v;
      }
    }

    await h.closeDatabase();
    SqliteTuning.enabled = true;
    final out = Directory('build/bench')..createSync(recursive: true);
    File('${out.path}/results.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'documents': docs,
        'lines': docs * linesPerDoc,
        'mode': 'flutter test (JIT, debug asserts on)',
        'rss_mb_end': ProcessInfo.currentRss / (1024 * 1024),
        'results': results,
      }),
    );
    final b = StringBuffer(
      '\n| metric | old | tuned | change |\n|---|---|---|---|\n',
    );
    for (final e in results.entries) {
      final o = e.value['old'] ?? 0;
      final t = e.value['tuned'] ?? 0;
      final pct = o == 0 ? '' : '${((t - o) / o * 100).round()}%';
      b.writeln('| ${e.key} | ${o.round()} | ${t.round()} | $pct |');
    }
    debugPrint(b.toString());
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  }, timeout: const Timeout(Duration(minutes: 45)));
}
