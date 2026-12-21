import 'cloud/transport.dart';
import 'cloud/cloud_clients.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'dart:async';

import 'package:elmahdi_cloud/elmahdi_cloud.dart' show newInstallationKey;
import 'analytics/analytics_service.dart';
import 'package:flutter/foundation.dart' show visibleForTesting, debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/feature_gate.dart';
import '../models/entitlement.dart';
import 'access/access_guard.dart';
import 'access/permission_registry.dart';
import 'activation_service.dart';
import 'license_key.dart';
import 'license_notification_service.dart';

/// Key/value storage used by [LicenseService]. Production uses
/// [SecureLicenseStorage]; tests inject an in-memory fake.
abstract class LicenseStorage {
  Future<String?> read({required String key});
  Future<bool> write({required String key, required String value});
  Future<void> delete({required String key});
}

/// Signals a failure in the underlying [LicenseStorage] implementation.
class LicenseStorageException implements Exception {
  final String key;
  final Object cause;
  const LicenseStorageException(this.key, this.cause);
  @override
  String toString() => 'LicenseStorageException';
}

/// Windows secure storage.
class SecureLicenseStorage implements LicenseStorage {
  const SecureLicenseStorage();

  static const _store = FlutterSecureStorage();

  @override
  Future<String?> read({required String key}) async {
    try {
      return await _store.read(key: key);
    } on Object catch (e) {
      throw LicenseStorageException(key, e);
    }
  }

  @override
  Future<bool> write({required String key, required String value}) async {
    try {
      await _store.write(key: key, value: value);
      return true;
    } on Object catch (_) {
      return false;
    }
  }

  @override
  Future<void> delete({required String key}) async {
    try {
      await _store.delete(key: key);
    } on Object {
      debugPrint('Secure storage delete failed');
    }
  }
}

enum DesktopAccess { undecided, eligible, trialActive, trialExpired, activated,
  offlineValid, offlineExpired, expired, revoked, unreachable, clockError }

/// Manages machine identity and server-issued access.
///
/// Device identity is derived locally from the Windows registry.
class LicenseService {
  LicenseService._(this._store, this._clock);
  static final instance =
      LicenseService._(const SecureLicenseStorage(), DateTime.now);

  /// A service with its own storage and clock. Tests only.
  @visibleForTesting
  factory LicenseService.forTesting({
    required LicenseStorage storage,
    required DateTime Function() clock,
  }) =>
      LicenseService._(storage, clock);

  final LicenseStorage _store;
  final DateTime Function() _clock;

  static const _checked = 'wq_verified_at';
  static const _confirmed = 'wq_previously_confirmed';
  DateTime? lastCheck;
  CloudFailure? connectionFailure;
  bool canStartTrial = false;
  bool lastOfferedTrial = false;
  bool previouslyConfirmed = false;
  bool clockRollback = false;

  Future<void> recordCheck(DateTime time) async {
    lastCheck = time.toUtc();
    await _store.write(key: _checked, value: lastCheck!.toIso8601String());
    if (time.difference(_clock()).abs() <= const Duration(minutes: 5)) {
      await _store.write(key: _kLastSeen,value:lastCheck!.toIso8601String());
    }
    connectionFailure = null;
  }

  DesktopAccess get state {
    final entitlement = _cached;
    if (clockRollback) return DesktopAccess.clockError;
    if (entitlement?.status == EntitlementStatus.licenseRevoked) return DesktopAccess.revoked;
    if (connectionFailure != null) {
      if (entitlement?.isSubscriptionActive == true) return DesktopAccess.offlineValid;
      return previouslyConfirmed ? DesktopAccess.offlineExpired : DesktopAccess.unreachable;
    }
    if (entitlement?.status == EntitlementStatus.licensed) return DesktopAccess.activated;
    if (entitlement?.status == EntitlementStatus.licenseExpired) return DesktopAccess.expired;
    if (entitlement?.status == EntitlementStatus.trialActive) return DesktopAccess.trialActive;
    if (canStartTrial) return DesktopAccess.eligible;
    return previouslyConfirmed ? DesktopAccess.trialExpired : DesktopAccess.undecided;
  }

  // Storage keys
  static const _kDeviceId      = 'wq_device_id';
  static const _kLicenseKey    = 'wq_license_key';
  static const _kLicenseExpiry = 'wq_license_expiry';
  static const _kLicenseStatus = 'wq_license_status';
  static const _kLicenseType      = 'wq_license_type';
  static const _kLastSeen         = 'wq_last_seen';
  static const _kActivationToken  = 'wq_activation_token';
  static const _kTrialServerExpiry = 'wq_trial_server_expiry';
  static const _kTrialServerStatus = 'wq_trial_server_status';
  static const _kDeviceModelCache = 'wq_device_model_cache';
  static const _kInstallationKey = 'wq_cloud_installation';


