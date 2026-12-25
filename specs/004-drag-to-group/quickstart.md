# Quickstart: Drag to group

## Build & unit tests

```bash
./tests/run.sh          # includes tab_merge
./companion/build.sh    # builds daypatch.dylib, installs DiaPlus.app
```

## Phase 0: probe

1. Relaunch Dia (warn the user first).
2. User makes three loose tabs A, B, C and:
   - drags A onto the middle of B, releases;
   - drags A between B and C, releases;
   - drags A over a pinned tab and over a group, releases elsewhere.
3. Read the log: `log show --last 5m --predicate 'eventMessage CONTAINS "daypatch.probe"'`.
4. **Pass** when for each drag: `begin` identifies A, `end` names B (first drag) with fraction in the middle band, and the between drop has a fraction near an edge or a different element. Record findings in research.md, delete `src/DragProbe.m`, rebuild.

## Phase 2: merge (one relaunch)

| # | Do | Expect |
|---|----|--------|
| 1 | Drag A onto middle of B | B highlights; release → group [B, A] where B was |
| 2 | A and B both github.com | group titled `github.com` |
| 3 | Drag A between two tabs | reorder only, no group |
| 4 | Drag A over a pinned tab / group header / grouped tab | no highlight; native behaviour |
| 5 | Drag C into the new group | joins natively, no highlight |
| 6 | Lock-in on, drag over Locked group | no highlight |
| 7 | 10× merges, 10× between drops | 10 groups / 0 groups |
| 8 | 5 min mixed dragging | no freeze or stutter |
| 9 | Drag a tab out to a new window | unchanged |
