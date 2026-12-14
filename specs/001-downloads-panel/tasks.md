---
description: "Task list for the DiaPlus downloads button and panel"
---

# Tasks: DiaPlus downloads button and panel

**Input**: Design documents from `/specs/001-downloads-panel/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ui.md, quickstart.md

**Tests**: Not requested. Verification is `tests/run.sh` (compile with `-Wall -Werror`) plus the manual scenarios in `quickstart.md`. Drag and drop can't be automated inside Dia.

**Organization**: grouped by user story. US1 and US2 share the same button, so US2's button and panel come first in practice (see Dependencies).

## Format: `[ID] [P?] [Story] Description`

## Phase 1: Setup

- [X] T001 Declare `void TweakDownloadsInstall(void);` and `BOOL TweakDownloadsAvailable(void);` in src/Common.h
- [X] T002 Create src/Downloads.m with the header comment, `#import "Common.h"`, `#import "CommandSources.h"`, `<objc/runtime.h>`, `<sqlite3.h>`, `<sys/stat.h>`, and empty `TweakDownloadsInstall` / `TweakDownloadsAvailable` (returns `TweakFindClass(@"_TtC10TabSurface", @"DownloadsButtonView") != nil`)

## Phase 2: Foundational (blocks all stories)

- [X] T003 One-off probe in src/Downloads.m (removed in T024): in `TweakDownloadsInstall`, `NSLog` the superclass of `DownloadsButton.DownloadsMenuPopover` (`class_getSuperclass`), whether `…ClickjackingProtectionOverlay` resolves via `TweakFindClass(@"_TtC15DownloadsButtonP", @"ClickjackingProtectionOverlay")`, and, in a temporary `layout` hook on `TabSurface.DownloadsButtonView`, its subview classes and frame. Build, patch and relaunch Dia, read the log with `log show --last 2m --predicate 'eventMessage CONTAINS "[daypatch]"'`, and record the findings in research.md R2/R3
- [X] T004 Implement the history reader in src/Downloads.m: `static NSArray<NSDictionary *> *readDownloads(NSString *profileDir)` running the query from data-model.md (immutable=1 read-only URI, same pattern as src/CommandSources.m:385). Map each row to the fields `Download.id`, `Download.path`, `Download.partialPath`, `Download.total`, `Download.state` and `Download.finished` as defined in data-model.md. Skip rows with an empty `Download.path`
- [X] T005 Implement the change detector in src/Downloads.m: per profile dir, keep `historyMTime` (data-model.md `PanelSnapshot.historyMTime`); `refreshIfNeeded` calls `stat()` on `<profileDir>/History` and re-runs `readDownloads` only when the mtime changed. Compute `Download.exists` (data-model.md) on each refresh and `Download.received` (data-model.md) on every tick for in-progress rows
- [X] T006 Add a 1 s main-run-loop `NSTimer` (tolerance 0.3) in src/Downloads.m that runs `refreshIfNeeded` for the profiles of windows that have a DiaPlus button, and posts an internal notification when `PanelSnapshot.downloads` or `PanelSnapshot.activeCount` (data-model.md) changes

**Checkpoint**: the reader returns the same top 20 rows as `sqlite3 "file:…/History?immutable=1" "select … limit 20"`.

## Phase 3: User Story 2 - See and open recent downloads (Priority: P1) 🎯 MVP

**Goal**: our button in Dia's spot, opening a clean panel of recent downloads.

**Independent Test**: quickstart Q1–Q3, Q7, Q8.

- [X] T007 [US2] Implement `TweakDownloadsButton : NSView` in src/Downloads.m per contracts/ui.md "Button": `arrow.down.circle` 13 pt glyph, hover fill on `mouseEntered:`, press scale 0.94 on `mouseDown:` (feedback on pointer-down), action on `mouseUp:` inside bounds, accessibility role/label
- [X] T008 [US2] Hook `-[TabSurface.DownloadsButtonView layout]` in src/Downloads.m with `TweakHook`: after the original, ensure one `TweakDownloadsButton` subview (associated object) sized to bounds and on top, and hide Dia's other subviews (`hidden = YES`, re-applied every layout) using what T003 found
- [X] T009 [US2] Implement `TweakDownloadRowView : NSView` in src/Downloads.m per contracts/ui.md "Row": 48 pt, Finder icon via `NSWorkspace iconForFile:` (fall back to `iconForContentType:`) at 32 pt, name 13 pt medium with middle truncation, status 11 pt secondary. Status text follows the data-model.md display-state table (complete / missing / cancelled / failed), with `missing` drawn at 45% opacity
- [X] T010 [US2] Add hover highlight and trailing `magnifyingglass` reveal button to `TweakDownloadRowView` in src/Downloads.m. Click on the row opens the file (`NSWorkspace openURL:`); the reveal button calls `activateFileViewerSelectingURLs:`. Both are disabled unless display state is `complete`
- [X] T011 [US2] Implement the panel in src/Downloads.m: a `NSViewController` in an `NSPopover` (`behavior = NSPopoverBehaviorTransient`), 340 pt wide, with a header "Downloads", a vertical `NSStackView` of rows in an `NSScrollView` (max height 420), the empty state "No downloads yet", and the footer buttons "Downloads folder" (opens `~/Downloads`) and "Show all" (opens `chrome://downloads` through the same AppleScript new-tab path the command bar uses in src/CommandSources.m)
- [X] T012 [US2] Wire the button action in src/Downloads.m: resolve `TweakProfileDirFor(button.window)`, force a refresh, show the popover relative to the button's bounds (`NSRectEdgeMaxY` when the button is in the sidebar's top half, else `NSRectEdgeMinY`), and toggle it closed on a second click. Reload rows when the change notification from T006 fires while open
- [X] T013 [US2] Keyboard in src/Downloads.m: the panel's view controller handles ↑/↓ (selection), ↩ (open), ⌘↩ (reveal) and Esc (close) per spec FR-008
- [X] T014 [US2] Add `@"Downloads panel": @(TweakDownloadsAvailable())` to the checks dictionary in src/Health.m, and call `TweakDownloadsInstall();` after `TweakSidebarInstall();` in src/DayPatch.m

