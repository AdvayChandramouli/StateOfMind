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
