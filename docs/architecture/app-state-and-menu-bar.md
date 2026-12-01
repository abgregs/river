# Architecture: AppState and the menu bar

How the UI observes the dictation cycle without the cycle knowing the UI exists.

[`RiverSession`](river-session.md) is deliberately UI-agnostic — it imports no SwiftUI and exposes Combine publishers (`state`, `errors`, `notices`). `AppState` is the thin bridge that turns those publishers into something SwiftUI can observe; the menu bar reads `AppState`. **Why:** the session stays a pure cycle owner and the test surface, while the UI stays a pure function of observed state. Neither reaches into the other.

## AppState — the Combine → `@Observable` bridge

`AppState` is `@MainActor @Observable` and holds exactly what the UI renders:

```swift
@MainActor @Observable
final class AppState {
    private(set) var state: RiverState = .idle
    private(set) var errorMessage: String?
    private(set) var notice: String?
    private(set) var dictationStatus: DictationStatus?   // the status in the mark's place (0004, 0018)
    var hidesPanel: Bool                                  // the panel leaves before .idle for a status
    private(set) var downloadProgress: [String: Double]   // each model's download, by name
    private(set) var keptRecordingCount: Int
    private(set) var isDictationWaiting: Bool             // the menu's Cancel Dictation
    private(set) var isDictationAllowed: Bool             // setup lets River dictate (0040)
    func bind(to session: RiverSession)   // sinks session.state, errors, notices, dictationEvents, …
}
```

`AppDelegate` constructs one `AppState`, calls `bind(to: session)` once at launch, and hands it to the `MenuBarExtra`. The `cancellables` set is `@ObservationIgnored` so subscription bookkeeping doesn't trip observation.

Three rules live in the update entry points (all `internal` for testability — see [../conventions/test-seams.md](../conventions/test-seams.md)):

- **`apply(_ state:)`** — a fresh `.recording` clears `errorMessage`; leaving `.recording` clears `notice`, so a recording-context message never outlives the recording it described.
- **`apply(_ error:)`** — the **single choke point** where a `RiverError` becomes display text; it also sets the status `ErrorStatusPresentation` maps the error to: `.error` with fixed copy, so no redaction is needed there, or `.held` for a paste that failed, the status an app switch shows ([0004](../planning/0004_model-loading-indicator.md)). It runs `LogRedaction.redactUserPaths(_:)` exactly once here, so a `/Users/<name>` path in a framework error can't ride onto the menu (and into a screenshot). This is the UI half of [ADR 0002](../decisions/0002-log-redaction-over-debug-flag.md); the log half redacts at the log sites. **Why:** a failed paste is held text because River can't yet tell why it couldn't type, and it holds the text either way, so one status, Couldn't paste with the Paste last shortcut, covers both (maintainer, 2026-11-27).
- **`apply(notice:)`** — sets `notice` from a `session.notices` message (a live activation-settings change applied during a tap-mode recording). A recording-context heads-up, separate from `errorMessage`, with the clear-on-end lifecycle above. Only the menu shows it (since 2026-11-24).
- **`apply(dictationEvent:)`**, with the state and model entry points — the status row's timing ([0004](../planning/0004_model-loading-indicator.md)). `.processing` schedules a reveal at `KawaIndicatorTimeline.statusHandOff` (0.90 s, the panel's exit plus a beat): a dictation still waiting for the model then shows the model's phase, which follows the model to ready; a model ready sooner shows nothing. While it waits, or once any status is set during `.processing`, `hidesPanel` lets the mark's panel go, and the view draws the status once the panel has gone. A failed load (`.recordingKept`), held text (`.textHeld`, or a paste that failed) and an error show for `statusHoldSeconds` (4 s), plus the hand-off when set while a panel may be up (River busy, or idle with the panel still leaving, timed by `longestExit`), so at least 4 s on screen, a failure ending early if the model loads after all; ready stays until its check is drawn and `statusReadyHoldSeconds` more, and until the text has typed: a hold that runs out during `.processing` keeps its status until `.idle`. A fresh `.recording` clears it all. The timers go through the injected `TimerScheduler`. `isDictationWaiting` lasts from `.waitingForModel` until the model is ready or fails, or River is idle again, so the menu's Cancel Dictation never outlives the wait. **Why:** it once stayed set when the model was ready before the row showed, and Cancel Dictation then did nothing (fixed 2026-11-22).

## RiverError — the cycle-failure surface

