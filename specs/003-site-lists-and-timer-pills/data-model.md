# Data model: Site lists and timer pills

All files live in `~/Library/Application Support/diaplus/` and are written atomically as JSON.

## Item (timers.json, extends 002)

| Field | Type | Rule |
|---|---|---|
| `hidden` | bool | Optional. Absent or `false` means shown. Written only when `true`. Toggled by the panel row's eye button. |

## SiteList (lockin-sites.json)

File shape: `{ "lists": [SiteList, …] }`, in display order (newest last).

| Field | Type | Rule |
|---|---|---|
| `id` | string | A UUID, immutable. |
| `name` | string | Trimmed, 1–32 characters. Empty becomes "Untitled". |
| `mode` | string | `"block"` or `"allow"`. Default `"block"`. |
| `domains` | [string] | Each value is the output of `TweakFocusDomain`: lowercase, no scheme, no `www.`, no port or path. Unique. At most 200. |
| `on` | bool | Always-on switch. Default `false`. |

**Derived**: `locked = active session's siteLists contains id`. A locked list can't be edited, deleted or have its pick changed.

## Session (lockin.json, extends 002)

| Field | Type | Rule |
|---|---|---|
| `siteLists` | [string] | SiteList ids attached at start. Unknown ids are ignored. |

A session is valid with locked tabs **or** with `siteLists` non-empty (FR-015).

## Picks (lockin-picks.json, extends 002)

Items gain kind `"site"`, with `key` = the SiteList id.

## Active set (runtime)

`active = { l ∈ lists | l.on } ∪ { l ∈ lists | l.id ∈ session.siteLists }`, passed to `TweakFocusVerdict` as dictionaries `{name, mode, domains}`.

## TurnAway record (runtime, not persisted)

`tabId → { url, step ∈ {1,2} }`. Cleared when that tab's URL is allowed or the tab is gone.

## Footer pick inputs (runtime)

Descriptors for `TweakTimerFooterPick`: `@{ @"stopwatch": BOOL, @"hidden": BOOL, @"running": BOOL, @"remaining": seconds (timers), @"started": NSDate }`.
