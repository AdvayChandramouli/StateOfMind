# StateOfMind — Architecture (PoC)

## Overview

StateOfMind is a macOS 14+ menubar utility (`LSUIElement`, no Dock icon). The user holds **Option + Space** to record a voice journal entry. On release, audio flows through transcription → local Ollama analysis → SwiftData persistence. A floating overlay mirrors recording/processing state; the menubar popover shows today's feed, streak, word count, and an optional 988 crisis banner.

All processing is intended to stay on-device. The only routine network call is `POST http://localhost:11434/api/generate` (Ollama).

## Stack

| Layer | Technology |
| --- | --- |
| UI | SwiftUI (`MenuBarExtra`, custom `NSPanel` overlay) |
| Hotkey | Carbon `RegisterEventHotKey` (`HotkeyMonitor`) |
| Audio | AVFoundation (`AudioRecorder` / `AVAudioEngine`) |
| STT | `whisper.cpp` CLI via env vars; fallback `SFSpeechRecognizer` |
| LLM | Ollama REST (`OllamaClient`, default model `llama3.2`) |
| Storage | **SwiftData** (`JournalEntry` `@Model`, on-disk store) |
| Tests | XCTest (in-memory SwiftData, URLProtocol stubs for Ollama) |

**Not used in PoC:** GRDB/SQLite wrapper (PRD mentions GRDB; implementation chose SwiftData for simpler build surface — same field set).

## Layout

```
src/
  app/           StateOfMindApp, AppEnvironment (orchestrator)
  models/        JournalEntry, OllamaAnalysis
  services/
    audio/       AudioRecorder
    hotkey/      HotkeyMonitor
    transcription/  Whisper, Speech, TranscriptionRouter
    llm/         OllamaClient, OllamaPrompt
    pipeline/    JournalPipeline
    storage/     ModelContainerFactory, JournalStore
  views/
    overlay/     FloatingOverlayPanel, OverlayView, OverlayController
    menubar/     MenuBarView, MenubarViewModel, EntryRowView, CrisisBannerView
tests/unit/      store, pipeline, Ollama, transcription, overlay, smoke
tests/ui/        launch smoke tests
```

## Features

### Push-to-talk + overlay

- `HotkeyMonitor` registers Option+Space press/release.
- `AppEnvironment` coordinates recorder, overlay phases, and pipeline.
- `OverlayController` phases: `hidden → recording → processing → complete → hidden` (1.5s auto-dismiss after complete).

### Transcription

- `TranscriptionRouter`: tries `WhisperTranscriptionService` first (requires `STATEOFMIND_WHISPER_BIN` + `STATEOFMIND_WHISPER_MODEL`), falls back to `SpeechTranscriptionService` on whisper unavailable/process failure.
- Speech requires TCC authorization (`NSSpeechRecognitionUsageDescription` in generated Info.plist).

### LLM analysis

- `OllamaClient.analyze` posts to `/api/generate` with `format: json`, system prompt from `OllamaPrompt.system` (PRD contract).
- Returns `OllamaAnalysis`: `cleanedText`, `sentimentScore`, `thematicTags`, `isHighRisk`.
- Strips markdown code fences if model misbehaves.

### Menubar dashboard

- `MenubarViewModel.reload()` after each successful pipeline run.
- Streak = consecutive calendar days with ≥1 entry ending today.
- Word count = whitespace-split words in today's `cleanedTranscript`.
- Crisis banner when any entry in last 24h has `isHighRisk == true`.

## Data

### Model: `JournalEntry`

| Field | Type | Notes |
| --- | --- | --- |
| id | String | UUID |
| timestamp | Date | insertion time |
| rawTranscript | String | STT output |
| cleanedTranscript | String | Ollama cleaned text |
| sentimentScore | Double | -1…1 |
| thematicTags | [String] | snake_case themes |
| audioDurationSeconds | Double | from recorder |
| isHighRisk | Bool | suicidal/self-harm flag |

### Persistence

- **On disk:** `~/Library/Application Support/StateOfMind/stateofmind.store` via `ModelContainerFactory.makeShared()`.
- **Tests:** `ModelContainerFactory.makeInMemory()`.
- **Fallback:** if shared container creation fails, app logs and uses in-memory store (`AppEnvironment`).

### Sync

None. Local-only PoC; no iCloud or backend.

## Key files

| File | Role |
| --- | --- |
| `StateOfMindApp.swift` | `@main`, `MenuBarExtra`, starts `AppEnvironment` |
| `AppEnvironment.swift` | Hotkey → record → pipeline → menubar reload |
| `JournalPipeline.swift` | transcribe → analyze → insert |
| `JournalStore.swift` | CRUD queries (today, streak, high-risk) |
| `OllamaClient.swift` | localhost LLM integration |
| `HotkeyMonitor.swift` | Option+Space Carbon hotkey |
| `FloatingOverlayPanel.swift` | borderless bottom-center panel |

## Decisions

1. **SwiftData over GRDB** — PoC stores the PRD field set with `@Model`; avoids extra SPM dependency and matches SwiftUI stack. PRD still describes SQL schema for contract clarity.
2. **Whisper via external CLI** — env-configured binary keeps whisper.cpp out of the Xcode graph; Speech fallback ensures the app runs without whisper setup.
3. **Carbon hotkey** — no third-party HotKey package; hardcoded Option+Space per PoC scope.
4. **Ollama default `llama3.2`** — configurable in `OllamaClient.init`; must be pulled locally.
5. **App Sandbox network client** — entitlement enabled for localhost Ollama only.

## Open questions

- Live E2E not fully validated: need `ollama pull llama3.2`, mic TCC, Speech/Whisper path, and optional Accessibility for global hotkey on some systems.
- Speech fallback may use on-device recognition on recent macOS; confirm offline behavior if strict air-gap is required.
- Hotkey settings UI and multi-day analytics deferred post-PoC.
