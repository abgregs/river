import AppKit
import Combine
import SwiftUI

/// Owns the setup wizard's window (planning 0040, The look): one fixed size, River's tint, and
/// the ordinary window level, so System Settings can come in front of it for a grant. The
/// window has no close button and nothing closes it but `close()`, which `OnboardingCoordinator`
/// calls at Done: until then quitting River is the only way out (decision 12). Like the Settings
/// window, it rechecks the permissions each time it comes forward, since the user grants them
/// in System Settings and comes back.
@MainActor
final class SetupWizardWindowController: NSObject, NSWindowDelegate {
    let model: SetupWizardModel
    let window: NSWindow
    private var subscriptions = Set<AnyCancellable>()
    private let dragPanel = SetupDragPanel()
    private var clock: Timer?
    private var isRechecking = false

    init(model: SetupWizardModel) {
        self.model = model
        // No `.closable`: ⌘W and `performClose` do nothing. No `.miniaturizable` either, so
        // the one window that says why dictation is off can't be put away in the Dock.
        window = NSWindow(
            contentRect: NSRect(origin: .zero, size: Constants.wizardWindowSize),
            styleMask: [.titled, .fullSizeContentView],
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
        Publishers.MergeMany(model.capabilities.map { $0.status.map { _ in () } })
            .sink { [weak self] in
                guard let self else { return }
                self.model.apply(statuses: self.model.capabilities.map(\.currentStatus))
            }
            .store(in: &subscriptions)
        model.onPendingGrant = { [weak self] permission in
            guard let self else { return }
            if let permission {
                self.dragPanel.show(for: permission)
            } else {
                self.dragPanel.hide()
                // The grant landed: the wizard comes to the Space the user is on, often System
                // Settings', with the ring filled, so setup carries on without a hunt for it.
                if self.model.step == .permissions { self.bringForward() }
            }
        }
        // While Permissions is on screen: a recheck about once a second, so a grant made in
        // System Settings shows with no Refresh; and the clock for a permission asked for only
        // if needed.
        clock = Timer.scheduledTimer(withTimeInterval: Constants.wizardRecheckSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func close() {
        clock?.invalidate()
        clock = nil
        dragPanel.hide()
        subscriptions.removeAll()
        window.close()
    }

    private func tick() {
        guard model.step == .permissions else { return }
        model.tick()
        guard !isRechecking, !model.permissions.allGranted else { return }
        isRechecking = true
        let capabilities = model.capabilities
        Task { @MainActor in
            for capability in capabilities { await capability.recheck() }
            self.isRechecking = false
        }
    }

    // `.moveToActiveSpace` brings the window to the Space in view rather than switching Spaces.
    private func bringForward() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        let capabilities = model.capabilities
        Task { @MainActor in
            for capability in capabilities { await capability.recheck() }
        }
    }
}
