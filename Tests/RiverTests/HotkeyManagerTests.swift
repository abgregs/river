import Carbon.HIToolbox
import Combine
import CoreGraphics
import Foundation
import Testing
@testable import River

@Suite("HotkeyManager Hold mode")
struct HotkeyManagerHoldTests {
    // The manager interprets the raw TapEvent stream into semantic activate /
    // deactivate. Tests drive it via `handle(_:)` (and via the Combine chain
    // when verifying wiring) — never through a real CGEventTap, which would
    // require an Input Monitoring grant for the test process.

    @MainActor
    @Test("watched key: alternating flagsChanged events fire activate then deactivate")
    func watchedKeyTogglesAndFires() {
        let cap = InputMonitoringCapability()
        let manager = HotkeyManager(
            inputMonitoring: cap, hotKeys: HotKeyRegistry(calls: .inert), initialShortcut: .modifier(keyCode: 62),
            initialMode: .hold
        )
        var activates = 0
        var deactivates = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))
        #expect(activates == 1)
        #expect(deactivates == 0)

        manager.handle(.flagsChanged(keyCode: 62, flags: []))
        #expect(activates == 1)
        #expect(deactivates == 1)

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))
        #expect(activates == 2)
    }

    @MainActor
    @Test("non-watched keycode is ignored — no callbacks, no latch change")
    func nonWatchedKeyIgnored() {
        // Left/right modifier variants share a flag mask; disambiguation is by
        // keycode. A Left Control event must NOT trigger when Right Control is
        // the watched key.
        let cap = InputMonitoringCapability()
        let manager = HotkeyManager(
            inputMonitoring: cap, hotKeys: HotKeyRegistry(calls: .inert), initialShortcut: .modifier(keyCode: 62),
            initialMode: .hold
        )
        var activates = 0
        var deactivates = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }

        manager.handle(.flagsChanged(keyCode: 59, flags: .maskControl))  // Left Control
        manager.handle(.flagsChanged(keyCode: 59, flags: []))
        #expect(activates == 0)
        #expect(deactivates == 0)
    }

    @MainActor
    @Test("the watched key's own bit says it lifted, though the other side still holds its family flag")
    func sideBitEndsHold() {
        // Right ⌃ released while Left ⌃ is held keeps ⌃'s flag set; only the device bit
        // (0x2000 right, 0x1 left) says the watched key is up, so the Hold recording stops.
        let manager = HotkeyManager(
            inputMonitoring: InputMonitoringCapability(), hotKeys: HotKeyRegistry(calls: .inert),
            initialShortcut: .modifier(keyCode: 62), initialMode: .hold
        )
        var deactivates = 0
        manager.onDeactivate = { deactivates += 1 }
        let control = CGEventFlags.maskControl.rawValue
        manager.handle(.flagsChanged(keyCode: 59, flags: CGEventFlags(rawValue: control | 0x1)))
        manager.handle(.flagsChanged(keyCode: 62, flags: CGEventFlags(rawValue: control | 0x2001)))
        manager.handle(.flagsChanged(keyCode: 62, flags: CGEventFlags(rawValue: control | 0x1)))
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("an event that repeats the key's state is no second press")
    func repeatedStateIsNoEdge() {
        // A latch that flipped on every event would read a repeated down as the release, and
        // stay inverted from then on.
        let manager = HotkeyManager(
            inputMonitoring: InputMonitoringCapability(), hotKeys: HotKeyRegistry(calls: .inert),
            initialShortcut: .modifier(keyCode: 62), initialMode: .hold
        )
        var activates = 0
        var deactivates = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }
        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))
        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))
        #expect(activates == 1)
        #expect(deactivates == 0)
        manager.handle(.flagsChanged(keyCode: 62, flags: []))
        #expect(deactivates == 1)
    }

    @MainActor
    @Test(".tapDisabled is a no-op for the manager (capability self-heals)")
    func tapDisabledIsNoOp() {
        let cap = InputMonitoringCapability()
        let manager = HotkeyManager(
            inputMonitoring: cap, hotKeys: HotKeyRegistry(calls: .inert), initialShortcut: .modifier(keyCode: 62),
            initialMode: .hold
        )
        var activates = 0
        var deactivates = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }

        manager.handle(.tapDisabled)
        #expect(activates == 0)
        #expect(deactivates == 0)
    }

    @MainActor
    @Test("setShortcut resets the press latch")
    func setShortcutResetsLatch() {
        // If the user reconfigures mid-press, the stale "key still down" state
        // must not survive — otherwise the next event for the new key fires a
        // phantom deactivate (anti-pattern #7 in spirit: don't leak cycle state
        // across reconfiguration).
        let cap = InputMonitoringCapability()
        let manager = HotkeyManager(
            inputMonitoring: cap, hotKeys: HotKeyRegistry(calls: .inert), initialShortcut: .modifier(keyCode: 62),
            initialMode: .hold
        )
        var activates = 0
        var deactivates = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))  // press old key
        #expect(activates == 1)

        manager.setShortcut(.modifier(keyCode: 59))  // switch to Left Control mid-press

        manager.handle(.flagsChanged(keyCode: 59, flags: .maskControl))  // new press
        #expect(activates == 2)
        #expect(deactivates == 0)  // latch was reset; this is a press, not a release

        manager.handle(.flagsChanged(keyCode: 59, flags: []))             // new release
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("bindEventStream wires capability events to handle (via Combine)")
    func bindEventStreamWiresChain() {
        // End-to-end through the publisher chain without a real tap: the
        // capability's `publishForTest` sends synchronously on the main actor,
        // the manager's sink receives synchronously, and the activate fires.
        let cap = InputMonitoringCapability()
        let manager = HotkeyManager(
            inputMonitoring: cap, hotKeys: HotKeyRegistry(calls: .inert), initialShortcut: .modifier(keyCode: 62),
            initialMode: .hold
        )
        manager.bindEventStream()
        var activates = 0
        manager.onActivate = { activates += 1 }

        cap.publishForTest(.flagsChanged(keyCode: 62, flags: .maskControl))
        #expect(activates == 1)
    }
}

