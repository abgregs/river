import AppKit
import Combine

/// Keeps a window's `PermissionGrants` current while its rows are on screen (planning 0040, The
/// permissions step): the capabilities' statuses as they change, a recheck about once a second
/// so a grant made in System Settings shows with no Refresh, the clock for a permission asked
/// for only if needed, and River's drag panel beside System Settings after a Grant. Once a grant
/// lands, the window comes to the Space the user is on. The setup wizard's window and the
/// Settings window each own one.
@MainActor
final class PermissionGrantsDriver {
    private let grants: PermissionGrants
    private let isOnScreen: () -> Bool
    private let bringForward: () -> Void
    private let apply: ([CapabilityStatus]) -> Void
    private let dragPanel = SetupDragPanel()
    private var subscriptions = Set<AnyCancellable>()
    private var clock: Timer?
    private var isRechecking = false

    /// `isOnScreen` says whether the rows are in view, `bringForward` brings their window to the
    /// Space in view, and `apply` takes each set of statuses, `grants.apply` unless the window
    /// does more with it.
    init(grants: PermissionGrants, isOnScreen: @escaping () -> Bool, bringForward: @escaping () -> Void,
         apply: (([CapabilityStatus]) -> Void)? = nil) {
        self.grants = grants
        self.isOnScreen = isOnScreen
        self.bringForward = bringForward
        self.apply = apply ?? { grants.apply(statuses: $0) }
    }

    /// Starts following the statuses and the clock. Idempotent.
    func start() {
        guard clock == nil else { return }
        Publishers.MergeMany(grants.capabilities.map { $0.status.map { _ in () } })
            .sink { [weak self] in
                guard let self else { return }
                self.apply(self.grants.capabilities.map(\.currentStatus))
            }
            .store(in: &subscriptions)
        grants.onPendingGrant = { [weak self] permission in
            guard let self else { return }
            if let permission {
                self.dragPanel.show(for: permission)
            } else {
                self.dragPanel.hide()
                // The grant landed: the window comes to the Space the user is on, often System
                // Settings', so the user carries on without a hunt for it.
                if self.isOnScreen() { self.bringForward() }
            }
        }
        clock = Timer.scheduledTimer(withTimeInterval: Constants.wizardRecheckSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stop() {
        clock?.invalidate()
        clock = nil
        grants.onPendingGrant = { _ in }
        dragPanel.hide()
        subscriptions.removeAll()
    }

    /// Rechecks every capability now, as a window does when it comes forward.
    func recheck() {
        let capabilities = grants.capabilities
        Task { @MainActor in
            for capability in capabilities { await capability.recheck() }
        }
    }

    private func tick() {
        guard isOnScreen() else {
            grants.endPendingGrant()
            return
        }
        grants.tick()
        guard !isRechecking, !grants.permissions.allGranted else { return }
        isRechecking = true
        let capabilities = grants.capabilities
        Task { @MainActor in
            for capability in capabilities { await capability.recheck() }
            self.isRechecking = false
        }
    }
}
