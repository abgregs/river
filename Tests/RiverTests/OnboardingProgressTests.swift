import Foundation
import Testing
@testable import River

@Suite("OnboardingProgress")
struct OnboardingProgressTests {
    // planning 0040: the setup wizard's rules, pure so they are tested without a window.
    private static let allButLast = ["permissions", "model", "shortcut"]

    // Without this a new user would be shown a later step while River still can't hear the key.
    @Test("a new install waits on Permissions, then on the model")
    func newInstallOrder() {
        let none = OnboardingProgress()
        #expect(none.stepWaitingForUser(permissionsGranted: false, modelState: .notChosen) == .permissions)
        // Granted but not confirmed: the step completes on Continue, not by the grant alone.
        #expect(none.stepWaitingForUser(permissionsGranted: true, modelState: .notChosen) == .permissions)
        let confirmed = OnboardingProgress(completedSteps: ["permissions"])
        #expect(confirmed.stepWaitingForUser(permissionsGranted: true, modelState: .notChosen) == .model)
    }

    // Without this the user would sit on the model step through the whole download (decision 9).
    @Test("a model still downloading or getting ready doesn't hold the user on its step",
          arguments: [ModelLoadState.downloading, .loading, .ready])
    func loadingModelDoesNotHold(_ state: ModelLoadState) {
        let progress = OnboardingProgress(completedSteps: ["permissions"])
        #expect(progress.stepWaitingForUser(permissionsGranted: true, modelState: state) == .shortcut)
    }

    // Without this a relaunch after a failed download would open past the step that offers Try Again.
    @Test("a failed model brings the user back to its step, whatever was confirmed after it")
    func failedModelHolds() {
        let progress = OnboardingProgress(completedSteps: Self.allButLast)
        #expect(progress.stepWaitingForUser(permissionsGranted: true, modelState: .failed) == .model)
    }

    // Without this a permission revoked mid-setup would leave the wizard on a step River can't act on.
    @Test("a permission lost since it was confirmed puts Permissions back")
    func lostPermissionOutranksSavedStep() {
        let progress = OnboardingProgress(completedSteps: Self.allButLast)
        #expect(progress.stepWaitingForUser(permissionsGranted: false, modelState: .ready) == .permissions)
        #expect(!progress.allowsDictation(permissionsGranted: false, modelState: .ready))
    }

    // Without this a quit on a later step would reopen the wizard at the start.
    @Test("a relaunch resumes on the first step not yet confirmed")
    func resumesWhereTheUserLeftOff() {
        let progress = OnboardingProgress(completedSteps: ["permissions"], chosenModel: "openai_whisper-base.en")
        #expect(progress.stepWaitingForUser(permissionsGranted: true, modelState: .downloading) == .shortcut)
        let last = OnboardingProgress(completedSteps: Self.allButLast)
        #expect(last.stepWaitingForUser(permissionsGranted: true, modelState: .downloading) == .tryIt)
    }

