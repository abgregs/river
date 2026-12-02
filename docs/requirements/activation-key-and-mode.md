# Requirement: Activation Key and Mode

The user sets **one dictation shortcut** and **one mode**. The shortcut says which key starts and stops dictation; the mode says how. They are separate settings, both persisted to `UserDefaults` and applied live without restart.

## Modes

| Mode | Behavior |
|---|---|
| **Hold** | Press → start recording. Release → stop and transcribe. |
| **Single Tap** (default) | First complete tap → start recording. Next complete tap → stop and transcribe. |
| **Double Tap** | Two complete taps within a fixed ~400 ms window → start. A single complete tap → stop. |

Single Tap is the default since 2026-12-02; it was Hold. An install that never chose a mode moves to Tap with it. **Why:** most people would rather tap than hold a key while they speak, and setup's shortcut step shows the choice to confirm or change (maintainer, 2026-12-02).

A "complete tap" means press followed by release. Holding the shortcut in tap modes is treated as a single tap (no special behavior).

In Double Tap mode, stop requires only **one** tap, not another double tap. **Why:** requiring a second double-tap under time pressure is error-prone. Stopping a recording should be easy.

## The dictation shortcut

The shortcut is either a **lone modifier** or a **combination**. Every shortcut works in all three modes.

### Lone modifier

One of 8 modifier keys, watched on the listen-only event tap. A lone modifier keeps its side: left and right share a flag-mask family, so the keycode names the key, and the key's own device bit in the event's raw flags (`NX_DEVICE*KEYMASK`) says whether it is down. An event that carries no device bit, as one another app posts can, falls back to the family flag. `ModifierKey` holds this table in code, and the recorder and `HotkeyManager` both read it. **Why:** a latch that flipped on every event stayed inverted after one missed or repeated event; reading the bit corrects itself on the next one. See [../architecture/configuration.md](../architecture/configuration.md).

| Key | Keycode | `CGEventFlags` mask |
|---|---|---|
| Right Control | 62 | `.maskControl` |
| Left Control | 59 | `.maskControl` |
| Right Option (default) | 61 | `.maskAlternate` |
| Left Option | 58 | `.maskAlternate` |
| Right Command | 54 | `.maskCommand` |
| Left Command | 55 | `.maskCommand` |
| Right Shift | 60 | `.maskShift` |
| Left Shift | 56 | `.maskShift` |

Right Option is the default because it's present on every Mac keyboard (including MacBook and the compact Magic Keyboard, neither of which has a Right Control) and rarely pressed during typing, so Hold mode doesn't fire on capitalization or common shortcuts.

Caps Lock is not a dictation key. **Why:** River's tap sees one event for each Caps Lock press and none on release (measured 2026-11-06), so Hold never sees the release and a tap mode would need two presses per tap. See [supported-keys-and-limitations.md](supported-keys-and-limitations.md).

fn is not a dictation key either (maintainer, 2026-11-12). **Why:** fn cancels a recording ([../planning/0017_cancel-recording.md](../planning/0017_cancel-recording.md)). As the dictation key its press would start and stop dictation instead, so a recording would have no cancel key, and the Settings window would have to explain the exception for a choice few would make.

### Combination

A non-modifier key plus one or more of ⌃ ⌥ ⇧ ⌘, registered with `RegisterEventHotKey` as an exclusive hot key, so the app in front never receives it. A combination does not keep a side: ⌃⌥Space is the same shortcut with either Control or Option.

- **Hold** starts on the press. It stops on the key's release or on any of the combination's modifiers lifting, whichever comes first. The tap reports the modifiers lifting.
- **Single Tap and Double Tap** act on the key's release, so holding the combination is one tap.

### Another River shortcut during a lone-modifier press

When a River hot key is pressed while the lone-modifier dictation key is down (Right ⌥ held, then a River ⌃⌥ shortcut), River decides whose the modifier is. In Hold, a hot key within a second of the key going down took it for its own shortcut: the recording that press started is discarded with no notice and no cue. A hot key after that lands in a dictation, which goes on to the key's release: Paste last types the previous transcription once its other keys are up, Copy last copies, and nothing said is lost ([0036](../planning/0036_settings-and-shortcuts.md)). Toggle live text never discards a recording: the user shows the text while dictating ([0034](../planning/0034_live-text-and-microphone-settings.md), decision 4). In a tap mode, that press is not a tap. River does not refuse such shortcuts when they are recorded.

## Persistence

Declared as typed keys on the `Settings` namespace (backed by `UserDefaults.standard`):

| Key | Type | Default |
|---|---|---|
| `Settings.dictationShortcut` | `Shortcut` | Right Option (`mod:61`) |
| `Settings.activationMode` | `ActivationMode` | `.singleTap` (`.hold` until 2026-12-02) |
| `Settings.pasteLastShortcut` | `Shortcut` (a combination) | ⌃⌥V (`key:9:ctrl,opt`) |
| `Settings.copyLastShortcut` | `Shortcut` (a combination) | ⌃⌥C (`key:8:ctrl,opt`) |
| `Settings.liveTextShortcut` | `Shortcut` (a combination) | ⌃⌥L (`key:37:ctrl,opt`) |

