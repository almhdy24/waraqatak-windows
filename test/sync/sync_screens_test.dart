// Widget tests for the sync screens (contract 12) in the app's RTL Arabic
// desktop layout: status, linking with QR and code, conflicts, errors and
// the flags-off path.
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
import 'package:warqatek/localization/sync_strings.dart';
import 'package:warqatek/screens/sync/join_group_screen.dart';
import 'package:warqatek/screens/sync/link_device_screen.dart';
import 'package:warqatek/screens/sync/sync_screen.dart';
import 'package:warqatek/services/access/session_manager.dart';
import 'package:warqatek/services/app_ops_service.dart';
import 'package:warqatek/services/backup_service.dart';
import 'package:warqatek/sync/sync_gate.dart';
import 'package:warqatek/sync/sync_service.dart';
import 'package:warqatek/widgets/sync_widgets.dart';

final l = AppLocalizations('ar');

Widget app(Widget home) => LanguageProvider(
  langCode: 'ar',
  onChangeLanguage: (_) async {},
  child: MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
  ),
);

/// Lets real database I/O finish and the UI catch up (several round trips).
Future<void> io(WidgetTester tester, [int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final s = SyncService.instance;
  late Directory dir;
  late Database db;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    SessionManager.instance.setMultiUserEnabledForTesting(false);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = Directory.systemTemp.createTempSync('sync-ui-');
    db = await databaseFactoryFfi.openDatabase(
      p.join(dir.path, 'ui.db'),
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
    await db.close();
  });

  setUp(() async {
    await s.debugReset();
    s.debugConfigure(db: db, secrets: MemorySecrets());
    AppOpsService.instance.debugSetConfig({});
  });

  testWidgets('not linked: plain intro, start blocked while the service is off', (tester) async {
    await tester.pumpWidget(app(const SyncScreen()));
    await tester.pump();
    expect(find.text(l.syncIntro), findsOneWidget);
    expect(find.text(l.syncBlockText(SyncBlock.serviceOff)), findsOneWidget);
    final start = tester.widget<FilledButton>(find.ancestor(of: find.text(l.syncStart), matching: find.byWidgetPredicate((w) => w is FilledButton)));
    expect(start.onPressed, isNull);
    expect(find.text(l.importFromPhone), findsOneWidget);
    expect(find.text(l.syncPrivacy), findsOneWidget);
  });

  testWidgets('switches on but no confirmed licence: licence message', (tester) async {
    AppOpsService.instance.debugSetConfig({'sync_enabled': true, 'sync_relay_enabled': true});
    await tester.pumpWidget(app(const SyncScreen()));
    await tester.pump();
    expect(find.text(l.syncBlockText(SyncBlock.licenceNeeded)), findsOneWidget);
  });

  testWidgets('linked over the local network: status, last sync, actions, conflicts', (tester) async {
    s.status.value = SyncStatus(
      linked: true,
      block: SyncBlock.none,
      link: SyncLink.local,
      admin: true,
      conflicts: 2,
      lastSync: DateTime(2026, 12, 1, 10, 30),
    );
    await tester.pumpWidget(app(const SyncScreen()));
    await tester.pump();
    expect(find.byKey(const ValueKey('sync_status_text')), findsOneWidget);
    expect(find.text(l.syncStatusLocal), findsOneWidget);
    expect(find.textContaining(l.syncLastAt('').trim()), findsOneWidget);
    expect(find.text(l.syncNow), findsOneWidget);
    expect(find.text(l.linkDevice), findsOneWidget);
    expect(find.text(l.syncPause), findsOneWidget);
    expect(find.text('2'), findsWidgets);
    expect(find.text(l.leaveGroup), findsOneWidget);
  });

  testWidgets('errors and paused state in plain words', (tester) async {
    s.status.value = const SyncStatus(
      linked: true,
      block: SyncBlock.paused,
      link: SyncLink.paused,
      error: 'clock_skew',
    );
    await tester.pumpWidget(app(const SyncScreen()));
    await tester.pump();
    expect(find.text(l.syncErrorText('clock_skew')), findsOneWidget);
    expect(find.text(l.syncResume), findsOneWidget);
    expect(l.syncErrorText('licence_required'), isNot(l.syncErrorText('anything')));
    expect(l.syncErrorText('hello_required'), l.syncErrorText('licence_required'));
  });

  testWidgets('status chip: hidden while off, shows the link and opens sync', (tester) async {
    final n = ValueNotifier(const SyncStatus());
    Widget? opened;
    await tester.pumpWidget(app(Scaffold(body: SyncStatusChip(notifier: n, onOpen: (w) async => opened = w))));
    expect(find.byKey(const ValueKey('sync_status_chip')), findsNothing);
    n.value = const SyncStatus(linked: true, block: SyncBlock.none, link: SyncLink.internet);
    await tester.pump();
    expect(find.text(l.syncStatusInternet), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sync_status_chip')));
    await tester.pump();
    expect(opened, isA<SyncHomeRoute>());
    n.value = const SyncStatus(linked: true, block: SyncBlock.serviceOff, link: SyncLink.attention);
    await tester.pump();
    expect(find.text(l.syncStatusAttention), findsOneWidget);
  });

  testWidgets('firewall help: steps and a copyable documented command', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    await tester.pumpWidget(app(Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => showFirewallHelp(c), child: const Text('x'))))));
    await tester.tap(find.text('x'));
    await tester.pumpAndSettle();
    expect(find.text(l.firewallSteps), findsOneWidget);
    expect(find.byKey(const ValueKey('firewall_command')), findsOneWidget);
    expect(firewallCommand, contains('profile=private'));
    expect(firewallCommand, contains('localport=47913'));
    await tester.tap(find.text(l.copyCommand));
    await tester.pump();
    expect(copied, [firewallCommand]);
    // Let the confirmation snackbar finish.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('link a device: QR with countdown, request with code, approve', (tester) async {
    await tester.runAsync(() => s.found(name: 'PC'));
    expect(s.isLinked, isTrue);
    await tester.pumpWidget(app(const LinkDeviceScreen()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.byKey(const ValueKey('link_qr')), findsOneWidget);
    expect(find.byKey(const ValueKey('link_countdown')), findsOneWidget);
    expect(find.text(l.linkStep1), findsOneWidget);
    expect(find.byKey(const ValueKey('link_refresh')), findsOneWidget);
    // A phone scans the code and posts its request.
    final qrText = tester.widget<SyncQr>(find.byType(SyncQr)).data;
    final qr = QrPayload.decode(qrText);
    expect(qr.inviterDevice, s.engine!.deviceId);
    final phone = await tester.runAsync(DeviceIdentity.generate);
    final req = await tester.runAsync(() => PairingJoiner.buildRequest(qr, phone!, name: 'هاتف', platform: 'android', nowMs: DateTime.now().millisecondsSinceEpoch));
    await tester.runAsync(() async => s.debugPairRequest(await qr.rendezvous(), req!));
    await tester.pump();
    expect(find.byKey(const ValueKey('link_request')), findsOneWidget);
    expect(find.text(l.linkCompare), findsOneWidget);
    final code = await tester.runAsync(() => pairingCode(qr, phone!.signPublic, s.engine!.identity.signPublic));
    expect(find.text('${code!.substring(0, 3)} ${code.substring(3)}'), findsOneWidget);
    expect(find.byKey(const ValueKey('link_approve')), findsOneWidget);
    // Approve through the service in real time (the button calls the same
    // method); database work must not start inside the fake test clock.
    await tester.runAsync(() async {
      await s.approve(s.debugInvite!);
      await s.idle();
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('link_approved')), findsOneWidget);
    expect(find.text(l.linkApprovedCheck), findsOneWidget);
    final devices = await tester.runAsync(s.devices);
    expect(devices!.where((d) => d.platform == 'android'), hasLength(1));
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await s.idle();
      await s.leave();
    });
  });

  testWidgets('link screen explains an error and offers a new code', (tester) async {
    await tester.pumpWidget(app(const LinkDeviceScreen()));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    expect(find.byKey(const ValueKey('link_error')), findsOneWidget);
    expect(find.text(l.linkNewCode), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('join from the phone: blocked until switches and licence allow', (tester) async {
    await tester.pumpWidget(app(const JoinGroupScreen()));
    await tester.pump();
    expect(find.text(l.joinStep1), findsOneWidget);
    expect(find.byKey(const ValueKey('join_blocked')), findsOneWidget);
    // The screen is a lazy list: scroll to the paste way at the bottom.
    await tester.scrollUntilVisible(find.byKey(const ValueKey('join_continue')), 300, scrollable: find.byType(Scrollable).first);
    final go = tester.widget<FilledButton>(find.byKey(const ValueKey('join_continue')));
    expect(go.onPressed, isNull);
    // The short code box is there; while blocked no scan code is shown.
    await tester.scrollUntilVisible(find.byKey(const ValueKey('join_short_code')), -300, scrollable: find.byType(Scrollable).first);
    expect(find.byKey(const ValueKey('join_short_code')), findsOneWidget);
    expect(find.byKey(const ValueKey('join_ticket_qr')), findsNothing);
    final codeGo = tester.widget<FilledButton>(find.byKey(const ValueKey('join_code_continue')));
    expect(codeGo.onPressed, isNull);
  });

  testWidgets('conflicts: listed with the document number, keep current resolves', (tester) async {
    await tester.runAsync(() async {
      await db.delete('sync_conflicts');
      await db.insert('sync_conflicts', {
        'conflict_id': 'revision/${'a' * 32}:3',
        'tbl': 'documents',
        'row_id': 'b' * 32,
        'kind': 'concurrent_edit',
        'detail': '{"loser":{"f":{"document_number":"INV-KM-00042"}}}',
        'created_at': '2026-12-01T10:00:00Z',
      });
    });
    await tester.pumpWidget(app(const SyncConflictsScreen()));
    await io(tester);
    expect(find.text(l.conflictDocument('INV-KM-00042')), findsOneWidget);
    expect(find.text(l.conflictKindEdit), findsOneWidget);
    expect(find.text(l.conflictReapply), findsOneWidget);
    expect(find.text(l.conflictKeep), findsOneWidget);
    // "Keep current" (the button's action) resolves the item.
    await tester.runAsync(() => s.keepCurrent('revision/${'a' * 32}:3'));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(const SyncConflictsScreen()));
    await io(tester);
    expect(find.byKey(const ValueKey('conflicts_empty')), findsOneWidget);
  });

  testWidgets('read-only banner text for admin-only pages', (tester) async {
    await tester.pumpWidget(app(const Scaffold(body: SyncReadOnlyBanner())));
    expect(find.text(l.adminOnlyReadOnly), findsOneWidget);
    expect(s.canWriteAdminOnly, isTrue);
  });
}
