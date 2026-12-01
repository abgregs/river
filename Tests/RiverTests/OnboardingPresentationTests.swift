import Combine
import Foundation
import Testing
@testable import River

/// What `OnboardingCoordinator` brings forward, and when (planning 0040, decisions 8 and 12;
/// AC 5): the wizard until Done, the Settings window after it, and what Continue and Done
/// save. Tested through the coordinator with a presenter that records what it was asked for,
/// so no window opens.
@Suite("OnboardingCoordinator presentation")
@MainActor
struct OnboardingPresentationTests {
    @MainActor
    final class RecordingPresenter: OnboardingPresenter {
        private(set) var opened: [SetupWizardModel] = []
        private(set) var broughtForward = 0
        private(set) var closed = 0
        private(set) var settingsShown = 0

        func openWizard(_ model: SetupWizardModel) { opened.append(model) }
        func bringWizardForward() { broughtForward += 1 }
        func closeWizard() { closed += 1 }
        func showSettings() { settingsShown += 1 }
    }

    @MainActor
    final class Env {
        let suite = "test-\(UUID().uuidString)"
        let store: SettingsStore
        let presenter = RecordingPresenter()
        let appState = AppState()
        let selection = CurrentValueSubject<ModelSelection, Never>(
            ModelSelection(inUse: Constants.defaultModel, inUseState: .notChosen, next: nil))
        let capabilities: [FakeCapability]
        let coordinator: OnboardingCoordinator

        init(permissions: [CapabilityStatus] = [.granted, .granted, .granted], modelState: ModelLoadState = .notChosen,
             completed: [OnboardingStep] = [], complete: Bool = false) {
            store = SettingsStore(defaults: UserDefaults(suiteName: suite)!)
            store.setValue(completed.map(\.rawValue), for: Settings.onboardingCompletedSteps)
            if complete { store.setValue(true, for: Settings.onboardingComplete) }
            appState.apply(modelSelection: ModelSelection(inUse: Constants.defaultModel, inUseState: modelState, next: nil))
            capabilities = permissions.map { FakeCapability(status: $0) }
            coordinator = OnboardingCoordinator(capabilities: capabilities, settings: store, isModelDownloaded: { _ in false },
                                                appState: appState, presenter: presenter)
            coordinator.start(modelSelection: selection.eraseToAnyPublisher())
        }

        deinit { UserDefaults().removePersistentDomain(forName: suite) }

        var progress: OnboardingProgress { OnboardingProgress(saved: store) }
    }

    // Without this a new user could launch River into nothing, with dictation declined and no
    // window saying why (decision 12).
    @Test("setup not done: launch opens the wizard on the first step that waits for the user")
    func launchOpensTheWizard() {
        let env = Env(modelState: .ready, completed: [.permissions])
        env.coordinator.presentIfNeeded()
        #expect(env.presenter.opened.map(\.step) == [.shortcut])
        #expect(env.presenter.settingsShown == 0)
    }

    // Without this the opening would never play, or would play again on a launch that resumes
    // setup (the look, The opening).
    @Test("the first launch opens the wizard with the opening; a resume with a plain fade")
    func launchOpening() throws {
        let first = Env(permissions: [.denied, .denied, .denied])
        first.coordinator.presentIfNeeded()
        #expect(try #require(first.presenter.opened.first).opening == .ripple)

        let resumed = Env(modelState: .ready, completed: [.permissions])
        resumed.coordinator.presentIfNeeded()
        #expect(try #require(resumed.presenter.opened.first).opening == .fade)
    }

    // Without this a user who finished setup would get the wizard back, which decision 1 says
    // never happens, or nothing at all for a permission they lost (decision 8).
    @Test("setup done: launch opens Settings only when a permission is missing")
    func launchAfterDone() {
        let missing = Env(permissions: [.granted, .denied, .granted], complete: true)
        missing.coordinator.presentIfNeeded()
        #expect(missing.presenter.settingsShown == 1)
        #expect(missing.presenter.opened.isEmpty)

        let allGranted = Env(complete: true)
        allGranted.coordinator.presentIfNeeded()
        #expect(allGranted.presenter.settingsShown == 0)
        #expect(allGranted.presenter.opened.isEmpty)
    }

