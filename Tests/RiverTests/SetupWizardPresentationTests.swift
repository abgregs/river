import Foundation
import Testing
@testable import River

@Suite("SetupWizardPresentation")
struct SetupWizardPresentationTests {
    // planning 0040: what the wizard's steps column and footer show, read from the saved
    // progress, the permissions and the model, with no window.
    private typealias Presentation = SetupWizardPresentation

    /// Microphone, Accessibility and Input Monitoring, `granted` of them granted in that order;
    /// `atOpen` of them were already granted when the wizard opened. Input Monitoring is asked
    /// for only if needed and shows as a row when `showsInputMonitoring`.
    private static func permissions(granted: Int, atOpen: Int = 0, showsInputMonitoring: Bool = false) -> SetupPermissions {
        let rows: [(String, Bool, Bool, Bool)] = [("Microphone", false, false, false), ("Accessibility", false, false, true),
                                                  ("Input Monitoring", true, true, true)]
        var permissions = SetupPermissions(permissions: rows.enumerated().map { index, row in
            .init(name: row.0, usage: "Use.", status: index < granted ? .granted : .denied, grantedAtOpen: index < atOpen,
                  needsRelaunchAfterGrant: row.1, askedOnlyIfNeeded: row.2, grantsInSystemSettings: row.3)
        })
        permissions.showsAskedIfNeeded = showsInputMonitoring
        return permissions
    }

    private static func facts(granted: Int = 3, atOpen: Int = 3, model: ModelLoadState = .notChosen,
                              fraction: Double? = nil) -> Presentation.Facts {
        Presentation.Facts(permissions: permissions(granted: granted, atOpen: atOpen), modelState: model,
                           modelLabel: "Whisper Small", downloadFraction: fraction, shortcut: "Right ⌥", mode: "Hold")
    }

    private static func footer(_ step: OnboardingStep, granted: Int = 3, atOpen: Int = 3,
                               model: ModelLoadState = .notChosen) -> Presentation.Footer {
        Presentation.footer(step: step, permissions: permissions(granted: granted, atOpen: atOpen), modelState: model)
    }

    private static func step(_ step: OnboardingStep, current: OnboardingStep, completed: [OnboardingStep] = [],
                             facts: Presentation.Facts) -> Presentation.Step {
        let progress = OnboardingProgress(completedSteps: completed.map(\.rawValue))
        return Presentation.steps(current: current, progress: progress, facts: facts).first { $0.step == step }!
    }

    // MARK: The steps column

    // Without this the user granting permissions one at a time in System Settings would see
    // no sign in the wizard that each grant was noticed.
    @Test("the Permissions ring fills by half for each of the two rows granted, and says how many")
    func permissionsRingFillsInHalves() {
        let none = Self.step(.permissions, current: .permissions, facts: Self.facts(granted: 0, atOpen: 0))
        #expect(none.node == .current)
        #expect(none.detail == nil)
        let one = Self.step(.permissions, current: .permissions, facts: Self.facts(granted: 1, atOpen: 0))
        #expect(one.node == .filling(0.5))
        #expect(one.detail == "1 of 2 granted")
        // On macOS 27 Input Monitoring turns granted with Accessibility, with no row of its own.
        let all = Self.step(.permissions, current: .permissions, facts: Self.facts(granted: 3, atOpen: 0))
        #expect(all.node == .filling(1))
        #expect(all.detail == "All 2 granted")
    }

    // Without this a Mac that still needs Input Monitoring would show a full ring for a step
    // that can't go on.
    @Test("where Input Monitoring has its row, the ring counts three")
    func ringCountsTheThirdRow() {
        var facts = Self.facts(granted: 2, atOpen: 0)
        facts.permissions.showsAskedIfNeeded = true
        let step = Self.step(.permissions, current: .permissions, facts: facts)
        #expect(step.node == .filling(2.0 / 3))
        #expect(step.detail == "2 of 3 granted")
    }

    // Without this the step would look finished at the last grant, before the user confirmed
    // it and while River may still need to reopen.
    @Test("Permissions gets its check at Continue, not at the last grant")
    func permissionsCheckComesWithContinue() {
        let granted = Self.step(.permissions, current: .permissions, facts: Self.facts())
        #expect(granted.node == .filling(1))
        let confirmed = Self.step(.permissions, current: .model, completed: [.permissions], facts: Self.facts())
        #expect(confirmed.node == .done)
        #expect(confirmed.detail == "Granted")
    }