`RiverSession` exposes `var errors: AnyPublisher<RiverError, Never>`. `RiverError` has one case per cycle stage (`.audioCapture` / `.transcription` / `.textInsertion`, each wrapping the underlying error), and two for a press declined before any stage runs (`.permission(capability:)`, `.setupIncomplete`, [0040](../planning/0040_onboarding-model-step.md)). `handleDeactivate` emits the matching case from each stage's `catch` **without disturbing the return to `.idle`** — the error is a side signal, not a control-flow change (the cycle still always lands back at `.idle`; see [river-pipeline.md](river-pipeline.md)).

## MenuBarPresentation — pure state → visuals

The icon/label contract is a pure function, extracted from the view so it's unit-tested without standing up SwiftUI:

```swift
enum MenuBarPresentation {
    enum Glyph: CaseIterable { case ready, listening, transcribing; var assetName: String }
    struct Ring: Hashable { let phase: StatusRing.Phase; let eighths: Int? }
    enum Icon: Equatable { case glyph(Glyph); case ring(Ring); case symbol(String) }
    struct Visual: Equatable { let icon: Icon; let statusLabel: String; var statusRing: Ring? }
    static func visual(state: RiverState, hasError: Bool, modelLoadState: ModelLoadState, fraction: Double?,
                       dictationAllowed: Bool) -> Visual
}
```

Mapping (per [../requirements/core-feature.md](../requirements/core-feature.md) item 5):

| State | Icon | Label |
|---|---|---|
| `.idle` | 川 (`MenuBarReady`, template) | Ready |
| `.idle`, setup not finished | 川 (`MenuBarReady`, template) | Setup isn’t finished, until setup lets River dictate ([0040](../planning/0040_onboarding-model-step.md)) |
| `.recording` | 川 with the red recording dot (`MenuBarWithDot`, the dot drawn by River) | Recording... |
| `.processing` | 川 with the dot in muted ink (`MenuBarWithDot`, the dot drawn by River) | Processing..., or the model's words below while a dictation waits for it |
| `.idle`, model downloading | the status ring's arc, in eighths | Downloading model… 62% |
| `.idle`, model getting ready | the status ring | Getting the model ready… |
| `.idle`, model couldn't load | the status ring with an exclamation mark | Couldn’t load the model |

The cycle states draw River's own mark: Ready is 川 (`MenuBarReady`, [../design/kawa-identity.md](../design/kawa-identity.md), replacing the stones r since 2026-11-02), Listening adds the red recording dot, and Transcribing turns it to muted ink (2026-11-04). The PNGs are template images the system tints. **Why:** the menu bar takes its look from the wallpaper, not from Light or Dark mode, so only a template image follows it; a colored image per mode measured about 1.5:1 on a tinted bar (on device, 2026-10-15; [../design/color.md](../design/color.md)). A template image cannot carry the red, so Listening and Transcribing are drawn when the bar draws them (`MenuBarGlyphImages.withDot`): the mark in the bar's text color and the dot in the red for the bar's own appearance, or in the text color at `menuBarMutedDotOpacity`, so both still follow the wallpaper. The model's states draw the status ring ([0004](../planning/0004_model-loading-indicator.md)), still and in one tone: `MenuBarRingImages` renders `StatusRing`'s frame at runtime as a template image, the arc in eighths of the download so the icon redraws eight times at most, cached per step. **Why:** this replaces `arrow.down.circle`, `ellipsis` and the failed load's `exclamationmark.triangle` (decided 2026-11-21): the indicator, Settings and the menu show the model's state with one ring, and the menu bar is one more place that shows it. A cycle error keeps its SF Symbol.

A pending error overrides **only the `.idle` icon** with `exclamationmark.triangle`; an active state's icon always wins (errors surface at end-of-cycle, so a live `.recording`/`.processing` glyph is never masked by a stale error). The label always reflects the raw state.

`RiverApp`'s `MenuBarExtra` label and content both render from `MenuBarPresentation.visual(state:hasError:modelLoadState:fraction:dictationAllowed:)` — the label switching on `Icon` to draw a glyph image (`MenuBarGlyphImages`: the template PNG, or the PNG with its dot drawn over it), the ring, or an SF Symbol — with the error message and any recording-context `notice` shown as extra menu lines when present. The status line shows the ring beside its words for the model's states, a failure in akane.

