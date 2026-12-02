# Architecture: Capabilities

A **Capability** is a small module that owns both:

1. The macOS permission check (granted / denied / unknown — never a lie).
2. The OS call that the permission gates.

There is one capability per required permission. Higher-level managers depend on capabilities, not on the OS APIs directly. **Why:** unifying the check with the use makes permission honesty a structural property — code can't accidentally call `CGEvent.post` without going through `AccessibilityCapability`, which means it can't accidentally skip the check.

This collapses three otherwise-separate concerns into one pattern: permission detection, permission requests, and the use of the permission. The previous-generation design kept these in three different places and paid for it in silent failures and inaccurate onboarding.

## The capabilities

| Capability | What it gates | OS API it wraps |
|---|---|---|
| `MicrophoneCapability` | Audio capture | `AVCaptureDevice.requestAccess(.audio)` + `AudioOutputUnitStart` (a HAL output unit pinned to the chosen device) |
| `InputMonitoringCapability` | Global event taps | `CGEvent.tapCreate(..., options: .listenOnly)` — observe-only, never modifies/consumes input ([0006](../planning/0006_runtime-security-hardening.md)) |
| `AccessibilityCapability` | Posting synthetic events to other apps | `CGEvent.post(...)` (synthesized Unicode keystrokes for text insertion — planning 0011), plus the read-only focused-element role read behind the insertion guard (`AXUIElementCopyAttributeValue` — see [river-pipeline.md](river-pipeline.md)) |

## Common interface

```swift
enum CapabilityStatus: Equatable {
    case granted
    case denied
    case unknown          // macOS's own undetermined answer (Microphone not yet asked, IOHIDCheckAccess unknown)
}

@MainActor
protocol Capability: AnyObject {
    var displayName: String { get }                      // "Accessibility"
    var usageSummary: String { get }                     // its use, in one line, in Settings and setup
    var needsRelaunchAfterGrant: Bool { get }            // a grant is used only once River reopens
    var status: AnyPublisher<CapabilityStatus, Never> { get }
    var currentStatus: CapabilityStatus { get }          // sync accessor for tests + AppKit gates
    func recheck() async                                  // re-query the status API
    func requestGrant() async                             // Grant button action (see default below)
    func openSystemSettings()                             // for capabilities that can't auto-prompt
}

// Default extension: `needsRelaunchAfterGrant` is false and `requestGrant()` calls
// `openSystemSettings()`. Microphone overrides `requestGrant()` to fire the TCC
// auto-prompt (`AVCaptureDevice.requestAccess`); Accessibility and Input
// Monitoring use the default (deep-link to System Settings for a manual add).
```

Each capability also exposes the specific action it gates as a typed method. For example:

```swift
@MainActor
final class AccessibilityCapability: Capability {
    // ... Capability conformance ...

    /// Post a synthetic key event. Throws if the capability is not granted
    /// or if the action silently no-ops (TCC bundle-misidentification case).
    func postKeyEvent(_ event: CGEvent) throws
}
```

**Only `AccessibilityCapability` calls `CGEvent.post`. Only `MicrophoneCapability` starts the capture unit. Only `InputMonitoringCapability` creates the tap.** This is the layer's core rule (`AGENTS.md` rule 3).

**Only `HotKeyRegistry` calls `RegisterEventHotKey`, `UnregisterEventHotKey` and their `InstallEventHandler`.** It is not a capability, because hot keys need no permission, but it follows the same one-owner rule: every River hot key is registered with `kEventHotKeyExclusive`, each registration's result comes back typed (`.registered`, `.takenByAnotherApp` for `eventHotKeyExistsErr`, `.refused(OSStatus)`), and presses and releases come out as one `HotKeyEvent` stream, as `InputMonitoringCapability` emits `TapEvent`. The Carbon calls are injected, so no test registers a real hot key. `HotkeyManager` reads both streams ([../requirements/activation-key-and-mode.md](../requirements/activation-key-and-mode.md)). Its `probe` registers a combination and releases it at once. `SystemShortcuts` is likewise the one place River reads `CopySymbolicHotKeys`, macOS's own shortcut list. `HotkeyManager.availability(of:for:)` asks both, after River's other shortcuts (each `RiverShortcut` row's keys now), and answers the Settings recorder with a typed `ShortcutAvailability`; while River holds the row's own combination, its own registration answers instead of a probe, which would read River's hot key as another app's. River holds up to five hot keys: the dictation combination, Paste last, Copy last and Toggle live text, and Esc only while a recording runs. The recorder words each answer (`RecorderLine`).

