# Tasks: Drag to group

**Input**: Design documents from `/specs/004-drag-to-group/`
**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ui.md, quickstart.md

**Tests**: One assert test file for the pure helpers (`tests/tab_merge.m`), per plan.md. Everything else is verified manually per quickstart.md.

## Phase 1: Setup

- [ ] T001 Add `TabMerge.h` import and declare `TweakTabsMerge` and `TweakDragGroupInstall` (signatures in contracts/ui.md C1) in src/Common.h
- [ ] T002 [P] Create src/TabMerge.h and stub src/TabMerge.m with the three C1 functions returning NO / NO / @""
- [ ] T003 [P] Add the tab_merge compile+run step after "focus rules" in tests/run.sh and create tests/tab_merge.m with a failing placeholder main

---

## Phase 2: User Story 0 — Feasibility probe (P0, throwaway) 🚦 GATE

**Goal**: Find out whether dragged tab, hovered tab and release position can be identified (spec FR-000, research R1/R2).

**Independent test**: quickstart.md "Phase 0" passes for all three drags.

- [ ] T004 [US0] Create src/DragProbe.m: hook `-[NSView beginDraggingSessionWithItems:event:source:]` via `TweakHook`; log `begin` with source class, pasteboard types and first string per type (contracts/ui.md C3)
- [ ] T005 [US0] In src/DragProbe.m, on first sight of each source class, hook its `draggingSession:movedToPoint:` and `draggingSession:endedAtPoint:operation:` (add if missing, call through if present); log `move` (rate-limited 100ms) and `end` with screen point, AX hit element role/label/frame from `[window.contentView accessibilityHitTest:]`, and row fraction
- [ ] T006 [US0] In src/DragProbe.m, at `begin` take `TweakTabsGroupsSnapshot` for the window and log the mapped session id for the AX label/URL in each `move`/`end`; install from src/DayPatch.m main-thread block
- [ ] T007 [US0] Build with `./companion/build.sh`, warn the user, relaunch Dia, have the user do the quickstart Phase 0 drags, read the log via a subagent
- [ ] T008 [US0] Record findings (which seams fire, AX label shape, how the dragged tab is identified, row fraction reliability) under "Probe results" in specs/004-drag-to-group/research.md; decide GO (Phase 3) or NO-GO (Phase 5)
- [ ] T009 [US0] Delete src/DragProbe.m and its install line in src/DayPatch.m; `./tests/run.sh` green

**Checkpoint**: GO → Phase 3–4. NO-GO → skip to Phase 5.

---

## Phase 3: User Story 1 — Drop a tab on a tab to make a group (P1) 🎯 MVP

**Goal**: Releasing a loose tab on the middle band of another loose tab creates a group [target, dragged] (FR-001…FR-008).

**Independent test**: quickstart.md Phase 2 rows 1–4, 7, 8.

- [ ] T010 [P] [US1] Write asserts in tests/tab_merge.m: band edges 0.24/0.25/0.75/0.76; allowed rejects nil, NSNull (ambiguous), same sid, `loose` NO, `locked` YES; title for `www.GitHub.com`/`github.com`, different hosts, empty hosts (data-model.md TabMerge inputs)
- [ ] T011 [US1] Implement `TweakMergeBand`, `TweakMergeAllowed`, `TweakMergeTitle` in src/TabMerge.m until tests/tab_merge.m passes (data-model.md TabMerge inputs; host normalisation matches `hostOf` in src/Tabs.m)
- [ ] T012 [US1] Add `TweakTabsMerge(window, targetSid, draggedSid, done)` in src/Tabs.m: fresh `withLooseTabs`, require both sids in `loose`, title via `TweakMergeTitle`, `createGroup(browser, delegate, @[target, dragged], title, …)`; `done(NO)` without change otherwise (contracts/ui.md C1)
- [ ] T013 [US1] Create src/DragGroup.m with `DragState` (data-model.md DragState.window, .draggedSid, .tabs, .targetSid, .highlight) built at drag start using the seams confirmed in research.md "Probe results"; ignore drags where DragState.draggedSid is nil; mark duplicate titles NSNull in DragState.tabs; include Lock-in locked tabs as `locked`
- [ ] T014 [US1] In src/DragGroup.m on move (coalesced ≤60Hz): AX hit-test → row frame + fraction → set/clear DragState.targetSid via `TweakMergeBand` and `TweakMergeAllowed`
- [ ] T015 [US1] In src/DragGroup.m draw/clear the merge highlight overlay per contracts/ui.md C2 (non-interactive view, accent fill/stroke, 0.12s/0.1s fades, Reduce Motion instant)
- [ ] T016 [US1] In src/DragGroup.m on end: remove highlight; if DragState.targetSid set, `dispatch_async` main then `TweakTabsMerge`; reset DragState; no work when no drag is active
- [ ] T017 [US1] Call `TweakDragGroupInstall()` in src/DayPatch.m main-thread block and add a `dragGroup` check (hooks installed) in src/Health.m

**Checkpoint**: Two loose tabs merge in one drag; reorders unaffected.

---

## Phase 4: User Story 2 — Keep building the group (P2)

**Goal**: Native add-to-group still works with no merge highlight (FR-005, FR-007).

**Independent test**: quickstart.md Phase 2 rows 5, 6, 9.

- [ ] T018 [US2] Verify in src/DragGroup.m that grouped tabs, group headers and pinned tiles never resolve to a DragState.targetSid (they are absent from or non-loose in DragState.tabs); fix if the probe showed their AX labels collide with loose tab titles

---

## Phase 5: User Story 3 — Fallback "Group with…" (P3, ONLY on NO-GO)

**Goal**: Command-bar action groups the current loose tab with a picked loose tab (FR-009).

**Independent test**: spec.md US3 acceptance scenarios.

- [ ] T019 [US3] Add T010–T012 (pure helpers + `TweakTabsMerge`) if not already done, then add a "Group with…" source in src/CommandSources.m listing loose tabs except the current one; hidden when the current tab is pinned or grouped; picking calls `TweakTabsMerge(window, current, picked, …)`

---

## Phase 6: Polish

- [ ] T020 `./tests/run.sh` green; `./companion/build.sh`; one Dia relaunch (warn user first); run all quickstart.md Phase 2 rows (or US3 scenarios on NO-GO); tune the band constant in src/TabMerge.m if needed
- [ ] T021 [P] Confirm no layout hooks were added (`grep -n "layout" src/DragGroup.m`) and that no probe code remains (`ls src/DragProbe.m` fails)

---

## Dependencies

- Phase 1 → Phase 2 (probe) → GO: Phase 3 → Phase 4 → Phase 6; NO-GO: Phase 5 → Phase 6.
- T010–T012 don't depend on the probe and may run during Phase 2.
- T013–T016 depend on T008's findings (which seams to hook).

## Parallel examples

- Phase 1: T002 and T003 together.
- During Phase 2: T010 → T011 → T012 alongside T004–T007 (different files).
- Phase 6: T021 alongside T020's relaunch wait.

## Implementation strategy

MVP = Phase 2 GO + Phase 3. Phase 4 is a verification pass. Phase 5 exists only so a NO-GO still ships something useful.
