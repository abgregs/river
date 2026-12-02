import Testing
@testable import River

@Suite("SetupTryItStep")
struct SetupTryItTests {
    // Without this the field's hint could name another key or the wrong motion, so the user
    // would do something other than what starts a dictation.
    @Test("the hint says how to start one dictation in each mode, with the shortcut chosen")
    func hintFollowsTheMode() {
        #expect(SetupTryItStep.how(mode: .hold, shortcut: "Right ⌥") == "Hold Right ⌥, say a sentence, and release.")
        #expect(SetupTryItStep.how(mode: .singleTap, shortcut: "Right ⌥") == "Tap Right ⌥, say a sentence, and tap it again.")
        #expect(SetupTryItStep.how(mode: .doubleTap, shortcut: "Right ⌥") == "Double-tap Right ⌥, say a sentence, and tap it once.")
    }

    // Without this the line would read as if the user could go on, or never say when they can.
    @Test("the shortcut step's wait says Continue waits for the model, with its progress")
    func shortcutWaitNamesContinue() {
        #expect(SetupModelWait.waiting(state: .downloading, label: "Whisper Small", fraction: 0.996, step: .shortcut)
                == "Whisper Small is downloading, 99%. Continue opens once it’s ready.")
        #expect(SetupModelWait.waiting(state: .loading, label: "Whisper Small", fraction: nil, step: .shortcut)
                == "Whisper Small is getting ready. Continue opens in a moment.")
        #expect(SetupModelWait.waiting(state: .failed, label: "Whisper Small", fraction: nil, step: .shortcut)
                == "Whisper Small couldn’t load.")
    }

    // Without this a model changed in Settings after setup would leave the trial's field dimmed
    // with no reason given.
    @Test("the last step's wait says when the trial can start")
    func trialWaitNamesTheTrial() {
        #expect(SetupModelWait.waiting(state: .downloading, label: "Whisper Small", fraction: 0.996, step: .tryIt)
                == "Whisper Small is downloading, 99%. You can try it as soon as it’s ready.")
    }
}
