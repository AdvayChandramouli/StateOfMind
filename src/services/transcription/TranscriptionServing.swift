import Foundation

enum TranscriptionError: Error, Equatable {
    case whisperUnavailable
    case whisperProcessFailed
    case speechUnavailable
    case speechAuthorizationDenied
    case emptyTranscript
}

protocol TranscriptionServing: Sendable {
    func transcribe(audioURL: URL) async throws -> String
}
