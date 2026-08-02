# StateOfMind — Architecture (PoC)

> **Working memory for agents.** Read this at the start of every session before exploring the codebase. Keep it current when structure or behavior changes.

## Overview

StateOfMind is a macOS 14+ menubar utility (`LSUIElement` + `.accessory` activation policy — no Dock icon). Hold **fn** (Globe) to record a voice journal entry; on release: transcription → local Ollama analysis → SwiftData persistence. A floating overlay mirrors recording/processing/complete/failed; the menubar window shows today's feed, streak, word count, and an optional 988 crisis banner.

All processing is intended on-device. The only routine network call is `POST http://127.0.0.1:11434/api/generate` (Ollama). Build is **Xcode-only** (`StateOfMind.xcodeproj`); no SPM app package / Makefile. Project `objectVersion` 77 requires Xcode 16+.

## Stack

| Layer | Technology |
| --- | --- |
| UI | SwiftUI `MenuBarExtra` (`.window`, icon-only) + borderless `NSPanel` overlay + `NSWindow` onboarding/settings |
| Hotkey | `NSEvent` `flagsChanged` local+global monitors (`HotkeyMonitor`) — fn/Globe `keyCode` 63 + `.function` |
| Audio | AVFoundation (`AudioRecorder` / `AVAudioEngine` → temp `.caf`) |
| STT | `whisper.cpp` CLI via env/prefs; fallback `SFSpeechRecognizer` |
| LLM | Ollama REST (`OllamaClient`, configurable model/URL via `AppPreferences`) |
| Storage | SwiftData (`JournalEntry` `@Model`); on-disk SQLite under the hood |
| Prefs | `AppPreferences` (`ObservableObject` / `UserDefaults`); resolution order: env var > UserDefaults > built-in default |
| Theme | Asset catalog `CalmTeal`/`CalmPink`/`CalmBlue` + deeper `AccentColor`; `CalmPalette`, `GlassCardModifier`, `WrappingHStack` |
| Tests | XCTest (in-memory SwiftData, URLProtocol stubs for Ollama, injectable UserDefaults/env for prefs/onboarding/error tests) |
| Format | SwiftFormat (`.swiftformat`) |
| Sandbox | **Off** (`ENABLE_APP_SANDBOX = NO`) so whisper CLI + localhost Ollama work |

**Not used:** GRDB / `stateofmind.sqlite` (PRD still mentions these; code uses SwiftData).

## Layout

```
src/
  app/              StateOfMindApp, AppEnvironment (orchestrator), AppConfigSnapshot, AppPreferences
  models/           JournalEntry, OllamaAnalysis
  resources/        Assets.xcassets (AppIcon + Calm* colors), icons/app-icon-source.svg
  services/
    audio/          AudioRecorder
    hotkey/         HotkeyMonitor
    transcription/  TranscriptionServing, Whisper, Speech, TranscriptionRouter
    llm/            OllamaClient, OllamaPrompt, TranscriptCleanup
    pipeline/       JournalPipeline
    storage/        ModelContainerFactory, JournalStore
  views/
    overlay/        FloatingOverlayPanel, OverlayView (+ OverlayController / OverlayPhase)
    menubar/        MenuBarView, MenubarViewModel, EntryRowView, CrisisBannerView, SettingsView, SettingsWindowController
    onboarding/     OnboardingView, OnboardingWindowController
    theme/          CalmPalette, GlassCardModifier, WrappingHStack
tests/unit/         store, pipeline, Ollama, transcription, overlay, smoke, prefs, onboarding, CalmPalette, SettingsWindow
tests/ui/           launch smoke tests
.swiftformat
```

## Pipeline flow

1. **fn down** → `overlay.recording` → `AppPreferences` read → `OllamaClient`/`JournalPipeline` rebuilt → `AudioRecorder.start()` (mic TCC, write temp `.caf`)
2. **fn up** → `overlay.processing` → stop recorder
3. **`TranscriptionRouter`** → Whisper (`-m` / `-f` / `-nt`) else Speech
4. **`OllamaClient.analyze`** → JSON (`cleaned_text`, `sentiment_score`, `thematic_tags`, `is_high_risk`)
4.5. **`TranscriptCleanup.reconcile(raw:llmCleaned:)`** → validated `cleanedTranscript` (Jaccard similarity ≥ 0.85 guard)
5. Build **`JournalEntry`** → `JournalStore.insert`
6. **`MenubarViewModel.reload()`** → `overlay.complete` → auto-hide after **1.5s**
7. Record/pipeline failure → `overlay.failed(message)` (auto-hide after 3s) + `AppEnvironment.lastErrorMessage` (menubar footer)

`AppEnvironment` guards concurrent press/release with `recordingTask` / `releaseInProgress` / `interactionID`. `@Published isDictating` drives menubar footer state. `@Published lastErrorMessage` drives the error notice in the menubar footer (reserved opacity slot — no height animation).

