# Windows progress

1. Compared staged desktop source with main 9e0e076 and SDK tag. See WINDOWS_STATE.md.

2. Ported 1.6.2+38 and SDK 2.3.0, Windows config and MachineGuid. No push registration. Drive hidden and initialization blocked. Baseline main was populated concurrently with eb6d14b and legacy notes cf6291c.

3. Reused the Windows runner, HID and FFI changes. Added desktop exports, PDF preview, shortcuts, bounded overlays, PC licence text and inbox refresh. Baseline run 50756585185 built but failed the missing SQLite DLL check. Removed the system-only hook. Feature CI started in parallel with the remaining checks.

4. Recorded design questions only in WINDOWS_SECURITY_AND_SYNC_PLAN.md.

5. Added desktop navigation, MachineGuid, scanner and encrypted envelope tests plus Android cloud config, consent, whitelist, messages, guard and SQLite suites.
