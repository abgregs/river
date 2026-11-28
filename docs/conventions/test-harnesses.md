# Conventions: Test harnesses and generated assets

Suites that do more than assert. Two render the art River ships; two measure a real model
against real audio and one loads a real model offline; those three are env-gated so the normal `swift test` never touches them. The
general test conventions are in [tests.md](tests.md).

## Generated assets are rendered by tests (0028)

River's menu bar glyphs and app icon are re-rendered from the mark's data — 川's outlines and halfway centring point in `KawaMark` (generated from the study, [../design/kawa-identity.md](../design/kawa-identity.md)) — and the sizes in `Constants` — the glyphs' 18 pt box and the sign's place, the icon's squircle grid — by `MenuBarGlyphTests` and `AppIconTests`, in two halves:

- **The writer** is env-gated (`RIVER_WRITE_GLYPHS=1` / `RIVER_WRITE_ICON=1`), exactly the `DictionaryEvalTests` shape: the normal suite writes nothing.
- **The checks always run.** They re-render from the mark's data and `Constants` and compare against the checked-in files (alpha within a tolerance that absorbs antialiasing differences between macOS versions, not a moved stroke), and assert the placement rules: the icon's mark inside the squircle with margin on every side, and centred halfway between its box and its ink.

**Why:** SwiftPM has no asset pipeline for a hand-rolled `.app` (`Bundle.module` resolves to the bundle root, which breaks signing), so the assets are checked-in files copied by `make bundle`. Without the always-on check, editing the geometry would leave the shipped art silently stale — the asset and the number that produced it would drift apart with nothing to catch it. There is no runtime detector for a wrong or missing asset either, so `make verify` asserts they reach the bundle ([../architecture/distribution.md](../architecture/distribution.md)).

The same file also holds the indicator's **snapshot harness** (`RiverIndicatorSnapshotTests`, env-gated by `RIVER_SNAPSHOT_DIR`): it renders the mark's panel with Glass at held frames (the study page's filmstrip times, soft, normal and loud speech, a dead microphone, Reduce Motion), in light and dark, for side-by-side review against the study page at the same times and for PR screenshots. Each frame is fed the way the app feeds the panel, the microphone's peak reading every 0.07 s through `KawaIndicatorVoice` (seeded) at 60 fps, and drawn through `KawaMarkPanelFace`, the shipped panel. Glass needs its shader, so the harness compiles `KawaGlass.metallib` itself with the Makefile's two `xcrun` steps, into the snapshot directory; without Xcode's Metal compiler it skips Glass with a message. One test in it asserts rather than writes: `frostFormsInOneMove` measures the strokes' CIE L* distance from the ground frame by frame through the frost forming and lifting, and fails if it peaks on the way, the pulse seen on device on 2026-11-04. It also renders the whole floating stack from a real `AppState` (a cycle error, a refused permission, held text and a failed load, each alone in the mark's place; the transcript, the live text hidden, and its panel shown before any text), handing in a mark cycle already under way, to check that the surfaces stack without overlap ([../decisions/0003-floating-ui-one-window-stack.md](../decisions/0003-floating-ui-one-window-stack.md)). The transcript's scroll view is an AppKit view, which `ImageRenderer` draws as a placeholder. `writeStatusSnapshots` renders the stack with the model's status in the mark's place in each state (downloading, preparing, ready, a failed download, a failure after it, held text), handing in a shown status and a ring already under way, for review by eye ([0004](../planning/0004_model-loading-indicator.md)).

`StatusRingSnapshotTests`, under the same variable, renders the status ring alone on the mark's tile at 4x, at held moments (downloading, its breath, the hand-off, preparing, the check and the sign being revealed, each failure, Reduce Motion), and the menu bar's ring icons and the menu's status glyphs on a light and a dark bar.

`SettingsWindowSnapshotTests`, under the same variable, renders the Settings window's content, each section and the Model section with a failed switch and with the model in use downloading, getting ready and failed (its status ring and "1 recording kept"), and the Model section alone with a row's ⋯ shown as on hover (the menu and the delete confirmation are windows of their own and are not drawn), in light and dark, through `NSHostingView` in an offscreen window, for review against the settings panel study and for PR screenshots. It also renders each state of the shortcut recorder (recording, held keys, the refusals, a save's first frame, saved, macOS's warning, failing at launch, busy). An offscreen window has no display to drive SwiftUI's animations, so an animation shows its first frame only: the recorder's pulse and the motion of its save are checked on device. macOS draws the window's frame and buttons, so they are not in the images.

## Replay harness (0022, 0039 D)

`TranscriptionEvalTests` replays a fixed local corpus of recorded dictations through one real model, of either engine, and writes a scorecard. Each clip goes through `DictationStream`, the module the app runs, twice: **streamed**, fed in 100 ms pieces at the pace it was spoken, so segments are cut and decoded between pieces as in the app; and **in one piece**, the path of a dictation with no pause, one that waited for the model, or a kept recording. Run it after any engine or model upgrade ([0037](../planning/0037_fluidaudio-engine.md)), and before choosing a default model ([0021](../planning/0021_model-picker.md)). Three layers:

