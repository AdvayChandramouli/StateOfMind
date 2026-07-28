import XCTest
@testable import StateOfMind

final class AppConfigSnapshotTests: XCTestCase {
    func testWhisperPathsPresentWhenEnvSet() {
        let snapshot = AppConfigSnapshot(
            environment: [
                "STATEOFMIND_WHISPER_BIN": "/usr/local/bin/whisper-cli",
                "STATEOFMIND_WHISPER_MODEL": "/models/ggml-base.en.bin",
            ])

        XCTAssertEqual(snapshot.whisperBin, "/usr/local/bin/whisper-cli")
        XCTAssertEqual(snapshot.whisperModel, "/models/ggml-base.en.bin")
        XCTAssertEqual(snapshot.whisperBinDisplay, "/usr/local/bin/whisper-cli")
        XCTAssertEqual(snapshot.whisperModelDisplay, "/models/ggml-base.en.bin")
    }

    func testWhisperPathsAbsentShowSpeechFallback() {
        let snapshot = AppConfigSnapshot(environment: [:])

        XCTAssertNil(snapshot.whisperBin)
        XCTAssertNil(snapshot.whisperModel)
        XCTAssertEqual(snapshot.whisperBinDisplay, AppConfigSnapshot.whisperUnsetDisplay)
        XCTAssertEqual(snapshot.whisperModelDisplay, AppConfigSnapshot.whisperUnsetDisplay)
        XCTAssertEqual(snapshot.whisperBinDisplay, "Not set — Speech fallback")
    }

    func testEmptyWhisperEnvTreatedAsUnset() {
        let snapshot = AppConfigSnapshot(
            environment: [
                "STATEOFMIND_WHISPER_BIN": "",
                "STATEOFMIND_WHISPER_MODEL": "",
            ])

        XCTAssertNil(snapshot.whisperBin)
        XCTAssertNil(snapshot.whisperModel)
        XCTAssertEqual(snapshot.whisperBinDisplay, AppConfigSnapshot.whisperUnsetDisplay)
        XCTAssertEqual(snapshot.whisperModelDisplay, AppConfigSnapshot.whisperUnsetDisplay)
    }

    func testHotkeyAndOllamaDefaults() {
        let snapshot = AppConfigSnapshot(environment: [:])

        XCTAssertEqual(snapshot.hotkeyLabel, "fn / Globe")
        XCTAssertEqual(snapshot.ollamaModel, OllamaClient.defaultModel)
        XCTAssertEqual(snapshot.ollamaURL, OllamaClient.defaultEndpoint.absoluteString)
        XCTAssertEqual(snapshot.ollamaModel, "llama3.2")
        XCTAssertEqual(snapshot.ollamaURL, "http://127.0.0.1:11434/api/generate")
    }
}
