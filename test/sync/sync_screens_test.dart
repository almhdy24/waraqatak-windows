@Timeout(Duration(seconds: 90))
library;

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
import 'package:warqatek/services/license_service.dart';
import 'package:warqatek/sync/invite_delivery.dart';
import 'package:warqatek/sync/sync_gate.dart';
import 'package:warqatek/sync/sync_service.dart';
import 'package:warqatek/widgets/sync_presentation.dart';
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
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );
    await tester.pump();
  }
}

Finder keyed(String key) => find.byKey(ValueKey(key));

Future<void> advance(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> select(WidgetTester tester, Finder control) async {
  await tester.ensureVisible(control);
  await tester.pump();
  await tester.tap(control);
  await advance(tester);
}

const connected = SyncStatus(
  linked: true,
  admin: true,
  block: SyncBlock.none,
  link: SyncLink.local,
);

class _HomeService extends Fake implements SyncService {
  @override
  final status = ValueNotifier(connected);

  @override
  bool get isLinked => status.value.linked;

  String? backup;
  final history = <Map<String, Object?>>[];

  @override
  Future<List<SyncDevice>> devices() async => const [
    SyncDevice(
      id: 'pc',
      name: 'PC',
      platform: 'windows',
      admin: true,
      revoked: false,
      me: true,
    ),
    SyncDevice(
      id: 'old',
      name: 'Old device',
      platform: 'android',
      admin: false,
      revoked: true,
      me: false,
    ),
  ];

  @override
  Future<List<Map<String, Object?>>> recentLog() async => history;

  @override
  Future<String?> safetyBackupPath() async => backup;

  @override
  Future<void> leave() async {
    history.add({
      'at': DateTime.now().toUtc().toIso8601String(),
      'level': 'warn',
      'code': 'leave_offline',
    });
    status.value = const SyncStatus();
  }
}

// Drive the existing join notifications without a relay or background session.
class _PendingJoin extends Fake with ChangeNotifier implements JoinAttempt {
  @override
  JoinState state = JoinState.waiting;

  @override
  String? code;

  @override
  String? error;

  void transition(JoinState next) {
    state = next;
    notifyListeners();
  }

  void approve() {
    code = '012345';
    transition(JoinState.confirm);
  }
}

class _JoinService extends Fake implements SyncService {
  @override
  final status = ValueNotifier(const SyncStatus());

  @override
  bool get isLinked => status.value.linked;

  final attempt = _PendingJoin();
  int abandoned = 0;
  int imports = 0;
  bool unavailable = false;

  @override
  Future<String?> fetchDeliveredLink(DeliveryTicket t) async {
    if (unavailable) {
      throw const SyncException('transport');
    }
    return 'delivered';
  }

  @override
  Future<JoinAttempt> startJoin(String text) async {
    expect(text, 'delivered');
    return attempt;
  }

  @override
  void abandonJoin(JoinAttempt a) {
    expect(a, same(attempt));
    abandoned++;
    attempt.error = 'pairing_rejected';
    attempt.transition(JoinState.failed);
  }

  @override
  Future<void> confirmJoin(JoinAttempt a) async {
    expect(a, same(attempt));
    imports++;
    attempt.transition(JoinState.joining);
  }
}

/// The verification digits carry their own screen-reader label (checked on
/// the widget: a parent may merge semantics into one combined label).
Finder digitsLabelled(String digits, String label) => find.ancestor(
  of: find.text(digits),
  matching: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label,
  ),
);

