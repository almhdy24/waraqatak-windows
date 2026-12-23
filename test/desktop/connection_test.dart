import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:warqatek/localization/app_localizations.dart';
import 'package:warqatek/localization/desktop_cloud_strings.dart';
import 'package:warqatek/services/activation_service.dart';
import 'package:warqatek/services/cloud/cloud_clients.dart';
import 'package:warqatek/services/cloud/transport.dart';
import 'package:warqatek/services/license_service.dart';
import 'package:warqatek/widgets/connection_check.dart';

import '../services/test_keys.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final endpoint=CloudTransport.endpoint.resolve('/api/v1/test');
  final code='lic_${'d'*48}';
  final projectKey='ecp_${'a'*64}';
  late HttpServer server;
  late CloudTransport client;
  late LicenseService service;
  late FakeLicenseStorage store;
  late DateTime now;
  late List<String> calls;
  late void Function(HttpRequest) reply;
  late HttpOverrides? overrides;

  setUp(() async {
    overrides=HttpOverrides.current;
    HttpOverrides.global=null;
    server=await HttpServer.bind(InternetAddress.loopbackIPv4,0);
    client=CloudTransport(timeout:const Duration(seconds:2))
      ..loopback=Uri(scheme:'http',host:server.address.address,port:server.port);
    calls=[];
    server.listen((req) async {
      await req.drain<void>();
      calls.add(req.uri.path.split('/').last);
      try {
        reply(req);
        await req.response.close();
      } on SocketException {
        // The cancellation test deliberately closes the socket.
      }
    });
    store=FakeLicenseStorage();
    store.data['wq_device_id']='fake-machine';
    now=DateTime.now().toUtc();
    service=LicenseService.forTesting(storage:store,clock:()=>now);
    ActivationService.debugOverrideLicenseService(service);
    CloudClients.debugUse(client:client,publicKey:projectKey);
  });

  tearDown(() async {
    CloudClients.debugReset();
    ActivationService.debugReset();
    client.close();
    await server.close(force:true);
    HttpOverrides.global=overrides;
  });

  int seconds()=>now.millisecondsSinceEpoch ~/ 1000;
  Map<String,Object?> grant({String mode='device'}) => {
    'ok':true,'active':true,'server_time':seconds(),'features':['pro'],
    'grants':[{'features':['pro'],'mode':mode,'expires':seconds()+86400}],
  };

  test('status is read only and start is explicit and installation bound',() async {
    final bindings=<String>{};
    reply=(r) {
      final start=r.uri.path.endsWith('/start');
      final binding=r.headers.value('x-installation-key') ?? '';
      expect(binding.length == 64,true);
      bindings.add(binding);
      expect(r.headers.value('x-hardware-fingerprint')?.length,64);
      expect(r.headers.value('user-agent'),CloudTransport.agent);
      r.response.write(jsonEncode({
        'ok':true,'state':start?'active':'eligible','server_time':seconds(),
        'days':7,'features':['pro'],'remaining_seconds':start?604800:0,
        'created':start,'started':start?seconds():null,'expires':start?seconds()+604800:null,
      }));
    };
    await service.refreshServer();
    expect(service.state,DesktopAccess.eligible);
    expect(service.previouslyConfirmed,false);
    expect(calls,['status']);
    await service.syncTrialWithServer(start:true);
    expect((await service.checkEntitlement(force:true)).trialDaysRemaining,7);
    expect(service.state,DesktopAccess.trialActive);
    expect(bindings.length,1);
    await service.syncTrialWithServer(start:true);
    expect(calls,['status','start']);
    client.close();
    await service.refreshServer();
    expect(service.state,DesktopAccess.offlineValid);
    now=now.add(const Duration(days:7));
    await service.refreshServer();
    expect(service.state,DesktopAccess.offlineExpired);
    now=now.subtract(const Duration(days:2));
    expect((await service.checkEntitlement(force:true)).isSubscriptionActive,false);
    expect(service.state,DesktopAccess.clockError);
  });

  test('paid activation stores no raw code and revocation is authoritative',() async {
    reply=(r)=>r.response.write(jsonEncode(grant()));
    expect(await ActivationService.activate(code,'fake-machine'),ActivationOutcome.success);
    expect(store.data.containsValue(code),false);
    await service.checkEntitlement();
    expect(service.state,DesktopAccess.activated);
    reply=(r)=>r.response.write(jsonEncode(grant(mode:'trial')));
    await service.refreshServer();
    expect(service.state,DesktopAccess.revoked);
    expect(calls,['redeem','check']);
  });

  for (final pair in {'invalid_invite':ActivationOutcome.invalid,'already_bound':ActivationOutcome.alreadyInUse,
    'inactive_license':ActivationOutcome.licenseEnded}.entries) {
    test('API rejection ${pair.key}',() async {
      reply=(r) {r.response.statusCode=403; r.response.write(jsonEncode({'ok':false,'code':pair.key}));};
      expect(await ActivationService.activate(code,'fake-machine'),pair.value);
      // SDK 2.4.0 checks the licence once after invalid_invite before
      // reporting a wrong code; other refusals are final at once.
      expect(calls,pair.key=='invalid_invite' ? ['redeem','check'] : ['redeem']);
      expect(await service.licenseKey,isNull);
    });
  }

  test('lost redemption checks the seat without repeating the mutation',() async {
    reply=(r) {
      if (r.uri.path.endsWith('/redeem')) {r.response.statusCode=503;return;}
      r.response.write(jsonEncode(grant()));
    };
    expect(await ActivationService.activate(code,'fake-machine'),ActivationOutcome.success);
    expect(calls,['redeem','check']);
  });

  for (final pair in {403:CloudIssue.blocked,429:CloudIssue.throttled,503:CloudIssue.unavailable,
      200:CloudIssue.malformed,302:CloudIssue.redirect,407:CloudIssue.proxy}.entries) {
    test('response ${pair.key} maps safely and only reads retry',() async {
      reply=(r) {
        r.response.statusCode=pair.key;
        if (pair.key==429) r.response.headers.set('Retry-After','37');
        r.response.write('<html>maintenance</html>');
      };
      await expectLater(client.get(endpoint),throwsA(isA<CloudFailure>()
        .having((e)=>e.issue,'issue',pair.value)
        .having((e)=>e.retrySeconds,'delay',pair.key==429 ? 37 : null)));
      expect(calls.length,pair.key==503?2:1);
    });
  }

  test('server date detects a wrong computer clock',() async {
    reply=(r) {
      r.response.headers.date=now.add(const Duration(hours:2));
      r.response.write('{}');
    };
    await expectLater(client.get(endpoint),throwsA(isA<CloudFailure>().having((e)=>e.issue,'issue',CloudIssue.clock)));
    expect(client.skew?.inMinutes,greaterThan(110));
  });

  test('bounds response size',() async {
    reply=(r)=>r.response.write('x'*(CloudTransport.maxBytes+1));
    await expectLater(client.post(endpoint),throwsA(isA<CloudFailure>().having((e)=>e.issue,'issue',CloudIssue.oversized)));
  });

  test('timeout is bounded with no replay of a write',() async {
    final slow=await HttpServer.bind(InternetAddress.loopbackIPv4,0);
    slow.listen((_) {});
    final short=CloudTransport(timeout:const Duration(milliseconds:150))
      ..loopback=client.loopback!.replace(port:slow.port);
    try {
      await expectLater(short.post(endpoint),throwsA(isA<CloudFailure>().having((e)=>e.issue,'issue',CloudIssue.timeout)));
    } finally {
      short.close();
      await slow.close(force:true);
    }
  });

  test('manual proxy, bypass, certificate and clock advice',() {
    expect(WindowsProxy.resolve(endpoint,'http=p:80;https=p:443',null),'PROXY p:443');
    expect(WindowsProxy.resolve(endpoint,'p:443','*.almhdy24.com'),'DIRECT');
    final l=AppLocalizations('ar');
    expect(CloudFailure.from(HandshakeException()).issue,CloudIssue.tls);
    expect(l.cloudError(const CloudFailure(CloudIssue.tls)),contains('شهادة'));
    expect(l.cloudError(const CloudFailure(CloudIssue.clock)),contains('تاريخ'));
    expect(CloudTransport.retryAfter(HttpDate.format(now.add(const Duration(seconds:25))),now),inInclusiveRange(24,25));
  });

  test('reports redact identifiers and use controlled fields',() {
    final report=safeReport([(title:'TLS',detail:'$projectKey $code ${'a'*64}',passed:true)]);
    expect(report.contains(projectKey) || report.contains(code) || report.contains('a'*64),false);
    expect(report,contains('TLS'));
  });

  test('authenticated config check is read-only and contains no licence identity',() async {
    reply=(r) {
      expect(r.method,'GET');
      expect(r.uri.queryParameters['platform'],'windows');
      expect(r.headers.value('x-project-key') == projectKey,true);
      expect(r.headers.value('x-installation-key') == null,true);
      r.response.write(jsonEncode({'ok':true,'revision':1,'values':{},'status':{}}));
    };
    await CloudClients.probe(client);
    expect(calls,['config']);
  });

  test('closing the transport cancels new calls',() async {
    client.close();
    await expectLater(client.get(endpoint),throwsA(isA<CloudFailure>().having((e)=>e.issue,'issue',CloudIssue.cancelled)));
    expect(calls,isEmpty);
  });

  test('old local markers confer no rights',() async {
    store.data['wq_trial_start']=now.toIso8601String();
    store.data['wq_last_launch']=now.toIso8601String();
    expect((await service.checkEntitlement()).isSubscriptionActive,false);
    expect(service.state,DesktopAccess.undecided);
  });

  test('guard strict origin, certificate validation and server-only trials',() async {
    for (final target in [endpoint.replace(scheme:'http'),endpoint.replace(host:'example.invalid'),
        endpoint.replace(port:8443),endpoint.replace(userInfo:'user')]) {
      await expectLater(client.get(target),throwsA(isA<CloudFailure>()));
    }
    for (final root in ['lib','packages/elmahdi_cloud/lib']) {
      for (final file in Directory(root).listSync(recursive:true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) continue;
        final content=file.readAsStringSync();
        expect(RegExp(r'badCertificateCallback|onBadCertificate|wq_trial_start|wq_last_launch|wq_trial_server_start|LocalOnlyTrialAuthority|14-day free trial|14 يوماً').hasMatch(content),false,reason:file.path);
      }
    }
    expect(calls,isEmpty);
  });
}