A shortcut is stored as one string so `@AppStorage` can bind it: `mod:61` for a lone modifier, `key:49:ctrl,opt` for a combination. No shortcut can be cleared, so an unreadable value reads as the default.

**Migration.** Before v0.3.0 the key was `activationKeyCode`, an `Int`. At launch, a saved `activationKeyCode` that is one of the 8 lone modifiers becomes that `dictationShortcut`, unless one is already saved; any other value is dropped. The old key is then removed.

The double-tap detection window is **not** a user setting — it's a fixed internal `Constants.doubleTapWindowMs` (400 ms). The user shouldn't have to tune it, so there is no control for it. See [../architecture/configuration.md](../architecture/configuration.md).

See [../architecture/settings-store.md](../architecture/settings-store.md) for the typed read/write API and [../conventions/persistence.md](../conventions/persistence.md) for declaration conventions.

## Live apply

[`RiverSession`](../architecture/river-session.md) subscribes to `store.publisher(for: Settings.dictationShortcut)` and `Settings.activationMode`. When either emits a new typed value, the session applies it based on its state and the **active** mode:

- **Idle** → `HotkeyManager` swaps the shortcut or mode **in place**: a lone modifier is a keycode refilter while the one event tap keeps running (no rebuild, preserving the [threading invariant](../architecture/threading-invariant.md)); a combination moves its hot key registration.
- **Recording in a tap mode** → the change applies **live** and the recording continues. The new shortcut or mode immediately becomes the stop gesture, and the session posts a notice confirming the user can use it to stop the current recording. No audio is lost, because nothing tears down the running tap.
- **Recording in Hold mode, or processing** → the change is deferred and applied when the cycle returns to `.idle`. Hold defers because the user is physically holding the old shortcut, whose release must still stop the recording.

Settings turns off both controls during a dictation (the Dictate row's Record button since 0036, Start by since 2026-11-24), each with "Available when this dictation ends.", so from Settings a change only ever lands at idle. The live and deferred paths stay for a change from elsewhere, such as `defaults write`; the live path's notice shows only in the menu. **Why:** the floating UI no longer shows notices ([0004](../planning/0004_model-loading-indicator.md), Update 2026-11-24), and Start by was the one control left that could send one.

Paste last's, Copy last's and Toggle live text's shortcuts apply at once, in any state: each change moves only that row's hot key, and none drives a recording.

There is no path that tears down the event tap mid-cycle. See [../architecture/river-session.md](../architecture/river-session.md).

## Settings UI

The Settings window's Shortcuts section ([0036](../planning/0036_settings-and-shortcuts.md)) contains:

1. **Dictate** — the dictation shortcut in its outline and a Record button. Recording takes a lone modifier or a combination, refuses what cannot work or what River already uses, and writes `dictationShortcut` ([0036](../planning/0036_settings-and-shortcuts.md), The recorder).
2. **Start by** — a segmented choice of Hold / Tap / Double-tap, with the chosen mode's one-line description under it.
3. **Cancel recording** — the keys that cancel a recording, fn or Esc, shown, not editable. Esc is River's only while a recording runs.
4. **Paste last transcription** — types the last transcription again at the cursor, once every modifier is up, through the typing path, so the clipboard is never touched; default ⌃⌥V, writes `pasteLastShortcut`. During a dictation it types the previous transcription at once, and that dictation's text follows: in a tap mode, and in Hold with a lone modifier held, which the wait for keys leaves out ("Another River shortcut during a lone-modifier press", above). It does nothing while a combination is held to dictate ([0036](../planning/0036_settings-and-shortcuts.md)).
5. **Copy last transcription** — copies it to this Mac's clipboard only, as the menu item does; default ⌃⌥C, writes `copyLastShortcut`.
6. **Toggle live text** — shows or hides the text above the indicator, during a recording or between recordings, and keeps the choice; default ⌃⌥L, writes `liveTextShortcut` ([0034](../planning/0034_live-text-and-microphone-settings.md)).

Rows 4 to 6 take combinations only, since a hot key needs a key with its modifiers. No row can be cleared: a user who doesn't want a row's keys records keys nothing else uses. Every row refuses a shortcut another row already uses, naming that row.

Warnings inform and never block: the user knows their keyboard better than the app does. No shortcut and mode pair carries a warning.

## Related

- [supported-keys-and-limitations.md](supported-keys-and-limitations.md) — known macOS limitations per key
- [../architecture/configuration.md](../architecture/configuration.md) — how live-apply works under the hood
- [../conventions/persistence.md](../conventions/persistence.md) — UserDefaults key conventions
