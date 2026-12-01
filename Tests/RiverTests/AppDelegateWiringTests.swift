import Testing
@testable import River

/// `AppDelegate` builds its parts lazily, and some read others while they are built. A part
/// that reads one already being built loops until the stack runs out, before River shows
/// anything: no menu bar item, no window. The unit tests build parts on their own, so only
/// building them as `AppDelegate` does catches it.
@Suite("AppDelegate wiring")
@MainActor
struct AppDelegateWiringTests {
    // Without this the transcription manager, built from the onboarding coordinator's saved
    // progress, and the coordinator, which hands the wizard the manager's models, built each
    // other until River crashed at launch (part C, 2026-11-29).
    @Test("the transcription manager and the onboarding coordinator build without a loop")
    func transcriptionAndOnboarding() {
        let delegate = AppDelegate()
        _ = delegate.transcription
        _ = delegate.onboarding
        let other = AppDelegate()
        _ = other.onboarding
        _ = other.transcription
    }

    // Both windows take the one `WindowReach`; building it, or a window from it, must read no
    // part that is still being built.
    @Test("the Settings window and the onboarding coordinator build from the shared reach")
    func windowsFromTheReach() {
        let delegate = AppDelegate()
        _ = delegate.reach
        _ = delegate.onboarding
        _ = delegate.settingsWindow
    }
}
