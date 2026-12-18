// Lock-in: a footer button in Dia's right slot (where "Recent tabs" was), a panel to pick
// what to lock and for how long, and the session engine. Locked tabs fold into one
// collapsed "Locked" group (Tabs.m), locked pinned tiles go gray, and clicks on locked
// rows and tiles are swallowed. Anything else that lands on a locked tab (⌃Tab, menus,
// the command bar) is bounced back to the previous tab. The session lives in lockin.json
// (with the restore map, written before any tab moves), so a crash or relaunch resumes
// or restores it. Site lists (lockin-sites.json) ride along: attached to a session or always on,
// a 4 Hz watcher turns away any window whose active tab is on a blocked site.
#import "Common.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>

NSNotificationName const TweakLockInDidChangeNotification = @"TweakLockInDidChangeNotification";

static NSString *const kHostClass = @"TabSidebar.FooterOverflowButtonView";
static const void *kButtonKey = &kButtonKey;
static const CGFloat kPanelW = 300, kRowH = 38, kSiteH = 34;

#pragma mark - Helpers

static NSColor *crimson(void) { return [NSColor colorWithSRGBRed:0.90 green:0.26 blue:0.36 alpha:1]; }

static NSColor *dyn(CGFloat darkWhite, CGFloat darkAlpha, CGFloat lightWhite, CGFloat lightAlpha) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *a) {
        BOOL dark = [[a bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua];
        return dark ? [NSColor colorWithWhite:darkWhite alpha:darkAlpha] : [NSColor colorWithWhite:lightWhite alpha:lightAlpha];
    }];
}
static NSColor *fillSoft(void) { return dyn(1, 0.08, 0, 0.055); }
static NSColor *fillHover(void) { return dyn(1, 0.12, 0, 0.08); }

static NSImage *symbol(NSString *name, CGFloat size, NSFontWeight weight) {
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:weight]];
}
static BOOL reduceMotion(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

static NSTextField *label(NSString *text, CGFloat size, NSFontWeight weight, NSColor *color) {
    NSTextField *l = [NSTextField labelWithString:text ?: @""];
    l.font = [NSFont systemFontOfSize:size weight:weight];
    l.textColor = color;
    l.lineBreakMode = NSLineBreakByTruncatingTail;
    return l;
}
static NSTextField *monoLabel(CGFloat size, NSFontWeight weight, NSColor *color) {
    NSTextField *l = label(@"", size, weight, color);
    l.font = [NSFont monospacedDigitSystemFontOfSize:size weight:weight];
    return l;
}
static NSTextField *sectionLabel(NSString *text) {
    return label(text.uppercaseString, 10, NSFontWeightSemibold, NSColor.tertiaryLabelColor);
}

// Critically damped spring (damping ratio 1, response 0.3 s) from what's on screen.
static void springTo(CALayer *layer, NSString *keyPath, NSNumber *from, NSNumber *to, NSString *key) {
    if (reduceMotion()) return;
    CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:keyPath];
    a.mass = 1;
    a.stiffness = pow(2 * M_PI / 0.3, 2);
    a.damping = 4 * M_PI / 0.3;
    a.fromValue = from;
    a.toValue = to;
    a.duration = a.settlingDuration;
    [layer addAnimation:a forKey:key];
}

static NSString *timeString(NSTimeInterval s) {
    long t = (long)ceil(MAX(0, s));
    return t >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", t / 3600, t / 60 % 60, t % 60]
                     : [NSString stringWithFormat:@"%ld:%02ld", t / 60, t % 60];
}
static NSString *clockString(NSDate *d) {
    NSDateFormatter *f = [NSDateFormatter new];
    f.timeStyle = NSDateFormatterShortStyle;
    f.dateStyle = NSDateFormatterNoStyle;
    return [f stringFromDate:d];
}

static void collectViews(NSView *root, NSString *needle, NSMutableArray<NSView *> *out) {
    if ([NSStringFromClass(root.class) containsString:needle]) [out addObject:root];
    for (NSView *s in root.subviews) collectViews(s, needle, out);
}

// In-process AppleScript (AppleEvents to self need no permission), like Common.m.
static NSString *scriptString(NSString *s) {
    return [[s stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"] stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
}
static void runScript(NSString *src) {
    NSDictionary *err = nil;
    [[[NSAppleScript alloc] initWithSource:src] executeAndReturnError:&err];
    if (err) NSLog(@"[daypatch] lock-in script failed: %@", err[NSAppleScriptErrorMessage]);
}

#pragma mark - Files

static NSString *supportPath(NSString *name) {
    NSString *dir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject stringByAppendingPathComponent:@"diaplus"];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
    return [dir stringByAppendingPathComponent:name];
}
static id readJSON(NSString *path, Class kind) {
    NSData *d = [NSData dataWithContentsOfFile:path];
    id o = d ? [NSJSONSerialization JSONObjectWithData:d options:NSJSONReadingMutableContainers error:nil] : nil;
    return [o isKindOfClass:kind] ? o : nil;   // corrupt = empty
}
static void writeJSON(NSString *path, id obj) {
    NSData *d = [NSJSONSerialization dataWithJSONObject:obj options:0 error:nil];
    if (d) [d writeToFile:path atomically:YES];
}
static NSString *sessionPath(void) { return supportPath(@"lockin.json"); }
static NSString *picksPath(void) { return supportPath(@"lockin-picks.json"); }

#pragma mark - Scripting

static NSString *tabIdOf(id t) {
    @try { id v = [t valueForKey:@"tabId"]; return [v isKindOfClass:NSString.class] ? v : [v description]; }
    @catch (__unused NSException *e) { return nil; }
}

static NSWindow *windowWithId(NSString *wid) {
    if (!wid) return nil;
    for (NSWindow *w in NSApp.windows) if ([w.identifier isEqual:wid]) return w;
    return nil;
}

// The active space's tabs in this window: @{tabId, url, title, pinned}, in scripting order.
static NSArray<NSDictionary *> *scriptTabs(NSWindow *w) {
    NSMutableArray *out = [NSMutableArray array];
    @try {
        for (id t in [TweakScriptWindowFor(w) valueForKey:@"appleScriptTabs"]) {
            NSString *tid = tabIdOf(t);
            id url = [t valueForKey:@"URL"], title = [t valueForKey:@"title"];
            if ([url isKindOfClass:NSURL.class]) url = [url absoluteString];
            if (!tid) continue;
            [out addObject:@{@"tabId": tid, @"url": [url isKindOfClass:NSString.class] ? url : @"",
                             @"title": [title isKindOfClass:NSString.class] ? title : @"",
                             @"pinned": @([[t valueForKey:@"isPinned"] boolValue])}];
        }
    } @catch (__unused NSException *e) {}
    return out;
}

static NSString *activeTabId(NSWindow *w) { return tabIdOf(TweakActiveTabForWindow(w)); }

static NSString *spaceName(NSWindow *w) {
    @try { id n = [[TweakScriptWindowFor(w) valueForKey:@"activeProfile"] valueForKey:@"name"]; if ([n isKindOfClass:NSString.class]) return n; }
    @catch (__unused NSException *e) {}
    return @"";
}

// The browser window to use: the one with this id, else any window that has scripting tabs.
static NSWindow *browserWindow(NSString *preferred) {
    NSWindow *w = windowWithId(preferred);
    if (w && TweakScriptWindowFor(w)) return w;
    for (NSWindow *c in NSApp.windows) if (c.identifier && TweakScriptWindowFor(c) && scriptTabs(c).count) return c;
    return nil;
}

#pragma mark - Session state

static NSMutableDictionary *gSession;          // lockin.json (+ "lockedTabs")
static NSMutableArray<NSMutableDictionary *> *gLocked;   // @{tabId, sessionId?, url, title, pinned, notify, injected?, injectedAt?}
static BOOL gEnding;
static id gMonitor;
static NSTimer *gWatcher;
static NSString *gPrevAllowed;
static CFTimeInterval gLastBounce;
static NSUInteger gBounces;
static NSHashTable<NSView *> *gGrayed;
static __weak NSView *gDock;

static BOOL sessionActive(void) { return gSession && !gEnding; }
static NSTimeInterval sessionEnd(void) { return [gSession[@"end"] doubleValue]; }
static NSTimeInterval remaining(void) { return sessionEnd() - NSDate.date.timeIntervalSince1970; }
static NSString *sessionWindowId(void) { return gSession[@"windowId"]; }
static void announce(void) { [NSNotificationCenter.defaultCenter postNotificationName:TweakLockInDidChangeNotification object:nil]; }
static void save(void) { if (gSession) writeJSON(sessionPath(), gSession); }

static NSMutableDictionary *lockedFor(NSString *tabId) {
    if (!tabId) return nil;
    for (NSMutableDictionary *d in gLocked) if ([d[@"tabId"] isEqual:tabId]) return d;
    return nil;
}

#pragma mark - Notice

// Fallback when the sidebar has no URL pill: a crimson capsule at the sidebar's top.
static void showCapsule(NSWindow *w, NSString *text) {
    NSMutableArray *roots = [NSMutableArray array];
    collectViews(w.contentView, @"SidebarContainerRootView", roots);
    NSView *root = roots.firstObject;
    if (!root) return;
    static const void *kCapsuleKey = &kCapsuleKey;
    [objc_getAssociatedObject(root, kCapsuleKey) removeFromSuperview];
    NSTextField *l = label(text, 12.5, NSFontWeightMedium, NSColor.whiteColor);
    l.alignment = NSTextAlignmentCenter;
    CGFloat wd = MIN(NSWidth(root.bounds) - 12, 24 + ceil(l.intrinsicContentSize.width)), h = 28;
    NSView *cap = [[NSView alloc] initWithFrame:NSMakeRect(round((NSWidth(root.bounds) - wd) / 2), root.isFlipped ? 44 : NSHeight(root.bounds) - 44 - h, wd, h)];
    cap.wantsLayer = YES;
    cap.layer.backgroundColor = [crimson() colorWithAlphaComponent:0.92].CGColor;
    cap.layer.cornerRadius = h / 2;
    cap.layer.cornerCurve = kCACornerCurveContinuous;
    l.frame = NSMakeRect(8, (h - 17) / 2, wd - 16, 17);
    [cap addSubview:l];
    cap.alphaValue = 0;
    [root addSubview:cap];
    objc_setAssociatedObject(root, kCapsuleKey, cap, OBJC_ASSOCIATION_RETAIN);
    [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.2; cap.animator.alphaValue = 1; }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.2; cap.animator.alphaValue = 0; }
                            completionHandler:^{ [cap removeFromSuperview]; }];
    });
}

static void notice(NSWindow *w, NSString *title) {
    NSString *text = [NSString stringWithFormat:@"%@ is locked · %ld min", title.length ? title : @"Tab", (long)MAX(1, ceil(remaining() / 60))];
    if (!TweakSidebarShowNotice(w, text, crimson())) showCapsule(w, text);
}

#pragma mark - Reject feedback

static void shake(NSView *view) {
    if (!view.layer) view.wantsLayer = YES;
    CALayer *l = view.layer;
    if (reduceMotion()) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
        a.fromValue = @0.5; a.toValue = @1; a.duration = 0.15;
        [l addAnimation:a forKey:@"lockShake"];
        return;
    }
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    a.values = @[@0, @-6, @6, @-4, @4, @-2, @0];
    a.duration = 0.32;
    [l addAnimation:a forKey:@"lockShake"];
}

