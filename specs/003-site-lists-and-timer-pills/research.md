# Research: Site lists and timer pills

## R1. Why the popover pointer looks bent

- **Decision**: Hide the anchor with `[popover setValue:@YES forKey:@"shouldHideAnchor"]`, wrapped in `@try`, for the timer, lock-in and downloads popovers.
- **Rationale**: The timer button is the leftmost footer control. A 320 pt popover can't center on it, so AppKit slides the arrow toward the popover's rounded corner, where it merges with the corner curve and reads as misshapen. Arrowless popovers match Control Center and menu-bar extras. The key is private but has been stable since macOS 10.x. The popover still positions relative to the button.
- **Alternatives**:
  - Anchor to `NSRectEdgeMaxX` (open to the right): it covers the page and still bends near the screen edge.
  - A custom borderless panel: a new window class plus key handling, for a cosmetic fix.

## R2. Pill selection rule

- **Decision**: The **timer** slot holds the shown, running, non-stopwatch item with the least `remaining`; ties go to the earliest `started`. The **stopwatch** slot holds the shown, running stopwatch with the latest `started`. Paused and done items never show.
- **Rationale**: This is the user's rule ("the one going off earliest", "usually one stopwatch, show that one"). With show/hide in the user's hands, no manual ordering or drag is needed.
- **Alternatives**: A drag-to-reorder or "pin to footer" radio. More UI, and the hide toggle already lets the user steer the choice.

## R3. Pill geometry in a 28 pt footer

- **Decision**:
  - Each pill: 12 pt tall, 10 pt monospaced-digit medium text, 5 pt side padding, radius 4, continuous corners.
  - Stack: two pills 2 pt apart = 26 pt.
  - Width: fits the text, max 44 pt.
  - Alignment: left-aligned at the host's minX, growing right, away from the spaces bar's left edge. (In the timer slot the spaces bar sits to the right, so the width cap is what keeps the pill clear.)
- **Rationale**: In 002 the 12 pt digits plus glyph plus ring made the tucked capsule about 70 pt wide, running into the spaces bar. Pure digits at 10 pt make `59:59` about 30 pt wide.

## R4. Removing the Now shelf

- **Decision**: Delete `TweakNowShelf`, `shelfDescriptors`, `layoutOverlays`' shelf branch, `shelfOn()`, `kShelfKey` and the switch row. `TweakLockInShelfStatus` stays exported but is now unused by Timer.m, so it is deleted together with its declaration if nothing else calls it.
- **Rationale**: The user chose "number only". Lock-in's status moves onto its own button (spec US3).

## R5. Turning a blocked page away

> **Revised 2026-12-13 after the live test**: Back is dropped. Dia *closes* a tab that goes Back with no history (a fresh tab), which breaks "never close a tab". The watcher now goes straight to `about:blank` and retries every 1.5 s. The original decision is kept below for history.

- **Decision**:
  - First detection on a tab: call `TweakNavBarPerform(w, 0)` (back) and record `{tabId → url, step 1}`.
  - Next tick, if the same tab is still on a blocked URL: `TweakNavigateWindow(w, @"about:blank")` and record step 2.
  - Clear the record when the tab's URL becomes allowed.
  - Show the notice on step 1 only.
- **Rationale**: Back preserves context, and blank guarantees an exit. Both helpers are already used by the nav bar and command bar.
- **Alternatives**:
  - Close the tab: breaks the "never destroy" principle, and no helper exists.
  - Redirect to a local blocked page: `data:` top-level navigations are refused by Chromium unless browser-initiated, and it adds a page to maintain.

## R6. Where the URL comes from

- **Decision**: `TweakActiveTabForWindow(w)` `valueForKey:@"URL"`, accepting either `NSString` or `NSURL`, for every `NSApp.windows` entry where `TweakScriptWindowFor(w)` is non-nil.
- **Rationale**: This is the same KVC path as `scriptTabs` in LockIn.m. It has no AppleScript round-trip and is cheap at 4 Hz.

## R7. Domain matching

- **Decision**: Use `TweakFocusDomain(input)` to normalize: trim and lowercase, add `https://` if there's no scheme, take `NSURLComponents.host`, strip a leading `www.`, and require a dot, or `localhost`, or a valid IP. Matching is `host == d || host hasSuffix:("." + d)`.
- **Rationale**: `NSURLComponents` handles ports, userinfo and IPv6. Matching on a label boundary avoids `notdiscord.com` matching `discord.com`.

## R8. Always-on persistence and the watcher lifecycle

- **Decision**: The `on` flag lives in `lockin-sites.json`. `TweakLockInInstall` loads it and starts the site watcher if the active set is non-empty. Any change to lists, a session start or a session end calls `refreshSiteWatcher()`, which starts or stops the timer.
- **Rationale**: One code path covers session lists and always-on lists, and the watcher is off when nothing is enforced.
