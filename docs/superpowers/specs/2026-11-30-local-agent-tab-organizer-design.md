# DiaPlus Local Agent: v1 tab organizer (Qwen3.5-4B, on-device)

## Context
Darren wants DiaPlus to use the local model already on this Mac
(`~/Library/Application Support/Cosmo/models/models--mlx-community--Qwen3.5-4B-MLX-4bit`, 2.9 GB, loaded today by
Task-Stack's `CosmoCore.LocalModel`) for AI tasks inside Dia, with no cloud calls. v1 is **automatic tab organizing
driven by his preferences**. The architecture must take later skills without a rewrite: a stale-tab "close this?" nudge,
"what to work on" suggestions, and a small agent that pops up in the tab bar and can ask when it's unsure.

Decisions made with Darren in this session:
- **Brain host:** a separate `diaplus-agent` helper process. Dia talks to it over a private Unix socket.
- **Triggers:** run on demand (command bar or shortcut) to organize all loose tabs; after that, each newly opened tab is
  slotted into a matching group. Existing groups are never reshuffled.
- **Preferences:** named groups with hints, plus free-text rules. The model may create new groups, including
  project folders. Tabs it's really unsure about go to **Others**. Asking the user is deferred to the future popup agent.
- **Rules:** group by topic, not site · never touch pinned tabs · new groups need 3+ tabs · keep the active tab put.

## Architecture

```
Dia+ (injected dylib, ObjC)                     diaplus-agent (SwiftPM helper, launchd socket-activated)
  sensors  : loose tabs {id,title,host,path},  ──JSON──▶  skill router: [String: Skill]
             existing groups {title,count},    Unix sock    organize   (v1)   place (v1)
             new-tab events                    ~/Library/   stale-tabs (later) suggest (later)
  actuators: group / add-to-group / ungroup   ◀──JSON──   preferences: ~/Library/Application Support/diaplus/tab-preferences.md
             (later: popup, close-tab)        Application  model: LocalModel (Qwen3.5-4B, MLX, idle-unload 60s)
                                              Support/diaplus/agent.sock
```

- **The dylib only senses and acts:** it never prompts the model. Every decision lives in the agent, so a new skill is a
  new file in the agent plus, at most, a new action type in the dylib.
- **Protocol:** one request per connection, newline-terminated JSON.
  - Request: `{"skill":"organize","tabs":[{"id":1,"title":"…","host":"…","path":"…"}],"groups":[{"title":"School","count":4}]}`
  - Response: `{"actions":[{"type":"group","title":"School","tabs":[1,7],"existing":true}]}` or `{"error":"…"}`.
  - Tab ids are short integers that the dylib maps back to Dia session ids, which keeps prompts and output small.
  - Action types are additive. Planned later: `close`, `suggest`, `ask`.
- **Why a Unix socket rather than localhost HTTP:** web pages can't reach it, and the socket file is chmod 600.
  `Privacy.m`'s NSURLProtocol never sees it.
- **Lifecycle:** a launchd user agent (`io.github.darrenchan99.diaplus.agent`) with a `Sockets` entry starts the helper
  on first connect. The helper exits after 10 minutes idle, and the model unloads after 60s idle (`LocalModel` already
  does this). Nothing uses RAM until it's needed.

## Darren's preferences (seed for `tab-preferences.md`, written by the agent on first run if missing)

```markdown
# Groups
School: schoology, classlink, google drive, psychsat, math/lecture videos (linear algebra, polar coordinates)
BWSI: bwsix courseware (Python course)
Robotics: Slack Kalipso Robotics, FRC, sim work
AI: claude.ai, gemini
Self-growth: metacognition, stoicism, "how to master" style videos
Fun: entertainment YouTube, shorts, cubing (CFOP / OLL / PLL tutorials)

# Rules
- Group by topic, not by site (a YouTube math lecture belongs in School).
- Projects get their own folder: when 3+ tabs are about one project (e.g. a Schoology "Finance project" tab plus
  real-world finance research tabs), make a group named after the project, even if those tabs would fit a broader group.
  The same goes for personal projects.
- Only create a new group when at least 3 loose tabs share a theme.
- When really unsure where a tab goes, put it in "Others".
```
Darren edits this file directly. A Settings button opens it. The whole file goes into the prompt; the code parses only
the `# Groups` names, to validate the model's output.

## Implementation

### Phase 0: Quality spike (throwaway, `$CLAUDE_JOB_DIR/tmp`)
Run Qwen3.5-4B via Task-Stack's `qwen-spike` setup on the real 21-tab list plus the preferences above. Check that the
grouping is sensible (School, BWSI, Robotics, AI, Self-growth, Fun; Gmail goes to Others or stays loose), and that warm
latency is under ~10s with thinking off. If quality is poor, tune the prompt (few-shot examples) before building anything.

### Phase 1: Probe Dia's group API (`tools/probe-groups.m`, dev only)
Following the `tools/inspect.m` pattern, find out:
- (a) which fields `browser:getAllTabGroupsWithCompletion:` returns besides `tabSessionIds` (we need the title and id);
- (b) whether the delegate has a selector that adds tabs to an existing group.
If (b) doesn't exist, the fallback is: ungroup the members, then `createGroup` with members + new tabs and the same
title. Mark it `ponytail:` because it may reset the group's colour or collapsed state.

### Phase 2: `agent/` helper (new SwiftPM package in this repo)
- `agent/Package.swift`: depends on `mlx-swift-lm` (same pin as Task-Stack, 3.33.x), swift-huggingface and
  swift-transformers. macOS 26.
- `Sources/diaplus-agent/Model.swift`: copy of `LocalModel` + `AsyncGate` + `ModelJSON` from
  `~/Task-Stack/Sources/CosmoCore/LLM/` (LocalModel.swift, AsyncGate.swift). `cacheDir` points at the Cosmo models dir so
  the 2.9 GB of weights are shared. `ponytail:` note: the weights path is coupled to Cosmo; move it to a diaplus dir if
  Cosmo goes away.
- `Server.swift`: launchd socket activation (`launch_activate_socket("Listener")`), accept loop, read one JSON line,
  dispatch to `skills[req.skill]`, write the reply, close the connection. Exit after 10 minutes idle.
- `Prefs.swift`: load and seed `tab-preferences.md`; `groupNames` parsed from `# Groups`.
- `Skills.swift`: `protocol Skill { func run(_ req: Request) async throws -> [Action] }` and the registry dictionary.
  - `organize`: system prompt = preferences + rules + "Reply with JSON only: {"groups":[{"name":"…","tabs":[ids]}]}",
    with existing group titles listed as preferred targets. Thinking off, temperature 0, maxTokens about 600,
    `ModelJSON.decode(attempts: 2)`.
  - `place`: same prompt, one tab plus the existing groups. Returns a single `group` action with `existing: true`, or
    nothing. It never creates a group for one tab.
- **`validate(plan, input, prefs)`:** pure function, and the trust boundary for model output.
  - Drop unknown or duplicate ids.
  - A new group (not a preference or existing name) with fewer than 3 tabs gets folded into `Others`.
  - Trim names to 1–4 words.
  - Tabs the model left out stay loose.
- `diaplus-agent --selftest`: asserts on `validate` (unknown id, duplicate id, small new group → Others, existing-group
  match), and exits non-zero on failure.
- `agent/build.sh`: `swift build -c release`, with the `CPLUS_INCLUDE_PATH` workaround and the metallib build, both
  copied from `~/Task-Stack/scripts/build-app.sh` and `build-metallib.sh`.

### Phase 3: Dylib side (`src/Agent.m` + small edits)
- **`Tabs.m`:**
  - Add `title` to `TweakTab`, read from scripting (`[tab valueForKey:@"title"]`, the same way `CommandSources.m:193`
    does).
  - Expose a snapshot of loose, unpinned, non-active tabs, plus existing groups with their titles (from Phase 1).
  - Add `TweakTabsApply(actions)`: `createGroup` for a new group; the add-to-group probe result or the regroup fallback
    for an existing one; apply groups one after another through completions, the way `GroupByDomain` already does.
- **`Agent.m`:**
  - BSD-socket client: connect to `agent.sock`, write the JSON, read the reply on a background queue, then apply on the
    main thread.
  - Organize trigger: a menu item "Organize Tabs with AI" inserted with the `Handoff.m:49-63` pattern, so it shows up in
    the command bar for free. Also ⌃⌥A in the `Shortcuts.m:57-73` table. The item is disabled while a request is in
    flight, and the Mac beeps if the agent is unreachable.
  - Place trigger: from `hookedDidCreate`/`hookedDidRestore` in `Tabs.m` (created tabs only). Wait until the tab has a
    real title and URL, and until it's no longer the active tab (5s scripting check, give up after 10 minutes), then send
    `place`.
- **Settings** (`Common.h/.m`, `Preferences.m`):
  - `daypatch.aiTabs` (master switch, default off) and `daypatch.aiTabsAutoPlace` (default on).
  - New "AI Tabs" group in the pane with both switches and an "Edit Tab Preferences…" button that opens the file.

### Phase 4: Companion + packaging
- `companion/build.sh`: run `agent/build.sh`, copy the binary to `DiaPlus.app/Contents/Helpers/diaplus-agent` and the
  metallib to `Contents/Resources/mlx-swift_Cmlx.bundle/Contents/Resources/default.metallib`, then sign it.
- `companion/Sources/AgentService.swift`: install and remove the launchd plist (Sockets + `ProgramArguments` → helper),
  mirroring `BackgroundAgent` in `Background.swift`. Install it when DiaPlus patches, and remove it on Restore Original.
- `.github/workflows/{ci,release}.yml`: build the agent. GitHub macOS runners have Xcode for the metal compiler.

### Phase 5: Tests
- In `tests/run.sh`, a new numbered block: build `agent/` and run `diaplus-agent --selftest`.
- The existing `-Werror` dylib/companion builds cover `Agent.m`.

## Later skills (no work now; the architecture already makes room)
| Skill | Sensor to add (dylib) | Agent | Actuator |
|---|---|---|---|
| Stale tabs | first-seen / last-active timestamps (create hook exists; add an activation check) | `stale` skill: rules + model wording | `suggest` → popup with "Close?" |
| What to work on | tabs, history, page text of the active tab | `suggest` skill | popup |
| Popup agent / ask when unsure | — | returns `ask` actions instead of `Others` | `NSPanel` anchored in the sidebar (template: `TweakCommandPanel`, `CommandBar.m:180`) |
| Learns your grouping | detect manual moves after organize | appends rules to `tab-preferences.md` | — |

## Verification
1. `./tests/run.sh` passes: builds, plus the agent selftest asserts.
2. `./companion/build.sh --launch`, patch Dia, then turn on Settings → DiaPlus → AI Tabs.
3. Run `nc -U ~/Library/Application\ Support/diaplus/agent.sock` with a hand-written organize request; a JSON actions
   reply should come back, and launchd should have started the helper.
4. In Dia, ⌘L → "Organize Tabs with AI" on the current 21 tabs. Expected:
   - groups match the preferences;
   - pinned tabs and the active tab are untouched;
   - no new group has fewer than 3 tabs.
5. Open a new math YouTube video and switch away. Within about 15s it should join **School**.
6. Quit the agent (`launchctl kill`) and trigger organize again. Dia gets a beep, with no hang and no crash.

After approval, this plan gets saved as the spec at
`docs/superpowers/specs/2026-11-30-local-agent-tab-organizer-design.md` before Phase 0.
