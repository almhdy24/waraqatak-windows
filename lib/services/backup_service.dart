import 'price_history_service.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart' as fss;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../database/database_helper.dart';
import '../localization/app_localizations.dart';
import '../widgets/backup_password_dialog.dart';
import 'access/access_guard.dart';
import 'access/permission_registry.dart';
import 'accounting/journal_backfill_service.dart';
import 'analytics/analytics_service.dart';
import 'backup_encryption_service.dart';
import 'business_logo_draft.dart';
import 'image_storage_service.dart';
import 'digital_seal_storage_service.dart';

export 'backup_encryption_service.dart'
    show
        BackupException,
        BackupEncryptionException,
        BackupKeyPersistenceException,
        BackupDecryptionException,
        BackupUnsupportedVersionException,
        BackupCorruptedFileException,
        BackupEncryptionVerificationException,
        BackupInvalidFormatException,
        BackupIntegrityException;

class RestoreProtectionException extends BackupException {
  const RestoreProtectionException({
    this.busy = false,
    this.recovery = false,
    this.unconfirmed = false,
    this.disconnecting = false,
  })
      : super('restore_protection');
  final bool busy;
  final bool recovery;
  final bool unconfirmed;
  final bool disconnecting;

  String localized(AppLocalizations l) {
    if (disconnecting) return l.restoreFinishDisconnect;
    if (unconfirmed) return l.restoreUnconfirmed;
    if (recovery) return l.restoreRecoveryRequired;
    return busy ? l.restoreSyncBusy : l.restoreProtectionFailed;
  }
}

class BackupService {
  static const String backupExtension = 'waraq';
  static const int currentBackupVersion = 6;
  static const String appId = 'warqatek';
  static const String settingLastBackupAt = 'last_backup_timestamp';

  static const Set<String> _sensitiveSettingsKeys = {
    'multi_user_enabled',
    'auto_lock_minutes',
    'workspace_id',
    'kdf_calibrated_iterations',
    'owner_recovery_code_hash',
    'owner_recovery_code_salt',
    'owner_recovery_code_iterations',
    'owner_recovery_locked_until',
    'owner_recovery_failed_attempts',
    'owner_recovery_code_unacknowledged',
    'owner_recovery_hash',
    'owner_recovery_salt',
    'last_active_user_id',
  };

  @visibleForTesting
  static Future<String> Function()? safetyBackupOverride;

  static const String _safetyBackupStorageKey = 'warqatek_safety_backup_key';
  static const fss.FlutterSecureStorage _secureStorage =
      fss.FlutterSecureStorage();

  static String? _cachedSafetyKey;
  static bool _isRestoreInProgress = false;
  static bool get restoreBusy => _isRestoreInProgress;

  @visibleForTesting
  static String? safetyKeyOverride;

  @visibleForTesting
  static fss.FlutterSecureStorage? secureStorageOverride;

  @visibleForTesting
  static void resetSafetyKeyCacheForTesting() {
    _cachedSafetyKey = null;
    safetyKeyOverride = null;
    secureStorageOverride = null;
    _isRestoreInProgress = false;
  }

  /// Retrieves or generates an authoritative AES-256 key for internal restore safety backups.
  /// The key is stored in platform secure storage (Android Keystore / iOS Keychain).
  ///
  /// FAILS CLOSED: Never creates or returns an ephemeral key if secure storage persistence
  /// fails or cannot be verified. All reads and writes are verified via read-back.
  ///
  /// If [forceStorageVerification] is true (e.g. before creating a new safety backup),
  /// any existing [_cachedSafetyKey] is verified against durable secure storage to ensure
  /// the key has not been invalidated or removed mid-session.
  static Future<String> getSafetyKey({
    bool forceStorageVerification = false,
  }) async {
    if (safetyKeyOverride != null) return safetyKeyOverride!;

    final storage = secureStorageOverride ?? _secureStorage;

    if (_cachedSafetyKey != null) {
      if (!forceStorageVerification) {
        return _cachedSafetyKey!;
      }
      // Verify cached key is still durably present and intact in secure storage
      final String? stored;
      try {
        stored = await storage.read(key: _safetyBackupStorageKey);
      } catch (e) {
        _cachedSafetyKey = null;
        throw BackupKeyPersistenceException(
          'Failed to access secure storage to verify safety backup key: $e',
        );
      }
      if (stored == null) {
        _cachedSafetyKey = null;
        throw const BackupKeyPersistenceException(
          'Safety backup key in secure storage was removed or invalidated',
        );
      }
      if (stored != _cachedSafetyKey) {
        _cachedSafetyKey = null;
        throw const BackupKeyPersistenceException(
          'Safety backup key in secure storage does not match cached key',
        );
      }
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(stored)) {
        _cachedSafetyKey = null;
        throw const BackupKeyPersistenceException(
          'Existing safety backup key in secure storage is malformed',
        );
      }
      return _cachedSafetyKey!;
    }

    // 1. Read existing key from durable secure storage
    final String? stored;
    try {
      stored = await storage.read(key: _safetyBackupStorageKey);
    } catch (e) {
      throw BackupKeyPersistenceException(
        'Failed to access secure storage for safety backup key: $e',
      );
    }

