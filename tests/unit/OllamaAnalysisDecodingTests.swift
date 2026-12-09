import XCTest
@testable import StateOfMind

final class OllamaAnalysisDecodingTests: XCTestCase {
    func testDecodesPRDExample() throws {
        let data = try XCTUnwrap("""
        {"cleaned_text":"I've been feeling overwhelmed with work deadlines lately and I'm not sure if I can keep up.","sentiment_score":-0.6,"thematic_tags":["work_stress","burnout","uncertainty"],"is_high_risk":false}
        """.data(using: .utf8))
        let analysis = try JSONDecoder().decode(OllamaAnalysis.self, from: data)
        XCTAssertEqual(
            analysis.cleanedText,
            "I've been feeling overwhelmed with work deadlines lately and I'm not sure if I can keep up.")
        XCTAssertEqual(analysis.sentimentScore, -0.6, accuracy: 0.001)
        XCTAssertEqual(analysis.thematicTags.count, 3)
        XCTAssertEqual(analysis.thematicTags, ["work_stress", "burnout", "uncertainty"])
        XCTAssertFalse(analysis.isHighRisk)
    }

    func testDecodingFailsWhenRequiredFieldMissing() throws {
        let data = try XCTUnwrap("""
        {"sentiment_score":-0.6,"thematic_tags":["work_stress"],"is_high_risk":false}
        """.data(using: .utf8))
        XCTAssertThrowsError(try JSONDecoder().decode(OllamaAnalysis.self, from: data))
    }
}
