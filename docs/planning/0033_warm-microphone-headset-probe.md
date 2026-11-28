# Keep the microphone ready: step 0, the headset rule on device (0033)

Part of [0033](0033_warm-microphone-pre-roll.md): the go/no-go check behind its decision 4, run before the rest of the work. The probe is [headset-probe.swift](headset-probe.swift).

The 2026-09-24 trace showed CoreAudio building a default-device aggregate of the default input *and* the default output when River's input unit was set up. So it was not proven that capturing from the built-in microphone leaves AirPods in high-quality audio while they are the default output. Step 0 ran before the rest of the work; both results are below.

1. Build a throwaway engine that selects the built-in input with AirPods connected and set as the default output. This is [headset-probe.swift](headset-probe.swift): `swiftc -O docs/planning/headset-probe.swift -o /tmp/headset-probe`, then `/tmp/headset-probe builtin 30` (decision 4) and `/tmp/headset-probe default 30` (today's behaviour, as a control).
2. Start it, play music, and read the Bluetooth and CoreAudio log lines (`HFPInputShimDevice`, `GetBestSampleRate`). The probe tails those lines itself, watches the default devices, and polls the output device's nominal sample rate: A2DP holds 44.1 or 48 kHz, HFP drops to 8–24 kHz.
3. Pass: the AirPods stay in A2DP (the probe prints PASS when the output rate never fell below 44.1 kHz and the defaults held). Decision 4 stands as written. Record both runs' summaries here.

If the AirPods still drop to call mode, ready mode does not run while the default input or output is a Bluetooth headset. That route uses the start-on-press path automatically, and decision 4 changes to that rule.

## Result (2026-10-22): FAIL, the conservative rule applies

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

## Result (2026-10-26): PASS for all three capture paths that never touch the default device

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

**Decision (2026-10-26, maintainer):** the raw HAL output unit, pinned to the built-in microphone whenever the default input is Bluetooth, replacing `AVAudioEngine` for every device. Smallest surface of the three, and nothing between the device and the callback. Decision 4 and the `MicrophoneCapability` section of [the spec](0033_warm-microphone-pre-roll.md) were rewritten to match, and the path landed in PR #76.
