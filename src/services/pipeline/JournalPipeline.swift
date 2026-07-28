import Foundation

protocol OllamaAnalyzing: Sendable {
    func analyze(rawTranscript: String) async throws -> OllamaAnalysis
}

extension OllamaClient: OllamaAnalyzing {}

@MainActor
final class JournalPipeline {
    private let transcription: any TranscriptionServing
    private let ollama: any OllamaAnalyzing
    private let store: JournalStore

    init(
        transcription: any TranscriptionServing,
        ollama: any OllamaAnalyzing,
        store: JournalStore)
    {
        self.transcription = transcription
        self.ollama = ollama
        self.store = store
    }

    func process(audioURL: URL, durationSeconds: TimeInterval) async throws -> JournalEntry {
        let rawTranscript = try await transcription.transcribe(audioURL: audioURL)
        let analysis = try await ollama.analyze(rawTranscript: rawTranscript)
        let cleanedTranscript = TranscriptCleanup.reconcile(
            raw: rawTranscript,
            llmCleaned: analysis.cleanedText)
        let entry = JournalEntry(
            id: UUID().uuidString,
            timestamp: Date(),
            rawTranscript: rawTranscript,
            cleanedTranscript: cleanedTranscript,
            sentimentScore: analysis.sentimentScore,
            thematicTags: analysis.thematicTags,
            audioDurationSeconds: durationSeconds,
            isHighRisk: analysis.isHighRisk)

        try store.insert(entry)
        return entry
    }
}
