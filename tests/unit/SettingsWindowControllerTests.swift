import XCTest
@testable import StateOfMind

@MainActor
final class SettingsWindowControllerTests: XCTestCase {
    private let suiteName = "com.stateofmind.tests.SettingsWindowControllerTests"
    private var userDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        userDefaults = UserDefaults(suiteName: suiteName)!
        userDefaults.removePersistentDomain(forName: suiteName)
        SettingsWindowController.shared.closeIfOpen()
    }

    override func tearDown() {
        SettingsWindowController.shared.closeIfOpen()
        userDefaults.removePersistentDomain(forName: suiteName)
        userDefaults = nil
        super.tearDown()
    }

    func testShowMakesWindowVisibleWithExpectedTitle() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        SettingsWindowController.shared.show(prefs: prefs)
        XCTAssertTrue(SettingsWindowController.shared.isWindowVisible)
        XCTAssertEqual(SettingsWindowController.shared.windowTitle, "Settings")
    }

    func testCloseIfOpenHidesWindow() {
        let prefs = AppPreferences(userDefaults: userDefaults, environment: [:])
        SettingsWindowController.shared.show(prefs: prefs)
        SettingsWindowController.shared.closeIfOpen()
        XCTAssertFalse(SettingsWindowController.shared.isWindowVisible)
    }
}