`MicrophoneCapability` captures through a HAL output unit (`kAudioUnitSubType_HALOutput`, input element enabled, output element disabled) pinned to one device before it initialises. The device comes from `InputDeviceSelection`: the system default input, unless that is a Bluetooth device, in which case the built-in microphone, so a headset is never pulled into call mode and keeps its playback quality (warm-microphone spec, decision 4). A pinned unit does not follow the default, so the capability listens to the HAL for default-input and device-list changes and for the pinned device's sample rate and liveness. It re-pins when the selection names a different device, restarts on the same device when its sample rate changes, and runs once per burst of HAL notifications. `AVAudioEngine` was replaced because its input node binds the system default before any pin can take effect. The unit's lifetime is `AudioCaptureManager`'s to decide: it runs for the recording, or between recordings too while the microphone is ready ([river-pipeline.md](river-pipeline.md), "The ready microphone and the pre-roll"); the capability reports whether a unit is actually running (`isCapturing`) so a press can tell a ready unit from one that failed to start.

## Status detection

Each capability's `recheck()` queries the most authoritative *non-prompting* status API for its permission and maps the result to `CapabilityStatus`:

| Capability | Status API | Mapping |
|---|---|---|
| `MicrophoneCapability` | `AVCaptureDevice.authorizationStatus(for: .audio)` | `.authorized → .granted`; `.denied`/`.restricted → .denied`; `.notDetermined → .unknown` |
| `AccessibilityCapability` | `AXIsProcessTrusted()` | authoritative `Bool` → `.granted` / `.denied` |
| `InputMonitoringCapability` | `IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)`, in this process and, when that is short of granted, in a fresh River process (`ListenAccessCheck`, planning 0040) | true tri-state → `.granted` / `.denied` / `.unknown`, 1:1 |

The mapping functions are `static` and `internal` so tests pin them deterministically without a real TCC grant (see [../conventions/test-seams.md](../conventions/test-seams.md)). Input Monitoring deliberately does **not** probe by creating a throwaway `CGEventTap`: that would call `CGEvent.tapCreate` on the main run loop and violate the [threading invariant](threading-invariant.md). The synthesized-action probe described in *Self-detection* below is the **M7 Accessibility bundle-misidentification detector** — a separate concern from status detection.

## Why "no lying"

A `Capability.status` of `.unknown` is the structural answer to "I'm not sure if Accessibility is really granted." It is never lowered to `.granted` by checking a different permission. **Why:** the previous-generation design's `checkAccessibility()` fell back to `checkInputMonitoring()` when the AX check was unreliable for unsigned dev builds. The result: onboarding showed a green checkmark for Accessibility while the actual paste action silently failed. The single hardest bug to diagnose in this app's lineage. `.unknown` makes the gap visible.

When `.unknown` is the answer, the capability's `recheck()` re-queries the most authoritative status API available (see *Status detection* above) and updates `status`. UI never shows `.unknown` as granted: the permission rows (`PermissionRows`) offer Grant for it, as for `.denied`, under the same line of use. **Why:** this replaces a note, "River couldn't confirm this one.", added for `.unknown`: Microphone reads `.unknown` before River has asked for it, so every new user saw the note on Microphone (maintainer, 2026-12-01).

## How managers consume capabilities

`TextInsertionManager` does not call `CGEvent.post`. It asks `AccessibilityCapability.postKeyEvent(...)`. If the capability throws, the manager surfaces a typed error up to `RiverSession`, which logs and updates state.

```swift
final class TextInsertionManager {
    private let accessibility: AccessibilityCapability
    init(accessibility: AccessibilityCapability) {
        self.accessibility = accessibility
    }

    func deliver(_ text: String, to app: pid_t?) async throws -> Delivery {
        // wait its turn, chunk `text`, then for each chunk while `app` stays in front:
        try accessibility.postKeyEvent(makeUnicodeKeyEvent(chunk, keyDown: true))
        try accessibility.postKeyEvent(makeUnicodeKeyEvent(chunk, keyDown: false))
    }
}
```

