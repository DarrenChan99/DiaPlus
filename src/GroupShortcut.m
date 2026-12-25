// ⌘G: put the current tab, or every selected tab, into a new tab group, using Dia's own
// "New Group with Tab(s)" command. Dia's tab-group calls for extensions only take
// session ids, which unloaded tabs don't have; Dia's own command works on any tab.
// That command lives in the tab's context menu, so we right-click the active tab's row
// (which keeps a multi-selection, as a real right-click does) and pick it as the menu opens.
#import "Common.h"

static NSString *const kItemPrefix = @"New Group with Tab";   // "…Tab" / "…Tabs"
static BOOL gPending;   // the next context menu to open is ours

static void textsUnder(NSView *v, int depth, NSMutableArray *out) {
    if (depth > 6) return;
    if ([v isKindOfClass:NSTextField.class] && [(NSTextField *)v stringValue].length) [out addObject:[(NSTextField *)v stringValue]];
    for (NSView *sub in v.subviews) textsUnder(sub, depth + 1, out);
}

static void findRows(NSView *v, NSString *title, NSMutableArray *out) {
    if ([NSStringFromClass(v.class) isEqualToString:@"TabUI.TabView"]) {
        NSMutableArray *t = [NSMutableArray array];
        textsUnder(v, 0, t);
        if ([t.firstObject isEqualToString:title]) [out addObject:v];
        return;
    }
    for (NSView *s in v.subviews) findRows(s, title, out);
}

static NSMenuItem *findItem(NSMenu *m, int depth) {
    for (NSMenuItem *it in m.itemArray) {
        if ([it.title hasPrefix:kItemPrefix] || [it.title isEqualToString:@"New Tab Group"]) return it;
        if (it.submenu && depth < 2) { NSMenuItem *f = findItem(it.submenu, depth + 1); if (f) return f; }
    }
    return nil;
}

BOOL TweakGroupSelectedTabs(NSWindow *w) {
    if (![NSStringFromClass(w.class) isEqualToString:@"Window.PlatformWindow"]) return NO;
    if ([w.firstResponder isKindOfClass:NSText.class]) return NO;   // typing in a field (e.g. Find): ⌘G stays Find Next
    // 1. A menu-bar command, if Dia has one.
    NSMenuItem *bar = findItem(NSApp.mainMenu, 0);
    if (bar) {
        [bar.menu update];
        NSLog(@"[daypatch] group: menu bar \"%@\" enabled=%d", bar.title, bar.isEnabled);
        if (bar.isEnabled) return [NSApp sendAction:bar.action to:bar.target from:bar];
    }
    // 2. Right-click the active tab's row.
    NSString *title = nil;
    @try { title = [TweakActiveTabForWindow(w) valueForKey:@"title"]; } @catch (__unused NSException *e) {}
    NSMutableArray *rows = [NSMutableArray array];
    if (title.length) findRows(w.contentView.superview ?: w.contentView, title, rows);
    NSLog(@"[daypatch] group: active \"%@\" rows=%lu", title, (unsigned long)rows.count);
    if (rows.count != 1) return NO;   // sidebar hidden, or the title is ambiguous
    NSView *row = rows.firstObject;
    NSPoint pt = [row convertPoint:NSMakePoint(NSMidX(row.bounds), NSMidY(row.bounds)) toView:nil];
    gPending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ gPending = NO; });
    NSEvent *down = [NSEvent mouseEventWithType:NSEventTypeRightMouseDown location:pt modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime
                                   windowNumber:w.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    [w sendEvent:down];   // a context menu runs its tracking loop inside this call
    return YES;
}

void TweakGroupShortcutInstall(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:NSMenuDidBeginTrackingNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
        if (!gPending) return;
        gPending = NO;
        NSMenu *m = n.object;
        NSMenuItem *it = findItem(m, 0);
        NSLog(@"[daypatch] group: context menu items=%ld found=\"%@\" enabled=%d", (long)m.numberOfItems, it.title, it.isEnabled);
        [m cancelTrackingWithoutAnimation];
        if (it.isEnabled) dispatch_async(dispatch_get_main_queue(), ^{ [NSApp sendAction:it.action to:it.target from:it]; });
    }];
}
