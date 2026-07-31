# StateOfMind

Local, voice-first mental health journaling for macOS — a menubar PoC that stays on-device.

Hold a global hotkey to speak. Audio is transcribed, cleaned and tagged by a local LLM, then stored with SwiftData. No cloud, no auth, no Dock icon.

## How it works

```
Hotkey (hold) → AVFoundation capture → Whisper STT (Speech fallback) → Ollama cleanup/tags → SwiftData
                      ↘ floating overlay ↗                              ↘ menubar dashboard ↗
```

## PoC features

| Piece | Behavior |
| --- | --- |
| Push-to-talk | Default `fn` (Globe); hold to record, release to process |
| Floating overlay | Bottom-center waveform → processing → auto-dismiss (1.5s) |
| Local AI | Whisper (optional) + macOS Speech fallback + Ollama (`llama3.2` default) |
| Storage | SwiftData at `~/Library/Application Support/StateOfMind/stateofmind.store` |
| Menubar | Streak, today's word count, entry feed with theme tags |
| Safety | 988 banner when high-risk tags appear in the last 24h |

## Requirements

- macOS 14.0+ (Sonoma or later)
- Xcode 15+ to build
- [Ollama](https://ollama.com) listening on `http://localhost:11434`
- Microphone access (TCC prompt on first recording)
- Speech Recognition access (TCC prompt when Speech fallback runs)

## Quick start

### 1. Ollama

```bash
ollama serve          # if not already running
ollama pull llama3.2  # default model in OllamaClient; mistral also works
```

Verify: `curl http://localhost:11434/api/tags` lists your model.

### 2. Optional Whisper (recommended for fully local STT)

Without Whisper env vars, the app falls back to Apple's Speech framework.

Build [whisper.cpp](https://github.com/ggerganov/whisper.cpp) and download a `ggml-*.bin` model, then set:

```bash
export STATEOFMIND_WHISPER_BIN="/path/to/whisper-cli"   # or main binary name
export STATEOFMIND_WHISPER_MODEL="/path/to/ggml-base.en.bin"
```

Launch StateOfMind from the same shell (Xcode scheme → Run → Arguments → Environment Variables) or add these to your login shell profile.

### 3. Build and run

1. Open `StateOfMind.xcodeproj` in Xcode.
2. Select the **StateOfMind** scheme, destination **My Mac**.
3. Run (`⌘R`). The app appears in the menubar only (`LSUIElement` — no Dock icon).

### Build & run from the terminal (no Xcode IDE required)

Xcode Command Line Tools must be installed (`xcode-select --install`).

```bash
# Build (Release)
make build          # or: ./scripts/build.sh build

# Build + launch
make run            # or: ./scripts/build.sh run

# Unit tests
make test           # or: ./scripts/build.sh test

# Clean build artifacts
make clean
```

`xcpretty` (`gem install xcpretty`) is optional but produces cleaner output.

### 4. Use the app

1. Grant **Microphone** when prompted (required for recording).
2. Grant **Speech Recognition** if Whisper is unavailable (System Settings → Privacy & Security → Speech Recognition).
3. Hold **`fn`** (Globe on newer keyboards) — overlay shows recording waveform.
4. Release — overlay switches to "Refining thought...", then "Thought saved" and dismisses.
5. Click the menubar brain icon to see today's entries, streak, and word count.

**Note:** Push-to-talk watches the fn/Globe key via `NSEvent` monitors. Grant **Privacy & Security → Accessibility** (and Input Monitoring if prompted) so the key is detected while other apps are focused.

### 5. Data location

Journal entries persist at:

```
~/Library/Application Support/StateOfMind/stateofmind.store
```

SwiftData manages the on-disk store; unit tests use an in-memory container.

## Run tests

```bash
xcodebuild test -project StateOfMind.xcodeproj -scheme StateOfMind \
  -destination 'platform=macOS' -only-testing:StateOfMindTests
```

UI tests (`StateOfMindUITests`) are smoke-only launch checks.

## Out of scope (PoC)

Cloud sync, auth, multi-day trend reports, hotkey settings UI, full-window app.

## Layout

```
src/app|models|services|views|resources   # app sources
tests/unit|ui                             # unit + UI tests
```

## Docs

Agent-facing architecture: [`.cursor/memory-bank/architecture.md`](.cursor/memory-bank/architecture.md).
