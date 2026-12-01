import Observation
import os
import ServiceManagement
import SwiftUI

/// What the Settings window shows and what it reaches: the section on screen, whether a
/// permission is missing (the rail's badge), and the app's parts behind its rows.
@MainActor
@Observable
final class SettingsWindowModel {
    var section: SettingsSection = .shortcuts
    var permissionMissing = false
    @ObservationIgnored let appState: AppState
    @ObservationIgnored let capabilities: [any Capability]
    @ObservationIgnored let updater: UpdaterManager
    @ObservationIgnored let selectModel: (String) -> Void
    @ObservationIgnored let deleteModel: (String) throws -> Void
    /// The models on this Mac, which the Model section reads (planning 0038).
    @ObservationIgnored let modelStore: ModelStore
    /// One recorder per row that records a shortcut.
    @ObservationIgnored let recorders: [RiverShortcut: ShortcutRecorderModel]
    /// The Dictate row's recorder.
    var recorder: ShortcutRecorderModel { recorders[.dictate]! }

    init(appState: AppState, capabilities: [any Capability], updater: UpdaterManager,
         shortcutHooks: (RiverShortcut) -> ShortcutRecorderHooks, selectModel: @escaping (String) -> Void,
         deleteModel: @escaping (String) throws -> Void, modelStore: ModelStore) {
        self.appState = appState
        self.capabilities = capabilities
        self.updater = updater
        self.selectModel = selectModel
        self.deleteModel = deleteModel
        self.modelStore = modelStore
        recorders = Dictionary(uniqueKeysWithValues: [RiverShortcut.dictate, .pasteLast, .copyLast, .toggleLiveText].map {
            ($0, ShortcutRecorderModel(row: $0, hooks: shortcutHooks($0)))
        })
    }
}

/// The Settings window's content (planning 0036): the rail of sections on the left, ending on
/// the version line, and the chosen section on the right. The window around it is native,
/// but for its three buttons; this view draws River's tint, those buttons and its own
/// monochrome controls.
struct SettingsWindowView: View {
    @Bindable var model: SettingsWindowModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        HStack(spacing: 0) {
            SettingsRail(model: model)
                .frame(width: Constants.settingsRailWidth)
                .background(ink.opacity(Constants.settingsRailTintOpacity))
                .overlay(alignment: .trailing) { Rectangle().fill(ink.opacity(0.08)).frame(width: 1) }
            pane
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .font(.system(size: 13))
        .foregroundStyle(ink.color)
        .background(Color(nsColor: Palette.windowTint))
        .overlay(alignment: .topLeading) {
            WindowButtons { NSApp.keyWindow?.performClose(nil) }
                .padding([.top, .leading], Constants.windowButtonInset)
        }
        .ignoresSafeArea()
        // ⌘W closes the window. River is a menu bar app with no menu bar of its own, so no
        // File menu supplies it.
        .background {
            Button("Close") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
    }

    private var pane: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(model.section.label)
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 10)
            switch model.section {
            case .shortcuts: ShortcutsPane(appState: model.appState, recorders: model.recorders)
            case .dictation: DictationPane()
            case .model: ModelSectionView(appState: model.appState, store: model.modelStore, selectModel: model.selectModel,
                                          deleteModel: model.deleteModel)
            case .general: GeneralPane(updater: model.updater)
            case .permissions: PermissionsPane(capabilities: model.capabilities)
            }
        }
        .padding(.top, Constants.settingsTitleBarHeight + 12)
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
    }
}

