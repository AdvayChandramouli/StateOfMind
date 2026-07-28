import SwiftData
import XCTest
@testable import StateOfMind

@MainActor
final class JournalStoreTests: XCTestCase {
    private var container: ModelContainer!
    private var store: JournalStore!

    override func setUpWithError() throws {
        container = try ModelContainerFactory.makeInMemory()
        store = JournalStore(container: container)
    }

    func testInsertAndFetchToday() throws {
        let entry = JournalEntry(
            id: "1",
            timestamp: Date(),
            rawTranscript: "um hello",
            cleanedTranscript: "Hello",
            sentimentScore: 0.2,
            thematicTags: ["gratitude"],
            audioDurationSeconds: 1.5,
            isHighRisk: false)
        try store.insert(entry)
        let today = try store.entriesForToday()
        XCTAssertEqual(today.count, 1)
        XCTAssertEqual(today[0].cleanedTranscript, "Hello")
        XCTAssertEqual(today[0].thematicTags, ["gratitude"])
    }

    func testHighRiskFlagInLast24Hours() throws {
        try store.insert(.fixture(id: "risk", isHighRisk: true))
        XCTAssertTrue(try store.hasHighRiskInLast24Hours())
    }

    func testStreakCountsConsecutiveDays() throws {
        let cal = Calendar.current
        let today = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: today))
        try store.insert(.fixture(id: "a", timestamp: yesterday))
        try store.insert(.fixture(id: "b", timestamp: today))
        XCTAssertEqual(try store.streak(endingAt: today), 2)
    }
}

extension JournalEntry {
    static func fixture(
        id: String = UUID().uuidString,
        timestamp: Date = .now,
        isHighRisk: Bool = false) -> JournalEntry
    {
        JournalEntry(
            id: id,
            timestamp: timestamp,
            rawTranscript: "raw",
            cleanedTranscript: "cleaned words here",
            sentimentScore: 0,
            thematicTags: ["uncertainty"],
            audioDurationSeconds: 1,
            isHighRisk: isHighRisk)
    }
}
