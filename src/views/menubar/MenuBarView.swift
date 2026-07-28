import SwiftUI

struct MenuBarView: View {
    @ObservedObject var viewModel: MenubarViewModel
    @ObservedObject var environment: AppEnvironment
    @State private var showingSettings = false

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
                    description: Text("Hold fn to journal"))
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

            Divider()
            footer
        }
        .padding(16)
        .frame(width: 380)
        .onAppear(perform: reload)
        .sheet(isPresented: $showingSettings) {
            SettingsView()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("StateOfMind")
                .font(.title2.bold())
            Text("Hold fn to journal")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(environment.isDictating ? "Stop Dictation" : "Start Dictation") {
                if environment.isDictating {
                    environment.handleRelease()
                } else {
                    environment.handlePress()
                }
            }
            .buttonStyle(.borderless)

            Text("Hold fn (Globe)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("Settings…") {
                showingSettings = true
            }
            .buttonStyle(.borderless)

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("q", modifiers: .command)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
