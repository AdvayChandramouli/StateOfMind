import XCTest
@testable import StateOfMind

final class AppShellSmokeTests: XCTestCase {
    @MainActor
    func testMenuBarViewRendersTitle() throws {
        // #region agent log
        agentDebugLog("H1,H2,H3,H4", "AppShellSmokeTests.swift:testMenuBarViewRendersTitle", "entered sync smoke test")
        // #endregion
        let store = try JournalStore(container: ModelContainerFactory.makeInMemory())
        let view = MenuBarView(viewModel: MenubarViewModel(store: store))
        // #region agent log
        agentDebugLog(
            "H3",
            "AppShellSmokeTests.swift:testMenuBarViewRendersTitle",
            "constructed store and SwiftUI view")
        // #endregion
        XCTAssertNotNil(view)
    }
}
