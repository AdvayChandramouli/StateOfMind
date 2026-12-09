import XCTest
@testable import StateOfMind

@MainActor
final class OverlayControllerTests: XCTestCase {
    func testEnterRecordingDefaultIsNotLatched() {
        let controller = OverlayController(schedule: { _, _ in })
        controller.enterRecording()
        XCTAssertEqual(controller.phase, .recording)
        XCTAssertFalse(controller.isLatched)
    }

    func testEnterRecordingLatchedKeepsRecordingPhase() {
        let controller = OverlayController(schedule: { _, _ in })
        controller.enterRecording(latched: true)
        XCTAssertEqual(controller.phase, .recording)
        XCTAssertTrue(controller.isLatched)
    }

    func testLeavingRecordingClearsLatch() {
        let controller = OverlayController(schedule: { _, _ in })
        controller.enterRecording(latched: true)
        controller.enterProcessing()
        XCTAssertFalse(controller.isLatched)
        XCTAssertEqual(controller.phase, .processing)
    }

    func testExpandDoesNotChangeRecordingPhase() {
        let state = OverlayViewState()
        state.update(phase: .recording, amplitude: 0.4)
        XCTAssertEqual(state.phase, .recording)
        XCTAssertFalse(state.isExpanded)

        state.toggleExpanded()
        XCTAssertTrue(state.isExpanded)
        XCTAssertEqual(state.phase, .recording)

        state.toggleExpanded()
        XCTAssertFalse(state.isExpanded)
        XCTAssertEqual(state.phase, .recording)
    }

    func testLeavingRecordingCollapsesExpandedIsland() {
        let state = OverlayViewState()
        state.update(phase: .recording, amplitude: 0)
        state.toggleExpanded()
        XCTAssertTrue(state.isExpanded)

        state.update(phase: .processing, amplitude: 0)
        XCTAssertFalse(state.isExpanded)
        XCTAssertEqual(state.phase, .processing)
    }

    func testAmplitudeUpdateDoesNotClearLatchOrExpand() {
        let state = OverlayViewState()
        state.update(phase: .recording, amplitude: 0.2, isLatched: true)
        state.toggleExpanded()
        state.update(phase: .recording, amplitude: 0.9)
        XCTAssertTrue(state.isLatched)
        XCTAssertTrue(state.isExpanded)
        XCTAssertEqual(state.phase, .recording)
    }

    func testRecordingCopyDistinguishesLatchAndIncludesStarterQuestion() {
        XCTAssertEqual(OverlayCopy.recordingCaption(latched: false), "Recording")
        XCTAssertEqual(OverlayCopy.recordingCaption(latched: true), "Recording · tap fn to stop")
        XCTAssertTrue(OverlayCopy.starterQuestions.contains("What's something on your mind?"))
        XCTAssertEqual(OverlayCopy.starterQuestions[0], "What's something on your mind?")
        XCTAssertEqual(OverlayCopy.starterQuestions[1], "What felt heavy today?")
    }

    func testNextStarterQuestionStaysInRecording() {
        let state = OverlayViewState()
        var latchStops = 0
        state.onLatchStop = { latchStops += 1 }
        state.update(phase: .recording, amplitude: 0.2, isLatched: true)
        state.toggleExpanded()

        XCTAssertEqual(state.currentStarterQuestion, "What's something on your mind?")
        XCTAssertEqual(state.phase, .recording)

        state.showNextStarterQuestion()

        XCTAssertEqual(state.currentStarterQuestion, "What felt heavy today?")
        XCTAssertEqual(state.starterQuestionIndex, 1)
        XCTAssertEqual(state.phase, .recording)
        XCTAssertTrue(state.isExpanded)
        XCTAssertTrue(state.isLatched)
        XCTAssertEqual(latchStops, 0)
    }

    func testShowKeepsExistingCallSiteAndAcceptsLatched() {
        let panel = FloatingOverlayPanel()
        panel.show(phase: .recording, amplitude: 0.3)
        panel.show(phase: .recording, amplitude: 0.3, isLatched: true)
        panel.show(
            phase: .failed("Could not save"),
            amplitude: 0,
            offersRecovery: true,
            pendingAudioURL: URL(fileURLWithPath: "/tmp/audio.caf"))
        panel.hide()
    }

    func testPlayPendingClipDoesNotRetryDiscardOrChangePhase() {
        let state = OverlayViewState()
        var retries = 0
        var discards = 0
        state.onRetry = { retries += 1 }
        state.onDiscard = { discards += 1 }
        let url = URL(fileURLWithPath: "/tmp/stateofmind-missing-clip.caf")
        state.update(
            phase: .failed("Could not save"),
            amplitude: 0,
            offersRecovery: true,
            pendingAudioURL: url)

        XCTAssertEqual(state.phase, .failed("Could not save"))
        XCTAssertTrue(state.canPlayPendingClip)
        XCTAssertEqual(state.pendingAudioURL, url)

        state.playPendingClip()
        XCTAssertEqual(state.phase, .failed("Could not save"))
        XCTAssertEqual(retries, 0)
        XCTAssertEqual(discards, 0)

        state.stopPlayback()
        XCTAssertEqual(state.phase, .failed("Could not save"))
        XCTAssertFalse(state.isPlayingPendingClip)
        XCTAssertEqual(retries, 0)
        XCTAssertEqual(discards, 0)
        XCTAssertTrue(state.showsRecovery)
    }

