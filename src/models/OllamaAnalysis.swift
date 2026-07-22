import Foundation

struct OllamaAnalysis: Codable, Equatable {
    let cleanedText: String
    let sentimentScore: Double
    let thematicTags: [String]
    let isHighRisk: Bool

    enum CodingKeys: String, CodingKey {
        case cleanedText = "cleaned_text"
        case sentimentScore = "sentiment_score"
        case thematicTags = "thematic_tags"
        case isHighRisk = "is_high_risk"
    }
}
