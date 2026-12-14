# Research: Timer and lock-in

Evidence comes from two live probes on Dia 1.58.0 (91297) on 2026-12-13 (see the spec's spike table) and from reading `src/`.

## R1. Footer slots
- **Decision:** hook `-layout` of `DiaLibrary.LibraryButtonView` (left, "Chats") and `TabSidebar.FooterOverflowButtonView` (right, "Recent tabs"). Each calls an `adopt(host)` that adds our button over `host.bounds` and hides Dia's subviews, exactly like `Downloads.m adopt()`.
- **Rationale:** it's proven by the downloads button. Dia keeps the frame and show/hide logic. `Privacy.m` also hooks the *footer* layout, but only un-hides `LibraryCellView` and `Personalization.*` etc., so it doesn't fight us.
- **Alternatives:** inserting new views into `SidebarContainerFooterView` was rejected because Dia lays out its own subviews and would overlap ours.
- **Note:** the host frames are narrow (16×38 / 16×41). Our button may draw wider than the host (`clipsToBounds = NO` on the host). The tucked capsule (64 pt) extends inward toward the space dots. Both hosts must set `clipsToBounds = NO`, and the host's superview (the footer) too.

## R2. Now shelf placement
- **Decision:** add the shelf as a subview of `TabSidebar.SidebarContainerRootView` (found as the footer's ancestor), positioned directly above the footer's frame, overlaying the tab list's bottom edge. The list scrolls under it; a 12 pt gradient fade sits above the shelf.
- **Rationale:** no change to Dia's list geometry, so nothing can desync.
- **Alternative:** shrinking Dia's list was rejected because it fights Dia's layout and the `Sidebar.m` URL row logic.

## R3. Blocking a tab switch (spike 1)
- **Decision:**
  - **(a) Click path:** an `NSEvent` local monitor for left-mouse-down. If the hit view sits inside a tab row (`TabList…TabCellHostingRootView`, matched by class-name containing `TabCellHostingRootView`) or a `TabUI.TabDockItemView` whose tab is locked, return nil (the event is swallowed), shake that view and show the pill notice.
  - **(b) Everything else:** a 0.25 s watcher compares the scripting active tab id against the locked set. On a hit it calls `TweakFocusTab(prev)` and shows the notice.
- **Row → tab identity:**
  - **Rows:** use the title text of the row's `ARCUI.FeatheredTruncatingLabel` (the row's text), compared with the locked tabs' scripting titles. Duplicate titles mean we may over-block; that's acceptable.
  - **Dock tiles:** pinned scripting tabs in order map to `TabDockItemView`s sorted by (minY, minX).
- **Rationale:** `-[ArcWebContents activateTab:]` never fired for clicks or script focus. Synthetic clicks on rows do switch tabs, so clicks go through normal AppKit dispatch.
- **Fallback (not built):** navigate locked tabs to a local blocked page and restore their URL afterwards.

## R4. Moving and restoring (spike 2)
- **Decision:**
  - **Lock:** `browser:createTabGroupWithSessionIds:properties:` with title "Locked" and `collapsed = @YES` (`ArcTabGroupProperties.collapsed`, NSNumber).
  - **Restore:** `addTabsToGroupWithId:` to the original group id for previously-grouped tabs, then `removeTabsFromGroupWithSessionIds:` for previously-loose ones.
- **Rationale:** the probe showed exact restoration of group membership, in-group order and sidebar order.
- **Mapping:** scripting tabs (tabId, URL, title) ↔ web contents (sessionId) by URL, as `Tabs.m withLooseTabs` does. URLs open in more than one tab are skipped if ambiguous.

## R5. Graying pinned tiles (spike 2)
- **Decision:** on each 1 s tick while locked, set `alphaValue = 0.35` and `contentFilters = @[CIColorControls(saturation 0)]` (with `layerUsesCoreImageFilters = YES`) on the `TabUI.TabDockItemView`s of locked pinned tabs. Clear them on end.
- **Rationale:** the probe showed that Dia doesn't reset alpha or filters on its views. Re-applying each tick covers view recycling.

## R6. Notifications (spike 3, fallback)
- **Decision:** for locked items with the bell off, run AppleScript `execute` in that tab with JS that replaces `window.Notification` with a stub whose `permission` is "denied" and `requestPermission` resolves "denied". Re-inject on each navigation of a locked tab (the watcher checks URL changes).
- **Limitation:** service-worker pushes aren't covered. The panel shows "Some sites may still notify" under the list.
- **Not done:** injecting into the Alerts helper (needs re-signing a separately signed, sandboxed helper).

## R7. Timer parsing
- **Decision:** a hand-written tokenizer in `TimerParse.m` (Foundation only). The grammar is in `data-model.md` → TimerParseResult. In short:
  - **Durations:** `25` (minutes), `25m`, `1h15`, `1h 15m`, `90s`, `M:SS` (kitchen-timer minutes:seconds), `H:MM:SS`.
  - **Clock times:** `4pm`, `4:30pm`, `4 pm`, `16:00` / `09:00` (hour ≥ 13 or a leading zero), `noon`, `midnight`.
  - **Day words:** `tomorrow`, `tmrw`, `tmr`.
  - **Name:** any remaining words.
  - **Preview:** the field always shows the reading, so an ambiguous input is visible before ↩.
- **Rationale:** `NSDataDetector` is too loose (it turns "4" into dates) and gives no "passed" semantics.

## R8. Sound and alerts
- **Decision:** `[NSSound soundNamed:@"Glass"]` at 0:00, then once more 60 s later if not acknowledged.
  - **Dia not frontmost:** a `UNUserNotificationCenter` request (asking for authorization on first need). If it's denied, sound only.
- **Rationale:** spec FR-005.
