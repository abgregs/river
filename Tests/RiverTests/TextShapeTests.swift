import Testing
@testable import River

/// `WordErrorRate` scores "for30" and "for 30" by their words; these counts say whether a model
/// wrote the text as the reference has it, which is what a user reads (planning 0039 D).
@Suite("TextShape")
struct TextShapeTests {
    @Test("text written as the reference has it matches in full")
    func exactText() {
        let text = "The call moved from 3:45 to 4:15 on November 23, 2026."
        let score = TextShape.score(reference: text, hypothesis: text)
        #expect(score.numbers == .init(matched: 4, expected: 4))
        #expect(score.capitals == .init(matched: 2, expected: 2))
        #expect(score.punctuation == .init(matched: 4, expected: 4))
        #expect(score.isExact)
    }

    @Test("a number written as words, or glued to a word, is not as written")
    func numbersAsWritten() {
        let reference = "Dictating for 30 seconds, then about 10 to 15 seconds more."
        let spelled = TextShape.score(reference: reference, hypothesis: "Dictating for thirty seconds, then about 10 to 15 seconds more.")
        #expect(spelled.numbers == .init(matched: 2, expected: 3))
        #expect(!spelled.isExact)
        // "for30" still holds the digits: the count is of numbers, and the word errors show the glue.
        let glued = TextShape.score(reference: reference, hypothesis: "Dictating for30 seconds, then about 10 to 15 seconds more.")
        #expect(glued.numbers == .init(matched: 3, expected: 3))
        #expect(!glued.isExact)
    }

    @Test("a time keeps its colon and an amount keeps its number")
    func joinedNumbers() {
        let score = TextShape.score(reference: "It costs $20 at 3:45.", hypothesis: "It costs 20 dollars at 345.")
        #expect(score.numbers == .init(matched: 1, expected: 2))
        #expect(score.punctuation == .init(matched: 1, expected: 3))
    }

    @Test("capitals are counted by the word as written")
    func capitals() {
        let score = TextShape.score(
            reference: "Open River's settings, pick Phonon-2, and check GitHub.",
            hypothesis: "open river's settings, pick phonon-2, and check GitHub."
        )
        #expect(score.capitals == .init(matched: 1, expected: 4))
    }

    @Test("an apostrophe belongs to its word, so a contraction adds no punctuation")
    func contractions() {
        let score = TextShape.score(reference: "We'll see. It's fine.", hypothesis: "We'll see it's fine")
        #expect(score.punctuation == .init(matched: 0, expected: 2))
        #expect(score.capitals == .init(matched: 1, expected: 2))
    }

    @Test("each item of the hypothesis is used once")
    func usedOnce() {
        let score = TextShape.score(reference: "10 and 10 and 10", hypothesis: "10 and ten and ten")
        #expect(score.numbers == .init(matched: 1, expected: 3))
    }

    @Test("an empty reference expects nothing")
    func emptyReference() {
        let score = TextShape.score(reference: "", hypothesis: "Okay.")
        #expect(score.numbers == .init(matched: 0, expected: 0))
        #expect(score.capitals == .init(matched: 0, expected: 0))
        #expect(score.punctuation == .init(matched: 0, expected: 0))
        #expect(!score.isExact)
    }
}
