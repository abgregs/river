import Combine
import Foundation
import os

struct SettingKey<Value> {
    let name: String
    let defaultValue: Value
}

enum Settings {
    // Before v0.3.0 the dictation key was a keycode picked from a list. Read only by
    // `migrateActivationKeyCode`, which moves it into `dictationShortcut` and drops it.
    static let activationKeyCode = SettingKey<Int>(
        name: "activationKeyCode",
        defaultValue: Constants.defaultActivationKeyCode
    )
    // The key that starts and stops dictation (spec 0036): a lone modifier or a
    // combination, stored as one string. It cannot be cleared.
    static let dictationShortcut = SettingKey<Shortcut>(
        name: "dictationShortcut",
        defaultValue: Constants.defaultDictationShortcut
    )
    // Types the last transcription again at the cursor, and copies it (spec 0036, PR 9). Each
    // is a combination, since it is a hot key, and cannot be cleared.
    static let pasteLastShortcut = SettingKey<Shortcut>(
        name: "pasteLastShortcut",
        defaultValue: Constants.defaultPasteLastShortcut
    )
    static let copyLastShortcut = SettingKey<Shortcut>(
        name: "copyLastShortcut",
        defaultValue: Constants.defaultCopyLastShortcut
    )
    // Shows or hides the live text (planning 0034, decision 4): a combination, which cannot be
    // cleared, since it is the only way to show the text.
    static let liveTextShortcut = SettingKey<Shortcut>(
        name: "liveTextShortcut",
        defaultValue: Constants.defaultLiveTextShortcut
    )
    // Whether the live text shows above the indicator (planning 0034, decision 2). Hidden by
    // default, first run included; only its shortcut changes it, and the choice is kept.
    static let showLiveText = SettingKey<Bool>(
        name: "showLiveText",
        defaultValue: false
    )
    static let activationMode = SettingKey<ActivationMode>(
        name: "activationMode",
        defaultValue: Constants.defaultActivationMode
    )
    static let customDictionaryTerms = SettingKey<[String]>(
        name: "customDictionaryTerms",
        defaultValue: Constants.defaultDictionaryTerms
    )
    static let launchAtLogin = SettingKey<Bool>(
        name: "launchAtLogin",
        defaultValue: false
    )
    static let selectedModel = SettingKey<String>(
        name: "selectedModel",
        defaultValue: Constants.defaultModel
    )
    // Play a short system sound on recording start and stop (planning 0016).
    // Default off: "quiet by default" in design/direction.md is a whole-app principle,
    // and the recording indicator already shows every event a cue would announce. A menu
    // bar utility that makes noise on first launch is a surprise, not an affordance.
    static let playFeedbackSounds = SettingKey<Bool>(
        name: "playFeedbackSounds",
        defaultValue: false
    )
    // Transcribe while the user speaks (0025). Insertion still happens once, at release. Read
    // at the start of each recording. Streaming is the only pipeline (planning 0034, decision
    // 1): no UI reaches this; off, set with `defaults write`, restores the one-shot decode as a
    // fallback.
    static let streamingDictation = SettingKey<Bool>(
        name: "streamingDictation",
        defaultValue: true
    )
    // When a dictation is typed: once it ends, or while the user speaks (planning 0042). As I
    // speak is opt-in, like every feature added after the first release (core-feature.md item
    // 9). Read at each press; as I speak needs `streamingDictation`.
    static let typingMode = SettingKey<TypingMode>(
        name: "typingMode",
        defaultValue: .whenFinished
    )
    // Keep the microphone running between dictations, so the first word isn't cut off
    // (planning 0033, decision 3, as amended for v0.3.0). Default on; off opens the
    // microphone only for the recording, as before 0033. Named for its on state.
    static let keepMicrophoneReady = SettingKey<Bool>(
        name: "keepMicrophoneReady",
        defaultValue: true
    )
    // The setup wizard's saved progress (planning 0040), written only by
    // `OnboardingCoordinator` and read as an `OnboardingProgress`. Complete, once on, is never
    // turned off, so onboarding stays gone if a later version adds a step.
    static let onboardingComplete = SettingKey<Bool>(
        name: "onboardingComplete",
        defaultValue: false
    )
    // The steps completed, by `OnboardingStep` name: a list, so a step added or reordered
    // later doesn't move a user who is part-way through.
    static let onboardingCompletedSteps = SettingKey<[String]>(
        name: "onboardingCompletedSteps",
        defaultValue: []
    )
    // The model chosen before onboarding is complete, saved at the choice so a quit during
    // its download doesn't forget it; empty until then. `selectedModel` is written only once
    // a model is ready.
    static let onboardingModel = SettingKey<String>(
        name: "onboardingModel",
        defaultValue: ""
    )
}

