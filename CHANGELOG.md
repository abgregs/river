# Changelog

All notable changes to River are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html)
(see [docs/conventions/versioning-and-releases.md](docs/conventions/versioning-and-releases.md)).

<!-- Link definitions live above the first version header on purpose: the release
workflow extracts a section as everything between its header and the next one, and
Sparkle renders those notes literally in a <pre>, where stray link definitions would
show as raw text. -->

[Unreleased]: https://github.com/abgregs/river/compare/v0.3.0...HEAD
[0.3.0]: https://github.com/abgregs/river/compare/v0.2.1...v0.3.0
[0.2.1]: https://github.com/abgregs/river/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/abgregs/river/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/abgregs/river/releases/tag/v0.1.0

## [Unreleased]

### Added

- Settings, Dictation: "Type" chooses when your words appear. When I finish, the default, types once you finish, wherever your cursor is then, as before. As I speak types them at the cursor while you talk, a word at a time once River is sure of it, and never deletes a word it has typed. Clicking into another field or app ends the dictation; any words not yet typed are kept for Paste last.

## [0.3.0] - 2026-12-03

A setup window and a new Settings window, a dictation shortcut you record, Paste last and Copy last, live text, the 川 mark with a new recording indicator, and a second speech engine with NVIDIA Parakeet TDT v2.

### Added

- A setup window on first launch takes you through four steps: permissions, a model, the dictation shortcut, and a short trial. It asks for Microphone and Accessibility, and for Input Monitoring only where your macOS still needs it. Nothing downloads until you pick a model, and if you quit part-way, setup picks up where you stopped. River starts dictating once setup is done. An existing install with its permissions and model never sees it.
- A switch in Settings, "Keep the microphone ready", on by default. Turned off, it restores the previous behaviour: the microphone opens on the key press and closes after the recording.
- Live text: ⌃⌥L shows or hides your words above the recording indicator as you speak. It starts hidden, and River remembers your choice.
- You record the dictation shortcut in Settings instead of picking it from a list: a single modifier key, or a combination such as ⌃⌥Space. Either works in Hold, Tap and Double-tap.
- Two shortcuts bring back your last transcription: Paste last (⌃⌥V) types it again at the cursor, without touching the clipboard, and Copy last (⌃⌥C) copies it to this Mac's clipboard only. Both can be changed in Settings.
- Esc cancels a recording, as fn does. Esc reaches other apps as usual between recordings.
- A new speech model, NVIDIA Parakeet TDT v2: fast and accurate English with punctuation.
- Settings' Model section names the folder where models are saved and the space they take, and deletes a downloaded model you no longer use.
- Clicking the version in Settings opens About River, which credits each model and the open-source packages River uses, and points to the full notices.
- A new recording indicator, Glass: a pane of frost over 川 that your voice ripples and clears, with stronger ripples when you speak louder.
- You can dictate before the speech model is ready. River records as usual and types your words once the model has downloaded and is ready. If you finish speaking first, a status in the recording indicator's place shows what it is waiting for: the download with its percentage, then the preparation, then a check as the text types.
- If the model fails to load, River keeps your recording and transcribes it the next time the model loads, holding the text for Paste last instead of typing it. Settings shows how many recordings it kept. Kept recordings stay in memory only, so quitting River discards them.
- While a dictation waits for the model, the menu offers Cancel Dictation, which discards it. The model keeps loading.

### Changed

