# Settings and shortcuts (0036)

**Status: PR 7 merged ([#92](https://github.com/abgregs/river/pull/92)) and PR 8's shortcut engine merged ([#90](https://github.com/abgregs/river/pull/90)); PR 8's recorder merged ([#93](https://github.com/abgregs/river/pull/93)); PR 9 merged ([#95](https://github.com/abgregs/river/pull/95)); PR 10 built (2026-11-18).** Every setting River offers in `v0.3.0`, how the settings panel groups and labels them, and how River registers and records its shortcuts. Agreed with the maintainer on 2026-11-04 and 2026-11-05. PRs 7 to 10 of the `v0.3.0` plan ([current-focus.md](current-focus.md)) build it. The panel's visual design (layout, icons, size) is PR 7's design rounds, not this spec. The live text and microphone decisions are in [0034](0034_live-text-and-microphone-settings.md). The mechanism rests on [../research/shortcut-registration.md](../research/shortcut-registration.md) and [../research/shortcut-recorder.md](../research/shortcut-recorder.md).

## The panel

- **One settings window replaces today's.** It is an ordinary macOS window with River's tint inside, one section per area below (maintainer, 2026-11-09, settings panel study round 11). macOS draws its frame: corner, edge and shadow. The window's title is the section shown, hidden on screen. **Why:** Apple's guidelines say to avoid custom window frames. River draws the three window buttons itself (`WindowButtons`; maintainer, 2026-11-28): 20 pt in from the top and the left, where a macOS window with a toolbar, such as a Finder window, puts its own (measured on macOS 15.7, 2026-11-29; first built at 16 pt, and a plain title bar puts them 8 pt in), and the left column's first label starts 26.5 pt below them, the gap Finder leaves before its sidebar's first heading, with close in akane and minimise and zoom dimmed; like macOS's, close is dimmed too while the window is not the key window. **Why:** this replaces macOS's own buttons, kept in round 11 because Apple's guidelines say to avoid custom window controls. The maintainer found them "really, really tightly snug" to the corner and wanted them to have "a bit more room to breathe", with the close button in River's red; macOS's buttons can be neither moved reliably nor recoloured. The rail's ground is the text color at 4.5 % over the tint, so the list of sections reads apart from the section shown (maintainer, 2026-11-28). It does not use `HUDSurface`; the floating surfaces take its edge instead ([../design/color.md](../design/color.md)). PR 7 removes the SwiftUI `Settings` scene and `SettingsView`.
- **It stays open behind other apps** (maintainer, 2026-11-10). It is a normal-level window: it neither floats over the app in front nor closes when River loses focus, so you can grant a permission in System Settings and come back to it.
- **Pop-up menus are the system's.** Their highlight is the user's accent colour, as are the keyboard focus ring and selected text; only River's own controls are monochrome (maintainer, 2026-11-10). **Why:** AppKit draws its menus in the system's colours, and recolouring them means River drawing every item itself, which is the custom control Apple's guidelines warn against.
- **It opens from "Settings…" in the menu bar menu** (⌘, while the menu is open, as today). One panel at a time; choosing "Settings…" again brings it forward.
- **It makes River the active app while it is open**, as "Settings…" does today. Unlike the indicator's panel, it can become key, so the recorder receives key presses. **Why:** the recorder probe saw every key once the panel was key in an active app; a panel that leaves its app inactive was not tested, and settings need no such thing ([../research/shortcut-recorder.md](../research/shortcut-recorder.md), §2).
- **Dialogs are River's own and centred** (maintainer, 2026-12-01): an icon, the title, the line and the buttons in one centred column, Cancel first, as a sheet on the window (`RiverAlert`). **Why:** this replaces AppKit's alert, which lays its contents out from the left with no way to centre them.
- Labels are sentence case and name what the user controls. A toggle describes its on state.
- A shortcut row is named for the action its keys perform, in the imperative: Dictate, Paste last transcription, Cancel recording (maintainer, 2026-11-13). **Why:** the rows read as one list of actions in one tense.

## Every setting

| Section | Label | Control | Key | Default | PR |
|---|---|---|---|---|---|
| Shortcuts | Dictate | recorder | `dictationShortcut` (new; migrates `activationKeyCode`) | Right ⌥ | 8 |
| Shortcuts | Start by | Hold / Tap / Double-tap | `activationMode` | Tap (Hold until 2026-12-02, maintainer) | 7 |
| Shortcuts | Paste last transcription | recorder | `pasteLastShortcut` (new) | ⌃⌥V | 9 |
| Shortcuts | Copy last transcription | recorder | `copyLastShortcut` (new) | ⌃⌥C (maintainer, 2026-11-15) | 9 |
| Shortcuts | Toggle live text | recorder | `liveTextShortcut` (new) | ⌃⌥L | 10 |
| Dictation | Type | When I finish / As I speak | `typingMode` (new, [0042](0042_type-as-you-speak.md)) | When I finish | 0042 |
| Dictation | Play sounds when dictation starts and stops | toggle | `playFeedbackSounds` | off | 7 |
| Dictation | Keep the microphone ready | toggle | `keepMicrophoneReady` (new; replaces `micOnlyWhileDictating`, inverted) | on | 7 |
| Model | Model | catalogue: the model in use with its status, search, a provider filter, a table with a Select button per row | `selectedModel` | `openai_whisper-small.en` | 7 |
| General | Open River at login | toggle | `launchAtLogin` | off | 7 |
| General | Check for updates automatically | toggle, release builds only | Sparkle's `automaticallyChecksForUpdates` | off until the user agrees at Sparkle's prompt (`Info.plist` sets no `SUEnableAutomaticChecks`) | 7 |
| Permissions | Microphone · Input Monitoring · Accessibility | "Granted", or an "Open System Settings…" button (since 2026-11-30 the setup wizard's Grant rows) | none (the capabilities' status) | | 7 |

- **Cancel recording** is a row after Start by (maintainer, 2026-11-12): the keys that cancel a recording, in the same outlines as the shortcuts, with no Record button, since they are fixed. It shows fn or Esc; PR 9 added Esc. It replaced the cancel line that followed the Start by description (2026-11-09), which had been the Shortcuts footer.
- **Start by** keeps today's three modes under shorter labels, each with today's one-line description, worded for a shortcut ("Hold the shortcut while speaking; release to finish."). It is off during a dictation, as the Record buttons are (2026-11-24).
- **Dictation** shows the microphone switch's description from [0033](0033_warm-microphone-pre-roll.md) ("What the user is told"). The switch is turned around from PR #79's "Only use the microphone while dictating" (maintainer, 2026-11-09): on by default and named for its on state. `micOnlyWhileDictating` never shipped in a release, so the new key replaces it with no migration.
- **Model** (maintainer, 2026-11-09, settings panel study round 13):
  - The window grows to 820 × 540 for this section and returns to 600 × 380 for the others.
  - Choosing another model switches only once it is ready. Until then, dictation keeps using the current model. This needs per-model download state ([0026](0026_model-switch-availability.md)).
  - A choice made during a dictation starts loading at once, beside the model in use. If it is ready before the dictation ends, its row reads Waiting and the line above the table says "*Model* is ready. River switches to it after this dictation." It takes over when the dictation ends (maintainer, 2026-11-11).
  - Each row's button says "Select".
  - Under the table, the folder line names where models are saved and the space they take, and a line after it says the models stay on the Mac if River is removed ([0038](0038_model-storage.md)).
  - No model is marked "Recommended" in `v0.3.0`, and the build adds no setting for it (maintainer, 2026-11-09, round 14).
  - Rows don't list languages, because River writes English only in `v0.3.0`; languages are deferred.
  - New models in `v0.3.0` must be English-only, unless a multilingual model is clearly better at English. The two new rows are NVIDIA Parakeet TDT v2 and Fermion Research's Phonon-2 (English-only; it needs macOS 15, and on macOS 14 its row says so).
  - Phonon-2 was removed on 2026-12-02 (maintainer; [0037](0037_fluidaudio-engine.md), Status), so Parakeet TDT v2 is the one new row.
  - Left out: Parakeet TDT v3 and Phonon-2.5, which differ mainly in their languages, and Phonon-2.5 English, which has no Core ML build yet.
  - Both new models run through a second engine, FluidAudio, which PR 7a adds ([0037](0037_fluidaudio-engine.md)). PR 7 shows the Whisper models and builds the catalogue with the fields the new rows need. The model list is approved (maintainer, 2026-11-10), after a spike ran both models through FluidAudio 0.18.3 on macOS 15: Parakeet TDT v2 inside the signed app, Phonon-2 in a test program.
- **The update toggle** binds to Sparkle's own property, so River declares no key string for it (rule 4). Without it, the answer to Sparkle's first-launch prompt could never be changed. Dev builds hide it, as they hide "Check for Updates…".
- **Permissions** reuses each capability's live status and its `openSystemSettings()`; no new mechanism. First-run onboarding is unchanged. While any permission is missing, the Permissions item in the sidebar carries a badge and the window opens on Permissions. Each permission has a one-line description of what River uses it for (maintainer, 2026-11-10; the wording can change in review). *Since 2026-11-30 the section shows the setup wizard's rows: Grant, the drag panel, and Input Monitoring only where macOS still requires it ([../architecture/permissions.md](../architecture/permissions.md)).*
- **The panel ends with the version line**, "River 0.3.0 (build)". Clicking it opens the standard macOS About window, whose Credits area names each model River offers and each open-source package River depends on, with its licence, and points to the notices file for what those packages link in (maintainer, 2026-11-10). The same notices ship as a plain-text file in the app's resources, and `make verify` fails without it. **Why:** River ships MIT and Apache-2.0 packages and downloads MIT-licensed Whisper models, and both licences require their notice to travel with every copy; no release so far has carried one. The menu bar menu gains no item.
- **No row, by decision:**
  - `streamingDictation` stays a hidden `defaults write` fallback (0034, decision 1).
  - `showLiveText` (new, Bool, default off) is the remembered live text state. Only its shortcut changes it (0034, decision 2).
- **Interim rows.** PR 7 showed the Activation Key picker until PR 8's recorder replaced it; the "Transcribe while I speak" toggle stayed in Dictation until PR 10 removed it.
- **Not in `v0.3.0`:** custom words (out of scope since [0008](0008_custom-dictionary-redesign.md)), a sound volume slider, a microphone picker, and the live text's panel controls (Open items in [_index.md](_index.md)). There is no Transcription section until it has rows of its own.

## The menu bar menu

PR 7 removes "Permissions…", since the Permissions section replaces it. The menu becomes: the status line (with an error or notice when there is one), "Cancel Recording" (only while recording), "Copy Last Transcription", "Check for Updates…" (release builds only), "Settings…" and "Quit River". Nothing is added.

"Copy Last Transcription" stays for now as the clipboard fallback: if typing failed in the target app, a real paste may still work ([0031](0031_terminal-insert-fidelity.md)). This is a current choice, not a requirement; a later change may drop it.

The menu's ⌘. / ⌘, / ⌘Q are menu key equivalents that work only while the menu is open. They are Mac conventions, not River shortcuts.

## How River registers each shortcut

| Shortcut | Mechanism | Fires |
|---|---|---|
| Dictation, a lone modifier | today's listen-only `flagsChanged` tap | as today, in all three modes |
| Dictation, a combination | `RegisterEventHotKey` | Hold: starts on press, stops on the key's release or any of its modifiers lifting, whichever is first. Tap modes: on the key's release |
| Paste last transcription | `RegisterEventHotKey` | once every key is up, apart from a lone modifier held to dictate |
| Copy last transcription, toggle live text | `RegisterEventHotKey` | on press |
| Cancel | the fn tap (today); Esc via `RegisterEventHotKey`, registered at each recording's start and removed at its end | on press |

**Why the hybrid:** a registered combination needs no permission, reaches River within a few milliseconds, never repeats while held, and is kept from the app in front (probe: TextEdit showed `abcdef`). The event tap stays listen-only and never sees ordinary typing, so [0006](0006_runtime-security-hardening.md) stands. Esc needs no tap change, which settles [0017](0017_cancel-recording.md)'s concern. An active `keyDown` tap would pass every keystroke on the Mac through River and lose keys in password fields. See [../research/shortcut-registration.md](../research/shortcut-registration.md), §6.

- **Exclusive registration.** Every River hot key passes `kEventHotKeyExclusive`, so another app's non-exclusive registration of the same combination does not also act on the press (on device 2026-11-18: with Raycast holding ⌃⌥V, the press typed River's last transcription and Raycast did not act). Only another exclusive holder is reported, as `eventHotKeyExistsErr`. macOS's own shortcuts still fire alongside River's (⌘Space opened Spotlight in the probe).
- **Paste last waits for every key to lift.** Carbon's release arrives with the modifiers still held, and typed text arriving under a held ⌘ could become shortcuts in the target app. River waits until the tap shows no modifiers down, with a short timeout, then types the last transcription through the existing insertion path; the clipboard is never touched. With no last transcription it does nothing. Otherwise it types in every state but one (maintainer, 2026-11-27): during a tap-mode dictation, or while one is transcribed, the previous transcription types at once and the dictation's own text follows in its turn. In Hold with a lone modifier as the dictation key, the wait leaves that key out, since it stays down until the dictation ends: the previous transcription types once the shortcut's other keys are up, the recording goes on, and the dictation's text follows at its release (maintainer, 2026-11-28; "A River combination pressed during a lone-modifier hold", below). A combination held to dictate is the exception: Paste last does nothing while it is held, and one pressed while a Paste last waits or types stops it. **Why:** this replaces "while a dictation is recording or processing, it does nothing", and then "pressed during a lone-modifier hold, the shortcut ends that recording first", which threw away what the user had said. The last transcription is the one before until the new one's text is delivered. That typed text arriving under a held key becomes commands was an inferred risk, never measured ([../research/shortcut-registration.md](../research/shortcut-registration.md), section 5). On device with Right ⌥ held, the text typed as written (maintainer, 2026-11-28); a held ⌃ or ⌘ is not checked (Open items in [_index.md](_index.md)).
- **Copy last** does what the menu item does.
- **Toggle live text** flips `showLiveText`, during a recording or between recordings (0034).
- **One owner (rule 3).** A new type in `Architecture/` owns `RegisterEventHotKey`, `UnregisterEventHotKey` and their `InstallEventHandler`, and emits a typed event stream with a test seam, as `InputMonitoringCapability` emits `TapEvent`. It is not a `Capability`, since it guards no permission. `HotkeyManager` interprets both streams. PR 8 builds it and adds it to rule 3 in `AGENTS.md` and to [../architecture/capabilities.md](../architecture/capabilities.md).
- **Accepted limits:** a combination does not tell left from right modifiers (a lone modifier still does); Caps Lock is not a dictation key (see Mode warnings); macOS 15.0 and 15.1 refuse combinations whose only modifiers are ⌥ or ⌥⇧; while a recording runs, Esc goes to River and not to the app in front; and a lone modifier in Hold mode still can't tell a hold from typing with it, as today.

## The recorder

- **Capture.** A local `NSEvent` monitor for `keyDown` and `flagsChanged` while the panel is key. Repeats are ignored. Esc, the Cancel button, a click anywhere but that button, or the window losing key stops recording and keeps the saved shortcut.
- **Look** (maintainer, 2026-11-12; shortcut recorder study, rounds 1 to 8, kept locally):
  - A shortcut is written as macOS writes key equivalents, ⌃ ⌥ ⇧ ⌘ and then the key, inside one hairline outline. A lone modifier names its side ("Right ⌥"), letters follow the keyboard layout, and Escape reads "Esc", as River's copy writes it. A Record button beside it reads Cancel while recording.
  - Recording turns the outline akane ([../design/color.md](../design/color.md)) around a 6 pt dot whose halo widens and fades every 1.6 s, with the held modifiers inside. A refused attempt stays inside, dimmed, and the outline shakes once.
  - The line under the row is help while recording; a refusal, macOS's warning and a failure are full ink, each with its own symbol.
  - A save holds the new shortcut in red; then the dot fades as it shrinks and the red fades as the outline closes on the keys, done in 217 ms ("Brisk"). Reduce Motion drops the halo, the shake and the shrink.
  - While a dictation runs only the Record button dims, and the row says "Available when this dictation ends."
  - A shortcut that fails at launch badges Shortcuts in the sidebar, and the window opens there unless a permission is missing.
- **Lone modifier or combination.** A modifier pressed and released with no other key between records that modifier, left or right. A non-modifier key pressed while modifiers are held records the combination. A key with no modifier is not recordable.
- **Esc stops recording**, so Esc alone is never recorded; Delete alone is refused like any key with no modifier.
- **No shortcut can be cleared** (maintainer, 2026-11-16). A user who doesn't want a row's keys records keys nothing else uses, such as ⌃⌥⇧⌘ with a function key. **Why:** River's hot keys take their keys from every app while River runs, so unwanted keys need a way out, and recording other keys is one that costs a few seconds once. Clearing would add a None state, a stored empty value and a clear control to those rows, for a rare case. Copy Last Transcription stays in River's menu, so a cleared Copy last would save little, and live text shows only by its shortcut, so clearing that one would hide it for good. Clearing by Delete while recording was tried and dropped: it began with Record, a step that has nothing to do with clearing.
- **River's shortcuts are off while recording.** Its hot keys are unregistered and the tap's actions ignored, then restored once the tap reports every modifier key up (after 10 s at most, should the tap fall silent), so no key held during recording reaches them half-pressed. **Why:** a registered hot key takes the key before the panel sees it (recorder probe). Recording is unavailable while a dictation is recording or processing. Restoring them registers the shortcut again, so recording a failing shortcut once another app lets go of it fixes it.
- **Conflicts:**
  - A shortcut River already uses is refused, naming the row that has it: "Cancel recording uses fn. Choose another."
  - A combination another app holds exclusively is refused: "Another app uses this shortcut. Choose another."
  - A combination another app holds without exclusive use, as Raycast does, can't be recorded while that app runs: River's shortcuts are paused, so the other app takes the key press and the recorder hears nothing (on device 2026-11-18). Once saved with that app closed, River's exclusive registration takes the key from it.
  - A combination in macOS's own list (`CopySymbolicHotKeys`, enabled entries) is saved with a warning: "macOS also uses this shortcut. Both will run." Inform, don't block. In practice macOS takes its own enabled shortcuts before the Settings window sees the key press (⌘Space opened Spotlight and the recorder heard nothing, on device 2026-11-13), so recording can't capture one. The warning shows when the Shortcuts pane appears and macOS's list holds the saved shortcut, as after the user assigns it to a macOS shortcut in System Settings.
  - A refusal at registration is shown in the same place: "macOS 15.0 needs ⌃ or ⌘ in this shortcut. Choose another." for an ⌥-only combination on 15.0 or 15.1 (the Mac's own version), otherwise "macOS refused this shortcut. Choose another." The recorder asks macOS by registering the combination and releasing it at once, before it saves.
  - A key with no modifier is refused: "Add a modifier: ⌃, ⌥, ⇧ or ⌘."
  - A saved shortcut that fails at launch shows "Not working: another app uses this shortcut." on its row, or "Not working: macOS refused this shortcut.".
- **fn is not a dictation shortcut** (maintainer, 2026-11-12). It cancels a recording, so the recorder refuses it as a shortcut River already uses ("Cancel recording uses fn. Choose another."), and a saved fn falls back to the default, as Caps Lock does. **Why:** as the dictation key its press would start and stop dictation, so it could not also cancel, and the Settings window had to explain the exception.
- **A River combination pressed during a lone-modifier hold** (Right ⌥ as the Hold key, then ⌃⌥V). Within a second of the key going down (`Constants.holdShortcutWindowSeconds`), the key was the combination's own modifier: the recording that press started is discarded, with no cue, and the combination's action runs. After that the user is dictating: the recording goes on, the action runs, and the key's release ends the dictation as usual (maintainer, 2026-11-28). Toggle live text never discards a recording ([0034](0034_live-text-and-microphone-settings.md), decision 4). **Why:** this replaces "discards the recording that hold started", which took everything said in a dictation when Paste last or Copy last was pressed during it. The second is a judgment, not a measurement: a shortcut is typed well inside it, and nobody dictates and then presses one that fast.
- **Mode warnings.** PR 8 checked what River's tap sees for Caps Lock: one event per press and none on release, so Hold never stops and a tap mode needs two presses. Caps Lock is no longer a dictation key, and a saved one migrates to the default. No other recorded key is unreliable in a mode, so the Caps Lock + Hold warning goes and no mode warning remains.
- **Changes apply** as today for the dictation shortcut and mode ([../requirements/activation-key-and-mode.md](../requirements/activation-key-and-mode.md), "Live apply"). The other shortcuts apply at once.
- **Migration.** On first launch of `v0.3.0`, a saved `activationKeyCode` becomes the same lone modifier in `dictationShortcut`, once, and the old key is dropped. A shortcut is stored as one string value, so `@AppStorage` can bind it; an unreadable value reads as the default.

## Acceptance criteria

1. "Settings…" opens the panel with the five sections and rows above; the old Settings window, the Activation Key picker, "Transcribe while I speak" and the "Permissions…" menu item are gone.
2. A recorded lone modifier and a recorded combination each start and stop dictation in Hold, Tap and Double-tap, and a combination never types into the app in front.
3. An existing `activationKeyCode` survives the update as the same dictation key.
4. ⌃⌥V types the last transcription at the cursor with no modifier leaking into it and no clipboard change; ⌃⌥L toggles the live text; both can be recorded over. A paste typed while a lone modifier is held to dictate (2026-11-28) is checked on device for ⌥ only (Open items in [_index.md](_index.md)).
5. Esc cancels a recording and reaches other apps normally between recordings.
6. Each conflict case shows its message, and a refused combination is not saved.
7. The tap is still created with `.listenOnly` and `flagsChanged` only.

## Related

- [0034](0034_live-text-and-microphone-settings.md): the live text and the microphone switch.
- [../requirements/activation-key-and-mode.md](../requirements/activation-key-and-mode.md), [../requirements/supported-keys-and-limitations.md](../requirements/supported-keys-and-limitations.md): rewritten by PR 8 for a recorded key.
- [../architecture/settings-store.md](../architecture/settings-store.md): the typed keys.
