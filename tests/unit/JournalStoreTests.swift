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
        XCTAssertEqual(today[0].reflection, "")
        XCTAssertFalse(today[0].isPinned)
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

    func testEntriesForArbitraryDay() throws {
        let cal = Calendar.current
        let today = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: today))
        try store.insert(.fixture(id: "today", timestamp: today))
        try store.insert(.fixture(id: "yesterday", timestamp: yesterday))

        XCTAssertEqual(try store.entries(on: yesterday).map(\.id), ["yesterday"])
        XCTAssertEqual(try store.entriesForToday(now: today).map(\.id), ["today"])
    }

    func testDeleteRemovesEntry() throws {
        try store.insert(.fixture(id: "keep"))
        let drop = JournalEntry.fixture(id: "drop")
        try store.insert(drop)
        try store.delete(drop)
        XCTAssertEqual(try store.entriesForToday().map(\.id), ["keep"])
    }

    func testDeletingOnlyHighRiskEntryClearsFlag() throws {
        let entry = JournalEntry.fixture(id: "risk", isHighRisk: true)
        try store.insert(entry)
        XCTAssertTrue(try store.hasHighRiskInLast24Hours())

        try store.delete(entry)
        XCTAssertFalse(try store.hasHighRiskInLast24Hours())
        XCTAssertTrue(try store.entriesForToday().isEmpty)
    }

    func testEntriesMatchingQueryFindsYesterdayByCleanedText() throws {
        let cal = Calendar.current
        let today = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: today))
        try store.insert(.fixture(id: "yesterday", timestamp: yesterday, cleanedTranscript: "walked in the park"))
        try store.insert(.fixture(id: "today", timestamp: today, cleanedTranscript: "finished a project"))

        XCTAssertEqual(try store.entries(matching: "PARK").map(\.id), ["yesterday"])
    }

    func testEntriesMatchingEmptyQueryReturnsAllOldestFirst() throws {
        let cal = Calendar.current
        let today = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: today))
        try store.insert(.fixture(id: "yesterday", timestamp: yesterday, cleanedTranscript: "park walk"))
        try store.insert(.fixture(id: "today", timestamp: today, cleanedTranscript: "desk work"))

        XCTAssertEqual(try store.entries(matching: "").map(\.id), ["yesterday", "today"])
        XCTAssertEqual(try store.entries(matching: "  ").map(\.id), ["yesterday", "today"])
    }

    func testEntriesMatchingQueryFindsByTagCaseInsensitively() throws {
        let cal = Calendar.current
        let today = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: today))
        try store.insert(.fixture(
            id: "tagged",
            timestamp: yesterday,
            cleanedTranscript: "unrelated body",
            thematicTags: ["work_stress"]))
        try store.insert(.fixture(
            id: "other",
            timestamp: today,
            cleanedTranscript: "also unrelated",
            thematicTags: ["gratitude"]))

        XCTAssertEqual(try store.entries(matching: "WORK").map(\.id), ["tagged"])
    }

    func testUpdateCleanedTranscriptLeavesRawAndProvenanceUnchanged() throws {
        let timestamp = Date()
        let entry = JournalEntry(
            id: "edit-me",
            timestamp: timestamp,
            rawTranscript: "um hello there",
            cleanedTranscript: "Hello there",
            sentimentScore: 0.4,
            thematicTags: ["gratitude"],
            audioDurationSeconds: 3.5,
            isHighRisk: true,
            ollamaModel: "llama3.2",
            promptVersion: "1",
            speechEngine: "whisper",
            transcriptionMilliseconds: 120,
            analysisMilliseconds: 340,
            cleanupFellBack: true,
            reflection: "keep this reflection",
            isPinned: true)
        try store.insert(entry)

        try store.updateCleanedTranscript(id: "edit-me", cleanedTranscript: "Hello, there.")

        let updated = try XCTUnwrap(try store.entries(matching: "").first)
        XCTAssertEqual(updated.cleanedTranscript, "Hello, there.")
        XCTAssertEqual(updated.rawTranscript, "um hello there")
        XCTAssertEqual(updated.sentimentScore, 0.4)
        XCTAssertEqual(updated.thematicTags, ["gratitude"])
        XCTAssertEqual(updated.audioDurationSeconds, 3.5)
        XCTAssertTrue(updated.isHighRisk)
        XCTAssertEqual(updated.timestamp, timestamp)
        XCTAssertEqual(updated.ollamaModel, "llama3.2")
        XCTAssertEqual(updated.promptVersion, "1")
        XCTAssertEqual(updated.speechEngine, "whisper")
        XCTAssertEqual(updated.transcriptionMilliseconds, 120)
        XCTAssertEqual(updated.analysisMilliseconds, 340)
        XCTAssertTrue(updated.cleanupFellBack)
        XCTAssertEqual(updated.reflection, "keep this reflection")
        XCTAssertTrue(updated.isPinned)
    }

    func testUpdateCleanedTranscriptThrowsWhenIdMissing() throws {
        XCTAssertThrowsError(try store.updateCleanedTranscript(id: "missing", cleanedTranscript: "x")) { error in
            XCTAssertEqual(error as? JournalStoreError, .entryNotFound)
        }
    }

    func testEraseAllLeavesNoRowsInTemporaryStore() throws {
        let root = try makeTemporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        let isolated = JournalStore(container: container, fileRootURL: root)
        try isolated.insert(.fixture(id: "one"))
        try isolated.insert(.fixture(id: "two"))
        try isolated.eraseAll()

        XCTAssertTrue(try isolated.entriesForToday().isEmpty)
        XCTAssertTrue(try isolated.entries(on: Date().addingTimeInterval(-86400)).isEmpty)
    }

    func testEraseAllRemovesPendingAndStoreFilesInTemporaryDirectory() throws {
        let fileManager = FileManager.default
        let root = try makeTemporaryRoot()
        defer { try? fileManager.removeItem(at: root) }

        let pending = root.appendingPathComponent("pending", isDirectory: true)
        try fileManager.createDirectory(at: pending, withIntermediateDirectories: true)
        try Data("take".utf8).write(to: pending.appendingPathComponent("bundle.json"))

        let storeFile = root.appendingPathComponent("stateofmind.store")
        let wal = URL(fileURLWithPath: storeFile.path + "-wal")
        let shm = URL(fileURLWithPath: storeFile.path + "-shm")
        try Data("store".utf8).write(to: storeFile)
        try Data("wal".utf8).write(to: wal)
        try Data("shm".utf8).write(to: shm)

        let isolated = JournalStore(container: container, fileRootURL: root)
        try isolated.insert(.fixture(id: "gone"))
        try isolated.eraseAll()

        XCTAssertTrue(try isolated.entriesForToday().isEmpty)
        XCTAssertFalse(fileManager.fileExists(atPath: pending.path))
        XCTAssertFalse(fileManager.fileExists(atPath: storeFile.path))
        XCTAssertFalse(fileManager.fileExists(atPath: wal.path))
        XCTAssertFalse(fileManager.fileExists(atPath: shm.path))
    }

    func testOldInitializerDefaultsReflectionAndPin() {
        let entry = JournalEntry(
            id: "legacy",
            timestamp: Date(),
            rawTranscript: "raw",
            cleanedTranscript: "cleaned",
            sentimentScore: 0.1,
            thematicTags: ["gratitude"],
            audioDurationSeconds: 1,
            isHighRisk: false)
        XCTAssertEqual(entry.reflection, "")
        XCTAssertFalse(entry.isPinned)
    }

    func testAverageSentimentIsMeanForCalendarDay() throws {
        let cal = Calendar.current
        let today = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: today))
        let todayStart = cal.startOfDay(for: today)
        try store.insert(.fixture(id: "morning", timestamp: todayStart.addingTimeInterval(3600), sentimentScore: 0.2))
        try store.insert(.fixture(id: "evening", timestamp: todayStart.addingTimeInterval(7200), sentimentScore: 0.4))
        try store.insert(.fixture(id: "yesterday", timestamp: yesterday, sentimentScore: -1))

        let average = try XCTUnwrap(try store.averageSentiment(on: today))
        XCTAssertEqual(average, 0.3, accuracy: 0.0001)
    }

    func testAverageSentimentNilWhenNoEntries() throws {
        XCTAssertNil(try store.averageSentiment(on: Date()))
    }

    func testWeekMoodsSevenDaysOldestFirstEndingToday() throws {
        let cal = Calendar.current
        let now = Date()
        let todayStart = cal.startOfDay(for: now)
        let threeDaysAgo = try XCTUnwrap(cal.date(byAdding: .day, value: -3, to: todayStart))
        try store.insert(.fixture(id: "today-a", timestamp: todayStart.addingTimeInterval(3600), sentimentScore: 0.5))
        try store.insert(.fixture(id: "today-b", timestamp: todayStart.addingTimeInterval(7200), sentimentScore: 0.1))
        try store.insert(.fixture(id: "mid-a", timestamp: threeDaysAgo.addingTimeInterval(3600), sentimentScore: 0.2))
        try store.insert(.fixture(id: "mid-b", timestamp: threeDaysAgo.addingTimeInterval(7200), sentimentScore: 0.4))

        let moods = try store.weekMoods(endingAt: now)
        XCTAssertEqual(moods.count, 7)
        XCTAssertEqual(moods.map(\.day), (0 ..< 7).map { offset in
            cal.date(byAdding: .day, value: offset - 6, to: todayStart)!
        })
        XCTAssertEqual(moods[6].day, todayStart)
        XCTAssertEqual(moods[6].averageSentiment ?? .nan, 0.3, accuracy: 0.0001)
        XCTAssertEqual(moods[3].averageSentiment ?? .nan, 0.3, accuracy: 0.0001)
        for (index, mood) in moods.enumerated() where index != 3 && index != 6 {
            XCTAssertNil(mood.averageSentiment, "day \(index) should be empty")
        }
    }

    func testResurfacedNotePrefersLastWeekOverLastYear() throws {
        let cal = Calendar.current
        let now = Date()
        let lastWeekStart = try cal.startOfDay(for: XCTUnwrap(cal.date(byAdding: .day, value: -7, to: now)))
        let lastYearStart = try cal.startOfDay(for: XCTUnwrap(cal.date(byAdding: .year, value: -1, to: now)))
        try store.insert(.fixture(
            id: "year",
            timestamp: lastYearStart.addingTimeInterval(3600),
            cleanedTranscript: "from last year"))
        try store.insert(.fixture(
            id: "week-old",
            timestamp: lastWeekStart.addingTimeInterval(3600),
            cleanedTranscript: "older last week"))
        try store.insert(.fixture(
            id: "week-new",
            timestamp: lastWeekStart.addingTimeInterval(7200),
            cleanedTranscript: "newer last week"))

        let note = try XCTUnwrap(try store.resurfacedNote(now: now))
        XCTAssertEqual(note, ResurfacedNote(
            label: "Last week",
            day: lastWeekStart,
            entryID: "week-new",
            excerpt: "newer last week"))
    }

    func testResurfacedNoteFallsBackToLastYear() throws {
        let cal = Calendar.current
        let now = Date()
        let lastYearStart = try cal.startOfDay(for: XCTUnwrap(cal.date(byAdding: .year, value: -1, to: now)))
        try store.insert(.fixture(
            id: "year-old",
            timestamp: lastYearStart.addingTimeInterval(3600),
            cleanedTranscript: "older last year"))
        try store.insert(.fixture(
            id: "year-new",
            timestamp: lastYearStart.addingTimeInterval(7200),
            cleanedTranscript: "newer last year"))

        let note = try XCTUnwrap(try store.resurfacedNote(now: now))
        XCTAssertEqual(note, ResurfacedNote(
            label: "A year ago",
            day: lastYearStart,
            entryID: "year-new",
            excerpt: "newer last year"))
    }

    func testResurfacedNoteNilWhenLastWeekAndLastYearEmpty() throws {
        let cal = Calendar.current
        let now = Date()
        let eightDaysAgo = try XCTUnwrap(cal.date(byAdding: .day, value: -8, to: now))
        try store.insert(.fixture(id: "today", timestamp: now, cleanedTranscript: "today"))
        try store.insert(.fixture(id: "eight", timestamp: eightDaysAgo, cleanedTranscript: "not last week"))

        XCTAssertNil(try store.resurfacedNote(now: now))
    }

    func testResurfacedNoteExcerptTruncatesWithEllipsis() throws {
        let cal = Calendar.current
        let now = Date()
        let lastWeek = try XCTUnwrap(cal.date(byAdding: .day, value: -7, to: now))
        let cleaned = String(repeating: "a", count: 85)
        try store.insert(.fixture(id: "long", timestamp: lastWeek, cleanedTranscript: cleaned))

        let note = try XCTUnwrap(try store.resurfacedNote(now: now))
        XCTAssertEqual(note.excerpt, String(repeating: "a", count: 80) + "…")
        XCTAssertEqual(note.excerpt.count, 81)
    }

    func testPinReplacesPreviousPin() throws {
        try store.insert(.fixture(id: "first"))
        try store.insert(.fixture(id: "second"))
        try store.pin(id: "first")
        XCTAssertEqual(try store.pinnedEntry()?.id, "first")

        try store.pin(id: "second")
        XCTAssertEqual(try store.pinnedEntry()?.id, "second")
        let pinnedIDs = try store.entries(matching: "").filter(\.isPinned).map(\.id)
        XCTAssertEqual(pinnedIDs, ["second"])
    }

    func testClearPinLeavesNone() throws {
        try store.insert(.fixture(id: "kept"))
        try store.pin(id: "kept")
        XCTAssertEqual(try store.pinnedEntry()?.id, "kept")

        try store.clearPin()
        XCTAssertNil(try store.pinnedEntry())
        XCTAssertTrue(try store.entries(matching: "").filter(\.isPinned).isEmpty)
    }

    func testPinMissingIdThrows() throws {
        try store.insert(.fixture(id: "exists"))
        try store.pin(id: "exists")
        XCTAssertThrowsError(try store.pin(id: "missing")) { error in
            XCTAssertEqual(error as? JournalStoreError, .entryNotFound)
        }
        XCTAssertEqual(try store.pinnedEntry()?.id, "exists")
    }

    func testPinnedEntryReturnsNewestWhenMultiplePinned() throws {
        let cal = Calendar.current
        let today = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: today))
        try store.insert(.fixture(id: "older", timestamp: yesterday, isPinned: true))
        try store.insert(.fixture(id: "newer", timestamp: today, isPinned: true))

        XCTAssertEqual(try store.pinnedEntry()?.id, "newer")
    }

    private func makeTemporaryRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("stateofmind-erase-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

extension JournalEntry {
    static func fixture(
        id: String = UUID().uuidString,
        timestamp: Date = .now,
        isHighRisk: Bool = false,
        cleanedTranscript: String = "cleaned words here",
        thematicTags: [String] = ["uncertainty"],
        sentimentScore: Double = 0,
        reflection: String = "",
        isPinned: Bool = false) -> JournalEntry
    {
        JournalEntry(
            id: id,
            timestamp: timestamp,
            rawTranscript: "raw",
            cleanedTranscript: cleanedTranscript,
            sentimentScore: sentimentScore,
            thematicTags: thematicTags,
            audioDurationSeconds: 1,
            isHighRisk: isHighRisk,
            reflection: reflection,
            isPinned: isPinned)
    }
}
