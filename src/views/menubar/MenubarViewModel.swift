import Combine
import Foundation

@MainActor
final class MenubarViewModel: ObservableObject {
    @Published private(set) var streak = 0
    @Published private(set) var wordCountToday = 0
    @Published private(set) var todaysEntries: [JournalEntry] = []
    @Published private(set) var showCrisisBanner = false

    private let store: JournalStore

    init(store: JournalStore) {
        self.store = store
    }

    func reload() throws {
        streak = try store.streak()
        wordCountToday = try store.wordCountToday()
        todaysEntries = try Array(store.entriesForToday().reversed())
        showCrisisBanner = try store.hasHighRiskInLast24Hours()
    }
}
