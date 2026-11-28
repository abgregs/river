# Planning: Onboarding as a Setup Wizard (0040)

**Status: plan agreed with the maintainer 2026-11-28; design round for the wizard window next; not built.** PR 12, `feat/onboarding-model-step` ([current-focus.md](current-focus.md), item 12), after PR 11 ([0004](0004_model-loading-indicator.md)) and [0039](0039_pipeline-rule-owners.md)'s A to C. It began as a model step added to the permissions window and is now a wizard with tracked, resumable steps. Decisions marked *maintainer* are theirs, all of 2026-11-28 unless dated; the rest follow from the code and the docs.

## Why

A new user never chooses a model. First launch shows the permissions walkthrough and starts downloading `Constants.defaultModel`, about 490 MB, without asking (`AppDelegate.swift:113-115`, `Constants.swift:74`). Once the permissions are granted nothing stops a dictation during that download: the press records and the transcript waits ([0004](0004_model-loading-indicator.md)), so a download that fails turns the first dictation into a kept recording. The maintainer ruled that out (2026-11-22): nothing downloads until the user picks a model, the download shows in onboarding, and onboarding waits for it. Regular use never requires any of this.

## Decisions

1. **Onboarding is a setup wizard** (maintainer, 2026-11-28): explicit steps, each tracked, in new UI. "Once they successfully get all the way through, onboarding goes away forever, and the settings menu just behaves as it would today."
2. **Onboarding's state is its own record, apart from the settings** (maintainer). Settings shows what onboarding set, since both write the same keys, but whether onboarding was ever completed is traced separately.
3. **The wizard waits for the model to finish downloading and preparing** (maintainer). This also fits the code: FluidAudio's download ends by compiling each model (`FluidAudioLoader.swift:43-60`), so two of the six models have no moment that is downloaded and not yet prepared.
4. **A quit or an error is remembered, and the user resumes where they left off** (maintainer). The same action may sit in both places, such as Try Again in the wizard and in Settings.
5. **Settings is not changed** (maintainer): "This PR is only for additive changes that layer on top of what's existing today."
6. **The wizard marks a suggested model,** Whisper Small today (maintainer). It reads one constant, `Constants.defaultModel` (`Constants.swift:74`), so the suggestion can change in one place. Settings' own table keeps [0036](0036_settings-and-shortcuts.md)'s rule of no "Recommended".
7. **The model table is reused inside a different shell,** wider, with a progress track (maintainer). The shell's look is settled in a design round before code (Order).
8. **A permission lost after onboarding is complete brings the Settings window forward on Permissions** (maintainer). What differs from today: today the onboarding window itself comes back; after this change the Settings window's Permissions section does, since the wizard never returns. **Why:** this replaces "the onboarding window opens whenever any capability is not granted" ([../architecture/permissions.md](../architecture/permissions.md), [../architecture/capabilities.md](../architecture/capabilities.md), [../requirements/core-feature.md](../requirements/core-feature.md)). Something must come forward: the default shortcut is a lone modifier, read by the event tap (`Constants.swift:21`, `HotkeyManager.swift:240`), and without Input Monitoring the tap is never made (`InputMonitoringCapability.swift:70-76`), so a press shows nothing at all. Settings already opens on Permissions while one is missing and rechecks when it comes forward (`SettingsSection.swift:35-38`, `SettingsWindowController.swift:93-98`). The trigger stays "any capability not granted", at launch and on a drop, so anti-pattern #6 still cannot happen.
9. **The order is permissions, then the model, then the rest while it loads** (maintainer). The user picks a model and goes on to the shortcut and Start by while it downloads and prepares, with its progress in the wizard's track; the last step waits for Ready. This replaces two orders considered: waiting on the model step until Ready, the longest idle wait; and picking before the permissions, where the download would cross the relaunch a grant needs.
10. **An existing install is marked complete without the wizard** (maintainer): one with no saved progress, its three permissions granted and its saved model fully on disk.
11. **The last step offers one trial dictation, optional** (maintainer). The maintainer will try it on device and then keep or discard it, so it is built to come out cleanly: its own view and its own commit, with nothing else reading it. Without it the last step is Done alone.
12. **The wizard cannot be closed or skipped until onboarding is complete** (maintainer): "onboarding will be front and center. It will be open. It will not be dismissable until onboarding is complete." Its window has no close button and ⌘W does nothing; today's window is closable (`OnboardingCoordinator.swift:68-70`). Quitting River is the only way out, and the next launch opens the wizard again on the first step that waits for the user. So there is no "Continue Setup…" menu item: nothing needs a way back.
    - **Settings… stays available and unchanged,** and the wizard stays open beside it (maintainer). A model picked there is the same selection the wizard shows. The alternative the maintainer floated, turning the menu's Settings… off until onboarding completes, is not taken: this PR is additive (decision 5).
    - **The dev-build Skip stays, on the permissions step only** (`#if !RIVER_RELEASE`, `OnboardingView.swift:40-42`), since a self-signed build can misread its grants. It passes that step and nothing else; today it closes the window.

