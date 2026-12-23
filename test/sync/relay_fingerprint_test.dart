// The relay checks the licence with X-Installation-Key AND
// X-Hardware-Fingerprint (licence service). This app activates its licence
// with the hardware fingerprint; a licence bound to hardware only matches the
// same fingerprint, so every relay request must carry it (before: 402
// licence_required on licensed PCs, and unknown_device on the phones they
// approved, because devices/add was refused).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:warqatek/sync/sync_service.dart';

void main() {
  test('SyncHeaderClient adds the fingerprint to every request and keeps the client headers', () async {
    final seen = <Map<String, String>>[];
    final c = SyncHeaderClient(
      MockClient((r) async {
        seen.add(r.headers);
        return http.Response('{"ok":true}', 200);
      }),
      {'X-Hardware-Fingerprint': 'f' * 64},
    );
    await c.post(Uri.parse('https://relay.test/sync/status'), headers: {'X-Project-Key': 'k'}, body: '{}');
    await c.post(Uri.parse('https://relay.test/sync/hello'), body: '{}');
    expect(seen, hasLength(2));
    for (final h in seen) {
      expect(h['X-Hardware-Fingerprint'], 'f' * 64);
    }
    expect(seen.first['X-Project-Key'], 'k');
  });

  test('the relay client is built with the licence hardware fingerprint', () {
    final src = File('lib/sync/sync_service.dart').readAsStringSync();
    final relay = src.substring(src.indexOf('Future<RelayHttpClient?> _relay('), src.indexOf('Future<void> _relayHousekeeping('));
    expect(relay, contains('ActivationService.deviceFingerprint()'));
    expect(relay, contains("'X-Hardware-Fingerprint'"));
  });
}
