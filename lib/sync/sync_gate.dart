import 'package:waraqatak_sync/waraqatak_sync.dart' show protocolVersion, SyncFlags;

import '../services/app_ops_service.dart';
import '../services/license_service.dart';

/// Why sync does not run right now (shown in plain Arabic, contract 12).
enum SyncBlock {
  none,

  /// `sync_enabled` is off or missing in the remote config (kill switch).
  serviceOff,

  /// `sync_min_protocol` is above this build (or not a whole number).
  updateRequired,

  /// No server-confirmed licence or trial.
  licenceNeeded,

  /// The licence was not confirmed online in the last 7 days.
  licenceNeedsInternet,

  /// The owner has not turned sync on (default).
  ownerOff,

  /// The owner paused sync.
  paused,
}

/// Remote switches as this device last received them (contract 11).
class RemoteSyncFlags {
  const RemoteSyncFlags({
    required this.syncEnabled,
    required this.relayEnabled,
    required this.minProtocol,
  });

  final bool syncEnabled;
  final bool relayEnabled;

  /// Null when the value is not a whole number (fail closed).
  final int? minProtocol;

  /// Missing keys are off (contract 11).
  static RemoteSyncFlags read([AppOpsService? ops]) {
    final o = ops ?? AppOpsService.instance;
    final raw = o.getString('sync_min_protocol');
    int? min = 1;
    if (raw != null) {
      final d = double.tryParse(raw.trim());
      min = d != null && d == d.roundToDouble() && d >= 0 ? d.toInt() : null;
    }
    return RemoteSyncFlags(
      syncEnabled: o.getBool('sync_enabled'),
      relayEnabled: o.getBool('sync_relay_enabled'),
      minProtocol: min,
    );
  }

  bool get protocolOk => minProtocol != null && minProtocol! <= protocolVersion;

  /// What the PC tells LAN peers in `hello` (its cached copy).
  SyncFlags toWire() => SyncFlags(
    syncEnabled: syncEnabled && protocolOk,
    relayEnabled: relayEnabled,
    minProtocol: minProtocol ?? (protocolVersion + 1),
  );
}

abstract final class SyncGate {
  /// A cached confirmation older than this does not count (contract 11).
  static const Duration maxConfirmationAge = Duration(days: 7);

  static bool licenceConfirmed(LicenseService s, DateTime now) {
    final ok = switch (s.state) {
      DesktopAccess.activated ||
      DesktopAccess.trialActive ||
      DesktopAccess.offlineValid => true,
      _ => false,
    };
    final at = s.lastCheck;
    return ok && at != null && now.toUtc().difference(at.toUtc()) <= maxConfirmationAge;
  }

  static SyncBlock evaluate({
    required RemoteSyncFlags flags,
    required bool licenceActive,
    required bool licenceFresh,
    required bool ownerOn,
    required bool paused,
  }) {
    if (!ownerOn) return SyncBlock.ownerOff;
    if (!flags.syncEnabled) return SyncBlock.serviceOff;
    if (!flags.protocolOk) return SyncBlock.updateRequired;
    if (!licenceActive) return SyncBlock.licenceNeeded;
    if (!licenceFresh) return SyncBlock.licenceNeedsInternet;
    if (paused) return SyncBlock.paused;
    return SyncBlock.none;
  }

  /// Current block for this PC.
  static SyncBlock current({
    required bool ownerOn,
    required bool paused,
    LicenseService? licence,
    DateTime? now,
  }) {
    final l = licence ?? LicenseService.instance;
    final active = switch (l.state) {
      DesktopAccess.activated ||
      DesktopAccess.trialActive ||
      DesktopAccess.offlineValid => true,
      _ => false,
    };
    return evaluate(
      flags: RemoteSyncFlags.read(),
      licenceActive: active,
      licenceFresh: licenceConfirmed(l, now ?? DateTime.now()),
      ownerOn: ownerOn,
      paused: paused,
    );
  }
}
