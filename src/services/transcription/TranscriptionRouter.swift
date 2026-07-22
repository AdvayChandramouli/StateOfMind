import Foundation

struct TranscriptionRouter: TranscriptionServing {
    private let primary: any TranscriptionServing
    private let fallback: any TranscriptionServing

    init(
        primary: any TranscriptionServing = WhisperTranscriptionService(),
        fallback: any TranscriptionServing = SpeechTranscriptionService()
    ) {
        self.primary = primary
        self.fallback = fallback
    }

    func transcribe(audioURL: URL) async throws -> String {
        do {
            return try await primary.transcribe(audioURL: audioURL)
        } catch TranscriptionError.whisperUnavailable, TranscriptionError.whisperProcessFailed {
            return try await fallback.transcribe(audioURL: audioURL)
        }
    }
}
