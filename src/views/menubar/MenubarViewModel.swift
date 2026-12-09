import Combine
import Foundation

@MainActor
final class MenubarViewModel: ObservableObject {
    @Published private(set) var streak = 0
    @Published private(set) var wordCountToday = 0
    @Published private(set) var dayEntries: [JournalEntry] = []
    @Published private(set) var showCrisisBanner = false
    @Published private(set) var selectedDay: Date
    @Published private(set) var selectedTag: String?
    @Published private(set) var expandedEntryID: String?
    @Published private(set) var searchAllDays = false
    @Published private(set) var weekMoods: [WeekDayMood] = []
    @Published private(set) var pinnedEntry: JournalEntry?
    @Published private(set) var resurfacedNote: ResurfacedNote?
    @Published private(set) var averageSentiment: Double?
    @Published var searchQuery = ""

    private let store: JournalStore
    private let now: () -> Date
    private let calendar = Calendar.current
    /// Newest-first matches from `entries(matching:)` while `searchAllDays` is on.
    @Published private var allDaysEntries: [JournalEntry] = []

    /// Selected day's entries before search/tag filtering. Newest first.
    var todaysEntries: [JournalEntry] {
        dayEntries
    }

    var visibleEntries: [JournalEntry] {
        if searchAllDays {
            return allDaysEntries.filter(matchesTagFilter)
        }
        return dayEntries.filter(matchesFilter)
    }

    var expandedEntry: JournalEntry? {
        guard let expandedEntryID else { return nil }
        return visibleEntries.first { $0.id == expandedEntryID }
            ?? dayEntries.first { $0.id == expandedEntryID }
    }

    var isTodaySelected: Bool {
        calendar.isDate(selectedDay, inSameDayAs: calendar.startOfDay(for: now()))
    }

    var canSelectNextDay: Bool {
        calendar.startOfDay(for: selectedDay) < calendar.startOfDay(for: now())
    }

    var dayHeading: String {
        let today = calendar.startOfDay(for: now())
        let selected = calendar.startOfDay(for: selectedDay)
        if selected == today {
            return "Today"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), selected == yesterday {
            return "Yesterday"
        }
        return selected.formatted(date: .abbreviated, time: .omitted)
    }

    var hasActiveFilter: Bool {
        selectedTag != nil || !normalizedQuery.isEmpty || searchAllDays
    }

    var emptyStateTitle: String {
        if hasSearchOrTagFilter {
            return "No entries for “\(activeFilterLabel)”"
        }
        if searchAllDays {
            return "No entries"
        }
        return "No entries on \(dayHeading)"
    }

    var emptyStateDescription: String {
        if searchAllDays {
            return "Every day was searched."
        }
        if hasSearchOrTagFilter {
            return "This search covers \(dayHeading) only."
        }
        if isTodaySelected {
            return "Hold fn to journal"
        }
        return "Nothing was saved this day."
    }

    init(store: JournalStore, now: @escaping () -> Date = { .now }) {
        self.store = store
        self.now = now
        selectedDay = Calendar.current.startOfDay(for: now())
    }

    /// Reloads stats from the store and returns the selected day to today (save path).
    func reload() throws {
        selectedDay = calendar.startOfDay(for: now())
        expandedEntryID = nil
        searchQuery = ""
        selectedTag = nil
        searchAllDays = false
        allDaysEntries = []
        try refreshStatsAndEntries()
    }

    func selectPreviousDay() throws {
        guard let previous = calendar.date(byAdding: .day, value: -1, to: selectedDay) else { return }
        selectedDay = calendar.startOfDay(for: previous)
        expandedEntryID = nil
        try loadSelectedDayEntries()
    }

    /// No-op when the selected day is today.
    func selectNextDay() throws {
        guard canSelectNextDay else { return }
        guard let next = calendar.date(byAdding: .day, value: 1, to: selectedDay) else { return }
        selectedDay = calendar.startOfDay(for: next)
        expandedEntryID = nil
        try loadSelectedDayEntries()
    }

