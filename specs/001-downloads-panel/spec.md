# Feature Specification: DiaPlus downloads button and panel

**Feature Branch**: `feat/local-agent-tabs` (feature dir `specs/001-downloads-panel`)

**Created**: 2026-12-13

**Status**: Draft

**Input**: User description: "Dia's download button: whenever I open it and drag an item out, all my clicks get blocked afterwards (this predates DiaPlus). Replace Dia's download button in the exact same spot with our own, with a clean GUI for downloads. Apple-grade, something both Apple and an SWE would adopt."

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Drag a download out without breaking the window (Priority: P1)

I click the downloads button, drag a file into Finder, Mail or a chat, and afterwards every click in Dia still works.

**Why this priority**: This is the bug. Today one drag can leave Dia ignoring clicks until it's restarted.

**Independent Test**: Download any file, open the panel, drag the row onto the Desktop, then click a tab, the URL bar and a page link. All three respond.

**Acceptance Scenarios**:

1. **Given** a finished download, **When** I drag its row onto the Desktop, **Then** the file is copied or moved there as Finder decides, and the panel and window keep accepting clicks.
2. **Given** a drag was cancelled (dropped back on the panel or pressing Esc), **When** I click anywhere in Dia, **Then** the click works.
3. **Given** a download starts, **When** Dia would normally pop its own downloads list, **Then** Dia's list never appears. The DiaPlus button shows progress instead.

### User Story 2 - See and open recent downloads (Priority: P1)

The button sits where Dia's did. Clicking it shows a clean list of recent downloads that I can open or reveal in Finder.

**Why this priority**: Replacing the button must not lose what the old one did.

**Independent Test**: With a few past downloads, click the button. The panel lists them newest first, with the right icon, name, size and age. Clicking a row opens the file. The reveal button shows it in Finder.

**Acceptance Scenarios**:

1. **Given** Dia would show its downloads button, **Then** the DiaPlus button is in exactly that spot and Dia's own button is not visible.
2. **Given** I click the button, **Then** a popover opens attached to the button and lists up to 20 downloads for the current profile, newest first.
3. **Given** a row, **When** I click it, **Then** the file opens in its default app. **When** I click the magnifier, **Then** Finder reveals it.
4. **Given** a file that was moved or deleted, **Then** its row is dimmed, reads "Moved or deleted", and can't be opened or dragged.
5. **Given** the footer, **When** I click "Downloads folder", **Then** Finder opens ~/Downloads. **When** I click "Show all", **Then** Dia opens `chrome://downloads` in a new tab.

### User Story 3 - Watch a download in progress (Priority: P2)

While something downloads, the button shows a progress ring and the row shows a progress bar with bytes so far.

**Why this priority**: Dia's button shows progress today. It's useful, but secondary to the bug and the list.

**Independent Test**: Start a large download (more than 100 MB). Within about a second the ring appears and fills. The row shows "120 of 512 MB". When it finishes, the ring goes away and the row turns into a normal completed row.

**Acceptance Scenarios**:

1. **Given** a download in progress, **Then** the button shows a determinate ring, or an indeterminate one if the total is unknown.
2. **Given** the panel is open during a download, **Then** the row's bar and byte count update about once a second.
3. **Given** a download fails or is cancelled, **Then** the row reads "Failed" or "Cancelled" in secondary text, with no ring on the button.

### Edge Cases

- Dia is updated and the button class is renamed or gone: DiaPlus does nothing, Dia's own button stays, and the health check reports "Downloads panel" as failing.
- No downloads yet in this profile: the panel shows a single quiet line, "No downloads yet".
- History database can't be read (locked or corrupt): the panel shows the last good list, or "Couldn't read downloads".
- Several windows on different profiles: each window's panel reads its own profile.
- Very long file names: middle truncation, keeping the extension (`Quarterly-rep…final.pdf`).
- Reduced motion: no ring spin or popover scale. Changes appear as cross-fades.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: DiaPlus MUST hide Dia's downloads button contents and show its own button in the same frame, visible exactly when Dia's would be.
- **FR-002**: DiaPlus MUST prevent Dia's `DownloadsMenuPopover` from ever appearing while the feature is active, whatever triggers it.
- **FR-003**: Clicking the button MUST open an NSPopover anchored to it, listing up to 20 downloads for the window's profile, newest first.
- **FR-004**: Each row MUST show the file's Finder icon, its name, and a status line (size · age, progress, or failure state).
- **FR-005**: Rows MUST support click-to-open, a reveal-in-Finder button, and dragging the file out using DiaPlus's own dragging source.
- **FR-006**: The button MUST show a progress ring while any download in that profile is in progress.
- **FR-007**: If the button class isn't found, DiaPlus MUST leave Dia's button untouched and report the failure in `health.json`.
- **FR-008**: The panel MUST be keyboard reachable: ↑/↓ select, ↩ opens, ⌘↩ reveals, Esc closes.

### Key Entities

- **Download**: one row in the profile's `History` → `downloads` table, plus whether the file still exists. See `data-model.md`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: After 10 consecutive drag-outs (including cancelled ones), every click in Dia still works, with no relaunch.
- **SC-002**: Dia's own downloads popover appears 0 times across a session that includes at least one new download.
- **SC-003**: The panel opens within 100 ms of the click, with 20 rows.
- **SC-004**: Progress on the button and row lags the real byte count by no more than about 1.5 s.
- **SC-005**: With the panel closed and no downloads running, polling costs at most one `stat()` per second.

## Assumptions

- Downloads are per **profile** (Chromium profile folder resolved by `TweakProfileDirFor`), not per Dia space. Spaces that share a profile share a list.
- Dia's history database stays a rollback-journal SQLite file (`journal_mode=delete`, checked 2026-12-13), so the main file's mtime changes on every write.
- Retry, pause and resume of downloads are out of scope. "Show all" opens Dia's full page for those.
- No settings toggle in v1. A missing class falls back to Dia's button automatically.
