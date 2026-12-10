import AppKit
import SwiftUI

/// Manages a single Settings window (MenuBarExtra sheets clip / break TextFields).
@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    private init() {}

    var isWindowVisible: Bool {
        window?.isVisible == true
    }
    var windowTitle: String? {
        window?.title
    }

    func show(
        prefs: AppPreferences,
        exportJSON: (() throws -> Data)? = nil,
        exportMarkdown: (() throws -> String)? = nil,
        eraseJournal: (() throws -> Void)? = nil)
    {
        if let existing = window, existing.isVisible {
            existing.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
            return
        }

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 720),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        win.title = "Settings"
        win.isReleasedWhenClosed = false
        win.isOpaque = false
        win.backgroundColor = .clear
        win.titlebarAppearsTransparent = true
        win.center()

        let onDone = { [weak self] in
            self?.window?.close()
            self?.window = nil
        }

        win.contentView = NSHostingView(
            rootView: SettingsView(
                prefs: prefs,
                onShowWalkthrough: {
                    onDone()
                    OnboardingWindowController.shared.show(prefs: prefs)
                },
                onDone: onDone,
                exportJSON: exportJSON,
                exportMarkdown: exportMarkdown,
                eraseJournal: eraseJournal))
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
