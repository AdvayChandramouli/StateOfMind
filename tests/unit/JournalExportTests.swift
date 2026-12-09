import XCTest
@testable import StateOfMind

@MainActor
final class JournalExportTests: XCTestCase {
    private let storedJSONKeys: Set<String> = [
        "id",
        "timestamp",
        "rawTranscript",
        "cleanedTranscript",
        "sentimentScore",
        "thematicTags",
        "audioDurationSeconds",
        "isHighRisk",
    ]

    func testJSONRoundTripsStoredFieldsForMultiDayFixture() throws {
        let entries = makeMultiDayFixture()
        let data = JournalExport.json(entries: Array(entries.reversed()))

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode([JournalExport.Record].self, from: data)
        XCTAssertEqual(decoded.count, 3)

        let expected = entries.sorted { $0.timestamp < $1.timestamp }
        for (record, entry) in zip(decoded, expected) {
            XCTAssertEqual(record.id, entry.id)
            XCTAssertEqual(record.timestamp, entry.timestamp)
            XCTAssertEqual(record.rawTranscript, entry.rawTranscript)
            XCTAssertEqual(record.cleanedTranscript, entry.cleanedTranscript)
            XCTAssertEqual(record.sentimentScore, entry.sentimentScore, accuracy: 0.0001)
            XCTAssertEqual(record.thematicTags, entry.thematicTags)
            XCTAssertEqual(record.audioDurationSeconds, entry.audioDurationSeconds, accuracy: 0.0001)
            XCTAssertEqual(record.isHighRisk, entry.isHighRisk)
            XCTAssertNil(record.provenance)
        }

        let objects = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [[String: Any]])
        XCTAssertEqual(objects.count, 3)
        for object in objects {
            XCTAssertTrue(
                storedJSONKeys.isSubset(of: Set(object.keys)),
                "missing stored keys in \(object.keys.sorted())")
            XCTAssertFalse(object.keys.contains("provenance"))
        }

