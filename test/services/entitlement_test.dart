import 'package:flutter_test/flutter_test.dart';
import 'package:warqatek/models/entitlement.dart';
import 'package:warqatek/services/license_service.dart';

import 'test_keys.dart';

void main() {
  // ── EntitlementState.isSubscriptionActive ────────────────────────────────

  group('EntitlementState.isSubscriptionActive', () {
    test('trialActive grants access', () {
      final s = EntitlementState(
          status: EntitlementStatus.trialActive, deviceId: 'd', trialDaysRemaining: 7);
      expect(s.isSubscriptionActive, isTrue);
    });

    test('licensed grants access', () {
      final s = EntitlementState(
          status: EntitlementStatus.licensed, deviceId: 'd');
      expect(s.isSubscriptionActive, isTrue);
    });

    test('trialExpired denies access', () {
      final s = EntitlementState(
          status: EntitlementStatus.trialExpired, deviceId: 'd');
      expect(s.isSubscriptionActive, isFalse);
    });

    test('licenseExpired denies access', () {
      final s = EntitlementState(
          status: EntitlementStatus.licenseExpired, deviceId: 'd');
      expect(s.isSubscriptionActive, isFalse);
    });

    test('licenseRevoked denies access', () {
      final s = EntitlementState(
          status: EntitlementStatus.licenseRevoked, deviceId: 'd');
      expect(s.isSubscriptionActive, isFalse);
    });
  });

  // ── Trial days remaining arithmetic ──────────────────────────────────────

  for (final seconds in [-86401, -60, -1, 0, 1, 60, 86400, 86401, 864000, 2592000]) {
    test('server expiry offset $seconds seconds', () async {
      final now = DateTime.utc(2026);
      final storage = FakeLicenseStorage();
      storage.data.addAll({
        'wq_device_id': 'test-device',
        'wq_trial_server_status': 'active',
        'wq_trial_server_expiry': now.add(Duration(seconds:seconds)).toIso8601String(),
      });
      final service = LicenseService.forTesting(storage: storage, clock: () => now);
      final state = await service.checkEntitlement();
      expect(state.isSubscriptionActive,seconds > 0);
      expect(state.trialDaysRemaining,seconds <= 0 ? 0 : (seconds / 86400).ceil());
    });
  }

  group('EntitlementState edge cases', () {
    test('null licenseExpiresAt means license never expires locally', () {
      final s = EntitlementState(
          status: EntitlementStatus.licensed, deviceId: 'd');
      expect(s.licenseExpiresAt, isNull);
      expect(s.isSubscriptionActive, isTrue);
    });

    test('deviceId is preserved across states', () {
      const id = 'abc-123-uuid';
      for (final status in EntitlementStatus.values) {
        final s = EntitlementState(status: status, deviceId: id);
        expect(s.deviceId, id);
      }
    });

    test('default trialDaysRemaining is 0', () {
      final s = EntitlementState(
          status: EntitlementStatus.trialExpired, deviceId: 'd');
      expect(s.trialDaysRemaining, 0);
    });

    test('trialDaysRemaining is preserved', () {
      final s = EntitlementState(
          status: EntitlementStatus.trialActive,
          deviceId: 'd',
          trialDaysRemaining: 11);
      expect(s.trialDaysRemaining, 11);
    });
  });
}
