import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart';

import '../core/constants/cloud_config.dart';
import '../database/database_helper.dart';
import '../services/app_ops_service.dart';
import '../services/backup_encryption_service.dart';
import '../services/backup_service.dart';
import '../services/cloud/cloud_clients.dart';
import '../services/activation_service.dart';
import '../services/license_service.dart';
import 'invite_delivery.dart';
import 'lan_discovery.dart';
import 'sqlite_sync_store.dart';
import 'sync_derived.dart';
import 'sync_gate.dart';
import 'sync_sealer.dart';
import 'sync_secrets.dart';
import 'sync_founding.dart';

/// How this PC currently reaches the group (status chip, contract 12).
enum SyncLink { off, local, internet, offline, paused, syncing, attention }

@immutable
class SyncStatus {
  const SyncStatus({
    this.linked = false,
    this.block = SyncBlock.ownerOff,
    this.link = SyncLink.off,
    this.lastSync,
    this.error,
    this.firstSync = false,
    this.progress,
    this.conflicts = 0,
    this.admin = false,
    this.needsSnapshot = false,
  });

  final bool linked;
  final SyncBlock block;
  final SyncLink link;
  final DateTime? lastSync;

  /// Last error code (contract 8.6 codes plus client codes), or null.
  final String? error;

  /// The first full sync (founding or joining) is running.
  final bool firstSync;

  /// 0..1 while a long step runs.
  final double? progress;
  final int conflicts;
  final bool admin;
  final bool needsSnapshot;

  SyncStatus copyWith({
    bool? linked,
    SyncBlock? block,
    SyncLink? link,
    DateTime? lastSync,
    String? error,
    bool clearError = false,
    bool? firstSync,
    double? progress,
    bool clearProgress = false,
    int? conflicts,
    bool? admin,
    bool? needsSnapshot,
  }) => SyncStatus(
    linked: linked ?? this.linked,
    block: block ?? this.block,
    link: link ?? this.link,
    lastSync: lastSync ?? this.lastSync,
    error: clearError ? null : (error ?? this.error),
    firstSync: firstSync ?? this.firstSync,
    progress: clearProgress ? null : (progress ?? this.progress),
    conflicts: conflicts ?? this.conflicts,
    admin: admin ?? this.admin,
    needsSnapshot: needsSnapshot ?? this.needsSnapshot,
  );
}

/// A device of the group, for the devices screen.
class SyncDevice {
  const SyncDevice({
    required this.id,
    required this.name,
    required this.platform,
    required this.admin,
    required this.revoked,
    required this.me,
  });
  final String id;
  final String name;
  final String platform;
  final bool admin;
  final bool revoked;
  final bool me;
}

/// A request to link that arrived for the QR on screen.
class LinkRequest {
  const LinkRequest(this.id, this.name, this.platform, this.code);
  final String id;
  final String name;
  final String platform;
  final String code;
}

enum InviteState { waiting, request, approved, expired, rejected, failed }

/// The QR currently shown on this PC (inviter side, contract 6.5).
class LinkInvite extends ChangeNotifier {
  LinkInvite._(this.invite, this.rendezvous, this.text);

  final PairingInvite invite;
  final String rendezvous;

  /// `WQS1…` QR text.
  final String text;
  PendingJoin? _pending;
  Uint8List? _answer;
  InviteState state = InviteState.waiting;
  String? error;
  Timer? _poll;

  DateTime get expiresAt =>
      DateTime.fromMillisecondsSinceEpoch(invite.qr.expiresAtSec * 1000);

  LinkRequest? get request => _pending == null
      ? null
      : LinkRequest(
          _pending!.request.deviceId,
          _pending!.request.name,
          _pending!.request.platform,
          _pending!.code,
        );

  void _set(InviteState s, [String? err]) {
    state = s;
    error = err;
    notifyListeners();
  }

  void _close() {
    _poll?.cancel();
    _poll = null;
  }
}

enum JoinState { sending, waiting, confirm, joining, done, failed }

/// This PC joining a group shown on a phone (first run "import from
/// phone"). The phone is the inviter; the PC cannot scan, so the owner
/// pastes the link text the phone shows under its QR.
class JoinAttempt extends ChangeNotifier {
  JoinAttempt._(this.qr);
  final QrPayload qr;
  JoinState state = JoinState.sending;
  String? error;
  String? code;
  List<GroupKey>? _keys;
  Uint8List? _inviterSign;
  Timer? _poll;

  void _set(JoinState s, [String? err]) {
    state = s;
    error = err;
    notifyListeners();
  }
}

