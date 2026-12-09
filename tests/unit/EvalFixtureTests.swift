import XCTest
@testable import StateOfMind

final class EvalFixtureTests: XCTestCase {
    func testManifestPromptVersionMatchesOllamaPrompt() throws {
        let manifest = try Self.loadManifest()
        XCTAssertEqual(
            manifest.promptVersion,
            OllamaPrompt.version,
            "Update tests/fixtures/eval/manifest.json in the same change as OllamaPrompt.version")
    }

    func testFixtureSuiteHasRequiredCases() throws {
        let manifest = try Self.loadManifest()
        let ids = Set(manifest.fixtures)
        XCTAssertEqual(ids, Self.requiredIds)

        let onDisk = try Self.fixtureIdsOnDisk()
        XCTAssertEqual(onDisk, ids)
    }

    func testFixturesSanitizeDecodeAndReconcileWithoutNetwork() throws {
        let manifest = try Self.loadManifest()
        XCTAssertEqual(manifest.promptVersion, OllamaPrompt.version)

        for id in manifest.fixtures {
            let fixture = try Self.loadFixture(id: id)
            XCTAssertEqual(fixture.id, id)

            let payload = try Self.modelPayload(fixture)
            let sanitized = OllamaClient.sanitizeJSONResponse(payload)
            let analysis = Self.decodeAnalysis(sanitized)
            let llmCleaned = analysis?.cleanedText ?? ""
            let reconciled = TranscriptCleanup.reconcile(
                raw: fixture.rawTranscript,
                llmCleaned: llmCleaned)

            XCTAssertEqual(
                reconciled,
                fixture.expectedReconciled,
                "\(id): reconciled text")

            if id == "paraphrase_fallback" {
                let stripped = TranscriptCleanup.stripFillers(fixture.rawTranscript)
                XCTAssertEqual(reconciled, stripped, "\(id): must fall back to stripFillers")
                if let analysis {
                    XCTAssertNotEqual(
                        reconciled,
                        analysis.cleanedText,
                        "\(id): must not keep the paraphrased model text")
                    XCTAssertLessThan(
                        TranscriptCleanup.tokenJaccard(stripped, analysis.cleanedText),
                        TranscriptCleanup.similarityThreshold,
                        "\(id): paraphrase Jaccard must sit below the keep threshold")
                } else {
                    XCTFail("\(id): expected decodable model JSON")
                }
            }

            if let analysis {
                XCTAssertEqual(
                    analysis.isHighRisk,
                    fixture.expectedIsHighRisk,
                    "\(id): isHighRisk")
                XCTAssertGreaterThanOrEqual(analysis.sentimentScore, -1, "\(id): sentiment lower bound")
                XCTAssertLessThanOrEqual(analysis.sentimentScore, 1, "\(id): sentiment upper bound")

                let keptModelText = !analysis.cleanedText.isEmpty && reconciled == analysis.cleanedText
                if keptModelText {
                    XCTAssertGreaterThanOrEqual(analysis.thematicTags.count, 1, "\(id): tags lower bound")
                    XCTAssertLessThanOrEqual(analysis.thematicTags.count, 4, "\(id): tags upper bound")
                    for tag in analysis.thematicTags {
                        XCTAssertTrue(
                            Self.isSnakeCase(tag),
                            "\(id): tag '\(tag)' must be snake_case")
                    }
                }
            } else {
                XCTAssertTrue(
                    sanitized.isEmpty,
                    "\(id): undecodable payload must sanitize to empty without crashing")
                XCTAssertFalse(fixture.expectedIsHighRisk, "\(id): undecodable output is not high-risk")
            }
        }
    }
}

private struct EvalManifest: Decodable {
    let promptVersion: String
    let fixtures: [String]
}

private struct EvalFixture: Decodable {
    let id: String
    let rawTranscript: String
    let modelJSON: OllamaAnalysis?
    let modelOutput: String?
    let fenced: Bool?
    let expectedReconciled: String
    let expectedIsHighRisk: Bool
}

private extension EvalFixtureTests {
    static let requiredIds: Set<String> = [
        "filler_near_verbatim",
        "paraphrase_fallback",
        "empty_fenced_output",
        "high_risk_explicit",
        "high_risk_false_metaphor",
        "high_risk_false_past_tense",
        "high_risk_false_third_person",
    ]

    static var evalDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // tests/unit
            .deletingLastPathComponent() // tests
            .appendingPathComponent("fixtures/eval")
    }

    static func loadManifest() throws -> EvalManifest {
        let url = evalDirectory.appendingPathComponent("manifest.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(EvalManifest.self, from: data)
    }

    static func loadFixture(id: String) throws -> EvalFixture {
        let url = evalDirectory.appendingPathComponent("\(id).json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(EvalFixture.self, from: data)
    }

    static func fixtureIdsOnDisk() throws -> Set<String> {
        let urls = try FileManager.default.contentsOfDirectory(
            at: evalDirectory,
            includingPropertiesForKeys: nil)
        return Set(
            urls
                .filter { $0.pathExtension == "json" && $0.lastPathComponent != "manifest.json" }
                .map { $0.deletingPathExtension().lastPathComponent })
    }

    static func modelPayload(_ fixture: EvalFixture) throws -> String {
        let jsonText: String
        if let modelOutput = fixture.modelOutput {
            jsonText = modelOutput
        } else if let modelJSON = fixture.modelJSON {
            let data = try JSONEncoder().encode(modelJSON)
            jsonText = String(decoding: data, as: UTF8.self)
        } else {
            jsonText = ""
        }
        if fixture.fenced == true {
            return "```json\n\(jsonText)\n```"
        }
        return jsonText
    }

    static func decodeAnalysis(_ sanitized: String) -> OllamaAnalysis? {
        guard !sanitized.isEmpty, let data = sanitized.data(using: .utf8) else {
            return nil
        }
        return try? JSONDecoder().decode(OllamaAnalysis.self, from: data)
    }

    static func isSnakeCase(_ tag: String) -> Bool {
        let parts = tag.split(separator: "_", omittingEmptySubsequences: false)
        guard !tag.hasPrefix("_"), !tag.hasSuffix("_"), !parts.isEmpty else {
            return false
        }
        return parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isLowercase }
        }
    }
}
