import Observation
import SwiftUI

/// What the setup wizard shows and what it reaches (planning 0040): the step on screen, the
/// saved progress and the permissions as last seen, and the app's actions behind its buttons.
/// The step on screen is never saved: each launch works it out again from what is true then.
@MainActor
@Observable
final class SetupWizardModel {
    /// What the buttons reach. Confirming a step and finishing go through
    /// `OnboardingCoordinator`, the one writer of the saved progress.
    struct Actions {
        var complete: (OnboardingStep) -> Void = { _ in }
        var finish: () -> Void = {}
        /// Quits and reopens River onto the wizard; false when River couldn't, so the step
        /// offers the button instead.
        var reopen: () -> Bool = { false }
        var quit: () -> Void = {}
        /// Chooses a model, as Settings' Select does (`RiverSession.selectModel`).
        var selectModel: (String) -> Void = { _ in }
    }

    private(set) var step: OnboardingStep
    /// The saved progress; the coordinator sets it again after each save.
    var progress: OnboardingProgress
    private(set) var permissions: SetupPermissions
    /// The permission whose Grant opened System Settings, until it is granted or the step
    /// changes: what the drag panel is shown for.
    private(set) var pendingGrant: String? {
        didSet { if pendingGrant != oldValue { onPendingGrant(pendingGrant) } }
    }
    @ObservationIgnored let appState: AppState
    /// In the wizard's order: Microphone, Accessibility, Input Monitoring.
    @ObservationIgnored let capabilities: [any Capability]
    /// The models on this Mac, which the Model step's table reads.
    @ObservationIgnored let modelStore: ModelStore
    /// The Dictation shortcut step's recorder, with the hooks Settings' Dictate row has.
    @ObservationIgnored let dictationRecorder: ShortcutRecorderModel
    /// How the content appears when the window opens: the opening once, on the first open.
    @ObservationIgnored let opening: SetupOpening.Kind
    @ObservationIgnored private let actions: Actions
    /// Shows the drag panel for the permission named, or hides it for nil. Set by the window.
    @ObservationIgnored var onPendingGrant: (String?) -> Void = { _ in }
    @ObservationIgnored private var waitingSince: Date?
    @ObservationIgnored private var reopenTask: Task<Void, Never>?

    init(step: OnboardingStep, progress: OnboardingProgress, appState: AppState, capabilities: [any Capability],
         actions: Actions, modelStore: ModelStore = ModelStore(),
         dictationRecorder: ShortcutRecorderModel? = nil, opening: SetupOpening.Kind = .none) {
        self.step = step
        self.opening = opening
        self.progress = progress
        self.appState = appState
        self.capabilities = capabilities
        self.actions = actions
        self.modelStore = modelStore
        self.dictationRecorder = dictationRecorder ?? ShortcutRecorderModel(row: .dictate, hooks: .inert)
        permissions = SetupPermissions(opening: capabilities)
    }

    var footer: SetupWizardPresentation.Footer {
        SetupWizardPresentation.footer(step: step, permissions: permissions, modelState: appState.modelSelection.inUseState)
    }

    var permissionsNote: String? { SetupWizardPresentation.permissionsNote(permissions, pendingGrant: pendingGrant) }

    /// The steps column, with the shortcut and the mode as saved now.
    func steps(shortcut: Shortcut, mode: ActivationMode) -> [SetupWizardPresentation.Step] {
        let selection = appState.modelSelection
        let facts = SetupWizardPresentation.Facts(
            permissions: permissions, modelState: selection.inUseState,
            modelLabel: ModelCatalogue.option(named: selection.inUse)?.label ?? selection.inUse,
            downloadFraction: appState.downloadFraction, shortcut: ShortcutText.display(shortcut), mode: mode.label)
        return SetupWizardPresentation.steps(current: step, progress: progress, facts: facts)
    }

    /// The footer's primary button: Continue confirms the step on screen, and only that one,
    /// then shows the next; Reopen River and Done leave the window. Does nothing while the
    /// button is off.
    func performPrimary() {
        let footer = footer
        guard footer.isPrimaryEnabled else { return }
        switch footer.primary {
        case .next:
            actions.complete(step)
            if let next = step.next { show(next) }
        case .reopen:
            if !actions.reopen() { permissions.reopenFailed = true }
        case .done:
            actions.finish()
        }
    }

    /// Back to the Model step, from Try it while no model is chosen or the chosen one failed.
    func showModelStep() {
        show(.model)
    }

    /// Shows the step before. Nothing saved changes: a step confirmed stays confirmed.
    func back() {
        if let previous = step.previous { show(previous) }
    }

    /// The dev-build Skip (decision 12): passes Permissions and no other step, for a
    /// self-signed build that misreads its grants.
    func skipPermissions() {
        guard step == .permissions else { return }
        actions.complete(.permissions)
        show(.model)
    }

    func quit() {
        actions.quit()
    }

