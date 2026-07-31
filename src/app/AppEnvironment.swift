import Combine
import Foundation
import SwiftData

@MainActor
final class AppEnvironment: ObservableObject {
    let recorder: AudioRecorder
    let overlayController: OverlayController
    let menubarViewModel: MenubarViewModel
    let prefs: AppPreferences

    @Published private(set) var isDictating = false
    @Published private(set) var lastErrorMessage: String? = nil

    private let hotkeyMonitor: HotkeyMonitor
    private let overlayPanel: FloatingOverlayPanel
    private var pipeline: JournalPipeline
    /// Non-nil when the pipeline should be rebuilt on each recording cycle using live prefs.
    private let liveStore: JournalStore?
    private let liveTranscription: (any TranscriptionServing)?
    private var cancellables = Set<AnyCancellable>()
    private var recordingTask: Task<Bool, Never>?
    private var releaseInProgress = false
    private var interactionID = UUID()

    // MARK: - Convenience inits

    convenience init() {
        self.init(prefs: AppPreferences())
    }

    convenience init(prefs: AppPreferences) {
        let container: ModelContainer
        do {
            container = try ModelContainerFactory.makeShared()
        } catch {
            NSLog("Persistent journal store unavailable; using in-memory store: %@", String(describing: error))
            guard let fallback = try? ModelContainerFactory.makeInMemory() else {
                preconditionFailure("Unable to create a journal store")
            }
            container = fallback
        }

        let store = JournalStore(container: container)
        let transcription = TranscriptionRouter()
        let initialOllama = OllamaClient(
            model: prefs.resolvedOllamaModel,
            endpoint: Self.ollamaEndpoint(from: prefs))
        let initialPipeline = JournalPipeline(
            transcription: transcription,
            ollama: initialOllama,
            store: store)
        self.init(
            recorder: AudioRecorder(),
            hotkeyMonitor: HotkeyMonitor(),
            overlayController: OverlayController(),
            overlayPanel: FloatingOverlayPanel(),
            pipeline: initialPipeline,
            menubarViewModel: MenubarViewModel(store: store),
            prefs: prefs,
            liveStore: store,
            liveTranscription: transcription)
    }

    // MARK: - Designated init (tests pass pipeline directly; liveStore/liveTranscription remain nil)

    init(
        recorder: AudioRecorder,
        hotkeyMonitor: HotkeyMonitor,
        overlayController: OverlayController,
        overlayPanel: FloatingOverlayPanel,
        pipeline: JournalPipeline,
        menubarViewModel: MenubarViewModel,
        prefs: AppPreferences? = nil,
        liveStore: JournalStore? = nil,
        liveTranscription: (any TranscriptionServing)? = nil)
    {
        self.recorder = recorder
        self.hotkeyMonitor = hotkeyMonitor
        self.overlayController = overlayController
        self.overlayPanel = overlayPanel
        self.pipeline = pipeline
        self.menubarViewModel = menubarViewModel
        self.prefs = prefs ?? AppPreferences()
        self.liveStore = liveStore
        self.liveTranscription = liveTranscription

        hotkeyMonitor.onPress = { [weak self] in
            self?.handlePress()
        }
        hotkeyMonitor.onRelease = { [weak self] in
            self?.handleRelease()
        }

        Publishers.CombineLatest(overlayController.$phase, recorder.$normalizedAmplitude)
            .sink { [weak overlayPanel] phase, amplitude in
                overlayPanel?.show(phase: phase, amplitude: amplitude)
            }
            .store(in: &cancellables)
    }

    // MARK: - Lifecycle

    func start() {
        hotkeyMonitor.start()
    }

    func stop() {
        hotkeyMonitor.stop()
        recordingTask?.cancel()
        recordingTask = nil
        releaseInProgress = false
        isDictating = false
        overlayController.hide()
    }

    // MARK: - Hotkey handlers

    func handlePress() {
        guard recordingTask == nil else { return }

        interactionID = UUID()
        let currentInteractionID = interactionID
        isDictating = true
        lastErrorMessage = nil

        // Rebuild pipeline with current prefs on each recording cycle when live components exist.
        if let store = liveStore, let transcription = liveTranscription {
            let ollama = OllamaClient(
                model: prefs.resolvedOllamaModel,
                endpoint: Self.ollamaEndpoint(from: prefs))
            pipeline = JournalPipeline(transcription: transcription, ollama: ollama, store: store)
        }

        overlayController.enterRecording()
        recordingTask = Task { [weak self] in
            guard let self else { return false }
            do {
                try await recorder.start()
                return true
            } catch {
                if interactionID == currentInteractionID, !releaseInProgress {
                    let msg = "Microphone unavailable"
                    overlayController.enterFailed(msg)
                    lastErrorMessage = msg
                    recordingTask = nil
                    releaseInProgress = false
                    isDictating = false
                }
                return false
            }
        }
    }

    func handleRelease() {
        guard let recordingTask, !releaseInProgress else { return }
        let currentInteractionID = interactionID
        releaseInProgress = true
        overlayController.enterProcessing()

        Task { [weak self] in
            guard let self else { return }
            let didStartRecording = await recordingTask.value
            guard interactionID == currentInteractionID else { return }
            guard didStartRecording else {
                self.recordingTask = nil
                releaseInProgress = false
                isDictating = false
                overlayController.hide()
                return
            }

            do {
                let recording = try recorder.stop()
                _ = try await pipeline.process(
                    audioURL: recording.url,
                    durationSeconds: recording.durationSeconds)
                do {
                    try menubarViewModel.reload()
                } catch {
                    NSLog("Unable to reload menubar dashboard: %@", String(describing: error))
                }
                guard !Task.isCancelled, interactionID == currentInteractionID else { return }
                self.recordingTask = nil
                releaseInProgress = false
                isDictating = false
                overlayController.enterComplete()
            } catch {
                NSLog("Journal pipeline failed: %@", String(describing: error))
                let message = Self.errorMessage(for: error)
                overlayController.enterFailed(message)
                lastErrorMessage = message
                self.recordingTask = nil
                releaseInProgress = false
                isDictating = false
            }
        }
    }

    // MARK: - Private helpers

    private static func errorMessage(for error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet,
                 .timedOut, .cannotFindHost:
                return "Ollama unreachable"
            default:
                return "Ollama unreachable"
            }
        }
        if error is OllamaClientError {
            return "Ollama unreachable"
        }
        let description = String(describing: error).lowercased()
        if description.contains("transcri") || description.contains("speech") || description.contains("whisper") {
            return "Transcription failed"
        }
        if description.contains("record") || description.contains("audio") {
            return "Recording failed"
        }
        return "Something went wrong"
    }

    private static func ollamaEndpoint(from prefs: AppPreferences) -> URL {
        let base = prefs.resolvedOllamaURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return URL(string: base + "/api/generate") ?? OllamaClient.defaultEndpoint
    }
}