- Tap is the default way to dictate: tap the shortcut to start and tap it again to stop. If you never changed Start by, River now starts in Tap after this update; choose Hold under Settings → Shortcuts to keep holding the key.
- Copy Last Transcription keeps its copy on this Mac: Universal Clipboard no longer carries it to your other devices.
- A new Settings window with five sections: Shortcuts, Dictation, Model, General and Permissions. Its Permissions section replaces the menu's Permissions… item, and shows the same rows as setup: Grant, a panel with River's icon to drag onto System Settings' list, and a status that updates as soon as you grant.
- If you turn off a permission River needs after setup, Settings opens on Permissions to show what is missing.
- Choosing another model keeps the current one working until the new one is downloaded and ready. A model chosen during a dictation takes over when that dictation ends.
- Caps Lock and fn can no longer be the dictation key. A saved Caps Lock or fn becomes Right ⌥, the default.
- A new mark: River is now 川, in the menu bar and in the app icon. While River records, a red dot sits beside 川 in the menu bar; while it transcribes, the dot turns a muted gray.
- The recording indicator draws 川 and is monochrome. When you press, the panel appears, then 川's strokes, faint, then the frosted glass once the microphone hears you; on release the glass leaves, the strokes stay while River transcribes, then the panel leaves. Nothing shows while River loads its model at launch.
- The model's download and preparation show as a ring, with the real download percentage, in the recording indicator's place, in Settings and in the menu bar, in place of the menu bar's arrow and ellipsis. A model that couldn't load shows the ring in red with an exclamation mark.
- The floating panels (the recording indicator, statuses and the live text) follow Light and Dark mode, and are solid, so they look the same over any desktop. The recording indicator is lit from the upper left like a pane of glass.
- The recording indicator is a small square just above the Dock, or just above the bottom of the screen when the Dock is hidden.
- River transcribes while you speak, so the text of a long dictation types soon after you stop. It is still typed once, at the end.
- When River can't type a dictation, because you switched apps or no text field has focus, one message says "Couldn't paste" and names the Paste last shortcut. River holds the text until you paste it.
- Paste last works while you dictate, and while River transcribes: it types the previous transcription at once, and the new dictation's text follows. It used to do nothing until River was idle. In Hold mode with a single modifier key, such as Right ⌥, pressing Paste last or Copy last while you dictated used to throw that dictation away; now the dictation carries on until you release the key.
- A dictation in which the model hears no words now ends quietly with every model: nothing is typed and no error shows, and the live text keeps going. A Whisper model used to show "Couldn't transcribe".
- The recording indicator reads your voice on a scale measured from real speech on the built-in microphone: a quiet room keeps it still, and soft, normal and raised speech look different. Before, normal speech already filled it.

- The microphone stays ready while River can take a dictation (permissions granted, the Mac awake and unlocked, including while the model loads), and each recording starts from the last half second of audio, so a word spoken the instant you press keeps its first sound. The last half second is kept in memory and discarded continuously; nothing is saved, transcribed or typed until you press the key. The microphone indicator stays on while River is open and able to dictate.
- With AirPods or another Bluetooth headset selected as the input, River records from the Mac's built-in microphone instead, on Macs that have one. The headset is never switched into call mode, so music and calls keep their quality while you dictate, and the recording is at the Mac microphone's full rate. A Mac without a built-in microphone keeps using the headset.

### Fixed

- A word spoken the instant you press no longer loses its first sound (the microphone is already open; see Changed above).
- A dictation no longer lands in the wrong app when you switch apps after you stop speaking and before the text is ready. River holds the text instead; Paste last or Copy Last Transcription puts it where you want it.
- Pressing to dictate while the model is still loading no longer shows "Model still loading" and drops the press: the dictation records and waits (see Added above).
- A recording no longer stops hearing you when the audio device changes part-way, for example when a microphone is unplugged. The first recording with AirPods connected used to come back empty for this reason.
- A recording whose audio stops arriving part-way now ends on its own within a couple of seconds, types the words heard before the loss, and says so, instead of running on and typing the fragment as if it were the whole dictation.
- The last character of a dictation typed into Claude Code no longer lands earlier in the text.
- A long dictation typed into a terminal app such as Claude Code loses text less often: River pauses for an instant between groups of keystrokes. It can still happen (see Known issues).
- The recording indicator no longer stops appearing after a full-screen window closes. It used to stay hidden on every desktop until River was relaunched.
- A model that fails to load can be tried again from Settings, with Try Again. It used to need a relaunch.
- River no longer waits several seconds before typing when the app in front is slow to answer macOS's accessibility requests.
- River no longer crashes when a model's tokenizer files are unusable. The model fails to load and says so.
- With sounds on, a recording with no speech plays the end sound, not the cancel sound.
- Pressing Paste last twice quickly types the text twice, one after the other, instead of mixing the two.
- Paste last stops when you press and hold a dictation shortcut made of several keys, such as ⌃⌥Space, whether it is typing or waiting to type, so its text never arrives under those keys.
- After you cancel a dictation, River finishes the transcription it was running before it transcribes the recordings it kept, instead of running both at once.
- Switching apps while River types a dictation stops the typing there, instead of sending the rest into the other app. River holds the whole dictation for Paste last, the part already typed included.

### Known issues

