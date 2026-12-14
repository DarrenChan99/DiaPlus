# Implementation Plan: Timer and lock-in footer buttons

**Branch**: `feat/local-agent-tabs` (feature dir `002-timer-and-lock-in`) | **Date**: 2026-12-13 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/002-timer-and-lock-in/spec.md`. Mockups are in `design/ideas/{sidebar-footer,timer-panel,lockin-panel}.png`.

## Summary

Two DiaPlus-owned buttons take over Dia's sidebar footer slots, using the `adopt()` pattern from `src/Downloads.m`. Dia's view keeps its frame, its subviews are hidden, and ours sits on top.

- **Timer** goes in the left slot (`DiaLibrary.LibraryButtonView`). It provides:
  - a popover with a parsing field, chips and rows
  - a "Now" shelf above the footer
  - a done card and chime
- **Lock-in** goes in the right slot (`TabSidebar.FooterOverflowButtonView`). It provides:
  - a popover (pick, duration, active state)
  - a session engine that moves locked tabs into a collapsed "Locked" group and restores them, using the `Tabs.m` delegate calls proven by spike 2
  - click swallowing plus bounce-back for blocking (spike 1)
  - desaturated pinned dock tiles (spike 2)
  - page-level notification stubbing (spike 3 fallback)

**Fallback the user pre-approved:** if blocking the tab switch proves flaky after a couple of debug rounds, switch to redirecting a locked tab to a local "blocked" page. It is not built now.

## Technical Context

**Language/Version**: Objective-C (ARC), clang, like every file in `src/`.

**Primary Dependencies**: AppKit, QuartzCore (CIFilter via QuartzCore/CoreImage), AVFoundation-free (`NSSound`), UserNotifications for the not-frontmost timer alert. Nothing new is vendored.

**Storage**: JSON files in `~/Library/Application Support/diaplus/`:
- `timers.json` (timers plus duration usage)
- `lockin.json` (active session plus restore map)
- `lockin-picks.json` (per-space picks)

Settings go in Dia's defaults under `daypatch.timerShelf`.

**Testing**:
- `tests/run.sh` builds with `-Wall -Werror`. **New:** `tests/timer_parse.m` asserts the parser (Foundation only).
- Manual scenarios are in `quickstart.md`, run after one Dia relaunch.

**Target Platform**: macOS 14+ arm64, Dia 1.58.x via `daypatch.dylib`.

**Project Type**: Injected dylib patch.

**Performance Goals**:
- One shared 1 s clock per module (0.1 s only while a stopwatch row is visible in the open panel).
- The lock-in watcher polls the active tab every 0.25 s only while a session is active.

**Constraints**:
- Every Dia class lookup must no-op if missing, with a health check per hook.
- Never close or reload user tabs.
- The restore map is written to disk before any tab is moved.

**Scale/Scope**:
- New files: `src/TimerParse.m`, `src/Timer.m`, `src/LockIn.m`, `tests/timer_parse.m`.
- Small additions to `src/Tabs.m` (group helpers), `src/Sidebar.m` (pill notice), `src/Common.h`, `src/DayPatch.m`, `src/Health.m`, `tests/run.sh`.

## Constitution Check

N/A: `.specify/memory/constitution.md` is the unfilled template. Project conventions from `CLAUDE.md` and the existing code apply instead:
- one file per patch
- `TweakHook` / `TweakFindClass`
- a health check per hook
- a graceful no-op when a class is missing
- no new dependencies

The design follows them. **Post-design re-check:** passes.

## Project Structure

```text
specs/002-timer-and-lock-in/
├── spec.md  plan.md  research.md  data-model.md  quickstart.md
├── contracts/ui.md        # module interfaces + visual/motion contract
└── tasks.md

src/
├── TimerParse.m   # NEW: pure Foundation parser (TweakTimerParse), unit-tested
├── Timer.m        # NEW: footer button, panel, shelf, done card, persistence, sounds
├── LockIn.m       # NEW: footer button, panel, session engine, blocking, graying, notifications
├── Tabs.m         # + TweakTabsGroupsSnapshot / TweakTabsLock / TweakTabsRestore
├── Sidebar.m      # + TweakSidebarShowNotice (pill message + shake)
├── Common.h       # + declarations
├── DayPatch.m     # + installs, ⌥⌘T
└── Health.m       # + "Timer button", "Lock-in button"
tests/
├── run.sh         # + compile & run timer_parse
└── timer_parse.m  # NEW
```

**Structure Decision**: Timer and lock-in are independent files with no shared state beyond `TweakLockInShelfStatus()`, which the shelf reads. That lets two implementers work in parallel. Timer owns the shelf, and lock-in owns `Tabs.m` and `Sidebar.m` additions.

## Complexity Tracking

| Choice | Why | Simpler alternative rejected because |
|---|---|---|
| Click swallow + bounce-back (two paths) | Clicks aren't hookable at `activateTab:` (spike 1). The click monitor gives a flash-free reject with a shake; bounce-back covers ⌃Tab, menus and scripting | Bounce-back alone flashes the locked page on every click |
| Restore map on disk | A crash mid-session must not strand tabs in "Locked" (SC-005) | In-memory only loses users' groups on crash |
