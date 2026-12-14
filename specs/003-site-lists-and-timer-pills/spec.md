# Feature Specification: Site lists and timer pills

**Feature Branch**: `feat/local-agent-tabs` (feature dir `specs/003-site-lists-and-timer-pills`)

**Created**: 2026-12-13

**Status**: Design approved in chat (2026-12-13)

**Builds on**: `specs/002-timer-and-lock-in` (timer and lock-in footer buttons)

**Input**: User feedback after using 002:
- "The arrow that comes out of the timer icon is misshaped."
- "A running timer is too big and runs into the spaces bar."
- "Show in sidebar just turns it orange; off shows gray numbers. That's backwards, and it should never be orange."
- "With a timer and a stopwatch, I should pick what's shown, or show both. Show the timer that goes off earliest and the one stopwatch, as two pills stacked, with no clock icon, just the time."
- "Let me create groups of URLs to block, or groups that are the only ones allowed, and switch between them like spaces for locking in. Right now I can only lock tabs I have open. Lock-in can stay red."

## Design principles (carried from 002, with one change)

- **The timer footer is never orange.** The footer uses the sidebar's own grays. Orange stays inside the panel and the done card, for the moment a timer ends. Crimson still means lock-in.
- **Show the time, not chrome.** A running item in the footer is just its digits in a small pill.
- **Squircles.** Every rounded surface uses `cornerCurve = continuous`.
- **Motion.** Critically damped springs (damping 1.0, response 0.3 s) start from the presentation value. Pills enter and leave along the same path. Reduce Motion swaps every spring for a 0.2 s cross-fade.
- **Nothing is destroyed.** Site lists never close tabs. A blocked page becomes a blank page.

## Terms

- **Item**: a timer (countdown or clock target) or a stopwatch, as in 002.
- **Pill**: a small rounded label in the timer's footer slot showing one item's time.
- **Site list**: a named list of domains with a mode, either **Block these** or **Only allow these**.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Calm footer pills (Priority: P1) 🎯 MVP

The footer shows what I chose, small, as plain digits. Each item in the timer panel has an eye toggle; new items are shown.
- The footer shows at most two pills, stacked: the soonest-ending shown timer on top, and the most recently started shown stopwatch below.
- A single pill is vertically centered.
- With nothing shown and running, the footer is the plain gray timer glyph.

**Why this priority**: The current footer is backwards, too wide, and orange, and the user sees it all day.

**Independent Test**: Start a 10m timer, a 3m timer and a stopwatch.
1. The footer shows `2:59` above `0:04`, gray, with no icon, and stays clear of the spaces bar.
2. Hide the 3m timer: the top pill becomes `9:5x`.
3. Hide the stopwatch: one centered pill.
4. Hide everything: the plain gray glyph.

**Acceptance Scenarios**:

1. **Given** no item is running and shown, **Then** the footer shows the gray `timer` glyph, which doesn't tick.
2. **Given** several shown, running countdowns, **Then** only the one with the least time left gets a pill.
3. **Given** several shown, running stopwatches, **Then** only the most recently started gets a pill.
4. **Given** both a timer pill and a stopwatch pill, **Then** they are stacked, timer on top, both within the footer's 28 pt height.
5. **Given** any pill, **Then** its text is 10 pt monospaced digits in secondary-label color on a soft gray fill. Nothing in the footer is ever orange, including when a timer ends; the done card handles that moment.
6. **Given** a paused item, **Then** it gets no pill (paused is not running).
7. **Given** I click either pill or the glyph, **Then** the timer panel opens. Pills highlight on mouse-down.
8. **Given** the panel row's eye toggle, **When** I click it, **Then** the item flips shown/hidden, the footer updates within one tick, and the choice survives a relaunch.
9. **Given** this release, **Then** the global "Show in sidebar" switch and the Now shelf above the footer are gone.

### User Story 2 - Clean popover pointer (Priority: P1)

The timer and lock-in popovers open without the bent pointer.

**Independent Test**: Open the timer panel with Dia's window at the left screen edge. No arrow sits in the panel's corner. The panel opens directly above (or below) the button.

**Acceptance Scenarios**:

1. **Given** any window position, **When** I open the timer panel, **Then** the popover shows no anchor arrow and still sits adjacent to the button.
2. **Given** the lock-in and downloads panels, **Then** they use the same arrowless look, for consistency.