@Suite("HotkeyManager cancel gesture")
struct HotkeyManagerCancelTests {
    // The cancel modifier (planning 0017) is interpreted off the same watched
    // `.flagsChanged` stream — no mask widening, no keyDown observation, so the
    // 0006 least-privilege posture is untouched. It fires on the press edge and is
    // independent of activation mode.

    @MainActor
    @Test("cancel key press fires onCancel once, on the down edge")
    func cancelKeyFiresOnPress() {
        let manager = makeManager(mode: .hold, cancelKeyCode: 63)
        var cancels = 0
        manager.onCancel = { cancels += 1 }

        manager.handle(.flagsChanged(keyCode: 63, flags: .maskSecondaryFn))  // press
        #expect(cancels == 1)
        manager.handle(.flagsChanged(keyCode: 63, flags: []))                // release: no re-fire
        #expect(cancels == 1)
        manager.handle(.flagsChanged(keyCode: 63, flags: .maskSecondaryFn))  // second press
        #expect(cancels == 2)
    }

    @MainActor
    @Test("the cancel key does not disturb activation callbacks")
    func cancelKeyDoesNotActivate() {
        let manager = makeManager(mode: .hold, cancelKeyCode: 63)
        var activates = 0
        var deactivates = 0
        var cancels = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }
        manager.onCancel = { cancels += 1 }

        manager.handle(.flagsChanged(keyCode: 63, flags: .maskSecondaryFn))  // cancel press
        manager.handle(.flagsChanged(keyCode: 63, flags: []))                // cancel release
        #expect(cancels == 1)
        #expect(activates == 0)   // activation latch untouched
        #expect(deactivates == 0)

        // The watched key still starts a recording normally afterward.
        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))
        #expect(activates == 1)
    }

    @MainActor
    @Test("Hold: cancelling mid-hold leaves the press latch intact")
    func holdCancelPreservesPressLatch() {
        // Planning 0017. Hold tracks the PHYSICAL key: during a cancel the activation
        // key is still held down, so the eventual release must read as a release. If
        // the cancel path ever cleared `isKeyDown`, that release would toggle the
        // latch to "down" and fire a PHANTOM ACTIVATE — starting a recording as the
        // user lifts off the key. This test fails the moment that happens.
        let manager = makeManager(mode: .hold, cancelKeyCode: 63)
        var activates = 0
        var deactivates = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))       // hold down → start
        #expect(activates == 1)

        manager.handle(.flagsChanged(keyCode: 63, flags: .maskSecondaryFn))   // fn while still held

        manager.handle(.flagsChanged(keyCode: 62, flags: []))                 // release the held key
        #expect(deactivates == 1)   // a genuine release edge...
        #expect(activates == 1)     // ...not a phantom press

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))       // next press
        #expect(activates == 2)     // starts normally — no swallowed keypress
    }

    @MainActor
    @Test("cancel works identically in a tap mode")
    func cancelWorksInTapMode() {
        let manager = makeManager(mode: .singleTap, cancelKeyCode: 63)
        var cancels = 0
        manager.onCancel = { cancels += 1 }

        manager.handle(.flagsChanged(keyCode: 63, flags: .maskSecondaryFn))
        #expect(cancels == 1)
    }

    @MainActor
    private func makeManager(mode: ActivationMode, cancelKeyCode: Int) -> HotkeyManager {
        HotkeyManager(
            inputMonitoring: InputMonitoringCapability(),
            hotKeys: HotKeyRegistry(calls: .inert),
            initialShortcut: .modifier(keyCode: 62),
            initialMode: mode,
            cancelKeyCode: cancelKeyCode
        )
    }
}

@Suite("HotkeyManager tap modes")
struct HotkeyManagerTapTests {
    // Tap modes act only on the completing (key-up) edge of a tap and route
    // start/stop through the embedded TapStateMachine. Double-tap timing itself is
    // covered in TapStateMachineTests; here two *immediate* taps are well within
    // the 400 ms window, so they always pair under the real clock. `wireSession`
    // stands in for RiverSession: it reports a recording between an accepted start
    // and the next stop.

