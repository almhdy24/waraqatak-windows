# Windows activation and connection contract

Reviewed the local API and SDK source without calling the production service. The source supports the Windows slug through its generic app routes. Deployment, console settings, availability and key permissions remain unverified.

## Console setup

1. Use enabled project `waraqatak`, environment `prod`, app `waraqatak-windows`, platform `windows`, client ID `com.elmahdi.waraqatak.windows`. Enable project services `config` and `licenses`.
2. Enable the required scopes on both the app and its app-specific public client key. Verification uses `licenses.use` and the connection probe uses `config.read`. Notices, feedback, consented events and diagnostics need `notices.read`, `feedback.write`, `events.write` and `crash.write`. Flags fall under config. Windows does not register push. Omit unnecessary `push.register` on future keys. Never add an admin key.
3. Under Licenses → Free trials, select the Windows app, enable trials, choose 1–90 days and include feature `pro`. Disabled is the default. Existing trials can finish after new starts are disabled. For activation issue a device licence with `pro`, hardware pinned to the full fingerprint copied in the app, and a one-time invitation valid for 24 hours. A new installation may require seat release and a new invitation.
4. The operator should confirm the deployed API includes the trial tables and signing configuration. See the reference checkout `elmahdi-fresh/docs/LICENSING.md:7` and `elmahdi-fresh/docs/LICENSING.md:14` for provisioning and database prerequisites. No new endpoint or database change in this app is required.

The services/scopes difference is expected. In the API source under `elmahdi-fresh/api.almhdy24.com/app`, `Cloud/Projects.php:101` checks extra services including feedback, events, crash and notices against both scope lists without requiring corresponding project services. See also `Cloud/Projects.php:304` for trial settings. The SDK reads config metadata. The client factory selects services by use and key availability in `lib/services/cloud/cloud_clients.dart:26`.

## Wire contract

The root is `https://api.almhdy24.com/api/v1/projects/waraqatak/envs/prod/apps/waraqatak-windows/`. The SDK sets X-Project-Key. Licence requests also include X-Installation-Key (random persistent installation secret) and X-Hardware-Fingerprint (SDK SHA-256 over project, environment and a machine-derived identifier). The raw MachineGuid stays on the computer. See `lib/services/license_service.dart:214` and `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:229`.

| Request | Input | Successful JSON response, in addition to ok |
|---|---|---|
| GET config | platform and version query | revision, values, status |
| POST licenses/trial/status | empty JSON object | state, features, started, expires, remaining_seconds, days, server_time |
| POST licenses/trial/start | empty JSON object | same trial fields plus created |
| POST licenses/redeem | code, name | active, features, grants, server_time |
| POST licenses/check | empty JSON object | same access fields |

The SDK uses Unix seconds. A new trial must be eligible and include pro. Active trials need pro and an expiry. Status can also be expired, disabled or converted. Conversion triggers a paid check. Each grant has mode, features and expires. A null paid expiry denotes a perpetual grant. A trial grant in a check never proves paid activation. See `Cloud/Trials.php:79`, `Cloud/Trials.php:105`, `Cloud/Trials.php:138`, `Cloud/Licensing.php:131`, `Cloud/Licensing.php:161` and `packages/elmahdi_cloud/lib/elmahdi_cloud.dart:128`.

The gateway applies IP budgets of 12 for redeem, 6 for trial start and 60 for status, an app budget of 60 for trial start and a daily reservation of 300 for new trials. See `Controllers/Gateway.php:93` and `Controllers/Gateway.php:311`. Trial claims match installation, hardware and account where present. No account is sent by this desktop flow. The server may report invalid_invite for wrong, already consumed, cancelled or expired invitations. Distinct already_bound, hardware_mismatch and inactive_license codes receive separate messages. More specific refusal reasons would need distinct server responses.

## State and offline limits

- On first use the client checks status. Only an explicit button starts a trial. Old local time markers have no effect. Unknown and unreachable installations stay on startup with retry, diagnostics and owner backup controls.
- The secure store caches server status, expiry, last verification, installation identity and a last-seen UTC time. Active access expires at the server end time. A rollback greater than two minutes blocks timed access until corrected. A fresh verified time close to the computer time can repair a future watermark.
- Previously confirmed users retain the free shell after expiry or revocation. They retain access to their data and backups. Android's separate Pro rules for advanced operations including CSV still apply. A network failure preserves a valid grant. The offline limit equals the grant end, with no extra locally granted days. Offline perpetual access cannot learn a revocation until a successful check.
- The API supplies no signed offline lease or independent grace deadline. The cache relies on HTTPS and Windows secure storage. Existing legacy key handling is preserved. A stronger offline guarantee would require a server-issued signed grant bound to installation and fingerprint with issue time, access expiry, offline deadline, entitlement set, key identifier and SDK verification support. Client assertions and local storage alone cannot prevent a privileged local user from changing state.
- The startup source interface reserves future local import options. Phone pairing and cloud data import are outside this build.

See `lib/services/license_service.dart:73`, `lib/services/license_service.dart:382`, `lib/services/license_service.dart:440`, `lib/widgets/startup_gate.dart:21` and `lib/screens/splash_screen.dart:45`.

## Connection review

All production app, licence and feedback SDK clients use the app transport. This covers config, events, crash uploads, notices, feedback and reply reads. Requests require the exact HTTPS host, port 443 and API path. The debug fixture only substitutes a numeric loopback destination. Validation uses the runtime trust store. No certificate exception or redirect is accepted. The response cap is 2 MiB after decoding. A four-second attempt can retry once after randomized delay for a transient failure on reads, including status and check. Mutations are never replayed by this transport. A lost redeem can trigger a read-only check. A 429 or a 503 carrying Retry-After is surfaced to the caller.

The client uses Dart hostname resolution and address fallback. It honors environment proxies and Windows manual proxy and bypass lists. PAC evaluation, automatic discovery and interactive proxy authentication are unsupported. The direct DNS and TCP probes can fail on networks that only allow a proxy even when the authenticated call succeeds. The certificate is the peer leaf after normal validation. Chain success means the TLS handshake validated, without independent chain enumeration. A failed handshake may leave certificate details and server time unavailable. A missing Date header cannot establish clock correctness. Skew over five minutes rejects the response.

See `lib/services/cloud/transport.dart:37`, `lib/services/cloud/transport.dart:67`, `windows/runner/flutter_window.cpp:53`, `lib/widgets/connection_check.dart:21`, `lib/screens/settings_screen.dart:1063` and `lib/screens/license_screen.dart:229`. The report includes the first eight fingerprint characters, version information, certificate metadata and controlled messages. It excludes request headers, machine GUID, raw errors, addresses of proxies and full identifiers.
