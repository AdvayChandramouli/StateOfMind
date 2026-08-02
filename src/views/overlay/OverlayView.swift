import Combine
import SwiftUI

enum OverlayPhase: Equatable {
    case hidden
    case recording
    case processing
    case complete
    case failed(String)
}

@MainActor
final class OverlayController: ObservableObject {
    typealias Scheduler = @MainActor (_ delay: TimeInterval, _ action: @escaping () -> Void) -> Void

    @Published private(set) var phase: OverlayPhase = .hidden

    private let schedule: Scheduler
    private var transitionID = UUID()

    convenience init() {
        self.init(schedule: Self.defaultSchedule)
    }

    init(schedule: @escaping Scheduler) {
        self.schedule = schedule
    }

    func enterRecording() {
        setPhase(.recording)
    }

    func enterProcessing() {
        setPhase(.processing)
    }

    func enterComplete() {
        setPhase(.complete)
        let expectedTransitionID = transitionID
        schedule(1.5) { [weak self] in
            guard let self, self.transitionID == expectedTransitionID else { return }
            self.hide()
        }
    }

    func enterFailed(_ message: String) {
        setPhase(.failed(message))
        let expectedTransitionID = transitionID
        schedule(3.0) { [weak self] in
            guard let self, self.transitionID == expectedTransitionID else { return }
            self.hide()
        }
    }

    func hide() {
        setPhase(.hidden)
    }

    private func setPhase(_ phase: OverlayPhase) {
        transitionID = UUID()
        self.phase = phase
    }

    private static func defaultSchedule(delay: TimeInterval, action: @escaping () -> Void) {
        // Wrap so DispatchQueue's @Sendable execute requirement isn't forced onto callers.
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            action()
        }
    }
}

@MainActor
final class OverlayViewState: ObservableObject {
    @Published private(set) var phase: OverlayPhase = .hidden
    @Published private(set) var amplitude: Double = 0

    func update(phase: OverlayPhase, amplitude: Double) {
        self.phase = phase
        self.amplitude = amplitude
    }
}

struct OverlayView: View {
    @ObservedObject var state: OverlayViewState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch state.phase {
            case .recording:
                HStack(spacing: 14) {
                    Circle()
                        .fill(.red)
                        .frame(width: 9, height: 9)
                    WaveformView(amplitude: state.amplitude, reduceMotion: reduceMotion)
                    Text("Recording")
                        .font(.callout.weight(.medium))
                }
            case .processing:
                HStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Refining thought...")
                        .font(.callout.weight(.medium))
                }
            case .complete:
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("Thought saved")
                        .font(.callout.weight(.medium))
                }
            case let .failed(message):
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                    Text(message)
                        .font(.callout.weight(.medium))
                }
            case .hidden:
                EmptyView()
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 20)
        .frame(width: 300, height: 72)
        .modifier(OverlayCapsuleBackground())
        .shadow(color: .black.opacity(0.2), radius: 20, y: 10)
    }
}

private struct OverlayCapsuleBackground: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        if reduceTransparency {
            content.background(.background, in: shape)
        } else if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.primary.opacity(0.12), lineWidth: 0.5))
        }
    }
}

private struct WaveformView: View {
    let amplitude: Double
    let reduceMotion: Bool
    private let multipliers: [Double] = [0.35, 0.65, 1, 0.75, 0.45, 0.85, 0.55]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(multipliers.enumerated()), id: \.offset) { _, multiplier in
                Capsule()
                    .fill(.red)
                    .frame(width: 3, height: max(5, 28 * max(0.12, amplitude) * multiplier))
            }
        }
        .frame(width: 42, height: 32)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: amplitude)
    }
}
