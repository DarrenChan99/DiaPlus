# Contracts: Site lists and timer pills

## C1. Code interfaces

```objc
// src/TimerParse.h (Foundation only) [TimerParse.m]
// items: data-model.md "Footer pick inputs". Writes the index of the timer pill and the stopwatch
// pill into *timer / *stopwatch, or NSNotFound. Rule: research.md R2.
void TweakTimerFooterPick(NSArray<NSDictionary *> *items, NSUInteger *timer, NSUInteger *stopwatch);

// src/FocusRules.h (Foundation only) [FocusRules.m]
// "https://www.Discord.com:443/x?y" → "discord.com"; "x.com" → "x.com"; "hello" / "" / "http://" → nil.
NSString *TweakFocusDomain(NSString *input);
// YES if host is domain or a subdomain of it, on a label boundary.
BOOL TweakFocusHostMatches(NSString *host, NSString *domain);
// lists: @[@{@"name", @"mode": @"block"|@"allow", @"domains": @[...]}].
// Returns the name of the list that blocks `url`, or nil if allowed. Only http/https can be blocked.
// Block beats allow. If any allow list is active (with ≥1 domain), the host must match one of them.
// An allow-block verdict returns the first active allow list's name.
NSString *TweakFocusVerdict(NSString *url, NSArray<NSDictionary *> *lists);
```

LockIn.m internals (not exported): `loadSites()`, `saveSites()`, `activeSiteLists()`, `refreshSiteWatcher()`, `siteTick()`.

## C2. Visual contract

- **Timer pill**:
  - Text: 10 pt `monospacedDigitSystemFont` medium, `secondaryLabelColor` (`labelColor` on hover).
  - Fill: `dyn(1, 0.08, 0, 0.055)`, hover `dyn(1, 0.12, 0, 0.08)`, pressed `labelColor @ 0.14`.
  - Shape: 12 pt tall, 5 pt side padding, radius 4, continuous corners. Max width 44 pt with middle truncation.
  - Stack: 2 pt gap, timer on top. A single pill is centered vertically on the host.
- **Timer glyph** (nothing shown): `timer` 13 pt medium, `secondaryLabelColor`, hover tile as in 002. Never orange.
- **Eye toggle** (panel row, shown with the other hover controls, and always visible when hidden): `eye` / `eye.slash` 11 pt, `TweakIconButton`, AX label "Show in footer" / "Hide from footer". A hidden item's time text uses `tertiaryLabelColor`.
- **Lock button**:
  - Idle: `lock` 13 pt gray.
  - Any list on, no session: the same, plus a 5 pt crimson dot at its top-right, inset 3 pt.
  - Session: a capsule with `lock.fill` 9 pt and the time at 10 pt mono, crimson text, `crimson @ 0.16` fill, 20 pt tall, 6 pt padding, right-aligned to the host's maxX + 6 and growing inward.
- **Sites section** (lock-in start panel, below "Lock", above "For"):
  - Header `sectionLabel(@"Sites")`.
  - Rows are 34 pt: mode glyph (`nosign` for block, `checkmark.shield` for allow) · name · "4 sites" in tertiary text · a pick checkmark in the existing row style · a mini `NSSwitch` labelled "Always on".
  - Last row: "+ New list".
- **Editor** (replaces the panel content in place; ← back returns):
  - Name field.
  - `NSSegmentedControl` "Block these | Only allow these".
  - Domain field (placeholder "Add a site, e.g. discord.com"; ↩ adds).
  - Chips that wrap, each with ✕.
  - A destructive "Delete list" button that confirms inline by changing to "Delete? Click again" for 3 s.
- **Turned-away notice**: the existing `reject(w, nil, …)` / `notice(w, title)` with title "<host> is blocked · <list>".

## C3. Motion contract

- A pill appearing or disappearing animates opacity 0↔1 and scale 0.9↔1 from its own center. Spring damping 1.0, response 0.3. The exit is the reverse of the entry.
- Changes in pill width animate `bounds.size.width` with the same spring, from the presentation value.
- A stack change (one pill to two) moves the existing pill to its new y with the same spring. It never jumps.
- The editor slides in from the right 12 pt with a fade, and back slides out to the right (symmetric).
- Reduce Motion: every one of the above becomes a 0.2 s opacity cross-fade.
- Press feedback happens on mouse-down: scale 0.96, 0.1 s.
