import SwiftUI

struct MenuBarView: View {
    @ObservedObject var viewModel: MenubarViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            if viewModel.showCrisisBanner {
                CrisisBannerView()
            }

            stats
            Divider()

            Text("Today")
                .font(.headline)

            if viewModel.todaysEntries.isEmpty {
                ContentUnavailableView(
                    "No entries yet",
                    systemImage: "waveform",
                    description: Text("Hold ⌥Space to journal")
                )
                .frame(maxWidth: .infinity, minHeight: 150)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(viewModel.todaysEntries, id: \.id) { entry in
                            EntryRowView(entry: entry)
                            if entry.id != viewModel.todaysEntries.last?.id {
                                Divider()
                            }
                        }
                    }
                }
                .frame(maxHeight: 320)
            }
        }
        .padding(16)
        .frame(width: 380)
        .onAppear(perform: reload)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("StateOfMind")
                    .font(.title2.bold())
                Text("Hold ⌥Space to journal")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
        }
    }

    private var stats: some View {
        HStack(spacing: 12) {
            stat(value: "\(viewModel.streak)", label: "day streak", icon: "flame.fill")
            stat(value: "\(viewModel.wordCountToday)", label: "words today", icon: "text.word.spacing")
        }
    }

    private func stat(value: String, label: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.headline.monospacedDigit())
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 9))
    }

    private func reload() {
        do {
            try viewModel.reload()
        } catch {
            NSLog("Unable to load menubar dashboard: %@", String(describing: error))
        }
    }
}
