# What else DiaPlus could change

Mockups only: no product code behind these yet. The command bar mockups (1–4) are drawn with the shipping `TweakResultsView`, so they look exactly like the bar; small overlays (×, pills, key hints) show what's new. Render them again with `build/shots design` (see `README.md`).

**Feasibility:**
- **Easy:** Dia's scripting interface, Chromium's files, or our own UI.
- **Medium:** hooking a Dia class we've found but don't hook yet.
- **Hard:** no stable hook.

Evidence comes from `Dia.sdef`, `strings` on the Dia binary (Swift class names), and the profile's SQLite files.

## 1. Close tabs from the results: Easy

![Close tabs](ideas/close-tabs.png)

- **An × on "Switch to Tab" rows**, and **⌘⌫ to close the selected tab.** The bar stays open and the row disappears.
- **"Close N tabs from site"** and **"Close duplicate tabs"** rows appear when the results contain more than one tab from a host or the same URL twice. Duplicates get a badge.

**How:**
- AppleScript `close` on the same tab specifier `TweakFocusTab` already uses: `close (first tab of (first window whose id is …) whose id is …)`. In `Dia.sdef` the `tab` class responds to `close` (`close:`).
- The bar's `_tabs` snapshot already has `tabId` and `windowId`.
- Duplicate and per-site counts are a pass over `_tabs` in `query:`.

## 2. Smarter suggestions in the empty state: Easy (one part Medium)

![Empty state](ideas/empty-state.png)

The empty state today lists open tabs. Per space, it could instead show:

| Suggestion | Source | Feasibility |
|---|---|---|
| Sites you usually open at this hour | `History` → `visits.visit_time` grouped by hour of day, for this profile | Easy |
| Recently closed tabs | Dia's own list (`TabList.RecentlyClosedPopoverController`, `recentlyClosedByID`), or Chromium's `Sessions/` files | Medium (Dia's list); Easy but fiddly (session files) |
| Stale tabs ("not opened in 9 days") with an inline Close | Dia tracks `lastActiveDate` on tabs (string in the binary), but scripting doesn't expose it. As a stand-in: last visit time in `History` for the tab's URL | Easy (History stand-in); Medium (real `lastActiveDate`) |
| A download you just finished | `History` → `downloads` table (this profile; 41 rows on this Mac) | Easy |

The profile fix in this branch matters here: every one of these reads the **focused space's** profile folder.

## 3. Search preferences per space: Easy

![Keyword search](ideas/search-keyword.png)
![Scoped search](ideas/search-scope.png)

**A default engine per space:**
- Already true now: `loadSearchTemplate` reads the focused profile's `Preferences` → `default_search_provider`.
- A settings pane could override it per space.

**Keyword prefixes:**
- Typing `yt cats` turns `yt` into a token and searches that engine.
- The keywords come from the profile's `Web Data` → `keywords` table, which already holds `google.com`, `duckduckgo.com`, `bing.com`, `perplexity.ai` and any engines the user added.
- ⇥ after a keyword confirms it, as in Chrome.

**Scope prefixes:**
- `@tabs`, `@history`, `@bookmarks` and `>commands` limit the results to one source.
- Chromium already ships `@bookmarks` and `@history` keywords (they're in `keywords`), so the names match what Chrome users expect.

**Ranking weights:** the `add(list, minMatch, weight, prefixBonus)` constants in `query:` could get a small "Results" settings pane, for example "prefer open tabs over history".

## 4. Downloads in the bar: Easy

![Downloads](ideas/downloads.png)

- Typing `dl` (or a file name) lists recent downloads with their size and age, and a failed one offers a retry.
- ↩ opens the file and "Show in Finder" reveals it.
- **Source:** `History` → `downloads` (`target_path`, `total_bytes`, `end_time`, `state`).
- **Actions:** `NSWorkspace` `openURL:` and `activateFileViewerSelectingURLs:`.
- **Retry** is the only Medium part: either hook `DownloadsButton.DownloadController`, or reopen the source URL.

## 5. Sidebar utilities: Medium

![Sidebar ideas](ideas/sidebar.png)

| Idea | What we know | Feasibility |
|---|---|---|
| Space summary header ("14 tabs · 3 stale · 2 sleeping") | We already hook `TabSidebar.SidebarContainerRootView` (the sidebar URL bar). Counts come from scripting; "sleeping" needs Chromium's discarded state | Medium |
| Age badge on tab rows | Rows are cells in `TabList.TabListView` (`TabListCollectionViewLayout`). We'd add a subview per cell, with age from `lastActiveDate` or History | Medium: cell classes are Swift and renamed between builds; `TweakFindClass` handles the hash suffix |
| "Sleeping" badge | Chromium discards tabs (`discarded` strings); Dia's `cleanTabs*` feature closes inactive tabs on a threshold (`cleanTabsInactivityThresholdChanged`) | Hard to read reliably per row |
| Hover quick-close | Dia already has `SidebarCellButtonCloseContentView` on hover; this is mostly an Arc-style "always on hover" tweak | Medium |
| Per-group "Close all" | Dia already has `TabList.TabListSeparatorCloseAllButton`, so its separators can close everything. A group header version: hook `TabListSectionHeaderView`, then close the group's tabs via scripting | Medium |

## 6. Every surface DiaPlus can and can't change

| Surface | Today | How it can change | Notes |
|---|---|---|---|
| Top bar (URL, back/forward) | Hidden or moved (`NavBar.m`) | Hook `NavigationBar.NavigationBarView` | Done |
| Sidebar | URL bar, nav buttons (`Sidebar.m`) | Hook `TabSidebar.*`, `TabList.*` | Row badges are Medium (§5) |
| Command bar (⌘T/⌘L) | DiaPlus's own window | Our own window | Everything in §1–4 is ours to change |
| Dia's own command bar | Re-anchored (`Palette.m`) | Hook `BoostCommandBar.*` | Its suggestions come from Dia's services, so it's limited |
| New tab page | `dia://` page | Injected JS or redirect | No native view to hook; the command bar replaces it |
| Settings | DiaPlus pane (`Preferences.m`) | Our own view in Dia's Settings | Done |
| Downloads | Dia's button and popover | Hook `DownloadsButton.DownloadsMenuPopover` / `DownloadItemView`, or show them in the bar (§4) | The bar is Easy, the popover is Medium |
| Context menus | Untouched | `NSMenuDelegate` swizzle on Dia's menus | Medium; Chromium page menus are separate |
| Keyboard shortcuts | Extra shortcuts (`Shortcuts.m`) | Local event monitor plus menu key equivalents | Done |
| Tab groups and spaces | AI organize, sort/group (`Tabs.m`) | Scripting (`move`, `focus`) plus `ArcTabGroupProperties` | Done |
| Web content | Untouched | AppleScript `execute` (JS in a tab) | Per-page JS works, but not as an extension |

## Suggested order

1. Close tabs from results (§1): small, and it removes the most common trip to the sidebar.
2. Downloads and keyword search (§3–4): read-only SQLite, the same pattern as history.
3. Empty-state suggestions (§2), starting with the History-based parts.
4. Sidebar badges (§5): only after deciding they're worth a per-build class lookup.