## Features

### AppPreferences + editable Settings

- `AppPreferences` (`@MainActor ObservableObject`) backed by `UserDefaults.standard`.
- Fields: `whisperBin`, `whisperModel`, `ollamaModel`, `ollamaURL`, `hasCompletedOnboarding`.
- Defaults: `ollamaModel = "llama3.2"`, `ollamaURL = "http://127.0.0.1:11434"`.
- Resolution order (via `resolved*` computed props): non-empty env var > UserDefaults value > built-in default.
- Env vars: `STATEOFMIND_WHISPER_BIN`, `STATEOFMIND_WHISPER_MODEL`, `STATEOFMIND_OLLAMA_MODEL`, `STATEOFMIND_OLLAMA_URL`.
- `AppConfigSnapshot` has a new `init(prefs:)` for preview/test use.
- `SettingsView` is editable (TextFields for whisper/Ollama); hosted in **`SettingsWindowController`** (`NSWindow`), not a menubar `.sheet`. Done / walkthrough close via `onDone` callback. Hotkey remains read-only; "Show Walkthrough…" reopens onboarding; footer notes menubar drag tip.

### First-run walkthrough (onboarding)

- 4-page `OnboardingView`: Welcome → Permissions → How to journal → Done.
- Inner permission/step groups use `glassCard` (macOS 26 `.glassEffect` / material fallback); window stays standard opaque.
- Page dots use `CalmPalette.dotActive` / `dotInactive`; primary buttons use `.glassProminent` on 26+.
- `OnboardingWindowController.shared.show(prefs:)` manages a single `NSWindow` (560×420, non-resizable, centered, titled "Welcome to StateOfMind").
- Launched at app start if `prefs.hasCompletedOnboarding == false`.
- Reopenable from Settings "Show Walkthrough…".
- Skip or "Get Started" sets `prefs.hasCompletedOnboarding = true` and closes the window.

### Push-to-talk + overlay

- Global fn detection needs **Accessibility** (and Input Monitoring if prompted).
- Overlay: nonactivating floating `NSPanel`, mouse-ignored, all spaces, bottom-center (~300×72), amplitude waveform while recording.
- Phases: `hidden → recording → processing → complete → hidden` | `→ failed(String) → hidden`.
- Copy: "Recording" → "Refining thought..." → "Thought saved" | `failed` shows message with `exclamationmark.triangle`.
- Capsule: availability-gated `.glassEffect(.regular, …)` on macOS 26; `.ultraThinMaterial` fallback; Reduce Transparency → opaque `.background`.
- Respects `accessibilityReduceMotion` and `accessibilityReduceTransparency`.

### Pipeline errors

- `OverlayPhase.failed(String)` added; `OverlayController.enterFailed(_:)` auto-hides after 3s.
- `AppEnvironment.lastErrorMessage: String?` (`@Published`) shown in menubar footer reserved slot (opacity).
- Error mapping in `AppEnvironment.errorMessage(for:)`:
  - `URLError` / `OllamaClientError` → "Ollama unreachable"
  - Transcription errors → "Transcription failed"
  - Audio errors → "Recording failed"
  - Default → "Something went wrong"
  - Mic permission fail in `handlePress` → "Microphone unavailable"

### Menubar dashboard

- Label: icon-only `Image(systemName: "brain.head.profile")` (no text); window **~340pt**, padding ~12, `maxHeight` ~560 + `.clipped()`.
- List region fixed height (~180) for empty and populated; `VStack` (not `LazyVStack`); tags wrap via `WrappingHStack`; transcripts `lineLimit(3)`.
- Stats pills: CalmTeal / CalmBlue icon tints; `.regularMaterial` on macOS 14/15 only — **omitted on 26+** (avoid glass-on-glass).
- Footer: dictation (`.glassProminent` on 26+, else `.borderedProminent`) + Settings + Quit; "Hold fn (Globe)" caption; reserved error slot.
- Settings: dismiss menubar (`@Environment(\.dismiss)`), then `SettingsWindowController.shared.show(prefs:)`.

### Visual identity

- AppIcon: one-tone master `src/resources/icons/app-icon-source.svg` rasterized into all 10 mac `AppIcon.appiconset` slots (use `qlmanage -t` — ImageMagick’s internal SVG renderer produces black frames for this file). UI surfaces (menubar label, onboarding welcome) use `AppLogo` imageset from the same art.
- Accents: `CalmTeal` `#82C4C3`, `CalmPink` `#F3D0D7`, `CalmBlue` `#9BBEC8` (dark variants in catalog).
- System `AccentColor`: deeper teal `#4A9B99` / `#6BB5B3` (not exact CalmTeal).
- Glass API: **`.glassEffect(_:in:)`** only — never `.glassBackgroundEffect()`. `containerBackground` (macOS 15) is unrelated to Liquid Glass.

