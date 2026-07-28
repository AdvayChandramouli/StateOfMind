import Foundation

enum TranscriptCleanup {
    /// Minimum Jaccard similarity between LLM cleaned text and deterministic strip; below this, prefer strip.
    static let similarityThreshold = 0.85

    private static let fillerWordPattern: NSRegularExpression = try! NSRegularExpression(
        pattern: #"\b(?:um+|uh+|ah+|er+|hmm+|like)\b"#,
        options: [.caseInsensitive])

    private static let youKnowPattern: NSRegularExpression = try! NSRegularExpression(
        pattern: #"\byou\s+know\b"#,
        options: [.caseInsensitive])

    private static let falseStartHyphenPattern: NSRegularExpression = try! NSRegularExpression(
        pattern: #"\b[\w']+-\s+"#,
        options: [])

    /// Removes filler words / phrases and light false-start fragments (word-boundary, case-insensitive).
    static func stripFillers(_ text: String) -> String {
        var result = text
        result = replaceAll(youKnowPattern, in: result, with: " ")
        result = replaceAll(fillerWordPattern, in: result, with: " ")
        result = replaceAll(falseStartHyphenPattern, in: result, with: " ")
        result = collapseRepeatedWords(result)
        result = result.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
        result = result.replacingOccurrences(of: #"\s+([,.!?;:])"#, with: "$1", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Prefer LLM cleaned text when it stays near the deterministic strip; otherwise fall back to strip (or raw).
    static func reconcile(raw: String, llmCleaned: String) -> String {
        let stripped = stripFillers(raw)
        let fallback = stripped.isEmpty ? raw : stripped
        let cleaned = llmCleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            return fallback
        }
        let similarity = tokenJaccard(fallback, cleaned)
        if similarity >= similarityThreshold {
            return cleaned
        }
        return fallback
    }

    static func tokenJaccard(_ a: String, _ b: String) -> Double {
        let tokensA = Set(normalizedTokens(a))
        let tokensB = Set(normalizedTokens(b))
        if tokensA.isEmpty, tokensB.isEmpty {
            return 1.0
        }
        if tokensA.isEmpty || tokensB.isEmpty {
            return 0.0
        }
        let intersection = tokensA.intersection(tokensB).count
        let union = tokensA.union(tokensB).count
        return Double(intersection) / Double(union)
    }

    private static func normalizedTokens(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func collapseRepeatedWords(_ text: String) -> String {
        let words = text.split { $0.isWhitespace }.map(String.init)
        guard !words.isEmpty else {
            return text
        }
        var collapsed: [String] = []
        for word in words {
            if let last = collapsed.last, last.caseInsensitiveCompare(word) == .orderedSame {
                continue
            }
            collapsed.append(word)
        }
        return collapsed.joined(separator: " ")
    }

    private static func replaceAll(
        _ regex: NSRegularExpression,
        in text: String,
        with template: String)
        -> String
    {
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }
}
