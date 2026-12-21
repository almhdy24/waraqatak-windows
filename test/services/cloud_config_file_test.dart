import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:warqatek/core/constants/cloud_config.dart';
import 'package:warqatek/services/cloud/cloud_clients.dart';
import 'package:warqatek/services/cloud/config_file.dart';

final _goodKey = 'ecp_${'a1' * 32}';

String _file({String? key, String project = 'waraqatak'}) =>
    '''
{
  "version": 1,
  "kind": "elmahdi-cloud-app-config",
  "project": "$project",
  "environment": "prod",
  "app": "waraqatak-windows",
  "platform": "windows",
  "client_id": "com.elmahdi.waraqatak.windows",
  "api_base": "https://api.almhdy24.com/api/v1/",
  "public_key": "${key ?? _goodKey}",
  "services": ["config", "licenses"],
  "scopes": ["config.read", "licenses.use", "crash.write", "events.write", "notices.read", "feedback.write"],
  "generated_at": "2026-12-20T00:00:00.000Z"
}
''';

void main() {
  tearDown(() {
    AppCloudConfig.debugUseFile(null);
    CloudClients.debugReset();
  });

  test('a valid file supplies the key, identity and origin', () async {
    await CloudConfigFile.load(loadAsset: (_) async => _file());
    expect(AppCloudConfig.file, isNotNull);
    expect(AppCloudConfig.publicKey == _goodKey, isTrue);
    expect(CloudConfigFile.status, ConfigStatus.valid);
    expect(AppCloudConfig.isConfigured, isTrue);
    expect(AppCloudConfig.activeApp, 'waraqatak-windows');
    expect(AppCloudConfig.activeOrigin?.host, 'api.almhdy24.com');
    expect(CloudClients.isConfigured, isTrue);
    expect(CloudClients.app, isNotNull);
  });

  test('offline test fixture cannot create any network clients', () async {
    final text = File('test/fixtures/elmahdi-services.placeholder.json').readAsStringSync();
    await CloudConfigFile.load(loadAsset: (_) async => text);
    expect(AppCloudConfig.activeApp, 'waraqatak-windows');
    expect(CloudClients.app, isNull);
    expect(CloudClients.feedback(installationKey: 'a' * 64), isNull);
    expect(CloudClients.licenses(installationKey: 'a' * 64), isNull);
  });

  test('the placeholder file never breaks startup and stays offline', () async {
    final placeholder = _file(key: 'ecp_SET_AT_BUILD_TIME_REPLACE_WITH_THE_CONSOLE_FILE');
    await CloudConfigFile.load(loadAsset: (_) async => placeholder);
    expect(AppCloudConfig.file, isNull);
    expect(AppCloudConfig.publicKey, AppCloudConfig.placeholderKey);
    expect(AppCloudConfig.isConfigured, isFalse);
    expect(CloudClients.app, isNull);
    expect(CloudClients.licenses(installationKey: 'a' * 64), isNull);
  });

  test('missing, malformed and server-key files fall back without throwing',
      () async {
    for (final loader in <Future<String> Function(String)>[
      (_) async => throw Exception('asset not found'),
      (_) async => 'not json',
      (_) async => _file(key: 'ecs_${'b2' * 32}'),
      (_) async => _file(project: 'Bad Project'),
      (_) async => _file().replaceFirst('https://','http://'),
      (_) async => _file().replaceFirst('api.almhdy24.com','example.invalid'),
      (_) async => _file().replaceFirst('waraqatak-windows','other'),
    ]) {
      await CloudConfigFile.load(loadAsset: loader);
      expect(AppCloudConfig.file, isNull);
      expect(AppCloudConfig.isConfigured, isFalse);
    }
  });

  test('missing file is distinct from empty or malformed data', () async {
    await CloudConfigFile.load(loadAsset: (_) async => throw const FileSystemException());
    expect(CloudConfigFile.status,ConfigStatus.missing);
    for (final text in ['', 'not json', _file(key:''), _file(key:AppCloudConfig.placeholderKey),
      _file().replaceFirst('https://','http://')]) {
      await CloudConfigFile.load(loadAsset: (_) async => text);
      expect(CloudConfigFile.status,ConfigStatus.invalid);
      expect(CloudClients.isConfigured,isFalse);
    }
  });

  test('rejects cross-app, platform, client, environment and service mismatches', () async {
    for (final text in [_file(project:'other'), _file().replaceFirst('waraqatak-windows','other'),
      _file().replaceFirst('"windows"','"android"'), _file().replaceFirst('prod','stage'),
      _file().replaceFirst('com.elmahdi.waraqatak.windows','other')]) {
      await CloudConfigFile.load(loadAsset: (_) async => text);
      expect(CloudConfigFile.status,ConfigStatus.wrongApp);
      expect(CloudClients.isConfigured,isFalse);
    }
    for (final text in [_file().replaceFirst('"licenses"','"other"'),
        _file().replaceFirst('licenses.use','flags.read')]) {
      await CloudConfigFile.load(loadAsset: (_) async => text);
      expect(CloudConfigFile.status,ConfigStatus.permissions);
    }
    await CloudConfigFile.load(loadAsset: (_) async => _file().replaceFirst('api.almhdy24.com','example.invalid'));
    expect(CloudConfigFile.status,ConfigStatus.endpoint);
  });

  test('a failed reload clears a previously loaded file', () async {
    await CloudConfigFile.load(loadAsset: (_) async => _file());
    await CloudConfigFile.load(loadAsset: (_) async => 'not json');
    expect(AppCloudConfig.isConfigured, isFalse);
  });

  test('the bundled asset is declared in pubspec.yaml', () {
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('- assets/elmahdi-services.json'));
  });
}
