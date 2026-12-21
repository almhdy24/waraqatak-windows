import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/constants/app_constants.dart';
import '../core/constants/cloud_config.dart';
import '../services/cloud/config_file.dart';
import '../localization/app_localizations.dart';
import '../localization/desktop_cloud_strings.dart';
import '../services/activation_service.dart';
import '../services/cloud/cloud_clients.dart';
import '../services/cloud/transport.dart';
import '../services/license_service.dart';

typedef CheckResult = ({String title, String detail, bool passed});

String safeReport(Iterable<CheckResult> results) => results.map((r) =>
  '${r.passed ? "✓" : "×"} ${r.title} — ${r.detail}').join('\n')
  .replaceAll(RegExp(r'(?:ecp_|lic_|eci_|ecs_|ins_)(?!…)[^\s,;]+|[a-zA-Z0-9_\-]{32,}', caseSensitive:false), '••••');

class ConnectionCheckPage extends StatefulWidget {
  const ConnectionCheckPage({super.key});

  static Future<void> open(BuildContext context) => Navigator.push<void>(context,
    MaterialPageRoute(builder: (_) => const ConnectionCheckPage()));

  @override
  State<ConnectionCheckPage> createState() => _ConnectionCheckPageState();
}

class _ConnectionCheckPageState extends State<ConnectionCheckPage> {
  static const limit = Duration(seconds:4);
  final rows = <CheckResult>[];
  CloudTransport? transport;
  bool running = false;
  CheckResult? api;

  List<CheckResult> report(AppLocalizations l) {
    final file = AppCloudConfig.file;
    final valid = CloudConfigFile.status == ConfigStatus.valid && file != null && CloudClients.isConfigured;
    final config = valid
        ? '${l.validConfig} · ${file.app} · windows · ${file.environment} · ${file.origin?.host} · ${file.publicKey.substring(0,4)}… (${l.keyLength} ${file.publicKey.length})'
        : switch (CloudConfigFile.status) {
            ConfigStatus.missing => l.noConfig,
            ConfigStatus.wrongApp => l.wrongConfig,
            ConfigStatus.endpoint => l.wrongEndpoint,
            ConfigStatus.permissions => l.wrongPermissions,
            _ => l.invalidConfig,
          };
    return [
      (title:l.configTitle,detail:config,passed:valid),
      if (valid && api != null) api!
      else (title:l.apiTitle,detail:valid ? l.pendingApi : l.skippedApi,passed:false),
      ...rows,
    ];
  }

  @override
  void dispose() {
    transport?.close();
    super.dispose();
  }

