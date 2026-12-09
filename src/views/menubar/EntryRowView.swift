import SwiftUI

struct EntryRowView: View {
    let entry: JournalEntry
    var isExpanded = false
    var onToggle: () -> Void = {}
    var onClose: () -> Void = {}
    var onSelectTag: (String) -> Void = { _ in }
    var onDelete: () -> Void = {}

    @State private var isConfirmingDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 8) {
                Button(action: onToggle) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        Text(entry.cleanedTranscript)
                            .font(.body)
                            .lineLimit(isExpanded ? nil : 3)
                            .truncationMode(.tail)
                            .fixedSize(horizontal: false, vertical: isExpanded)

                        if isExpanded {
                            expandedMetadata
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? "Collapse entry" : "Expand entry")

                Button(action: onToggle) {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(isExpanded ? "Hide entry" : "Show entry")
            }

            if !entry.thematicTags.isEmpty {
                tagRow
            }

            if isExpanded {
                expandedActions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .contextMenu {
            Button("Delete Entry", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog(
            "Delete this entry?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible)
        {
            Button("Delete Entry", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone.")
        }
    }

    private var expandedMetadata: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Duration \(durationText)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Sentiment \(sentimentText)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var tagRow: some View {
        WrappingHStack(spacing: 6, lineSpacing: 6) {
            ForEach(entry.thematicTags, id: \.self) { tag in
                Button {
                    onSelectTag(tag)
                } label: {
                    Text(tag)
                        .font(.caption2.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.quaternary, in: Capsule())
                        .frame(maxWidth: 160, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Filter by \(tag)")
            }
        }
    }

    private var expandedActions: some View {
        HStack(spacing: 10) {
            Button("Close", action: onClose)
                .buttonStyle(.borderless)
                .controlSize(.small)
            Spacer()
            Button("Delete Entry", role: .destructive) {
                isConfirmingDelete = true
            }
            .buttonStyle(.borderless)
            .controlSize(.small)
        }
    }

    private var durationText: String {
        let total = Int(entry.audioDurationSeconds.rounded())
        let minutes = total / 60
        let seconds = total % 60
        if minutes > 0 {
            return String(format: "%d:%02d", minutes, seconds)
        }
        return "\(seconds)s"
    }

    private var sentimentText: String {
        String(format: "%+.2f", entry.sentimentScore)
    }
}