// A small crimson lock pops off the click point and fades (scale 0.6 → 1, up 8 pt, 0.35 s).
static void spitAway(NSWindow *w, NSPoint inWindow) {
    NSView *cv = w.contentView;
    if (!cv || reduceMotion()) return;
    if (!cv.layer) cv.wantsLayer = YES;
    NSImage *img = [symbol(@"lock.fill", 13, NSFontWeightSemibold) imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[crimson()]]];
    CGImageRef cg = [img CGImageForProposedRect:NULL context:nil hints:nil];
    if (!cg) return;
    CALayer *g = [CALayer layer];
    g.contents = (__bridge id)cg;
    g.contentsScale = w.backingScaleFactor;
    g.bounds = CGRectMake(0, 0, 16, 16);
    g.position = [cv convertPoint:inWindow fromView:nil];
    g.opacity = 0;
    [cv.layer addSublayer:g];
    CGFloat dy = cv.isFlipped ? -8 : 8;
    CABasicAnimation *s = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    s.fromValue = @0.6; s.toValue = @1;
    CABasicAnimation *m = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    m.fromValue = @0; m.toValue = @(dy);
    CABasicAnimation *f = [CABasicAnimation animationWithKeyPath:@"opacity"];
    f.fromValue = @1; f.toValue = @0;
    CAAnimationGroup *grp = [CAAnimationGroup animation];
    grp.animations = @[s, m, f];
    grp.duration = 0.35;
    grp.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    [g addAnimation:grp forKey:@"spit"];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [g removeFromSuperlayer]; });
}

static void reject(NSWindow *w, NSView *view, NSPoint inWindow, NSString *title) {
    shake(view);
    spitAway(w, inWindow);
    notice(w, title);
    gSession[@"reach"] = @([gSession[@"reach"] integerValue] + 1);
    save();
}

#pragma mark - Pinned tiles

static id grayFilter(void) {
    Class c = NSClassFromString(@"CIFilter");
    if (!c) return nil;
    id f = ((id (*)(id, SEL, id))objc_msgSend)(c, @selector(filterWithName:), @"CIColorControls");
    @try { [f setValue:@0 forKey:@"inputSaturation"]; } @catch (__unused NSException *e) { return nil; }
    return f;
}

static void gray(NSView *v, BOOL on) {
    if (on) {
        if (v.alphaValue != 0.35) v.alphaValue = 0.35;
        if (![[v valueForKey:@"contentFilters"] count]) {
            id f = grayFilter();
            if (f) { v.wantsLayer = YES; v.layerUsesCoreImageFilters = YES; [v setValue:@[f] forKey:@"contentFilters"]; }
        }
        [gGrayed addObject:v];
    } else if ([gGrayed containsObject:v]) {
        v.alphaValue = 1;
        [v setValue:@[] forKey:@"contentFilters"];
        v.layerUsesCoreImageFilters = NO;
        [gGrayed removeObject:v];
    }
}

// Dock tiles paired with pinned scripting tabs by position: (row top→bottom, then left→right)
// against scripting order. nil when the counts differ (never gray or block the wrong tile).
static NSArray<NSArray *> *dockMap(NSWindow *w) {
    if (!gDock || gDock.window != w) {
        NSView *d = TweakDescendantOfClass(w.contentView, @"TabSurface.TabDockView");
        gDock = d;
    }
    if (!gDock) return nil;
    NSMutableArray<NSView *> *tiles = [NSMutableArray array];
    collectViews(gDock, @"TabDockItemView", tiles);
    [tiles sortUsingComparator:^NSComparisonResult(NSView *a, NSView *b) {
        NSRect ra = [a convertRect:a.bounds toView:nil], rb = [b convertRect:b.bounds toView:nil];
        if (fabs(NSMaxY(ra) - NSMaxY(rb)) > 8) return NSMaxY(ra) > NSMaxY(rb) ? NSOrderedAscending : NSOrderedDescending;   // window y points up
        return NSMinX(ra) < NSMinX(rb) ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSMutableArray<NSDictionary *> *pinned = [NSMutableArray array];
    for (NSDictionary *t in scriptTabs(w)) if ([t[@"pinned"] boolValue]) [pinned addObject:t];
    if (pinned.count != tiles.count) return nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger i = 0; i < tiles.count; i++) [out addObject:@[tiles[i], pinned[i][@"tabId"]]];
    return out;
}

static void grayTick(NSWindow *w) {
    for (NSArray *pair in dockMap(w) ?: @[]) gray(pair[0], lockedFor(pair[1]) != nil);
}

static void clearGrays(void) { for (NSView *v in gGrayed.allObjects) gray(v, NO); }

#pragma mark - Click blocker

static NSString *rowTitle(NSView *row) {
    NSMutableArray *labels = [NSMutableArray array];
    collectViews(row, @"FeatheredTruncatingLabel", labels);
    for (NSView *v in labels) {
        @try {
            id s = [v valueForKey:@"stringValue"];
            if (![s isKindOfClass:NSString.class] || !((NSString *)s).length) s = v.accessibilityLabel;
            if ([s isKindOfClass:NSString.class] && ((NSString *)s).length) return [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        } @catch (__unused NSException *e) {}
    }
    return nil;
}

// Returns nil to swallow the click (a locked row or tile); the page never changes.
static NSEvent *handleClick(NSEvent *e) {
    if (!sessionActive()) return e;
    NSWindow *w = e.window;
    if (!w || ![w.identifier isEqual:sessionWindowId()]) return e;
    NSView *root = w.contentView.superview ?: w.contentView;
    NSView *hit = [root hitTest:[root convertPoint:e.locationInWindow fromView:nil]];
    for (NSView *v = hit; v; v = v.superview) {
        NSString *cls = NSStringFromClass(v.class);
        if ([cls containsString:@"TabDockItemView"]) {
            for (NSArray *pair in dockMap(w) ?: @[])
                if (pair[0] == v && lockedFor(pair[1])) { reject(w, v, e.locationInWindow, lockedFor(pair[1])[@"title"]); return nil; }
            return e;
        }
        if ([cls containsString:@"TabCellHostingRootView"]) {
            NSString *title = rowTitle(v);
            if (!title.length) return e;
            for (NSDictionary *d in gLocked)
                if ([[d[@"title"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] isEqualToString:title]) {
                    reject(w, v, e.locationInWindow, d[@"title"]);
                    return nil;
                }
            return e;
        }
    }
    return e;
}

#pragma mark - Site lists

// lockin-sites.json: {lists: [{id, name, mode block|allow, domains, on}]}. Active = on, or attached to the live session.
static NSMutableArray<NSMutableDictionary *> *gSites;
static NSTimer *gSiteTimer;
static NSMutableDictionary<NSString *, NSDictionary *> *gTurn;   // tabId → {step, at}

static NSString *sitesPath(void) { return supportPath(@"lockin-sites.json"); }
static NSMutableArray<NSMutableDictionary *> *loadSites(void) {
    if (gSites) return gSites;
    gSites = [NSMutableArray array];
    for (NSDictionary *l in readJSON(sitesPath(), NSDictionary.class)[@"lists"]) {
        if (![l isKindOfClass:NSDictionary.class] || ![l[@"id"] isKindOfClass:NSString.class]) continue;
        NSMutableArray *doms = [NSMutableArray array];
        for (id d in l[@"domains"]) if ([d isKindOfClass:NSString.class] && ![doms containsObject:d] && doms.count < 200) [doms addObject:d];
        NSString *n = [l[@"name"] isKindOfClass:NSString.class] ? [l[@"name"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : @"";
        [gSites addObject:[@{@"id": l[@"id"], @"name": n.length ? n : @"Untitled", @"mode": [l[@"mode"] isEqual:@"allow"] ? @"allow" : @"block",
                             @"domains": doms, @"on": @([l[@"on"] boolValue])} mutableCopy]];
    }
    return gSites;
}
static void saveSites(void) { writeJSON(sitesPath(), @{@"lists": loadSites()}); }
static NSMutableDictionary *siteById(NSString *sid) {
    for (NSMutableDictionary *l in loadSites()) if ([l[@"id"] isEqual:sid]) return l;
    return nil;
}
static NSArray<NSDictionary *> *activeSiteLists(void) {
    NSArray *attached = sessionActive() ? gSession[@"siteLists"] : nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *l in loadSites())
        if ([l[@"on"] boolValue] || [attached containsObject:l[@"id"]]) [out addObject:@{@"name": l[@"name"], @"mode": l[@"mode"], @"domains": l[@"domains"]}];
    return out;
}

static void blockNotice(NSWindow *w, NSString *text) { if (!TweakSidebarShowNotice(w, text, crimson())) showCapsule(w, text); }

// Every window's active tab (KVC only, no script round-trip): a blocked page goes to about:blank, with a notice. Tabs are never closed.
static void siteTick(void) {
    NSArray *lists = activeSiteLists();
    CFTimeInterval now = CACurrentMediaTime();
    for (NSWindow *w in NSApp.windows) {
        if (!w.identifier || !TweakScriptWindowFor(w)) continue;
        id tab = TweakActiveTabForWindow(w);
        NSString *tid = tabIdOf(tab);
        if (!tid) continue;
        id url = nil;
        @try { url = [tab valueForKey:@"URL"]; } @catch (__unused NSException *e) {}
        if ([url isKindOfClass:NSURL.class]) url = [url absoluteString];
        NSString *name = [url isKindOfClass:NSString.class] ? TweakFocusVerdict(url, lists) : nil;
        if (!name) { [gTurn removeObjectForKey:tid]; continue; }
        NSDictionary *rec = gTurn[tid];
        // Straight to about:blank: Dia closes a tab that goes Back with no history (tested 2026-12-13).
        if (!rec) {
            NSString *host = [NSURLComponents componentsWithString:url].host ?: url;
            if ([host hasPrefix:@"www."]) host = [host substringFromIndex:4];
            gTurn[tid] = @{@"at": @(now)};
            TweakNavigateWindow(w, @"about:blank");
            blockNotice(w, [NSString stringWithFormat:@"%@ is blocked · %@", host, name]);
        } else if (now - [rec[@"at"] doubleValue] >= 1.5) {   // still blocked: retry slowly
            gTurn[tid] = @{@"at": @(now)};
            TweakNavigateWindow(w, @"about:blank");
        }
    }
}

// The watcher runs only while something is enforced.
static void refreshSiteWatcher(void) {
    BOOL want = activeSiteLists().count > 0;
    if (want && !gSiteTimer) {
        gTurn = [NSMutableDictionary dictionary];
        gSiteTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(__unused NSTimer *t) { siteTick(); }];
        gSiteTimer.tolerance = 0.05;
    } else if (!want && gSiteTimer) {
        [gSiteTimer invalidate];
        gSiteTimer = nil;
        gTurn = nil;
    }
}

#pragma mark - Bounce-back

static void watcherTick(void) {
    if (!sessionActive()) return;
    NSWindow *w = windowWithId(sessionWindowId());
    NSString *cur = w ? activeTabId(w) : nil;
    if (!cur) return;
    NSMutableDictionary *d = lockedFor(cur);
    if (!d) { gPrevAllowed = cur; gBounces = 0; return; }
    CFTimeInterval now = CACurrentMediaTime();
    // No known safe tab, a retry storm, or a bounce a moment ago: leave it alone (never loops).
    if (!gPrevAllowed || [gPrevAllowed isEqual:cur] || lockedFor(gPrevAllowed) || now - gLastBounce < 1 || gBounces >= 3) return;
    gLastBounce = now;
    gBounces++;
    gSession[@"reach"] = @([gSession[@"reach"] integerValue] + 1);
    save();
    TweakFocusTab(sessionWindowId(), gPrevAllowed);
    notice(w, d[@"title"]);
}

#pragma mark - Notifications (page-level stub, R6)

static void injectStub(NSMutableDictionary *d) {
    // ponytail: off. Dia refuses AppleScript `execute javascript` without a launch flag that
    // neither the Chromium argv nor the process argv turned on (tested 2026-12-13). Re-enable
    // once a working route to that flag is found.
    if ((1)) { d[@"injected"] = d[@"url"]; d[@"injectedAt"] = @(NSDate.date.timeIntervalSince1970); return; }
    NSString *url = d[@"url"];
    if (![url hasPrefix:@"http"]) return;
    NSString *js = @"(function(){try{var N=function(){};N.permission='denied';"
                    "N.requestPermission=function(cb){if(cb)cb('denied');return Promise.resolve('denied');};"
                    "window.Notification=N;}catch(e){}})()";
    NSString *src = [NSString stringWithFormat:@"tell application \"%@\"\n"
               "  execute (first tab of (first window whose id is \"%@\") whose id is \"%@\") javascript \"%@\"\n"
               "end tell", scriptString(NSBundle.mainBundle.bundlePath), scriptString(sessionWindowId()), scriptString(d[@"tabId"]), scriptString(js)];
    // `execute javascript` replies only after the renderer answers; never wait for that on the main thread.
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = dispatch_queue_create("diaplus.lockin.stub", DISPATCH_QUEUE_SERIAL); });
    dispatch_async(q, ^{ runScript(src); });
    d[@"injected"] = url;
    d[@"injectedAt"] = @(NSDate.date.timeIntervalSince1970);
}

#pragma mark - Engine

static void endSessionNow(void);

static void sessionTick(void) {
    if (!sessionActive()) return;
    NSWindow *w = windowWithId(sessionWindowId());
    if (remaining() <= 0) { endSessionNow(); return; }
    if (!w) return;
    // Titles and URLs follow the tabs; a tab that's gone (or in another space) just never matches.
    for (NSDictionary *t in scriptTabs(w)) {
        NSMutableDictionary *d = lockedFor(t[@"tabId"]);
        if (d) { d[@"title"] = t[@"title"]; d[@"url"] = t[@"url"]; }
    }
    grayTick(w);
    // One stub per tick: new URL, or a refresh every minute (a reload drops the stub).
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    for (NSMutableDictionary *d in gLocked)
        if (![d[@"notify"] boolValue] &&
            (![d[@"injected"] isEqual:d[@"url"]] || now - [d[@"injectedAt"] doubleValue] > 60)) { injectStub(d); break; }
}

static void startEngine(NSWindow *w) {
    gGrayed = [NSHashTable weakObjectsHashTable];
    gPrevAllowed = nil; gBounces = 0; gLastBounce = 0;
    NSString *cur = activeTabId(w);
    if (cur && !lockedFor(cur)) gPrevAllowed = cur;
    if (!gMonitor) gMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown handler:^NSEvent *(NSEvent *e) { return handleClick(e); }];
    [gWatcher invalidate];
    gWatcher = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(__unused NSTimer *t) { watcherTick(); }];
    gWatcher.tolerance = 0.05;
    refreshSiteWatcher();
}

