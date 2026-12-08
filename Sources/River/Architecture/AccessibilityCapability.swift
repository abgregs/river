import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation
import os

/// Classification of the system-wide focused UI element, read before typing
/// the transcript as synthesized keystrokes (the insertion guard, planning
/// 0001). `.unknown` must fail OPEN: AX role reporting is unreliable in
/// web/Electron content, and blocking on ambiguity would regress working
/// dictation. Only a clearly non-editable role skips insertion.
enum FocusedTargetClassification: Equatable {
    case editable
    case nonEditable
    case unknown
}

/// Which element has keyboard focus, compared by identity only, never read for its content
/// (typing "As I speak", planning 0042). Two reads of the same element are equal.
struct FocusedElement: Equatable {
    let reference: AnyObject

    static func == (lhs: FocusedElement, rhs: FocusedElement) -> Bool {
        CFEqual(lhs.reference, rhs.reference)
    }
}

/// Watches focus leave one app's field, live until `stop()`: an `AXObserver` on the app's focused
/// element and focused window, and the workspace's app activation. Its handler runs once, on the
/// main thread, the first time focus moves (planning 0042).
@MainActor
final class FocusWatch {
    final class Handler {
        private var onMove: (@MainActor () -> Void)?
        init(_ onMove: @escaping @MainActor () -> Void) { self.onMove = onMove }
        @MainActor func fire() {
            let onMove = self.onMove
            self.onMove = nil
            onMove?()
        }
    }

    private var observer: AXObserver?
    private let appElement: AXUIElement?
    private var activation: NSObjectProtocol?
    let handler: Handler

    init(observer: AXObserver?, appElement: AXUIElement?, activation: NSObjectProtocol?, handler: Handler) {
        self.observer = observer
        self.appElement = appElement
        self.activation = activation
        self.handler = handler
    }

    func stop() {
        if let activation { NSWorkspace.shared.notificationCenter.removeObserver(activation) }
        activation = nil
        guard let observer else { return }
        if let appElement {
            for notification in AccessibilityCapability.focusNotifications {
                AXObserverRemoveNotification(observer, appElement, notification as CFString)
            }
        }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        self.observer = nil
    }
}

enum AccessibilityCapabilityError: Error, LocalizedError {
    case notGranted

    var errorDescription: String? {
        switch self {
        case .notGranted:
            return "Accessibility permission is not granted; synthesized paste cannot be delivered."
        }
    }
}

@MainActor
final class AccessibilityCapability: Capability {
    let displayName = "Accessibility"
    // Both uses, in Settings and in setup: on macOS 27 this grant is also what lets River hear
    // the shortcut, and the user is told so before granting it (planning 0040, consent).
    let usageSummary = "Types the text at your cursor, and hears your dictation shortcut in any app."
    // A running River is trusted within seconds of the grant, with no reopen (the permission
    // probe, macOS 27.2.1, planning 0040).
    let needsRelaunchAfterGrant = false

    private let logger = Logger(subsystem: Constants.loggingSubsystem, category: "permissions")
    private let insertLogger = Logger(subsystem: Constants.loggingSubsystem, category: "insert")
    private let subject: CurrentValueSubject<CapabilityStatus, Never>

    // internal for testability — when true, `postKeyEvent` short-circuits the
    // real `CGEvent.post`. Mirrors
    // `MicrophoneCapability.skipEngineForTesting`: the test runner often has
    // Accessibility granted (or in CI doesn't, but the trustedness check leaks
    // into the test process either way), so without this the production paste
    // would fire on whatever app was focused at test time.
    var skipPostForTesting = false

    // internal for testability — incremented every time `postKeyEvent` would
    // have posted but `skipPostForTesting` was set. Lets manager tests assert
    // the capability was asked to post the expected number of events without
    // the real `CGEvent.post` firing into the running session.
    private(set) var postedEventCountForTesting = 0

    // internal for testability — the text each key-down would have typed, in order,
    // when `skipPostForTesting` is set. Lets tests compare what insertion typed with
    // the transcript itself, not just how many events it took.
    private(set) var postedKeyDownTextForTesting: [String] = []

