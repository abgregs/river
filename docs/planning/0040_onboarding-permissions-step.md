# Planning: The Setup Wizard's Permissions Step (0040)

**Status: designed after two on-device probes (2026-11-29) and built in PR 12; smoke-tested on device 2026-11-30, where on River Dev the Input Monitoring switch in System Settings showed on after the Accessibility grant alone, and the fresh-process check read it granted (maintainer, 2026-11-30).** The first step of [0040](0040_onboarding-model-step.md)'s wizard (decision 13); since 2026-11-30 Settings' Permissions section shows the same rows, Grant and drag panel (`PermissionRows`, [../architecture/permissions.md](../architecture/permissions.md)), split from that plan to keep each doc in its size limit. Its look is in [0040_onboarding-wizard-look.md](0040_onboarding-wizard-look.md).

## The probes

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

**Consent** (maintainer, 2026-11-29: never use a permission that wasn't communicated and prompted). The Accessibility row says both uses before the user grants it: River types the text at the cursor, and it hears the dictation shortcut in every app; Settings' Accessibility row says the same, since a re-grant after setup happens there (maintainer, 2026-11-30). The Microphone row says what the grant enables, recording while the user dictates, and that Dictation settings choose whether the microphone also stays ready between dictations to catch the first word (`Settings.keepMicrophoneReady`, on by default): one line, the same in the wizard and Settings (maintainer, 2026-12-01). Input Monitoring, where it is still needed, is its own row with its own Grant, which opens its list.

## The step

- **Microphone:** Grant shows macOS's Allow dialog, as before the wizard.
- **Accessibility:** Grant opens the list. A panel beside System Settings says to switch River on there; where River isn't listed, its icon on the panel drags onto the list and grants it in one gesture. A drag also turns on a River already listed switched off (maintainer's device run, 2026-11-29). Grant does not call macOS's own request (`AXIsProcessTrustedWithOptions` with its prompt): on that run its dialog stayed open on the wizard's Space while the user granted on System Settings', and River can't close it. A recheck about once a second while the step is open fills the ring with no Refresh, and the wizard then comes forward.
- **Spaces and displays** (maintainer's first on-device run, 2026-11-29): System Settings opens on whichever Space and display its window was last on, often not the wizard's. The panel joins every Space and shows only while a System Settings window is on screen in the Space in view, beside it. Once the grant lands, the wizard comes to the Space the user is on. **Why:** on that run the panel stayed on the wizard's Space while System Settings opened on another, so the drag could not be tried.
- **The listener:** once Accessibility is granted, River makes its tap again, and asks a fresh child process whether River may receive key presses. **Why:** the running process's own check stays stale, and a tap made before the grant stays deaf.
- **Input Monitoring,** only when the child process says no with Accessibility granted (a macOS where Accessibility does not cover the tap): its own row, Grant and drag tile. When the child process then reports the grant, River reopens itself, with no click, into the same window position on this step, with a short status, so the user sees one continuous setup.
- **The reopen is built either way** (maintainer, 2026-11-29): River notices a grant it can only use after a relaunch, saves where onboarding stands, reopens itself and resumes there. A Reopen River button stays only as the fallback for when River can't tell. The step never asks the user to quit and relaunch. The exception today is a Microphone grant made after a denial, which takes a quit and reopen by hand until [0041](0041_microphone-grant-after-denial.md) is built.

**Rules this changes, in the same PR:** the user is no longer asked for Input Monitoring where macOS answers for it after the Accessibility grant. It stays one of the three statuses `OnboardingGate` reads, now read from a fresh process where this one's read is short of granted ([../architecture/permissions.md](../architecture/permissions.md), [../architecture/capabilities.md](../architecture/capabilities.md)); `InputMonitoringCapability` still owns the tap; a refused tap no longer stays off until a relaunch. `Capability.needsRelaunchAfterGrant` (part B) comes out for Accessibility.

## Not verified

- **Accessibility covering the tap on macOS 14 and 15,** River's oldest versions: tested on macOS 27.2.1 only. The Input Monitoring fallback covers a Mac where it does not.
- **The fresh-process check under the notarized release:** tested on an ad-hoc signed probe and, on 2026-11-30, on River Dev ([0040](0040_onboarding-model-step.md), check 10).

## Related

- [0040](0040_onboarding-model-step.md): the wizard's rules, its on-device checks (check 10 is this step) and its acceptance criteria.
- [0012](0012_onboarding-permissions-polish.md): the earlier permissions polish, whose request-API proposal this step does not take.
- [../architecture/permissions.md](../architecture/permissions.md), [../architecture/capabilities.md](../architecture/capabilities.md).
