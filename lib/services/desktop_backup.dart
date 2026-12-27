import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;

import 'access/access_guard.dart';
import 'access/permission_registry.dart';
import 'access/session_manager.dart';
import 'backup_service.dart';

/// Owner opt-in. No credentials or destination are put in the business database.
class DesktopBackup {
  static const _key = 'desktop.encrypted.schedule.v1';
  static const _store = FlutterSecureStorage();
  static final failed = ValueNotifier<bool>(false);
  static Future<void>? _pending;
  static bool restoring = false;

  static bool get authorized =>
      !SessionManager.instance.isLocked &&
      SessionManager.instance.isOwnerSession &&
      AccessGuard.can(PermissionRegistry.backupCreate);

  static Future<Map<String, dynamic>?> _read() async {
    final raw = await _store.read(key: _key);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  static Future<String?> folder() async {
    if (!authorized) return null;
    return (await _read())?['folder'] as String?;
  }

  static Future<void> configure(String parent, String password) async {
    if (!authorized ||
        password.trim().length < 8 ||
        restoring ||
        _pending != null) {
      throw StateError('Backup setup unavailable');
    }
    final directory = await Directory(parent).createTemp('Waraqatak-');
    final id = Random.secure().nextInt(1 << 32).toRadixString(16);
    final config = {'folder': directory.path, 'password': password, 'id': id};
    if (!authorized) throw StateError('Owner session required');
    final raw = jsonEncode(config);
    await _store.write(key: _key, value: raw);
    if (await _store.read(key: _key) != raw)
      throw StateError('Backup setup failed');
    await run(force: true);
  }

  static Future<void> disable() async {
    if (!authorized) throw StateError('Owner session required');
    await _pending;
    await _store.delete(key: _key);
    failed.value = false;
  }

  static Future<void> run({bool force = false}) =>
      _pending ??= _run(force).whenComplete(() => _pending = null);

  /// A running daily job may have captured an earlier database snapshot
  /// or skipped today's backup. Take a fresh snapshot after it completes.
  static Future<void> backupOnExit() async {
    await waitUntilIdle();
    await run(force: true);
  }

  static Future<void> _run(bool force) async {
    if (!authorized || restoring || BackupService.restoreBusy) return;
    try {
      final config = await _read();
      if (config == null) return;
      final now = DateTime.now();
      final today = now.toIso8601String().substring(0, 10);
      if (!force && config['date'] == today) return;
      final folder = Directory(config['folder'] as String);
      final password = config['password'] as String;
      final id = config['id'] as String;
      if (password.trim().length < 8 || !await folder.exists()) {
        throw StateError('Backup destination unavailable');
      }
      if (!authorized || restoring || BackupService.restoreBusy) return;
      final path = p.join(
        folder.path,
        'auto-${id}-${now.microsecondsSinceEpoch}.waraq',
      );
      await BackupService.createLocalBackup(
        targetPath: path,
        password: password,
        scheduled: true,
      );
      config['date'] = today;
      await _store.write(key: _key, value: jsonEncode(config));
      await prune(folder, id, path);
      failed.value = false;
    } catch (_) {
      failed.value = true;
    }
  }

  static Future<void> waitUntilIdle() async => await _pending;

  @visibleForTesting
  static Future<void> prune(
    Directory folder,
    String id,
    String preserve,
  ) async {
    final pattern = RegExp(
      '^auto-${RegExp.escape(id)}-'
      r'\d{16,18}\.waraq$',
    );
    final old = <File>[];
    await for (final item in folder.list(followLinks: false)) {
      if (item is File &&
          item.path != preserve &&
          pattern.hasMatch(p.basename(item.path))) {
        old.add(item);
      }
    }
    old.sort((a, b) => b.path.compareTo(a.path));
    for (final file in old.skip(6)) {
      await file.delete();
    }
  }
}
