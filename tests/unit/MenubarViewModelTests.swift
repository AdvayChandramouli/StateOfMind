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

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()

        XCTAssertEqual(viewModel.streak, 1)
        XCTAssertEqual(viewModel.wordCountToday, 5)
        XCTAssertEqual(viewModel.todaysEntries.map(\.id), ["latest", "earlier"])
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["latest", "earlier"])
        XCTAssertFalse(viewModel.showCrisisBanner)
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertFalse(viewModel.canSelectNextDay)
    }

    func testCrisisBannerWhenHighRiskInLast24Hours() throws {
        try store.insert(makeEntry(isHighRisk: true))

        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()

        XCTAssertTrue(viewModel.showCrisisBanner)
    }

    func testSelectsYesterdayAndCannotPagePastToday() throws {
        let cal = Calendar.current
        let now = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: now))
        try store.insert(makeEntry(id: "today", timestamp: now, cleanedTranscript: "today note"))
        try store.insert(makeEntry(id: "yesterday", timestamp: yesterday, cleanedTranscript: "yesterday note"))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])
        XCTAssertFalse(viewModel.canSelectNextDay)

        try viewModel.selectPreviousDay()
        XCTAssertEqual(viewModel.dayHeading, "Yesterday")
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["yesterday"])
        XCTAssertTrue(viewModel.canSelectNextDay)
        XCTAssertEqual(viewModel.wordCountToday, 2)
        XCTAssertEqual(viewModel.streak, 2)

        try viewModel.selectNextDay()
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])
        XCTAssertFalse(viewModel.canSelectNextDay)

        try viewModel.selectNextDay()
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])
    }

    func testEmptyDayStateNamesTheSelectedDay() throws {
        let now = Date()
        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        try viewModel.selectPreviousDay()

        XCTAssertTrue(viewModel.visibleEntries.isEmpty)
        XCTAssertEqual(viewModel.emptyStateTitle, "No entries on Yesterday")
        XCTAssertEqual(viewModel.emptyStateDescription, "Nothing was saved this day.")
    }

    func testReloadAfterBrowsingReturnsToToday() throws {
        let cal = Calendar.current
        let now = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: now))
        try store.insert(makeEntry(id: "today", timestamp: now))
        try store.insert(makeEntry(id: "yesterday", timestamp: yesterday))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        try viewModel.selectPreviousDay()
        XCTAssertEqual(viewModel.dayHeading, "Yesterday")

        viewModel.searchQuery = "yesterday"
        try viewModel.setSearchAllDays(true)
        XCTAssertTrue(viewModel.searchAllDays)

        try viewModel.reload()
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertEqual(viewModel.searchQuery, "")
        XCTAssertFalse(viewModel.searchAllDays)
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])
        XCTAssertNil(viewModel.expandedEntryID)
    }

    func testWordCountAndCrisisStayGlobalWhenBrowsing() throws {
        let cal = Calendar.current
        let now = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: now))
        try store.insert(makeEntry(
            id: "today",
            timestamp: now,
            cleanedTranscript: "one two three",
            isHighRisk: true))
        try store.insert(makeEntry(
            id: "yesterday",
            timestamp: yesterday,
            cleanedTranscript: "four five six seven"))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        try viewModel.selectPreviousDay()

        XCTAssertEqual(viewModel.dayHeading, "Yesterday")
        XCTAssertEqual(viewModel.wordCountToday, 3)
        XCTAssertTrue(viewModel.showCrisisBanner)
        XCTAssertEqual(viewModel.streak, 2)
    }

    func testExpandedEntryExposesFullCleanedText() throws {
        let long = String(repeating: "alpha ", count: 40).trimmingCharacters(in: .whitespaces)
        try store.insert(makeEntry(id: "long", cleanedTranscript: long))

        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()
        viewModel.toggleExpanded(id: "long")

        XCTAssertEqual(viewModel.expandedEntryID, "long")
        XCTAssertEqual(viewModel.expandedEntry?.cleanedTranscript, long)
        XCTAssertTrue((viewModel.expandedEntry?.cleanedTranscript.count ?? 0) > 80)

        viewModel.toggleExpanded(id: "long")
        XCTAssertNil(viewModel.expandedEntry)

        viewModel.toggleExpanded(viewModel.visibleEntries[0])
        viewModel.collapseExpanded()
        XCTAssertNil(viewModel.expandedEntryID)
    }

    func testSearchFiltersByTranscriptAndTags() throws {
        try store.insert(makeEntry(
            id: "park",
            cleanedTranscript: "walked in the park",
            tags: ["nature"]))
        try store.insert(makeEntry(
            id: "office",
            cleanedTranscript: "deadline at the office",
            tags: ["work"]))

        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()

        viewModel.searchQuery = "park"
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["park"])

        viewModel.searchQuery = "WORK"
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["office"])
    }

    func testTagFilterAndClearRestoresTheDay() throws {
        try store.insert(makeEntry(id: "a", cleanedTranscript: "trees", tags: ["nature"]))
        try store.insert(makeEntry(id: "b", cleanedTranscript: "meetings", tags: ["work"]))

        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()
        viewModel.filterByTag("nature")

        XCTAssertEqual(viewModel.selectedTag, "nature")
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["a"])
        XCTAssertTrue(viewModel.hasActiveFilter)

        viewModel.clearFilters()
        XCTAssertNil(viewModel.selectedTag)
        XCTAssertEqual(viewModel.searchQuery, "")
        XCTAssertEqual(Set(viewModel.visibleEntries.map(\.id)), ["a", "b"])
        XCTAssertFalse(viewModel.hasActiveFilter)
    }

    func testEmptySearchStateNamesQuery() throws {
        try store.insert(makeEntry(cleanedTranscript: "hello there"))
        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()

        viewModel.searchQuery = "unicorn"
        XCTAssertTrue(viewModel.visibleEntries.isEmpty)
        XCTAssertEqual(viewModel.emptyStateTitle, "No entries for “unicorn”")
        XCTAssertEqual(viewModel.emptyStateDescription, "This search covers Today only.")

        viewModel.clearFilters()
        viewModel.filterByTag("missing")
        XCTAssertTrue(viewModel.visibleEntries.isEmpty)
        XCTAssertEqual(viewModel.emptyStateTitle, "No entries for “missing”")
    }

    func testDeleteEntryReloadsAndClearsCrisisBanner() throws {
        try store.insert(makeEntry(id: "risk", isHighRisk: true))
        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()
        XCTAssertTrue(viewModel.showCrisisBanner)

        let entry = try XCTUnwrap(viewModel.visibleEntries.first)
        try viewModel.deleteEntry(entry)

        XCTAssertTrue(viewModel.visibleEntries.isEmpty)
        XCTAssertFalse(viewModel.showCrisisBanner)
        XCTAssertEqual(viewModel.wordCountToday, 0)
        XCTAssertEqual(viewModel.streak, 0)
        XCTAssertFalse(try store.hasHighRiskInLast24Hours())
    }

    func testSearchAllDaysIncludesEntriesFromOtherDays() throws {
        let cal = Calendar.current
        let now = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: now))
        try store.insert(makeEntry(
            id: "today",
            timestamp: now,
            cleanedTranscript: "unique kestrel on today"))
        try store.insert(makeEntry(
            id: "yesterday",
            timestamp: yesterday,
            cleanedTranscript: "quiet pebble on yesterday"))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        try viewModel.selectPreviousDay()
        XCTAssertEqual(viewModel.dayHeading, "Yesterday")
        XCTAssertFalse(viewModel.searchAllDays)

        viewModel.searchQuery = "kestrel"
        XCTAssertTrue(viewModel.visibleEntries.isEmpty, "Search-all off stays on yesterday")
        XCTAssertEqual(viewModel.emptyStateDescription, "This search covers Yesterday only.")

        try viewModel.setSearchAllDays(true)
        XCTAssertTrue(viewModel.searchAllDays)
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])
        XCTAssertEqual(viewModel.dayHeading, "Yesterday")
        XCTAssertEqual(viewModel.wordCountToday, 4)

        try viewModel.selectNextDay()
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])

        try viewModel.selectPreviousDay()
        XCTAssertEqual(viewModel.dayHeading, "Yesterday")
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])

        try viewModel.setSearchAllDays(false)
        XCTAssertFalse(viewModel.searchAllDays)
        XCTAssertTrue(viewModel.visibleEntries.isEmpty)
    }

    func testSearchAllDaysEmptyStateCoversEveryDay() throws {
        try store.insert(makeEntry(cleanedTranscript: "hello there"))
        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()

        viewModel.searchQuery = "unicorn"
        try viewModel.setSearchAllDays(true)

        XCTAssertTrue(viewModel.visibleEntries.isEmpty)
        XCTAssertEqual(viewModel.emptyStateTitle, "No entries for “unicorn”")
        XCTAssertEqual(viewModel.emptyStateDescription, "Every day was searched.")
    }

    func testReloadClearsSearchAllDaysAndSelectsToday() throws {
        let cal = Calendar.current
        let now = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: now))
        try store.insert(makeEntry(id: "today", timestamp: now, cleanedTranscript: "today note"))
        try store.insert(makeEntry(id: "yesterday", timestamp: yesterday, cleanedTranscript: "yesterday note"))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        try viewModel.selectPreviousDay()
        viewModel.searchQuery = "today"
        try viewModel.setSearchAllDays(true)
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])

        try viewModel.reload()
        XCTAssertFalse(viewModel.searchAllDays)
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertEqual(viewModel.searchQuery, "")
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])
    }

    func testSaveCleanedTranscriptRefreshesCleanedTextAndLeavesTheRest() throws {
        let now = Date()
        try store.insert(JournalEntry(
            id: "edit",
            timestamp: now,
            rawTranscript: "um raw words",
            cleanedTranscript: "raw words",
            sentimentScore: 0.4,
            thematicTags: ["gratitude"],
            audioDurationSeconds: 4,
            isHighRisk: false,
            ollamaModel: "llama3.2",
            promptVersion: "1",
            speechEngine: "speech",
            transcriptionMilliseconds: 10,
            analysisMilliseconds: 20,
            cleanupFellBack: false))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        viewModel.searchQuery = "words"
        try viewModel.setSearchAllDays(true)
        viewModel.toggleExpanded(id: "edit")

        try viewModel.saveCleanedTranscript(id: "edit", cleanedTranscript: "raw words revised")

        XCTAssertTrue(viewModel.searchAllDays)
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertEqual(viewModel.searchQuery, "words")
        XCTAssertEqual(viewModel.expandedEntryID, "edit")
        XCTAssertEqual(viewModel.wordCountToday, 3)
        let updated = try XCTUnwrap(viewModel.visibleEntries.first { $0.id == "edit" })
        XCTAssertEqual(updated.cleanedTranscript, "raw words revised")
        XCTAssertEqual(updated.rawTranscript, "um raw words")
        XCTAssertEqual(updated.sentimentScore, 0.4)
        XCTAssertEqual(updated.thematicTags, ["gratitude"])
        XCTAssertFalse(updated.isHighRisk)
        XCTAssertEqual(updated.ollamaModel, "llama3.2")
        XCTAssertEqual(updated.promptVersion, "1")
        XCTAssertEqual(updated.speechEngine, "speech")
        XCTAssertEqual(updated.transcriptionMilliseconds, 10)
        XCTAssertEqual(updated.analysisMilliseconds, 20)
        XCTAssertFalse(updated.cleanupFellBack)
    }

    func testSelectDayLoadsThatDayAndTurnsSearchAllOff() throws {
        let cal = Calendar.current
        let now = Date()
        let threeDaysAgo = try XCTUnwrap(cal.date(byAdding: .day, value: -3, to: now))
        try store.insert(makeEntry(id: "today", timestamp: now, cleanedTranscript: "today note"))
        try store.insert(makeEntry(
            id: "older",
            timestamp: threeDaysAgo,
            cleanedTranscript: "older day note",
            sentimentScore: 0.4))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        try viewModel.setSearchAllDays(true)
        XCTAssertTrue(viewModel.searchAllDays)
        XCTAssertEqual(Set(viewModel.visibleEntries.map(\.id)), ["today", "older"])

        try viewModel.selectDay(threeDaysAgo)

        XCTAssertFalse(viewModel.searchAllDays)
        XCTAssertTrue(cal.isDate(viewModel.selectedDay, inSameDayAs: threeDaysAgo))
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["older"])
        XCTAssertTrue(viewModel.canSelectNextDay)
        XCTAssertEqual(viewModel.averageSentiment, 0.4)

        try viewModel.selectDay(now)
        XCTAssertFalse(viewModel.canSelectNextDay)
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["today"])
    }

    func testPinningASecondIdReplacesPublishedPinnedEntry() throws {
        try store.insert(makeEntry(id: "first", cleanedTranscript: "keep this first line"))
        try store.insert(makeEntry(id: "second", cleanedTranscript: "keep this second line"))

        let viewModel = MenubarViewModel(store: store)
        try viewModel.reload()
        XCTAssertNil(viewModel.pinnedEntry)

        try viewModel.pinEntry(id: "first")
        XCTAssertEqual(viewModel.pinnedEntry?.id, "first")

        try viewModel.pinEntry(id: "second")
        XCTAssertEqual(viewModel.pinnedEntry?.id, "second")
        XCTAssertEqual(try store.pinnedEntry()?.id, "second")

        try viewModel.clearPinnedEntry()
        XCTAssertNil(viewModel.pinnedEntry)
        XCTAssertNil(try store.pinnedEntry())
    }

    func testOpeningResurfacedNoteSelectsItsDay() throws {
        let cal = Calendar.current
        let now = Date()
        let lastWeek = try XCTUnwrap(cal.date(byAdding: .day, value: -7, to: now))
        try store.insert(makeEntry(id: "today", timestamp: now, cleanedTranscript: "today note"))
        try store.insert(makeEntry(
            id: "last-week",
            timestamp: lastWeek,
            cleanedTranscript: "the same walk around the lake"))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        let note = try XCTUnwrap(viewModel.resurfacedNote)
        XCTAssertEqual(note.entryID, "last-week")
        XCTAssertTrue(cal.isDate(note.day, inSameDayAs: lastWeek))

        try viewModel.setSearchAllDays(true)
        XCTAssertTrue(viewModel.searchAllDays)

        try viewModel.selectDay(note.day)

        XCTAssertFalse(viewModel.searchAllDays)
        XCTAssertTrue(cal.isDate(viewModel.selectedDay, inSameDayAs: lastWeek))
        XCTAssertEqual(viewModel.visibleEntries.map(\.id), ["last-week"])
        XCTAssertTrue(viewModel.canSelectNextDay)
    }

    func testReloadPublishesWeekPinAndResurfaceAndSelectsToday() throws {
        let cal = Calendar.current
        let now = Date()
        let yesterday = try XCTUnwrap(cal.date(byAdding: .day, value: -1, to: now))
        let lastWeek = try XCTUnwrap(cal.date(byAdding: .day, value: -7, to: now))
        try store.insert(makeEntry(
            id: "today",
            timestamp: now,
            cleanedTranscript: "today line",
            sentimentScore: 0.5))
        try store.insert(makeEntry(
            id: "yesterday",
            timestamp: yesterday,
            cleanedTranscript: "yesterday line",
            sentimentScore: -0.4))
        try store.insert(makeEntry(
            id: "last-week",
            timestamp: lastWeek,
            cleanedTranscript: "a note from last week"))

        let viewModel = MenubarViewModel(store: store, now: { now })
        try viewModel.reload()
        try viewModel.pinEntry(id: "today")
        try viewModel.selectDay(yesterday)
        try viewModel.setSearchAllDays(true)
        XCTAssertTrue(viewModel.searchAllDays)
        XCTAssertEqual(viewModel.dayHeading, "Yesterday")

        try viewModel.reload()

        XCTAssertFalse(viewModel.searchAllDays)
        XCTAssertEqual(viewModel.dayHeading, "Today")
        XCTAssertEqual(viewModel.weekMoods.count, 7)
        let lastBead = try XCTUnwrap(viewModel.weekMoods.last)
        XCTAssertTrue(cal.isDate(lastBead.day, inSameDayAs: now))
        XCTAssertEqual(viewModel.pinnedEntry?.id, "today")
        XCTAssertEqual(viewModel.resurfacedNote?.entryID, "last-week")
        XCTAssertEqual(viewModel.averageSentiment, 0.5)
        XCTAssertFalse(viewModel.canSelectNextDay)
    }

    private func makeEntry(
        id: String = UUID().uuidString,
        timestamp: Date = .now,
        cleanedTranscript: String = "Cleaned words here",
        tags: [String] = ["uncertainty"],
        isHighRisk: Bool = false,
        sentimentScore: Double = 0) -> JournalEntry
    {
        JournalEntry(
            id: id,
            timestamp: timestamp,
            rawTranscript: "raw",
            cleanedTranscript: cleanedTranscript,
            sentimentScore: sentimentScore,
            thematicTags: tags,
            audioDurationSeconds: 1,
            isHighRisk: isHighRisk)
    }
}
