import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var viewModel: MenubarViewModel
    @ObservedObject var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    private let panelWidth: CGFloat = 340
    private let listHeight: CGFloat = 180

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if viewModel.showCrisisBanner {
                CrisisBannerView()
            }

            stats
            Divider()

            Text("Today")
                .font(.headline)

            entryList

            Divider()
            footer
        }
        .padding(12)
        .frame(width: panelWidth)
        .frame(maxHeight: 560)
        .clipped()
        .onAppear(perform: reload)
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

    @ViewBuilder
    private var entryList: some View {
        if viewModel.todaysEntries.isEmpty {
            ContentUnavailableView(
                "No entries yet",
                systemImage: "waveform",
                description: Text("Hold fn to journal"))
                .frame(maxWidth: .infinity, minHeight: listHeight, maxHeight: listHeight)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(viewModel.todaysEntries, id: \.id) { entry in
                        EntryRowView(entry: entry)
                        if entry.id != viewModel.todaysEntries.last?.id {
                            Divider()
                        }
                    }
                }
            }
            .frame(minHeight: listHeight, idealHeight: listHeight, maxHeight: listHeight)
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
                .modifier(DictationButtonStyle())
                .controlSize(.small)
                .accessibilityLabel(environment.isDictating ? "Stop dictation" : "Start dictation")

                Spacer()

                Button("Settings…") {
                    dismiss()
                    SettingsWindowController.shared.show(prefs: environment.prefs)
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

            // Reserved error slot — opacity only, no height animation.
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.caption)
                Text(environment.lastErrorMessage ?? " ")
                    .font(.caption)
                    .lineLimit(2)
            }
            .foregroundStyle(.secondary)
            .opacity(environment.lastErrorMessage == nil ? 0 : 1)
            .accessibilityHidden(environment.lastErrorMessage == nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var stats: some View {
        HStack(spacing: 12) {
            stat(
                value: "\(viewModel.streak)",
                label: "day streak",
                icon: "flame.fill",
                tint: CalmPalette.streakTint)
            stat(
                value: "\(viewModel.wordCountToday)",
                label: "words today",
                icon: "text.word.spacing",
                tint: CalmPalette.wordsTint)
        }
    }

    private func stat(value: String, label: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(tint)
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
        .modifier(StatPillBackground())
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

/// Material on macOS 14/15; plain on 26+ to avoid glass-on-glass in MenuBarExtra.
private struct StatPillBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
        } else {
            content.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct DictationButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.borderedProminent)
        }
    }
}
