import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:warqatek/sync/sync_gate.dart';
import 'package:warqatek/sync/sync_service.dart';

/// A connected PC with no outstanding reviews, independent of live sync.
class ConnectedSyncFixture extends Fake implements SyncService {
  @override
  final status = ValueNotifier(
    const SyncStatus(
      linked: true,
      block: SyncBlock.none,
      link: SyncLink.local,
      admin: true,
    ),
  );

  @override
  bool get isLinked => true;

  @override
  Future<List<SyncDevice>> devices() async => const [
    SyncDevice(
      id: 'pc',
      name: 'كمبيوتر المحل',
      platform: 'windows',
      admin: true,
      revoked: false,
      me: true,
    ),
    SyncDevice(
      id: 'peer',
      name: 'جهاز المبيعات في الفرع الرئيسي',
      platform: 'android',
      admin: false,
      revoked: false,
      me: false,
    ),
  ];

  @override
  Future<List<Map<String, Object?>>> recentLog() async => const [];

  @override
  Future<String?> safetyBackupPath() async => null;
}
