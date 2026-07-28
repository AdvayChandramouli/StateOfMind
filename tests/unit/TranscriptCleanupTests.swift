import XCTest
@testable import StateOfMind

final class TranscriptCleanupTests: XCTestCase {
    func testStripFillersRemovesUmUhAhLikeYouKnow() {
        let raw = "um uh ah like I feel stressed you know about work"
        let stripped = TranscriptCleanup.stripFillers(raw)
        XCTAssertEqual(stripped, "I feel stressed about work")
    }

    func testStripFillersIsCaseInsensitiveAndCollapsesFalseStarts() {
        let raw = "UM I I was- I was thinking about sleep ER"
        let stripped = TranscriptCleanup.stripFillers(raw)
        XCTAssertEqual(stripped, "I was thinking about sleep")
    }

    func testStripFillersReturnsEmptyWhenOnlyFillers() {
        XCTAssertEqual(TranscriptCleanup.stripFillers("um uh like you know"), "")
    }

    func testReconcileKeepsLLMWhenAboveThreshold() {
        let raw = "um I feel really stressed about work you know"
        let llm = "I feel really stressed about work"
        let result = TranscriptCleanup.reconcile(raw: raw, llmCleaned: llm)
        XCTAssertEqual(result, llm)
        let baseline = TranscriptCleanup.stripFillers(raw)
        XCTAssertGreaterThanOrEqual(
            TranscriptCleanup.tokenJaccard(baseline, llm),
            TranscriptCleanup.similarityThreshold)
    }

    func testReconcileFallsBackWhenBelowThreshold() {
        let raw = "um I feel really stressed about work"
        let paraphrased = "I'm anxious about my job deadlines lately"
        let result = TranscriptCleanup.reconcile(raw: raw, llmCleaned: paraphrased)
        XCTAssertEqual(result, "I feel really stressed about work")
        let baseline = TranscriptCleanup.stripFillers(raw)
        XCTAssertLessThan(
            TranscriptCleanup.tokenJaccard(baseline, paraphrased),
            TranscriptCleanup.similarityThreshold)
    }

    func testReconcileUsesRawWhenStripIsEmpty() {
        let raw = "um uh like"
        let paraphrased = "Everything is fine"
        let result = TranscriptCleanup.reconcile(raw: raw, llmCleaned: paraphrased)
        XCTAssertEqual(result, raw)
    }

    func testTokenJaccardBoundaryAroundThreshold() {
        // Identical token sets → 1.0 (pass)
        XCTAssertEqual(
            TranscriptCleanup.tokenJaccard("I feel stressed about work", "I feel stressed about work"),
            1.0,
            accuracy: 0.0001)

        // Heavy rewrite → well below 0.85 (fail)
        let low = TranscriptCleanup.tokenJaccard(
            "I feel really stressed about work",
            "I'm anxious about my job")
        XCTAssertLessThan(low, TranscriptCleanup.similarityThreshold)
    }
}
