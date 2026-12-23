import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:warqatek/localization/app_localizations.dart';
import 'package:warqatek/localization/desktop_cloud_strings.dart';
import 'package:warqatek/localization/license_strings.dart';
import 'package:warqatek/services/cloud/cloud_clients.dart';
import 'package:warqatek/services/license_service.dart';
import 'package:warqatek/widgets/connection_check.dart';
import 'package:warqatek/widgets/startup_gate.dart';

void main() {
  final l=AppLocalizations('ar');
  for (final size in [const Size(1024,600),const Size(1366,768)]) {
    for (final online in [false,true]) {
      testWidgets('RTL first run $size online=$online', (tester) async {
        tester.view.physicalSize=size;
        tester.view.devicePixelRatio=1;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          CloudClients.debugReset();
          LicenseService.instance
            ..invalidateCache()
            ..canStartTrial = false
            ..lastOfferedTrial = false
            ..connectionFailure = null;
        });
        FlutterSecureStorage.setMockInitialValues({'wq_device_id':'test-machine','wq_device_model_cache':'test'});
        final paths=<String>[];
        CloudClients.debugUse(publicKey:online ? 'ecp_${'a'*64}' : '',
          client:MockClient((req) async {
            paths.add(req.url.path.split('/').last);
            if (paths.last=='redeem') return http.Response('{"ok":false,"code":"invalid_invite"}',403);
            // The licence check after invalid_invite (SDK 2.4.0), shaped like
            // the server's answer for an installation that holds nothing.
            if (paths.last=='check') {
              return http.Response(jsonEncode({'ok':true,'active':false,'features':<String>[],'grants':<Object>[],
                'server_time':DateTime.now().millisecondsSinceEpoch~/1000}),200);
            }
            return http.Response(jsonEncode({
              'ok':true,'state':'eligible','days':7,'features':['pro'],
              'remaining_seconds':0,'server_time':DateTime.now().millisecondsSinceEpoch~/1000,
            }),200);
          }));
        await tester.pumpWidget(const MaterialApp(
          locale:Locale('ar'),supportedLocales:[Locale('ar')],
          localizationsDelegates:GlobalMaterialLocalizations.delegates,
          home:StartupGate()));
        await tester.pumpAndSettle();
        expect(tester.takeException(),isNull);
        expect(find.text(l.firstStart),findsOneWidget);
        expect(find.text(l.importData),findsOneWidget);
        expect(find.text(l.startServerTrial),online ? findsOneWidget : findsNothing);
        expect(paths,online ? ['status'] : isEmpty);
        if (online) {
          await tester.enterText(find.byType(TextField),'lic_${'a'*48}');
          await tester.pump();
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          // SDK 2.4.0: an invalid_invite answer is followed by read-only
          // licence checks (a code this installation already redeemed is not
          // reported as wrong); the code itself is redeemed exactly once.
          expect(paths,['status','redeem','check']);
          final afterActivation=List.of(paths);
          expect(find.text(l.activationInvalidKey),findsOneWidget);
          // Removing the configuration must also remove a stale trial offer.
          CloudClients.debugUse(publicKey:'');
          await tester.ensureVisible(find.text(l.retry));
          await tester.pumpAndSettle();
          await tester.tap(find.text(l.retry));
          await tester.pumpAndSettle();
          expect(find.text(l.startServerTrial),findsNothing);
          expect(paths,afterActivation);
        }
        expect(find.text(l.incompleteInstall),findsOneWidget);
        expect(find.text(l.retry),findsNothing);
        expect(find.text(l.supportAndContact),findsOneWidget);
        expect(find.text(l.saveBackupTo),findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.ensureVisible(find.text(l.connectionCheck));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l.connectionCheck));
        await tester.pumpAndSettle();
        expect(find.byType(ConnectionCheckPage),findsOneWidget);
        expect(find.text(l.copyReport),findsOneWidget);
        for (final title in [l.configTitle,l.apiTitle]) {
          final tile = find.ancestor(of:find.text(title),matching:find.byType(ListTile));
          final icon = tester.widget<Icon>(find.descendant(of:tile,matching:find.byIcon(Icons.error_outline)));
          expect(icon.color,Theme.of(tester.element(tile)).colorScheme.error);
        }
        expect(find.text(l.noConfig),findsOneWidget);
        expect(find.text(l.skippedApi),findsOneWidget);
        expect(tester.takeException(),isNull);
      });
    }
  }
}