static void stopEngine(void) {
    if (gMonitor) { [NSEvent removeMonitor:gMonitor]; gMonitor = nil; }
    [gWatcher invalidate];
    gWatcher = nil;
    clearGrays();
    refreshSiteWatcher();
}

static void refreshButtons(void);

// Ends the session (timer, or the 5 s hold). Blocking stops at once; tabs go back once.
static void endSessionNow(void) {
    if (!sessionActive()) return;
    gEnding = YES;
    NSMutableDictionary *s = gSession;
    NSWindow *w = windowWithId(s[@"windowId"]) ?: browserWindow(nil);
    stopEngine();
    s[@"end"] = @(NSDate.date.timeIntervalSince1970);
    save();   // an interrupted restore is retried on the next launch
    announce();
    __block BOOL settled = NO;
    void (^finish)(BOOL) = ^(BOOL restored) {
        if (settled) return;
        settled = YES;
        // Unconfirmed restore: keep lockin.json so the next launch retries it.
        if (restored) [NSFileManager.defaultManager removeItemAtPath:sessionPath() error:nil];
        else NSLog(@"[daypatch] lock-in: restore didn't confirm in 10 s; kept lockin.json");
        if (gSession == s) { gSession = nil; gLocked = nil; gEnding = NO; }
        [[NSSound soundNamed:@"Glass"] play];
        announce();
        refreshButtons();
    };
    if (w && [s[@"restore"] count]) {
        TweakTabsRestore(w, s[@"restore"], ^{ finish(YES); });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ finish(NO); });
    } else finish(YES);
}

static void extendSession(NSTimeInterval seconds) {
    if (!sessionActive()) return;
    gSession[@"end"] = @(sessionEnd() + seconds);
    save();
    announce();
}

#pragma mark - Picks

static NSDictionary *picksFor(NSString *space) {
    NSDictionary *all = readJSON(picksPath(), NSDictionary.class);
    return [all[space] isKindOfClass:NSDictionary.class] ? all[space] : nil;
}
static void savePicks(NSString *space, NSArray *items, NSInteger minutes) {
    NSMutableDictionary *all = readJSON(picksPath(), NSMutableDictionary.class) ?: [NSMutableDictionary dictionary];
    NSMutableArray *slim = [NSMutableArray array];
    for (NSDictionary *i in items) [slim addObject:@{@"kind": i[@"kind"], @"key": i[@"key"], @"notify": i[@"notify"] ?: @NO}];
    all[space] = @{@"items": slim, @"minutes": @(minutes)};
    writeJSON(picksPath(), all);
}

#pragma mark - Starting

// items: @{kind, key, title, notify}. groups/map come from TweakTabsGroupsSnapshot.
// Returns NO (nothing changed) when there is nothing to lock or nowhere safe to stay.
static BOOL launchSession(NSWindow *w, NSString *goal, NSInteger minutes, NSArray<NSDictionary *> *items,
                          NSArray<NSDictionary *> *groups, NSDictionary<NSString *, NSNumber *> *map) {
    if (sessionActive() || !w.identifier) return NO;
    NSArray<NSDictionary *> *tabs = scriptTabs(w);
    NSMutableDictionary<NSNumber *, NSString *> *urlBySid = [NSMutableDictionary dictionary];
    for (NSString *u in map) urlBySid[map[u]] = u;
    NSMutableSet<NSNumber *> *grouped = [NSMutableSet set];
    for (NSDictionary *g in groups) [grouped addObjectsFromArray:g[@"sessionIds"]];

    NSMutableArray<NSMutableDictionary *> *locked = [NSMutableArray array];
    NSMutableArray *restore = [NSMutableArray array], *sids = [NSMutableArray array];
    NSMutableSet *claimed = [NSMutableSet set];
    void (^addTab)(NSDictionary *, NSNumber *, BOOL, BOOL) = ^(NSDictionary *t, NSNumber *sid, BOOL pinned, BOOL notify) {
        if (!t || [claimed containsObject:t[@"tabId"]]) return;
        [claimed addObject:t[@"tabId"]];
        NSMutableDictionary *d = [@{@"tabId": t[@"tabId"], @"url": t[@"url"], @"title": t[@"title"], @"pinned": @(pinned), @"notify": @(notify)} mutableCopy];
        if (sid) d[@"sessionId"] = sid;
        [locked addObject:d];
    };
    NSDictionary *(^tabForURL)(NSString *) = ^NSDictionary *(NSString *url) {
        for (NSDictionary *t in tabs) if (![t[@"pinned"] boolValue] && [t[@"url"] isEqualToString:url] && ![claimed containsObject:t[@"tabId"]]) return t;
        return nil;
    };
    NSMutableArray *siteIds = [NSMutableArray array];
    for (NSDictionary *item in items) {
        BOOL notify = [item[@"notify"] boolValue];
        if ([item[@"kind"] isEqual:@"site"]) {
            if (siteById(item[@"key"]) && ![siteIds containsObject:item[@"key"]]) [siteIds addObject:item[@"key"]];
        } else if ([item[@"kind"] isEqual:@"pinned"]) {
            for (NSDictionary *t in tabs) if ([t[@"pinned"] boolValue] && [t[@"url"] isEqualToString:item[@"key"]]) addTab(t, nil, YES, notify);
        } else if ([item[@"kind"] isEqual:@"group"]) {
            for (NSDictionary *g in groups) {
                if (![g[@"groupId"] isEqual:item[@"key"]]) continue;
                for (NSNumber *sid in g[@"sessionIds"]) {
                    NSMutableDictionary *r = [@{@"sessionId": sid, @"groupId": g[@"groupId"], @"title": g[@"title"] ?: @""} mutableCopy];
                    if (g[@"color"]) r[@"color"] = g[@"color"];
                    if (g[@"collapsed"]) r[@"collapsed"] = g[@"collapsed"];
                    [restore addObject:r];
                    [sids addObject:sid];
                    NSString *u = urlBySid[sid];
                    if (u) addTab(tabForURL(u), sid, NO, notify);
                }
            }
        } else {
            for (NSDictionary *t in tabs) {
                NSNumber *sid = [t[@"pinned"] boolValue] ? nil : map[t[@"url"]];
                if (!sid || [grouped containsObject:sid] || [sids containsObject:sid]) continue;
                [restore addObject:@{@"sessionId": sid}];
                [sids addObject:sid];
                addTab(t, sid, NO, notify);
            }
        }
    }
    if (!locked.count && !sids.count && !siteIds.count) return NO;   // site lists alone are a session

    // Never lock the page you're on: step to the first tab that stays open (before anything moves).
    NSString *active = activeTabId(w), *safe = nil;
    if (active && [[locked valueForKey:@"tabId"] containsObject:active]) {
        for (NSDictionary *t in tabs) if (![claimed containsObject:t[@"tabId"]]) { safe = t[@"tabId"]; break; }
        if (!safe) return NO;
        TweakFocusTab(w.identifier, safe);
    }

    NSMutableArray *itemRecords = [NSMutableArray array];
    for (NSDictionary *i in items) [itemRecords addObject:@{@"kind": i[@"kind"], @"key": i[@"key"], @"title": i[@"title"] ?: @"", @"notify": i[@"notify"] ?: @NO}];
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSMutableDictionary *s = [@{@"space": spaceName(w), @"windowId": w.identifier, @"goal": goal ?: @"", @"end": @(now + minutes * 60),
                                @"items": itemRecords, @"siteLists": siteIds, @"restore": restore, @"reach": @0, @"started": @(now), @"lockedTabs": locked} mutableCopy];
    gSession = s; gLocked = locked; gEnding = NO;
    save();   // the restore map is on disk before any tab moves
    savePicks(s[@"space"], itemRecords, minutes);
    startEngine(w);
    if (safe) gPrevAllowed = safe;   // the focus switch above may not have settled yet
    announce();
    if (sids.count) TweakTabsLock(w, sids, ^(NSString *groupId) {
        if (groupId && gSession == s) { s[@"lockedGroupId"] = groupId; save(); }
        if (!groupId) NSLog(@"[daypatch] lock-in: tabs moved but the Locked group id wasn't found");
    });
    refreshButtons();
    return YES;
}

// After a relaunch tab ids change: match the saved tabs back to scripting tabs by URL.
static void reresolve(NSWindow *w) {
    NSArray *tabs = scriptTabs(w);
    NSMutableSet *claimed = [NSMutableSet set];
    for (NSMutableDictionary *d in gLocked) {
        NSDictionary *hit = nil;
        for (NSDictionary *t in tabs)
            if ([t[@"tabId"] isEqual:d[@"tabId"]] && [t[@"url"] isEqual:d[@"url"]]) { hit = t; break; }
        for (NSDictionary *t in tabs) {
            if (hit) break;
            if ([t[@"url"] isEqual:d[@"url"]] && [t[@"pinned"] boolValue] == [d[@"pinned"] boolValue] && ![claimed containsObject:t[@"tabId"]]) hit = t;
        }
        if (hit) { d[@"tabId"] = hit[@"tabId"]; [claimed addObject:hit[@"tabId"]]; }
        [d removeObjectForKey:@"injected"];
    }
}