    /// Selects `day` and turns search-all off. Does not return to today.
    func selectDay(_ day: Date) throws {
        selectedDay = calendar.startOfDay(for: day)
        searchAllDays = false
        allDaysEntries = []
        expandedEntryID = nil
        try loadSelectedDayEntries()
    }

    /// Pins `id` through the store. A second pin replaces the published pinned entry.
    func pinEntry(id: String) throws {
        try store.pin(id: id)
        pinnedEntry = try store.pinnedEntry()
    }

    func clearPinnedEntry() throws {
        try store.clearPin()
        pinnedEntry = try store.pinnedEntry()
    }

    func toggleExpanded(_ entry: JournalEntry) {
        toggleExpanded(id: entry.id)
    }

    func toggleExpanded(id: String) {
        expandedEntryID = expandedEntryID == id ? nil : id
    }

    func collapseExpanded() {
        expandedEntryID = nil
    }

    func filterByTag(_ tag: String) {
        selectedTag = tag
    }

    func clearFilters() {
        searchQuery = ""
        selectedTag = nil
        searchAllDays = false
        allDaysEntries = []
    }

    /// When on, `visibleEntries` comes from `JournalStore.entries(matching:)` across every day.
    func setSearchAllDays(_ enabled: Bool) throws {
        searchAllDays = enabled
        if enabled {
            try loadAllDaysEntries()
        } else {
            allDaysEntries = []
        }
    }

    /// Re-runs the all-days store query after the search field changes. No-op when searching one day.
    func refreshSearchResults() throws {
        guard searchAllDays else { return }
        try loadAllDaysEntries()
    }

    func deleteEntry(_ entry: JournalEntry) throws {
        try store.delete(entry)
        if expandedEntryID == entry.id {
            expandedEntryID = nil
        }
        try refreshStatsAndEntries()
    }

    /// Writes cleaned text only, then refreshes the open list. Does not return to today or clear search.
    func saveCleanedTranscript(id: String, cleanedTranscript: String) throws {
        try store.updateCleanedTranscript(id: id, cleanedTranscript: cleanedTranscript)
        try refreshStatsAndEntries()
    }

    // MARK: - Private

    private var normalizedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasSearchOrTagFilter: Bool {
        selectedTag != nil || !normalizedQuery.isEmpty
    }

    private var activeFilterLabel: String {
        if !normalizedQuery.isEmpty {
            return normalizedQuery
        }
        return selectedTag ?? ""
    }

    private func refreshStatsAndEntries() throws {
        let current = now()
        streak = try store.streak(endingAt: current)
        wordCountToday = try store.wordCountToday(now: current)
        showCrisisBanner = try store.hasHighRiskInLast24Hours(now: current)
        weekMoods = try store.weekMoods(endingAt: current)
        pinnedEntry = try store.pinnedEntry()
        resurfacedNote = try store.resurfacedNote(now: current)
        try loadSelectedDayEntries()
        if searchAllDays {
            try loadAllDaysEntries()
        }
    }

    private func loadSelectedDayEntries() throws {
        dayEntries = try Array(store.entries(on: selectedDay).reversed())
        averageSentiment = try store.averageSentiment(on: selectedDay)
    }

    private func loadAllDaysEntries() throws {
        allDaysEntries = try Array(store.entries(matching: normalizedQuery).reversed())
    }

    private func matchesTagFilter(_ entry: JournalEntry) -> Bool {
        guard let selectedTag else { return true }
        return entry.thematicTags.contains { tag in
            tag.caseInsensitiveCompare(selectedTag) == .orderedSame
        }
    }

    private func matchesFilter(_ entry: JournalEntry) -> Bool {
        guard matchesTagFilter(entry) else { return false }

        let query = normalizedQuery
        guard !query.isEmpty else { return true }
        if entry.cleanedTranscript.localizedCaseInsensitiveContains(query) {
            return true
        }
        return entry.thematicTags.contains { $0.localizedCaseInsensitiveContains(query) }
    }
}
