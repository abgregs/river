import AppKit
import Combine
import Foundation
import SwiftUI
import os

/// Owns launch-UI orchestration: the onboarding gate, the window's construction
/// and dismissal, and the runtime subscription that re-opens the window when a
/// capability's status degrades (e.g., the user revokes Accessibility and a
/// recheck flips its status from `.granted` to `.denied`). Keeps
/// `AppDelegate` as the documented "thin lifecycle shell" by hosting the
/// publisher subscriptions and `NSWindow` lifetime that would otherwise
/// accumulate there.
///
/// It also owns the setup wizard's saved progress (planning 0040): the one writer of the
/// `Settings.onboarding…` keys, which everything else reads as an `OnboardingProgress`.
@MainActor
final class OnboardingCoordinator {
    private let capabilities: [any Capability]
    private let settings: SettingsStore
    private let isModelDownloaded: @MainActor (String) -> Bool
    private let logger = Logger(subsystem: Constants.loggingSubsystem, category: "permissions")
    private var window: NSWindow?
    private var subscriptions = Set<AnyCancellable>()
    private var lastSeenStatus: [ObjectIdentifier: CapabilityStatus] = [:]
    // The model in use as last seen, nil while none is chosen, and whether the launch's own
    // selection has been seen yet.
    private var modelInUse: String?
    private var isFollowingModel = false

    /// `isModelDownloaded` answers whether a model's whole file set is on disk
    /// (`ModelStore.isDownloaded`), for the existing-install rule.
    init(capabilities: [any Capability], settings: SettingsStore,
         isModelDownloaded: @escaping @MainActor (String) -> Bool) {
        self.capabilities = capabilities
        self.settings = settings
        self.isModelDownloaded = isModelDownloaded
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

    /// Opens the window if the capability set is incomplete; otherwise no-op.
    /// Re-entrant: clicking through a partial grant and calling again finds the
    /// remaining permission and re-opens.
    func presentIfNeeded() {
        guard OnboardingGate.shouldPresent(for: capabilities) else { return }
        present()
    }

    // The runtime degradation hook. The `.granted → !.granted` transition is the
    // one that matters: it's how a revoked permission reaches the user even
    // after the launch-time gate let them through. A `.denied → .granted`
    // transition is handled by the user re-clicking Refresh in the onboarding
    // view itself, not by this coordinator.
    private func handleStatusChange(for capability: any Capability, newStatus: CapabilityStatus) {
        let key = ObjectIdentifier(capability)
        let previous = lastSeenStatus[key]
        lastSeenStatus[key] = newStatus
        guard previous == .granted, newStatus != .granted else { return }
        logger.warning("\(capability.displayName, privacy: .public) regressed from granted to \(String(describing: newStatus), privacy: .public); re-opening onboarding.")
        present()
    }

    private func present() {
        if let existing = window {
            activate(existing)
            return
        }
        let newWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        newWindow.title = "Welcome to River"
        newWindow.contentViewController = NSHostingController(
            rootView: OnboardingView(capabilities: capabilities) { [weak self] in
                self?.dismiss()
            }
            .tint(Color(nsColor: Palette.accent))
        )
        newWindow.center()
        newWindow.isReleasedWhenClosed = false
        window = newWindow
        activate(newWindow)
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

    private func dismiss() {
        window?.close()
        window = nil
    }
}
