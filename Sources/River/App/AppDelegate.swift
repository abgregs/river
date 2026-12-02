import AppKit
import Foundation
import SwiftUI
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: Constants.loggingSubsystem, category: "app")

    let accessibility = AccessibilityCapability()
    let microphone = MicrophoneCapability()
    let inputMonitoring = InputMonitoringCapability()
    let settings = SettingsStore()
    let system = SystemAvailabilityMonitor()
    let hotKeys = HotKeyRegistry()
    // Lazy so the manager loads the persisted `selectedModel` (planning 0021) at
    // launch, not the compile-time default — otherwise a user who picked a different
    // model would load `small.en` first and immediately reload on the startup
    // subscription emission. `settings` is a stored property, so this must be lazy to
    // read it during construction. Before onboarding is complete the model is the one the
    // wizard saved, or none: nothing downloads until the user chooses (planning 0040).
    private(set) lazy var transcription: TranscriptionManager = {
        let launch = onboarding.progress.launchModel(savedModel: settings.value(for: Settings.selectedModel))
        return TranscriptionManager(modelName: launch.name, isChosen: launch.isChosen)
    }()
    let appState = AppState()

    private(set) lazy var session: RiverSession = {
        RiverSession(
            accessibility: accessibility,
            microphone: microphone,
            inputMonitoring: inputMonitoring,
            hotkey: HotkeyManager(
                inputMonitoring: inputMonitoring,
                hotKeys: hotKeys,
                initialShortcut: settings.value(for: Settings.dictationShortcut),
                initialMode: settings.value(for: Settings.activationMode)
            ),
            audio: AudioCaptureManager(microphone: microphone),
            textInsertion: TextInsertionManager(accessibility: accessibility),
            transcription: transcription,
            settings: settings,
            system: system
        )
    }()

    var capabilities: [any Capability] { [accessibility, microphone, inputMonitoring] }

    private(set) lazy var onboarding: OnboardingCoordinator = {
        OnboardingCoordinator(
            capabilities: capabilities, settings: settings,
            isModelDownloaded: { [unowned self] in self.transcription.store.isDownloaded($0) },
            appState: appState,
            wizardCapabilities: [microphone, accessibility, inputMonitoring],
            presenter: WindowOnboardingPresenter(showSettings: { [unowned self] in self.settingsWindow.show() }),
            reach: reach
        )
    }()

    private(set) lazy var recordingIndicator: RecordingIndicatorCoordinator = {
        RecordingIndicatorCoordinator(appState: appState)
    }()

    private(set) lazy var soundFeedback: SoundFeedbackController = {
        SoundFeedbackController(appState: appState, settings: settings)
    }()

    let updater = UpdaterManager()

    private(set) lazy var settingsWindow: SettingsWindowController = {
        SettingsWindowController(appState: appState, capabilities: [microphone, accessibility, inputMonitoring],
                                 updater: updater, reach: reach)
    }()

    // What the Settings window and the setup wizard reach (`WindowReach`): built from closures
    // alone, so building it reads no other part, and each part is read when a window uses it.
    private(set) lazy var reach = WindowReach(
        selectModel: { [weak self] model in self?.session.selectModel(model) },
        deleteModel: { [weak self] model in try self?.session.deleteModel(model) },
        modelStore: { [unowned self] in self.transcription.store },
        shortcutHooks: { [unowned self] row in self.shortcutHooks(for: row) }
    )

    // A row's recorder reach (planning 0036, The recorder): River's shortcuts through the
    // session, never past it, and the row's setting through the store.
    private func shortcutHooks(for row: RiverShortcut) -> ShortcutRecorderHooks {
        ShortcutRecorderHooks(
            pause: { [weak self] in self?.session.pauseShortcuts() ?? false },
            resume: { [weak self] in self?.session.resumeShortcuts() },
            check: { [weak self] in self?.session.availability(of: $0, for: row) ?? .available },
            save: { [weak self] shortcut in self?.save(shortcut, for: row) }
        )
    }

    private func save(_ shortcut: Shortcut, for row: RiverShortcut) {
        switch row {
        case .dictate: settings.setValue(shortcut, for: Settings.dictationShortcut)
        case .pasteLast: settings.setValue(shortcut, for: Settings.pasteLastShortcut)
        case .copyLast: settings.setValue(shortcut, for: Settings.copyLastShortcut)
        case .toggleLiveText: settings.setValue(shortcut, for: Settings.liveTextShortcut)
        case .cancelRecording: break
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.info("Application did finish launching")
        // Before anything reads the dictation shortcut: `session` is built on first use.
        settings.migrateActivationKeyCode()
        appState.bind(to: session)
        appState.bind(transcription: transcription)
        appState.bind(microphone: microphone)
        onboarding.start(modelSelection: transcription.selection)
        recordingIndicator.start()
        soundFeedback.start()
        updater.start()
        settingsWindow.start()
        Task { @MainActor in
            do { try await session.start() }
            catch { logger.error("Failed to start session: \(LogRedaction.redactUserPaths(error.localizedDescription), privacy: .public)") }
            for capability in capabilities { await capability.recheck() }
            onboarding.completeExistingInstall()
            onboarding.presentIfNeeded()
        }
        // Model load is fire-and-forget on its own schedule (per the architecture:
        // "Default model loads on launch, not blocking the session"). With no model chosen
        // yet it does nothing; otherwise it loads the copy on disk, or downloads it.
        Task { @MainActor in
            try? await transcription.loadModel()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Task { @MainActor in await session.stop() }
    }
}
