import AppKit
import Foundation

@MainActor
final class HotkeyMonitor {
    var onPress: (() -> Void)?
    var onRelease: (() -> Void)?
    /// When non-nil, fn events go through `CaptureSession` (hold vs double-tap latch). Nil keeps press/release.
    var onLatch: (() -> Void)?
    /// Caller-supplied processing guard. Extra taps are ignored while this returns true. Default is never busy.
    var isBusy: () -> Bool = { false }

    private let now: () -> TimeInterval
    // Last reference is exclusive in deinit. Avoids the MainActor deinit back-deploy thunk.
    private nonisolated(unsafe) var globalMonitor: Any?
    private nonisolated(unsafe) var localMonitor: Any?
    private var isPressed = false
    private var session = CaptureSession()
    private var tapTimeout: DispatchWorkItem?

    /// Virtual key code for the Fn / Globe key.
    private static let fnKeyCode: UInt16 = 63

    init(now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.now = now
    }

    func start() {
        guard globalMonitor == nil, localMonitor == nil else { return }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in
                self?.handleFlagsChanged(event)
            }
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            Task { @MainActor in
                self?.handleFlagsChanged(event)
            }
            return event
        }
    }

    func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
        globalMonitor = nil
        localMonitor = nil
        isPressed = false
        session.reset()
        tapTimeout?.cancel()
        tapTimeout = nil
    }

    /// Ends a latched take (island stop control). No-op when `onLatch` is nil.
    func requestLatchStop() {
        guard onLatch != nil else { return }
        isPressed = false
        applySession(.stop)
    }

    /// Shared by NSEvent monitors and tests. `onLatch == nil` is today's press/release.
    func handleFnKey(isDown: Bool) {
        if onLatch == nil {
            if isDown, !isPressed {
                isPressed = true
                onPress?()
            } else if !isDown, isPressed {
                isPressed = false
                onRelease?()
            }
            return
        }

        if isDown, !isPressed {
            isPressed = true
            applySession(.fnDown)
        } else if !isDown, isPressed {
            isPressed = false
            applySession(.fnUp)
        }
    }

    nonisolated deinit {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
        }
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
        }
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        guard event.keyCode == Self.fnKeyCode else { return }
        handleFnKey(isDown: event.modifierFlags.contains(.function))
    }

    private func applySession(_ event: CaptureSession.Event) {
        let actions = session.handle(event, at: now(), isBusy: isBusy())
        for action in actions {
            switch action {
            case .start:
                onPress?()
            case .stop:
                onRelease?()
            case .latch:
                onLatch?()
            }
        }
        rescheduleTapTimeout()
    }

    private func rescheduleTapTimeout() {
        tapTimeout?.cancel()
        tapTimeout = nil
        guard onLatch != nil, let deadline = session.secondTapDeadline else { return }
        let remaining = max(0, deadline - now())
        let expectedDeadline = deadline
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.handleTapTimeout(expectedDeadline: expectedDeadline)
            }
        }
        tapTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: work)
    }

    private func handleTapTimeout(expectedDeadline: TimeInterval) {
        guard onLatch != nil, session.secondTapDeadline == expectedDeadline else { return }
        applySession(.stop)
    }
}