    @MainActor
    @Test("single tap: a completed tap starts, the next stops")
    func singleTapToggles() {
        let manager = makeManager(mode: .singleTap)
        var activates = 0
        var deactivates = 0
        wireSession(manager, onActivate: { activates += 1 }, onDeactivate: { deactivates += 1 })

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))  // key-down
        #expect(activates == 0)  // a press alone does nothing in tap modes
        manager.handle(.flagsChanged(keyCode: 62, flags: []))            // key-up → tap → start
        #expect(activates == 1)

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))
        manager.handle(.flagsChanged(keyCode: 62, flags: []))            // tap → stop
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("holding the key in a tap mode is a single tap (fires on release only)")
    func holdIsOneTap() {
        let manager = makeManager(mode: .singleTap)
        var activates = 0
        manager.onActivate = { activates += 1 }

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))  // press and "hold"
        #expect(activates == 0)
        manager.handle(.flagsChanged(keyCode: 62, flags: []))            // release completes the one tap
        #expect(activates == 1)
    }

    @MainActor
    @Test("double tap: two quick taps start, one tap stops")
    func doubleTapStartsAndStops() {
        let manager = makeManager(mode: .doubleTap)
        var activates = 0
        var deactivates = 0
        wireSession(manager, onActivate: { activates += 1 }, onDeactivate: { deactivates += 1 })

        tap(manager)
        #expect(activates == 0)  // first tap: awaiting the second
        tap(manager)
        #expect(activates == 1)  // second tap within the window → start

        tap(manager)
        #expect(deactivates == 1)  // a single tap stops
    }

    @MainActor
    @Test("a live key change preserves the recording: the new key stops it, the old key is ignored")
    func liveKeyChangePreservesRecording() {
        // This is the load-bearing behavior for live-apply (river-session.md):
        // switching the key mid-recording is a refilter and the session still
        // reports the recording, so the new key stops it while the old key falls
        // silent.
        let manager = makeManager(mode: .singleTap)
        var deactivates = 0
        wireSession(manager, onActivate: {}, onDeactivate: { deactivates += 1 })

        tap(manager)                          // start recording on key 62
        manager.setShortcut(.modifier(keyCode: 59))      // live key change to Left Control

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))  // old key…
        manager.handle(.flagsChanged(keyCode: 62, flags: []))            // …now ignored
        #expect(deactivates == 0)

        manager.handle(.flagsChanged(keyCode: 59, flags: .maskControl))  // new key…
        manager.handle(.flagsChanged(keyCode: 59, flags: []))            // …stops the recording
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("switching from Hold to a tap mode resets the press latch")
    func modeSwitchResetsLatch() {
        let manager = makeManager(mode: .hold)
        var activates = 0
        manager.onActivate = { activates += 1 }

        manager.handle(.flagsChanged(keyCode: 62, flags: .maskControl))  // Hold: down → activate
        #expect(activates == 1)
        manager.setActivationMode(.singleTap)  // switch mid-press; latch must reset

        tap(manager)  // a clean tap on the new mode starts a recording
        #expect(activates == 2)
    }

    @MainActor
    @Test("single tap: after a refused start the next tap starts, it is not eaten as a stop")
    func singleTapAfterRefusedStartStarts() {
        // The session refuses a start while a permission is denied, or a dictation is
        // still transcribing or waiting for the model, and stays where it is. The next
        // tap must be another start. The tap machine once kept its own "recording" flag
        // and read that tap as a stop the session ignored, costing a keypress.
        let manager = makeManager(mode: .singleTap)
        var activates = 0
        var deactivates = 0
        wireSession(manager, accepts: false, onActivate: { activates += 1 }, onDeactivate: { deactivates += 1 })

        tap(manager)                 // start, refused
        tap(manager)                 // must START again, not stop
        #expect(activates == 2)
        #expect(deactivates == 0)
    }

    @MainActor
    @Test("double tap: after a refused start two quick taps start again")
    func doubleTapAfterRefusedStartStarts() {
        let manager = makeManager(mode: .doubleTap)
        var activates = 0
        var deactivates = 0
        wireSession(manager, accepts: false, onActivate: { activates += 1 }, onDeactivate: { deactivates += 1 })

        tap(manager)
        tap(manager)                 // two quick taps → start, refused
        tap(manager)
        tap(manager)                 // two quick taps → start again
        #expect(activates == 2)
        #expect(deactivates == 0)
    }

    // Stands in for RiverSession: `accepts` decides whether a start begins a
    // recording, and `isRecording` reports it until the next stop.
    @MainActor
    private func wireSession(
        _ manager: HotkeyManager,
        accepts: Bool = true,
        onActivate: @escaping () -> Void,
        onDeactivate: @escaping () -> Void
    ) {
        var recording = false
        manager.isRecording = { recording }
        manager.onActivate = {
            onActivate()
            if accepts { recording = true }
        }
        manager.onDeactivate = {
            onDeactivate()
            recording = false
        }
    }

    @MainActor
    private func makeManager(mode: ActivationMode) -> HotkeyManager {
        HotkeyManager(
            inputMonitoring: InputMonitoringCapability(),
            hotKeys: HotKeyRegistry(calls: .inert),
            initialShortcut: .modifier(keyCode: 62),
            initialMode: mode
        )
    }

    @MainActor
    private func tap(_ manager: HotkeyManager, keyCode: Int64 = 62) {
        manager.handle(.flagsChanged(keyCode: keyCode, flags: .maskControl))
        manager.handle(.flagsChanged(keyCode: keyCode, flags: []))
    }
}

@Suite("HotkeyManager combination")
struct HotkeyManagerCombinationTests {
    // A combination arrives as hot key presses and releases from `HotKeyRegistry`,
    // driven here through `publishForTest`; the inert calls register nothing real.
    // ⌃⌥Space: keycode 49 with Control and Option.
    private let combination = Shortcut.combination(keyCode: 49, modifiers: [.control, .option])
    private let heldFlags: CGEventFlags = [.maskControl, .maskAlternate]

    @MainActor
    @Test("Hold: the key's release stops, and a modifier lifting afterwards does nothing")
    func holdStopsOnKeyReleaseFirst() {
        // Releasing the key before the modifiers is the usual order. The stop must
        // fire once: a second deactivate would end the next recording early.
        let (manager, hotKeys) = makeManager(mode: .hold)
        var activates = 0
        var deactivates = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }

        hotKeys.publishForTest(.pressed(.dictation))
        #expect(activates == 1)
        hotKeys.publishForTest(.released(.dictation))
        #expect(deactivates == 1)
        manager.handle(.flagsChanged(keyCode: 58, flags: .maskControl))   // ⌥ lifts
        manager.handle(.flagsChanged(keyCode: 59, flags: []))             // ⌃ lifts
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("Hold: a modifier lifting stops at once, and the key's later release does nothing")
    func holdStopsOnModifierLiftFirst() {
        // Letting go of ⌥ while still holding Space means the shortcut is no longer
        // held, so dictation stops then, not when Space comes up.
        let (manager, hotKeys) = makeManager(mode: .hold)
        var deactivates = 0
        manager.onDeactivate = { deactivates += 1 }

        hotKeys.publishForTest(.pressed(.dictation))
        manager.handle(.flagsChanged(keyCode: 58, flags: .maskControl))   // ⌥ lifts, ⌃ held
        #expect(deactivates == 1)
        hotKeys.publishForTest(.released(.dictation))
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("Hold: pressing another modifier during the hold does not stop it")
    func holdIgnoresAddedModifier() {
        // Only a modifier of the combination lifting ends the hold; adding Shift
        // still leaves ⌃⌥ held.
        let (manager, hotKeys) = makeManager(mode: .hold)
        var deactivates = 0
        manager.onDeactivate = { deactivates += 1 }

        hotKeys.publishForTest(.pressed(.dictation))
        manager.handle(.flagsChanged(keyCode: 56, flags: heldFlags.union(.maskShift)))
        #expect(deactivates == 0)
    }

    @MainActor
    @Test("single tap: the press does nothing; each release is a tap")
    func singleTapActsOnRelease() {
        // Acting on the release keeps a held combination one tap, as a held lone
        // modifier is, and keeps the press from racing its own release.
        let (manager, hotKeys) = makeManager(mode: .singleTap)
        var activates = 0
        var deactivates = 0
        var recording = false
        manager.isRecording = { recording }
        manager.onActivate = { activates += 1; recording = true }
        manager.onDeactivate = { deactivates += 1; recording = false }

        hotKeys.publishForTest(.pressed(.dictation))
        #expect(activates == 0)
        hotKeys.publishForTest(.released(.dictation))
        #expect(activates == 1)
        hotKeys.publishForTest(.pressed(.dictation))
        hotKeys.publishForTest(.released(.dictation))
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("double tap: two quick releases start")
    func doubleTapActsOnTwoReleases() {
        let (manager, hotKeys) = makeManager(mode: .doubleTap)
        var activates = 0
        manager.onActivate = { activates += 1 }

        hotKeys.publishForTest(.pressed(.dictation))
        hotKeys.publishForTest(.released(.dictation))
        #expect(activates == 0)
        hotKeys.publishForTest(.pressed(.dictation))
        hotKeys.publishForTest(.released(.dictation))
        #expect(activates == 1)
    }

    @MainActor
    @Test("with a combination set, the old lone modifier no longer activates")
    func loneModifierIgnoredForCombination() {
        // The tap still delivers every modifier edge; only the combination may start
        // dictation, or Right Option would keep working after the user changed it.
        let (manager, _) = makeManager(mode: .hold)
        var activates = 0
        manager.onActivate = { activates += 1 }

        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(activates == 0)
    }

    @MainActor
    @Test("the shortcut's hot key follows the setting: registered for a combination, gone for a lone modifier")
    func registrationFollowsShortcut() {
        // An exclusive hot key left registered would keep swallowing that keystroke
        // in every app after the user moved dictation off it.
        let (manager, hotKeys) = makeManager(mode: .hold)
        #expect(hotKeys.registeredIDs == [.dictation])
        #expect(manager.dictationRegistration == .registered)

        manager.setShortcut(.modifier(keyCode: 61))
        #expect(hotKeys.registeredIDs.isEmpty)
        #expect(manager.dictationRegistration == nil)
    }

    @MainActor
    @Test("a combination another app holds is reported, not silently dead")
    func takenCombinationIsReported() {
        // The recorder shows this result to the user; without it the shortcut
        // would simply never fire.
        var calls = HotKeyRegistry.Calls.inert
        calls.register = { _, _, _ in (OSStatus(eventHotKeyExistsErr), nil) }
        let manager = HotkeyManager(
            inputMonitoring: InputMonitoringCapability(), hotKeys: HotKeyRegistry(calls: calls),
            initialShortcut: combination, initialMode: .hold
        )
        manager.bindEventStream()
        manager.setShortcut(.combination(keyCode: 9, modifiers: [.control, .option]))
        #expect(manager.dictationRegistration == .takenByAnotherApp)
    }

    @MainActor
    @Test("paused, River's shortcut does nothing and its hot key is let go; resumed, both are back")
    func pauseAndResume() {
        // The Settings recorder must hear River's own shortcut pressed again, and a press while
        // it listens must not start a dictation or cancel one (spec 0036, The recorder).
        let (manager, hotKeys) = makeManager(mode: .hold)
        var activates = 0
        var cancels = 0
        manager.onActivate = { activates += 1 }
        manager.onCancel = { cancels += 1 }
        #expect(hotKeys.registeredIDs == [.dictation])

        manager.pause()
        #expect(hotKeys.registeredIDs.isEmpty)
        hotKeys.publishForTest(.pressed(.dictation))
        manager.handle(.flagsChanged(keyCode: 63, flags: .maskSecondaryFn))
        manager.handle(.flagsChanged(keyCode: 63, flags: []))
        #expect(activates == 0)
        #expect(cancels == 0)

        manager.resume()
        #expect(hotKeys.registeredIDs == [.dictation])
        hotKeys.publishForTest(.pressed(.dictation))
        #expect(activates == 1)
    }

    @MainActor
    @Test("a shortcut saved while paused registers on resume, not before")
    func savedWhilePausedRegistersOnResume() {
        // Registering it at once would take its keys from the recorder still listening.
        let (manager, hotKeys) = makeManager(mode: .hold)
        manager.pause()
        manager.setShortcut(.combination(keyCode: 9, modifiers: [.control, .option]))
        #expect(hotKeys.registeredIDs.isEmpty)
        manager.resume()
        #expect(hotKeys.registeredIDs == [.dictation])
    }

    @MainActor
    @Test("resuming registers again, so a shortcut another app let go of starts working")
    func resumeRetriesRegistration() {
        // Recording the same shortcut again is how the user fixes "Not working". The setting
        // doesn't change, so only the resume can retry the registration.
        let answer = RegistrationAnswer(OSStatus(eventHotKeyExistsErr))
        let hotKeys = HotKeyRegistry(calls: HotKeyRegistry.Calls(
            installHandler: { _ in noErr }, register: { _, _, _ in (answer.status, nil) }, unregister: { _ in }))
        let manager = HotkeyManager(inputMonitoring: InputMonitoringCapability(), hotKeys: hotKeys,
                                    initialShortcut: .modifier(keyCode: 61), initialMode: .hold)
        manager.bindEventStream()
        manager.setShortcut(combination)
        #expect(manager.dictationRegistration == .takenByAnotherApp)

        answer.status = noErr
        manager.pause()
        manager.resume()
        #expect(manager.dictationRegistration == .registered)
    }

    @MainActor
    @Test("fn cancels whatever the dictation shortcut is")
    func fnAlwaysCancels() {
        // fn is never the dictation shortcut (spec 0036), so its press is always the
        // cancel gesture, under a combination and under a lone modifier alike.
        let (manager, hotKeys) = makeManager(mode: .hold)
        var cancels = 0
        manager.onCancel = { cancels += 1 }
        hotKeys.publishForTest(.pressed(.dictation))
        manager.handle(.flagsChanged(keyCode: 63, flags: heldFlags.union(.maskSecondaryFn)))
        manager.handle(.flagsChanged(keyCode: 63, flags: heldFlags))
        #expect(cancels == 1)

        manager.setShortcut(.modifier(keyCode: 61))
        manager.handle(.flagsChanged(keyCode: 63, flags: .maskSecondaryFn))
        #expect(cancels == 2)
    }

    // Started through `bindEventStream`, which a test can call, and `setShortcut`,
    // which registers once the streams are bound.
    @MainActor
    private func makeManager(mode: ActivationMode) -> (HotkeyManager, HotKeyRegistry) {
        let hotKeys = HotKeyRegistry(calls: .inert)
        let manager = HotkeyManager(
            inputMonitoring: InputMonitoringCapability(), hotKeys: hotKeys,
            initialShortcut: .modifier(keyCode: 61), initialMode: mode
        )
        manager.bindEventStream()
        manager.setShortcut(combination)
        return (manager, hotKeys)
    }
}

@Suite("HotkeyManager discard")
struct HotkeyManagerDiscardTests {
    // A River hot key pressed while the lone-modifier dictation key is down: the
    // modifier is part of that shortcut (spec 0036). Unreachable until PR 9 adds the
    // other shortcuts, so a synthetic ID stands in for one.
    private let otherShortcut = HotKeyID(rawValue: 99)

    @MainActor
    @Test("Hold: a hot key just after the key goes down discards the recording, and the release is not a stop")
    func holdDiscardsAndSkipsRelease() {
        // The key was the shortcut's own modifier: a stop would transcribe and type whatever
        // sound the press caught.
        let (manager, hotKeys) = makeManager(mode: .hold)
        var activates = 0
        var deactivates = 0
        var discards = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }
        manager.onDiscard = { discards += 1 }

        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))
        hotKeys.publishForTest(.pressed(otherShortcut))
        hotKeys.publishForTest(.released(otherShortcut))
        hotKeys.publishForTest(.pressed(otherShortcut))   // pressed again, same hold
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(activates == 1)
        #expect(discards == 1)
        #expect(deactivates == 0)

        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))   // the next hold works
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(activates == 2)
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("Hold: a hot key pressed during a dictation leaves it recording, and the release still stops it")
    func holdKeepsADictation() {
        // Once the key has been down longer than a shortcut takes to type, the user is
        // dictating, and a shortcut such as Copy last must not cost them what they said
        // (maintainer, 2026-11-28).
        var uptime: TimeInterval = 100
        let (manager, hotKeys) = makeManager(mode: .hold, now: { uptime })
        var activates = 0
        var deactivates = 0
        var discards = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }
        manager.onDiscard = { discards += 1 }

        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))
        uptime += Constants.holdShortcutWindowSeconds
        hotKeys.publishForTest(.pressed(otherShortcut))
        #expect(discards == 0)
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(activates == 1)
        #expect(deactivates == 1)
    }

    @MainActor
    @Test("tap modes: that press is not a tap, and nothing is discarded")
    func tapModeSkipsTheTap() {
        // In a tap mode the modifier's release is what counts, so skipping it is
        // enough: no recording starts, and one already running keeps going.
        let (manager, hotKeys) = makeManager(mode: .singleTap)
        var activates = 0
        var discards = 0
        manager.onActivate = { activates += 1 }
        manager.onDiscard = { discards += 1 }

        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))
        hotKeys.publishForTest(.pressed(otherShortcut))
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(activates == 0)
        #expect(discards == 0)

        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))   // the next tap works
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(activates == 1)
    }

    @MainActor
    @Test("a hot key pressed while the modifier is up changes nothing")
    func hotKeyWithModifierUpIsIgnored() {
        // Only a shortcut that uses the held modifier is in conflict; any other leaves
        // the next dictation alone.
        let (manager, hotKeys) = makeManager(mode: .hold)
        var activates = 0
        var deactivates = 0
        manager.onActivate = { activates += 1 }
        manager.onDeactivate = { deactivates += 1 }

        hotKeys.publishForTest(.pressed(otherShortcut))
        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(activates == 1)
        #expect(deactivates == 1)
    }

    @MainActor
    private func makeManager(
        mode: ActivationMode, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) -> (HotkeyManager, HotKeyRegistry) {
        let hotKeys = HotKeyRegistry(calls: .inert)
        let manager = HotkeyManager(
            inputMonitoring: InputMonitoringCapability(), hotKeys: hotKeys,
            initialShortcut: .modifier(keyCode: 61), initialMode: mode, now: now
        )
        manager.bindEventStream()
        return (manager, hotKeys)
    }
}

