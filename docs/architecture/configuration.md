# Architecture: Configuration

Two stores. Different responsibilities. Mixing them is the bug.

## `Constants` — compile-time defaults only

`Constants.swift` holds values that are not user-facing and not expected to change at runtime:

- Default values referenced by [`SettingsStore`](settings-store.md) keys (e.g., `defaultActivationKeyCode`, `defaultActivationMode`)
- Internal tunables (e.g., `keystrokeChunkUnits`, `doubleTapWindowMs`)
- Identifiers, model lists, hard-coded UI strings

**Rule:** if a user could plausibly want to change it from Settings, it does not live here. Constants is read at startup; nothing observes it. See [../conventions/anti-patterns.md](../conventions/anti-patterns.md).

## Build-variant compile flags (neither store)

A third category is neither a `Constants` value nor a `SettingKey`: the `RIVER_RELEASE` Swift compile condition, set only by the [release pipeline](release-pipeline.md) (`make … SWIFT_FLAGS="-Xswiftc -DRIVER_RELEASE"`). It selects between **build variants** rather than configuring behavior at runtime — it is the only condition under which `UpdaterManager` starts Sparkle (see [distribution.md](distribution.md) "Updates"). Reach for a compile flag only when the difference is genuinely build-time (local/self-signed vs. notarized) and must *not* be a runtime toggle; user-facing behavior still belongs in `SettingsStore`.

## `SettingsStore` — runtime configuration

Anything the user can change from Settings flows through [`SettingsStore`](settings-store.md). The store wraps `UserDefaults.standard` behind typed keys and per-key publishers.

Settings keys (the target set; declared progressively as their consumers land — see [planning/milestones.md](../planning/milestones.md)):

| Key | Type | Default | Primary consumer |
|---|---|---|---|
| `dictationShortcut` | `Shortcut` | `Constants.defaultDictationShortcut` (Right Option) | `RiverSession` → `HotkeyManager` |
| `activationMode` | `ActivationMode` | `Constants.defaultActivationMode` (`.singleTap`) | `RiverSession` → `HotkeyManager` |
| `pasteLastShortcut` | `Shortcut` (a combination) | `Constants.defaultPasteLastShortcut` (⌃⌥V) | `RiverSession` → `HotkeyManager.setShortcut(_:for:)` |
| `copyLastShortcut` | `Shortcut` (a combination) | `Constants.defaultCopyLastShortcut` (⌃⌥C) | `RiverSession` → `HotkeyManager.setShortcut(_:for:)` |
| `liveTextShortcut` | `Shortcut` (a combination) | `Constants.defaultLiveTextShortcut` (⌃⌥L) | `RiverSession` → `HotkeyManager.setShortcut(_:for:)` |
| `showLiveText` | `Bool` | `false` | Written by `RiverSession.toggleLiveText()`; read by the recording's `DictationStream` and, through `AppState`, the indicator ([0034](../planning/0034_live-text-and-microphone-settings.md)) |
| `streamingDictation` | `Bool` | `true` | `RiverSession`, at each recording's start, which hands it to the recording's `DictationStream`; no UI, a `defaults write` fallback that decodes each recording in one piece at release ([0034](../planning/0034_live-text-and-microphone-settings.md), decision 1; [0039](../planning/0039_pipeline-rule-owners.md)) |
| `customDictionaryTerms` | `[String]` | `Constants.defaultDictionaryTerms` | *no planned consumer — the [0008](../planning/0008_custom-dictionary-redesign.md) redesign was dropped 2026-07-06; key and prompt plumbing retained in code pending removal* |
| `selectedModel` | `String` | `Constants.defaultModel` | Written by `RiverSession` once a model is in use and ready; read by `AppDelegate` at launch |
| `onboardingComplete` | `Bool` | `false` | Written only by `OnboardingCoordinator`, when the setup wizard's Dictation shortcut step is confirmed, whose Continue waits for the model, and never turned off; read at launch through `OnboardingProgress` ([0040](../planning/0040_onboarding-model-step.md)) |
| `onboardingCompletedSteps` | `[String]` | `[]` | Written only by `OnboardingCoordinator`: one `OnboardingStep` name per step confirmed with Continue. A name this version doesn't know is dropped, so a step added, merged or reordered later doesn't strand a user part-way through |
| `onboardingModel` | `String` | `""` | The model chosen during setup, written at the choice so a quit during its download resumes it; `AppDelegate` loads it at launch until setup is complete (`OnboardingProgress.launchModel`) |
| `launchAtLogin` | `Bool` | `false` | Settings window, General → `SMAppService` |
| `pauseMediaWhileDictating` | `Bool` | `true` | `MediaPauseManager` |
| `keepMicrophoneReady` | `Bool` | `true` | `RiverSession` → `AudioCaptureManager.setReady` ([0033](../planning/0033_warm-microphone-pre-roll.md)) |

As of M9, `activationKeyCode` (M4; replaced by `dictationShortcut` in v0.3.0, migrated once at launch — see [../requirements/activation-key-and-mode.md](../requirements/activation-key-and-mode.md)), `activationMode` (M9), `customDictionaryTerms`, `launchAtLogin`, and `selectedModel` (the model picker, [0021](../planning/0021_model-picker.md)) are declared. Declared since: `playFeedbackSounds` ([0016](../planning/0016_recording-sound-cues.md)), `streamingDictation` (the streaming prototype), `pasteLastShortcut`, `copyLastShortcut`, `liveTextShortcut` and `showLiveText` ([0036](../planning/0036_settings-and-shortcuts.md)), and `keepMicrophoneReady` ([0033](../planning/0033_warm-microphone-pre-roll.md); it replaced the unreleased `micOnlyWhileDictating`, inverted). `pauseMediaWhileDictating` lands once `MediaPauseManager` exists (deferred — see [../planning/0003_pause-media-while-dictating.md](../planning/0003_pause-media-while-dictating.md)). **`doubleTapWindowMs` is deliberately *not* a setting** — it's an internal `Constants` tunable (above) consumed by `HotkeyManager`'s `TapStateMachine`. The user shouldn't have to reason about a double-tap window, so there is no UI control and no slider; a fixed 400 ms is used always.

