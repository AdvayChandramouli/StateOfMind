import Combine
import SwiftUI

enum OverlayPhase: Equatable {
    case hidden
    case recording
    case processing
    case complete
    case failed(String)
}

enum OverlayCopy {
    static func recordingCaption(latched: Bool) -> String {
        latched ? "Recording · tap fn to stop" : "Recording"
    }

    static let starterQuestions = [
        "What's something on your mind?",
        "What felt heavy today?",
        "What are you grateful for?",
    ]
}

@MainActor
final class OverlayController: ObservableObject {
    typealias Scheduler = @MainActor (_ delay: TimeInterval, _ action: @escaping () -> Void) -> Void

    @Published private(set) var phase: OverlayPhase = .hidden
    @Published private(set) var isLatched = false
    /// True when a failed take can be retried or discarded. Those failures stay up until the user acts.
    @Published private(set) var offersRecovery = false

    private let schedule: Scheduler
    private var transitionID = UUID()

    convenience init() {
        self.init(schedule: Self.defaultSchedule)
    }

    init(schedule: @escaping Scheduler) {
        self.schedule = schedule
    }

    func enterRecording(latched: Bool = false) {
        isLatched = latched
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

    func enterFailed(_ message: String, offersRecovery: Bool = false) {
        self.offersRecovery = offersRecovery
        setPhase(.failed(message))
        guard !offersRecovery else { return }
        let expectedTransitionID = transitionID
        schedule(3.0) { [weak self] in
            guard let self, self.transitionID == expectedTransitionID else { return }
            self.hide()
        }
    }

    func hide() {
        offersRecovery = false
        setPhase(.hidden)
    }

    private func setPhase(_ phase: OverlayPhase) {
        transitionID = UUID()
        if phase != .recording {
            isLatched = false
        }
        if case .failed = phase {
            // `enterFailed` set `offersRecovery` before this call.
        } else {
            offersRecovery = false
        }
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
    static let islandWidth: CGFloat = 300
    static let collapsedHeight: CGFloat = 72
    static let expandedHeight: CGFloat = 168
    static let recoveryHeight: CGFloat = 120

    @Published private(set) var phase: OverlayPhase = .hidden
    @Published private(set) var amplitude: Double = 0
    @Published private(set) var isLatched = false
    @Published private(set) var isExpanded = false
    @Published private(set) var showsRecovery = false

    var onLatchStop: (() -> Void)?
    var onRetry: (() -> Void)?
    var onDiscard: (() -> Void)?

    var preferredSize: CGSize {
        let height: CGFloat
        if phase == .recording, isExpanded {
            height = Self.expandedHeight
        } else if showsRecovery {
            height = Self.recoveryHeight
        } else {
            height = Self.collapsedHeight
        }
        return CGSize(width: Self.islandWidth, height: height)
    }

    func update(
        phase: OverlayPhase,
        amplitude: Double,
        isLatched: Bool? = nil,
        offersRecovery: Bool = false)
    {
        self.phase = phase
        self.amplitude = amplitude
        if phase != .recording {
            self.isLatched = false
            isExpanded = false
        } else if let isLatched {
            self.isLatched = isLatched
        }
        if case .failed = phase {
            showsRecovery = offersRecovery
        } else {
            showsRecovery = false
        }
    }

    func toggleExpanded() {
        guard phase == .recording else { return }
        isExpanded.toggle()
    }

    func requestLatchStop() {
        onLatchStop?()
    }

    func retry() {
        onRetry?()
    }

    func discard() {
        onDiscard?()
    }
}

struct OverlayView: View {
    @ObservedObject var state: OverlayViewState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch state.phase {
            case .recording:
                recordingIsland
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
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(.secondary)
                        Text(message)
                            .font(.callout.weight(.medium))
                            .lineLimit(2)
                    }
                    .allowsHitTesting(false)

                    if state.showsRecovery {
                        HStack(spacing: 8) {
                            Button("Retry", action: state.retry)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .accessibilityIdentifier("som-overlay-retry")
                            Button("Discard", action: state.discard)
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .accessibilityIdentifier("som-overlay-discard")
                        }
                    }
                }
            case .hidden:
                EmptyView()
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 20)
        .padding(.vertical, state.phase == .recording && state.isExpanded ? 14 : 0)
        .frame(width: OverlayViewState.islandWidth, height: islandHeight)
        .modifier(OverlayCapsuleBackground())
        .shadow(color: .black.opacity(0.2), radius: 20, y: 10)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: state.isExpanded)
    }

    private var islandHeight: CGFloat {
        state.preferredSize.height
    }

    private var recordingIsland: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                HStack(spacing: 14) {
                    Circle()
                        .fill(.red)
                        .frame(width: 9, height: 9)
                    WaveformView(amplitude: state.amplitude, reduceMotion: reduceMotion)
                    Text(OverlayCopy.recordingCaption(latched: state.isLatched))
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .allowsHitTesting(false)

                Spacer(minLength: 4)

                if state.isLatched {
                    Button(action: state.requestLatchStop) {
                        Image(systemName: "stop.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Stop recording")
                    .accessibilityIdentifier("som-overlay-stop")
                }

                Button(action: state.toggleExpanded) {
                    Image(systemName: state.isExpanded ? "chevron.down" : "chevron.up")
                        .font(.caption.weight(.semibold))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(state.isExpanded ? "Hide starter questions" : "Show starter questions")
                .accessibilityIdentifier("som-overlay-expand")
            }

            if state.isExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(OverlayCopy.starterQuestions, id: \.self) { question in
                        Text(question)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .allowsHitTesting(false)
                .transition(reduceMotion ? .identity : .opacity)
            }
        }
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
