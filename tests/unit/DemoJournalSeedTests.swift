import XCTest
@testable import StateOfMind

@MainActor
final class DemoJournalSeedTests: XCTestCase {
    private var calendar: Calendar!
    private var afternoon: Date!

    override func setUpWithError() throws {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar = gregorian
        afternoon = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-10T15:00:00Z"))
    }

    func testRequestFlag() {
        XCTAssertTrue(DemoJournalSeed.isRequested(arguments: ["StateOfMind", "--seed-demo"], environment: [:]))
        XCTAssertTrue(DemoJournalSeed.isRequested(arguments: [], environment: ["STATEOFMIND_SEED_DEMO": "1"]))
        XCTAssertTrue(DemoJournalSeed.isRequested(arguments: [], environment: ["STATEOFMIND_SEED_DEMO": " yes "]))
        XCTAssertFalse(DemoJournalSeed.isRequested(arguments: ["StateOfMind"], environment: [:]))
        XCTAssertFalse(DemoJournalSeed.isRequested(arguments: [], environment: ["STATEOFMIND_SEED_DEMO": "0"]))
    }

    func testTenDaysIncludeTwoRecentHighRiskEntries() throws {
        let entries = DemoJournalSeed.makeEntries(now: afternoon, calendar: calendar)
        let days = Set(entries.map { calendar.startOfDay(for: $0.timestamp) })
        let cutoff = afternoon.addingTimeInterval(-24 * 60 * 60)
        let flagged = entries.filter(\.isHighRisk)

        XCTAssertEqual(entries.count, 12)
        XCTAssertEqual(days.count, 10)
        XCTAssertEqual(flagged.count, 2)
        XCTAssertTrue(flagged.allSatisfy { $0.timestamp >= cutoff && $0.timestamp <= afternoon })
        XCTAssertTrue(entries.allSatisfy { $0.timestamp <= afternoon })
        XCTAssertTrue(entries.allSatisfy { $0.id.hasPrefix(DemoJournalSeed.idPrefix) })

        let justAfterMidnight = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-10T00:02:00Z"))
        let early = DemoJournalSeed.makeEntries(now: justAfterMidnight, calendar: calendar)
        let today = calendar.startOfDay(for: justAfterMidnight)
        XCTAssertTrue(early.contains { calendar.startOfDay(for: $0.timestamp) == today && !$0.isHighRisk })
    }

    func testApplyReplacesDemoRowsAndKeepsRealOnes() throws {
        let store = try JournalStore(container: ModelContainerFactory.makeInMemory())
        let real = JournalEntry(
            id: "real-1",
            timestamp: afternoon,
            rawTranscript: "real",
            cleanedTranscript: "A real entry that should stay.",
            sentimentScore: 0.1,
            thematicTags: ["personal"],
            audioDurationSeconds: 3,
            isHighRisk: false,
            isPinned: true)
        try store.insert(real)

        XCTAssertEqual(try DemoJournalSeed.apply(to: store, now: afternoon, calendar: calendar), 12)
        XCTAssertEqual(try DemoJournalSeed.apply(to: store, now: afternoon, calendar: calendar), 12)

        let all = try store.entries(matching: "")
        let demo = all.filter { $0.id.hasPrefix(DemoJournalSeed.idPrefix) }
        XCTAssertEqual(demo.count, 12)
        XCTAssertEqual(all.filter { $0.id == "real-1" }.count, 1)
        XCTAssertEqual(try store.pinnedEntry()?.id, "real-1")
        XCTAssertTrue(try store.hasHighRiskInLast24Hours(now: afternoon))
    }

    func testApplyPinsDemoLineWhenNothingElseIsPinned() throws {
        let store = try JournalStore(container: ModelContainerFactory.makeInMemory())
        _ = try DemoJournalSeed.apply(to: store, now: afternoon, calendar: calendar)
        XCTAssertEqual(try store.pinnedEntry()?.id, DemoJournalSeed.pinnedSampleID)
    }
}
