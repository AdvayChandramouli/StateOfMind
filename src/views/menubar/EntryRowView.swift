import SwiftUI

struct EntryRowView: View {
    let entry: JournalEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(entry.cleanedTranscript)
                .font(.body)
                .lineLimit(3)
                .truncationMode(.tail)

            if !entry.thematicTags.isEmpty {
                WrappingHStack(spacing: 6, lineSpacing: 6) {
                    ForEach(entry.thematicTags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption2.weight(.medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.quaternary, in: Capsule())
                            .frame(maxWidth: 160, alignment: .leading)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }
}
