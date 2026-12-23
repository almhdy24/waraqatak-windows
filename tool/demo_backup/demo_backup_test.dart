// Builds a real demo backup (.waraq) of the Sudanese demo shop «الصفوة
// للموبايلات والإكسسوارات» (Omdurman) with the app's own code: opens the
// seeded demo database (tool/site_screenshots/warqatek_free.db, fictional
// data), lets the app migrate it, writes the backup with BackupService, then
// restores it into a fresh store and checks the totals survived.
// Run by .github/workflows/demo-backup.yml; output path in DEMO_BACKUP_OUT.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/services/access/session_manager.dart';
import 'package:warqatek/services/backup_service.dart';

Future<Map<String, Object?>> totals() async {
  final db = await DatabaseHelper.instance.database;
  Future<Object?> one(String sql) async =>
      (await db.rawQuery(sql)).first.values.first;
  return {
    'business': await one('SELECT name FROM businesses LIMIT 1'),
    'documents': await one('SELECT COUNT(*) FROM documents'),
    'contacts': await one('SELECT COUNT(*) FROM contacts'),
    'products': await one('SELECT COUNT(*) FROM products'),
    'sales': await one(
      "SELECT ROUND(SUM(total), 2) FROM documents WHERE type = 'invoice'",
    ),
    'receivable': await one(
      "SELECT ROUND(SUM(remaining), 2) FROM documents WHERE type = 'invoice'",
    ),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('demo shop backup: create with the app, restore, same totals', () async {
    final out =
        Platform.environment['DEMO_BACKUP_OUT'] ??
        p.join('build', 'demo_backup', 'waraqatak-demo-alsafwa.waraq');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    SessionManager.instance.setMultiUserEnabledForTesting(false);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    // 1. The seeded demo shop, migrated by the app on open.
    final work = Directory.systemTemp.createTempSync('demo_backup_');
    await databaseFactory.setDatabasesPath(work.path);
    File(
      'tool/site_screenshots/warqatek_free.db',
    ).copySync(p.join(work.path, 'warqatek_free.db'));
    await DatabaseHelper.instance.closeDatabase();
    final before = await totals();
    // ignore: avoid_print
    print('demo shop: ${jsonEncode(before)}');
    expect(before['business'], isNotNull);
    expect(before['documents'] as int, greaterThan(50));

    // 2. The backup, exactly as «نسخ احتياطي» writes it (no password).
    File(out).parent.createSync(recursive: true);
    final path = await BackupService.createLocalBackup(
      targetPath: p.absolute(out),
    );
    final file = File(path);
    expect(file.existsSync(), isTrue);
    expect(file.lengthSync(), greaterThan(10000));

    // 3. Restore it into an empty store and compare.
    await DatabaseHelper.instance.closeDatabase();
    final fresh = Directory.systemTemp.createTempSync('demo_restore_');
    await databaseFactory.setDatabasesPath(fresh.path);
    await DatabaseHelper.instance.database;
    BackupService.safetyBackupOverride = () async => 'test-safety-backup';
    // The same path the app takes when a .waraq file is dropped or opened.
    expect(
      await BackupService.restoreBackup(droppedPath: p.absolute(path)),
      isTrue,
    );
    await DatabaseHelper.instance.closeDatabase();
    final after = await totals();
    // ignore: avoid_print
    print('restored: ${jsonEncode(after)}');
    expect(after, before);
    File('${p.withoutExtension(out)}.json').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'file': p.basename(out),
        'bytes': file.lengthSync(),
        'totals': before,
      }),
    );
  });
}
