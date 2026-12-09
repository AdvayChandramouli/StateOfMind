import Foundation

enum JournalExport {
    /// JSON array of stored fields, oldest entry first. Empty input is `[]`.
    static func json(entries: [JournalEntry]) -> Data {
        guard !entries.isEmpty else {
            return Data("[]".utf8)
        }
        let records = sortedByTimestamp(entries).map(Record.init(entry:))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try! encoder.encode(records)
    }

    /// Markdown grouped by local calendar day, oldest entry first. Empty input is `""`.
    static func markdown(entries: [JournalEntry]) -> String {
        let sorted = sortedByTimestamp(entries)
        guard !sorted.isEmpty else {
            return ""
        }

        let calendar = Calendar.current
        var lines: [String] = []
        var currentDay: Date?

        for entry in sorted {
            let day = calendar.startOfDay(for: entry.timestamp)
            if currentDay != day {
                if currentDay != nil {
                    lines.append("")
                }
                lines.append("# \(dayHeading(for: day, calendar: calendar))")
                lines.append("")
                currentDay = day
            } else {
                lines.append("")
            }

            lines.append("## \(timeHeading(for: entry.timestamp, calendar: calendar))")
            lines.append("")
            lines.append(entry.cleanedTranscript)
            lines.append("")
            lines.append("Tags: \(entry.thematicTags.joined(separator: ", "))")
            lines.append("Duration: \(formatDuration(entry.audioDurationSeconds))")
            lines.append("Sentiment: \(formatSentiment(entry.sentimentScore))")
            lines.append("")
            lines.append("### Raw transcript")
            lines.append("")
            lines.append(entry.rawTranscript)
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private static func sortedByTimestamp(_ entries: [JournalEntry]) -> [JournalEntry] {
        entries.sorted { $0.timestamp < $1.timestamp }
    }

    private static func dayHeading(for date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func timeHeading(for date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:mm a"
        return formatter.string(from: date)
    }

    private static func formatDuration(_ seconds: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        formatter.numberStyle = .decimal
        let value = formatter.string(from: NSNumber(value: seconds)) ?? "\(seconds)"
        return "\(value)s"
    }

    private static func formatSentiment(_ score: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: score)) ?? String(format: "%.2f", score)
    }
}

extension JournalExport {
    /// Codable snapshot of a journal row. Optional `provenance` is omitted when nil so
    /// current keys stay stable if a nested provenance object is filled in later.
    struct Record: Codable, Equatable {
        var id: String
        var timestamp: Date
        var rawTranscript: String
        var cleanedTranscript: String
        var sentimentScore: Double
        var thematicTags: [String]
        var audioDurationSeconds: Double
        var isHighRisk: Bool
        var provenance: Provenance?

        init(entry: JournalEntry) {
            id = entry.id
            timestamp = entry.timestamp
            rawTranscript = entry.rawTranscript
            cleanedTranscript = entry.cleanedTranscript
            sentimentScore = entry.sentimentScore
            thematicTags = entry.thematicTags
            audioDurationSeconds = entry.audioDurationSeconds
            isHighRisk = entry.isHighRisk
            provenance = nil
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            timestamp = try container.decode(Date.self, forKey: .timestamp)
            rawTranscript = try container.decode(String.self, forKey: .rawTranscript)
            cleanedTranscript = try container.decode(String.self, forKey: .cleanedTranscript)
            sentimentScore = try container.decode(Double.self, forKey: .sentimentScore)
            thematicTags = try container.decode([String].self, forKey: .thematicTags)
            audioDurationSeconds = try container.decode(Double.self, forKey: .audioDurationSeconds)
            isHighRisk = try container.decode(Bool.self, forKey: .isHighRisk)
            provenance = try container.decodeIfPresent(Provenance.self, forKey: .provenance)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(id, forKey: .id)
            try container.encode(timestamp, forKey: .timestamp)
            try container.encode(rawTranscript, forKey: .rawTranscript)
            try container.encode(cleanedTranscript, forKey: .cleanedTranscript)
            try container.encode(sentimentScore, forKey: .sentimentScore)
            try container.encode(thematicTags, forKey: .thematicTags)
            try container.encode(audioDurationSeconds, forKey: .audioDurationSeconds)
            try container.encode(isHighRisk, forKey: .isHighRisk)
            try container.encodeIfPresent(provenance, forKey: .provenance)
        }

        enum CodingKeys: String, CodingKey {
            case id
            case timestamp
            case rawTranscript
            case cleanedTranscript
            case sentimentScore
            case thematicTags
            case audioDurationSeconds
            case isHighRisk
            case provenance
        }
    }

    /// Extra optional provenance object. Encoded only when non-nil; never rewrites
    /// id / timestamp / transcript / sentiment / tags / duration / risk keys.
    struct Provenance: Codable, Equatable {
        var ollamaModel: String?
        var promptVersion: String?
        var speechEngine: String?
        var transcriptionMilliseconds: Int?
        var analysisMilliseconds: Int?
        var cleanupFellBack: Bool?
    }
}
