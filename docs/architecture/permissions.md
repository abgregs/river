# Architecture: Permissions

Three permissions are required for River to work end-to-end. macOS surfaces them as three separate toggles in System Settings → Privacy & Security and treats them independently. Conflating them — or falling back from one to another — silently breaks the app.

This doc covers what each permission means to the user and the rules around requesting them. The mechanics of checking and using each permission are owned by the corresponding [Capability](capabilities.md).

## What each permission enables

| Permission | Capability | What it enables | How macOS prompts | Failure mode if missing |
|---|---|---|---|---|
| **Microphone** | `MicrophoneCapability` | Audio capture (`AudioOutputUnitStart`) | Auto-prompts when `AVCaptureDevice.requestAccess` is called | Capability refuses; cycle aborts with a typed error |
| **Input Monitoring** | `InputMonitoringCapability` | Creating the `CGEventTap` | Status via `IOHIDCheckAccess` (no prompt); a `CGEvent.tapCreate` made before the grant shows macOS's keystroke dialog, so the tap waits for the grant. On macOS 27, after an Accessibility grant a fresh River process reads this as granted, System Settings shows its switch on, and the tap hears every app (River Dev, 2026-11-30, planning 0040) | Capability refuses; activation key does nothing |
| **Accessibility** | `AccessibilityCapability` | Posting synthetic key events (`CGEvent.post`) | Programmatically requestable *once* via `AXIsProcessTrustedWithOptions`, then user-driven only | Capability refuses; recording works, but `deliver` throws and the cycle ends with a visible error |

## The Accessibility trap

Two pitfalls specifically around Accessibility — both of which the architecture neutralizes:

1. **`AXIsProcessTrustedWithOptions(... prompt: true)` fires its prompt at most once per app per machine.** If the user dismisses it, the app cannot re-prompt programmatically — and for self-signed dev builds the cdhash changes every build, so the one-shot prompt is unreliable anyway. River never calls it: its dialog can't be closed by the app, and stays behind on the Space the user started from while they grant on System Settings'. Grant deep-links to the Accessibility list. The setup wizard's panel beside System Settings says to switch River on there, and carries River's icon to drag onto the list where River isn't listed: a drag adds River switched on, or turns on the River already listed ([planning 0040](../planning/0040_onboarding-permissions-step.md)). Status itself is read with the non-prompting `AXIsProcessTrusted()`.

2. **Permission detection cannot lie.** Capabilities expose `CapabilityStatus` of `.granted` / `.denied` / `.unknown`. There is no fallback from one permission to another. `.unknown` is macOS's own undetermined answer: Microphone not yet asked (`.notDetermined`), or `IOHIDCheckAccess` reporting unknown; the permission row offers Grant for it, under the same line of use as any other status, and never shows it as granted. **Why:** this replaces "exists for dev builds where TCC reporting is unreliable": a self-signed build was found not to misread its grants, the misread being River's own probe, since removed (see the Skip rule below). See [capabilities.md](capabilities.md).

## How M2 detects status

Status is read with non-prompting APIs and never inferred from a different permission: Microphone via `AVCaptureDevice.authorizationStatus`, Accessibility via `AXIsProcessTrusted()`, Input Monitoring via `IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)` (a true granted/denied/unknown tri-state). Input Monitoring is **not** detected by creating a probe `CGEventTap` — that would breach the [threading invariant](threading-invariant.md). A running River's own `IOHIDCheckAccess` keeps the answer it had at launch, so a status short of granted is read again by a fresh River process (`ListenAccessCheck`), which sees a grant made since; that is macOS's own answer, not one permission read from another. `HotkeyManager` makes the tap once the status is granted, and again on a later grant, so a grant needs no relaunch where a fresh tap can use it. See [capabilities.md](capabilities.md#status-detection) for the full mapping table.

## Onboarding rules

- On every launch, every capability's `status` is checked.
- Until setup is complete, the setup wizard opens, and it opens on Permissions whenever **any** capability's status is not `.granted`, whatever was confirmed before. Not only on hotkey-tap failure. **Why:** even if one capability succeeds (Input Monitoring), the app is non-functional if another (Accessibility) does not. Onboarding's job is to prevent the user from ever reaching a working-but-broken state. After setup, a permission that is lost brings the Settings window forward on Permissions ([../planning/0040_onboarding-model-step.md](../planning/0040_onboarding-model-step.md), decision 8).
- The setup wizard's Permissions step and Settings' Permissions section show the same rows (`PermissionRows`, `PermissionGrants`): a row per capability from `[any Capability]`, rechecked each second while the rows are on screen (`PermissionGrantsDriver`), so a grant made in System Settings shows with no Refresh. Microphone's Grant shows macOS's dialog, which macOS shows only once: after a denial Grant does nothing and a later grant reaches River only on relaunch, a known gap planned in [0041](../planning/0041_microphone-grant-after-denial.md); Accessibility's and Input Monitoring's open their list with River's drag panel beside System Settings, and Input Monitoring has a row only where macOS still requires it ([0040](../planning/0040_onboarding-permissions-step.md)). Where a grant needs a relaunch, River reopens by itself in both windows, and Settings offers Reopen River in its note when it couldn't. **Why:** Settings' rows were "Open System Settings…" for all three, which for Microphone opened a list River isn't on, and showed an unconfirmed status as missing; the maintainer asked for Settings to follow the wizard's flow (2026-11-30).
- The Permissions step has no Skip. The dev-build Skip, compiled out of release builds, was removed on 2026-11-30 ([0040](../planning/0040_onboarding-model-step.md), decision 12). **Why:** its reason, that a self-signed build misreads its grants, no longer held: local builds are signed with River Dev, the misread was River's own probe, since removed (see [distribution.md](distribution.md)), and the fresh-process check read Input Monitoring correctly on River Dev on 2026-11-30; and a Skip could finish setup with permissions missing (maintainer, 2026-11-30).

## Bundle-ID stability is part of the permission story

TCC keys grants by bundle identifier and code signature. If the bundle ID changes (e.g., from missing `Info.plist` to a present one), macOS treats the new bundle as a different app — and the old grants do not transfer. The user sees two entries for "River" and must clean up.

Accessibility status is the `AXIsProcessTrusted()` read alone. It reports on *this running process*, so a stale grant for a different build reads `.denied` honestly. A bundle signed without its identifier, which TCC can trust yet refuse to deliver events for, is prevented at build time by `make verify`'s identifier assertion ([anti-patterns.md](../conventions/anti-patterns.md) #3), not detected at runtime.

Stable bundle ID + stable signing identity prevents the churn. See [distribution.md](distribution.md).

## Related

- [capabilities.md](capabilities.md) — the per-permission modules that implement these rules
- [overview.md](overview.md) — where capabilities sit in the process model
- [../conventions/anti-patterns.md](../conventions/anti-patterns.md) — the "lying permission check" and "onboarding only on hard failure" patterns the capability layer makes impossible
- [../requirements/core-feature.md](../requirements/core-feature.md) — the user-facing onboarding requirements
