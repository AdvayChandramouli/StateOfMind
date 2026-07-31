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
                    LazyVStack(spacing: 0) {
                        ForEach(viewModel.todaysEntries, id: \.id) { entry in
                            EntryRowView(entry: entry)
                            if entry.id != viewModel.todaysEntries.last?.id {
                                Divider()
                                    .padding(.leading, 0)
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
            SettingsView(prefs: environment.prefs, onShowWalkthrough: {
                OnboardingWindowController.shared.show(prefs: environment.prefs)
            })
        }
    }

    // MARK: - Subviews

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("StateOfMind")
                .font(.title2.bold())
            Text("Hold fn to journal")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button(environment.isDictating ? "Stop Dictation" : "Start Dictation") {
                    if environment.isDictating {
                        environment.handleRelease()
                    } else {
                        environment.handlePress()
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .accessibilityLabel(environment.isDictating ? "Stop dictation" : "Start dictation")

                Spacer()

                Button("Settings…") {
                    showingSettings = true
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .keyboardShortcut("q", modifiers: .command)
            }

            Text("Hold fn (Globe)")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let errorMessage = environment.lastErrorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.caption)
                    Text(errorMessage)
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.2), value: environment.lastErrorMessage)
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
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    // MARK: - Private

    private func reload() {
        do {
            try viewModel.reload()
        } catch {
            NSLog("Unable to load menubar dashboard: %@", String(describing: error))
        }
    }
}
