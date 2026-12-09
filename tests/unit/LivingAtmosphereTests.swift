import SwiftUI
import XCTest
@testable import StateOfMind

final class LivingAtmosphereTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func testHourMapsToDayPhase() {
        XCTAssertEqual(atmosphere(hour: 6, sentiment: nil).phase, .dawn)
        XCTAssertEqual(atmosphere(hour: 12, sentiment: nil).phase, .day)
        XCTAssertEqual(atmosphere(hour: 18, sentiment: nil).phase, .dusk)
        XCTAssertEqual(atmosphere(hour: 23, sentiment: nil).phase, .night)
    }

    func testPhaseHourRanges() {
        XCTAssertEqual(atmosphere(hour: 5, sentiment: nil).phase, .dawn)
        XCTAssertEqual(atmosphere(hour: 7, sentiment: nil).phase, .dawn)
        XCTAssertEqual(atmosphere(hour: 8, sentiment: nil).phase, .day)
        XCTAssertEqual(atmosphere(hour: 16, sentiment: nil).phase, .day)
        XCTAssertEqual(atmosphere(hour: 17, sentiment: nil).phase, .dusk)
        XCTAssertEqual(atmosphere(hour: 20, sentiment: nil).phase, .dusk)
        XCTAssertEqual(atmosphere(hour: 21, sentiment: nil).phase, .night)
        XCTAssertEqual(atmosphere(hour: 4, sentiment: nil).phase, .night)
    }

    func testSentimentMapsToMood() {
        XCTAssertEqual(atmosphere(hour: 12, sentiment: nil).mood, .empty)
        XCTAssertEqual(atmosphere(hour: 12, sentiment: 0).mood, .steady)
        XCTAssertEqual(atmosphere(hour: 12, sentiment: 0.25).mood, .positive)
        XCTAssertEqual(atmosphere(hour: 12, sentiment: -0.25).mood, .heavy)
    }

    func testWashChannelsStayReadableForEachMoodAndNight() {
        let cases: [(hour: Int, sentiment: Double?, mood: LivingAtmosphere.Mood, phase: LivingAtmosphere.DayPhase)] = [
            (12, nil, .empty, .day),
            (12, 0, .steady, .day),
            (12, 0.25, .positive, .day),
            (12, -0.25, .heavy, .day),
            (23, nil, .empty, .night),
        ]
        for item in cases {
            let wash = atmosphere(hour: item.hour, sentiment: item.sentiment)
            XCTAssertEqual(wash.mood, item.mood)
            XCTAssertEqual(wash.phase, item.phase)
            assertReadable(wash.start, label: "\(item.mood) \(item.phase) start")
            assertReadable(wash.end, label: "\(item.mood) \(item.phase) end")
        }
    }

    func testNightWashIsDeeperThanDay() {
        let day = atmosphere(hour: 12, sentiment: nil)
        let night = atmosphere(hour: 23, sentiment: nil)
        XCTAssertLessThan(luminance(night.start), luminance(day.start))
        XCTAssertLessThan(luminance(night.end), luminance(day.end))
    }

    func testGlassCardKeepsDefaultCornerRadiusAndNilTint() {
        let modifier = GlassCardModifier()
        XCTAssertEqual(modifier.cornerRadius, 16)
        XCTAssertNil(modifier.tint)
        _ = EmptyView().glassCard()
        _ = EmptyView().glassCard(cornerRadius: 16, tint: nil)
    }

    private func atmosphere(hour: Int, sentiment: Double?) -> LivingAtmosphere {
        LivingAtmosphere.make(
            now: date(hour: hour),
            averageSentiment: sentiment,
            calendar: calendar)
    }

    private func date(hour: Int) -> Date {
        var components = DateComponents()
        components.year = 2026
        components.month = 6
        components.day = 15
        components.hour = hour
        components.minute = 0
        return calendar.date(from: components)!
    }

    private func assertReadable(
        _ rgb: LivingAtmosphere.RGB,
        label: String,
        file: StaticString = #filePath,
        line: UInt = #line)
    {
        for (name, value) in [("red", rgb.red), ("green", rgb.green), ("blue", rgb.blue)] {
            XCTAssertGreaterThanOrEqual(
                value,
                0.15,
                "\(label) \(name) \(value) below 0.15",
                file: file,
                line: line)
            XCTAssertLessThanOrEqual(
                value,
                0.85,
                "\(label) \(name) \(value) above 0.85",
                file: file,
                line: line)
        }
    }

    private func luminance(_ rgb: LivingAtmosphere.RGB) -> Double {
        rgb.red + rgb.green + rgb.blue
    }
}
