# Implementation Plan: Drag to group

**Branch**: `feat/local-agent-tabs` (feature dir `004-drag-to-group`) | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/004-drag-to-group/spec.md`

## Summary

Drop a loose sidebar tab onto the middle of another loose tab and the two become a new Dia tab group.

1. **Phase 0, probe (throwaway).** One `src/DragProbe.m` logs every sidebar drag:
   - the source class and pasteboard types/strings at session start
   - per move: screen point, AX hit element (role, label, frame)
   - at end: release point, operation and the AX element under it
   Labels/URLs are mapped to session ids via `TweakTabsGroupsSnapshot`. One rebuild, one relaunch, user drags, we read the log, then delete the file. **Gate:** if dragged tab and target can't both be identified, Stories 1–2 are dropped and Story 3 ("Group with…" command) is built instead.
2. **Merge (P1).** New `src/DragGroup.m` hooks the same seams the probe proved. While a drag hovers the middle band of a loose tab's row it shows a merge highlight overlay. On release in that band it lets Dia's own drop finish, then calls a new `TweakTabsMerge(window, targetSid, draggedSid)` in Tabs.m. That reuses `createGroup` with order [target, dragged] so the group lands where the target was.
3. **Pure decision logic** in `src/TabMerge.{h,m}` (Foundation only, assert-tested like TimerParse/FocusRules):
   - `TweakMergeBand(fraction)`: is the cursor in the middle band?
   - `TweakMergeAllowed(src, dst)`: both loose, different, not locked
   - `TweakMergeTitle(hostA, hostB)`: shared host or `@""`

## Technical Context

**Language/Version**: Objective-C (ARC), clang, as in all of `src/`.

**Primary Dependencies**: AppKit, Accessibility (`accessibilityHitTest:` on the sidebar's hosting view). Nothing new.

**Storage**: N/A.

**Testing**:
- `tests/run.sh` + new `tests/tab_merge.m` for the pure helpers.
- Probe log check, then manual checks per `quickstart.md` after one Dia relaunch per phase.

**Target Platform**: macOS 14+ arm64, Dia 1.58.x via `daypatch.dylib`.

**Project Type**: Injected dylib patch.

**Performance Goals**: No work outside an active sidebar drag. During a drag, one AX hit-test per moved event (coalesced to ≤ 60 Hz). No AppleScript in the drag path; the snapshot used to map tabs is taken once at drag start.

**Constraints**:
- Never suppress or replace Dia's own drag/drop; we observe, then act after release.
- Guard every private class/selector with a no-op fallback and a Health.m check.
- No layout hooks (the 002 freeze came from layout recursion).
- `-Wall -Werror`.

**Scale/Scope**:
- **New:** `src/DragProbe.m` (Phase 0, deleted after), `src/TabMerge.{h,m}`, `src/DragGroup.m`, `tests/tab_merge.m`.
- **Edited:** `src/Tabs.m` (+ `TweakTabsMerge`), `src/Common.h`, `src/DayPatch.m` (install call), `src/Health.m`, `tests/run.sh`.
- **Fallback only:** `src/CommandSources.m` ("Group with…").

## Constitution Check

N/A: `.specify/memory/constitution.md` is the unfilled template. Project conventions apply: one file per patch, `TweakHook` + health check, graceful no-op, no new dependencies.

**Pre-design:** pass. **Post-design re-check:** pass. TabMerge is a pure Foundation helper like TimerParse; DragGroup is one patch file.

## Project Structure

```text
specs/004-drag-to-group/
├── spec.md  plan.md  research.md  data-model.md  quickstart.md
├── contracts/ui.md
└── tasks.md

src/
├── DragProbe.m      # PHASE 0 ONLY: logs drags, deleted after the probe
├── TabMerge.h/.m    # NEW pure: band, allowed, title
├── DragGroup.m      # NEW patch: drag observation, highlight overlay, merge on release
├── Tabs.m           # + TweakTabsMerge
├── Common.h         # + TabMerge.h import, TweakTabsMerge, TweakDragGroupInstall
├── DayPatch.m       # + install call
└── Health.m         # + drag-group check
tests/
├── run.sh           # + tab_merge
└── tab_merge.m      # NEW
```

**Structure Decision**: Sequential, not parallel. The probe result decides which seams DragGroup hooks, so Phase 0 must finish before Phase 2. TabMerge + tests can be written alongside the probe.

## Complexity Tracking

None.
