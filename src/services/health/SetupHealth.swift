import ApplicationServices
import AVFoundation
import Foundation

enum SetupHealthStatus: String, Equatable {
    case ok
    case missing
    case error
}

struct SetupHealthRow: Equatable {
    let name: String
    let status: SetupHealthStatus
    let hint: String
}

/// Reports whether microphone, Accessibility, Whisper, and Ollama are ready.
/// Permission, file, and URL checks are injectable so tests never touch TCC or the network.
struct SetupHealth {
    static let timeoutSeconds: TimeInterval = 2

    /// Builds a probe closure whose URL read stays in this module.
    /// An `@MainActor` test that touches `URL` properties aborts on macOS 15 /
    /// Xcode 26.3 (`+[Swift.MainActor scheme]`).
    @inline(never)
    static func capturingProbe(_ capture: @escaping (String) -> Void) -> (URL) async throws -> Void {
        { url in
            capture(Self.probeURLString(url))
        }
    }

    @inline(never)
    static func probeURLString(_ url: URL) -> String {
        var text = ""
        if let scheme = url.scheme {
            text += scheme
            text += "://"
        }
        if let host = url.host {
            text += host
        }
        if let port = url.port {
            text += ":"
            text += String(port)
        }
        return text
    }

    static let microphoneName = "Microphone"
    static let accessibilityName = "Accessibility"
    static let whisperName = "Whisper"
    static let ollamaName = "Ollama"

    private let microphoneAuthorization: () -> AVAuthorizationStatus
    private let isAccessibilityTrusted: () -> Bool
    private let fileExists: (String) -> Bool
    private let probeURL: (URL) async throws -> Void
    private let timeout: TimeInterval

    init(
        microphoneAuthorization: (() -> AVAuthorizationStatus)? = nil,
        isAccessibilityTrusted: (() -> Bool)? = nil,
        fileExists: ((String) -> Bool)? = nil,
        probeURL: ((URL) async throws -> Void)? = nil,
        timeout: TimeInterval = SetupHealth.timeoutSeconds)
    {
        self.microphoneAuthorization = microphoneAuthorization ?? {
            AVCaptureDevice.authorizationStatus(for: .audio)
        }
        self.isAccessibilityTrusted = isAccessibilityTrusted ?? {
            AXIsProcessTrusted()
        }
        self.fileExists = fileExists ?? Self.isRegularFile
        self.timeout = timeout
        self.probeURL = probeURL ?? { url in
            try await Self.defaultProbe(url: url, timeout: timeout)
        }
    }

    /// Live entry point for Settings. Uses system permission readers, the filesystem, and a short HTTP probe.
    @MainActor
    static func check(prefs: AppPreferences) async -> [SetupHealthRow] {
        await SetupHealth().check(prefs: prefs)
    }

    @MainActor
    func check(prefs: AppPreferences) async -> [SetupHealthRow] {
        [
            microphoneRow(),
            accessibilityRow(),
            whisperRow(
                bin: prefs.resolvedWhisperBin,
                model: prefs.resolvedWhisperModel),
            await ollamaRow(urlString: prefs.resolvedOllamaURL),
        ]
    }

    // MARK: - Rows

    private func microphoneRow() -> SetupHealthRow {
        switch microphoneAuthorization() {
        case .authorized:
            return SetupHealthRow(name: Self.microphoneName, status: .ok, hint: "")
        case .notDetermined:
            return SetupHealthRow(
                name: Self.microphoneName,
                status: .missing,
                hint: "Open System Settings and allow Microphone access.")
        case .denied, .restricted:
            return SetupHealthRow(
                name: Self.microphoneName,
                status: .error,
                hint: "Open System Settings and allow Microphone access.")
        @unknown default:
            return SetupHealthRow(
                name: Self.microphoneName,
                status: .error,
                hint: "Open System Settings and allow Microphone access.")
        }
    }

