# Tasks: Timer and lock-in footer buttons

**Input**: `specs/002-timer-and-lock-in/` (spec, plan, research, data-model, contracts/ui.md, quickstart).
**Tests**: one parser self-test (`tests/timer_parse.m`). The rest is manual (quickstart), because Dia UI can't be automated.
**Owners**: the orchestrator does Setup and Polish. The **Timer agent** does US1–US3. The **Lock-in agent** does US4–US7. The two agents touch disjoint files.

## Phase 1: Setup (orchestrator)

- [x] T001 Declare the C1 interfaces from contracts/ui.md in src/TimerParse.h (new, Foundation only) and src/Common.h (`#import "TimerParse.h"` plus the Timer, Lock-in, Tabs and Sidebar declarations)
- [x] T002 Add stub-free compile wiring: call `TweakTimerInstall()` and `TweakLockInInstall()` from the main-queue block in src/DayPatch.m, and add ⌥⌘T → `TweakTimerTogglePanel(w)` to `installKeyMonitor` in src/DayPatch.m
- [x] T003 Add the "Timer button" (`TweakTimerAvailable()`) and "Lock-in button" (`TweakLockInAvailable()`) checks in src/Health.m
- [x] T004 Extend tests/run.sh: compile `tests/timer_parse.m` + `src/TimerParse.m` with `-framework Foundation -Wall -Werror` and run it (prints "ok   timer parse")

## Phase 2: Foundational (Timer agent)

- [ ] T005 Implement `TweakTimerParse` and `TweakTimerFormatDuration` in src/TimerParse.m, per data-model.md TimerParseResult (fields kind, seconds, target, passed, name, reading, error, and the Grammar)
- [ ] T006 Write the assert-based self-test in tests/timer_parse.m with a fixed `now` (2026-12-13 15:00 local) covering `25`, `25m`, `1h15`, `1h 15m`, `90s`, `1:30` (=90 s), `1:00:00`, `4pm`, `4 pm`, `4:30pm`, `16:00`, `09:00`, `noon`, `midnight`, `4pm tmrw`, `tmr 4pm`, `tomorrow 4pm`, `9am` (passed), `tea 4m` (name "Tea"), `4m tea`, `sw`, `25h` (error), `0`, `tmrw` alone (invalid), `5m 4pm` (invalid)

## Phase 3: US1 Start a timer by saying it (P1, Timer agent) 🎯 MVP

**Independent test**: quickstart Timer steps 1–3.

