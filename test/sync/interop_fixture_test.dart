// Cross-app interop fixtures (contract 15.5, docs/interop-fixtures/FORMAT.md).
//
// 1. Replays the committed Android fixture (android_rc2.json) on a fresh
//    Windows store: join with the test keys, import the snapshot, receive the
//    batches in order, then compare every recorded value. Fails loudly when
//    the file is missing.
// 2. Generates the Windows fixture (windows_rc2.json, same format plus extra
//    scenarios) from two in-process devices and replays it on a third store.
//    WINDOWS_INTEROP_OUT=<path> writes it (CI uploads it as an artifact).
// 3. Replays the committed windows_rc2.json (fails loudly when missing).
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show Database;
import 'package:waraqatak_sync/waraqatak_sync.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/services/accounting/bank_reconciliation_service.dart';
import 'package:warqatek/services/accounting/budget_service.dart';
import 'package:warqatek/services/accounting/journal_backfill_service.dart';
import 'package:warqatek/services/backup_service.dart';
import 'package:warqatek/services/document_service.dart';
import 'package:warqatek/services/product_service.dart';

import 'support/sync_harness.dart';

const androidFixture = 'docs/interop-fixtures/android_rc2.json';
const windowsFixture = 'docs/interop-fixtures/windows_rc2.json';
const contract = 'v1.0.0-rc.2';

double _r(Object? v) => ((v as num? ?? 0) * 10000).roundToDouble() / 10000;

/// The values both apps compare (same queries and rounding as Android).
Future<Map<String, Object?>> derivedValues(Database db) async => {
  'products': {
    for (final r in await db.rawQuery(
      "SELECT sync_id, stock_quantity, average_cost, cost_status FROM products WHERE sync_id IS NOT NULL AND type = 'product' ORDER BY sync_id",
    ))
      r['sync_id'] as String: [
        _r(r['stock_quantity']),
        r['average_cost'] == null ? null : _r(r['average_cost']),
        r['cost_status'],
      ],
  },
  'documents': {
    for (final r in await db.rawQuery(
      'SELECT sync_id, type, document_number, paid, remaining, status FROM documents WHERE sync_id IS NOT NULL ORDER BY sync_id',
    ))
      r['sync_id'] as String: [
        r['type'],
        r['document_number'],
        _r(r['paid']),
        _r(r['remaining']),
        r['status'],
      ],
  },
  'journal_balances_minor': {
    for (final r in await db.rawQuery(
      'SELECT account_code, SUM(debit_minor) - SUM(credit_minor) AS b FROM journal_lines GROUP BY account_code ORDER BY account_code',
    ))
      r['account_code'] as String: (r['b'] as num).toInt(),
  },
};

/// Portable checks recorded next to `expected` (FORMAT.md, `expected_extra`).
const extraQueries = <String, String>{
  'stock_equals_movements':
      "SELECT COUNT(*) AS n FROM products p WHERE p.type = 'product' AND ABS(p.stock_quantity - (SELECT COALESCE(SUM(quantity), 0) FROM stock_movements m WHERE m.product_id = p.id)) > 0.000001",
  'invoice_paid_equals_payments':
      "SELECT COUNT(*) AS n FROM documents d WHERE d.type IN ('invoice', 'purchase') AND ABS(d.paid - MAX(0, (SELECT COALESCE(SUM(amount), 0) FROM document_payments x WHERE x.document_id = d.id))) > 0.000001",
  'duplicate_numbers':
      'SELECT COUNT(*) AS n FROM (SELECT type, document_number FROM documents GROUP BY type, document_number HAVING COUNT(*) > 1)',
  'negative_stock_products':
      "SELECT COUNT(*) AS n FROM products WHERE type = 'product' AND stock_quantity < 0",
  'budget_lines':
      'SELECT sync_id, year, account_code, month, amount_minor FROM budget_lines WHERE sync_id IS NOT NULL ORDER BY sync_id',
  'products_live': "SELECT COUNT(*) AS n FROM products WHERE type = 'product'",
  'reconciliation_items': 'SELECT COUNT(*) AS n FROM reconciliation_items',
};

