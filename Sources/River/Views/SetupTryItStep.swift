import SwiftUI

/// The wizard's last step, All set (planning 0040, decision 11): a field River types one trial
/// dictation into, with how to start it under the chosen shortcut and mode. It is reached with
/// setup complete and the model ready; the trial is offered, not required, and Done closes the
/// window. A model changed in Settings meanwhile dims the field, with a line for its progress. Built to come out cleanly: nothing
/// else reads this view or its words, so without it the step is Done alone.
struct SetupTryItStep: View {
    let model: SetupWizardModel
    @AppStorage(Settings.dictationShortcut.name)
    private var shortcut: Shortcut = Settings.dictationShortcut.defaultValue
    @AppStorage(Settings.activationMode.name)
    private var mode: ActivationMode = Settings.activationMode.defaultValue
    @State private var text = ""
    @FocusState private var isFocused: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let selection = model.appState.modelSelection
        let isReady = selection.inUseState == .ready
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            TextEditor(text: $text)
                .font(.system(size: 14))
                .scrollContentBackground(.hidden)
                .focused($isFocused)
                .padding(.vertical, 8)
                .padding(.horizontal, 9)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(Self.how(mode: mode, shortcut: ShortcutText.display(shortcut)))
                            .font(.system(size: 14))
                            .foregroundStyle(ink.opacity(0.55))
                            .padding(.vertical, 8)
                            .padding(.horizontal, 14)
                            .allowsHitTesting(false)
                    }
                }
                .frame(height: 132)
                .background(shape.fill(Color(nsColor: .textBackgroundColor).opacity(colorScheme == .dark ? 0.35 : 0.8)))
                .overlay(shape.strokeBorder(ink.opacity(0.22), lineWidth: 0.5))
                .opacity(isReady ? 1 : 0.55)
                .disabled(!isReady)
                .accessibilityLabel("Trial dictation")
            if isReady {
                Text(text.isEmpty ? Self.waitingForTrial : Self.afterTrial)
                    .font(.system(size: 11))
                    .foregroundStyle(ink.secondary)
                    .padding(.top, 10)
            } else {
                SetupModelWait(model: model, step: .tryIt)
                    .padding(.top, 14)
            }
        }
        .onAppear { isFocused = isReady }
        .onChange(of: isReady) { _, ready in if ready { isFocused = true } }
    }

    static let waitingForTrial = "River types here for this trial, and wherever your cursor is in any app."
    static let afterTrial = "That’s it. River types wherever your cursor is, in any app."

    /// How to start one dictation with this shortcut and mode, in the field until it is used.
    static func how(mode: ActivationMode, shortcut: String) -> String {
        switch mode {
        case .hold: "Hold \(shortcut), say a sentence, and release."
        case .singleTap: "Tap \(shortcut), say a sentence, and tap it again."
        case .doubleTap: "Double-tap \(shortcut), say a sentence, and tap it once."
        }
    }

}

/// The model's ring and what it is doing, on a step that waits for it: the shortcut's, whose
/// Continue opens once the model is ready, and the last one's trial, for a model changed in
/// Settings after setup. Go to Model where the user must act.
struct SetupModelWait: View {
    let model: SetupWizardModel
    let step: OnboardingStep
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let selection = model.appState.modelSelection
        let label = ModelCatalogue.option(named: selection.inUse)?.label ?? selection.inUse
        let fraction = model.appState.downloadProgress[selection.inUse]
        let phase: StatusRing.Phase? = switch selection.inUseState {
        case .downloading: .downloading
        case .loading: .preparing
        case .failed: .failed
        case .ready, .notChosen: nil
        }
        HStack(spacing: 12) {
            if let phase {
                ModelStatusLabel(model: selection.inUse, phase: phase, fraction: fraction, showsWords: false)
                    .accessibilityHidden(true)
            }
            Text(Self.waiting(state: selection.inUseState, label: label, fraction: fraction, step: step))
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            if selection.inUseState == .notChosen || selection.inUseState == .failed {
                Button("Go to Model", action: model.showModelStep)
                    .buttonStyle(RiverBezelButtonStyle())
            }
        }
        .padding(.vertical, 11)
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(ink.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(ink.opacity(0.12), lineWidth: 0.5))
    }

    /// What the model is doing while `step` waits for it, and what the wait holds back.
    static func waiting(state: ModelLoadState, label: String, fraction: Double?, step: OnboardingStep) -> String {
        let percent = Int(((fraction ?? 0) * 100).rounded(.down))
        let onShortcut = step == .shortcut
        return switch state {
        case .notChosen: "Pick a model first."
        case .downloading: onShortcut ? "\(label) is downloading, \(percent)%. Continue opens once it’s ready."
            : "\(label) is downloading, \(percent)%. You can try it as soon as it’s ready."
        case .loading: onShortcut ? "\(label) is getting ready. Continue opens in a moment."
            : "\(label) is getting ready. You can try it in a moment."
        case .failed: "\(label) couldn’t load."
        case .ready: ""
        }
    }
}
