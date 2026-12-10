import Combine
import Foundation

/// Persistent user preferences backed by UserDefaults.
/// Resolution order: non-empty env var > UserDefaults value > built-in default.
@MainActor
final class AppPreferences: ObservableObject {
    private enum Key {
        static let whisperBin = "whisperBin"
        static let whisperModel = "whisperModel"
        static let ollamaModel = "ollamaModel"
        static let ollamaURL = "ollamaURL"
        static let hasCompletedOnboarding = "hasCompletedOnboarding"
    }

    private let userDefaults: UserDefaults
    private let envOverrides: [String: String]

    @Published var whisperBin: String {
        didSet { userDefaults.set(whisperBin, forKey: Key.whisperBin) }
    }

    @Published var whisperModel: String {
        didSet { userDefaults.set(whisperModel, forKey: Key.whisperModel) }
    }

    @Published var ollamaModel: String {
        didSet { userDefaults.set(ollamaModel, forKey: Key.ollamaModel) }
    }

    @Published var ollamaURL: String {
        didSet { userDefaults.set(ollamaURL, forKey: Key.ollamaURL) }
    }

    @Published var hasCompletedOnboarding: Bool {
        didSet { userDefaults.set(hasCompletedOnboarding, forKey: Key.hasCompletedOnboarding) }
    }

    /// Designated init; injectable for tests (defaults match production behavior).
    /// Pass `environment: [:]` in tests to prevent real env vars from leaking in.
    init(
        userDefaults: UserDefaults = .standard,
        environment: [String: String]? = nil)
    {
        self.userDefaults = userDefaults
        envOverrides = environment ?? ProcessInfo.processInfo.environment
        let ud = userDefaults
        whisperBin = ud.string(forKey: Key.whisperBin) ?? ""
        whisperModel = ud.string(forKey: Key.whisperModel) ?? ""
        let savedOllamaModel = ud.string(forKey: Key.ollamaModel) ?? ""
        ollamaModel = savedOllamaModel.isEmpty ? "llama3.2" : savedOllamaModel
        let savedOllamaURL = ud.string(forKey: Key.ollamaURL) ?? ""
        ollamaURL = savedOllamaURL.isEmpty ? "http://127.0.0.1:11434" : savedOllamaURL
        hasCompletedOnboarding = ud.bool(forKey: Key.hasCompletedOnboarding)
    }

    // MARK: - Resolved values (env overrides UserDefaults)

    var resolvedWhisperBin: String {
        envValue("STATEOFMIND_WHISPER_BIN") ?? whisperBin
    }

    var resolvedWhisperModel: String {
        envValue("STATEOFMIND_WHISPER_MODEL") ?? whisperModel
    }

    var resolvedOllamaModel: String {
        envValue("STATEOFMIND_OLLAMA_MODEL") ?? ollamaModel
    }

    var resolvedOllamaURL: String {
        envValue("STATEOFMIND_OLLAMA_URL") ?? ollamaURL
    }

    // MARK: - Private

    private func envValue(_ key: String) -> String? {
        guard let v = envOverrides[key], !v.isEmpty else { return nil }
        return v
    }

    nonisolated deinit {}
}
