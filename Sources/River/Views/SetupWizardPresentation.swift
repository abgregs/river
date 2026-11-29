import Foundation

/// The permissions as the setup wizard's first step reads them (planning 0040): how many are
/// granted, and whether River must reopen before it can use them.
struct SetupPermissions: Equatable {
    struct Permission: Equatable {
        var name: String
        var status: CapabilityStatus
        /// Granted when the wizard opened, so this launch of River already uses it.
        var grantedAtOpen: Bool
        var needsRelaunchAfterGrant: Bool
    }

    var permissions: [Permission]

    var grantedCount: Int { permissions.filter { $0.status == .granted }.count }
    var allGranted: Bool { grantedCount == permissions.count }
    /// How much of the step's ring is filled: a third for each of three.
    var grantedFraction: Double { permissions.isEmpty ? 1 : Double(grantedCount) / Double(permissions.count) }

    /// The permissions granted since the wizard opened that River only uses once it reopens.
    var waitingForReopen: [String] {
        permissions.filter { $0.status == .granted && !$0.grantedAtOpen && $0.needsRelaunchAfterGrant }.map(\.name)
    }

    /// Whether the step offers Reopen River in place of Continue: only once every permission is
    /// granted, so River reopens once, not after each grant.
    var needsReopen: Bool { allGranted && !waitingForReopen.isEmpty }

    /// The statuses now, each permission keeping what it was when the wizard opened.
    func updating(_ statuses: [CapabilityStatus]) -> SetupPermissions {
        var updated = self
        for (index, status) in statuses.enumerated() where updated.permissions.indices.contains(index) {
            updated.permissions[index].status = status
        }
        return updated
    }
}

extension SetupPermissions {
    /// The permissions as the wizard opens: what is granted now is what this launch can use.
    @MainActor
    init(opening capabilities: [any Capability]) {
        permissions = capabilities.map {
            Permission(name: $0.displayName, status: $0.currentStatus, grantedAtOpen: $0.currentStatus == .granted,
                       needsRelaunchAfterGrant: $0.needsRelaunchAfterGrant)
        }
    }
}

extension OnboardingStep {
    var label: String {
        switch self {
        case .permissions: "Permissions"
        case .model: "Model"
        case .shortcut: "Dictation shortcut"
        case .startBy: "Start by"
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
        case .shortcut, .startBy:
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
            let count = permissions.permissions.count
            return permissions.allGranted ? "All \(count) granted" : "\(permissions.grantedCount) of \(count) granted"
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
            return facts.shortcut
        case (.startBy, .done):
            return facts.mode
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
        /// The dev-build Skip, on Permissions while Continue is not offered (decision 12).
        let showsSkip: Bool
    }

    /// The footer with `step` on screen. The primary button is off until the step can complete:
    /// Permissions needs all three granted and in use, Model a choice, and Done a model that is
    /// ready, so onboarding never ends on a model that then fails (decision 3).
    static func footer(step: OnboardingStep, permissions: SetupPermissions, modelState: ModelLoadState) -> Footer {
        let (primary, isEnabled): (Footer.Primary, Bool) = switch step {
        case .permissions: permissions.needsReopen ? (.reopen, true) : (.next, permissions.allGranted)
        case .model: (.next, modelState != .notChosen)
        case .shortcut, .startBy: (.next, true)
        case .tryIt: (.done, modelState == .ready)
        }
        return Footer(primary: primary, isPrimaryEnabled: isEnabled, showsBack: step.previous != nil,
                      showsSkip: step == .permissions && !(primary == .next && isEnabled))
    }

    /// The line under the permissions once a grant needs River to reopen; nil otherwise.
    static func reopenLine(_ permissions: SetupPermissions) -> String? {
        guard permissions.needsReopen else { return nil }
        return "River needs to reopen to use \(permissions.waitingForReopen.joined(separator: " and ")). Setup continues from here."
    }
}
