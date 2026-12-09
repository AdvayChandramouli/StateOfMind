# StateOfMind

[![Platform](https://img.shields.io/badge/platform-macOS%2014%2B-black?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-ready-black?logo=apple&logoColor=white)](https://support.apple.com/en-us/HT211814)
[![Swift](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)](https://swift.org)
[![License](https://img.shields.io/github/license/AdvayChandramouli/StateOfMind)](https://github.com/AdvayChandramouli/StateOfMind)

**Hold a key. Speak. Come back.** A menubar journal that turns voice into structured reflections — transcribed, cleaned, and tagged entirely on your Mac — and keeps a week, a pinned line, and one question waiting when you return.

No cloud. No account. No Dock icon. Just a quiet brain icon in the menu bar and a floating overlay when you’re thinking out loud.

## Why it exists

Most journaling apps ask you to *write*. StateOfMind asks you to *talk* — then gets out of the way. Push-to-talk capture, local speech-to-text, and a local LLM turn a few seconds of speech into a cleaned entry with sentiment and themes. Your data stays in SwiftData on disk.

Built as a privacy-first macOS PoC: native SwiftUI, menubar-native UX, and an on-device pipeline you can audit end to end.

## What you get

- **Push-to-talk, or a latch** — Hold `fn` (Globe) and release to save. A double-tap latches until the next tap. The island shows one starter question at a time and does not stop the take.
- **Living room** — The menubar and Settings sit on a slow time-of-day wash. The menubar also tints from the selected day’s mood. macOS 26 uses Liquid Glass. Earlier macOS keeps material. Reduce Transparency is opaque. Reduce Motion stays still.
- **A week you can touch** — Seven days, ending today. A tap opens that day. Empty days stay quiet.
- **One question back** — After cleanup, a second local call may store one short question in your words. If it fails, the entry still saves.
- **Something you already said** — Last week wins, otherwise a year ago. Open jumps to that day.
- **Keep a line** — One cleaned sentence can sit at the top until you replace it or clear it. Erase removes it with the journal.
- **A journal you can read** — Day paging, search this day or every day, tag filters, one expanded row, and an edit that changes only the cleaned text. Retry and Discard stay on a failed take, without a new recording.
- **On-device AI** — Whisper when configured, Apple Speech as fallback, Ollama for cleanup and the reflection question (`llama3.2` by default). The app can start a local Ollama and, on quit, stops only a process it spawned.
- **Settings** — Health for the microphone, Accessibility, Whisper, and Ollama, then export JSON or Markdown, then erase. Cancel on the save panel writes nothing. Erase does not clear preferences.
- **Safety cue** — A 988 banner when a high-risk signal shows up in the last 24 hours, and it says why.
- **First-run walkthrough** — Permissions and how-to; reopenable from Settings.

## A look inside

Sample entries, so the pictures are safe to share. The panel is about 340 points wide. The day’s rows, search, and footer sit under the cards shown here.

![Menubar with a week ribbon, a pinned line, and a note from last week](screenshots/menubar.png)

Hold `fn` and the island stays out of the way. Expand it for one question. Next does not stop the recording.

![Recording island with a starter question](screenshots/overlay.png)

Settings opens on the same wash, health first. Paths stay collapsed until you need them.

![Settings with setup health, paths, and export](screenshots/settings.png)

## How it works

Everything runs locally. The only routine network call is to Ollama on `127.0.0.1`.

```mermaid
flowchart TD
    %% Define Calming Color Palette
    classDef pink fill:#fdf2f2,stroke:#fbcfe8,stroke-width:2px,color:#333;
    classDef blue fill:#f0f9ff,stroke:#bae6fd,stroke-width:2px,color:#333;
    classDef teal fill:#f0fdfa,stroke:#99f6e4,stroke-width:2px,color:#333;
    classDef error fill:#fef2f2,stroke:#fecaca,stroke-width:1.5px,color:#991b1b;

    %% --- Input Section ---
    subgraph Input ["Step 1: Capture Thought"]
        direction TB
        Hotkey[<b>Push-to-Talk Hotkey</b><br/>Hold & Release 'fn / Globe']:::pink
        Hotkey -->|Hold| Recording[<b>Audio Recording</b><br/>Captures voice input]:::blue
        Hotkey -->|Release| Processing[<b>Finalize Audio</b><br/>Stops capture & begins processing]:::blue
    end

    %% --- Processing Section ---
    subgraph VoiceToText ["Step 2: Voice-to-Text"]
        direction TB
        Processing --> Transcriber{<b>Transcribe Audio</b>}:::blue
        
        Transcriber -->|Preferred| Whisper[<b>Whisper AI</b><br/>Local model]:::blue
        Transcriber -->|Fallback| Apple[<b>Apple Speech</b><br/>Native service]:::blue
        
        Whisper --> Transcript[<b>Raw Transcript</b>]:::blue
        Apple --> Transcript
    end

    %% --- Analysis Section ---
    subgraph Analysis ["Step 3: AI Analysis & Journaling"]
        direction TB
        Transcript --> Ollama[<b>Ollama AI</b><br/>Analyzes sentiment, tags & risk]:::blue
        Ollama --> Reflect[<b>One question back</b><br/>Optional. Never blocks the save]:::teal
        Reflect --> JournalEntry[<b>Journal Entry</b><br/>Cleaned text, plus a question if there is one]:::blue
        JournalEntry --> LocalStore[(<b>SwiftData Store</b><br/>Saves locally)]:::blue
    end

    %% --- Output Section ---
    subgraph Output ["Step 4: Display & Update"]
        direction TB
        LocalStore --> Menubar[<b>Update Interface</b><br/>Refreshes feed, streaks & stats]:::pink
        Menubar --> Overlay[<b>Confirmation Overlay</b><br/>Displays 'Thought Saved']:::pink
    end

    %% Simplified Error Flow
    Analysis -.->|Failed| ErrorNotice[<b>Error Notice</b><br/>Alert shown in menubar]:::error

    %% Primary Pipeline Connections
    Input ==> VoiceToText
    VoiceToText ==> Analysis
    Analysis ==> Output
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

The app lives in the menubar only (`LSUIElement`). Hold **`fn`**, speak, release — or double-tap to latch. Open the brain icon for today, the week, a pinned line, and anything that resurfaces. Use **Settings…** for health, export, erase, and the walkthrough.

> Grant **Accessibility** (and Input Monitoring if prompted) so `fn` works while other apps are focused.

## Project layout

```
src/app|models|services|views|resources   # app sources (theme helpers under views/theme)
tests/unit|ui                             # unit + UI tests
```

## Out of scope (PoC)

Cloud sync, accounts, charts beyond the seven-day ribbon, remappable hotkeys, and a full-window app shell — intentionally deferred. Export does not yet include the reflection question or the pin.