## What the code does today

- **The load starts at launch.** `AppDelegate` calls `transcription.loadModel()` in its own task (`AppDelegate.swift:113-115`). `TranscriptionManager.init` starts in `.loading` or `.downloading` from a disk check (`TranscriptionManager.swift:178-180`), so with no model the state says downloading before any load runs.
- **A wait starts a load too.** `waitUntilReady()` calls `loadModel()` when none is running (`TranscriptionManager.swift:319-321`).
- **Onboarding is permissions only, and never finished.** `OnboardingGate` reads capability statuses and nothing else (`OnboardingGate.swift:9-17`). `OnboardingCoordinator` presents at every launch with a permission missing, and again when one drops (`OnboardingCoordinator.swift:44-61`). Nothing is saved.
- **A grant ends in a relaunch.** A tap refused at startup stays off "until the user grants Input Monitoring and relaunches" (`InputMonitoringCapability.swift:70-76`); the Accessibility row says "Then quit and relaunch River" (`AccessibilityCapability.swift:35`).
- **The saved model is written only once a model is ready,** and only when it differs from the value read (`RiverSession.swift:561-566`). A choice still downloading is saved nowhere.
- **Choosing the model in use does nothing unless it failed** (`TranscriptionManager.swift:422-429`). With nothing chosen, the model "in use" is the saved default, which is also the suggested model.
- **The pieces the steps need exist.** The Model table shows the ring with its percentage, Getting ready, and a failed row with Try Again (`ModelSectionView.swift:501-525`); a retry and a replacement are existing paths (`TranscriptionManager.swift:425-434`, `489-495`). A shortcut is recorded by `ShortcutRecorderModel` through four closures (`ShortcutRecorderModel.swift:9-24`, `AppDelegate.swift:73-90`). Start by is one control bound to `Settings.activationMode` (`SettingsWindowView.swift:209-224`).

## Design

### Saved progress

Three keys, each declared once in `Settings` (AGENTS.md rules 4 and 5), written only by `OnboardingCoordinator`:

- `onboardingComplete` (Bool, off). Turned on by the last step's Done, and never turned off. **Why its own key:** it is the trace decision 2 asks for, and it keeps "forever" true if a later version adds a step.
- `onboardingCompletedSteps` ([String], empty): the names of the steps completed. **Why a list, not a "current step" number:** it survives a step added or reordered between versions for a user part-way through, and each step's state is read directly for the progress track.
- `onboardingModel` (String, empty): the model chosen while onboarding is incomplete, saved at the choice. **Why:** `selectedModel` is written only at ready, so without it a quit during the download forgets the choice. `selectedModel` keeps its rule.

A saved "complete" never outranks what is true now: while onboarding is incomplete, a missing permission returns the wizard to Permissions, and a model no longer ready shows as in progress. A pure `OnboardingProgress` value holds these rules, tested without a window.