Future<void> openTicket(WidgetTester tester, _JoinService service) async {
  await tester.pumpWidget(
    app(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push<bool>(
              context,
              MaterialPageRoute(
                builder: (_) => JoinGroupScreen(service: service),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await select(tester, find.text('Open'));
  await tester.pump();
  expect(keyed('join_scan_card'), findsOneWidget);
  expect(keyed('join_ticket_qr'), findsOneWidget);
  expect(keyed('join_short_code'), findsNothing);
  expect(keyed('join_text'), findsNothing);
}

Future<void> pollTicket(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pump();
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

  testWidgets(
    'not linked: plain intro, start blocked while the service is off',
    (tester) async {
      AppOpsService.instance.debugSetConfig({'sync_enabled': false});
      await tester.pumpWidget(app(const SyncScreen()));
      await tester.pump();
      expect(find.text(l.syncIntro), findsOneWidget);
      expect(find.text(l.syncBlockText(SyncBlock.serviceOff)), findsOneWidget);
      final start = tester.widget<FilledButton>(
        find.ancestor(
          of: find.text(l.syncStart),
          matching: find.byWidgetPredicate((w) => w is FilledButton),
        ),
      );
      expect(start.onPressed, isNull);
      expect(find.text(l.importFromPhone), findsOneWidget);
      expect(find.text(l.syncPrivacy), findsNothing);
      await select(tester, keyed('sync_more'));
      expect(find.text(l.syncPrivacy), findsNothing);
      await select(tester, keyed('sync_privacy'));
      expect(find.text(l.syncPrivacy), findsOneWidget);
    },
  );

  testWidgets('sync is labelled Beta, with a backup note on its home', (
    tester,
  ) async {
    await tester.pumpWidget(app(const SyncScreen()));
    expect(keyed('sync_beta_badge'), findsOneWidget);
    expect(find.text(l.syncBetaBadge), findsOneWidget);
    expect(keyed('sync_beta_note'), findsOneWidget);
    expect(find.text(l.syncBetaNote), findsOneWidget);
    for (final t in [l.syncBetaBadge, l.syncBetaNote]) {
      // Whole words only: «المس» (touch) is a prefix of other words.
      expect(
        RegExp(r'(^|[\s،.:])(اضغط|اسحب|المس|هاتفك)([\s،.:]|$)').hasMatch(t),
        isFalse,
        reason: t,
      );
    }
  });

  testWidgets('missing settings explain how to retry and block setup', (
    tester,
  ) async {
    await tester.pumpWidget(app(const SyncScreen()));
    expect(find.text(l.syncErrorText('flags_missing')), findsOneWidget);
    expect(
      tester.widget<FilledButton>(keyed('sync_flags_retry')).onPressed,
      isNotNull,
    );
    expect(
      tester.widget<OutlinedButton>(keyed('sync_start')).onPressed,
      isNull,
    );
  });

  testWidgets('switches on but no confirmed licence: licence message', (
    tester,
  ) async {
    AppOpsService.instance.debugSetConfig({
      'sync_enabled': true,
      'sync_relay_enabled': true,
    });
    await tester.pumpWidget(app(const SyncScreen()));
    await tester.pump();
    expect(find.text(l.syncBlockText(SyncBlock.licenceNeeded)), findsOneWidget);
    expect(
      tester.widget<FilledButton>(keyed('sync_open_licence')).onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'linked over the local network: status, last sync, actions, conflicts',
    (tester) async {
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
      expect(
        tester.widget<Text>(keyed('sync_status_text')).data,
        l.syncStatusReview,
      );
      expect(find.text(l.syncStatusLocal), findsOneWidget);
      expect(
        tester.widget<FilledButton>(keyed('sync_conflicts_tile')).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<OutlinedButton>(keyed('sync_now')).onPressed,
        isNotNull,
      );
      expect(find.textContaining(l.syncLastAt('').trim()), findsOneWidget);
      expect(find.text(l.syncNow), findsOneWidget);
      expect(find.text(l.linkDevice), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(keyed('sync_pause'), findsNothing);
      expect(keyed('sync_leave'), findsNothing);
      await select(tester, keyed('sync_more'));
      expect(find.text(l.syncPause), findsOneWidget);
      expect(keyed('sync_pause'), findsOneWidget);
      await select(tester, keyed('sync_danger'));
      expect(find.text(l.leaveGroup), findsOneWidget);
      expect(keyed('sync_leave'), findsOneWidget);
    },
  );

  testWidgets(
    'zero conflicts hides review and only a safety backup enables rollback',
    (tester) async {
      final service = _HomeService();
      await tester.pumpWidget(app(SyncScreen(service: service)));
      await advance(tester);
      expect(keyed('sync_device_pc'), findsOneWidget);
      expect(find.text(l.syncStatusReady), findsOneWidget);
      expect(
        tester.widget<FilledButton>(keyed('sync_link')).onPressed,
        isNotNull,
      );
      expect(keyed('sync_conflicts_tile'), findsNothing);
      expect(find.text(l.syncConflicts), findsNothing);
      expect(keyed('sync_device_old'), findsNothing);
      await select(tester, keyed('sync_revoked_devices'));
      expect(keyed('sync_device_old'), findsOneWidget);
      expect(keyed('sync_unlink_old'), findsNothing);
      await select(tester, keyed('sync_danger'));
      expect(keyed('sync_leave'), findsOneWidget);
      expect(keyed('sync_rollback'), findsNothing);

      service.backup = 'safety-backup.json';
      service.status.value = connected.copyWith(
        lastSync: DateTime(2026, 12, 1),
      );
      await advance(tester);
      expect(keyed('sync_rollback'), findsOneWidget);
      await select(tester, keyed('sync_rollback'));
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(l.rollbackExplain),
        ),
        findsOneWidget,
      );
      await select(tester, find.text(l.cancel));
      expect(service.isLinked, isTrue);
      expect(find.byType(AlertDialog), findsNothing);
    },
  );

  testWidgets(
    'history separates activity and restore warnings from current status',
    (tester) async {
      final service = _HomeService();
      for (final (level, code) in [
        ('info', 'stock_baseline'),
        ('info', 'future_event'),
        ('warn', 'seal_before_restore'),
      ]) {
        service.history.add({
          'level': level,
          'code': code,
          'at': '2026-12-01T10:00:00Z',
        });
      }
      await tester.pumpWidget(app(SyncScreen(service: service)));
      await advance(tester);
      expect(find.text(l.syncStatusReady), findsOneWidget);
      expect(keyed('sync_error_text'), findsNothing);
      await select(tester, keyed('sync_more'));
      expect(find.text(l.syncLogText('stock_baseline')), findsNothing);
      await select(tester, keyed('sync_log_table'));
      expect(find.text('اكتمل تجهيز بيانات المخزون'), findsOneWidget);
      expect(find.text('سُجّل نشاط للمزامنة'), findsOneWidget);
      expect(
        find.text(l.syncErrorText('seal_before_restore_failed')),
        findsOneWidget,
      );
      expect(find.text(l.syncErrorText('unknown')), findsNothing);
      expect(find.text('seal_before_restore'), findsNothing);
      await select(tester, find.text(l.syncErrorText('seal_before_restore')));
      expect(find.text('seal_before_restore'), findsOneWidget);
    },
  );

  testWidgets('offline leave warns after confirmation and returns to setup', (
    tester,
  ) async {
    final service = _HomeService();
    await tester.pumpWidget(app(SyncScreen(service: service)));
    await advance(tester);
    await select(tester, keyed('sync_danger'));
    await select(tester, keyed('sync_leave'));
    expect(service.isLinked, isTrue);
    await select(tester, find.widgetWithText(FilledButton, l.leaveGroup));
    expect(service.isLinked, isFalse);
    expect(keyed('sync_start'), findsOneWidget);
    expect(find.text(l.syncErrorText('leave_offline')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await advance(tester);
  });

  testWidgets('incomplete transfer stays visible when a gate takes priority', (
    tester,
  ) async {
    final pending = connected.copyWith(needsSnapshot: true, conflicts: 1);
    s.status.value = pending;
    await tester.pumpWidget(app(const SyncScreen()));
    expect(find.text(l.syncStatusWaitingData), findsOneWidget);
    expect(keyed('sync_restore_notice'), findsOneWidget);
    expect(tester.widget<FilledButton>(keyed('sync_now')).onPressed, isNotNull);
    s.status.value = pending.copyWith(block: SyncBlock.licenceNeedsInternet);
    await tester.pump();
    expect(find.text(l.syncStatusAttention), findsOneWidget);
    expect(
      tester.widget<FilledButton>(keyed('sync_check_licence')).onPressed,
      isNotNull,
    );
    expect(tester.widget<OutlinedButton>(keyed('sync_now')).onPressed, isNull);
    expect(find.text(l.syncRestoreBanner), findsOneWidget);
    s.status.value = connected;
    await tester.pump();
    expect(keyed('sync_restore_notice'), findsNothing);
    expect(find.text(l.syncStatusActive), findsOneWidget);
    expect(keyed('sync_conflicts_tile'), findsNothing);
  });

  for (final strings in [l, AppLocalizations('en')]) {
    test(
      'quota and transfer size have distinct recovery guidance (Arabic: ${strings.isArabic})',
      () {
        final quota = strings.syncErrorText('group_quota');
        final size = strings.syncErrorText('too_large');
        expect(quota, isNot(size));
        expect(
          quota,
          contains(strings.isArabic ? 'لزيادة المساحة' : 'more space'),
        );
        expect(
          size,
          contains(
            strings.isArabic
                ? 'حدّث ورقتك على الجهازين'
                : 'Update Waraqatak on both devices',
          ),
        );
        expect(strings.syncLogLine('warn', 'group_quota'), quota);
        expect(strings.syncLogLine('error', 'too_large'), size);
      },
    );
  }

  test(
    'licence recovery and temporary transport issues resolve by context',
    () {
      SyncPresentation issue(String code) => SyncPresentation.resolve(
        l,
        connected.copyWith(link: SyncLink.attention, error: code),
      );
      expect(issue('hello_required').action, SyncAction.checkLicence);
      expect(issue('licence_stale').action, SyncAction.checkLicence);
      expect(issue('licence_required').action, SyncAction.licence);
      expect(issue('transport').state, SyncState.waiting);
      expect(issue('group_quota').action, SyncAction.report);
      expect(issue('too_large').action, SyncAction.report);
      expect(
        SyncPresentation.resolve(
          l,
          connected.copyWith(error: 'transport'),
        ).state,
        SyncState.active,
      );
    },
  );

  testWidgets('errors and paused state in plain words', (tester) async {
    s.status.value = const SyncStatus(
      linked: true,
      block: SyncBlock.paused,
      link: SyncLink.paused,
      error: 'clock_skew',
    );
    await tester.pumpWidget(app(const SyncScreen()));
    await tester.pump();
    expect(find.text(l.syncStatusPaused), findsOneWidget);
    expect(
      tester.widget<FilledButton>(keyed('sync_pause')).onPressed,
      isNotNull,
    );
    expect(tester.widget<OutlinedButton>(keyed('sync_now')).onPressed, isNull);
    expect(find.text(l.syncErrorText('clock_skew')), findsNothing);
    await select(tester, keyed('sync_more'));
    await select(tester, keyed('sync_error_details'));
    expect(find.text(l.syncErrorText('clock_skew')), findsOneWidget);
    expect(find.text(l.syncResume), findsOneWidget);
    expect(
      l.syncErrorText('licence_required'),
      isNot(l.syncErrorText('anything')),
    );
    expect(
      l.syncErrorText('hello_required'),
      isNot(l.syncErrorText('licence_required')),
    );
  });

  testWidgets(
    'status chip: hidden while off, shows the resolved state and opens sync',
    (tester) async {
      final n = ValueNotifier(const SyncStatus());
      Widget? opened;
      await tester.pumpWidget(
        app(
          Scaffold(
            body: SyncStatusChip(notifier: n, onOpen: (w) async => opened = w),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('sync_status_chip')), findsNothing);
      n.value = const SyncStatus(
        linked: true,
        block: SyncBlock.none,
        link: SyncLink.internet,
      );
      await tester.pump();
      expect(find.text(l.syncStatusActive), findsOneWidget);
      expect(find.text(l.syncStatusInternet), findsNothing);
      await tester.tap(find.byKey(const ValueKey('sync_status_chip')));
      await tester.pump();
      expect(opened, isA<SyncHomeRoute>());
      n.value = const SyncStatus(
        linked: true,
        block: SyncBlock.serviceOff,
        link: SyncLink.attention,
      );
      await tester.pump();
      expect(find.text(l.syncStatusUnavailable), findsOneWidget);
      n.value = connected.copyWith(error: 'clock_skew');
      await tester.pump();
      expect(find.text(l.syncStatusAttention), findsOneWidget);
    },
  );

  testWidgets('firewall help: steps and a copyable documented command', (
    tester,
  ) async {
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
      app(
        Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => showFirewallHelp(c),
              child: const Text('x'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('x'));
    await advance(tester);
    expect(find.text(l.firewallSteps), findsOneWidget);
    expect(keyed('firewall_command'), findsNothing);
    await select(tester, keyed('firewall_advanced'));
    expect(keyed('firewall_command'), findsOneWidget);
    expect(firewallCommand, contains('profile=private'));
    expect(firewallCommand, contains('localport=47913'));
    await select(tester, find.text(l.copyCommand));
    await tester.pump();
    expect(copied, [firewallCommand]);
    // Let the confirmation snackbar finish.
    await tester.pump(const Duration(seconds: 5));
    await advance(tester);
  });

  testWidgets(
    'link a device: approve before asking to compare the six digits',
    (tester) async {
      await tester.runAsync(() => s.found(name: 'PC'));
      expect(s.isLinked, isTrue);
      await tester.pumpWidget(app(const LinkDeviceScreen()));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('link_qr')), findsOneWidget);
      expect(find.byKey(const ValueKey('link_countdown')), findsOneWidget);
      expect(find.text(l.linkStep1), findsOneWidget);
      expect(find.byKey(const ValueKey('link_refresh')), findsOneWidget);
      expect(keyed('link_copy_text'), findsNothing);
      await select(tester, keyed('link_alternatives'));
      expect(keyed('link_copy_text'), findsOneWidget);
      // A phone scans the code and posts its request.
      final qrText = tester.widget<SyncQr>(find.byType(SyncQr)).data;
      final qr = QrPayload.decode(qrText);
      expect(qr.inviterDevice, s.engine!.deviceId);
      final phone = await tester.runAsync(DeviceIdentity.generate);
      final req = await tester.runAsync(
        () => PairingJoiner.buildRequest(
          qr,
          phone!,
          name: 'هاتف',
          platform: 'android',
          nowMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      await tester.runAsync(
        () async => s.debugPairRequest(await qr.rendezvous(), req!),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('link_request')), findsOneWidget);
      expect(keyed('link_qr'), findsNothing);
      expect(keyed('link_countdown'), findsNothing);
      expect(find.text(l.linkCompare), findsOneWidget);
      expect(l.linkCompare, contains('بعد الموافقة'));
      expect(find.text(l.linkApproved), findsNothing);
      expect(find.text(l.linkApprovedCheck), findsNothing);
      expect(keyed('link_unlink_now'), findsNothing);
      expect(keyed('link_reject'), findsOneWidget);
      final code = await tester.runAsync(
        () => pairingCode(qr, phone!.signPublic, s.engine!.identity.signPublic),
      );
      expect(code, matches(RegExp(r'^\d{6}$')));
      final digits = '${code!.substring(0, 3)} ${code.substring(3)}';
      final label = l.linkCodeSemantics(code.split('').join(' '));
      expect(keyed('link_code'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text(digits)).textDirection,
        TextDirection.ltr,
      );
      expect(digitsLabelled(digits, label), findsOneWidget);
      expect(find.byKey(const ValueKey('link_approve')), findsOneWidget);
      // Approve through the service in real time (the button calls the same
      // method); database work must not start inside the fake test clock.
      await tester.runAsync(() async {
        await s.approve(s.debugInvite!);
      });
      await tester.pump();
      expect(find.byKey(const ValueKey('link_approved')), findsOneWidget);
      expect(keyed('link_approve'), findsNothing);
      expect(find.text(l.linkCompare), findsNothing);
      expect(find.text(l.linkApproved), findsOneWidget);
      expect(l.linkApproved, contains('قارن الأرقام الستة'));
      expect(find.text(l.linkApprovedCheck), findsOneWidget);
      expect(keyed('link_code'), findsOneWidget);
      expect(find.text(digits), findsOneWidget);
      expect(digitsLabelled(digits, label), findsOneWidget);
      await select(tester, keyed('link_unlink_now'));
      expect(find.text(l.unlinkExplain), findsOneWidget);
      await select(tester, find.text(l.cancel));
      expect(keyed('link_approved'), findsOneWidget);
      final devices = await tester.runAsync(s.devices);
      expect(devices!.where((d) => d.platform == 'android'), hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(s.leave);
    },
  );

  testWidgets('link screen explains an error and offers a new code', (
    tester,
  ) async {
    await tester.pumpWidget(app(const LinkDeviceScreen()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('link_error')), findsOneWidget);
    expect(find.text(l.linkNewCode), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('join from the phone: blocked until switches and licence allow', (
    tester,
  ) async {
    await tester.pumpWidget(app(const JoinGroupScreen()));
    await tester.pump();
    expect(find.text(l.joinStep1), findsOneWidget);
    expect(find.byKey(const ValueKey('join_blocked')), findsOneWidget);
    expect(keyed('join_ticket_qr'), findsNothing);
    expect(keyed('join_code_card'), findsNothing);
    expect(keyed('join_text'), findsNothing);
    await select(tester, keyed('join_alternatives'));
    expect(keyed('join_code_card'), findsOneWidget);
    expect(tester.widget<TextField>(keyed('join_short_code')).enabled, isFalse);
    expect(tester.widget<TextField>(keyed('join_text')).enabled, isFalse);
    expect(keyed('join_ticket_qr'), findsNothing);
    expect(
      tester.widget<FilledButton>(keyed('join_continue')).onPressed,
      isNull,
    );
    expect(
      tester.widget<FilledButton>(keyed('join_code_continue')).onPressed,
      isNull,
    );
  });

  group('joining with a current licence', () {
    setUp(() async {
      final now = DateTime.now().toUtc();
      FlutterSecureStorage.setMockInitialValues({
        'wq_device_id': 'test-device',
        'wq_license_key': 'test-licence',
        'wq_license_expiry': now
            .add(const Duration(days: 30))
            .toIso8601String(),
        'wq_verified_at': now.toIso8601String(),
      });
      await LicenseService.instance.checkEntitlement(force: true);
      AppOpsService.instance.debugSetConfig({
        'sync_enabled': true,
        'sync_relay_enabled': true,
      });
      expect(SyncGate.current(ownerOn: true, paused: false), SyncBlock.none);
    });

    tearDown(() {
      LicenseService.instance.invalidateCache();
      FlutterSecureStorage.setMockInitialValues({});
    });

    testWidgets(
      'a temporary poll error keeps the QR and waiting can be cancelled',
      (tester) async {
        final service = _JoinService()..unavailable = true;
        await openTicket(tester, service);
        final ticket = tester.widget<SyncQr>(keyed('join_ticket_qr')).data;
        await pollTicket(tester);
        expect(keyed('join_ticket_problem'), findsOneWidget);
        expect(tester.widget<SyncQr>(keyed('join_ticket_qr')).data, ticket);
        service.unavailable = false;
        await pollTicket(tester);
        expect(find.text(l.joinWaiting), findsOneWidget);
        expect(keyed('join_code'), findsNothing);
        expect(keyed('join_confirm'), findsNothing);
        await select(tester, keyed('join_cancel'));
        expect(service.abandoned, 1);
        expect(service.imports, 0);
        expect(keyed('join_error'), findsNothing);
        expect(
          tester.widget<SyncQr>(keyed('join_ticket_qr')).data,
          isNot(ticket),
        );
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'only approval reveals comparison and mismatch explains unlinking',
      (tester) async {
        final service = _JoinService();
        await openTicket(tester, service);
        await pollTicket(tester);
        expect(find.text(l.joinWaiting), findsOneWidget);
        expect(find.text(l.joinCompare), findsNothing);
        expect(keyed('join_code'), findsNothing);
        expect(keyed('join_confirm'), findsNothing);
        service.attempt.approve();
        await tester.pump();
        expect(find.text(l.joinCompare), findsOneWidget);
        expect(keyed('join_code'), findsOneWidget);
        expect(
          tester.widget<Text>(find.text('012 345')).textDirection,
          TextDirection.ltr,
        );
        expect(
          find.bySemanticsLabel(l.linkCodeSemantics('0 1 2 3 4 5')),
          findsOneWidget,
        );
        expect(
          tester.widget<Text>(keyed('join_import_warning')).data,
          l.joinReplaceNote,
        );
        expect(find.text(l.joinConfirm), findsOneWidget);
        expect(keyed('join_confirm'), findsOneWidget);
        await select(tester, keyed('join_mismatch'));
        expect(service.abandoned, 1);
        expect(service.imports, 0);
        expect(
          tester.widget<Text>(keyed('join_error')).data,
          l.syncErrorText('code_mismatch'),
        );
        expect(find.text(l.syncErrorText('pairing_rejected')), findsNothing);
        expect(keyed('join_retry'), findsOneWidget);
        expect(keyed('join_confirm'), findsNothing);
      },
    );

    testWidgets(
      'back is blocked during replacement until the import completes',
      (tester) async {
        final service = _JoinService();
        await openTicket(tester, service);
        await pollTicket(tester);
        service.attempt.approve();
        await tester.pump();
        expect(keyed('join_import_warning'), findsOneWidget);
        await select(tester, keyed('join_confirm'));
        expect(service.imports, 1);
        expect(keyed('join_cancel'), findsNothing);
        expect(find.byType(BackButton), findsNothing);
        await tester.binding.handlePopRoute();
        await advance(tester);
        expect(find.text(l.syncImportingNote), findsOneWidget);
        expect(service.abandoned, 0);
        service.status.value = connected.copyWith(needsSnapshot: true);
        service.attempt.transition(JoinState.done);
        // Close after the next frame, then the route's closing animation
        // (up to 800 ms with the default transition); the screen leaves the
        // tree on the frame after it ends. Bounded: 3 s at most.
        for (var i = 0; i < 30 && find.byType(JoinGroupScreen).evaluate().isNotEmpty; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(JoinGroupScreen), findsNothing);
        expect(find.text('Open'), findsOneWidget);
        expect(find.text(l.joinComplete), findsNothing);
      },
    );
  });

  testWidgets(
    'conflicts: listed with the document number, keep current resolves',
    (tester) async {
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
    },
  );

  testWidgets('read-only banner text for admin-only pages', (tester) async {
    await tester.pumpWidget(app(const Scaffold(body: SyncReadOnlyBanner())));
    expect(find.text(l.adminOnlyReadOnly), findsOneWidget);
    expect(s.canWriteAdminOnly, isTrue);
  });
}
