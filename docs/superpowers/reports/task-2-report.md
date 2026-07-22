# Task 2 Report: SwiftData journal model + store

**Status:** DONE  
**Date:** 2026-07-22

---

## Summary

Added SwiftData `@Model` `JournalEntry`, `ModelContainerFactory` (on-disk + in-memory), and `JournalStore` with insert/query helpers. TDD: failing tests first, implementation, all 3 tests pass. `ModelContainer` not wired into `StateOfMindApp` (Task 7/8).

---

## TDD Steps

### Step 1 — Failing tests (RED)

Created `tests/unit/JournalStoreTests.swift` with three cases: insert/fetch today, high-risk last 24h, consecutive-day streak. Added to `StateOfMindTests` target in `project.pbxproj`.

### Step 2 — Verify failure

```bash
xcodebuild test -project StateOfMind.xcodeproj -scheme StateOfMind \
  -only-testing:StateOfMindTests/JournalStoreTests \
  -destination 'platform=macOS'
```

**Result:** FAIL — `Cannot find type 'JournalStore' in scope` / `Cannot find type 'JournalEntry' in scope`.

### Step 3 — Implementation (GREEN)

| File | Purpose |
|------|---------|
| `src/models/JournalEntry.swift` | `@Model` with PRD fields + explicit initializer |
| `src/services/storage/ModelContainerFactory.swift` | `makeShared()` → `~/Library/Application Support/StateOfMind/stateofmind.store`; `makeInMemory()` |
| `src/services/storage/JournalStore.swift` | `insert`, `entriesForToday`, `wordCountToday`, `streak`, `hasHighRiskInLast24Hours` |

**Note:** `ModelConfiguration` requires `schema` as the first labeled argument on current SDK (`schema:`, then `url:` / `isStoredInMemoryOnly:`).

### Step 4 — Verify pass

```bash
xcodebuild test -project StateOfMind.xcodeproj -scheme StateOfMind \
  -only-testing:StateOfMindTests/JournalStoreTests \
  -destination 'platform=macOS'
```

**Result:** TEST SUCCEEDED — 3/3 passed (~0.002–0.006s each).

### Step 5 — Commit

```bash
git add src/models src/services/storage tests/unit/JournalStoreTests.swift StateOfMind.xcodeproj
git commit -m "feat: add SwiftData journal store and model"
```

---

## Interfaces Delivered

- **`JournalEntry`:** `id`, `timestamp`, `rawTranscript`, `cleanedTranscript`, `sentimentScore`, `thematicTags`, `audioDurationSeconds`, `isHighRisk`
- **`ModelContainerFactory`:** `makeShared()`, `makeInMemory()`
- **`JournalStore(container:)`:** `insert`, `entriesForToday`, `wordCountToday`, `streak`, `hasHighRiskInLast24Hours`

---

## Files Changed

| Path | Change |
|------|--------|
| `src/models/JournalEntry.swift` | **New** |
| `src/services/storage/ModelContainerFactory.swift` | **New** |
| `src/services/storage/JournalStore.swift` | **New** |
| `tests/unit/JournalStoreTests.swift` | **New** |
| `StateOfMind.xcodeproj/project.pbxproj` | Added `services/storage` groups + Sources |

---

## Out of Scope

- Wiring `ModelContainer` into `StateOfMindApp` (Task 7/8)
- GRDB / SPM storage
- UI `@Query` dashboard

---

## Concerns

None blocking. `wordCountToday` is implemented but not covered by unit tests in this task's brief.