Same pattern for `HotkeyManager` ↔ `InputMonitoringCapability` (the capability creates the tap; the manager interprets events) and `AudioCaptureManager` ↔ `MicrophoneCapability` (the capability chooses the device and starts the capture unit; the manager handles buffers).

## Onboarding consumes the capability set

The setup wizard's Permissions step and Settings' Permissions section show the same rows (`PermissionRows` over one `PermissionGrants` each, [0040](../planning/0040_onboarding-model-step.md)): a row per capability from `[any Capability]`, with its name, its `usageSummary`, its status from the publisher, and a `Grant` button that calls `requestGrant()`, which triggers the auto-prompt (Microphone) or opens System Settings (Accessibility, Input Monitoring). Each row's line is its capability's `usageSummary`, the same in both windows; Microphone's also says that Dictation settings choose whether the microphone stays ready between dictations. It reads a concrete type for two things the protocol doesn't carry: Input Monitoring, shown only while macOS still requires it; and Microphone, granted by its dialog rather than in System Settings. The wizard opens on that step whenever **any** capability's status is not `.granted`. The gate predicate is `OnboardingGate.shouldPresent(for:)` and the privacy-pane deep links live in one place as `SystemSettingsPane`.

`OnboardingCoordinator` owns the launch-UI orchestration that this gating implies — which window comes forward and when, and the saved progress — so `AppDelegate` stays a thin lifecycle shell; `WindowOnboardingPresenter` makes the windows. Beyond the launch-time `presentIfNeeded()` check, the coordinator **subscribes to every capability's `status` publisher** and re-presents onboarding on a `.granted → !.granted` transition. This is the user-facing surface for **runtime capability degradation**: when the silent-no-op probe (below) flips `AccessibilityCapability.status` to `.denied` mid-session, or the user revokes a grant in System Settings while the app is running, the wizard comes back on Permissions, or after setup the Settings window comes forward (a wizard still open on All set stays there), on its own rather than waiting for the next launch. The reverse transition (`.denied → .granted`) is read by the rows' own recheck (`PermissionGrantsDriver`), not by the coordinator.

**Why:** any new permission added in the future just registers a new capability. Onboarding gets the new row for free. The "onboarding only fires on tap failure" failure mode is structurally impossible — the gating signal is "all capabilities granted," not "managers started successfully."

## Bundle misidentification is a build-time check

A bundle signed without its `Info.plist` can be trusted by TCC yet never have its synthesized events delivered (anti-pattern #3). That is prevented where it originates: `make verify` asserts `Identifier=com.river.app` on the signed bundle and fails the build otherwise.

**Why not a runtime detector:** one existed. It posted a synthesized Shift and read the modifier state back immediately, but the post is asynchronous, so the read-back usually lost the race and downgraded a correct `.granted` to `.denied`, re-opening onboarding on most launches. Retrying could not fix it because every attempt raced the same way ([../planning/0012_onboarding-permissions-polish.md](../planning/0012_onboarding-permissions-polish.md)). `AccessibilityCapability.status` is therefore exactly `AXIsProcessTrusted()`, and a `.granted → .denied` transition means the user revoked the grant.

## Capabilities and the threading invariant

`InputMonitoringCapability` owns the dedicated event-tap background thread (`com.river.eventtap`, QoS `.userInteractive`). It exposes the tap as a typed event stream that `HotkeyManager` consumes on the main actor (via `Task { @MainActor in ... }`). The threading rule belongs to the capability now, not to a free-floating manager. See [threading-invariant.md](threading-invariant.md).

## Related

- [permissions.md](permissions.md) — user-facing description of the three permissions
- [river-session.md](river-session.md) — the session that consumes the capability-backed managers
- [river-pipeline.md](river-pipeline.md) — traces the capability-failure surface end-to-end (typed `postKeyEvent` errors → `OnboardingCoordinator` re-present → the `RiverSession.errors` publisher → menu bar)
- [threading-invariant.md](threading-invariant.md) — the rule that `InputMonitoringCapability` enforces
- [../conventions/anti-patterns.md](../conventions/anti-patterns.md) — the lying-check and silent-paste anti-patterns that capabilities make structurally impossible
