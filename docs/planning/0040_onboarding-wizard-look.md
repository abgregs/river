# Planning: The Setup Wizard's Look (0040)

**Status: agreed on the wizard mock and the water study (maintainer, 2026-11-28); built in PR 12, with the shortcut and Start by on one step since round 8 (2026-11-30).** The look of [0040](0040_onboarding-model-step.md)'s wizard. The mock and the study pages stay local; what was decided is here, and the values go into `Constants` with the build.

## The window

Agreed on the wizard mock (maintainer, 2026-11-28): the steps sit down the left, where Settings has its sections, each with a number that becomes a check, and what was chosen under its name; the model's step shows its ring and percentage on every later step. The left column's ground is slightly muted, the text color at 4.5 % over the tint, the same treatment the Settings window's left column takes (`Constants.settingsRailTintOpacity`). Steps across the top were shown beside it and not chosen.

- **Size:** 900 × 600 pt, fixed, so the model table shows all six models without scrolling and the window never changes shape between steps. Settings is 600 × 380, and 820 × 540 for Model.
- **Window buttons:** River's own three, as in Settings (`WindowButtons`), all dimmed until setup is complete: before then the window cannot be closed ([0040](0040_onboarding-model-step.md), decision 12); on All set the close button is River's red one and closes the window, as Done does (2026-12-01). They sit where Settings' do, 20 pt in from the top and the left, and the left column's first line starts 26.5 pt below them, as Settings' first section does (maintainer, 2026-11-29: the two windows share one spacing and layout). Both read `Constants.windowButtonInset` and `Constants.settingsTitleBarHeight`, so they cannot drift apart.
- **Quit River** is written out at the foot's left. **Why:** with no working close button, the one way out should be visible; the menu bar's Quit stays too.
- **Level:** an ordinary window, in front when it opens and not floating above other apps. **Why:** granting a permission needs System Settings in front, and a floating window would sit over it.
- **The foot** holds Back and one primary button: Continue, Reopen River on the permissions step only when River can't reopen itself, and Done on the last step. Once setup is complete, the window's close button turns red and closes it, as Done does.

## The steps

- **Permissions fill their ring** (maintainer, 2026-11-28): the step's number sits in a ring that fills by one share with each permission granted, as the model's ring fills with its download, with "1 of 2 granted" under its name; when all are granted the ring is full, and the check comes with Continue.
- **Permissions** (revised 2026-11-29, [0040_onboarding-permissions-step.md](0040_onboarding-permissions-step.md)): Microphone and Accessibility, each with its one-line use and Grant; Accessibility's line names both its uses, typing at the cursor and hearing the shortcut in every app. Grant opens System Settings' list, with a panel beside it: switch River on, or, where River isn't listed, drag the panel's River icon onto the list to grant it in one gesture. Input Monitoring appears as a third row only on a Mac where macOS still requires it. Where a grant needs a relaunch, River reopens itself onto this step with a short status and no click; **Reopen River** is the fallback button only. **Why:** this replaces "quit and relaunch River" in the instructions, which left the user to do by hand what the app can do.
- **Model:** Settings' rows without the search, the provider filter, the row menu and the folder line; the provider sits under each name, as it does there when sorted by size. The suggested model carries a small outlined **Suggested** tag beside its provider.
- **Dictation shortcut:** the current shortcut in its outline and the Record button exactly as Settings' Dictate row draws them, with the same recorder, inside a larger section that says what the key does (maintainer, 2026-11-28: "the current shortcut and recording button UI should match identically or very very close"; the mock drew its own larger keys). Tune it in the build.
- **Start by**, on the shortcut's step under its own label (maintainer, 2026-11-30, round 8): three described choices, Hold, Tap and Double-tap, each with its one-line description, stacked, in place of Settings' segmented control. **Why:** a first-time user reads all three before picking; stacked, each description reads on one line. Once the step is done, the steps column shows both choices under its name, "Right ⌥ · Hold".
- **All set** (named Try it until 2026-12-01): reached with setup complete, so its node is a check on arrival, the circle filling and the check drawing in at the status ring's ready pace. A field River types one trial dictation into, and a line that says how to start with the chosen shortcut and mode. Done closes the window.
- **The shortcut's wait** (2026-12-01): until the model is ready, a line under Start by shows its ring and "Continue opens once it's ready", and Continue is off.
- **Words:** every line on the mock is a first draft, the declined press's status included ("Setup isn't finished"); they are settled in the build's review.

## The opening

Agreed on the wizard mock and the water study (maintainer, 2026-11-28); the mock and the study pages stay local, and the values are in the build.

- **Once, on the first open.** The window is one plain field of its tint with 川 on it at full strength: no frost, the surface's ordinary contrast. One drop falls on the middle of the mark and its ring widens slowly while the mark fades evenly; as soon as the mark has gone, the first step and the progress track fade in over the ring's last fade (maintainer, 2026-12-01; a still moment between them read as a pause). A launch that resumes at a later step opens with a plain fade. **Why one ripple:** three in a row were tried beside it; the single slow one was kept.
- **The ripple** is the recording indicator's, enlarged about six times, at strength 1.2 with its front at six tenths of the indicator's speed and a decay more than twice as long. **Why 1.2:** at 2.0 the ring deformed the mark; the maintainer asked for it to ripple slightly.
- **One water for both.** The opening uses the indicator's wave and light (`KawaGlass.metal`, from the water study, merged as #103): rings that spread and weaken as they travel, a glint on each crest, light gathered under crests, and light that lifts and darkens what is under it. Fading the mark where the ring had passed was tried and dropped: it read as a fault, and nothing was carried anywhere.
- **Reduce Motion:** no ripple; the mark fades in, holds and fades out, and the step follows. The pace is the calm one, about 4.7 s from the window opening to the first step in full (5.2 s before 2026-12-01); the mark is 150 pt tall; a click or any key ends it early and fades the step in (maintainer, 2026-11-28, taking the recommendations).
- **As built** (`SetupOpening`, `kawaOpening` in `KawaGlass.metal`): the opening shares the indicator's wave and its light, `shine`, and the light's amounts are the indicator's for the same appearance, since the window's tint is the indicator's (`Palette.windowTint`). The water is flat over the 6 pt where the drop lands: the wave comes to a point there, which at this size showed as a dot of light and shade. The first open is the wizard on Permissions with nothing saved and no permission granted; anything else is a resume and fades in over 0.3 s, so the reopen River does itself after a grant doesn't play it again. With no shader in the bundle the opening takes Reduce Motion's pace.

## Related

- [0040](0040_onboarding-model-step.md): the wizard's rules and build order.
- [../design/kawa-identity.md](../design/kawa-identity.md): Glass, whose wave and light the opening shares; [../design/color.md](../design/color.md).
- [0036](0036_settings-and-shortcuts.md): the Settings window the wizard's look follows.
