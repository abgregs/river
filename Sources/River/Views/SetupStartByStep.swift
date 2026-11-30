import SwiftUI

/// The wizard's fourth step (planning 0040, Steps; the look's Start by): Hold, Tap and
/// Double-tap as three described choices, where Settings has a segmented control, since a
/// first-time user reads all three before picking. It writes `Settings.activationMode`, as
/// Settings' control does, and is off during a dictation, as that control is.
struct SetupStartByStep: View {
    let model: SetupWizardModel
    @AppStorage(Settings.activationMode.name)
    private var mode: ActivationMode = Settings.activationMode.defaultValue
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let isBusy = model.appState.state != .idle
        VStack(alignment: .leading, spacing: 8) {
            ForEach(ActivationMode.allCases, id: \.self) { choice in
                SetupChoice(title: choice.label, description: choice.description, isSelected: choice == mode) {
                    mode = choice
                }
            }
            .disabled(isBusy)
            Text(isBusy ? RecorderLine.busy.text : Self.cancelLine)
                .font(.system(size: 11))
                .foregroundStyle(ink.secondary)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Start by")
    }

    // The keys Settings' Cancel recording row shows.
    static var cancelLine: String {
        "Cancel a recording with \(RiverShortcut.cancelKeys.map { ShortcutText.display($0) }.joined(separator: " or "))."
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
