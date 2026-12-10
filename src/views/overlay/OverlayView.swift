import AVFoundation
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

    nonisolated deinit {}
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
    @Published private(set) var starterQuestionIndex = 0
    @Published private(set) var pendingAudioURL: URL?
    @Published private(set) var isPlayingPendingClip = false

    var onLatchStop: (() -> Void)?
    var onRetry: (() -> Void)?
    var onDiscard: (() -> Void)?

    private let clipPlayer = OverlayClipPlayer()

    var currentStarterQuestion: String {
        let questions = OverlayCopy.starterQuestions
        guard questions.indices.contains(starterQuestionIndex) else {
            return questions.first ?? ""
        }
        return questions[starterQuestionIndex]
    }

    var canPlayPendingClip: Bool {
        guard case .failed = phase else { return false }
        return pendingAudioURL != nil
    }

    var preferredSize: CGSize {
        let height: CGFloat
        if phase == .recording, isExpanded {
            height = Self.expandedHeight
        } else if showsRecovery || canPlayPendingClip {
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
        offersRecovery: Bool = false,
        pendingAudioURL: URL? = nil)
    {
        let previousURL = self.pendingAudioURL
        self.phase = phase
        self.amplitude = amplitude
        if phase != .recording {
            self.isLatched = false
            isExpanded = false
            starterQuestionIndex = 0
        } else if let isLatched {
            self.isLatched = isLatched
        }
        if case .failed = phase {
            showsRecovery = offersRecovery
            self.pendingAudioURL = pendingAudioURL
            if previousURL != pendingAudioURL {
                stopPlayback()
            }
        } else {
            showsRecovery = false
            self.pendingAudioURL = nil
            stopPlayback()
        }
    }

    func toggleExpanded() {
        guard phase == .recording else { return }
        isExpanded.toggle()
    }

    /// Cycles the visible starter question. Does not change phase or stop the take.
    func showNextStarterQuestion() {
        guard phase == .recording, isExpanded else { return }
        let count = OverlayCopy.starterQuestions.count
        guard count > 0 else { return }
        starterQuestionIndex = (starterQuestionIndex + 1) % count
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

    /// Plays the pending clip in place. Does not retry, discard, or change phase.
    func playPendingClip() {
        guard canPlayPendingClip, let url = pendingAudioURL else { return }
        clipPlayer.onFinish = { [weak self] in
            self?.isPlayingPendingClip = false
        }
        isPlayingPendingClip = clipPlayer.play(url: url)
    }

    func stopPlayback() {
        clipPlayer.stop()
        isPlayingPendingClip = false
    }

    nonisolated deinit {}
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
                FailedTakeIsland(
                    message: message,
                    showsRecovery: state.showsRecovery,
                    canPlayPendingClip: state.canPlayPendingClip,
                    isPlayingPendingClip: state.isPlayingPendingClip,
                    onRetry: { state.retry() },
                    onDiscard: { state.discard() },
                    onPlay: { state.playPendingClip() },
                    onStopPlayback: { state.stopPlayback() })
            case .hidden:
                EmptyView()
            }
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 20)
        .padding(.vertical, state.phase == .recording && state.isExpanded ? 14 : 0)
        .frame(width: OverlayViewState.islandWidth, height: islandHeight)
        .modifier(OverlayPhaseChrome(phase: state.phase))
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
                HStack(alignment: .center, spacing: 8) {
                    Text(state.currentStarterQuestion)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .allowsHitTesting(false)

                    Button(action: state.showNextStarterQuestion) {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Next starter question")
                    .accessibilityIdentifier("som-overlay-next")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .transition(reduceMotion ? .identity : .opacity)
            }
        }
    }
}

/// Failed take. The wash matches Settings (time of day, no mood). Glass stays on the buttons.
private struct FailedTakeIsland: View {
    let message: String
    let showsRecovery: Bool
    let canPlayPendingClip: Bool
    let isPlayingPendingClip: Bool
    let onRetry: () -> Void
    let onDiscard: () -> Void
    let onPlay: () -> Void
    let onStopPlayback: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.body)
                    .foregroundStyle(Color.accent)
                    .accessibilityHidden(true)
                Text(message)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .allowsHitTesting(false)

            if showsRecovery || canPlayPendingClip {
                recoveryActions
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var recoveryActions: some View {
        if #available(macOS 26.0, *), !reduceTransparency {
            GlassEffectContainer(spacing: 8) {
                recoveryButtons
            }
        } else {
            recoveryButtons
        }
    }

    private var recoveryButtons: some View {
        HStack(spacing: 8) {
            if showsRecovery {
                recoveryButton("Retry", prominent: true, identifier: "som-overlay-retry", action: onRetry)
                recoveryButton("Discard", prominent: false, identifier: "som-overlay-discard", action: onDiscard)
            }
            if canPlayPendingClip {
                if isPlayingPendingClip {
                    recoveryButton(
                        "Stop",
                        prominent: false,
                        identifier: "som-overlay-stop-playback",
                        action: onStopPlayback)
                        .accessibilityLabel("Stop playback")
                } else {
                    recoveryButton("Play", prominent: false, identifier: "som-overlay-play", action: onPlay)
                        .accessibilityLabel("Play clip")
                }
            }
        }
    }

    private func recoveryButton(
        _ title: String,
        prominent: Bool,
        identifier: String,
        action: @escaping () -> Void) -> some View
    {
        Button(action: action) {
            Text(title)
                .frame(maxWidth: .infinity, minHeight: 28)
                .contentShape(Rectangle())
        }
        .modifier(OverlayRecoveryButtonStyle(prominent: prominent))
        .accessibilityIdentifier(identifier)
    }
}

private struct OverlayRecoveryButtonStyle: ViewModifier {
    var prominent: Bool

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *), !reduceTransparency {
            if prominent {
                content.buttonStyle(.glassProminent)
            } else {
                content.buttonStyle(.glass)
            }
        } else if prominent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

private struct OverlayPhaseChrome: ViewModifier {
    let phase: OverlayPhase

    func body(content: Content) -> some View {
        if case .failed = phase {
            content.modifier(FailedOverlayChrome())
        } else {
            content.modifier(OverlayCapsuleBackground())
        }
    }
}

/// Living wash clipped to the island. Buttons own Liquid Glass.
private struct FailedOverlayChrome: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        content
            .background {
                LivingBackground(
                    atmosphere: LivingAtmosphere.make(now: .now, averageSentiment: nil))
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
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

/// Plays a pending take's audio file without touching retry, discard, or overlay phase.
private final class OverlayClipPlayer: NSObject, AVAudioPlayerDelegate {
    // Last reference is exclusive in deinit. Avoids the MainActor deinit back-deploy thunk.
    private nonisolated(unsafe) var player: AVAudioPlayer?
    var onFinish: (() -> Void)?

    @discardableResult
    func play(url: URL) -> Bool {
        stop()
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.delegate = self
            guard player.prepareToPlay(), player.play() else { return false }
            self.player = player
            return true
        } catch {
            return false
        }
    }

    func stop() {
        player?.delegate = nil
        player?.stop()
        player = nil
    }

    nonisolated deinit {
        player?.delegate = nil
        player?.stop()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully _: Bool) {
        self.player = nil
        let finish = onFinish
        DispatchQueue.main.async {
            finish?()
        }
    }
}
