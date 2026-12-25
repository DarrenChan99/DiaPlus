# Research: Drag to group

## R1. How does Dia's sidebar draw and drag tabs?

- **Finding**: The sidebar is the `TabSidebar` Swift module (`SidebarViewController`, `SidebarRootView`, `PagingContainerViewController` with `PageHostingView`), i.e. SwiftUI hosted in AppKit. Tab rows are not individual AppKit views we can name. The binary also contains `ARCUI.ArcOnDragRepresentable.DraggableView` (an NSView bridge for drags) and symbols `tabDrag`, `onDragBegan`, `onDragEntered`, `onDragExitedOrEnded`, `onDragSessionEnded`.
- **Decision**: Observe at the AppKit layer, which every SwiftUI drag goes through:
  - `-[NSView beginDraggingSessionWithItems:event:source:]` → session start, source class, pasteboard.
  - The source class's `draggingSession:movedToPoint:` / `draggingSession:endedAtPoint:operation:` (hooked lazily the first time a source of that class appears) → moves and release.
- **Alternatives**: Hooking SwiftUI `DropDelegate`s (Swift, mangled, version-fragile); global NSEvent monitors (they don't fire during a drag session's tracking loop).

## R2. Which tab is under the cursor?

- **Decision**: `[hostingView accessibilityHitTest:screenPoint]` → SwiftUI exposes per-row AX elements with `accessibilityFrame` and a label (tab title). The frame gives the row rect for the middle-band test and the highlight overlay.
- **Mapping to a tab**: At drag start take one `TweakTabsGroupsSnapshot` + loose-tab list (title, URL, session id). Map AX label → session id by title; if titles collide, treat as ambiguous → no merge.
- **Alternatives**: Row index from y-position (breaks with groups and scroll); pasteboard of target (doesn't exist).
- **Probe must confirm**: AX labels are present per row and match tab titles; the dragged tab is identifiable (pasteboard string/URL, or AX element under the mouse-down point).

## R3. Creating the group in the right place

- **Decision**: After Dia's own drop finishes (next runloop turn after `endedAtPoint`), call `createGroup(browser, delegate, [target, dragged], title, …)`. Tabs.m's header documents that grouping lays tabs out in the given order at the first tab's position, so the group lands where the target was regardless of any reorder Dia just did.
- **Alternatives**: Cancelling Dia's drop (needs swallowing SwiftUI drop handling; risky).

## R4. Middle band

- **Decision**: Middle 50% of the row's height (`0.25 ≤ f ≤ 0.75`). Tuned as one constant during manual testing.

## R5. Group title

- **Decision**: Same host (lowercased, leading `www.` stripped, same rule as `hostOf` in Tabs.m) → that host; else `@""` (Dia's unnamed group).

## R6. Fallback ("Group with…")

- **Decision**: Only if R1/R2 fail. A command-bar source in `CommandSources.m` listing loose tabs; picking one calls `TweakTabsMerge(window, current, picked)`.

## Probe results (2026-12-14, one relaunch, 14 drags)

- **Seams**: Every sidebar tab drag is AppKit, not SwiftUI. `TabList.TabListView` is both the drag source (`beginDraggingSessionWithItems:event:source:` with itself as source) and the drop target (`draggingEntered:/Updated:/performDragOperation:/draggingEnded:` all fire). `performDragOperation:` returns 1 for normal drops (op=16 move), 0 when rejected.
- **Dragged tab**: pasteboard `company.thebrowser.TabID` = tab UUID (plus `company.thebrowser.BrowserContextID` = profile JSON).
- **Row under cursor**: `NSView hitTest:` gives per-row AppKit views: `TabUI.TabContentView` (loose/grouped tab rows), `TabUI.TabDockItemView` (pinned tiles), `TabUI.TabGroupCellView` (group header), `TabList.NewTabCellView`, `ARCUI.FlippedView` (empty list area), a private `TabHighlightView`.
- **AX**: `accessibilityHitTest:` only returns the window (no per-row elements without an AX client), so R2's AX plan is **dropped**; use view hit-testing instead.
- **Open (resolved in implementation, logged on first build)**: (a) pasteboard TabID == scripting `tabId` (LockIn's key); (b) how a `TabContentView` names its tab (title label text or a Swift ivar). Mapping to session id then follows LockIn's tabId → URL → `sessionIdByURL` route; ambiguous → no merge.
- **Mapping gap**: snapshot resolved only 7 of 21 script tabs to session ids (URL route), so the tabId → URL → sid route may miss many loose tabs.
- **Static follow-up (otool -ov)**: `TabUI.TabViewModel` and `TabUI.TabController` carry a `tabID` ivar; `TabGroupCellView` has `viewModel` + `isDropTargetHighlighted` (Dia already highlights group headers as drop targets). Row → tab likely via a cell's view model.
- **Native features found in Dia's strings**: a menu item "Move the selected tabs into a new tab group" (multi-select tabs → New Tab Group), a toggle "creates tab groups when opt-shift-clicking Tabs", and "cmd-clicking links creates tab groups".
- **Decision**: PENDING. Target-row identity and session-id coverage are unproven; native multi-select grouping may already meet the need. Ask the user before a round-2 probe.
