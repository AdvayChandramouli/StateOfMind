# StateOfMind

Local, voice-first mental health journaling for macOS — a menubar PoC that stays 100% on-device.

Hold a global hotkey to speak. Audio is transcribed, cleaned and tagged by a local LLM, then stored in SQLite. No cloud, no auth, no Dock icon.

## How it works

```
Hotkey (hold) → AVFoundation capture → Whisper STT → Ollama cleanup/tags → SQLite
                      ↘ floating overlay ↗              ↘ menubar dashboard ↗
```

## PoC features

| Piece | Behavior |
| --- | --- |
| Push-to-talk | Default `Option + Space`; hold to record, release to process |
| Floating overlay | Bottom-center waveform → processing → auto-dismiss |
| Local AI | Whisper (or Speech fallback) + Ollama (`llama3.2` / `mistral`) |
| Storage | SQLite via GRDB at `~/Library/Application Support/StateOfMind/` |
| Menubar | Streak, today’s word count, entry feed with theme tags |
| Safety | 988 banner when high-risk tags appear in the last 24h |

## Requirements

- macOS 14.0+
- SwiftUI, AVFoundation, HotKey/Carbon, GRDB
- Local [Ollama](https://ollama.com) on `http://localhost:11434`

## Out of scope (PoC)

Cloud sync, auth, multi-day trend reports, hotkey settings UI, full-window app.

## Layout

```
src/app|models|views|resources   # app sources
tests/unit|ui                    # unit + UI tests
```

## Docs

Product contracts, schema, and success criteria live in [`PRD.md`](PRD.md). Agent-facing architecture notes: [`.cursor/memory-bank/architecture.md`](.cursor/memory-bank/architecture.md).
