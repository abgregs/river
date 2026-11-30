import SwiftUI

/// The wizard's third step (planning 0040, Steps; the look's Dictation shortcut): the shortcut
/// in its outline with Record, exactly as Settings' Dictate row draws them, through the same
/// recorder hooks, so a shortcut recorded here is the one Settings shows. Continue keeps it.
struct SetupShortcutStep: View {
    let model: SetupWizardModel
    @AppStorage(Settings.dictationShortcut.name)
    private var shortcut: Shortcut = Settings.dictationShortcut.defaultValue
    @Environment(\.colorScheme) private var colorScheme

    static let hint = "Keep this one, or record a single modifier key or a combination. You can change it later in Settings."

    var body: some View {
        let ink = SettingsInk(colorScheme)
        let recorder = model.dictationRecorder
        let isBusy = model.appState.state != .idle
        VStack(alignment: .leading, spacing: 0) {
            ShortcutRecorderControl(recorder: recorder, saved: shortcut, isBusy: isBusy)
            (ShortcutRecorderLine.line(recorder: recorder, appState: model.appState, isBusy: isBusy)
                .map { ShortcutRecorderLine.text($0, ink: ink) } ?? Text(Self.hint))
                .font(.system(size: 11))
                .lineSpacing(1)
                .foregroundStyle(ink.secondary)
                .frame(maxWidth: 480, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .onAppear { recorder.refresh(saved: shortcut) }
        .onDisappear { recorder.stop() }
    }
}
