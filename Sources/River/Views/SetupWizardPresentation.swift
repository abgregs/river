import Foundation

/// The permissions as the setup wizard's first step reads them (planning 0040, The permissions
/// step): which rows show, how many are granted, and whether River must reopen to use one.
/// Microphone and Accessibility always show. Input Monitoring shows only where macOS still
/// needs it once the others are granted: on macOS 27 an Accessibility grant also lets River
/// receive key presses, so it turns granted without a row.
struct SetupPermissions: Equatable {
    struct Permission: Equatable {
        var name: String
        /// What the row says River uses it for.
        var usage: String
        var status: CapabilityStatus
        /// Granted when the wizard opened, so this launch of River already uses it.
        var grantedAtOpen: Bool
        var needsRelaunchAfterGrant: Bool
        /// Shown only once every other permission is granted and this one still isn't.
        var askedOnlyIfNeeded = false
        /// Granted in System Settings, where River's drag panel helps; Microphone is the
        /// system's own dialog.
        var grantsInSystemSettings = true
    }

    var permissions: [Permission]
    /// Whether the permissions asked for only if needed are on screen. Set by the wizard once
    /// the others have been granted for `Constants.wizardAskIfNeededSeconds` and they still
    /// aren't, so the moment between an Accessibility grant and macOS's answer shows no row.
    var showsAskedIfNeeded = false
    /// Set when River could not reopen itself, so the button offers it.
    var reopenFailed = false

    /// The rows on screen.
    var shown: [Permission] { permissions.filter { !$0.askedOnlyIfNeeded || showsAskedIfNeeded } }
    var shownIndices: [Int] { permissions.indices.filter { !permissions[$0].askedOnlyIfNeeded || showsAskedIfNeeded } }

    var grantedCount: Int { shown.filter { $0.status == .granted }.count }
    /// Every permission River needs, shown or not: the one asked for only if needed still has
    /// to read granted, from macOS's answer.
    var allGranted: Bool { permissions.allSatisfy { $0.status == .granted } }
    /// How much of the step's ring is filled: one share for each row granted.
    var grantedFraction: Double { shown.isEmpty ? 1 : Double(grantedCount) / Double(shown.count) }

    /// Every other permission is granted and one asked for only if needed is not: the moment
    /// that, once it lasts, shows that row.
    var waitsOnAskedIfNeeded: Bool {
        permissions.filter { !$0.askedOnlyIfNeeded }.allSatisfy { $0.status == .granted }
            && permissions.contains { $0.askedOnlyIfNeeded && $0.status != .granted }
    }

    /// The rows granted since the wizard opened that River only uses once it reopens. A
    /// permission that turned granted without a row, as Input Monitoring does with
    /// Accessibility on macOS 27, came with a grant River uses at once, so it is not one.
    var waitingForReopen: [String] {
        shown.filter { $0.status == .granted && !$0.grantedAtOpen && $0.needsRelaunchAfterGrant }.map(\.name)
    }

    /// Whether River must reopen before setup goes on: only once every permission is granted,
    /// so River reopens once, not after each grant.
    var needsReopen: Bool { allGranted && !waitingForReopen.isEmpty }

    /// The statuses now, in `permissions`' order, each keeping what it was when the wizard opened.
    func updating(_ statuses: [CapabilityStatus]) -> SetupPermissions {
        var updated = self
        for (index, status) in statuses.enumerated() where updated.permissions.indices.contains(index) {
            updated.permissions[index].status = status
        }
        return updated
    }
}

extension SetupPermissions {
    /// Microphone's line: the grant also keeps the microphone ready between dictations
    /// (`Settings.keepMicrophoneReady`, on by default), and the user is told so before granting
    /// it (planning 0040, consent), with where to turn it off from the window they are in.
    static func microphoneUsage(_ place: PermissionGrants.Place) -> String {
        let turnOff = switch place {
        case .setup: "Settings can turn this off."
        case .settings: "You can turn this off in Dictation."
        }
        return "Hears you while you dictate, and stays ready while River is open so your first word isn’t cut off; nothing is saved until you press the key. \(turnOff)"
    }

