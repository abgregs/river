import Foundation
import Testing
@testable import River

/// The wizard's permissions step over time (planning 0040, The permissions step): when the
/// Input Monitoring row appears, when River reopens by itself, and what Grant leaves pending.
@Suite("SetupWizardModel permissions step")
@MainActor
struct SetupWizardModelTests {
    final class Calls {
        var reopens = 0
        var reopenSucceeds = true
    }

    private static func model(statuses: [CapabilityStatus], calls: Calls = Calls()) -> SetupWizardModel {
        let microphone = MicrophoneCapability()
        let accessibility = AccessibilityCapability()
        let inputMonitoring = InputMonitoringCapability()
        for (capability, status) in zip([microphone, accessibility, inputMonitoring] as [any Capability], statuses) {
            switch capability {
            case let capability as MicrophoneCapability: capability.setStatusForTesting(status)
            case let capability as AccessibilityCapability: capability.setStatusForTesting(status)
            case let capability as InputMonitoringCapability: capability.setStatusForTesting(status)
            default: break
            }
        }
        var actions = SetupWizardModel.Actions()
        actions.reopen = {
            calls.reopens += 1
            return calls.reopenSucceeds
        }
        return SetupWizardModel(step: .permissions, progress: OnboardingProgress(), appState: AppState(),
                                capabilities: [microphone, accessibility, inputMonitoring], actions: actions)
    }

    // The reopen waits `wizardReopenDelaySeconds` on the main actor, which a full parallel run
    // keeps busy, so the tests wait for it with a deadline, not for a fixed time.
    private static func wait(until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(Constants.wizardReopenDelaySeconds + 10)
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    // Without this every Accessibility grant would flash an Input Monitoring row for the second
    // before macOS answers that Accessibility covers it.
    @Test("Input Monitoring granted soon after Accessibility never gets a row")
    func noRowWhenItFollows() {
        let model = Self.model(statuses: [.granted, .denied, .denied])
        let start = Date()
        model.apply(statuses: [.granted, .granted, .denied])
        model.tick(now: start)
        model.tick(now: start.addingTimeInterval(1))
        model.apply(statuses: [.granted, .granted, .granted])
        model.tick(now: start.addingTimeInterval(Constants.wizardAskIfNeededSeconds + 1))
        #expect(!model.permissions.showsAskedIfNeeded)
        #expect(model.footer.isPrimaryEnabled)
    }

    // Without this a Mac where Accessibility doesn't cover the shortcut would sit on a full
    // ring with Continue off and nothing saying why.
    @Test("Input Monitoring still missing a while after the others gets its row")
    func rowWhenItStaysMissing() {
        let model = Self.model(statuses: [.granted, .denied, .denied])
        let start = Date()
        model.apply(statuses: [.granted, .granted, .denied])
        model.tick(now: start)
        #expect(!model.permissions.showsAskedIfNeeded)
        model.tick(now: start.addingTimeInterval(Constants.wizardAskIfNeededSeconds))
        #expect(model.permissions.showsAskedIfNeeded)
        #expect(model.permissionsNote == "This Mac also needs Input Monitoring before River can hear your shortcut.")
    }

    // Without this the user would have to quit and reopen River by hand for the shortcut to work.
    @Test("an Input Monitoring grant from its row reopens River by itself after a moment")
    func reopensByItself() async throws {
        let calls = Calls()
        let model = Self.model(statuses: [.granted, .granted, .denied], calls: calls)
        let start = Date()
        model.tick(now: start)
        model.tick(now: start.addingTimeInterval(Constants.wizardAskIfNeededSeconds))
        model.apply(statuses: [.granted, .granted, .granted])
        #expect(calls.reopens == 0)
        try await Self.wait { calls.reopens > 0 }
        #expect(calls.reopens == 1)
    }

    @Test("a reopen that fails offers Reopen River")
    func failedReopenOffersTheButton() async throws {
        let calls = Calls()
        calls.reopenSucceeds = false
        let model = Self.model(statuses: [.granted, .granted, .denied], calls: calls)
        let start = Date()
        model.tick(now: start)
        model.tick(now: start.addingTimeInterval(Constants.wizardAskIfNeededSeconds))
        model.apply(statuses: [.granted, .granted, .granted])
        try await Self.wait { model.footer.primary == .reopen }
        #expect(model.footer.primary == .reopen)
        #expect(model.footer.isPrimaryEnabled)
    }

    // Without this a model picked in the wizard would be a second choice that Settings never
    // shows: Select must be the session's own, as Settings' is (planning 0040, Steps).
    @Test("Select on the Model step reaches the same select as Settings")
    func selectReachesTheSession() {
        var chosen: [String] = []
        var actions = SetupWizardModel.Actions()
        actions.selectModel = { chosen.append($0) }
        let model = SetupWizardModel(step: .model, progress: OnboardingProgress(), appState: AppState(),
                                     capabilities: [], actions: actions)
        model.selectModel(Constants.defaultModel)
        #expect(chosen == [Constants.defaultModel])
    }

    // Without this the line under the table could call a model ready that is still loading, or
    // leave a failed one with no way on.
    @Test("the line under the table follows the model's state", arguments: [
        (ModelLoadState.notChosen, "Sizes are downloads."), (.downloading, "You can go on while it downloads."),
        (.loading, "Your Mac is getting Whisper Small ready"), (.ready, "Whisper Small is ready."),
        (.failed, "Whisper Small couldn’t load. Check your connection and try again, or pick another model."),
    ])
    func modelNote(_ state: ModelLoadState, _ start: String) {
        #expect(SetupWizardPresentation.modelNote(state: state, label: "Whisper Small").hasPrefix(start))
    }

    // Without this the drag panel would stay up after the grant, or never show for it. Fake
    // capabilities, so Grant opens neither System Settings nor a prompt during the run.
    @Test("Grant leaves a System Settings permission pending until it is granted")
    func pendingGrant() {
        let capabilities = ["Microphone", "Accessibility", "Input Monitoring"].map { FakeCapability(displayName: $0) }
        let model = SetupWizardModel(step: .permissions, progress: OnboardingProgress(), appState: AppState(),
                                     capabilities: capabilities, actions: .init())
        var shown: [String?] = []
        model.grants.onPendingGrant = { shown.append($0) }
        model.grant(1)
        #expect(model.pendingGrant == "Accessibility")
        model.apply(statuses: [.denied, .granted, .denied])
        #expect(model.pendingGrant == nil)
        #expect(shown == ["Accessibility", nil])
    }
}
