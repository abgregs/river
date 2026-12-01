import Foundation
import Observation

/// The permissions as a window shows them, and what its Grant buttons do (planning 0040, The
/// permissions step): the setup wizard's Permissions step and Settings' Permissions section
/// both read this, so a permission is asked for, explained and noticed the same way in both.
/// Microphone's Grant shows the system's dialog; the others open System Settings on their list,
/// with River's drag panel beside it. Input Monitoring shows only where macOS still requires
/// it, and once every permission is granted and one needs River to reopen, River reopens by
/// itself after a moment that says why. `PermissionGrantsDriver` feeds it the statuses and the
/// clock while its rows are on screen.
@MainActor
@Observable
final class PermissionGrants {
    /// Where the rows are: the words that say what happens next differ.
    enum Place {
        case setup, settings
    }

    @ObservationIgnored let capabilities: [any Capability]
    @ObservationIgnored let place: Place
    private(set) var permissions: SetupPermissions
    /// The permission whose Grant opened System Settings, until it is granted or the rows leave
    /// the screen: what the drag panel is shown for.
    private(set) var pendingGrant: String? {
        didSet { if pendingGrant != oldValue { onPendingGrant(pendingGrant) } }
    }
    /// Shows the drag panel for the permission named, or hides it for nil. Set by the driver.
    @ObservationIgnored var onPendingGrant: (String?) -> Void = { _ in }
    /// Quits and reopens River; false when River couldn't, so the rows offer it instead.
    @ObservationIgnored private let reopen: () -> Bool
    @ObservationIgnored private var waitingSince: Date?
    @ObservationIgnored private var reopenTask: Task<Void, Never>?

    /// `capabilities` in the order the rows show them: Microphone, Accessibility, Input
    /// Monitoring.
    init(capabilities: [any Capability], place: Place, reopen: @escaping () -> Bool = { false }) {
        self.capabilities = capabilities
        self.place = place
        self.reopen = reopen
        permissions = SetupPermissions(opening: capabilities, place: place)
    }

    /// The note under the rows, or nil for none.
    var note: String? { SetupWizardPresentation.permissionsNote(permissions, pendingGrant: pendingGrant, place: place) }

    /// A row's Grant: Microphone's shows the system's dialog; the others open System Settings
    /// on their list, with River's drag panel beside it.
    func grant(_ index: Int) {
        guard capabilities.indices.contains(index), permissions.permissions.indices.contains(index) else { return }
        let capability = capabilities[index]
        Task { await capability.requestGrant() }
        if permissions.permissions[index].grantsInSystemSettings { pendingGrant = permissions.permissions[index].name }
    }

    /// The capabilities' statuses now, in `capabilities`' order. Returns true when a permission
    /// granted before is now missing. Once every permission is granted and one needs River to
    /// reopen, River reopens by itself after a moment that shows why.
    @discardableResult
    func apply(statuses: [CapabilityStatus]) -> Bool {
        let wereGranted = permissions.allGranted
        permissions = permissions.updating(statuses)
        if let pendingGrant, permissions.permissions.contains(where: { $0.name == pendingGrant && $0.status == .granted }) {
            self.pendingGrant = nil
        }
        if permissions.needsReopen, !permissions.reopenFailed, reopenTask == nil {
            pendingGrant = nil
            reopenTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Constants.wizardReopenDelaySeconds))
                guard let self, !Task.isCancelled, self.permissions.needsReopen else { return }
                self.reopenByHand()
            }
        }
        return wereGranted && !permissions.allGranted
    }

    /// Reopen River, from the button offered when River couldn't reopen by itself.
    func reopenByHand() {
        if !reopen() { permissions.reopenFailed = true }
    }

    /// The clock, about once a second while the rows are on screen: a permission asked for only
    /// if needed shows once the others have stayed granted without it for a while.
    func tick(now: Date = Date()) {
        guard permissions.waitsOnAskedIfNeeded, !permissions.showsAskedIfNeeded else {
            waitingSince = nil
            return
        }
        let since = waitingSince ?? now
        waitingSince = since
        if now.timeIntervalSince(since) >= Constants.wizardAskIfNeededSeconds { permissions.showsAskedIfNeeded = true }
    }

    /// The rows left the screen: the drag panel goes with them.
    func endPendingGrant() {
        pendingGrant = nil
    }

    // internal for testability — the snapshots show a Grant's note without opening System Settings.
    func setPendingGrantForTesting(_ permission: String?) {
        pendingGrant = permission
    }
}