// Waits (≤ 45 s) for a window with tabs, then resumes a live session or restores a finished one.
static void resumeSaved(void) {
    NSMutableDictionary *s = readJSON(sessionPath(), NSMutableDictionary.class);
    if (!s || ![s[@"end"] isKindOfClass:NSNumber.class]) return;
    __block int tries = 0;
    __block NSTimer *poll = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) {
        NSWindow *w = browserWindow(s[@"windowId"]);
        if (!w && ++tries < 45) return;
        [t invalidate];
        poll = nil;
        if (!w) { NSLog(@"[daypatch] lock-in: no window to resume in; kept lockin.json"); return; }
        if (gSession) return;
        s[@"windowId"] = w.identifier;
        gSession = s;
        gLocked = [s[@"lockedTabs"] isKindOfClass:NSMutableArray.class] ? s[@"lockedTabs"] : [NSMutableArray array];
        if ([s[@"end"] doubleValue] > NSDate.date.timeIntervalSince1970) {
            reresolve(w);
            save();
            startEngine(w);
            announce();
            refreshButtons();
        } else {
            gEnding = YES;
            __block BOOL settled = NO;
            void (^finish)(BOOL) = ^(BOOL restored) {
                if (settled) return;
                settled = YES;
                if (restored) [NSFileManager.defaultManager removeItemAtPath:sessionPath() error:nil];
                if (gSession == s) { gSession = nil; gLocked = nil; gEnding = NO; }
                announce();
                refreshButtons();
            };
            if ([s[@"restore"] count]) {
                TweakTabsRestore(w, s[@"restore"], ^{ finish(YES); });
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ finish(NO); });
            } else finish(YES);
        }
    }];
}


#pragma mark - Controls

// A rounded, hoverable control; children that are also controls take their own clicks.
@interface TweakLockControl : NSView
@property (nonatomic, strong) NSColor *fill, *hoverFill, *border;
@property (nonatomic, strong, readonly) NSTextField *text;
@property (nonatomic, strong, readonly) NSImageView *icon;
@property (nonatomic, copy) void (^onDown)(void);
@property (nonatomic, copy) void (^onUp)(void);          // released inside
@property (nonatomic, copy) void (^onEnd)(BOOL inside);  // any release
@property (nonatomic) BOOL hovering, pressed;
@end

@implementation TweakLockControl
- (instancetype)initWithFrame:(NSRect)f radius:(CGFloat)r {
    if (!(self = [super initWithFrame:f])) return nil;
    self.wantsLayer = YES;
    self.layer.cornerRadius = r;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _text = label(@"", 13, NSFontWeightMedium, NSColor.labelColor);
    _text.alignment = NSTextAlignmentCenter;
    _icon = [NSImageView new];
    [self addSubview:_icon];
    [self addSubview:_text];
    return self;
}
- (void)layout {
    [super layout];
    NSRect b = self.bounds;
    NSSize s = self.icon.image.size;
    self.icon.frame = NSMakeRect(round(NSMidX(b) - s.width / 2), round(NSMidY(b) - s.height / 2), s.width, s.height);
    self.text.frame = NSMakeRect(4, round((NSHeight(b) - 17) / 2), NSWidth(b) - 8, 17);
    [self refresh];
}
- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer { [self refresh]; }
- (void)refresh {
    NSColor *c = (self.pressed && self.hoverFill) ? self.hoverFill : (self.hovering && self.hoverFill) ? self.hoverFill : self.fill;
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.layer.backgroundColor = (c ?: NSColor.clearColor).CGColor;
        self.layer.borderColor = self.border.CGColor;
        self.layer.borderWidth = self.border ? 1 : 0;
    }];
}
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; [self refresh]; }
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { self.hovering = YES; [self refresh]; }
- (void)mouseExited:(NSEvent *)e { self.hovering = NO; [self refresh]; }
- (void)mouseDown:(NSEvent *)e { self.pressed = YES; [self refresh]; if (self.onDown) self.onDown(); }
- (void)mouseUp:(NSEvent *)e {
    self.pressed = NO;
    [self refresh];
    BOOL inside = NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds);
    if (self.onEnd) self.onEnd(inside);
    if (inside && self.onUp) self.onUp();
}
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (NSView *)hitTest:(NSPoint)p {
    NSView *h = [super hitTest:p];
    while (h && h != self && ![h isKindOfClass:TweakLockControl.class]) h = h.superview;
    return h;
}
@end

// 30m · 45m · 1h · 1h 30, scroll to nudge by 5 min (5…180).
@interface TweakLockSegments : NSView
@property (nonatomic) NSInteger minutes;
@property (nonatomic, copy) void (^onChange)(NSInteger minutes);
@property (nonatomic, strong) CALayer *knob;
@property (nonatomic, strong) NSArray<NSTextField *> *labels;
@property (nonatomic) CGFloat scrollAcc;
@end

@implementation TweakLockSegments
static const NSInteger kPresets[4] = {30, 45, 60, 90};
- (instancetype)initWithFrame:(NSRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.wantsLayer = YES;
    self.layer.cornerRadius = 9;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _knob = [CALayer layer];
    _knob.cornerRadius = 7;
    _knob.cornerCurve = kCACornerCurveContinuous;
    [self.layer addSublayer:_knob];
    NSMutableArray *ls = [NSMutableArray array];
    for (NSString *t in @[@"30m", @"45m", @"1h", @"1h 30"]) {
        NSTextField *l = label(t, 13, NSFontWeightMedium, NSColor.secondaryLabelColor);
        l.alignment = NSTextAlignmentCenter;
        [self addSubview:l];
        [ls addObject:l];
    }
    _labels = ls;
    return self;
}
- (BOOL)isFlipped { return YES; }
- (CGFloat)segW { return (NSWidth(self.bounds) - 6) / 4; }
- (void)layout {
    [super layout];
    CGFloat sw = self.segW;
    for (NSUInteger i = 0; i < 4; i++) self.labels[i].frame = NSMakeRect(3 + sw * i, (NSHeight(self.bounds) - 17) / 2, sw, 17);
    [self syncAnimated:NO];
}
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; [self syncAnimated:NO]; }
- (void)syncAnimated:(BOOL)animated {
    NSInteger idx = -1;
    for (NSInteger i = 0; i < 4; i++) if (kPresets[i] == self.minutes) idx = i;
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        self.layer.backgroundColor = fillSoft().CGColor;
        self.knob.backgroundColor = fillHover().CGColor;
    }];
    CGFloat from = ((CALayer *)self.knob.presentationLayer ?: self.knob).position.x;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.knob.bounds = CGRectMake(0, 0, self.segW, NSHeight(self.bounds) - 6);
    self.knob.position = CGPointMake(3 + self.segW * (MAX(idx, 0) + 0.5), NSHeight(self.bounds) / 2);
    self.knob.opacity = idx >= 0 ? 1 : 0;
    [CATransaction commit];
    if (animated && idx >= 0) springTo(self.knob, @"position.x", @(from), @(self.knob.position.x), @"move");
    for (NSInteger i = 0; i < 4; i++) self.labels[i].textColor = i == idx ? NSColor.labelColor : NSColor.secondaryLabelColor;
}
- (void)setMinutesAnimated:(NSInteger)m {
    if (m == self.minutes) return;
    self.minutes = m;
    [self syncAnimated:YES];
    if (self.onChange) self.onChange(m);
}
- (void)mouseDown:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    NSInteger i = (NSInteger)floor((p.x - 3) / self.segW);
    if (i >= 0 && i < 4) [self setMinutesAnimated:kPresets[i]];
}
- (void)scrollWheel:(NSEvent *)e {
    self.scrollAcc += e.scrollingDeltaY / (e.hasPreciseScrollingDeltas ? 12 : 1);
    NSInteger steps = (NSInteger)trunc(self.scrollAcc);
    if (!steps) return;
    self.scrollAcc -= steps;
    [self setMinutesAnimated:MIN(180, MAX(5, self.minutes + steps * 5))];
}
@end

#pragma mark - Panel

@interface TweakLockRoot : NSView
@property (nonatomic, weak) NSPopover *popover;
@end
@implementation TweakLockRoot
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (void)cancelOperation:(id)sender { [self.popover close]; }
@end

@interface TweakLockButton : NSView <NSPopoverDelegate>
@property (nonatomic, weak) NSView *host;
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) id panel;   // TweakLockPanel
@property (nonatomic, strong) CALayer *fill, *dot;
@property (nonatomic, strong) NSImageView *glyph;
@property (nonatomic, strong) NSTextField *time;
@property (nonatomic) BOOL hovering, pressed;
@property (nonatomic) NSInteger mode;   // 0 idle, 1 session capsule
- (void)place;
- (void)refreshState;
- (void)togglePanel;
@end

@interface TweakLockPanel : NSViewController <NSTextFieldDelegate>
@property (nonatomic, weak) NSPopover *popover;
@property (nonatomic, weak) NSWindow *browserWindow;
@property (nonatomic, strong) NSMutableArray<NSMutableDictionary *> *rows;   // start mode: kind, key, title, sub, locked, notify
@property (nonatomic) NSInteger minutes;
@property (nonatomic, strong) NSTextField *goal, *note, *bigTime, *untilLabel, *statLocked, *statNotify, *statReach;
@property (nonatomic, strong) TweakLockControl *start, *hold;
@property (nonatomic, strong) TweakLockSegments *segments;
@property (nonatomic, strong) CAShapeLayer *ring;
@property (nonatomic, strong) CALayer *holdFill;
@property (nonatomic, strong) NSTimer *holdTimer;
@property (nonatomic) CFTimeInterval holdStart;
@property (nonatomic) double ringValue;
@property (nonatomic, strong) NSMutableSet<NSString *> *sitePick;   // site list ids picked for the next session
@property (nonatomic, copy) NSString *editId, *savedGoal;           // list open in the editor
@property (nonatomic, strong) NSTextField *nameField, *domainField;
@property (nonatomic, strong) NSScrollView *chipScroll;
@property (nonatomic, strong) TweakLockControl *del;
@property (nonatomic) BOOL delArmed;
@property (nonatomic) NSUInteger delToken;
- (void)buildForState;
- (void)refresh;
@end

static void siteChanged(void);

// A rounded text field in a soft box (goal and editor fields).
static NSTextField *fieldBox(NSView *parent, NSRect f, NSString *placeholder, id<NSTextFieldDelegate> delegate) {
    NSView *box = [[NSView alloc] initWithFrame:f];
    box.wantsLayer = YES;
    box.layer.cornerRadius = 9;
    box.layer.cornerCurve = kCACornerCurveContinuous;
    [box.effectiveAppearance performAsCurrentDrawingAppearance:^{ box.layer.backgroundColor = fillSoft().CGColor; }];
    NSTextField *t = [NSTextField textFieldWithString:@""];
    t.bordered = NO;
    t.drawsBackground = NO;
    t.focusRingType = NSFocusRingTypeNone;
    t.font = [NSFont systemFontOfSize:15 weight:NSFontWeightMedium];
    t.placeholderString = placeholder;
    t.delegate = delegate;
    t.frame = NSMakeRect(10, (f.size.height - 20) / 2, f.size.width - 20, 20);
    [box addSubview:t];
    [parent addSubview:box];
    return t;
}

static NSArray<NSColor *> *groupColors(void) {
    return @[NSColor.systemGreenColor, NSColor.systemRedColor, NSColor.systemOrangeColor, NSColor.systemBlueColor, NSColor.systemPurpleColor, NSColor.systemPinkColor, NSColor.systemTealColor];
}

@implementation TweakLockPanel

- (void)loadView {
    TweakLockRoot *r = [[TweakLockRoot alloc] initWithFrame:NSMakeRect(0, 0, kPanelW, 200)];
    r.popover = self.popover;
    self.view = r;
}

