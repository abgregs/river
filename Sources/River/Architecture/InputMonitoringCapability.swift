import Combine
import CoreGraphics
import Foundation
import IOKit.hid
import os

/// Decoded event from the system-wide `CGEventTap`. `HotkeyManager` interprets
/// these against the configured activation key/mode; the capability emits raw
/// signals and stays ignorant of "activation" semantics.
enum TapEvent: Equatable, Sendable {
    case flagsChanged(keyCode: Int64, flags: CGEventFlags)
    case tapDisabled
}

@MainActor
final class InputMonitoringCapability: Capability {
    let displayName = "Input Monitoring"
    let usageSummary = "Notices your dictation shortcut in any app."
    let setupInstructions: String? =
        "Open System Settings → Privacy & Security → Input Monitoring, click +, add /Applications/River.app, and toggle it on. Then click Refresh permission status below — if it still shows Not granted, quit and relaunch River."
    // The tap is made once, when the session starts: one refused then stays off (`startTap`).
    let needsRelaunchAfterGrant = true

    private let logger = Logger(subsystem: Constants.loggingSubsystem, category: "permissions")
    private let tapLogger = Logger(subsystem: Constants.loggingSubsystem, category: "hotkey")
    private let subject: CurrentValueSubject<CapabilityStatus, Never>

    // fileprivate so the C tap callback (in this file) can deliver into them.
    fileprivate let eventSubject = PassthroughSubject<TapEvent, Never>()
    fileprivate var tap: CFMachPort?
    private var tapRunLoop: CFRunLoop?
    // Read-only for testability — so a test can hold the thread and see it end once
    // the capability is freed.
    private(set) var tapThread: Thread?

    var status: AnyPublisher<CapabilityStatus, Never> { subject.eraseToAnyPublisher() }
    var currentStatus: CapabilityStatus { subject.value }

    /// Raw decoded events from the tap. Subscribers receive on the main actor
    /// (the C callback hops via `Task { @MainActor in ... }` per the threading
    /// invariant).
    var events: AnyPublisher<TapEvent, Never> { eventSubject.eraseToAnyPublisher() }

    init() {
        subject = CurrentValueSubject(Self.readStatus())
    }

    // A capability freed with its tap still running (a test that never calls `stopTap`)
    // stops the loop here, so the tap thread ends with the capability instead of
    // outliving it. Both calls are safe from any thread; the thread is not joined.
    deinit {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let tapRunLoop { CFRunLoopStop(tapRunLoop) }
    }

    func recheck() async {
        update(Self.readStatus())
    }

    // internal for testability — drives `status` without the host's TCC read (mirrors
    // `AccessibilityCapability.setStatusForTesting`), so session tests pin whether the
    // ready microphone waits for this permission (planning 0033).
    func setStatusForTesting(_ status: CapabilityStatus) {
        update(status)
    }

    func openSystemSettings() {
        SystemSettingsPane.inputMonitoring.open()
    }

