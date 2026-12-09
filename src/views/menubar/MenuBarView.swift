import AppKit
import SwiftUI

struct MenuBarView: View {
    @ObservedObject var viewModel: MenubarViewModel
    @ObservedObject var environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss

    private let panelWidth: CGFloat = 340
    private let panelMaxHeight: CGFloat = 560
    private let listHeight: CGFloat = 180

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if viewModel.showCrisisBanner {
                CrisisBannerView()
            }

            stats
            Divider()

            dayHeader
            searchField
            entryList

            Divider()
            footer
                .layoutPriority(1)
        }
        .padding(12)
        .frame(width: panelWidth)
        .frame(height: isListExpanded ? panelMaxHeight : nil)
        .frame(maxHeight: panelMaxHeight)
        .clipped()
        .onAppear(perform: reload)
        .onChange(of: viewModel.searchQuery) { _, _ in
            refreshSearchResultsIfNeeded()
        }
    }

    // MARK: - Subviews

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("StateOfMind")
                .font(.title2.bold())
            MenubarStatusCaption(
                overlayController: environment.overlayController,
                isDictating: environment.isDictating)
        }
    }

    private var isListExpanded: Bool {
        viewModel.expandedEntryID != nil
    }

    private var dayHeader: some View {
        HStack(spacing: 8) {
            Button {
                changeDay(forward: false)
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .accessibilityLabel("Previous day")

            Text(viewModel.dayHeading)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)

            Button {
                changeDay(forward: true)
            } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
            .disabled(!viewModel.canSelectNextDay)
            .accessibilityLabel("Next day")
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField("Search", text: $viewModel.searchQuery)
                .textFieldStyle(.plain)
                .accessibilityLabel("Search journal")

            if let tag = viewModel.selectedTag {
                Text(tag)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(CalmPalette.softPink, in: Capsule())
                    .accessibilityLabel("Filtered by \(tag)")
            }

            if viewModel.hasActiveFilter {
                Button("Clear") {
                    viewModel.clearFilters()
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .accessibilityLabel("Clear search and tag filter")
            }

            Toggle("All days", isOn: searchAllDaysBinding)
                .toggleStyle(.checkbox)
                .controlSize(.small)
                .font(.caption)
                .accessibilityLabel("Search all days")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var entryList: some View {
        Group {
            if viewModel.visibleEntries.isEmpty {
                ContentUnavailableView(
                    viewModel.emptyStateTitle,
                    systemImage: viewModel.hasActiveFilter ? "magnifyingglass" : "waveform",
                    description: Text(viewModel.emptyStateDescription))
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(viewModel.visibleEntries, id: \.id) { entry in
                            EntryRowView(
                                entry: entry,
                                isExpanded: viewModel.expandedEntryID == entry.id,
                                onToggle: { viewModel.toggleExpanded(entry) },
                                onClose: { viewModel.collapseExpanded() },
                                onSelectTag: { viewModel.filterByTag($0) },
                                onDelete: { deleteEntry(entry) },
                                onSaveCleaned: { text in
                                    saveCleanedTranscript(id: entry.id, cleanedTranscript: text)
                                })
                            if entry.id != viewModel.visibleEntries.last?.id {
                                Divider()
                            }
                        }
                    }
                }
            }
        }
        .frame(
            maxWidth: .infinity,
            minHeight: listHeight,
            idealHeight: listHeight,
            maxHeight: isListExpanded ? .infinity : listHeight)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button(environment.isDictating ? "Stop Dictation" : "Start Dictation") {
                    if environment.overlayController.isLatched {
                        environment.endLatchedTake()
                    } else if environment.isDictating {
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
                    SettingsWindowController.shared.show(
                        prefs: environment.prefs,
                        exportJSON: { try environment.exportJournalJSON() },
                        exportMarkdown: { try environment.exportJournalMarkdown() },
                        eraseJournal: { try environment.eraseJournal() })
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

            MenubarStatusCaption(
                overlayController: environment.overlayController,
                isDictating: environment.isDictating)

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

            if environment.pendingTake != nil {
                HStack(spacing: 6) {
                    Button("Retry") {
                        environment.retryPendingTake()
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .accessibilityIdentifier("som-menubar-retry")
                    Button("Discard") {
                        environment.discardPendingTake()
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .accessibilityIdentifier("som-menubar-discard")
                }
            }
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

    private var searchAllDaysBinding: Binding<Bool> {
        Binding(
            get: { viewModel.searchAllDays },
            set: { setSearchAllDays($0) })
    }

    // MARK: - Private

    private func reload() {
        do {
            try viewModel.reload()
        } catch {
            NSLog("Unable to load menubar dashboard: %@", String(describing: error))
        }
    }

    private func changeDay(forward: Bool) {
        do {
            if forward {
                try viewModel.selectNextDay()
            } else {
                try viewModel.selectPreviousDay()
            }
        } catch {
            NSLog("Unable to change journal day: %@", String(describing: error))
        }
    }

    private func deleteEntry(_ entry: JournalEntry) {
        do {
            try viewModel.deleteEntry(entry)
        } catch {
            NSLog("Unable to delete journal entry: %@", String(describing: error))
        }
    }

    private func saveCleanedTranscript(id: String, cleanedTranscript: String) {
        do {
            try viewModel.saveCleanedTranscript(id: id, cleanedTranscript: cleanedTranscript)
        } catch {
            NSLog("Unable to save cleaned transcript: %@", String(describing: error))
        }
    }

    private func setSearchAllDays(_ enabled: Bool) {
        do {
            try viewModel.setSearchAllDays(enabled)
        } catch {
            NSLog("Unable to search all days: %@", String(describing: error))
        }
    }

    private func refreshSearchResultsIfNeeded() {
        do {
            try viewModel.refreshSearchResults()
        } catch {
            NSLog("Unable to refresh journal search: %@", String(describing: error))
        }
    }
}

private struct MenubarStatusCaption: View {
    @ObservedObject var overlayController: OverlayController
    let isDictating: Bool

    var body: some View {
        Text(caption)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var caption: String {
        if overlayController.isLatched {
            return "Recording · tap fn to stop"
        }
        if isDictating {
            return "Recording"
        }
        return "Hold fn to journal"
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
