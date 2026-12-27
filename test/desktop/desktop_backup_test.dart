import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:warqatek/services/desktop_backup.dart';
import 'package:warqatek/services/backup_service.dart';
import 'package:warqatek/services/backup_encryption_service.dart';
import 'package:warqatek/services/access/session_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('backup-schedule');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    SessionManager.instance.setMultiUserEnabledForTesting(false);
    BackupService.buildBackupJsonOverride = () async => '{"backup_version":6}';
  });
  tearDown(() async {
    BackupService.buildBackupJsonOverride = null;
    await root.delete(recursive: true);
  });

  test(
    'schedule requires a password, encrypts, deduplicates daily and runs on close',
    () async {
      await expectLater(
        DesktopBackup.configure(root.path, ''),
        throwsStateError,
      );
      const password = 'backup-test-only';
      await DesktopBackup.configure(root.path, password);
      final dir = Directory((await DesktopBackup.folder())!);
      await DesktopBackup.run();
      final file = dir.listSync().whereType<File>().single;
      expect(
        BackupEncryptionService.isEncrypted(await file.readAsBytes()),
        isTrue,
      );
      expect(
        await BackupEncryptionService.decryptJson(
          encryptedBytes: await file.readAsBytes(),
          password: password,
        ),
        '{"backup_version":6}',
      );
      // A simultaneous daily check must not swallow the exit request.
      await Future.wait([DesktopBackup.run(), DesktopBackup.backupOnExit()]);
      expect(dir.listSync(), hasLength(2));
      await DesktopBackup.disable();
      expect(await DesktopBackup.folder(), isNull);
      expect(dir.listSync(), hasLength(2));
    },
  );

  test('retention only prunes files owned by this schedule', () async {
    final paths = [
      for (int i = 0; i < 10; i++)
        p.join(root.path, 'auto-test-100000000000000$i.waraq'),
    ];
    final manual = File(p.join(root.path, 'manual.waraq'))..createSync();
    final other = File(p.join(root.path, 'auto-other-1000000000000001.waraq'))
      ..createSync();
    for (final path in paths) {
      File(path).createSync();
    }
    await DesktopBackup.prune(root, 'test', paths.last);
    expect(root.listSync(), hasLength(9));
    expect(manual.existsSync() && other.existsSync(), isTrue);
    expect(File(paths.first).existsSync(), isFalse);
    expect(File(paths.last).existsSync(), isTrue);
  });
}
