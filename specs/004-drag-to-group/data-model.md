# Data model: Drag to group

No persisted data. Runtime only.

## DragState (DragGroup.m, one per active drag; nil otherwise)

| Field | Type | Notes |
|-------|------|-------|
| window | NSWindow (weak) | sidebar window the drag started in |
| draggedSid | NSNumber | session id of the dragged tab; nil → not a tab drag, ignore |
| tabs | NSDictionary title → @{sid, host, loose, locked} | snapshot at drag start; duplicate titles map to NSNull (ambiguous) |
| targetSid | NSNumber? | current merge target, nil if none |
| highlight | NSView? | overlay over target row |

**Transitions**: idle → (session begins with a tab) dragging → (moved: target set/cleared, highlight updated) → (ended) idle. On end with targetSid set → `TweakTabsMerge`.

## TabMerge inputs (pure)

- `TweakMergeBand(CGFloat f)` → BOOL, `f` = (cursorY − rowMinY) / rowHeight.
- `TweakMergeAllowed(NSDictionary *src, NSDictionary *dst)` → BOOL: both non-nil, not NSNull, `loose` YES, `locked` NO, sids differ.
- `TweakMergeTitle(NSString *hostA, NSString *hostB)` → host if equal (case-insensitive, `www.` stripped, non-empty), else `@""`.
