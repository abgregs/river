import AppKit
import Carbon.HIToolbox
import SwiftUI
import Testing
@testable import River

/// Renders the Settings window's content, each section and each state of the shortcut recorder
/// in Light and Dark, to PNGs for the side-by-side check against the settings panel study
/// (round 14) and the shortcut recorder study (round 8), and for PR screenshots. Env-gated like
/// the indicator snapshots: the normal suite never writes files. The window's frame, buttons
/// and shadow are macOS's and are not in the image.
@Suite("Settings window snapshots", .enabled(if: ProcessInfo.processInfo.environment["RIVER_SNAPSHOT_DIR"] != nil))
@MainActor
struct SettingsWindowSnapshotTests {
    @Test("write each section, 2x, on light and dark appearance")
    func writeSnapshots() async throws {
        let directory = try snapshotDirectory()
        let microphone = MicrophoneCapability()
        microphone.setStatusForTesting(.granted)
        let inputMonitoring = InputMonitoringCapability()
        inputMonitoring.setStatusForTesting(.granted)
        let accessibility = AccessibilityCapability()
        accessibility.setStatusForTesting(.denied)
        let appState = AppState()
        // The rows that read as downloaded, whatever this Mac has: the default, in use, and
        // Whisper Base, whose ⋯ the hovered shot shows.
        let loader = FakeModelLoader()
        loader.downloaded = [Constants.defaultModel, "openai_whisper-base.en"]
        let transcription = TranscriptionManager.withFake(loader)
        transcription.setModelLoadStateForTesting(.ready)
        appState.bind(transcription: transcription)
        let model = SettingsWindowModel(appState: appState, capabilities: [microphone, accessibility, inputMonitoring],
                                        updater: UpdaterManager(), shortcutHooks: { _ in .inert }, selectModel: { _ in },
                                        deleteModel: { _ in }, modelStore: transcription.store)
        model.permissionMissing = true
        // Each section, then the Model section with a choice waiting for a dictation to end,
        // and with a switch that failed.
        let shots = SettingsSection.allCases.map { ($0, $0.rawValue) }
            + [(.model, "model-waiting"), (.model, "model-switch-failed"),
               (.model, "model-downloading"), (.model, "model-preparing"), (.model, "model-failed")]
        for (section, shot) in shots {
            model.section = section
            if shot == "model-waiting" {
                appState.apply(modelSelection: ModelSelection(
                    inUse: transcription.currentSelection.inUse, inUseState: .ready,
                    next: ModelSwitch(target: "openai_whisper-base.en", phase: .ready)))
            }
            if shot == "model-switch-failed" {
                loader.failing = ["openai_whisper-large-v3-v20240930_turbo"]
                await transcription.switchModel(to: "openai_whisper-large-v3-v20240930_turbo")
            }
            // The model in use's own load (planning 0004): the status ring and its words, and
            // the recording a failed load kept.
            let inUse = transcription.currentSelection.inUse
            if shot == "model-downloading" {
                appState.apply(modelSelection: ModelSelection(inUse: inUse, inUseState: .downloading, next: nil))
                appState.apply(downloadProgress: [inUse: 0.62])
            }
            if shot == "model-preparing" {
                appState.apply(modelSelection: ModelSelection(inUse: inUse, inUseState: .loading, next: nil))
                appState.apply(downloadProgress: [:])
            }
            if shot == "model-failed" {
                appState.apply(modelSelection: ModelSelection(inUse: inUse, inUseState: .failed, next: nil))
                appState.apply(downloadProgress: [inUse: 0.62])
                appState.apply(keptRecordingCount: 1)
            }
            let size = section == .model ? Constants.settingsModelWindowSize : Constants.settingsWindowSize
            for appearance in Self.appearances {
                try write(model, size: size, appearance: appearance, to: directory.appendingPathComponent("settings-\(shot)-\(appearance.name).png"))
            }
        }
        // The Model section alone, with the pointer over a row: its ⋯ menu button and the
        // models folder line (planning 0038). The menu and the confirmation are windows of
        // their own, which this harness does not draw.
        appState.apply(modelSelection: ModelSelection(inUse: Constants.defaultModel, inUseState: .ready, next: nil))
        let section = ModelSectionView(appState: appState, store: transcription.store, selectModel: { _ in }, deleteModel: { _ in },
                                       hoveredRow: "openai_whisper-base.en")
        let size = CGSize(width: Constants.settingsModelWindowSize.width - Constants.settingsRailWidth, height: 490)
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                                  backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: appearance)
            let host = NSHostingView(rootView: section.font(.system(size: 13)).padding(.horizontal, 24).padding(.vertical, 10)
                .background(Color(nsColor: Palette.windowTint)))
            host.frame = NSRect(origin: .zero, size: size)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let data = try #require(rep.representation(using: .png, properties: [:]))
            try data.write(to: directory.appendingPathComponent("settings-model-row-menu-\(name).png"))
        }
    }

    @Test("write the shortcut recorder's states, 2x, on light and dark appearance")
    func writeRecorderSnapshots() async throws {
        let directory = try snapshotDirectory()
        let controlOptionSpace = Shortcut.combination(keyCode: kVK_Space, modifiers: [.control, .option])
        let controlCommandSpace = Shortcut.combination(keyCode: kVK_Space, modifiers: [.control, .command])
        let held: (SettingsWindowModel) -> Void = { model in
            model.recorder.handle(.modifierChanged(keyCode: 59, isDown: true))
            model.recorder.handle(.modifierChanged(keyCode: 58, isDown: true))
        }
        let pressSpace: (SettingsWindowModel) -> Void = { model in
            model.recorder.handle(.keyDown(keyCode: kVK_Space, modifiers: [.control, .option], isRepeat: false))
        }
        let shots: [RecorderShot] = [
            RecorderShot(name: "recording", steps: [{ $0.recorder.start() }]),
            RecorderShot(name: "held", steps: [{ $0.recorder.start() }, held]),
            RecorderShot(name: "refused-another-app", hooks: Self.hooks { _ in .takenByAnotherApp },
                         steps: [{ $0.recorder.start() }, held, pressSpace]),
            RecorderShot(name: "refused-fn", hooks: Self.hooks(), steps: [{ $0.recorder.start() }, { model in
                model.recorder.handle(.modifierChanged(keyCode: 63, isDown: true))
                model.recorder.handle(.modifierChanged(keyCode: 63, isDown: false))
            }]),
            // An offscreen window has no display to drive SwiftUI's animations, so the save is
            // shown where it starts, the new shortcut held in red, and where it lands; the motion
            // between is checked on device.
            RecorderShot(name: "saving-hold", saved: controlOptionSpace, steps: [{ $0.recorder.start() }, held, pressSpace], wait: 0.02),
            RecorderShot(name: "saved", saved: controlOptionSpace),
            RecorderShot(name: "macos-warning", saved: controlCommandSpace,
                         hooks: Self.hooks { [controlCommandSpace] in $0 == controlCommandSpace ? .alsoUsedByMacOS : .available }),
            RecorderShot(name: "failing", saved: controlOptionSpace, prepare: { $0.apply(shortcutRegistrations: [.dictate: .takenByAnotherApp]) }),
            RecorderShot(name: "busy", prepare: { $0.apply(.recording) }),
            // PR 9's rows: Paste last recording a lone modifier, which a hot key row refuses.
            RecorderShot(name: "paste-needs-key", steps: [{ $0.recorders[.pasteLast]!.start() }, { model in
                model.recorders[.pasteLast]!.handle(.modifierChanged(keyCode: 61, isDown: true))
                model.recorders[.pasteLast]!.handle(.modifierChanged(keyCode: 61, isDown: false))
            }]),
        ]
        defer { UserDefaults.standard.removeObject(forKey: Settings.dictationShortcut.name) }
        for shot in shots {
            if let saved = shot.saved {
                UserDefaults.standard.set(saved.rawValue, forKey: Settings.dictationShortcut.name)
            } else {
                UserDefaults.standard.removeObject(forKey: Settings.dictationShortcut.name)
            }
            for appearance in Self.appearances {
                let appState = AppState()
                shot.prepare(appState)
                let model = SettingsWindowModel(appState: appState, capabilities: [], updater: UpdaterManager(),
                                                shortcutHooks: { _ in shot.hooks }, selectModel: { _ in }, deleteModel: { _ in },
                                                modelStore: ModelStore())
                try write(model, size: Constants.settingsWindowSize, appearance: appearance, steps: shot.steps, wait: shot.wait,
                          to: directory.appendingPathComponent("settings-shortcuts-\(shot.name)-\(appearance.name).png"))
                for recorder in model.recorders.values { recorder.stop() }
            }
        }
    }

    private struct RecorderShot {
        let name: String
        var saved: Shortcut?
        var hooks: ShortcutRecorderHooks = .inert
        var prepare: (AppState) -> Void = { _ in }
        var steps: [(SettingsWindowModel) -> Void] = []
        /// How long after the last step the image is taken.
        var wait: TimeInterval = 0.05
    }

    private static let appearances: [(name: String, appearance: NSAppearance.Name)] = [("light", .aqua), ("dark", .darkAqua)]

    // River's cancel keys are refused as HotkeyManager refuses them; anything else gets `answer`.
    private static func hooks(_ answer: @escaping (Shortcut) -> ShortcutAvailability = { _ in .available }) -> ShortcutRecorderHooks {
        ShortcutRecorderHooks(pause: { true }, resume: {}, check: { shortcut in
            RiverShortcut.cancelKeys.contains(shortcut) ? .usedByRiver(.cancelRecording) : answer(shortcut)
        }, save: { _ in })
    }

    // The Model section's dialogs, centred as every River dialog is (`RiverAlert`), on the
    // window's tint as their sheet shows them.
    @Test("write the dialogs, 2x, on light and dark appearance")
    func writeAlertSnapshots() throws {
        let directory = try snapshotDirectory()
        let alerts: [(String, RiverAlert)] = [
            ("delete", RiverAlert(symbol: "trash", title: "Delete Whisper Large v3 Turbo?",
                                  message: "This frees 1.7 GB. You can download it again later.",
                                  actions: [.init(title: "Cancel", role: .cancel), .init(title: "Delete model", role: .destructive)])),
            ("delete-failed", RiverAlert(symbol: "exclamationmark.triangle", title: "Couldn’t delete Whisper Large v3 Turbo",
                                         message: "You don’t have permission to remove the model’s folder.",
                                         actions: [.init(title: "OK", role: .confirm)])),
        ]
        for (name, alert) in alerts {
            for appearance in Self.appearances {
                let view = RiverAlertView(alert: alert) {}.background(Color(nsColor: Palette.windowTint))
                let host = NSHostingView(rootView: view)
                let size = host.fittingSize
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                                      backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance.appearance)
                host.frame = NSRect(origin: .zero, size: size)
                window.contentView = host
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                let data = try #require(rep.representation(using: NSBitmapImageRep.FileType.png, properties: [:]))
                try data.write(to: directory.appendingPathComponent("settings-alert-\(name)-\(appearance.name).png"))
            }
        }
    }

    private func snapshotDirectory() throws -> URL {
        let directory = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["RIVER_SNAPSHOT_DIR"]))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    // Draws the window's content offscreen, runs `steps` with the view on screen so it sees each
    // change as the app would, then writes what it shows.
    private func write(_ model: SettingsWindowModel, size: CGSize, appearance: (name: String, appearance: NSAppearance.Name),
                       steps: [(SettingsWindowModel) -> Void] = [], wait: TimeInterval = 0.05, to url: URL) throws {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance.appearance)
        // An offscreen window is never the key window; drawn as one, so the close button shows
        // its color.
        let host = NSHostingView(rootView: SettingsWindowView(model: model).environment(\.controlActiveState, .key))
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        for (index, step) in steps.enumerated() {
            step(model)
            RunLoop.main.run(until: Date().addingTimeInterval(index == steps.count - 1 ? wait : 0.05))
        }
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try #require(rep.representation(using: NSBitmapImageRep.FileType.png, properties: [:]))
        try data.write(to: url)
    }
}
