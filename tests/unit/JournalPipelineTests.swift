import SwiftData
import XCTest
@testable import StateOfMind

@MainActor
final class JournalPipelineTests: XCTestCase {
    private var container: ModelContainer!
    private var store: JournalStore!
    private var pendingDirectory: URL!
    private var createdClipURLs: [URL] = []

    override func setUpWithError() throws {
        container = try ModelContainerFactory.makeInMemory()
        store = JournalStore(container: container)
        pendingDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("stateofmind-pending-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: pendingDirectory, withIntermediateDirectories: true)
        createdClipURLs = []
    }

    override func tearDownWithError() throws {
        if let pendingDirectory {
            try? FileManager.default.removeItem(at: pendingDirectory)
        }
        for url in createdClipURLs {
            try? FileManager.default.removeItem(at: url)
        }
        store = nil
        container = nil
        pendingDirectory = nil
    }

    func testProcessInsertsAnalyzedEntry() async throws {
        let clip = try makeTempClip()
        let pipeline = makePipeline(
            transcription: FixedPipelineTranscription(text: "um I feel burnout"),
            ollama: FixedPipelineOllama(
                analysis: OllamaAnalysis(
                    cleanedText: "I feel burnout",
                    sentimentScore: -0.4,
                    thematicTags: ["burnout"],
                    isHighRisk: false),
                model: "llama3.2"))

        let entry = try await pipeline.process(audioURL: clip, durationSeconds: 2)

        XCTAssertFalse(entry.id.isEmpty)
        XCTAssertEqual(entry.rawTranscript, "um I feel burnout")
        XCTAssertEqual(entry.cleanedTranscript, "I feel burnout")
        XCTAssertEqual(entry.sentimentScore, -0.4)
        XCTAssertEqual(entry.thematicTags, ["burnout"])
        XCTAssertEqual(entry.audioDurationSeconds, 2)
        XCTAssertFalse(entry.isHighRisk)
        XCTAssertEqual(entry.ollamaModel, "llama3.2")
        XCTAssertEqual(entry.promptVersion, OllamaPrompt.version)
        XCTAssertEqual(entry.speechEngine, "whisper")
        XCTAssertGreaterThanOrEqual(entry.transcriptionMilliseconds, 0)
        XCTAssertGreaterThanOrEqual(entry.analysisMilliseconds, 0)
        XCTAssertFalse(entry.cleanupFellBack)
        XCTAssertEqual(entry.reflection, "")

        let storedEntries = try store.entriesForToday()
        XCTAssertEqual(storedEntries.count, 1)
        XCTAssertEqual(storedEntries.first?.id, entry.id)
        XCTAssertTrue(try pipeline.pendingTakes().isEmpty)
    }

    func testProcessReconcilesParaphrasedCleanedText() async throws {
        let pipeline = makePipeline(
            transcription: FixedPipelineTranscription(text: "um I feel really stressed about work"),
            ollama: FixedPipelineOllama(
                analysis: OllamaAnalysis(
                    cleanedText: "I'm anxious about my job deadlines lately",
                    sentimentScore: -0.5,
                    thematicTags: ["work_stress"],
                    isHighRisk: false)))

        let entry = try await pipeline.process(
            audioURL: makeTempClip(),
            durationSeconds: 1.5)

        XCTAssertEqual(entry.cleanedTranscript, "I feel really stressed about work")
        XCTAssertEqual(entry.sentimentScore, -0.5)
        XCTAssertEqual(entry.thematicTags, ["work_stress"])
        XCTAssertTrue(entry.cleanupFellBack)
    }

    func testNearVerbatimCleanupDoesNotSetFallback() async throws {
        let pipeline = makePipeline(
            transcription: FixedPipelineTranscription(text: "um I feel really stressed about work you know"),
            ollama: FixedPipelineOllama(
                analysis: OllamaAnalysis(
                    cleanedText: "I feel really stressed about work",
                    sentimentScore: -0.2,
                    thematicTags: ["work_stress"],
                    isHighRisk: false)))

        let entry = try await pipeline.process(
            audioURL: makeTempClip(),
            durationSeconds: 1)

        XCTAssertEqual(entry.cleanedTranscript, "I feel really stressed about work")
        XCTAssertFalse(entry.cleanupFellBack)
    }

    func testSuccessDeletesTempClip() async throws {
        let clip = try makeTempClip()
        XCTAssertTrue(FileManager.default.fileExists(atPath: clip.path))

        let pipeline = makePipeline(
            transcription: FixedPipelineTranscription(text: "um hello"),
            ollama: FixedPipelineOllama(
                analysis: OllamaAnalysis(
                    cleanedText: "hello",
                    sentimentScore: 0.1,
                    thematicTags: ["gratitude"],
                    isHighRisk: false)))

        _ = try await pipeline.process(audioURL: clip, durationSeconds: 1)

        XCTAssertFalse(FileManager.default.fileExists(atPath: clip.path))
        XCTAssertTrue(try pipeline.pendingTakes().isEmpty)
    }

    func testDeletionErrorDoesNotFailSuccessfulSave() async throws {
        let clip = try makeTempClip()
        let pipeline = makePipeline(
            transcription: FixedPipelineTranscription(text: "um hello"),
            ollama: FixedPipelineOllama(
                analysis: OllamaAnalysis(
                    cleanedText: "hello",
                    sentimentScore: 0.1,
                    thematicTags: ["gratitude"],
                    isHighRisk: false)),
            fileManager: RemoveFailsFileManager())

        let entry = try await pipeline.process(audioURL: clip, durationSeconds: 1)

        XCTAssertEqual(entry.cleanedTranscript, "hello")
        XCTAssertEqual(try store.entriesForToday().count, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: clip.path))
    }

