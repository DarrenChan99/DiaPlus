# Feature Specification: Drag to Group

**Feature Branch**: `feat/local-agent-tabs` (spec dir `004-drag-to-group`)

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "Make it easier to group together tabs. I just have loose tabs and I want to group; throwing tabs into one I already have is already easy." Agreed gesture: drag one loose tab onto another loose tab and the two become a new tab group (iPhone-folder style). Phase 0 is a throwaway feasibility probe; if it fails, fall back to a command-bar "Group with…" action.

## User Scenarios & Testing *(mandatory)*

### User Story 0 - Feasibility probe (Priority: P0, throwaway)

Before any user-facing work, confirm that while a tab is dragged in the sidebar we can tell which tab is moving, which tab is under the cursor, and where it was released, each identified as a specific tab.

**Why this priority**: Every other story depends on it. If it fails, Stories 1–2 are dropped and Story 3 becomes the deliverable.

**Independent Test**: One rebuild + one Dia relaunch; the user drags a loose tab over and onto other tabs a few times; the log shows, for each drag, the dragged tab, the hovered tab(s), and the release point, matching what the user did.

**Acceptance Scenarios**:

1. **Given** three loose tabs A, B, C, **When** the user drags A and releases it on B, **Then** the log names A as dragged and B as the tab under the cursor at release.
2. **Given** the same tabs, **When** the user drags A between B and C (a reorder), **Then** the log distinguishes "on a tab" from "between tabs" (or records enough position data to tell them apart).
3. **Given** the probe is done, **Then** all probe code is removed before Story 1 starts.

---

### User Story 1 - Drop a tab on a tab to make a group (Priority: P1)

The user has two related loose tabs. They drag one onto the other, the target shows it will merge, and on release both tabs become a new group.

**Why this priority**: This is the whole request: turning loose tabs into a group in one move.

**Independent Test**: With two loose tabs, drag one onto the middle of the other and release; a new group appears containing exactly those two tabs, in the target's position.

**Acceptance Scenarios**:

1. **Given** loose tabs A and B, **When** the user drags A onto the middle of B and releases, **Then** a new group containing A and B appears where B was, and no other tab moves into or out of any group.
2. **Given** A and B are both on the same site, **When** they are merged, **Then** the group is named after that site; otherwise it uses Dia's default unnamed group.
3. **Given** a drag of A, **When** A is released between two tabs (not on the middle of one), **Then** Dia's normal reorder happens and no group is created.
4. **Given** a drag of A hovering on the middle of B, **Then** B shows a clear "will merge" highlight within a fraction of a second, and the highlight disappears when the cursor leaves B or the drag ends.

---

### User Story 2 - Keep building the group (Priority: P2)

After the merge, further tabs are added by dragging them into the new group, exactly as today.

**Why this priority**: Already works natively; this story just guarantees the new feature does not break it.

**Independent Test**: After Story 1, drag a third loose tab into the new group; it joins normally.

**Acceptance Scenarios**:

1. **Given** a group created by Story 1, **When** the user drags loose tab C into it, **Then** C joins the group via Dia's existing behaviour, with no merge highlight shown.

---

### User Story 3 - Fallback: "Group with…" command (Priority: P3, only if probe fails)

From the command bar, the user picks "Group with…" and chooses one or more loose tabs to group with the current tab.

**Why this priority**: Only built if Story 0 shows drag detection is not feasible.

**Independent Test**: Open the command bar on loose tab A, run "Group with…", pick B; A and B become a new group.

**Acceptance Scenarios**:

1. **Given** the current tab A is loose, **When** the user runs "Group with…" and picks B, **Then** A and B form a new group named by the same rule as Story 1.
2. **Given** the current tab is pinned or already grouped, **Then** "Group with…" is not offered.

### Edge Cases

- Dropping a tab on itself, or a drag that never leaves its own row: nothing happens.
- Target is pinned, already in a group, or a group header: no merge highlight, no group created; Dia's native behaviour applies (dropping into an existing group still works).
- Dragged tab is pinned or already grouped: no merge (out of scope).
- Lock-in is active: tabs in the "Locked" group are never merge targets; merging two unlocked loose tabs still works.
- The tab is closed or navigates away mid-drag: no group is created, no error shown.
- Dragging a tab out of the sidebar (to a new window or another app) is unaffected.
- Group creation fails in Dia: tabs stay loose and in place; nothing is lost.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-000**: A throwaway probe MUST establish whether dragged tab, hovered tab and release position can be identified; probe code MUST NOT ship.
- **FR-001**: Releasing a loose tab on the middle region of a different loose tab MUST create a new group containing exactly those two tabs.
- **FR-002**: The new group MUST occupy the target tab's position; the dragged tab follows it.
- **FR-003**: Releasing outside the middle region (between tabs, or at a row's top/bottom edge) MUST keep Dia's normal reorder and MUST NOT create a group.
- **FR-004**: While hovering a valid target's middle region, the target MUST show a distinct merge highlight; it MUST clear when the cursor leaves or the drag ends.
- **FR-005**: Pinned tabs, grouped tabs, group headers and Lock-in's locked tabs MUST NOT be merge targets or merge sources.
- **FR-006**: If both tabs share a site, the group MUST be named after that site; otherwise it MUST be left unnamed (Dia default).
- **FR-007**: Dia's existing drag behaviours (reorder, drop into existing group, drag out to new window) MUST be unchanged.
- **FR-008**: The feature MUST NOT cause the UI to freeze or stutter during drag.
- **FR-009** (fallback only): If FR-000 fails, a command-bar "Group with…" action MUST group the current loose tab with chosen loose tabs, using FR-006 naming.

### Key Entities

- **Loose tab**: an unpinned tab in the active profile that is not in any group.
- **Merge target**: the loose tab under the cursor's middle region during a drag.
- **New group**: Dia's own tab group, holding exactly the dragged tab and the target.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Two loose tabs become a group in one drag, under 2 seconds, with no menu or typing.
- **SC-002**: In 10 consecutive merges, 10 produce a group with exactly the two intended tabs.
- **SC-003**: In 10 consecutive between-tab drops, 0 create a group (reorder still works every time).
- **SC-004**: The merge highlight appears quickly enough that the user never releases before seeing it when hovering deliberately.
- **SC-005**: No freeze or visible stutter across a 5-minute session of mixed dragging.

## Assumptions

- Dia's own tab-group calls (already used by tab tidying) can create a group from a chosen set of tabs; this is proven by existing features.
- Grouping places tabs in the order given at the first tab's position, so ordering [target, dragged] puts the group where the target was.
- The "middle region" is roughly the central half of a row's height; exact proportion is tuned during testing.
- Renaming, recolouring and ungrouping use Dia's native UI; no new UI for them.
- Merging into an existing group, multi-tab drags and pinned-tab groups are out of scope.
- One Dia relaunch is acceptable for the probe; the user is warned before it.
