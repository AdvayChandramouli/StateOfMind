import AppKit
import Combine
import SwiftUI

@MainActor
final class FloatingOverlayPanel {
    let panel: NSPanel
    private let viewState: OverlayViewState
    private var cancellables = Set<AnyCancellable>()

    var onLatchStop: (() -> Void)? {
        get { viewState.onLatchStop }
        set { viewState.onLatchStop = newValue }
    }

    var onRetry: (() -> Void)? {
        get { viewState.onRetry }
        set { viewState.onRetry = newValue }
    }

    var onDiscard: (() -> Void)? {
        get { viewState.onDiscard }
        set { viewState.onDiscard = newValue }
    }

    init() {
        viewState = OverlayViewState()
        panel = NSPanel(
            contentRect: NSRect(
                x: 0,
                y: 0,
                width: OverlayViewState.islandWidth,
                height: OverlayViewState.collapsedHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.contentView = OverlayHitTestingHostingView(rootView: OverlayView(state: viewState))

        viewState.$isExpanded
            .combineLatest(viewState.$phase, viewState.$showsRecovery)
            .sink { [weak self] _, _, _ in
                self?.syncPanelFrame()
            }
            .store(in: &cancellables)
    }

    func show(
        phase: OverlayPhase,
        amplitude: Double,
        isLatched: Bool? = nil,
        offersRecovery: Bool = false,
        pendingAudioURL: URL? = nil)
    {
        viewState.update(
            phase: phase,
            amplitude: amplitude,
            isLatched: isLatched,
            offersRecovery: offersRecovery,
            pendingAudioURL: pendingAudioURL)

        guard phase != .hidden else {
            hide()
            return
        }

        let allowClicks: Bool
        if phase == .recording {
            allowClicks = true
        } else if case .failed = phase {
            allowClicks = offersRecovery || pendingAudioURL != nil
        } else {
            allowClicks = false
        }
        panel.ignoresMouseEvents = !allowClicks
        syncPanelFrame()
        panel.orderFrontRegardless()
    }

    func hide() {
        viewState.stopPlayback()
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
    }

    private func syncPanelFrame() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = viewState.preferredSize
        let visibleFrame = screen.visibleFrame
        let origin = NSPoint(
            x: visibleFrame.midX - size.width / 2,
            y: visibleFrame.minY + 32)
        let rect = NSRect(origin: origin, size: size)
        let current = panel.frame
        if abs(current.origin.x - origin.x) < 0.5,
           abs(current.origin.y - origin.y) < 0.5,
           abs(current.width - size.width) < 0.5,
           abs(current.height - size.height) < 0.5
        {
            return
        }
        let heightChanged = abs(current.height - size.height) > 0.5
        let shouldAnimate = heightChanged
            && viewState.phase == .recording
            && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrame(rect, display: true, animate: shouldAnimate)
    }

    nonisolated deinit {}
}

/// Passes clicks through the island except overlay controls.
/// `NSHostingView` hit-tests the whole island as itself, so button subviews never
/// come back from `super.hitTest`. Match those frames and return this view so
/// SwiftUI can run Retry, Discard, Play, and the recording controls.
private final class OverlayHitTestingHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        // `super` records which SwiftUI control was hit. Returning nil afterwards
        // drops the click; returning `self` lets that recorded button run.
        _ = super.hitTest(point)
        let local = convert(point, from: superview)
        return containsOverlayControl(at: local) ? self : nil
    }

    private func containsOverlayControl(at local: NSPoint) -> Bool {
        var stack = subviews
        while let view = stack.popLast() {
            if isOverlayControl(view) {
                let inView = view.convert(local, from: self)
                if view.bounds.contains(inView) {
                    return true
                }
            }
            stack.append(contentsOf: view.subviews)
        }
        return false
    }

    private func isOverlayControl(_ view: NSView) -> Bool {
        if view is NSControl {
            return true
        }
        let identifier = view.identifier?.rawValue ?? ""
        let accessibility = view.accessibilityIdentifier()
        if identifier.hasPrefix("som-overlay-") || accessibility.hasPrefix("som-overlay-") {
            return true
        }
        let typeName = String(describing: type(of: view))
        return typeName.localizedCaseInsensitiveContains("button")
            || typeName.localizedCaseInsensitiveContains("focusring")
    }

    nonisolated deinit {}
}
