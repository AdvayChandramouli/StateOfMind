import AppKit
import SwiftUI

@main
struct StateOfMindApp: App {
    @StateObject private var environment: AppEnvironment
    @State private var isMenuBarExtraInserted = true

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
        let environment = AppEnvironment()
        _environment = StateObject(wrappedValue: environment)
        environment.start()
    }

    var body: some Scene {
        MenuBarExtra(isInserted: $isMenuBarExtraInserted) {
            MenuBarView(
                viewModel: environment.menubarViewModel,
                environment: environment)
        } label: {
            Label("SoM", systemImage: "brain.head.profile")
        }
        .menuBarExtraStyle(.window)
    }
}
