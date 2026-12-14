# Tasks: Site lists and timer pills

**Input**: `specs/003-site-lists-and-timer-pills/` (spec, plan, research, data-model, contracts/ui.md, quickstart).

**Tests**: assert self-tests for the pure logic (FR/SC-004): `tests/timer_parse.m` and `tests/focus_rules.m`. Everything else is checked manually with quickstart.md, because Dia's UI can't be automated.

**Owners**:
- The orchestrator does Setup and Polish.
- The **Timer agent** does US1 and US2 in Timer.m, TimerParse.* and Downloads.m.
- The **Lock-in agent** does US3–US6 in LockIn.m and FocusRules.*.
- The two agents' files are disjoint.

## Phase 1: Setup (orchestrator)

- [X] T001 Create src/FocusRules.h (Foundation only) declaring `TweakFocusDomain`, `TweakFocusHostMatches` and `TweakFocusVerdict` per contracts/ui.md C1. Add `#import "FocusRules.h"` to src/Common.h. Add an empty-bodied src/FocusRules.m that returns nil/NO, so the build stays green.
- [X] T002 Declare `TweakTimerFooterPick` in src/TimerParse.h per contracts/ui.md C1 and stub it in src/TimerParse.m (sets both outputs to NSNotFound).
- [X] T003 Extend tests/run.sh: build `tests/focus_rules.m` + `src/FocusRules.m` with `-framework Foundation -Wall -Werror -I src`, run it and print `ok   focus rules`. Create tests/focus_rules.m with an empty `main` that returns 0.

## Phase 2: Foundational (pure logic, test-first)

- [X] T004 [P] Write failing asserts in tests/focus_rules.m:
  - **Domain** (`TweakFocusDomain`, data-model.md SiteList.domains): `https://www.Discord.com:443/x?y#z` → `discord.com`, `x.com` → `x.com`, `WWW.X.COM/` → `x.com`, `localhost:3000` → `localhost`, `192.168.1.2` → itself, `hello` / `` / `http://` → nil.
  - **Host matching**: `ptb.discord.com` matches `discord.com`; `notdiscord.com` does not.
  - **Verdict**:
    - a block list blocks `https://discord.com/app`
    - `dia://newtab`, `about:blank` and `file:///x` are never blocked
    - an allow list `[github.com]` blocks `https://news.ycombinator.com` and allows `https://gist.github.com`
    - block beats allow
    - two allow lists form a union
    - an empty allow list blocks nothing
    - the returned value is the list name
- [X] T005 Implement src/FocusRules.m per research.md R7 and contracts/ui.md C1 until T004 passes.
- [X] T006 [P] Add failing footer-pick asserts to tests/timer_parse.m, using data-model.md "Footer pick inputs" (`stopwatch`, `hidden`, `running`, `remaining`, `started`):
  - the soonest of two shown timers wins
  - hidden is skipped
  - paused (`running` NO) is skipped
  - newest stopwatch wins
  - a tie goes to the earliest `started`
  - empty → both NSNotFound
- [X] T007 Implement `TweakTimerFooterPick` in src/TimerParse.m per research.md R2 until T006 passes.

## Phase 3: US1 Calm footer pills (P1, Timer agent) 🎯 MVP

**Independent test**: quickstart steps 1–6 and 8.

