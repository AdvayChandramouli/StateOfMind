import XCTest
@testable import StateOfMind

final class TranscriptionRouterTests: XCTestCase {
    func testRouterFallsBackWhenWhisperUnavailable() async throws {
        let router = TranscriptionRouter(
            primary: FailingWhisper(),
            fallback: FixedSpeech(text: "hello from speech"))
        let text = try await router.transcribe(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(text, "hello from speech")
    }

    func testRouterFallsBackWhenWhisperProcessFails() async throws {
        let router = TranscriptionRouter(
            primary: FailingWhisper(error: .whisperProcessFailed),
            fallback: FixedSpeech(text: "fallback after process failure"))
        let text = try await router.transcribe(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(text, "fallback after process failure")
    }

    func testWhisperMapsMissingBinaryToProcessFailed() async {
        let service = WhisperTranscriptionService(
            environment: [
                "STATEOFMIND_WHISPER_BIN": "/path/that/does/not/exist/whisper-cli",
                "STATEOFMIND_WHISPER_MODEL": "/path/that/does/not/exist/model.bin",
            ])
        do {
            _ = try await service.transcribe(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
            XCTFail("Expected whisperProcessFailed")
        } catch let error as TranscriptionError {
            XCTAssertEqual(error, .whisperProcessFailed)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testRouterUsesPrimaryWhenWhisperSucceeds() async throws {
        let router = TranscriptionRouter(
            primary: FixedSpeech(text: "hello from whisper"),
            fallback: FixedSpeech(text: "hello from speech"))
        let text = try await router.transcribe(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(text, "hello from whisper")
    }

    func testTranscribeWithEngineReportsSpeechWhenWhisperUnavailable() async throws {
        let router = TranscriptionRouter(
            primary: FailingWhisper(),
            fallback: FixedSpeech(text: "hello from speech"))
        let result = try await router.transcribeWithEngine(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(result.text, "hello from speech")
        XCTAssertEqual(result.engine, "speech")
    }

    func testTranscribeWithEngineReportsSpeechWhenWhisperProcessFails() async throws {
        let router = TranscriptionRouter(
            primary: FailingWhisper(error: .whisperProcessFailed),
            fallback: FixedSpeech(text: "fallback after process failure"))
        let result = try await router.transcribeWithEngine(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(result.text, "fallback after process failure")
        XCTAssertEqual(result.engine, "speech")
    }

    func testTranscribeWithEngineReportsWhisperOnPrimarySuccess() async throws {
        let router = TranscriptionRouter(
            primary: FixedSpeech(text: "hello from whisper"),
            fallback: FixedSpeech(text: "hello from speech"))
        let result = try await router.transcribeWithEngine(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(result.text, "hello from whisper")
        XCTAssertEqual(result.engine, "whisper")
    }
}

private struct FailingWhisper: TranscriptionServing {
    let error: TranscriptionError

    init(error: TranscriptionError = .whisperUnavailable) {
        self.error = error
    }

    func transcribe(audioURL _: URL) async throws -> String {
        throw error
    }
}

private struct FixedSpeech: TranscriptionServing {
    let text: String

    func transcribe(audioURL _: URL) async throws -> String {
        text
    }
}
