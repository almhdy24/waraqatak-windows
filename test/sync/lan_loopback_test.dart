// Two app instances over a real encrypted TCP connection (contract 7):
// pairing frames, snapshot join, two-way sync, ping, and refusal of an
// unknown device. Bound to loopback so the runner shows no firewall prompt.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart';
import 'package:warqatek/database/database_helper.dart';
import 'package:warqatek/services/backup_service.dart';
import 'package:warqatek/sync/lan_discovery.dart';

import 'support/sync_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Side pc;
  late Side phone;
  late LanServer server;
  PairingInvite? invite;
  PendingJoin? pending;
  Uint8List? answer;

  setUpAll(() async {
    await initSyncTests();
    BackupService.safetyBackupOverride = () async => 'test-safety-backup';
  });

  setUp(() async {
    root = Directory.systemTemp.createTempSync('sync-lan-');
    pc = await Side.create(root, 'pc', platform: 'windows');
    phone = await Side.create(root, 'phone');
    await seedShop(pc, products: 5, invoices: 4);
    await pc.found();
    server = LanServer(
      EnginePeerService(pc.engine),
      port: 0,
      address: InternetAddress.loopbackIPv4,
      onPairRequest: (rv, req) async {
        if (invite == null || rv != await invite!.qr.rendezvous()) {
          throw const SyncException(SyncErrorCodes.pairingRejected);
        }
        pending = await invite!.handle(req, nowMs: DateTime.now().millisecondsSinceEpoch);
      },
      onPairPoll: (rv) async {
        final a = answer;
        answer = null;
        return a;
      },
    );
    await server.start();
  });

  tearDown(() async {
    await server.close();
    await phone.close();
    await pc.close();
    DatabaseHelper.documentSeries = null;
    invite = null;
    pending = null;
    answer = null;
    try {
      root.deleteSync(recursive: true);
    } on FileSystemException {
      // temp dir
    }
  });

  Future<LanChannel> connect(Side s) => LanChannel.connect(
    host: '127.0.0.1',
    port: server.boundPort,
    me: s.engine.identity,
    group: s.engine.group!,
    serverKeyOf: (id) => id == pc.engine.deviceId ? pc.engine.identity.signPublic : null,
    nowMs: () => DateTime.now().millisecondsSinceEpoch,
  );

  test('pair over LAN frames, join from a snapshot, then sync both ways', () async {
    expect(await LanChannel.ping('127.0.0.1', server.boundPort), isTrue);
    final now = DateTime.now().millisecondsSinceEpoch;
    invite = PairingInvite.create(
      group: pc.engine.group!,
      inviter: pc.engine.identity,
      nowMs: now,
      lan: const [LanCandidate([127, 0, 0, 1], 47913)],
      relay: false,
    );
    final qr = QrPayload.decode(invite!.qr.encode());
    final rv = await qr.rendezvous();
    final req = await PairingJoiner.buildRequest(qr, phone.engine.identity, name: 'phone', platform: 'android', nowMs: now);
    await LanChannel.pairExchange('127.0.0.1', server.boundPort, rv, request: req);
    expect(pending, isNotNull);
    // Nothing to read before the owner approved.
    expect(await LanChannel.pairExchange('127.0.0.1', server.boundPort, rv), isNull);
    await pc.engine.admitDevice(
      signPublic: pending!.request.signPublic,
      kxPublic: pending!.request.kxPublic,
      name: pending!.request.name,
      platform: pending!.request.platform,
    );
    answer = await invite!.accept(pending!, pc.engine.keyring, nowMs: now);
    final acc = await LanChannel.pairExchange('127.0.0.1', server.boundPort, rv);
    expect(acc, isNotNull);
    // The answer is read once.
    expect(await LanChannel.pairExchange('127.0.0.1', server.boundPort, rv), isNull);
    final keys = await PairingJoiner.openAccept(qr, phone.engine.identity, acc!);
    await phone.engine.joinGroup(
      groupId: qr.group,
      keys: keys,
      inviterDevice: qr.inviterDevice,
      inviterSignPublic: pc.engine.identity.signPublic,
      platform: 'android',
    );
    await phone.db.delete('sync_dirty');
    await pc.engine.seal();

    var ch = await connect(phone);
    final first = await SyncSession(phone.engine, ch).run();
    await ch.close();
    expect(first.snapshotImported, isTrue);
    // Verification runs when both vectors are equal; a mismatch is false.
    expect(first.verified, isNot(isFalse));

    final r = Random(3);
    await phone.act(() => sell(r));
    await pc.act(() => sell(r));
    await pc.sealer.sealDirty();
    await phone.sealer.sealDirty();
    ch = await connect(phone);
    final second = await SyncSession(phone.engine, ch).run();
    await ch.close();
    expect(second.pushed, greaterThan(0));
    expect(second.applied, greaterThan(0));
    ch = await connect(phone);
    final third = await SyncSession(phone.engine, ch).run();
    await ch.close();
    expect(third.verified, isTrue);
    await expectParity([pc, phone], reason: 'lan');
  });

  test('a device that is not in the roster is refused before any data', () async {
    final stranger = await DeviceIdentity.generate();
    await expectLater(
      LanChannel.connect(
        host: '127.0.0.1',
        port: server.boundPort,
        me: stranger,
        group: pc.engine.group!,
        serverKeyOf: (_) => pc.engine.identity.signPublic,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
      ),
      throwsA(isA<SyncException>().having((e) => e.code, 'code', SyncErrorCodes.unknownDevice)),
    );
  });

  test('pairing frames are refused when no QR is shown', () async {
    await expectLater(
      LanChannel.pairExchange('127.0.0.1', server.boundPort, '0' * 32, request: Uint8List(8)),
      throwsA(isA<SyncException>()),
    );
  });

  test('QR candidates are private IPv4 addresses only', () async {
    expect(isPrivateIpv4([192, 168, 1, 2]), isTrue);
    expect(isPrivateIpv4([10, 0, 0, 1]), isTrue);
    expect(isPrivateIpv4([172, 20, 0, 1]), isTrue);
    expect(isPrivateIpv4([8, 8, 8, 8]), isFalse);
    expect(isPrivateIpv4([127, 0, 0, 1]), isFalse);
    final c = await lanCandidates(47913);
    expect(c.length, lessThanOrEqualTo(3));
    for (final x in c) {
      expect(isPrivateIpv4(x.ipv4), isTrue);
    }
  });

  test('mDNS responder answers only queries for the service', () {
    final m = MdnsResponder(instance: 'waraqatak-abc123', port: 47913);
    final answer = m.answerFor(MdnsResponder.query(MdnsResponder.service), addresses: const [[192, 168, 1, 9]]);
    expect(answer, isNotNull);
    expect(answer![2] & 0x80, 0x80);
    expect(String.fromCharCodes(answer), contains('waraqatak-abc123'));
    expect(m.answerFor(MdnsResponder.query('_other._tcp.local')), isNull);
    expect(m.answerFor(Uint8List(5)), isNull);
  });
}
