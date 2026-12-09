import Foundation

struct LivingAtmosphere: Equatable {
    enum DayPhase: Equatable {
        case dawn, day, dusk, night
    }

    enum Mood: Equatable {
        case empty, heavy, steady, positive
    }

    var phase: DayPhase
    var mood: Mood
    /// Two sRGB stops, each component in 0...1. Soft enough to sit under text.
    var start: RGB
    var end: RGB

    struct RGB: Equatable {
        var red: Double
        var green: Double
        var blue: Double
    }

    static func make(
        now: Date,
        averageSentiment: Double?,
        calendar: Calendar = .current) -> LivingAtmosphere
    {
        let phase = dayPhase(hour: calendar.component(.hour, from: now))
        let mood = mood(from: averageSentiment)
        let stops = washStops(phase: phase, mood: mood)
        return LivingAtmosphere(phase: phase, mood: mood, start: stops.start, end: stops.end)
    }

    private static func dayPhase(hour: Int) -> DayPhase {
        switch hour {
        case 5 ... 7:
            return .dawn
        case 8 ... 16:
            return .day
        case 17 ... 20:
            return .dusk
        default:
            return .night
        }
    }

    private static func mood(from averageSentiment: Double?) -> Mood {
        guard let averageSentiment else {
            return .empty
        }
        if averageSentiment >= 0.25 {
            return .positive
        }
        if averageSentiment <= -0.25 {
            return .heavy
        }
        return .steady
    }

    private static func washStops(phase: DayPhase, mood: Mood) -> (start: RGB, end: RGB) {
        let base = moodBase(mood)
        return (
            adjust(base.start, phase: phase),
            adjust(base.end, phase: phase))
    }

    /// Daytime stops in the CalmTeal / CalmPink / CalmBlue family, dimmed so labels stay readable.
    private static func moodBase(_ mood: Mood) -> (start: RGB, end: RGB) {
        switch mood {
        case .empty:
            return (
                RGB(red: 0.40, green: 0.58, blue: 0.57),
                RGB(red: 0.52, green: 0.70, blue: 0.68))
        case .steady:
            return (
                RGB(red: 0.42, green: 0.54, blue: 0.60),
                RGB(red: 0.54, green: 0.64, blue: 0.70))
        case .positive:
            return (
                RGB(red: 0.70, green: 0.50, blue: 0.56),
                RGB(red: 0.80, green: 0.60, blue: 0.66))
        case .heavy:
            return (
                RGB(red: 0.34, green: 0.48, blue: 0.62),
                RGB(red: 0.46, green: 0.58, blue: 0.72))
        }
    }

    private static func adjust(_ color: RGB, phase: DayPhase) -> RGB {
        let scale: Double
        let warm: Double
        switch phase {
        case .day:
            scale = 1.00
            warm = 0
        case .dawn:
            scale = 0.90
            warm = 0.04
        case .dusk:
            scale = 0.78
            warm = 0.05
        case .night:
            scale = 0.52
            warm = 0
        }
        return RGB(
            red: clampChannel(color.red * scale + warm),
            green: clampChannel(color.green * scale),
            blue: clampChannel(color.blue * scale - warm * 0.5))
    }

    private static func clampChannel(_ value: Double) -> Double {
        min(0.85, max(0.15, value))
    }
}
