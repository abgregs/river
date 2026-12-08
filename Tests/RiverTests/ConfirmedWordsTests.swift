import Testing
@testable import River

private func words(_ text: String) -> [String] { ConfirmedWords.words(text) }

/// "Type as I speak" types into a field River can't see, so it can never take a word back
/// (planning 0042): these pin that only agreed words are typed, and that every later text only
/// adds to what is already typed.
@Suite("ConfirmedWords")
struct ConfirmedWordsTests {
    @Test("a first guess types nothing: one guess alone is never confirmed")
    func firstGuessWaits() {
        var confirmed = ConfirmedWords()
        #expect(confirmed.guess(words("Hello the")) == "")
        #expect(confirmed.typed.isEmpty)
    }

    @Test("words two guesses in a row agree on are typed, and the changing end is not")
    func agreedPrefixTyped() {
        // The second guess revised "the" to "there": only "Hello" is agreed.
        var confirmed = ConfirmedWords()
        _ = confirmed.guess(words("Hello the"))
        #expect(confirmed.guess(words("Hello there General")) == "Hello")
        #expect(confirmed.guess(words("Hello there General Kenobi")) == " there General")
        #expect(confirmed.typed == ["Hello", "there", "General"])
    }

    @Test("a guess that disagrees with typed words types nothing, and nothing is taken back")
    func disagreementWaits() {
        var confirmed = ConfirmedWords()
        _ = confirmed.guess(words("move the launch"))
        _ = confirmed.guess(words("move the launch date"))
        #expect(confirmed.typed == ["move", "the", "launch"])
        _ = confirmed.guess(words("moved a lunch"))
        #expect(confirmed.guess(words("moved a lunch date")) == "")
        #expect(confirmed.typed == ["move", "the", "launch"])
    }

    @Test("a commit types what follows the typed words")
    func commitExtends() {
        var confirmed = ConfirmedWords()
        _ = confirmed.guess(words("the best option"))
        _ = confirmed.guess(words("the best option is"))
        #expect(confirmed.commit(words("the best option is to wait")) == " is to wait")
    }

    @Test("a typed last word gains the punctuation a later text settles on, as just those characters")
    func punctuationAppended() {
        // Held punctuation is never typed with a guess; once the next words resolve it, it is
        // typed after the word, not as a new word.
        var confirmed = ConfirmedWords()
        _ = confirmed.commit(words("We move the launch"))
        #expect(confirmed.finish(words("We move the launch.")) == ".")
        #expect(confirmed.commit(words("We move the launch. Next week")) == " Next week")
    }

    @Test("case and punctuation differences in typed words don't stop the transcript")
    func normalizedAlignment() {
        var confirmed = ConfirmedWords()
        _ = confirmed.commit(words("the best option is."))
        #expect(confirmed.commit(words("the best option is to move")) == " to move")
    }

    @Test("a transcript that revised an earlier word is aligned on the typed words' end")
    func suffixAlignment() {
        // "launch" was typed as "lunch"; the typed words stand and the rest follows them.
        var confirmed = ConfirmedWords()
        _ = confirmed.commit(words("move the lunch date"))
        #expect(confirmed.commit(words("move the launch date to Friday")) == " to Friday")
    }

    @Test("a transcript that can't be aligned waits before release and types from the typed count at release")
    func unalignedRelease() {
        var confirmed = ConfirmedWords()
        _ = confirmed.commit(words("alpha beta gamma"))
        #expect(confirmed.commit(words("one two three four")) == "")
        #expect(confirmed.finish(words("one two three four")) == " four")
    }

    @Test("everything typed, in order, reads as the final transcript when the guesses were right")
    func typedEqualsTranscript() {
        var confirmed = ConfirmedWords()
        var typed = ""
        typed += confirmed.guess(words("I think"))
        typed += confirmed.guess(words("I think we should"))
        typed += confirmed.guess(words("I think we should move"))
        typed += confirmed.commit(words("I think we should move the launch"))
        typed += confirmed.guess(words("I think we should move the launch to"))
        typed += confirmed.finish(words("I think we should move the launch to Friday."))
        #expect(typed == "I think we should move the launch to Friday.")
    }
}
