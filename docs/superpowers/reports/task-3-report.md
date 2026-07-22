# Task 3 Report: Ollama JSON contract client

**Status:** DONE  
**Date:** 2026-07-22  
**Commit:** (see below) — `feat: add Ollama analysis client and JSON contract`

---

## Summary

Added isolated Ollama LLM client with PRD JSON contract decoding, exact system prompt, `/api/generate` POST with `format: json`, markdown-fence sanitizer, and URLProtocol-stubbed unit tests. No app wiring yet.

---

## TDD Steps

### Step 1 — Failing tests (RED)

Created:

- `tests/unit/OllamaAnalysisDecodingTests.swift` — PRD example decode + missing-field failure
- `tests/unit/OllamaClientTests.swift` — URLProtocol stub for generate envelope, fence stripping, HTTP/decode errors

Added all files to `StateOfMind` / `StateOfMindTests` targets in `project.pbxproj`.

**Result:** FAIL — build input files not found (expected before implementation).

### Step 2 — Implementation (GREEN)

| File | Purpose |
|------|---------|
| `src/models/OllamaAnalysis.swift` | `Codable`/`Equatable` struct with snake_case keys |
| `src/services/llm/OllamaPrompt.swift` | PRD system prompt verbatim |
| `src/services/llm/OllamaClient.swift` | POST client, envelope parse, fence sanitizer, `OllamaClientError` |

### Step 3 — Test run

```bash
xcodebuild test -project StateOfMind.xcodeproj -scheme StateOfMind \
  -only-testing:StateOfMindTests/OllamaAnalysisDecodingTests \
  -only-testing:StateOfMindTests/OllamaClientTests \
  -destination 'platform=macOS'
```

**Result:** **TEST SUCCEEDED** — 6/6 Ollama tests passed; full `StateOfMindTests` suite green.

| Test | Result |
|------|--------|
| `OllamaAnalysisDecodingTests.testDecodesPRDExample` | PASS |
| `OllamaAnalysisDecodingTests.testDecodingFailsWhenRequiredFieldMissing` | PASS |
| `OllamaClientTests.testClientParsesGenerateResponse` | PASS |
| `OllamaClientTests.testClientStripsMarkdownFencesFromResponse` | PASS |
| `OllamaClientTests.testClientThrowsOnHTTPError` | PASS |
| `OllamaClientTests.testClientThrowsOnInvalidInnerJSON` | PASS |

### Step 4 — Commit

```bash
git commit -m "feat: add Ollama analysis client and JSON contract"
```

---

## Interfaces Delivered

- `OllamaAnalysis` — `cleanedText`, `sentimentScore`, `thematicTags`, `isHighRisk`
- `OllamaPrompt.system` — exact PRD text
- `OllamaClient.analyze(rawTranscript:)` — async, throws on HTTP/JSON failures
- `OllamaClient(model:endpoint:urlSession:)` — default `llama3.2`, injectable session for tests

---

## Concerns

- **App sandbox:** `ENABLE_APP_SANDBOX = YES` may block localhost until entitlements add outgoing network (client-local only); not wired in app yet.
- **No live Ollama integration test** — all client tests use URLProtocol stubs; manual smoke against running Ollama optional.
- **`mistral` override** — supported via `OllamaClient(model: "mistral")` initializer only; no separate test per brief.

---

## Out of Scope (per brief)

- Pipeline wiring from transcription → store (later tasks)
- Cloud / non-localhost endpoints
