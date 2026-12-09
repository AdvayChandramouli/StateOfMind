import Foundation

enum ReflectionPrompt {
    static let version = "1"

    static let system = """
    You ask one short follow-up question about a cleaned voice-journal transcript.

    Rules:
    - Write exactly one question in the speaker's own words.
    - Stay under 140 characters and end with a question mark.
    - No advice, no diagnosis, and no helpline copy.
    - Do not rewrite, summarize, or clean the transcript.
    - If you cannot ask a genuine question, output nothing.

    OUTPUT ONLY THE QUESTION. NO PREAMBLE, NO QUOTES, NO EXTRA TEXT.
    """

    /// Trims `text`, keeps the first sentence that contains `?`, and drops results longer than 140 characters.
    static func sanitize(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ""
        }

        let question = firstQuestion(in: trimmed)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, question.count <= 140 else {
            return ""
        }
        return question
    }

    private static func firstQuestion(in text: String) -> String {
        for line in text.components(separatedBy: .newlines) {
            let lineText = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !lineText.isEmpty else { continue }
            if let question = firstQuestionSentence(in: lineText) {
                return question
            }
        }
        return ""
    }

    private static func firstQuestionSentence(in text: String) -> String? {
        var found: String?
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { substring, _, _, stop in
            guard let substring else { return }
            let sentence = substring.trimmingCharacters(in: .whitespacesAndNewlines)
            if sentence.contains("?") {
                found = sentence
                stop = true
            }
        }
        if let found {
            return found
        }
        return text.contains("?") ? text : nil
    }
}