// Rows for the start list: pinned first, then groups, then "Other tabs".
- (void)loadRowsWithGroups:(NSArray<NSDictionary *> *)groups map:(NSDictionary<NSString *, NSNumber *> *)map {
    NSWindow *w = self.browserWindow;
    NSDictionary *picks = picksFor(spaceName(w));
    NSMutableDictionary *picked = [NSMutableDictionary dictionary];
    for (NSDictionary *i in picks[@"items"]) picked[[NSString stringWithFormat:@"%@|%@", i[@"kind"], i[@"key"]]] = i;
    self.minutes = [picks[@"minutes"] integerValue] ?: 45;
    self.sitePick = [NSMutableSet set];
    for (NSDictionary *i in picks[@"items"]) if ([i[@"kind"] isEqual:@"site"]) [self.sitePick addObject:i[@"key"]];

    NSArray *tabs = scriptTabs(w);
    NSString *activeURL = nil;
    NSString *aid = activeTabId(w);
    for (NSDictionary *t in tabs) if ([t[@"tabId"] isEqual:aid]) activeURL = t[@"url"];
    NSNumber *activeSid = activeURL ? map[activeURL] : nil;

    NSMutableArray *rows = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    void (^add)(NSString *, NSString *, NSString *, NSString *, BOOL, NSInteger) = ^(NSString *kind, NSString *key, NSString *title, NSString *sub, BOOL lockedDefault, NSInteger color) {
        NSDictionary *p = picked[[NSString stringWithFormat:@"%@|%@", kind, key]];
        [rows addObject:[@{@"kind": kind, @"key": key, @"title": title, @"sub": sub, @"locked": @(lockedDefault && p != nil),
                           @"notify": @([p[@"notify"] boolValue]), @"color": @(color)} mutableCopy]];
    };
    for (NSDictionary *t in tabs) {
        if (![t[@"pinned"] boolValue] || [seen containsObject:t[@"url"]]) continue;
        [seen addObject:t[@"url"]];
        add(@"pinned", t[@"url"], [t[@"title"] length] ? t[@"title"] : t[@"url"], @"Pinned", YES, -1);
    }
    NSMutableSet *grouped = [NSMutableSet set];
    NSInteger ci = 0;
    for (NSDictionary *g in groups) {
        [grouped addObjectsFromArray:g[@"sessionIds"]];
        if ([g[@"title"] isEqualToString:@"Locked"]) continue;
        BOOL current = activeSid && [g[@"sessionIds"] containsObject:activeSid];
        NSUInteger n = [g[@"sessionIds"] count];
        add(@"group", g[@"groupId"], [g[@"title"] length] ? g[@"title"] : @"Untitled group",
            [NSString stringWithFormat:@"%lu tab%@%@", (unsigned long)n, n == 1 ? @"" : @"s", current ? @" · current" : @""], !current, ci++ % groupColors().count);
    }
    NSUInteger loose = 0;
    for (NSNumber *sid in map.allValues) if (![grouped containsObject:sid]) loose++;
    if (loose) add(@"other", @"other", @"Other tabs", [NSString stringWithFormat:@"%lu ungrouped", (unsigned long)loose], YES, -2);
    self.rows = rows;
}

- (void)buildForState {
    NSView *v = self.view;
    for (NSView *s in v.subviews.copy) [s removeFromSuperview];
    v.layer.sublayers = nil;
    [self.holdTimer invalidate];
    if (sessionActive()) { self.editId = nil; [self buildActive]; }
    else if (self.editId && siteById(self.editId)) [self buildEditor];
    else { self.editId = nil; [self buildStart]; }
    self.preferredContentSize = v.frame.size;
    if (self.popover.isShown) self.popover.contentSize = v.frame.size;   // like Timer/Downloads: the popover won't follow on its own
}

- (void)updateNote {
    BOOL anyOff = NO;
    for (NSDictionary *r in self.rows) if ([r[@"locked"] boolValue] && ![r[@"notify"] boolValue]) anyOff = YES;
    self.note.stringValue = anyOff ? @"Some sites may still notify" : @"";
}

- (void)updateStartTitle {
    self.start.text.stringValue = [NSString stringWithFormat:@"Lock in · %ld min", (long)self.minutes];
}

- (void)buildStart {
    NSView *v = self.view;
    CGFloat pad = 12, inner = kPanelW - 2 * pad, y = 12;
    self.goal = fieldBox(v, NSMakeRect(pad, y, inner, 34), @"What are you locking in on?", self);
    if (self.savedGoal.length) self.goal.stringValue = self.savedGoal;
    y += 34 + 12;

    NSTextField *h = sectionLabel(@"Lock");
    h.frame = NSMakeRect(pad + 4, y, 100, 14);
    NSTextField *hint = label(@"Tap a row", 11, NSFontWeightRegular, NSColor.tertiaryLabelColor);
    hint.alignment = NSTextAlignmentRight;
    hint.frame = NSMakeRect(pad + inner - 104, y, 100, 14);
    [v addSubview:h];
    [v addSubview:hint];
    y += 18;

    CGFloat listH = MIN(MAX(self.rows.count, 1) * kRowH, 6.5 * kRowH);
    NSScrollView *sv = [[NSScrollView alloc] initWithFrame:NSMakeRect(pad, y, inner, listH)];
    sv.drawsBackground = NO;
    sv.hasVerticalScroller = self.rows.count * kRowH > listH;
    sv.scrollerStyle = NSScrollerStyleOverlay;
    TweakLockRoot *doc = [[TweakLockRoot alloc] initWithFrame:NSMakeRect(0, 0, inner, MAX(self.rows.count, 1) * kRowH)];
    sv.documentView = doc;
    for (NSUInteger i = 0; i < self.rows.count; i++) [doc addSubview:[self rowViewFor:self.rows[i] frame:NSMakeRect(0, i * kRowH, inner, kRowH)]];
    if (!self.rows.count) {
        NSTextField *e = label(@"Nothing to lock in this space", 12, NSFontWeightRegular, NSColor.tertiaryLabelColor);
        e.frame = NSMakeRect(4, 10, inner - 8, 17);
        [doc addSubview:e];
    }
    [v addSubview:sv];
    y += listH + 4;

    self.note = label(@"", 11, NSFontWeightRegular, NSColor.tertiaryLabelColor);
    self.note.frame = NSMakeRect(pad + 4, y, inner - 8, 14);
    [v addSubview:self.note];
    [self updateNote];
    y += 20;

    NSTextField *sitesL = sectionLabel(@"Sites");
    sitesL.frame = NSMakeRect(pad + 4, y, 100, 14);
    [v addSubview:sitesL];
    y += 18;
    NSArray *lists = loadSites();
    if (lists.count) {
        CGFloat sh = MIN(lists.count * kSiteH, 4.5 * kSiteH);
        NSScrollView *ss = [[NSScrollView alloc] initWithFrame:NSMakeRect(pad, y, inner, sh)];
        ss.drawsBackground = NO;
        ss.hasVerticalScroller = lists.count * kSiteH > sh;
        ss.scrollerStyle = NSScrollerStyleOverlay;
        TweakLockRoot *sdoc = [[TweakLockRoot alloc] initWithFrame:NSMakeRect(0, 0, inner, lists.count * kSiteH)];
        ss.documentView = sdoc;
        for (NSUInteger i = 0; i < lists.count; i++) [sdoc addSubview:[self siteRowFor:lists[i] frame:NSMakeRect(0, i * kSiteH, inner, kSiteH)]];
        [v addSubview:ss];
        y += sh;
    }
    __weak typeof(self) weakSelf = self;
    TweakLockControl *newL = [[TweakLockControl alloc] initWithFrame:NSMakeRect(pad, y, inner, 30) radius:9];
    newL.hoverFill = fillSoft();
    newL.text.stringValue = @"+ New list";
    newL.text.font = [NSFont systemFontOfSize:12.5 weight:NSFontWeightMedium];
    newL.text.textColor = NSColor.secondaryLabelColor;
    newL.onUp = ^{
        NSMutableDictionary *l = [@{@"id": NSUUID.UUID.UUIDString, @"name": @"Untitled", @"mode": @"block", @"domains": [NSMutableArray array], @"on": @NO} mutableCopy];
        [loadSites() addObject:l];
        saveSites();
        NSString *sid = l[@"id"];
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf openEditor:sid]; });
    };
    [v addSubview:newL];
    y += 30 + 10;

    NSTextField *forL = sectionLabel(@"For");
    forL.frame = NSMakeRect(pad + 4, y, 100, 14);
    [v addSubview:forL];
    y += 18;
    self.segments = [[TweakLockSegments alloc] initWithFrame:NSMakeRect(pad, y, inner, 32)];
    self.segments.minutes = self.minutes;
    self.segments.onChange = ^(NSInteger m) { weakSelf.minutes = m; [weakSelf updateStartTitle]; };
    [v addSubview:self.segments];
    y += 32 + 14;

    self.start = [[TweakLockControl alloc] initWithFrame:NSMakeRect(pad, y, inner, 36) radius:7];
    self.start.fill = crimson();
    self.start.hoverFill = [NSColor colorWithSRGBRed:0.95 green:0.31 blue:0.41 alpha:1];
    self.start.text.textColor = NSColor.whiteColor;
    self.start.text.font = [NSFont systemFontOfSize:14 weight:NSFontWeightSemibold];
    self.start.onUp = ^{ [weakSelf begin]; };
    [self updateStartTitle];
    [v addSubview:self.start];
    y += 36 + 12;
    v.frame = NSMakeRect(0, 0, kPanelW, y);
    [self.segments syncAnimated:NO];
}

- (NSView *)siteRowFor:(NSMutableDictionary *)l frame:(NSRect)f {
    NSView *box = [[NSView alloc] initWithFrame:f];
    TweakLockControl *c = [[TweakLockControl alloc] initWithFrame:box.bounds radius:9];
    c.hoverFill = fillSoft();
    [box addSubview:c];
    NSImageView *g = [NSImageView imageViewWithImage:symbol([l[@"mode"] isEqual:@"allow"] ? @"checkmark.shield" : @"nosign", 14, NSFontWeightMedium)];
    g.contentTintColor = NSColor.secondaryLabelColor;
    g.frame = NSMakeRect(8, (kSiteH - 18) / 2, 20, 18);
    [c addSubview:g];
    NSSwitch *sw = [NSSwitch new];   // an overlay, not a child of the row: the row's hit test would swallow it
    sw.controlSize = NSControlSizeMini;
    [sw sizeToFit];
    sw.frame = NSMakeRect(f.size.width - 8 - NSWidth(sw.frame), round((kSiteH - NSHeight(sw.frame)) / 2), NSWidth(sw.frame), NSHeight(sw.frame));
    sw.state = [l[@"on"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    sw.identifier = l[@"id"];
    sw.target = self;
    sw.action = @selector(siteSwitched:);
    sw.toolTip = @"Always on";
    sw.accessibilityLabel = [NSString stringWithFormat:@"%@, always on", l[@"name"]];
    TweakLockControl *pick = [[TweakLockControl alloc] initWithFrame:NSMakeRect(NSMinX(sw.frame) - 6 - 22, (kSiteH - 22) / 2, 22, 22) radius:11];
    TweakLockControl *edit = [[TweakLockControl alloc] initWithFrame:NSMakeRect(NSMinX(pick.frame) - 2 - 22, (kSiteH - 22) / 2, 22, 22) radius:11];
    edit.hoverFill = fillHover();
    edit.icon.image = symbol(@"pencil", 10, NSFontWeightMedium);
    edit.icon.contentTintColor = NSColor.tertiaryLabelColor;
    edit.accessibilityLabel = @"Edit list";
    CGFloat tw = NSMinX(edit.frame) - 34 - 2;
    NSTextField *t = label(l[@"name"], 13, NSFontWeightMedium, NSColor.labelColor);
    t.frame = NSMakeRect(34, 2, tw, 17);
    NSUInteger n = [l[@"domains"] count];
    NSTextField *sub = label(n ? [NSString stringWithFormat:@"%lu site%@", (unsigned long)n, n == 1 ? @"" : @"s"] : @"No sites", 11, NSFontWeightRegular, NSColor.tertiaryLabelColor);
    sub.frame = NSMakeRect(34, 18, tw, 14);
    [c addSubview:t];
    [c addSubview:sub];
    [c addSubview:edit];
    [c addSubview:pick];
    [box addSubview:sw];
    __weak typeof(self) weakSelf = self;
    __weak TweakLockControl *wp = pick;
    NSString *sid = l[@"id"];
    void (^apply)(void) = ^{
        BOOL on = [weakSelf.sitePick containsObject:sid];
        wp.fill = on ? [crimson() colorWithAlphaComponent:0.22] : nil;
        wp.border = on ? nil : dyn(1, 0.18, 0, 0.15);
        wp.icon.image = symbol(@"checkmark", 10, NSFontWeightBold);
        wp.icon.contentTintColor = on ? crimson() : NSColor.quaternaryLabelColor;
        [wp layout];
    };
    c.onUp = pick.onUp = ^{
        if ([weakSelf.sitePick containsObject:sid]) [weakSelf.sitePick removeObject:sid]; else [weakSelf.sitePick addObject:sid];
        apply();
    };
    edit.onUp = ^{ dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf openEditor:sid]; }); };
    apply();
    return box;
}