### User Story 3 - Lock-in button without the shelf (Priority: P1)

Removing the Now shelf takes away lock-in's shelf row, so the lock button carries its own status.

**Independent Test**: Start a 30-minute lock-in. The lock button becomes a crimson capsule reading `29:59` and stays clear of the spaces bar. End it, and it returns to the gray `lock` glyph.

**Acceptance Scenarios**:

1. **Given** a session is active, **Then** the lock button is a compact capsule with `lock.fill` and the time left, crimson-tinted (10 pt monospaced digits).
2. **Given** no session is active, **Then** it is the gray `lock` glyph. If any site list is on, it also shows a 5 pt crimson dot (US5).

### User Story 4 - Site lists in a lock-in session (Priority: P2)

In the lock-in panel I pick site lists alongside tabs, for example "No socials" (block discord.com, x.com, youtube.com). Until the session ends, any tab in any window that loads a blocked site is turned away. With an "Only allow" list such as "Deep work" (docs.google.com, github.com), every other website is turned away.

**Why this priority**: This is the new capability. It blocks sites the user doesn't have open yet.

**Independent Test**: Create "No socials" blocking discord.com and start a 5-minute lock-in with only that list picked.
1. In a new tab, type `discord.com`: within half a second the tab goes blank and the crimson notice reads "discord.com is blocked · No socials".
2. `ptb.discord.com` is blocked too.
3. `github.com` loads.
4. After the session ends, discord.com loads.

**Acceptance Scenarios**:

