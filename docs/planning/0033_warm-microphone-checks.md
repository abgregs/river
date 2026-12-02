# Keep the microphone ready: the checks (0033)

The on-device go/no-go for the headset rule, the acceptance results, and the tests of [0033](0033_warm-microphone-pre-roll.md), split from it (2026-11-30) to keep each doc under 150 lines.

## Step 0: verify the headset rule on device (go/no-go)

The 2026-09-24 trace showed CoreAudio building a default-device aggregate of the default input *and* the default output when River's input unit was set up. So it was not proven that capturing from the built-in microphone leaves AirPods in high-quality audio while they are the default output. Step 0 ran before the rest of the work; both results are below.

1. Build a throwaway engine that selects the built-in input with AirPods connected and set as the default output. This is [headset-probe.swift](headset-probe.swift): `swiftc -O docs/planning/headset-probe.swift -o /tmp/headset-probe`, then `/tmp/headset-probe builtin 30` (decision 4) and `/tmp/headset-probe default 30` (today's behaviour, as a control).
2. Start it, play music, and read the Bluetooth and CoreAudio log lines (`HFPInputShimDevice`, `GetBestSampleRate`). The probe tails those lines itself, watches the default devices, and polls the output device's nominal sample rate: A2DP holds 44.1 or 48 kHz, HFP drops to 8–24 kHz.
3. Pass: the AirPods stay in A2DP (the probe prints PASS when the output rate never fell below 44.1 kHz and the defaults held). Decision 4 stands as written. Record both runs' summaries here.

If the AirPods still drop to call mode, ready mode does not run while the default input or output is a Bluetooth headset. That route uses the start-on-press path automatically, and decision 4 changes to that rule.

### Result (2026-10-22): FAIL, the conservative rule applies

Run on the maintainer's MacBook Air with AirPods Pro as the default output and input, music playing, System Settings closed.

```
Summary (builtin)
  default output at start:   AirPods Pro [bluetooth, 48000 Hz]
  default input at start:    AirPods Pro [bluetooth, 24000 Hz]
  input node captured at:    48000 Hz, 299 buffers in 30 s (~9 per s)
  lowest output rate seen:   24000 Hz
  default devices changed:   no
```

The input node did capture from the built-in microphone (48 kHz), and the AirPods still fell to the 24 kHz call-mode rate. Pinning the input unit after the input node exists does not keep them in A2DP. The control run (`default` mode) started with the output already at 24 kHz, so call mode persisted after the first probe exited; it is not a usable control and was not repeated. The maintainer chose the conservative rule without further runs. A pin applied before the input unit initialises (raw AUHAL rather than `AVAudioEngine`) was not tried that day.

### Result (2026-10-26): PASS for all three capture paths that never touch the default device

Run on the same MacBook Air, AirPods Pro as the default output (48 kHz) and default input (24 kHz), no music, System Settings closed. Each mode ran 30 s; the output rate was polled every 0.5 s. Room tone only (the probe counts buffers and reads rates; it never looks at content).

```
Summary (auhal)
  HAL unit captured at:      48000 Hz from MacBook Air Microphone, 2807 buffers in 30 s (~93 per s)
  lowest output rate seen:   48000 Hz
  default devices changed:   no

Summary (avcapture)
  captured:                  48000 Hz via AVCaptureSession on MacBook Air Microphone, 2814 buffers in 30 s (~93 per s)
  lowest output rate seen:   48000 Hz
  default devices changed:   no
```

- **Raw HAL output unit** (`kAudioUnitSubType_HALOutput`), device set with `kAudioOutputUnitProperty_CurrentDevice` before `AudioUnitInitialize`: PASS. The unit reads back as the built-in microphone before and after initialise; the default input stays on the AirPods; the AirPods never left 48 kHz.
- **`AVCaptureSession`** with the built-in `AVCaptureDevice` (matched by CoreAudio UID `BuiltInMicrophoneDevice`) and an `AVCaptureAudioDataOutput` asking for Float32 mono: PASS, same numbers.
- **`AudioQueue`** input pinned by UID with `kAudioQueueProperty_CurrentDevice` before `AudioQueueStart`: PASS. 1506 buffers in 30 s (~50 per s at 20 ms each) at 48 kHz from the built-in microphone; lowest output rate 48000 Hz; defaults unchanged. (A first run hung inside `AudioQueueSetProperty` because the probe passed the UID string unretained; the process stuck in an uninterruptible wait and survived `kill -9`. Probe bug, not an AudioQueue finding.)

What this overturned: the 2026-10-22 failure was specific to `AVAudioEngine`, whose `inputNode` binds the system default input (and builds the default in+out aggregate) before a pin can take effect. Any path that chooses the device before CoreAudio opens anything leaves the AirPods alone. Decision 4 could therefore be: while a Bluetooth device is the default input, River captures from the built-in microphone and the headset stays in A2DP, rather than ready mode being withheld on that route. All three passing paths capture at 48 kHz from the same device.

**Decision (2026-10-26, maintainer):** the raw HAL output unit, pinned to the built-in microphone whenever the default input is Bluetooth, replacing `AVAudioEngine` for every device. Smallest surface of the three, and nothing between the device and the callback. Decision 4 and the `MicrophoneCapability` section above were rewritten to match, and the path landed in PR #76.

## Acceptance results (2026-10-29, on device)

The maintainer ran the build of PR #79 (`f5eb5b9`, installed with `make install`) on a MacBook Air with the built-in microphone, reading a debug log stream of River's subsystem.

- **AC 1: pass.** Two runs of 15 quick single-word taps. With the switch off every recording opened with 0.50 s of pre-roll (one with 0.32 s, pressed 0.3 s after the previous release, before the window had refilled); 14 of 15 typed text and one decoded as no speech. With the switch on the unit started at each press, 0.07 to 0.11 s before its first buffer, and no recording carried pre-roll. One switch-on tap shows the loss this spec fixes: "hello" begun just before the press typed "Oh.", because the "hell-" fell before the unit started. The maintainer found nothing else out of the ordinary. Misheard words came from diction and timing on very short taps. A paired run that starts each word deliberately before the press was not done.
- **AC 3 (idle half) and AC 5: pass.** AirPods connected while River was idle: the default input became Bluetooth and capture stayed on the built-in microphone (device 78). Disconnecting them left capture on device 78. The next dictation captured with its pre-roll and no relaunch.
- **AC 4: pass.** The switch turned on closed the unit, and turned off reopened it. The lock closed it and it reopened after the wake and unlock. At launch, a press while the model was loading was ignored, and ready mode began only when the model was ready, so the microphone stays closed during the first-run download. The onboarding half was not run on device, because it needs the permissions reset; unit tests cover it.
- **AC 6: not observed.** The unit was running at every press, so the fallback never ran and its warning never appeared. The unit tests cover the path.
- **AC 7: measured.** Ten idle minutes each, Activity Monitor: switch off (unit running) 0.8 to 1.1 % CPU and an energy impact of 0.8 to 1.0; switch on 0 % CPU and 0 energy impact, the baseline above. Ready mode costs about 1 % CPU at idle. The maintainer accepted that cost on 2026-10-29, so the mitigation under Out of scope is not taken.
- **AC 8: pass.** Over 33 presses, `State -> recording` followed the tap callback's "Tap event received" by 1.1 ms on average and 10 ms at most (the two presses after a long idle). Under the 50 ms threshold, so press timestamps are not needed.

## Tests (swift-testing)

**`MicrophoneReadiness`:** each input that must close the mic closes it:
- the switch on;
- onboarding not complete (any of the three permissions not granted);
- the model not ready (until PR 11, decision 5);
- asleep, locked, or session inactive.

All inputs favourable means ready.

**`PreRollWindow`:** keeps only the last `preRollSeconds` across buffers of varied duration; draining empties it.

**`AudioCaptureManager` pre-roll**, with injected buffers (`publishForTest`, `skipEngineForTesting`) and the injected clock:
- a recording starts with the window's audio;
- seeded audio does not count toward the capture gap;
- a recording that received only the seed, and no live buffer, is `.noAudioCaptured`;
- streaming receives the pre-roll;
- stopping in ready mode leaves the unit running and the window refilling;
- `setReady(false)` during a recording stops the unit only when the recording ends.

**`RiverSession`:**
- with every input favourable the session marks the manager ready after `start()`;
- the switch on, a missing Microphone, Accessibility or Input Monitoring permission, a model that is not ready (until PR 11), or the Mac asleep each turn it off;
- turning the switch on mid-recording takes effect after `handleDeactivate`;
- `stop()` turns it off.

**Settings:** `micOnlyWhileDictating` defaults to `false` and round-trips.

**Device rule** (landed in PR #76): `InputDeviceSelection` is a pure function of the default input's transport type and the built-in microphone's availability: Bluetooth default with a built-in mic selects the built-in mic; a built-in or USB default selects the default; a Bluetooth default with no built-in mic selects the default. The OS behaviour is checked on device only (step 0, AC 3, AC 5).

**Capture unit** (landed in PR #76): the HAL unit is exercised on device, not in CI, behind `skipEngineForTesting` as today. After initialise the capability reads the unit's device back and logs an error if it is not the selected one, guarding the ordering the probe depended on. The device-change handler is live after `startEngine` and inert after `stopEngine`, and runs once per burst of listener callbacks (PR #78).

## Related

- [0033_warm-microphone-pre-roll.md](0033_warm-microphone-pre-roll.md): the plan, its decisions and acceptance criteria
- [headset-probe.swift](headset-probe.swift): the Step 0 probe
