# Type as you speak (0042)

**Status: built on `feat/type-as-you-speak` (2026-12-08); not yet smoke-tested on device.** Direction from the maintainer in chat on 2026-12-08: the feature, ending a dictation when focus moves, and typing confirmed words. The other decisions below were left to the agent's judgment and are open to change.

## Problem

River types once, at release, where the cursor is then. That serves a long dictation during which the user clicks around to read or gather context, and places the cursor only when ready. Other users want to see their words land at the cursor while they speak. River already decodes while the user talks and shows the text in the live text panel ([0034](0034_live-text-and-microphone-settings.md)); this feature types it at the cursor instead of only showing it.

## Decisions

1. **A choice in Settings, Dictation: "Type", When I finish or As I speak** (maintainer, 2026-12-08). A segmented choice like "Start by", with the chosen option's line under it; `typingMode`, default When I finish, with no shortcut, so As I speak is opt-in ([../requirements/core-feature.md](../requirements/core-feature.md), item 9). When I finish behaves exactly as before. It is read at each press.
2. **Only confirmed words are typed, word by word, and never deleted** (maintainer, 2026-12-08). The stream already decodes the phrase still being spoken every 0.5 s of new audio. With the setting on, those decodes run whether or not the live text shows, and a word is typed once two guesses in a row agree on it (LocalAgreement, the usual policy for streaming Whisper). Words still changing are never typed; they show only in the live text panel, if the user shows it. **Why:** River can't see the field it types into. Revising a guess means counting characters and sending Backspace, and autocorrect, smart quotes, auto-brackets, autocomplete or the user's own key presses make that count wrong, so Backspace deletes the user's text. Guesses also churn (the panel once went 33 → 44 → 33 characters), which fills undo with fragments and shows "typing…" to others in chat apps. Typing only at cuts was rejected as too slow: nothing lands until a 1 s pause, and a speaker who never pauses waits up to 10 s for the start of a phrase.
3. **The committed transcript still wins, without deleting.** When a segment is committed, and at release, the transcript is aligned against the words already typed: what follows them is typed. If an earlier typed word differs from the final transcript, the typed word stands; River never deletes. The last typed word can gain trailing punctuation the join later settles on ("launch" → "launch."), typed as just the missing characters. The final transcript, not the typed words, is the last transcript for Copy last.
4. **The text field focused at the press is the target.** The press reads the focused element. If it is clearly not editable (a button, a list row), this dictation types at release as before, so the setting never loses a dictation started away from a text field. An unknown role types live (fail open, as the insertion guard does).
5. **Focus moving ends the dictation** (maintainer, 2026-12-08). Leaving the app, or focus moving to another element, ends the recording as a release would. **Why:** words typed into the wrong place cost more to fix than a second press of the shortcut, and moving the cursor signals "done here". Words not yet typed when focus moved are held as the last transcript, with the "Couldn't paste" status, so Paste last types exactly those words at the new cursor.
6. **How River notices focus moving.** Three checks, all read-only, needing no new permission (Accessibility is already granted, and only identity is compared, never content): an `AXObserver` on the target app for focused-element and focused-window changes; the workspace's app-activation notification; and, before each delivery of words, the focused element compared with the one at the press. The last catches apps (some Electron and web views) that send no Accessibility notifications, at the cost of noticing only when the next words are ready. An unreadable focused element counts as unchanged (fail open).
7. **Typed keys carry no modifier flags.** In Hold mode the dictation key is held while River types. Each synthesized key event now clears its flags, so a held ⌥ or ⌃ never combines with the typed characters. This applies to every delivery; before this feature, nothing typed while a modifier was held except Paste last, which already waits for the combination's release.
8. **Cancel keeps what was typed.** Esc or a discard stops typing; words already typed stay, and the rest is thrown away, as with any cancel.

## Known limitations

- **Moving the caret within the same field does not end the dictation.** A click elsewhere in the same field changes the selection, not the focused element, and River's own typing changes the selection too, so the two can't be told apart. The next words type at the new caret.
- **A word typed can differ from the final transcript** (decision 3). How often is unmeasured; the replay harness ([0039](0039_pipeline-rule-owners.md) D) should report typed text against the final transcript.
- **A delivery stopped part-way holds the whole group of words** it was typing, so Paste last can repeat a few characters of it.
- **Electron apps without Accessibility notifications** notice focus moving only when the next words are delivered.

## Deferred: the settling effect

The maintainer wants the words still being worked out shown as such: a visible "still settling" state, such as characters flipping like a split-flap board at a train station, until the final words land, rather than words that appear and then change. Today the live text panel shows raw guesses that change in place, which reads as wrong transcription (maintainer, 2026-12-08). Direction:

- **In the live text panel**, River draws the text itself, so the unconfirmed tail (the guess past the confirmed words, decision 2) can be drawn with the effect and resolve into plain text as it is confirmed. This is the first place to build it, for both modes.
- **At the cursor** River can only type characters. Animating there means deleting and retyping placeholder characters many times a second, with every risk decision 2 names, and placeholders left in the document if focus moves mid-frame. The platform's clean way to show provisional text in another app is marked text, the underlined text input methods use (Apple's dictation works this way). That needs River to ship an input method the user enables in System Settings: its own spec, if ever.

## Acceptance criteria

1. Settings, Dictation, shows "Type" with When I finish chosen on a fresh install, and a dictation types once at release, unchanged.
2. With As I speak, in a text field, words appear at the cursor about 1 s behind the voice, and none are ever deleted.
3. At release the rest of the transcript types; the document holds the whole dictation.
4. Clicking into another field or app mid-dictation ends it; words not yet typed are held for Paste last, with "Couldn't paste".
5. A dictation started with a button or list focused types at release, as before.
6. In Hold mode with ⌥ or ⌃ as the dictation key, live words type as plain characters.
7. Esc mid-dictation keeps the typed words and types nothing more.

## Related

- [0034](0034_live-text-and-microphone-settings.md): the live text and its preview decodes.
- [0039](0039_pipeline-rule-owners.md): the stream, the delivery, and the replay harness.
- [0001](0001_focused-element-paste-guard.md): the insertion guard and its fail-open rule.
- [0011](0011_keystroke-injection.md), [0031](0031_terminal-insert-fidelity.md): keystroke injection.
