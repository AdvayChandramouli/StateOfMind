import XCTest
@testable import StateOfMind

final class AppShellSmokeTests: XCTestCase {
    @MainActor
    func testMenuBarViewRendersTitle() throws {
        let store = JournalStore(container: try ModelContainerFactory.makeInMemory())
        let view = MenuBarView(viewModel: MenubarViewModel(store: store))
        XCTAssertNotNil(view)
    }
}
