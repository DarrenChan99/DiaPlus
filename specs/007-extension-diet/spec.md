# Feature Specification: Extension Diet

**Feature Branch**: `feat/local-agent-tabs` (spec dir `007-extension-diet`)

**Created**: 2026-12-25

**Status**: Draft

**Input**: User description: "See as much as you can optimize for the browser." Extensions were measured at 550 MB across 8 processes, 20% of Dia's memory. That excludes the scripts they add to each page.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See what each extension costs (Priority: P1)

The user gets a list of their extensions with the memory each one uses, in the background and inside pages, and a recommendation for each.

**Why this priority**: Nothing can be trimmed safely until the cost is known per extension.

**Independent Test**: The list covers every enabled extension, and its background total matches the measured extension total within 10%.

**Acceptance Scenarios**:

1. **Given** the user's enabled extensions, **When** they are measured, **Then** each has a background cost and a per-page cost.
2. **Given** the results, **Then** each extension is marked keep, replace or remove, with a reason.

---

### User Story 2 - Lighter ad blocking (Priority: P2)

If Dia's engine has a working built-in ad blocker, the user can use it in place of AdBlock.

**Why this priority**: AdBlock runs on every page, so its cost grows with each tab. The built-in blocker is unproven.

**Independent Test**: On the same 10 pages, compare blocked ads, broken pages and memory with each blocker.

**Acceptance Scenarios**:

1. **Given** the built-in blocker works, **When** both are compared on the same pages, **Then** the user sees the results and chooses.
2. **Given** the built-in blocker is missing or clearly worse, **Then** AdBlock stays and this story is dropped.

### Edge Cases

- An extension the user relies on costs a lot: it is reported, never turned off for them.
- Dia's own built-in extensions are reported separately and left alone.
- Profiles have different extensions: each profile is listed separately.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Every enabled extension MUST be measured in the background and for its added cost per page.
- **FR-002**: No extension may be disabled, removed or replaced without the user's explicit yes for that extension.
- **FR-003**: The built-in blocker MUST be tested in live Dia before it is offered.
- **FR-004**: Any switch of blocker MUST be reversible in one step.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: At least 90% of extension memory is attributed to a named extension.
- **SC-002**: After the user's choices are applied, extension memory falls by at least 30%, or the report explains why it can't.
- **SC-003**: If the blocker is switched, it blocks at least 95% of the ads AdBlock blocked on the 10 test pages, and none of those pages breaks.

## Assumptions

- The report is a one-off for the user, not a new screen in DiaPlus.
- Dia's engine lists a native ad blocker setting; whether it works is unknown.
