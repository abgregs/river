import Combine
import Foundation
import Testing
@testable import River

@Suite("OnboardingCoordinator saved progress")
struct OnboardingCoordinatorTests {
    // planning 0040: the coordinator is the one writer of the wizard's saved progress. No test
    // here drops a permission from granted, which would open the real onboarding window;
    // `OnboardingPresentationTests` does, with a presenter that records instead.
    private static let small = Constants.defaultModel
    private static let base = "openai_whisper-base.en"

    @MainActor
    private final class Env {
        let suite = "test-\(UUID().uuidString)"
        let store: SettingsStore
        let selection = CurrentValueSubject<ModelSelection, Never>(
            ModelSelection(inUse: OnboardingCoordinatorTests.small, inUseState: .notChosen, next: nil))
        var downloaded: Set<String> = []

        init() { store = SettingsStore(defaults: UserDefaults(suiteName: suite)!) }
        deinit { UserDefaults().removePersistentDomain(forName: suite) }

        func coordinator(permissions: [CapabilityStatus] = [.granted, .granted, .granted]) -> OnboardingCoordinator {
            OnboardingCoordinator(capabilities: permissions.map { FakeCapability(status: $0) }, settings: store,
                                  isModelDownloaded: { [unowned self] in self.downloaded.contains($0) })
        }

        var progress: OnboardingProgress { OnboardingProgress(saved: store) }
    }

    // Without this an upgrade that already works would have dictation switched off until it
    // walked a wizard it never needed (decision 10).
    @MainActor
    @Test("an install with its three permissions and its saved model on disk is marked complete")
    func existingInstallIsMarkedComplete() {
        let env = Env()
        env.downloaded = [Self.small]
        env.coordinator().completeExistingInstall()
        #expect(env.progress.isComplete)
    }

    // Without this a new user would skip setup: a missing permission or model means River
    // can't dictate yet.
    @MainActor
    @Test("a missing permission or a model not on disk leaves onboarding incomplete",
          arguments: [CapabilityStatus.denied, .unknown])
    func incompleteInstallIsNotMarked(_ status: CapabilityStatus) {
        let missingPermission = Env()
        missingPermission.downloaded = [Self.small]
        missingPermission.coordinator(permissions: [.granted, status, .granted]).completeExistingInstall()
        #expect(!missingPermission.progress.isComplete)

        let missingModel = Env()
        missingModel.coordinator().completeExistingInstall()
        #expect(!missingModel.progress.isComplete)
    }

    // Without this the check would read the default's files when the user's own model, a
    // different one, is the one on disk.
    @MainActor
    @Test("the model checked is the saved one, not the default")
    func checksTheSavedModel() {
        let env = Env()
        env.store.setValue(Self.base, for: Settings.selectedModel)
        env.downloaded = [Self.small]
        env.coordinator().completeExistingInstall()
        #expect(!env.progress.isComplete)

        env.downloaded = [Self.base]
        env.coordinator().completeExistingInstall()
        #expect(env.progress.isComplete)
    }

    // Without this a new user who quit part-way would be waved through at the next launch
    // once their model had downloaded.
    @MainActor
    @Test("an install the wizard has saved anything for is never marked complete by the rule")
    func savedProgressIsNotAnExistingInstall() {
        let env = Env()
        env.downloaded = [Self.small]
        env.store.setValue(Self.small, for: Settings.onboardingModel)
        env.coordinator().completeExistingInstall()
        #expect(!env.progress.isComplete)
    }

    // Without this a quit during the first download would forget the choice (decision 4).
    @MainActor
    @Test("a model chosen during onboarding is saved at the choice, and a later choice replaces it")
    func savesTheChosenModel() {
        let env = Env()
        let coordinator = env.coordinator()
        coordinator.start(modelSelection: env.selection.eraseToAnyPublisher())
        #expect(env.progress.chosenModel == nil)

        env.selection.send(ModelSelection(inUse: Self.small, inUseState: .downloading, next: nil))
        #expect(env.progress.chosenModel == Self.small)
        env.selection.send(ModelSelection(inUse: Self.base, inUseState: .downloading, next: nil))
        #expect(env.progress.chosenModel == Self.base)
        env.selection.send(ModelSelection(inUse: Self.small, inUseState: .downloading, next: nil))
        #expect(env.progress.chosenModel == Self.small)
    }

    // Without this an existing install with one permission missing would record its own
    // model as wizard progress at launch, and never be marked complete after the grant.
    @MainActor
    @Test("the model the launch itself loads is not saved as a choice")
    func launchLoadIsNotAChoice() {
        let env = Env()
        env.selection.send(ModelSelection(inUse: Self.small, inUseState: .loading, next: nil))
        let coordinator = env.coordinator()
        coordinator.start(modelSelection: env.selection.eraseToAnyPublisher())
        env.selection.send(ModelSelection(inUse: Self.small, inUseState: .ready, next: nil))
        #expect(!env.progress.hasSavedProgress)
    }

    // Without this onboarding could come back for a user who finished it.
    @MainActor
    @Test("complete is never turned off: not by a later model, nor by a launch with a permission lost")
    func completeIsNeverTurnedOff() {
        let env = Env()
        env.downloaded = [Self.small]
        let coordinator = env.coordinator()
        coordinator.start(modelSelection: env.selection.eraseToAnyPublisher())
        coordinator.completeExistingInstall()
        #expect(env.progress.isComplete)

        env.selection.send(ModelSelection(inUse: Self.base, inUseState: .ready, next: nil))
        #expect(env.progress.isComplete)
        #expect(env.progress.chosenModel == nil)

        env.downloaded = []
        env.coordinator(permissions: [.denied, .denied, .denied]).completeExistingInstall()
        #expect(env.progress.isComplete)
    }
}
