import SwiftUI

struct LivingBackground: View {
    var atmosphere: LivingAtmosphere

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private static let driftDuration: TimeInterval = 18

    var body: some View {
        fill
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private var fill: some View {
        if reduceTransparency {
            Rectangle()
                .fill(opaqueBlend)
        } else if reduceMotion {
            wash(drift: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: false)) { context in
                wash(drift: Self.drift(at: context.date))
            }
        }
    }

    private var opaqueBlend: Color {
        Color(
            red: (atmosphere.start.red + atmosphere.end.red) / 2,
            green: (atmosphere.start.green + atmosphere.end.green) / 2,
            blue: (atmosphere.start.blue + atmosphere.end.blue) / 2)
    }

    private func wash(drift: Double) -> some View {
        ZStack {
            Rectangle()
                .fill(.background)
            LinearGradient(
                colors: [atmosphere.start.color, atmosphere.end.color],
                startPoint: UnitPoint(x: 0.22 + 0.20 * drift, y: 0.06 + 0.12 * drift),
                endPoint: UnitPoint(x: 0.82 - 0.18 * drift, y: 0.94 - 0.10 * drift))
                .opacity(0.5)
        }
    }

    /// Ease in and out across `driftDuration` seconds, then reverse.
    private static func drift(at date: Date) -> Double {
        let tau = date.timeIntervalSinceReferenceDate / driftDuration * Double.pi
        return 0.5 - 0.5 * cos(tau)
    }
}

private extension LivingAtmosphere.RGB {
    var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}
