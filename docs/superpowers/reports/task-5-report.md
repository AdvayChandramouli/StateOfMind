# Task 5 Report: Transcription protocol (Speech + Whisper stub)

**Status:** DONE  
**Date:** 2026-07-22  
**Commit:** (see below) — feat: add transcription router with Speech fallback

---

## Summary

Added `TranscriptionServing` protocol, `SpeechTranscriptionService` (SFSpeech URL recognition + first-use auth), `WhisperTranscriptionService` (whisper.cpp subprocess via env vars), and `TranscriptionRouter` (Whisper first, Speech fallback). Router fallback covered by fake-service unit tests; not wired into hotkey/pipeline.

---

## TDD Steps

### Step 1 — Failing tests (RED)

Created `tests/unit/TranscriptionRouterTests.swift` with `FailingWhisper` / `FixedSpeech` fakes. Wired transcription sources + test into `project.pbxproj`.

**Result:** FAIL — types not yet implemented (expected).

### Step 2 — Implementation (GREEN)

| File | Purpose |
|------|---------|
| `src/services/transcription/TranscriptionServing.swift` | `TranscriptionServing`, `TranscriptionError` |
| `src/services/transcription/SpeechTranscriptionService.swift` | `SFSpeechURLRecognitionRequest`, async speech auth |
| `src/services/transcription/WhisperTranscriptionService.swift` | `Process` shell-out; env `STATEOFMIND_WHISPER_BIN` + `STATEOFMIND_WHISPER_MODEL` |
| `src/services/transcription/TranscriptionRouter.swift` | Primary/fallback injectable router |
| `StateOfMind.xcodeproj/project.pbxproj` | `services/transcription` group, speech usage description |

### Step 3 — Test run

```bash
xcodebuild test -project StateOfMind.xcodeproj -scheme StateOfMind \
  -only-testing:StateOfMindTests/TranscriptionRouterTests \
  -only-testing:StateOfMindTests \
  -destination 'platform=macOS'
```

**Result:** **TEST SUCCEEDED** — 3/3 TranscriptionRouter tests; full `StateOfMindTests` green (21 tests).

| Test | Result |
|------|--------|
| `TranscriptionRouterTests.testRouterFallsBackWhenWhisperUnavailable` | PASS |
| `TranscriptionRouterTests.testRouterFallsBackWhenWhisperProcessFails` | PASS |
| `TranscriptionRouterTests.testRouterUsesPrimaryWhenWhisperSucceeds` | PASS |

### Step 4 — Manual verify

Live Speech transcription smoke **deferred** (no hotkey/pipeline wiring; TCC prompt not exercised in CI).

### Step 5 — Commit

```bash
git commit -m "feat: add transcription router with Speech fallback"
```

---

## Interfaces Delivered

- `TranscriptionServing` — `transcribe(audioURL:) async throws -> String`
- `TranscriptionError` — `whisperUnavailable`, `whisperProcessFailed`, `speechUnavailable`, `speechAuthorizationDenied`, `emptyTranscript`
- `SpeechTranscriptionService` — on-device Speech framework; requests authorization on first use
- `WhisperTranscriptionService` — runs `"$BIN" -m "$MODEL" -f "$PATH" -nt`; throws `whisperUnavailable` when env unset
- `TranscriptionRouter` — catches `whisperUnavailable` / `whisperProcessFailed`, falls back to Speech

---

## Build Settings Added

- `INFOPLIST_KEY_NSSpeechRecognitionUsageDescription = "StateOfMind transcribes your voice journal entries on your Mac only."`

---

## Concerns

- **No live Speech/Whisper integration test** — CI uses fake services only; manual clip → Speech deferred to wiring task.
- **Whisper flags** — `-nt` assumes whisper.cpp CLI; may need adjustment when binary is vendored.
- **Sandbox + subprocess** — whisper.cpp must be user-configured outside sandbox or entitled; env-var path is intentional for PoC.
- **Router scope** — only Whisper-specific errors trigger fallback; Speech errors propagate (no tertiary backend).

---

## Out of Scope (per brief)

- Hotkey / pipeline wiring (Tasks 7/8)
- Bundled whisper.cpp binary