    private func accessibilityRow() -> SetupHealthRow {
        if isAccessibilityTrusted() {
            return SetupHealthRow(name: Self.accessibilityName, status: .ok, hint: "")
        }
        return SetupHealthRow(
            name: Self.accessibilityName,
            status: .missing,
            hint: "Turn on Accessibility for StateOfMind in System Settings.")
    }

    private func whisperRow(bin: String, model: String) -> SetupHealthRow {
        let binPath = bin.trimmingCharacters(in: .whitespacesAndNewlines)
        let modelPath = model.trimmingCharacters(in: .whitespacesAndNewlines)
        if binPath.isEmpty || modelPath.isEmpty {
            return SetupHealthRow(
                name: Self.whisperName,
                status: .missing,
                hint: "Speech will be used until a Whisper binary and model path are set.")
        }
        if fileExists(binPath), fileExists(modelPath) {
            return SetupHealthRow(name: Self.whisperName, status: .ok, hint: "")
        }
        return SetupHealthRow(
            name: Self.whisperName,
            status: .error,
            hint: "Set a valid Whisper binary and model path in Settings.")
    }

    private func ollamaRow(urlString: String) async -> SetupHealthRow {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return SetupHealthRow(
                name: Self.ollamaName,
                status: .missing,
                hint: "Set an Ollama URL in Settings.")
        }
        guard let url = URL(string: trimmed), url.scheme != nil, url.host != nil else {
            return SetupHealthRow(
                name: Self.ollamaName,
                status: .error,
                hint: "Start Ollama and pull the configured model.")
        }
        do {
            try await Self.runWithTimeout(seconds: timeout) {
                try await probeURL(url)
            }
            return SetupHealthRow(name: Self.ollamaName, status: .ok, hint: "")
        } catch {
            return SetupHealthRow(
                name: Self.ollamaName,
                status: .error,
                hint: "Start Ollama and pull the configured model.")
        }
    }

    // MARK: - Defaults

    private static func isRegularFile(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
        return exists && !isDirectory.boolValue
    }

    private static func defaultProbe(url: URL, timeout: TimeInterval) async throws {
        var head = URLRequest(url: url)
        head.httpMethod = "HEAD"
        head.timeoutInterval = timeout
        do {
            let (_, response) = try await URLSession.shared.data(for: head)
            if response is HTTPURLResponse {
                return
            }
        } catch {
            // Some servers reject HEAD; GET still proves the endpoint is up.
        }

        var get = URLRequest(url: url)
        get.httpMethod = "GET"
        get.timeoutInterval = timeout
        let (_, response) = try await URLSession.shared.data(for: get)
        guard response is HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
    }

    /// First of the probe or the timeout wins. The loser is cancelled and not awaited, so a hang cannot block `check`.
    private static func runWithTimeout(
        seconds: TimeInterval,
        operation: @escaping () async throws -> Void) async throws
    {
        let nanos = UInt64(max(0, seconds) * 1_000_000_000)
        try await withCheckedThrowingContinuation { continuation in
            let gate = SetupHealthTimeoutGate(continuation)
            let work = Task {
                do {
                    try await operation()
                    gate.resume(.success(()))
                } catch {
                    gate.resume(.failure(error))
                }
            }
            Task {
                do {
                    try await Task.sleep(nanoseconds: nanos)
                    gate.resume(.failure(URLError(.timedOut)))
                    work.cancel()
                } catch {
                    // Cancelled if the surrounding task is cancelled.
                }
            }
        }
    }
}

/// Resumes a continuation at most once so a timed-out probe cannot complete `check` twice.
private final class SetupHealthTimeoutGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?

    init(_ continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    func resume(_ result: Result<Void, Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        guard let pending else { return }
        switch result {
        case .success:
            pending.resume()
        case let .failure(error):
            pending.resume(throwing: error)
        }
    }

    nonisolated deinit {}
}
