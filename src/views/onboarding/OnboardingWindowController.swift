import AppKit
import SwiftUI

/// Manages a single non-resizable onboarding window.
/// Call `OnboardingWindowController.shared.show(prefs:)` from anywhere on the main actor.
@MainActor
final class OnboardingWindowController {
    static let shared = OnboardingWindowController()

    private var window: NSWindow?

    private init() {}

    func show(prefs: AppPreferences) {
        if let existing = window, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false)
        win.title = "Welcome to StateOfMind"
        win.isReleasedWhenClosed = false
        win.center()

        let onComplete = { [weak self] in
            prefs.hasCompletedOnboarding = true
            self?.window?.close()
            self?.window = nil
        }

        win.contentView = NSHostingView(rootView: OnboardingView(onComplete: onComplete))
        window = win
        win.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func closeIfOpen() {
        window?.close()
        window = nil
    }

    nonisolated deinit {}
}
