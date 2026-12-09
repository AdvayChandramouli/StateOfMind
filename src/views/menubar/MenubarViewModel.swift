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
    @Published var searchQuery = ""

    private let store: JournalStore
    private let now: () -> Date
    private let calendar = Calendar.current

    /// Selected day's entries before search/tag filtering. Newest first.
    var todaysEntries: [JournalEntry] {
        dayEntries
    }

    var visibleEntries: [JournalEntry] {
        dayEntries.filter(matchesFilter)
    }

    var expandedEntry: JournalEntry? {
        guard let expandedEntryID else { return nil }
        return dayEntries.first { $0.id == expandedEntryID }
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
        selectedTag != nil || !normalizedQuery.isEmpty
    }

    var emptyStateTitle: String {
        if hasActiveFilter {
            return "No entries for “\(activeFilterLabel)”"
        }
        return "No entries on \(dayHeading)"
    }

    var emptyStateDescription: String {
        if hasActiveFilter {
            return "Try a different search or clear the filter."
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
    }

    func deleteEntry(_ entry: JournalEntry) throws {
        try store.delete(entry)
        if expandedEntryID == entry.id {
            expandedEntryID = nil
        }
        try refreshStatsAndEntries()
    }

    // MARK: - Private

    private var normalizedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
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
        try loadSelectedDayEntries()
    }

    private func loadSelectedDayEntries() throws {
        dayEntries = try Array(store.entries(on: selectedDay).reversed())
    }

    private func matchesFilter(_ entry: JournalEntry) -> Bool {
        if let selectedTag {
            let hasTag = entry.thematicTags.contains { tag in
                tag.caseInsensitiveCompare(selectedTag) == .orderedSame
            }
            if !hasTag {
                return false
            }
        }

        let query = normalizedQuery
        guard !query.isEmpty else { return true }
        if entry.cleanedTranscript.localizedCaseInsensitiveContains(query) {
            return true
        }
        return entry.thematicTags.contains { $0.localizedCaseInsensitiveContains(query) }
    }
}