@MainActor
private final class RegistrationAnswer {
    var status: OSStatus

    init(_ status: OSStatus) {
        self.status = status
    }
}

@Suite("HotkeyManager resume after the recorder")
@MainActor
struct HotkeyManagerResumeTests {
    // The Settings recorder pauses River's shortcuts, hears a shortcut and asks for them back
    // while its keys may still be down (spec 0036, The recorder). The tap's events here are as
    // the tap delivers them, so the test needs no real keyboard.
    private let rightOption = TapEvent.flagsChanged(keyCode: 61, flags: .maskAlternate)
    private let rightOptionUp = TapEvent.flagsChanged(keyCode: 61, flags: [])

    private func makeManager(
        _ shortcut: Shortcut = .modifier(keyCode: 61), mode: ActivationMode = .singleTap,
        deadline: Duration = .seconds(10)
    ) -> (HotkeyManager, HotKeyRegistry) {
        let hotKeys = HotKeyRegistry(calls: .inert)
        let manager = HotkeyManager(inputMonitoring: InputMonitoringCapability(), hotKeys: hotKeys,
                                    initialShortcut: .modifier(keyCode: 61), initialMode: mode, resumeDeadline: deadline)
        manager.bindEventStream()
        manager.setShortcut(shortcut)
        return (manager, hotKeys)
    }

