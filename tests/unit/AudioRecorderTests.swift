import XCTest
@testable import StateOfMind

@MainActor
final class AudioRecorderTests: XCTestCase {
    func testInitialStateIsIdle() {
        let recorder = AudioRecorder(controller: MockAudioRecorderController())
        XCTAssertEqual(recorder.state, .idle)
        XCTAssertEqual(recorder.normalizedAmplitude, 0)
    }

    func testStopWithoutStartThrows() {
        let recorder = AudioRecorder(controller: MockAudioRecorderController())
        XCTAssertThrowsError(try recorder.stop()) { error in
            XCTAssertEqual(error as? AudioRecorderError, .notRecording)
        }
    }

    func testStopAfterStopThrows() throws {
        let mock = MockAudioRecorderController()
        let recorder = AudioRecorder(controller: mock)
        _ = try recorder.start()
        _ = try recorder.stop()
        XCTAssertEqual(recorder.state, .stopped)
        XCTAssertThrowsError(try recorder.stop()) { error in
            XCTAssertEqual(error as? AudioRecorderError, .notRecording)
        }
    }

    func testStartTransitionsToRecording() throws {
        let mock = MockAudioRecorderController()
        let recorder = AudioRecorder(controller: mock)
        try recorder.start()
        XCTAssertEqual(recorder.state, .recording)
        XCTAssertTrue(mock.beginRecordingCalled)
        XCTAssertNotNil(mock.lastOutputURL)
    }

    func testDoubleStartThrows() throws {
        let recorder = AudioRecorder(controller: MockAudioRecorderController())
        try recorder.start()
        XCTAssertThrowsError(try recorder.start()) { error in
            XCTAssertEqual(error as? AudioRecorderError, .alreadyRecording)
        }
    }

    func testStopReturnsTempCAFURLAndDuration() throws {
        let mock = MockAudioRecorderController()
        let recorder = AudioRecorder(controller: mock)
        try recorder.start()
        let result = try recorder.stop()
        XCTAssertEqual(recorder.state, .stopped)
        XCTAssertEqual(recorder.normalizedAmplitude, 0)
        XCTAssertTrue(result.url.pathExtension == "caf")
        XCTAssertTrue(result.url.path.contains(FileManager.default.temporaryDirectory.path))
        XCTAssertGreaterThanOrEqual(result.durationSeconds, 0)
        XCTAssertTrue(mock.endRecordingCalled)
    }

    func testStartAfterStopResetsForNewRecording() throws {
        let mock = MockAudioRecorderController()
        let recorder = AudioRecorder(controller: mock)
        _ = try recorder.start()
        let firstURL = try recorder.stop().url
        try recorder.start()
        let secondURL = try recorder.stop().url
        XCTAssertNotEqual(firstURL, secondURL)
        XCTAssertEqual(mock.beginRecordingCallCount, 2)
    }

    func testAmplitudeUpdatesFromController() async throws {
        let mock = MockAudioRecorderController()
        let recorder = AudioRecorder(controller: mock)
        try recorder.start()
        mock.simulateAmplitude(0.42)
        await Task.yield()
        XCTAssertEqual(recorder.normalizedAmplitude, 0.42, accuracy: 0.001)
    }
}

private final class MockAudioRecorderController: AudioRecorderControlling {
    private(set) var beginRecordingCalled = false
    private(set) var beginRecordingCallCount = 0
    private(set) var endRecordingCalled = false
    private(set) var lastOutputURL: URL?
    var onAmplitude: ((Double) -> Void)?

    func beginRecording(to url: URL) throws {
        beginRecordingCalled = true
        beginRecordingCallCount += 1
        lastOutputURL = url
    }

    func endRecording() throws {
        endRecordingCalled = true
    }

    func simulateAmplitude(_ value: Double) {
        onAmplitude?(value)
    }
}