    /// The permissions as the rows open: what is granted now is what this launch can use.
    @MainActor
    init(opening capabilities: [any Capability], place: PermissionGrants.Place = .setup) {
        permissions = capabilities.map {
            Permission(name: $0.displayName, usage: $0 is MicrophoneCapability ? Self.microphoneUsage(place) : $0.usageSummary,
                       status: $0.currentStatus, grantedAtOpen: $0.currentStatus == .granted,
                       needsRelaunchAfterGrant: $0.needsRelaunchAfterGrant,
                       askedOnlyIfNeeded: $0 is InputMonitoringCapability,
                       grantsInSystemSettings: !($0 is MicrophoneCapability))
        }
    }
}

extension OnboardingStep {
    var label: String {
        switch self {
        case .permissions: "Permissions"
        case .model: "Model"
        case .shortcut: "Dictation shortcut"
        case .tryIt: "Try it"
        }
    }

    /// The step's place, from 1: the number in its node.
    var number: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }

    var next: OnboardingStep? { Self.allCases.dropFirst(number).first }
    var previous: OnboardingStep? { Self.allCases.prefix(number - 1).last }
}

/// What the setup wizard shows (planning 0040 and its look): each step's node, name and line in
/// the steps column, and the footer's buttons. Pure, as `MenuBarPresentation` is: every state is
/// read from the saved progress, the permissions and the model, so the column cannot disagree
/// with them, and each rule is tested without a window.
enum SetupWizardPresentation {
    /// What the wizard reads besides the saved progress and the step on screen.
    struct Facts: Equatable {
        var permissions: SetupPermissions
        var modelState: ModelLoadState
        /// The model in use, by its catalogue label.
        var modelLabel: String
        /// How far the model in use has downloaded, 0 to 1; nil when River has no figure.
        var downloadFraction: Double?
        /// The dictation shortcut and the Start by mode, as Settings writes them.
        var shortcut: String
        var mode: String
    }

    enum Node: Equatable {
        /// An outlined number: a step not reached yet.
        case upcoming
        /// A stronger ring round the number: the step on screen.
        case current
        /// A filled circle with a check.
        case done
        /// Permissions while it is on screen: a ring round the number, filled by the share
        /// granted, as the model's ring fills with its download.
        case filling(Double)
        /// The model's status ring: round the number while it downloads or gets ready, round
        /// its exclamation mark once it couldn't load.
        case model(StatusRing.Phase)
    }

    struct Step: Equatable, Identifiable {
        let step: OnboardingStep
        let node: Node
        let isCurrent: Bool
        /// Under the name: what was chosen, or how far the step has got. Nil for no line.
        let detail: String?

        var id: OnboardingStep { step }
        /// A failed load: its line is akane, as its ring is.
        var isFailure: Bool { node == .model(.failed) }
        /// Whether the line down to the next step is the stronger one.
        var isDone: Bool { node == .done }

        /// What VoiceOver hears for the row.
        var spoken: String {
            let state: String? = switch node {
            case .done: "done"
            case .upcoming: nil
            case .current, .filling, .model: isCurrent ? "current step" : nil
            }
            return (["Step \(step.number)", step.label] + [detail, state].compactMap { $0 }).joined(separator: ", ")
        }
    }

    /// The steps column with `current` on screen.
    static func steps(current: OnboardingStep, progress: OnboardingProgress, facts: Facts) -> [Step] {
        OnboardingStep.allCases.map { step in
            let node = node(for: step, current: current, progress: progress, facts: facts)
            return Step(step: step, node: node, isCurrent: step == current, detail: detail(for: step, node: node, facts: facts))
        }
    }

    // A step shows as done only while what it set up still holds: a check on Permissions with
    // one since revoked, or on a model that is still downloading, would be a lie.
    private static func node(for step: OnboardingStep, current: OnboardingStep, progress: OnboardingProgress,
                             facts: Facts) -> Node {
        let isCurrent = step == current
        switch step {
        case .permissions:
            if isCurrent { return facts.permissions.grantedCount > 0 ? .filling(facts.permissions.grantedFraction) : .current }
            // The check comes with Continue, not with the last grant.
            return progress.completedSteps.contains(.permissions) && facts.permissions.allGranted ? .done : .upcoming
        case .model:
            // The model's ring shows on its own step and every later one, so the user who went
            // on while it downloads keeps it in view (decision 9).
            let isReached = current.number >= step.number
            switch facts.modelState {
            case .downloading: return isReached ? .model(.downloading) : .upcoming
            case .loading: return isReached ? .model(.preparing) : .upcoming
            case .failed: return isReached ? .model(.failed) : .upcoming
            case .ready: return isCurrent ? .current : .done
            case .notChosen: return isCurrent ? .current : .upcoming
            }
        case .shortcut:
            if isCurrent { return .current }
            return progress.completedSteps.contains(step) ? .done : .upcoming
        case .tryIt:
            return isCurrent ? .current : .upcoming
        }
    }

