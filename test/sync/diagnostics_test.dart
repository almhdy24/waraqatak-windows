@Timeout(Duration(seconds: 90))
library;

// Sync diagnostics report: redacted by construction. Secrets and personal
// data are fed into every path; none may appear in the report.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' hide SessionState;
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/localization/app_localizations.dart';
import 'package:warqatek/screens/sync/sync_diagnostics_screen.dart';
import 'package:warqatek/services/access/session_manager.dart';
import 'package:warqatek/services/backup_service.dart';
import 'package:warqatek/sync/sync_diagnostics.dart';
import 'package:warqatek/sync/sync_gate.dart';
import 'package:warqatek/sync/sync_service.dart';

const secrets = [
  'sk_live_TOKEN123',
  'eyJhbGciOiJIUzI1NiJ9.payload.sig',
  'WQ-SECRET-LICENCE-KEY',
  'PROJ-SECRET',
  'عميل سري',
  'أحمد محمد',
  '98765.43',
  '98,765.43',
  'INV-SECRET-0001',
  'Bearer',
  'password',
];

void expectClean(String report, {List<String> also = const []}) {
  for (final s in [...secrets, ...also]) {
    expect(report.contains(s), isFalse, reason: 'report contains "$s"');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every field is shortened or filtered', () {
    const fullId = '0123456789abcdef0123456789abcdef';
    final r = buildSyncDiagnostics(
      SyncDiagnosticsInput(
        appVersion: '1.6.2+38 sk_live_TOKEN123',
        os: 'windows Windows 11 password=أحمد محمد',
        arch: 'windows_x64',
        linked: true,
        block: 'none',
        link: 'Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig',
        flags: const RemoteSyncFlags(
          syncEnabled: true,
          relayEnabled: true,
          minProtocol: 1,
        ),
        error: 'licence WQ-SECRET-LICENCE-KEY',
        pendingChanges: 3,
        conflicts: 1,
        devices: const [
          DiagDevice(fullId, 'windows', me: true, admin: true),
          DiagDevice('fedcba9876543210fedcba9876543210', 'android عميل سري'),
        ],
        events: [
          DiagEvent(DateTime.utc(2026, 12, 1, 10), 'info', 'session_ok'),
          DiagEvent(
            DateTime.utc(2026, 12, 1, 10, 0, 5),
            'error',
            'amount 98765.43 for عميل سري',
          ),
          DiagEvent(
            DateTime.utc(2026, 12, 1, 10, 1),
            'error',
            'INV-SECRET-0001',
          ),
        ],
        relayBase:
            'https://api.example.test/api/v1/projects/PROJ-SECRET/envs/prod/apps/x/?key=sk_live_TOKEN123',
      ),
    );
    expectClean(r, also: const [fullId, 'fedcba9876543210']);
    expect(r, contains('012345…'));
    expect(r, contains('fedcba…'));
    expect(r, contains('Relay host: api.example.test'));
    expect(r, contains('session_ok'));
    expect(r, contains('Pending changes: 3'));
    expect(r, contains('Conflicts: 1'));
    expect(r, contains('sync_enabled=true'));
    expect(r, contains('Protocol: 1'));
    expect(r, contains('1.0.0-rc.3'));
  });

  test('at most the last 50 events', () {
    final r = buildSyncDiagnostics(
      SyncDiagnosticsInput(
        appVersion: '1',
        os: 'windows',
        arch: 'x64',
        linked: false,
        block: 'ownerOff',
        link: 'off',
        flags: const RemoteSyncFlags(
          syncEnabled: false,
          relayEnabled: false,
          minProtocol: null,
        ),
        events: [
          for (var i = 0; i < 80; i++)
            DiagEvent(DateTime.utc(2026, 1, 1, 0, 0, i % 60), 'info', 'e$i'),
        ],
      ),
    );
    expect(RegExp(r' info e\d+').allMatches(r).length, 50);
    expect(r, isNot(contains(' e79')));
  });

  group('collected from a linked PC with personal data in its store', () {
    late Directory dir;
    late Database db;
    final s = SyncService.instance;
    final memory = MemorySecrets();

    setUpAll(() async {
      SharedPreferences.setMockInitialValues({
        'license_key': 'WQ-SECRET-LICENCE-KEY',
      });
      FlutterSecureStorage.setMockInitialValues({
        'license_key': 'WQ-SECRET-LICENCE-KEY',
        'installation_key': 'sk_live_TOKEN123',
      });
      SessionManager.instance.setMultiUserEnabledForTesting(false);
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      dir = Directory.systemTemp.createTempSync('sync-diag-');
      await databaseFactory.setDatabasesPath(dir.path);
      db = await databaseFactoryFfi.openDatabase(
        p.join(dir.path, 'diag.db'),
        options: OpenDatabaseOptions(
          version: DatabaseHelper.dbVersion,
          onConfigure: (d) => d.execute('PRAGMA foreign_keys = ON'),
          onCreate: (d, v) => DatabaseHelper.instance.createTablesForTest(d, v),
        ),
      );
      BackupService.safetyBackupOverride = () async => 'test-safety-backup';
      await s.debugReset();
      s.debugConfigure(db: db, secrets: memory);
      await s.init();
      await s.found(name: 'أحمد محمد');
      final c = await db.insert('contacts', {
        'name': 'عميل سري',
        'phone': '0912345678',
        'type': 'customer',
      });
      await db.insert('documents', {
        'type': 'invoice',
        'document_number': 'INV-SECRET-0001',
        'date': DateTime(2026).toIso8601String(),
        'contact_id': c,
        'recipient_name': 'عميل سري',
        'total': 98765.43,
        'remaining': 98765.43,
      });
      for (final code in [
        'session_ok',
        'Bearer eyJhbGciOiJIUzI1NiJ9.payload.sig',
        'عميل سري 98765.43',
      ]) {
        await db.insert('sync_log', {
          'at': DateTime.now().toUtc().toIso8601String(),
          'level': 'error',
          'code': code,
        });
      }
    });

    tearDownAll(() async {
      await s.debugReset();
      await db.close();
    });

    test('report holds no keys, ids, names, amounts or numbers', () async {
      final input = await collectSyncDiagnostics(s);
      final r = buildSyncDiagnostics(input);
      final keyring = (await memory.readKeyring()) ?? '';
      final device = await memory.readDevice();
      final engine = s.engine!;
      expectClean(
        r,
        also: [
          engine.deviceId,
          engine.group!,
          hexEncode(engine.identity.signPublic),
          for (final k in engine.keyring.all) hexEncode(k.key),
          if (device != null) hexEncode(device),
          '0912345678',
        ],
      );
      expect(keyring, isNotEmpty);
      expect(r, contains('${engine.deviceId.substring(0, 6)}…'));
      expect(r, contains('session_ok'));
      expect(r, contains('Linked: true'));
    });

    testWidgets('screen copies the same redacted text', (tester) async {
      final copied = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text'] as String);
          }
          return null;
        },
      );
      await tester.pumpWidget(
        LanguageProvider(
          langCode: 'ar',
          onChangeLanguage: (_) async {},
          child: MaterialApp(
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: SyncDiagnosticsScreen(service: s),
          ),
        ),
      );
      // Real I/O (database, roster) and the 2 s version lookup: wait for the
      // report instead of a fixed number of rounds (slower ARM64 runners).
      final disclosure = find.byKey(const ValueKey('diag_show_report'));
      final report = find.byKey(const ValueKey('diag_report'));
      for (var i = 0; i < 80 && disclosure.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(disclosure, findsOneWidget);
      expect(report, findsNothing);
      await tester.tap(disclosure);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(report, findsOneWidget);
      final displayed = tester
          .widget<SelectableText>(
            find.descendant(of: report, matching: find.byType(SelectableText)),
          )
          .data;
      final copy = find.byKey(const ValueKey('diag_copy'));
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pump();
      expect(copied, hasLength(1));
      expect(copied.single, displayed);
      expectClean(copied.single, also: [s.engine!.deviceId]);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
    });
  });
}
