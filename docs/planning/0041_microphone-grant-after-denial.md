# Planning: A Microphone Grant After a Denial (0041)

**Status: deferred by the maintainer (2026-12-01); not prioritized. Kept here until it is picked up.** Found in the PR #107 check: Microphone switched off while the wizard was on All set, River relaunched, and Settings came forward on Permissions as it should. But the Microphone row's Grant then did nothing, and switching Microphone on in System Settings did not reach the row until River was relaunched.

## What the probes showed

Two probe apps, MicProbe and MicProbe2, were run on the maintainer's Mac on 2026-12-01 (macOS 27.2.1, ad-hoc signed, with their own bundle ids). River's own entry was not touched.

| Question | Result |
| --- | --- |
| Does `requestAccess` ask again after a denial? | No. It returns false in under 1 ms with no dialog (River's log, 16:30). macOS asks once. |
| Does the running process see a later switch change? | No. `AVCaptureDevice.authorizationStatus` keeps the answer it had at launch, through off and on. |
| Does a fresh process see it? | Yes. A child process of the same binary read the new answer within about 2 s of each switch. |
| Launched denied, then switched on: does capture work? | No. Capture stayed exact zeros for over 2 minutes, from capture units started after the grant too. After a relaunch, real audio came through at once. |
| Launched granted, then switched off: does capture stop? | No. Real audio kept arriving (about 245 s checked). macOS offers "Quit & Reopen / Later" on the switch. |

## The two faults

1. **Grant is a dead end once Microphone is denied.** `MicrophoneCapability.requestGrant()` calls only `requestAccess`. The wizard has the same dead end after a new user clicks Don't Allow.
2. **A running River can't notice the grant.** `PermissionGrantsDriver` rechecks once a second, but the reading it gets is fixed at launch.

The grant must also be followed by a reopen: a River that trusts the fresh process without reopening would show the row granted and record silence.

## A dictation while Microphone is off

In the same check (maintainer, 2026-12-01), with the Microphone row showing not granted, the dictation shortcut still showed and hid the recording indicator. Speech moved nothing, and the release typed nothing and said nothing. A user can't tell River can't hear them.

`RiverSession.handleActivate` should refuse that dictation: once setup is complete, Microphone reading `.denied` sends `.permission(capability:)` ("Microphone permission is needed to dictate.") and nothing records. River's info-level log of the check had already gone by 2026-12-02, so which part failed is not known. Reproduce first, with `/usr/bin/log stream` on `com.river`:
- **No "Ignoring activate" line:** the gate let it through, so Microphone read something other than `.denied` at the press. A denied process gets exact-zero audio with no error, and an empty result is quiet ([0039](0039_pipeline-rule-owners.md) decision 1), which matches what was seen.
- **"Ignoring activate: Microphone is denied":** the gate held, and the refusal status was missed or not shown.

Either way, the fix ends with this: a dictation pressed while Microphone is not granted shows the refusal status and leads to Settings · Permissions, and never shows the recording indicator.

## The plan

- **A. Grant follows the status.** Not asked yet: macOS's dialog, as now. Denied: open System Settings on the Microphone list (`SystemSettingsPane.microphone`), with the panel saying to switch River on. River is already in that list, so no drag tile is needed.
- **B. A fresh process notices the grant.** When River's own reading is short of granted, `MicrophoneCapability.recheck()` asks a fresh process, generalizing `ListenAccessCheck` (`InputMonitoringCapability.swift`) to a second `--check-…` argument. Its answer only drives the reopen; it never means River can record.
- **C. Reopen after a Microphone grant made while River runs.** Microphone needs a relaunch when it was not granted at launch, through the existing `needsRelaunchAfterGrant` and `SetupPermissions.waitingForReopen` path. Two gaps:
  - `AppRelaunch.relaunch()` has no test and has never run on device (only Input Monitoring triggers it, and macOS 27 never shows that row). Test the helper's arguments, then check it on device first.
  - After a reopen from Settings, every permission is granted, so nothing comes forward and the window vanishes. River saves that it reopened from Settings and brings Settings back on Permissions with the row granted. The wizard already resumes on its step.

## Tests

- Grant on a denied Microphone opens System Settings and does not call `requestAccess`.
- A fresh-process "granted" with the launch reading denied asks for a reopen; it never shows the row granted without one.
- On device: switch Microphone off and relaunch; Grant opens the list; switch River on; River reopens by itself onto Settings · Permissions with Microphone granted; a dictation records speech. Then the wizard's Don't Allow path the same way.
- On device, before the grant: with Microphone switched off and River relaunched, press the dictation shortcut. The refusal status shows and leads to Settings · Permissions; the recording indicator does not appear. A session test pins the same with Microphone denied.

## Docs to change when built

- [../architecture/permissions.md](../architecture/permissions.md) and [../architecture/capabilities.md](../architecture/capabilities.md): Microphone asks once, and a process keeps its launch answer.
- [0040_onboarding-permissions-step.md](0040_onboarding-permissions-step.md): a Microphone grant made while River runs is one River reopens itself for, beside Input Monitoring's; the step still never asks the user to quit and relaunch.
- [0040_onboarding-model-step.md](0040_onboarding-model-step.md), decision 8: a Microphone revoke shows only after a relaunch, because macOS lets a running River keep recording.
