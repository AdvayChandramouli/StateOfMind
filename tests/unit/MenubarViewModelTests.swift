import SwiftData
import XCTest
@testable import StateOfMind

@MainActor
final class MenubarViewModelTests: XCTestCase {
    private var container: ModelContainer!
    private var store: JournalStore!

    override func setUpWithError() throws {
        container = try ModelContainerFactory.makeInMemory()
        store = JournalStore(container: container)
    }

    func testReloadPublishesTodayStatsAndNewestEntriesFirst() throws {
        let now = Date()
        let earlier = now.addingTimeInterval(-60)
        try store.insert(makeEntry(
            id: "earlier",
            timestamp: earlier,
            cleanedTranscript: "Two words",
            tags: ["work"]
        ))
        try store.insert(makeEntry(
            id: "latest",
            timestamp: now,
            cleanedTranscript: "Three more words",
            tags: ["gratitude"]
        ))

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
        isHighRisk: Bool = false
    ) -> JournalEntry {
        JournalEntry(
            id: id,
            timestamp: timestamp,
            rawTranscript: "raw",
            cleanedTranscript: cleanedTranscript,
            sentimentScore: 0,
            thematicTags: tags,
            audioDurationSeconds: 1,
            isHighRisk: isHighRisk
        )
    }
}