The menu holds the status line (with an error or notice when there is one), "Cancel Recording" (only while recording), "Cancel Dictation" (only while a dictation waits for the model: it throws the dictation away through `RiverSession.cancelWaiting()`), "Copy Last Transcription", "Check for Updates…" (release builds only), "Settings…" and "Quit River" ([../planning/0036_settings-and-shortcuts.md](../planning/0036_settings-and-shortcuts.md)). "Settings…" calls `SettingsWindowController.show()`: one native window, kept for the session, whose Permissions section replaced the "Permissions…" item. Its rows bind to `@AppStorage(Settings.x.name)`; the Shortcuts section records each row through its own `ShortcutRecorderHooks`, which reach the session's `pauseShortcuts`, `resumeShortcuts` and `availability(of:for:)` and save the row's setting through `SettingsStore`, and reads `AppState.shortcutRegistrations` for a shortcut that failed to register; the Model section reads `AppState.modelSelection` (the model in use, its load state, and the model loading beside it, from `TranscriptionManager.selection`), `downloadProgress` and `keptRecordingCount`, draws each load with the status ring, and chooses through `RiverSession.selectModel(_:)`. It deletes a downloaded model through `RiverSession.deleteModel(_:)`, which calls `TranscriptionManager.deleteModel(named:)`, the owner of the model files ([../planning/0038_model-storage.md](../planning/0038_model-storage.md)). Which models read as downloaded, each model's folder, the space a delete frees and the models folder's total come from `ModelStore`, the same value `TranscriptionManager` loads and deletes through, which the Settings window receives from `AppDelegate` as `transcription.store`. **Why:** the section once asked each engine's loader directly, so it could show files other than the ones a delete removed, and its tests read the Mac's real models (2026-11-20).

## The seam is reusable

`AppState` is the shared observation seam: the recording indicator ([../planning/0002_recording-indicator-hud.md](../planning/0002_recording-indicator-hud.md), rebuilt as the river indicator in [0028](../planning/0028_identity-implementation.md)) is just another observer of the same `state`, `inputLevel`, `isAudioFlowing`, `dictationStatus`, `hidesPanel`, `downloadFraction`, `liveTranscript`, and `isLiveTextShown` — not a new path into the session. Nothing shows at launch while the model loads: the status in the mark's place speaks only once a dictation ends before the model is ready, text is held, or a cycle fails. `isAudioFlowing` turns true on the first level reading of a recording and false in any other state; the mark starts its voice layer on it, so a dead microphone never looks live ([../design/kawa-identity.md](../design/kawa-identity.md)). The mark or its status, and the streaming transcript, render as one bottom-anchored stack in one window ([../decisions/0003-floating-ui-one-window-stack.md](../decisions/0003-floating-ui-one-window-stack.md)).

A notice belongs to the recording it describes. `apply(_:)` clears it both when a recording **starts** and when one ends. **Why:** `handleCancel` sends `.idle` and *then* the cancel notice, so clearing only on the way out cannot catch it, and the message rode into the next recording (planning [0017](../planning/0017_cancel-recording.md)'s canceled-notice bleed, seen on device 2026-09-17).

`lastRecordingWasCanceled` records how the most recent recording ended. `apply(_:)` sets it as the state leaves `.recording`: only a cancel goes straight to `.idle`, and a stop always passes through `.processing`. **Why:** an observer of `state` runs once per turn, not once per change. An all-silence recording leaves `.processing` in the same turn it enters it (planning [0023](../planning/0023_silence-decoding-hardening.md)), so the sound cues ([0016](../planning/0016_recording-sound-cues.md)) see `.recording → .idle` for both a cancel and a silent stop. They read this flag to choose the cancel cue or the end cue.

## Related

- [river-session.md](river-session.md) — the UI-agnostic cycle owner whose `state`/`errors` publishers this bridges
- [river-pipeline.md](river-pipeline.md) — where `RiverError` is emitted per stage
- [../decisions/0002-log-redaction-over-debug-flag.md](../decisions/0002-log-redaction-over-debug-flag.md) — why the error message is path-redacted at this boundary
- [../decisions/0003-floating-ui-one-window-stack.md](../decisions/0003-floating-ui-one-window-stack.md) — why the floating surfaces share one window and one stack
- [../requirements/core-feature.md](../requirements/core-feature.md) — item 5, the visible-feedback requirement this satisfies
- [../conventions/test-seams.md](../conventions/test-seams.md) — the `apply` / `visual` test seams