    @Test("asked to resume while the key is down, the shortcut comes back on its release, which starts nothing")
    func resumeWaitsForRelease() {
        // Recording Right ⌥ alone saves on its release, which the recorder can hear before the
        // tap's copy arrives. Resumed first, that copy would complete a tap and start a dictation.
        let (manager, _) = makeManager()
        var activates = 0
        manager.onActivate = { activates += 1 }
        manager.pause()
        manager.handle(rightOption)
        manager.resume()
        #expect(manager.isPaused)

        manager.handle(rightOptionUp)
        #expect(!manager.isPaused)
        #expect(activates == 0)

        manager.handle(rightOption)
        manager.handle(rightOptionUp)
        #expect(activates == 1)   // the next tap works
    }

    @Test("a combination registers again only once all its modifiers are up")
    func combinationWaitsForModifiers() {
        // Registered while ⌃⌥ are still down, the hot key could fire on the held Space.
        let controlOptionSpace = Shortcut.combination(keyCode: 49, modifiers: [.control, .option])
        let (manager, hotKeys) = makeManager(controlOptionSpace, mode: .hold)
        manager.pause()
        manager.handle(.flagsChanged(keyCode: 59, flags: .maskControl))
        manager.handle(.flagsChanged(keyCode: 58, flags: [.maskControl, .maskAlternate]))
        manager.resume()
        manager.handle(.flagsChanged(keyCode: 58, flags: .maskControl))
        #expect(hotKeys.registeredIDs.isEmpty)

        manager.handle(.flagsChanged(keyCode: 59, flags: []))
        #expect(hotKeys.registeredIDs == [.dictation])
    }

    @Test("recording again before the keys come up keeps the shortcuts paused")
    func pauseCancelsPendingResume() {
        // The user can press Record again during a save; their next keys belong to the recorder.
        let (manager, _) = makeManager()
        manager.pause()
        manager.handle(rightOption)
        manager.resume()
        manager.pause()
        manager.handle(rightOptionUp)
        #expect(manager.isPaused)
    }

    @Test("a tap that falls silent can't keep the shortcuts paused")
    func resumeDeadline() async throws {
        // A lost key-up would otherwise leave River's shortcuts off until the next modifier press.
        let (manager, _) = makeManager(deadline: .milliseconds(20))
        manager.pause()
        manager.handle(rightOption)
        manager.resume()
        let deadline = Date().addingTimeInterval(5)
        while manager.isPaused, Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(!manager.isPaused)
    }
}

@Suite("HotkeyManager availability")
@MainActor
struct HotkeyManagerAvailabilityTests {
    // What the Settings recorder asks before it saves (spec 0036, Conflicts). macOS's answer and
    // its own shortcut list are injected, so no test registers a real hot key.
    private let controlOptionSpace = Shortcut.combination(keyCode: 49, modifiers: [.control, .option])

    private func makeManager(
        registering status: OSStatus = noErr, system: [SystemShortcuts.Entry] = [], probes: ProbeLog? = nil
    ) -> HotkeyManager {
        let hotKeys = HotKeyRegistry(calls: HotKeyRegistry.Calls(
            installHandler: { _ in noErr },
            register: { _, _, _ in probes?.count += 1; return (status, nil) },
            unregister: { _ in }))
        let manager = HotkeyManager(inputMonitoring: InputMonitoringCapability(), hotKeys: hotKeys,
                                    initialShortcut: .modifier(keyCode: 61), systemShortcuts: { system })
        manager.bindEventStream()
        return manager
    }

    @Test("fn is refused as River's cancel key before macOS is asked")
    func fnIsRiversOwn() {
        // fn as the dictation key would leave a recording with no cancel key (spec 0036).
        let probes = ProbeLog()
        let manager = makeManager(probes: probes)
        #expect(manager.availability(of: .modifier(keyCode: 63)) == .usedByRiver(.cancelRecording))
        #expect(probes.count == 0)
    }

    @Test("a lone modifier needs no registration")
    func loneModifierFree() {
        // The tap watches a lone modifier, so macOS has nothing to refuse.
        let probes = ProbeLog()
        let manager = makeManager(registering: OSStatus(eventHotKeyExistsErr), probes: probes)
        #expect(manager.availability(of: .modifier(keyCode: 58)) == .available)
        #expect(probes.count == 0)
    }

