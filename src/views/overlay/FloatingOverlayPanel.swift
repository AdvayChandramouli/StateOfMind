import AppKit
import SwiftUI

@MainActor
final class FloatingOverlayPanel {
    private let panel: NSPanel
    private let viewState: OverlayViewState

    init() {
        viewState = OverlayViewState()
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 72),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovable = false
        panel.ignoresMouseEvents = true
        panel.contentView = NSHostingView(rootView: OverlayView(state: viewState))
    }

    func show(phase: OverlayPhase, amplitude: Double) {
        viewState.update(phase: phase, amplitude: amplitude)

        guard phase != .hidden else {
            hide()
            return
        }

        positionAtBottomCenter()
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func positionAtBottomCenter() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visibleFrame = screen.visibleFrame
        let panelFrame = panel.frame
        let origin = NSPoint(
            x: visibleFrame.midX - panelFrame.width / 2,
            y: visibleFrame.minY + 32
        )
        panel.setFrameOrigin(origin)
    }
}