/// Orchestrates device sync on this PC: engine, sealing, LAN server,
/// relay sessions, pairing, unlinking, restore hook and safety backups.
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  final ValueNotifier<SyncStatus> status = ValueNotifier(const SyncStatus());

  /// Bumped after changes from other devices were applied (screens reload).
  final ValueNotifier<int> dataRevision = ValueNotifier(0);

  SyncEngine? _engine;
  SqliteSyncStore? _store;
  SyncSealer? _sealer;
  LanServer? _lan;
  MdnsResponder? _mdns;
  LinkInvite? _invite;
  Timer? _timer;
  Timer? _sealDebounce;
  bool _session = false;
  int _changes = 0;
  bool _leaving = false;

  // Enter synchronously, before the first await. The restore sets its
  // flag first and refuses to proceed if any writer was already active.
  Future<T> _change<T>(Future<T> Function() body) async {
    if (_leaving || BackupService.restoreBusy) throw const SyncException(SyncErrorCodes.busy);
    _changes++;
    try {
      return await body();
    } finally {
      _changes--;
    }
  }

  bool _joining = false;
  bool _closing = false;

  bool get busyForExit =>
      _session || _joining || _changes > 0 || status.value.firstSync;

  Future<void> shutdown() async {
    _closing = true;
    _sealDebounce?.cancel();
    cancelInvite();
    AppOpsService.instance.configRevision.removeListener(_onConfig);
    await _stopRunning();
  }

  Future<void> resumeAfterFailedExit() async {
    if (!_closing) return;
    _closing = false;
    if (!_initialized) return;
    AppOpsService.instance.configRevision.addListener(_onConfig);
    if (isLinked) await refresh();
  }

  bool _initialized = false;
  DateTime? _lanSeen;
  DateTime? _relayOk;
  SyncSecrets _secrets = const SecureSyncSecrets();
  http.Client Function() _http = http.Client.new;
  Database? _dbOverride;

  /// LAN port (contract 7.1).
  static const int port = lanDefaultPort;
  static const platform = 'windows';

  /// Tests only: another database, in-memory secrets and HTTP client.
  @visibleForTesting
  void debugConfigure({Database? db, SyncSecrets? secrets, http.Client Function()? client}) {
    _dbOverride = db;
    if (secrets != null) _secrets = secrets;
    if (client != null) _http = client;
  }

  @visibleForTesting
  Future<void> debugReset() async {
    await idle();
    await _stopRunning();
    _engine = null;
    _store = null;
    _sealer = null;
    _invite = null;
    _initialized = false;
    status.value = const SyncStatus();
  }

  /// Tests only: a pairing request as the LAN server would deliver it.
  @visibleForTesting
  Future<void> debugPairRequest(String rendezvous, Uint8List request) =>
      _onPairRequest(rendezvous, request);

  /// Tests only: the QR currently shown.
  @visibleForTesting
  LinkInvite? get debugInvite => _invite;

  Future<void> _bg = Future.value();

  /// Sessions started in the background are remembered so leaving or a
  /// reset waits for them instead of pulling the database away.
  void _background(Future<void> f) {
    // Discard the list of previous results after each batch completes.
    _bg = Future.wait<void>([
      _bg,
      f.catchError((Object error) {
        debugPrint('[sync] background error: ${error.runtimeType}');
      }),
    ]).then<void>((_) {});
  }

  /// Completes when background sessions have finished.
  Future<void> idle() => _bg;

  SyncEngine? get engine => _engine;
  bool get isLinked => _engine?.isMember ?? false;

  /// Admin devices write fixed assets and bank reconciliation (5.6).
  bool get canWriteAdminOnly => !isLinked || status.value.admin;

  Future<Database> _db() async => _dbOverride ?? DatabaseHelper.instance.database;

  // ================================================================ state

  static const _kEnabled = 'app_enabled';
  static const _kPaused = 'app_paused';
  static const _kLastSync = 'app_last_sync';
  static const _kRelayGroup = 'app_relay_group';
  static const _kRelayDevices = 'app_relay_devices';
  static const _kPendingRevoke = 'app_pending_revoke';
  static const _kUpload = 'app_upload_snapshot';
  static const _kSafety = 'app_safety_backup';

  Future<String?> _get(String key) async {
    final db = await _db();
    final r = await db.rawQuery('SELECT value FROM sync_state WHERE key = ?', [key]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  Future<void> _put(String key, String? value) async {
    final db = await _db();
    if (value == null) {
      await db.delete('sync_state', where: 'key = ?', whereArgs: [key]);
    } else {
      await db.rawInsert(
        'INSERT OR REPLACE INTO sync_state (key, value) VALUES (?, ?)',
        [key, value],
      );
    }
  }

  /// Path of the newest safety backup made for sync (rollback).
  Future<String?> safetyBackupPath() => _get(_kSafety);

  // ============================================================ lifecycle

  /// Called once after the database opened. Does nothing until the owner
  /// has linked this PC (sync is off by default, contract 11).
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    BackupService.beforeRestoreHook = onBeforeRestore;
    BackupService.stageRestoreHook = (txn, disconnect) => _store!.stageRestore(
      txn, _engine!, disconnect: disconnect,
      publishSeries: (series) => DatabaseHelper.documentSeries = series,
    );
    BackupService.afterRestoreHook = onAfterRestore;
    AppOpsService.instance.configRevision.addListener(_onConfig);
    final db = await _db();
    final has = await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type='table' AND name='sync_state'",
    );
    if (has.isEmpty) return;
    if (await _get(StateKeys.group) == null) return;
    await _open();
    await refresh();
  }

  Future<SyncEngine> _open() async {
    final e = _engine;
    if (e != null) return e;
    final store = SqliteSyncStore(await _db());
    final engine = await SyncEngine.open(
      store: store,
      secrets: _secrets,
      schema: waraqatakSchemaV1,
    );
    _store = store;
    _engine = engine;
    _sealer = SyncSealer(engine, store);
    return engine;
  }

  void _onConfig() => unawaited(refresh());

  /// Re-evaluates switches and licence, starts or stops the LAN server and
  /// the timer, and publishes the status. Safe to call often.
  Future<void> refresh() async {
    if (_closing) return;
    final e = _engine;
    final linked = e?.isMember ?? false;
    final ownerOn = await _get(_kEnabled) == '1' && linked;
    final disconnecting = linked && await _disconnectPending(e!);
    final paused = disconnecting || await _get(_kPaused) == '1';
    final block = SyncGate.current(ownerOn: ownerOn, paused: paused);
    final last = DateTime.tryParse(await _get(_kLastSync) ?? '');
    var admin = false;
    var needs = false;
    var conflicts = 0;
    if (e != null && linked) {
      admin = (await e.roster())[e.deviceId]?.isAdmin ?? false;
      needs = await e.needsSnapshot();
      DatabaseHelper.documentSeries = await _series(e);
      final db = await _db();
      conflicts = ((await db.rawQuery(
                'SELECT COUNT(*) AS n FROM sync_conflicts WHERE resolved_at IS NULL '
                "AND conflict_id NOT LIKE 'roster%'",
              )).first['n'] as num?)
              ?.toInt() ??
          0;
    } else {
      DatabaseHelper.documentSeries = null;
    }
    if (_closing) return;
    if (block == SyncBlock.none && linked) {
      await _startRunning();
    } else {
      await _stopRunning();
    }
    final now = DateTime.now();
    SyncLink link;
    if (!linked || block == SyncBlock.ownerOff) {
      link = SyncLink.off;
    } else if (block == SyncBlock.paused) {
      link = SyncLink.paused;
    } else if (block != SyncBlock.none) {
      link = SyncLink.attention;
    } else if (_session) {
      link = SyncLink.syncing;
    } else if (_lanSeen != null && now.difference(_lanSeen!) < const Duration(minutes: 5)) {
      link = SyncLink.local;
    } else if (_relayOk != null && now.difference(_relayOk!) < const Duration(minutes: 5)) {
      link = SyncLink.internet;
    } else {
      link = SyncLink.offline;
    }
    status.value = status.value.copyWith(
      linked: linked,
      block: block,
      link: link,
      lastSync: last,
      admin: admin,
      needsSnapshot: needs,
      error: disconnecting ? 'finish_disconnect' : null,
      clearError: !disconnecting && status.value.error == 'finish_disconnect',
      conflicts: conflicts,
    );
  }

  /// Series of this replica; after a restore, until the snapshot binds the
  /// new replica, the one it will take (contract 5.3).
  Future<String?> _series(SyncEngine e) async {
    final s = await e.series();
    if (s != null || e.replica == null) return s;
    final used = (await e.roster()).usedSeries;
    return seriesCandidates(e.replica!).firstWhere((x) => !used.contains(x));
  }

  Future<void> _startRunning() async {
    final e = _engine!;
    if (_lan == null && !await e.needsSnapshot()) {
      final server = LanServer(
        _PcPeerService(e, this),
        port: port,
        onPairRequest: _onPairRequest,
        onPairPoll: _onPairPoll,
      );
      try {
        // Bound on all IPv4 interfaces: Windows asks once whether to allow
        // the app on private networks (in-app help explains the prompt).
        await server.start();
        if (_closing) {
          await server.close();
          return;
        }
        _lan = server;
        final responder = MdnsResponder(instance: 'waraqatak-${e.deviceId.substring(0, 6)}', port: port);
        if (await responder.start()) {
          if (_closing) {
            responder.stop();
            return;
          }
          _mdns = responder;
        }
      } on SocketException {
        await _log('warn', 'lan_bind_failed');
      }
    }
    if (_closing) return;
    // Every 15 s: local changes go out a few seconds after they were made;
    // otherwise a relay session every 2 minutes (contract 7), or on every
    // tick while the shop is busy (_isActive).
    // Opening the app counts as activity: fresh data first.
    if (_timer == null) _markActive();
    var ticks = 0;
    _timer ??= Timer.periodic(const Duration(seconds: 15), (_) async {
      ticks++;
      final db = await _db();
      final dirty = ((await db.rawQuery('SELECT COUNT(*) AS n FROM sync_dirty')).first['n'] as num?)?.toInt() ?? 0;
      if (dirty > 0 || _isActive || ticks % 8 == 0) _background(syncNow(quiet: true));
    });
  }

  Future<void> _stopRunning() async {
    _timer?.cancel();
    _timer = null;
    _mdns?.stop();
    _mdns = null;
    final lan = _lan;
    _lan = null;
    await lan?.close();
  }

  Future<void> _log(String level, String code) async {
    final s = _store;
    if (s == null) return;
    try {
      await s.db.insert('sync_log', {
        'at': DateTime.now().toUtc().toIso8601String(),
        'level': level,
        'code': code,
      });
    } on DatabaseException {
      debugPrint('[sync] log failed');
    }
  }

  /// Recent log lines (codes only) for the sync log screen.
  Future<List<Map<String, Object?>>> recentLog() async {
    final db = await _db();
    return db.rawQuery('SELECT at, level, code FROM sync_log ORDER BY id DESC LIMIT 100');
  }

  // ============================================================ switches

  Future<void> pause() => _change(() async {
    await _put(_kPaused, '1');
    await refresh();
  });

  Future<bool> _disconnectPending(SyncEngine engine) async {
    final marker = await _get('app_disconnect_replica');
    return marker != null && marker == engine.replica && await engine.needsSnapshot();
  }

  Future<void> resume() => _change(() async {
    final engine = _engine;
    if (engine != null && await _disconnectPending(engine)) {
      throw const SyncException('finish_disconnect');
    }
    await _put(_kPaused, null);
    await refresh();
    _background(syncNow());
  });

  /// Faster checks while the shop is busy (owner report: changes from the
  /// other device arrived late). For [activeWindow] after a local change,
  /// received data, a manual sync or opening the app, a session runs on
  /// every 15 s tick instead of every 2 minutes. Requests stay bounded: an
  /// idle shop costs what it did before.
  static const activeWindow = Duration(minutes: 10);
  DateTime? _activeUntil;
  void _markActive() => _activeUntil = DateTime.now().add(activeWindow);
  bool get _isActive => _activeUntil != null && DateTime.now().isBefore(_activeUntil!);

  /// A few seconds after local writes (contract 2.2).
  void localChange() {
    if (_closing || !isLinked) return;
    _markActive();
    _sealDebounce?.cancel();
    _sealDebounce = Timer(const Duration(seconds: 5), () => _background(syncNow(quiet: true)));
  }

  // ============================================================ founding

  Future<void> _ensureSafetyBackup() async {
    final path = await safetyBackupPath();
    if (path == null || !await File(path).exists()) {
      await _safetyBackup();
      return;
    }
    // A previously verified file can become unreadable between retries.
    // Never overwrite the original in place.
    try {
      await _readSafetyBackup(path);
    } on BackupKeyPersistenceException {
      // Retrying with a freshly generated key could strand the original.
      throw const SyncException('secret_storage');
    } on BackupException {
      await _safetyBackup();
    } on FormatException {
      await _safetyBackup();
    } on FileSystemException {
      await _safetyBackup();
    }
  }

  Future<String> _safetyBackup() async {
    final path = await BackupService.createSafetyBackup();
    await _put(_kSafety, path);
    return path;
  }

  /// Turns sync on with this PC as the first device (contract 10.1).
  /// Makes the mandatory safety backup, brings document movements and
  /// stock facts in line with the contract, then seals every row once.
  Future<void> found({String? name}) => _change(() async {
    final db = await _db();
    if (await SyncDerived.paidMismatches(db) > 0) {
      throw SyncException('paid_mismatch', '${await SyncDerived.paidMismatches(db)}');
    }
    status.value = status.value.copyWith(firstSync: true, progress: 0, clearError: true);
    try {
      await _safetyBackup();
      final e = await _open();
      await foundGroup(
        engine: e,
        store: _store!,
        sealer: _sealer!,
        name: name ?? _deviceName(),
        platform: platform,
        progress: (d, t) {
          status.value = status.value.copyWith(progress: t == 0 ? 1 : d / t);
        },
      );
      await _put(_kEnabled, '1');
      await _put(_kUpload, '1');
    } finally {
      status.value = status.value.copyWith(firstSync: false, clearProgress: true);
    }
    await refresh();
    _background(syncNow());
  });

  static String _deviceName() {
    final h = Platform.localHostname;
    return h.length > 40 ? h.substring(0, 40) : h;
  }

  // ============================================================== relay

  bool get relayAvailable =>
      RemoteSyncFlags.read().relayEnabled &&
      CloudClients.isConfigured &&
      (AppCloudConfig.file?.syncScope ?? false);

  Future<RelayHttpClient?> _relay(String group) async {
    if (!relayAvailable) return null;
    final installation = await LicenseService.instance.readInstallationKey();
    if (installation == null) return null;
    // The relay checks the licence through the licence service with
    // X-Installation-Key AND X-Hardware-Fingerprint. This app activates its
    // licence with the hardware fingerprint, and a licence bound to hardware
    // only matches the same fingerprint: without the header every licensed PC
    // got 402 licence_required (hello, devices/add, sessions), so a phone it
    // approved was never registered and got unknown_device.
    final fingerprint = await ActivationService.deviceFingerprint();
    final base = Uri.parse(
      '${AppCloudConfig.apiBaseUrl}/api/v1/projects/${AppCloudConfig.activeProject}'
      '/envs/${AppCloudConfig.activeEnvironment}/apps/${AppCloudConfig.activeApp}/',
    );
    return RelayHttpClient(
      appBase: base,
      projectKey: AppCloudConfig.publicKey,
      identity: _engine!.identity,
      group: group,
      installationKey: installation,
      client: fingerprint == null ? _http() : SyncHeaderClient(_http(), {'X-Hardware-Fingerprint': fingerprint}),
    );
  }

  /// Founder/admin bookkeeping on the relay: group, admitted devices and
  /// unlinks made while offline (6.7: never blocked by licence freshness).
  Future<void> _relayHousekeeping(SyncEngine e, RelayHttpClient c) async {
    final roster = await e.roster();
    final me = roster[e.deviceId];
    if (me == null || !me.isAdmin) return;
    if (await _get(_kRelayGroup) != e.group) {
      try {
        await c.createGroup(platform);
      } on RelayError catch (err) {
        if (err.code != 'group_exists') rethrow;
      }
      await _put(_kRelayGroup, e.group);
    }
    final added = {...(jsonDecode(await _get(_kRelayDevices) ?? '[]') as List).cast<String>()};
    for (final d in roster.active) {
      if (d.id == e.deviceId || added.contains(d.id)) continue;
      try {
        await c.addDevice(d.signPublic, d.platform, admin: d.isAdmin);
        added.add(d.id);
      } on RelayError catch (err) {
        if (err.code == SyncErrorCodes.deviceRevoked) {
          added.add(d.id);
        } else if (err.code != SyncErrorCodes.deviceCap) {
          rethrow;
        }
      }
    }
    await _put(_kRelayDevices, jsonEncode(added.toList()));
    final pending = (jsonDecode(await _get(_kPendingRevoke) ?? '[]') as List).cast<String>();
    for (final target in pending.toList()) {
      await unlinkViaRelay(e, c, target);
      pending.remove(target);
      await _put(_kPendingRevoke, pending.isEmpty ? null : jsonEncode(pending));
    }
  }

  /// One relay session now (also run by the 2-minute timer and after
  /// local writes). Errors are shown in plain words, nothing is lost.
  Future<void> syncNow({bool quiet = false}) async {
    if (_leaving || BackupService.restoreBusy) return;
    final e = _engine;
    if (_closing || e == null || !e.isMember || _session) return;
    if (!quiet) {
      _markActive();
      unawaited(AppOpsService.instance.syncRemoteConfig(force: true));
    }
    await refresh();
    // Another trigger may have started while refresh was awaiting SQLite.
    if (_leaving || BackupService.restoreBusy || _closing || _session ||
        !identical(e, _engine) || status.value.block != SyncBlock.none) return;
    _session = true;
    status.value = status.value.copyWith(link: SyncLink.syncing, clearError: true);
    try {
      await _sealer!.sealDirty();
      final c = await _relay(e.group!);
      if (c != null) {
        if (await e.needsSnapshot()) {
          // Restore-like: the snapshot replaces synced data (10.3).
          status.value = status.value.copyWith(firstSync: true);
          await _ensureSafetyBackup();
        }
        await _relayHousekeeping(e, c);
        final upload = await _get(_kUpload) == '1';
        final result = await SyncSession(e, RelayChannel(c), uploadSnapshot: upload).run();
        if (result.snapshotUploaded) await _put(_kUpload, null);
        if (result.applied > 0 || result.snapshotImported) {
          dataRevision.value++;
          _markActive();
        }
        if (result.pending > 0) {
          throw const SyncException('relay_gap', '', true);
        }
        _relayOk = DateTime.now();
        await _put(_kLastSync, DateTime.now().toIso8601String());
      } else {
        await e.seal();
      }
    } on SyncException catch (err) {
      status.value = status.value.copyWith(error: err.code);
      await _log(err.retryable ? 'warn' : 'error', err.code);
    } on SocketException {
      status.value = status.value.copyWith(error: SyncErrorCodes.transport);
    } finally {
      _session = false;
      status.value = status.value.copyWith(firstSync: false);
      await refresh();
    }
  }

  // ============================================================= LAN side

  Future<void> _lanSession() async {
    final now = DateTime.now();
    await _put(_kLastSync, now.toIso8601String());
    _lanSeen = now;
  }

  Future<void> _onPairRequest(String rendezvous, Uint8List request) async {
    final inv = _invite;
    if (inv == null || inv.rendezvous != rendezvous || inv.state != InviteState.waiting) {
      throw const SyncException(SyncErrorCodes.pairingRejected);
    }
    await _handleRequest(inv, request);
  }

  Future<Uint8List?> _onPairPoll(String rendezvous) async {
    final inv = _invite;
    if (inv == null || inv.rendezvous != rendezvous) return null;
    final a = inv._answer;
    // The answer is read once (contract 6.5).
    inv._answer = null;
    return a;
  }

  // ============================================================ inviting

  /// Shows a new QR (2 minutes, single use, judged by this PC's clock).
  /// Founds the group first when this PC is not linked yet.
  Future<LinkInvite> startInvite() async {
    final e = _engine;
    if (e == null || !e.isMember) throw const SyncException('not_member');
    cancelInvite();
    final now = DateTime.now().millisecondsSinceEpoch;
    final relay = relayAvailable;
    final lan = _lan == null ? const <LanCandidate>[] : await lanCandidates(port);
    final invite = PairingInvite.create(
      group: e.group!,
      inviter: e.identity,
      nowMs: now,
      lan: lan,
      relay: relay,
    );
    final inv = LinkInvite._(invite, await invite.qr.rendezvous(), invite.qr.encode());
    _invite = inv;
    if (relay) {
      final c = await _relay(e.group!);
      if (c != null) {
        inv._poll = Timer.periodic(const Duration(seconds: 2), (_) async {
          if (inv.state != InviteState.waiting) return;
          try {
            final req = await c.pairGet(inv.rendezvous, 'req');
            if (req != null) await _handleRequest(inv, req);
          } on SyncException {
            // Retried on the next tick; the QR stays valid for 2 minutes.
          }
        });
      }
    }
    return inv;
  }

  Future<void> _handleRequest(LinkInvite inv, Uint8List request) async {
    try {
      inv._pending = await inv.invite.handle(
        request,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
      inv._set(InviteState.request);
    } on SyncException catch (e) {
      if (e.code == SyncErrorCodes.qrExpired || e.code == SyncErrorCodes.qrUsed) {
        inv._close();
        inv._set(InviteState.expired, e.code);
      }
      rethrow;
    }
  }

  void cancelInvite() {
    _invite?._close();
    _invite = null;
  }

  /// The owner saw the same 6 digits on both screens and approves.
  Future<void> approve(LinkInvite inv) => _change(() async {
    final e = _engine!;
    final p = inv._pending;
    if (p == null) return;
    try {
      await e.admitDevice(
        signPublic: p.request.signPublic,
        kxPublic: p.request.kxPublic,
        name: p.request.name,
        platform: p.request.platform,
      );
      final answer = await inv.invite.accept(
        p,
        e.keyring,
        nowMs: DateTime.now().millisecondsSinceEpoch,
      );
      inv._answer = answer;
      await e.seal();
      await _put(_kUpload, '1');
      final c = await _relay(e.group!);
      if (c != null) {
        await _relayHousekeeping(e, c);
        await c.pairPost(inv.rendezvous, 'acc', answer);
      }
      inv._close();
      inv._set(InviteState.approved);
      _background(syncNow(quiet: true));
    } on SyncException catch (err) {
      inv._close();
      inv._set(InviteState.failed, err.code);
    }
  });

  void reject(LinkInvite inv) {
    inv._close();
    inv._pending = null;
    inv._set(InviteState.rejected);
    if (identical(_invite, inv)) _invite = null;
  }

  // ============================================================= joining

  /// Link delivery (docs/LINK_DELIVERY.md): the phone's link if the phone has
  /// delivered it to [t]'s slot (ticket QR or short code); null while the slot
  /// is empty. Pairing slots are unsigned, so no group is needed yet.
  Future<String?> fetchDeliveredLink(DeliveryTicket t) async {
    await _open();
    if (!relayAvailable) throw const SyncException(SyncErrorCodes.relayDisabled);
    final c = await _relay('0' * 32);
    if (c == null) throw const SyncException(SyncErrorCodes.licenceRequired);
    final box = await c.pairGet(t.slot, 'acc');
    return box == null ? null : InviteDelivery.open(t.identity, box);
  }

  /// Starts joining a phone's group from the link text (`WQS1…`).
  Future<JoinAttempt> startJoin(String text) async {
    final qr = QrPayload.decode(text.trim().replaceAll(RegExp(r'\s'), ''));
    final e = await _open();
    if (e.isMember) throw const SyncException('already_member');
    final now = DateTime.now().millisecondsSinceEpoch;
    final request = await PairingJoiner.buildRequest(
      qr,
      e.identity,
      name: _deviceName(),
      platform: platform,
      nowMs: now,
    );
    if (!qr.viaRelay || !relayAvailable) {
      // Phones do not run a LAN server (contract 7.1): a PC joins a
      // phone's group through the relay only.
      throw const SyncException(SyncErrorCodes.relayDisabled);
    }
    final c = (await _relay(qr.group))!;
    final rv = await qr.rendezvous();
    final attempt = JoinAttempt._(qr);
    await c.pairPost(rv, 'req', request);
    attempt._set(JoinState.waiting);
    final started = DateTime.now();
    attempt._poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      if (attempt.state != JoinState.waiting) return;
      if (DateTime.now().difference(started) > PairingInvite.approvalWindow) {
        attempt._poll?.cancel();
        attempt._set(JoinState.failed, SyncErrorCodes.qrExpired);
        return;
      }
      try {
        final acc = await c.pairGet(rv, 'acc');
        if (acc == null) return;
        attempt._poll?.cancel();
        final keys = await PairingJoiner.openAccept(qr, e.identity, acc);
        final inviterSign = asMap(Canonical.decode(acc))['i'] as Uint8List;
        attempt._keys = keys;
        attempt._inviterSign = inviterSign;
        attempt.code = await pairingCode(qr, e.identity.signPublic, inviterSign);
        attempt._set(JoinState.confirm);
      } on SyncException catch (err) {
        attempt._poll?.cancel();
        attempt._set(JoinState.failed, err.code);
      }
    });
    return attempt;
  }

  /// The owner confirmed that the phone shows the same code. Data on this
  /// PC is backed up, then replaced by the group's (contract 10.2).
  Future<void> confirmJoin(JoinAttempt a) => _change(() async {
    final e = _engine!;
    final keys = a._keys;
    final sign = a._inviterSign;
    if (keys == null || sign == null) return;
    if (_joining || _closing) return;
    _joining = true;
    a._set(JoinState.joining);
    try {
      await _store!.joinWithBackup(
        e,
        BackupService.createSafetyBackup,
        (staged) => staged.joinGroup(
          groupId: a.qr.group,
          keys: keys,
          inviterDevice: a.qr.inviterDevice,
          inviterSignPublic: sign,
          platform: platform,
        ),
      );
      await refresh();
      await syncNow();
      a._set(JoinState.done);
    } on SyncException catch (err) {
      a._set(JoinState.failed, err.code);
    } on Object {
      a._set(e.isMember ? JoinState.done : JoinState.failed,
          e.isMember ? null : SyncErrorCodes.pairingRejected);
    } finally {
      _joining = false;
    }
  });

  void abandonJoin(JoinAttempt a) {
    a._poll?.cancel();
    a._set(JoinState.failed, SyncErrorCodes.pairingRejected);
  }

  // ============================================================= devices

  Future<List<SyncDevice>> devices() async {
    final e = _engine;
    if (e == null || !e.isMember) return const [];
    final r = await e.roster();
    return [
      for (final d in r.devices.values)
        SyncDevice(
          id: d.id,
          name: d.name,
          platform: d.platform,
          admin: d.isAdmin,
          revoked: d.isRevoked,
          me: d.id == e.deviceId,
        ),
    ]..sort((a, b) => a.me ? -1 : (b.me ? 1 : a.name.compareTo(b.name)));
  }

  /// Unlinks another device (admin): revocation and a new group key
  /// (contract 6.7). Works offline; the relay is told when it is reachable.
  Future<void> unlink(String target) => _change(() async {
    final e = _engine!;
    RelayHttpClient? c;
    try {
      c = await _relay(e.group!);
    } on SyncException {
      c = null;
    }
    if (c != null) {
      try {
        await unlinkViaRelay(e, c, target);
        await refresh();
        return;
      } on SyncException {
        // Offline or the relay refused: the revocation still stands here
        // and in the batch stream; the relay is told next time.
      }
    }
    await e.revokeDevice(target);
    await e.seal();
    final pending = (jsonDecode(await _get(_kPendingRevoke) ?? '[]') as List).cast<String>();
    if (!pending.contains(target)) pending.add(target);
    await _put(_kPendingRevoke, jsonEncode(pending));
    await refresh();
  });

  /// This PC leaves the group. Business data stays on this PC.
  Future<void> leave() => _change(() async {
    if (_session || _changes != 1) throw const SyncException(SyncErrorCodes.busy);
    _leaving = true;
    try {
      await _leave();
    } finally {
      _leaving = false;
    }
  });

  Future<void> _leave() async {
    final e = _engine;
    if (e == null) return;
    final db = await _db();
    // Check before revocation so a refused leave remains recoverable.
    await db.transaction((t) => SqliteSyncStore.requireSafeLeave(t, e));
    if (await e.needsSnapshot() &&
        (await db.rawQuery('SELECT 1 FROM sync_dirty LIMIT 1')).isNotEmpty) {
      try {
        await BackupService.createSafetyBackup();
      } catch (_) {
        throw const RestoreProtectionException();
      }
    }
    await _stopRunning();
    await idle();
    if (e.isMember) {
      try {
        await e.revokeDevice(e.deviceId);
        await e.seal();
        // A device that removes itself does not rotate (6.7); the relay
        // keeps a tombstone so this key is refused from now on.
        final c = await _relay(e.group!);
        if (c != null) await c.revokeDevice(e.deviceId);
      } on SyncException {
        await _log('warn', 'leave_offline');
      }
    }
    await db.transaction((t) async {
      await SqliteSyncStore.requireSafeLeave(t, e);
      if (BackupService.restoreBusy &&
          (await t.rawQuery('SELECT 1 FROM sync_dirty LIMIT 1')).isNotEmpty) {
        throw const RestoreProtectionException(recovery: true);
      }
      for (final table in const [
        'sync_state',
        'sync_dirty',
        'sync_rows',
        'sync_unique',
        'sync_ops',
        'sync_batches',
        'sync_peers',
        'sync_conflicts',
      ]) {
        await t.delete(table);
      }
    });
    // Once SQLite has detached, never reuse a linked in-memory engine,
    // even if platform credential cleanup fails.
    final s = _secrets;
    _engine = null;
    _store = null;
    _sealer = null;
    DatabaseHelper.documentSeries = null;
    try {
      if (s is SecureSyncSecrets) await s.forget();
    } finally {
      await refresh();
    }
  }

  // =========================================================== conflicts

  Future<List<Map<String, Object?>>> openConflicts() async {
    final db = await _db();
    return db.rawQuery(
      'SELECT conflict_id, tbl, row_id, kind, detail, created_at FROM sync_conflicts '
      "WHERE resolved_at IS NULL AND conflict_id NOT LIKE 'roster%' ORDER BY id DESC",
    );
  }

  /// "Keep current": the copy stays in the record, the item leaves the list.
  Future<void> keepCurrent(String conflictId) => _change(() async {
    final db = await _db();
    await db.update(
      'sync_conflicts',
      {'resolved_at': DateTime.now().toUtc().toIso8601String()},
      where: 'conflict_id = ?',
      whereArgs: [conflictId],
    );
    await refresh();
  });

  /// "Re-apply the copy as a new edit": the losing revision's content is
  /// written as a local edit of the document, sealed and sent like any
  /// other edit (never auto-merged, contract 5.2).
  Future<void> reapplyCopy(String conflictId) => _change(() async {
    final e = _engine!;
    final store = _store!;
    final rows = await store.db.rawQuery(
      'SELECT tbl, row_id, detail FROM sync_conflicts WHERE conflict_id = ?',
      [conflictId],
    );
    if (rows.isEmpty) return;
    final table = rows.first['tbl'] as String;
    final row = rows.first['row_id'] as String;
    final spec = waraqatakSchemaV1[table];
    final loser = asMap(Canonical.decodeString(rows.first['detail'] as String))['loser'];
    if (spec == null || spec.cls != SyncClass.ledger || loser is! Map<String, Object?>) return;
    final patch = Map<String, Object?>.of(loser);
    final fields = Map<String, Object?>.of(patch['f'] as Map<String, Object?>? ?? const {});
    final kids = <String, List<Map<String, Object?>>>{
      for (final c in (patch['c'] as Map<String, Object?>? ?? const {}).entries)
        c.key: [for (final r in c.value as List<Object?>) Map<String, Object?>.of(r as Map<String, Object?>)],
    };
    await e.locked(() => store.run((txn) async {
          await txn.materializeAggregate(spec, row, null, Aggregate(fields, kids));
          final id = await txn.codec.localOf(txn.t, table, row);
          if (id != null) {
            await txn.t.rawInsert(
              'INSERT OR REPLACE INTO sync_dirty (tbl, pk, op, sync_id, marked_at) VALUES (?, ?, ?, ?, ?)',
              [table, '$id', 'u', row, DateTime.now().toUtc().toIso8601String()],
            );
          }
        }));
    await keepCurrent(conflictId);
    await _sealer!.sealDirty();
    dataRevision.value++;
    localChange();
  });

  // ============================================================== restore

  /// No network access. Both dirty business rows and already recorded
  /// operations must be protected under the current replica before restore.
  Future<void> onBeforeRestore() async {
    if (_session || _changes > 0 || _closing) {
      throw const RestoreProtectionException(busy: true);
    }
    if (!isLinked) return;
    if (await _disconnectPending(_engine!)) {
      throw const RestoreProtectionException(disconnecting: true);
    }
    await _sealer!.protectPendingChanges();
  }

  // The new replica and local snapshot were committed with the data.
  // Refreshing the UI or reaching a peer is not a condition for recovery.
  Future<void> onAfterRestore() async {
    if (!isLinked) return;
    dataRevision.value++;
    _background(refresh().then((_) => syncNow(quiet: true)));
  }

  Future<Map<String, dynamic>> _readSafetyBackup(String path) async {
    final bytes = await File(path).readAsBytes();
    final key = await BackupService.getSafetyKey(forceStorageVerification: true);
    final json = await BackupEncryptionService.decryptJson(encryptedBytes: bytes, password: key);
    final decoded = jsonDecode(json);
    if (decoded is! Map<String, dynamic> || decoded['data'] is! Map) {
      throw const FormatException('Invalid safety backup');
    }
    return decoded;
  }

  /// Disconnect only after the pre-link copy has committed.
  Future<void> rollbackToSafetyBackup() async {
    final engine = _engine;
    if (engine == null || !engine.isMember) throw const SyncException('not_member');
    final replica = engine.replica;
    final path = await safetyBackupPath();
    if (path == null) throw const SyncException('no_safety_backup');
    final Map<String, dynamic> backup;
    try {
      backup = await _readSafetyBackup(path);
    } on FileSystemException {
      throw const SyncException('no_safety_backup');
    } on FormatException {
      throw const RestoreProtectionException();
    } on BackupException {
      throw const RestoreProtectionException();
    }
    await BackupService.restoreFromJsonMap(
      backup,
      disconnectAfterRestore: () async {
        try {
          await _leave();
        } catch (_) {
          // A committed copy is already visible. Surface its paused state
          // even if the app stays open after a failed disconnect.
          dataRevision.value++;
          await refresh();
          rethrow;
        }
      },
      deliveryConfirmed: (txn) async {
        // Decryption preceded the restore lock. Reject a stale selection
        // even if the owner has since rejoined the same group.
        if (!identical(engine, _engine) || engine.replica != replica) return false;
        final same = await txn.rawQuery(
          "SELECT 1 FROM sync_state WHERE key = 'app_safety_backup' AND value = ?",
          [path],
        );
        return same.isNotEmpty &&
            await SqliteSyncStore.deliveryConfirmed(txn, engine.deviceId);
      },
    );
    dataRevision.value++;
  }
}

