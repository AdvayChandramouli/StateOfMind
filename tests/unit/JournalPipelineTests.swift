import SwiftData
import XCTest
@testable import StateOfMind

@MainActor
final class JournalPipelineTests: XCTestCase {
    private var container: ModelContainer!
    private var store: JournalStore!

    override func setUpWithError() throws {
        container = try ModelContainerFactory.makeInMemory()
        store = JournalStore(container: container)
    }

    func testProcessInsertsAnalyzedEntry() async throws {
        let pipeline = JournalPipeline(
            transcription: FixedPipelineTranscription(text: "um I feel burnout"),
            ollama: FixedPipelineOllama(
                analysis: OllamaAnalysis(
                    cleanedText: "I feel burnout",
                    sentimentScore: -0.4,
                    thematicTags: ["burnout"],
                    isHighRisk: false)),
            store: store)

        let entry = try await pipeline.process(
            audioURL: URL(fileURLWithPath: "/tmp/a.caf"),
            durationSeconds: 2)

        XCTAssertFalse(entry.id.isEmpty)
        XCTAssertEqual(entry.rawTranscript, "um I feel burnout")
        XCTAssertEqual(entry.cleanedTranscript, "I feel burnout")
        XCTAssertEqual(entry.sentimentScore, -0.4)
        XCTAssertEqual(entry.thematicTags, ["burnout"])
        XCTAssertEqual(entry.audioDurationSeconds, 2)
        XCTAssertFalse(entry.isHighRisk)

        let storedEntries = try store.entriesForToday()
        XCTAssertEqual(storedEntries.count, 1)
        XCTAssertEqual(storedEntries.first?.id, entry.id)
    }

    func testProcessReconcilesParaphrasedCleanedText() async throws {
        let pipeline = JournalPipeline(
            transcription: FixedPipelineTranscription(text: "um I feel really stressed about work"),
            ollama: FixedPipelineOllama(
                analysis: OllamaAnalysis(
                    cleanedText: "I'm anxious about my job deadlines lately",
                    sentimentScore: -0.5,
                    thematicTags: ["work_stress"],
                    isHighRisk: false)),
            store: store)

        let entry = try await pipeline.process(
            audioURL: URL(fileURLWithPath: "/tmp/a.caf"),
            durationSeconds: 1.5)

        XCTAssertEqual(entry.cleanedTranscript, "I feel really stressed about work")
        XCTAssertEqual(entry.sentimentScore, -0.5)
        XCTAssertEqual(entry.thematicTags, ["work_stress"])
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

    func analyze(rawTranscript _: String) async throws -> OllamaAnalysis {
        analysis
    }
}
