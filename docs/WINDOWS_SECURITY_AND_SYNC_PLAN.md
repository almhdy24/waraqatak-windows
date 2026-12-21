# Future phone and PC linking

No pairing, sync, discovery, remote access or entitlement sharing is implemented. Windows has its own trial and licence. A backup is a point-in-time replacement, never a merge.

| Decision still open | Options and risks to review |
|---|---|
| Connectivity | Local network for nearby machines, Bluetooth for offline proximity or a hosted API for remote use. Compare firewall prompts, reliability, range, server exposure and operating costs. Proximity alone does not authorize access. |
| Transport and storage | Evaluate authenticated encryption with established libraries, TLS and peer authentication. Decide whether a relay must be unable to read payloads, how devices protect keys at rest and how keys rotate after loss. |
| Authorization | Who can approve another PC and confirm the intended device and workspace? Consider explicit owner approval, device lists, per-role scope, audit history and recovery for a lost phone. |
| Revocation | Decide how to block future access and invalidate sessions. Define maximum offline access, how revocation reaches disconnected peers and what to do with already copied data. |
| Data boundary | Choose among read-only reports, selected catalogs or transactional records. Evaluate attachments separately. Exclude credentials, PINs, installation keys, private support replies, local settings and diagnostic consent. |
| Conflicts | Compare single-writer ownership with explicit reconciliation. Establish stable record identities, duplicate prevention, deletion history, version compatibility and handling for concurrent edits. Preserve posted journals, period locks, inventory, payments, approvals and reversals. Do not silently overwrite accounting history. |
| Entitlements | Determine whether a phone purchase enables one or multiple PCs, who checks seat limits, and what happens on expiry, offline use, transfer or revocation. Keep licence eligibility distinct from permission to view business data. |

Before implementation, agree on threats, privacy disclosures, recovery, minimum compatible versions and acceptance tests for lost devices, replay, partial transfers, schema upgrades and accounting invariants.