/// The PC's answering side for phones over LAN (contract 7.1), noting when
/// a phone was last served for the status chip.
class _PcPeerService extends EnginePeerService {
  _PcPeerService(SyncEngine engine, this.owner)
    : super(engine, flags: () => RemoteSyncFlags.read().toWire());

  final SyncService owner;

  Future<T> _request<T>(Future<T> Function() body) => owner._change(() async {
    if (owner._closing || !identical(owner._engine, engine)) {
      throw const SocketException('Closing');
    }
    if (await engine.needsSnapshot()) throw const SyncException(SyncErrorCodes.busy);
    return body();
  });

  @override
  Future<PeerHello> hello(String caller, LocalHello h) => _request(() async {
    await owner._sealer?.sealDirty();
    return super.hello(caller, h);
  });

  @override
  Future<void> ack(String caller, Map<String, int> applied) => _request(() async {
    await super.ack(caller, applied);
    await owner._lanSession();
  });

  @override
  Future<PushResult> push(String caller, List<Uint8List> envelopes) => _request(() async {
    final r = await super.push(caller, envelopes);
    if (r.accepted > 0) owner.dataRevision.value++;
    return r;
  });

  @override
  Future<PullResult> pull(String caller, PullRequest req) =>
      _request(() => super.pull(caller, req));

  @override
  Future<(Uint8List, int?)?> snapshot(String caller) =>
      _request(() => super.snapshot(caller));

  @override
  Future<(Map<String, String>, Map<String, int>)?> digest(String caller) =>
      _request(() => super.digest(caller));
}

/// Adds fixed headers to every request of the relay client (it builds its
/// own headers and has no hook for extra ones).
class SyncHeaderClient extends http.BaseClient {
  SyncHeaderClient(this._inner, this.headers);
  final http.Client _inner;
  final Map<String, String> headers;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    headers.forEach((k, v) => request.headers.putIfAbsent(k, () => v));
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
