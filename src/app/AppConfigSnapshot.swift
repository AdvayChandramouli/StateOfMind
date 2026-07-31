import Foundation

/// Read-only snapshot of runtime configuration (env + hard-coded defaults). No persistence.
struct AppConfigSnapshot: Equatable {
    static let hotkeyLabel = "fn / Globe"
    static let whisperUnsetDisplay = "Not set — Speech fallback"

    let hotkeyLabel: String
    let whisperBin: String?
    let whisperModel: String?
    let ollamaModel: String
    let ollamaURL: String

    var whisperBinDisplay: String {
        displayWhisperValue(whisperBin)
    }

    var whisperModelDisplay: String {
        displayWhisperValue(whisperModel)
    }

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        ollamaModel: String = OllamaClient.defaultModel,
        ollamaEndpoint: URL = OllamaClient.defaultEndpoint)
    {
        hotkeyLabel = Self.hotkeyLabel
        whisperBin = Self.nonEmpty(environment["STATEOFMIND_WHISPER_BIN"])
        whisperModel = Self.nonEmpty(environment["STATEOFMIND_WHISPER_MODEL"])
        self.ollamaModel = ollamaModel
        ollamaURL = ollamaEndpoint.absoluteString
    }

    /// Constructs a snapshot from live preferences (env overrides still apply via resolved values).
    @MainActor
    init(prefs: AppPreferences) {
        hotkeyLabel = Self.hotkeyLabel
        whisperBin = Self.nonEmpty(prefs.resolvedWhisperBin)
        whisperModel = Self.nonEmpty(prefs.resolvedWhisperModel)
        ollamaModel = prefs.resolvedOllamaModel
        ollamaURL = prefs.resolvedOllamaURL
    }

    private func displayWhisperValue(_ value: String?) -> String {
        value ?? Self.whisperUnsetDisplay
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }
}
