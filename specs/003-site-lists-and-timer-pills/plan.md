# Implementation Plan: Site lists and timer pills

**Branch**: `feat/local-agent-tabs` (feature dir `003-site-lists-and-timer-pills`) | **Date**: 2026-12-13 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/003-site-lists-and-timer-pills/spec.md`

## Summary

This feature reworks the 002 footer and adds URL-based blocking.

1. **Timer footer.** Items get a persisted `hidden` flag with an eye toggle in the panel.
   - The footer shows up to two stacked gray pills: the soonest shown timer and the newest shown stopwatch.
   - With nothing shown, it shows the plain glyph.
   - Removed: the Now shelf, the "Show in sidebar" switch, the `daypatch.timerShelf` default and all footer orange.
2. **Popover pointer.** All three footer popovers hide the anchor arrow.
3. **Lock button.** While a session runs, it is always a compact crimson capsule with the time left. With no session, a crimson dot shows while any site list is on.
4. **Site lists.** Named Block or Only-allow domain lists stored in `lockin-sites.json`. A list can be attached to a session (stored in `lockin.json`) or switched always-on. A 0.25 s watcher checks every window's active tab against `TweakFocusVerdict` and turns blocked pages away: back first, then `about:blank`, with the crimson notice.

All decision logic is pure Foundation code with assert tests:
- `TweakTimerFooterPick` in `TimerParse.m`
- `TweakFocusDomain` and `TweakFocusVerdict` in the new `FocusRules.m`

## Technical Context

**Language/Version**: Objective-C (ARC), clang, as in all of `src/`.

**Primary Dependencies**: AppKit and QuartzCore. Nothing new.

**Storage**: `~/Library/Application Support/diaplus/`:
- `timers.json` (+ `hidden` per item)
- `lockin.json` (+ `siteLists` ids)
- `lockin-picks.json` (+ `site` picks)
- `lockin-sites.json` (new)

**Testing**: `tests/run.sh`:
- `tests/timer_parse.m` gets cases for the footer pick.
- New `tests/focus_rules.m`.
- Manual checks follow `quickstart.md` after one Dia relaunch.

**Target Platform**: macOS 14+ arm64, Dia 1.58.x via `daypatch.dylib`.

**Project Type**: Injected dylib patch.

**Performance Goals**:
- The site watcher runs at 0.25 s only while the active set is non-empty. Each tick does one KVC URL read per browser window, with no AppleScript.
- The timer clock stays at 1 s.

**Constraints**:
- Never close a tab.
- Guard every private key (`shouldHideAnchor`) and Dia class lookup with a no-op fallback.
- `-Wall -Werror`.

**Scale/Scope**:
- **New:** `src/FocusRules.{h,m}`, `tests/focus_rules.m`.
- **Edited:** `src/Timer.m` (net deletion: shelf and switch), `src/TimerParse.{h,m}`, `src/LockIn.m`, `src/Downloads.m` (one line), `src/Common.h`, `tests/timer_parse.m`, `tests/run.sh`.

## Constitution Check

N/A: `.specify/memory/constitution.md` is the unfilled template. `CLAUDE.md` and project conventions apply instead:
- one file per patch
- `TweakHook` / `TweakFindClass` with health checks
- a graceful no-op
- no new dependencies

**Pre-design:** pass. **Post-design re-check:** pass. FocusRules is a Foundation-only helper like TimerParse, not a patch.

## Project Structure

```text
specs/003-site-lists-and-timer-pills/
├── spec.md  plan.md  research.md  data-model.md  quickstart.md
├── contracts/ui.md
└── tasks.md

src/
├── FocusRules.h/.m  # NEW pure: TweakFocusDomain, TweakFocusVerdict
├── TimerParse.h/.m  # + TweakTimerFooterPick
├── Timer.m          # pills, eye toggle, no shelf/switch/orange footer, arrowless popover
├── LockIn.m         # capsule-only active look, dot, Sites section + editor, site watcher, session siteLists
├── Downloads.m      # arrowless popover
└── Common.h         # #import "FocusRules.h"
tests/
├── run.sh           # + focus_rules
├── timer_parse.m    # + footer pick cases
└── focus_rules.m    # NEW
```

**Structure Decision**: The timer track (Timer.m, TimerParse) and the site-list track (LockIn.m, FocusRules) touch disjoint files except for `tests/run.sh` and `Common.h`, which the orchestrator edits first. Two implementers can run in parallel.

## Complexity Tracking

| Choice | Why | Simpler alternative rejected because |
|---|---|---|
| Back, then `about:blank` (two steps) | Back keeps your place when you clicked a link into a blocked site | Blank-only loses the page you came from; back-only loops or no-ops on a fresh tab |
| Watcher checks all windows | A second window or another space would otherwise bypass the list | Session window only is the 002 behavior and is trivially bypassed |
