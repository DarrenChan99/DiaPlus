# Feature Specification: Tab Sleep

**Feature Branch**: `feat/local-agent-tabs` (spec dir `005-tab-sleep`)

**Created**: 2026-12-25

**Status**: Draft

**Input**: User description: "I want my Dia to take up less RAM per tab." Agreed policy: maximum savings. Every background tab, pinned or not, sleeps after 5 minutes, including Gmail and Slack. "Anything Claude is pretty important" and never sleeps.

**Baseline** (Dia 1.62.1, 13 tabs, about 4½ minutes after launch): 2,719 MB in total, of which web pages use 1,559 MB, extensions 550 MB, the main process 385 MB, graphics 146 MB and services 79 MB.

## User Scenarios & Testing *(mandatory)*

### User Story 0 - Feasibility probe (Priority: P0, throwaway)

Before anything user-facing is built, confirm in live Dia that a background tab can be unloaded, stays in the sidebar, frees its memory and comes back when clicked.

**Why this priority**: Every other story depends on it. If it fails, the design is revisited.

**Independent Test**: One relaunch with a temporary build. It puts one throwaway tab to sleep and records memory before and after.

**Acceptance Scenarios**:

1. **Given** a throwaway tab in the background, **When** it is put to sleep, **Then** it stays in the sidebar with its title and its memory is released.
2. **Given** that sleeping tab, **When** it is selected, **Then** its page loads again at the same address.
3. **Given** the user's open tabs, **When** the probe reads the stay-awake signals, **Then** they match what is really happening (which tab is visible, which is playing sound).
4. **Given** the probe is done, **Then** the previous build is restored and no probe code remains in the product.

---

### User Story 1 - Background tabs give their memory back (Priority: P1)

The user keeps many tabs open. Tabs they haven't looked at for 5 minutes are unloaded but stay where they are in the sidebar. Clicking one brings it back.

**Why this priority**: Pages are the largest share of Dia's memory, and this is the request.

**Independent Test**: Open several ordinary pages, leave them in the background for 5 minutes, check that memory falls, then click each one.

**Acceptance Scenarios**:

1. **Given** an ordinary background tab, **When** 5 minutes pass without it being visible, **Then** it sleeps within the next 30 seconds and its memory is released.
2. **Given** a sleeping tab, **Then** it keeps its position, title, pinned state and group.
3. **Given** a sleeping tab, **When** the user selects it, **Then** its page reloads at the same address and Back and Forward still work.
4. **Given** a tab in the background for 4 minutes, **When** the user views it and leaves again, **Then** its 5 minutes start over.
5. **Given** pinned Gmail and Slack tabs in the background, **Then** they sleep by the same rule.

---

### User Story 2 - Important and busy tabs stay awake (Priority: P1)

Claude tabs are always ready, and no tab is unloaded in the middle of something.

**Why this priority**: Losing typed text or stopping music would make the feature unacceptable, so it ships together with Story 1.

**Independent Test**: Put one tab in each protected state, wait past the delay, and confirm that none of them sleeps.

**Acceptance Scenarios**:

1. **Given** any tab on claude.ai, pinned or not, **When** it stays in the background for any length of time, **Then** it never sleeps.
2. **Given** a tab that is visible in any window, including either side of a split view, **Then** it does not sleep.
3. **Given** a background tab that is playing sound, loading, in full screen, or being captured or shared, **Then** it does not sleep.
4. **Given** a background tab where the user has typed something since the page loaded, **Then** it does not sleep.
5. **Given** a protected state ends, **When** the tab has been in the background and unprotected for 5 minutes, **Then** it sleeps.

---

### User Story 3 - Control it (Priority: P2)

In DiaPlus settings the user can turn tab sleep on or off, change the delay and edit the never-sleep list.

**Why this priority**: The defaults already match what the user asked for.

**Independent Test**: Change each setting and confirm that it takes effect without a relaunch.

**Acceptance Scenarios**:

1. **Given** tab sleep is turned off, **Then** no further tab is put to sleep.
2. **Given** the delay is changed, **Then** the new delay applies to all tabs within 30 seconds.
3. **Given** a site is added to the never-sleep list, **Then** tabs on that site and its subdomains stay awake.
4. **Given** the user removes claude.ai from the list, **Then** it stays removed after a relaunch.

### Edge Cases

- The page asks to confirm before leaving: it is not forced to close; if Dia declines to unload it, the tab stays awake.
- A sleep request fails: the tab stays as it was, and it is not retried until a further full delay has passed.
- A tab is closed or selected just as it would sleep: every rule is checked again at that moment, and a selected tab is left alone.
- A tab's state can't be read: it stays awake.
- The Mac wakes after a long sleep: background tabs may sleep, visible ones do not.
- Two tabs share a process: memory is only fully released when both sleep.
- Dia's own pages, new-tab pages and local files are left alone.
- A Dia update removes something this needs: tab sleep turns itself off and shows as unavailable in the health check; Dia otherwise works normally.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-000**: A throwaway probe MUST confirm Story 0 in live Dia before Stories 1 to 3 are built. Probe code MUST NOT ship.
- **FR-001**: A web page tab that has not been visible for the set delay MUST be unloaded within 30 seconds of becoming eligible.
- **FR-002**: The default delay MUST be 5 minutes and MUST apply equally to pinned, unpinned and grouped tabs.
- **FR-003**: A sleeping tab MUST keep its sidebar position, title, pinned state, group, address and Back/Forward history.
- **FR-004**: Selecting a sleeping tab MUST reload it with no extra step.
- **FR-005**: Tabs on a never-sleep site or its subdomains MUST NOT be put to sleep. The list MUST start with claude.ai and claude.com.
- **FR-006**: A tab MUST NOT be put to sleep while it is visible, playing sound, loading, in full screen, being captured or shared, or holding input typed since the page loaded.
- **FR-007**: If any stay-awake rule cannot be checked for a tab, that tab MUST stay awake.
- **FR-008**: The feature MUST only unload pages. It MUST NOT close, move or reorder tabs.
- **FR-009**: Settings MUST offer on/off (default on), a delay of 5, 15, 30 or 60 minutes, and an editable never-sleep list. Changes MUST apply without a relaunch.
- **FR-010**: Checking tabs MUST NOT cause visible stutter and MUST stop when the feature is off.
- **FR-011**: If Dia no longer provides what the feature needs, it MUST turn itself off and appear in the health check.

### Key Entities

- **Background tab**: a tab not visible in any window.
- **Sleeping tab**: a tab still in the sidebar whose page is unloaded.
- **Background since**: when a tab was last visible or protected; the delay counts from here.
- **Never-sleep list**: sites whose tabs always stay awake.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: With the same set of tabs, before and after, total page memory excluding Claude and visible tabs falls by at least 70% once they sleep.
- **SC-002**: Across a day of normal use, no typed text is lost and no playing audio is stopped.
- **SC-003**: No claude.ai tab sleeps during that day.
- **SC-004**: 20 of 20 sleeping tabs come back at the right address when clicked.
- **SC-005**: The feature adds less than 0.5% of one CPU core on average with 20 tabs open.

## Assumptions

- The user accepts that sleeping Gmail and Slack tabs may stop sending notifications, and that a reloaded page may lose its scroll position.
- Live calls, recording, screen sharing and picture in picture are protected through the tab signals Dia reports (see research.md). They have not been tried in a real call yet.
- Dia may already unload some tabs by its own rules. Those rules are left alone.
- Memory is compared with the same tabs, in the same state, at the same time after launch.
- Reducing extension memory, video decoding and engine settings are separate features (006 to 008).