private struct SettingsRail: View {
    @Bindable var model: SettingsWindowModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let ink = SettingsInk(colorScheme)
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(SettingsSection.allCases.enumerated()), id: \.element) { index, section in
                RailItem(section: section, isCurrent: model.section == section, badge: badge(for: section)) {
                    model.section = section
                }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
            }
            Spacer(minLength: 0)
            // The version line opens the standard About window, whose Credits name the models
            // and software River ships (planning 0036). The menu bar menu gains no item.
            Button(action: Self.showAbout) {
                HStack(spacing: 7) {
                    KawaMarkShape()
                        .fill(ink.secondary)
                        .frame(width: 14, height: 14)
                        .accessibilityHidden(true)
                    Text(Self.versionLine)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(ink.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the About window, with credits")
            .padding(.horizontal, 8)
        }
        .padding(.top, Constants.settingsTitleBarHeight + 8)
        .padding(.horizontal, 10)
        .padding(.bottom, 14)
    }

    // Permissions while one is missing; Shortcuts while the dictation shortcut fails to
    // register, so it does nothing (planning 0036, Conflicts).
    private func badge(for section: SettingsSection) -> String? {
        switch section {
        case .permissions where model.permissionMissing: "A permission is missing"
        case .shortcuts where model.appState.isAnyShortcutFailing: "A shortcut is not working"
        default: nil
        }
    }

    static func showAbout() {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.paragraphSpacing = 2
        let credits = NSAttributedString(
            string: Credits.aboutText(models: Constants.curatedModels),
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.labelColor,
                         .paragraphStyle: paragraph])
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    static var versionLine: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "River \(short) (\(build))"
    }
}

private struct RailItem: View {
    let section: SettingsSection
    let isCurrent: Bool
    /// The badge's spoken meaning; nil for no badge.
    let badge: String?
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        let ink = SettingsInk(colorScheme)
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: section.symbolName)
                    .font(.system(size: 13))
                    .foregroundStyle(isCurrent ? ink.color : ink.opacity(0.7))
                    .frame(width: 20)
                Text(section.label)
                    .fontWeight(isCurrent ? .medium : .regular)
                    .foregroundStyle(isCurrent ? ink.color : ink.opacity(0.86))
                Spacer(minLength: 0)
                if let badge {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 11))
                        .accessibilityLabel(badge)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(ink.opacity(isCurrent ? 0.1 : isHovered ? 0.05 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

// MARK: - Sections

private struct ShortcutsPane: View {
    let appState: AppState
    let recorders: [RiverShortcut: ShortcutRecorderModel]
    @AppStorage(Settings.dictationShortcut.name)
    private var dictationShortcut: Shortcut = Settings.dictationShortcut.defaultValue
    @AppStorage(Settings.pasteLastShortcut.name)
    private var pasteLastShortcut: Shortcut = Settings.pasteLastShortcut.defaultValue
    @AppStorage(Settings.copyLastShortcut.name)
    private var copyLastShortcut: Shortcut = Settings.copyLastShortcut.defaultValue
    @AppStorage(Settings.liveTextShortcut.name)
    private var liveTextShortcut: Shortcut = Settings.liveTextShortcut.defaultValue
    @AppStorage(Settings.activationMode.name)
    private var activationMode: ActivationMode = Settings.activationMode.defaultValue
    @Environment(\.colorScheme) private var colorScheme

    private var isBusy: Bool { appState.state != .idle }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ShortcutRow(recorder: recorders[.dictate]!, saved: dictationShortcut, appState: appState, divider: false)
            // Off during a dictation, as the shortcut rows are: a mode changed mid-recording would
            // need a notice, and the floating UI no longer shows one (maintainer, 2026-11-24).
            SettingsRow(label: "Start by", description: Text(isBusy ? RecorderLine.busy.text : activationMode.description)) {
                RiverSegmentedChoice(title: "Start by",
                                     options: ActivationMode.allCases.map { ($0, $0.label) },
                                     selection: $activationMode)
                    .disabled(isBusy)
                    .help(isBusy ? RecorderLine.busy.text : "")
            }
            cancelRow
            ShortcutRow(recorder: recorders[.pasteLast]!, saved: pasteLastShortcut, appState: appState)
            ShortcutRow(recorder: recorders[.copyLast]!, saved: copyLastShortcut, appState: appState)
            ShortcutRow(recorder: recorders[.toggleLiveText]!, saved: liveTextShortcut, appState: appState)
        }
        .onAppear { for (row, recorder) in recorders { recorder.refresh(saved: saved(row)) } }
        .onDisappear { for recorder in recorders.values { recorder.stop() } }
    }

    private func saved(_ row: RiverShortcut) -> Shortcut? {
        switch row {
        case .dictate: dictationShortcut
        case .pasteLast: pasteLastShortcut
        case .copyLast: copyLastShortcut
        case .toggleLiveText: liveTextShortcut
        case .cancelRecording: nil
        }
    }

    // The keys that cancel a recording (planning 0036, Cancel recording): fn, or Esc while a
    // recording runs. They are fixed, so the row has no Record button, and an empty button
    // column keeps the keys in line with the other rows'.
    private var cancelRow: some View {
        let keys = RiverShortcut.cancelKeys
        return SettingsRow(label: RiverShortcut.cancelRecording.label) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    ForEach(Array(keys.enumerated()), id: \.offset) { index, key in
                        if index > 0 { Text("or").foregroundStyle(SettingsInk(colorScheme).secondary) }
                        ShortcutChip(keys: ShortcutText.keys(key))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(keys.map { ShortcutText.spoken($0) }.joined(separator: " or "))
                Color.clear.frame(width: ShortcutRecorderControl.buttonWidth, height: 1)
            }
        }
    }
}

