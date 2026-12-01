import AppKit
import SwiftUI

/// River's drag panel (planning 0040, The permissions step): a small panel beside System
/// Settings while it is open on a permission's list. It says to switch River on there, and
/// carries River's icon to drag onto the list where River isn't listed: macOS adds an app
/// dropped there switched on. It floats so it stays in view beside System Settings, which comes
/// in front of the wizard; it never takes focus from it; and it goes away once the permission is
/// granted, the step changes, or System Settings quits.
///
/// System Settings opens on whichever Space and display its window was last on, often not the
/// one the wizard is on. So the panel joins every Space and shows only while a System Settings
/// window is on screen in the Space in view, beside that window, checked a few times a second.
@MainActor
final class SetupDragPanel {
    private static let systemSettingsBundleID = "com.apple.systempreferences"
    private var panel: NSPanel?
    private var watch: Timer?
    private var sawSystemSettings = false

    func show(for permission: String) {
        let panel = self.panel ?? makePanel()
        panel.contentView = NSHostingView(rootView: SetupDragPanelView(permission: permission))
        sawSystemSettings = false
        watch?.invalidate()
        watch = Timer.scheduledTimer(withTimeInterval: Constants.wizardDragPanelFollowSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.follow() }
        }
        follow()
    }

    func hide() {
        watch?.invalidate()
        watch = nil
        panel?.orderOut(nil)
    }

    /// Shows the panel beside System Settings' window where that window is on screen, keeps it
    /// there as the window moves, and hides it once System Settings quits.
    private func follow() {
        guard let panel else { return }
        let running = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.systemSettingsBundleID).isEmpty
        if running { sawSystemSettings = true } else if sawSystemSettings { hide(); return }
        guard let window = Self.systemSettingsWindowFrame() else {
            // Not open yet, minimized, or on another Space: nothing to stand beside here.
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        place(panel, beside: window)
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: Constants.wizardDragPanelSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.title = "Drag River"
        self.panel = panel
        return panel
    }

    private func place(_ panel: NSPanel, beside window: CGRect) {
        let screen = NSScreen.screens.first { $0.frame.intersects(window) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        let frame = Self.frame(beside: window, size: Constants.wizardDragPanelSize, gap: Constants.wizardDragPanelGap, in: visible)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    /// Where the panel goes, in screen coordinates: to the right of System Settings' window,
    /// or to its left where the right has no room, centred on it; at the screen's lower right
    /// when there is no window or no room on either side. Always inside `visible`.
    nonisolated static func frame(beside window: CGRect?, size: CGSize, gap: Double, in visible: CGRect) -> CGRect {
        let corner = CGRect(x: visible.maxX - size.width - gap, y: visible.minY + gap, width: size.width, height: size.height)
        guard let window else { return corner }
        let y = min(max(window.midY - size.height / 2, visible.minY), visible.maxY - size.height)
        if window.maxX + gap + size.width <= visible.maxX {
            return CGRect(x: window.maxX + gap, y: y, width: size.width, height: size.height)
        }
        if window.minX - gap - size.width >= visible.minX {
            return CGRect(x: window.minX - gap - size.width, y: y, width: size.width, height: size.height)
        }
        return corner
    }

    /// System Settings' largest window on screen in the Space in view, in screen coordinates, or
    /// nil. Window bounds are readable without any permission; window titles are not, and
    /// aren't needed.
    private static func systemSettingsWindowFrame() -> CGRect? {
        let pids = Set(NSRunningApplication.runningApplications(withBundleIdentifier: systemSettingsBundleID).map(\.processIdentifier))
        guard !pids.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let frames: [CGRect] = list.compactMap { info in
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pids.contains(pid),
                  (info[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return rect
        }
        guard let largest = frames.max(by: { $0.width * $0.height < $1.width * $1.height }),
              let menuBarScreen = NSScreen.screens.first else { return nil }
        // Window bounds count down from the top of the menu bar's screen; AppKit counts up.
        return CGRect(x: largest.minX, y: menuBarScreen.frame.maxY - largest.maxY, width: largest.width, height: largest.height)
    }
}

/// The panel's content: River's icon to drag, and what to do with it.
struct SetupDragPanelView: View {
    let permission: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        VStack(spacing: 8) {
            AppIconDragSource()
                .frame(width: 56, height: 56)
                .accessibilityLabel("River: drag onto the \(permission) list in System Settings")
            Text("Switch River on in the \(permission) list")
                .font(.system(size: 12, weight: .medium))
                .multilineTextAlignment(.center)
            Text("Not in the list? Drag this icon onto it.")
                .font(.system(size: 11))
                .foregroundStyle(ink.secondary)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(ink.color)
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(width: Constants.wizardDragPanelSize.width, height: Constants.wizardDragPanelSize.height)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: Palette.windowTint)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(ink.opacity(0.16), lineWidth: 0.5))
    }
}

/// River's own icon, dragged as the app's file: what System Settings' permission lists accept,
/// as dragging an app into Applications does.
private struct AppIconDragSource: NSViewRepresentable {
    func makeNSView(context: Context) -> AppIconView {
        let view = AppIconView()
        view.image = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
        view.imageScaling = .scaleProportionallyUpOrDown
        return view
    }

    func updateNSView(_ nsView: AppIconView, context: Context) {}

    final class AppIconView: NSImageView, NSDraggingSource {
        override func mouseDown(with event: NSEvent) {
            let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
            item.setDraggingFrame(bounds, contents: image)
            beginDraggingSession(with: [item], event: event, source: self)
        }

        // Its own drag, not the panel's background move.
        override var mouseDownCanMoveWindow: Bool { false }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
            .copy
        }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
        }
    }
}
