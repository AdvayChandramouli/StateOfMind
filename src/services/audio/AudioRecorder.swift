import AVFoundation
import Combine
import Foundation

enum AudioRecorderState: Equatable {
    case idle
    case recording
    case stopped
}

enum AudioRecorderError: Error, Equatable {
    case notRecording
    case alreadyRecording
    case permissionDenied
    case setupFailed
}

protocol AudioRecorderControlling: AnyObject {
    var onAmplitude: ((Double) -> Void)? { get set }
    func beginRecording(to url: URL) throws
    func endRecording() throws
}

@MainActor
final class AudioRecorder: ObservableObject {
    @Published private(set) var state: AudioRecorderState = .idle
    @Published private(set) var normalizedAmplitude: Double = 0

    private let controller: AudioRecorderControlling
    private let fileManager: FileManager
    private let uuidGenerator: () -> UUID
    private let ensureMicrophonePermission: () async throws -> Void
    private var outputURL: URL?
    private var recordingStartTime: Date?

    init(
        controller: AudioRecorderControlling? = nil,
        fileManager: FileManager = .default,
        uuidGenerator: @escaping () -> UUID = UUID.init,
        ensureMicrophonePermission: (() async throws -> Void)? = nil)
    {
        self.controller = controller ?? AVAudioEngineRecorder()
        self.fileManager = fileManager
        self.uuidGenerator = uuidGenerator
        self.ensureMicrophonePermission = ensureMicrophonePermission ?? { try await Self.ensureMicrophonePermission() }
        self.controller.onAmplitude = { [weak self] amplitude in
            Task { @MainActor in
                self?.normalizedAmplitude = min(1, max(0, amplitude))
            }
        }
    }

    func start() async throws {
        guard state != .recording else {
            throw AudioRecorderError.alreadyRecording
        }

        try await ensureMicrophonePermission()

        let url = makeOutputURL()
        try controller.beginRecording(to: url)

        outputURL = url
        recordingStartTime = Date()
        normalizedAmplitude = 0
        state = .recording
    }

    func stop() throws -> (url: URL, durationSeconds: TimeInterval) {
        guard state == .recording, let url = outputURL, let startTime = recordingStartTime else {
            throw AudioRecorderError.notRecording
        }

        try controller.endRecording()

        let duration = Date().timeIntervalSince(startTime)
        normalizedAmplitude = 0
        state = .stopped

        return (url: url, durationSeconds: duration)
    }

    private func makeOutputURL() -> URL {
        fileManager.temporaryDirectory
            .appendingPathComponent("stateofmind-\(uuidGenerator().uuidString).caf")
    }

    private static func ensureMicrophonePermission() async throws {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            guard granted else {
                throw AudioRecorderError.permissionDenied
            }
        case .denied, .restricted:
            throw AudioRecorderError.permissionDenied
        @unknown default:
            throw AudioRecorderError.permissionDenied
        }
    }

    nonisolated deinit {}
}

final class AVAudioEngineRecorder: AudioRecorderControlling {
    var onAmplitude: ((Double) -> Void)?

    private let engine = AVAudioEngine()
    private var audioFile: AVAudioFile?

    func beginRecording(to url: URL) throws {
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)

        audioFile = try AVAudioFile(forWriting: url, settings: format.settings)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self, let audioFile = self.audioFile else { return }
            try? audioFile.write(from: buffer)
            let amplitude = Self.normalizedAmplitude(from: buffer)
            self.onAmplitude?(amplitude)
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            audioFile = nil
            throw AudioRecorderError.setupFailed
        }
    }

    func endRecording() throws {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        audioFile = nil
    }

    static func normalizedAmplitude(from buffer: AVAudioPCMBuffer) -> Double {
        guard let channelData = buffer.floatChannelData else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }

        var sum: Float = 0
        let samples = channelData[0]
        for index in 0 ..< frameLength {
            let sample = samples[index]
            sum += sample * sample
        }

        let rms = sqrt(sum / Float(frameLength))
        return min(1, max(0, Double(rms) * 8))
    }

    nonisolated deinit {}
}
