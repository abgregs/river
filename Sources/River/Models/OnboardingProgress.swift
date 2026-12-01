import Foundation

/// The setup wizard's steps, in order (planning 0040). The raw value is the name
/// `Settings.onboardingCompletedSteps` saves. The shortcut's step also sets Start by; a
/// "startBy" saved while that was a step of its own is dropped, as any unknown name is.
enum OnboardingStep: String, CaseIterable {
    case permissions, model, shortcut, tryIt
}

/// What the setup wizard has saved, and the rules read from it (planning 0040). Pure, so the
/// rules are tested without a window. What is true now outranks a saved step: while onboarding
/// is incomplete, a permission since lost puts Permissions back, and the model's step follows
/// the model's state, not a record of it.
struct OnboardingProgress: Equatable {
    /// Onboarding was finished once. Nothing turns it off.
    private(set) var isComplete: Bool
    private(set) var completedSteps: Set<OnboardingStep>
    /// The model chosen before onboarding was complete; nil until one is.
    private(set) var chosenModel: String?

    /// From the saved values. A step name this version doesn't know is dropped.
    init(isComplete: Bool = false, completedSteps: [String] = [], chosenModel: String = "") {
        self.isComplete = isComplete
        self.completedSteps = Set(completedSteps.compactMap(OnboardingStep.init(rawValue:)))
        self.chosenModel = chosenModel.isEmpty ? nil : chosenModel
    }

    /// Whether the wizard has ever recorded anything: what tells a new install part-way
    /// through from one that was set up before the wizard existed.
    var hasSavedProgress: Bool { isComplete || !completedSteps.isEmpty || chosenModel != nil }

    /// An install set up before the wizard existed is marked complete without it (decision
    /// 10): nothing saved, every permission granted, and its saved model fully on disk.
    func isExistingInstall(permissionsGranted: Bool, savedModelDownloaded: Bool) -> Bool {
        !hasSavedProgress && permissionsGranted && savedModelDownloaded
    }

    /// The model the launch loads, and whether the user ever chose it. After onboarding it is
    /// the saved model, as before the wizard; during it, the wizard's saved choice, so a quit
    /// mid-download resumes without asking again; with neither, the saved model as a
    /// placeholder that only loads if it is already on disk.
    func launchModel(savedModel: String) -> (name: String, isChosen: Bool) {
        if isComplete { return (savedModel, true) }
        if let chosenModel { return (chosenModel, true) }
        return (savedModel, false)
    }

    /// The first step that needs the user, or nil once onboarding is complete. A model still
    /// downloading or getting ready doesn't hold them on its step (decision 9); one not chosen,
    /// or one that failed, does.
    func stepWaitingForUser(permissionsGranted: Bool, modelState: ModelLoadState) -> OnboardingStep? {
        guard !isComplete else { return nil }
        return OnboardingStep.allCases.first { step in
            switch step {
            case .permissions: !(completedSteps.contains(.permissions) && permissionsGranted)
            case .model: modelState == .notChosen || modelState == .failed
            case .shortcut: !completedSteps.contains(step)
            case .tryIt: true
            }
        }
    }

    /// Whether River may start a dictation: once onboarding is complete, or on the last step
    /// with the model ready, so that step can offer a trial.
    func allowsDictation(permissionsGranted: Bool, modelState: ModelLoadState) -> Bool {
        if isComplete { return true }
        return modelState == .ready
            && stepWaitingForUser(permissionsGranted: permissionsGranted, modelState: modelState) == .tryIt
    }

    func choosing(_ model: String) -> OnboardingProgress {
        var progress = self
        progress.chosenModel = model
        return progress
    }

    /// The progress once `step` is confirmed with Continue. The model's step is never
    /// recorded, since it follows the model's state, nor the last one, which only closes the
    /// wizard. Confirming the shortcut finishes onboarding (maintainer, 2026-12-01): its Continue
    /// waits for the model to be ready, so the last step is reached with setup complete.
    func completing(_ step: OnboardingStep) -> OnboardingProgress {
        guard step != .model, step != .tryIt else { return self }
        var progress = self
        progress.completedSteps.insert(step)
        if step == .shortcut { progress.isComplete = true }
        return progress
    }

    func finishing() -> OnboardingProgress {
        var progress = self
        progress.isComplete = true
        return progress
    }
}

extension OnboardingProgress {
    /// The progress `settings` holds.
    @MainActor
    init(saved settings: SettingsStore) {
        self.init(isComplete: settings.value(for: Settings.onboardingComplete),
                  completedSteps: settings.value(for: Settings.onboardingCompletedSteps),
                  chosenModel: settings.value(for: Settings.onboardingModel))
    }
}
