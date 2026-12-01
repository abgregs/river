import Foundation
import IOKit.hid
import Testing
@testable import River

/// A grant made while River runs reaches only a fresh process (planning 0040, The permissions
/// step), so River asks a copy of itself. A misread answer would show a permission as granted
/// that isn't, or keep the setup wizard waiting on one that is.
@Suite("Listen access check")
struct ListenAccessCheckTests {
    @Test("each answer the child prints reads back as the status it names")
    func roundTrip() {
        for (access, status) in [(kIOHIDAccessTypeGranted, CapabilityStatus.granted), (kIOHIDAccessTypeDenied, .denied),
                                 (kIOHIDAccessTypeUnknown, .unknown)] {
            #expect(ListenAccessCheck.status(from: ListenAccessCheck.word(for: access) + "\n") == status)
        }
    }

    @Test("output that isn't one of the three words is no answer, never a grant", arguments: ["", "yes", "Granted", "granted denied"])
    func garbageIsNoAnswer(_ output: String) {
        #expect(ListenAccessCheck.status(from: output) == nil)
    }

    @Test("only the check's own argument after the executable path asks for the check")
    func isRequested() {
        #expect(ListenAccessCheck.isRequested(["/Applications/River.app/Contents/MacOS/River", ListenAccessCheck.argument]))
        #expect(!ListenAccessCheck.isRequested(["/Applications/River.app/Contents/MacOS/River"]))
        #expect(!ListenAccessCheck.isRequested([ListenAccessCheck.argument]))
    }

    @Test("under swift test River is no app bundle, so no fresh process is started")
    func noBundleNoCheck() async {
        #expect(await ListenAccessCheck.inFreshProcess() == nil)
    }
}

/// The tap waits for macOS to let River receive key presses: made earlier, it is refused, and
/// macOS shows its keystroke dialog on a first launch for a permission setup doesn't ask for.
/// On macOS 27 a tap made before the Accessibility grant stays deaf, so the grant makes it again.
@Suite("HotkeyManager starts the tap once listening is allowed")
struct HotkeyTapStartTests {
    @MainActor
    @Test("no tap is asked for while not granted; a later grant asks for it")
    func waitsForTheGrant() async throws {
        let capability = InputMonitoringCapability()
        capability.setStatusForTesting(.denied)
        let manager = HotkeyManager(inputMonitoring: capability, hotKeys: HotKeyRegistry(calls: .inert))
        await manager.start()
        #expect(capability.startTapRequestsForTesting == 0)

        capability.setStatusForTesting(.granted)
        let deadline = ContinuousClock.now + .seconds(2)
        while capability.startTapRequestsForTesting == 0, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(capability.startTapRequestsForTesting == 1)
        await manager.stop()
    }

    @MainActor
    @Test("granted at start: the tap is asked for at once, and only once")
    func grantedAtStart() async throws {
        let capability = InputMonitoringCapability()
        capability.setStatusForTesting(.granted)
        let manager = HotkeyManager(inputMonitoring: capability, hotKeys: HotKeyRegistry(calls: .inert))
        await manager.start()
        try await Task.sleep(for: .milliseconds(50))
        #expect(capability.startTapRequestsForTesting == 1)
        await manager.stop()
    }

    @MainActor
    @Test("after stop, a grant asks for no tap")
    func stoppedIgnoresGrants() async throws {
        let capability = InputMonitoringCapability()
        capability.setStatusForTesting(.denied)
        let manager = HotkeyManager(inputMonitoring: capability, hotKeys: HotKeyRegistry(calls: .inert))
        await manager.start()
        await manager.stop()
        capability.setStatusForTesting(.granted)
        try await Task.sleep(for: .milliseconds(50))
        #expect(capability.startTapRequestsForTesting == 0)
    }
}
