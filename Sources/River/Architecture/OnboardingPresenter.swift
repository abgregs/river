import AppKit

/// Where `OnboardingCoordinator` shows what it decides (planning 0040): the setup wizard, or
/// the Settings window for a permission lost after setup (decision 8). The coordinator decides
/// which and when; the presenter only makes the windows. River's adapter is
/// `WindowOnboardingPresenter`; tests record what was asked for, so the coordinator's rules are
/// tested without opening a window.
@MainActor
protocol OnboardingPresenter: AnyObject {
    /// Shows a new wizard for `model` and makes River the active app.
    func openWizard(_ model: SetupWizardModel)
    /// Brings the wizard already open to the front.
    func bringWizardForward()
    /// Closes the wizard for good, at Done.
    func closeWizard()
    /// Brings the Settings window forward, on Permissions while one is missing.
    func showSettings()
}

/// River's onboarding windows: the setup wizard's window, and Settings through `showSettings`.
@MainActor
final class WindowOnboardingPresenter: OnboardingPresenter {
    private let presentSettings: @MainActor () -> Void
    private var wizard: SetupWizardWindowController?

    init(showSettings: @escaping @MainActor () -> Void = {}) {
        presentSettings = showSettings
    }

    func openWizard(_ model: SetupWizardModel) {
        let controller = SetupWizardWindowController(model: model)
        wizard = controller
        activate(controller.window)
    }

    func bringWizardForward() {
        if let wizard { activate(wizard.window) }
    }

    func closeWizard() {
        wizard?.close()
        wizard = nil
    }

    func showSettings() {
        presentSettings()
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
