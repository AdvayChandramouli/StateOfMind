import XCTest
@testable import StateOfMind

@MainActor
final class AudioRecorderTests: XCTestCase {
    private func makeRecorder(controller: MockAudioRecorderController) -> AudioRecorder {
        AudioRecorder(controller: controller, ensureMicrophonePermission: {})
    }

    func testInitialStateIsIdle() {
        // #region agent log
        agentDebugLog(
            "H1,H2,H4",
            "AudioRecorderTests.swift:testInitialStateIsIdle",
            "entered synchronous main-actor test")
        // #endregion
        let recorder = makeRecorder(controller: MockAudioRecorderController())
        // #region agent log
        agentDebugLog("H2", "AudioRecorderTests.swift:testInitialStateIsIdle", "constructed recorder")
        // #endregion
        XCTAssertEqual(recorder.state, .idle)
        XCTAssertEqual(recorder.normalizedAmplitude, 0)
    }

    func testStopWithoutStartThrows() {
        let recorder = makeRecorder(controller: MockAudioRecorderController())
        XCTAssertThrowsError(try recorder.stop()) { error in
            XCTAssertEqual(error as? AudioRecorderError, .notRecording)
        }
    }

    func testStopAfterStopThrows() async throws {
        let mock = MockAudioRecorderController()
        let recorder = makeRecorder(controller: mock)
        try await recorder.start()
        _ = try recorder.stop()
        XCTAssertEqual(recorder.state, .stopped)
        XCTAssertThrowsError(try recorder.stop()) { error in
            XCTAssertEqual(error as? AudioRecorderError, .notRecording)
        }
    }

    func testStartTransitionsToRecording() async throws {
        let mock = MockAudioRecorderController()
        let recorder = makeRecorder(controller: mock)
        try await recorder.start()
        XCTAssertEqual(recorder.state, .recording)
        XCTAssertTrue(mock.beginRecordingCalled)
        XCTAssertNotNil(mock.lastOutputURL)
    }

    func testDoubleStartThrows() async throws {
        let recorder = makeRecorder(controller: MockAudioRecorderController())
        try await recorder.start()
        do {
            try await recorder.start()
            XCTFail("Expected alreadyRecording")
        } catch let error as AudioRecorderError {
            XCTAssertEqual(error, .alreadyRecording)
        }
    }

    func testStopReturnsTempCAFURLAndDuration() async throws {
        let mock = MockAudioRecorderController()
        let recorder = makeRecorder(controller: mock)
        try await recorder.start()
        let result = try recorder.stop()
        XCTAssertEqual(recorder.state, .stopped)
        XCTAssertEqual(recorder.normalizedAmplitude, 0)
        XCTAssertTrue(result.url.pathExtension == "caf")
        XCTAssertTrue(result.url.path.contains(FileManager.default.temporaryDirectory.path))
        XCTAssertGreaterThanOrEqual(result.durationSeconds, 0)
        XCTAssertTrue(mock.endRecordingCalled)
    }

    func testStartAfterStopResetsForNewRecording() async throws {
        let mock = MockAudioRecorderController()
        let recorder = makeRecorder(controller: mock)
        try await recorder.start()
        let firstURL = try recorder.stop().url
        try await recorder.start()
        let secondURL = try recorder.stop().url
        XCTAssertNotEqual(firstURL, secondURL)
        XCTAssertEqual(mock.beginRecordingCallCount, 2)
    }

    func testAmplitudeUpdatesFromController() async throws {
        let mock = MockAudioRecorderController()
        let recorder = makeRecorder(controller: mock)
        try await recorder.start()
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
