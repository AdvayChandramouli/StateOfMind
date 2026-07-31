import XCTest
@testable import StateOfMind

@MainActor
final class AppPreferencesTests: XCTestCase {
    private let suiteName = "com.stateofmind.tests.AppPreferencesTests"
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

    // MARK: - Default values

    func testDefaultOllamaModel() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        XCTAssertEqual(prefs.ollamaModel, "llama3.2")
    }

    func testDefaultOllamaURL() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        XCTAssertEqual(prefs.ollamaURL, "http://127.0.0.1:11434")
    }

    func testDefaultHasCompletedOnboardingIsFalse() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        XCTAssertFalse(prefs.hasCompletedOnboarding)
    }

    // MARK: - Env var override

    func testEnvVarOverridesResolvedWhisperBin() {
        let prefs = AppPreferences(
            userDefaults: userDefaults,
            environment: ["STATEOFMIND_WHISPER_BIN": "/opt/homebrew/bin/whisper-cli"])
        prefs.whisperBin = "/some/other/path"
        XCTAssertEqual(prefs.resolvedWhisperBin, "/opt/homebrew/bin/whisper-cli")
    }

    func testEmptyEnvVarFallsBackToUserDefaultsWhisperBin() {
        let prefs = AppPreferences(
            userDefaults: userDefaults,
            environment: ["STATEOFMIND_WHISPER_BIN": ""])
        prefs.whisperBin = "/usr/local/bin/whisper-cli"
        XCTAssertEqual(prefs.resolvedWhisperBin, "/usr/local/bin/whisper-cli")
    }

    func testAbsentEnvVarFallsBackToUserDefaultsWhisperBin() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        prefs.whisperBin = "/usr/local/bin/whisper-cli"
        XCTAssertEqual(prefs.resolvedWhisperBin, "/usr/local/bin/whisper-cli")
    }

    // MARK: - hasCompletedOnboarding round-trip

    func testHasCompletedOnboardingRoundTrip() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        XCTAssertFalse(prefs.hasCompletedOnboarding)
        prefs.hasCompletedOnboarding = true
        let prefs2 = AppPreferences(userDefaults: userDefaults, environment: [:])
        XCTAssertTrue(prefs2.hasCompletedOnboarding)
    }
}