- **A recording can be cut short while the Mac is very busy.** Under heavy processor load, River can take audio that arrives late for audio that was lost: it ends the recording, shows "Recording cut short" and types what it heard so far. Dictate the rest again.
- **A long dictation can lose text in a terminal.** A long transcript typed into a terminal app, seen with Claude Code in VS Code's terminal, can arrive with a stretch of text missing. Copy last (⌃⌥C) and a normal paste (⌘V) bring it back whole.
- **Paste last while ⌃ or ⌘ is held to dictate is not checked.** In Hold mode with a single modifier as the dictation key, Paste last types while that key is still down. With ⌥ the text arrives as written. With ⌃, or with ⌘ and a Paste last shortcut that uses ⌘, it is untested: the app in front might read the letters as commands.
- **A paste that fails during a recording shows nothing until River is idle.** Paste last pressed mid-dictation with no text field focused types nothing and shows no status. The menu bar shows the error once the dictation is over.
- **A download that fails part-way is not checked.** Its failed status, Try Again and the recording River keeps were not tried on a Mac with a real download that stopped part-way.
- **A model's first preparation can take minutes.** After a download, macOS compiles the model for this Mac: about 20 seconds for Parakeet TDT v2 and minutes for the large Whisper models. A cleaning tool that empties caches makes it happen again. You can dictate meanwhile; the text types once the model is ready.
- **Switching between two large models holds both in memory.** The new model loads beside the one in use, about 3 GB for Whisper Large v3 Turbo and Distil Large v3 together, until the switch is done. Its effect on an 8 GB Mac is not measured.
- **The live text can waver after a long pause.** After a pause of about 20 seconds, the live text can take several seconds to catch up. The typed text is right.
- **Trailing invented text.** After real speech, the model can append a plausible sentence that you never said — most often when a dictation ends with silence or breath. Silence trimming and no-speech gating reduce it; they do not eliminate it. Check what lands before sending it.
- **The shortcut recorder says little to VoiceOver.** VoiceOver announces a refused shortcut, but not that recording started, that a shortcut was saved, or that recording was cancelled.
- **Contrast of the recording indicator.** Increase Contrast does not change the indicator, whose strokes are faint while River waits to hear you, and in Light mode its frosted strokes measure 2.65:1 against the panel, below 3:1.
- **Microphone access turned off can't be granted again from River.** If you click Don't Allow in setup, or turn River's Microphone switch off in System Settings, Grant does nothing. Turn River on under System Settings → Privacy & Security → Microphone, then quit and reopen River. Until you reopen it, a dictation can show the recording indicator and type nothing.
- **Apple Silicon and macOS 14+ only.** There is no Intel build.
- **English only.** River transcribes English.

## [0.2.1] - 2026-10-08

A smaller app that starts without a network, and taps that no longer get lost.

### Changed

- River is about half its previous size: the app is 4.7 MB, down from 9.2 MB, and the download shrinks too. It no longer carries its debug symbols, or the Intel code in its update framework, neither of which it ever used.

### Fixed

- The model picker's sizes now match the download. The larger models were listed at less than half their real size: Small is about 490 MB, Distil Large v3 about 1.5 GB, and Large v3 Turbo about 1.6 GB.
- In Single Tap and Double Tap modes, a tap River turns down no longer swallows your next one. Tapping while the model was still preparing, while a permission was missing, or while the last dictation was still transcribing used to make the following tap do nothing.
- River no longer goes online every time it starts. When the speech model is already downloaded, River loads it straight from disk, so "Preparing model" finishes sooner and River works without a network connection. Before, an offline start with the model already downloaded failed until River was relaunched.

### Known issues

- **First recording with AirPods can come back empty.** With AirPods connected, the first dictation after launch can capture nothing: opening the microphone switches the AirPods to their call mode, and the recording stops hearing you. The next dictation works.
- **A word spoken the instant you press can lose its first sound.** Recording starts a fraction of a second after the key press; pause for a beat before speaking.
- **Trailing invented text.** After real speech, the model can append a plausible sentence that you never said — most often when a dictation ends with silence or breath. Silence trimming and no-speech gating reduce it; they do not eliminate it. Check what lands before sending it.
- **Switching models mid-download.** A model still downloading in the background can make a cached model look unavailable, and a failed load needs a relaunch to retry.
- **Permissions may need a Refresh.** After granting a permission in System Settings, onboarding does not always notice on its own; press Refresh, and on a first launch after an update you may need to relaunch River.
- **Apple Silicon and macOS 14+ only.** There is no Intel build.
- **English only.** The shipped models are the `.en` family.

