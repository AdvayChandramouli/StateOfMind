import AVFoundation
import XCTest
@testable import StateOfMind

@MainActor
final class SetupHealthTests: XCTestCase {
    private let suiteName = "com.stateofmind.tests.SetupHealthTests"
    private var userDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        userDefaults = UserDefaults(suiteName: suiteName)!
        userDefaults.removePersistentDomain(forName: suiteName)
    }

    override func tearDown() {
        userDefaults.removePersistentDomain(forName: suiteName)
        userDefaults = nil
        super.tearDown()
    }

    // MARK: - Row set

    func testCheckReturnsFourNamedRows() async {
        let rows = await makeHealth().check(prefs: makePrefs())
        XCTAssertEqual(rows.map(\.name), [
            SetupHealth.microphoneName,
            SetupHealth.accessibilityName,
            SetupHealth.whisperName,
            SetupHealth.ollamaName,
        ])
    }

    // MARK: - Microphone

    func testMicrophoneAuthorizedIsOk() async throws {
        let row = try await row(
            SetupHealth.microphoneName,
            health: makeHealth(mic: .authorized))
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.hint, "")
    }

    func testMicrophoneNotDeterminedIsMissing() async throws {
        let row = try await row(
            SetupHealth.microphoneName,
            health: makeHealth(mic: .notDetermined))
        XCTAssertEqual(row.status, .missing)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("System Settings"))
    }

    func testMicrophoneDeniedIsError() async throws {
        let row = try await row(
            SetupHealth.microphoneName,
            health: makeHealth(mic: .denied))
        XCTAssertEqual(row.status, .error)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("System Settings"))
    }

    func testMicrophoneRestrictedIsError() async throws {
        let row = try await row(
            SetupHealth.microphoneName,
            health: makeHealth(mic: .restricted))
        XCTAssertEqual(row.status, .error)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("System Settings"))
    }

    // MARK: - Accessibility

    func testAccessibilityTrustedIsOk() async throws {
        let row = try await row(
            SetupHealth.accessibilityName,
            health: makeHealth(accessibilityTrusted: true))
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.hint, "")
    }

    func testAccessibilityUntrustedIsMissing() async throws {
        let row = try await row(
            SetupHealth.accessibilityName,
            health: makeHealth(accessibilityTrusted: false))
        XCTAssertEqual(row.status, .missing)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("Accessibility"))
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("System Settings"))
    }

    // MARK: - Whisper

    func testWhisperUnsetPathsAreMissingAndHintSpeech() async throws {
        let prefs = makePrefs(whisperBin: "", whisperModel: "")
        let row = try await row(SetupHealth.whisperName, prefs: prefs)
        XCTAssertEqual(row.status, .missing)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("Speech"))
    }

    func testWhisperOnePathEmptyIsMissing() async throws {
        let prefs = makePrefs(whisperBin: "/tmp/whisper-cli", whisperModel: "")
        let row = try await row(
            SetupHealth.whisperName,
            prefs: prefs,
            health: makeHealth(existingFiles: ["/tmp/whisper-cli"]))
        XCTAssertEqual(row.status, .missing)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("Speech"))
    }

    func testWhisperBothPathsExistIsOk() async throws {
        let bin = "/opt/homebrew/bin/whisper-cli"
        let model = "/opt/homebrew/share/whisper/ggml-base.bin"
        let prefs = makePrefs(whisperBin: bin, whisperModel: model)
        let row = try await row(
            SetupHealth.whisperName,
            prefs: prefs,
            health: makeHealth(existingFiles: [bin, model]))
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.hint, "")
    }

    func testWhisperResolvedEnvPathsAreUsed() async throws {
        let bin = "/opt/env/whisper-cli"
        let model = "/opt/env/model.bin"
        let prefs = AppPreferences(
            userDefaults: userDefaults,
            environment: [
                "STATEOFMIND_WHISPER_BIN": bin,
                "STATEOFMIND_WHISPER_MODEL": model,
            ])
        prefs.whisperBin = "/ignored/bin"
        prefs.whisperModel = "/ignored/model"
        let row = try await row(
            SetupHealth.whisperName,
            prefs: prefs,
            health: makeHealth(existingFiles: [bin, model]))
        XCTAssertEqual(row.status, .ok)
    }

    func testWhisperMissingFileIsError() async throws {
        let bin = "/opt/homebrew/bin/whisper-cli"
        let model = "/missing/model.bin"
        let prefs = makePrefs(whisperBin: bin, whisperModel: model)
        let row = try await row(
            SetupHealth.whisperName,
            prefs: prefs,
            health: makeHealth(existingFiles: [bin]))
        XCTAssertEqual(row.status, .error)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("Whisper"))
    }

    func testWhisperBothPathsMissingAreError() async throws {
        let prefs = makePrefs(
            whisperBin: "/missing/whisper-cli",
            whisperModel: "/missing/model.bin")
        let row = try await row(
            SetupHealth.whisperName,
            prefs: prefs,
            health: makeHealth(existingFiles: []))
        XCTAssertEqual(row.status, .error)
    }

    // MARK: - Ollama

    func testOllamaReachableIsOk() async throws {
        let row = try await row(
            SetupHealth.ollamaName,
            health: makeHealth(probeURL: { _ in }))
        XCTAssertEqual(row.status, .ok)
        XCTAssertEqual(row.hint, "")
    }

    func testOllamaUnreachableIsError() async throws {
        let row = try await row(
            SetupHealth.ollamaName,
            health: makeHealth(probeURL: { _ in throw URLError(.cannotConnectToHost) }))
        XCTAssertEqual(row.status, .error)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("Ollama"))
    }

    func testOllamaEmptyURLIsMissing() async throws {
        let prefs = makePrefs(ollamaURL: "")
        let row = try await row(SetupHealth.ollamaName, prefs: prefs)
        XCTAssertEqual(row.status, .missing)
        XCTAssertTrue(row.hint.localizedCaseInsensitiveContains("URL"))
    }

    func testOllamaProbesResolvedURL() async {
        var probedURL = ""
        let prefs = AppPreferences(
            userDefaults: userDefaults,
            environment: ["STATEOFMIND_OLLAMA_URL": "http://127.0.0.1:11434"])
        prefs.ollamaURL = "http://example.invalid:9"
        let health = makeHealth(probeURL: { url in
            probedURL = ollamaProbeString(url)
        })
        _ = await health.check(prefs: prefs)
        let capturedURL = probedURL
        XCTAssertEqual(capturedURL, "http://127.0.0.1:11434")
    }

    func testHangingURLLoaderFinishesBecauseOfTimeout() async throws {
        let health = makeHealth(
            probeURL: { _ in
                try await Task.sleep(nanoseconds: 30_000_000_000)
            },
            timeout: 0.2)
        let started = Date()
        let rows = await health.check(prefs: makePrefs())
        let elapsed = Date().timeIntervalSince(started)

        XCTAssertLessThan(elapsed, 5)
        let ollama = try XCTUnwrap(rows.first { $0.name == SetupHealth.ollamaName })
        XCTAssertEqual(ollama.status, .error)
        XCTAssertTrue(ollama.hint.localizedCaseInsensitiveContains("Ollama"))
    }
}

