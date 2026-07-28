import Foundation
import Speech

struct SpeechTranscriptionService: TranscriptionServing {
    private let ensureSpeechAuthorization: @Sendable () async throws -> Void

    init(ensureSpeechAuthorization: (@Sendable () async throws -> Void)? = nil) {
        self.ensureSpeechAuthorization = ensureSpeechAuthorization ?? { try await Self.ensureSpeechAuthorization() }
    }

    func transcribe(audioURL: URL) async throws -> String {
        try await ensureSpeechAuthorization()

        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            throw TranscriptionError.speechUnavailable
        }

        let request = SFSpeechURLRecognitionRequest(url: audioURL)
        request.shouldReportPartialResults = false

        let text = try await recognize(request: request, with: recognizer)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw TranscriptionError.emptyTranscript
        }
        return trimmed
    }

    private func recognize(
        request: SFSpeechURLRecognitionRequest,
        with recognizer: SFSpeechRecognizer) async throws -> String
    {
        try await withCheckedThrowingContinuation { continuation in
            var hasResumed = false
            let lock = NSLock()

            func resumeOnce(with result: Result<String, Error>) {
                lock.lock()
                defer { lock.unlock() }
                guard !hasResumed else { return }
                hasResumed = true
                continuation.resume(with: result)
            }

            recognizer.recognitionTask(with: request) { result, error in
                if let error {
                    resumeOnce(with: .failure(error))
                    return
                }
                guard let result, result.isFinal else { return }
                resumeOnce(with: .success(result.bestTranscription.formattedString))
            }
        }
    }

    private static func ensureSpeechAuthorization() async throws {
        let status = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        guard status == .authorized else {
            throw TranscriptionError.speechAuthorizationDenied
        }
    }
}