- [ ] T007 [US1] Create src/Timer.m: the footer button adopted into `DiaLibrary.LibraryButtonView` via a `-layout` hook plus an `adopt()` modeled on src/Downloads.m (hide Dia's subviews, our view on top, `clipsToBounds = NO` on host and footer). Add a gray `timer` glyph, a hover tile and `TweakTimerAvailable()`
- [ ] T008 [US1] In src/Timer.m add the timer model and persistence: data-model.md Timer (all fields) and DurationUsage, loading/saving `timers.json` atomically, plus one shared 1 s clock (0.1 s while the panel shows a running stopwatch)
- [ ] T009 [US1] In src/Timer.m build the popover panel (contracts/ui.md C2 sizes):
  - The field uses placeholder "25m, 1:30, 4pm tmrw" and shows a live right-aligned reading via `TweakTimerParse`. ↩ commits (invalid input shakes the field).
  - "passed" clock inputs commit as tomorrow.
  - Chips are the top-4 DurationUsage values plus a stopwatch chip.
  - Each row shows a ring or stopwatch glyph, the big mono time, a caption (name · length · "ends h:mm" / "Until h:mm" / "Stopwatch · N laps" / "Paused"), and hover controls (pause/play, lap, ✕).
  - Keys: ↑↓, space pause, ⌫ remove, esc close.
  - Implement `TweakTimerTogglePanel()`.

## Phase 4: US2 Shelf, shown or tucked (P1, Timer agent)

**Independent test**: quickstart Timer step 4.

- [ ] T010 [US2] In src/Timer.m add the Now shelf view (research.md R2):
  - It's a subview of the window's `TabSidebar.SidebarContainerRootView`, placed directly above `TabSidebar.SidebarContainerFooterView` with a top fade.
  - Rows are 28 pt, soonest first, with the lock-in row first via `TweakLockInShelfStatus` (crimson). Max 4 rows.
  - It's visible only while something runs and `showInSidebar` is on.
  - It re-positions on each clock tick and on `TweakLockInDidChangeNotification`.
- [ ] T011 [US2] In src/Timer.m add the "Show in sidebar" switch to the panel footer. When tucked (or the shelf is off), the footer button becomes a gray capsule showing the soonest time with a mini ring. Show/hide uses the C3 springs, and colors follow the calm rule.

## Phase 5: US3 Done without interruption (P1, Timer agent)

**Independent test**: quickstart Timer step 5.

- [ ] T012 [US3] In src/Timer.m, when a countdown fires:
  - Set `doneAt`, show the done card (title = name, or the length via `TweakTimerFormatDuration`; subtitle "Started h:mm"; ↻ and ✕) rising from the button, without making the panel key or moving focus.
  - Pulse the button orange once and play `NSSound "Glass"`. If not acked after 60 s, play it once more.
  - If `NSApp.isActive == NO`, post a UNUserNotification instead (request authorization on first need) and show the card on next activation.
- [ ] T013 [US3] In src/Timer.m make done rows in the panel orange with "+1" (adds 60 s) and an `arrow.counterclockwise` restart (same `length`). Acting on, or dismissing, the card sets `acked`.

## Phase 6: US4 Lock in on what matters (P1, Lock-in agent)

**Independent test**: quickstart Lock-in step 1.

- [ ] T014 [P] [US4] In src/Tabs.m implement `TweakTabsGroupsSnapshot`, `TweakTabsLock` (collapsed "Locked" group via `ArcTabGroupProperties.collapsed = @YES`) and `TweakTabsRestore`, per contracts/ui.md C1 and research.md R4, reusing `gOwners`, `gDelegates` and `urlString`
- [ ] T015 [US4] Create src/LockIn.m: the footer button adopted into `TabSidebar.FooterOverflowButtonView` (same adopt pattern as T007). Gray `lock` when idle, crimson `lock.fill` on a tinted tile when active and shown, a gray capsule with the time when the timer shelf is tucked (read `daypatch` default `timerShelf`). Implement `TweakLockInAvailable()`.
- [ ] T016 [US4] In src/LockIn.m build the start panel (C2):
  - The goal field uses placeholder "What are you locking in on?".
  - The "LOCK" list shows pinned scripting tabs first (`isPinned`), then `TweakTabsGroupsSnapshot` groups, then "Other tabs".
  - Tapping a row toggles the lock; locked rows show a bell toggle.
  - The 30m · 45m · 1h · 1h 30 segmented control accepts scroll-wheel nudges of ±5 min (range 5–180).
  - The button reads "Lock in · N min".
  - Defaults come from data-model.md LockPicks (per space), with the current tab's group defaulting to open.
- [ ] T017 [US4] In src/LockIn.m start a session:
  - Resolve items into lockedTabs, then write data-model.md LockSession (`restore` first) to `lockin.json`.
  - Call `TweakTabsLock`, save `lockedGroupId`, save LockPicks.
  - Start the 1 s tick (re-gray, shelf, end check) and post `TweakLockInDidChangeNotification`.
  - Implement `TweakLockInShelfStatus`.
- [ ] T018 [US4] In src/LockIn.m gray locked pinned tiles each tick (research.md R5): `TabUI.TabDockItemView`s sorted by (minY, minX) map to pinned scripting tabs in order, using alpha 0.35 plus a CIColorControls saturation-0 filter.

## Phase 7: US5 Locked tabs won't open (P1, Lock-in agent)

**Independent test**: quickstart Lock-in steps 2–4.

- [ ] T019 [P] [US5] In src/Sidebar.m implement `TweakSidebarShowNotice`: swap the pill's text for `lock.fill` plus text in the tint for 2 s, run one C3 shake on the pill, then restore. Return NO if the window has no bar.
- [ ] T020 [US5] In src/LockIn.m add the click blocker (research.md R3a): a local left-mouse-down monitor active only during a session.
  - Find the hit view, then walk up to a `TabCellHostingRootView` (class name contains) or a `TabUI.TabDockItemView`.
  - Rows match the locked title via the row's `FeatheredTruncatingLabel` text. Tiles match via the dock order map.
  - On a match, return nil, then run the C3 shake plus spit-away on that view and show the notice "X is locked · N min" (`TweakSidebarShowNotice`, else our own capsule at the sidebar top), and increment `reach`.
- [ ] T021 [US5] In src/LockIn.m add the bounce-back watcher (R3b): a 0.25 s timer during a session. If the scripting active tab id is in lockedTabs, call `TweakFocusTab(window, previousAllowedTabId)` and show the notice. Track `previousAllowedTabId` whenever the active tab isn't locked.

## Phase 8: US6 Notifications follow the bell (P2, Lock-in agent)

- [ ] T022 [US6] In src/LockIn.m, for locked items with `notify == NO`, inject the Notification stub (research.md R6) via in-process AppleScript `execute` into each of that item's tabs at start, and again when the watcher sees its URL change. Show "Some sites may still notify" under the list.

## Phase 9: US7 End early on purpose, resume after relaunch (P2, Lock-in agent)

- [ ] T023 [US7] In src/LockIn.m build the active panel (C2/C3): ring plus big time, "left · until h:mm", goal, stats (Locked · Notifying · Reached for), "+10 min", and "Hold to end early" with a 5 s linear fill ("Keep holding · N s") that drains with a spring on release.
- [ ] T024 [US7] In src/LockIn.m end a session (timer, or hold completes): `TweakTabsRestore(restore)`, clear the grays, remove the monitor and watcher, play a Glass chime, delete `lockin.json`, and post the notification.
- [ ] T025 [US7] In src/LockIn.m on install, if `lockin.json` exists: resume when `end` is in the future (re-gray, re-arm, no move); otherwise restore and delete. Wait for the browser window and scripting tabs to exist (poll ≤ 45 s, as the probe did).

## Phase 10: Polish (orchestrator)

- [ ] T026 Review both agents' diffs for contract conformance (C1–C4), the calm rule, continuous corners and Reduce Motion
- [ ] T027 Run `bash tests/run.sh` (green) and `bash companion/build.sh`
- [ ] T028 Relaunch Dia once (quit → `DiaPlus --patch` → open), confirm health.json, then run the quickstart checks that can be scripted (AppleScript state queries) and ask the user for the visual ones
- [ ] T029 Update design/IDEAS.md §6 surface table rows for footer timer and lock-in

## Dependencies

- **Order:** Setup (T001–T004) → Foundational T005–T006 → US1 → US2 → US3, all in Timer.m, so they run sequentially in one agent.
- **Lock-in:** US4 → US5 → US6 → US7 (in LockIn.m) run in parallel with the Timer track, after T001. T014 and T019 touch Tabs.m and Sidebar.m only.
- **Polish:** after both tracks.

## Parallel execution

- **Two agents at once:** Timer agent (T005–T013) ‖ Lock-in agent (T014–T025).
- **Within the Lock-in track:** T014 ‖ T019 (different files), then LockIn.m tasks sequentially.

## Implementation strategy

- **MVP:** US1 + US4 + US5. Ship all P1 stories in one build, since a relaunch is expensive for the user.
- **Fallback:** if US5 blocking misbehaves after two debug rounds on the user's report, replace R3 with "redirect a locked tab to a local blocked page" (plan.md fallback).