    // internal for testability — drives `status` synchronously without going
    // through `recheck()` (which reads the host TCC state and is non-
    // deterministic across runners). Used to lock the gate in `postKeyEvent`
    // open or closed for a single test. Mirrors `MicrophoneCapability`'s
    // `publishForTest` shape: a single named seam, marked clearly.
    func setStatusForTesting(_ status: CapabilityStatus) {
        subject.send(status)
    }

    // internal for testability — replaces the `AXIsProcessTrusted()` read in
    // `recheck()` so tests can pin what the OS reports. `nil` in production.
    var trustReadForTesting: (() -> Bool)?

    // internal for testability — pins the focused-target classification so
    // manager tests never reach the real AX read (which would classify
    // whatever the test runner's host happens to have focused at test time).
    // Mirrors `skipPostForTesting`.
    var focusedTargetForTesting: FocusedTargetClassification?

    // internal for testability — replaces the real focused-element read in
    // `classifyFocusedTarget()` so tests can pin what the OS reports, including
    // an AX error such as a messaging timeout. `nil` in production. Mirrors
    // `trustReadForTesting`.
    var focusedElementReadForTesting: (() -> (role: String?, subrole: String?, error: AXError?))?

    // internal for testability — replaces the focused element's identity read in
    // `focusedElement()`, so a test moves focus without touching the host's. Read only when
    // `skipPostForTesting` is set; nil there means unreadable.
    var focusedElementForTesting: FocusedElement?

    // internal for testability — the focus watches started under `skipPostForTesting`, which
    // register no `AXObserver`; `moveFocusForTesting()` fires them as a real move would.
    private var focusWatchesForTesting: [FocusWatch] = []

    func moveFocusForTesting() {
        let watches = focusWatchesForTesting
        focusWatchesForTesting = []
        watches.forEach { $0.handler.fire() }
    }

    var status: AnyPublisher<CapabilityStatus, Never> { subject.eraseToAnyPublisher() }
    var currentStatus: CapabilityStatus { subject.value }

    init() {
        subject = CurrentValueSubject(Self.readStatus())
    }

    // Status is the OS trust read alone. An earlier revision also posted a
    // synthesized Shift and read the modifier state back to detect a bundle
    // that TCC trusts but never delivers events for (anti-pattern #3). That
    // read-back raced the asynchronous post and failed most launches, turning
    // an accurate `.granted` into a false `.denied` (planning 0012). The
    // misidentified-bundle case is prevented at build time instead: `make
    // verify` and the release workflow assert the signed bundle identifier.
    func recheck() async {
        let isTrusted = trustReadForTesting?() ?? AXIsProcessTrusted()
        update(Self.map(isTrusted: isTrusted))
    }

    // Grant only opens the list (the default `requestGrant()`), with no call to macOS's own
    // request: that request shows a dialog River can't close, left behind on the wizard's Space
    // while the user grants on System Settings' (maintainer's device run, 2026-11-29). The
    // setup wizard's panel covers both lists: a drag adds River switched on, or turns on the
    // River already listed (planning 0040, The permissions step).
    func openSystemSettings() {
        SystemSettingsPane.accessibility.open()
    }

    /// Post a synthesized `CGEvent`. This is the **only** `CGEvent.post` call
    /// site in the project (AGENTS.md rule #3). Throws if
    /// status is not `.granted`. Production calls deliver to
    /// `.cghidEventTap` so the event traverses the full input pipeline and
    /// target apps see it as a real keystroke.
    func postKeyEvent(_ event: CGEvent) throws {
        guard subject.value == .granted else {
            throw AccessibilityCapabilityError.notGranted
        }
        if skipPostForTesting {
            postedEventCountForTesting += 1
            if event.type == .keyDown { postedKeyDownTextForTesting.append(Self.unicodeString(of: event)) }
            return
        }
        event.post(tap: .cghidEventTap)
    }

