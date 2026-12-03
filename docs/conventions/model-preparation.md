# Conventions: Model Preparation on Device

What a model's first load is doing on a dev Mac, how to tell it from a hang, and which model to use for a smoke test. Split from [local-builds.md](local-builds.md) (2026-11-30), which covers getting the build itself installed.

## "Getting the model ready…" is not downloading

**This is the single most misread signal in local builds.** The indicator covers both operations, and they have completely different causes and costs.

`make install` does exactly two things:

```make
rm -rf $(INSTALL_DIR)/$(APP_NAME).app
cp -R $(APP_BUNDLE) $(INSTALL_DIR)/$(APP_NAME).app
```

It **never touches** `~/Library/Application Support/River`. Downloaded models always persist across installs — the sandbox is intentionally off, so the cache lives outside the app container (see [../architecture/distribution.md](../architecture/distribution.md)).

So a long "Getting the model ready…" is **not** a re-download. It is Core ML compiling the model for the Apple Neural Engine, which happens only when its compiled copy is missing (see "Once per compiled copy" below). On a 1.5 GB model this legitimately takes long enough to look like a hang.

### Before concluding it is stuck

Three checks, in increasing order of effort. Do them before deleting anything.

```bash
# Is anything actually being downloaded? (no output = no partial downloads)
find ~/Library/Application\ Support/River -name "*.incomplete" -o -name "*.part"

# Has anything been written recently? (no output = nothing is downloading)
find ~/Library/Application\ Support/River -type f -newermt '-1 hour'

# What is the process actually doing?
sample $(pgrep -f "River.app/Contents/MacOS/River") 3
```

In the sample, a **healthy load in progress** looks like: main thread parked in `__CFRunLoopServiceMachPort` (idle, waiting for events) while background threads carry `Espresso`, `ANECompiler`, `ANEServices`, and `MLModelAsset` frames. Espresso is CoreML's execution engine; `ANECompiler` frames mean the Neural Engine compile is running. That is work, not a deadlock.

A genuine hang would show the main thread blocked in app code, or no CoreML activity at all.

### Do not delete the model cache to "fix" a slow load

It costs you twice: a full re-download **and** the identical ANE compile afterward. You wait strictly longer and land in the same place. The cache is only worth clearing if a check above shows actual corruption — partial files, or a model the Model section does not read as downloaded: [0038](../planning/0038_model-storage.md)'s file-set check, which wants `MelSpectrogram`, `AudioEncoder` and `TextDecoder`, and `TextDecoderContextPrefill` only where its folder exists (Large v3 Turbo); FluidAudio's models have their own set ([0037](../planning/0037_fluidaudio-engine.md)).

### Pick a small model for mechanics smoke

Load time scales with model size:

| Model | On-disk size |
|---|---|
| `openai_whisper-base.en` | ~150 MB |
| `openai_whisper-small.en` | ~490 MB (the default) |
| `distil-whisper_distil-large-v3` | ~1.5 GB |
| `openai_whisper-large-v3-v20240930_turbo` | ~1.6 GB |

When smoking anything **other than transcription quality** — cancel gestures, clipboard behavior, permissions, sound cues, HUD states — transcription accuracy is irrelevant. You only need words to come out. Use `base.en` and every rebuild gets dramatically cheaper.

Switch it in Settings → Model, or out-of-band with the app quit (River reads the key only at launch; until setup is complete it loads `onboardingModel` instead, [0040](../planning/0040_onboarding-model-step.md)):

```bash
defaults write com.river.app selectedModel openai_whisper-base.en
```

Evaluating models is a separate activity with its own instrument — the eval harness (planning 0022) — not something to do by ear during a feature smoke.

### "Loading" is the wrong word for what is happening

The `.mlmodelc` files on disk are CoreML's *portable, architecture-neutral* compiled format. They are not an executable program for the Neural Engine. Preparing one means **translating** it into an ANE-specific program — weights re-laid-out for ANE memory, operations fused and scheduled for that silicon. The download supplies the recipe; this step builds the thing that actually runs.

That gap is why the indicator misleads. "Loading" implies reading bytes into memory, an operation whose duration scales with size in a way people intuitively expect. What actually happens is closer to **building** or **compiling**, and it can take minutes on a large model. Someone who reads "Loading…" and waits two minutes reasonably concludes the app has hung — which is exactly what happened to the maintainer on a `large-v3-turbo` build.

Wording like "Preparing model…" or "Optimizing for this Mac…" sets the correct expectation at zero engineering cost. **Done 2026-09-25** ([0029](../planning/0029_pixel-identity.md)): the HUD and the menu bar now say "Preparing model…", and the HUD shows the pixel r with a slow ink crest instead of a spinner. Since PR 11 (2026-11-21) the menu says "Getting the model ready…", Settings "Getting ready…", and the status in the indicator's place "Typing once model is ready" ([../planning/0004_model-loading-indicator.md](../planning/0004_model-loading-indicator.md)).

### Once per compiled copy, not once per install

Core ML keeps each model's compiled copy in `~/Library/Caches/com.river.app` (`com.apple.e5rt.e5bundlecache`), and a new build of River reuses it: on 2026-11-22, `main`'s build found the copies a branch build had compiled and loaded Phonon-2, a model River offered until 2026-12-02, in 2.2 s ([../planning/0037_fluidaudio-engine.md](../planning/0037_fluidaudio-engine.md)). Only new model files (a download) or an emptied cache cost the compile again, and cache cleaners empty it. **Why:** this replaces a guess that the cache was keyed on the app binary, so that every install and every update would pay the compile; the measurement answered the open question that guess left here.

### Recorded but not taken: forcing GPU over the Neural Engine

WhisperKit 0.18.0 exposes per-component compute units via `ModelComputeOptions` (`melCompute`, `audioEncoderCompute`, `textDecoderCompute`, `prefillCompute`). `TranscriptionManager` passes none, so it takes the defaults — `textDecoderCompute: .cpuAndNeuralEngine`, with the audio encoder ANE-bound on capable hardware.

Forcing `.cpuAndGPU` would **skip ANE compilation entirely** and load far faster.

**Deliberately not doing this.** The ANE is both faster and far more power-efficient at inference than the GPU on Apple Silicon, so it trades a one-time startup cost for a permanent per-dictation and battery cost — a bad trade in a menu-bar app that runs all day. Recorded so the option is not rediscovered and re-litigated. If it is ever revisited, measure it with the eval harness (planning 0022) rather than by feel.

## Product signal worth escalating

If a large model takes long enough to prepare that it reads as a hang **to the people who wrote the app**, a first-time user on that default would conclude it is broken and quit.

Two consequences for the backlog:

- Argues for keeping a small shipped default, with large models as an explicit opt-in (planning 0021's default decision, pending 0022's scorecards).
- The indicator **already** distinguishes downloading from loading — `TranscriptionManager` splits the two deliberately (`load: false` to download or locate the files, then `emitLoadState(.loading)`, then `loadModels()`). The remaining gap is not the distinction but the *expectation*: "Loading…" gives no sense that a 1.5 GB model may take a long time, which is why it reads as a hang. Setting duration expectations was 0004's refinement, built in PR 11, not separating the phases.

## Related

- [local-builds.md](local-builds.md) — installing and smoke-testing a dev build
- [../architecture/distribution.md](../architecture/distribution.md) — where the model cache and the compile cache live
- [../planning/0037_fluidaudio-engine.md](../planning/0037_fluidaudio-engine.md) — the FluidAudio models' first preparation
- [../planning/0022_transcription-eval-harness.md](../planning/0022_transcription-eval-harness.md) — the right instrument for model comparison
