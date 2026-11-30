import Combine
import Foundation

enum CapabilityStatus: Equatable {
    case granted
    case denied
    case unknown
}

@MainActor
protocol Capability: AnyObject {
    var displayName: String { get }
    /// What River uses the permission for, in one line, under its name in Settings'
    /// Permissions section (planning 0036).
    var usageSummary: String { get }
    /// Whether a grant made while River runs is only used once River reopens. The setup
    /// wizard's Permissions step then reopens River by itself, and offers Reopen River only
    /// when it can't (planning 0040).
    var needsRelaunchAfterGrant: Bool { get }
    var status: AnyPublisher<CapabilityStatus, Never> { get }
    var currentStatus: CapabilityStatus { get }
    func recheck() async
    /// The action behind the onboarding "Grant" button. Default opens System
    /// Settings; Microphone overrides this to fire the TCC auto-prompt.
    func requestGrant() async
    func openSystemSettings()
}

@MainActor
extension Capability {
    var needsRelaunchAfterGrant: Bool { false }
    func requestGrant() async { openSystemSettings() }
}