    func selectModel(_ name: String) {
        actions.selectModel(name)
    }

    /// The line under the model table: what the chosen model is doing, and what comes next.
    var modelNote: String {
        let selection = appState.modelSelection
        let label = ModelCatalogue.option(named: selection.inUse)?.label ?? selection.inUse
        return SetupWizardPresentation.modelNote(state: selection.inUseState, label: label)
    }

    /// A row's Grant: Microphone's shows the system's dialog; the others open System Settings
    /// on their list, with River's drag panel beside it.
    func grant(_ index: Int) {
        guard capabilities.indices.contains(index), permissions.permissions.indices.contains(index) else { return }
        let capability = capabilities[index]
        Task { await capability.requestGrant() }
        if permissions.permissions[index].grantsInSystemSettings { pendingGrant = permissions.permissions[index].name }
    }

    /// The capabilities' statuses now, in `capabilities`' order. A permission lost on a later
    /// step brings Permissions back: nothing after it works without all of them. Once every
    /// permission is granted and one needs River to reopen, River reopens by itself after a
    /// moment that shows why.
    func apply(statuses: [CapabilityStatus]) {
        let wereGranted = permissions.allGranted
        permissions = permissions.updating(statuses)
        if wereGranted && !permissions.allGranted { show(.permissions) }
        if let pendingGrant, permissions.permissions.contains(where: { $0.name == pendingGrant && $0.status == .granted }) {
            self.pendingGrant = nil
        }
        if permissions.needsReopen, !permissions.reopenFailed, reopenTask == nil {
            pendingGrant = nil
            reopenTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(Constants.wizardReopenDelaySeconds))
                guard let self, !Task.isCancelled, self.permissions.needsReopen else { return }
                if !self.actions.reopen() { self.permissions.reopenFailed = true }
            }
        }
    }

    /// The wizard's clock, about once a second: a permission asked for only if needed shows
    /// once the others have stayed granted without it for a while.
    func tick(now: Date = Date()) {
        guard permissions.waitsOnAskedIfNeeded, !permissions.showsAskedIfNeeded else {
            waitingSince = nil
            return
        }
        let since = waitingSince ?? now
        waitingSince = since
        if now.timeIntervalSince(since) >= Constants.wizardAskIfNeededSeconds { permissions.showsAskedIfNeeded = true }
    }

    // internal for testability — the snapshots show a Grant's note without opening System Settings.
    func setPendingGrantForTesting(_ permission: String?) {
        pendingGrant = permission
    }

    private func show(_ next: OnboardingStep) {
        step = next
        if next != .permissions { pendingGrant = nil }
    }
}

/// The setup wizard's content (planning 0040, The look): the steps down the left, where
/// Settings has its sections, and the step on screen on the right over the footer. The window
/// around it is native but for its three buttons, which are River's and all dimmed, since the
/// window cannot be closed.
struct SetupWizardView: View {
    let model: SetupWizardModel
    @Environment(\.colorScheme) private var colorScheme
    /// Whether the steps and the step on screen show: at once, or once the opening or the fade
    /// brings them in.
    @State private var isRevealed: Bool
    @State private var isOpeningOver: Bool

    init(model: SetupWizardModel) {
        self.model = model
        _isRevealed = State(initialValue: model.opening == .none)
        _isOpeningOver = State(initialValue: model.opening != .ripple)
    }

    var body: some View {
        let ink = SettingsInk(colorScheme)
        ZStack {
            // Under the content, which fades in over the still field once the mark has gone.
            if !isOpeningOver {
                SetupOpeningView(reveal: reveal) {
                    withAnimation(.easeOut(duration: Constants.wizardOpeningRevealSeconds)) { isOpeningOver = true }
                }
                .transition(.opacity)
            }
            HStack(spacing: 0) {
                SetupWizardSteps(model: model)
                    .frame(width: Constants.wizardRailWidth)
                    .background(ink.opacity(Constants.settingsRailTintOpacity))
                    .overlay(alignment: .trailing) { Rectangle().fill(ink.opacity(0.08)).frame(width: 1) }
                pane
            }
            .opacity(isRevealed ? 1 : 0)
            .allowsHitTesting(isRevealed)
            .accessibilityHidden(!isRevealed)
        }
        .onAppear {
            if model.opening == .fade { reveal(Constants.wizardResumeFadeSeconds) }
        }
        .font(.system(size: 13))
        .foregroundStyle(ink.color)
        .background(Color(nsColor: Palette.windowTint))
        .overlay(alignment: .topLeading) {
            WindowButtons(close: nil)
                .padding([.top, .leading], Constants.windowButtonInset)
        }
        // One fixed size (planning 0040, The look): the content never grows the window. The
        // window's size includes its title bar, so the size is set first and then runs under
        // the title bar; the other way round it was laid out below it and lost its bottom.
        .frame(width: Constants.wizardWindowSize.width, height: Constants.wizardWindowSize.height)
        .ignoresSafeArea()
    }

