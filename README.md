# StateOfMind

[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-black?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-ready-black?logo=apple&logoColor=white)](https://support.apple.com/en-us/HT211814)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License](https://img.shields.io/github/license/AdvayChandramouli/StateOfMind)](https://github.com/AdvayChandramouli/StateOfMind)

**Hold a key. Speak. Done.** A menubar journal that turns voice into structured reflections — transcribed, cleaned, and tagged entirely on your Mac.

No cloud. No account. No Dock icon. Just a quiet brain icon in the menu bar and a floating overlay when you’re thinking out loud.

## Why it exists

Most journaling apps ask you to *write*. StateOfMind asks you to *talk* — then gets out of the way. Push-to-talk capture, local speech-to-text, and a local LLM turn a few seconds of speech into a cleaned entry with sentiment and themes. Your data stays in SwiftData on disk.

Built as a privacy-first macOS PoC: native SwiftUI, menubar-native UX, and an on-device pipeline you can audit end to end.

## What you get

- **Push-to-talk journaling** — Hold `fn` (Globe), speak, release. That’s the whole loop.
- **Living feedback** — A bottom-center overlay shows recording → refining → saved (or a clear error), with availability-gated glass on macOS 26 and material fallback on earlier systems.
- **On-device AI** — Whisper when configured, Apple Speech as fallback, Ollama for cleanup and tags (`llama3.2` by default).
- **Menubar dashboard** — Contained ~340pt feed with streak, word count, wrapping theme tags, and a reserved error slot that doesn’t reflow the panel.
- **Settings window** — Editable Whisper/Ollama prefs in a real `NSWindow` (not a clipped menubar sheet); walkthrough reopenable from there.
- **Calm accents** — Teal / pink / blue tokens for subtle UI tint; deeper system `AccentColor` for prominent controls. One-tone app icon ships in the asset catalog.
- **Safety cue** — A 988 banner when high-risk signals show up in the last 24 hours.
- **First-run walkthrough** — Permissions and how-to with glass cards; reopenable from Settings.

## How it works

Everything runs locally. The only routine network call is to Ollama on `127.0.0.1`.

```mermaid
flowchart TD
    A[Hold fn / Globe] --> B[HotkeyMonitor]
    B --> C[AppEnvironment]
    C --> D[Overlay: Recording]
    C --> E[AudioRecorder → temp .caf]

    A2[Release fn] --> C
    C --> F[Overlay: Processing]
    C --> G[Stop recording]

    G --> H[TranscriptionRouter]
    H -->|configured| I[Whisper CLI]
    H -->|fallback| J[Apple Speech]
    I --> K[raw transcript]
    J --> K

    K --> L[OllamaClient.analyze]
    L --> M[cleaned text · sentiment · tags · risk]
    M --> N[TranscriptCleanup.reconcile]
    N --> O[JournalEntry]
    O --> P[(SwiftData / JournalStore)]

    P --> Q[MenubarViewModel.reload]
    Q --> R[Menubar feed · streak · words · 988 banner]
    Q --> S[Overlay: Thought saved]
    S --> T[Auto-hide]

    C -.->|error| U[Overlay: Failed + menubar notice]
```

## Requirements

| Need | Detail |
| --- | --- |
| Platform | macOS 14+ (Sonoma or later), Apple Silicon recommended |
| Build | Xcode 16+ (project `objectVersion` 77) |
| Language | Swift 5 |
| Local LLM | [Ollama](https://ollama.com) on `http://127.0.0.1:11434` |
| Permissions | Microphone; Accessibility (for global `fn`); Speech Recognition if Whisper isn’t set |

## Quick start

**1. Start Ollama**

```bash
ollama serve
ollama pull llama3.2
```

**2. (Optional) Point at Whisper** for fully local STT — otherwise Apple Speech is used:

```bash
export STATEOFMIND_WHISPER_BIN="/path/to/whisper-cli"
export STATEOFMIND_WHISPER_MODEL="/path/to/ggml-base.en.bin"
```

You can also set these in the in-app Settings window (env vars still win when set).

**3. Build and run**

```bash
# Xcode: open StateOfMind.xcodeproj → scheme StateOfMind → My Mac → ⌘R
make run    # or: make build / make test / make clean
```

If `xcpretty` is missing, `make` still prints full `xcodebuild` output. Prefer direct `xcodebuild` when debugging builds.

The app lives in the menubar only (`LSUIElement`). Hold **`fn`**, speak, release — then open the brain icon to see today’s entries. Use **Settings…** for Whisper/Ollama paths and to reopen the walkthrough.

> Grant **Accessibility** (and Input Monitoring if prompted) so `fn` works while other apps are focused.

## Project layout

```
src/app|models|services|views|resources   # app sources (theme helpers under views/theme)
tests/unit|ui                             # unit + UI tests
```

## Docs

Architecture notes for contributors: [`.cursor/memory-bank/architecture.md`](.cursor/memory-bank/architecture.md).

## Out of scope (PoC)

Cloud sync, accounts, multi-day analytics, remappable hotkeys, and a full-window app shell — intentionally deferred.