1. **Given** a session with a **Block** list, **When** the active tab of any window navigates to a listed domain or any subdomain of it, **Then** it is turned away (FR-012).
2. **Given** a session with an **Only allow** list, **When** the active tab loads an http(s) site not on the list (or its subdomains), **Then** it is turned away. Non-web pages (Dia's internal pages, new tab, about:blank, file://) always load.
3. **Given** several lists are active, **Then** a site is blocked if any active Block list matches it, or if any Only-allow list is active and none of them allows it. Block beats allow.
4. **Given** I pick only site lists (no tabs), **Then** the session still starts. Today a session needs at least one tab.
5. **Given** a session is running, **Then** its attached lists can't be edited or detached until it ends. Ending still takes the existing 5 s hold.
6. **Given** a relaunch mid-session, **Then** the attached lists are enforced again as soon as the session resumes.
7. **Given** picks are remembered per space (002), **Then** picked site lists are remembered the same way.

### User Story 5 - Always-on site lists (Priority: P2)

Each site list has an on/off switch, independent of any session. On means enforced now, with no timer, until I switch it off, and it stays on across relaunches.

**Independent Test**: Switch "No socials" on with no session running. discord.com is turned away, and the lock button shows the crimson dot. Relaunch Dia: still blocked. Switch it off: discord.com loads, and the dot disappears.

**Acceptance Scenarios**:

1. **Given** a list is switched on, **Then** it is enforced exactly like a session list (US4 rules), whether or not a session runs.
2. **Given** any list is on, **Then** the idle lock glyph shows a 5 pt crimson dot at its top-right.
3. **Given** a list is on but not attached to a session, **Then** it can be edited, and changes apply at the next check.

### User Story 6 - Create and edit site lists (Priority: P2)

From a "Sites" section in the lock-in panel I can add a list, name it, choose Block these / Only allow these, and add domains by typing or pasting a URL. I can also remove domains and delete the list.

**Independent Test**: Click "New list", name it "No socials", and paste `https://www.discord.com/channels/@me`. The chip reads `discord.com`. Add `x.com`, then remove `x.com`. Close and reopen the panel: the list persists.

**Acceptance Scenarios**:

1. **Given** I paste or type any URL or host, **Then** it is stored as the bare lowercase domain: scheme, `www.`, port, path, query and fragment are stripped (FocusRules contract).
2. **Given** input that isn't a domain (`hello`, `http://`, empty), **Then** nothing is added and the field shakes once.
3. **Given** a duplicate domain, **Then** it isn't added twice.
4. **Given** I delete a list, **Then** it is removed after one confirmation. It can't be deleted while a session uses it.
5. **Given** a list with no domains, **Then** it can be saved but enforces nothing. An empty Only-allow list does not block the whole web.

### Edge Cases

- **Retry**: a tab still on a blocked URL is sent to `about:blank` again at most every 1.5 s, with the notice shown only the first time.
- **Background tabs**: only each window's active tab is checked, which is the tab you can see. A blocked site sitting in a background tab is turned away the moment you switch to it.
- **Dia's own pages and the new-tab page**: never blocked (non-http(s) schemes are exempt).
- **IP addresses and localhost**: matched literally like any host. `localhost` is never auto-exempt, but it can be added to an allow list.
- **Two timers ending at the same second**: the one created first gets the pill.
- **Footer width**: the widest pill text is `1h41` or `59:59`. Pills never exceed 44 pt wide.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Each item has a persisted `hidden` flag, defaulting to NO (shown).
- **FR-002**: The footer shows up to two pills chosen by `TweakTimerFooterPick` (contracts/ui.md C1).
- **FR-003**: Pills use 10 pt monospaced-digit medium text, secondary-label color, a soft gray fill, a 12 pt height, 5 pt horizontal padding, continuous corners at radius 4, and a 2 pt gap when stacked. The timer slot's pills are left-aligned to Dia's host view and grow rightward.
- **FR-004**: The footer timer button never uses orange. The done pulse is removed from the footer, and the done card plus chime remain.
- **FR-005**: Remove the Now shelf, the "Show in sidebar" switch and the `daypatch.timerShelf` default from Timer.m and LockIn.m.
- **FR-006**: Timer, lock-in and downloads popovers hide their anchor arrow.
- **FR-007**: While a session is active, the lock button is a compact crimson capsule with the time left. Otherwise it is the gray glyph, plus a crimson dot while any list is on.
- **FR-008**: Site lists persist in `lockin-sites.json`. Each has an id, name, mode (`block` or `allow`), domains and an `on` flag (data-model.md).
- **FR-009**: A session record stores the ids of the site lists attached to it.
- **FR-010**: The active set is every list with `on == YES` plus every list attached to the active session.
- **FR-011**: The enforcement watcher runs at 0.25 s while the active set is non-empty and is stopped otherwise. Each tick reads the active tab URL of every browser window.
- **FR-012**: A blocked URL is turned away by sending the tab to `about:blank`, retried every 1.5 s while it stays blocked. (Going Back was dropped: Dia closes a tab that goes Back with no history, tested live 2026-12-13.) Each time, a crimson notice in that window reads "<host> is blocked · <list name>", using the existing `notice()`/`reject()` path.
- **FR-013**: The verdict comes from the pure function `TweakFocusVerdict` (contracts/ui.md C1). Only `http`/`https` URLs can be blocked.
- **FR-014**: The lock-in panel gets a "Sites" section:
  - Rows: mode glyph, name, "N sites", a pick checkmark for the next session, and an "Always on" switch.
  - "New list".
  - Clicking a row opens an in-popover editor: name field, Block/Only-allow segmented control, domain field and chips, and Delete.
- **FR-015**: A session can start with site lists only, with no tabs.

### Key Entities

- **Item** (timer or stopwatch): gains `hidden`.
- **SiteList**: id, name, mode, domains, on.
- **Session** (lockin.json): gains `siteLists` (ids).

## Success Criteria *(mandatory)*

- **SC-001**: With a timer and a stopwatch running, both pills fit in the footer without overlapping the spaces bar with 3 spaces at the default sidebar width.
- **SC-002**: No orange pixel appears in the footer in any state.
- **SC-003**: A blocked site in the active tab is turned away within 0.5 s of its URL committing.
- **SC-004**: The assert tests for `TweakTimerFooterPick` and `TweakFocusVerdict`/`TweakFocusDomain` pass in `tests/run.sh`.
- **SC-005**: Always-on lists survive a Dia relaunch with no user action.

## Assumptions

- Dia's `TweakURLForWindow` reflects the committed URL of the active tab. `TweakNavBarPerform(w, 0)` goes back and `TweakNavigateWindow(w, "about:blank")` navigates, as the command bar and nav bar already rely on.
- Popover arrows can be hidden with the `shouldHideAnchor` key on `NSPopover`. It's private but long-stable. If the key is missing, the popover keeps its arrow (guarded with `respondsToSelector`/KVC try).
- Drag-to-reorder pills is out of scope. Show/hide plus the soonest rule covers choosing.
- Turning an always-on list off is a plain switch with no hold. Session-attached lists are protected by the session's hold.
- Network-level blocking (background tabs, requests from other pages) is out of scope; Chromium navigation can't be intercepted without a relaunch.
