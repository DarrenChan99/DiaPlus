# Data model: Timer and lock-in

All dates are absolute (`NSDate`, stored as seconds since 1970 in JSON). Files live in `~/Library/Application Support/diaplus/`. They're written atomically, and a corrupt file is treated as empty.

## TimerParseResult (`TweakTimerParse(NSString *input, NSDate *now, NSCalendar *cal)`)

| field | type | rule |
|---|---|---|
| kind | enum `TweakParseInvalid`, `TweakParseDuration`, `TweakParseClock`, `TweakParseStopwatch` | `sw` / `stopwatch` alone → Stopwatch |
| seconds | NSTimeInterval | Duration only. 1 s ≤ seconds ≤ 86 400, otherwise Invalid with `error = "Up to 24 h"` |
| target | NSDate | Clock only. Today's date at that wall-clock time, or tomorrow's if a day word is present |
| passed | BOOL | Clock only, no day word, and target ≤ now. The UI then offers "↩ for tomorrow", and committing adds 1 day |
| name | NSString or nil | Leftover words joined by single spaces, first letter capitalized ("tea" → "Tea"). Never persisted beyond the timer's life |
| reading | NSString | The preview text: "25 min", "1 h 15 min", "1 min 30 s", "Today, 4:00 PM", "Tomorrow, 4:00 PM", "9:00 AM has passed · ↩ for tomorrow", "Tea · 4 min", "Stopwatch". Uses the system 12/24-h setting via `NSDateFormatter` with `timeStyle = .short` |
| error | NSString or nil | "Up to 24 h" or nil |

**Grammar** (case-insensitive, whitespace-separated tokens; each token type at most once):
- **Duration token:**
  - `^\d+$` → minutes
  - `^(\d+)h(\d+)?m?$`, `^(\d+)m$`, `^(\d+)s$`
  - an `h` token followed by an `m` token (`1h 15m`)
  - `^(\d{1,2}):(\d{2})$` → M:SS, **unless** the hour part has a leading zero or is ≥ 13, which makes it a clock time
  - `^(\d+):(\d{2}):(\d{2})$` → H:MM:SS
- **Clock token:**
  - `^(\d{1,2})(:(\d{2}))?(am|pm)$`, or that number followed by a separate `am`/`pm` token
  - `noon` (12:00)
  - `midnight` (00:00 of the *next* day when no day word is given; with `tomorrow` it means 00:00 the day after tomorrow)
  - 24-h `HH:MM` per the rule above
  - Hours 1–12 with am/pm; 0–23 for 24-h
- **Day words:** `tomorrow` | `tmrw` | `tmr`. They're only valid with a clock token, otherwise Invalid.
- **Combining:** a duration token and a clock token together → Invalid. A name word is any other token.
- **Invalid:** zero, negative or unparseable input → Invalid with reading "".

## Timer (`timers.json` → `{"timers":[…], "usage":{…}, "showInSidebar":bool}`)

| field | type | rule |
|---|---|---|
| id | string UUID | |
| kind | "countdown" \| "clock" \| "stopwatch" | |
| name | string? | From TimerParseResult.name |
| length | number? | Countdown seconds (for "+1", ↻ and "5 min" captions) |
| end | number? | Countdown/clock: absolute end. When paused, nil |
| remaining | number? | Paused countdown: seconds left |
| started | number | Creation time ("Started 3:13 PM") |
| swStart | number? | Stopwatch: running-since date, nil when paused |
| swAccum | number | Stopwatch: accumulated seconds |
| laps | [number] | Stopwatch lap totals |
| doneAt | number? | Set when a countdown fires. The row stays until acknowledged |
| acked | bool | The done card was dismissed or acted on (stops the second chime) |

**State transitions:**
- **Countdown/clock:** running → paused → running → done (now ≥ end) → acked/removed. ↻ restarts with `length`, which for clock timers is the original span. "+1" sets `end = now + 60` and clears `doneAt`.

## DurationUsage (`timers.json.usage`)

Map of `"<seconds>"` → [use dates], pruned to the last 30 days. Countdowns only (clock targets and stopwatches don't count).
- **Chips:** the top 4 by count, ties broken by most recent use.
- **Defaults** until 4 distinct durations exist: fill from [300, 900, 1500, 3600].

## LockSession (`lockin.json`; absent when no session)

| field | type | rule |
|---|---|---|
| space | string | The scripting active profile name when started |
| windowId | string | NSWindow.identifier |
| goal | string? | Optional |
| end | number | Absolute |
| items | [LockItem] | |
| restore | [RestoreEntry] | Written **before** moving tabs |
| lockedGroupId | string? | Dia's id of the created "Locked" group |
| reach | int | Count of rejected activations |
| started | number | |

**LockItem**: `{ kind: "pinned"|"group"|"other", key: string, title: string, notify: bool }`.
- **key:** pinned = URL (pinned tabs rarely change URL host), group = Dia groupId, other = "other".
- **Resolved at start:** into lockedTabIds (scripting tabIds), stored as `lockedTabs: [{tabId, sessionId?, url, title, pinned}]`.

**RestoreEntry**: `{ sessionId: number, groupId: string? }`. groupId nil means it was loose. Pinned tabs are never moved, so they have no entry.

**State transitions:**
- **Normal end:** idle → active (tabs moved) → ending (timer or 5 s hold) → restore → idle.
- **On launch with a lockin.json:** if end is in the future, resume (re-gray, re-watch, without moving again). Otherwise restore and delete.

## LockPicks (`lockin-picks.json`)

`{ "<space name>": { items: [{kind, key, notify}], minutes: number } }`. Written when a session starts. Defaults: nothing locked, 45 minutes.