    // Without this a permission revoked mid-setup would keep its check and "Granted".
    @Test("a permission lost since Continue takes the check away")
    func lostPermissionIsNotDone() {
        let lost = Self.step(.permissions, current: .shortcut, completed: [.permissions], facts: Self.facts(granted: 2))
        #expect(lost.node == .upcoming)
        #expect(lost.detail == nil)
    }

    // Without this the user who went on while the model downloads would lose sight of it,
    // and Done would stay off with nothing saying why (decision 9).
    @Test("the model's ring and words show on its step and every later one until it is ready",
          arguments: [OnboardingStep.model, .shortcut, .tryIt])
    func modelRingFollowsTheUser(current: OnboardingStep) {
        let downloading = Self.step(.model, current: current, facts: Self.facts(model: .downloading, fraction: 0.427))
        #expect(downloading.node == .model(.downloading))
        #expect(downloading.detail == "Downloading 42%")
        let preparing = Self.step(.model, current: current, facts: Self.facts(model: .loading))
        #expect(preparing.node == .model(.preparing))
        #expect(preparing.detail == "Getting ready")
        let failed = Self.step(.model, current: current, facts: Self.facts(model: .failed, fraction: 0.4))
        #expect(failed.node == .model(.failed))
        #expect(failed.isFailure)
        #expect(failed.detail == "Couldn’t load")
    }

    // Without this an install with its model on disk and a permission missing would show a
    // download ring on a step the user has not reached.
    @Test("before its step the model shows no ring, and a ready one its check")
    func modelBeforeItsStep() {
        #expect(Self.step(.model, current: .permissions, facts: Self.facts(model: .loading)).node == .upcoming)
        let ready = Self.step(.model, current: .permissions, facts: Self.facts(model: .ready))
        #expect(ready.node == .done)
        #expect(ready.detail == "Whisper Small")
    }

    // Without this the column would not say which model, shortcut and mode setup ended with.
    @Test("a done step names what was chosen; the shortcut's step names the key and Start by")
    func doneStepsNameTheChoice() {
        let completed: [OnboardingStep] = [.permissions, .shortcut]
        let facts = Self.facts(model: .ready)
        #expect(Self.step(.model, current: .tryIt, completed: completed, facts: facts).detail == "Whisper Small")
        #expect(Self.step(.shortcut, current: .tryIt, completed: completed, facts: facts).detail == "Right ⌥ · Hold")
        #expect(Self.step(.tryIt, current: .tryIt, completed: completed, facts: facts).node == .current)
    }

    // Without this going Back would make the steps after it look undone, as if the user had
    // to confirm them again.
    @Test("a step confirmed earlier keeps its check while an earlier step is on screen")
    func backKeepsLaterChecks() {
        let later = Self.step(.shortcut, current: .model, completed: [.permissions, .shortcut], facts: Self.facts())
        #expect(later.node == .done)
        let onScreen = Self.step(.shortcut, current: .shortcut, completed: [.permissions, .shortcut], facts: Self.facts())
        #expect(onScreen.node == .current)
        #expect(onScreen.isCurrent)
    }

    // MARK: The footer

    // Without this the user could pass Permissions with River unable to hear the key or type.
    @Test("Continue on Permissions waits for every permission, the one without a row too", arguments: [0, 1, 2])
    func continueWaitsForPermissions(granted: Int) {
        let footer = Self.footer(.permissions, granted: granted, atOpen: 0)
        #expect(footer.primary == .next)
        #expect(!footer.isPrimaryEnabled)
        #expect(!footer.showsBack)
    }

    // Without this River would reopen after every Accessibility grant on macOS 27, where the
    // grant works at once and Input Monitoring came with it.
    @Test("Input Monitoring granted with Accessibility, with no row, needs no reopen")
    func noReopenOnTheAccessibilityPath() {
        let permissions = Self.permissions(granted: 3, atOpen: 0)
        #expect(!permissions.needsReopen)
        let footer = Self.footer(.permissions, granted: 3, atOpen: 0)
        #expect(footer.primary == .next)
        #expect(footer.isPrimaryEnabled)
        #expect(Presentation.permissionsNote(permissions, pendingGrant: nil) == nil)
    }

