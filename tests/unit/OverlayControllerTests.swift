import XCTest
@testable import StateOfMind

@MainActor
final class OverlayControllerTests: XCTestCase {
    func testCompletePhaseSchedulesDismiss() {
        let scheduler = TestOverlayScheduler()
        let controller = OverlayController(schedule: scheduler.schedule)

        controller.enterComplete()

        XCTAssertEqual(controller.phase, .complete)
        XCTAssertEqual(scheduler.delays, [1.5])

        scheduler.runScheduledAction()
        XCTAssertEqual(controller.phase, .hidden)
    }

    func testFailedRecordingStartReleasedDuringStartResetsInteraction() async throws {
        let startGate = RecordingStartGate()
        let recorder = AudioRecorder(
            controller: StubAudioRecorderController(),
            ensureMicrophonePermission: { try await startGate.wait() }
        )
        let controller = OverlayController(schedule: { _, _ in })
        let store = JournalStore(container: try ModelContainerFactory.makeInMemory())
        let pipeline = JournalPipeline(
            transcription: TranscriptionRouter(),
            ollama: OllamaClient(),
            store: store
        )
        let environment = AppEnvironment(
            recorder: recorder,
            hotkeyMonitor: HotkeyMonitor(),
            overlayController: controller,
            overlayPanel: FloatingOverlayPanel(),
            pipeline: pipeline,
            menubarViewModel: MenubarViewModel(store: store)
        )

        environment.handlePress()
        await waitUntil { startGate.hasPendingStart }
        environment.handleRelease()
        XCTAssertEqual(controller.phase, .processing)

        startGate.failStart()
        await waitUntil { controller.phase == .hidden }

        environment.handlePress()
        XCTAssertEqual(controller.phase, .recording)
        environment.stop()
    }

    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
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