- **`WordErrorRate`** (in `Sources`) is the pure, model-free scorer: the normalization rules (lowercase; drop every non-alphanumeric, non-whitespace character so `"don't"` stays one token; split on whitespace) live there and nowhere else, so scorecards are only ever comparable when scored by the same rules. Unit-tested (`WordErrorRateTests`) with no model and no corpus.
- **`TextShape`** (in `Sources`) counts what `WordErrorRate` normalizes away: how many of the reference's numbers, capitalized words and punctuation marks the model wrote as written, and whether the whole text matches. Pure and unit-tested (`TextShapeTests`). A model's update, or a later layer that fixes a model's text, is judged against these counts.
- **The harness test** is **env-gated** (`.enabled(if: RIVER_EVAL_CORPUS)`), exactly the `DictionaryEvalTests` shape. The normal `swift test` and CI never download a model and never touch the corpus.

The scorecard has a row for each clip and mode: word errors, the three `TextShape` counts, the cuts, the overlaps that did not align (`DictationStream.unalignedOverlapCount`), release-to-text, and the longest the shown text went without changing. Under the table it prints each clip's reference beside what was typed, and, when nothing was typed, the reason (`DictationStream.Outcome.emptyReason`).

**A silence clip reports what the model typed; it does not fail the run** (maintainer, 2026-11-25). **Why:** this replaces the rule that a silence clip producing text fails the run. A word typed for a key click is the model's behavior, left for a later layer ([0039](../planning/0039_pipeline-rule-owners.md), Findings explored), so a failed run would only repeat that. The run does fail when a clip of 30 s or more types under 80 % of its reference's words: that is River's or the engine's split of a long clip going wrong.

**The corpus is never committed.** Voice recordings are personal data and the repo is public — the same posture that keeps user content out of logs (anti-pattern #4). The harness fails with an actionable message when the env var is set but the directory or manifest is missing or malformed.

### Recording the corpus

The clips are recorded through River, so each carries the pre-roll and the key's clicks ([0039](../planning/0039_pipeline-rule-owners.md) D lists the scripts). A build that is not a release (`make install`) reads a hidden setting, `saveRecordingsFolder`, and saves each recording there at its release, as `recording-<date>-<time>.wav`, the 16 kHz samples the stream got. It is empty by default, and the setting, `RecordingFile` and the save are compiled out of release builds (`RIVER_RELEASE`), which never save audio.

```bash
defaults write com.river.app saveRecordingsFolder ~/river-eval-corpus    # on
defaults delete com.river.app saveRecordingsFolder                       # off, once the corpus is recorded
```

Turn it off when the corpus is done: while it is on, every dictation is saved. Each save is logged at `.notice` ("Saved this recording"); if a change of the setting shows no effect, quit and reopen River. `RecordingFile.load` reads a saved clip back to the sample; a file from elsewhere goes through WhisperKit's loader, which converts it and came back 640 samples short on a one-second file (2026-11-28).

### Corpus directory format

A local directory **outside the repo** (and outside `~/Desktop`|`Documents`|`Downloads`, which TCC blocks — e.g. `~/river-eval-corpus/`) containing the WAV clips and a `manifest.json`:

```json
{
  "clips": [
    { "file": "numbers-01.wav", "reference": "Dictating for 30 seconds, then about 10 to 15 seconds more.", "tags": ["numbers"] },
    { "file": "silence-01.wav", "reference": "", "tags": ["silence-heavy"] }
  ]
}
```

- `file` — clip filename, relative to the corpus directory.
- `reference` — what was said, as it should be written. Word errors ignore its casing and punctuation; `TextShape` counts them.
- `tags` — free labels, shown nowhere but the manifest, except **`silence-heavy`**: a clip with nothing said and an empty `reference`, reported as above.

### Running

```bash
RIVER_EVAL_CORPUS="$HOME/river-eval-corpus" swift test --filter TranscriptionEval
open -e eval-openai_whisper-small.en.txt    # the scorecard, written to the package root
```

It loads a real model and takes as long as the corpus takes to speak, so run it on its own, never beside a build.

- `RIVER_EVAL_MODEL` — the catalogue name of the model (default: `Constants.defaultModel`, i.e. `small.en`). Run once per model; the fixed corpus makes scorecards directly comparable.
- `RIVER_EVAL_OUT` — override the scorecard path (default: `./eval-<model>.txt`).
- `RIVER_EVAL_TRIM_THRESHOLD`, `RIVER_EVAL_TRIM_LEAD`, `RIVER_EVAL_TRIM_TAIL` — the silence trim's gate and its margins in seconds, to try a tuning without a code change ([0023](../planning/0023_silence-decoding-hardening.md)); the scorecard's header names any in force. `DictationStream` takes the trim as `trim:`.

## Offline model load (0004)

`CachedModelOfflineLoadTests` (env-gated by `RIVER_OFFLINE_LOAD`) loads a model River has already downloaded, in a test process that `sandbox-exec` denies network access, and expects it to reach `.ready`. It is the check behind loading a cached model from disk: before that fix, WhisperKit asked Hugging Face for the file list on every launch and an offline start failed. The command is in the test's doc comment; `--disable-sandbox` is required because SwiftPM otherwise applies its own sandbox inside this one, which macOS refuses.

## Related

- [tests.md](tests.md) — the general test conventions; [test-seams.md](test-seams.md) — the access seams these harnesses use
- [../architecture/distribution.md](../architecture/distribution.md) — the bundle assertions that back the generated assets
- [../planning/0028_identity-implementation.md](../planning/0028_identity-implementation.md) — the identity build the asset renderers came from
- [../planning/0022_transcription-eval-harness.md](../planning/0022_transcription-eval-harness.md) — the eval harness spec
