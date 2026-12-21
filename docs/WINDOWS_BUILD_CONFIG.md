# Windows release configuration

## Incident

The startup build could resolve the server and validate TLS without a usable app identity. A successful TLS handshake only verifies the server. The authenticated configuration request needs the client credential.

| Evidence | Finding |
|---|---|
| [50773223890](https://github.com/almhdy24/waraqatak-windows/actions/runs/50773223890), commit 1548518, build job 156680808508 | The push to feat/windows-cloud met the branch condition in `1548518:.github/workflows/windows.yml:41`. The job read the earlier single-key Actions secret at `1548518:.github/workflows/windows.yml:43`, updated the tracked template at `1548518:.github/workflows/windows.yml:50` and logged the success marker from `1548518:.github/workflows/windows.yml:52`. There was no dispatch input or file upload. |
| [50850754605](https://github.com/almhdy24/waraqatak-windows/actions/runs/50850754605), commit 5eddd05, build job 156946828959 | The startup branch was in the trigger list but failed the unchanged injection condition at `5eddd05:.github/workflows/windows.yml:43`. GitHub marked configuration skipped. The checked-in asset at this revision was a placeholder. Hash comparisons at `5eddd05:.github/workflows/windows.yml:65` and `5eddd05:.github/workflows/windows.yml:116` only checked equality with that placeholder. Even a matching branch could previously proceed without a secret at `5eddd05:.github/workflows/windows.yml:47`. |

## Previous error paths

These references describe the affected build. The asset loaded at `5eddd05:lib/main.dart:64`. A valid build-time define could previously take precedence at `5eddd05:lib/core/constants/cloud_config.dart:55`. Otherwise an absent or rejected file left the fallback key unusable at `5eddd05:lib/services/cloud/cloud_clients.dart:26`.

| Condition | Source |
|---|---|
| Missing or unreadable asset, empty text, malformed JSON or non-object | `5eddd05:lib/services/cloud/config_file.dart:19`, `5eddd05:lib/services/cloud/config_file.dart:34`, `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:58` |
| Unsupported version, missing or empty required strings including key, invalid list types, wrong kind, server credential, placeholder or invalid client credential | `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:69`, `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:86`, `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:95` |
| Bad slugs, unsupported platform, excessive client ID length, malformed base, invalid path, non-HTTPS origin, credentials, query or fragment | `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:96`, `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:101`. The app's fixed base also rejected the SDK's local HTTP exception. |
| Wrong app, platform, project, environment or API base | `5eddd05:lib/services/cloud/config_file.dart:21`. The old app did not check exact client ID. |
| Invalid scope syntax, server-only scopes or invalid generation date | `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:107`. Missing individual services or scopes in otherwise valid lists did not cause the old local error. A server authorization failure could follow. |
| No client for trial status, activation, online licence verification or configuration probe | `5eddd05:lib/services/license_service.dart:449`, `5eddd05:lib/services/activation_service.dart:239`, `5eddd05:lib/services/activation_service.dart:417`, `5eddd05:lib/services/activation_service.dart:445`, `5eddd05:lib/services/cloud/cloud_clients.dart:45` |
| Other uses of the same generic error | Secure storage or missing expiry at `5eddd05:lib/services/license_service.dart:464`, `5eddd05:lib/services/license_service.dart:475`, `5eddd05:lib/services/license_service.dart:482` and `5eddd05:lib/services/activation_service.dart:447`. Fingerprint or missing configuration at `5eddd05:lib/widgets/connection_check.dart:65` and `5eddd05:lib/widgets/connection_check.dart:89`. Rejected transport destination or invalid test substitution at `5eddd05:lib/services/cloud/transport.dart:93` and `5eddd05:lib/services/cloud/transport.dart:122`. |
| Duplicate display | The independent startup check at `5eddd05:lib/widgets/startup_gate.dart:156` and activation result at `5eddd05:lib/widgets/activation_key_input_widget.dart:185` both used `5eddd05:lib/localization/desktop_cloud_strings.dart:43`. The old authenticated result was further down the report at `5eddd05:lib/widgets/connection_check.dart:103`. |

## Release procedure

Workflow references below point to the verified configuration fix in [run 50895286005](https://github.com/almhdy24/waraqatak-windows/actions/runs/50895286005). The installer branch adds wizard checks around these steps.

Export the Windows app configuration from the console. Keep it out of the checkout. In Termux, from the Windows repository, set the repository secret from the downloaded file. Repeat only for rotation or a corrected export.

```sh
gh secret set ELMAHDI_SERVICES_JSON < /sdcard/Download/elmahdi-windows.json
```

Start a **new** workflow run after updating the secret. No admin credential, workflow input or manual editing of an installed file is required. The exported client credential necessarily ships in the app. Its app binding and limited permissions matter. Never publish the JSON or include it in support reports.

- The tracked-file guard runs at `ed865eb:.github/workflows/windows.yml:23`. Only non-build jobs receive the offline fixture at `ed865eb:.github/workflows/windows.yml:26`. Every build uses the complete secret at `ed865eb:.github/workflows/windows.yml:32`. Missing, empty and invalid inputs fail before Flutter builds anything.
- The shared validator at `tool/windows_config.py:38` checks the schema, Windows identity, fixed HTTPS API, client credential shape, timestamp and project services. The six required scopes cover configuration, licensing, feedback, notices, analytics and crash reporting. Flags and push scopes are optional. Windows never registers push. This is a structural check. It cannot determine whether the console has revoked an otherwise valid credential.
- The build validates the release directory at `ed865eb:.github/workflows/windows.yml:62`, the actual portable archive at `ed865eb:.github/workflows/windows.yml:111` and the silent installation at `ed865eb:.github/workflows/windows.yml:120`. All must match the injected bytes at `tool/windows_config.py:86`. The separate smoke copy at `ed865eb:.github/workflows/windows.yml:70` omits the asset so startup cannot call production. The release directory is unchanged. The smoke screenshot intentionally demonstrates the incomplete-installation path.
- The runtime classifies missing, invalid, wrong identity, endpoint and permission errors at `lib/services/cloud/config_file.dart:21`. It accepts only the bundled asset. The first-run screen at `lib/widgets/startup_gate.dart:146` shows one installation message and offers support and diagnostics. Backup controls remain available.
- Connection check at `lib/widgets/connection_check.dart:40` shows configuration and authenticated access first. For valid input, it shows only approved identity metadata, the host, a four-character key prefix and length. Missing configuration fails both rows even before running network checks. The read-only SDK request at `lib/widgets/connection_check.dart:114` runs only after the user starts the check. Copy report uses the same rows at `lib/widgets/connection_check.dart:143`.