**Checkpoint**: quickstart Q1–Q3, Q7 and Q8 pass. Dia's own button is not visible.

## Phase 4: User Story 1 - Drag out without breaking the window (Priority: P1)

**Goal**: drag files out through DiaPlus's own session, and Dia's popover and overlay can never block clicks.

**Independent Test**: quickstart Q5, Q6.

- [X] T015 [US1] Make `TweakDownloadRowView` an `NSDraggingSource` in src/Downloads.m (research.md R7): start `beginDraggingSessionWithItems:event:source:` after a 4 pt drag threshold in `mouseDragged:`, using an `NSDraggingItem` with the file `NSURL` as pasteboard writer and the Finder icon as image. `sourceOperationMaskForDraggingContext:` returns Copy outside the app and None inside. Only rows whose display state is `complete` (data-model.md) can drag
- [X] T016 [US1] Hook `-[DownloadsButton.DownloadsMenuPopover showRelativeToRect:ofView:preferredEdge:]` in src/Downloads.m (or the method T003 identified): do not call the original; instead find the window's `TweakDownloadsButton` and open the DiaPlus panel (contracts/ui.md "Dia hooks")
- [X] T017 [US1] Backstop in src/Downloads.m: if the `ClickjackingProtectionOverlay` class resolves, hook its `hitTest:` to return `nil` (research.md R1)

**Checkpoint**: quickstart Q5 and Q6 pass (10 drags including Esc-cancelled ones; every click still works).

## Phase 5: User Story 3 - Watch a download in progress (Priority: P2)

**Goal**: a progress ring on the button and a progress bar in the row.

**Independent Test**: quickstart Q4, Q9.

- [X] T018 [US3] Add the progress ring to `TweakDownloadsButton` in src/Downloads.m per contracts/ui.md "Ring": `CAShapeLayer` 2 pt track + accent stroke, `strokeEnd` = Σ`Download.received` / Σ`Download.total` over in-progress rows (data-model.md), animated with `CASpringAnimation` (damping ratio 1.0, response about 0.3 s, so `mass = 1`, `stiffness = (2π/0.3)²`, `damping = 4π/0.3`), from the presentation value
- [X] T019 [US3] Indeterminate state in src/Downloads.m when any active `Download.total` is 0 (data-model.md): a rotating 25% arc. With `NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion` it pulses opacity (0.4 ↔ 1, 1.2 s) instead
- [X] T020 [US3] In-progress row in src/Downloads.m: replace the status line with a 4 pt progress bar (150 pt) + "x of y MB" (or "x MB" when total is unknown) using `NSByteCountFormatter` and monospaced digits, updating on each tick from T006
- [X] T021 [US3] Completion feedback in src/Downloads.m: when `PanelSnapshot.activeCount` drops (data-model.md), tint the glyph `controlAccentColor` for 1.2 s, then cross-fade back over 200 ms. Update the button's accessibility value ("2 downloading, 40%")

**Checkpoint**: quickstart Q4 and Q9 pass.

## Phase 6: Polish

- [X] T022 [P] Row insert/remove cross-fades over 150 ms in src/Downloads.m (no slides; contracts/ui.md "Motion")
- [X] T023 [P] Age formatting in src/Downloads.m: `NSRelativeDateTimeFormatter` (abbreviated style) for under 24 h, "Yesterday", then a short date. Sizes via `NSByteCountFormatter` (file style)
- [X] T024 Remove the T003 probe logging from src/Downloads.m
- [X] T025 Run `./tests/run.sh` (must pass with `-Wall -Werror`), then build, patch and relaunch per quickstart.md and confirm `"Downloads panel"` is true in `~/Library/Application Support/diaplus/health.json`
- [X] T026 Walk quickstart Q1–Q9 with the user (they perform the drag scenarios Q5/Q6), and fix anything that fails
- [X] T027 [P] Add a "Downloads panel" row to the surfaces table and a §4 note in design/IDEAS.md pointing at design/ideas/downloads-panel.png and specs/001-downloads-panel/

## Dependencies & Execution Order

- **Setup (T001–T002)** → **Foundational (T003–T006)** → **US2 (T007–T014)** → **US1 (T015–T017)** → **US3 (T018–T021)** → **Polish**.
- US1 depends on US2's row view (T009) and button (T007). It is listed P1 because it is the bug fix, and it ships in the same build as US2.
- US3 depends only on T006 and T007, so it can be built right after US2 if US1 is blocked on T003 findings.
- Nearly everything lives in src/Downloads.m, so tasks within a phase are sequential. The only `[P]` tasks are polish tasks touching separate concerns or files.

## Parallel Opportunities

- T027 (design/IDEAS.md) can run at any time after the design is approved.
- T022 and T023 are independent edits to separate functions.
- In practice this is a single-file feature, best done by one implementer in order.

## Implementation Strategy

1. **MVP = Phases 1–4 (US2 + US1)**: our button and panel, with Dia's popover suppressed. This alone fixes the click-blocking bug. Stop and run quickstart Q1–Q3 and Q5–Q8 with the user.
2. **Then US3**: progress ring and live bytes.
3. **Then Polish**, deploy, and update IDEAS.md.
