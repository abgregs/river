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

    // Without this a re-grant after setup could explain the Microphone permission differently
    // from setup, against the consent rule (planning 0040): both windows show its one line,
    // which names the ready microphone and the Dictation settings that choose it.
    @Test("the wizard and Settings show the same Microphone line")
    func microphoneLineIsTheSameInBothWindows() {
        let microphone = MicrophoneCapability()
        let setup = PermissionGrants(capabilities: [microphone], place: .setup)
        let settings = PermissionGrants(capabilities: [microphone], place: .settings)
        #expect(setup.permissions.permissions[0].usage == settings.permissions.permissions[0].usage)
        #expect(settings.permissions.permissions[0].usage == microphone.usageSummary)
        #expect(microphone.usageSummary.contains("Dictation settings"))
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
