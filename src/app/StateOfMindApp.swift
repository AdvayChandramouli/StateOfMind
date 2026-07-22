import SwiftUI

@main
struct StateOfMindApp: App {
    @StateObject private var environment: AppEnvironment

    init() {
        let environment = AppEnvironment()
        _environment = StateObject(wrappedValue: environment)
        environment.start()
    }

    var body: some Scene {
        MenuBarExtra("StateOfMind", systemImage: "brain.head.profile") {
            MenuBarView(viewModel: environment.menubarViewModel)
        }
        .menuBarExtraStyle(.window)
    }
}