    private func reveal(_ seconds: Double) {
        withAnimation(.easeInOut(duration: seconds)) { isRevealed = true }
    }

    private var pane: some View {
        let ink = SettingsInk(colorScheme)
        return VStack(alignment: .leading, spacing: 0) {
            Text(model.step.label)
                .font(.system(size: 20, weight: .semibold))
                .tracking(-0.2)
                .accessibilityAddTraits(.isHeader)
            Text(Self.summary(of: model.step, threePermissions: model.permissions.showsAskedIfNeeded))
                .foregroundStyle(ink.secondary)
                .frame(maxWidth: 480, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
            Group {
                switch model.step {
                case .permissions: SetupPermissionsStep(model: model)
                case .model: SetupModelStep(model: model)
                case .shortcut: SetupShortcutStep(model: model)
                case .tryIt: SetupTryItStep(model: model)
                }
            }
            .padding(.top, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            SetupWizardFooter(model: model)
        }
        .padding(.top, Constants.settingsTitleBarHeight + Constants.wizardFirstLineOffset)
        .padding(.horizontal, 32)
    }

    // The line under each step's heading.
    private static func summary(of step: OnboardingStep, threePermissions: Bool) -> String {
        switch step {
        case .permissions where threePermissions:
            "On this Mac River needs three permissions: to hear you, to type at your cursor, and to notice your shortcut."
        case .permissions: "River needs two permissions: one to hear you, and one to type at your cursor and notice your shortcut."
        case .model: "River transcribes on this Mac with the model you pick. You can change it later in Settings."
        case .shortcut: "The key that starts and stops dictation in any app, and how you use it."
        case .tryIt: "One dictation to see that everything works. You can skip it."
        }
    }
}

/// The wizard's foot: Quit River written out at the left, since the window has no close button
/// and quitting is the one way out; Back and the step's primary button at the right.
private struct SetupWizardFooter: View {
    let model: SetupWizardModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let footer = model.footer
        HStack(spacing: 10) {
            Button("Quit River", action: model.quit)
                .buttonStyle(SetupWizardLinkStyle())
            // Dev builds only: a self-signed build can read a grant as missing, which would hold
            // the user on this step for good. A notarized build reads its grants reliably, so
            // the release pipeline compiles this out (planning 0005).
            #if !RIVER_RELEASE
            if footer.showsSkip {
                Button("Skip (already granted)", action: model.skipPermissions)
                    .buttonStyle(SetupWizardLinkStyle())
            }
            #endif
            Spacer(minLength: 0)
            if footer.showsBack {
                Button("Back", action: model.back)
                    .buttonStyle(SetupWizardButtonStyle())
            }
            Button(footer.primary.title, action: model.performPrimary)
                .buttonStyle(SetupWizardButtonStyle(isPrimary: true))
                .disabled(!footer.isPrimaryEnabled)
        }
        .frame(height: Constants.wizardFooterHeight)
        .overlay(alignment: .top) { Rectangle().fill(ink.opacity(0.08)).frame(height: 1) }
    }
}

/// The footer's buttons: River's bezel a little larger than in Settings, and the primary one
/// in solid ink, which in River's monochrome controls means the thing to do.
private struct SetupWizardButtonStyle: ButtonStyle {
    var isPrimary = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, isPrimary: isPrimary)
    }

    private struct Face: View {
        let configuration: Configuration
        let isPrimary: Bool
        @Environment(\.colorScheme) private var colorScheme
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            let ink = SettingsInk(colorScheme)
            let isLit = isEnabled && (isHovered || configuration.isPressed)
            let plate = isPrimary ? ink.opacity(isLit ? 0.86 : 1)
                : ink.opacity(!isEnabled ? 0.08 : configuration.isPressed ? 0.18 : isHovered ? 0.12 : 0.08)
            configuration.label
                .fontWeight(isPrimary ? .medium : .regular)
                .foregroundStyle(isPrimary ? Color(nsColor: Palette.windowTint) : ink.color)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minWidth: isPrimary ? 92 : nil)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(plate))
                .overlay {
                    if !isPrimary {
                        RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(ink.opacity(0.16), lineWidth: 0.5)
                    }
                }
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.38)
                .onHover { isHovered = $0 }
        }
    }
}

/// A plain text button: secondary ink, full ink under the pointer.
private struct SetupWizardLinkStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration)
    }

    private struct Face: View {
        let configuration: Configuration
        @Environment(\.colorScheme) private var colorScheme
        @State private var isHovered = false

        var body: some View {
            let ink = SettingsInk(colorScheme)
            configuration.label
                .foregroundStyle(isHovered || configuration.isPressed ? ink.color : ink.secondary)
                .padding(.horizontal, 4)
                .frame(height: 26)
                .contentShape(Rectangle())
                .onHover { isHovered = $0 }
        }
    }
}
