# Planning: Onboarding as a Setup Wizard (0040)

**Status: plan and look agreed with the maintainer 2026-11-28; built as parts A to D (Order) and awaiting the on-device checks; nothing is merged. The permissions step was revised on 2026-11-29 after two on-device probes ([The permissions step](#the-permissions-step)).** PR 12, `feat/onboarding-model-step` ([current-focus.md](current-focus.md), item 12), after PR 11 ([0004](0004_model-loading-indicator.md)) and [0039](0039_pipeline-rule-owners.md)'s A to C. It began as a model step added to the permissions window and is now a wizard with tracked, resumable steps. Decisions marked *maintainer* are theirs, all of 2026-11-28 unless dated; the rest follow from the code and the docs.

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

13. **The permissions step asks for Microphone and Accessibility, and for Input Monitoring only where macOS still requires it** (maintainer, 2026-11-29: "worth exploring, and we can always revert later"). Each is granted in one action, a dialog, a switch or a drag. The step is designed for the latest macOS and the smoothest flow; an older macOS gets the fallback, not a slower step for everyone (maintainer, 2026-11-29). **The automatic reopen is kept either way** (maintainer): where a grant needs a relaunch, River notices it and reopens itself onto the same point in onboarding, with no click. River never turns a permission on, and none is used that the step did not name and the user did not grant. Probe results and design: [The permissions step](#the-permissions-step).
14. **The shortcut and Start by are one step** (maintainer, 2026-11-30, on the round 8 mock). They are one decision, how dictation starts, and Settings shows them as its first two rows, so setup teaches the grouping the user finds there later. Setup has four steps. A "startBy" saved by a build where it was a step of its own is dropped, as any step name the version doesn't know is, so a user part-way through resumes on the next step.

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
| 1. Permissions | Microphone and Accessibility with their live status, Grant and a drag tile; Input Monitoring only where macOS still requires it ([The permissions step](#the-permissions-step)) | Continue, enabled once both are granted and macOS reports that River may receive key presses (dev builds: Skip) | The capabilities' `requestGrant()` and `recheck()` |
| 2. Model | The model table with the suggested model marked; after Select, the percentage, Getting ready, Ready; on a failure, Try Again | The chosen model is Ready. The choice is the explicit action; until Ready the step shows as in progress, and the user goes on (decision 9) | `RiverSession.selectModel` (`RiverSession.swift:655-658`), as Settings does |
| 3. Dictation shortcut | The current shortcut, with Record to change it; under it, Start by: Hold, Tap, Double-tap, each with its one-line description (decision 14) | Continue, which confirms the default or the one just recorded, and the mode chosen | `Settings.dictationShortcut`, through the same recorder hooks (`AppDelegate.swift:73-90`); `Settings.activationMode` |
| 4. Try it | The shortcut and how to start; a text field for one trial dictation; Done | Done, enabled once the model is Ready; the trial is offered, not required | `onboardingComplete` |

The wizard does not touch Paste last, Copy last, Toggle live text, the sounds, the microphone switch, launch at login or updates; they keep their defaults and stay in Settings.

### The permissions step

Two probes, separate apps with their own identities, were run on the maintainer's Mac on 2026-11-29 (macOS 27.2.1, ad-hoc signed, River left on in every list). The listener is River's kind: a listen-only event tap for modifier keys.

| Question | Result |
| --- | --- |
| Does asking put the app in the list? | Yes. Accessibility (`AXIsProcessTrustedWithOptions` with its prompt) shows macOS's dialog with Open System Settings; Input Monitoring (`CGRequestListenEventAccess`) shows none. Both list the app switched off. |
| Does dragging the app's icon onto a list grant it? | Yes, in one gesture: the app appears switched on. |
| Does an Accessibility grant work without reopening? | Yes: the running app read trusted within seconds. |
| Does an Input Monitoring grant work without reopening? | Not detectably: the running app's `IOHIDCheckAccess` read denied until a relaunch, and the tap it had made heard nothing. After a relaunch it worked at once. |
| With no permission, does the tap hear other apps? | No. It hears only keys pressed in its own window. |
| With Accessibility alone, Input Monitoring denied, does the tap hear other apps? | **Yes,** with no relaunch, from a tap made after the grant; the tap made before it stayed deaf. |
| Can a running app learn of a grant its own checks miss? | Yes: a fresh child process of the app read Input Monitoring as granted within a second of the Accessibility grant, and of an Input Monitoring grant, while the running app still read denied. |

**What macOS answered, and what River does with it.** After the Accessibility grant alone, macOS itself reported to a fresh process that the app may receive key presses, and the tap heard them. That is macOS's own rule, read from macOS, not something River concludes from another permission. River turns on nothing: the user grants Accessibility.

**Consent** (maintainer, 2026-11-29: never use a permission that wasn't communicated and prompted). The Accessibility row says both uses before the user grants it: River types the text at the cursor, and it hears the dictation shortcut in every app. Input Monitoring, where it is still needed, is its own row with its own Grant and macOS's own prompt.

**The step.**
- **Microphone:** Grant shows macOS's Allow dialog, as today.
- **Accessibility:** Grant opens the list. A panel beside System Settings says to switch River on there; where River isn't listed, its icon on the panel drags onto the list and grants it in one gesture. A drag also turns on a River already listed switched off (maintainer's device run, 2026-11-29). Grant does not call macOS's own request (`AXIsProcessTrustedWithOptions` with its prompt): on that run its dialog stayed open on the wizard's Space while the user granted on System Settings', and River can't close it. A recheck about once a second while the step is open fills the ring with no Refresh, and the wizard then comes forward.
- **Spaces and displays** (maintainer's first on-device run, 2026-11-29): System Settings opens on whichever Space and display its window was last on, often not the wizard's. The panel joins every Space and shows only while a System Settings window is on screen in the Space in view, beside it. Once the grant lands, the wizard comes to the Space the user is on. **Why:** on that run the panel stayed on the wizard's Space while System Settings opened on another, so the drag could not be tried.
- **The listener:** once Accessibility is granted, River makes its tap again, and asks a fresh child process whether River may receive key presses. **Why:** the running process's own check stays stale, and a tap made before the grant stays deaf.
- **Input Monitoring,** only when the child process says no with Accessibility granted (a macOS where Accessibility does not cover the tap): its own row, Grant and drag tile. When the child process then reports the grant, River reopens itself, with no click, into the same window position on this step, with a short status, so the user sees one continuous setup.
- **The reopen is built either way** (maintainer, 2026-11-29): River notices a grant it can only use after a relaunch, saves where onboarding stands, reopens itself and resumes there. A Reopen River button stays only as the fallback for when River can't tell. The step never asks the user to quit and relaunch.

**Rules this changes, in the same PR:** Input Monitoring is no longer one of three required permissions ([../architecture/permissions.md](../architecture/permissions.md), [../architecture/capabilities.md](../architecture/capabilities.md)); `InputMonitoringCapability` still owns the tap and its status, now read from a fresh process; a refused tap no longer stays off until a relaunch. `Capability.needsRelaunchAfterGrant` (part B) comes out for Accessibility.

### Resume

At every launch with onboarding incomplete, the wizard opens, and stays open, on the first step that waits for the user: a missing permission, no model chosen or a failed load, or a step not yet confirmed. A model still loading does not hold the user on step 2.

- **After the permissions relaunch** it reopens on Permissions, now granted, with Continue.
- **A quit during the download or the preparation:** the choice is saved, so the next launch loads that model without asking again, and the wizard opens where the user was, with the model in progress in the track. Whisper files already whole are kept, since each file moves into the model's folder only when complete ([0038](0038_model-storage.md), decision 2). Whether the file cut off resumes or starts over is not verified, for either engine.
- **A failed download:** step 2 shows the failed row and Try Again, and so does Settings' Model section. Both call `selectModel` and read the same selection, so a retry in one shows in the other. At the next launch the wizard opens on step 2 and the load is tried again.

### What changes outside the wizard, and why

- **`TranscriptionManager`: a state with nothing chosen.** `ModelLoadState` gains `.notChosen`: no load runs. It applies when onboarding is incomplete, no choice is saved, and the saved model is not on disk. `loadModel()` does nothing in it, which covers the launch call and the wait's own start; without this the first press would download unasked. `switchModel(to:)` loads the chosen model from `.notChosen` even when its name is the saved default; without this, choosing the suggested model would do nothing. The new case is one line in the shared row logic (`ModelCatalogue.swift:81-87`), where every row reads as selectable.
- **`RiverSession`: a press before setup allows dictation is declined** before any audio is recorded, as a denied permission is (`RiverSession.swift:229-242`), with one status in the error shape and the failure's mark ([0004](0004_model-loading-indicator.md), Update 2026-11-24). Dictation is allowed once onboarding is complete, or steps 1 to 3 are complete so step 4 can try it. **Why:** otherwise a new user dictates into the first download. The wizard is open, but the shortcut works in every app, so the press still needs its answer. The words are settled in the design round.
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
- **How the window stays in front of other apps:** the design round.
- **The permissions step on River itself:** the probes were separate, ad-hoc signed apps. Checked on device (check 10).
- **Accessibility covering the tap on macOS 14 and 15,** River's oldest versions: tested on macOS 27.2.1 only. The Input Monitoring fallback covers a Mac where it does not.
- **Whether the Input Monitoring switch in System Settings turns itself on** after an Accessibility grant alone: not looked at during the probe.
- **The fresh-process check under River's own signing** (`River Dev`, and the notarized release): tested on an ad-hoc signed probe only.

## The look

The window, its steps, the opening and each step's layout were agreed on the wizard mock (maintainer, 2026-11-28) and are in [0040_onboarding-wizard-look.md](0040_onboarding-wizard-look.md).

## On-device checks

Move the models folder aside, never delete it, and remove the preferences (`defaults delete com.river.app`) for a first run ([../conventions/local-builds.md](../conventions/local-builds.md)).

1. First run: no models folder appears before a choice; a press at every step before step 4 is declined and records nothing; the microphone indicator stays off until dictation is allowed.
2. Quit at each step and relaunch: the wizard resumes on that step, and after the permissions relaunch on Permissions.
3. Quit during the download: the next launch loads the chosen model without asking. Note whether it resumes or restarts, once per engine.
4. Wi-Fi off part-way: the failed row; Try Again from the wizard, and on a second run from Settings, each showing in the other.
5. A shortcut recorded and a mode chosen in the wizard show in Settings, and the reverse.
6. The window has no close button and ⌘W does nothing, at every step; Settings… opens beside it. The trial dictation types into the wizard's field.
7. Complete once: no later launch shows the wizard, a revoked permission included, which opens Settings on Permissions.
8. An upgrade from an installed `v0.2.1` with its model: no wizard, no download.
9. **The check PR 11 deferred,** now in regular use: with onboarding complete and River quit, move the model in use aside and relaunch. It downloads at launch. Dictate, and turn Wi-Fi off part-way: the failed status and "1 recording kept". Wi-Fi on, Try Again in Settings: the recording is transcribed and held, and Paste last types it.
10. **The permissions step,** first run with River's entries removed from the Accessibility and Input Monitoring lists: with System Settings quit before the reset, so its lists are read fresh, and the three `onboarding…` keys deleted, since a finished setup opens Settings instead of the wizard: grant Accessibility alone, by Grant and the switch, then again by the drag tile; the panel shows beside System Settings and the wizard comes forward after the grant, in both cases: System Settings quit when River opens, and System Settings already open on another Space; the dictation shortcut works in another app with no relaunch. Note whether the Input Monitoring switch changed. Then the reopen: with a dev build made to take the Input Monitoring path, a grant reopens River on its own onto the permissions step, in the same window position.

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
