import SwiftUI

struct MenuBarView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("StateOfMind")
                .font(.headline)
            Text("Hold ⌥Space to journal")
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(width: 320)
    }
}
