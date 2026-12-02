import AppKit
import SwiftUI
import Testing
@testable import River

/// Renders the setup wizard's window content and River's drag panel in Light and Dark to PNGs,
/// for the side-by-side check against the wizard mock (round 7) and for PR screenshots.
/// Env-gated like the other snapshots: the normal suite never writes files. The window's frame
/// and shadow are macOS's and are not in the image.
@Suite("Setup wizard snapshots", .enabled(if: ProcessInfo.processInfo.environment["RIVER_SNAPSHOT_DIR"] != nil))
@MainActor
struct SetupWizardSnapshotTests {
    private struct Shot {
        let name: String
        var step: OnboardingStep = .permissions
        var statuses: [CapabilityStatus]
        var pending: String?
        var showsInputMonitoring = false
        /// Statuses applied after the opening ones, as a grant made with the wizard open.
        var then: [CapabilityStatus]?
        /// The suggested model's state, and how far it has downloaded; nil leaves `AppState`'s.
        var modelState: ModelLoadState?
        var fraction: Double?
        /// The Dictation shortcut step's recorder listening.
        var recording = false
    }

    @Test("write each permissions state and each step, 2x, on light and dark appearance")
    func writeSnapshots() throws {
        let directory = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["RIVER_SNAPSHOT_DIR"]))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let shots = [
            // As a first run reads them: Microphone not yet asked (`.unknown`), the others off.
            Shot(name: "permissions-none", statuses: [.unknown, .denied, .denied]),
            Shot(name: "permissions-microphone", statuses: [.granted, .denied, .denied]),
            Shot(name: "permissions-system-settings-open", statuses: [.granted, .denied, .denied], pending: "Accessibility"),
            Shot(name: "permissions-both", statuses: [.granted, .denied, .denied], then: [.granted, .granted, .granted]),
            Shot(name: "permissions-input-monitoring-needed", statuses: [.granted, .granted, .denied], showsInputMonitoring: true),
            Shot(name: "permissions-reopening", statuses: [.granted, .granted, .denied], showsInputMonitoring: true,
                 then: [.granted, .granted, .granted]),
            Shot(name: "model-none", step: .model, statuses: [.granted, .granted, .granted], modelState: .notChosen),
            Shot(name: "model-downloading", step: .model, statuses: [.granted, .granted, .granted], modelState: .downloading,
                 fraction: 0.42),
            Shot(name: "model-preparing", step: .model, statuses: [.granted, .granted, .granted], modelState: .loading),
            Shot(name: "model-ready", step: .model, statuses: [.granted, .granted, .granted], modelState: .ready),
            Shot(name: "model-failed", step: .model, statuses: [.granted, .granted, .granted], modelState: .failed,
                 fraction: 0.42),
            Shot(name: "shortcut", step: .shortcut, statuses: [.granted, .granted, .granted], modelState: .downloading,
                 fraction: 0.42),
            Shot(name: "shortcut-recording", step: .shortcut, statuses: [.granted, .granted, .granted],
                 modelState: .downloading, fraction: 0.42, recording: true),
            Shot(name: "try-it", step: .tryIt, statuses: [.granted, .granted, .granted], modelState: .ready),
            Shot(name: "try-it-downloading", step: .tryIt, statuses: [.granted, .granted, .granted], modelState: .downloading,
                 fraction: 0.42),
            Shot(name: "try-it-failed", step: .tryIt, statuses: [.granted, .granted, .granted], modelState: .failed),
        ]
        for shot in shots {
            for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                let model = makeModel(shot)
                try writeWindow(of: model, appearance: appearance,
                                to: directory.appendingPathComponent("wizard-\(shot.name)-\(name).png"))
            }
        }
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            try write(SetupDragPanelView(permission: "Accessibility"), size: Constants.wizardDragPanelSize, appearance: appearance,
                      to: directory.appendingPathComponent("wizard-drag-panel-\(name).png"))
        }
    }

    // The opening at the mock's held moments, and Reduce Motion's mark at full strength.
    @Test("write the opening at its held moments, 2x, on light and dark appearance")
    func writeOpening() throws {
        let directory = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["RIVER_SNAPSHOT_DIR"]))
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let library = try RiverIndicatorSnapshotTests.compileGlassLibrary(into: directory) else {
            print("Skipping the opening: the shader did not compile (is Xcode's Metal compiler selected?)")
            return
        }
        let frames: [(name: String, time: Double, pace: SetupOpening.Pace)] =
            [0.45, 1.0, 1.8, 2.6, 3.4, 4.4].map { ("\($0)", $0, .water) } + [("still-0.8", 0.8, .still)]
        for frame in frames {
            for scheme in [ColorScheme.light, .dark] {
                let renderer = ImageRenderer(content: SetupOpeningFrame(time: frame.time, pace: frame.pace, library: library)
                    .environment(\.colorScheme, scheme))
                renderer.scale = 2
                let image = try #require(renderer.cgImage)
                let data = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                try data.write(to: directory.appendingPathComponent(
                    "wizard-opening-\(frame.name)-\(scheme == .dark ? "dark" : "light").png"))
            }
        }
    }

    private func makeModel(_ shot: Shot) -> SetupWizardModel {
        let microphone = MicrophoneCapability()
        microphone.setStatusForTesting(shot.statuses[0])
        let accessibility = AccessibilityCapability()
        accessibility.setStatusForTesting(shot.statuses[1])
        let inputMonitoring = InputMonitoringCapability()
        inputMonitoring.setStatusForTesting(shot.statuses[2])
        // The steps before this one confirmed, as Continue saves them: the last step is reached
        // with the shortcut confirmed, so with setup complete.
        let progress = OnboardingStep.allCases.prefix(shot.step.number - 1).reduce(OnboardingProgress()) { $0.completing($1) }
        let appState = AppState()
        if let state = shot.modelState {
            appState.apply(modelSelection: ModelSelection(inUse: Constants.defaultModel, inUseState: state, next: nil))
            appState.apply(downloadProgress: shot.fraction.map { [Constants.defaultModel: $0] } ?? [:])
        }
        let model = SetupWizardModel(step: shot.step, progress: progress, appState: appState,
                                     capabilities: [microphone, accessibility, inputMonitoring], actions: .init())
        if shot.showsInputMonitoring {
            let start = Date()
            model.tick(now: start)
            model.tick(now: start.addingTimeInterval(Constants.wizardAskIfNeededSeconds))
        }
        if let then = shot.then {
            // The capabilities too, since the window applies their statuses as it opens.
            microphone.setStatusForTesting(then[0])
            accessibility.setStatusForTesting(then[1])
            inputMonitoring.setStatusForTesting(then[2])
            model.apply(statuses: then)
        }
        if let pending = shot.pending { model.setPendingGrantForTesting(pending) }
        if shot.recording { model.dictationRecorder.toggle() }
        return model
    }

    // The wizard is drawn in its own window, so the title bar acts on the layout as on screen:
    // a view drawn alone once hid a footer that ran off the window's bottom.
    private func writeWindow(of model: SetupWizardModel, appearance: NSAppearance.Name, to url: URL) throws {
        let controller = SetupWizardWindowController(model: model)
        defer { controller.close() }
        controller.window.appearance = NSAppearance(named: appearance)
        let content = try #require(controller.window.contentView)
        content.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let rep = try #require(content.bitmapImageRepForCachingDisplay(in: content.bounds))
        content.cacheDisplay(in: content.bounds, to: rep)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
    }

    private func write(_ view: some View, size: CGSize, appearance: NSAppearance.Name, to url: URL) throws {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance)
        let host = NSHostingView(rootView: view.environment(\.controlActiveState, .key))
        host.frame = NSRect(origin: .zero, size: size)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: url)
    }
}