    @Test("a combination another app holds, or macOS won't take, is refused with its reason")
    func registrationRefusals() {
        // Saving it would leave a dictation shortcut that does nothing (spec 0036, AC 6).
        #expect(makeManager(registering: OSStatus(eventHotKeyExistsErr)).availability(of: controlOptionSpace) == .takenByAnotherApp)
        #expect(makeManager(registering: -9868).availability(of: controlOptionSpace) == .refusedByMacOS)
    }

    @Test("a combination on macOS's own list is available with the warning")
    func systemShortcutWarns() {
        // Inform, don't block: both run, and the user decides (spec 0036, Conflicts).
        let manager = makeManager(system: [SystemShortcuts.Entry(keyCode: 49, modifiers: [.control, .option])])
        #expect(manager.availability(of: controlOptionSpace) == .alsoUsedByMacOS)
        #expect(manager.availability(of: .combination(keyCode: 49, modifiers: .command)) == .available)
    }

    @Test("River's own registration of the saved combination is not read as another app's")
    func ownRegistrationAnswers() {
        // While River holds ⌃⌥Space, a probe of it fails as taken, though nothing else has it;
        // the Settings pane asks about the saved shortcut while River's shortcuts run.
        let probes = ProbeLog()
        let manager = makeManager(probes: probes)
        manager.setShortcut(controlOptionSpace)
        let registered = probes.count
        #expect(manager.availability(of: controlOptionSpace) == .available)
        #expect(probes.count == registered)

        manager.pause()   // the hot key let go, so macOS is asked again
        #expect(manager.availability(of: controlOptionSpace) == .available)
        #expect(probes.count == registered + 1)
    }
}

@MainActor
private final class ProbeLog {
    var count = 0
}

@Suite("HotkeyManager paste, copy, live text and Esc")
@MainActor
struct HotkeyManagerActionTests {
    // Paste last, Copy last and Esc are River hot keys beside the dictation shortcut (spec 0036,
    // PR 9). Presses are published through the registry's test seam and the tap's events are
    // fed as the tap delivers them, so no real key is pressed.
    private let controlOptionV = Shortcut.combination(keyCode: 9, modifiers: [.control, .option])
    private let controlOptionC = Shortcut.combination(keyCode: 8, modifiers: [.control, .option])
    private let controlOptionL = Shortcut.combination(keyCode: 37, modifiers: [.control, .option])

