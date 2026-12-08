import Foundation

/// The words typing "As I speak" has typed at the cursor, and what to type next (planning 0042).
/// Typed words are never deleted: each call returns only text to add after them.
///
/// - `guess`: a provisional decode of the transcript so far. A word is confirmed once two
///   guesses in a row agree on it, from the start (LocalAgreement).
/// - `commit`: the committed transcript so far, which is authoritative: what follows the typed
///   words in it is typed.
/// - `finish`: the final transcript, typed through to its end.
///
/// A later transcript can differ from what was typed. The typed words are found in it, by their
/// position when they match it word for word, else by their last few words, else by the last
/// typed word in its place; what follows them is typed. A typed last word the transcript extends
/// ("launch" → "launch.") gets the missing characters. Pure.
struct ConfirmedWords {
    private(set) var typed: [String] = []
    private var lastGuess: [String]?

    /// How many of the typed words' last words are matched when the position doesn't match.
    static let alignmentWindow = 8

    mutating func guess(_ words: [String]) -> String {
        defer { lastGuess = words }
        guard let lastGuess else { return "" }
        let agreed = zip(lastGuess, words).prefix { $0 == $1 }.map(\.0)
        return extend(to: agreed)
    }

    mutating func commit(_ words: [String]) -> String {
        lastGuess = words
        return extend(to: words)
    }

    mutating func finish(_ words: [String]) -> String {
        lastGuess = nil
        return extend(to: words, atRelease: true)
    }

    // Types what follows the typed words in `target`. Before release, a target that can't be
    // aligned types nothing and waits for the next; at release, it types from the typed word
    // count, so the end of the dictation is never lost.
    private mutating func extend(to target: [String], atRelease: Bool = false) -> String {
        guard let end = alignedEnd(in: target) ?? (atRelease ? min(typed.count, target.count) : nil) else { return "" }
        var output = ""
        if end > 0, let last = typed.last, target[end - 1] != last, target[end - 1].hasPrefix(last),
           Self.normalized(target[end - 1]) == Self.normalized(last) {
            output = String(target[end - 1].dropFirst(last.count))
            typed[typed.count - 1] = target[end - 1]
        }
        let new = Array(target[end...])
        guard !new.isEmpty else { return output }
        output += (typed.isEmpty ? "" : " ") + new.joined(separator: " ")
        typed += new
        return output
    }

    // The index in `target` just past the typed words, or nil when they can't be found.
    private func alignedEnd(in target: [String]) -> Int? {
        if typed.isEmpty { return 0 }
        let normalizedTarget = target.map(Self.normalized)
        let normalizedTyped = typed.map(Self.normalized)
        if target.count >= typed.count, Array(normalizedTarget.prefix(typed.count)) == normalizedTyped {
            return typed.count
        }
        let tail = Array(normalizedTyped.suffix(Self.alignmentWindow))
        let shortest = min(2, tail.count)
        for length in stride(from: tail.count, through: shortest, by: -1) where length <= target.count {
            let wanted = Array(tail.suffix(length))
            // The match ending nearest the typed word count, so a repeated phrase aligns locally.
            let ends = (length...target.count).filter { Array(normalizedTarget[($0 - length)..<$0]) == wanted }
            if let best = ends.min(by: { abs($0 - typed.count) < abs($1 - typed.count) }) { return best }
        }
        // An earlier word revised in place ("lunch" → "launch"): the last typed word still sits
        // where it was typed.
        if target.count >= typed.count, normalizedTarget[typed.count - 1] == normalizedTyped[typed.count - 1] {
            return typed.count
        }
        return nil
    }

    static func words(_ text: String) -> [String] { SegmentJoiner.words(text) }

    static func normalized(_ word: String) -> String { SegmentJoiner.normalized(word) }
}
