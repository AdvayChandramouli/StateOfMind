# Task 4 Report: Audio recorder + amplitude

**Status:** DONE  
**Date:** 2026-07-22  
**Commit:** (see below) — `feat: add AVFoundation audio recorder with amplitude`

---

## Summary

Added `AudioRecorder` with AVAudioEngine capture, RMS-based `normalizedAmplitude` (0…1), CAF temp-file output, mic permission + sandbox audio input entitlements, and mock-injectable state-machine unit tests (no live mic in CI).

---

## TDD Steps

### Step 1 — Failing tests (RED)

Created `tests/unit/AudioRecorderTests.swift` with 8 state-machine cases using `MockAudioRecorderController`. Wired `AudioRecorder.swift` + tests into app / unit-test targets in `project.pbxproj`.

**Result:** FAIL — `Cannot find type 'AudioRecorder' in scope` (expected before implementation).

### Step 2 — Implementation (GREEN)

| File | Purpose |
|------|---------|
| `src/services/audio/AudioRecorder.swift` | `AudioRecorderState`, `AudioRecorderError`, `AudioRecorderControlling` seam, `AudioRecorder`, `AVAudioEngineRecorder` |
| `StateOfMind.xcodeproj/project.pbxproj` | `services/audio` group, `ENABLE_AUDIO_INPUT`, `INFOPLIST_KEY_NSMicrophoneUsageDescription` |

### Step 3 — Test run

```bash
xcodebuild test -project StateOfMind.xcodeproj -scheme StateOfMind \
  -only-testing:StateOfMindTests/AudioRecorderTests \
  -destination 'platform=macOS'
```

**Result:** **TEST SUCCEEDED** — 8/8 AudioRecorder tests passed; full `StateOfMindTests` suite green (18 tests).

| Test | Result |
|------|--------|
| `AudioRecorderTests.testInitialStateIsIdle` | PASS |
| `AudioRecorderTests.testStopWithoutStartThrows` | PASS |
| `AudioRecorderTests.testStopAfterStopThrows` | PASS |
| `AudioRecorderTests.testStartTransitionsToRecording` | PASS |
| `AudioRecorderTests.testDoubleStartThrows` | PASS |
| `AudioRecorderTests.testStopReturnsTempCAFURLAndDuration` | PASS |
| `AudioRecorderTests.testStartAfterStopResetsForNewRecording` | PASS |
| `AudioRecorderTests.testAmplitudeUpdatesFromController` | PASS |

### Step 4 — Manual verify

Not run in this session (hotkey/overlay deferred). Mic prompt + live capture should be verified via temporary debug start/stop in a later wiring task.

### Step 5 — Commit

```bash
git commit -m "feat: add AVFoundation audio recorder with amplitude"
```

---

## Interfaces Delivered

- `AudioRecorderState` — `idle`, `recording`, `stopped`
- `AudioRecorderError` — `notRecording`, `alreadyRecording`, `permissionDenied`, `setupFailed`
- `AudioRecorderControlling` — injectable seam for tests (`beginRecording`, `endRecording`, `onAmplitude`)
- `AudioRecorder` — `@Published state`, `@Published normalizedAmplitude`, `start()`, `stop() -> (url, durationSeconds)`
- `AVAudioEngineRecorder` — input tap → CAF file + RMS amplitude; requests mic permission on first use

---

## Build Settings Added

- `INFOPLIST_KEY_NSMicrophoneUsageDescription = "StateOfMind records journal entries on your Mac only."`
- `ENABLE_AUDIO_INPUT = YES` (sandbox microphone entitlement)

---

## Concerns

- **No live mic integration test** — CI uses `MockAudioRecorderController`; manual mic smoke deferred until app wiring.
- **Amplitude scaling** — RMS × 8 clamped to 0…1 is a heuristic; may need tuning against real speech levels for overlay waveform.
- **Duration** — wall-clock from `Date()` at start/stop, not decoded from CAF frames; sufficient for PoC metadata.
- **Blocking permission request** — `AVCaptureDevice.requestAccess` uses semaphore in `AVAudioEngineRecorder`; acceptable for first-use prompt but not ideal for Swift concurrency long-term.

---

## Out of Scope (per brief)

- Hotkey / overlay / pipeline wiring (later tasks)
- App UI debug button (optional manual verify)