@MainActor
final class SettingsStore {
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: Constants.loggingSubsystem, category: "app")
    private var subjects: [String: any SubjectErasing] = [:]
    private var reReaders: [String: () -> Void] = [:]
    private var defaultsObserver: NSObjectProtocol?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    deinit {
        if let defaultsObserver {
            NotificationCenter.default.removeObserver(defaultsObserver)
        }
    }

    func value<V>(for key: SettingKey<V>) -> V {
        readValue(for: key)
    }

    func setValue<V: Equatable>(_ newValue: V, for key: SettingKey<V>) {
        let current = readValue(for: key)
        writeValue(newValue, for: key)
        if current != newValue {
            (subjects[key.name] as? CurrentValueSubject<V, Never>)?.send(newValue)
        }
    }

    func removeValue<V>(for key: SettingKey<V>) {
        defaults.removeObject(forKey: key.name)
    }

    // internal for the migration — whether the user ever saved `key`, as opposed to
    // reading its default.
    func hasStoredValue<V>(for key: SettingKey<V>) -> Bool {
        defaults.object(forKey: key.name) != nil
    }

    /// Moves a saved `activationKeyCode` into `dictationShortcut`, once, then drops
    /// the old key (spec 0036). A keycode that is no longer a dictation key (Caps
    /// Lock, or anything unreadable) is dropped and the default applies. Runs at
    /// launch, before anything reads the shortcut.
    func migrateActivationKeyCode() {
        guard hasStoredValue(for: Settings.activationKeyCode) else { return }
        // Read raw, not through `value(for:)`: an unreadable value must be dropped,
        // not read as the default and migrated.
        let code = defaults.object(forKey: Settings.activationKeyCode.name) as? Int
        if let code, !hasStoredValue(for: Settings.dictationShortcut), Shortcut.loneModifierKeyCodes.contains(code) {
            setValue(.modifier(keyCode: code), for: Settings.dictationShortcut)
            logger.info("Migrated activation key \(code, privacy: .public) to the dictation shortcut")
        } else {
            logger.info("Dropped activation key \(code.map(String.init) ?? "unreadable", privacy: .public) without migrating it")
        }
        removeValue(for: Settings.activationKeyCode)
    }

    func publisher<V: Equatable>(for key: SettingKey<V>) -> AnyPublisher<V, Never> {
        if let existing = subjects[key.name] as? CurrentValueSubject<V, Never> {
            return existing.removeDuplicates().eraseToAnyPublisher()
        }
        let subject = CurrentValueSubject<V, Never>(readValue(for: key))
        subjects[key.name] = subject
        // Re-read this key whenever UserDefaults changes out from under us — e.g.
        // a SwiftUI `@AppStorage` write, which doesn't go through `setValue`.
        reReaders[key.name] = { [weak self, weak subject] in
            guard let self, let subject else { return }
            subject.send(self.readValue(for: key))
        }
        startObservingIfNeeded()
        return subject.removeDuplicates().eraseToAnyPublisher()
    }

    // Bridges external `UserDefaults` writes (notably SwiftUI `@AppStorage`, which
    // bypasses `setValue`) into the per-key subjects. The store is the single seam
    // that filters: `removeDuplicates()` downstream means an unrelated key's write
    // is a no-op for this publisher (settings-store.md). Without this, a settings
    // change from the UI would never reach `RiverSession`.
    private func startObservingIfNeeded() {
        guard defaultsObserver == nil else { return }
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: defaults,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reReadAll() }
        }
    }

    private func reReadAll() {
        for reRead in reReaders.values { reRead() }
    }

    private func readValue<V>(for key: SettingKey<V>) -> V {
        guard let stored = defaults.object(forKey: key.name) else { return key.defaultValue }
        if let direct = stored as? V { return direct }
        // Types that persist as something other than themselves (RawRepresentable
        // enums store their raw value) decode here. Primitives and [String] take
        // the direct path above. See settings-store.md.
        if let convertible = V.self as? any DefaultsConvertible.Type,
           let value = convertible.fromDefaults(stored) as? V {
            return value
        }
        return key.defaultValue
    }

    private func writeValue<V>(_ value: V, for key: SettingKey<V>) {
        if let convertible = value as? any DefaultsConvertible {
            defaults.set(convertible.asDefaults, forKey: key.name)
        } else {
            defaults.set(value, forKey: key.name)
        }
    }
}

protocol SubjectErasing: AnyObject {}
extension CurrentValueSubject: SubjectErasing {}

// How a non-primitive setting crosses the UserDefaults boundary. RawRepresentable
// enums persist as their raw value; extend this here (not at the call site) for
// any future type UserDefaults can't store directly. See settings-store.md.
protocol DefaultsConvertible {
    static func fromDefaults(_ stored: Any) -> Self?
    var asDefaults: Any { get }
}

extension DefaultsConvertible where Self: RawRepresentable {
    static func fromDefaults(_ stored: Any) -> Self? {
        (stored as? RawValue).flatMap(Self.init(rawValue:))
    }
    var asDefaults: Any { rawValue }
}

extension ActivationMode: DefaultsConvertible {}
extension TypingMode: DefaultsConvertible {}
extension Shortcut: DefaultsConvertible {}
