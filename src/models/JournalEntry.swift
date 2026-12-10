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
    var ollamaModel: String = ""
    var promptVersion: String = ""
    var speechEngine: String = ""
    var transcriptionMilliseconds: Int = 0
    var analysisMilliseconds: Int = 0
    var cleanupFellBack: Bool = false
    var reflection: String = ""
    var isPinned: Bool = false

    init(
        id: String,
        timestamp: Date,
        rawTranscript: String,
        cleanedTranscript: String,
        sentimentScore: Double,
        thematicTags: [String],
        audioDurationSeconds: Double,
        isHighRisk: Bool,
        ollamaModel: String = "",
        promptVersion: String = "",
        speechEngine: String = "",
        transcriptionMilliseconds: Int = 0,
        analysisMilliseconds: Int = 0,
        cleanupFellBack: Bool = false,
        reflection: String = "",
        isPinned: Bool = false)
    {
        self.id = id
        self.timestamp = timestamp
        self.rawTranscript = rawTranscript
        self.cleanedTranscript = cleanedTranscript
        self.sentimentScore = sentimentScore
        self.thematicTags = thematicTags
        self.audioDurationSeconds = audioDurationSeconds
        self.isHighRisk = isHighRisk
        self.ollamaModel = ollamaModel
        self.promptVersion = promptVersion
        self.speechEngine = speechEngine
        self.transcriptionMilliseconds = transcriptionMilliseconds
        self.analysisMilliseconds = analysisMilliseconds
        self.cleanupFellBack = cleanupFellBack
        self.reflection = reflection
        self.isPinned = isPinned
    }

    nonisolated deinit {}
}
