# Keep the microphone ready: acceptance criteria, results and tests (0033)

Part of [0033](0033_warm-microphone-pre-roll.md), whose decisions these criteria check. "The switch" is the old "Only use the microphone while dictating": with it off, the microphone is kept ready (decision 3).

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

### Results (2026-10-29, on device)

The maintainer ran the build of PR #79 (`f5eb5b9`, installed with `make install`) on a MacBook Air with the built-in microphone, reading a debug log stream of River's subsystem.

- **AC 1: pass.** Two runs of 15 quick single-word taps. With the switch off every recording opened with 0.50 s of pre-roll (one with 0.32 s, pressed 0.3 s after the previous release, before the window had refilled); 14 of 15 typed text and one decoded as no speech. With the switch on the unit started at each press, 0.07 to 0.11 s before its first buffer, and no recording carried pre-roll. One switch-on tap shows the loss this spec fixes: "hello" begun just before the press typed "Oh.", because the "hell-" fell before the unit started. The maintainer found nothing else out of the ordinary. Misheard words came from diction and timing on very short taps. A paired run that starts each word deliberately before the press was not done.
- **AC 3 (idle half) and AC 5: pass.** AirPods connected while River was idle: the default input became Bluetooth and capture stayed on the built-in microphone (device 78). Disconnecting them left capture on device 78. The next dictation captured with its pre-roll and no relaunch.
- **AC 4: pass.** The switch turned on closed the unit, and turned off reopened it. The lock closed it and it reopened after the wake and unlock. At launch, a press while the model was loading was ignored, and ready mode began only when the model was ready, so the microphone stays closed during the first-run download. The onboarding half was not run on device, because it needs the permissions reset; unit tests cover it.
- **AC 6: not observed.** The unit was running at every press, so the fallback never ran and its warning never appeared. The unit tests cover the path.
- **AC 7: measured.** Ten idle minutes each, Activity Monitor: switch off (unit running) 0.8 to 1.1 % CPU and an energy impact of 0.8 to 1.0; switch on 0 % CPU and 0 energy impact, the baseline above. Ready mode costs about 1 % CPU at idle. The maintainer accepted that cost on 2026-10-29, so the mitigation under Out of scope in [the spec](0033_warm-microphone-pre-roll.md) is not taken.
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

**Device rule** (landed in PR #76): `InputDeviceSelection` is a pure function of the default input's transport type and the built-in microphone's availability: Bluetooth default with a built-in mic selects the built-in mic; a built-in or USB default selects the default; a Bluetooth default with no built-in mic selects the default. The OS behaviour is checked on device only ([step 0](0033_warm-microphone-headset-probe.md), AC 3, AC 5).

**Capture unit** (landed in PR #76): the HAL unit is exercised on device, not in CI, behind `skipEngineForTesting` as today. After initialise the capability reads the unit's device back and logs an error if it is not the selected one, guarding the ordering the probe depended on. The device-change handler is live after `startEngine` and inert after `stopEngine`, and runs once per burst of listener callbacks (PR #78).