- (void)siteSwitched:(NSSwitch *)sw {
    siteById(sw.identifier)[@"on"] = @(sw.state == NSControlStateValueOn);
    saveSites();
    siteChanged();
}

// The editor replaces the panel content; it enters from the right and back returns from the left (Reduce Motion: cross-fade).
- (void)slide:(CGFloat)dir {
    self.view.wantsLayer = YES;
    CALayer *l = self.view.layer;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
    a.fromValue = @0; a.toValue = @1; a.duration = reduceMotion() ? 0.2 : 0.15;
    [l addAnimation:a forKey:@"fade"];
    springTo(l, @"transform.translation.x", @(12 * dir), @0, @"slide");
}

- (void)openEditor:(NSString *)sid {
    self.savedGoal = self.goal.stringValue;
    self.editId = sid;
    [self buildForState];
    [self slide:1];
    [self.view.window makeFirstResponder:self.nameField];
    [self.nameField selectText:nil];
}

- (void)closeEditor {
    [self.view.window makeFirstResponder:self.view];
    self.editId = nil;
    [self buildForState];
    [self slide:-1];
    [self.view.window makeFirstResponder:self.goal];
}

- (void)buildEditor {
    NSView *v = self.view;
    NSMutableDictionary *l = siteById(self.editId);
    CGFloat pad = 12, inner = kPanelW - 2 * pad, y = 12;
    __weak typeof(self) weakSelf = self;
    TweakLockControl *back = [[TweakLockControl alloc] initWithFrame:NSMakeRect(pad, y + 3, 28, 28) radius:14];
    back.hoverFill = fillHover();
    back.icon.image = symbol(@"chevron.left", 12, NSFontWeightSemibold);
    back.icon.contentTintColor = NSColor.secondaryLabelColor;
    back.accessibilityLabel = @"Back";
    back.onUp = ^{ dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf closeEditor]; }); };
    [v addSubview:back];
    self.nameField = fieldBox(v, NSMakeRect(pad + 34, y, inner - 34, 34), @"List name", self);
    self.nameField.stringValue = l[@"name"];
    y += 34 + 10;

    NSSegmentedControl *seg = [NSSegmentedControl segmentedControlWithLabels:@[@"Block these", @"Only allow these"]
                                                                trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(modeChanged:)];
    seg.segmentDistribution = NSSegmentDistributionFillEqually;
    seg.selectedSegment = [l[@"mode"] isEqual:@"allow"] ? 1 : 0;
    seg.frame = NSMakeRect(pad, y, inner, 24);
    [v addSubview:seg];
    y += 24 + 10;

    self.domainField = fieldBox(v, NSMakeRect(pad, y, inner, 34), @"Add a site, e.g. discord.com", self);
    y += 34 + 8;
    self.chipScroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(pad, y, inner, 120)];
    self.chipScroll.drawsBackground = NO;
    self.chipScroll.hasVerticalScroller = YES;
    self.chipScroll.scrollerStyle = NSScrollerStyleOverlay;
    [v addSubview:self.chipScroll];
    [self reloadChips];
    y += 120 + 10;

    self.delArmed = NO;
    self.del = [[TweakLockControl alloc] initWithFrame:NSMakeRect(pad, y, inner, 32) radius:7];
    self.del.border = dyn(1, 0.15, 0, 0.12);
    self.del.text.stringValue = @"Delete list";
    self.del.text.textColor = crimson();
    self.del.onUp = ^{ [weakSelf deleteTapped]; };
    [v addSubview:self.del];
    y += 32 + 12;
    v.frame = NSMakeRect(0, 0, kPanelW, y);
}

- (void)reloadChips {
    NSArray *doms = siteById(self.editId)[@"domains"];
    CGFloat inner = kPanelW - 24, x = 0, y = 0, h = 24, viewH = 120;
    TweakLockRoot *doc = [[TweakLockRoot alloc] initWithFrame:NSMakeRect(0, 0, inner, viewH)];
    if (!doms.count) {
        NSTextField *e = label(@"No sites yet", 12, NSFontWeightRegular, NSColor.tertiaryLabelColor);
        e.frame = NSMakeRect(4, 4, inner - 8, 17);
        [doc addSubview:e];
    }
    __weak typeof(self) weakSelf = self;
    for (NSString *d in doms) {
        NSTextField *t = label(d, 12, NSFontWeightMedium, NSColor.labelColor);
        CGFloat tw = MIN(ceil(t.intrinsicContentSize.width) + 4, inner - 40), cw = 10 + tw + 4 + 18 + 2;
        if (x > 0 && x + cw > inner) { x = 0; y += h + 4; }
        NSView *chip = [[NSView alloc] initWithFrame:NSMakeRect(x, y, cw, h)];
        chip.wantsLayer = YES;
        chip.layer.cornerRadius = h / 2;
        chip.layer.cornerCurve = kCACornerCurveContinuous;
        [chip.effectiveAppearance performAsCurrentDrawingAppearance:^{ chip.layer.backgroundColor = fillSoft().CGColor; }];
        t.frame = NSMakeRect(10, 3, tw, 17);
        TweakLockControl *x_ = [[TweakLockControl alloc] initWithFrame:NSMakeRect(cw - 2 - 18, 3, 18, 18) radius:9];
        x_.hoverFill = fillHover();
        x_.icon.image = symbol(@"xmark", 8, NSFontWeightBold);
        x_.icon.contentTintColor = NSColor.tertiaryLabelColor;
        x_.accessibilityLabel = [@"Remove " stringByAppendingString:d];
        x_.onUp = ^{
            [siteById(weakSelf.editId)[@"domains"] removeObject:d];
            saveSites();
            siteChanged();
            dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf reloadChips]; });
        };
        [chip addSubview:t];
        [chip addSubview:x_];
        [doc addSubview:chip];
        x += cw + 4;
    }
    doc.frame = NSMakeRect(0, 0, inner, MAX(viewH, y + h));
    self.chipScroll.documentView = doc;
}

- (void)addDomain {
    NSMutableArray *doms = siteById(self.editId)[@"domains"];
    NSString *d = TweakFocusDomain(self.domainField.stringValue);
    if (!d || [doms containsObject:d] || doms.count >= 200) { shake(self.domainField.superview); return; }
    [doms addObject:d];
    saveSites();
    siteChanged();
    self.domainField.stringValue = @"";
    [self reloadChips];
    NSView *doc = self.chipScroll.documentView;
    [doc scrollPoint:NSMakePoint(0, MAX(0, NSHeight(doc.frame) - 120))];
}

- (void)modeChanged:(NSSegmentedControl *)seg {
    siteById(self.editId)[@"mode"] = seg.selectedSegment == 1 ? @"allow" : @"block";
    saveSites();
    siteChanged();
}

// Two clicks within 3 s.
- (void)deleteTapped {
    if (!self.delArmed) {
        self.delArmed = YES;
        self.del.text.stringValue = @"Delete? Click again";
        NSUInteger tok = ++self.delToken;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (weakSelf.delToken != tok) return;
            weakSelf.delArmed = NO;
            weakSelf.del.text.stringValue = @"Delete list";
        });
        return;
    }
    self.delToken++;
    [self.sitePick removeObject:self.editId];
    NSMutableDictionary *l = siteById(self.editId);
    if (l) [loadSites() removeObject:l];
    saveSites();
    siteChanged();
    dispatch_async(dispatch_get_main_queue(), ^{ [self closeEditor]; });
}

