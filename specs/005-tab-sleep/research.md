# Research: Tab Sleep

## Story 0 probe, 2026-12-25, Dia 1.62.1: PASSED for one throwaway tab

A temporary build called `-[ArcWebContents discard]` on a background Wikipedia tab. The probe could only discard Wikipedia tabs.

| Check | Result |
|---|---|
| Stays in the sidebar with title and address | Yes |
| Memory released | 140 MB process gone at the first check, 0.5 s later |
| Wakes when selected | Yes, loaded again in 0.7 s |
| `state` | 0 awake, 1 asleep, 0 after waking; same `ArcWebContents` object and session id |
| `visibility` | 2 for the front tab, 0 for background tabs |
| `audible` | 1 for the playing video only |

## Memory by tab (process footprint; JS heap in brackets)

| Tab | Memory |
|---|---|
| YouTube (playing) | 395 MB (92) |
| Gmail | 243 MB (122) |
| Slack | 223 MB (129) |
| GitHub | 139 MB (40) |
| Google Drive | 249 MB (137) |

Tabs were matched to processes with a 500 ms busy loop per tab. Embedded frames from other sites run in further processes that are not counted here.

## Findings that shape the plan

- After a launch Dia had live pages for only 5 of 13 tabs. The rest load when first selected, so tab sleep must skip tabs with no live page.
- `gOwners` in `src/Tabs.m` already tracks every live page; tab sleep needs an accessor, not new hooks.

## Not tested yet

- Split view, and Back/Forward history after waking.
- Pinned and grouped tabs, heavy web apps (Gmail, Slack), and pages that ask before closing.
- A real call or screen share. `tabTraits` reports media recording (1), tab capture (2), picture in picture (10), desktop capture (11) and WebRTC (13), and any of them keeps a tab awake.

## Built feature, 2026-12-25: end-to-end check in live Dia

With a 15 s test delay, an untouched background Wikipedia tab went to sleep on its own and stayed in the sidebar. Tabs on the never-sleep list and the visible tab stayed awake.

**Typing gate passed**: after the user typed in a Wikipedia search box and switched away, the tab was reported as "typed in" and stayed awake.

**Default 5-minute delay, the user's own 13 tabs, one run**: Gmail, Slack, Google Drive and GitHub all slept.

| | Before | After |
|---|---|---|
| Dia in total | 2,426 MB, 22 processes | 1,756 MB, 17 processes |
| Pages | 1,508 MB | 695 MB |