    // Without this a tap made in the running River after an Input Monitoring grant would hear
    // nothing, and the shortcut would do nothing until the user quit and reopened River.
    @Test("an Input Monitoring grant from its own row reopens River by itself, and offers the button only if that fails")
    func reopenAfterInputMonitoring() {
        var permissions = Self.permissions(granted: 3, atOpen: 2, showsInputMonitoring: true)
        #expect(permissions.needsReopen)
        #expect(Presentation.permissionsNote(permissions, pendingGrant: nil)
                == "Input Monitoring is on. River is reopening to use it, and setup continues right here.")
        var footer = Presentation.footer(step: .permissions, permissions: permissions, modelState: .notChosen)
        #expect(footer.primary == .next)
        #expect(!footer.isPrimaryEnabled)

        permissions.reopenFailed = true
        footer = Presentation.footer(step: .permissions, permissions: permissions, modelState: .notChosen)
        #expect(footer.primary == .reopen)
        #expect(footer.isPrimaryEnabled)

        // After the reopen everything was granted at open: no second reopen.
        #expect(!Self.permissions(granted: 3, atOpen: 3, showsInputMonitoring: true).needsReopen)
    }

    // Without this the user would be left in System Settings with no word on what to do there.
    @Test("a Grant that opened System Settings says what to do there until the permission is granted")
    func noteWhileSystemSettingsIsOpen() {
        let waiting = Self.permissions(granted: 1)
        #expect(Presentation.permissionsNote(waiting, pendingGrant: "Accessibility")?.hasPrefix("System Settings is open on Accessibility.") == true)
        #expect(Presentation.permissionsNote(Self.permissions(granted: 3), pendingGrant: "Accessibility") == nil)
        let needed = Self.permissions(granted: 2, showsInputMonitoring: true)
        #expect(Presentation.permissionsNote(needed, pendingGrant: nil) == "This Mac also needs Input Monitoring before River can hear your shortcut.")
    }

    // Without this the user could go on with no model, and reach a last step that can never finish.
    @Test("Continue on Model waits for a choice, not for the download")
    func continueOnModel() {
        #expect(!Self.footer(.model, model: .notChosen).isPrimaryEnabled)
        for state in [ModelLoadState.downloading, .loading, .ready, .failed] {
            let footer = Self.footer(.model, model: state)
            #expect(footer.primary == .next)
            #expect(footer.isPrimaryEnabled)
            #expect(footer.showsBack)
        }
    }

    // Without this onboarding could end on a model that then fails, leaving a new user with
    // a first dictation that is kept and never typed (decision 3): the shortcut's Continue
    // finishes setup, so it waits for the model.
    @Test("the shortcut's Continue waits for the model to be ready", arguments: [ModelLoadState.notChosen, .downloading, .loading, .failed])
    func shortcutWaitsForTheModel(_ state: ModelLoadState) {
        let waiting = Self.footer(.shortcut, model: state)
        #expect(waiting.primary == .next)
        #expect(!waiting.isPrimaryEnabled)
        #expect(Self.footer(.shortcut, model: .ready).isPrimaryEnabled)
    }

    // Without this a model changed in Settings on the last step would trap the user in a
    // window whose setup is already complete.
    @Test("Done closes the last step whatever the model is doing", arguments: [ModelLoadState.downloading, .loading, .failed, .ready])
    func doneNeverWaits(_ state: ModelLoadState) {
        let footer = Self.footer(.tryIt, model: state)
        #expect(footer.primary == .done)
        #expect(footer.isPrimaryEnabled)
    }

    // Without this the last step's node would show a number on arrival, though setup is
    // complete the moment the user reaches it.
    @Test("the last step is a check once setup is complete, and its name is All set")
    func lastStepIsDoneOnceComplete() {
        let progress = OnboardingProgress(completedSteps: ["permissions"]).completing(.shortcut)
        let last = Presentation.steps(current: .tryIt, progress: progress, facts: Self.facts(model: .ready))
            .first { $0.step == .tryIt }!
        #expect(last.node == .done)
        #expect(last.isCurrent)
        #expect(OnboardingStep.tryIt.label == "All set")
        let before = Self.step(.tryIt, current: .shortcut, completed: [.permissions], facts: Self.facts(model: .ready))
        #expect(before.node == .upcoming)
    }

    // Without this a status change from System Settings would lose which permissions this
    // launch can already use, and ask for a reopen it doesn't need, or skip one it does.
    @Test("a status update keeps what was granted when the wizard opened")
    func updatingKeepsTheOpeningGrants() {
        let opened = Self.permissions(granted: 1, atOpen: 1, showsInputMonitoring: true)
        let updated = opened.updating([.granted, .granted, .granted])
        #expect(updated.grantedCount == 3)
        #expect(updated.waitingForReopen == ["Input Monitoring"])
    }
}
