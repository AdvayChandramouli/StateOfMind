import XCTest
@testable import StateOfMind

final class PendingTakeTests: XCTestCase {
    private var directory: URL!
    private var store: PendingTakeStore!
    private var createdFiles: [URL] = []

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("pending-take-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = PendingTakeStore(directory: directory)
        createdFiles = []
    }

    override func tearDownWithError() throws {
        if let directory {
            try? FileManager.default.removeItem(at: directory)
        }
        for url in createdFiles {
            try? FileManager.default.removeItem(at: url)
        }
        store = nil
        directory = nil
    }

    func testSaveMovesAudioOutOfTempAndWritesManifest() throws {
        let source = try makeClip()
        let sourcePath = source.path

        let pending = try store.save(
            audioURL: source,
            durationSeconds: 4,
            error: OllamaClientError.decodingFailed,
            rawTranscript: "um I feel burnout",
            speechEngine: "whisper",
            transcriptionMilliseconds: 12)

        XCTAssertFalse(FileManager.default.fileExists(atPath: sourcePath))
        XCTAssertTrue(FileManager.default.fileExists(atPath: pending.audioURL.path))
        XCTAssertTrue(pending.audioURL.path.hasPrefix(directory.path))
        XCTAssertEqual(pending.durationSeconds, 4)
        XCTAssertEqual(pending.rawTranscript, "um I feel burnout")
        XCTAssertEqual(pending.speechEngine, "whisper")
        XCTAssertEqual(pending.transcriptionMilliseconds, 12)
        XCTAssertEqual(pending.errorDescription, String(describing: OllamaClientError.decodingFailed))
        XCTAssertTrue(pending.hasRawTranscript)
    }

    func testSaveWithoutTranscriptOmitsIt() throws {
        let pending = try store.save(
            audioURL: makeClip(),
            durationSeconds: 1,
            error: TranscriptionError.emptyTranscript,
            rawTranscript: nil,
            speechEngine: nil,
            transcriptionMilliseconds: nil)

        XCTAssertNil(pending.rawTranscript)
        XCTAssertFalse(pending.hasRawTranscript)
    }

    func testLoadAllSurvivesNewStoreInstance() throws {
        let pending = try store.save(
            audioURL: makeClip(),
            durationSeconds: 2,
            error: OllamaClientError.decodingFailed,
            rawTranscript: "kept transcript",
            speechEngine: "speech",
            transcriptionMilliseconds: 40)

        let reloaded = PendingTakeStore(directory: directory)
        let loaded = try reloaded.loadAll()

        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded[0].id, pending.id)
        XCTAssertEqual(loaded[0].rawTranscript, "kept transcript")
        XCTAssertEqual(loaded[0].speechEngine, "speech")
        XCTAssertTrue(FileManager.default.fileExists(atPath: loaded[0].audioURL.path))
    }

    func testDeleteRemovesBundle() throws {
        let pending = try store.save(
            audioURL: makeClip(),
            durationSeconds: 1,
            error: TranscriptionError.emptyTranscript,
            rawTranscript: nil,
            speechEngine: nil,
            transcriptionMilliseconds: nil)

        try store.delete(pending)

        XCTAssertTrue(try store.loadAll().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: pending.directoryURL.path))
    }

    func testUpdateRewritesManifestWithoutMovingAudio() throws {
        let pending = try store.save(
            audioURL: makeClip(),
            durationSeconds: 2,
            error: TranscriptionError.emptyTranscript,
            rawTranscript: nil,
            speechEngine: nil,
            transcriptionMilliseconds: nil)
        let audioPath = pending.audioURL.path
        XCTAssertTrue(FileManager.default.fileExists(atPath: audioPath))

        let updated = try store.update(
            pending,
            error: OllamaClientError.decodingFailed,
            rawTranscript: "now transcribed",
            speechEngine: "speech",
            transcriptionMilliseconds: 9)

        XCTAssertEqual(updated.id, pending.id)
        XCTAssertEqual(updated.rawTranscript, "now transcribed")
        XCTAssertEqual(updated.speechEngine, "speech")
        XCTAssertEqual(updated.audioURL.path, audioPath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: audioPath))
        XCTAssertEqual(try store.loadAll().first?.rawTranscript, "now transcribed")
    }

    func testDefaultDirectoryIsApplicationSupportPending() {
        let url = PendingTakeStore.defaultDirectory()
        XCTAssertTrue(url.path.contains("Application Support/StateOfMind/pending"))
    }

    private func makeClip() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("stateofmind-\(UUID().uuidString).caf")
        try Data("audio".utf8).write(to: url)
        createdFiles.append(url)
        return url
    }
}