### Transcription

- Whisper paths resolved from `AppPreferences.resolvedWhisperBin/Model` (env or UserDefaults).
- Unsupported `.caf` / missing whisper → silent fallback to Speech.

### LLM analysis

- `OllamaClient` model + endpoint read from `AppPreferences.resolvedOllamaModel/URL` per recording cycle.
- `TranscriptCleanup.reconcile` post-processes; Jaccard similarity ≥ 0.85 guard prevents drift.

## Data

### Model: `JournalEntry`

| Field | Type | Notes |
| --- | --- | --- |
| id | String | UUID |
| timestamp | Date | insertion time |
| rawTranscript | String | STT output |
| cleanedTranscript | String | Ollama `cleaned_text` |
| sentimentScore | Double | −1…1 |
| thematicTags | [String] | snake_case |
| audioDurationSeconds | Double | from recorder |
| isHighRisk | Bool | suicidal / self-harm flag |

### Persistence

- **On disk:** `~/Library/Application Support/StateOfMind/stateofmind.store` (+ `-wal`/`-shm`).
- **Tests:** `ModelContainerFactory.makeInMemory()`.
- **Fallback:** shared container failure → in-memory store.

## Key files

| File | Role |
| --- | --- |
| `src/app/StateOfMindApp.swift` | `@main`, `MenuBarExtra` (icon-only), creates `AppPreferences` + `AppEnvironment`, first-run onboarding check |
| `src/app/AppEnvironment.swift` | Hotkey → record → pipeline → menubar reload; owns `prefs`; publishes `lastErrorMessage` |
| `src/app/AppPreferences.swift` | UserDefaults-backed prefs with env-override resolution |
| `src/app/AppConfigSnapshot.swift` | Read-only env snapshot; `init(prefs:)` for preview |
| `src/views/onboarding/OnboardingView.swift` | 4-page walkthrough; glass cards / CalmBlue dots |
| `src/views/onboarding/OnboardingWindowController.swift` | Singleton NSWindow manager for onboarding |
| `src/views/menubar/SettingsWindowController.swift` | Singleton NSWindow for Settings (not sheet) |
| `src/views/theme/CalmPalette.swift` | CalmTeal/Pink/Blue accent helpers |
| `src/views/theme/GlassCardModifier.swift` | `#available` glass vs material / Reduce Transparency |
| `src/views/theme/WrappingHStack.swift` | Tag chip wrapping layout |
| `src/views/menubar/SettingsView.swift` | Editable prefs form; `onDone` closes window |
| `src/views/menubar/MenuBarView.swift` | 340pt dashboard; Settings window; reserved error slot |
| `src/views/overlay/OverlayView.swift` | phases (incl. `failed`), gated glass capsule |
| `src/services/pipeline/JournalPipeline.swift` | transcribe → analyze → insert |
| `src/services/llm/OllamaClient.swift` | `127.0.0.1` generate API; model/endpoint configurable |
| `src/services/hotkey/HotkeyMonitor.swift` | fn/Globe PTT |

## Decisions

1. **SwiftData over GRDB** — same PRD field set, simpler SwiftUI stack.
2. **Whisper via external CLI** — keeps whisper.cpp out of the Xcode graph; Speech fallback for zero-setup runs.
3. **fn/Globe via NSEvent** — Carbon hotkeys can't bind fn alone; needs Accessibility for global detection.
4. **Ollama via `127.0.0.1`** — avoids IPv6 `::1` refused when `localhost` prefers IPv6.
5. **App Sandbox off** — required for `Process` + whisper paths and local Ollama in PoC.
6. **AppPreferences owns prefs** — single source of truth; env vars override at read time; pipeline rebuilt per cycle.
7. **Icon-only MenuBarExtra** — uses `AppLogo` asset (approved head+lotus mark), not SF Symbol; user drags toward status cluster.
8. **OnboardingWindowController singleton** — one window at a time; show/reopen idempotent.
9. **Settings via NSWindow** — MenuBarExtra sheets clip and break TextField first-responder; mirror onboarding controller.
10. **Availability-gated Liquid Glass** — macOS 26 `.glassEffect`; material fallback on 14/15; no glass-on-glass menubar pills on 26+.

## Open questions / known follow-ups

- Live E2E still depends on: `ollama pull llama3.2`, mic + speech TCC, Whisper paths, Accessibility for global fn.
- Speech offline/air-gap behavior unconfirmed on recent macOS.
- Multi-day analytics deferred post-PoC.
- Menubar SF Symbol still `brain.head.profile` (lotus-only template deferred).
- Manual visual QA: empty/populated/crisis/error menubar, Settings fields, onboarding light+dark, Finder icon, no double-glass on macOS 26.