    func testJournalEntryProvenanceDefaults() {
        let entry = JournalEntry(
            id: "1",
            timestamp: Date(),
            rawTranscript: "raw",
            cleanedTranscript: "cleaned",
            sentimentScore: 0,
            thematicTags: [],
            audioDurationSeconds: 1,
            isHighRisk: false)

        XCTAssertEqual(entry.ollamaModel, "")
        XCTAssertEqual(entry.promptVersion, "")
        XCTAssertEqual(entry.speechEngine, "")
        XCTAssertEqual(entry.transcriptionMilliseconds, 0)
        XCTAssertEqual(entry.analysisMilliseconds, 0)
        XCTAssertFalse(entry.cleanupFellBack)
        XCTAssertEqual(entry.reflection, "")
    }

    func testProcessStoresOverriddenReflectionWithoutChangingCleanedText() async throws {
        let ollama = ReflectingPipelineOllama(
            analysis: OllamaAnalysis(
                cleanedText: "I'm anxious about my job deadlines lately",
                sentimentScore: -0.5,
                thematicTags: ["work_stress"],
                isHighRisk: false),
            reflection: "What already feels heavy?")
        let pipeline = makePipeline(
            transcription: FixedPipelineTranscription(text: "um I feel really stressed about work"),
            ollama: ollama)

        let entry = try await pipeline.process(
            audioURL: makeTempClip(),
            durationSeconds: 1.5)

        XCTAssertEqual(entry.reflection, "What already feels heavy?")
        XCTAssertEqual(entry.cleanedTranscript, "I feel really stressed about work")
        XCTAssertEqual(entry.rawTranscript, "um I feel really stressed about work")
        XCTAssertEqual(entry.sentimentScore, -0.5)
        XCTAssertEqual(entry.thematicTags, ["work_stress"])
        XCTAssertTrue(entry.cleanupFellBack)
        XCTAssertEqual(ollama.reflectedTranscript, "I feel really stressed about work")
        XCTAssertEqual(try store.entriesForToday().count, 1)
    }

    func testProcessInsertsWhenReflectionIsEmpty() async throws {
        let ollama = ReflectingPipelineOllama(analysis: Self.sampleAnalysis(), reflection: "")
        let pipeline = makePipeline(
            transcription: FixedPipelineTranscription(text: "um I feel burnout"),
            ollama: ollama)

        let entry = try await pipeline.process(
            audioURL: makeTempClip(),
            durationSeconds: 1)

        XCTAssertEqual(ollama.reflectedTranscript, "I feel burnout")
        XCTAssertEqual(entry.reflection, "")
        XCTAssertEqual(entry.cleanedTranscript, "I feel burnout")
        XCTAssertEqual(try store.entriesForToday().count, 1)
    }

    func testReflectionSanitizeKeepsFirstQuestionFromAdvice() {
        let raw = """
        You should take a walk and talk to a friend. Breathing will help you calm down.
        What already felt lighter today?
        """
        XCTAssertEqual(ReflectionPrompt.sanitize(raw), "What already felt lighter today?")
    }

    func testReflectionSanitizeDropsQuestionLongerThan140() {
        let question = String(repeating: "x", count: 140) + "?"
        XCTAssertEqual(question.count, 141)
        XCTAssertEqual(ReflectionPrompt.sanitize("  \(question)  "), "")
    }

