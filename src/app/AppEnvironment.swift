import AppKit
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
    /// Failed take kept on disk. Retry runs the pipeline again; Discard deletes the bundle.
    @Published private(set) var pendingTake: PendingTake?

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
    private var ollamaLifecycle: OllamaLifecycle?
    private var terminateObserver: NSObjectProtocol?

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
        // First down already called onPress. onLatch only switches the island to latched copy.
        hotkeyMonitor.onLatch = { [weak self] in
            self?.overlayController.enterRecording(latched: true)
        }
        hotkeyMonitor.isBusy = { [weak self] in
            self?.releaseInProgress == true
        }
        overlayPanel.onLatchStop = { [weak self] in
            self?.hotkeyMonitor.requestLatchStop()
        }
        overlayPanel.onRetry = { [weak self] in
            self?.retryPendingTake()
        }
        overlayPanel.onDiscard = { [weak self] in
            self?.discardPendingTake()
        }

        Publishers.CombineLatest4(
            overlayController.$phase,
            overlayController.$isLatched,
            recorder.$normalizedAmplitude,
            $pendingTake)
            .combineLatest(overlayController.$offersRecovery)
            .sink { [weak overlayPanel] combined, offersRecovery in
                let (phase, latched, amplitude, pending) = combined
                overlayPanel?.show(
                    phase: phase,
                    amplitude: amplitude,
                    isLatched: latched,
                    offersRecovery: offersRecovery,
                    pendingAudioURL: pending?.audioURL)
            }
            .store(in: &cancellables)
    }

    // MARK: - Lifecycle

    func start() {
        seedDemoJournalIfRequested()
        hotkeyMonitor.start()
        restorePendingTake()
        beginOllamaIfLocal()
        observeTermination()
    }

    /// `--seed-demo` or `STATEOFMIND_SEED_DEMO=1` replaces `demo-` rows and reloads the menubar.
    private func seedDemoJournalIfRequested() {
        guard DemoJournalSeed.isRequested(), let store = liveStore else { return }
        do {
            let count = try DemoJournalSeed.apply(to: store)
            let message = "StateOfMind seeded \(count) demo journal entries"
            NSLog("%@", message)
            print(message)
        } catch {
            NSLog("Demo journal seed failed: %@", String(describing: error))
        }
    }

    func stop() {
        ollamaLifecycle?.stopIfStarted()
        hotkeyMonitor.stop()
        recordingTask?.cancel()
        recordingTask = nil
        releaseInProgress = false
        isDictating = false
        overlayController.hide()
    }

    /// Island stop, or a later fn tap, ends a latch through the capture session and runs the pipeline.
    func endLatchedTake() {
        hotkeyMonitor.requestLatchStop()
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

            let pendingIDsBefore = Set((try? pipeline.pendingTakes())?.map(\.id) ?? [])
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
                let created = (try? pipeline.pendingTakes())?.first { !pendingIDsBefore.contains($0.id) }
                pendingTake = created ?? pendingTake
                overlayController.enterFailed(message, offersRecovery: pendingTake != nil)
                lastErrorMessage = message
                self.recordingTask = nil
                releaseInProgress = false
                isDictating = false
            }
        }
    }

    // MARK: - Pending take

    /// Runs analysis (and transcription, if it never finished) on the kept bundle. Does not record again.
    func retryPendingTake() {
        guard let pending = pendingTake, recordingTask == nil, !releaseInProgress else { return }
        releaseInProgress = true
        overlayController.enterProcessing()

        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await pipeline.retry(pending: pending)
                pendingTake = nil
                lastErrorMessage = nil
                do {
                    try menubarViewModel.reload()
                } catch {
                    NSLog("Unable to reload menubar dashboard: %@", String(describing: error))
                }
                overlayController.enterComplete()
            } catch {
                NSLog("Pending take retry failed: %@", String(describing: error))
                if let refreshed = try? pipeline.pendingTakes().first(where: { $0.id == pending.id }) {
                    pendingTake = refreshed
                }
                let message = Self.errorMessage(for: error)
                lastErrorMessage = message
                overlayController.enterFailed(message, offersRecovery: pendingTake != nil)
            }
            releaseInProgress = false
        }
    }

    func discardPendingTake() {
        guard let pending = pendingTake else { return }
        do {
            try pipeline.discard(pending: pending)
        } catch {
            NSLog("Unable to discard pending take: %@", String(describing: error))
        }
        pendingTake = nil
        lastErrorMessage = nil
        overlayController.hide()
    }

    // MARK: - Journal maintenance

    func exportJournalJSON() throws -> Data {
        try JournalExport.json(entries: allJournalEntries())
    }

    func exportJournalMarkdown() throws -> String {
        try JournalExport.markdown(entries: allJournalEntries())
    }

    /// Deletes every entry and pending take. Does not clear Whisper, Ollama, or onboarding preferences.
    func eraseJournal() throws {
        guard let liveStore else { return }
        try liveStore.eraseAll()
        pendingTake = nil
        lastErrorMessage = nil
        overlayController.hide()
        try menubarViewModel.reload()
    }

    // MARK: - Private helpers

    private func allJournalEntries() throws -> [JournalEntry] {
        guard let liveStore else { return [] }
        let context = ModelContext(liveStore.container)
        let descriptor = FetchDescriptor<JournalEntry>(sortBy: [SortDescriptor(\.timestamp)])
        return try context.fetch(descriptor)
    }

    private func restorePendingTake() {
        guard let takes = try? pipeline.pendingTakes(), !takes.isEmpty else { return }
        let latest = takes.max { pendingModificationDate($0) < pendingModificationDate($1) }
        pendingTake = latest
        let message = lastErrorMessage ?? "A recording is waiting to be saved"
        lastErrorMessage = message
        if latest != nil {
            overlayController.enterFailed(message, offersRecovery: true)
        }
    }

    private func pendingModificationDate(_ take: PendingTake) -> Date {
        let values = try? take.directoryURL.resourceValues(forKeys: [.contentModificationDateKey])
        return values?.contentModificationDate ?? .distantPast
    }

    private func beginOllamaIfLocal() {
        let baseString = prefs.resolvedOllamaURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let baseURL = URL(string: baseString), Self.isLocalOllamaHost(baseURL) else { return }

        let lifecycle = OllamaLifecycle(model: prefs.resolvedOllamaModel, baseURL: baseURL)
        ollamaLifecycle = lifecycle
        Task.detached { [weak self] in
            do {
                try lifecycle.ensureRunning()
            } catch {
                await self?.noteOllamaStartupFailure(error)
            }
        }
    }

    private func noteOllamaStartupFailure(_ error: Error) {
        let message: String
        if let lifecycleError = error as? OllamaLifecycleError, lifecycleError == .pullFailed {
            message = "Couldn't pull the Ollama model"
        } else {
            message = "Couldn't start Ollama"
        }
        if pendingTake == nil {
            lastErrorMessage = message
        }
        NSLog("Ollama startup failed: %@", String(describing: error))
    }

    private func observeTermination() {
        guard terminateObserver == nil else { return }
        terminateObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main)
        { [weak self] _ in
            MainActor.assumeIsolated {
                self?.ollamaLifecycle?.stopIfStarted()
            }
        }
    }

    private static func isLocalOllamaHost(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return host == "127.0.0.1" || host == "localhost"
    }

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

    nonisolated deinit {}
}
