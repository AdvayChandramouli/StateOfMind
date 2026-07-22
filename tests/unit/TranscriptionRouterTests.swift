import XCTest
@testable import StateOfMind

final class TranscriptionRouterTests: XCTestCase {
    func testRouterFallsBackWhenWhisperUnavailable() async throws {
        let router = TranscriptionRouter(
            primary: FailingWhisper(),
            fallback: FixedSpeech(text: "hello from speech")
        )
        let text = try await router.transcribe(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(text, "hello from speech")
    }

    func testRouterFallsBackWhenWhisperProcessFails() async throws {
        let router = TranscriptionRouter(
            primary: FailingWhisper(error: .whisperProcessFailed),
            fallback: FixedSpeech(text: "fallback after process failure")
        )
        let text = try await router.transcribe(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(text, "fallback after process failure")
    }

    func testRouterUsesPrimaryWhenWhisperSucceeds() async throws {
        let router = TranscriptionRouter(
            primary: FixedSpeech(text: "hello from whisper"),
            fallback: FixedSpeech(text: "hello from speech")
        )
        let text = try await router.transcribe(audioURL: URL(fileURLWithPath: "/tmp/x.caf"))
        XCTAssertEqual(text, "hello from whisper")
    }
}

private struct FailingWhisper: TranscriptionServing {
    let error: TranscriptionError

    init(error: TranscriptionError = .whisperUnavailable) {
        self.error = error
    }

    func transcribe(audioURL: URL) async throws -> String {
        throw error
    }
}

private struct FixedSpeech: TranscriptionServing {
    let text: String

    func transcribe(audioURL: URL) async throws -> String {
        text
    }
}