    func testAnalysisFailureLeavesPendingBundleAndRemovesTempFile() async throws {
        let clip = try makeTempClip()
        let transcriber = CountingTranscription(results: [.success("um I feel burnout")])
        let pipeline = makePipeline(
            transcription: transcriber,
            ollama: FlippingOllama(
                failCount: 1,
                analysis: Self.sampleAnalysis()))

        do {
            _ = try await pipeline.process(audioURL: clip, durationSeconds: 2.5)
            XCTFail("Expected analysis to fail")
        } catch let error as OllamaClientError {
            XCTAssertEqual(error, .decodingFailed)
        }

        XCTAssertTrue(try store.entriesForToday().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: clip.path))
        XCTAssertEqual(transcriber.callCount, 1)

        let pending = try pipeline.pendingTakes()
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending[0].rawTranscript, "um I feel burnout")
        XCTAssertEqual(pending[0].durationSeconds, 2.5)
        XCTAssertEqual(pending[0].speechEngine, "whisper")
        XCTAssertTrue(FileManager.default.fileExists(atPath: pending[0].audioURL.path))
        XCTAssertEqual(pending[0].audioURL.lastPathComponent, "audio.caf")
        XCTAssertTrue(pending[0].audioURL.path.hasPrefix(pendingDirectory.path))
    }

    func testRetryOfAnalysisFailureInsertsEntryAndDeletesBundle() async throws {
        let clip = try makeTempClip()
        let transcriber = CountingTranscription(results: [.success("um I feel burnout")])
        let ollama = FlippingOllama(failCount: 1, analysis: Self.sampleAnalysis(), model: "test-model")
        let pipeline = makePipeline(transcription: transcriber, ollama: ollama)

        do {
            _ = try await pipeline.process(audioURL: clip, durationSeconds: 2)
            XCTFail("Expected analysis to fail")
        } catch {
            // pending bundle already on disk
        }

        let pending = try pipeline.pendingTakes()
        XCTAssertEqual(pending.count, 1)

        let entry = try await pipeline.retry(pending: pending[0])

        XCTAssertEqual(transcriber.callCount, 1)
        XCTAssertEqual(ollama.callCount, 2)
        XCTAssertEqual(entry.rawTranscript, "um I feel burnout")
        XCTAssertEqual(entry.cleanedTranscript, "I feel burnout")
        XCTAssertEqual(entry.ollamaModel, "test-model")
        XCTAssertEqual(entry.promptVersion, OllamaPrompt.version)
        XCTAssertEqual(try store.entriesForToday().count, 1)
        XCTAssertTrue(try pipeline.pendingTakes().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: pending[0].directoryURL.path))
    }

    func testTranscriptionFailureRetryRunsTranscriptionAgain() async throws {
        let clip = try makeTempClip()
        let transcriber = CountingTranscription(results: [
            .failure(TranscriptionError.emptyTranscript),
            .success("um I feel burnout"),
        ])
        let ollama = FlippingOllama(failCount: 0, analysis: Self.sampleAnalysis())
        let pipeline = makePipeline(transcription: transcriber, ollama: ollama)

        do {
            _ = try await pipeline.process(audioURL: clip, durationSeconds: 3)
            XCTFail("Expected transcription to fail")
        } catch let error as TranscriptionError {
            XCTAssertEqual(error, .emptyTranscript)
        }

        XCTAssertEqual(transcriber.callCount, 1)
        XCTAssertEqual(ollama.callCount, 0)
        XCTAssertTrue(try store.entriesForToday().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: clip.path))

        let pending = try pipeline.pendingTakes()
        XCTAssertEqual(pending.count, 1)
        XCTAssertNil(pending[0].rawTranscript)
        XCTAssertNil(pending[0].speechEngine)

        let entry = try await pipeline.retry(pending: pending[0])

        XCTAssertEqual(transcriber.callCount, 2)
        XCTAssertEqual(ollama.callCount, 1)
        XCTAssertEqual(entry.rawTranscript, "um I feel burnout")
        XCTAssertEqual(try store.entriesForToday().count, 1)
        XCTAssertTrue(try pipeline.pendingTakes().isEmpty)
    }

    func testDiscardRemovesPendingBundle() async throws {
        let clip = try makeTempClip()
        let pipeline = makePipeline(
            transcription: FixedPipelineTranscription(text: "um hello"),
            ollama: FlippingOllama(failCount: 1, analysis: Self.sampleAnalysis()))

        do {
            _ = try await pipeline.process(audioURL: clip, durationSeconds: 1)
            XCTFail("Expected analysis to fail")
        } catch {
            // expected
        }

        let pending = try pipeline.pendingTakes()
        XCTAssertEqual(pending.count, 1)
        let audioURL = pending[0].audioURL
        let directoryURL = pending[0].directoryURL
        XCTAssertTrue(FileManager.default.fileExists(atPath: audioURL.path))

        try pipeline.discard(pending: pending[0])

        XCTAssertTrue(try pipeline.pendingTakes().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: audioURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directoryURL.path))
        XCTAssertTrue(try store.entriesForToday().isEmpty)
    }

    func testWhisperFallbackIsStoredAsSpeech() async throws {
        let pipeline = makePipeline(
            transcription: TranscriptionRouter(
                primary: FailingWhisperStub(error: .whisperUnavailable),
                fallback: FixedPipelineTranscription(text: "hello from speech")),
            ollama: FixedPipelineOllama(analysis: Self.sampleAnalysis()))

        let entry = try await pipeline.process(
            audioURL: makeTempClip(),
            durationSeconds: 1)

        XCTAssertEqual(entry.rawTranscript, "hello from speech")
        XCTAssertEqual(entry.speechEngine, "speech")
    }

    func testWhisperProcessFailureFallbackIsStoredAsSpeech() async throws {
        let pipeline = makePipeline(
            transcription: TranscriptionRouter(
                primary: FailingWhisperStub(error: .whisperProcessFailed),
                fallback: FixedPipelineTranscription(text: "fallback speech")),
            ollama: FixedPipelineOllama(analysis: Self.sampleAnalysis()))

        let entry = try await pipeline.process(
            audioURL: makeTempClip(),
            durationSeconds: 1)

        XCTAssertEqual(entry.speechEngine, "speech")
        XCTAssertEqual(entry.rawTranscript, "fallback speech")
    }

    private func makePipeline(
        transcription: any TranscriptionServing,
        ollama: any OllamaAnalyzing,
        fileManager: FileManager = .default) -> JournalPipeline
    {
        JournalPipeline(
            transcription: transcription,
            ollama: ollama,
            store: store,
            pendingDirectory: pendingDirectory,
            fileManager: fileManager)
    }

    private func makeTempClip() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("stateofmind-\(UUID().uuidString).caf")
        try Data("clip".utf8).write(to: url)
        createdClipURLs.append(url)
        return url
    }

    private static func sampleAnalysis() -> OllamaAnalysis {
        OllamaAnalysis(
            cleanedText: "I feel burnout",
            sentimentScore: -0.4,
            thematicTags: ["burnout"],
            isHighRisk: false)
    }
}