    // Without this a new user could dictate into a first download that then fails.
    @Test("dictation waits for every step before the last, and for the model to be ready",
          arguments: [ModelLoadState.notChosen, .downloading, .loading, .failed])
    func dictationWaitsForSetup(_ state: ModelLoadState) {
        #expect(!OnboardingProgress().allowsDictation(permissionsGranted: true, modelState: .ready))
        #expect(!OnboardingProgress(completedSteps: ["permissions"])
            .allowsDictation(permissionsGranted: true, modelState: .ready))
        #expect(!OnboardingProgress(completedSteps: Self.allButLast).allowsDictation(permissionsGranted: true, modelState: state))
    }

    // Without this the last step's trial dictation could never run.
    @Test("the last step allows a dictation once the model is ready")
    func lastStepAllowsDictation() {
        let progress = OnboardingProgress(completedSteps: Self.allButLast)
        #expect(progress.allowsDictation(permissionsGranted: true, modelState: .ready))
    }

    // Without this a model lost after setup would switch dictation off, where 0004 has it
    // download again and the press record and wait.
    @Test("once complete, nothing waits for the user and dictation is allowed whatever the model does",
          arguments: [ModelLoadState.notChosen, .downloading, .loading, .failed, .ready])
    func completeIsFinal(_ state: ModelLoadState) {
        let done = OnboardingProgress(isComplete: true)
        #expect(done.stepWaitingForUser(permissionsGranted: false, modelState: state) == nil)
        #expect(done.allowsDictation(permissionsGranted: false, modelState: state))
    }

    // Without this an upgrade that already works would be walked through setup, or a new
    // user part-way through would skip it.
    @Test("only an install with nothing saved, every permission and its model on disk is an existing one")
    func existingInstallRule() {
        let none = OnboardingProgress()
        #expect(none.isExistingInstall(permissionsGranted: true, savedModelDownloaded: true))
        #expect(!none.isExistingInstall(permissionsGranted: false, savedModelDownloaded: true))
        #expect(!none.isExistingInstall(permissionsGranted: true, savedModelDownloaded: false))
        #expect(!OnboardingProgress(completedSteps: ["permissions"]).isExistingInstall(permissionsGranted: true, savedModelDownloaded: true))
        #expect(!OnboardingProgress(chosenModel: "openai_whisper-base.en").isExistingInstall(permissionsGranted: true, savedModelDownloaded: true))
    }

    // Without this a quit during the first download would forget the choice, or a first
    // launch would download the default unasked.
    @Test("the launch loads the saved model once complete, the wizard's choice before, and nothing unasked")
    func launchModel() {
        let saved = Constants.defaultModel
        #expect(OnboardingProgress().launchModel(savedModel: saved) == (saved, false))
        #expect(OnboardingProgress(chosenModel: "openai_whisper-base.en").launchModel(savedModel: saved) == ("openai_whisper-base.en", true))
        #expect(OnboardingProgress(isComplete: true, chosenModel: "openai_whisper-base.en").launchModel(savedModel: saved) == (saved, true))
    }

    // Without this a step renamed in a later version would crash or block a user part-way through.
    @Test("a saved step name this version doesn't know is dropped")
    func unknownStepIsDropped() {
        let progress = OnboardingProgress(completedSteps: ["permissions", "a-step-from-the-future"])
        #expect(progress.completedSteps == [.permissions])
    }

    // Without this a user part-way through setup when Start by joined the shortcut's step would
    // relaunch onto a step that no longer exists, or be asked for the shortcut a second time.
    @Test("a Start by step saved before it joined the shortcut's step is dropped, and setup resumes")
    func savedStartByIsDropped() {
        let both = OnboardingProgress(completedSteps: ["permissions", "shortcut", "startBy"])
        #expect(both.completedSteps == [.permissions, .shortcut])
        #expect(both.stepWaitingForUser(permissionsGranted: true, modelState: .ready) == .tryIt)
        let shortcutOnly = OnboardingProgress(completedSteps: ["permissions", "shortcut"])
        #expect(shortcutOnly.stepWaitingForUser(permissionsGranted: true, modelState: .ready) == .tryIt)
    }

    // Without this onboarding could come back after the user finished it.
    @Test("finishing is permanent: no later change turns complete off")
    func completeIsNeverTurnedOff() {
        let done = OnboardingProgress().finishing()
        #expect(done.isComplete)
        #expect(done.choosing("openai_whisper-base.en").isComplete)
        #expect(done.finishing().isComplete)
    }

    // Without this Continue could mark the model done while it still downloads, or mark a
    // step the user has not seen.
    @Test("confirming a step records that step alone, and never the model's or the last")
    func completingRecordsOneStep() {
        let confirmed = OnboardingProgress().completing(.permissions)
        #expect(confirmed.completedSteps == [.permissions])
        #expect(confirmed.completing(.model).completedSteps == [.permissions])
        #expect(confirmed.completing(.shortcut).completedSteps == [.permissions, .shortcut])
        #expect(confirmed.completing(.tryIt) == confirmed)
        #expect(!confirmed.completing(.tryIt).isComplete)
    }

    // Without this setup would only finish at Done, so a user who quit on the last step, with
    // the model ready and everything chosen, would meet the wizard again (maintainer, 2026-12-01).
    @Test("confirming the shortcut finishes onboarding, and nothing before it does")
    func confirmingTheShortcutFinishes() {
        let permissions = OnboardingProgress().completing(.permissions)
        #expect(!permissions.isComplete)
        #expect(!permissions.completing(.model).isComplete)
        let finished = permissions.completing(.shortcut)
        #expect(finished.isComplete)
        #expect(finished.stepWaitingForUser(permissionsGranted: true, modelState: .ready) == nil)
        #expect(finished.allowsDictation(permissionsGranted: true, modelState: .ready))
    }

    // Without this the wizard's keys could drift from what the rules read.
    @MainActor
    @Test("the saved values round-trip through the settings store")
    func readsTheStore() {
        let suite = "test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        #expect(OnboardingProgress(saved: store) == OnboardingProgress())

        store.setValue(["permissions"], for: Settings.onboardingCompletedSteps)
        store.setValue("openai_whisper-base.en", for: Settings.onboardingModel)
        store.setValue(true, for: Settings.onboardingComplete)
        #expect(OnboardingProgress(saved: store)
            == OnboardingProgress(isComplete: true, completedSteps: ["permissions"], chosenModel: "openai_whisper-base.en"))
    }
}
