# Keep the microphone ready, so the first word is never clipped (0033)

**Status: implemented in PR #79, smoke-tested on device 2026-10-29.** Planned 2026-10-21 as a local draft. The capture path (decision 4, the HAL unit) landed in PR #76 on 2026-10-26 and was smoke-tested on device; ready mode, the pre-roll, the switch and the toggle are PR #79. The maintainer ran the on-device acceptance criteria on 2026-10-29; the results follow the criteria.

## Problem

Capture begins after the key press. Measured on the HAL unit (PR #76, 2026-10-26): 0.07–0.09 s from a warm start and 0.19–0.21 s on the first recording after idle, plus a main-actor stall of about 0.2 s seen on the first activation after idle. Under the previous `AVAudioEngine` path the first recording of a launch took about 0.4 s ([0023](0023_silence-decoding-hardening.md), "Quick taps"). `MicrophoneCapability.startEngine` opens the capture unit on every press, so anything said before its first buffer is lost. A word spoken the instant the key goes down loses its onset (a quick "hi" can decode as "Bye"). The 0.2.0 and 0.2.1 CHANGELOG sections list this as a known issue.

The trim and padding changes in [0023](0023_silence-decoding-hardening.md) recovered short dictations whose audio *was* captured (12 of 30 to 27 of 30). They cannot recover audio that was never recorded.

## Decisions

1. **The microphone is ready by default.** When the app is idle and able to dictate, the capture unit runs and keeps the most recent audio in memory. A press starts the recording from that audio, so it begins *before* the press.
2. **The pre-roll is 0.5 s** (`Constants.preRollSeconds`). It covers the measured start delay (up to about 0.4 s on a cold first activation) with margin. It matches the trim: `silenceTrimLeadSeconds` already keeps only 0.5 s before detected speech, so a longer window adds audio only when speech starts more than 0.5 s before the press. A longer window also costs something. It holds more audio from before the user chose to dictate, such as the end of a remark to someone nearby, and wider margins already produced stray output in 0023. Raise it only if AC 1 shows misses where speech began before the press.
3. **One switch turns it off: "Only use the microphone while dictating"** (`Settings.micOnlyWhileDictating`, default `false`). When on, River behaves exactly as it does today: the unit starts on press and stops after the recording. The switch is named for what the user controls (when the mic is open), not for how the app works inside.
   **Amended 2026-11-09 for `v0.3.0` (maintainer):** the switch is turned around to **"Keep the microphone ready"** (`Settings.keepMicrophoneReady`, default `true`), built in PR 7 of the `v0.3.0` plan. A switch that is on by default and named for its on state reads more plainly than one whose on state takes the default behaviour away. `micOnlyWhileDictating` never shipped in a release, so the new key replaces it with no migration. The results and checks below were written for the old switch: there, "the switch off" means the microphone is kept ready.
4. **Bluetooth headsets keep their audio quality: River captures from the built-in microphone instead.** When the default input is a Bluetooth device (transport type Bluetooth or Bluetooth LE), River captures from the built-in microphone, and the headset is never asked for input, so it never drops to call mode (HFP) and music keeps its quality, idle or dictating. Ready mode runs on this route like any other. Decided 2026-10-26 from the step 0 rerun: a raw HAL output unit pinned to the built-in microphone before it initialises captured 48 kHz audio while connected AirPods stayed at 48 kHz A2DP and the system defaults were untouched (two other paths passed too; see the step 0 results). The 2026-10-22 failure was `AVAudioEngine`'s alone, because its `inputNode` binds the default input before a pin can take effect. The built-in microphone is also the better capture device: a headset in call mode delivers 24 kHz at best. The cost is that someone dictating through AirPods from across the room gets the laptop's microphone; a microphone picker is still out of scope. A device change re-evaluates the selection (see "Which device"). Landed in PR #76.
5. **The mic is ready only while dictation is possible.** The unit runs when *all* of these are true: onboarding is complete (Microphone, Input Monitoring and Accessibility are all granted, by the same `OnboardingGate` rule that closes the permissions window), the model is `.ready`, the switch is off, and the Mac is awake, unlocked and in the active user session. Otherwise it is stopped. During the first-run download and onboarding the mic stays closed, and the indicator does not show before the user can dictate. Microphone alone is not enough: the model download runs alongside onboarding and can finish while Input Monitoring and Accessibility are still being granted, and a cached model (a reinstall) is ready at once. *Superseded 2026-11-21 by PR 11 ([0004](0004_model-loading-indicator.md)): the model's state is no longer an input, so the microphone is ready while the model downloads or gets ready, since a dictation can start then and its first word needs the ready microphone ([../architecture/river-pipeline.md](../architecture/river-pipeline.md)).*
6. **If ready mode fails, a press falls back to today's path.** If the unit is not running when the key goes down (it failed, it is restarting after a device change, or the Mac just woke), that recording starts the unit on press, as today, and the fallback is logged. This keeps the current path as the recovery path.
7. **No idle timeout.** The mic does not close after some minutes of disuse. The first dictation after a pause is the common case, and a timeout would clip exactly that one.

### What the user is told

- The switch's description: *"Your first word isn't cut off. The microphone indicator stays on while River is open and able to dictate. When off, River opens the microphone only while you dictate."* (Rewritten for the turned-around switch, 2026-11-09. It was: *"When off, the microphone stays ready, so your first word isn't cut off. The microphone indicator stays on while River is open and able to dictate."*)
- The README privacy line (permissions step): River keeps the last half second of audio in memory and discards it continuously. Nothing is saved, transcribed or typed until you press the key.
- The `NSMicrophoneUsageDescription` string ("record your voice for on-device transcription") stays accurate and does not change.

## How

### Prerequisite: survive device changes

A long-lived capture unit sees every device change: AirPods connecting, headphones plugged in, the default input switching. Fixes 1 and 2 of [0032](0032_first-recording-device-switch.md) landed first (PR #75, branch `fix/device-switch`):

- `MicrophoneCapability` observed `.AVAudioEngineConfigurationChange`, re-read the input format, reinstalled the tap and restarted the engine. Superseded by the HAL listeners below.
- `AudioCaptureManager.convert` handles runs of buffers with different formats. Still current in substance: since [0039](0039_pipeline-rule-owners.md) the live conversion does it, one resampler per run, finished at each change, and `convert` is gone.

With the HAL unit (below) the notification went away: a HAL unit pinned to one device does not follow the default. The capability instead listens to the default input device (`kAudioHardwarePropertyDefaultInputDevice`), the device list (`kAudioHardwarePropertyDevices`), and the pinned device's nominal sample rate and liveness (`kAudioDevicePropertyNominalSampleRate`, `kAudioDevicePropertyDeviceIsAlive`), re-runs the selection, and re-pins and restarts when the device or its rate changes (landed in PR #76). CoreAudio delivers one hardware event as a burst of 15–19 listener callbacks, so the handler runs once per burst (PR #78). The restart itself is the same shape as 0032's: tear down, pin, read the format, start, and the format-run conversion absorbs the rate change. The capture gap watchdog (0032 fixes 3 and 4) is the backstop for a pinned device that stops delivering.

Fixes 3 and 4 of 0032 (the capture gap and its watchdog) count the gap from the first buffer of the recording. Pre-roll audio seeded from the window is kept out of `capturedSeconds` and out of the first-buffer clock, otherwise a seeded recording would report a negative gap. The gap therefore starts at the first *live* buffer after the press, exactly as in 0032. Pre-roll does not cover unit start-up: it exists only when the unit is already running, and on the fallback path (decision 6) the press still cold-starts the unit and only the first-buffer clock keeps that latency out of the gap.

### `MicrophoneCapability` (owns the capture unit, rule 3)

- **The capture path is a raw HAL output unit** (`kAudioUnitSubType_HALOutput`, input element enabled, output element disabled), with the device set through `kAudioOutputUnitProperty_CurrentDevice` before `AudioUnitInitialize`, a Float32 mono client format, and an input render callback that pulls each buffer with `AudioUnitRender`. It replaced `AVAudioEngine` for every device, not only the Bluetooth case (PR #76): one path to test on device, one restart routine, one format reader, and `AVAudioEngine` had nothing River used beyond the input tap. Rule 3 changed with it: `AudioOutputUnitStart` is the one gated call, in this type. ADR 0001's "second adapter" condition was not triggered, because there is still one capture implementation behind `audioBuffers`. (The alternative, keeping `AVAudioEngine` for non-Bluetooth defaults and adding the HAL unit beside it, was considered and rejected for the duplicate restart logic and the two on-device matrices; it would also have been the second adapter that triggers ADR 0001's revisit. One path for every device confirmed by the maintainer 2026-10-26.)
- The interface the rest of the app sees does not change: `startEngine()`, `stopEngine()`, `audioBuffers` (freshly allocated `AVAudioPCMBuffer`s on the main actor), `inputLevels`. Buffers are wrapped as `AVAudioPCMBuffer` at the callback so the resampler and `convert` keep working.
- Unit lifetime and recording lifetime are separate. `startEngine()` and `stopEngine()` keep their meaning. The unit now simply runs for longer when the app keeps it ready. The capability reports whether the unit is running (`isCapturing`), so the manager can tell a ready unit from one that failed to start.
- Selects the device (see "Which device") and re-selects on a default-input change or when the pinned device dies, restarting the unit on the new device.
- Buffers and levels are published as now. While idle, nothing displays the levels, because the HUD shows the meter only while recording and `AppState` drops levels outside `.recording`. They still cost main-actor work: about 93 buffer hops per second (the HAL unit delivers the device's IO slice, 512 frames at 48 kHz, where the engine delivered ~100 ms buffers) and up to about 14 level emissions per second (`inputLevelPublishInterval`). AC 7 measured the total at about 1 % CPU at idle, and the maintainer accepted it on 2026-10-29, so neither mitigation (coalescing slices before the hop, emitting levels only during a recording) is taken.

### `AudioCaptureManager` (owns the unit's lifetime and the pre-roll)

- `AudioCaptureManager` is the only caller of `startEngine` and `stopEngine`, for recordings and for ready mode alike. `setReady(_:)` records whether the unit should run between recordings: while idle it starts or stops the unit at once; during a recording the change is applied when the recording ends, so a switch flipped mid-recording cannot stop the unit under the recording.
- While the unit runs and no recording is active, it keeps a rolling window of the most recent buffers (`PreRollWindow`). Oldest buffers are dropped once the rest still cover `preRollSeconds`. Since PR #76 a buffer is one HAL IO slice, 512 frames (~10.7 ms at 48 kHz, ~93 per second), where `AVAudioEngine` delivered ~100 ms buffers. The window therefore holds `preRollSeconds` to within one slice, and the oldest-buffer drop runs ~93 times a second; it is amortised O(1) (a head index with periodic compaction), not an array scan.
- `startRecording` seeds the recording with the window when the unit is running. If streaming is on, it also passes the window to `onSamples`, so `DictationStream` sees the pre-roll too. When the unit is not running at the press, it logs the fallback and takes today's path: stop, then start, so a unit that failed to start is rebuilt rather than skipped by `startEngine`'s idempotency guard.
- `stopRecording` ends the recording without stopping the unit in ready mode. The window starts filling again. The 300 ms wait for a first buffer stays and, like the `.noAudioCaptured` error, keys on the first *live* buffer: a recording that received only the seed is still an error, because the pre-roll alone predates the press and is never typed on its own.
- The pre-roll boundary is "the window at the moment the press is handled on the main actor". The main thread is usually idle at a press, so this delay should be small next to a 0.5 s pre-roll, and press timestamps are not needed. AC 8 measured it on device: 1.1 ms on average and 10 ms at most, so press timestamps are not needed.

### Which device

- A pure function, `InputDeviceSelection`, takes the default input device's transport type and the built-in microphone's availability, and returns which device to pin: the default input, unless its transport is Bluetooth or Bluetooth LE, in which case the built-in microphone. It is unit tested without CoreAudio. The chosen device is logged by id at each selection (names are redacted, since a Bluetooth name usually carries the owner's name), so a field log shows which microphone a dictation used. Landed in PR #76.
- When there is no built-in microphone (a desktop Mac with only a headset), the default input is used, Bluetooth or not; that machine has no better option.

### Who decides ready or not

- A pure decision type, `MicrophoneReadiness`, takes the setting, whether onboarding is complete, the model state (until PR 11, decision 5) and the system state, and returns whether the unit should be running. Bluetooth is no longer an input: decision 4 is handled by device selection, not by withholding ready mode. It follows the existing Presentation-enum pattern, so it is unit tested without a unit.
- `RiverSession` subscribes to the switch, the three capabilities' `status` publishers (through `OnboardingGate`), the model-load state (until PR 11) and the system state, computes the answer, and calls `AudioCaptureManager.setReady(_:)`. The switch does not go through the hotkey apply-or-defer path; the manager's own end-of-recording apply is the deferral ([../architecture/river-session.md](../architecture/river-session.md)).
- The system state comes from these notifications, wrapped by `SystemAvailabilityMonitor`:

  | Event | Notification |
  |---|---|
  | Sleep and wake | `NSWorkspace.willSleepNotification`, `NSWorkspace.didWakeNotification` |
  | Screen lock and unlock | `com.apple.screenIsLocked`, `com.apple.screenIsUnlocked` (distributed notifications) |
  | User session inactive and active | `NSWorkspace.sessionDidResignActiveNotification`, `NSWorkspace.sessionDidBecomeActiveNotification` |

- A revoked permission reaches readiness through its capability's `status` publisher; `RiverSession` puts the three statuses through `OnboardingGate.shouldPresent(statuses:)`. That is the only path: `recheck` runs at launch and on the onboarding Refresh, not on a timer. (Since PR 12 there is no Refresh: the setup wizard rechecks each second on Permissions, and Settings when it comes forward, [0040](0040_onboarding-model-step.md).)

### Settings UI

- `Settings.micOnlyWhileDictating` is declared once as a `SettingKey<Bool>` (rule 4). The view reads it with `@AppStorage(Settings.micOnlyWhileDictating.name)`.
- The toggle goes in the General section, with the description above.

## Checks

The on-device go/no-go for the headset rule (Step 0), the acceptance results of 2026-10-29 and the tests: [0033_warm-microphone-checks.md](0033_warm-microphone-checks.md).

## Acceptance criteria

1. With the switch off, a word spoken at the instant of the press keeps its onset. On device, at least 9 of 10 instant-start quick taps ("hi", "yes", "stop") transcribe correctly with the switch off, against a recorded baseline with the switch on. The 0023 replay of saved recordings cannot measure this, because the loss happens before capture. This is a live test, and its protocol and results are recorded in this spec.
2. With the switch on, behaviour, logs and test results match today's.
3. With AirPods connected as the default input and output and the switch off, the capture unit runs on the built-in microphone while River is idle and while dictating, the log names the built-in microphone's id as the selected device, music keeps full quality throughout, and the AirPods' input device stays at its idle rate. Disconnecting the AirPods re-selects the default input without a relaunch; reconnecting re-selects the built-in microphone. The dictating half was verified in the PR #76 smoke (2026-10-26); the idle half is verified with ready mode.
4. The microphone indicator is off during first-run download and onboarding, while the Mac is asleep or locked, and with the switch on while idle.
5. A device change while idle (connect or disconnect AirPods, or change the default input) leaves River ready. The next dictation captures normally with no relaunch.
6. When the unit is not running at the press, that dictation still works through the fallback path, and the fallback is logged.
7. Idle cost is measured and recorded: CPU and Activity Monitor energy impact over 10 idle minutes, with the switch off and on.
   Baseline before ready mode (2026-10-26, PR #76 at `6c39c11`, MacBook Air, unit stopped between dictations): 0 % CPU idle; 20–30 % during dictation and 35–40 % at peak, the streaming decoder dominant. The unit delivers 93 buffers/s (512 frames at 48 kHz). Warm start to first buffer 0.07–0.09 s, cold first start after idle 0.19–0.21 s, a same-device rate-change restart 0.13–0.19 s; gap 0.00–0.08 s normal, 0.19–0.40 s with a restart. Same result with the built-in mic as default and with AirPods as default (captured on the built-in mic). The idle figure with the switch on is measured against the 0 % here.
8. The delay from the press to the recording start is measured and recorded on device. A debug log line in the tap callback is read against the existing `State -> recording` line, over the AC 1 taps. If the delay is more than about 50 ms (a tenth of the pre-roll), revisit press timestamps.

## Docs to update in the same change

- `docs/architecture/river-pipeline.md`: replace "Engine warmup" with the ready-microphone lifecycle and the pre-roll.
- `docs/architecture/configuration.md`: the settings table gains `micOnlyWhileDictating`.
- `docs/architecture/capabilities.md`: the unit runs between recordings when the app is ready. (Rule 3 and the device selection were updated in PR #76, as were ADR 0001's note and 0032's superseded note.)
- `docs/architecture/river-session.md`: the readiness subscription.
- `docs/conventions/tests.md`: the new seams.
- `README.md`: the privacy line above.
- `CHANGELOG.md`: a Fixed entry under Unreleased for the onset, and an Added entry for the switch. The released sections keep their known-issue lines as written.

## Delivery

Two stacked PRs from `main`, so the capture path lands and is smoke-tested before anything depends on it:

1. `feat/hal-capture`: `MicrophoneCapability` on the HAL unit, `InputDeviceSelection`, HAL listeners replacing the configuration-change notification, rule 3 and docs. Behaviour otherwise as before (unit starts on press). **Landed as PR #76 (2026-10-26)**, smoke-tested on device in five scenarios: the built-in mic; AirPods as default input and output with music; AirPods removed and reinserted mid-dictation; the built-in mic chosen with AirPods connected; a sample-rate change mid-dictation in both directions.
2. `feat/warm-mic`, stacked on `fix/device-change-fanout` (PR #78): ready mode, pre-roll, `MicrophoneReadiness`, the setting, the toggle. Opened as PR #79; the on-device criteria were run on 2026-10-29 and are recorded under Acceptance criteria.

The capture-gap watchdog revisit is independent and was deferred by the maintainer on 2026-10-28 (Open items in [_index.md](_index.md)). This spec keeps 0032's gap semantics unchanged: the gap starts at the first live buffer of the recording.

## Out of scope

- A microphone picker in Settings.
- Keeping audio after the key release, and aligning clip boundaries to event and audio timestamps. Revisit both if the live test in AC 1 shows loss at the end of quick taps.
- Any minimum hold length, or discarding short presses.
- Idle-cost mitigation (coalescing buffer hops, emitting levels only while recording). AC 7 measured about 1 % CPU at idle, and the maintainer accepted it on 2026-10-29.
