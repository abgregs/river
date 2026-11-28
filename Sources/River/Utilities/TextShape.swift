import Foundation

/// How closely a model's text matches a reference as written: its numbers, its capitals and its
/// punctuation, the parts `WordErrorRate` normalizes away (planning 0039 D). The replay reports
/// it beside the word errors, so a model's update, or a later layer that fixes a model's text,
/// is judged against the same count. Pure and model-free, like `WordErrorRate`.
///
/// Each count is how many of the reference's items the hypothesis also holds, each used once.
/// Order is not compared: the word errors already say whether the words came out in order.
enum TextShape {
    struct Count: Equatable {
        let matched: Int
        let expected: Int
    }

    struct Score: Equatable {
        /// Runs of digits, with a `:`, `.` or `,` between digits kept: "3:45", "2026", "20".
        let numbers: Count
        /// Words written with a capital letter: "River's", "GitHub", "I".
        let capitals: Count
        /// Every mark that is not a letter, digit, space or apostrophe.
        let punctuation: Count
        /// The same text, but for runs of whitespace.
        let isExact: Bool
    }

    static func score(reference: String, hypothesis: String) -> Score {
        Score(
            numbers: count(numbers(in: reference), in: numbers(in: hypothesis)),
            capitals: count(words(in: reference).filter(hasCapital), in: words(in: hypothesis)),
            punctuation: count(marks(in: reference), in: marks(in: hypothesis)),
            isExact: collapsed(reference) == collapsed(hypothesis)
        )
    }

    // How many of `expected` are in `found`, each item of `found` used once.
    private static func count(_ expected: [String], in found: [String]) -> Count {
        var left: [String: Int] = [:]
        for item in found { left[item, default: 0] += 1 }
        var matched = 0
        for item in expected where (left[item] ?? 0) > 0 {
            left[item, default: 0] -= 1
            matched += 1
        }
        return Count(matched: matched, expected: expected.count)
    }

    private static func numbers(in text: String) -> [String] {
        var found: [String] = []
        var current = ""
        let characters = Array(text)
        for (index, character) in characters.enumerated() {
            if character.isASCII, character.isNumber {
                current.append(character)
            } else if ":.,".contains(character), !current.isEmpty, index + 1 < characters.count,
                      characters[index + 1].isASCII, characters[index + 1].isNumber {
                current.append(character)
            } else if !current.isEmpty {
                found.append(current)
                current = ""
            }
        }
        if !current.isEmpty { found.append(current) }
        return found
    }

    // Words as written, without the marks at their ends: "River's," is "River's".
    private static func words(in text: String) -> [String] {
        text.split(whereSeparator: \.isWhitespace)
            .map { $0.trimmingCharacters(in: CharacterSet.alphanumerics.inverted) }
            .filter { !$0.isEmpty }
    }

    private static func hasCapital(_ word: String) -> Bool { word.contains(where: \.isUppercase) }

    // An apostrophe belongs to its word ("don't"), so it is not a mark.
    private static func marks(in text: String) -> [String] {
        text.filter { !$0.isLetter && !$0.isNumber && !$0.isWhitespace && $0 != "'" && $0 != "’" }.map(String.init)
    }

    private static func collapsed(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
