import Testing
@testable import River

/// The trial dictation's words (planning 0040, decision 11). Its own file, as the step is its
/// own view, so the trial comes out cleanly if the maintainer drops it.
@Suite("Setup wizard Try it")
struct SetupTryItTests {
    // Without this the field could say Hold to a user who picked Tap on the step before, and
    // their trial would start and stop at the wrong moments.
    @Test("how to start names the shortcut and the gesture of the mode chosen", arguments: [
        (ActivationMode.hold, "Hold Right ⌥, say a sentence, and release."),
        (.singleTap, "Tap Right ⌥, say a sentence, and tap it again."),
        (.doubleTap, "Double-tap Right ⌥, say a sentence, and tap it once."),
    ])
    func how(_ mode: ActivationMode, _ expected: String) {
        #expect(SetupTryItStep.how(mode: mode, shortcut: "Right ⌥") == expected)
    }

    // Without this a download at 99.6 % would read 100 % while the trial is still off.
    @Test("the download's share rounds down, so it never reads 100 % before the model is ready")
    func downloadRoundsDown() {
        #expect(SetupTryItStep.waiting(state: .downloading, label: "Whisper Small", fraction: 0.996)
            .hasPrefix("Whisper Small is downloading, 99%."))
    }
}