    /// Read-only focused-element role check for the paste guard (planning
    /// 0001). Reads the system-wide focused UI element's role/subrole and
    /// classifies it against the editable-role tables. This is read-only AX —
    /// it only gates whether keystroke injection runs and never becomes the
    /// insertion mechanism (the "No AX-API path" decision in river-pipeline.md
    /// rejected AX *writes*).
    func classifyFocusedTarget() -> FocusedTargetClassification {
        if let focusedTargetForTesting { return focusedTargetForTesting }
        // Without trust the AX read fails anyway (kAXErrorAPIDisabled) — fail
        // open and let `postKeyEvent` surface `.notGranted` as today.
        guard currentStatus == .granted else { return .unknown }
        // Under the test flag, never touch the real AX read — the host's
        // live focus would leak into the classification.
        if skipPostForTesting { return .unknown }
        let (role, subrole, error) = focusedElementReadForTesting?() ?? readFocusedElementRole()
        let classification = Self.classifyFocusedTarget(role: role, subrole: subrole)
        switch classification {
        case .unknown:
            // `error` is the AX error that stopped the read, if any:
            // kAXErrorCannotComplete (-25204) is a timeout from an app that
            // did not answer in time.
            insertLogger.info("Paste guard: focused-element role unknown (role=\(role ?? "nil", privacy: .public), subrole=\(subrole ?? "nil", privacy: .public), axError=\(error.map { String($0.rawValue) } ?? "none", privacy: .public)) — failing open.")
        case .nonEditable:
            insertLogger.info("Paste guard: focused element is not editable (role=\(role ?? "nil", privacy: .public)) — skipping paste.")
        case .editable:
            break
        }
        return classification
    }

    /// The element with keyboard focus now, for typing "As I speak" to notice focus moving
    /// (planning 0042). Read-only, compared by identity; nil when it can't be read, which the
    /// caller treats as unchanged (fail open, like the insertion guard).
    func focusedElement() -> FocusedElement? {
        if skipPostForTesting { return focusedElementForTesting }
        guard currentStatus == .granted else { return nil }
        let systemWide = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(systemWide, Constants.focusedElementReadTimeoutSeconds)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        return FocusedElement(reference: focused)
    }

    // What a focus watch listens for: a new element or a new window in the watched app.
    nonisolated static let focusNotifications = [kAXFocusedUIElementChangedNotification, kAXFocusedWindowChangedNotification]

