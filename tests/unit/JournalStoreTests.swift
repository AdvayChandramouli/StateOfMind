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
        thematicTags: [String] = ["uncertainty"]) -> JournalEntry
    {
        JournalEntry(
            id: id,
            timestamp: timestamp,
            rawTranscript: "raw",
            cleanedTranscript: cleanedTranscript,
            sentimentScore: 0,
            thematicTags: thematicTags,
            audioDurationSeconds: 1,
            isHighRisk: isHighRisk)
    }
}
