import AppKit
import SwiftUI

/// Owns the setup wizard's window (planning 0040, The look): one fixed size, River's tint, and
/// the ordinary window level, so System Settings can come in front of it for a grant. The
/// window can't be closed until setup is complete, at the shortcut's Continue: until then
/// quitting River is the only way out (decision 12). After it, its close button and ⌘W are Done,
/// and `OnboardingCoordinator` calls `close()`. Like the Settings
/// window, it rechecks the permissions each time it comes forward, since the user grants them
/// in System Settings and comes back.
@MainActor
final class SetupWizardWindowController: NSObject, NSWindowDelegate {
    let model: SetupWizardModel
    let window: NSWindow
    /// The Permissions step's statuses, recheck, clock and drag panel, as Settings has them.
    private var grantsDriver: PermissionGrantsDriver?

    init(model: SetupWizardModel) {
        self.model = model
        // `.closable` so ⌘W reaches `windowShouldClose`, which refuses until setup is complete
        // and then closes as Done does. No `.miniaturizable`, so the one window that says why
        // dictation is off can't be put away in the Dock.
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Constants.wizardWindowSize),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init()
        window.title = "Set up River"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // River draws the three window buttons itself (`WindowButtons`), all dimmed here.
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        window.backgroundColor = Palette.windowTint
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.delegate = self
        let content = NSHostingController(rootView: SetupWizardView(model: model))
        // The window keeps its one size; SwiftUI's content never resizes it.
        content.sizingOptions = []
        window.contentViewController = content
        window.setContentSize(Constants.wizardWindowSize)
        window.center()
        let driver = PermissionGrantsDriver(
            grants: model.grants,
            isOnScreen: { [weak self] in self?.model.step == .permissions },
            bringForward: { [weak self] in self?.bringForward() },
            apply: { [weak model] in model?.apply(statuses: $0) })
        grantsDriver = driver
        driver.start()
    }

    func close() {
        grantsDriver?.stop()
        window.close()
    }

    // `.moveToActiveSpace` brings the window to the Space in view rather than switching Spaces.
    private func bringForward() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    // A close before setup is complete does nothing (decision 12); after, it is Done, which
    // closes the window through `OnboardingCoordinator`.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        model.closeWhenComplete()
        return false
    }

    func windowDidBecomeKey(_ notification: Notification) {
        grantsDriver?.recheck()
    }
}
