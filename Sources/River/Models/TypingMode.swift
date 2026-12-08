/// When River types a dictation (planning 0042): once it ends, where the cursor is then, or
/// while the user speaks, into the field focused at the press.
enum TypingMode: String, CaseIterable, Identifiable {
    case whenFinished
    case asYouSpeak

    var id: String { rawValue }

    /// The Settings "Type" choice.
    var label: String {
        switch self {
        case .whenFinished: return "When I finish"
        case .asYouSpeak: return "As I speak"
        }
    }

    /// One-line behavior summary shown under the choice.
    var description: String {
        switch self {
        case .whenFinished: return "Your words appear when you finish, wherever your cursor is then."
        case .asYouSpeak: return "Your words appear at the cursor as you talk. Moving to another field or app ends the dictation."
        }
    }
}
