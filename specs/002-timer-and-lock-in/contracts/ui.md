# Contracts: module interfaces and visual/motion contract

## C1. Code interfaces (declared in `src/Common.h` and `src/TimerParse.h`; owners in brackets)

```objc
// src/TimerParse.h (Foundation only) [TimerParse.m]
typedef NS_ENUM(NSInteger, TweakParseKind) { TweakParseInvalid, TweakParseDuration, TweakParseClock, TweakParseStopwatch };
@interface TweakTimerParseResult : NSObject
@property (nonatomic) TweakParseKind kind;
@property (nonatomic) NSTimeInterval seconds;      // Duration
@property (nonatomic, strong) NSDate *target;      // Clock
@property (nonatomic) BOOL passed;                 // Clock, no day word, already past
@property (nonatomic, copy) NSString *name, *reading, *error;
@end
TweakTimerParseResult *TweakTimerParse(NSString *input, NSDate *now, NSCalendar *cal);
NSString *TweakTimerFormatDuration(NSTimeInterval seconds);   // "25 min", "1 h 15 min", "1 min 30 s"

// Timer [Timer.m]
void TweakTimerInstall(void);
BOOL TweakTimerAvailable(void);                 // host class found (health)
BOOL TweakTimerTogglePanel(NSWindow *window);   // ⌥⌘T; NO if no button in that window

// Lock-in [LockIn.m]
void TweakLockInInstall(void);
BOOL TweakLockInAvailable(void);                // host class found (health)
// For the Now shelf: YES while a session is active.
BOOL TweakLockInShelfStatus(NSString **goal, NSDate **start, NSDate **end);
extern NSNotificationName const TweakLockInDidChangeNotification;   // posted on start / end / extend

// Tab groups [Tabs.m, owned by the lock-in implementer]
// groups: @{ @"groupId": NSString, @"title": NSString, @"sessionIds": NSArray<NSNumber*> } in Dia order.
// sessionIdByURL: every web contents of `window` (grouped or not), URL → sessionId. Ambiguous URLs are omitted.
void TweakTabsGroupsSnapshot(NSWindow *window, void (^body)(NSArray<NSDictionary *> *groups, NSDictionary<NSString *, NSNumber *> *sessionIdByURL));
// Creates one collapsed group titled "Locked" holding `sessionIds`; done(groupId or nil) on main.
void TweakTabsLock(NSWindow *window, NSArray<NSNumber *> *sessionIds, void (^done)(NSString *groupId));
// entries: @{ @"sessionId": NSNumber, @"groupId": NSString (optional) }. Re-adds to groups, ungroups the rest; done on main.
void TweakTabsRestore(NSWindow *window, NSArray<NSDictionary *> *entries, void (^done)(void));

// Sidebar pill notice [Sidebar.m, owned by the lock-in implementer]
// Shows `text` (with a lock glyph, tinted) in the sidebar URL pill for 2 s and shakes the pill once.
// Returns NO when the window has no DiaPlus URL pill (the caller then shows its own capsule).
BOOL TweakSidebarShowNotice(NSWindow *window, NSString *text, NSColor *tint);
```

## C2. Visual contract (matches `design/ideas/*.png`)

- **Colors:**
  - Timer orange `sRGB(1.00, 0.62, 0.04)`
  - Lock-in crimson `sRGB(0.90, 0.26, 0.36)`
  - Labels use `labelColor`, `secondaryLabelColor`, `tertiaryLabelColor`
  - Fills are `labelColor` at 6–9% alpha
  - Everything adapts to light and dark through dynamic `NSColor`s, like `Sidebar.m dyn()`
- **When color shows:** only while running *and* shown, or in the done moment. Idle and tucked states are gray (the "calm" rule).
- **Corners:** every rounded layer sets `cornerCurve = kCACornerCurveContinuous`.
  - Radii: panels 12, rows 9, chips/capsules height/2, buttons 7, footer hover tile 7, shelf container 10.
- **Type:** system font. Times use `monospacedDigitSystemFont`.
  - Row time 20 medium, shelf time 13 medium, captions 11 regular, section headers 10 semibold uppercase tertiary.
- **Symbols:**
  - `timer`, `stopwatch`, `lock`, `lock.fill`, `lock.open`, `bell.fill`, `bell.slash`, `pause.fill`, `play.fill`, `flag.fill`, `xmark`, `arrow.counterclockwise`, `checkmark.circle.fill`, `plus`
- **Panel sizes:** the timer panel is 320 wide, rows 58, field 34; the lock-in panel is 300 wide, rows 38.
- **Shelf:** rows 28, inset 8, max 4 rows (soonest first; lock-in row first).

## C3. Motion contract

- **Default spring:** critically damped (damping ratio 1, response 0.3 s), starting from the presentation value (see `Downloads.m animateProgressTo:`).
- **Shelf show/hide:** height spring plus opacity. Tucking moves the shelf down into the timer button (scale toward the button origin).
- **Done card:** rises 8 pt from the timer button with a spring and fades in. On dismiss it reverses the same path.
- **Reject (locked click):**
  - **Shake:** horizontal shake of the clicked row or tile, keyframes `[0, -6, 6, -4, 4, -2, 0]` pt over 0.32 s.
  - **Spit away:** a crimson `lock.fill` glyph layer pops from the click point, scaling 0.6 → 1.0 while moving up 8 pt and fading 1 → 0 over 0.35 s.
- **Hold to end:** the fill grows linearly over 5.0 s, the label reads "Keep holding · N s", and releasing early drains it with the default spring.
- **Reduce Motion** (`NSWorkspace.accessibilityDisplayShouldReduceMotion`): shakes become a 150 ms opacity dip to 0.5, and springs become 0.2 s cross-fades.

## C4. Copy

Exact strings: "Show in sidebar", "Lock in · N min", "Keep holding · N s", "+10 min", "Hold to end early", "X is locked · N min", "Some sites may still notify", "What are you locking in on?" (placeholder), "25m, 1:30, 4pm tmrw" (timer placeholder).
- **Done card title:** exactly the timer name, or its length ("5 min") when unnamed. Never "is done".
