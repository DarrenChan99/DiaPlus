# Feature Specification: Timer and lock-in footer buttons

**Feature Branch**: `feat/local-agent-tabs` (feature dir `specs/002-timer-and-lock-in`)

**Created**: 2026-12-13

**Status**: Draft (design approved in chat; spikes 0–2 answered on 2026-12-13, spike 3 open)

**Mockups**: `design/ideas/sidebar-footer.png`, `design/ideas/timer-panel.png`, `design/ideas/lockin-panel.png` (generator: `tools/mockups/focus.swift`)

**Input**: User description: "The best spot for the extension items: timers/stopwatches I can see without clicking or tuck away, and a lock-in mode that locks tab groups and pinned tabs so I focus. Apple-grade restraint and motion, SWE-grade depth. Two buttons: timer replaces the morning brief button (bottom left); lock-in replaces the tab-search arrow (bottom right)."

## Design principles

- **One color, one meaning, and only when it matters.** Orange means time. Crimson means lock-in. Blue stays downloads. Color appears only while something is running *and* shown, or for a moment that needs you (a timer finishing). Idle or tucked, everything uses the sidebar's own grays.
- **Show what you'll do next, not options.** Typing a time or tapping a suggestion starts a timer. Starting a lock-in takes one click, because picks are remembered.
- **Squircles everywhere.** Every rounded surface (panels, rows, chips, capsules, buttons) uses continuous corners (`CALayer.cornerCurve = .continuous`). There are no circular-arc rounded rects.
- **Motion is physical and interruptible.** Critically damped springs (damping 1.0, response 0.3 s) start from the presentation value. Bounce is used only for the "rejected" gesture. Reduce Motion swaps every slide, scale or shake for a short cross-fade.
- **Nothing is destroyed.** Lock-in never closes, discards or reorders tabs permanently.

## Placement

| Spot | Today | After |
|---|---|---|
| Sidebar footer, left | Dia's morning brief button | **Timer** button (`timer` glyph) |
| Sidebar footer, right | Dia's ⌄ button, AX label **"Recent tabs"** (recently closed) | **Lock-in** button (`lock` glyph). Recently closed stays reachable through ⌘⇧T and Dia's History menu |
| Above the footer | — | **Now shelf**: running timers and lock-in, shown only while something runs |
| Sidebar header | Downloads (ours) | Unchanged |

Both buttons use the downloads pattern. Dia's view keeps its frame and its show/hide logic, its contents are hidden, and ours sits on top (`src/Downloads.m` `adopt()`).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Start a timer by saying it (Priority: P1)

I click the timer button (or press ⌥⌘T), type `25m`, `tea 4m`, `1:30`, `4pm` or `4pm tmrw`, and press ↩. Or I tap one of my most-used durations or the stopwatch chip. A word in the text names the timer for today. Names are never saved or suggested later.

**V1 scope**: today and tomorrow only. Today is assumed; `tomorrow` / `tmrw` / `tmr` means the next calendar day. Further dates (a calendar picker) are V2.

**Why this priority**: This is the whole point of the timer. Anything slower than typing the time is friction.

**Independent Test**: At 3:00 PM, type `4pm`. The field reads "Today, 4:00 PM" before ↩, and after ↩ a row counts down 59:59. Type `4pm tomorrow`. The field reads "Tomorrow, 4:00 PM".

**Acceptance Scenarios**:

1. **Given** the panel is open, **When** I type a length (`25`, `25m`, `1h15`, `1:30`, `90s`), **Then** the right side of the field shows its plain reading ("25 min") and ↩ starts it.
2. **Given** the time is before 4 PM, **When** I type `4pm`, `4 pm`, `16:00` or `4:00pm`, **Then** it targets 4:00 PM today.
3. **Given** any time of day, **When** I type `4pm tomorrow`, `4pm tmrw`, `tmr 4pm` or `tomorrow 4pm`, **Then** it targets 4:00 PM on the next calendar day.
3a. **Given** I type `tea 4m` or `4m tea`, **Then** the field reads "Tea · 4 min", and the row and done card say "Tea". With no word, the row shows only the time.
3b. **Given** I've used timers before, **Then** the chips show my four most-used durations from the last 30 days, most-used first (defaults 5m · 15m · 25m · 1h until there's history). Clock-time targets ("4pm") don't count toward chips.
4. **Given** the time is 3 PM, **When** I type `9am`, **Then** the field reads "9:00 AM has passed · ↩ for tomorrow". It never jumps a day silently.
5. **Given** text that doesn't parse, **Then** the field shows nothing on the right and ↩ does nothing (the field shakes once).
6. **Given** I tap the stopwatch chip, **Then** a stopwatch starts at 0:00.0 with lap and pause controls.