  /// In-memory cache so entitlement is only computed once per session.
  EntitlementState? _cached;

  bool _storageFault = false;
  bool get hasStorageFault => _storageFault;

  Future<String?> _read(String key) async {
    try {
      return await _store.read(key: key);
    } on LicenseStorageException {
      _storageFault = true;
      return null;
    }
  }

  // ── Device ID & Model ──────────────────────────────────────────────────────

  static const _deviceChannel = MethodChannel('com.elmahdi.waraqatak/device');

  /// Generic desktop model.
  /// Informational metadata for display only — not used as an identity secret.
  Future<String> getDeviceModel() async {
    final cached = await _read(_kDeviceModelCache);
    if (cached != null && cached.isNotEmpty) {
      return cached;
    }
    String model = 'Windows Desktop';
    try {
      final res = await _deviceChannel.invokeMethod<String>('getDeviceModel');
      if (res != null && res.trim().isNotEmpty) {
        model = res.trim();
      }
    } catch (_) {}
    await _store.write(key: _kDeviceModelCache, value: model);
    return model;
  }

  /// Local identifier used only as input to the SDK fingerprint.
  ///
  /// An already stored id is always kept, so existing activations stay valid.
  /// New installs derive the id from a hash of the MachineGuid, which is
  /// stable across uninstall/reinstall on the same device, so a reinstall
  /// can re-activate the same key.
  ///
  /// If the platform channel cannot obtain a valid MachineGuid (e.g. broken emulator
  /// value, restricted OS environment, or platform channel error), this method throws
  /// a [StateError] instead of generating a random transient UUID that would break
  /// device identity stability across reinstallations.
  Future<String> getOrCreateDeviceId() async {
    var id = await _read(_kDeviceId);
    if (id == null || id.isEmpty) {
      final stableId = await _stableDeviceId();
      if (stableId == null || stableId.isEmpty) {
        throw StateError(
          'Stable device identifier could not be retrieved from the operating system.',
        );
      }
      id = stableId;
      await _store.write(key: _kDeviceId, value: id);
    }
    return id;
  }

  Future<String?> _stableDeviceId() async {
    try {
      final guid = await _deviceChannel.invokeMethod<String>('machineGuid');
      return machineId(guid);
    } catch (_) {
      return null;
    }
  }

  static String? machineId(String? guid) {
    final value = guid?.trim().toLowerCase();
    if (value == null || !RegExp(r'^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$').hasMatch(value)) return null;
    return uuidFromHash(sha256.convert(utf8.encode('waraqatak-windows:$value')).toString());
  }