SwiftUI binds via `@AppStorage` using the same key names (see [settings-store.md](settings-store.md) for the rule that prevents drift). Non-SwiftUI consumers read via `store.value(for:)` and observe via `store.publisher(for:)`.

## Live apply

Live-apply is a structural property of [`RiverSession`](river-session.md), not a discipline rule.

1. SwiftUI writes a new value through `@AppStorage` (or, equivalently, a programmatic call to `store.setValue(...)`).
2. `SettingsStore.publisher(for: Settings.dictationShortcut)` emits the new typed value (and only when the value actually changed — duplicate writes do not re-emit).
3. The session's subscription receives it on the main actor.
4. The session inspects its own state and the active mode:
   - **`.idle`** → `HotkeyManager` reconfigures the hotkey **in place** — it swaps the watched key/mode while the one event tap keeps running (no rebuild; see [threading-invariant.md](threading-invariant.md)); a combination moves its `HotKeyRegistry` registration.
   - **`.recording` in a tap mode** → the change applies **live, in place**, the recording continues, and the session emits a notice on its `notices` publisher telling the user the new key/mode now stops the recording. Safe precisely because the surviving tap drops no audio.
   - **`.recording` in Hold mode, or `.processing`** → stored as a pending reconfiguration, applied on the next return to `.idle`. Hold defers because the user is physically holding the old key, whose release must stay watched.

**Why this matters:** the previous-generation design exposed `UserDefaults.didChangeNotification` and required every observer to read keys, compare to last-applied values, and orchestrate deferral. All three steps are gone — typed publishers, structural deferral inside the session, no comparison required.

## Not every setting flows through the session

Only **cycle-timing-sensitive** settings go through `RiverSession`'s apply-or-defer path: the activation key/mode → `HotkeyManager` (changing them mid-recording would tear down the event tap). Paste last's, Copy last's and Toggle live text's shortcuts apply at once in any state: each change moves only that row's hot key, and none drives a recording ([0036](../planning/0036_settings-and-shortcuts.md)). `showLiveText` reaches the recording's `DictationStream` through the session only because the session owns the stream; it applies at once, even mid-recording, and never touches the cycle ([0034](../planning/0034_live-text-and-microphone-settings.md)). A model choice is not a setting write: the Model section calls `RiverSession.selectModel(_:)`, which hands it to `TranscriptionManager` at once, even mid-dictation ([0036](../planning/0036_settings-and-shortcuts.md), Model). Beside a ready model the new one loads alongside it, and `TranscriptionManager.selection` (one `ModelSelection`: the model in use, its load state, the model loading beside it) shows its real progress. Only the takeover is cycle-timed: the session commits a ready switch at `.idle`, at once or on the return to `.idle`, so no recording changes model halfway ([0021](../planning/0021_model-picker.md) AC2). With no ready model, the reload happens in place and re-enters 0004's load states so the menu bar shows it rather than a false "Ready." A dictation can start before the model is ready ([0004](../planning/0004_model-loading-indicator.md)); one waiting for a model when another is chosen waits for the new one, since there is no ready model to keep. `selectedModel` is a record, not an input: the session writes it when a model is in use and ready, and only `AppDelegate` reads it, at launch, so a choice that fails or is still loading is never what the next launch loads. Choosing the model in use retries it after a failure, or drops a model loading beside it. Switching leaves the previous model cached (fast switch-back; no automatic cleanup on switch: a downloaded model is deleted from the Model section, [0038](../planning/0038_model-storage.md)). Settings that aren't cycle-timed are wired at the app level instead: `launchAtLogin` is handled in the Settings window's General section (`onChange`, via `SMAppService`). (`customDictionaryTerms` followed this app-level pattern — `AppDelegate` forwarded it to `TranscriptionManager` — until the V1 cut in [0008](../planning/0008_custom-dictionary-redesign.md); the key is declared but currently has no consumer.) The rule: route a setting through the session only if applying it mid-cycle would corrupt the cycle.

## Reconfiguration keeps the one running tap

Switching keys/modes does **not** recreate the event tap. The tap is created once and watches every modifier's `.flagsChanged`; `HotkeyManager` only updates the watched keycode (and the `TapStateMachine` mode) in place. So there is no tap teardown on the live-apply path — which is exactly why a mid-recording change drops no audio. The only code that ever calls `CGEvent.tapCreate` is `InputMonitoringCapability`, once Input Monitoring reads granted, and never while a tap runs. See [threading-invariant.md](threading-invariant.md).

## Related

- [settings-store.md](settings-store.md) — the typed interface that this section relies on
- [river-session.md](river-session.md) — the consumer of the publishers and owner of the deferral logic
- [../requirements/activation-key-and-mode.md](../requirements/activation-key-and-mode.md) — what these settings mean to the user
- [../conventions/persistence.md](../conventions/persistence.md) — how `UserDefaults` keys are named and consumed
- [../conventions/anti-patterns.md](../conventions/anti-patterns.md) — compile-time-config-for-user-behavior anti-pattern
