import 'package:elmahdi_cloud/elmahdi_cloud.dart' as sdk;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../core/constants/cloud_config.dart';

/// Reads the bundled app config file (docs/CLOUD-CONFIG.md in the cloud repo)
/// with the SDK's strict reader and hands plain values to [AppCloudConfig].
class CloudConfigFile {
  CloudConfigFile._();

  static const String assetPath = 'assets/elmahdi-services.json';

  /// Reads the file once at startup. A missing, placeholder or invalid file
  /// leaves the app unconfigured; it never breaks startup. [loadAsset] is
  /// injectable for tests.
  static Future<void> load({Future<String> Function(String path)? loadAsset}) async {
    try {
      final text = await (loadAsset ?? rootBundle.loadString)(assetPath);
      final c = sdk.CloudConfig.fromJson(text);
      if (c.platform != 'windows' || c.app != AppCloudConfig.appId ||
          c.project != AppCloudConfig.project || c.environment != AppCloudConfig.environment ||
          c.apiBase.toString() != '${AppCloudConfig.apiBaseUrl}/api/v1/') {
        AppCloudConfig.applyFile(null);
        return;
      }
      AppCloudConfig.applyFile(CloudFileValues(
        project: c.project,
        environment: c.environment,
        app: c.app,
        publicKey: c.publicKey,
        origin: c.origin,
      ));
    } catch (e) {
      AppCloudConfig.applyFile(null);
      if (kDebugMode) {
        debugPrint('Cloud config file not used: ${e is sdk.CloudConfigError ? e.reason : e.runtimeType}');
      }
    }
  }
}