private struct FixedPipelineTranscription: TranscriptionServing {
    let text: String

    func transcribe(audioURL _: URL) async throws -> String {
        text
    }
}

private struct FixedPipelineOllama: OllamaAnalyzing {
    let analysis: OllamaAnalysis
    var model: String = OllamaClient.defaultModel

    func analyze(rawTranscript _: String) async throws -> OllamaAnalysis {
        analysis
    }
}

private final class ReflectingPipelineOllama: OllamaAnalyzing, @unchecked Sendable {
    let analysis: OllamaAnalysis
    var model: String = OllamaClient.defaultModel
    let reflection: String
    private(set) var reflectedTranscript: String?

    init(
        analysis: OllamaAnalysis,
        reflection: String,
        model: String = OllamaClient.defaultModel)
    {
        self.analysis = analysis
        self.reflection = reflection
        self.model = model
    }

    func analyze(rawTranscript _: String) async throws -> OllamaAnalysis {
        analysis
    }

    func reflect(cleanedTranscript: String) async -> String {
        reflectedTranscript = cleanedTranscript
        return reflection
    }
}

private final class CountingTranscription: TranscriptionServing, @unchecked Sendable {
    private let results: [Result<String, Error>]
    private(set) var callCount = 0

    init(results: [Result<String, Error>]) {
        self.results = results
    }

    func transcribe(audioURL _: URL) async throws -> String {
        callCount += 1
        guard callCount <= results.count else {
            throw TranscriptionError.emptyTranscript
        }
        return try results[callCount - 1].get()
    }
}

private final class FlippingOllama: OllamaAnalyzing, @unchecked Sendable {
    private let failCount: Int
    private let analysis: OllamaAnalysis
    let model: String
    private(set) var callCount = 0

    init(failCount: Int, analysis: OllamaAnalysis, model: String = OllamaClient.defaultModel) {
        self.failCount = failCount
        self.analysis = analysis
        self.model = model
    }

    func analyze(rawTranscript _: String) async throws -> OllamaAnalysis {
        callCount += 1
        if callCount <= failCount {
            throw OllamaClientError.decodingFailed
        }
        return analysis
    }
}

private struct FailingWhisperStub: TranscriptionServing {
    let error: TranscriptionError

    func transcribe(audioURL _: URL) async throws -> String {
        throw error
    }
}

private final class RemoveFailsFileManager: FileManager, @unchecked Sendable {
    override func removeItem(at _: URL) throws {
        throw CocoaError(.fileWriteUnknown)
    }
}