    // 2. If an existing key is present, validate its format
    if (stored != null) {
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(stored)) {
        throw const BackupKeyPersistenceException(
          'Existing safety backup key in secure storage is malformed',
        );
      }
      _cachedSafetyKey = stored;
      return stored;
    }

    // 3. Generate new 256-bit cryptographically secure key (64 hex characters)
    final rand = math.Random.secure();
    final bytes = List<int>.generate(32, (_) => rand.nextInt(256));
    final newKey = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    // 4. Persist to secure storage
    try {
      await storage.write(key: _safetyBackupStorageKey, value: newKey);
    } catch (e) {
      throw BackupKeyPersistenceException(
        'Failed to persist safety backup key to secure storage: $e',
      );
    }

    // 5. Read back and verify exact persistence before caching or using
    final String? readBack;
    try {
      readBack = await storage.read(key: _safetyBackupStorageKey);
    } catch (e) {
      throw BackupKeyPersistenceException(
        'Failed to read back safety backup key from secure storage: $e',
      );
    }

    if (readBack != newKey) {
      throw const BackupKeyPersistenceException(
        'Safety backup key persistence verification failed (read-back mismatch)',
      );
    }

    _cachedSafetyKey = newKey;
    return newKey;
  }

  @visibleForTesting
  static Directory Function()? backupDirectoryOverride;
  @visibleForTesting
  static Future<String> Function()? buildBackupJsonOverride;
  @visibleForTesting
  static Future<void> Function(File temp, File target)? onBeforeLocalPromotion;

  @visibleForTesting
  static Future<void> Function(File tempFile, File targetFile)?
  onBeforePromotion;

  /// Hook triggered after restoring a legacy backup that lacks persisted journal entries.
  /// Typically invokes the backfill process in P4.
  static Future<void> Function()? onLegacyBackupRestored;

  // Sync owns the engine. The restore owns the SQLite transaction.
  static Future<void> Function()? beforeRestoreHook;
  static Future<void Function()> Function(Transaction, bool disconnect)? stageRestoreHook;
  static Future<void> Function()? afterRestoreHook;

  static Future<bool> _linked(DatabaseExecutor db) async {
    final tables = await db.rawQuery(
      "SELECT 1 FROM sqlite_master WHERE type='table' AND name='sync_state'",
    );
    if (tables.isEmpty) return false;
    return (await db.rawQuery(
      "SELECT 1 FROM sync_state WHERE key IN ('group', 'replica') AND value IS NOT NULL LIMIT 1",
    )).isNotEmpty;
  }

  static Future<void> _checkIntegrity(DatabaseExecutor db) async {
    final result = await db.rawQuery('PRAGMA integrity_check');
    if (result.length != 1 || result.single.values.first.toString().toLowerCase() != 'ok') {
      throw const BackupIntegrityException('Database integrity check failed');
    }
  }

  static Future<void> _requireSealed(DatabaseExecutor db) async {
    final pending = await db.rawQuery(
      'SELECT 1 FROM sync_dirty UNION ALL '
      'SELECT 1 FROM sync_ops WHERE batch_seq IS NULL LIMIT 1',
    );
    if (pending.isNotEmpty) throw const RestoreProtectionException();
  }

  // The sync engine can only replay rows represented in its local history.
  // Abort a linked restore if a financial record would disappear on replay.
  static Future<Set<String>> _financialIds(Transaction txn) async {
    final ids = <String>{};
    for (final table in const [
      'documents', 'document_payments', 'manual_journal_entries',
      'employee_payments', 'cheques', 'order_documents',
    ]) {
      for (final row in await txn.rawQuery('SELECT sync_id FROM $table')) {
        final id = row['sync_id'];
        if (id is! String || id.isEmpty) throw const RestoreProtectionException();
        ids.add('$table/$id');
      }
    }
    return ids;
  }

  static int _safetyBackupSequence = 0;

  static const List<String> _requiredTables = [
    'businesses',
    'contacts',
    'products',
    'documents',
    'document_items',
    'document_counters',
  ];

  static Future<Directory> _getBackupDirectory() async {
    if (backupDirectoryOverride != null) {
      return backupDirectoryOverride!();
    }
    try {
      return await getApplicationSupportDirectory();
    } catch (_) {
      try {
        final db = await DatabaseHelper.instance.database;
        if (db.path.isNotEmpty && db.path != ':memory:') {
          return File(db.path).parent;
        }
      } catch (_) {}
      return Directory.systemTemp;
    }
  }

  // ============================================================
  // SHARE BACKUP
  // ============================================================

  static Future<void> createBackup({String? password}) async {
    await createBackupUserChosen(password: password);
  }

  /// Alias for [createBackup] to share backup files.
  static Future<void> shareBackup({String? password}) =>
      createBackup(password: password);

  // ============================================================
  // SAVE LOCAL BACKUP (App Documents Directory)
  // ============================================================

  static Future<String> createLocalBackup({
    String? password,
    String? targetPath,
    bool scheduled = false,
  }) async {
    AccessGuard.require(PermissionRegistry.backupCreate);
    if (scheduled && (password == null || password.isEmpty || targetPath == null)) {
      throw StateError('Scheduled backups require encryption and a destination');
    }
    final jsonStr = buildBackupJsonOverride != null
        ? await buildBackupJsonOverride!()
        : await _buildBackupJson();

    final File targetFile;
    if (targetPath != null) {
      targetFile = File(targetPath);
    } else {
      final fileName =
          'warqatek_backup_${DateTime.now().millisecondsSinceEpoch}.$backupExtension';
      final directory = await _getBackupDirectory();
      targetFile = File('${directory.path}/$fileName');
    }

    // Concurrent exports must never verify or promote each other's bytes.
    final suffix = math.Random.secure().nextInt(1 << 32);
    final tempFile = File('${targetFile.path}.$suffix.tmp');

    try {
      if (password != null && password.isNotEmpty) {
        final encryptedBytes = await BackupEncryptionService.encryptJson(
          jsonStr: jsonStr,
          password: password,
        );
        await tempFile.writeAsBytes(encryptedBytes, flush: true);

        // Check the payload and authentication tag, not just the header.
        final readBackBytes = await tempFile.readAsBytes();
        if (!BackupEncryptionService.isEncrypted(readBackBytes) ||
            !listEquals(readBackBytes, encryptedBytes)) {
          throw const FormatException('Encrypted backup verification failed');
        }
      } else {
        await tempFile.writeAsString(jsonStr, encoding: utf8, flush: true);

        // Verify non-empty and parsable header/JSON
        final readBackBytes = await tempFile.readAsBytes();
        if (readBackBytes.isEmpty) {
          throw const FileSystemException('Created backup is empty');
        }
        final decoded = jsonDecode(utf8.decode(readBackBytes));
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException(
            'Created backup has invalid JSON structure',
          );
        }
        _validateBackup(decoded);
      }

      if (onBeforeLocalPromotion != null) {
        await onBeforeLocalPromotion!(tempFile, targetFile);
      }

      await tempFile.rename(targetFile.path);
      if (!scheduled) await pruneLocalBackups(preservePath: targetFile.path);
      await recordBackupSuccess();
      try {
        AnalyticsService.instance.track(AnalyticsEvent.backupCreated, {
          'destination': 'local',
          'encrypted': password != null && password.isNotEmpty,
        });
      } catch (_) {}
      return targetFile.path;
    } catch (e) {
      try {
        if (tempFile.existsSync()) {
          await tempFile.delete();
        }
      } catch (_) {}
      rethrow;
    }
  }

  // ============================================================
  // PRE-RESTORE SAFETY BACKUP
  // ============================================================

  /// Creates and validates an automatic safety backup of the current database.
  ///
  /// Safeguards against data loss and partial writes:
  /// 1. A unique filename candidate is determined with timestamp, monotonic
  ///    in-process sequence counter, and loop existence checks to prevent
  ///    in-process same-millisecond collisions.
  /// 2. The backup is written to a uniquely named temporary staging file in the
  ///    same directory and flushed to disk.
  /// 3. The staging file is read back and validated for structural integrity.
  /// 4. The destination path is checked via [File.existsSync] immediately before
  ///    promotion. If it exists, promotion is refused, an exception is thrown,
  ///    the temporary staging file is deleted, and the existing backup is preserved.
  /// 5. The staging file is promoted via [File.rename].
  ///
  /// Platform limitation notice:
  /// Standard `dart:io` does not expose atomic non-replacing rename flags
  /// (e.g. Linux `renameat2(..., RENAME_NOREPLACE)`). On POSIX platforms,
  /// [File.rename] replaces the destination if it exists at the moment of the
  /// syscall. While the monotonic counter, timestamp, and pre-promotion existence
  /// check prevent collisions in all standard single-process operations, a theoretical
  /// cross-process race (TOCTOU) between `existsSync()` and `rename()` cannot be
  /// strictly guaranteed against overwrite at the OS level without native bindings.
  /// If promotion fails for any reason, restore is aborted before active data mutation.
  ///
  /// Throws an exception if creation, writing, validation, or promotion fails,
  /// ensuring that restore does not proceed on an unsafe state.
  static Future<String> createSafetyBackup() async {
    if (safetyBackupOverride != null) {
      return await safetyBackupOverride!();
    }

    final jsonStr = await _buildBackupJson();
    final directory = await _getBackupDirectory();

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final seq = ++_safetyBackupSequence;

    var candidateName =
        'warqatek_safety_pre_restore_${timestamp}_$seq.$backupExtension';
    var targetFile = File('${directory.path}/$candidateName');
    int collisionCounter = 0;
    while (targetFile.existsSync()) {
      collisionCounter++;
      candidateName =
          'warqatek_safety_pre_restore_${timestamp}_${seq}_$collisionCounter.$backupExtension';
      targetFile = File('${directory.path}/$candidateName');
    }

    final tempName =
        '.$candidateName.${DateTime.now().microsecondsSinceEpoch}_$seq.tmp';
    final tempFile = File('${directory.path}/$tempName');

    try {
      final key = await getSafetyKey(forceStorageVerification: true);
      final encryptedBytes = await BackupEncryptionService.encryptJson(
        jsonStr: jsonStr,
        password: key,
        iterations: BackupEncryptionService.minIterations,
      );
      await tempFile.writeAsBytes(encryptedBytes, flush: true);

      // Validate the safety backup immediately from disk
      final readBackBytes = await tempFile.readAsBytes();
      if (readBackBytes.isEmpty) {
        throw const FileSystemException('Created safety backup is empty');
      }
      if (!BackupEncryptionService.isEncrypted(readBackBytes)) {
        throw const FormatException(
          'Created safety backup missing encryption header',
        );
      }
      final decryptedJson = await BackupEncryptionService.decryptJson(
        encryptedBytes: readBackBytes,
        password: key,
      );
      final decoded = jsonDecode(decryptedJson);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Created safety backup has invalid format');
      }
      _validateBackup(decoded);

      if (onBeforePromotion != null) {
        await onBeforePromotion!(tempFile, targetFile);
      }

      // Safely promote to final name: refuse to overwrite an existing backup
      if (targetFile.existsSync()) {
        throw FileSystemException(
          'Target safety backup already exists, will not overwrite',
          targetFile.path,
        );
      }
      await tempFile.rename(targetFile.path);

      return targetFile.path;
    } finally {
      try {
        if (tempFile.existsSync()) {
          await tempFile.delete();
        }
      } catch (_) {
        // Best-effort cleanup of temporary file
      }
    }
  }

  // ============================================================
  // SAFETY BACKUP RETENTION / PRUNING
  // ============================================================

  /// Prunes old safety backups in application documents directory:
  /// - Deletes safety backups (`warqatek_safety_pre_restore_*`) older than 30 days.
  /// - Retains at most the 3 most recent safety backups.
  /// - NEVER deletes [preservePath] (the safety backup just created).
  /// - NEVER deletes or touches user-chosen backups (`warqatek_backup_*`).
  /// - Suppresses all errors internally so pruning failure never fails restore or repair.
  static Future<void> pruneSafetyBackups({String? preservePath}) async {
    try {
      final directory = await _getBackupDirectory();
      if (!await directory.exists()) return;

      final db = await DatabaseHelper.instance.database;
      final protected = <String?>{preservePath};
      bool isProtected(String path) =>
          protected.any((saved) => saved != null && p.equals(saved, path));
      if (await _linked(db)) {
        for (final row in await db.rawQuery(
          "SELECT value FROM sync_state WHERE key IN ('app_safety_backup', 'app_restore_backup')",
        )) {
          protected.add(row['value'] as String?);
        }
      }
      final entities = await directory.list().toList();
      final safetyFiles = <File>[];
      final now = DateTime.now();
      const maxAge = Duration(days: 30);

      for (final entity in entities) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : '';

        // Strict match on safety backups only
        final isSafety =
            name.startsWith('warqatek_safety_pre_restore_') &&
            name.endsWith('.$backupExtension');
        if (!isSafety) continue;

        // Never touch the freshly created safety backup
        if (isProtected(entity.path)) continue;

        safetyFiles.add(entity);
      }

      // Read modification times and sort newest first
      final filesWithTime = <({File file, DateTime mtime})>[];
      for (final file in safetyFiles) {
        try {
          final mtime = await file.lastModified();
          filesWithTime.add((file: file, mtime: mtime));
        } catch (_) {
          filesWithTime.add((
            file: file,
            mtime: DateTime.fromMillisecondsSinceEpoch(0),
          ));
        }
      }
      filesWithTime.sort((a, b) => b.mtime.compareTo(a.mtime));

      // Collect files to delete:
      // 1. Any file older than 30 days
      // 2. Any file beyond the 3 most recent
      final toDelete = <File>[];
      final kept = <File>[];

      for (final item in filesWithTime) {
        final age = now.difference(item.mtime);
        if (age > maxAge) {
          toDelete.add(item.file);
        } else if (kept.length < 3) {
          kept.add(item.file);
        } else {
          toDelete.add(item.file);
        }
      }

      for (final file in toDelete) {
        try {
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {
          // Best-effort cleanup; never throw
        }
      }

      // Safe cleanup of app-owned legacy plaintext safety backups created by previous versions
      for (final file in kept) {
        if (isProtected(file.path)) continue;
        try {
          if (await file.exists()) {
            final headerBytes = await file.openRead(0, 16).first;
            if (!BackupEncryptionService.isEncrypted(headerBytes)) {
              await file.delete();
            }
          }
        } catch (_) {}
      }
    } catch (_) {
      // Pruning failure must never fail restore or repair
    }
  }

  // ============================================================
  // TEMPORARY BACKUP CLEANUP
  // ============================================================

  /// Cleans up stale app-owned temporary backup files from the cache directory
  /// and temporary staging files from the documents directory.
  ///
  /// Safeguards:
  /// - Age-based check: only deletes files older than [maxAge] (default: 1 hour).
  /// - Strict ownership check: only matches app-owned patterns (`warqatek_share_*`,
  ///   `drive_restore_*`, `*.tmp`, `.*.tmp`, `warqatek_safety_pre_restore_*.tmp`).
  /// - NEVER touches user-chosen backups (`warqatek_backup_*`).
  /// - NEVER deletes [activeSafetyPath] (the safety backup for an active restore/rollback).
  /// - NEVER touches unrelated cache or document files.
  static Future<void> cleanupTemporaryBackups({
    Duration maxAge = const Duration(hours: 1),
    String? activeSafetyPath,
    Directory? tempDirOverride,
    Directory? backupDirOverride,
  }) async {
    final now = DateTime.now();

    // 1. Clean stale temporary share/restore files from cache/temporary directory
    try {
      final tempDir = tempDirOverride ?? await getTemporaryDirectory();
      if (await tempDir.exists()) {
        final entities = await tempDir.list().toList();
        for (final entity in entities) {
          if (entity is! File) continue;
          final name = entity.uri.pathSegments.isNotEmpty
              ? entity.uri.pathSegments.last
              : '';

          final isAppTemp =
              name.startsWith('warqatek_share_') ||
              name.startsWith('drive_restore_') ||
              (name.startsWith('warqatek_') && name.endsWith('.tmp')) ||
              (name.startsWith('.') &&
                  name.contains('warqatek_') &&
                  name.endsWith('.tmp'));
          if (!isAppTemp) continue;

          if (activeSafetyPath != null && p.equals(entity.path, activeSafetyPath)) {
            continue;
          }

          try {
            final mtime = await entity.lastModified();
            if (now.difference(mtime) >= maxAge) {
              await entity.delete();
            }
          } catch (_) {}
        }
      }
    } catch (_) {}

    // 2. Clean stale temporary staging files from documents backup directory
    try {
      final docDir = backupDirOverride ?? await _getBackupDirectory();
      if (await docDir.exists()) {
        final entities = await docDir.list().toList();
        for (final entity in entities) {
          if (entity is! File) continue;
          final name = entity.uri.pathSegments.isNotEmpty
              ? entity.uri.pathSegments.last
              : '';

          final isStagingTmp =
              (name.startsWith('warqatek_') && name.endsWith('.tmp')) ||
              (name.startsWith('.') &&
                  name.contains('warqatek_') &&
                  name.endsWith('.tmp'));
          if (!isStagingTmp) continue;

          if (activeSafetyPath != null && p.equals(entity.path, activeSafetyPath)) {
            continue;
          }

          try {
            final mtime = await entity.lastModified();
            if (now.difference(mtime) >= maxAge) {
              await entity.delete();
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// Prunes old user-created local backups, keeping at most the newest 7.
  static Future<void> pruneLocalBackups({String? preservePath}) async {
    try {
      final directory = await _getBackupDirectory();
      if (!await directory.exists()) return;

      final entities = await directory.list().toList();
      final backupFiles = <File>[];

      for (final entity in entities) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isNotEmpty
            ? entity.uri.pathSegments.last
            : '';

        final isUserBackup =
            name.startsWith('warqatek_backup_') &&
            name.endsWith('.$backupExtension');
        if (!isUserBackup) continue;

        if (preservePath != null && p.equals(entity.path, preservePath)) continue;

        backupFiles.add(entity);
      }

      final filesWithTime = <({File file, DateTime mtime})>[];
      for (final file in backupFiles) {
        try {
          final mtime = await file.lastModified();
          filesWithTime.add((file: file, mtime: mtime));
        } catch (_) {
          filesWithTime.add((
            file: file,
            mtime: DateTime.fromMillisecondsSinceEpoch(0),
          ));
        }
      }
      filesWithTime.sort((a, b) => b.mtime.compareTo(a.mtime));

      for (final item in filesWithTime.skip(7)) {
        try {
          if (await item.file.exists()) {
            await item.file.delete();
          }
        } catch (_) {}
      }
    } catch (_) {
      // Best-effort pruning; never throw
    }
  }

  /// Records the timestamp of a successful backup creation in settings and preferences.
  static Future<void> recordBackupSuccess() async {
    final nowIso = DateTime.now().toIso8601String();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(settingLastBackupAt, nowIso);
    } catch (e) {
      debugPrint('[Waraqatak] last-backup prefs write failed: $e');
    }
    try {
      final db = await DatabaseHelper.instance.database;
      await db.insert('app_settings', {
        'key': settingLastBackupAt,
        'value': nowIso,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (e) {
      debugPrint('[Waraqatak] last-backup db write failed: $e');
    }
  }

  /// Returns the DateTime of the latest successful backup, if any.
  static Future<DateTime?> getLastBackupTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final prefVal = prefs.getString(settingLastBackupAt);
      if (prefVal != null && prefVal.isNotEmpty) {
        return DateTime.tryParse(prefVal);
      }
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query(
        'app_settings',
        where: 'key = ?',
        whereArgs: [settingLastBackupAt],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final val = rows.first['value']?.toString();
        if (val != null && val.isNotEmpty) {
          return DateTime.tryParse(val);
        }
      }
    } catch (_) {}
    return null;
  }

  // ============================================================
  // SAVE BACKUP VIA SYSTEM SAVE DIALOG (bytes-based)
  // ============================================================

  static bool _exportBusy = false;
  static bool get exportBusy => _exportBusy;

  static Future<bool> createBackupUserChosen({
    String? dialogTitle,
    String? password,
    bool Function()? isCancelled,
  }) async {
    if (_exportBusy) return false;
    _exportBusy = true;
    try {
      return await _exportBackup(
        dialogTitle: dialogTitle,
        password: password,
        isCancelled: isCancelled,
      );
    } finally {
      _exportBusy = false;
    }
  }

  static Future<bool> _exportBackup({
    String? dialogTitle,
    String? password,
    bool Function()? isCancelled,
  }) async {
    AccessGuard.require(PermissionRegistry.backupCreate);
    final jsonStr = await _buildBackupJson();
    if (isCancelled != null && isCancelled()) return false;
    final fileName =
        'warqatek_backup_${DateTime.now().millisecondsSinceEpoch}.$backupExtension';

    Uint8List bytes;
    if (password != null && password.isNotEmpty) {
      bytes = await BackupEncryptionService.encryptJson(
        jsonStr: jsonStr,
        password: password,
      );
      if (isCancelled != null && isCancelled()) return false;
    } else {
      bytes = Uint8List.fromList(utf8.encode(jsonStr));
    }

    final uri = await FilePicker.saveFile(
      dialogTitle: dialogTitle,
      fileName: fileName,
      bytes: bytes,
      type: FileType.any,
    );

    if (uri == null) return false;
    if (uri.scheme == 'file') {
      final file = File.fromUri(uri);
      var offset = 0;
      await for (final chunk in file.openRead()) {
        final end = offset + chunk.length;
        if (end > bytes.length ||
            !listEquals(chunk, Uint8List.sublistView(bytes, offset, end))) {
          throw const FileSystemException('Backup verification failed');
        }
        offset = end;
      }
      if (offset != bytes.length) {
        throw const FileSystemException('Backup write incomplete');
      }
    }
    await recordBackupSuccess();
    try {
      AnalyticsService.instance.track(AnalyticsEvent.backupCreated, {
        'destination': 'user_chosen',
        'encrypted': password != null && password.isNotEmpty,
      });
    } catch (_) {}
    return true;
  }

  // ============================================================
  // RESTORE BACKUP (content-based validation, not extension)
  // ============================================================

  static Future<bool> restoreBackup({
    BuildContext? context,
    String? droppedPath,
    String? password,
    Future<String?> Function(List<int> bytes)? passwordPrompt,
  }) async {
    AccessGuard.require(PermissionRegistry.backupRestore);
    final Uint8List bytes;
    if (droppedPath != null) {
      if (!droppedPath.toLowerCase().endsWith('.waraq') || !p.isAbsolute(droppedPath)) return false;
      bytes = await File(droppedPath).readAsBytes();
    } else {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null) return false;
      bytes = await file.readAsBytes();
    }
    if (bytes.isEmpty) {
      throw const BackupCorruptedFileException('Empty backup file');
    }

    String jsonStr;
    if (BackupEncryptionService.isEncrypted(bytes)) {
      if (password != null && password.isNotEmpty) {
        jsonStr = await BackupEncryptionService.decryptJson(
          encryptedBytes: bytes,
          password: password,
        );
      } else if (passwordPrompt != null) {
        final result = await passwordPrompt(bytes);
        if (result == null) return false;
        jsonStr = result;
      } else if (context != null && context.mounted) {
        final result = await BackupPasswordPromptDialog.show(
          context,
          encryptedBytes: bytes,
        );
        if (result == null) return false;
        jsonStr = result;
      } else {
        throw const BackupDecryptionException(
          'Password is required for encrypted backup',
        );
      }
    } else {
      jsonStr = utf8.decode(bytes);
    }

    Map<String, dynamic> jsonMap;
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! Map<String, dynamic>) {
        throw const BackupInvalidFormatException('Invalid backup format');
      }
      jsonMap = decoded;
    } catch (e) {
      if (e is BackupException) rethrow;
      try {
        AnalyticsService.instance.track(AnalyticsEvent.backupRestored, {
          'ok': false,
        });
        AnalyticsService.instance.track(AnalyticsEvent.errorCaught, {
          'area': 'restore',
          'kind': 'format',
        });
      } catch (_) {}
      throw const BackupInvalidFormatException('Invalid backup file');
    }

    if (context != null && context.mounted) {
      return await BackupProgressDialog.show(
        context,
        title: AppLocalizations.of(context).backupRestore,
        message: AppLocalizations.of(context).backupDecrypting,
        operation: (isCancelled) => restoreFromJsonMap(jsonMap),
      );
    }

    return restoreFromJsonMap(jsonMap);
  }

  /// Restores database content from parsed backup JSON.
  /// Used by [restoreBackup], [GoogleDriveBackupService], and tests.
  static Future<bool> restoreFromJsonMap(
    Map<String, dynamic> jsonMap, {
    bool createSafetyBackup = true,
    // Kept for callers of the old API. External callers cannot bypass
    // protection by requesting an internal rollback.
    @Deprecated('Rollback is managed internally') bool isRollback = false,
    Future<void> Function()? disconnectAfterRestore,
    Future<bool> Function(Transaction)? deliveryConfirmed,
  }) async {
    AccessGuard.require(PermissionRegistry.backupRestore);
    final logo = _validateBackup(jsonMap);
    if (_isRestoreInProgress || JournalBackfillService.isRunning) {
      throw const RestoreProtectionException(busy: true);
    }
    _isRestoreInProgress = true;
    var linked = false;
    try {
      final db = await DatabaseHelper.instance.database;
      linked = await _linked(db);
      if (!linked && disconnectAfterRestore != null) {
        throw const RestoreProtectionException();
      }
      if (linked && (beforeRestoreHook == null || stageRestoreHook == null)) {
        throw const RestoreProtectionException();
      }
      try {
        await beforeRestoreHook?.call();
        if (linked) await _requireSealed(db);
      } on RestoreProtectionException {
        rethrow;
      } catch (_) {
        throw const RestoreProtectionException();
      }
      await _replaceData(
        jsonMap,
        logo: logo,
        linked: linked,
        createSafetyBackup: linked || createSafetyBackup,
        disconnect: disconnectAfterRestore != null,
        deliveryConfirmed: deliveryConfirmed,
      );
      // A user-requested return to the pre-link copy must not leave the
      // group until the replacement and its safety backup have succeeded.
      if (linked && disconnectAfterRestore != null) {
        try {
          await disconnectAfterRestore();
        } catch (_) {
          throw const RestoreProtectionException(recovery: true, disconnecting: true);
        }
      }
    } finally {
      _isRestoreInProgress = false;
    }
    if (linked && disconnectAfterRestore == null) await afterRestoreHook?.call();
    return true;
  }

  // Only this private path may reuse the restore lock for a safety rollback.
  static Future<void> _replaceData(
    Map<String, dynamic> jsonMap, {
    required bool linked,
    required bool createSafetyBackup,
    required String? logo,
    bool disconnect = false,
    Future<bool> Function(Transaction)? deliveryConfirmed,
    bool rollback = false,
  }) async {
    String? safetyPath;
    var committed = false;
    try {
      if (createSafetyBackup) {
        try {
          safetyPath = await BackupService.createSafetyBackup();
        } catch (_) {
          if (linked) throw const RestoreProtectionException();
          rethrow;
        }
        await DatabaseHelper.instance.logAuditEvent(
          'pre_restore_safety_backup_created',
          details: 'path=$safetyPath',
        );
      }

      final data = jsonMap['data'] as Map<String, dynamic>;
      final db = await DatabaseHelper.instance.database;
      final isLegacy =
          !data.containsKey('journal_entries') ||
          data['journal_entries'] == null ||
          (data['journal_entries'] as List).isEmpty;
      if (isLegacy && data['journal_lines'] is List && (data['journal_lines'] as List).isNotEmpty) {
        throw const BackupIntegrityException('Journal lines without entries');
      }
      void Function()? publishReplica;
      await db.transaction((txn) async {
        Set<String>? originalIds;
        final stillLinked = await _linked(txn);
        if (linked != stillLinked) {
          throw const RestoreProtectionException();
        }
        if (linked) {
          // Catch edits made while the encrypted safety file was being
          // written. A rejected transaction must never replay a stale file.
          await _requireSealed(txn);
          // Leaving erases even sealed batches. Require positive evidence
          // from a second device under the same lock as the replacement.
          if (disconnect && (deliveryConfirmed == null || !await deliveryConfirmed(txn))) {
            throw const RestoreProtectionException(unconfirmed: true);
          }
          if (!disconnect && !rollback) originalIds = await _financialIds(txn);
          if (await txn.rawUpdate('UPDATE sync_context SET applying = 1 WHERE id = 1') != 1) {
            throw const RestoreProtectionException();
          }
        }
        Future<Set<String>> getTableCols(String table) async {
          final info = await txn.rawQuery('PRAGMA table_info($table)');
          return info.map((c) => c['name'] as String).toSet();
        }

        Future<bool> tableExists(String table) async {
          final tables = await txn.rawQuery(
            "SELECT name FROM sqlite_master WHERE type='table' AND name = ?",
            [table],
          );
          return tables.isNotEmpty;
        }

        Map<String, dynamic> sanitizeRow(
          Map<String, dynamic> row,
          Set<String> cols,
        ) => Map.fromEntries(row.entries.where((e) => cols.contains(e.key)));

        // S2-R5: rows inserted below get recorded_at = now from the insert
        // trigger when the backup has none; cleared again after the restore
        // (by id, S3-03) so restored history never looks recorded inside an
        // open shift.
        if (await tableExists('journal_lines')) {
          await txn.delete('journal_lines');
        }
        if (await tableExists('journal_entries')) {
          await txn.delete('journal_entries');
        }
        if (await tableExists('accounts')) {
          await txn.delete('accounts');
        }
        List<Map<String, dynamic>> savedAccessSettings = [];
        if (await tableExists('app_settings')) {
          savedAccessSettings = await txn.query(
            'app_settings',
            where:
                "key IN (${_sensitiveSettingsKeys.map((k) => "'$k'").join(',')})",
          );
          await txn.delete('app_settings');
        }
        if (await tableExists('exchange_rates')) {
          await txn.delete('exchange_rates');
        }
        if (await tableExists('document_seal_snapshot_assets')) {
          await txn.delete('document_seal_snapshot_assets');
        }
        if (await tableExists('document_seal_snapshots')) {
          await txn.delete('document_seal_snapshots');
        }
        if (await tableExists('business_seal_configs')) {
          await txn.delete('business_seal_configs');
        }
        if (await tableExists('digital_assets')) {
          await txn.delete('digital_assets');
        }
        await txn.delete('document_payments');
        await txn.delete('document_items');
        await txn.delete('stocktake_items');
        await txn.delete('stocktake_sessions');
        await txn.delete('stock_movements');
        await txn.delete('documents');
        await txn.delete('contacts');
        await txn.delete('product_units');
        await txn.delete('products');
        await txn.delete('businesses');
        await txn.delete('document_counters');

        final businessCols = await getTableCols('businesses');
        final contactCols = await getTableCols('contacts');
        final productCols = await getTableCols('products');
        final docCols = await getTableCols('documents');
        final itemCols = await getTableCols('document_items');
        final counterCols = await getTableCols('document_counters');

        for (final row in _convertRows(data['businesses'])) {
          // A backup can supply image bytes, never a local filesystem path.
          final business = sanitizeRow(row, businessCols)..remove('logo_path');
          await txn.insert('businesses', business);
        }
        for (final row in _convertRows(data['contacts'])) {
          await txn.insert('contacts', sanitizeRow(row, contactCols));
        }
        for (final row in _convertRows(data['products'])) {
          final productRow = Map<String, dynamic>.from(row)
            ..remove('image_path');
          await txn.insert('products', sanitizeRow(productRow, productCols));
        }
        if (data.containsKey('product_units') &&
            data['product_units'] is List) {
          final puCols = await getTableCols('product_units');
          for (final row in _convertRows(data['product_units'])) {
            await txn.insert('product_units', sanitizeRow(row, puCols));
          }
        }
        if (data.containsKey('exchange_rates') &&
            data['exchange_rates'] is List) {
          final erCols = await getTableCols('exchange_rates');
          for (final row in _convertRows(data['exchange_rates'])) {
            await txn.insert('exchange_rates', sanitizeRow(row, erCols));
          }
        }

        final docs = _convertRows(data['documents']);
        for (final row in docs) {
          final docRow = sanitizeRow(row, docCols);
          docRow['related_document_id'] = null;
          await txn.insert('documents', docRow);
        }
        for (final row in _convertRows(data['document_items'])) {
          await txn.insert('document_items', sanitizeRow(row, itemCols));
        }
        for (final row in docs) {
          final docId = row['id'];
          final relatedId = row['related_document_id'];
          if (docId != null && relatedId != null) {
            await txn.update(
              'documents',
              {'related_document_id': relatedId},
              where: 'id = ?',
              whereArgs: [docId],
            );
          }
        }
        for (final row in _convertRows(data['document_counters'])) {
          await txn.insert('document_counters', sanitizeRow(row, counterCols));
        }
        // document_payments is optional (absent in backups created before Phase 1)
        if (data.containsKey('document_payments') &&
            data['document_payments'] is List) {
          final payCols = await getTableCols('document_payments');
          for (final row in _convertRows(data['document_payments'])) {
            await txn.insert('document_payments', sanitizeRow(row, payCols));
          }
        }
        // stock_movements is optional (absent in backups created before Phase 3.4)
        if (data.containsKey('stock_movements') &&
            data['stock_movements'] is List) {
          final smCols = await getTableCols('stock_movements');
          for (final row in _convertRows(data['stock_movements'])) {
            await txn.insert('stock_movements', sanitizeRow(row, smCols));
          }
        }
        // tax_profiles is optional (absent in backups created before Phase 3.5)
        if (data.containsKey('tax_profiles') && data['tax_profiles'] is List) {
          await txn.delete('tax_profiles');
          final taxCols = await getTableCols('tax_profiles');
          for (final row in _convertRows(data['tax_profiles'])) {
            await txn.insert('tax_profiles', sanitizeRow(row, taxCols));
          }
        }
        // payment_methods is optional (absent in backups created before Phase 3.6)
        if (data.containsKey('payment_methods') &&
            data['payment_methods'] is List) {
          await txn.delete('payment_methods');
          final pmCols = await getTableCols('payment_methods');
          for (final row in _convertRows(data['payment_methods'])) {
            await txn.insert('payment_methods', sanitizeRow(row, pmCols));
          }
        }
        // S2-05: expense_categories is optional (absent before v41); older
        // backups keep the seeded defaults of the current database.
        if (data.containsKey('expense_categories') &&
            data['expense_categories'] is List) {
          await txn.delete('expense_categories');
          final ecCols = await getTableCols('expense_categories');
          for (final row in _convertRows(data['expense_categories'])) {
            await txn.insert('expense_categories', sanitizeRow(row, ecCols));
          }
        }
        // S2-08: cash_shifts is optional (absent before v43). S2-R5: current
        // shifts are always cleared: they were computed from the documents
        // being replaced (the pre-restore safety backup keeps them).
        await txn.delete('cash_shifts');
        if (data.containsKey('cash_shifts') && data['cash_shifts'] is List) {
          final csCols = await getTableCols('cash_shifts');
          for (final row in _convertRows(data['cash_shifts'])) {
            await txn.insert('cash_shifts', sanitizeRow(row, csCols));
          }
        }
        // S2-12: installment plans reference the replaced documents, so the
        // current ones are always cleared (an older backup has none).
        for (final t in const ['installments', 'installment_plans']) {
          await txn.delete(t);
        }
        for (final t in const ['installment_plans', 'installments']) {
          if (data.containsKey(t) && data[t] is List) {
            final cols = await getTableCols(t);
            for (final row in _convertRows(data[t])) {
              await txn.insert(t, sanitizeRow(row, cols));
            }
          }
        }
        for (final t in const ['documents', 'document_payments']) {
          final cols = await getTableCols(t);
          if (cols.contains('recorded_at')) {
            // S3-03: clear exactly the stamps the insert trigger added
            // (backup rows without recorded_at), by id. A time comparison
            // also cleared genuine stamps of rows recorded just before the
            // restore (1 s slack), which moved their payment-method account
            // resolution (parity drift).
            final ids = <int>[
              if (data[t] is List)
                for (final row in _convertRows(data[t]))
                  if (row['recorded_at'] == null && row['id'] is num)
                    (row['id'] as num).toInt(),
            ];
            for (var i = 0; i < ids.length; i += 500) {
              final chunk = ids.sublist(
                i,
                i + 500 > ids.length ? ids.length : i + 500,
              );
              await txn.rawUpdate(
                'UPDATE $t SET recorded_at = NULL '
                'WHERE id IN (${List.filled(chunk.length, '?').join(',')})',
                chunk,
              );
            }
          }
        }
        // S3-03: the mapping history belongs to the restored documents
        // (their recorded_at); never keep the current device's history.
        if (await tableExists('payment_method_account_history')) {
          await txn.delete('payment_method_account_history');
          if (data['payment_method_account_history'] is List) {
            final hCols = await getTableCols('payment_method_account_history');
            for (final row in _convertRows(
              data['payment_method_account_history'],
            )) {
              await txn.insert(
                'payment_method_account_history',
                sanitizeRow(row, hCols),
              );
            }
          }
          await DatabaseHelper.ensurePaymentMethodAccounts(txn);
        }
        // S3-04: reconciliations reference the replaced books; always
        // replaced by the backup's (none in older backups).
        if (await tableExists('reconciliation_sessions')) {
          for (final t in _reconciliationTables) {
            await txn.delete(t);
            if (data[t] is List) {
              final cols = await getTableCols(t);
              for (final row in _convertRows(data[t])) {
                await txn.insert(t, sanitizeRow(row, cols));
              }
            }
          }
        }
        // S3-06: manual entries are the source of their journal entries
        // (a rebuild/backfill re-creates them); replaced with the backup's.
        if (await tableExists('manual_journal_entries')) {
          for (final t in _manualJournalTables) {
            await txn.delete(t);
            if (data[t] is List) {
              final cols = await getTableCols(t);
              for (final row in _convertRows(data[t])) {
                await txn.insert(t, sanitizeRow(row, cols));
              }
            }
          }
        }
        // S3-12: the asset register follows the restored manual entries
        // (its postings); replaced with the backup's (none in older ones).
        if (await tableExists('fixed_assets')) {
          for (final t in _fixedAssetTables) {
            await txn.delete(t);
            if (data[t] is List) {
              final cols = await getTableCols(t);
              for (final row in _convertRows(data[t])) {
                await txn.insert(t, sanitizeRow(row, cols));
              }
            }
          }
        }
        // Stage 4: replaced with the backup's; defaults re-seeded.
        for (final t in _stage4Tables) {
          if (!await tableExists(t)) continue;
          await txn.delete(t);
          if (data[t] is List) {
            final cols = await getTableCols(t);
            for (final row in _convertRows(data[t])) {
              await txn.insert(t, sanitizeRow(row, cols));
            }
          }
        }
        await DatabaseHelper.ensureWarehouses(txn);
        // S2-14: cheques reference the replaced contacts/documents.
        await txn.delete('cheques');
        if (data.containsKey('cheques') && data['cheques'] is List) {
          final chCols = await getTableCols('cheques');
          for (final row in _convertRows(data['cheques'])) {
            await txn.insert('cheques', sanitizeRow(row, chCols));
          }
        }
        // S2-13: price history is append-only; only a restore may replace
        // it (the delete guard trigger checks the 'restore' context).
        if (await tableExists('price_history')) {
          await PriceHistoryService.withContext(
            txn,
            source: PriceHistorySources.restore,
            body: () async {
              await txn.delete('price_history');
              if (data.containsKey('price_history') &&
                  data['price_history'] is List) {
                final cols = await getTableCols('price_history');
                for (final row in _convertRows(data['price_history'])) {
                  await txn.insert('price_history', sanitizeRow(row, cols));
                }
              }
            },
          );
        }
        // stocktake_sessions is optional (absent in backups created before v16)
        if (data.containsKey('stocktake_sessions') &&
            data['stocktake_sessions'] is List) {
          final ssCols = await getTableCols('stocktake_sessions');
          for (final row in _convertRows(data['stocktake_sessions'])) {
            await txn.insert('stocktake_sessions', sanitizeRow(row, ssCols));
          }
        }
        // stocktake_items is optional (absent in backups created before v16)
        if (data.containsKey('stocktake_items') &&
            data['stocktake_items'] is List) {
          final siCols = await getTableCols('stocktake_items');
          for (final row in _convertRows(data['stocktake_items'])) {
            await txn.insert('stocktake_items', sanitizeRow(row, siCols));
          }
        }
        // audit_log is protected by SQLite triggers, is tamper-evident and append-only.
        // It is preserved locally and never wiped during restore (INV-15 / D7).

        // Accounts: restore or re-seed
        if (await tableExists('accounts')) {
          if (data.containsKey('accounts') && data['accounts'] is List) {
            final accCols = await getTableCols('accounts');
            for (final row in _convertRows(data['accounts'])) {
              await txn.insert(
                'accounts',
                sanitizeRow(row, accCols),
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          } else {
            await DatabaseHelper.seedAccounts(txn);
          }
          // S3-01: old backups lack parent/is_active or newer system rows.
          await DatabaseHelper.ensureChartOfAccounts(txn);
          // S3-R3: pre-v59 backups lack the fixed-asset accounts.
          await DatabaseHelper.ensureFixedAssets(txn);
        }

        // Settings: restore or re-seed
        if (await tableExists('app_settings')) {
          if (data.containsKey('app_settings') &&
              data['app_settings'] is List) {
            final setCols = await getTableCols('app_settings');
            for (final row in _convertRows(data['app_settings'])) {
              final sanitized = sanitizeRow(row, setCols);
              final key = sanitized['key']?.toString();
              // Never import security-sensitive access settings from backup
              if (_sensitiveSettingsKeys.contains(key)) {
                continue;
              }
              // Invariant: after any restore, journal_reports_enabled is forced OFF
              if (key == 'journal_reports_enabled') {
                sanitized['value'] = 'false';
              }
              await txn.insert(
                'app_settings',
                sanitized,
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          } else {
            await DatabaseHelper.seedDefaultSettings(txn);
          }
          // Invariant: force journal_reports_enabled = false regardless of backup content
          await txn.insert('app_settings', {
            'key': 'journal_reports_enabled',
            'value': 'false',
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          // Restore preserved multi-user and access settings
          if (savedAccessSettings.isNotEmpty) {
            for (final s in savedAccessSettings) {
              await txn.insert(
                'app_settings',
                s,
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            }
          } else {
            // If no local access settings existed (e.g. clean install), ensure multi-user is disabled
            await txn.insert('app_settings', {
              'key': 'multi_user_enabled',
              'value': '0',
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }

        // Journal entries & lines (Phase 1)
        if (await tableExists('journal_entries') &&
            data.containsKey('journal_entries') &&
            data['journal_entries'] is List) {
          final jeCols = await getTableCols('journal_entries');
          for (final row in _convertRows(data['journal_entries'])) {
            await txn.insert('journal_entries', sanitizeRow(row, jeCols));
          }
        }

        if (await tableExists('journal_lines') &&
            data.containsKey('journal_lines') &&
            data['journal_lines'] is List) {
          final jlCols = await getTableCols('journal_lines');
          for (final row in _convertRows(data['journal_lines'])) {
            await txn.insert('journal_lines', sanitizeRow(row, jlCols));
          }
        }

        if (await tableExists('digital_assets') &&
            data.containsKey('digital_assets') &&
            data['digital_assets'] is List) {
          final cols = await getTableCols('digital_assets');
          for (final row in _convertRows(data['digital_assets'])) {
            await txn.insert('digital_assets', sanitizeRow(row, cols));
          }
        }

        if (await tableExists('business_seal_configs') &&
            data.containsKey('business_seal_configs') &&
            data['business_seal_configs'] is List) {
          final cols = await getTableCols('business_seal_configs');
          for (final row in _convertRows(data['business_seal_configs'])) {
            await txn.insert('business_seal_configs', sanitizeRow(row, cols));
          }
        }

        if (await tableExists('document_seal_snapshots') &&
            data.containsKey('document_seal_snapshots') &&
            data['document_seal_snapshots'] is List) {
          final cols = await getTableCols('document_seal_snapshots');
          for (final row in _convertRows(data['document_seal_snapshots'])) {
            await txn.insert('document_seal_snapshots', sanitizeRow(row, cols));
          }
        }

        if (await tableExists('document_seal_snapshot_assets') &&
            data.containsKey('document_seal_snapshot_assets') &&
            data['document_seal_snapshot_assets'] is List) {
          final cols = await getTableCols('document_seal_snapshot_assets');
          for (final row in _convertRows(
            data['document_seal_snapshot_assets'],
          )) {
            await txn.insert(
              'document_seal_snapshot_assets',
              sanitizeRow(row, cols),
            );
          }
        }

        await DatabaseHelper.backfillCurrencyLockIfNeeded(txn);

        // Parity errors must abort the same transaction as the replacement.
        if (!isLegacy) {
          await JournalBackfillService.verifyParity(executor: txn);
        }
        if (linked) {
          // The existing transactional rebuild requires the completion flag.
          // Both the flag and all generated entries roll back on failure.
          await DatabaseHelper.instance.setSetting(
            JournalBackfillService.settingKeyBackfilledAt,
            DateTime.now().toIso8601String(), txn: txn,
          );
          await DatabaseHelper.instance.setSetting(
            JournalBackfillService.settingKeyBackfillCursor, null, txn: txn,
          );
          if (isLegacy) await JournalBackfillService.rebuildInTransaction(txn);
        }

        await DatabaseHelper.instance.logAuditEvent(
          'backup_restored',
          details:
              'version=${jsonMap['backup_version']} db=${jsonMap['database_version']} schema_version=${jsonMap['schema_version'] ?? 'unknown'}',
          txn: txn,
        );
        if (linked) {
          if (!rollback) {
            try {
              publishReplica = await stageRestoreHook!(txn, disconnect);
              if (originalIds != null && !(await _financialIds(txn)).containsAll(originalIds)) {
                throw const RestoreProtectionException();
              }
            } catch (_) {
              throw const RestoreProtectionException();
            }
          }
          if (rollback) {
            await txn.delete('sync_state', where: 'key = ?', whereArgs: ['app_disconnect_replica']);
          } else {
            await txn.insert('sync_state', {'key': 'app_restore_backup', 'value': safetyPath},
                conflictAlgorithm: ConflictAlgorithm.replace);
          }
          if (disconnect) {
            // Only the replica committed with this request can be pending
            // disconnect. A restart must never repeat the replacement.
            await txn.rawInsert(
              "INSERT OR REPLACE INTO sync_state (key, value) "
              "SELECT 'app_disconnect_replica', value FROM sync_state WHERE key = 'replica'",
            );
            await txn.insert('sync_state', {'key': 'app_paused', 'value': '1'},
                conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await txn.rawUpdate('UPDATE sync_context SET applying = 0 WHERE id = 1');
          // SQLite can still undo both the data replacement and rotation.
          await _checkIntegrity(txn);
        }
      });
      committed = true;
      publishReplica?.call();

      if (!linked) await _checkIntegrity(db);

      // Optional image failures must not enter the database rollback path.
      await _optionalAsset(() => _restoreLogoIfNeeded(logo, linked: linked));
      await _optionalAsset(() => _restoreProductImagesIfNeeded(
        jsonMap, linked: linked, remapped: linked && !disconnect && !rollback,
      ));
      await _optionalAsset(() => _restoreDigitalAssetsIfNeeded(jsonMap));

      // If legacy backup lacked journal tables, invoke backfill
      if (isLegacy && !linked) {
        if (onLegacyBackupRestored != null) {
          try {
            await onLegacyBackupRestored!();
          } catch (e) {
            // The restore itself succeeded, but the journal could not be
            // rebuilt: flag it so diagnostics / the repair tool surface it.
            debugPrint(
              '[Waraqatak] legacy-restore journal backfill failed: $e',
            );
            try {
              await DatabaseHelper.instance.setSetting(
                'journal_parity_failed_at',
                DateTime.now().toIso8601String(),
              );
              await DatabaseHelper.instance.setSetting(
                'journal_parity_failure_reason',
                'Legacy restore journal rebuild failed: $e',
              );
            } catch (_) {
              // the debugPrint above is the last resort
            }
          }
        } else {
          await JournalBackfillService.backfillIfNeeded(duringLegacyRestore: true);
        }
      }

      // Prune older safety backups beyond retention limits and clean stale temporary backups
      if (createSafetyBackup) {
        await pruneSafetyBackups(preservePath: safetyPath);
        await cleanupTemporaryBackups();
      }

      try {
        AnalyticsService.instance.track(AnalyticsEvent.backupRestored, {
          'ok': true,
        });
      } catch (_) {}
    } catch (e) {
      if (committed && safetyPath != null) {
        try {
          final safetyFile = File(safetyPath);
          if (!await safetyFile.exists()) {
            throw const RestoreProtectionException(recovery: true);
          }
          final safetyBytes = await safetyFile.readAsBytes();
          final String safetyJsonStr;
          if (BackupEncryptionService.isEncrypted(safetyBytes)) {
            final key = await getSafetyKey();
            safetyJsonStr = await BackupEncryptionService.decryptJson(
              encryptedBytes: safetyBytes,
              password: key,
            );
          } else {
            safetyJsonStr = utf8.decode(safetyBytes);
          }
          final safetyData =
              jsonDecode(safetyJsonStr) as Map<String, dynamic>;
          final safetyLogo = _validateBackup(safetyData);
          await _replaceData(
            safetyData,
            logo: safetyLogo,
            linked: linked,
            createSafetyBackup: false,
            rollback: true,
          );
          await DatabaseHelper.instance.logAuditEvent(
            'restore_safety_rollback_completed',
            details: 'path=$safetyPath; reason=$e',
          );
        } catch (rollbackErr) {
          if (linked) {
            try {
              final db = await DatabaseHelper.instance.database;
              await db.insert('sync_state', {'key': 'app_paused', 'value': '1'},
                  conflictAlgorithm: ConflictAlgorithm.replace);
            } catch (_) {
              // Storage may be unavailable. Still surface the recovery warning.
            }
          }
          try {
            await DatabaseHelper.instance.logAuditEvent(
              'restore_safety_rollback_failed',
              details: 'rollback_error=$rollbackErr; original_error=$e',
            );
          } catch (_) {
            // A storage error must not mask the recovery warning.
          }
          if (linked) throw const RestoreProtectionException(recovery: true);
        }
      }
      if (e is BackupException) rethrow;
      throw BackupIntegrityException(e.toString());
    }
  }

  // ============================================================
  // VALIDATE BACKUP CONTENT
  // ============================================================

  static String? _validateBackup(Map<String, dynamic> jsonMap) {
    if (jsonMap['app'] != appId) {
      throw const BackupInvalidFormatException('Not a Warqatek backup');
    }

    final backupVersion = jsonMap['backup_version'];
    if (backupVersion is! int || backupVersion < 1) {
      throw BackupUnsupportedVersionException(
        backupVersion is int ? backupVersion : 0,
        'Unsupported backup version: $backupVersion',
      );
    }
    if (backupVersion > currentBackupVersion) {
      throw BackupUnsupportedVersionException(
        backupVersion,
        'Backup version $backupVersion requires a newer version of the application. Please update the app.',
      );
    }

    final data = jsonMap['data'];
    if (data is! Map<String, dynamic>) {
      throw const BackupInvalidFormatException('Invalid backup data');
    }

    for (final table in _requiredTables) {
      if (!data.containsKey(table) || data[table] is! List) {
        throw BackupInvalidFormatException('Missing or invalid table: $table');
      }
    }
    // Optional assets must never invalidate the business records.
    final assets = jsonMap['assets'];
    final logo = assets is Map ? assets['logo_base64'] : null;
    return logo is String && logo.isNotEmpty ? logo : null;
  }

  /// Public validation helper used before restore operations.
  static void validateBackup(Map<String, dynamic> jsonMap) =>
      _validateBackup(jsonMap);

  // ============================================================
  // ROW CONVERSION
  // ============================================================

  static List<Map<String, dynamic>> _convertRows(dynamic value) {
    if (value is! List) {
      throw const BackupInvalidFormatException('Invalid row data');
    }
    return value.map<Map<String, dynamic>>((row) {
      if (row is! Map) {
        throw const BackupInvalidFormatException('Invalid row entry');
      }
      return Map<String, dynamic>.from(row);
    }).toList();
  }

  // ============================================================
  // BUILD BACKUP JSON (including logo as base64)
  // ============================================================

  /// S3-04 reconciliation tables (backup/restore).
  static const _reconciliationTables = [
    'reconciliation_sessions',
    'reconciliation_statement_lines',
    'reconciliation_items',
  ];

  /// S3-12 fixed-asset register tables (backup/restore).
  static const _fixedAssetTables = [
    'fixed_assets',
    'fixed_asset_depreciation',
    'budget_lines', // S3-13 (planning data, same replace-on-restore rule)
  ];

  /// Stage 4 tables (backup/restore; replaced with the backup's, older
  /// backups have none). Extended by later S4 tasks.
  static const _stage4Tables = [
    'warehouses', // S4-03 (default row re-seeded after restore)
    'stock_transfers',
    'stock_batches', // S4-04
    'product_bundle_items', // S4-06
    'document_attachments', // S4-07 (rows only, files stay on the device)
    'order_documents', // S4-08
    'order_document_items',
    'employees', // S4-09
    'employee_payments',
  ];

  /// S3-06 manual journal tables (backup/restore).
  static const _manualJournalTables = [
    'manual_journal_entries',
    'manual_journal_lines',
  ];

  @visibleForTesting
  static Future<String> buildBackupJsonForTest() => _buildBackupJson();

  static Future<String> _buildBackupJson() async {
    final db = await DatabaseHelper.instance.database;

    final snapshot = await db.transaction((txn) async {
      return <String, List<Map<String, Object?>>>{
        'businesses': await txn.query('businesses'),
        'contacts': await txn.query('contacts'),
        'products': (await txn.query(
          'products',
        )).map((row) => Map<String, Object?>.from(row)).toList(),
        'product_units': await txn.query('product_units'),
        'documents': await txn.query('documents'),
        'document_items': await txn.query('document_items'),
        'document_counters': await txn.query('document_counters'),
        'document_payments': await txn.query('document_payments'),
        'stock_movements': await txn.query('stock_movements'),
        'tax_profiles': await txn.query('tax_profiles'),
        'payment_methods': await txn.query('payment_methods'),
        'expense_categories': await txn.query('expense_categories'),
        'cash_shifts': await txn.query('cash_shifts'),
        'installment_plans': await txn.query('installment_plans'),
        'installments': await txn.query('installments'),
        'price_history': await txn.query('price_history'),
        'cheques': await txn.query('cheques'),
        for (final t in _reconciliationTables) t: await txn.query(t),
        for (final t in _manualJournalTables) t: await txn.query(t),
        for (final t in _fixedAssetTables) t: await txn.query(t),
        for (final t in _stage4Tables) t: await txn.query(t),
        'payment_method_account_history': await txn.query(
          'payment_method_account_history',
        ),
        'stocktake_sessions': await txn.query('stocktake_sessions'),
        'stocktake_items': await txn.query('stocktake_items'),
        'audit_log': const <Map<String, Object?>>[],
        'accounts': await txn.query('accounts'),
        'journal_entries': await txn.query('journal_entries'),
        'journal_lines': await txn.query('journal_lines'),
        'app_settings': (await txn.query(
          'app_settings',
        )).where((r) => !_sensitiveSettingsKeys.contains(r['key'])).toList(),
        'exchange_rates': await txn.query('exchange_rates'),
        'digital_assets': await txn.query('digital_assets'),
        'business_seal_configs': await txn.query('business_seal_configs'),
        'document_seal_snapshots': await txn.query('document_seal_snapshots'),
        'document_seal_snapshot_assets': await txn.query(
          'document_seal_snapshot_assets',
        ),
      };
    });

    String? logoBase64;
    if (snapshot['businesses']!.isNotEmpty) {
      try {
        final path = snapshot['businesses']!.first['logo_path'];
        if (path is String && path.isNotEmpty) {
          final file = await _managedLogo(await _logoDirectory(), path);
          final bytes = await file?.readAsBytes();
          if (bytes != null && bytes.isNotEmpty) logoBase64 = base64Encode(bytes);
        }
      } catch (_) {
        // A missing or unreadable local logo is optional.
      }
    }

    // Collect product images as base64, keyed by product id string.
    final productImages = <String, String>{};
    for (final row in snapshot['products']!) {
      final id = row['id']?.toString();
      final imgPath = row['image_path'] as String?;
      if (id != null && imgPath != null && imgPath.isNotEmpty) {
        final b64 = await ImageStorageService.imageToBase64(imgPath);
        if (b64 != null) productImages[id] = b64;
      }
    }

    // Collect digital seal assets as base64, keyed by asset id string.
    final digitalAssets = <String, String>{};
    if (snapshot.containsKey('digital_assets')) {
      for (final row in snapshot['digital_assets']!) {
        final id = row['id']?.toString();
        final filename = row['filename']?.toString();
        if (id != null && filename != null && filename.isNotEmpty) {
          final bytes = await DigitalSealStorageService.getAssetBytes(filename);
          if (bytes != null && bytes.isNotEmpty) {
            digitalAssets[id] = base64Encode(bytes);
          }
        }
      }
    }

    // Device-local paths are not portable. The image bytes are stored
    // separately in assets.product_images.
    for (final row in snapshot['products']!) {
      row['image_path'] = null;
    }

    final backupData = <String, dynamic>{
      'app': appId,
      'backup_version': currentBackupVersion,
      'database_version': DatabaseHelper.dbVersion,
      'created_at': DateTime.now().toIso8601String(),
      'data': snapshot,
      'assets': {
        'logo_base64': logoBase64,
        'product_images': productImages.isEmpty ? null : productImages,
        'digital_assets': digitalAssets.isEmpty ? null : digitalAssets,
      },
    };

    return jsonEncode(backupData);
  }

  // ============================================================
  // RESTORE LOGO
  // ============================================================

  // Paths are device-local. Suppress tracking only for this one update,
  // never across file I/O or another writer's transaction.
  static Future<void> _restoreLocalPath(
    String table,
    int id,
    Map<String, Object?> values,
  ) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      await txn.rawUpdate('UPDATE sync_context SET applying = 1 WHERE id = 1');
      await txn.update(table, values, where: 'id = ?', whereArgs: [id]);
      await txn.rawUpdate('UPDATE sync_context SET applying = 0 WHERE id = 1');
    });
  }

  static Future<void> _optionalAsset(Future<void> Function() restore) async {
    try {
      await restore();
    } catch (_) {
      debugPrint('[Waraqatak] Optional backup image could not be restored');
    }
  }

  static Future<Directory> _logoDirectory() async {
    final root = await getApplicationSupportDirectory();
    return Directory(await root.resolveSymbolicLinks());
  }

  // Only the current writer and the previous backup writer own these names.
  // Check the direct parent before resolving any possibly external path.
  static Future<File?> _managedLogo(Directory root, String path) async {
    if (!p.isAbsolute(path) || p.split(path).contains('..') ||
        !p.equals(p.dirname(path), root.path) ||
        !RegExp(r'^(?:business_)?logo_[0-9]+[.]png$').hasMatch(p.basename(path))) {
      return null;
    }
    if (await FileSystemEntity.type(path, followLinks: false) != FileSystemEntityType.file) {
      return null;
    }
    final canonical = await File(path).resolveSymbolicLinks();
    if (!p.equals(canonical, path) || !p.equals(p.dirname(canonical), root.path)) {
      return null;
    }
    return File(canonical);
  }

  static Future<void> _restoreLogoIfNeeded(
    String? encoded, {
    required bool linked,
  }) async {
    if (encoded == null) return;
    final bytes = base64Decode(encoded);
    if (bytes.isEmpty) return;
    final business = await DatabaseHelper.instance.getFirstBusiness();
    if (business == null) return;
    AccessGuard.require(PermissionRegistry.settingsManage);
    final root = await _logoDirectory();
    final draft = BusinessLogoDraft();
    final path = await draft.replace(root, bytes);
    try {
      final file = await _managedLogo(root, path);
      if (file == null) {
        await draft.discard();
        return;
      }
      if (linked) {
        await _restoreLocalPath('businesses', business.id!, {'logo_path': file.path});
      } else {
        await DatabaseHelper.instance.updateBusiness(business.copyWith(logoPath: file.path));
      }
    } catch (_) {
      // Only this restore's exclusively created draft can be discarded.
      await draft.discard();
      rethrow;
    }
  }

  // ============================================================
  // RESTORE PRODUCT IMAGES
  // ============================================================

  static Future<void> _restoreProductImagesIfNeeded(
    Map<String, dynamic> jsonMap, {
    required bool linked,
    required bool remapped,
  }) async {
    // Old backups without product_images are silently skipped.
    final assets = jsonMap['assets'];
    if (assets is! Map<String, dynamic>) return;
    final productImages = assets['product_images'];
    if (productImages is! Map<String, dynamic>) return;
    if (productImages.isEmpty) return;

    final db = await DatabaseHelper.instance.database;

    // Snapshot replay may allocate different local integer IDs.
    final ids = <String, String>{};
    if (remapped) {
      for (final row in (jsonMap['data']['products'] as List? ?? const [])) {
        if (row['sync_id'] is String) ids['${row['id']}'] = row['sync_id'] as String;
      }
    }
    for (final entry in productImages.entries) {
      var productId = int.tryParse(entry.key);
      final b64 = entry.value;

      if (productId == null ||
          productId <= 0 ||
          b64 is! String ||
          b64.isEmpty) {
        continue;
      }

      try {
        if (remapped && !ids.containsKey(entry.key)) continue;
        final products = await db.query(
          'products',
          columns: ['id'],
          where: remapped ? 'sync_id = ?' : 'id = ?',
          whereArgs: [remapped ? ids[entry.key] : productId],
          limit: 1,
        );
        if (products.isEmpty) continue;
        productId = products.single['id'] as int;
        final imagePath = await ImageStorageService.base64ToImage(
          b64,
          '$productId',
        );
        if (imagePath == null) continue;

        final values = {'image_path': p.basename(imagePath)};
        if (linked) {
          await _restoreLocalPath('products', productId, values);
        } else {
          await db.update('products', values, where: 'id = ?', whereArgs: [productId]);
        }
      } catch (_) {
        // Never fail restore due to a single product image error.
      }
    }
  }

  // ============================================================
  // RESTORE DIGITAL SEAL ASSETS
  // ============================================================

  static Future<void> _restoreDigitalAssetsIfNeeded(
    Map<String, dynamic> jsonMap,
  ) async {
    final assets = jsonMap['assets'];
    if (assets is! Map<String, dynamic>) return;
    final digitalAssets = assets['digital_assets'];
    if (digitalAssets is! Map<String, dynamic>) return;
    if (digitalAssets.isEmpty) return;

    final db = await DatabaseHelper.instance.database;

    for (final entry in digitalAssets.entries) {
      final assetId = entry.key;
      final b64 = entry.value;
      if (b64 is! String || b64.isEmpty) continue;

      try {
        final rows = await db.query(
          'digital_assets',
          columns: ['filename'],
          where: 'id = ?',
          whereArgs: [assetId],
          limit: 1,
        );
        if (rows.isEmpty) continue;
        final filename = rows.first['filename'] as String;

        await DigitalSealStorageService.restoreAssetFromBase64(
          filename: filename,
          base64Data: b64,
        );
      } catch (_) {
        // Never fail restore due to a single digital seal error.
      }
    }
  }
}