    func testEnterFailedSetsFailedPhase() {
        let scheduler = TestOverlayScheduler()
        let controller = OverlayController(schedule: scheduler.schedule)

        controller.enterFailed("Ollama unreachable")

        XCTAssertEqual(controller.phase, .failed("Ollama unreachable"))
        XCTAssertEqual(scheduler.delays, [3.0])
    }

    func testFailedPhaseAutoHidesAfter3Seconds() {
        let scheduler = TestOverlayScheduler()
        let controller = OverlayController(schedule: scheduler.schedule)

        controller.enterFailed("Something went wrong")
        XCTAssertEqual(controller.phase, .failed("Something went wrong"))

        scheduler.runScheduledAction()
        XCTAssertEqual(controller.phase, .hidden)
    }

    func testCompletePhaseSchedulesDismiss() {
        // #region agent log
        agentDebugLog("H1,H2,H4", "OverlayControllerTests.swift:testCompletePhaseSchedulesDismiss", "entered sync test")
        // #endregion
        let scheduler = TestOverlayScheduler()
        let controller = OverlayController(schedule: scheduler.schedule)

        controller.enterComplete()

        XCTAssertEqual(controller.phase, .complete)
        XCTAssertEqual(scheduler.delays, [1.5])

        scheduler.runScheduledAction()
        XCTAssertEqual(controller.phase, .hidden)
    }

    func testFailedRecordingStartReleasedDuringStartResetsInteraction() async throws {
        // #region agent log
        agentDebugLog("H2,H3,H4", "OverlayControllerTests.swift:testFailedRecordingStart", "entered async test")
        // #endregion
        let startGate = RecordingStartGate()
        let recorder = AudioRecorder(
            controller: StubAudioRecorderController(),
            ensureMicrophonePermission: { try await startGate.wait() })
        let controller = OverlayController(schedule: { _, _ in })
        let store = try JournalStore(container: ModelContainerFactory.makeInMemory())
        let pipeline = JournalPipeline(
            transcription: TranscriptionRouter(),
            ollama: OllamaClient(),
            store: store)
        // #region agent log
        agentDebugLog("H3", "OverlayControllerTests.swift:testFailedRecordingStart", "about to construct AppKit panel")
        // #endregion
        let environment = AppEnvironment(
            recorder: recorder,
            hotkeyMonitor: HotkeyMonitor(),
            overlayController: controller,
            overlayPanel: FloatingOverlayPanel(),
            pipeline: pipeline,
            menubarViewModel: MenubarViewModel(store: store))

        XCTAssertFalse(environment.isDictating)
        environment.handlePress()
        XCTAssertTrue(environment.isDictating)
        await waitUntil { startGate.hasPendingStart }
        environment.handleRelease()
        XCTAssertEqual(controller.phase, .processing)
        XCTAssertTrue(environment.isDictating)

        startGate.failStart()
        await waitUntil { controller.phase == .hidden }
        XCTAssertFalse(environment.isDictating)

        environment.handlePress()
        XCTAssertEqual(controller.phase, .recording)
        XCTAssertTrue(environment.isDictating)
        environment.stop()
        XCTAssertFalse(environment.isDictating)
    }

    func testIsDictatingNoOpWhenAlreadyRecordingOrNotRecording() async throws {
        let startGate = RecordingStartGate()
        let recorder = AudioRecorder(
            controller: StubAudioRecorderController(),
            ensureMicrophonePermission: { try await startGate.wait() })
        let controller = OverlayController(schedule: { _, _ in })
        let store = try JournalStore(container: ModelContainerFactory.makeInMemory())
        let environment = AppEnvironment(
            recorder: recorder,
            hotkeyMonitor: HotkeyMonitor(),
            overlayController: controller,
            overlayPanel: FloatingOverlayPanel(),
            pipeline: JournalPipeline(
                transcription: TranscriptionRouter(),
                ollama: OllamaClient(),
                store: store),
            menubarViewModel: MenubarViewModel(store: store))

        environment.handleRelease()
        XCTAssertFalse(environment.isDictating)

        environment.handlePress()
        XCTAssertTrue(environment.isDictating)
        await waitUntil { startGate.hasPendingStart }

        environment.handlePress()
        XCTAssertTrue(environment.isDictating)
        XCTAssertEqual(controller.phase, .recording)

        startGate.failStart()
        await waitUntil { !environment.isDictating }
        environment.stop()
    }

    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line) async
    {
        for _ in 0 ..< 100 where !condition() {
            await Task.yield()
        }
        XCTAssertTrue(condition(), file: file, line: line)
    }
}

private final class TestOverlayScheduler {
    private(set) var delays: [TimeInterval] = []
    private var action: (() -> Void)?

    func schedule(after delay: TimeInterval, action: @escaping () -> Void) {
        delays.append(delay)
        self.action = action
    }

    func runScheduledAction() {
        action?()
    }
}

@MainActor
private final class RecordingStartGate {
    private var continuation: CheckedContinuation<Void, Error>?
    private(set) var attempts = 0

    var hasPendingStart: Bool {
        continuation != nil
    }

    func wait() async throws {
        attempts += 1
        guard attempts == 1 else {
            throw AudioRecorderError.permissionDenied
        }
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
        }
    }

    func failStart() {
        continuation?.resume(throwing: AudioRecorderError.permissionDenied)
        continuation = nil
    }
}

private final class StubAudioRecorderController: AudioRecorderControlling {
    var onAmplitude: ((Double) -> Void)?

    func beginRecording(to _: URL) throws {}
    func endRecording() throws {}
}