- (void)controlTextDidChange:(NSNotification *)n {
    if (n.object != self.nameField || !self.editId) return;
    NSString *t = self.nameField.stringValue;
    if (t.length > 32) self.nameField.stringValue = t = [t substringToIndex:32];
    t = [t stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    siteById(self.editId)[@"name"] = t.length ? t : @"Untitled";
    saveSites();
    siteChanged();
}

- (NSView *)rowViewFor:(NSMutableDictionary *)row frame:(NSRect)f {
    TweakLockControl *c = [[TweakLockControl alloc] initWithFrame:f radius:9];
    c.hoverFill = fillSoft();
    NSView *mark = [[NSView alloc] initWithFrame:NSMakeRect(8, (kRowH - 22) / 2, 22, 22)];
    mark.wantsLayer = YES;
    NSInteger color = [row[@"color"] integerValue];
    if (color == -1) {
        mark.layer.cornerRadius = 6;
        mark.layer.cornerCurve = kCACornerCurveContinuous;
        [mark.effectiveAppearance performAsCurrentDrawingAppearance:^{ mark.layer.backgroundColor = fillHover().CGColor; }];
        NSString *t = [row[@"title"] length] ? [[row[@"title"] substringToIndex:1] uppercaseString] : @"?";
        NSTextField *l = label(t, 12, NSFontWeightBold, NSColor.secondaryLabelColor);
        l.alignment = NSTextAlignmentCenter;
        l.frame = NSMakeRect(0, 2, 22, 17);
        [mark addSubview:l];
    } else {
        mark.frame = NSMakeRect(15, (kRowH - 10) / 2, 10, 10);
        mark.layer.cornerRadius = 5;
        mark.layer.backgroundColor = (color >= 0 ? groupColors()[color] : NSColor.tertiaryLabelColor).CGColor;
    }
    [c addSubview:mark];
    NSTextField *t = label(row[@"title"], 13, NSFontWeightMedium, NSColor.labelColor);
    t.frame = NSMakeRect(38, 3, f.size.width - 38 - 78, 17);
    NSTextField *s = label(row[@"sub"], 11, NSFontWeightRegular, NSColor.secondaryLabelColor);
    s.frame = NSMakeRect(38, 20, f.size.width - 38 - 78, 14);
    [c addSubview:t];
    [c addSubview:s];
    TweakLockControl *lock = [[TweakLockControl alloc] initWithFrame:NSMakeRect(f.size.width - 8 - 26, (kRowH - 26) / 2, 26, 26) radius:13];
    TweakLockControl *bell = [[TweakLockControl alloc] initWithFrame:NSMakeRect(f.size.width - 8 - 26 - 4 - 24, (kRowH - 24) / 2, 24, 24) radius:12];
    bell.hoverFill = fillHover();
    [c addSubview:bell];
    [c addSubview:lock];
    __weak typeof(self) weakSelf = self;
    __weak TweakLockControl *wl = lock, *wb = bell;
    void (^apply)(void) = ^{
        BOOL on = [row[@"locked"] boolValue];
        wl.fill = on ? [crimson() colorWithAlphaComponent:0.22] : nil;
        wl.border = on ? nil : dyn(1, 0.18, 0, 0.15);
        wl.icon.image = symbol(on ? @"lock.fill" : @"lock.open", 11, NSFontWeightSemibold);
        wl.icon.contentTintColor = on ? crimson() : NSColor.tertiaryLabelColor;
        wb.hidden = !on;
        wb.icon.image = symbol([row[@"notify"] boolValue] ? @"bell.fill" : @"bell.slash", 11, NSFontWeightMedium);
        wb.icon.contentTintColor = [row[@"notify"] boolValue] ? NSColor.secondaryLabelColor : NSColor.tertiaryLabelColor;
        [wl layout]; [wb layout];
        [weakSelf updateNote];
    };
    c.onUp = lock.onUp = ^{ row[@"locked"] = @(![row[@"locked"] boolValue]); apply(); };
    bell.onUp = ^{ row[@"notify"] = @(![row[@"notify"] boolValue]); apply(); };
    apply();
    return c;
}

- (void)begin {
    NSWindow *w = self.browserWindow;
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *r in self.rows) if ([r[@"locked"] boolValue]) [items addObject:r];
    for (NSDictionary *l in loadSites())
        if ([self.sitePick containsObject:l[@"id"]]) [items addObject:@{@"kind": @"site", @"key": l[@"id"], @"title": l[@"name"], @"notify": @NO}];
    NSString *goal = [self.goal.stringValue stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    NSInteger minutes = self.minutes;
    if (!items.count) { shake(self.start); return; }
    // Fresh snapshot: tabs may have moved while the panel was open.
    TweakTabsGroupsSnapshot(w, ^(NSArray<NSDictionary *> *groups, NSDictionary<NSString *, NSNumber *> *map) {
        if (launchSession(w, goal, minutes, items, groups, map)) {
            [self.popover close];
        } else {
            shake(self.start);
        }
    });
}

- (BOOL)control:(NSControl *)c textView:(NSTextView *)tv doCommandBySelector:(SEL)sel {
    if (sel == @selector(insertNewline:)) {
        if (self.editId) { if (c == self.domainField) [self addDomain]; else [self.view.window makeFirstResponder:self.domainField]; }
        else [self begin];
        return YES;
    }
    return NO;
}

#pragma mark Active

- (void)buildActive {
    NSView *v = self.view;
    CGFloat pad = 12, inner = kPanelW - 2 * pad, y = 16;
    NSView *ringView = [[NSView alloc] initWithFrame:NSMakeRect(pad + 4, y, 64, 64)];
    ringView.wantsLayer = YES;
    CAShapeLayer *track = [CAShapeLayer layer];
    self.ring = [CAShapeLayer layer];
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p appendBezierPathWithArcWithCenter:NSMakePoint(32, 32) radius:28 startAngle:90 endAngle:-270 clockwise:YES];
    for (CAShapeLayer *l in @[track, self.ring]) {
        l.frame = CGRectMake(0, 0, 64, 64);
        l.path = p.CGPath;
        l.fillColor = NSColor.clearColor.CGColor;
        l.lineWidth = 4;
        l.lineCap = kCALineCapRound;
        [ringView.layer addSublayer:l];
    }
    [ringView.effectiveAppearance performAsCurrentDrawingAppearance:^{
        track.strokeColor = [crimson() colorWithAlphaComponent:0.2].CGColor;
        self.ring.strokeColor = crimson().CGColor;
    }];
    self.ringValue = -1;
    NSImageView *g = [NSImageView new];
    g.image = symbol(@"lock.fill", 18, NSFontWeightSemibold);
    g.contentTintColor = crimson();
    g.frame = NSMakeRect(32 - 10, 32 - 11, 20, 22);
    [ringView addSubview:g];
    [v addSubview:ringView];

    self.bigTime = monoLabel(34, NSFontWeightSemibold, NSColor.labelColor);
    self.bigTime.frame = NSMakeRect(pad + 82, y + 2, inner - 86, 40);
    self.untilLabel = label(@"", 13, NSFontWeightRegular, NSColor.secondaryLabelColor);
    self.untilLabel.frame = NSMakeRect(pad + 84, y + 44, inner - 86, 18);
    [v addSubview:self.bigTime];
    [v addSubview:self.untilLabel];
    y += 64 + 14;

    NSString *goal = gSession[@"goal"];
    if ([goal isKindOfClass:NSString.class] && goal.length) {
        NSTextField *gl = label(goal, 17, NSFontWeightSemibold, NSColor.labelColor);
        gl.frame = NSMakeRect(pad + 4, y, inner - 8, 22);
        [v addSubview:gl];
        y += 28;
    }
    NSBox *rule = [[NSBox alloc] initWithFrame:NSMakeRect(pad + 4, y, inner - 8, 1)];
    rule.boxType = NSBoxSeparator;
    [v addSubview:rule];
    y += 10;

    NSArray *names = @[@"Locked", @"Notifying", @"Reached for"];
    NSArray *fields = @[ self.statLocked = label(@"", 13, NSFontWeightMedium, NSColor.labelColor),
                         self.statNotify = label(@"", 13, NSFontWeightMedium, NSColor.labelColor),
                         self.statReach = label(@"", 13, NSFontWeightMedium, NSColor.labelColor) ];
    for (NSUInteger i = 0; i < 3; i++) {
        NSTextField *n = label(names[i], 13, NSFontWeightRegular, NSColor.secondaryLabelColor);
        n.frame = NSMakeRect(pad + 4, y, 90, 18);
        NSTextField *f = fields[i];
        f.alignment = NSTextAlignmentRight;
        f.frame = NSMakeRect(pad + 96, y, inner - 100, 18);
        [v addSubview:n];
        [v addSubview:f];
        y += 24;
    }
    NSUInteger shown = 0;
    for (NSDictionary *i in gSession[@"items"]) {
        NSDictionary *l = [i[@"kind"] isEqual:@"site"] ? siteById(i[@"key"]) : nil;
        if (!l) continue;
        if (!shown++) {
            NSTextField *n = label(@"Sites", 13, NSFontWeightRegular, NSColor.secondaryLabelColor);
            n.frame = NSMakeRect(pad + 4, y, 90, 18);
            [v addSubview:n];
        }
        NSImageView *g = [NSImageView imageViewWithImage:symbol([l[@"mode"] isEqual:@"allow"] ? @"checkmark.shield" : @"nosign", 12, NSFontWeightMedium)];
        g.contentTintColor = NSColor.secondaryLabelColor;
        g.frame = NSMakeRect(pad + 96, y, 16, 18);
        NSTextField *nm = label(l[@"name"], 13, NSFontWeightMedium, NSColor.labelColor);
        nm.frame = NSMakeRect(pad + 116, y, inner - 120, 18);
        [v addSubview:g];
        [v addSubview:nm];
        y += 24;
    }
    y += 8;

    __weak typeof(self) weakSelf = self;
    TweakLockControl *plus = [[TweakLockControl alloc] initWithFrame:NSMakeRect(pad, y, inner, 36) radius:7];
    plus.fill = fillSoft();
    plus.hoverFill = fillHover();
    plus.text.stringValue = @"+10 min";
    plus.onUp = ^{ extendSession(600); [weakSelf refresh]; };
    [v addSubview:plus];
    y += 36 + 8;

    self.hold = [[TweakLockControl alloc] initWithFrame:NSMakeRect(pad, y, inner, 36) radius:7];
    self.hold.border = dyn(1, 0.15, 0, 0.12);
    self.hold.layer.masksToBounds = YES;
    self.holdFill = [CALayer layer];
    self.holdFill.anchorPoint = CGPointMake(0, 0.5);
    self.holdFill.bounds = CGRectMake(0, 0, inner, 36);
    self.holdFill.position = CGPointMake(0, 18);
    self.holdFill.backgroundColor = [crimson() colorWithAlphaComponent:0.28].CGColor;
    self.holdFill.transform = CATransform3DMakeScale(0, 1, 1);
    [self.hold.layer insertSublayer:self.holdFill atIndex:0];
    self.hold.text.stringValue = @"Hold to end early";
    self.hold.onDown = ^{ [weakSelf holdBegan]; };
    self.hold.onEnd = ^(__unused BOOL inside) { [weakSelf holdEnded]; };
    [v addSubview:self.hold];
    y += 36 + 12;
    v.frame = NSMakeRect(0, 0, kPanelW, y);
    [self refresh];
}

- (void)holdBegan {
    self.holdStart = CACurrentMediaTime();
    [self.holdFill removeAllAnimations];
    self.holdFill.transform = CATransform3DIdentity;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.scale.x"];
    a.fromValue = @0; a.toValue = @1; a.duration = 5; a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [self.holdFill addAnimation:a forKey:@"hold"];
    __weak typeof(self) weakSelf = self;
    [self.holdTimer invalidate];
    self.holdTimer = [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) {
        TweakLockPanel *s = weakSelf;
        if (!s) { [t invalidate]; return; }
        double left = 5 - (CACurrentMediaTime() - s.holdStart);
        if (left <= 0) {
            [t invalidate];
            s.holdTimer = nil;
            NSPopover *pop = s.popover;
            endSessionNow();
            [pop close];
            return;
        }
        s.hold.text.stringValue = [NSString stringWithFormat:@"Keep holding · %ld s", (long)ceil(left)];
    }];
}

- (void)holdEnded {
    if (!self.holdTimer.valid) return;   // completed (or never started)
    [self.holdTimer invalidate];
    self.holdTimer = nil;
    CGFloat from = ((CALayer *)self.holdFill.presentationLayer ?: self.holdFill).transform.m11;
    [self.holdFill removeAllAnimations];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.holdFill.transform = CATransform3DMakeScale(0, 1, 1);
    [CATransaction commit];
    if (reduceMotion()) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
        a.fromValue = @1; a.toValue = @0; a.duration = 0.2;
        [self.holdFill addAnimation:a forKey:@"drain"];
        CABasicAnimation *b = [CABasicAnimation animationWithKeyPath:@"transform.scale.x"];
        b.fromValue = @(from); b.toValue = @(from); b.duration = 0.2;
        [self.holdFill addAnimation:b forKey:@"hold"];
    } else springTo(self.holdFill, @"transform.scale.x", @(from), @0, @"drain");
    self.hold.text.stringValue = @"Hold to end early";
}

// Once a second while the panel is open (and on +10).
- (void)refresh {
    if (!sessionActive() || !self.bigTime) return;
    NSTimeInterval rem = remaining();
    self.bigTime.stringValue = timeString(rem);
    self.untilLabel.stringValue = [NSString stringWithFormat:@"left · until %@", clockString([NSDate dateWithTimeIntervalSince1970:sessionEnd()])];
    NSTimeInterval total = MAX(1, sessionEnd() - [gSession[@"started"] doubleValue]);
    double v = MIN(1, MAX(0, rem / total));
    if (fabs(v - self.ringValue) > 0.002) {
        CGFloat from = ((CAShapeLayer *)self.ring.presentationLayer ?: self.ring).strokeEnd;
        self.ring.strokeEnd = v;
        if (self.ringValue >= 0) springTo(self.ring, @"strokeEnd", @(from), @(v), @"ring");
        self.ringValue = v;
    }
    NSUInteger pinned = 0, groups = 0; BOOL other = NO;
    NSMutableArray *bells = [NSMutableArray array];
    for (NSDictionary *i in gSession[@"items"]) {
        if ([i[@"kind"] isEqual:@"pinned"]) pinned++; else if ([i[@"kind"] isEqual:@"group"]) groups++; else if (![i[@"kind"] isEqual:@"site"]) other = YES;
        if ([i[@"notify"] boolValue]) [bells addObject:i[@"title"]];
    }
    NSMutableArray *parts = [NSMutableArray array];
    if (pinned) [parts addObject:[NSString stringWithFormat:@"%lu pinned", (unsigned long)pinned]];
    if (groups) [parts addObject:[NSString stringWithFormat:@"%lu group%@", (unsigned long)groups, groups == 1 ? @"" : @"s"]];
    if (other) [parts addObject:@"other tabs"];
    self.statLocked.stringValue = parts.count ? [parts componentsJoinedByString:@" · "] : @"No tabs";
    self.statNotify.stringValue = bells.count ? [bells componentsJoinedByString:@", "] : @"None";
    NSInteger reach = [gSession[@"reach"] integerValue];
    self.statReach.stringValue = reach == 1 ? @"1 time" : [NSString stringWithFormat:@"%ld times", (long)reach];
}

