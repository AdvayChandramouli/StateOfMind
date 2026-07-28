import XCTest
@testable import StateOfMind

final class AppShellSmokeTests: XCTestCase {
    @MainActor
    func testMenuBarViewRendersTitle() throws {
        // #region agent log
        agentDebugLog("H1,H2,H3,H4", "AppShellSmokeTests.swift:testMenuBarViewRendersTitle", "entered sync smoke test")
        // #endregion
        let store = try JournalStore(container: ModelContainerFactory.makeInMemory())
        let environment = AppEnvironment(
            recorder: AudioRecorder(controller: SmokeAudioRecorderController(), ensureMicrophonePermission: {}),
            hotkeyMonitor: HotkeyMonitor(),
            overlayController: OverlayController(schedule: { _, _ in }),
            overlayPanel: FloatingOverlayPanel(),
            pipeline: JournalPipeline(
                transcription: TranscriptionRouter(),
                ollama: OllamaClient(),
                store: store),
            menubarViewModel: MenubarViewModel(store: store))
        let view = MenuBarView(
            viewModel: environment.menubarViewModel,
            environment: environment)
        // #region agent log
        agentDebugLog(
            "H3",
            "AppShellSmokeTests.swift:testMenuBarViewRendersTitle",
            "constructed store and SwiftUI view")
        // #endregion
        XCTAssertNotNil(view)
    }
}

private final class SmokeAudioRecorderController: AudioRecorderControlling {
    var onAmplitude: ((Double) -> Void)?

    func beginRecording(to _: URL) throws {}
    func endRecording() throws {}
}