Future<Map<String, Object?>> extraValues(Database db) async {
  final out = <String, Object?>{};
  for (final e in extraQueries.entries) {
    final rows = await db.rawQuery(e.value);
    out[e.key] = [for (final r in rows) r.values.toList()];
  }
  // reconciliation_items.item_key with the local id replaced by the
  // referenced row's sync id (L<id> when it has none), so both stores
  // compare the same text (contract embedded refs, codec A5).
  final keys = <String>[];
  for (final r in await db.rawQuery(
    'SELECT item_key FROM reconciliation_items ORDER BY id',
  )) {
    final parts = (r['item_key'] as String).split(':');
    if (parts.length >= 3) {
      final id = int.tryParse(parts[1]);
      final table = const {'manual', 'closing'}.contains(parts[0])
          ? 'manual_journal_entries'
          : 'documents';
      final s = id == null
          ? null
          : (await db.rawQuery('SELECT sync_id FROM $table WHERE id = ?', [
              id,
            ])).firstOrNull?['sync_id'];
      parts[1] = s is String ? s : 'L${parts[1]}';
    }
    keys.add(parts.join(':'));
  }
  out['reconciliation_item_keys'] = keys..sort();
  return out;
}

Future<List<List<String>>> conflictList(SyncEngine e) async {
  final c = [
    for (final x in await e.conflicts())
      if (!x.id.startsWith('roster')) [x.kind, x.table, x.row],
  ]..sort((a, b) => a.join('|').compareTo(b.join('|')));
  return c;
}

/// Replays one fixture map on a fresh store and checks everything it records.
Future<void> replay(
  Directory root,
  Map<String, Object?> f,
  String label,
) async {
  final other = await Side.create(root, 'replay-$label', platform: 'windows');
  try {
    await other.engine.joinGroup(
      groupId: f['group'] as String,
      keys: [
        for (final k
            in (f['test_keyring'] as List).cast<Map<String, dynamic>>())
          GroupKey(k['epoch'] as int, hexDecode(k['key_hex'] as String)),
      ],
      inviterDevice: f['inviter_device'] as String,
      inviterSignPublic: hexDecode(f['inviter_sign_public_hex'] as String),
      platform: 'windows',
    );
    await other.db.delete('sync_dirty');
    await other.engine.importSnapshot(b64uDecode(f['snapshot_b64u'] as String));
    final batches = [
      for (final b in (f['batches_b64u'] as List).cast<String>()) b64uDecode(b),
    ];
    for (var i = 0; i < batches.length; i += 20) {
      final page = batches.sublist(i, min(i + 20, batches.length));
      final rep = await other.engine.receive(List<Uint8List>.from(page));
      expect(rep.rejected, 0, reason: '$label batch page $i: ${rep.problems}');
    }
    final got = jsonDecode(jsonEncode(await derivedValues(other.db)));
    final want = jsonDecode(jsonEncode(f['expected']));
    expect(got, want, reason: '$label: derived values differ');
    // Invariants every replay must hold, recorded or not.
    await JournalBackfillService.verifyParity(executor: other.db);
    final x = await extraValues(other.db);
    expect(x['stock_equals_movements'], [
      [0],
    ], reason: '$label stock = Σ movements');
    expect(x['invoice_paid_equals_payments'], [
      [0],
    ], reason: '$label paid = Σ payments');
    expect(x['duplicate_numbers'], [
      [0],
    ], reason: '$label unique numbers');
    final extra = f['expected_extra'] as Map<String, dynamic>?;
    if (extra != null) {
      final gotX = jsonDecode(jsonEncode(x)) as Map<String, dynamic>;
      for (final k in (extra['queries'] as Map<String, dynamic>).keys) {
        expect(gotX[k], extra['queries'][k], reason: '$label query $k');
      }
      expect(
        jsonDecode(jsonEncode(await conflictList(other.engine))),
        extra['conflicts'],
        reason: '$label conflict copies',
      );
      expect(
        await other.engine.digest(),
        Map<String, String>.from(extra['lan_digest'] as Map),
        reason: '$label LAN digest',
      );
    }
    // The decrypted data is the synthetic test shop, nothing real.
    final names = await other.db.rawQuery('SELECT name FROM businesses');
    expect(
      [for (final n in names) n['name']],
      everyElement('متجر الاختبار'),
      reason: '$label business',
    );
  } finally {
    await other.close();
    DatabaseHelper.documentSeries = null;
  }
}

