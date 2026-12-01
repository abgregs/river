import SwiftUI

/// The wizard's third step (planning 0040, Steps; the look's Dictation shortcut): the key that
/// starts dictation and how it starts, one decision in two parts, as Settings' first two rows.
/// The shortcut is in its outline with Record, exactly as Settings' Dictate row draws them,
/// through the same recorder hooks, so a shortcut recorded here is the one Settings shows. Start
/// by is Hold, Tap and Double-tap as three described choices, where Settings has a segmented
/// control, since a first-time user reads all three before picking; it writes
/// `Settings.activationMode`, as that control does, and is off during a dictation, as it is.
/// Continue keeps both and finishes setup, so it waits for the model, and the step shows what
/// the model is doing until then (planning 0040, 2026-12-01).
struct SetupShortcutStep: View {
    let model: SetupWizardModel
    @AppStorage(Settings.dictationShortcut.name)
    private var shortcut: Shortcut = Settings.dictationShortcut.defaultValue
    @AppStorage(Settings.activationMode.name)
    private var mode: ActivationMode = Settings.activationMode.defaultValue
    @Environment(\.colorScheme) private var colorScheme

    static let hint = "Keep this one, or record a single modifier key or a combination."

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let recorder = model.dictationRecorder
        let isBusy = model.appState.state != .idle
        VStack(alignment: .leading, spacing: 22) {
            part("Shortcut") {
                ShortcutRecorderControl(recorder: recorder, saved: shortcut, isBusy: isBusy)
                under(ShortcutRecorderLine.line(recorder: recorder, appState: model.appState, isBusy: isBusy)
                    .map { ShortcutRecorderLine.text($0, ink: ink) } ?? Text(Self.hint), ink: ink)
            }
            part("Start by") {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(ActivationMode.allCases, id: \.self) { choice in
                        SetupChoice(title: choice.label, description: choice.description, isSelected: choice == mode) {
                            mode = choice
                        }
                    }
                }
                .disabled(isBusy)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Start by")
                under(Text(Self.startByLine), ink: ink)
            }
            if model.appState.modelSelection.inUseState != .ready {
                SetupModelWait(model: model, step: .shortcut)
            }
        }
        .onAppear { recorder.refresh(saved: shortcut) }
        .onDisappear { recorder.stop() }
    }

    // The keys Settings' Cancel recording row shows.
    static var startByLine: String {
        let keys = RiverShortcut.cancelKeys.map { ShortcutText.display($0) }.joined(separator: " or ")
        return "Cancel a recording with \(keys). You can change both later in Settings."
    }

    // One part of the step: its name, then what it holds.
    private func part(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .fontWeight(.medium)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 8)
            content()
        }
    }

    // The line under a part, as Settings writes a row's description.
    private func under(_ text: Text, ink: SettingsInk) -> some View {
        text
            .font(.system(size: 11))
            .lineSpacing(1)
            .foregroundStyle(ink.secondary)
            .frame(maxWidth: 480, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
    }
}

/// One described choice: a radio dot, the choice's name and its line, on a plate that the
/// chosen one fills and outlines in ink.
private struct SetupChoice: View {
    let title: String
    let description: String
    let isSelected: Bool
    let choose: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button(action: choose) {
            HStack(alignment: .top, spacing: 12) {
                Circle()
                    .strokeBorder(ink.opacity(isSelected ? 1 : 0.4), lineWidth: 1)
                    .frame(width: 16, height: 16)
                    .overlay { if isSelected { Circle().fill(ink.color).frame(width: 8, height: 8) } }
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).fontWeight(.medium)
                    Text(description)
                        .font(.system(size: 12))
                        .foregroundStyle(ink.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .background(shape.fill(ink.opacity(isSelected ? 0.07 : isHovered ? 0.04 : 0)))
            .overlay(shape.strokeBorder(ink.opacity(isSelected ? 0.5 : 0.14), lineWidth: isSelected ? 1 : 0.5))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityHint(description)
    }
}
