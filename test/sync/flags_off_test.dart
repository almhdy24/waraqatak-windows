// Sync is off by default (contract 11): with no group and missing remote
// switches nothing runs, no key is created, numbering is unchanged, and the
// switches act live when the remote config changes.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/services/app_ops_service.dart';
import 'package:warqatek/services/backup_service.dart';
import 'package:warqatek/sync/sync_gate.dart';
import 'package:warqatek/sync/sync_service.dart';

class RecordingSecrets implements SyncSecrets {
  int writes = 0;
  final inner = MemorySecrets();
  @override
  Future<Uint8List?> readDevice() => inner.readDevice();
  @override
  Future<String?> readKeyring() => inner.readKeyring();
  @override
  Future<void> writeDevice(Uint8List secret) async {
    writes++;
    await inner.writeDevice(secret);
  }

  @override
  Future<void> writeKeyring(String canonicalJson) async {
    writes++;
    await inner.writeKeyring(canonicalJson);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Database db;
  late Directory dir;
  final s = SyncService.instance;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = Directory.systemTemp.createTempSync('sync-off-');
    db = await databaseFactoryFfi.openDatabase(
      p.join(dir.path, 'off.db'),
      options: OpenDatabaseOptions(
        version: DatabaseHelper.dbVersion,
        onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
        onCreate: (d, v) => DatabaseHelper.instance.createTablesForTest(d, v),
      ),
    );
    BackupService.safetyBackupOverride = () async => 'test-safety-backup';
  });

  tearDownAll(() async {
    await s.debugReset();
    BackupService.beforeRestoreHook = null;
    BackupService.stageRestoreHook = null;
    BackupService.afterRestoreHook = null;
    await db.close();
  });

  test('missing switches are off; a bad minimum protocol fails closed', () {
    AppOpsService.instance.debugSetConfig({});
    final f = RemoteSyncFlags.read();
    expect(f.syncEnabled, isFalse);
    expect(f.relayEnabled, isFalse);
    expect(f.protocolOk, isTrue);
    AppOpsService.instance.debugSetConfig({'sync_min_protocol': '1.5'});
    expect(RemoteSyncFlags.read().protocolOk, isFalse);
    AppOpsService.instance.debugSetConfig({'sync_min_protocol': 2});
    expect(RemoteSyncFlags.read().protocolOk, isFalse);
    expect(RemoteSyncFlags.read().toWire().syncEnabled, isFalse);
  });

  test('gate order: owner, service, update, licence, internet, paused', () {
    const on = RemoteSyncFlags(syncEnabled: true, relayEnabled: true, minProtocol: 1);
    const off = RemoteSyncFlags(syncEnabled: false, relayEnabled: true, minProtocol: 1);
    const newer = RemoteSyncFlags(syncEnabled: true, relayEnabled: true, minProtocol: 9);
    SyncBlock g(RemoteSyncFlags f, {bool active = true, bool fresh = true, bool owner = true, bool paused = false}) =>
        SyncGate.evaluate(flags: f, licenceActive: active, licenceFresh: fresh, ownerOn: owner, paused: paused);
    expect(g(on, owner: false), SyncBlock.ownerOff);
    expect(g(off), SyncBlock.serviceOff);
    expect(g(newer), SyncBlock.updateRequired);
    expect(g(on, active: false), SyncBlock.licenceNeeded);
    expect(g(on, fresh: false), SyncBlock.licenceNeedsInternet);
    expect(g(on, paused: true), SyncBlock.paused);
    expect(g(on), SyncBlock.none);
  });

  test('not linked: nothing opens, no key is written, numbering unchanged', () async {
    final secrets = RecordingSecrets();
    await s.debugReset();
    s.debugConfigure(db: db, secrets: secrets);
    await s.init();
    expect(s.engine, isNull);
    expect(s.isLinked, isFalse);
    expect(secrets.writes, 0);
    expect(s.status.value.linked, isFalse);
    expect(DatabaseHelper.documentSeries, isNull);
    expect(s.canWriteAdminOnly, isTrue);
    // The restore hooks do nothing while not linked.
    await s.onBeforeRestore();
    await s.onAfterRestore();
    expect(await db.rawQuery('SELECT * FROM sync_state'), isEmpty);
  });

  test('switches act live on a linked PC', () async {
    await s.debugReset();
    s.debugConfigure(db: db, secrets: MemorySecrets());
    await s.init();
    await s.found(name: 'PC');
    expect(s.isLinked, isTrue);
    expect(DatabaseHelper.documentSeries, isNotNull);
    AppOpsService.instance.debugSetConfig({'sync_enabled': true, 'sync_relay_enabled': true});
    await s.refresh();
    expect(s.status.value.block, SyncBlock.licenceNeeded);
    AppOpsService.instance.debugSetConfig({'sync_enabled': false});
    await s.refresh();
    expect(s.status.value.block, SyncBlock.serviceOff);
    expect(s.status.value.link, SyncLink.attention);
    // Nothing runs and nothing is lost: a session attempt is a no-op.
    await s.syncNow();
    expect(s.status.value.block, SyncBlock.serviceOff);
    await s.pause();
    await s.resume();
    await s.idle();
    await s.leave();
    expect(s.isLinked, isFalse);
    expect(DatabaseHelper.documentSeries, isNull);
  });
}
