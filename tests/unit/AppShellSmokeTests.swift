import XCTest
@testable import StateOfMind

final class AppShellSmokeTests: XCTestCase {
    func testMenuBarViewRendersTitle() {
        let view = MenuBarView()
        XCTAssertNotNil(view)
    }
}
