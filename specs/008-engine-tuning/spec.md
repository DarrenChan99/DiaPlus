# Feature Specification: Engine Tuning

**Feature Branch**: `feat/local-agent-tabs` (spec dir `008-engine-tuning`)

**Created**: 2026-12-25

**Status**: Draft

**Input**: User description: "Basically, turning it into like Helium runtime." Dia's engine is closed and can't be swapped, so the goal is to run it lean: try its memory-related settings one at a time and keep only those that measurably help.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Keep only what helps (Priority: P1)

Each candidate setting is compared with stock Dia on the same pages. Winners become part of DiaPlus and the rest are dropped.

**Why this priority**: Published "speed up Chrome" flags often do nothing or trade speed for memory, so each needs proof.

**Independent Test**: A results table shows memory, page load time and any breakage for each setting against the baseline.

**Acceptance Scenarios**:

1. **Given** a candidate setting, **When** it is tested, **Then** it is compared with the baseline over at least 3 runs of the same pages.
2. **Given** a setting that saves less than 3% of total memory, slows page loads by more than 5% or breaks a page, **Then** it is dropped.

---

### User Story 2 - Undo (Priority: P2)

**Why this priority**: Engine settings can misbehave on some sites or after an update.

**Independent Test**: Turn the setting off, relaunch, and confirm that Dia runs with its stock engine settings.

**Acceptance Scenarios**:

1. **Given** the winners are turned on, **When** the user turns them off and relaunches, **Then** Dia starts with stock settings.

### Edge Cases

- Two settings help alone but not together: the final combination is tested as a whole.
- Dia fails to start with a setting: the setting is dropped, and the previous build is restored.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Candidates MUST be tested one at a time, then as a final combination.
- **FR-002**: Settings that weaken security MUST NOT be tried. This includes site isolation, sandboxing and web security.
- **FR-003**: Only settings that pass Story 1 may ship.
- **FR-004**: One switch in settings MUST return Dia to its stock engine settings after a relaunch.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: The final combination saves at least 5% of total memory with page loads no more than 5% slower, or the feature is closed with the results recorded.
- **SC-002**: No page in the test set breaks.

## Assumptions

- Candidates are limited process counts, the back/forward page cache, preloading and unused background services.
- Trials need several Dia relaunches, agreed with the user beforehand or run on a separate test profile.
- This comes last, because tab sleep changes how much there is left to save.
