import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:waraqatak_sync/waraqatak_sync.dart'
    show packageVersion, protocolVersion, minProtocolVersion, syncSchemaVersion;

import '../core/constants/cloud_config.dart';
import '../database/database_helper.dart';
import 'sync_gate.dart';
import 'sync_service.dart';

/// One sync log event (time, level, error code).
class DiagEvent {
  const DiagEvent(this.at, this.level, this.code);
  final DateTime? at;
  final String level;
  final String code;
}

/// One device of the group, reduced to what support needs.
class DiagDevice {
  const DiagDevice(
    this.id,
    this.platform, {
    this.me = false,
    this.admin = false,
    this.revoked = false,
  });
  final String id;
  final String platform;
  final bool me;
  final bool admin;
  final bool revoked;
}

/// Everything the report may show. The collector only fills these fields,
/// so the report cannot carry anything else: no keys, tokens, licence keys,
/// document contents, customer names, amounts or full ids (redacted by
/// construction, and the builder still shortens and filters every value).
class SyncDiagnosticsInput {
  const SyncDiagnosticsInput({
    required this.appVersion,
    required this.os,
    required this.arch,
    required this.linked,
    required this.block,
    required this.link,
    required this.flags,
    this.lastSync,
    this.error,
    this.firstSync = false,
    this.pendingChanges = 0,
    this.conflicts = 0,
    this.devices = const [],
    this.events = const [],
    this.relayBase,
    this.generatedAt,
  });

  final String appVersion;
  final String os;
  final String arch;
  final bool linked;
  final String block;
  final String link;
  final RemoteSyncFlags flags;
  final DateTime? lastSync;
  final String? error;
  final bool firstSync;
  final int pendingChanges;
  final int conflicts;
  final List<DiagDevice> devices;
  final List<DiagEvent> events;

  /// Relay base URL; only its host is printed.
  final String? relayBase;
  final DateTime? generatedAt;
}

/// First 6 characters of an id; never the whole id.
String shortId(String id) {
  final clean = id.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  // Ids shorter than a real one are hidden completely.
  return clean.length < 16 ? '?' : '${clean.substring(0, 6)}…';
}

/// Error codes are short snake_case constants; anything else is replaced.
String safeCode(String code) {
  final c = code.trim();
  if (RegExp(r'^[a-z][a-z0-9_.]{0,47}$').hasMatch(c)) return c;
  return 'other';
}

/// The version number only (for example 1.6.2+38); anything else dropped.
String safeVersion(String s) =>
    RegExp(r'\d+(\.\d+){1,3}(\+\d+)?').firstMatch(s)?.group(0) ?? '-';

/// OS name and version numbers from an allowlist; free text is dropped.
String safeOs(String s) {
  const words = {
    'windows',
    'Windows',
    'Microsoft',
    'Server',
    'Pro',
    'Home',
    'Enterprise',
    'Education',
    'Build',
    'linux',
    'macos',
    'LTSC',
  };
  final out = <String>[];
  for (final t in s.split(RegExp(r'[\s"(),]+'))) {
    if (words.contains(t) || RegExp(r'^\d+(\.\d+)*$').hasMatch(t)) out.add(t);
  }
  return out.isEmpty ? '-' : out.take(12).join(' ');
}

/// ABI names such as windows_x64 / windows_arm64.
String safeArch(String s) =>
    RegExp(r'^[a-z0-9_]{1,24}$').hasMatch(s) ? s : 'other';

String relayHost(String? base) {
  if (base == null || base.trim().isEmpty) return '-';
  final host = Uri.tryParse(base.trim())?.host ?? '';
  return RegExp(r'^[A-Za-z0-9.\-]{1,253}$').hasMatch(host) ? host : '-';
}

String _time(DateTime? t) => t == null
    ? '-'
    : t.toUtc().toIso8601String().substring(0, 19).replaceFirst('T', ' ');

