import SwiftUI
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

    func testFailedOverlayButtonsReceiveRetryDiscardAndPlayClicks() throws {
        let clipURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("som-overlay-\(UUID().uuidString).wav")
        try writeSilentWAV(to: clipURL, seconds: 2)
        let overlay = FloatingOverlayPanel()
        defer {
            overlay.hide()
            try? FileManager.default.removeItem(at: clipURL)
        }

        overlay.show(phase: .processing, amplitude: 0)
        XCTAssertTrue(overlay.panel.ignoresMouseEvents)
        overlay.show(phase: .failed("Mic unavailable"), amplitude: 0)
        XCTAssertTrue(overlay.panel.ignoresMouseEvents)

        var retries = 0
        var discards = 0
        overlay.onRetry = { retries += 1 }
        overlay.onDiscard = { discards += 1 }
        overlay.show(
            phase: .failed("Could not save"),
            amplitude: 0,
            offersRecovery: true,
            pendingAudioURL: clipURL)
        XCTAssertFalse(overlay.panel.ignoresMouseEvents)
        XCTAssertEqual(overlay.panel.frame.height, OverlayViewState.recoveryHeight, accuracy: 0.5)

        guard let host = overlay.panel.contentView else {
            return XCTFail("overlay panel has no content view")
        }
        host.layoutSubtreeIfNeeded()

        let centers = overlayControlCenters(in: host).sorted { $0.x < $1.x }
        XCTAssertEqual(centers.count, 3, "expected Retry, Discard, and Play")
        guard centers.count == 3 else { return }

        XCTAssertNil(overlayHit(host, at: NSPoint(x: 8, y: 8)))
        for center in centers {
            XCTAssertTrue(overlayHit(host, at: center) === host)
        }

        clickOverlay(overlay.panel, host: host, at: NSPoint(x: 8, y: 8), eventNumber: 1)
        XCTAssertEqual(retries, 0)
        XCTAssertEqual(discards, 0)

        clickOverlay(overlay.panel, host: host, at: centers[0], eventNumber: 3)
        clickOverlay(overlay.panel, host: host, at: centers[1], eventNumber: 5)
        clickOverlay(overlay.panel, host: host, at: centers[2], eventNumber: 7)

        let state = (host as? NSHostingView<OverlayView>)?.rootView.state
        XCTAssertEqual(retries, 1)
        XCTAssertEqual(discards, 1)
        XCTAssertEqual(state?.phase, .failed("Could not save"))
        XCTAssertEqual(state?.showsRecovery, true)
        XCTAssertEqual(state?.isPlayingPendingClip, true)
    }

    func testRecordingIslandControlsAcceptClicksAndChromeDoesNot() {
        let overlay = FloatingOverlayPanel()
        defer { overlay.hide() }
        overlay.show(phase: .recording, amplitude: 0.4, isLatched: true)
        XCTAssertFalse(overlay.panel.ignoresMouseEvents)

        guard let host = overlay.panel.contentView else {
            return XCTFail("overlay panel has no content view")
        }
        host.layoutSubtreeIfNeeded()

        let centers = overlayControlCenters(in: host)
        XCTAssertEqual(centers.count, 2, "expected stop and expand")
        for center in centers {
            XCTAssertTrue(overlayHit(host, at: center) === host)
        }
        XCTAssertNil(overlayHit(host, at: NSPoint(x: 12, y: 12)))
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
            ensureMicrophonePermission: { try await startGate.wait() })
        let controller = OverlayController(schedule: { _, _ in })
        let store = try JournalStore(container: ModelContainerFactory.makeInMemory())
        let pipeline = JournalPipeline(
            transcription: TranscriptionRouter(),
            ollama: OllamaClient(),
            store: store)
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

private func overlayHit(_ host: NSView, at local: NSPoint) -> NSView? {
    host.hitTest(host.convert(local, to: host.superview))
}

private func overlayControlCenters(in host: NSView) -> [NSPoint] {
    var frames: [CGRect] = []
    func walk(_ view: NSView) {
        let name = String(describing: type(of: view))
        let area = view.bounds.width * view.bounds.height
        let hostArea = max(host.bounds.width * host.bounds.height, 1)
        let isControl = view is NSControl
            || name.localizedCaseInsensitiveContains("button")
            || name.localizedCaseInsensitiveContains("focusring")
        if view !== host, isControl, area > 1, area < hostArea * 0.5 {
            frames.append(view.convert(view.bounds, to: host))
        }
        view.subviews.forEach(walk)
    }
    walk(host)

    var centers: [NSPoint] = []
    let sorted = frames.sorted { lhs, rhs in
        if abs(lhs.midY - rhs.midY) > 8 { return lhs.midY < rhs.midY }
        return lhs.midX < rhs.midX
    }
    for frame in sorted {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        let duplicate = centers.contains { existing in
            hypot(existing.x - center.x, existing.y - center.y) < 8
        }
        if !duplicate {
            centers.append(center)
        }
    }
    return centers
}

private func clickOverlay(_ panel: NSPanel, host: NSView, at local: NSPoint, eventNumber: Int) {
    let location = host.convert(local, to: nil)
    func make(_ type: NSEvent.EventType, number: Int) -> NSEvent? {
        NSEvent.mouseEvent(
            with: type,
            location: location,
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: panel.windowNumber,
            context: nil,
            eventNumber: number,
            clickCount: 1,
            pressure: 1)
    }
    if let down = make(.leftMouseDown, number: eventNumber) {
        panel.sendEvent(down)
    }
    if let up = make(.leftMouseUp, number: eventNumber + 1) {
        panel.sendEvent(up)
    }
}

private func writeSilentWAV(to url: URL, seconds: Double) throws {
    let sampleRate = 8000
    let frameCount = Int(Double(sampleRate) * seconds)
    let dataSize = frameCount * 2
    var data = Data()
    func ascii(_ value: String) {
        data.append(contentsOf: value.utf8)
    }
    func u16(_ value: UInt16) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
    }
    func u32(_ value: UInt32) {
        data.append(UInt8(value & 0xFF))
        data.append(UInt8((value >> 8) & 0xFF))
        data.append(UInt8((value >> 16) & 0xFF))
        data.append(UInt8((value >> 24) & 0xFF))
    }
    ascii("RIFF")
    u32(UInt32(36 + dataSize))
    ascii("WAVE")
    ascii("fmt ")
    u32(16)
    u16(1)
    u16(1)
    u32(UInt32(sampleRate))
    u32(UInt32(sampleRate * 2))
    u16(2)
    u16(16)
    ascii("data")
    u32(UInt32(dataSize))
    data.append(Data(count: dataSize))
    try data.write(to: url)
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
