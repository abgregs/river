import Foundation
import Testing
@testable import River

@Suite("PermissionGrants in Settings")
@MainActor
struct PermissionGrantsTests {
    private func settings(_ statuses: [CapabilityStatus], reopen: @escaping () -> Bool = { false }) -> PermissionGrants {
        let capabilities: [any Capability] = [
            FakeCapability(displayName: "Microphone", status: statuses[0]),
            FakeCapability(displayName: "Accessibility", status: statuses[1]),
            FakeCapability(displayName: "Input Monitoring", status: statuses[2], needsRelaunchAfterGrant: true),
        ]
        return PermissionGrants(capabilities: capabilities, place: .settings, reopen: reopen)
    }

    // Without this a re-grant after setup would ask for a permission without saying every use
    // it brings, against the consent rule (planning 0040), or point at a Settings the user is in.
    @Test("Settings' Microphone line names the ready microphone and where to turn it off")
    func microphoneLineInSettings() {
        let line = SetupPermissions.microphoneUsage(.settings)
        #expect(line.contains("stays ready"))
        #expect(line.contains("in Dictation"))
        #expect(!line.contains("Settings can"))
        #expect(SetupPermissions.microphoneUsage(.setup).contains("Settings can turn this off"))
    }

    // Without this Settings would tell a user who finished setup long ago that setup continues.
    @Test("Settings' notes never mention setup")
    func settingsNotesNeverMentionSetup() {
        let grants = settings([.denied, .denied, .denied])
        grants.setPendingGrantForTesting("Accessibility")
        #expect(grants.note?.hasSuffix("River notices by itself.") == true)
        let reopening = settings([.granted, .granted, .denied])
        let start = Date()
        reopening.tick(now: start)
        reopening.tick(now: start.addingTimeInterval(Constants.wizardAskIfNeededSeconds))
        reopening.apply(statuses: [.granted, .granted, .granted])
        #expect(reopening.note == "Input Monitoring is on. River is reopening to use it.")
        reopening.reopenByHand()
        #expect(reopening.note == "River couldn’t reopen by itself. Reopen River to use Input Monitoring.")
    }

    // Without this the wizard would not go back to Permissions when one is lost on a later step.
    @Test("apply reports a permission lost, and only then")
    func applyReportsALoss() {
        let grants = settings([.granted, .granted, .granted])
        #expect(!grants.apply(statuses: [.granted, .granted, .granted]))
        #expect(grants.apply(statuses: [.granted, .denied, .granted]))
        #expect(!grants.apply(statuses: [.granted, .denied, .granted]))
    }
}
