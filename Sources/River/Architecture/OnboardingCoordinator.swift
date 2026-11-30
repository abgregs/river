import AppKit
import Combine
import Foundation
import SwiftUI
import os

/// Owns launch-UI orchestration (planning 0040): the setup wizard's window while onboarding is
/// incomplete, which it never closes before Done, and after that the Settings window, brought
/// forward on Permissions whenever a capability's status degrades (e.g., the user revokes
/// Accessibility and a recheck flips its status from `.granted` to `.denied`). Keeps
/// `AppDelegate` as the documented "thin lifecycle shell" by hosting the publisher
/// subscriptions and window lifetime that would otherwise accumulate there.
///
/// It also owns the setup wizard's saved progress: the one writer of the
/// `Settings.onboarding…` keys, which everything else reads as an `OnboardingProgress`.
@MainActor
final class OnboardingCoordinator {
    private let capabilities: [any Capability]
    private let settings: SettingsStore
    private let isModelDownloaded: @MainActor (String) -> Bool
    private let appState: AppState
    private let wizardCapabilities: [any Capability]
    private let showSettings: @MainActor () -> Void
    /// What the wizard's Model step reaches: Settings' own Select, and the models on this Mac.
    /// The models are asked for when the wizard opens, not at init: `AppDelegate` builds the
    /// transcription manager, which owns them, from this coordinator's saved progress.
    private let selectModel: @MainActor (String) -> Void
    private let modelStore: @MainActor () -> ModelStore
    /// What the Dictation shortcut step's recorder reaches, as Settings' Dictate row does.
    private let dictationShortcutHooks: ShortcutRecorderHooks
    private let logger = Logger(subsystem: Constants.loggingSubsystem, category: "permissions")
    private var wizard: SetupWizardWindowController?
    private var subscriptions = Set<AnyCancellable>()
    private var lastSeenStatus: [ObjectIdentifier: CapabilityStatus] = [:]
    // The model in use as last seen, nil while none is chosen, and whether the launch's own
    // selection has been seen yet.
    private var modelInUse: String?
    private var isFollowingModel = false

    /// `isModelDownloaded` answers whether a model's whole file set is on disk
    /// (`ModelStore.isDownloaded`), for the existing-install rule. `wizardCapabilities` are the
    /// same capabilities in the wizard's order, Microphone, Accessibility, Input Monitoring;
    /// `showSettings` brings the Settings window forward, which opens on Permissions while one
    /// is missing.
    init(capabilities: [any Capability], settings: SettingsStore,
         isModelDownloaded: @escaping @MainActor (String) -> Bool,
         appState: AppState? = nil, wizardCapabilities: [any Capability]? = nil,
         showSettings: @escaping @MainActor () -> Void = {},
         selectModel: @escaping @MainActor (String) -> Void = { _ in },
         modelStore: @escaping @MainActor () -> ModelStore = { ModelStore() },
         dictationShortcutHooks: ShortcutRecorderHooks = .inert) {
        self.capabilities = capabilities
        self.settings = settings
        self.isModelDownloaded = isModelDownloaded
        self.appState = appState ?? AppState()
        self.wizardCapabilities = wizardCapabilities ?? capabilities
        self.showSettings = showSettings
        self.selectModel = selectModel
        self.modelStore = modelStore
        self.dictationShortcutHooks = dictationShortcutHooks
    }

    /// What the wizard has saved.
    var progress: OnboardingProgress { OnboardingProgress(saved: settings) }

    /// Subscribes to every capability's status publisher so a `.granted →
    /// !.granted` transition re-presents onboarding mid-session, and to the model
    /// selection so a model chosen before onboarding is complete is saved. Idempotent.
    func start(modelSelection: AnyPublisher<ModelSelection, Never>) {
        guard subscriptions.isEmpty else { return }
        modelSelection
            .sink { [weak self] selection in self?.follow(selection) }
            .store(in: &subscriptions)
        for capability in capabilities {
            lastSeenStatus[ObjectIdentifier(capability)] = capability.currentStatus
            capability.status
                .sink { [weak self, weak capability] status in
                    guard let self, let capability else { return }
                    self.handleStatusChange(for: capability, newStatus: status)
                }
                .store(in: &subscriptions)
        }
    }

