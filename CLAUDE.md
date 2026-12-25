# DiaPlus

Patch for the Dia browser: `src/*.m` builds into `daypatch.dylib`, which is injected into a re-signed copy of Dia.

- Build: `./companion/build.sh --launch` (installs and starts `~/Applications/DiaPlus.app`, which patches Dia; first run 15-20 min). `./build.sh` builds a standalone `~/Applications/Dia+.app` copy for quick live testing.
- Status: `~/Applications/DiaPlus.app/Contents/MacOS/DiaPlus --status`
- Test: `tests/run.sh` (no copy of Dia needed).
- Feature work goes through spec-kit: `specs/NNN-name/` (spec, plan, tasks). Plans must pass the Constitution Check in `.specify/memory/constitution.md`.
