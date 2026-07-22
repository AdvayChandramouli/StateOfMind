import Combine
import Foundation

@MainActor
final class AppEnvironment: ObservableObject {
    let recorder: AudioRecorder
    let overlayController: OverlayController

    private let hotkeyMonitor: HotkeyMonitor
    private let overlayPanel: FloatingOverlayPanel
    private var cancellables = Set<AnyCancellable>()
    private var recordingTask: Task<Bool, Never>?
    private var releaseInProgress = false
    private var interactionID = UUID()

    convenience init() {
        self.init(
            recorder: AudioRecorder(),
            hotkeyMonitor: HotkeyMonitor(),
            overlayController: OverlayController(),
            overlayPanel: FloatingOverlayPanel()
        )
    }

    init(
        recorder: AudioRecorder,
        hotkeyMonitor: HotkeyMonitor,
        overlayController: OverlayController,
        overlayPanel: FloatingOverlayPanel
    ) {
        self.recorder = recorder
        self.hotkeyMonitor = hotkeyMonitor
        self.overlayController = overlayController
        self.overlayPanel = overlayPanel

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
        overlayController.hide()
    }

    func handlePress() {
        guard recordingTask == nil else { return }

        interactionID = UUID()
        let currentInteractionID = interactionID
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
                overlayController.hide()
                return
            }

            do {
                _ = try recorder.stop()
                try await Task.sleep(nanoseconds: 450_000_000)
                guard !Task.isCancelled, interactionID == currentInteractionID else { return }
                self.recordingTask = nil
                releaseInProgress = false
                overlayController.enterComplete()
            } catch {
                self.recordingTask = nil
                releaseInProgress = false
                overlayController.hide()
            }
        }
    }
}