    private func makeManager(
        _ dictation: Shortcut = .modifier(keyCode: 61), mode: ActivationMode = .hold, pasteTimeout: Duration = .seconds(1),
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }
    ) -> (HotkeyManager, HotKeyRegistry) {
        let hotKeys = HotKeyRegistry(calls: .inert)
        let manager = HotkeyManager(inputMonitoring: InputMonitoringCapability(), hotKeys: hotKeys,
                                    initialShortcut: .modifier(keyCode: 61), initialMode: mode, pasteTimeout: pasteTimeout,
                                    systemShortcuts: { [] }, now: now)
        // Bound as `start` binds, without a real tap; a shortcut set after that registers.
        manager.bindEventStream()
        manager.setShortcut(dictation)
        manager.setShortcut(controlOptionV, for: .pasteLast)
        manager.setShortcut(controlOptionC, for: .copyLast)
        manager.setShortcut(controlOptionL, for: .toggleLiveText)
        return (manager, hotKeys)
    }

    @Test("Paste last waits for its modifiers to lift, then fires once")
    func pasteWaitsForKeysUp() {
        // Carbon reports the press with ⌃⌥ still down; text typed under a held ⌃ would reach
        // the app in front as control keys.
        let (manager, hotKeys) = makeManager()
        var pastes = 0
        manager.onPasteLast = { pastes += 1 }
        manager.handle(.flagsChanged(keyCode: 59, flags: .maskControl))
        manager.handle(.flagsChanged(keyCode: 58, flags: [.maskControl, .maskAlternate]))
        hotKeys.publishForTest(.pressed(.pasteLast))
        #expect(pastes == 0)
        manager.handle(.flagsChanged(keyCode: 58, flags: .maskControl))
        #expect(pastes == 0)
        manager.handle(.flagsChanged(keyCode: 59, flags: []))
        #expect(pastes == 1)
    }

    @Test("Paste last fires at once when no modifier is down, and after its timeout if the tap falls silent")
    func pasteTimeout() async throws {
        // Without a key-up the paste must still happen, not wait forever.
        let (manager, hotKeys) = makeManager(pasteTimeout: .milliseconds(20))
        var pastes = 0
        manager.onPasteLast = { pastes += 1 }
        hotKeys.publishForTest(.pressed(.pasteLast))
        #expect(pastes == 1)

        manager.handle(.flagsChanged(keyCode: 59, flags: .maskControl))
        hotKeys.publishForTest(.pressed(.pasteLast))
        let deadline = Date().addingTimeInterval(5)
        while pastes < 2, Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        #expect(pastes == 2)
    }

    @Test("Copy last fires on its press")
    func copyOnPress() {
        let (manager, hotKeys) = makeManager()
        var copies = 0
        manager.onCopyLast = { copies += 1 }
        hotKeys.publishForTest(.pressed(.copyLast))
        #expect(copies == 1)
    }

    @Test("Esc is River's only while a recording runs, and cancels it")
    func escapeWhileRecording() {
        // Between recordings Esc belongs to the app in front (spec 0036, AC 5).
        let (manager, hotKeys) = makeManager()
        var cancels = 0
        manager.onCancel = { cancels += 1 }
        #expect(!hotKeys.registeredIDs.contains(.cancelRecording))
        manager.setRecording(true)
        #expect(hotKeys.registeredIDs.contains(.cancelRecording))
        hotKeys.publishForTest(.pressed(.cancelRecording))
        #expect(cancels == 1)
        manager.setRecording(false)
        #expect(!hotKeys.registeredIDs.contains(.cancelRecording))
    }

    @Test("the recorder's pause lets go of every hot key, and resume takes them back")
    func paused() {
        // A recorder must hear every River shortcut pressed again, and none may stay lost after.
        let (manager, hotKeys) = makeManager(.combination(keyCode: 49, modifiers: [.control, .option]))
        #expect(hotKeys.registeredIDs == [.dictation, .pasteLast, .copyLast, .toggleLiveText])
        manager.pause()
        #expect(hotKeys.registeredIDs.isEmpty)
        manager.resume()
        #expect(hotKeys.registeredIDs == [.dictation, .pasteLast, .copyLast, .toggleLiveText])
    }

    @Test("a row may keep its own shortcut but not take another row's")
    func availabilityByRow() {
        // Recording ⌃⌥V again on Paste last is a no-op save; on Copy last it would give one key
        // two actions.
        let (manager, _) = makeManager()
        #expect(manager.availability(of: controlOptionV, for: .pasteLast) == .available)
        #expect(manager.availability(of: controlOptionV, for: .copyLast) == .usedByRiver(.pasteLast))
        #expect(manager.availability(of: controlOptionC, for: .dictate) == .usedByRiver(.copyLast))
        #expect(manager.availability(of: .modifier(keyCode: 61), for: .dictate) == .available)
    }

    @Test("Paste last pressed during a Hold dictation fires once its own keys lift, and the dictation goes on to its release")
    func pasteDuringHoldDictation() {
        // Right ⌥ held to dictate, then ⌃⌥V with Right ⌥ still down (maintainer, 2026-11-28).
        // Right ⌥ stays down until the dictation ends, so the paste waits only for the
        // shortcut's ⌃, and what was said is kept. The flags carry each key's own bit, as a
        // keyboard's do: 0x40 is Right ⌥, 0x01 Left ⌃.
        var uptime: TimeInterval = 100
        let (manager, hotKeys) = makeManager(now: { uptime })
        var pastes = 0, discards = 0, deactivations = 0
        manager.onPasteLast = { pastes += 1 }
        manager.onDiscard = { discards += 1 }
        manager.onDeactivate = { deactivations += 1 }
        let rightOption = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | 0x40)
        let withLeftControl = CGEventFlags(rawValue: rightOption.rawValue | CGEventFlags.maskControl.rawValue | 0x01)

        manager.handle(.flagsChanged(keyCode: 61, flags: rightOption))
        uptime += Constants.holdShortcutWindowSeconds
        manager.handle(.flagsChanged(keyCode: 59, flags: withLeftControl))
        hotKeys.publishForTest(.pressed(.pasteLast))
        #expect(pastes == 0)                                    // ⌃ is still down
        manager.handle(.flagsChanged(keyCode: 59, flags: rightOption))
        #expect(pastes == 1)                                    // typed with Right ⌥ still down
        #expect(discards == 0)
        #expect(deactivations == 0)

        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(deactivations == 1)
        #expect(pastes == 1)
    }

    @Test("a River shortcut typed with the lone-modifier Hold key discards that press's recording and still runs")
    func shortcutDuringHold() {
        // Right ⌥ as the Hold key, then ⌃⌥V at once: the user is pasting, not dictating (spec 0036).
        let (manager, hotKeys) = makeManager()
        var discards = 0
        var pastes = 0
        manager.onDiscard = { discards += 1 }
        manager.onPasteLast = { pastes += 1 }
        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))
        hotKeys.publishForTest(.pressed(.pasteLast))
        #expect(discards == 1)
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(pastes == 1)
    }

    @Test("each combination's registration is reported under its row")
    func registrationsByRow() {
        // The Settings window's "Not working" line reads the row's own answer.
        let (manager, _) = makeManager()
        var latest: [RiverShortcut: HotKeyRegistration] = [:]
        let token = manager.registrations.sink { latest = $0 }
        defer { token.cancel() }
        #expect(latest == [.pasteLast: .registered, .copyLast: .registered, .toggleLiveText: .registered])
    }

    @Test("Toggle live text fires on its press, and a Hold recording goes on through it")
    func liveTextDuringHold() {
        // Right ⌥ held to dictate, then ⌃⌥L to watch the text: the user is still dictating, so
        // the recording must neither be discarded nor lose its release (planning 0034).
        let (manager, hotKeys) = makeManager()
        var activations = 0, deactivations = 0, discards = 0, toggles = 0
        manager.onActivate = { activations += 1 }
        manager.onDeactivate = { deactivations += 1 }
        manager.onDiscard = { discards += 1 }
        manager.onToggleLiveText = { toggles += 1 }
        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))
        hotKeys.publishForTest(.pressed(.toggleLiveText))
        #expect(toggles == 1)
        #expect(discards == 0)
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(activations == 1)
        #expect(deactivations == 1)
    }

    @Test("in a tap mode, a press that carried Toggle live text is not a tap")
    func liveTextInTapMode() {
        // Right ⌥ as part of ⌃⌥L must not also start or stop a dictation.
        let (manager, hotKeys) = makeManager(mode: .singleTap)
        var activations = 0, toggles = 0
        manager.onActivate = { activations += 1 }
        manager.onToggleLiveText = { toggles += 1 }
        manager.handle(.flagsChanged(keyCode: 61, flags: .maskAlternate))
        hotKeys.publishForTest(.pressed(.toggleLiveText))
        manager.handle(.flagsChanged(keyCode: 61, flags: []))
        #expect(toggles == 1)
        #expect(activations == 0)
    }

    @Test("Toggle live text can't take another row's keys, nor they its")
    func liveTextAvailability() {
        let (manager, _) = makeManager()
        #expect(manager.availability(of: controlOptionL, for: .pasteLast) == .usedByRiver(.toggleLiveText))
        #expect(manager.availability(of: controlOptionV, for: .toggleLiveText) == .usedByRiver(.pasteLast))
    }
}