        let json = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(json.contains("T"), "ISO-8601 timestamps include a time designator")
        XCTAssertTrue(json.contains("Z") || json.contains("+"), "ISO-8601 timestamps are timezone-qualified")
    }

    func testJSONEmptyInputIsEmptyArray() throws {
        let data = JournalExport.json(entries: [])
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [Any])
        XCTAssertTrue(json.isEmpty)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertEqual(text, "[]")
    }

    func testMarkdownContainsCleanedTranscriptUnderDay() throws {
        let entries = makeMultiDayFixture()
        let markdown = JournalExport.markdown(entries: Array(entries.reversed()))
        let calendar = Calendar.current

        let day1 = dayHeading(entries[0].timestamp, calendar: calendar)
        let day2 = dayHeading(entries[2].timestamp, calendar: calendar)
        XCTAssertNotEqual(day1, day2)

        XCTAssertTrue(markdown.contains("# \(day1)"))
        XCTAssertTrue(markdown.contains("# \(day2)"))

        let day1Heading = try XCTUnwrap(markdown.range(of: "# \(day1)"))
        let day2Heading = try XCTUnwrap(markdown.range(of: "# \(day2)"))
        let walk = try XCTUnwrap(markdown.range(of: "The walk left me calm."))
        let dinner = try XCTUnwrap(markdown.range(of: "Dinner with friends felt grounding."))
        let morning = try XCTUnwrap(markdown.range(of: "Morning pages helped me start the day."))

        XCTAssertTrue(day1Heading.lowerBound < walk.lowerBound)
        XCTAssertTrue(walk.lowerBound < dinner.lowerBound)
        XCTAssertTrue(dinner.lowerBound < day2Heading.lowerBound)
        XCTAssertTrue(day2Heading.lowerBound < morning.lowerBound)

        let rawHeading = try XCTUnwrap(markdown.range(of: "### Raw transcript"))
        XCTAssertTrue(walk.lowerBound < rawHeading.lowerBound)
        XCTAssertTrue(markdown.contains("um yeah the walk was good"))
        XCTAssertTrue(markdown.contains("Tags: gratitude, nature"))
        XCTAssertTrue(markdown.contains("Duration:"))
        XCTAssertTrue(markdown.contains("Sentiment:"))
    }

    func testMarkdownEmptyInputIsEmptyDocument() {
        XCTAssertEqual(JournalExport.markdown(entries: []), "")
    }

    func testNeitherFormatContainsFilesystemPath() {
        let entries = makeMultiDayFixture()
        let json = String(data: JournalExport.json(entries: entries), encoding: .utf8) ?? ""
        let markdown = JournalExport.markdown(entries: entries)

        for sample in [json, markdown] {
            XCTAssertFalse(sample.contains("file://"))
            XCTAssertFalse(sample.contains("/Users/"))
            XCTAssertFalse(sample.contains("/tmp/"))
            XCTAssertFalse(sample.contains(".caf"))
            XCTAssertFalse(sample.contains("audioURL"))
            XCTAssertFalse(sample.contains("audioPath"))
        }
    }

    func testJSONSortsByTimestampAscending() throws {
        let entries = makeMultiDayFixture()
        let data = JournalExport.json(entries: [entries[2], entries[0], entries[1]])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode([JournalExport.Record].self, from: data)
        XCTAssertEqual(decoded.map(\.id), ["walk", "dinner", "morning"])
        XCTAssertTrue(decoded[0].timestamp < decoded[1].timestamp)
        XCTAssertTrue(decoded[1].timestamp < decoded[2].timestamp)
    }

    // MARK: - Fixture

    /// Three entries across two local calendar days, built with the current initializer.
    private func makeMultiDayFixture() -> [JournalEntry] {
        let calendar = Calendar.current
        let now = Date()
        let startToday = calendar.startOfDay(for: now)
        let startYesterday = calendar.date(byAdding: .day, value: -1, to: startToday)!

        let walkTime = calendar.date(byAdding: .hour, value: 9, to: startYesterday)!
        let dinnerTime = calendar.date(byAdding: .hour, value: 18, to: startYesterday)!
        let morningTime = calendar.date(byAdding: .hour, value: 8, to: startToday)!

        return [
            makeEntry(
                id: "walk",
                timestamp: walkTime,
                rawTranscript: "um yeah the walk was good",
                cleanedTranscript: "The walk left me calm.",
                sentimentScore: 0.5,
                thematicTags: ["gratitude", "nature"],
                audioDurationSeconds: 12.5,
                isHighRisk: false),
            makeEntry(
                id: "dinner",
                timestamp: dinnerTime,
                rawTranscript: "uh dinner with friends",
                cleanedTranscript: "Dinner with friends felt grounding.",
                sentimentScore: 0.25,
                thematicTags: ["connection"],
                audioDurationSeconds: 8,
                isHighRisk: false),
            makeEntry(
                id: "morning",
                timestamp: morningTime,
                rawTranscript: "um morning pages",
                cleanedTranscript: "Morning pages helped me start the day.",
                sentimentScore: -0.25,
                thematicTags: ["reflection"],
                audioDurationSeconds: 20,
                isHighRisk: true),
        ]
    }

    private func makeEntry(
        id: String,
        timestamp: Date,
        rawTranscript: String,
        cleanedTranscript: String,
        sentimentScore: Double,
        thematicTags: [String],
        audioDurationSeconds: Double,
        isHighRisk: Bool) -> JournalEntry
    {
        let truncated = Date(timeIntervalSince1970: timestamp.timeIntervalSince1970.rounded())
        return JournalEntry(
            id: id,
            timestamp: truncated,
            rawTranscript: rawTranscript,
            cleanedTranscript: cleanedTranscript,
            sentimentScore: sentimentScore,
            thematicTags: thematicTags,
            audioDurationSeconds: audioDurationSeconds,
            isHighRisk: isHighRisk)
    }

    private func dayHeading(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