    // Without this a permission revoked mid-setup or after it would leave the shortcut silent
    // with nothing on screen (decision 8, AC 5).
    @Test("a permission lost before Done brings the wizard back; after Done, Settings")
    func lostPermission() {
        let during = Env()
        during.coordinator.presentIfNeeded()
        during.capabilities[1].set(.denied)
        #expect(during.presenter.opened.count == 1)
        #expect(during.presenter.broughtForward == 1)
        #expect(during.presenter.settingsShown == 0)

        let after = Env(complete: true)
        after.capabilities[1].set(.denied)
        #expect(after.presenter.settingsShown == 1)
        #expect(after.presenter.opened.isEmpty)
    }

    // Without this a second open would stack a second wizard window over the first.
    @Test("a wizard already open is brought forward, never opened twice")
    func openOnce() {
        let env = Env()
        env.coordinator.presentIfNeeded()
        env.coordinator.presentIfNeeded()
        #expect(env.presenter.opened.count == 1)
        #expect(env.presenter.broughtForward == 1)
    }

    // Without this a quit after Continue would reopen on the step the user had already
    // confirmed (decision 4), and the steps column would not tick it.
    @Test("Continue saves its step, and the open wizard shows it saved")
    func continueSaves() throws {
        let env = Env()
        env.coordinator.presentIfNeeded()
        let model = try #require(env.presenter.opened.first)
        #expect(model.step == .permissions)
        model.performPrimary()
        #expect(env.progress.completedSteps.contains(.permissions))
        #expect(model.progress.completedSteps.contains(.permissions))
        #expect(model.step == .model)
    }

    // Without this Done could leave the wizard on screen, or fail to save that setup is
    // complete, so the next launch would show the wizard again.
    @Test("Done saves setup complete and closes the wizard")
    func doneFinishes() throws {
        let env = Env(modelState: .ready, completed: [.permissions, .model, .shortcut])
        env.coordinator.presentIfNeeded()
        let model = try #require(env.presenter.opened.first)
        #expect(model.step == .tryIt)
        model.performPrimary()
        #expect(env.progress.isComplete)
        #expect(env.presenter.closed == 1)
    }

    // Without this setup would finish only at Done, or the window would close on the user before
    // they see All set and the trial (maintainer, 2026-12-01).
    @Test("the shortcut's Continue saves setup complete and keeps the wizard open on All set")
    func shortcutContinueFinishes() throws {
        let env = Env(modelState: .ready, completed: [.permissions])
        env.coordinator.presentIfNeeded()
        let model = try #require(env.presenter.opened.first)
        #expect(model.step == .shortcut)
        model.performPrimary()
        #expect(env.progress.isComplete)
        #expect(model.progress.isComplete)
        #expect(model.step == .tryIt)
        #expect(env.presenter.closed == 0)
        model.closeWhenComplete()
        #expect(env.presenter.closed == 1)
    }

    // Without this a permission lost on All set would send the open wizard back through steps
    // already finished, while Settings comes forward for the same permission (decision 8).
    @Test("a permission lost on All set leaves the wizard there and brings Settings forward")
    func lostGrantAfterSetupGoesToSettings() throws {
        let env = Env(modelState: .ready, completed: [.permissions])
        env.coordinator.presentIfNeeded()
        let model = try #require(env.presenter.opened.first)
        model.performPrimary()
        #expect(model.step == .tryIt)
        env.capabilities[1].set(.denied)
        model.apply(statuses: env.capabilities.map(\.currentStatus))
        #expect(model.step == .tryIt)
        #expect(env.presenter.settingsShown == 1)
    }

    // Without this the wizard's close could end setup before the model is ready, which decision
    // 12 rules out: until setup is complete, quitting River is the only way out.
    @Test("closing does nothing until setup is complete")
    func closeWaitsForCompletion() throws {
        let env = Env(modelState: .downloading, completed: [.permissions])
        env.coordinator.presentIfNeeded()
        let model = try #require(env.presenter.opened.first)
        model.performPrimary()
        #expect(model.step == .shortcut)
        model.closeWhenComplete()
        #expect(env.presenter.closed == 0)
        #expect(!env.progress.isComplete)
    }
}