    private static func detail(for step: OnboardingStep, node: Node, facts: Facts) -> String? {
        switch (step, node) {
        case (.permissions, .filling):
            let permissions = facts.permissions
            let count = permissions.shown.count
            return permissions.grantedCount == count ? "All \(count) granted" : "\(permissions.grantedCount) of \(count) granted"
        case (.permissions, .done):
            return "Granted"
        case (.model, .model(.downloading)):
            return "Downloading \(Int(((facts.downloadFraction ?? 0) * 100).rounded(.down)))%"
        case (.model, .model(.preparing)):
            return "Getting ready"
        case (.model, .model(.failed)):
            return "Couldn’t load"
        case (.model, .current), (.model, .done):
            return facts.modelState == .ready ? facts.modelLabel : nil
        case (.shortcut, .done):
            return "\(facts.shortcut) · \(facts.mode)"
        default:
            return nil
        }
    }

    struct Footer: Equatable {
        enum Primary: Equatable {
            /// Continue: confirms the step and shows the next.
            case next
            /// Reopen River, on Permissions once a grant needs it.
            case reopen
            /// Done, on the last step.
            case done

            var title: String {
                switch self {
                case .next: "Continue"
                case .reopen: "Reopen River"
                case .done: "Done"
                }
            }
        }

        let primary: Primary
        let isPrimaryEnabled: Bool
        let showsBack: Bool
    }

    /// The footer with `step` on screen. The primary button is off until the step can complete:
    /// Permissions needs all three granted and in use, Model a choice, and Done a model that is
    /// ready, so onboarding never ends on a model that then fails (decision 3).
    static func footer(step: OnboardingStep, permissions: SetupPermissions, modelState: ModelLoadState) -> Footer {
        let (primary, isEnabled): (Footer.Primary, Bool) = switch step {
        // River reopens by itself when it needs to; the button offers it only when it couldn't.
        case .permissions: permissions.needsReopen && permissions.reopenFailed ? (.reopen, true)
            : (.next, permissions.allGranted && !permissions.needsReopen)
        case .model: (.next, modelState != .notChosen)
        case .shortcut: (.next, true)
        case .tryIt: (.done, modelState == .ready)
        }
        return Footer(primary: primary, isPrimaryEnabled: isEnabled, showsBack: step.previous != nil)
    }

    /// The line under the Model step's table, for the model in use and its state.
    static func modelNote(state: ModelLoadState, label: String) -> String {
        switch state {
        case .notChosen: "Sizes are downloads. Each model works entirely on this Mac once it is downloaded."
        case .downloading: "You can go on while it downloads. Setup finishes once the model is ready."
        case .loading: "Your Mac is getting \(label) ready, which it does once."
        case .ready: "\(label) is ready. You can change the model later in Settings."
        case .failed: "\(label) couldn’t load. Check your connection and try again, or pick another model."
        }
    }

    /// The note under the permissions, or nil for none. `pendingGrant` names the permission
    /// whose Grant opened System Settings, until it is granted. Only the setup wizard says that
    /// setup carries on.
    static func permissionsNote(_ permissions: SetupPermissions, pendingGrant: String?,
                                place: PermissionGrants.Place = .setup) -> String? {
        let inSetup = place == .setup
        if permissions.needsReopen {
            let names = permissions.waitingForReopen.joined(separator: " and ")
            if permissions.reopenFailed {
                return "River couldn’t reopen by itself. Reopen River to use \(names)" + (inSetup ? "; setup continues on this step." : ".")
            }
            return "\(names) is on. River is reopening to use it" + (inSetup ? ", and setup continues right here." : ".")
        }
        if let pendingGrant, permissions.permissions.contains(where: { $0.name == pendingGrant && $0.status != .granted }) {
            return "System Settings is open on \(pendingGrant). Switch River on in the list, or, if River isn’t there, drag it in from the panel beside the window. "
                + (inSetup ? "This step notices by itself." : "River notices by itself.")
        }
        if permissions.showsAskedIfNeeded, let needed = permissions.shown.first(where: { $0.askedOnlyIfNeeded && $0.status != .granted }) {
            return "This Mac also needs \(needed.name) before River can hear your shortcut."
        }
        return nil
    }
}
