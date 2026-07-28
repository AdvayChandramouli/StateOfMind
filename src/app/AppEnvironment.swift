import Combine
import Foundation
import SwiftData

@MainActor
final class AppEnvironment: ObservableObject {
    let recorder: AudioRecorder
    let overlayController: OverlayController
    let menubarViewModel: MenubarViewModel

    @Published private(set) var isDictating = false

    private let hotkeyMonitor: HotkeyMonitor
    private let overlayPanel: FloatingOverlayPanel
    private let pipeline: JournalPipeline
    private var cancellables = Set<AnyCancellable>()
    private var recordingTask: Task<Bool, Never>?
    private var releaseInProgress = false
    private var interactionID = UUID()

    convenience init() {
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
        self.init(
            recorder: AudioRecorder(),
            hotkeyMonitor: HotkeyMonitor(),
            overlayController: OverlayController(),
            overlayPanel: FloatingOverlayPanel(),
            pipeline: JournalPipeline(
                transcription: TranscriptionRouter(),
                ollama: OllamaClient(),
                store: store),
            menubarViewModel: MenubarViewModel(store: store))
    }

    init(
        recorder: AudioRecorder,
        hotkeyMonitor: HotkeyMonitor,
        overlayController: OverlayController,
        overlayPanel: FloatingOverlayPanel,
        pipeline: JournalPipeline,
        menubarViewModel: MenubarViewModel)
    {
        self.recorder = recorder
        self.hotkeyMonitor = hotkeyMonitor
        self.overlayController = overlayController
        self.overlayPanel = overlayPanel
        self.pipeline = pipeline
        self.menubarViewModel = menubarViewModel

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

    func handlePress() {
        guard recordingTask == nil else { return }

        interactionID = UUID()
        let currentInteractionID = interactionID
        isDictating = true
        overlayController.enterRecording()
        recordingTask = Task { [weak self] in
            guard let self else { return false }
            do {
                try await recorder.start()
                return true
            } catch {
                if interactionID == currentInteractionID, !releaseInProgress {
                    overlayController.hide()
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
                self.recordingTask = nil
                releaseInProgress = false
                isDictating = false
                overlayController.hide()
            }
        }
    }
}
