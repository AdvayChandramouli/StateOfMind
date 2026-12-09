import Foundation
import SwiftData

enum JournalStoreError: Error, Equatable {
    case entryNotFound
}

@MainActor
final class JournalStore {
    let container: ModelContainer
    private let context: ModelContext
    private let fileManager: FileManager
    /// Tests pass a temporary directory. Production on-disk stores derive this from the container URL.
    private let fileRootURL: URL?

    init(
        container: ModelContainer,
        fileRootURL: URL? = nil,
        fileManager: FileManager = .default)
    {
        self.container = container
        self.fileRootURL = fileRootURL
        self.fileManager = fileManager
        context = ModelContext(container)
    }

    func insert(_ entry: JournalEntry) throws {
        context.insert(entry)
        try context.save()
    }

    /// Entries whose timestamp falls on the calendar day of `day`, oldest first.
    func entries(on day: Date) throws -> [JournalEntry] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: day)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

        let descriptor = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { entry in
                entry.timestamp >= startOfDay && entry.timestamp < endOfDay
            },
            sortBy: [SortDescriptor(\.timestamp)])
        return try context.fetch(descriptor)
    }

    func entriesForToday(now: Date = .now) throws -> [JournalEntry] {
        try entries(on: now)
    }

    /// Entries whose cleaned transcript or tags contain `query`, oldest first across every day.
    /// An empty or whitespace-only query returns every entry.
    func entries(matching query: String) throws -> [JournalEntry] {
        let descriptor = FetchDescriptor<JournalEntry>(
            sortBy: [SortDescriptor(\.timestamp)])
        let all = try context.fetch(descriptor)
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return all
        }
        return all.filter { entry in
            if entry.cleanedTranscript.localizedCaseInsensitiveContains(trimmed) {
                return true
            }
            return entry.thematicTags.contains { $0.localizedCaseInsensitiveContains(trimmed) }
        }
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
                })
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
            })
        return try !context.fetch(descriptor).isEmpty
    }

    func delete(_ entry: JournalEntry) throws {
        let targetID = entry.id
        let descriptor = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { candidate in
                candidate.id == targetID
            })
        for match in try context.fetch(descriptor) {
            context.delete(match)
        }
        try context.save()
    }

    /// Replaces `cleanedTranscript` for the row with `id`. Other fields are left unchanged.
    func updateCleanedTranscript(id: String, cleanedTranscript: String) throws {
        let targetID = id
        let descriptor = FetchDescriptor<JournalEntry>(
            predicate: #Predicate { candidate in
                candidate.id == targetID
            })
        let matches = try context.fetch(descriptor)
        guard !matches.isEmpty else {
            throw JournalStoreError.entryNotFound
        }
        for entry in matches {
            entry.cleanedTranscript = cleanedTranscript
        }
        try context.save()
    }

    /// Removes every journal row. Does not take or clear `AppPreferences`.
    /// Also deletes `pending/` and `stateofmind.store` (+ `-wal`/`-shm`) under the file root.
    func eraseAll() throws {
        let descriptor = FetchDescriptor<JournalEntry>()
        for entry in try context.fetch(descriptor) {
            context.delete(entry)
        }
        try context.save()

        guard let root = resolvedFileRootURL else { return }

        let pending = root.appendingPathComponent("pending", isDirectory: true)
        if fileManager.fileExists(atPath: pending.path) {
            try fileManager.removeItem(at: pending)
        }

        let storeURL = resolvedStoreFileURL ?? root.appendingPathComponent("stateofmind.store")
        let storeFiles = [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-wal"),
            URL(fileURLWithPath: storeURL.path + "-shm"),
        ]
        for candidate in storeFiles {
            guard fileManager.fileExists(atPath: candidate.path) else { continue }
            try? fileManager.removeItem(at: candidate)
        }
    }

    // MARK: - Private

    private var resolvedFileRootURL: URL? {
        if let fileRootURL {
            return fileRootURL
        }
        if let configuration = container.configurations.first, !configuration.isStoredInMemoryOnly {
            return configuration.url.deletingLastPathComponent()
        }
        return nil
    }

    private var resolvedStoreFileURL: URL? {
        if let fileRootURL {
            return fileRootURL.appendingPathComponent("stateofmind.store")
        }
        if let configuration = container.configurations.first, !configuration.isStoredInMemoryOnly {
            return configuration.url
        }
        return nil
    }
}