    /// Calls `onMove` once, on the main thread, when another app comes to the front or the
    /// focused element or window of `app` changes (planning 0042). An app that refuses an
    /// observer is watched for app switches only; the caller's read before each delivery still
    /// applies. Stop it with `FocusWatch.stop()`.
    func watchFocus(of app: pid_t, onMove: @escaping @MainActor () -> Void) -> FocusWatch {
        let handler = FocusWatch.Handler(onMove)
        if skipPostForTesting {
            let watch = FocusWatch(observer: nil, appElement: nil, activation: nil, handler: handler)
            focusWatchesForTesting.append(watch)
            return watch
        }
        let activation = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.processIdentifier
            guard pid != app else { return }
            MainActor.assumeIsolated { handler.fire() }
        }
        let (observer, appElement) = makeFocusObserver(of: app, handler: handler)
        return FocusWatch(observer: observer, appElement: appElement, activation: activation, handler: handler)
    }

    // The `AXObserver` half of a focus watch, added to the main run loop; nil without a grant or
    // when the app refuses it.
    private func makeFocusObserver(of app: pid_t, handler: FocusWatch.Handler) -> (AXObserver?, AXUIElement?) {
        guard currentStatus == .granted else { return (nil, nil) }
        var created: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            let handler = Unmanaged<FocusWatch.Handler>.fromOpaque(refcon).takeUnretainedValue()
            // The observer's source is on the main run loop, so this is the main thread.
            MainActor.assumeIsolated { handler.fire() }
        }
        guard AXObserverCreate(app, callback, &created) == .success, let observer = created else {
            insertLogger.info("Focus watch: no observer for the app; watching by app switches and reads only")
            return (nil, nil)
        }
        let appElement = AXUIElementCreateApplication(app)
        // The watch holds the handler for as long as the observer can call it.
        let refcon = Unmanaged.passUnretained(handler).toOpaque()
        var added = 0
        for notification in Self.focusNotifications
        where AXObserverAddNotification(observer, appElement, notification as CFString, refcon) == .success {
            added += 1
        }
        guard added > 0 else {
            insertLogger.info("Focus watch: the app sends no focus notifications; watching by app switches and reads only")
            return (nil, nil)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        return (observer, appElement)
    }

    /// Pure editable-role table for the paste guard. Allowlisted roles →
    /// `.editable`; clearly-non-text roles → `.nonEditable`; anything else
    /// (nil, app-custom, under-reported web content) → `.unknown`, which the
    /// caller treats as fail-open. `subrole` is accepted for future tuning but
    /// unused today: the search/secure-field subroles live under `AXTextField`,
    /// which the role allowlist already admits.
    /// internal for testability (the AX read leaf can't be exercised in CI).
    static func classifyFocusedTarget(role: String?, subrole: String?) -> FocusedTargetClassification {
        guard let role else { return .unknown }
        if editableRoles.contains(role) { return .editable }
        if nonEditableRoles.contains(role) { return .nonEditable }
        return .unknown
    }

    // Role strings are the stable AX constants (kAXTextFieldRole etc.); plain
    // literals keep the two tables uniform since several entries (AXWebArea,
    // AXSearchField, AXLink) have no kAX* constant in the HIServices headers.
    private static let editableRoles: Set<String> = [
        "AXTextField",      // includes search/secure fields by subrole
        "AXTextArea",
        "AXComboBox",
        "AXSearchField",    // normally a subrole; admitted as a role defensively
        "AXWebArea"         // web/Electron contenteditable under-reports — treat as editable
    ]

    // Deliberately conservative: only roles that can never accept a paste.
    // AXGroup and anything app-custom stay off this list (fail open instead).
    private static let nonEditableRoles: Set<String> = [
        "AXButton",
        "AXCheckBox",
        "AXRadioButton",
        "AXPopUpButton",
        "AXMenuButton",
        "AXMenuItem",
        "AXLink",
        "AXImage",
        "AXStaticText",
        "AXRow",
        "AXCell",
        "AXTable",
        "AXOutline",
        "AXList",
        "AXSlider",
        "AXDisclosureTriangle"
    ]

    // The OS-call leaf of the paste guard (untestable in CI — reading another
    // app's focused element requires a real Accessibility grant). Any AX error
    // collapses to nil so classification falls through to `.unknown`; the
    // focused-element read's error is returned for the log.
    private func readFocusedElementRole() -> (role: String?, subrole: String?, error: AXError?) {
        let systemWide = AXUIElementCreateSystemWide()
        // On the system-wide element the timeout is this process's global
        // default (AXUIElement.h), so it also bounds the role and subrole
        // reads on the returned element. A timeout returns
        // kAXErrorCannotComplete.
        AXUIElementSetMessagingTimeout(systemWide, Constants.focusedElementReadTimeoutSeconds)
        var focused: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            systemWide, kAXFocusedUIElementAttribute as CFString, &focused
        )
        guard result == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return (nil, nil, result == .success ? nil : result)
        }
        // Safe: the CFGetTypeID guard above proves the CF type; `as!` on a CF
        // ref is a bitcast, so the type-id check is the real validation.
        let element = focused as! AXUIElement
        return (
            copyStringAttribute(kAXRoleAttribute, of: element),
            copyStringAttribute(kAXSubroleAttribute, of: element),
            nil
        )
    }

    private func copyStringAttribute(_ attribute: String, of element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private func update(_ next: CapabilityStatus) {
        guard subject.value != next else { return }
        logger.info("Accessibility status -> \(String(describing: next), privacy: .public)")
        subject.send(next)
    }

    private static func readStatus() -> CapabilityStatus {
        map(isTrusted: AXIsProcessTrusted())
    }

    /// `AXIsProcessTrusted()` reports whether *this running process* is trusted,
    /// so a stale grant for a previous build reads as `.denied` honestly — there
    /// is no false `.granted` from a stale cdhash. A bundle signed without its
    /// identifier is caught at build time by `make verify`, not at runtime.
    /// internal for testability (the OS call above can't be exercised in CI).
    static func map(isTrusted: Bool) -> CapabilityStatus {
        isTrusted ? .granted : .denied
    }

    // The string a Unicode key event carries (`keyboardSetUnicodeString`).
    private static func unicodeString(of event: CGEvent) -> String {
        var length = 0
        event.keyboardGetUnicodeString(maxStringLength: 0, actualStringLength: &length, unicodeString: nil)
        var units = [UniChar](repeating: 0, count: length)
        event.keyboardGetUnicodeString(maxStringLength: length, actualStringLength: &length, unicodeString: &units)
        return String(utf16CodeUnits: units, count: length)
    }
}