/// A shortcut and its Record button (planning 0036, The recorder). The line under the row
/// says how to record and why a shortcut was refused while recording; otherwise that the
/// shortcut is unavailable during a dictation, does nothing, or is one macOS also uses.
private struct ShortcutRow: View {
    let recorder: ShortcutRecorderModel
    let saved: Shortcut
    let appState: AppState
    var divider = true
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isBusy = appState.state != .idle
        SettingsRow(label: recorder.row.label,
                    description: ShortcutRecorderLine.line(recorder: recorder, appState: appState, isBusy: isBusy)
                        .map { ShortcutRecorderLine.text($0, ink: SettingsInk(colorScheme)) },
                    divider: divider) {
            ShortcutRecorderControl(recorder: recorder, saved: saved, isBusy: isBusy)
        }
    }
}

/// A shortcut's outline and its Record button, as Settings' shortcut rows draw them; the setup
/// wizard's Dictation shortcut step draws the same (planning 0040, The look).
struct ShortcutRecorderControl: View {
    static let buttonWidth: Double = 70

    let recorder: ShortcutRecorderModel
    let saved: Shortcut
    let isBusy: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shakes = 0.0

    var body: some View {
        let label = recorder.row.label
        HStack(spacing: 8) {
            chip
                .modifier(RefusalShake(animatableData: shakes))
                .onChange(of: recorder.refusals) { _, count in
                    withAnimation(reduceMotion ? nil : .timingCurve(0.3, 0, 0.3, 1, duration: 0.32)) { shakes = Double(count) }
                }
            Button(action: recorder.toggle) {
                Text(recorder.isRecording ? "Cancel" : "Record")
                    .frame(minWidth: Self.buttonWidth - 20)
            }
            .buttonStyle(RiverBezelButtonStyle())
            .disabled(isBusy)
            .help(isBusy ? RecorderLine.busy.text : "")
            .accessibilityLabel(recorder.isRecording ? "Cancel recording the \(label) shortcut" : "Record the \(label) shortcut")
            .background {
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { recorder.buttonFrame = proxy.frame(in: .global) }
                        .onChange(of: proxy.frame(in: .global)) { _, frame in recorder.buttonFrame = frame }
                }
            }
        }
    }

    // One chip in every phase: a save animates from the recording outline it already shows.
    // A chip per phase would be a new view at each change, starting at its end state.
    private var chip: some View {
        let shown: (keys: ShortcutText.Keys, look: ShortcutChip.Look, label: String) = switch recorder.phase {
        case .recording: (recorder.tried ?? ShortcutText.keys(recorder.held), .recording, "Recording")
        case .saving(let shortcut): (ShortcutText.keys(shortcut), .saving, ShortcutText.spoken(shortcut))
        case .idle: (ShortcutText.keys(saved), .saved, ShortcutText.spoken(saved))
        }
        return ShortcutChip(keys: shown.keys, look: shown.look, isTried: recorder.tried != nil, startedAt: recorder.startedAt)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(shown.label)
    }
}

/// The line under a shortcut's outline, in Settings and in the setup wizard.
@MainActor
enum ShortcutRecorderLine {
    static func line(recorder: ShortcutRecorderModel, appState: AppState, isBusy: Bool) -> RecorderLine? {
        if recorder.isRecording { return recorder.line }
        if isBusy { return .busy }
        if let registration = appState.shortcutRegistrations[recorder.row], let failure = RecorderLine.notWorking(registration) {
            return failure
        }
        return recorder.isSystemShortcut ? .macOSAlsoUses : nil
    }

