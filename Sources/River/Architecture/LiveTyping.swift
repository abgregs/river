import Foundation
import os

/// One dictation's typing "As I speak" (planning 0042): types the stream's confirmed text at the
/// cursor while the user speaks, into the text field focused at the press, and ends the
/// dictation when focus moves. Owned by `RiverSession` for one recording.
///
/// Focus moving is noticed three ways, read-only: the capability's focus watch (an `AXObserver` on
/// the app's focused element and window, and the workspace's app activation), and the focused
/// element compared with the press's before each delivery, for apps that send no notifications. Once focus has moved, nothing more
/// is typed: the rest is held for Paste last.
@MainActor
final class LiveTyping {
    private let insertion: TextInsertionManager
    private let accessibility: AccessibilityCapability
    private let logger = Logger(subsystem: Constants.loggingSubsystem, category: "insert")
    /// The app dictated into: the one in front at the press.
    let app: pid_t?
    private let element: FocusedElement?
    private var onMove: (() -> Void)?
    private var watch: FocusWatch?
    // The deliveries, one after another in the order the text came.
    private var pending: Task<Void, Never>?
    private var isStopped = false
    private var heldText = ""

    /// Whether focus left the field or the app since the press.
    private(set) var hasMoved = false
    /// The delivery's failure, other than a held text, such as a lost grant; nothing is typed after it.
    private(set) var failure: Error?

    /// `onMove` is called once, when focus first moves.
    init(insertion: TextInsertionManager, accessibility: AccessibilityCapability, onMove: @escaping () -> Void) {
        self.insertion = insertion
        self.accessibility = accessibility
        self.onMove = onMove
        app = insertion.appInFront()
        element = accessibility.focusedElement()
        if let app {
            watch = accessibility.watchFocus(of: app) { [weak self] in self?.moved("focus moved") }
        }
    }

    /// Types `text` after everything already given, unless focus has moved, which holds it.
    func type(_ text: String) {
        let previous = pending
        pending = Task { @MainActor [weak self] in
            await previous?.value
            await self?.deliver(text)
        }
    }

    /// Waits for every delivery, stops watching, and returns the text not typed: empty when all
    /// of it was.
    func finish() async -> String {
        await pending?.value
        stopWatching()
        return heldText.trimmingCharacters(in: .whitespaces)
    }

    /// Cancel: words already typed stay, and nothing more is typed or held.
    func stop() {
        isStopped = true
        stopWatching()
    }

    /// Focus moved, as the session's own watch sees it; internal so a test can move it.
    func moved(_ reason: String) {
        guard !hasMoved, !isStopped else { return }
        hasMoved = true
        logger.info("As I speak: \(reason, privacy: .public); ending the dictation")
        stopWatching()
        let onMove = self.onMove
        self.onMove = nil
        onMove?()
    }

    private func deliver(_ text: String) async {
        guard !isStopped else { return }
        guard !hasMoved, failure == nil else { return hold(text) }
        // For apps that send no focus notifications. An element that can't be read is the same.
        if let element, let now = accessibility.focusedElement(), now != element {
            moved("another element has focus")
            return hold(text)
        }
        do {
            let delivery = try await insertion.deliver(text, to: app, while: { [weak self] in
                guard let self else { return false }
                return !self.hasMoved && !self.isStopped
            })
            if delivery == .held, !isStopped {
                // The app left the front or focus moved while typing: the whole text is held,
                // so Paste last may repeat a few characters of it.
                hold(text)
                moved("the app dictated into left the front")
            }
        } catch TextInsertionError.noEditableTarget {
            hold(text)
            moved("focus is no longer in a text field")
        } catch {
            failure = error
            hold(text)
        }
    }

    private func hold(_ text: String) {
        guard !isStopped else { return }
        heldText += text
    }

    private func stopWatching() {
        watch?.stop()
        watch = nil
    }
}
