import AppKit
import Combine
import SwiftUI

@MainActor
final class FloatingOverlayPanel {
    private let panel: NSPanel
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

/// Passes clicks through the island except overlay controls (`som-overlay-` buttons).
private final class OverlayHitTestingHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point), hit !== self else { return nil }
        return isOverlayControl(hit) ? hit : nil
    }

    private func isOverlayControl(_ view: NSView) -> Bool {
        var node: NSView? = view
        while let current = node, current !== self {
            if current is NSControl {
                return true
            }
            let identifier = current.identifier?.rawValue ?? ""
            let accessibility = current.accessibilityIdentifier()
            if identifier.hasPrefix("som-overlay-") || accessibility.hasPrefix("som-overlay-") {
                return true
            }
            let typeName = String(describing: type(of: current))
            if typeName.localizedCaseInsensitiveContains("button") {
                return true
            }
            node = current.superview
        }
        return false
    }

    nonisolated deinit {}
}