    // A refusal, a warning and a failure are full ink, each with its own symbol, so they differ
    // without color; a hint stays at the description's strength.
    static func text(_ line: RecorderLine, ink: SettingsInk) -> Text {
        let symbol: String? = switch line.kind {
        case .hint: nil
        case .refusal: "exclamationmark.circle"
        case .warning: "info.circle"
        case .failure: "exclamationmark.triangle"
        }
        guard let symbol else { return Text(line.text) }
        return (Text(Image(systemName: symbol)) + Text(" ") + Text(line.text)).foregroundColor(ink.color)
    }
}

private struct DictationPane: View {
    @AppStorage(Settings.playFeedbackSounds.name)
    private var playFeedbackSounds: Bool = Settings.playFeedbackSounds.defaultValue
    @AppStorage(Settings.keepMicrophoneReady.name)
    private var keepMicrophoneReady: Bool = Settings.keepMicrophoneReady.defaultValue

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(label: "Play sounds when dictation starts and stops", divider: false) {
                Toggle("Play sounds when dictation starts and stops", isOn: $playFeedbackSounds).labelsHidden()
            }
            SettingsRow(label: "Keep the microphone ready",
                        description: Text("Your first word isn’t cut off. The microphone indicator stays on while River is open and able to dictate. When off, River opens the microphone only while you dictate.")) {
                Toggle("Keep the microphone ready", isOn: $keepMicrophoneReady).labelsHidden()
            }
        }
        .toggleStyle(RiverSwitchStyle())
    }
}

private struct GeneralPane: View {
    let updater: UpdaterManager
    @AppStorage(Settings.launchAtLogin.name)
    private var launchAtLogin: Bool = Settings.launchAtLogin.defaultValue
    @State private var checksAutomatically: Bool?
    private let logger = Logger(subsystem: Constants.loggingSubsystem, category: "app")

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SettingsRow(label: "Open River at login", divider: false) {
                Toggle("Open River at login", isOn: $launchAtLogin).labelsHidden()
                    .onChange(of: launchAtLogin) { _, enabled in updateLaunchAtLogin(enabled) }
            }
            // Release builds only: a dev build never starts the updater, so it has no value.
            if let checks = checksAutomatically {
                SettingsRow(label: "Check for updates automatically") {
                    Toggle("Check for updates automatically", isOn: Binding(
                        get: { checks },
                        set: { updater.setAutomaticallyChecksForUpdates($0); checksAutomatically = $0 }
                    )).labelsHidden()
                }
            }
        }
        .toggleStyle(RiverSwitchStyle())
        .onAppear { checksAutomatically = updater.automaticallyChecksForUpdates }
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            logger.info("Launch at login \(enabled ? "registered" : "unregistered", privacy: .public)")
        } catch {
            logger.error("Launch at login update failed: \(LogRedaction.redactUserPaths(error.localizedDescription), privacy: .public)")
        }
    }
}

private struct PermissionsPane: View {
    let capabilities: [any Capability]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(capabilities.enumerated()), id: \.offset) { index, capability in
                PermissionRow(capability: capability, divider: index > 0)
            }
        }
    }
}

private struct PermissionRow: View {
    let capability: any Capability
    let divider: Bool
    @State private var status: CapabilityStatus
    @Environment(\.colorScheme) private var colorScheme

    init(capability: any Capability, divider: Bool) {
        self.capability = capability
        self.divider = divider
        _status = State(initialValue: capability.currentStatus)
    }

    var body: some View {
        let ink = SettingsInk(colorScheme)
        SettingsRow(label: capability.displayName, description: Text(capability.usageSummary), divider: divider) {
            if status == .granted {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .medium))
                    Text("Granted")
                }
                .foregroundStyle(ink.secondary)
                .accessibilityElement(children: .combine)
            } else {
                Button("Open System Settings…") { capability.openSystemSettings() }
                    .buttonStyle(RiverBezelButtonStyle())
            }
        }
        .onReceive(capability.status) { status = $0 }
    }
}
