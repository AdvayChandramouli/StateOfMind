import Foundation

/// Pure fn-key capture state machine. Tests inject the clock via `at:`.
struct CaptureSession {
    /// Double-tap window in seconds. Inside 250–400ms so a hold cannot become a latch.
    static let doubleTapWindow: TimeInterval = 0.3

    enum Event: Equatable {
        case fnDown
        case fnUp
        case stop
    }

    enum Action: Equatable {
        case start
        case latch
        case stop
    }

    private enum Mode: Equatable {
        case idle
        case pressed(startedAt: TimeInterval)
        case awaitingSecondTap(firstDownAt: TimeInterval)
        case latched
    }

    private var mode: Mode = .idle

    /// When non-nil, a second fn-down before this time latches. HotkeyMonitor schedules a timeout against it.
    private(set) var secondTapDeadline: TimeInterval?

    var isLatched: Bool {
        if case .latched = mode {
            return true
        }
        return false
    }

    mutating func reset() {
        mode = .idle
        secondTapDeadline = nil
    }

    mutating func handle(_ event: Event, at time: TimeInterval, isBusy: Bool = false) -> [Action] {
        var actions: [Action] = []

        if case let .awaitingSecondTap(firstDownAt) = mode, time - firstDownAt > Self.doubleTapWindow {
            mode = .idle
            secondTapDeadline = nil
            actions.append(.stop)
        }

        switch (mode, event) {
        case (.idle, .fnDown):
            guard !isBusy else { break }
            mode = .pressed(startedAt: time)
            secondTapDeadline = nil
            actions.append(.start)

        case (.idle, .fnUp), (.idle, .stop):
            break

        case let (.pressed(startedAt), .fnUp):
            if time - startedAt >= Self.doubleTapWindow {
                mode = .idle
                secondTapDeadline = nil
                actions.append(.stop)
            } else {
                mode = .awaitingSecondTap(firstDownAt: startedAt)
                secondTapDeadline = startedAt + Self.doubleTapWindow
            }

        case (.pressed(startedAt: _), .stop):
            mode = .idle
            secondTapDeadline = nil
            actions.append(.stop)

        case (.pressed(startedAt: _), .fnDown):
            break

        case let (.awaitingSecondTap(firstDownAt), .fnDown):
            if time - firstDownAt <= Self.doubleTapWindow {
                mode = .latched
                secondTapDeadline = nil
                actions.append(.latch)
            } else if !isBusy {
                mode = .pressed(startedAt: time)
                secondTapDeadline = nil
                actions.append(.start)
            }

        case (.awaitingSecondTap(firstDownAt: _), .fnUp):
            break

        case (.awaitingSecondTap(firstDownAt: _), .stop):
            mode = .idle
            secondTapDeadline = nil
            actions.append(.stop)

        case (.latched, .fnDown), (.latched, .stop):
            mode = .idle
            secondTapDeadline = nil
            actions.append(.stop)

        case (.latched, .fnUp):
            break
        }

        return actions
    }
}