### Steps

Each step writes through the setting or the session method Settings uses, so there is no second source of truth. The trial on the last step goes beyond the maintainer's first list (decision 11).

| Step | The user sees | Complete when | Writes through |
| --- | --- | --- | --- |
| 1. Permissions | The three permissions with their live status and Grant, then the relaunch | Continue, enabled once all three are granted (dev builds: Skip) | The capabilities' `requestGrant()` and `recheck()` |
| 2. Model | The model table with the suggested model marked; after Select, the percentage, Getting ready, Ready; on a failure, Try Again | The chosen model is Ready. The choice is the explicit action; until Ready the step shows as in progress, and the user goes on (decision 9) | `RiverSession.selectModel` (`RiverSession.swift:655-658`), as Settings does |
| 3. Dictation shortcut | The current shortcut, with Record to change it | Continue, which confirms the default or the one just recorded | `Settings.dictationShortcut`, through the same recorder hooks (`AppDelegate.swift:73-90`) |
| 4. Start by | Hold, Tap, Double-tap, each with its one-line description | Continue | `Settings.activationMode` |
| 5. Try it | The shortcut and how to start; a text field for one trial dictation; Done | Done, enabled once the model is Ready; the trial is offered, not required | `onboardingComplete` |

The wizard does not touch Paste last, Copy last, Toggle live text, the sounds, the microphone switch, launch at login or updates; they keep their defaults and stay in Settings.

### Resume

At every launch with onboarding incomplete, the wizard opens, and stays open, on the first step that waits for the user: a missing permission, no model chosen or a failed load, or a step not yet confirmed. A model still loading does not hold the user on step 2.

- **After the permissions relaunch** it reopens on Permissions, now granted, with Continue.
- **A quit during the download or the preparation:** the choice is saved, so the next launch loads that model without asking again, and the wizard opens where the user was, with the model in progress in the track. Whisper files already whole are kept, since each file moves into the model's folder only when complete ([0038](0038_model-storage.md), decision 2). Whether the file cut off resumes or starts over is not verified, for either engine.
- **A failed download:** step 2 shows the failed row and Try Again, and so does Settings' Model section. Both call `selectModel` and read the same selection, so a retry in one shows in the other. At the next launch the wizard opens on step 2 and the load is tried again.

### What changes outside the wizard, and why

- **`TranscriptionManager`: a state with nothing chosen.** `ModelLoadState` gains `.notChosen`: no load runs. It applies when onboarding is incomplete, no choice is saved, and the saved model is not on disk. `loadModel()` does nothing in it, which covers the launch call and the wait's own start; without this the first press would download unasked. `switchModel(to:)` loads the chosen model from `.notChosen` even when its name is the saved default; without this, choosing the suggested model would do nothing. The new case is one line in the shared row logic (`ModelCatalogue.swift:81-87`), where every row reads as selectable.
- **`RiverSession`: a press before setup allows dictation is declined** before any audio is recorded, as a denied permission is (`RiverSession.swift:229-242`), with one status in the error shape and the failure's mark ([0004](0004_model-loading-indicator.md), Update 2026-11-24). Dictation is allowed once onboarding is complete, or steps 1 to 4 are complete so step 5 can try it. **Why:** otherwise a new user dictates into the first download. The wizard is open, but the shortcut works in every app, so the press still needs its answer. The words are settled in the design round.
- **The microphone stays closed until dictation is allowed.** The session feeds `MicrophoneReadiness` that fact with the permissions (`RiverSession.swift:672-690`), so [0033](0033_warm-microphone-pre-roll.md) AC 4 holds as written. **Why:** this replaces PR 11's "the model's load state is not an input" during onboarding only; no dictation can start then.
- **The menu bar** must not say "Ready" before setup allows dictation (`MenuBarPresentation.swift:84-86`); it says setup isn't finished. Once a model is chosen it shows the ring and its words, as today.
- **`OnboardingCoordinator`** owns the wizard window, which it never closes before completion, the saved progress and the existing-install rule, and after completion opens Settings for a missing permission (decision 8). `OnboardingGate`'s permissions rule stays for that trigger and for the Settings badge (`SettingsWindowController.swift:33`).
- **`AppDelegate`** passes the manager the model to load and whether a choice exists, as it passes the saved model today (`AppDelegate.swift:21-23`), and hands the coordinator what the Settings window gets (`AppDelegate.swift:61-68`). Its launch `loadModel()` call stays.
- **The table becomes one view** the wizard and Settings both use, with the suggested mark off in Settings. It is the only edit to a Settings file, and `SettingsWindowSnapshotTests` must show Settings unchanged.

