# Architecture

Primary source of truth for agents working on this repo. Fill sections as the app takes shape; prefer updating this over re-scanning the whole tree.

## Overview

StateOfMind is a local-only macOS menubar journal PoC. Hold `Option + Space` to record voice entries; transcription, LLM cleanup/tagging, and persistence stay on-device. The app runs as a menubar-only agent (`LSUIElement`) with no Dock icon. SwiftData journal storage, Ollama JSON analysis, AVFoundation recording, Whisper → Speech transcription fallback, the global hotkey/overlay, end-to-end journal pipeline, and dashboard are wired.

## Stack

- SwiftUI (menubar `MenuBarExtra`, future overlay)
- SwiftData (local persistence — `JournalEntry`, `JournalStore`)
- AVFoundation, Speech, whisper.cpp (subprocess stub)
- Ollama via localhost (`OllamaClient` → `http://localhost:11434/api/generate`, default model `llama3.2`)
- macOS 14.0+ (Sonoma / Sequoia)

## Layout

```
src/
  app/         # @main entry (StateOfMindApp)
  models/      # JournalEntry, OllamaAnalysis (LLM JSON contract)
  services/
    storage/   # ModelContainerFactory, JournalStore
    llm/       # OllamaPrompt, OllamaClient
    audio/     # AudioRecorder (AVAudioEngine capture + amplitude)
    transcription/  # TranscriptionRouter, Speech + Whisper services
    hotkey/    # Carbon Option+Space press/release monitor
    pipeline/  # Transcribe → analyze → persist orchestration
  views/
    menubar/   # MenuBarView popover root
    overlay/   # Nonactivating panel, phase controller, waveform UI
  resources/   # Assets.xcassets and other bundled resources
tests/
  unit/        # XCTest unit tests
  ui/          # XCUITest UI tests
StateOfMind.xcodeproj
```

## Features

- **Menubar dashboard:** today's entries newest-first, day streak, daily word count, tag pills, and an exact-copy 988 support banner when a high-risk entry exists in the last 24 hours.
- **Voice journal capture:** hold `Option + Space`; recording, processing, and completion appear in a bottom-center overlay.

## Data

SwiftData `@Model` `JournalEntry` with on-disk store at `~/Library/Application Support/StateOfMind/stateofmind.store`. Access via `JournalStore` (in-memory container in unit tests).

## Sync

100% on-device — no cloud auth or sync in PoC scope.

## Key files

- `src/app/StateOfMindApp.swift` — `@main`; injects the shared environment dashboard view model into `MenuBarExtra`
- `src/views/menubar/MenuBarView.swift` — dashboard popover with stats, feed, crisis banner, and reload-on-appear
- `src/views/menubar/MenubarViewModel.swift` — derives dashboard state from `JournalStore`
- `src/views/menubar/EntryRowView.swift` — timestamp, cleaned transcript, and tag pills
- `src/views/menubar/CrisisBannerView.swift` — 988 support message
- `src/models/JournalEntry.swift` — SwiftData journal entry model
- `src/services/storage/JournalStore.swift` — insert + query API
- `src/services/storage/ModelContainerFactory.swift` — shared / in-memory containers
- `tests/unit/AppShellSmokeTests.swift` — shell compile/presence check
- `src/models/OllamaAnalysis.swift` — PRD JSON contract (`cleaned_text`, `sentiment_score`, etc.)
- `src/services/llm/OllamaPrompt.swift` — PRD system prompt
- `src/services/llm/OllamaClient.swift` — POST `/api/generate`, parse envelope + inner JSON
- `tests/unit/OllamaAnalysisDecodingTests.swift` — contract decoding
- `tests/unit/OllamaClientTests.swift` — URLProtocol-stubbed client tests
- `src/services/audio/AudioRecorder.swift` — AVAudioEngine recorder, amplitude, temp CAF output
- `tests/unit/AudioRecorderTests.swift` — state-machine tests with mock controller
- `src/services/transcription/TranscriptionRouter.swift` — Whisper-first router with Speech fallback
- `src/services/transcription/SpeechTranscriptionService.swift` — SFSpeech URL recognition
- `src/services/transcription/WhisperTranscriptionService.swift` — whisper.cpp subprocess via env vars
- `tests/unit/TranscriptionRouterTests.swift` — router fallback with fake services
- `src/app/AppEnvironment.swift` — owns recorder, Carbon hotkey, and overlay lifecycle
- `src/services/hotkey/HotkeyMonitor.swift` — global Option+Space pressed/released events
- `src/views/overlay/OverlayView.swift` — phase controller and recording/processing/complete UI
- `src/views/overlay/FloatingOverlayPanel.swift` — bottom-center nonactivating panel
- `tests/unit/OverlayControllerTests.swift` — injectable-scheduler complete-phase dismissal
- `src/services/pipeline/JournalPipeline.swift` — transcribes audio, analyzes text, and persists `JournalEntry`
- `tests/unit/JournalPipelineTests.swift` — in-memory pipeline persistence test with fake services

## Decisions

- **Menubar-only UX:** `INFOPLIST_KEY_LSUIElement = YES`; primary UI is `MenuBarExtra` with `.window` style, not `WindowGroup`.
- **Deployment target:** macOS 14.0 minimum (aligned with PoC plan).
- **Template stripped:** Xcode `Item` / `ContentView` / `ModelContainer` removed; SwiftData reintroduced with `JournalEntry` + `JournalStore` (Task 2). App container wiring in Task 7/8.
- **Offline-first:** transcription, LLM, and storage remain local-only.
- **Global hotkey:** Carbon `RegisterEventHotKey` provides real press/release callbacks without a package dependency.
- **Release pipeline:** hotkey release stops recording and runs transcription → Ollama analysis → SwiftData persistence; success shows complete for 1.5 seconds, while failures are logged and hide the overlay.
- **Local Ollama access:** the sandbox allows outgoing network connections for the localhost Ollama client.
- **Stable overlay host:** `FloatingOverlayPanel` owns one `NSHostingView`; observable overlay view state updates phase and amplitude without rebuilding AppKit/SwiftUI hosting on meter ticks.
- **Shared dashboard data:** `AppEnvironment` creates one `JournalStore` for both `JournalPipeline` and `MenubarViewModel`; the dashboard reloads on popover appearance and after successful persistence.

## Open questions

<!-- Unresolved design or product questions. -->
