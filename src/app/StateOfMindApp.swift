import AppKit
import SwiftUI

@main
struct StateOfMindApp: App {
    @StateObject private var environment: AppEnvironment
    @State private var isMenuBarExtraInserted = true

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let prefs = AppPreferences()
        let env = AppEnvironment(prefs: prefs)
        _environment = StateObject(wrappedValue: env)
        env.start()
        if !prefs.hasCompletedOnboarding {
            OnboardingWindowController.shared.show(prefs: prefs)
        }
    }

    var body: some Scene {
        MenuBarExtra(isInserted: $isMenuBarExtraInserted) {
            MenuBarView(
                viewModel: environment.menubarViewModel,
                environment: environment)
        } label: {
            Image("AppLogo")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 18, height: 18)
                .accessibilityLabel("StateOfMind")
        }
        .menuBarExtraStyle(.window)
    }
}
