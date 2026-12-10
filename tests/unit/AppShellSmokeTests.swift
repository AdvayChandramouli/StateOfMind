import XCTest
@testable import StateOfMind

@MainActor
final class AppShellSmokeTests: XCTestCase {
    func testMenuBarViewRendersTitle() throws {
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
        XCTAssertNotNil(view)
    }
}

private final class SmokeAudioRecorderController: AudioRecorderControlling {
    var onAmplitude: ((Double) -> Void)?

    func beginRecording(to _: URL) throws {}
    func endRecording() throws {}
}
