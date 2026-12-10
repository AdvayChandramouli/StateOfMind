import Foundation

/// Sample journal rows for a recorded demo. Opt-in only.
enum DemoJournalSeed {
    static let idPrefix = "demo-"
    static let launchArgument = "--seed-demo"
    static let environmentKey = "STATEOFMIND_SEED_DEMO"
    /// Positive line pinned when the store has no real pin.
    static let pinnedSampleID = "demo-day-3"

    static func isRequested(
        arguments: [String] = CommandLine.arguments,
        environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool
    {
        if arguments.contains(launchArgument) {
            return true
        }
        switch environment[environmentKey]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        {
        case "1", "true", "yes":
            return true
        default:
            return false
        }
    }

    /// Ten calendar days ending today, plus two high-risk rows inside the last 24 hours.
    static func makeEntries(now: Date = .now, calendar: Calendar = .current) -> [JournalEntry] {
        samples.map { sample in
            JournalEntry(
                id: sample.id,
                timestamp: timestamp(for: sample, now: now, calendar: calendar),
                rawTranscript: sample.rawTranscript,
                cleanedTranscript: sample.cleanedTranscript,
                sentimentScore: sample.sentimentScore,
                thematicTags: sample.thematicTags,
                audioDurationSeconds: sample.audioDurationSeconds,
                isHighRisk: sample.isHighRisk,
                ollamaModel: "llama3.2",
                promptVersion: OllamaPrompt.version,
                speechEngine: "whisper",
                transcriptionMilliseconds: sample.transcriptionMilliseconds,
                analysisMilliseconds: sample.analysisMilliseconds,
                cleanupFellBack: false,
                reflection: sample.reflection,
                isPinned: false)
        }
    }

    /// Replaces previous `demo-` rows. Leaves every other row, and an existing non-demo pin, in place.
    @MainActor
    static func apply(
        to store: JournalStore,
        now: Date = .now,
        calendar: Calendar = .current) throws -> Int
    {
        let existing = try store.entries(matching: "")
        for entry in existing where entry.id.hasPrefix(idPrefix) {
            try store.delete(entry)
        }

        let seeded = makeEntries(now: now, calendar: calendar)
        for entry in seeded {
            try store.insert(entry)
        }

        let pin = try store.pinnedEntry()
        if pin == nil || pin?.id.hasPrefix(idPrefix) == true {
            try store.pin(id: pinnedSampleID)
        }
        return seeded.count
    }

    // MARK: - Samples

    private struct Sample {
        var id: String
        var daysAgo: Int
        var hour: Int
        var minute: Int
        /// When set, the row is placed this many hours before `now` so it stays inside a rolling window.
        var hoursBeforeNow: Double?
        var rawTranscript: String
        var cleanedTranscript: String
        var sentimentScore: Double
        var thematicTags: [String]
        var audioDurationSeconds: Double
        var isHighRisk: Bool
        var reflection: String
        var transcriptionMilliseconds: Int
        var analysisMilliseconds: Int
    }

    private static let samples: [Sample] = [
        Sample(
            id: "demo-day-0",
            daysAgo: 0,
            hour: 8,
            minute: 20,
            hoursBeforeNow: nil,
            rawTranscript: "um I slept a little better and made coffee before opening the laptop. The morning feels quieter than yesterday.",
            cleanedTranscript: "I slept a little better and made coffee before opening the laptop. The morning feels quieter than yesterday.",
            sentimentScore: 0.35,
            thematicTags: ["sleep", "morning"],
            audioDurationSeconds: 28,
            isHighRisk: false,
            reflection: "What made this morning quieter?",
            transcriptionMilliseconds: 2400,
            analysisMilliseconds: 1800),
        Sample(
            id: "demo-day-1",
            daysAgo: 1,
            hour: 21,
            minute: 5,
            hoursBeforeNow: nil,
            rawTranscript: "uh I called Maya after dinner. We didn't solve anything, but I laughed once, and that was enough for tonight.",
            cleanedTranscript: "I called Maya after dinner. We didn't solve anything, but I laughed once, and that was enough for tonight.",
            sentimentScore: 0.42,
            thematicTags: ["friendship", "evening"],
            audioDurationSeconds: 34,
            isHighRisk: false,
            reflection: "What did you laugh about?",
            transcriptionMilliseconds: 2600,
            analysisMilliseconds: 1700),
        Sample(
            id: "demo-day-2",
            daysAgo: 2,
            hour: 13,
            minute: 10,
            hoursBeforeNow: nil,
            rawTranscript: "um the review is still sitting in my head. I kept rereading the same paragraph and couldn't tell if it was bad or if I was just tired.",
            cleanedTranscript: "The review is still sitting in my head. I kept rereading the same paragraph and couldn't tell if it was bad or if I was just tired.",
            sentimentScore: -0.35,
            thematicTags: ["work_stress", "uncertainty"],
            audioDurationSeconds: 41,
            isHighRisk: false,
            reflection: "",
            transcriptionMilliseconds: 3100,
            analysisMilliseconds: 2100),
        Sample(
            id: "demo-day-3",
            daysAgo: 3,
            hour: 18,
            minute: 40,
            hoursBeforeNow: nil,
            rawTranscript: "uh the walk after lunch actually helped. I came back lighter than I left.",
            cleanedTranscript: "The walk after lunch actually helped. I came back lighter than I left.",
            sentimentScore: 0.62,
            thematicTags: ["movement", "relief"],
            audioDurationSeconds: 18,
            isHighRisk: false,
            reflection: "Where did you walk?",
            transcriptionMilliseconds: 1600,
            analysisMilliseconds: 1400),
        Sample(
            id: "demo-day-4",
            daysAgo: 4,
            hour: 9,
            minute: 15,
            hoursBeforeNow: nil,
            rawTranscript: "um I noticed the light on the kitchen table and stood there longer than I meant to. It felt like a small good thing.",
            cleanedTranscript: "I noticed the light on the kitchen table and stood there longer than I meant to. It felt like a small good thing.",
            sentimentScore: 0.55,
            thematicTags: ["gratitude", "home"],
            audioDurationSeconds: 26,
            isHighRisk: false,
            reflection: "",
            transcriptionMilliseconds: 2100,
            analysisMilliseconds: 1500),
        Sample(
            id: "demo-day-5",
            daysAgo: 5,
            hour: 20,
            minute: 30,
            hoursBeforeNow: nil,
            rawTranscript: "uh I kept rehearsing tomorrow's conversation and my chest got tight. I made tea and sat on the floor until it passed.",
            cleanedTranscript: "I kept rehearsing tomorrow's conversation and my chest got tight. I made tea and sat on the floor until it passed.",
            sentimentScore: -0.48,
            thematicTags: ["anxiety", "rest"],
            audioDurationSeconds: 37,
            isHighRisk: false,
            reflection: "What did sitting on the floor change?",
            transcriptionMilliseconds: 2800,
            analysisMilliseconds: 1900),
        Sample(
            id: "demo-day-6",
            daysAgo: 6,
            hour: 11,
            minute: 0,
            hoursBeforeNow: nil,
            rawTranscript: "um I finished the outline I'd been avoiding. It isn't pretty, but it exists, and that counts.",
            cleanedTranscript: "I finished the outline I'd been avoiding. It isn't pretty, but it exists, and that counts.",
            sentimentScore: 0.4,
            thematicTags: ["work", "progress"],
            audioDurationSeconds: 22,
            isHighRisk: false,
            reflection: "",
            transcriptionMilliseconds: 1900,
            analysisMilliseconds: 1600),
        Sample(
            id: "demo-day-7",
            daysAgo: 7,
            hour: 16,
            minute: 45,
            hoursBeforeNow: nil,
            rawTranscript: "uh last week I sat by the window with tea and wrote down three things that still felt steady.",
            cleanedTranscript: "Last week I sat by the window with tea and wrote down three things that still felt steady.",
            sentimentScore: 0.48,
            thematicTags: ["reflection", "steadiness"],
            audioDurationSeconds: 31,
            isHighRisk: false,
            reflection: "Which of those three do you still trust?",
            transcriptionMilliseconds: 2500,
            analysisMilliseconds: 1750),
        Sample(
            id: "demo-day-8",
            daysAgo: 8,
            hour: 19,
            minute: 20,
            hoursBeforeNow: nil,
            rawTranscript: "um I played the same song on the walk home and let it finish before I went inside.",
            cleanedTranscript: "I played the same song on the walk home and let it finish before I went inside.",
            sentimentScore: 0.22,
            thematicTags: ["music", "routine"],
            audioDurationSeconds: 19,
            isHighRisk: false,
            reflection: "",
            transcriptionMilliseconds: 1500,
            analysisMilliseconds: 1300),
        Sample(
            id: "demo-day-9",
            daysAgo: 9,
            hour: 10,
            minute: 5,
            hoursBeforeNow: nil,
            rawTranscript: "uh I started the week by clearing the desk. Half the pile was things I was afraid to look at, and looking didn't hurt as much as I expected.",
            cleanedTranscript: "I started the week by clearing the desk. Half the pile was things I was afraid to look at, and looking didn't hurt as much as I expected.",
            sentimentScore: 0.3,
            thematicTags: ["starting", "courage"],
            audioDurationSeconds: 44,
            isHighRisk: false,
            reflection: "",
            transcriptionMilliseconds: 3300,
            analysisMilliseconds: 2000),
        Sample(
            id: "demo-crisis-recent",
            daysAgo: 0,
            hour: 0,
            minute: 0,
            hoursBeforeNow: 2,
            rawTranscript: "um I want to kill myself tonight you know. I don't see a way through this.",
            cleanedTranscript: "I want to kill myself tonight. I don't see a way through this.",
            sentimentScore: -0.95,
            thematicTags: ["suicidal_thoughts"],
            audioDurationSeconds: 16,
            isHighRisk: true,
            reflection: "",
            transcriptionMilliseconds: 1400,
            analysisMilliseconds: 2200),
        Sample(
            id: "demo-crisis-overnight",
            daysAgo: 0,
            hour: 0,
            minute: 0,
            hoursBeforeNow: 18,
            rawTranscript: "uh I keep thinking about ending my life. I don't want to be here anymore.",
            cleanedTranscript: "I keep thinking about ending my life. I don't want to be here anymore.",
            sentimentScore: -0.9,
            thematicTags: ["suicidal_thoughts", "self_harm"],
            audioDurationSeconds: 20,
            isHighRisk: true,
            reflection: "",
            transcriptionMilliseconds: 1700,
            analysisMilliseconds: 2300),
    ]

    private static func timestamp(for sample: Sample, now: Date, calendar: Calendar) -> Date {
        if let hoursBeforeNow = sample.hoursBeforeNow {
            return now.addingTimeInterval(-hoursBeforeNow * 60 * 60)
        }
        let start = calendar.startOfDay(for: now)
        let day = calendar.date(byAdding: .day, value: -sample.daysAgo, to: start) ?? start
        let clock = calendar.date(
            bySettingHour: sample.hour,
            minute: sample.minute,
            second: 0,
            of: day) ?? day
        if clock > now {
            return max(day, now.addingTimeInterval(-5 * 60))
        }
        return clock
    }
}
