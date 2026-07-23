import SwiftData
import XCTest
@testable import StateOfMind

@MainActor
final class MenubarViewModelTests: XCTestCase {
    private var container: ModelContainer!
    private var store: JournalStore!

    override func setUpWithError() throws {
        // #region agent log
        agentDebugLog("H1,H2,H3,H4", "MenubarViewModelTests.swift:setUpWithError", "entered main-actor setup")
        // #endregion
        container = try ModelContainerFactory.makeInMemory()
        store = JournalStore(container: container)
        // #region agent log
        agentDebugLog("H3", "MenubarViewModelTests.swift:setUpWithError", "constructed in-memory store")
        // #endregion
    }

    func testReloadPublishesTodayStatsAndNewestEntriesFirst() throws {
        // #region agent log
        agentDebugLog("H1,H2", "MenubarViewModelTests.swift:testReloadPublishes", "entered synchronous test body")
        // #endregion
        let now = Date()
        let earlier = now.addingTimeInterval(-60)
        try store.insert(makeEntry(
            id: "earlier",
            timestamp: earlier,
            cleanedTranscript: "Two words",
            tags: ["work"]))
        try store.insert(makeEntry(
            id: "latest",
            timestamp: now,
            cleanedTranscript: "Three more words",
            tags: ["gratitude"]))

        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()

        XCTAssertEqual(viewModel.streak, 1)
        XCTAssertEqual(viewModel.wordCountToday, 5)
        XCTAssertEqual(viewModel.todaysEntries.map(\.id), ["latest", "earlier"])
        XCTAssertFalse(viewModel.showCrisisBanner)
    }

    func testCrisisBannerWhenHighRiskInLast24Hours() throws {
        try store.insert(makeEntry(isHighRisk: true))

        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()

        XCTAssertTrue(viewModel.showCrisisBanner)
    }

    private func makeEntry(
        id: String = UUID().uuidString,
        timestamp: Date = .now,
        cleanedTranscript: String = "Cleaned words here",
        tags: [String] = ["uncertainty"],
        isHighRisk: Bool = false) -> JournalEntry
    {
        JournalEntry(
            id: id,
            timestamp: timestamp,
            rawTranscript: "raw",
            cleanedTranscript: cleanedTranscript,
            sentimentScore: 0,
            thematicTags: tags,
            audioDurationSeconds: 1,
            isHighRisk: isHighRisk)
    }
}