### Existing installs

An install with no saved progress whose three permissions are granted and whose saved model is fully on disk (`ModelStore.isDownloaded`) at launch is marked complete, and never sees the wizard (decision 10). This covers an upgrade from `v0.2.1`, whose model sits in the same folder and is still in the catalogue, and the maintainer's own install. A model on disk loads at launch even during onboarding: nothing is downloaded. An install with the model but a permission missing walks the wizard, with step 2 already Ready.

### What Settings shows before onboarding completes

Known rough edges, not changes: with nothing chosen, the Model section's block names Whisper Small with no status (`ModelSectionView.swift:331-347`), and Settings opens on its last section, not on Model, beside the wizard. A Select or a recorded shortcut in Settings is the same action as in the wizard, and the wizard shows it.

## Order

1. **A design round for the wizard window:** a study page with real renders, judged by the maintainer, as the settings panel ([0036](0036_settings-and-shortcuts.md)) and the status ([0004](0004_model-loading-indicator.md)) were settled. It covers the window, the progress track, each step's layout, the suggested mark and the declined press's words.
2. **The build,** one PR as a commit series, each part planned before its code: **A** state and gating (the keys, `OnboardingProgress`, `.notChosen`, the declined press, the existing-install rule); **B** the shell; **C** one commit per step, the trial its own; **D** the old `OnboardingView` removed and the docs. A has no look, so it can be built during the round; nothing merges before C.

## Not verified

- **Whether a download cut off by a quit resumes or starts over,** for either engine. 0038 read the Whisper path in code only; FluidAudio leaves `.partial` files (`FluidAudioLoader.swift:28-29`).
- **Typing a trial dictation into River's own window.** If it fails on device, the last step is Done alone.
- **That a `v0.2.1` download passes today's full file-set check:** `v0.2.1` checked `AudioEncoder` alone.
- **How the window stays in front of other apps,** and what it offers for the relaunch a grant needs, now that only quitting leaves it: the design round.

## The window

Agreed on the wizard mock (maintainer, 2026-11-28): the steps sit down the left, where Settings has its sections, each with a number that becomes a check, and what was chosen under its name; the model's step shows its ring and percentage on every later step. The left column's ground is slightly muted, the text color at 4.5 % over the tint, the same treatment the Settings window's left column takes (`feat/settings-polish`). Steps across the top were shown beside it and not chosen.

## The opening

Agreed on the wizard mock and the water study (maintainer, 2026-11-28); the mock and the study pages stay local, and the values are in the build.

- **Once, on the first open.** The window is one plain field of its tint with 川 on it at full strength: no frost, the surface's ordinary contrast. One drop falls on the middle of the mark and its ring widens slowly while the mark fades evenly; the field is still for a moment; then the first step and the progress track fade in. A launch that resumes at a later step opens with a plain fade. **Why one ripple:** three in a row were tried beside it; the single slow one was kept.
- **The ripple** is the recording indicator's, enlarged about six times, at strength 1.2 with its front at six tenths of the indicator's speed and a decay more than twice as long. **Why 1.2:** at 2.0 the ring deformed the mark; the maintainer asked for it to ripple slightly.
- **One water for both.** The opening uses the indicator's wave and light (`KawaGlass.metal`, branch `feat/water`): rings that spread and weaken as they travel, a glint on each crest, light gathered under crests, and light that lifts and darkens what is under it. Fading the mark where the ring had passed was tried and dropped: it read as a fault, and nothing was carried anywhere.
- **Reduce Motion:** no ripple; the mark fades in, holds and fades out, and the step follows.
- Still to settle on the mock: the pace, the mark's size (150 pt in a 600 pt window), and whether a click or a key ends it early.

