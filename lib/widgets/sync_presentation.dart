import 'package:flutter/material.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart' show DeviceCaps;

import '../localization/app_localizations.dart';
import '../localization/sync_strings.dart';
import '../sync/sync_gate.dart';
import '../sync/sync_service.dart';
import 'app_status_colors.dart';

enum SyncState {
  setup(Icons.devices_outlined),
  ready(Icons.add_link),
  active(Icons.check_circle_outline),
  syncing(Icons.sync),
  waiting(Icons.schedule),
  attention(Icons.info_outline),
  paused(Icons.pause_circle_outline);

  const SyncState(this.icon);
  final IconData icon;

  Color color(BuildContext context) => switch (this) {
    active => AppStatusColors.fg(context, AppStatus.success),
    attention => AppStatusColors.fg(context, AppStatus.warning),
    ready || syncing => Theme.of(context).colorScheme.primary,
    _ => Theme.of(context).colorScheme.onSurfaceVariant,
  };
}

enum SyncAction {
  setup,
  link,
  sync,
  resume,
  review,
  licence,
  checkLicence,
  health,
  retry,
  report,
  help,
  none,
}

/// A snapshot of what the owner can do now. Only current status and the
/// current roster participate. Historical issues stay in the log.
class SyncPresentation {
  const SyncPresentation(
    this.state,
    this.title,
    this.action, {
    this.detail,
    this.issue,
  });

  final SyncState state;
  final String title;
  final SyncAction action;
  final String? detail;
  final String? issue;

  static const _temporary = {
    'offline',
    'server_unreachable',
    'transport',
    'pc_not_found',
    'server_busy',
    'busy',
    'rate_limited',
    'unavailable',
    'relay_disabled',
    'mobile_data_off',
    'battery_saver',
    'unknown_device',
    'cursor_expired',
    'snapshot_unavailable',
    'snapshot_key_missing',
    'needs_snapshot',
    'relay_gap',
    'flags_missing',
  };

  static bool isTemporary(String code) => _temporary.contains(code);

  static bool canAddPhone(SyncStatus s, List<SyncDevice>? devices) {
    if (!s.admin || !s.linked) {
      return false;
    }
    if (devices == null) {
      return true;
    }
    const caps = DeviceCaps();
    final active = devices.where((d) => !d.revoked);
    // The one Windows seat belongs to this PC.
    return active.where((d) => !d.me).length < caps.maxDevices - 1;
  }