Map<String, Object?> loadFixture(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    fail(
      'Interop fixture $path is missing. It is committed on purpose; '
      'a missing file must not skip the cross-app check.',
    );
  }
  final f = (jsonDecode(file.readAsStringSync()) as Map)
      .cast<String, Object?>();
  expect(f['contract'], contract, reason: '$path contract version');
  return f;
}

// ------------------------------------------------------------ scenarios

Future<int> buy(int product, double qty, double cost) async =>
    DocumentService.createDocument(
      type: 'purchase',
      business: await business(),
      recipientName: 'مورد',
      items: [
        DocumentItemInput(
          description: 'شراء',
          quantity: qty,
          price: cost,
          productId: product,
        ),
      ],
      paid: qty * cost,
    );

Future<String> syncIdOf(Side s, String table, int id) async =>
    (await s.db.rawQuery('SELECT sync_id FROM $table WHERE id = ?', [
          id,
        ])).first['sync_id']
        as String;

Future<int> localIdOf(Side s, String table, String syncId) async =>
    (await s.db.rawQuery('SELECT id FROM $table WHERE sync_id = ?', [
          syncId,
        ])).first['id']
        as int;

typedef Scenario = Future<void> Function(Side pc, Side phone, Random r);

/// Every scenario starts from the same founded group: the snapshot is taken
/// right after founding; the batches are everything after it.
final scenarios = <String, (String, Scenario)>{
  'fixed': (
    'The Android fixed scenario: sales on both, a stock count, a payment on the other side\'s invoice, an edit.',
    (pc, phone, r) async {
      final inv = await phone.act(() => sell(r));
      await pc.act(() async => adjust((await productIds()).first, 7));
      await settle(phone, pc);
      final invOnPc = await localIdOf(
        pc,
        'documents',
        await syncIdOf(phone, 'documents', inv),
      );
      await pc.act(() => pay(invOnPc, 25));
      await phone.act(() => sell(r));
      await settle(phone, pc);
      await phone.act(() => editQuantity(inv, 3));
    },
  ),
  'average_cost_order': (
    'Purchases of one item at different costs on both devices on the same day, then sales: the weighted average is replayed by (date, sync id).',
    (pc, phone, r) async {
      final p = await pc.act(() async => (await productIds())[1]);
      final phoneP = await localIdOf(
        phone,
        'products',
        await syncIdOf(pc, 'products', p),
      );
      await pc.act(() => buy(p, 10, 50));
      await phone.act(() => buy(phoneP, 10, 70));
      await pc.act(() => buy(p, 5, 61.37));
      await phone.act(() => sell(r));
    },
  ),
  'natural_keys_and_tombstones': (
    'Budget lines (natural key year+account+month joined with U+0000) written on both devices, rewritten (delete and insert) and a product created on one device and deleted on the other.',
    (pc, phone, r) async {
      await pc.act(
        () => BudgetService.setMonthly(
          2026,
          '4100',
          List.generate(12, (i) => 100.0 + i),
        ),
      );
      await phone.act(
        () => BudgetService.setMonthly(
          2026,
          '4100',
          List.generate(12, (i) => 200.0 + i),
        ),
      );
      await settle(phone, pc);
      await pc.act(
        () => BudgetService.setMonthly(
          2026,
          '4100',
          List.generate(12, (i) => 300.0 + i),
        ),
      );
      final temp = await phone.act(
        () => ProductService.createProduct(
          name: 'صنف مؤقت',
          barcode: 'TMP-1',
          salePrice: 10,
          purchasePrice: 5,
          stockQuantity: 0,
        ),
      );
      await settle(phone, pc);
      final onPc = await localIdOf(
        pc,
        'products',
        await syncIdOf(phone, 'products', temp),
      );
      await pc.act(() => ProductService.deleteProduct(onPc));
    },
  ),
  'paid_rules_and_reconciliation': (
    'Receipts and vouchers (paid = total) next to invoices and purchases (paid = Σ payments), and a bank reconciliation tick whose item_key embeds a document id.',
    (pc, phone, r) async {
      await phone.act(
        () async => DocumentService.createDocument(
          type: 'payment_receipt',
          business: await business(),
          recipientName: 'عميل',
          items: const [
            DocumentItemInput(description: 'سند قبض', quantity: 1, price: 40),
          ],
          paid: 40,
            paymentMethod: 'cash',
        ),
      );
      await pc.act(
        () async => DocumentService.createDocument(
          type: 'expense_voucher',
          business: await business(),
          recipientName: 'مصروف',
          items: const [
            DocumentItemInput(description: 'سند صرف', quantity: 1, price: 15),
          ],
          paid: 15,
            paymentMethod: 'cash',
        ),
      );
      final inv = await pc.act(() => sell(r));
      await pc.act(() => pay(inv, 12.5));
      await settle(phone, pc);
      await pc.act(() async {
        final session = await BankReconciliationService.startSession(
          accountCode: '1110',
          statementDate: DateTime.now(),
          statementBalance: 0,
        );
        final view = await BankReconciliationService.load(session);
        for (final tx in view.transactions.take(2)) {
          await BankReconciliationService.setReconciled(
            session,
            tx,
            reconciled: true,
          );
        }
      });
    },
  ),
  'conflict_copy_and_oversell': (
    'The same invoice edited on both devices (one winner, one conflict copy) and offline overselling on both (exact deltas, negative stock).',
    (pc, phone, r) async {
      final doc = await pc.act(() async => (await invoiceIds()).first);
      final phoneDoc = await localIdOf(
        phone,
        'documents',
        await syncIdOf(pc, 'documents', doc),
      );
      await pc.act(() => editQuantity(doc, 3));
      await phone.act(() => editQuantity(phoneDoc, 2));
      await phone.act(() => sell(r, oversell: true));
      await pc.act(() => sell(r, oversell: true));
    },
  ),
  'numbering_series': (
    'Invoices created offline on both devices: each carries its device series, no number collides.',
    (pc, phone, r) async {
      for (var i = 0; i < 3; i++) {
        await pc.act(() => sell(r));
        await phone.act(() => sell(r));
      }
    },
  ),
  'unlink_relink': (
    'The phone is unlinked (its later change is refused), relinks with a new identity, then both work again.',
    (pc, phone, r) async {
      await pc.engine.revokeDevice(phone.engine.deviceId);
      await pc.engine.seal();
      await phone.act(() => sell(r));
      await expectLater(syncOnce(phone, pc), throwsA(isA<SyncException>()));
      await phone.leaveAndForget();
      await pair(pc, phone);
      await settle(phone, pc);
      await phone.act(() => sell(r));
      await pc.act(() => sell(r));
    },
  ),
  'restore_resync': (
    'A backup restored on the phone: new replica, full resync, the change typed before the restore still reaches the group.',
    (pc, phone, r) async {
      final backup = await phone.act(
        () => BackupService.buildBackupJsonForTest(),
      );
      BackupService.beforeRestoreHook = phone.sealer.protectPendingChanges;
      BackupService.stageRestoreHook = (txn, disconnect) =>
        phone.store.stageRestore(txn, phone.engine, disconnect: disconnect);
      try {
        await phone.act(() => sell(r));
        await phone.act(
          () => BackupService.restoreFromJsonMap(
            jsonDecode(backup) as Map<String, dynamic>,
            createSafetyBackup: false,
          ),
        );
      } finally {
        BackupService.beforeRestoreHook = null;
        BackupService.stageRestoreHook = null;
        BackupService.afterRestoreHook = null;
      }
      await settle(phone, pc);
      await phone.act(() => sell(r));
    },
  ),
};

