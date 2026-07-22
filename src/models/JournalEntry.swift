import Foundation
import SwiftData

@Model
final class JournalEntry {
    var id: String
    var timestamp: Date
    var rawTranscript: String
    var cleanedTranscript: String
    var sentimentScore: Double
    var thematicTags: [String]
    var audioDurationSeconds: Double
    var isHighRisk: Bool

    init(
        id: String,
        timestamp: Date,
        rawTranscript: String,
        cleanedTranscript: String,
        sentimentScore: Double,
        thematicTags: [String],
        audioDurationSeconds: Double,
        isHighRisk: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.rawTranscript = rawTranscript
        self.cleanedTranscript = cleanedTranscript
        self.sentimentScore = sentimentScore
        self.thematicTags = thematicTags
        self.audioDurationSeconds = audioDurationSeconds
        self.isHighRisk = isHighRisk
    }
}
