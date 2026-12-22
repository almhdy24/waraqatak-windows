import 'package:elmahdi_cloud/elmahdi_cloud.dart' as sdk;
import 'package:flutter/services.dart' show rootBundle;

import '../../core/constants/cloud_config.dart';

enum ConfigStatus { missing, invalid, wrongApp, endpoint, permissions, valid }

/// Only validated values reach the client factory. No parser text is logged.
class CloudConfigFile {
  CloudConfigFile._();

  static const String assetPath = 'assets/elmahdi-services.json';
  static ConfigStatus status = ConfigStatus.missing;
  static const _services = {'config', 'licenses'};
  static const _required = {
    'config.read', 'licenses.use', 'notices.read', 'events.write',
    'feedback.write', 'crash.write',
  };
  static const _allowed = {..._required, 'flags.read', 'push.register', syncScope};

  /// Optional: device sync over the relay (contract 8.2).
  static const syncScope = 'sync.use';

  static Future<void> load({Future<String> Function(String path)? loadAsset}) async {
    AppCloudConfig.applyFile(null);
    status = ConfigStatus.missing;
    final String text;
    try {
      text = await (loadAsset ?? rootBundle.loadString)(assetPath);
    } on FormatException {
      status = ConfigStatus.invalid;
      return;
    } catch (_) {
      return;
    }
    status = ConfigStatus.invalid;
    try {
      final c = sdk.CloudConfig.fromJson(text);
      if (c.platform != 'windows' || c.app != AppCloudConfig.appId ||
          c.clientId != 'com.elmahdi.waraqatak.windows' ||
          c.project != AppCloudConfig.project || c.environment != AppCloudConfig.environment) {
        status = ConfigStatus.wrongApp;
        return;
      }
      if (c.apiBase.toString() != '${AppCloudConfig.apiBaseUrl}/api/v1/') {
        status = ConfigStatus.endpoint;
        return;
      }
      if (!c.services.containsAll(_services) || !_services.containsAll(c.services) ||
          !c.scopes.containsAll(_required) || !_allowed.containsAll(c.scopes)) {
        status = ConfigStatus.permissions;
        return;
      }
      AppCloudConfig.applyFile(CloudFileValues(
        project: c.project,
        environment: c.environment,
        app: c.app,
        publicKey: c.publicKey,
        origin: c.origin,
        syncScope: c.scopes.contains(syncScope),
      ));
      status = ConfigStatus.valid;
    } catch (_) {
      status = ConfigStatus.invalid;
    }
  }
}