### User Story 2 - See running timers without clicking, or tuck them away (Priority: P1)

While anything runs, a Now shelf above the footer lists each one as a ring and a monospaced time. With "Show in sidebar" off, the shelf disappears and the footer button becomes a monochrome capsule showing the soonest time.

**Why this priority**: The user asked for this explicitly. Glanceable when wanted, invisible when not.

**Independent Test**: Start two timers. The shelf shows both, ordered soonest first. Turn off "Show in sidebar". The shelf collapses (spring to zero height) and the timer button reads `3:42` in gray. Stop all timers. The button returns to the plain glyph.

**Acceptance Scenarios**:

1. **Given** nothing is running, **Then** no shelf exists and both buttons are plain gray glyphs.
2. **Given** the shelf is shown, **Then** rows are read-only. Clicking one opens the panel scrolled to it.
3. **Given** the shelf is tucked, **Then** no color appears anywhere until a timer finishes.

### User Story 3 - Know a timer finished without being interrupted (Priority: P1)

When a countdown hits zero, a small card rises out of the timer button. Its title is exactly the timer's name ("Tea") or, unnamed, its length ("5 min"). It never uses generated phrasing like "is done" or "is up". The subtitle is "Started 3:13 PM", with ↻ and ✕, the button pulses orange once, and one soft chime plays.

**Independent Test**: Start a 1-minute timer and keep typing in a page. At zero, the card appears and focus stays in the page. Don't touch it. One more chime plays a minute later, then silence. Hide Dia. A macOS notification arrives instead of the card.

**Acceptance Scenarios**:

1. **Given** a timer ends, **Then** the panel does not open and keyboard focus does not move.
2. **Given** I don't acknowledge it, **Then** it chimes exactly twice in total (at 0:00 and +1 min).
3. **Given** I press ↻, **Then** the same length starts again. "+1" adds a minute.
4. **Given** Dia is not frontmost, **Then** a system notification is posted (Dia's notification permission), and the card waits until Dia is in front.

### User Story 4 - Lock in on what matters (Priority: P1)

I click the lock-in button, optionally type a goal, tap rows to lock pinned tabs and tab groups, pick 30m, 45m, 1h or 1h 30, and press "Lock in · 45 min".

**Independent Test**: Lock Social and pinned Slack for 30 minutes. Social's tabs fold into a collapsed "Locked" group, Slack's pinned tile turns gray, and the shelf shows the lock-in row in crimson.

**Acceptance Scenarios**:

1. **Given** I open the panel, **Then** the list shows pinned tabs first, then the space's tab groups, then "Other tabs" (ungrouped). The current tab's group defaults to open. Everything else defaults to last session's picks for this space.
2. **Given** I tap a row, **Then** its lock toggles. Locked rows show a bell (notify) / bell-slash (hold) toggle beside the lock.
3. **Given** I scroll on the duration bar, **Then** the selected length nudges by 5 minutes (shown on the button, for example "Lock in · 40 min").
4. **Given** lock-in starts, **Then** locked group tabs and locked ungrouped tabs move into one collapsed group named "Locked". Locked pinned tabs stay in place but desaturate to 35% opacity.

### User Story 5 - Locked tabs won't open (Priority: P1)

Clicking a locked tab or pinned tile does nothing to the page. The click is rejected in two beats. First the **shake**: the tile does a short horizontal shake (3 oscillations, 6 pt, spring damping 0.4). Then the **spit away**: a small crimson lock pops off the tile (scale 0.6 → 1, 8 pt up, fading out over 350 ms), as if the click were thrown back. Meanwhile the URL pill reads "Gmail is locked · 37 min" for 2 seconds before returning to the URL.

**Independent Test**: While locked in, click Slack's gray tile, a tab inside the Locked group, and a locked tab from ⌘T search. In each case the current page stays put and the pill explains why.

**Acceptance Scenarios**:

1. **Given** a locked target, **Then** the active tab never changes. Clicks are swallowed before Dia sees them; keyboard, menu and scripting paths bounce back to the previous tab (spike 1).
2. **Given** the command bar (⌘T / ⌘L) lists a locked tab, **Then** its row shows a lock, and ↩ on it shakes the row and the bar says "Locked · 37 min".
3. **Given** I open a new tab to a locked tab's site, **Then** it is allowed. Lock-in locks tabs, not the web (out of scope; see Assumptions).

### User Story 6 - Notifications follow the bell (Priority: P2)

During lock-in, a locked item whose bell is off posts no notification. Its notifications are held, and a single summary arrives when lock-in ends ("Held 4 notifications from Gmail"). A locked item with the bell on (Slack) notifies normally, and its gray tile still shows its badge.

**Independent Test**: Lock Gmail (bell off) and Slack (bell on). Send yourself an email and a Slack DM. Only the Slack notification appears. When lock-in ends, the summary appears.

### User Story 7 - End early only on purpose (Priority: P2)

"+10 min" extends the session. "Hold to end early" needs a continuous 5-second press. The fill grows with a linear clock and the label counts down ("Keep holding · 2 s"). Releasing early drains the fill with a spring. There is no confirmation dialog.

**Acceptance Scenarios**:

1. **Given** the session ends (timer or hold), **Then** the Locked group's tabs return to their original groups and order, pinned tiles regain color, held notifications summarize, and one soft chime plays.
2. **Given** Dia quits or crashes mid-session, **Then** on relaunch the session resumes with its original end time, or, if that has passed, ends and restores.

### Edge Cases

- **Timer parsing:** `12am`/`12pm`/`noon`/`midnight` are explicit. `0`/negative input is rejected. Durations over 24 h are rejected with "Up to 24 h" (clock-time targets like `4pm tomorrow` aren't durations and are exempt). Locale uses the system's 12/24-hour setting for display, and input accepts both.
- **Clock changes:** timers store an absolute end `Date`. Sleep, a time-zone change or DST never stretch or shrink a countdown. Clock-time targets ("4pm") keep their wall-clock meaning.
- **Lock-in spans spaces:** lock-in applies to the space it was started in. Other spaces are untouched, and their footer shows the lock-in button plain.
- **A locked tab is closed by a page script or crashes:** it simply drops out of the restore list.
- **New tabs opened during lock-in** are never auto-locked.
- **The Locked group already exists from a crash:** on relaunch with no active session, its tabs are restored using the saved restore map. Without the map, the group is ungrouped in place.
- **Reduce Motion:** shakes become a 150 ms opacity dip, and the shelf and card use cross-fades.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Replace Dia's left footer button (`DiaLibrary.LibraryButtonView`, "Chats") and "Recent tabs" button (`TabSidebar.FooterOverflowButtonView`) in place with DiaPlus timer and lock-in buttons, using the `adopt()` pattern from `Downloads.m`. The class names come from a runtime probe (Spike 0).
- **FR-002**: The timer field parses lengths, clock times, an optional name word and the `tomorrow`/`tmrw`/`tmr` modifier (US1). It always previews the exact result before ↩. Dates beyond tomorrow are out of scope for V1.
- **FR-002a**: Suggestion chips are the four most-used durations (30-day window), plus stopwatch. Names are never persisted.
- **FR-003**: Timers and stopwatches persist as absolute dates in `~/Library/Application Support/diaplus/timers.json` and survive relaunch.
- **FR-004**: The Now shelf shows only while something runs and "Show in sidebar" is on. Otherwise the footer buttons carry the live time in monochrome.
- **FR-005**: When a timer finishes, use the card + one pulse + a two-chime maximum. Use a system notification when Dia isn't frontmost. Never open the panel or move focus.
- **FR-006**: Lock-in picks (pinned tabs, groups, Other tabs, bells, last duration) are remembered per space.
- **FR-007**: Locked group and ungrouped tabs move into one collapsed "Locked" group. A restore map (tab → original group + index) is saved to disk before the move, so the move survives a crash.
- **FR-008**: Locked targets cannot become the active tab (Spike 1). The reject feedback is a shake plus the URL pill message.
- **FR-009**: Locked pinned tiles desaturate in place. They are never removed, so the pinned grid never reflows (Spike 2).
- **FR-010**: Per-item notification hold during lock-in, with a summary at the end (Spike 3).
- **FR-011**: Ending early requires a continuous 5-second press. Extending adds 10 minutes per press.
- **FR-012**: Every rounded surface uses continuous corners. All motion respects Reduce Motion.

### Key Entities

- **Timer**: id, optional name (today only, never reused), kind (countdown, clock-time, stopwatch), start `Date`, end `Date` (countdown/clock), paused-at / accumulated (stopwatch, paused countdown), laps.
- **LockSession**: space id, goal (optional), end `Date`, locked items (pinned tab ids, group ids, `other`), bell per item, restore map, reach count, held-notification counts.
- **DurationUsage**: duration (seconds) → [use dates], pruned to 30 days. Feeds the chips. No names stored.
- **LockPicks**: per space, the last locked items, bells and duration.

## Feasibility spikes *(run first; throwaway code)*

All spikes go into the dylib as a **dormant, file-triggered probe** (the pattern from the downloads work). Installing it does not restart Dia. It runs only after **you** relaunch Dia at a time that suits you and then write a trigger file. No spike closes, moves or focuses your real tabs. Moves are tested on a scratch tab the probe creates and closes.

| # | Question | What is known today | Pass | Fallback if it fails |
|---|---|---|---|---|
| 0 ✅ | Which views are the two footer buttons | **Answered (probe).** Left: `DiaLibrary.LibraryButtonView` (labelled "Chats", doc glyph). Right: `TabSidebar.FooterOverflowButtonView` ("Recent tabs"). Between: `TabSidebar.SpaceSwitcherView`. All inside `TabSidebar.SidebarContainerFooterView` (190×41) | — | — |
| 1 ✅ | Block a tab from becoming active | **Answered (probe).** `-[ArcWebContents activateTab:]` and `-[TabMenuListener activateTab:]` exist but fired for neither a sidebar click nor script focus, so activation isn't hookable there. A synthetic click on a tab row (`TabList…TabCellHostingRootView`) does switch tabs | — | **Chosen:** (a) clicks on locked rows and pinned tiles are swallowed by a local mouse-event monitor before Dia sees them (no flash), which drives the shake; (b) every other path (⌃Tab, menus, scripting) bounces back to the previous tab via `TweakFocusTab` |
| 2 ✅ | Gray, hide or move tabs | **Answered (probe).** Pinned tabs are `TabUI.TabDockItemView` ×8 in `TabSurface.TabDockView`. On Dia views, `alphaValue` 0.35 plus a `CIColorControls` saturation-0 content filter stick (Dia didn't reset them in 2.5 s). Hiding a tab row leaves a gap (the list is a collection view, not `NSTableView`). **Move and restore is exact:** B (from a group) and C (loose) went into "Locked", then back; the group order (a,b) and sidebar order were identical to before. `ArcTabGroupProperties` has `collapsed` | — | **Chosen:** locked tabs move into a collapsed "Locked" group, and pinned tiles desaturate in place. Row hiding isn't used |
| 3 | Hold notifications per site | Web notifications are posted by `Browser Helper (Alerts).app`, which loads ArcCore and calls `UNUserNotificationCenter addNotificationRequest:withCompletionHandler:`. That's hookable, but the helper is a separate, sandboxed process with library validation on and its original signature. Not probed yet | The dylib, injected into a re-signed Alerts helper, sees each request's origin and can drop it, and notification permission survives the re-sign | Page-level only: AppleScript `execute` stubs `Notification` in locked tabs. Service-worker pushes (Gmail and Slack in the background) are not covered, and the panel says so ("Some sites may still notify") |

## Success Criteria *(mandatory)*

- **SC-001**: Starting any timer takes one interaction from an open panel (a chip tap, or typing then ↩). Starting a remembered lock-in takes one click.
- **SC-002**: A countdown's end is accurate to ±1 s after sleeping through it or relaunching Dia.
- **SC-003**: With nothing running, the footer shows no color and no shelf, and is visually indistinguishable in weight from Dia's own controls.
- **SC-004**: During lock-in, 0 locked tabs become active through sidebar clicks, pinned tiles or the command bar (manual check across all three).
- **SC-005**: After lock-in ends or Dia relaunches mid-session, 100% of locked tabs are back in their original groups.

## Assumptions

- Lock-in locks **tabs**, not websites. Typing a locked site's URL in a new tab is allowed. A site blocklist is a separate, later feature if wanted.
- The chime is the system sound "Glass". A sound picker is out of scope.
- Timers are global (not per space). Lock-in is per space.
- Dia's morning brief remains reachable from Dia's own menus. We only remove its footer button.