- (void)dealloc { [_holdTimer invalidate]; }
@end

#pragma mark - Button

static NSHashTable<TweakLockButton *> *gButtons;

@implementation TweakLockButton

- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.wantsLayer = YES;
    _fill = [CALayer layer];
    _fill.cornerCurve = kCACornerCurveContinuous;
    [self.layer addSublayer:_fill];
    _glyph = [NSImageView new];
    _dot = [CALayer layer];   // idle + any site list on
    _dot.bounds = CGRectMake(0, 0, 5, 5);
    _dot.cornerRadius = 2.5;
    _dot.backgroundColor = crimson().CGColor;
    _dot.hidden = YES;
    [self.layer addSublayer:_dot];
    _time = monoLabel(10, NSFontWeightMedium, crimson());
    [self addSubview:_glyph];
    [self addSubview:_time];
    _mode = -1;
    [self refreshState];
    return self;
}

- (NSSize)capsuleSize { return NSMakeSize(6 + 10 + 4 + ceil(self.time.intrinsicContentSize.width) + 6, 20); }

// Sits in the footer (the host is only 16 pt wide and clicks outside a parent's bounds
// never arrive): centered on the host, or right-aligned and growing inward when a capsule.
- (void)place {
    NSView *host = self.host;
    if (!host) return;
    NSRect hf = host.frame;
    NSSize s = self.mode == 1 ? [self capsuleSize] : NSMakeSize(28, 28);
    CGFloat x = self.mode == 1 ? NSMaxX(hf) + 6 - s.width : NSMidX(hf) - s.width / 2;
    NSRect f = NSMakeRect(round(x), round(NSMidY(hf) - s.height / 2), s.width, s.height);
    if (!NSEqualRects(f, self.frame)) self.frame = f;
    self.hidden = host.hidden;
}

- (void)layout {
    [super layout];
    NSRect b = self.bounds;
    BOOL cap = self.mode == 1;
    CGFloat w = cap ? NSWidth(b) : 28, h = cap ? 20 : 28;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.fill.bounds = CGRectMake(0, 0, w, h);
    self.fill.position = CGPointMake(NSMidX(b), NSMidY(b));
    self.fill.cornerRadius = cap ? h / 2 : 7;
    self.dot.position = CGPointMake(w - 3 - 2.5, h - 3 - 2.5);   // top-right, inset 3 (idle tile is the full 28)
    [CATransaction commit];
    NSSize gs = self.glyph.image.size;
    if (cap) {
        CGFloat tw = ceil(self.time.intrinsicContentSize.width);
        self.glyph.frame = NSMakeRect(6, round(NSMidY(b) - gs.height / 2), gs.width, gs.height);
        self.time.frame = NSMakeRect(NSWidth(b) - 6 - tw, round(NSMidY(b) - 6), tw, 12);
    } else {
        self.glyph.frame = NSMakeRect(round(NSMidX(b) - gs.width / 2), round(NSMidY(b) - gs.height / 2), gs.width, gs.height);
    }
    [self updateLook];
}

- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer { [self updateLook]; }
- (void)viewDidChangeEffectiveAppearance { [super viewDidChangeEffectiveAppearance]; [self updateLook]; }

- (void)updateLook {
    [self.effectiveAppearance performAsCurrentDrawingAppearance:^{
        NSColor *c = NSColor.clearColor;
        if (self.mode == 1) c = [crimson() colorWithAlphaComponent:self.pressed ? 0.28 : self.hovering ? 0.22 : 0.16];
        else if (self.pressed) c = [NSColor.labelColor colorWithAlphaComponent:0.14];
        else if (self.hovering) c = fillSoft();
        self.fill.backgroundColor = c.CGColor;
    }];
    self.glyph.contentTintColor = self.mode == 1 ? crimson() : self.hovering ? NSColor.labelColor : NSColor.secondaryLabelColor;
}

// Gray `lock` idle (plus a crimson dot while a site list is on); one crimson capsule with the time while locked in.
- (void)refreshState {
    NSInteger mode = sessionActive() ? 1 : 0;
    BOOL anyOn = NO;
    for (NSDictionary *l in loadSites()) if ([l[@"on"] boolValue]) anyOn = YES;
    BOOL dot = mode == 0 && anyOn;
    if (dot == self.dot.hidden) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        self.dot.hidden = !dot;
        [CATransaction commit];
    }
    if (mode == 1) {
        NSString *t = timeString(remaining());
        if (![self.time.stringValue isEqualToString:t]) { self.time.stringValue = t; self.needsLayout = YES; }
    }
    if (mode != self.mode) {
        CGFloat from = ((CALayer *)self.fill.presentationLayer ?: self.fill).bounds.size.width;
        self.mode = mode;
        self.glyph.image = symbol(mode == 0 ? @"lock" : @"lock.fill", mode == 1 ? 9 : 13, NSFontWeightMedium);
        self.time.hidden = mode != 1;
        [self place];
        [self layout];
        if (mode == 1) springTo(self.fill, @"bounds.size.width", @(MAX(from, 1)), @(NSWidth(self.bounds)), @"grow");
    } else [self place];
    self.accessibilityValue = mode ? [NSString stringWithFormat:@"%@ left", timeString(remaining())] : dot ? @"Site lists on" : nil;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { self.hovering = YES; [self updateLook]; }
- (void)mouseExited:(NSEvent *)e { self.hovering = NO; [self updateLook]; }
- (void)mouseDown:(NSEvent *)e {
    self.pressed = YES;
    [self updateLook];
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.1];
    self.fill.transform = CATransform3DMakeScale(0.94, 0.94, 1);
    [CATransaction commit];
}
- (void)mouseUp:(NSEvent *)e {
    self.pressed = NO;
    [self updateLook];
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.15];
    self.fill.transform = CATransform3DIdentity;
    [CATransaction commit];
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) [self togglePanel];
}
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (NSView *)hitTest:(NSPoint)p { return self.isHidden ? nil : (NSPointInRect([self convertPoint:p fromView:self.superview], self.bounds) ? self : nil); }

- (void)togglePanel {
    if (self.popover.isShown) { [self.popover close]; return; }
    if (!self.window) return;
    NSWindow *w = self.window;
    void (^show)(NSArray *, NSDictionary *) = ^(NSArray *groups, NSDictionary *map) {
        if (self.popover.isShown) return;
        TweakLockPanel *panel = [TweakLockPanel new];
        self.popover = [NSPopover new];
        self.popover.behavior = NSPopoverBehaviorTransient;
        self.popover.animates = !reduceMotion();
        self.popover.delegate = self;
        self.popover.contentViewController = panel;
        panel.popover = self.popover;
        panel.browserWindow = w;
        self.panel = panel;
        @try { [self.popover setValue:@YES forKey:@"shouldHideAnchor"]; } @catch (__unused NSException *e) {}   // arrowless
        [panel view];
        ((TweakLockRoot *)panel.view).popover = self.popover;
        if (!sessionActive()) [panel loadRowsWithGroups:groups map:map];
        [panel buildForState];
        NSRect inWin = [self convertRect:self.bounds toView:nil];
        NSRectEdge edge = NSMidY(inWin) < NSHeight(w.contentView.bounds) / 2 ? NSRectEdgeMaxY : NSRectEdgeMinY;
        [self.popover showRelativeToRect:self.bounds ofView:self preferredEdge:edge];
        [panel.view.window makeFirstResponder:sessionActive() ? panel.view : panel.goal];
    };
    if (sessionActive()) { show(nil, nil); return; }
    // The list needs the window's groups; Dia answers asynchronously (don't wait forever).
    __block BOOL fired = NO;
    TweakTabsGroupsSnapshot(w, ^(NSArray<NSDictionary *> *groups, NSDictionary<NSString *, NSNumber *> *map) {
        if (fired) return;
        fired = YES;
        show(groups, map);
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (fired) return;
        fired = YES;
        show(@[], @{});
    });
}

- (void)popoverDidClose:(NSNotification *)n {
    [(TweakLockPanel *)self.panel holdEnded];
    self.popover = nil;
    self.panel = nil;
}

- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }
- (NSString *)accessibilityLabel { return @"Lock in"; }
- (BOOL)accessibilityPerformPress { [self togglePanel]; return YES; }
@end

static void refreshButtons(void) {
    for (TweakLockButton *b in gButtons.allObjects) {
        [b refreshState];
        [(TweakLockPanel *)b.panel buildForState];   // start <-> active
    }
}

static void siteChanged(void) {
    refreshSiteWatcher();
    for (TweakLockButton *b in gButtons.allObjects) [b refreshState];
}

#pragma mark - Dia hooks

static Class hostClass(void) { return NSClassFromString(kHostClass) ?: TweakFindClass(@"_TtC10TabSidebar", @"FooterOverflowButtonView"); }

BOOL TweakLockInAvailable(void) { return hostClass() != nil && gButtons != nil; }

// The button lives in the footer, above Dia's view; Dia's own contents stay hidden.
static void adopt(NSView *host) {
    NSView *footer = host.superview;
    if (!footer) return;
    TweakLockButton *b = objc_getAssociatedObject(host, kButtonKey);
    if (!b) {
        b = [[TweakLockButton alloc] initWithFrame:NSMakeRect(0, 0, 28, 28)];
        objc_setAssociatedObject(host, kButtonKey, b, OBJC_ASSOCIATION_RETAIN);
        [gButtons addObject:b];
    }
    b.host = host;
    // Above the host is enough (another module may also sit in this footer).
    if (b.superview != footer || [footer.subviews indexOfObject:b] < [footer.subviews indexOfObject:host])
        [footer addSubview:b positioned:NSWindowAbove relativeTo:nil];
    [b place];
    for (NSView *v in host.subviews) if (!v.hidden) v.hidden = YES;
}

static void (*origLayout)(id, SEL);
static void hookedLayout(NSView *self, SEL _cmd) {
    origLayout(self, _cmd);
    adopt(self);
}

void TweakLockInInstall(void) {
    Class host = hostClass();
    if (!host) NSLog(@"[daypatch] %@ not found; lock-in button inactive (sessions still resume)", kHostClass);
    else {
        gButtons = [NSHashTable weakObjectsHashTable];
        origLayout = (void *)TweakHook(host, @selector(layout), (IMP)hookedLayout);
    }
    // One shared clock: re-adopts the host, updates buttons and open panels, runs the session.
    NSTimer *t = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(__unused NSTimer *timer) {
        sessionTick();
        for (TweakLockButton *b in gButtons.allObjects) {
            if (b.host) adopt(b.host);
            [b refreshState];
            if (b.popover.isShown && sessionActive()) [(TweakLockPanel *)b.panel refresh];
        }
    }];
    t.tolerance = 0.2;
    refreshSiteWatcher();
    resumeSaved();
}
