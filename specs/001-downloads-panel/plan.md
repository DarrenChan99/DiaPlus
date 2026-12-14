# Implementation Plan: DiaPlus downloads button and panel

**Branch**: `feat/local-agent-tabs` (feature dir `001-downloads-panel`) | **Date**: 2026-12-13 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/001-downloads-panel/spec.md`

## Summary

Dia's downloads popover can leave the window ignoring every click after a drag-out. Dia's `DownloadsButton` module ships a private `ClickjackingProtectionOverlay` class, which is the likely culprit. DiaPlus will replace the button in place:

- **Our own button.** A DiaPlus button is added inside Dia's `TabSurface.DownloadsButtonView`, so it inherits that view's frame and visibility, and Dia's own subviews are hidden.
- **Dia's popover never shows.** Its `showRelativeToRect:ofView:preferredEdge:` is hooked to open ours instead.
- **Our own panel.** A plain AppKit `NSPopover` reads the profile's `History` → `downloads` table, and drags files out through our own `NSDraggingSource`.
- **Visual language.** It follows Apple's HIG and the `design/ideas/downloads-panel.png` mockup: system font, SF Symbols, Finder icons, 8-pt grid, critically damped motion, and a reduced-motion fallback.

## Technical Context

**Language/Version**: Objective-C (ARC), clang. Same as every file in `src/`.

**Primary Dependencies**: AppKit, QuartzCore, UniformTypeIdentifiers, sqlite3 (already linked). Nothing new.

**Storage**: Read-only: `<profile>/History` (SQLite, opened `immutable=1`, like `CommandSources.m`) and `stat()` on file paths.

**Testing**: `tests/run.sh` (compile with `-Wall -Werror`, plus existing checks), plus the manual scenarios in `quickstart.md`. Drag and drop can't be automated in Dia.

**Target Platform**: macOS 14+ on Apple silicon, inside Dia 1.58.x via `daypatch.dylib`.

**Project Type**: Injected dylib patch (desktop app extension).

**Performance Goals**: Panel opens in under 100 ms. Idle cost is at most one `stat()` per second. No work on the main thread beyond view updates.

**Constraints**:
- Must not leave Dia in a broken state if the classes are missing.
- No polling of SQLite unless the mtime changed.
- Never write to Dia's files.

**Scale/Scope**: One new file (`src/Downloads.m`, about 300 lines), 3 one-line edits, 1 mockup tool.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

N/A: `.specify/memory/constitution.md` is the unfilled template, so no principles are ratified. Project conventions from `CLAUDE.md` and existing code apply instead:
- one file per patch
- `TweakHook` / `TweakFindClass` for hooks
- a health check per hook
- graceful no-op when a class is missing

The design follows all four. **Post-design re-check:** unchanged, passes.

## Project Structure

### Documentation (this feature)

```text
specs/001-downloads-panel/
├── plan.md              # This file
├── research.md          # Phase 0
├── data-model.md        # Phase 1
├── quickstart.md        # Phase 1
├── contracts/ui.md      # Phase 1: the button + panel UI contract
└── tasks.md             # Phase 2 (/speckit-tasks)
```

### Source Code (repository root)

```text
src/
├── Downloads.m          # NEW: button, panel, rows, history reader, Dia hooks
├── Common.h             # + void TweakDownloadsInstall(void); BOOL TweakDownloadsAvailable(void);
├── DayPatch.m           # + TweakDownloadsInstall() in the main-queue install block
└── Health.m             # + @"Downloads panel": @(TweakDownloadsAvailable())

tools/mockups/
└── downloads.swift      # NEW: renders design/ideas/downloads-panel.png

design/ideas/
└── downloads-panel.png  # NEW: the visual to approve
```

**Structure Decision**: a single new patch file, matching `Sidebar.m` and `NavBar.m`. Reader, views and hooks stay in one file because none is reused elsewhere and the whole thing fits in one read. Split it only if it grows past about 500 lines.

## Complexity Tracking

None. No constitution violations, no new dependencies, no new abstractions.
