import SwiftUI

@main
struct StateOfMindApp: App {
    var body: some Scene {
        MenuBarExtra("StateOfMind", systemImage: "brain.head.profile") {
            MenuBarView()
        }
        .menuBarExtraStyle(.window)
    }
}
