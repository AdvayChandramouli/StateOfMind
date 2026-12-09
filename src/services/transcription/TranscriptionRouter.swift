import Foundation

struct TranscribedText: Equatable, Sendable {
    static let whisperEngine = "whisper"
    static let speechEngine = "speech"

    let text: String
    let engine: String
}

struct TranscriptionRouter: TranscriptionServing {
    private let primary: any TranscriptionServing
    private let fallback: any TranscriptionServing

    init(
        primary: any TranscriptionServing = WhisperTranscriptionService(),
        fallback: any TranscriptionServing = SpeechTranscriptionService())
    {
        self.primary = primary
        self.fallback = fallback
    }

    func transcribe(audioURL: URL) async throws -> String {
        try await transcribeWithEngine(audioURL: audioURL).text
    }

    func transcribeWithEngine(audioURL: URL) async throws -> TranscribedText {
        do {
            let text = try await primary.transcribe(audioURL: audioURL)
            return TranscribedText(text: text, engine: TranscribedText.whisperEngine)
        } catch TranscriptionError.whisperUnavailable, TranscriptionError.whisperProcessFailed {
            let text = try await fallback.transcribe(audioURL: audioURL)
            return TranscribedText(text: text, engine: TranscribedText.speechEngine)
        }
    }
}
