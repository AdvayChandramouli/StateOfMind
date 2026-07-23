import Foundation

struct WhisperTranscriptionService: TranscriptionServing {
    private let environment: [String: String]
    private let fileManager: FileManager

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default
    ) {
        self.environment = environment
        self.fileManager = fileManager
    }

    func transcribe(audioURL: URL) async throws -> String {
        guard
            let bin = environment["STATEOFMIND_WHISPER_BIN"],
            let model = environment["STATEOFMIND_WHISPER_MODEL"],
            !bin.isEmpty,
            !model.isEmpty
        else {
            throw TranscriptionError.whisperUnavailable
        }

        guard fileManager.isExecutableFile(atPath: bin) else {
            throw TranscriptionError.whisperProcessFailed
        }

        return try await Task.detached {
            try Self.runWhisper(bin: bin, model: model, audioURL: audioURL)
        }.value
    }

    private static func runWhisper(bin: String, model: String, audioURL: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: bin)
        process.arguments = ["-m", model, "-f", audioURL.path, "-nt"]

        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            throw TranscriptionError.whisperProcessFailed
        }
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            throw TranscriptionError.whisperProcessFailed
        }

        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !text.isEmpty else {
            throw TranscriptionError.whisperProcessFailed
        }

        return text
    }
}
