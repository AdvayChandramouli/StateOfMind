import Foundation

struct PendingTake: Equatable, Identifiable, Sendable {
    let id: String
    let durationSeconds: TimeInterval
    let errorDescription: String
    let rawTranscript: String?
    let speechEngine: String?
    let transcriptionMilliseconds: Int?
    let directoryURL: URL
    let audioURL: URL

    var hasRawTranscript: Bool {
        guard let rawTranscript else { return false }
        return !rawTranscript.isEmpty
    }
}

struct PendingTakeStore: Sendable {
    let directory: URL
    private let fileManager: FileManager

    static let relativePath = "StateOfMind/pending"

    init(directory: URL, fileManager: FileManager = .default) {
        self.directory = directory
        self.fileManager = fileManager
    }

    static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return appSupport.appendingPathComponent(relativePath, isDirectory: true)
    }

    func save(
        audioURL: URL,
        durationSeconds: TimeInterval,
        error: Error,
        rawTranscript: String?,
        speechEngine: String?,
        transcriptionMilliseconds: Int?) throws -> PendingTake
    {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)

        let id = UUID().uuidString
        let bundleDirectory = directory.appendingPathComponent(id, isDirectory: true)
        try fileManager.createDirectory(at: bundleDirectory, withIntermediateDirectories: true)

        let audioExtension = audioURL.pathExtension.isEmpty ? "caf" : audioURL.pathExtension
        let audioFileName = "audio.\(audioExtension)"
        let record = PendingTakeRecord(
            id: id,
            durationSeconds: durationSeconds,
            errorDescription: String(describing: error),
            rawTranscript: Self.normalizedTranscript(rawTranscript),
            speechEngine: speechEngine,
            transcriptionMilliseconds: transcriptionMilliseconds,
            audioFileName: audioFileName)

        do {
            try write(record, in: bundleDirectory)
            try fileManager.moveItem(
                at: audioURL,
                to: bundleDirectory.appendingPathComponent(audioFileName))
        } catch {
            try? fileManager.removeItem(at: bundleDirectory)
            throw error
        }

        return PendingTake(record: record, directoryURL: bundleDirectory)
    }

    func update(
        _ pending: PendingTake,
        error: Error,
        rawTranscript: String?,
        speechEngine: String?,
        transcriptionMilliseconds: Int?) throws -> PendingTake
    {
        let record = PendingTakeRecord(
            id: pending.id,
            durationSeconds: pending.durationSeconds,
            errorDescription: String(describing: error),
            rawTranscript: Self.normalizedTranscript(rawTranscript),
            speechEngine: speechEngine,
            transcriptionMilliseconds: transcriptionMilliseconds,
            audioFileName: pending.audioURL.lastPathComponent)
        try write(record, in: pending.directoryURL)
        return PendingTake(record: record, directoryURL: pending.directoryURL)
    }

    func loadAll() throws -> [PendingTake] {
        guard fileManager.fileExists(atPath: directory.path) else { return [] }

        let contents = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles])

        return contents
            .filter { url in
                (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            }
            .compactMap { url in
                // contentsOfDirectory may return symlink-resolved paths (/private/var/...).
                // Rebuild under the caller-supplied directory so directoryURL/audioURL match it.
                let bundleDirectory = directory.appendingPathComponent(
                    url.lastPathComponent,
                    isDirectory: true)
                return load(from: bundleDirectory)
            }
            .sorted { $0.id < $1.id }
    }

    func delete(_ pending: PendingTake) throws {
        guard fileManager.fileExists(atPath: pending.directoryURL.path) else { return }
        try fileManager.removeItem(at: pending.directoryURL)
    }

    private func write(_ record: PendingTakeRecord, in directory: URL) throws {
        let data = try JSONEncoder().encode(record)
        try data.write(to: Self.manifestURL(in: directory), options: .atomic)
    }

    private func load(from directory: URL) -> PendingTake? {
        let manifestURL = Self.manifestURL(in: directory)
        guard let data = try? Data(contentsOf: manifestURL),
              let record = try? JSONDecoder().decode(PendingTakeRecord.self, from: data)
        else {
            return nil
        }

        let take = PendingTake(record: record, directoryURL: directory)
        guard fileManager.fileExists(atPath: take.audioURL.path) else { return nil }
        return take
    }

    private static func manifestURL(in directory: URL) -> URL {
        directory.appendingPathComponent("manifest.json")
    }

    private static func normalizedTranscript(_ rawTranscript: String?) -> String? {
        guard let rawTranscript, !rawTranscript.isEmpty else { return nil }
        return rawTranscript
    }
}

private struct PendingTakeRecord: Codable, Equatable {
    var id: String
    var durationSeconds: TimeInterval
    var errorDescription: String
    var rawTranscript: String?
    var speechEngine: String?
    var transcriptionMilliseconds: Int?
    var audioFileName: String
}

private extension PendingTake {
    init(record: PendingTakeRecord, directoryURL: URL) {
        id = record.id
        durationSeconds = record.durationSeconds
        errorDescription = record.errorDescription
        rawTranscript = record.rawTranscript
        speechEngine = record.speechEngine
        transcriptionMilliseconds = record.transcriptionMilliseconds
        self.directoryURL = directoryURL
        audioURL = directoryURL.appendingPathComponent(record.audioFileName)
    }
}
