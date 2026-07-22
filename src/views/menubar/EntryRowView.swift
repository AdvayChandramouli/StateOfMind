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
                .fixedSize(horizontal: false, vertical: true)

            if !entry.thematicTags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(entry.thematicTags, id: \.self) { tag in
                        Text(tag)
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.quaternary, in: Capsule())
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }
}
