# Research: DiaPlus downloads button and panel

All evidence was gathered on 2026-12-13 against Dia 1.58.0 (`strings` on the binary plus `sqlite3` on the profile).

## R1. Why clicks get blocked

- **Decision**: treat Dia's own popover as the cause and make sure it never opens.
- **Rationale**: `strings Dia` shows `_TtC15DownloadsButtonP33_…29ClickjackingProtectionOverlay` inside the `DownloadsButton` module, next to `DownloadsMenuPopover`, `DownloadItemView` and `DownloadMagnetWindow`. An overlay that swallows clicks and isn't removed when a drag session ends abnormally matches the symptom exactly. The user confirmed it predates DiaPlus.
- **Backstop**: if the overlay class is found at install time, hook its `hitTest:` to return `nil`. It can then never eat clicks even if Dia shows it through another path.
- **Alternatives considered**: fixing Dia's drag in place. Rejected because there's no stable hook into Swift drag-session internals, and the user asked for a replacement anyway.

## R2. Where the button lives and how to replace it "in the exact same spot"

- **Decision**: add our `TweakDownloadsButton` as a subview of `TabSurface.DownloadsButtonView` (`_TtC10TabSurface19DownloadsButtonView`), pinned to its bounds, and hide Dia's subviews.
- **Rationale**: we inherit Dia's frame, layout and show/hide logic for free, with no guessing at positions, and it survives sidebar reflows. Hook its `layout` (and `viewDidMoveToWindow`) the same way `Sidebar.m` hooks `TabSidebar` views.
- **To verify at implementation (task T003)**:
  - the button view's actual subview tree
  - whether hidden subviews stay hidden after Dia re-renders them

  A one-off log in `layout` answers both. Hiding uses `alphaValue = 0` + `hidden = YES` on the subviews, re-applied in `layout`.
- **Alternatives considered**: a sibling view at a copied frame. Rejected: it drifts when Dia animates.

## R3. Suppressing Dia's popover

- **Decision**: hook `-[DownloadsButton.DownloadsMenuPopover showRelativeToRect:ofView:preferredEdge:]`. When the feature is active, don't call the original; open our panel from the window's DiaPlus button instead.
- **Rationale**: `NSPopover+ShowDownloadsMenu.swift` suggests every entry point (click, auto-show on download start) goes through `NSPopover.show…`. Hooking the subclass catches them all in one place.
- **To verify (T003)**: that `DownloadsMenuPopover` is an `NSPopover` subclass (`class_getSuperclass`). If it isn't, hook `DownloadsButtonController`'s show method, found with `class_copyMethodList`.

## R4. Data source

- **Decision**: `<profile>/History`, table `downloads`. Columns: `id, current_path, target_path, start_time, end_time, received_bytes, total_bytes, state, interrupt_reason, mime_type, tab_url`.
- **Rationale**:
  - The command bar already opens this file `immutable=1` read-only (`CommandSources.m:385`).
  - The live profile has 85 rows. Rows carry final paths, sizes and states.
  - `state` follows Chromium's `DownloadState` numbering: 0 = in progress, 1 = complete, 2 = cancelled, 3 = interrupted.
  - `journal_mode` is `delete` (`History-journal` exists, no `-wal`), so the main file's mtime moves on every commit.
- **Alternatives considered**:
  - Hooking `DownloadsButtonViewModel` for live items: Swift-only, so fragile.
  - Watching `~/Downloads`: misses custom locations.

## R5. Live progress

- **Decision**:
  - **Change detection:** `stat()` the `History` file once a second and re-query only when its mtime changes.
  - **Live bytes:** for rows with `state = 0`, `stat()` the row's `current_path` (the `.crdownload` file) each tick and use `st_size` as bytes received. Take `total_bytes` from the database; 0 means unknown, which gets an indeterminate ring.
- **Rationale**: Chromium writes `received_bytes` to history only at intervals, but the `.crdownload` file grows continuously. Two `stat()` calls a second is negligible.
- **To verify (quickstart Q4)**: with one download over 100 MB, the ring moves smoothly.

## R6. Profile vs space

- **Decision**: resolve the folder with the existing `TweakProfileDirFor(window)`.
- **Rationale**: Dia spaces don't map one-to-one to Chromium profile folders (only `Default` and `Profile 1` exist). Downloads are recorded per profile, so the spec says "per profile".

## R7. Drag-out without Dia's machinery

- **Decision**: rows implement `NSDraggingSource`. A drag begins with `beginDraggingSessionWithItems:` using an `NSDraggingItem` whose pasteboard writer is the file `NSURL`, and whose image is the Finder icon. `draggingSession:sourceOperationMaskForDraggingContext:` returns Copy for outside the app and None inside.
- **Rationale**: this is the stock AppKit path. No overlays or extra windows, and it ends cleanly on drop or cancel.

## R8. Visual and motion language (apple-design)

- **Decision**:
  - **Surface:** `NSPopover` (system material, arrow anchored to the button), so the panel originates from its trigger.
  - **Type:** 13 pt medium names, 11 pt secondary status, with tracking left to the system font.
  - **Rows:** 48 pt rows on an 8-pt grid, 32 pt Finder icons, the hover highlight on mouse-down/enter with no delay, and 6 pt continuous-corner selection.
  - **Motion:** the ring animates progress with a critically damped spring (response 0.3). With `accessibilityDisplayShouldReduceMotion` there's no indeterminate spin; it pulses opacity instead.
  - **Feedback:** completion causes a brief tint of the button glyph (status feedback), with no sound.
- **Rationale**: system components get vibrancy, dark mode, increased contrast and reduced transparency for free. Custom drawing is limited to the ring and rows.
