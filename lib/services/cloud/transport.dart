import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/app_constants.dart';
import '../../core/constants/cloud_config.dart';

enum CloudIssue { offline, dns, timeout, tls, clock, proxy, blocked, throttled, unavailable, malformed, oversized, redirect, configuration, storage, cancelled }

class CloudFailure implements Exception {
  const CloudFailure(this.issue, {this.retrySeconds});
  final CloudIssue issue;
  final int? retrySeconds;
  @override
  String toString() => issue.name;

  static CloudFailure from(Object error) {
    if (error is CloudFailure) return error;
    if (error is FormatException || error is TypeError) return const CloudFailure(CloudIssue.malformed);
    if (error is HttpException && error.message.contains('407')) return const CloudFailure(CloudIssue.proxy);
    if (error is TlsException) return const CloudFailure(CloudIssue.tls);
    if (error is TimeoutException) return const CloudFailure(CloudIssue.timeout);
    if (error is SocketException) {
      if (error.osError?.errorCode == 11001) return const CloudFailure(CloudIssue.dns);
      return CloudFailure(error.message.toLowerCase().contains('lookup') ? CloudIssue.dns : CloudIssue.offline);
    }
    return const CloudFailure(CloudIssue.unavailable);
  }
}

class WindowsProxy {
  static const _channel = MethodChannel('com.elmahdi.waraqatak/proxy');

  static String resolve(Uri uri, String? settings, String? bypass) {
    for (final pattern in (bypass ?? '').split(';')) {
      final escaped = RegExp.escape(pattern.trim()).replaceAll(r'\*', '.*');
      if (RegExp('^$escaped\$', caseSensitive: false).hasMatch(uri.host)) return 'DIRECT';
    }
    for (final item in (settings ?? '').split(';')) {
      final pair = item.trim().split('=');
      if (pair.length == 2 && pair.first.toLowerCase() != 'https') continue;
      final proxy = pair.last.trim();
      if (RegExp(r'^[a-zA-Z0-9.\-\[\]:]+:\d{1,5}$').hasMatch(proxy)) return 'PROXY $proxy';
    }
    return 'DIRECT';
  }

  static Future<String> current(Uri target) async {
    final env = HttpClient.findProxyFromEnvironment(target);
    if (env != 'DIRECT' || !Platform.isWindows) return env;
    try {
      final prefs = await _channel.invokeMapMethod<String,String>('read').timeout(const Duration(seconds: 1));
      return resolve(target, prefs?['proxy'], prefs?['bypass']);
    } catch (_) {
      return 'DIRECT';
    }
  }
}

/// Bounded, non-redirecting transport for the SDK's app, feedback and licence clients.
class CloudTransport extends http.BaseClient {
  CloudTransport({this.timeout = const Duration(seconds: 4)});
  final Duration timeout;
  static const maxBytes = 2 * 1024 * 1024;
  static final endpoint = Uri.parse(AppCloudConfig.apiBaseUrl);
  static const agent = 'Waraqatak/${AppConstants.appVersion} (Windows)';
  final _active = <HttpClient>{};
  bool _closed = false;
  X509Certificate? certificate;
  DateTime? serverDate;
  Duration? skew;
  @visibleForTesting
  Uri? loopback;

  static bool allowed(Uri url) => url.scheme == 'https' && url.host == endpoint.host &&
      url.port == 443 && url.userInfo.isEmpty && url.path.startsWith('/api/v1/');

  static int? retryAfter(String? raw, DateTime now) {
    if (raw == null) return null;
    try {
      return max(0, int.tryParse(raw) ?? HttpDate.parse(raw).difference(now).inSeconds);
    } catch (_) {return null;}
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!allowed(request.url)) throw const CloudFailure(CloudIssue.configuration);
    final data = await request.finalize().toBytes();
    final read = request.method == 'GET' || request.url.path.endsWith('/licenses/check') ||
        request.url.path.endsWith('/licenses/trial/status');
    for (var attempt = 0; ; attempt++) {
      if (_closed) throw const CloudFailure(CloudIssue.cancelled);
      final client = HttpClient()..userAgent = agent..connectionTimeout = timeout;
      _active.add(client);
      try {
        return await _exchange(client, request, data).timeout(timeout);
      } catch (e) {
        if (_closed) throw const CloudFailure(CloudIssue.cancelled);
        final failure = CloudFailure.from(e);
        if (!read || attempt > 0 || !{CloudIssue.timeout,CloudIssue.unavailable,CloudIssue.offline,CloudIssue.dns}.contains(failure.issue)) {
          throw failure;
        }
      } finally {
        client.close(force:true);
        _active.remove(client);
      }
      await Future<void>.delayed(Duration(milliseconds: 180 + Random().nextInt(180)));
    }
  }

  Future<http.StreamedResponse> _exchange(HttpClient client, http.BaseRequest source, Uint8List data) async {
    var uri = source.url;
    final local = loopback;
    if (local != null) {
      if (!kDebugMode || InternetAddress.tryParse(local.host)?.isLoopback != true) {
        throw const CloudFailure(CloudIssue.configuration);
      }
      uri = uri.replace(scheme: local.scheme, host: local.host, port: local.port);
    }
    final proxy = uri == source.url ? await WindowsProxy.current(uri) : 'DIRECT';
    client.findProxy = (_) => proxy;
    final request = await client.openUrl(source.method, uri);
    request.followRedirects = false;
    source.headers.forEach((name, value) => request.headers.set(name, value));
    if (data.isNotEmpty) {request.contentLength = data.length; request.add(data);}
    final response = await request.close();
    certificate = response.certificate;
    serverDate = response.headers.date;
    final now = DateTime.now().toUtc();
    skew = serverDate?.difference(now);
    if ((skew?.inSeconds.abs() ?? 0) > 300) throw const CloudFailure(CloudIssue.clock);
    final status = response.statusCode;
    if (status == 407) throw const CloudFailure(CloudIssue.proxy);
    if (status == 429) throw CloudFailure(CloudIssue.throttled,
      retrySeconds: retryAfter(response.headers.value('retry-after'),serverDate ?? now));
    if (status == 503 && response.headers.value('retry-after') != null) {
      throw CloudFailure(CloudIssue.throttled,
          retrySeconds:retryAfter(response.headers.value('retry-after'),serverDate ?? now));
    }
    if (status >= 500) throw const CloudFailure(CloudIssue.unavailable);
    if (status >= 300 && status < 400 && status != 304) throw const CloudFailure(CloudIssue.redirect);
    if (response.contentLength > maxBytes) throw const CloudFailure(CloudIssue.oversized);
    final body = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (body.length + chunk.length > maxBytes) throw const CloudFailure(CloudIssue.oversized);
      body.add(chunk);
    }
    final bytes = body.takeBytes();
    if (status != 304) {
      try {
        if (jsonDecode(utf8.decode(bytes)) is! Map) throw const FormatException();
      } catch (_) {
        throw CloudFailure(status == 403 ? CloudIssue.blocked : CloudIssue.malformed);
      }
    }
    final headers = <String,String>{};
    response.headers.forEach((name,values) => headers[name] = values.join(','));
    return http.StreamedResponse(Stream.value(bytes),status,headers:headers,request:source);
  }

  @override
  void close() {
    _closed = true;
    for (final client in _active) {client.close(force: true);}
  }
}