- [X] T008 [US1] In src/Timer.m add the persisted `hidden` flag (data-model.md Item.hidden): a property on `TweakTimerItem`, written to the dictionary only when YES, and read back on load.
- [X] T009 [US1] Delete the Now shelf from src/Timer.m (research.md R4): `TweakNowShelf` and its implementation, `shelfDescriptors`, the shelf half of `layoutOverlays`, `aboveFooter` if unused, `shelfOn()`, `kShelfKey`, its `registerDefaults`, and the "Show in sidebar" label and switch with its action. Keep the done card's placement working. If `TweakLockInShelfStatus` now has no callers, remove it from src/Common.h too (the Lock-in agent removes the definition in T015).
- [X] T010 [US1] Rebuild `TweakTimerButton` in src/Timer.m to the C2/C3 pill spec:
  - Replace `TweakTimerMode`, `miniRing` and `capsuleLabel` with two pill views (layer fill plus a 10 pt mono label each).
  - `refreshState` builds descriptors from `gItems`, calls `TweakTimerFooterPick`, and sets pill text with `capsuleText`.
  - `desiredSize`/`placeOverHost`: left-align at host minX. Width = max pill width (≤44). Height 28.
  - Stack layout: 12 pt pills, 2 pt gap, a single pill centered.
  - With no pills, show the 13 pt `timer` glyph in secondary color.
  - Remove orange from `applyColors` and delete `pulse` (and its caller's footer use; keep the chime and card).
  - Pill enter/exit/move uses the existing `springTo`-style helper (damping 1, 0.3 s); Reduce Motion cross-fades.
  - Press feedback on mouse-down. A click anywhere on the button opens the panel.
  - The accessibility value lists the visible pills ("12 minutes left, stopwatch 41 seconds").
- [X] T011 [US1] Add the eye toggle to the panel row in src/Timer.m (C2): a `TweakIconButton` `eye`/`eye.slash` beside restart/remove, visible on hover, and always visible while the item is hidden. Clicking flips `hidden`, saves, and refreshes every button. A hidden row's time label uses `tertiaryLabelColor`.

## Phase 4: US2 Clean popover pointer (P1, Timer agent)

**Independent test**: quickstart step 7.

- [X] T012 [P] [US2] In src/Timer.m `openPanelSelecting:` set `@try { [self.popover setValue:@YES forKey:@"shouldHideAnchor"]; } @catch (...) {}` before `showRelativeToRect:` (research.md R1).
- [X] T013 [P] [US2] Make the same one-line change in src/Downloads.m `openPanel` (line ~618).

## Phase 5: US3 Lock button without the shelf (P1, Lock-in agent)

**Independent test**: quickstart step 9.

- [X] T014 [US3] In src/LockIn.m make the active session always use one capsule look per C2: crimson text and `crimson @ 0.16` fill, `lock.fill` 9 pt, 10 pt mono time, 20 pt tall, right-aligned. Collapse modes to 0 (idle) and 1 (active). Delete `shelfShown()` and `kShelfKey`.
- [X] T015 [US3] In src/LockIn.m delete `TweakLockInShelfStatus` (no callers after T009). Apply the arrowless popover line from T012 in `togglePanel`.

## Phase 6: US4 Site lists in a session (P2, Lock-in agent)

**Independent test**: quickstart steps 11–15.

- [X] T016 [US4] In src/LockIn.m add the site-list store: `loadSites()`/`saveSites()` over `lockin-sites.json`, using the data-model.md SiteList fields (`id`, `name`, `mode`, `domains`, `on`, with their limits), and `activeSiteLists()` per data-model.md "Active set".
- [X] T017 [US4] In src/LockIn.m add the enforcement watcher (research.md R5, R6, R8):
  - `refreshSiteWatcher()` starts or stops a 0.25 s `NSTimer` (tolerance 0.05) depending on whether `activeSiteLists()` is non-empty.
  - `siteTick()` loops over `NSApp.windows` that have `TweakScriptWindowFor`. For each it reads the active tab id and URL (NSString or NSURL) and calls `TweakFocusVerdict`.
  - Turn-away uses data-model.md "TurnAway record": navigate to `about:blank` plus `notice(w, "<host> is blocked · <name>")`, retrying every 1.5 s (revised: Back closes history-less tabs in Dia).
  - Clear the record when the URL is allowed.
  - Call `refreshSiteWatcher()` from install, session start, session end/resume, and every list edit or switch.
- [X] T018 [US4] In src/LockIn.m attach lists to sessions:
  - `launchSession` takes the picked site ids and stores them as `siteLists` (data-model.md Session.siteLists).
  - Allow a session with no locked tabs when `siteLists` is non-empty (FR-015). Skip `TweakTabsLock` when `sids` is empty.
  - `resumeSaved` and `endSessionNow` call `refreshSiteWatcher()`.
  - `savePicks` keeps kind `"site"` items (data-model.md Picks).

## Phase 7: US5 Always-on lists (P2, Lock-in agent)

**Independent test**: quickstart steps 16–17.

- [X] T019 [US5] In src/LockIn.m draw the 5 pt crimson dot on the idle lock button (C2) when any list has `on == YES`. Refresh it on list changes via `refreshButtons()`.

## Phase 8: US6 Create and edit lists (P2, Lock-in agent)

**Independent test**: quickstart steps 10, 14 and 16.

- [X] T020 [US6] In src/LockIn.m add the "Sites" section to the start panel between "Lock" and "For" (C2):
  - Each row has a mode glyph, name, "N sites", a pick checkmark (included in the start items as kind `site`) and an "Always on" mini switch (writes data-model.md SiteList.on, saves, refreshes the watcher and dot).
  - "+ New list" creates a list and opens its editor.
  - While a session is active, show the attached lists read-only in the active state (name plus mode glyph).
- [X] T021 [US6] In src/LockIn.m build the in-popover editor (C2, C3):
  - A ← back button.
  - The name field (data-model.md SiteList.name).
  - Block / Only allow segmented control (SiteList.mode).
  - The domain field: ↩ runs `TweakFocusDomain`; nil or a duplicate shakes the field (SiteList.domains).
  - Wrapping chips with ✕.
  - Two-step "Delete list".
  - Every change saves immediately and calls `refreshSiteWatcher()`.
  - Lists attached to the active session open read-only.
  - The editor slide is symmetric, with a cross-fade under Reduce Motion.

## Phase 9: Polish (orchestrator)

- [X] T022 Run `tests/run.sh`. It must pass `-Wall -Werror`, timer parse and focus rules.
- [X] T023 Grep src/ for `timerShelf`, `TweakNowShelf`, `ShelfStatus` and `orange()` uses in the footer button. Expect none left except the panel and done card.
- [ ] T024 Rebuild the companion and relaunch Dia once (as in 002), then walk quickstart.md steps 1–17 and record the results.
  - 2026-12-13 automated part done: the running Dia loads the 003 dylib, health "Timer button"/"Lock-in button" pass, no hang with the site watcher active. An always-on block of example.com sends a new tab to about:blank and the tab stays open (the first build's Back step *closed* history-less tabs; fixed). Dia's new-tab page has no URL, so Only-allow can't block it. The visual steps (pills, arrow, colors, editor) await the user.

## Dependencies

- Setup (T001–T003) blocks everything.
- T004 → T005 (focus rules) blocks US4–US6.
- T006 → T007 (footer pick) blocks US1.
- US1 and US2 (Timer agent) run **in parallel** with US3–US6 (Lock-in agent).
- Within the lock-in track: T014–T015 → T016 → T017 → T018 → T019 → T020 → T021.
- T009 removes the only caller of `TweakLockInShelfStatus` before T015 deletes it. Both agents compile together at T022.
- Polish runs after both tracks finish.

## Parallel example

```text
Orchestrator: T001–T003
Then in parallel:
  Timer agent:   T006 → T007 → T008 → T009 → T010 → T011 → T012 → T013
  Lock-in agent: T004 → T005 → T014 → T015 → T016 → … → T021
Orchestrator: T022 → T024
```

## Implementation strategy

- **MVP** = Setup + T006–T013 (US1 + US2): fixes the three timer complaints and the pointer.
- **Next**: US3, which is required once the shelf is gone. Ship it together with the MVP.
- **Then**: site lists (US4 → US5 → US6). US4 is usable once one list exists. For an early test, US6's editor can come before US4's session wiring.