  static SyncPresentation resolve(
    AppLocalizations l,
    SyncStatus s, {
    SyncBlock? setupBlock,
    List<SyncDevice>? devices,
    bool missingSettings = false,
    String? setupError,
  }) {
    if (s.firstSync) {
      return SyncPresentation(
        SyncState.syncing,
        s.needsSnapshot ? l.syncStatusReceiving : l.syncStatusPreparing,
        SyncAction.none,
        detail: s.needsSnapshot ? l.syncImportingNote : l.syncFirstProgress,
      );
    }
    final block = s.linked ? s.block : setupBlock ?? s.block;
    final setup = SyncPresentation(
      SyncState.setup,
      l.syncStatusNotSetUp,
      SyncAction.setup,
    );
    if (s.linked && (s.link == SyncLink.off || block == SyncBlock.ownerOff)) {
      return setup;
    }
    if (block == SyncBlock.serviceOff) {
      return SyncPresentation(
        SyncState.paused,
        l.syncStatusUnavailable,
        missingSettings ? SyncAction.retry : SyncAction.none,
        detail: missingSettings
            ? l.syncErrorText('flags_missing')
            : l.syncBlockText(block),
      );
    }
    if (block == SyncBlock.licenceNeeded ||
        block == SyncBlock.licenceNeedsInternet ||
        block == SyncBlock.updateRequired) {
      return SyncPresentation(
        SyncState.attention,
        l.syncStatusAttention,
        switch (block) {
          SyncBlock.licenceNeeded => SyncAction.licence,
          SyncBlock.licenceNeedsInternet => SyncAction.checkLicence,
          _ => SyncAction.none,
        },
        detail: l.syncBlockText(block),
      );
    }
    // Only an error from the current setup attempt belongs on an unlinked
    // screen. The service can retain an old session error after leaving.
    if (!s.linked && setupError == null) {
      return setup;
    }
    if (block == SyncBlock.paused || s.link == SyncLink.paused) {
      return SyncPresentation(
        SyncState.paused,
        l.syncStatusPaused,
        SyncAction.resume,
        detail: l.syncBlockText(SyncBlock.paused),
      );
    }
    if (s.link == SyncLink.syncing) {
      return SyncPresentation(
        SyncState.syncing,
        l.syncStatusSyncing,
        SyncAction.none,
      );
    }

    final code = s.linked ? s.error : setupError;
    if (code == 'owner_off' || code == 'not_member') {
      return setup;
    }
    if (code == 'sync_disabled' || code == 'paused') {
      return SyncPresentation(
        SyncState.paused,
        code == 'paused' ? l.syncStatusPaused : l.syncStatusUnavailable,
        code == 'paused' ? SyncAction.resume : SyncAction.none,
        issue: code,
      );
    }
    if (code != null &&
        !isTemporary(code) &&
        !(code == 'lan_bind_failed' && s.link == SyncLink.internet)) {
      final action = switch (code) {
        'licence_required' ||
        'licence_invalid' ||
        'licence_not_activated' => SyncAction.licence,
        'hello_required' || 'licence_stale' => SyncAction.checkLicence,
        'paid_mismatch' => SyncAction.health,
        'lan_bind_failed' => SyncAction.help,
        'group_quota' ||
        'too_large' ||
        'restore_pending_edits' || 'verify_failed' ||
        'relay_route_missing' ||
        'not_found' ||
        'licence_legacy_key' ||
        'bad_signature' ||
        'bad_envelope' ||
        'equivocation' ||
        'replica_not_owned' ||
        'wrap_open_failed' => SyncAction.report,
        _ => s.linked ? SyncAction.sync : SyncAction.setup,
      };
      return SyncPresentation(
        SyncState.attention,
        l.syncStatusAttention,
        action,
        issue: code,
      );
    }
    if (!s.linked) {
      return SyncPresentation(
        SyncState.waiting,
        l.syncStatusOffline,
        SyncAction.setup,
        issue: code,
      );
    }
    if (s.needsSnapshot) {
      return SyncPresentation(
        SyncState.waiting,
        l.syncStatusWaitingData,
        SyncAction.sync,
      );
    }
    if (s.conflicts > 0) {
      return SyncPresentation(
        SyncState.attention,
        l.syncStatusReview,
        SyncAction.review,
      );
    }
    if (code != null &&
        isTemporary(code) &&
        !(s.link == SyncLink.local &&
            const {
              'relay_disabled',
              'offline',
              'server_unreachable',
              'transport',
            }.contains(code))) {
      return SyncPresentation(
        SyncState.waiting,
        l.syncStatusOffline,
        code == 'flags_missing' ? SyncAction.retry : SyncAction.sync,
        issue: code,
      );
    }
    if (s.admin &&
        devices != null &&
        !devices.any((d) => !d.me && !d.revoked)) {
      return SyncPresentation(
        SyncState.ready,
        l.syncStatusReady,
        SyncAction.link,
        detail: l.syncNoPhoneYet,
      );
    }
    if (s.link == SyncLink.attention) {
      return SyncPresentation(
        SyncState.attention,
        l.syncStatusAttention,
        SyncAction.sync,
      );
    }
    if (s.link == SyncLink.local || s.link == SyncLink.internet) {
      return SyncPresentation(
        SyncState.active,
        l.syncStatusActive,
        SyncAction.sync,
        issue: code == 'lan_bind_failed' ? code : null,
      );
    }
    return SyncPresentation(
      SyncState.waiting,
      l.syncStatusOffline,
      SyncAction.sync,
      detail: l.syncWaitingPhone,
    );
  }
}