  /// Formats the first 128 bits of a hex digest as a UUID (version 8,
  /// RFC 9562 custom), keeping the `machine_id` shape of earlier installs.
  static String? uuidFromHash(String hexDigest) {
    final hex = hexDigest.toLowerCase();
    if (!RegExp(r'^[0-9a-f]{32,}$').hasMatch(hex)) return null;
    final b = List<int>.generate(
        16, (i) => int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16));
    b[6] = (b[6] & 0x0f) | 0x80; // version 8
    b[8] = (b[8] & 0x3f) | 0x80; // variant 10
    return _formatUuid(b);
  }

  // ── Cloud installation key ─────────────────────────────────────────────────

  Future<String?>? _installationLock;

  /// The per-install secret the licence API binds a seat to.
  ///
  /// Created once, persisted and read back BEFORE it is used, never
  /// regenerated (not on startup, not when a licence is removed). Returns null
  /// when it cannot be stored, in which case nothing may be redeemed.
  /// Calls are serialised so two taps cannot create two keys.
  Future<String?> getOrCreateInstallationKey() {
    // Share only an in-flight read. Do not retain the secret or a completed
    // asynchronous context after it has been safely persisted.
    return _installationLock ??= _createInstallationKey().whenComplete(() {
      _installationLock = null;
    });
  }

  Future<String?> _createInstallationKey() async {
    final existing = await _read(_kInstallationKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final key = newInstallationKey();
    final ok = await _store.write(key: _kInstallationKey, value: key);
    if (!ok) return null;
    final back = await _read(_kInstallationKey);
    return back == key ? key : null;
  }

  /// The stored installation key, or null when none was ever created.
  Future<String?> readInstallationKey() async {
    final v = await _read(_kInstallationKey);
    return (v == null || v.isEmpty) ? null : v;
  }

  // ── Entitlement ────────────────────────────────────────────────────────────

  Future<EntitlementState> checkEntitlement({bool force = false}) async {
    final cached = _cached;
    if (!force && cached != null && !cached.isSubscriptionActive) return cached;
    _cached = await _compute();
    FeatureGate.setEntitlement(_cached);
    return _cached!;
  }

  void invalidateCache() {
    _cached = null;
    FeatureGate.setEntitlement(null);
  }

  Future<EntitlementState> _compute() async {
    _storageFault = false;
    String? deviceId;
    try {
      deviceId = await getOrCreateDeviceId();
    } catch (_) {
      // In restricted environments where MachineGuid cannot be obtained and no ID
      // was previously stored, use a display-only placeholder. Activation
      // and trial calls require a real identifier from getOrCreateDeviceId.
      deviceId = '00000000-0000-0000-0000-000000000000';
    }
    final now = _clock();

    lastCheck = DateTime.tryParse(await _read(_checked) ?? '');
    previouslyConfirmed = await _read(_confirmed) == 'yes';
    final effective = await _effectiveNow(now);
    clockRollback = effective.difference(now) > const Duration(minutes: 2);

    // ── License ───────────────────────────────────────────────────────────────
    final licenseKey = await _read(_kLicenseKey);
    if (licenseKey != null && licenseKey.isNotEmpty) {
      previouslyConfirmed = true;
      final statusStr = await _read(_kLicenseStatus);
      if (statusStr == 'revoked') {
        return EntitlementState(
          status: EntitlementStatus.licenseRevoked,
          deviceId: deviceId,
        );
      }
      if (statusStr == 'expired') {
        DateTime? exp;
        final expiryStr = await _read(_kLicenseExpiry);
        if (expiryStr != null && expiryStr.isNotEmpty) {
          exp = DateTime.tryParse(expiryStr);
        }
        return EntitlementState(
          status: EntitlementStatus.licenseExpired,
          deviceId: deviceId,
          licenseExpiresAt: exp,
        );
      }

      // License expiry is compared against a clock that never runs backwards.
      final effectiveNow = effective;

      final expiryStr = await _read(_kLicenseExpiry);
      final storedType = await _read(_kLicenseType);
      DateTime? expiry;
      var usable = true;
      if (expiryStr != null && expiryStr.isNotEmpty) {
        expiry = DateTime.tryParse(expiryStr);
        // A stored expiry that cannot be read must never mean "unlimited".
        if (expiry == null) usable = false;
      } else {
        // Licenses stored before expiries were recorded fall back to the
        // expiry signed into the key itself.
        final claims = LicenseKeyClaims.tryParse(licenseKey);
        expiry = claims?.expiresAt;
        if (claims != null && claims.malformed) usable = false;
      }

      // No expiry is only valid for a lifetime or perpetual license. Installs activated
      // before the license type was stored have no type and keep the earlier
      // behaviour (no expiry = lifetime) so existing users are not locked.
      final typeAllowsNoExpiry = storedType == null ||
          storedType.isEmpty ||
          storedType == LicenseKeyClaims.lifetimeType ||
          storedType.toLowerCase() == LicenseKeyClaims.perpetualType;
      if (usable && expiry == null && !typeAllowsNoExpiry) usable = false;

      if (!usable || (expiry != null && (clockRollback || !expiry.isAfter(effectiveNow)))) {
        return EntitlementState(
          status: EntitlementStatus.licenseExpired,
          deviceId: deviceId,
          licenseExpiresAt: expiry,
        );
      }
      return EntitlementState(
        status: EntitlementStatus.licensed,
        deviceId: deviceId,
        licenseExpiresAt: expiry,
      );
    }

    final status = await _read(_kTrialServerStatus);
    final end = DateTime.tryParse(await _read(_kTrialServerExpiry) ?? '');
    if (end != null && (status == 'active' || status == 'expired')) previouslyConfirmed = true;
    if (status == 'active' && end != null) {
      if (!end.isAfter(effective)) {
        await _store.write(key: _kTrialServerStatus,value: 'expired');
      } else if (!clockRollback) {
        return EntitlementState(status: EntitlementStatus.trialActive,
          deviceId: deviceId, trialDaysRemaining: (end.difference(effective).inMilliseconds / Duration.millisecondsPerDay).ceil());
      }
    }
    return EntitlementState(status: EntitlementStatus.trialExpired, deviceId: deviceId);
  }

  /// `max(wall clock, last time seen)`. The last-seen time is persisted and
  /// only ever moves forward, so setting the device clock back does not
  /// bring an expired license back.
  Future<DateTime> _effectiveNow(DateTime now) async {
    final s = await _read(_kLastSeen);
    final seen = (s == null || s.isEmpty) ? null : DateTime.tryParse(s);
    if (seen == null || now.isAfter(seen)) {
      await _store.write(key: _kLastSeen, value: now.toUtc().toIso8601String());
      return now;
    }
    return seen;
  }

  Future<bool> storeLicense({
    required String licenseKey,
    required DateTime? expiresAt,
    required bool isActive,
    String? licenseType,
    String? activationToken,
  }) async {
    AccessGuard.require(PermissionRegistry.licenseManage);
    var ok = true;
    ok = await _store.write(key: _kLicenseKey, value: licenseKey) && ok;
    ok = await _store.write(key: _kLicenseType, value: licenseType ?? '') && ok;
    ok = await _store.write(
        key: _kLicenseExpiry, value: expiresAt?.toIso8601String() ?? '') && ok;
    ok = await _store.write(
        key: _kLicenseStatus, value: isActive ? 'active' : 'revoked') && ok;
    if (activationToken != null) {
      ok = await _store.write(key: _kActivationToken, value: activationToken) && ok;
    }
    final back = await _read(_kLicenseKey);
    if (!ok || back != licenseKey) {
      await _store.delete(key: _kLicenseKey);
      await _store.delete(key: _kLicenseExpiry);
      await _store.delete(key: _kLicenseStatus);
      await _store.delete(key: _kLicenseType);
      await _store.delete(key: _kActivationToken);
      invalidateCache();
      return false;
    }
    if (isActive) {
      canStartTrial = false;
      lastOfferedTrial = false;
      await _store.write(key: _confirmed, value:'yes');
    }
    invalidateCache();
    return true;
  }

  Future<String?> get licenseKey => _read(_kLicenseKey);

  Future<void> refreshServer() async {
    if ((await licenseKey)?.isNotEmpty == true) {
      await verifyLicenseOnline();
    } else {
      await syncTrialWithServer();
    }
    await checkEntitlement(force: true);
  }

  Future<void> syncTrialWithServer({bool force = false, bool start = false}) async {
    if ((await licenseKey)?.isNotEmpty == true) return;
    if (start && (!canStartTrial || connectionFailure != null)) return;
    if (start) lastOfferedTrial = false;
    canStartTrial = false;
    try {
      if (!start && !CloudClients.isConfigured) {
        // A previous offer is meaningful only while the app is configured.
        lastOfferedTrial = false;
        throw const CloudFailure(CloudIssue.configuration);
      }
      final device = await getOrCreateDeviceId();
      final result = start
          ? await ActivationService.trialAuthority.claim(deviceId:device)
          : await ActivationService.trialStatus(device);
      if (result == null || !result.success) throw const CloudFailure(CloudIssue.malformed);
      if ((await licenseKey)?.isNotEmpty == true) return;
      await recordCheck(result.serverTime ?? _clock());
      if (result.status == 'converted') {
        final decision = await ActivationService.verifyLicenseDecision(deviceId: device);
        if (decision.outcome == LicenseVerifyOutcome.valid) {
          final saved = await storeLicense(licenseKey:'${ActivationService.storedKeyPrefix}••••',
            expiresAt:decision.expiresAt,isActive:true,
            licenseType:decision.expiresAt == null ? LicenseKeyClaims.perpetualType : ActivationService.timedType);
          if (!saved) throw const CloudFailure(CloudIssue.configuration);
          await recordCheck(decision.checkedAt!);
        } else if (decision.outcome == LicenseVerifyOutcome.unreachable) {
          throw decision.failure ?? const CloudFailure(CloudIssue.unavailable);
        }
      }
      canStartTrial = result.status == 'eligible' && result.eligible;
      lastOfferedTrial = canStartTrial;
      final end = result.expiresAt;
      if (result.status == 'active') {
        if (end == null || !await _store.write(key:_kTrialServerExpiry,value:end.toUtc().toIso8601String())) {
          throw const CloudFailure(CloudIssue.configuration);
        }
        await _store.write(key: _confirmed, value:'yes');
      } else if (result.status == 'expired' && end != null) {
        await _store.write(key: _confirmed, value:'yes');
      }
      if (!await _store.write(key:_kTrialServerStatus,value:result.status)) {
        throw const CloudFailure(CloudIssue.configuration);
      }
      invalidateCache();
      if (result.status == 'active' && start && result.eligible) {
        AnalyticsService.instance.track(AnalyticsEvent.trialStarted);
        await LicenseNotificationService.instance.onTrialStarted(daysRemaining:result.daysRemaining);
      } else if (result.status == 'expired') {
        await LicenseNotificationService.instance.onTrialExpired();
      } else if (result.status == 'active' && result.daysRemaining <= 3) {
        await LicenseNotificationService.instance.onTrialExpiring(daysRemaining:result.daysRemaining);
      }
    } catch (e) {
      connectionFailure = CloudFailure.from(e);
    }
  }

  /// Authoritatively re-verifies stored license against the server.
  ///
  /// Prevents bypass via stale offline state or local tampering.
  /// If the server revoked or expired the key/device, entitlement fails closed.
  /// If the server is offline or unreachable, legitimate paying customers are NOT locked out.
  Future<void> verifyLicenseOnline() async {
    try {
      final key = await _read(_kLicenseKey);
      if (key == null || key.isEmpty) return;

      // A licence stored by the retired server has no cloud seat. It is
      // honoured offline until its own expiry and never revoked by a cloud
      // check, which could not know it. The owner re-issues a cloud code.
      if (!ActivationService.isCloudStoredKey(key)) return;

      final deviceId = await getOrCreateDeviceId();
      final decision = await ActivationService.verifyLicenseDecision(
        deviceId: deviceId,
      );

      if (key != await licenseKey) return;
      if (decision.checkedAt != null) await recordCheck(decision.checkedAt!);
      switch (decision.outcome) {
        case LicenseVerifyOutcome.unreachable:
          connectionFailure = decision.failure ?? const CloudFailure(CloudIssue.offline);
          return;
        case LicenseVerifyOutcome.expired:
          await _store.write(key: _kLicenseStatus, value: 'expired');
          invalidateCache();
          await LicenseNotificationService.instance.onLicenseExpired();
        case LicenseVerifyOutcome.rejected:
          // The API reports a lapsed licence the same way as a revoked one
          // (no Pro grant). The stored end date tells them apart.
          final expiryStr = await _read(_kLicenseExpiry);
          final expiry = (expiryStr == null || expiryStr.isEmpty)
              ? null
              : DateTime.tryParse(expiryStr);
          if (expiry != null && !expiry.isAfter(_clock())) {
            await _store.write(key: _kLicenseStatus, value: 'expired');
            invalidateCache();
            await LicenseNotificationService.instance.onLicenseExpired();
          } else {
            await _store.write(key: _kLicenseStatus, value: 'revoked');
            invalidateCache();
            await LicenseNotificationService.instance
                .onLicenseRevoked(reason: decision.reason ?? '');
          }
        case LicenseVerifyOutcome.valid:
          await _store.write(key: _confirmed,value:'yes');
          // Confirmed valid by server; follow its end date (a renewal or a
          // shortened grant), empty means no end.
          await _store.write(key: _kLicenseStatus, value: 'active');
          final expDate = decision.expiresAt;
          await _store.write(
            key: _kLicenseExpiry,
            value: expDate?.toIso8601String() ?? '',
          );
          await _store.write(
            key: _kLicenseType,
            value: expDate == null
                ? LicenseKeyClaims.perpetualType
                : ActivationService.timedType,
          );
          if (expDate != null) {
            final days = expDate.difference(_clock()).inDays;
            if (days > 0 && days <= 7) {
              await LicenseNotificationService.instance
                  .onLicenseExpiring(daysRemaining: days);
            }
          }
          invalidateCache();
      }
    } catch (_) {}
  }

  /// Removal never creates a trial or resets the last-seen clock.
  Future<void> clearLicense() async {
    AccessGuard.require(PermissionRegistry.licenseManage);
    await _store.delete(key: _kLicenseKey);
    await _store.delete(key: _kLicenseExpiry);
    await _store.delete(key: _kLicenseStatus);
    await _store.delete(key: _kLicenseType);
    await _store.delete(key: _kActivationToken);
    invalidateCache();
  }

  // ── UUID Formatting ────────────────────────────────────────────────────────

  static String _formatUuid(List<int> b) {
    String h(int v) => v.toRadixString(16).padLeft(2, '0');
    return '${h(b[0])}${h(b[1])}${h(b[2])}${h(b[3])}-'
        '${h(b[4])}${h(b[5])}-'
        '${h(b[6])}${h(b[7])}-'
        '${h(b[8])}${h(b[9])}-'
        '${h(b[10])}${h(b[11])}${h(b[12])}${h(b[13])}${h(b[14])}${h(b[15])}';
  }
}
