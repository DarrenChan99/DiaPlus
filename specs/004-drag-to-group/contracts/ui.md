# Contracts: Drag to group

## C1. Code interfaces

```objc
// TabMerge.h (pure, Foundation only)
BOOL TweakMergeBand(CGFloat fraction);                       // 0.25...0.75 inclusive
BOOL TweakMergeAllowed(NSDictionary *src, NSDictionary *dst); // see data-model.md
NSString *TweakMergeTitle(NSString *hostA, NSString *hostB);  // shared host or @""

// Common.h
void TweakTabsMerge(NSWindow *window, NSNumber *targetSid, NSNumber *draggedSid, void (^done)(BOOL ok));
void TweakDragGroupInstall(void);
```

`TweakTabsMerge` re-checks both tabs are still loose in that window (fresh `withLooseTabs`) before grouping; otherwise `done(NO)`, no change.

## C2. Visual

- **Merge highlight**: a rounded rect over the target row's AX frame, inset 2pt, corner radius 8, fill `controlAccentColor` at 18% alpha, 1.5pt stroke at 60%. Non-interactive (`hitTest:` → nil), added to the sidebar window's content view at top.
- **Motion**: fade in 0.12s ease-out on target set; fade out 0.1s on clear/end. Respects Reduce Motion (no fade, instant).
- **After merge**: no extra animation; Dia animates its own group creation.

## C3. Probe log format (Phase 0 only)

`[daypatch.probe] <event> key=value ...`, events: `begin` (source class, pasteboard types + first string per type), `move` (point, ax role/label/frame, row fraction, mapped sid), `end` (point, op, ax label, mapped sid). Rate-limited to one `move` per 100ms.
