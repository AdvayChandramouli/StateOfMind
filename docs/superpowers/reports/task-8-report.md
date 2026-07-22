# Task 8 Report: Menubar dashboard + crisis banner

**Status:** DONE  
**Date:** 2026-07-22  
**Commit:** `feat: menubar feed, stats, and 988 crisis banner`

---

## Summary

Added a store-backed `MenubarViewModel`, today's newest-first journal feed, streak and word-count stats, timestamped entry rows with tag pills, and the exact required 988 crisis banner. `AppEnvironment` now shares one `JournalStore` between the pipeline and dashboard, reloading the dashboard on popover appearance and after successful persistence.

## TDD

### RED

Added `MenubarViewModelTests` using `ModelContainerFactory.makeInMemory()`. The initial focused build failed because the production view-model and views did not exist.

### GREEN

- `testReloadPublishesTodayStatsAndNewestEntriesFirst`
- `testCrisisBannerWhenHighRiskInLast24Hours`

Both focused tests pass. The complete unit and UI suite also passes.

## Files

- `src/views/menubar/MenubarViewModel.swift`
- `src/views/menubar/EntryRowView.swift`
- `src/views/menubar/CrisisBannerView.swift`
- `src/views/menubar/MenuBarView.swift`
- `src/app/AppEnvironment.swift`
- `src/app/StateOfMindApp.swift`
- `tests/unit/MenubarViewModelTests.swift`

## Verification

```bash
xcodebuild test -project StateOfMind.xcodeproj -scheme StateOfMind \
  -destination 'platform=macOS'
```

**Result:** `TEST SUCCEEDED` — all unit and UI tests passed.

## Concerns

- Visual feed/banner verification was not automated; launch smoke tests passed in light and dark appearance.
- Entry tag pills use one horizontal row, so unusually numerous or long tags can constrain the popover.
