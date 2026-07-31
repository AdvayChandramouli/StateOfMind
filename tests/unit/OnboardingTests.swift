import XCTest
@testable import StateOfMind

@MainActor
final class OnboardingTests: XCTestCase {
    private let suiteName = "com.stateofmind.tests.OnboardingTests"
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

    func testFreshPrefsHasOnboardingFalse() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        XCTAssertFalse(prefs.hasCompletedOnboarding)
    }

    func testSettingOnboardingTrueWritesToUserDefaults() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        prefs.hasCompletedOnboarding = true
        XCTAssertTrue(userDefaults.bool(forKey: "hasCompletedOnboarding"))
    }

    func testSettingOnboardingTruePersistsAcrossInstances() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        prefs.hasCompletedOnboarding = true
        let prefs2 = AppPreferences(userDefaults: userDefaults, environment: [:])
        XCTAssertTrue(prefs2.hasCompletedOnboarding)
    }
}
