import Foundation

/// Whether the Mac can take a dictation right now: awake, unlocked, and in the active
/// user session. `SystemAvailabilityMonitor` tracks it from workspace notifications.
struct SystemAvailability: Equatable {
    var isAwake = true
    var isUnlocked = true
    var isSessionActive = true

    static let available = SystemAvailability()
}

/// Decides whether the capture unit should run between recordings (planning 0033,
/// decision 5). Pure, so the rule is tested without a unit or a session. The model's load
/// state is not an input: a dictation can start while the model downloads or gets ready
/// (planning 0004), and its first word needs the ready microphone as much as any other.
enum MicrophoneReadiness {
    static func shouldListen(
        keepMicrophoneReady: Bool,
        onboardingComplete: Bool,
        system: SystemAvailability
    ) -> Bool {
        // Onboarding complete means every permission is `.granted`, by `OnboardingGate`'s
        // rule, and setup lets River dictate (planning 0040): the mic stays closed while the
        // permissions window would show and through a first run's download, so the
        // indicator never lights before River can dictate. Microphone is one of those
        // permissions, so a mic still `.unknown` stays closed too, and the system prompt
        // comes from a press, not from idle.
        keepMicrophoneReady
            && onboardingComplete
            && system == .available
    }
}
