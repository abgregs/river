# Requirement: Core Feature

## User story

> As a Mac user, I press (or tap) a configurable modifier key, speak, release (or tap again), and my words appear as text wherever my cursor is focused — without my voice or text leaving my device.

## Acceptance criteria

1. **Activation works.** The configured activation key triggers recording per the selected mode (see [activation-key-and-mode.md](activation-key-and-mode.md)).
2. **Recording captures real audio.** Pressing the key (Hold mode) or completing a tap (tap modes) produces a non-empty audio buffer for any utterance ≥ ~100 ms. Recording of length 0 must not silently succeed; either capture or fail loudly.
3. **Transcription happens locally.** WhisperKit or FluidAudio, whichever runs the chosen model, runs on-device. No network call for the transcription itself.
4. **Text appears at the cursor.** By default the text is typed once, at release; with Settings' "Type" set to As I speak, each word is typed as soon as River is sure of it, into the field focused at the press, and focus moving ends the dictation ([../planning/0042_type-as-you-speak.md](../planning/0042_type-as-you-speak.md)). The transcription is typed in as synthesized Unicode keystrokes into whatever text field currently has focus — **the clipboard is never touched** (no copy/paste, nothing to restore). When the focused element is clearly non-editable (a focused button, a selected list row or DOM node), insertion is skipped, River holds the text, the menu bar shows "No text field focused", and the status in the indicator's place says "Couldn't paste" with the Paste last shortcut ([../planning/0004_model-loading-indicator.md](../planning/0004_model-loading-indicator.md)); an ambiguous target proceeds (fail-open). See the insertion guard and "No AX-API path" in [../architecture/river-pipeline.md](../architecture/river-pipeline.md).
5. **Visible feedback at every state.** The menu bar icon reflects state with River's mark: 川 for idle (`.idle`; its label says Ready, or "Setup isn't finished" until setup lets River dictate), 川 with a red recording dot for Listening (`.recording`), and 川 with the same dot in muted ink for Transcribing (`.processing`) — see [../architecture/app-state-and-menu-bar.md](../architecture/app-state-and-menu-bar.md). Opening the menu shows a matching label ("Ready" / "Recording..." / "Processing..."), and the recording indicator shows the same cycle on screen ([../design/identity-studies.md](../design/identity-studies.md)).
6. **No data leaves the device.** Audio, transcribed text, and dictionary terms are never sent over a network by the app itself. River's one clipboard write, Copy last, is marked for this Mac only (`currentHostOnly`), so Universal Clipboard never carries it to another device ([../research/pasteboard-current-host-only.md](../research/pasteboard-current-host-only.md)). The app has two network behaviors, and neither carries user data: the model's engine downloads its files from Hugging Face the first time that model is used (a downloaded model then loads from disk with no network), and Sparkle checks for updates, automatically only if the user agrees at first launch, otherwise when they choose "Check for Updates…" ([../architecture/distribution.md](../architecture/distribution.md)). **Why:** this rule once named the model download as the only network behavior; Sparkle ([0009](../planning/0009_sparkle-auto-update.md)) shipped in v0.1.0 as a second, opt-in one. What the rule protects is user data, and both behaviors keep it on the device. Copy last was shared like any copy until 2026-12-02: the one way text left the Mac without River sending it, against the README's promise that your text stays on your Mac (maintainer, 2026-12-02).
7. **Settings change without restart.** Changes to the activation key or mode in Settings apply within one second, without quitting the app. See [activation-key-and-mode.md](activation-key-and-mode.md).
8. **First-launch setup guides the user through permissions and a model.** See "First-launch setup" below.
9. **A feature added later is opt-in.** It ships switched off and with no shortcut of its own until the user turns it on, and it changes neither setup nor the defaults. The shortcuts River has today (Dictate, Paste last, Copy last, live text) are part of River as it comes; each can be moved to other keys ([../planning/0036_settings-and-shortcuts.md](../planning/0036_settings-and-shortcuts.md)). **Why:** the README's promises describe River as it comes, and "Extras are opt-in" is one of them (maintainer, 2026-12-02).

## First-launch setup

On first launch River opens its setup wizard ([../planning/0040_onboarding-model-step.md](../planning/0040_onboarding-model-step.md)): Permissions, Model, Dictation shortcut (with Start by), and All set, with one optional trial dictation. Each step is saved when the user confirms it with Continue, so a quit resumes on the first step still waiting for them. The window cannot be closed until setup is done; Quit River is written out at its foot.

- **Permissions:** Microphone and Accessibility, each with its use, its live status and Grant. Microphone's Grant shows the system's dialog; Accessibility's opens its list in System Settings with a panel beside it: switch River on, or drag River from the panel onto the list. Input Monitoring gets a row only on a Mac where macOS still requires it, and River then reopens itself onto the same step. The step notices each grant by itself, with no Refresh button.
- **Model:** nothing downloads until the user picks a model; the suggested one is marked. The user goes on to the shortcut while it downloads and gets ready, and the shortcut's Continue waits for it, saying what it waits for.
- **Until setup lets River dictate,** a press of the shortcut is declined before any audio is recorded, with "Setup isn't finished". On the last step, All set, it works for the trial.
- **Confirming the shortcut** marks setup complete for good, the model being ready by then, and the wizard moves to All set, with its check, where Done (or the window's close) closes it. **Why:** this replaces completion at Done: Done is only a way to leave the wizard, and setup is complete once the user reaches the last step with the model ready (maintainer, 2026-12-01). The wizard never comes back. After that, a permission that is lost brings the Settings window forward on Permissions instead, a wizard still open on All set staying where it is. An install that already has its permissions and its model on disk is marked complete without the wizard.

There is no Skip: every build, dev or release, passes the Permissions step only with its permissions granted (see [../architecture/permissions.md](../architecture/permissions.md)).

## Non-requirements (deliberately out of scope)

- Cloud transcription fallback.
- Non-English dictation. The default model is Whisper's English-only `small.en` variant, so dictation only supports English for now; that may change later (the planned model picker is the natural seam for offering multilingual variants). **Why:** at the model sizes River targets, the `.en` variants transcribe English measurably better than the same-size multilingual model and can't misdetect the spoken language.
- Multi-language UI (the app UI is English-only).
- Mac App Store distribution.
- iOS / iPadOS support.

## Related

- [activation-key-and-mode.md](activation-key-and-mode.md) — the activation gesture in detail
- [../architecture/river-pipeline.md](../architecture/river-pipeline.md) — the implementation of the cycle
- [../architecture/app-state-and-menu-bar.md](../architecture/app-state-and-menu-bar.md) — how the menu bar renders state and errors (item 5)
- [../architecture/permissions.md](../architecture/permissions.md) — what each permission enables
