import Foundation

protocol OllamaAnalyzing: Sendable {
    var model: String { get }
    func analyze(rawTranscript: String) async throws -> OllamaAnalysis
}

extension OllamaAnalyzing {
    var model: String {
        OllamaClient.defaultModel
    }
}

extension OllamaClient: OllamaAnalyzing {}

@MainActor
final class JournalPipeline {
    private let transcription: any TranscriptionServing
    private let ollama: any OllamaAnalyzing
    private let store: JournalStore
    private let pendingStore: PendingTakeStore
    private let fileManager: FileManager

    init(
        transcription: any TranscriptionServing,
        ollama: any OllamaAnalyzing,
        store: JournalStore,
        pendingDirectory: URL = PendingTakeStore.defaultDirectory(),
        fileManager: FileManager = .default)
    {
        self.transcription = transcription
        self.ollama = ollama
        self.store = store
        pendingStore = PendingTakeStore(directory: pendingDirectory, fileManager: fileManager)
        self.fileManager = fileManager
    }

    func process(audioURL: URL, durationSeconds: TimeInterval) async throws -> JournalEntry {
        var rawTranscript: String?
        var speechEngine: String?
        var transcriptionMilliseconds: Int?

        do {
            let transcriptionStart = Date()
            let transcribed = try await transcribeReporting(audioURL: audioURL)
            let elapsedTranscription = Self.milliseconds(since: transcriptionStart)
            transcriptionMilliseconds = elapsedTranscription
            rawTranscript = transcribed.text
            speechEngine = transcribed.engine

            let entry = try await analyzeAndInsert(
                rawTranscript: transcribed.text,
                durationSeconds: durationSeconds,
                speechEngine: transcribed.engine,
                transcriptionMilliseconds: elapsedTranscription)
            AudioClipCleanup.removeFile(at: audioURL, fileManager: fileManager)
            return entry
        } catch {
            persistPendingTake(
                audioURL: audioURL,
                durationSeconds: durationSeconds,
                error: error,
                rawTranscript: rawTranscript,
                speechEngine: speechEngine,
                transcriptionMilliseconds: transcriptionMilliseconds)
            throw error
        }
    }

    func retry(pending: PendingTake) async throws -> JournalEntry {
        var rawTranscript = pending.rawTranscript
        var speechEngine = pending.speechEngine
        var transcriptionMilliseconds = pending.transcriptionMilliseconds ?? 0

        do {
            if !pending.hasRawTranscript {
                let transcriptionStart = Date()
                let transcribed = try await transcribeReporting(audioURL: pending.audioURL)
                rawTranscript = transcribed.text
                speechEngine = transcribed.engine
                transcriptionMilliseconds = Self.milliseconds(since: transcriptionStart)
            }

            let raw = try Self.requireTranscript(rawTranscript)
            let engine = speechEngine ?? TranscribedText.whisperEngine
            let entry = try await analyzeAndInsert(
                rawTranscript: raw,
                durationSeconds: pending.durationSeconds,
                speechEngine: engine,
                transcriptionMilliseconds: transcriptionMilliseconds)
            try pendingStore.delete(pending)
            return entry
        } catch {
            do {
                _ = try pendingStore.update(
                    pending,
                    error: error,
                    rawTranscript: rawTranscript,
                    speechEngine: speechEngine,
                    transcriptionMilliseconds: transcriptionMilliseconds)
            } catch let updateError {
                NSLog("Unable to update pending take: %@", String(describing: updateError))
            }
            throw error
        }
    }

    func discard(pending: PendingTake) throws {
        try pendingStore.delete(pending)
    }

    func pendingTakes() throws -> [PendingTake] {
        try pendingStore.loadAll()
    }

    private func analyzeAndInsert(
        rawTranscript: String,
        durationSeconds: TimeInterval,
        speechEngine: String,
        transcriptionMilliseconds: Int) async throws -> JournalEntry
    {
        let analysisStart = Date()
        let analysis = try await ollama.analyze(rawTranscript: rawTranscript)
        let analysisMilliseconds = Self.milliseconds(since: analysisStart)

        let trimmedLLM = analysis.cleanedText.trimmingCharacters(in: .whitespacesAndNewlines)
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
            isHighRisk: analysis.isHighRisk,
            ollamaModel: ollama.model,
            promptVersion: OllamaPrompt.version,
            speechEngine: speechEngine,
            transcriptionMilliseconds: transcriptionMilliseconds,
            analysisMilliseconds: analysisMilliseconds,
            cleanupFellBack: cleanedTranscript != trimmedLLM)

        try store.insert(entry)
        return entry
    }

    private func transcribeReporting(audioURL: URL) async throws -> TranscribedText {
        if let router = transcription as? TranscriptionRouter {
            return try await router.transcribeWithEngine(audioURL: audioURL)
        }
        let text = try await transcription.transcribe(audioURL: audioURL)
        return TranscribedText(text: text, engine: TranscribedText.whisperEngine)
    }

    private func persistPendingTake(
        audioURL: URL,
        durationSeconds: TimeInterval,
        error: Error,
        rawTranscript: String?,
        speechEngine: String?,
        transcriptionMilliseconds: Int?)
    {
        guard fileManager.fileExists(atPath: audioURL.path) else { return }
        do {
            _ = try pendingStore.save(
                audioURL: audioURL,
                durationSeconds: durationSeconds,
                error: error,
                rawTranscript: rawTranscript,
                speechEngine: speechEngine,
                transcriptionMilliseconds: transcriptionMilliseconds)
        } catch {
            NSLog("Unable to save pending take: %@", String(describing: error))
            AudioClipCleanup.removeFile(at: audioURL, fileManager: fileManager)
        }
    }

    private static func milliseconds(since start: Date) -> Int {
        max(0, Int((Date().timeIntervalSince(start) * 1000).rounded()))
    }

    private static func requireTranscript(_ rawTranscript: String?) throws -> String {
        guard let rawTranscript, !rawTranscript.isEmpty else {
            throw TranscriptionError.emptyTranscript
        }
        return rawTranscript
    }
}