    /// Starts the system-wide CGEventTap on a dedicated `com.river.eventtap`
    /// background thread (QoS `.userInteractive`). Idempotent. If `tapCreate`
    /// fails (typically because Input Monitoring isn't granted for the running
    /// process), logs a warning and returns — the capability's own `status`
    /// already reports `.denied`/`.unknown` to onboarding, so re-surfacing the
    /// failure here would be redundant. The hotkey simply produces no events
    /// until the user grants Input Monitoring and relaunches.
    func startTap() async {
        guard tapThread == nil else { return }
        let tapLogger = self.tapLogger
        let context = TapContext(capability: self)
        let started: RunningTap? = await withCheckedContinuation { (cont: CheckedContinuation<RunningTap?, Never>) in
            var resumed = false
            let resume: (RunningTap?) -> Void = { result in
                if !resumed { resumed = true; cont.resume(returning: result) }
            }
            // The thread holds the context, never the capability, so the capability can
            // still be freed while the loop runs, and its `deinit` stops the loop.
            let thread = Thread {
                let mask: CGEventMask = 1 << CGEventType.flagsChanged.rawValue
                let userInfo = Unmanaged.passUnretained(context).toOpaque()
                guard let tap = CGEvent.tapCreate(
                    tap: .cgSessionEventTap,
                    place: .headInsertEventTap,
                    // Listen-only (least privilege): the callback only observes
                    // `.flagsChanged` and returns events unmodified, so it never
                    // needs to modify or consume input. `.listenOnly` makes that
                    // structurally impossible — the return value is ignored, and
                    // a stalled callback can't delay system-wide event delivery.
                    // See planning/0006_runtime-security-hardening.md.
                    options: .listenOnly,
                    eventsOfInterest: mask,
                    callback: handleTapCallback,
                    userInfo: userInfo
                ) else {
                    tapLogger.warning("CGEvent.tapCreate returned nil — hotkey will not fire until Input Monitoring is granted and the app relaunched.")
                    resume(nil)
                    return
                }
                guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
                    tapLogger.warning("CFMachPortCreateRunLoopSource returned nil")
                    resume(nil)
                    return
                }
                let runLoop: CFRunLoop = CFRunLoopGetCurrent()
                CFRunLoopAddSource(runLoop, source, .commonModes)
                CGEvent.tapEnable(tap: tap, enable: true)
                // Report the tap started from inside the running loop, never before it.
                // Each run of a run loop starts with its stop flag cleared, so a
                // `CFRunLoopStop` sent before `CFRunLoopRun` begins is lost: the loop then
                // runs forever and `stopTap` waits for the thread forever.
                CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) {
                    resume(RunningTap(tap: tap, runLoop: runLoop))
                }
                // Blocks the thread until CFRunLoopStop. The context lives at least as long
                // as the loop, so the callback's `userInfo` always points at a live context.
                withExtendedLifetime(context) { CFRunLoopRun() }
            }
            thread.qualityOfService = .userInteractive
            thread.name = "com.river.eventtap"
            self.tapThread = thread
            thread.start()
        }
        guard let started else {
            tapThread = nil
            return
        }
        // Set before `startTap` returns, so a `stopTap` that follows always finds them;
        // they used to arrive through a separate main-actor hop that a stop could beat.
        tap = started.tap
        tapRunLoop = started.runLoop
        tapLogger.info("CGEventTap started on com.river.eventtap")
    }

    /// Stops the tap and joins the dedicated thread. Idempotent.
    func stopTap() async {
        guard let tap, let tapRunLoop, let tapThread else { return }
        CGEvent.tapEnable(tap: tap, enable: false)
        CFRunLoopStop(tapRunLoop)
        while !tapThread.isFinished {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        self.tap = nil
        self.tapRunLoop = nil
        self.tapThread = nil
        tapLogger.info("CGEventTap stopped")
    }

    // internal for testability — feeds a synthetic event into the stream
    // synchronously on the calling (main) actor, bypassing the tap-thread hop.
    func publishForTest(_ event: TapEvent) {
        eventSubject.send(event)
    }

    // internal for testability — pure CGEvent → TapEvent decoder. `nonisolated`
    // so the C tap callback (on the dedicated background thread) can call it
    // without crossing an actor boundary.
    nonisolated static func decode(_ event: CGEvent) -> TapEvent? {
        switch event.type {
        case .flagsChanged:
            let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
            return .flagsChanged(keyCode: keyCode, flags: event.flags)
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            return .tapDisabled
        default:
            return nil
        }
    }

    private func update(_ next: CapabilityStatus) {
        guard subject.value != next else { return }
        logger.info("Input Monitoring status -> \(String(describing: next), privacy: .public)")
        subject.send(next)
    }

    /// `IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)` is the documented,
    /// non-prompting status check for Input Monitoring. It returns a true
    /// tri-state that maps 1:1 onto `CapabilityStatus`, so there is no guessing.
    private static func readStatus() -> CapabilityStatus {
        map(IOHIDCheckAccess(kIOHIDRequestTypeListenEvent))
    }

    /// `kIOHIDAccessTypeUnknown` (never determined for this code signature) stays
    /// `.unknown` rather than being lowered to `.granted` — see capabilities.md
    /// "no lying". Internal for deterministic testing (the OS call above can't be
    /// exercised in CI).
    static func map(_ access: IOHIDAccessType) -> CapabilityStatus {
        if access == kIOHIDAccessTypeGranted { return .granted }
        if access == kIOHIDAccessTypeDenied { return .denied }
        return .unknown
    }
}

// The started tap, handed from its thread to the main actor once its run loop is running.
// The main actor only calls `CGEvent.tapEnable` and `CFRunLoopStop` on these, which are
// safe from another thread; the run loop itself stays on its own thread.
private struct RunningTap: @unchecked Sendable {
    let tap: CFMachPort
    let runLoop: CFRunLoop
}

// What the tap callback reaches through `userInfo`. It holds the capability weakly, so
// an event that reaches the main actor after the capability is freed finds nil instead
// of freed memory. The callback used to recover the capability from an unretained
// pointer, valid only because the thread kept the capability alive for the whole run,
// so every test that never stopped its tap left a live tap behind it.
// `@unchecked Sendable`: the one field is set in `init` and only read after, and weak
// references load atomically.
private final class TapContext: @unchecked Sendable {
    weak var capability: InputMonitoringCapability?

    init(capability: InputMonitoringCapability) {
        self.capability = capability
    }
}

// File-level C callback: captures nothing, recovers the `TapContext` via the
// `userInfo` pointer, and hops to the main actor before touching `eventSubject`
// (threading-invariant.md). Re-enables the tap on `.tapDisabled*` so a timeout
// or user-input disablement self-heals without a manager round trip.
private func handleTapCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    if let decoded = InputMonitoringCapability.decode(event) {
        tapEventLogger.debug("Tap event received")
        // Taken here, while the loop runs and so the context is alive; the task then
        // keeps it alive until it reads the capability.
        let context = Unmanaged<TapContext>.fromOpaque(userInfo).takeUnretainedValue()
        Task { @MainActor in
            guard let capability = context.capability else { return }
            if case .tapDisabled = decoded, let tap = capability.tap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            capability.eventSubject.send(decoded)
        }
    }
    return Unmanaged.passUnretained(event)
}

// Logs each event as the tap thread receives it, before the main-actor hop. Read against
// the session's `State -> recording` line, it measures how long a press waits for the main
// actor (spec 0033, AC 8). Debug level, so it is off unless a log stream asks for it.
private let tapEventLogger = Logger(subsystem: Constants.loggingSubsystem, category: "hotkey")
