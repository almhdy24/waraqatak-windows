import 'dart:io';
import 'dart:typed_data';

import 'package:waraqatak_sync/waraqatak_sync.dart' show LanCandidate;

/// Private IPv4 addresses of this PC, for the QR candidates (contract 6.5:
/// at most 3). Loopback, link-local and public addresses are left out.
Future<List<LanCandidate>> lanCandidates(int port) async {
  final out = <LanCandidate>[];
  try {
    final ifaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    for (final i in ifaces) {
      for (final a in i.addresses) {
        final b = a.rawAddress;
        if (b.length != 4 || !isPrivateIpv4(b)) continue;
        out.add(LanCandidate(b.toList(), port));
      }
    }
  } on SocketException {
    return const [];
  }
  return out.take(3).toList();
}

/// 10/8, 172.16/12, 192.168/16 only.
bool isPrivateIpv4(List<int> b) =>
    b[0] == 10 ||
    (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
    (b[0] == 192 && b[1] == 168);

/// Minimal mDNS responder for `_waraqatak._tcp.local` (contract 7.2, step
/// 3 of discovery). It answers PTR, SRV, TXT and A for this PC only, and
/// only while sync runs. Failure to bind (another responder, a policy) is
/// not an error: phones still find the PC by QR address and subnet probe.
class MdnsResponder {
  MdnsResponder({required this.instance, required this.port});

  static const service = '_waraqatak._tcp.local';
  static final InternetAddress group = InternetAddress('224.0.0.251');

  /// Instance label: generic, never the business name.
  final String instance;
  final int port;
  RawDatagramSocket? _socket;
  List<List<int>> _addresses = const [];

  Future<bool> start() async {
    try {
      _addresses = [
        for (final c in await lanCandidates(port)) c.ipv4,
      ];
      final s = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        5353,
        reuseAddress: true,
      );
      s.joinMulticast(group);
      s.listen((e) {
        if (e != RawSocketEvent.read) return;
        final d = s.receive();
        if (d == null) return;
        final reply = answerFor(d.data);
        if (reply != null) s.send(reply, group, 5353);
      });
      _socket = s;
      return true;
    } on Object {
      return false;
    }
  }

  void stop() {
    _socket?.close();
    _socket = null;
  }

  String get _instanceName => '$instance.$service';
  String get _host => '$instance.local';

  /// The response to a query packet, or null when it does not ask for us.
  Uint8List? answerFor(Uint8List packet, {List<List<int>>? addresses}) {
    final names = _questions(packet);
    if (names == null) return null;
    final want = names.any((n) {
      final l = n.toLowerCase();
      return l == service || l == _instanceName.toLowerCase() || l == _host.toLowerCase();
    });
    if (!want) return null;
    final b = BytesBuilder();
    final ips = addresses ?? _addresses;
    final answers = 3 + ips.length;
    // id 0, flags: response + authoritative.
    b.add([0, 0, 0x84, 0, 0, 0, 0, answers, 0, 0, 0, 0]);
    void rr(String name, int type, List<int> data, {int ttl = 120}) {
      b.add(encodeName(name));
      b.add(_u16(type));
      b.add(_u16(1)); // class IN
      b.add(_u32(ttl));
      b.add(_u16(data.length));
      b.add(data);
    }

    rr(service, 12, encodeName(_instanceName));
    rr(_instanceName, 33, [..._u16(0), ..._u16(0), ..._u16(port), ...encodeName(_host)]);
    rr(_instanceName, 16, [3, ...'v=1'.codeUnits]);
    for (final ip in ips) {
      rr(_host, 1, ip);
    }
    return b.toBytes();
  }

  static List<int> _u16(int v) => [(v >> 8) & 0xff, v & 0xff];
  static List<int> _u32(int v) => [(v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff];

  static List<int> encodeName(String name) => [
    for (final label in name.split('.'))
      if (label.isNotEmpty) ...[label.length, ...label.codeUnits],
    0,
  ];

  /// Question names of a query, or null for a response or a bad packet.
  static List<String>? _questions(Uint8List p) {
    if (p.length < 12 || (p[2] & 0x80) != 0) return null;
    final qd = p[4] << 8 | p[5];
    var o = 12;
    final out = <String>[];
    for (var i = 0; i < qd && i < 16; i++) {
      final labels = <String>[];
      var guard = 0;
      while (true) {
        if (o >= p.length || guard++ > 64) return null;
        final n = p[o];
        if (n == 0) {
          o++;
          break;
        }
        if (n & 0xc0 != 0) return out.isEmpty ? null : out; // no pointers in questions we serve
        if (o + 1 + n > p.length) return null;
        labels.add(String.fromCharCodes(p.sublist(o + 1, o + 1 + n)));
        o += 1 + n;
      }
      out.add(labels.join('.'));
      o += 4; // type, class
    }
    return out;
  }

  /// A PTR query for [name] (tests).
  static Uint8List query(String name) => Uint8List.fromList([
    0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0,
    ...encodeName(name),
    0, 12, 0, 1,
  ]);
}