private extension SetupHealthTests {
    func makePrefs(
        whisperBin: String = "",
        whisperModel: String = "",
        ollamaURL: String? = nil) -> AppPreferences
    {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        prefs.whisperBin = whisperBin
        prefs.whisperModel = whisperModel
        if let ollamaURL {
            prefs.ollamaURL = ollamaURL
        }
        return prefs
    }

    func makeHealth(
        mic: AVAuthorizationStatus = .authorized,
        accessibilityTrusted: Bool = true,
        existingFiles: Set<String> = [],
        probeURL: @escaping (URL) async throws -> Void = { _ in },
        timeout: TimeInterval = 2) -> SetupHealth
    {
        SetupHealth(
            microphoneAuthorization: { mic },
            isAccessibilityTrusted: { accessibilityTrusted },
            fileExists: { existingFiles.contains($0) },
            probeURL: probeURL,
            timeout: timeout)
    }

    func row(
        _ name: String,
        prefs: AppPreferences? = nil,
        health: SetupHealth? = nil) async throws -> SetupHealthRow
    {
        let rows = await(health ?? makeHealth()).check(prefs: prefs ?? makePrefs())
        return try XCTUnwrap(rows.first { $0.name == name })
    }
}

/// URL text for the Ollama probe assertion.
/// Kept off `URL.absoluteString`: on macOS 15 / Xcode 26.3 an `@MainActor` test
/// reaches that getter as `+[Swift.MainActor absoluteString]` and aborts.
@inline(never)
private func ollamaProbeString(_ url: URL) -> String {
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