## On-device checks

Move the models folder aside, never delete it, and remove the preferences (`defaults delete com.river.app`) for a first run ([../conventions/local-builds.md](../conventions/local-builds.md)).

1. First run: no models folder appears before a choice; a press at every step before step 5 is declined and records nothing; the microphone indicator stays off until dictation is allowed.
2. Quit at each step and relaunch: the wizard resumes on that step, and after the permissions relaunch on Permissions.
3. Quit during the download: the next launch loads the chosen model without asking. Note whether it resumes or restarts, once per engine.
4. Wi-Fi off part-way: the failed row; Try Again from the wizard, and on a second run from Settings, each showing in the other.
5. A shortcut recorded and a mode chosen in the wizard show in Settings, and the reverse.
6. The window has no close button and ⌘W does nothing, at every step; Settings… opens beside it. The trial dictation types into the wizard's field.
7. Complete once: no later launch shows the wizard, a revoked permission included, which opens Settings on Permissions.
8. An upgrade from an installed `v0.2.1` with its model: no wizard, no download.
9. **The check PR 11 deferred,** now in regular use: with onboarding complete and River quit, move the model in use aside and relaunch. It downloads at launch. Dictate, and turn Wi-Fi off part-way: the failed status and "1 recording kept". Wi-Fi on, Try Again in Settings: the recording is transcribed and held, and Paste last types it.

## Acceptance criteria

1. On a first run nothing downloads until the user selects a model.
2. Each step completes only as the table says, and its completion is saved; a relaunch opens the wizard on the first step that waits for the user (tested on `OnboardingProgress`).
3. A model chosen before a quit loads at the next launch without a second choice.
4. Until setup allows dictation, a press records nothing and shows why, and the microphone stays closed (tested).
5. The wizard cannot be closed before Done, and Done is refused until the model is ready. After Done, no launch and no permission change shows the wizard; a missing permission opens Settings on Permissions.
6. After completion a missing model downloads at launch, and a press records and waits ([0004](0004_model-loading-indicator.md)).
7. Choosing the suggested model from `.notChosen` loads it (tested).
8. An install with its permissions and its saved model in place is marked complete without the wizard.
9. Settings' snapshots are unchanged, and the wizard and Settings always show the same model state, shortcut and mode.

## Not in this plan

- The shell's look, and every word in the wizard: the design round.
- Delete in the wizard: it stays in Settings ([0038](0038_model-storage.md)). A cancelled download's partial files stay on disk, and no row offers Delete until the model is downloaded (`ModelSectionView.swift:219-227`), as in Settings today.
- Rechecking permissions when the user returns from System Settings ([0012](0012_onboarding-permissions-polish.md), AC 8).
- Steps for the settings the wizard does not touch.

## Related

- [0004](0004_model-loading-indicator.md), [0033](0033_warm-microphone-pre-roll.md): dictating before the model is ready, and AC 4.
- [0036](0036_settings-and-shortcuts.md), [0037](0037_fluidaudio-engine.md), [0038](0038_model-storage.md): the Model section, the recorder, first preparations, the downloaded check.
- [../architecture/capabilities.md](../architecture/capabilities.md), [../architecture/river-session.md](../architecture/river-session.md), [../architecture/settings-store.md](../architecture/settings-store.md), [../conventions/anti-patterns.md](../conventions/anti-patterns.md) item 6.
