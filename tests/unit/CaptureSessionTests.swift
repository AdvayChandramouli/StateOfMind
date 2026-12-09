import XCTest
@testable import StateOfMind

final class CaptureSessionTests: XCTestCase {
    private var session = CaptureSession()
    private var time: TimeInterval = 0

    override func setUp() {
        super.setUp()
        session = CaptureSession()
        time = 0
    }

    private func send(_ event: CaptureSession.Event, isBusy: Bool = false) -> [CaptureSession.Action] {
        session.handle(event, at: time, isBusy: isBusy)
    }

    func testDoubleTapWindowIsBetween250And400ms() {
        XCTAssertGreaterThanOrEqual(CaptureSession.doubleTapWindow, 0.25)
        XCTAssertLessThanOrEqual(CaptureSession.doubleTapWindow, 0.4)
    }

    func testHoldStartsOnDownAndStopsOnUpAfterWindow() {
        XCTAssertEqual(send(.fnDown), [.start])
        time += CaptureSession.doubleTapWindow + 0.05
        XCTAssertEqual(send(.fnUp), [.stop])
        XCTAssertFalse(session.isLatched)
    }

    func testDoubleTapLatchesAndDoesNotStopOnFirstUp() {
        XCTAssertEqual(send(.fnDown), [.start])
        time += 0.08
        XCTAssertEqual(send(.fnUp), [])
        XCTAssertNotNil(session.secondTapDeadline)
        time += 0.08
        XCTAssertEqual(send(.fnDown), [.latch])
        XCTAssertTrue(session.isLatched)
        XCTAssertNil(session.secondTapDeadline)
        time += 0.05
        XCTAssertEqual(send(.fnUp), [])
        XCTAssertTrue(session.isLatched)
    }

    func testLaterFnDownEndsLatch() {
        XCTAssertEqual(send(.fnDown), [.start])
        time += 0.08
        XCTAssertEqual(send(.fnUp), [])
        time += 0.08
        XCTAssertEqual(send(.fnDown), [.latch])
        time += 0.05
        XCTAssertEqual(send(.fnUp), [])
        time += 1.0
        XCTAssertEqual(send(.fnDown), [.stop])
        XCTAssertFalse(session.isLatched)
    }

    func testExplicitStopEndsLatch() {
        XCTAssertEqual(send(.fnDown), [.start])
        time += 0.08
        XCTAssertEqual(send(.fnUp), [])
        time += 0.08
        XCTAssertEqual(send(.fnDown), [.latch])
        time += 0.5
        XCTAssertEqual(send(.stop), [.stop])
        XCTAssertFalse(session.isLatched)
    }

    func testTapsIgnoredWhileBusy() {
        XCTAssertEqual(send(.fnDown, isBusy: true), [])
        time += 0.1
        XCTAssertEqual(send(.fnUp, isBusy: true), [])
        time += 0.1
        XCTAssertEqual(send(.fnDown, isBusy: true), [])
        XCTAssertFalse(session.isLatched)
    }

    func testExpiredSingleTapStopsBeforeNewPress() {
        XCTAssertEqual(send(.fnDown), [.start])
        time += 0.08
        XCTAssertEqual(send(.fnUp), [])
        time += CaptureSession.doubleTapWindow + 0.01
        XCTAssertEqual(send(.fnDown), [.stop, .start])
    }

    @MainActor
    func testNilOnLatchPreservesPressAndRelease() {
        let monitor = HotkeyMonitor()
        var presses = 0
        var releases = 0
        monitor.onPress = { presses += 1 }
        monitor.onRelease = { releases += 1 }
        XCTAssertNil(monitor.onLatch)

        monitor.handleFnKey(isDown: true)
        monitor.handleFnKey(isDown: false)

        XCTAssertEqual(presses, 1)
        XCTAssertEqual(releases, 1)
    }

    @MainActor
    func testRequestLatchStopIgnoredWhenOnLatchNil() {
        let monitor = HotkeyMonitor()
        var releases = 0
        monitor.onRelease = { releases += 1 }
        monitor.requestLatchStop()
        XCTAssertEqual(releases, 0)
    }

    @MainActor
    func testOnLatchHoldStopsOnReleaseAfterWindow() {
        var now: TimeInterval = 0
        let monitor = HotkeyMonitor(now: { now })
        var presses = 0
        var releases = 0
        var latches = 0
        monitor.onPress = { presses += 1 }
        monitor.onRelease = { releases += 1 }
        monitor.onLatch = { latches += 1 }

        monitor.handleFnKey(isDown: true)
        now += CaptureSession.doubleTapWindow + 0.05
        monitor.handleFnKey(isDown: false)

        XCTAssertEqual(presses, 1)
        XCTAssertEqual(releases, 1)
        XCTAssertEqual(latches, 0)
    }

    @MainActor
    func testOnLatchDoubleTapDoesNotReleaseOnFirstUp() {
        var now: TimeInterval = 0
        let monitor = HotkeyMonitor(now: { now })
        var presses = 0
        var releases = 0
        var latches = 0
        monitor.onPress = { presses += 1 }
        monitor.onRelease = { releases += 1 }
        monitor.onLatch = { latches += 1 }

        monitor.handleFnKey(isDown: true)
        now += 0.08
        monitor.handleFnKey(isDown: false)
        XCTAssertEqual(presses, 1)
        XCTAssertEqual(releases, 0)

        now += 0.08
        monitor.handleFnKey(isDown: true)
        XCTAssertEqual(latches, 1)
        now += 0.05
        monitor.handleFnKey(isDown: false)
        XCTAssertEqual(releases, 0)

        monitor.requestLatchStop()
        XCTAssertEqual(releases, 1)
    }

    @MainActor
    func testBusyFlagIgnoresPressWhenOnLatchSet() {
        let monitor = HotkeyMonitor()
        monitor.isBusy = { true }
        monitor.onLatch = {}
        var presses = 0
        monitor.onPress = { presses += 1 }
        monitor.handleFnKey(isDown: true)
        XCTAssertEqual(presses, 0)
    }
}
