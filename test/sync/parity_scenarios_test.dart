// Derived-value parity between two SQLite devices (contract 5.7, 15.3):
// stock, average cost, paid/remaining/status, journal parity, unique
// numbers and no lost money rows, checked on BOTH devices after every
// scenario. App writes go through the app's own services.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/services/accounting/budget_service.dart';
import 'package:warqatek/services/backup_service.dart';
import 'package:warqatek/sync/sqlite_sync_store.dart';
import 'package:warqatek/sync/sync_service.dart' show SyncService;

import 'support/sync_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Side pc;
  late Side phone;

  setUpAll(() async {
    await initSyncTests();
    BackupService.safetyBackupOverride = () async => 'test-safety-backup';
  });

  setUp(() async {
    root = Directory.systemTemp.createTempSync('sync-parity-');
    pc = await Side.create(root, 'pc', platform: 'windows');
    phone = await Side.create(root, 'phone');
    await seedShop(pc);
    await pc.found();
    await pair(pc, phone);
    await settle(phone, pc);
  });

  tearDown(() async {
    BackupService.safetyBackupOverride = () async => 'test-safety-backup';
    BackupService.stageRestoreHook = null;
    BackupService.beforeRestoreHook = null;
    BackupService.afterRestoreHook = null;
    await phone.close();
    await pc.close();
    DatabaseHelper.documentSeries = null;
    try {
      root.deleteSync(recursive: true);
    } on FileSystemException {
      // Windows may hold the file for a moment; the temp dir is discarded.
    }
  });

  test('join: the phone imports the PC state from a snapshot', () async {
    final n = (await phone.db.rawQuery("SELECT COUNT(*) AS n FROM documents WHERE type = 'invoice'")).first['n'];
    expect(n, 6);
    expect(await phone.engine.series(), isNotNull);
    expect(await phone.engine.series(), isNot(await pc.engine.series()));
    await expectParity([pc, phone], reason: 'join');
  });

  test('concurrent edits on both sides (different documents)', () async {
    final r = Random(11);
    await pc.act(() async {
      await sell(r);
      await sell(r);
    });
    await phone.act(() async {
      await sell(r);
      final ids = await productIds();
      await adjust(ids[1], -2);
    });
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'concurrent');
    // Series numbering: new numbers carry the device series (5.3).
    final s = await phone.engine.series();
    final mine = await phone.db.rawQuery(
      "SELECT document_number FROM documents WHERE document_number LIKE 'INV-$s-%'",
    );
    expect(mine, isNotEmpty);
  });

  test('offline period: many changes on both, then one sync', () async {
    final r = Random(23);
    for (var i = 0; i < 6; i++) {
      await pc.act(() => sell(r));
      await phone.act(() => sell(r));
    }
    await pc.act(() async {
      final ids = await productIds();
      await adjust(ids[2], 5);
    });
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'offline');
  });

  test('the same invoice edited on both: one winner, one conflict copy', () async {
    final doc = await pc.act(() async => (await invoiceIds()).first);
    final docSync = (await pc.db.rawQuery('SELECT sync_id FROM documents WHERE id = ?', [doc])).first['sync_id'] as String;
    final phoneDoc = (await phone.db.rawQuery('SELECT id FROM documents WHERE sync_id = ?', [docSync])).first['id'] as int;
    await pc.act(() => editQuantity(doc, 3));
    await phone.act(() => editQuantity(phoneDoc, 2));
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'same invoice');
    for (final s in [pc, phone]) {
      final c = await s.engine.conflicts();
      expect(c.where((x) => x.kind == ConflictKinds.concurrentEdit && x.row == docSync), hasLength(1), reason: s.name);
    }
  });

  test('payments on both sides of the same invoice add up', () async {
    final doc = await pc.act(() async => (await invoiceIds())[1]);
    final docSync = (await pc.db.rawQuery('SELECT sync_id FROM documents WHERE id = ?', [doc])).first['sync_id'] as String;
    final phoneDoc = (await phone.db.rawQuery('SELECT id FROM documents WHERE sync_id = ?', [docSync])).first['id'] as int;
    final before = (await pc.db.rawQuery('SELECT paid FROM documents WHERE id = ?', [doc])).first['paid'] as num;
    await pc.act(() => pay(doc, 20));
    await phone.act(() => pay(phoneDoc, 30));
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'payments');
    for (final s in [pc, phone]) {
      final paid = (await s.db.rawQuery('SELECT paid FROM documents WHERE sync_id = ?', [docSync])).first['paid'] as num;
      expect(paid, closeTo(before + 50, 1e-6), reason: s.name);
    }
  });

  test('stock movements on both sides of the same product', () async {
    final pid = await pc.act(() async => (await productIds()).first);
    final psync = (await pc.db.rawQuery('SELECT sync_id FROM products WHERE id = ?', [pid])).first['sync_id'] as String;
    final phonePid = (await phone.db.rawQuery('SELECT id FROM products WHERE sync_id = ?', [psync])).first['id'] as int;
    final before = (await pc.db.rawQuery('SELECT stock_quantity FROM products WHERE id = ?', [pid])).first['stock_quantity'] as num;
    await pc.act(() => adjust(pid, -3));
    await phone.act(() => adjust(phonePid, 7));
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'stock both');
    for (final s in [pc, phone]) {
      final q = (await s.db.rawQuery('SELECT stock_quantity FROM products WHERE sync_id = ?', [psync])).first['stock_quantity'] as num;
      expect(q, closeTo(before + 4, 1e-6), reason: s.name);
    }
  });

  test('overselling offline: exact deltas, negative stock shown on both', () async {
    final r = Random(5);
    await phone.act(() => sell(r, oversell: true));
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'oversell');
    final negative = await pc.db.rawQuery("SELECT 1 FROM products WHERE type = 'product' AND stock_quantity < 0");
    expect(negative, isNotEmpty);
  });

  void protectRestore() {
    BackupService.beforeRestoreHook = phone.sealer.protectPendingChanges;
    BackupService.stageRestoreHook = (txn, disconnect) =>
        phone.store.stageRestore(txn, phone.engine, disconnect: disconnect);
  }

  Future<Map<String, dynamic>> prepareRestore() async {
    protectRestore();
    final backup = await phone.act(BackupService.buildBackupJsonForTest);
    return jsonDecode(backup) as Map<String, dynamic>;
  }

  test('linked restore refuses missing hooks and failed preparation', () async {
    final backup = await prepareRestore();
    final sale = await phone.act(() => sell(Random(71)));
    final original = phone.engine.replica;
    BackupService.beforeRestoreHook = null;
    await expectLater(BackupService.restoreFromJsonMap(backup),
        throwsA(isA<RestoreProtectionException>()));
    BackupService.beforeRestoreHook = () async => throw const SyncException('too_large');
    await expectLater(BackupService.restoreFromJsonMap(backup),
        throwsA(isA<RestoreProtectionException>()));
    expect(await phone.db.query('documents', where: 'id = ?', whereArgs: [sale]), hasLength(1));
    expect(await phone.db.query('sync_dirty'), isNotEmpty);
    expect(phone.engine.replica, original);
    expect(BackupService.restoreBusy, isFalse);
  });

  test('linked safety copy is mandatory and failure keeps the sale for retry', () async {
    final backup = await prepareRestore();
    final sale = await phone.act(() => sell(Random(72)));
    final original = phone.engine.replica;
    BackupService.safetyBackupOverride = () async => throw const FileSystemException('full');
    await expectLater(BackupService.restoreFromJsonMap(backup, createSafetyBackup: false),
        throwsA(isA<RestoreProtectionException>()));
    expect(phone.engine.replica, original);
    expect(await phone.db.query('documents', where: 'id = ?', whereArgs: [sale]), hasLength(1));
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'safety file failed');
  });

  test('concurrent restore and sync are excluded, late sales stop replacement', () async {
    final backup = await prepareRestore();
    final original = phone.engine.replica;
    late int sale;
    BackupService.safetyBackupOverride = () async {
      expect(BackupService.restoreBusy, isTrue);
      await expectLater(BackupService.restoreFromJsonMap(backup),
          throwsA(isA<RestoreProtectionException>().having((e) => e.busy, 'busy', isTrue)));
      await expectLater(SyncService.instance.pause(), throwsA(isA<SyncException>()));
      sale = await phone.act(() => sell(Random(73)));
      return 'test-safety-backup';
    };
    await expectLater(BackupService.restoreFromJsonMap(backup),
        throwsA(isA<RestoreProtectionException>()));
    expect(phone.engine.replica, original);
    expect(await phone.db.query('documents', where: 'id = ?', whereArgs: [sale]), hasLength(1));
    expect(BackupService.restoreBusy, isFalse);
  });

  test('a skipped dirty mark blocks restore before the safety copy', () async {
    final backup = await prepareRestore();
    await phone.act(() => sell(Random(74)));
    BackupService.beforeRestoreHook = () async {};
    var copied = false;
    BackupService.safetyBackupOverride = () async {
      copied = true;
      return 'test-safety-backup';
    };
    await expectLater(BackupService.restoreFromJsonMap(backup),
        throwsA(isA<RestoreProtectionException>()));
    expect(copied, isFalse);
    expect(await phone.db.query('sync_dirty'), isNotEmpty);
  });

  test('recorded but unbatched operations also block a partial preparation', () async {
    final backup = await prepareRestore();
    await phone.act(() => sell(Random(75)));
    await phone.sealer.sealDirty();
    BackupService.beforeRestoreHook = () async {};
    expect(await phone.db.query('sync_dirty'), isEmpty);
    expect(await phone.db.query('sync_ops', where: 'batch_seq IS NULL'), isNotEmpty);
    await expectLater(BackupService.restoreFromJsonMap(backup),
        throwsA(isA<RestoreProtectionException>()));
    expect(await phone.db.query('sync_ops', where: 'batch_seq IS NULL'), isNotEmpty);
  });

  test('return to a safety copy never disconnects before the replacement commits', () async {
    final backup = await prepareRestore();
    var disconnected = false;
    BackupService.safetyBackupOverride = () async => throw const FileSystemException('full');
    await expectLater(BackupService.restoreFromJsonMap(backup, disconnectAfterRestore: () async {
      disconnected = true;
    }), throwsA(isA<RestoreProtectionException>()));
    expect(disconnected, isFalse);
    expect(await phone.engine.needsSnapshot(), isFalse);
  });

  test('failed replica staging rolls back SQLite and leaves the live identity intact', () async {
    final backup = await prepareRestore();
    final original = phone.engine.replica;
    BackupService.stageRestoreHook = (txn, disconnect) async {
      await phone.store.stageRestore(txn, phone.engine);
      throw StateError('simulated interruption before commit');
    };
    await expectLater(BackupService.restoreFromJsonMap(backup),
        throwsA(isA<RestoreProtectionException>()));
    expect(phone.engine.replica, original);
    expect(await phone.store.transaction((t) => t.getState(StateKeys.replica)), original);
    expect(await phone.engine.needsSnapshot(), isFalse);
    expect((await phone.db.query('sync_context')).single['applying'], 0);
    expect(BackupService.restoreBusy, isFalse);
  });

  test('a newer snapshot cannot replace a sale made after the initial seal', () async {
    await pc.act(() => sell(Random(81)));
    await pc.sealer.protectPendingChanges();
    final snapshot = await pc.engine.makeSnapshot();
    await phone.sealer.protectPendingChanges();
    expect(await phone.engine.needsSnapshot(), isFalse);
    final id = await phone.act(() => sell(Random(82)));

    await expectLater(phone.engine.importSnapshot(snapshot), throwsA(isA<SyncException>()
        .having((e) => e.code, 'code', SyncErrorCodes.busy)));
    expect(await phone.db.query('documents', where: 'id = ?', whereArgs: [id]), hasLength(1));
    expect(await phone.db.query('sync_dirty'), isNotEmpty);
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'retry after late sale');
  });

  test('incomplete history after replay rolls back the snapshot wipe', () async {
    await phone.sealer.protectPendingChanges();
    final before = await phone.engine.vector();
    expect(before.values.any((seq) => seq > 0), isTrue);
    await expectLater(phone.store.run((txn) async {
      await txn.wipeSyncedData();
      await txn.setState(StateKeys.vector, Canonical.encodeString(<String, int>{}));
    }), throwsA(isA<SyncException>()
        .having((e) => e.code, 'code', SyncErrorCodes.snapshotUnavailable)));
    expect(await phone.engine.vector(), before);
    await expectParity([pc, phone], reason: 'rollback incomplete replay');
  });

  test('an invoice during join preparation aborts membership', () async {
    final fresh = await Side.create(root, 'candidate');
    try {
      await seedShop(fresh);
      late int invoice;
      await expectLater(fresh.store.joinWithBackup(fresh.engine, () async {
        invoice = await fresh.act(() => sell(Random(80)));
        return 'before-join';
      }, (_) async => fail('must stop before joining')), throwsA(isA<SyncException>()
          .having((e) => e.code, 'code', 'join_local_changes')));
      expect(fresh.engine.isMember, isFalse);
      expect(await fresh.db.query('documents', where: 'id = ?', whereArgs: [invoice]), hasLength(1));
      expect(await fresh.db.query('sync_dirty'), isNotEmpty);
    } finally {
      await fresh.close();
    }
  });

  test('return to old copy cannot erase a sealed offline invoice', () async {
    final backup = await prepareRestore();
    final id = await phone.act(() => sell(Random(81)));
    final original = phone.engine.replica;
    await expectLater(BackupService.restoreFromJsonMap(
      backup,
      disconnectAfterRestore: () async => fail('must not disconnect'),
      deliveryConfirmed: (t) => SqliteSyncStore.deliveryConfirmed(t, phone.engine.deviceId),
    ), throwsA(isA<RestoreProtectionException>().having((e) => e.unconfirmed, 'unconfirmed', true)));
    expect(phone.engine.replica, original);
    expect(await phone.db.query('documents', where: 'id = ?', whereArgs: [id]), hasLength(1));
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'blocked disconnect');
  });

  test('legacy leave preserves hidden batches and a visible offline sale after restart', () async {
    final backup = await prepareRestore();
    final oldReplica = phone.engine.replica;
    final hidden = await phone.act(() => sell(Random(93)));
    await phone.sealer.protectPendingChanges();
    final hiddenSyncId = (await phone.db.query('documents',
        where: 'id = ?', whereArgs: [hidden])).single['sync_id'];
    expect(hiddenSyncId, isNotNull);

    // Reproduce an older client's committed restore before disconnect.
    // No actual receipt is stored for the old replica.
    await expectLater(BackupService.restoreFromJsonMap(
      backup,
      deliveryConfirmed: (_) async => true,
      disconnectAfterRestore: () async => throw StateError('interrupted'),
    ), throwsA(isA<RestoreProtectionException>()));
    await phone.store.transaction((t) => t.setState('app_disconnect_replica', null));
    expect(await phone.db.query('documents', where: 'sync_id = ?',
        whereArgs: [hiddenSyncId]), isEmpty);
    final batches = await phone.db.query('sync_batches', where: 'replica = ?',
        whereArgs: [oldReplica], orderBy: 'seq');
    expect(batches, isNotEmpty);
    final visible = await phone.act(() => sell(Random(94)));
    final dirty = await phone.db.query('sync_dirty', orderBy: 'tbl, pk');
    expect(dirty, isNotEmpty);

    final service = SyncService.instance;
    for (var attempt = 0; attempt < 2; attempt++) {
      await phone.close();
      await phone.openEngine();
      service.debugConfigure(db: phone.db, secrets: phone.secrets);
      try {
        await service.init();
        await expectLater(service.leave(), throwsA(isA<SyncException>()
            .having((e) => e.code, 'code', 'leave_pending_history')));
        expect(service.isLinked, isTrue);
        expect(await phone.engine.isRevoked(), isFalse);
        expect(await phone.db.query('sync_batches', where: 'replica = ?',
            whereArgs: [oldReplica], orderBy: 'seq'), equals(batches));
        expect(await phone.db.query('sync_dirty', orderBy: 'tbl, pk'), equals(dirty));
        expect(await phone.db.query('documents', where: 'id = ?', whereArgs: [visible]), hasLength(1));
        expect(await phone.db.query('documents', where: 'sync_id = ?',
            whereArgs: [hiddenSyncId]), isEmpty);
      } finally {
        await service.debugReset();
      }
    }
  });

  test('interruption after acknowledged disconnect commit leaves a paused copy', () async {
    final backup = await prepareRestore();
    await phone.sealer.protectPendingChanges();
    await settle(phone, pc);
    final receipt = await pc.engine.vector();
    await phone.store.transaction((t) =>
        phone.engine.setPeerState(t, pc.engine.deviceId, {'vector': receipt}));
    final original = phone.engine.replica;
    await expectLater(BackupService.restoreFromJsonMap(
      backup,
      deliveryConfirmed: (t) => SqliteSyncStore.deliveryConfirmed(t, phone.engine.deviceId),
      disconnectAfterRestore: () async => throw StateError('interrupted after commit'),
    ), throwsA(isA<RestoreProtectionException>().having((e) => e.recovery, 'recovery', true)));
    await phone.close();
    await phone.openEngine();
    expect(phone.engine.replica, isNot(original));
    expect(await phone.store.transaction((t) => t.getState('app_disconnect_replica')),
        phone.engine.replica);
    expect(await phone.store.transaction((t) => t.getState('app_paused')), '1');
    // A crash after sealing self-revocation must still permit cleanup.
    await phone.engine.revokeDevice(phone.engine.deviceId);
    await phone.db.transaction((t) => SqliteSyncStore.requireSafeLeave(t, phone.engine));
    expect(BackupService.restoreBusy, isFalse);
  });

  test('journal mismatch aborts replacement before replica rotation', () async {
    final backup = await prepareRestore();
    final original = phone.engine.replica;
    final lines = backup['data']['journal_lines'] as List;
    final line = lines.firstWhere((l) => l['debit_minor'] > 0);
    line['debit_minor'] = line['debit_minor'] + 1;
    await expectLater(BackupService.restoreFromJsonMap(backup),
        throwsA(isA<BackupIntegrityException>()));
    expect(phone.engine.replica, original);
    expect(await phone.db.query('sync_state', where: 'key = ?', whereArgs: ['app_restore_backup']), isEmpty);
    await expectParity([pc, phone], reason: 'journal mismatch rollback');
  });

  test('restart after commit and offline sale converge exactly once', () async {
    final backup = await prepareRestore();
    final old = phone.engine.replica;
    await BackupService.restoreFromJsonMap(backup);
    final committed = phone.engine.replica;
    expect(committed, isNot(old));
    await phone.close();
    await phone.openEngine();
    expect(phone.engine.replica, committed);
    expect(await phone.engine.needsSnapshot(), isFalse);
    expect(await phone.engine.series(), isNotNull);
    final id = await phone.act(() => sell(Random(82)));
    final number = (await phone.db.query('documents', where: 'id = ?', whereArgs: [id]))
        .single['document_number'];
    await settle(phone, pc);
    await syncOnce(phone, pc);
    for (final side in [pc, phone]) {
      expect(await side.db.query('documents', where: 'document_number = ?', whereArgs: [number]),
          hasLength(1));
    }
    await expectParity([pc, phone], reason: 'offline invoice after restart');
  });

  test('older interrupted restore still refuses to overwrite dirty rows', () async {
    await phone.engine.onBackupRestored();
    await phone.db.rawUpdate('UPDATE products SET name = ? WHERE id = (SELECT MIN(id) FROM products)',
        ['offline edit']);
    await expectLater(syncOnce(phone, pc), throwsA(isA<SyncException>()
        .having((e) => e.code, 'code', 'restore_pending_edits')));
    expect(await phone.db.query('products', where: 'name = ?', whereArgs: ['offline edit']), hasLength(1));
  });

  test('backup restore on the phone: new identity, full resync, unsent change kept', () async {
    final oldReplica = phone.engine.replica;
    final backup = await phone.act(() => BackupService.buildBackupJsonForTest());
    protectRestore();
    // A change made after the backup and never sent before the restore.
    final r = Random(7);
    final unsent = await phone.act(() => sell(r));
    final unsentNumber = await phone.act(() async =>
        (await (await h.database).rawQuery('SELECT document_number FROM documents WHERE id = ?', [unsent])).first['document_number']);
    await phone.act(() => BackupService.restoreFromJsonMap(
          jsonDecode(backup) as Map<String, dynamic>,
          createSafetyBackup: false,
        ));
    expect(phone.engine.replica, isNot(oldReplica));
    expect(await phone.engine.needsSnapshot(), isFalse);
    await settle(phone, pc);
    expect(await phone.engine.needsSnapshot(), isFalse);
    await expectParity([pc, phone], reason: 'restore');
    // The change typed before the restore reached the group (2.6).
    final docs = await pc.db.rawQuery("SELECT 1 FROM documents WHERE type = 'invoice' AND document_number = ?", [unsentNumber]);
    expect(docs, hasLength(1));
    // The new replica numbers with its own series.
    expect(await phone.engine.series(), isNotNull);
  });

  test('unlink, refused session, then relink with a new identity', () async {
    final r = Random(9);
    final oldDevice = phone.engine.deviceId;
    await pc.engine.revokeDevice(oldDevice);
    await pc.engine.seal();
    // The phone keeps working offline; its later changes are refused.
    await phone.act(() => sell(r));
    await expectLater(
      syncOnce(phone, pc),
      throwsA(isA<SyncException>().having((e) => e.code, 'code', SyncErrorCodes.deviceRevoked)),
    );
    expect((await pc.engine.roster())[oldDevice]!.isRevoked, isTrue);
    // Relink: new device key, the group's data replaces the phone's.
    await phone.leaveAndForget();
    expect(phone.engine.deviceId, isNot(oldDevice));
    await pair(pc, phone);
    await settle(phone, pc);
    await pc.act(() => sell(r));
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'relink');
  });

  // Regression (interop fixture, natural_keys_and_tombstones): a natural-key
  // row deleted and inserted again before a seal (budget lines are rewritten
  // that way) must travel as an update. Deletes are terminal, so a delete op
  // used to leave the rows on the writer only.
  test('budget rewrite (delete + insert of natural keys) stays on both devices', () async {
    Future<List<Map<String, Object?>>> lines(Side s) => s.db.rawQuery(
          'SELECT sync_id, year, account_code, month, amount_minor FROM budget_lines ORDER BY sync_id',
        );
    await pc.act(() => BudgetService.setMonthly(2026, '4100', List.generate(12, (i) => 100.0 + i)));
    await settle(phone, pc);
    await pc.act(() => BudgetService.setMonthly(2026, '4100', List.generate(12, (i) => 300.0 + i)));
    await settle(phone, pc);
    await phone.act(() => BudgetService.setMonthly(2026, '4100', List.generate(12, (i) => 500.0 + i)));
    await settle(phone, pc);
    await expectParity([pc, phone], reason: 'budget rewrite');
    final onPc = await lines(pc);
    expect(onPc, hasLength(12));
    expect(await lines(phone), onPc);
    expect(onPc.map((r) => r['amount_minor']).toSet(), {for (var i = 0; i < 12; i++) (500 + i) * 100});
    for (final s in [pc, phone]) {
      final dead = (await s.engine.conflicts()).where((c) => c.table == 'budget_lines');
      expect(dead, isEmpty, reason: '${s.name}: no update-after-delete on budget lines');
    }
  });

  for (final seed in [101, 202, 303]) {
    test('randomized mixed workload, seed $seed', () async {
      final r = Random(seed);
      for (var round = 0; round < 4; round++) {
        for (var i = 0; i < 4; i++) {
          final side = r.nextBool() ? pc : phone;
          await side.act(() async {
            switch (r.nextInt(5)) {
              case 0:
              case 1:
                await sell(r);
              case 2:
                final ids = await invoiceIds();
                await pay(ids[r.nextInt(ids.length)], 5.0 + r.nextInt(20));
              case 3:
                final ids = await productIds();
                await adjust(ids[r.nextInt(ids.length)], (r.nextInt(9) - 4).toDouble());
              default:
                final ids = await invoiceIds();
                await editQuantity(ids[r.nextInt(ids.length)], 1.0 + r.nextInt(4));
            }
          });
        }
        if (r.nextBool()) await settle(phone, pc);
      }
      await settle(phone, pc);
      await expectParity([pc, phone], reason: 'seed $seed');
    }, timeout: const Timeout(Duration(minutes: 8)));
  }
}
