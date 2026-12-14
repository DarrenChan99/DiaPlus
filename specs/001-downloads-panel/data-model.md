# Data model: DiaPlus downloads panel

## Download (read-only, from `<profile>/History` → `downloads`)

| Field | Source | Type / constraint |
|---|---|---|
| `Download.id` | `downloads.id` | int64, unique, row identity across refreshes |
| `Download.path` | `target_path` | string, absolute. Empty means the row is skipped |
| `Download.partialPath` | `current_path` | string. Used only while `state = inProgress` (the `.crdownload` file) |
| `Download.name` | last path component of `path` | string. Shown middle-truncated, keeping the extension |
| `Download.received` | `stat(partialPath).st_size` while in progress, else `received_bytes` | int64 ≥ 0 |
| `Download.total` | `total_bytes` | int64 ≥ 0. **0 = unknown**, which gets an indeterminate ring |
| `Download.state` | `state` | enum: `0 inProgress`, `1 complete`, `2 cancelled`, `3 interrupted` (shown as "Failed"). Any other value counts as `interrupted` |
| `Download.finished` | `end_time` | WebKit µs since 1601-01-01 → `NSDate` (`/1e6 − 11644473600`). 0 means not finished |
| `Download.exists` | `access(path, F_OK) == 0` | bool, computed on each refresh. Complete + missing shows as "Moved or deleted" |

**Query**: `SELECT id, target_path, current_path, received_bytes, total_bytes, state, end_time FROM downloads ORDER BY start_time DESC LIMIT 20`

**Display state** (derived; one per row):

```
inProgress ──(state→1)──▶ complete ──(file gone)──▶ missing
     │
     ├─(state→2)──▶ cancelled
     └─(state→3)──▶ failed
```

| Display state | Status line | Open/drag | Look |
|---|---|---|---|
| complete | `460 KB · 2h` | yes | normal |
| inProgress | progress bar + `120 of 512 MB` (or `120 MB` if total unknown) | no | normal |
| missing | `Moved or deleted` | no | 45% opacity |
| cancelled / failed | `Cancelled` / `Failed` | no | secondary text |

## PanelSnapshot (in memory, per window)

- `profileDir`: string, from `TweakProfileDirFor(window)`.
- `historyMTime`: `timespec`. The query re-runs only when it changes.
- `downloads`: array of up to 20 `Download` records.
- `activeCount`: count of `inProgress` rows. It drives the button's ring and the 1 s tick; at 0 the timer stays at idle rate.
