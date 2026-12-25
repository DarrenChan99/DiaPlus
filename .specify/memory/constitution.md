# DiaPlus Constitution

## Core Principles

### I. Fail Soft Against Dia's Internals

DiaPlus patches a closed-source app that changes without notice.

- Every hook MUST go through `TweakFindClass` / `TweakHook` (`src/Common.h`) and MUST become
  a no-op, never a crash, when a class or selector is missing.
- Every Dia internal a feature relies on MUST be listed in `src/Health.m`, so a Dia update
  that breaks a feature shows up in `health.json` and the companion app.
- Before a design bets on an unproven private API or view hierarchy, a feasibility spike
  MUST confirm it works in live Dia.

### II. Never Block Dia's Main Thread

A patch that hangs Dia is worse than a missing feature (see the 002 freeze).

- Code running on the main thread MUST NOT wait synchronously on I/O, locks, semaphores or
  other threads.
- Timers and polling MUST do bounded, cheap work per tick and MUST stop when their feature
  is off.
- A feature that adds hooks or timers MUST be checked for hangs in live Dia before it is
  called done.

### III. Nothing Is Destroyed

- Features MUST NOT permanently close, discard or reorder tabs, or delete user data. Blocking
  a page means showing a blank page, not closing the tab.
- "Restore Original Dia" MUST keep working: the patch only ever touches the re-signed copy.

### IV. Prove It Works

- `tests/run.sh` MUST pass (clang `-Wall -Werror`, companion build, unit checks) before work
  is committed. CI runs the same script.
- Pure logic (parsers, matching rules) MUST live in Foundation-only units with a runnable
  check in `tests/` (as `TimerParse` and `FocusRules` do).
- UI and hook behavior MUST be verified in live Dia against the feature's quickstart before
  the feature is marked done. A passing build alone is not evidence.

### V. Calm, Native Design

- One color, one meaning, shown only when it matters: orange is time, crimson is lock-in,
  blue is downloads. Idle or tucked UI uses the sidebar's own grays.
- Every rounded surface uses continuous corners (`cornerCurve = continuous`).
- Motion uses critically damped springs (damping 1.0, response 0.3 s) that start from the
  presentation value. Reduce Motion swaps every slide, scale or shake for a short cross-fade.
- A new feature SHOULD show the next action, not a page of options.

## Platform & Security Constraints

- Target: Apple silicon, Dia installed at `/Applications/Dia.app`. The companion targets
  macOS 14+. The optional AI helper needs macOS 26+ and Xcode's `metal`; without it the
  build MUST still succeed with AI Tabs skipped.
- Releases MUST be signed with the update key. `~/.config/diaplus/update-private-key`
  MUST NEVER be committed; only `companion/update-public-key.txt` is.
- DiaPlus is unofficial and MUST NOT present itself as a product of The Browser Company.
- Upstream (TA3/daypatch) fixes are merged, not copied, to keep history traceable.

## Development Workflow

- Features go through spec-kit: `specs/NNN-name/` holds spec, plan and tasks. Brainstorming
  feeds `speckit-specify`; it does not write separate spec files.
- Each feature lives in its own `src/<Feature>.m`, with shared helpers in `Common.h/.m`.
- A release bumps `VERSION`, adds a matching `## x.y.z` section to `CHANGELOG.md`, and is cut
  by pushing a `vx.y.z` tag (see `docs/RELEASE.md`).

## Governance

This constitution overrides conflicting conventions in specs, plans and agent instructions.
Every `plan.md` MUST include a Constitution Check against Principles I-V. A violation is
allowed only when the plan names it and gives the reason in its Complexity Tracking section.

Amendments are made with `/speckit-constitution`, recorded in the Sync Impact Report, and
versioned semantically: MAJOR for removing or redefining a principle, MINOR for adding a
principle or section or materially expanding one, PATCH for wording.

**Version**: 1.0.0 | **Ratified**: 2026-12-14 | **Last Amended**: 2026-12-14