## [0.2.0] - 2026-09-27

A new look, and dictations that are quick or quiet now come through.

### Changed

- A new mark: River is now a lowercase r built from rounded squares, in the menu bar, the app icon, and the recording indicator.
- The recording indicator: while you speak, the r's squares drop into a turquoise level meter whose four columns move independently; while transcribing, they return to the r and a band of light runs through it. Reduce Motion swaps the two with a quick fade, and Increase Contrast brightens the dim squares.
- While River gets its speech model ready at launch, the indicator shows the r with a slow band of light instead of a spinner, and the status reads "Preparing model" instead of "Loading".

### Fixed

- Quiet dictation is no longer thrown away. A recording spoken softly could be treated as silence and discarded without transcribing or saying so; the silence trim now scales with how loudly you spoke, and normal speech is trimmed exactly as before.
- Quick dictations of a second or two no longer come back empty: River keeps the start of each word and gives very short clips the surrounding silence the speech model needs.

### Known issues

- **First recording with AirPods can come back empty.** With AirPods connected, the first dictation after launch can capture nothing: opening the microphone switches the AirPods to their call mode, and the recording stops hearing you. The next dictation works.
- **A word spoken the instant you press can lose its first sound.** Recording starts a fraction of a second after the key press; pause for a beat before speaking.
- **"Preparing model" shows on every launch.** The indicator shows it for a few seconds after each launch, even when the model is already downloaded.
- **Trailing invented text.** After real speech, the model can append a plausible sentence that you never said — most often when a dictation ends with silence or breath. Silence trimming and no-speech gating reduce it; they do not eliminate it. Check what lands before sending it.
- **Switching models mid-download.** A model still downloading in the background can make a cached model look unavailable, and a failed load needs a relaunch to retry.
- **Permissions may need a Refresh.** After granting a permission in System Settings, onboarding does not always notice on its own; press Refresh, and on a first launch after an update you may need to relaunch River.
- **Apple Silicon and macOS 14+ only.** There is no Intel build.
- **English only.** The shipped models are the `.en` family.

## [0.1.0] - 2026-09-18

First public release — a macOS menu bar dictation app with fully on-device transcription.

### Added
- Dictation cycle: hold (or tap) an activation key, speak, and the text is typed in at your cursor.
- Three activation modes — Hold (push-to-talk), Single Tap, and Double Tap.
- Configurable activation key with ten modifier-key options (default: Right Option).
- On-device transcription via WhisperKit (`small.en`, ~240 MB, downloaded on first launch); no audio or text ever leaves your Mac.
- Keystroke-injection text insertion — your clipboard is never read or written.
- A guard that skips non-editable targets, so dictation can't fire text into the wrong place.
- Live settings: activation key and mode changes apply instantly, no restart.
- Launch at login.
- Guided onboarding for the Microphone, Input Monitoring, and Accessibility permissions.
- Menu bar status that tracks the cycle (Ready → Recording → Processing) and surfaces errors, using River's own slat glyph.
- A recording indicator: three strands that follow your voice while listening, and carry a flowing crest of ink while transcribing. It never takes focus, so the text still lands where you were typing.
- Transient error toasts with a recovery hint, and a model-loading label during first-launch warm-up.
- Cancel an in-flight recording with the fn key, or from the menu.
- "Copy Last Transcription" in the menu, for when a paste goes somewhere unexpected.
- Optional sound cues on recording start and stop — **off by default**.
- A model picker with four curated WhisperKit models.
- Silence trimming and no-speech gating, so an accidental activation is less likely to paste invented text.
- In-app update checks via Sparkle.
- Signed and notarized `.dmg`, plus a Homebrew cask (`brew install --cask abgregs/river/river`).

### Known issues

- **Trailing invented text.** After real speech, the model can append a plausible sentence that you never said — most often when a dictation ends with silence or breath. Silence trimming and no-speech gating reduce it; they do not eliminate it. Check what lands before sending it.
- **Switching models mid-download.** A model still downloading in the background can make a cached model look unavailable, and a failed load needs a relaunch to retry.
- **Permissions may need a Refresh.** After granting a permission in System Settings, onboarding does not always notice on its own; press Refresh, and on a first launch after an update you may need to relaunch River.
- **Apple Silicon and macOS 14+ only.** There is no Intel build.
- **English only.** The shipped models are the `.en` family.