Future<Map<String, Object?>> generateScenario(
  Directory root,
  String name,
) async {
  final (covers, run) = scenarios[name]!;
  final pc = await Side.create(root, '$name-pc', platform: 'windows');
  final phone = await Side.create(root, '$name-phone');
  try {
    final r = Random(2026);
    await seedShop(pc, products: 5, invoices: 3);
    await pc.found();
    await pc.engine.seal();
    final snapshot = await pc.engine.makeSnapshot();
    final snapVector = await pc.engine.vector();
    await pair(pc, phone);
    await settle(phone, pc);
    await run(pc, phone, r);
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'generator $name');
    final batches = await pc.engine.batchesFor(snapVector, limit: 100000);
    final extra = await extraValues(pc.db);
    return {
      'name': name,
      'covers': covers,
      'description':
          'Waraqatak Windows interop fixture, contract $contract. TEST KEYS ONLY: '
          'generated for this file, never used by a real device. Replay: join with the keys '
          'and the inviter key, import the snapshot, receive the batches in order, then compare '
          '`expected` (and `expected_extra` when present).',
      'contract': contract,
      'group': pc.engine.group,
      'inviter_device': pc.engine.deviceId,
      'inviter_sign_public_hex': hexEncode(pc.engine.identity.signPublic),
      'test_keyring': [
        for (final k in pc.engine.keyring.all)
          {'epoch': k.epoch, 'key_hex': hexEncode(k.key)},
      ],
      'snapshot_b64u': b64uEncode(snapshot),
      'batches_b64u': [for (final b in batches) b64uEncode(b)],
      'expected': await derivedValues(pc.db),
      'expected_extra': {
        'queries': {
          for (final k in extraQueries.keys) k: extra[k],
          'reconciliation_item_keys': extra['reconciliation_item_keys'],
        },
        'conflicts': await conflictList(pc.engine),
        'lan_digest': await pc.engine.digest(),
      },
    };
  } finally {
    await phone.close();
    await pc.close();
    DatabaseHelper.documentSeries = null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await initSyncTests();
    BackupService.safetyBackupOverride = () async => 'test-safety-backup';
  });

  Directory tmp() => Directory.systemTemp.createTempSync('sync-interop-');

  test('Android fixture android_rc2.json replays clean on Windows', () async {
    final f = loadFixture(androidFixture);
    await replay(tmp(), f, 'android');
  }, timeout: const Timeout(Duration(minutes: 10)));

  test(
    'Windows fixture: every scenario generates and replays on a fresh store',
    () async {
      final out = <Map<String, Object?>>[];
      for (final name in scenarios.keys) {
        final f = await generateScenario(tmp(), name);
        await replay(tmp(), f, 'generated $name');
        out.add(f);
      }
      final path = Platform.environment['WINDOWS_INTEROP_OUT'];
      if (path != null && path.isNotEmpty) {
        // Top level = the fixed scenario in the Android layout (an Android
        // replayer reads it unchanged); `scenarios` holds every scenario.
        final doc = {...out.first, 'scenarios': out};
        File(path)
          ..createSync(recursive: true)
          ..writeAsStringSync(
            '${const JsonEncoder.withIndent('  ').convert(doc)}\n',
          );
      }
    },
    timeout: const Timeout(Duration(minutes: 30)),
  );

  test('committed Windows fixture windows_rc2.json replays clean', () async {
    final f = loadFixture(windowsFixture);
    await replay(tmp(), f, 'windows top level');
    final list = (f['scenarios'] as List?)?.cast<Map<String, dynamic>>();
    expect(list, isNotNull, reason: 'windows_rc2.json has no scenarios');
    for (final s in list!) {
      await replay(tmp(), s.cast<String, Object?>(), 'windows ${s['name']}');
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
