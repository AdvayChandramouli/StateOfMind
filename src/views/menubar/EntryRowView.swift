import SwiftUI

struct EntryRowView: View {
    let entry: JournalEntry
    var isExpanded = false
    var onToggle: () -> Void = {}
    var onClose: () -> Void = {}
    var onSelectTag: (String) -> Void = { _ in }
    var onDelete: () -> Void = {}
    var onSaveCleaned: (String) -> Void = { _ in }
    var onPin: () -> Void = {}

    @State private var isConfirmingDelete = false
    @State private var isEditingCleaned = false
    @State private var cleanedDraft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 8) {
                Button(action: onToggle) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        if !isEditingCleaned {
                            Text(entry.cleanedTranscript)
                                .font(.body)
                                .lineLimit(isExpanded ? nil : 3)
                                .truncationMode(.tail)
                                .fixedSize(horizontal: false, vertical: isExpanded)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isEditingCleaned)
                .accessibilityLabel(isExpanded ? "Collapse entry" : "Expand entry")

                Button(action: onToggle) {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .disabled(isEditingCleaned)
                .accessibilityLabel(isExpanded ? "Hide entry" : "Show entry")
            }

            if isExpanded, isEditingCleaned {
                cleanedEditor
            }

            if isExpanded {
                expandedMetadata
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
        .onChange(of: isExpanded) { _, expanded in
            if !expanded {
                cancelCleanedEdit()
            }
        }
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
            if let provenanceCaption {
                Text(provenanceCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let reflectionCaption {
                Text(reflectionCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var cleanedEditor: some View {
        TextField("Cleaned text", text: $cleanedDraft, axis: .vertical)
            .font(.body)
            .lineLimit(3 ... 8)
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Cleaned transcript")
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
            if isEditingCleaned {
                Button("Cancel", action: cancelCleanedEdit)
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .accessibilityLabel("Cancel cleaned edit")
            } else {
                Button("Edit", action: beginCleanedEdit)
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .accessibilityLabel("Edit cleaned transcript")
            }
            Button("Keep this line", action: onPin)
                .buttonStyle(.borderless)
                .controlSize(.small)
            Spacer()
            if isEditingCleaned {
                Button("Save", action: saveCleanedEdit)
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .accessibilityLabel("Save cleaned transcript")
            }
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
        if entry.sentimentScore >= 0.25 {
            return "Positive"
        }
        if entry.sentimentScore <= -0.25 {
            return "Heavy"
        }
        return "Steady"
    }

    private var provenanceCaption: String? {
        var parts: [String] = []
        let engine = entry.speechEngine.trimmingCharacters(in: .whitespacesAndNewlines)
        if !engine.isEmpty {
            parts.append(engine)
        }
        let model = entry.ollamaModel.trimmingCharacters(in: .whitespacesAndNewlines)
        if !model.isEmpty {
            parts.append(model)
        }
        let prompt = entry.promptVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prompt.isEmpty {
            parts.append(prompt)
        }
        if entry.cleanupFellBack {
            parts.append("kept your words")
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: " · ")
    }

    private var reflectionCaption: String? {
        let trimmed = entry.reflection.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func beginCleanedEdit() {
        cleanedDraft = entry.cleanedTranscript
        isEditingCleaned = true
    }

    private func cancelCleanedEdit() {
        cleanedDraft = ""
        isEditingCleaned = false
    }

    private func saveCleanedEdit() {
        let trimmed = cleanedDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        onSaveCleaned(trimmed)
        cleanedDraft = ""
        isEditingCleaned = false
    }
}