/// Plain-text report (English labels: it is read by support).
String buildSyncDiagnostics(SyncDiagnosticsInput i) {
  final b = StringBuffer()
    ..writeln('Waraqatak sync diagnostics (redacted)')
    ..writeln('Generated: ${_time(i.generatedAt ?? DateTime.now())} UTC')
    ..writeln()
    ..writeln('App version: ${safeVersion(i.appVersion)}')
    ..writeln('OS: ${safeOs(i.os)}')
    ..writeln('Architecture: ${safeArch(i.arch)}')
    ..writeln('Sync package / contract: $packageVersion')
    ..writeln(
      'Protocol: $protocolVersion (min $minProtocolVersion), data model $syncSchemaVersion',
    )
    ..writeln()
    ..writeln(
      'Flags: sync_enabled=${i.flags.syncEnabled} relay_enabled=${i.flags.relayEnabled} '
      'min_protocol=${i.flags.minProtocol ?? '-'} protocol_ok=${i.flags.protocolOk}',
    )
    ..writeln('Linked: ${i.linked}')
    ..writeln('State: ${safeCode(i.block)} / transport ${safeCode(i.link)}')
    ..writeln('First sync running: ${i.firstSync}')
    ..writeln('Last error: ${i.error == null ? '-' : safeCode(i.error!)}')
    ..writeln('Last successful session: ${_time(i.lastSync)} UTC')
    ..writeln('Relay host: ${relayHost(i.relayBase)}')
    ..writeln()
    ..writeln('Pending changes: ${i.pendingChanges < 0 ? 0 : i.pendingChanges}')
    ..writeln('Conflicts: ${i.conflicts < 0 ? 0 : i.conflicts}')
    ..writeln('Devices: ${i.devices.length}');
  for (final d in i.devices) {
    final flags = [
      if (d.me) 'this',
      if (d.admin) 'admin',
      if (d.revoked) 'removed',
    ];
    b.writeln(
      '  ${shortId(d.id)} ${d.platform == SyncService.platform ? 'pc' : 'other'}${flags.isEmpty ? '' : ' (${flags.join(', ')})'}',
    );
  }
  b
    ..writeln()
    ..writeln(
      'Last ${i.events.length > 50 ? 50 : i.events.length} events (UTC, seconds since the previous):',
    );
  DateTime? prev;
  for (final e in i.events.take(50).toList().reversed) {
    final gap = prev == null || e.at == null
        ? ''
        : ' +${e.at!.difference(prev).inSeconds}s';
    b.writeln('  ${_time(e.at)}$gap ${safeCode(e.level)} ${safeCode(e.code)}');
    prev = e.at ?? prev;
  }
  return b.toString();
}

/// Gathers the report input from the running app (read-only).
Future<SyncDiagnosticsInput> collectSyncDiagnostics(SyncService s) async {
  String version = '-';
  try {
    final p = await PackageInfo.fromPlatform().timeout(const Duration(seconds: 2));
    version = '${p.version}+${p.buildNumber}';
  } catch (_) {
    // Unknown version.
  }
  var pending = 0;
  try {
    final db = await DatabaseHelper.instance.database;
    pending =
        ((await db.rawQuery('SELECT COUNT(*) AS n FROM sync_dirty')).first['n']
                as num)
            .toInt();
  } catch (_) {
    // Not linked yet or no table.
  }
  final devices = <DiagDevice>[];
  try {
    for (final d in await s.devices()) {
      devices.add(
        DiagDevice(
          d.id,
          d.platform,
          me: d.me,
          admin: d.admin,
          revoked: d.revoked,
        ),
      );
    }
  } catch (_) {}
  final events = <DiagEvent>[];
  try {
    for (final r in await s.recentLog()) {
      events.add(
        DiagEvent(
          DateTime.tryParse('${r['at']}'),
          '${r['level']}',
          '${r['code']}',
        ),
      );
    }
  } catch (_) {}
  final st = s.status.value;
  String? relay;
  try {
    relay = AppCloudConfig.apiBaseUrl;
  } catch (_) {}
  return SyncDiagnosticsInput(
    appVersion: version,
    os: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
    arch: Abi.current().toString(),
    linked: st.linked,
    block: st.block.name,
    link: st.link.name,
    flags: RemoteSyncFlags.read(),
    lastSync: st.lastSync,
    error: st.error,
    firstSync: st.firstSync,
    pendingChanges: pending,
    conflicts: st.conflicts,
    devices: devices,
    events: events,
    relayBase: relay,
  );
}
