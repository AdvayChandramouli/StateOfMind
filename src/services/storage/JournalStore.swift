import Foundation
import SwiftData

final class JournalStore {
    let container: ModelContainer
    private let context: ModelContext

    init(container: ModelContainer) {
        self.container = container
        self.context = ModelContext(container)
    }

    func insert(_ entry: JournalEntry) throws {
        context.insert(entry)
        try context.save()
    }

    func entriesForToday(now: Date = .now) throws -> [JournalEntry] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: now)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        let descriptor = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { entry in
                entry.timestamp >= startOfDay && entry.timestamp < endOfDay
            },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        return try context.fetch(descriptor)
    }

    func wordCountToday(now: Date = .now) throws -> Int {
        try entriesForToday(now: now).reduce(0) { total, entry in
            total + entry.cleanedTranscript.split { $0.isWhitespace }.count
        }
    }

    func streak(endingAt now: Date = .now) throws -> Int {
        let calendar = Calendar.current
        var streak = 0
        var day = calendar.startOfDay(for: now)

        while true {
            let nextDay = calendar.date(byAdding: .day, value: 1, to: day)!
            let descriptor = FetchDescriptor<JournalEntry>(
                predicate: #Predicate { entry in
                    entry.timestamp >= day && entry.timestamp < nextDay
                }
            )
            if try context.fetch(descriptor).isEmpty {
                break
            }
            streak += 1
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: day) else {
                break
            }
            day = previousDay
        }

        return streak
    }

    func hasHighRiskInLast24Hours(now: Date = .now) throws -> Bool {
        let cutoff = now.addingTimeInterval(-24 * 60 * 60)
        let descriptor = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { entry in
                entry.isHighRisk == true && entry.timestamp >= cutoff
            }
        )
        return try !context.fetch(descriptor).isEmpty
    }
}
