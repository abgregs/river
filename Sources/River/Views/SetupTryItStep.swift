import SwiftUI

/// The wizard's last step (planning 0040, decision 11; the look's Try it): a field River types
/// one trial dictation into, with how to start it under the chosen shortcut and mode. The trial
/// is offered, not required: Done waits only for the model to be ready. While it isn't, the
/// field is dimmed and a line shows the model's progress. Built to come out cleanly: nothing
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
                notReady(selection, ink: ink)
                    .padding(.top, 14)
            }
        }
        .onAppear { isFocused = isReady }
        .onChange(of: isReady) { _, ready in if ready { isFocused = true } }
    }

    // The model's ring and what it is doing; Go to Model where the user must act.
    private func notReady(_ selection: ModelSelection, ink: SettingsInk) -> some View {
        let label = ModelCatalogue.option(named: selection.inUse)?.label ?? selection.inUse
        let fraction = model.appState.downloadProgress[selection.inUse]
        let phase: StatusRing.Phase? = switch selection.inUseState {
        case .downloading: .downloading
        case .loading: .preparing
        case .failed: .failed
        case .ready, .notChosen: nil
        }
        return HStack(spacing: 12) {
            if let phase {
                ModelStatusLabel(model: selection.inUse, phase: phase, fraction: fraction, showsWords: false)
                    .accessibilityHidden(true)
            }
            Text(Self.waiting(state: selection.inUseState, label: label, fraction: fraction))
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

    static let waitingForTrial = "River types here for this trial. After setup it types wherever your cursor is."
    static let afterTrial = "That’s it. River types wherever your cursor is, in any app."

    /// How to start one dictation with this shortcut and mode, in the field until it is used.
    static func how(mode: ActivationMode, shortcut: String) -> String {
        switch mode {
        case .hold: "Hold \(shortcut), say a sentence, and release."
        case .singleTap: "Tap \(shortcut), say a sentence, and tap it again."
        case .doubleTap: "Double-tap \(shortcut), say a sentence, and tap it once."
        }
    }

    /// What the model is doing while the trial waits for it.
    static func waiting(state: ModelLoadState, label: String, fraction: Double?) -> String {
        switch state {
        case .notChosen: "Pick a model first."
        case .downloading: "\(label) is downloading, \(Int(((fraction ?? 0) * 100).rounded(.down)))%. You can try it as soon as it’s ready."
        case .loading: "\(label) is getting ready. You can try it in a moment."
        case .failed: "\(label) couldn’t load."
        case .ready: ""
        }
    }
}