    /// Marks an install set up before the wizard existed as complete, so it never sees the
    /// wizard (planning 0040, decision 10): nothing saved, every permission granted, and its
    /// saved model fully on disk. Run once at launch, after the permissions are rechecked: a
    /// permission granted later belongs to an install that was shown the wizard.
    func completeExistingInstall() {
        let progress = self.progress
        guard progress.isExistingInstall(
            permissionsGranted: !OnboardingGate.shouldPresent(for: capabilities),
            savedModelDownloaded: isModelDownloaded(settings.value(for: Settings.selectedModel))
        ) else { return }
        save(progress.finishing())
        logger.info("Onboarding marked complete: this install has its permissions and its model")
    }

    // A model chosen while onboarding is incomplete is saved at the choice, so a quit during
    // its download loads it again at the next launch. The model the launch itself loads is
    // not a choice: an install from before the wizard loads its own, and saving that would
    // read as progress and keep it from being marked complete.
    private func follow(_ selection: ModelSelection) {
        let model = selection.inUseState == .notChosen ? nil : selection.inUse
        defer {
            modelInUse = model
            isFollowingModel = true
        }
        guard isFollowingModel, let model, model != modelInUse else { return }
        let progress = self.progress
        guard !progress.isComplete else { return }
        save(progress.choosing(model))
        logger.info("Saved the model chosen during onboarding: \(model, privacy: .public)")
    }

    // The one place the wizard's keys are written. Complete is only ever turned on.
    private func save(_ progress: OnboardingProgress) {
        if progress.isComplete { settings.setValue(true, for: Settings.onboardingComplete) }
        settings.setValue(OnboardingStep.allCases.filter(progress.completedSteps.contains).map(\.rawValue),
                          for: Settings.onboardingCompletedSteps)
        settings.setValue(progress.chosenModel ?? "", for: Settings.onboardingModel)
    }

    /// At launch: the wizard while onboarding is incomplete, on the first step that waits for
    /// the user; after it, Settings when a permission is missing (decision 8); otherwise nothing.
    func presentIfNeeded() {
        if !progress.isComplete {
            presentWizard()
        } else if OnboardingGate.shouldPresent(for: capabilities) {
            showSettings()
        }
    }

    // The runtime degradation hook. The `.granted → !.granted` transition is the one that
    // matters: it's how a revoked permission reaches the user after setup let them through.
    // During setup the wizard follows the permissions itself and goes back to Permissions.
    private func handleStatusChange(for capability: any Capability, newStatus: CapabilityStatus) {
        let key = ObjectIdentifier(capability)
        let previous = lastSeenStatus[key]
        lastSeenStatus[key] = newStatus
        guard previous == .granted, newStatus != .granted else { return }
        logger.warning("\(capability.displayName, privacy: .public) regressed from granted to \(String(describing: newStatus), privacy: .public)")
        if progress.isComplete {
            showSettings()
        } else {
            presentWizard()
        }
    }

    private func presentWizard() {
        if let wizard {
            activate(wizard.window)
            return
        }
        let progress = self.progress
        let step = progress.stepWaitingForUser(permissionsGranted: !OnboardingGate.shouldPresent(for: capabilities),
                                               modelState: appState.modelSelection.inUseState) ?? .permissions
        var actions = SetupWizardModel.Actions()
        actions.complete = { [weak self] step in self?.confirm(step) }
        actions.finish = { [weak self] in self?.finish() }
        actions.reopen = { AppRelaunch.relaunch() }
        actions.quit = { NSApp.terminate(nil) }
        actions.selectModel = selectModel
        let model = SetupWizardModel(step: step, progress: progress, appState: appState,
                                     capabilities: wizardCapabilities, actions: actions, modelStore: modelStore(),
                                     dictationRecorder: ShortcutRecorderModel(row: .dictate, hooks: dictationShortcutHooks))
        let controller = SetupWizardWindowController(model: model)
        wizard = controller
        logger.info("Setup wizard opened on \(step.rawValue, privacy: .public)")
        activate(controller.window)
    }

    private func confirm(_ step: OnboardingStep) {
        save(progress.completing(step))
        wizard?.model.progress = progress
    }

    // Done: onboarding is complete for good, and the wizard never comes back.
    private func finish() {
        save(progress.finishing())
        wizard?.close()
        wizard = nil
        logger.info("Onboarding complete")
    }

    /// `LSUIElement` apps stay `.accessory` (no Dock icon). An accessory app can
    /// still key a window — flipping to `.regular` is unnecessary and adds a
    /// transient Dock icon. `ignoringOtherApps` + `orderFrontRegardless` is the
    /// minimal reliable way to surface a window from
    /// `applicationDidFinishLaunching` or from a background status change.
    private func activate(_ window: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
}
