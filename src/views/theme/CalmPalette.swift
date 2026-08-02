import SwiftUI

enum CalmPalette {
    static let softPinkOpacity: Double = 0.22

    static var streakTint: Color {
        Color.calmTeal
    }
    static var wordsTint: Color {
        Color.calmBlue
    }
    static var softPink: Color {
        Color.calmPink.opacity(softPinkOpacity)
    }
    static var dotActive: Color {
        Color.calmBlue
    }
    static var dotInactive: Color {
        Color.calmBlue.opacity(0.35)
    }
}
