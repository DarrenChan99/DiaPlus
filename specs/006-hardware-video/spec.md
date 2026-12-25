# Feature Specification: Hardware Video

**Feature Branch**: `feat/local-agent-tabs` (spec dir `006-hardware-video`)

**Created**: 2026-12-25

**Status**: Draft

**Input**: User description: "Fully optimized throughout." A playing video was measured using about 98% of one CPU core on software decoding, because the site sent a format (AV1) that this Mac's chip cannot decode in hardware.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Videos use the video chip (Priority: P1)

The user plays a video. On a Mac without hardware support for AV1, the site is steered to a format the chip can decode.

**Why this priority**: It removes the largest CPU cost measured.

**Independent Test**: Play the same video at the same quality before and after, and compare CPU use over 60 seconds.

**Acceptance Scenarios**:

1. **Given** a Mac without AV1 hardware support, **When** a site offers the video in several formats, **Then** it plays in one the chip can decode.
2. **Given** a video available only in AV1, **Then** it still plays.
3. **Given** a Mac with AV1 hardware support, **Then** nothing changes.

---

### User Story 2 - Turn it off (Priority: P2)

**Why this priority**: The other formats can use more data, so the user may prefer AV1.

**Independent Test**: Turn the setting off, relaunch, and confirm that the site picks its own format again.

**Acceptance Scenarios**:

1. **Given** the setting is off, **When** Dia is relaunched, **Then** video formats are chosen as in stock Dia.

### Edge Cases

- The best quality is only offered in AV1: the next best hardware-decodable quality is used, and settings say so.
- Protected (DRM) video and video calls play as before.
- The method stops working after a Dia update: video plays as in stock Dia.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-000**: A throwaway trial MUST show which method makes sites choose another format while AV1-only video still plays. If no method does both, this feature is dropped.
- **FR-001**: On Macs without AV1 hardware decoding, YouTube MUST be steered to a hardware-decodable format. Other sites are left alone unless they are shown to offer other formats.
- **FR-002**: Videos offered only in AV1 MUST still play.
- **FR-003**: Hardware support MUST be detected, not assumed from the model name.
- **FR-004**: A setting (default on) MUST turn this off, and MUST state whether a relaunch is needed.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Video decoding CPU for the same video at the same quality falls by at least 70%.
- **SC-002**: YouTube plays normally, including seeking, full screen and embedded players, and other video sites are unaffected.
- **SC-003**: 1080p remains available wherever it was before.

## Assumptions

- The measured Mac (M1 Max) decodes H.264, HEVC and VP9 in hardware but not AV1.
- Somewhat higher data use is acceptable in exchange for less CPU, heat and battery use.