  Future<void> run() async {
    if (running) return;
    final l = AppLocalizations.of(context);
    setState(() {running=true; rows.clear(); api=null;});
    final uri = CloudTransport.endpoint;
    final client = CloudTransport();
    transport = client;
    void add(String title, String detail, [bool passed=true]) {
      if (mounted) setState(() => rows.add((title:title, detail:detail, passed:passed)));
    }
    Future<void> step(String title, Future<String> Function() fn) async {
      if (!mounted) return;
      try {
        add(title,await fn().timeout(limit));
      } catch(e) {
        add(title,l.cloudError(CloudFailure.from(e)),false);
      }
    }
    try {
      add(l.versionTitle,'${AppConstants.appVersion} / 2.3.0');
      await step(l.prefixTitle,() async {
        final hash = await ActivationService.deviceFingerprint();
        if (hash == null || hash.length < 8) throw const CloudFailure(CloudIssue.storage);
        return hash.substring(0,8);
      });
      await step(l.proxyTitle,() async => await WindowsProxy.current(uri) == 'DIRECT'
          ? l.directConnection : l.viaProxy);
      await step(l.dnsTitle,() async {
        final addresses = await InternetAddress.lookup(uri.host);
        if (addresses.isEmpty) throw const CloudFailure(CloudIssue.dns);
        return addresses.map((a) => a.type == InternetAddressType.IPv6 ? 'IPv6' : 'IPv4').toSet().join(' / ');
      });
      await step(l.tcpTitle,() async {
        final socket = await Socket.connect(uri.host,443,timeout:limit);
        socket.destroy();
        return l.operationSuccessful;
      });
      if (!mounted) return;
      CloudFailure? failure;
      X509Certificate? cert;
      final elapsed = Stopwatch()..start();
      try {
        if (!CloudClients.isConfigured) {
          final socket = await SecureSocket.connect(uri.host,443,timeout:limit);
          cert = socket.peerCertificate;
          socket.destroy();
          throw const CloudFailure(CloudIssue.configuration);
        }
        await CloudClients.probe(client);
      } catch(e) {
        failure = CloudFailure.from(e);
      }
      elapsed.stop();
      cert ??= client.certificate;
      final problem = l.cloudError(failure ?? const CloudFailure(CloudIssue.malformed));
      add(l.tlsTitle,cert == null ? problem :
          '${l.certOwner} ${cert.subject}\n${l.certIssuer} ${cert.issuer}\n${l.certDates} ${cert.startValidity.toUtc()} — ${cert.endValidity.toUtc()}',cert != null);
      final skew = client.skew?.inSeconds;
      add(l.clockTitle,skew == null ? problem : skew.abs() > 300 ? '$skew · ${l.cloudError(const CloudFailure(CloudIssue.clock))}' : '$skew',
          skew != null && skew.abs() <= 300);
      api = (title:l.apiTitle,detail:failure == null ? l.operationSuccessful : problem,passed:failure == null);
      add(l.latencyTitle,'${elapsed.elapsedMilliseconds}',failure == null);
    } finally {
      client.close();
      if (mounted) setState(() => running=false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(appBar:AppBar(title:Text(l.connectionCheck)),body:Center(
      child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:840),child:ListView(
        padding:const EdgeInsets.all(20),children:[
          Wrap(spacing:12,runSpacing:8,children:[
            FilledButton(autofocus:true,onPressed: running ? null : run,child:Text(rows.isEmpty ? l.connectionCheck : l.retry)),
            OutlinedButton(onPressed: running ? null :
              () => Clipboard.setData(ClipboardData(text:safeReport(report(l)))),child:Text(l.copyReport)),
          ]),
          if (running) const LinearProgressIndicator(),
          for (final row in report(l)) Card(child:ListTile(
            leading:Icon(row.passed ? Icons.check_circle_outline : Icons.error_outline,
              color:row.passed ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.error),
            title:Text(row.title),subtitle:SelectableText(row.detail))),
        ]))));
  }
}

class VerificationActions extends StatefulWidget {
  final Future<void> Function() reload;
  const VerificationActions({super.key,required this.reload});
  @override
  State<VerificationActions> createState() => _VerificationActionsState();
}

class _VerificationActionsState extends State<VerificationActions> {
  bool busy=false;

  Future<void> check() async {
    setState(() => busy=true);
    try {
      await LicenseService.instance.refreshServer();
      if (mounted) await widget.reload();
    } finally {
      if (mounted) setState(() => busy=false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final service = LicenseService.instance;
    final checked = service.lastCheck?.toLocal().toString().split('.').first;
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      if (service.state == DesktopAccess.offlineValid) Text(l.cachedAccess),
      if (service.state == DesktopAccess.offlineExpired) Text(l.cachedExpired),
      if (service.clockRollback) Text(l.cloudError(const CloudFailure(CloudIssue.clock)))
      else if (service.connectionFailure case final error?) Text(l.cloudError(error)),
      Wrap(spacing:8,crossAxisAlignment:WrapCrossAlignment.center,children:[
        if (checked != null) Text('${l.lastVerified} $checked'),
        TextButton(onPressed:busy ? null : check,child:Text(l.checkNow)),
        TextButton(onPressed:() => ConnectionCheckPage.open(context),child:Text(l.connectionCheck)),
      ]),
    ]);
  }
}
