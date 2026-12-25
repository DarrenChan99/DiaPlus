// Tab sleep (specs/005-tab-sleep): unloads pages that have been in the background for a while,
// through Dia's own -[ArcWebContents discard]. The tab stays in the sidebar and reloads when selected.
#import "Common.h"
#import "SleepRules.h"
#import <objc/message.h>
#import <objc/runtime.h>

NSString *const TweakKeyTabSleep = @"daypatch.tabSleep";
NSString *const TweakKeyTabSleepMinutes = @"daypatch.tabSleepMinutes";
NSString *const TweakKeyTabSleepNever = @"daypatch.tabSleepNever";
static NSString *const kDebugKey = @"daypatch.tabSleepDebug";   // writes tabsleep.log: host and why it's awake, never full URLs

static NSMapTable<id, NSNumber *> *gSince;   // page -> when it was last in use (or first seen)
static NSTimer *gTimer;

BOOL TweakTabSleepAvailable(void) {
    Class c = NSClassFromString(@"ArcWebContents");
    for (NSString *s in @[@"discard", @"state", @"url", @"visibility", @"nativeView", @"audible", @"isLoading", @"isFullscreen", @"hadFormOrUserEdits", @"tabTraits"])
        if (!c || !class_getInstanceMethod(c, NSSelectorFromString(s))) return NO;
    return TweakTabsAvailable();
}

static NSDictionary *signalsOf(id page) {
    NSMutableDictionary *s = [NSMutableDictionary dictionary];
    @try {
        id url = [page valueForKey:@"url"];
        s[@"url"] = [url isKindOfClass:NSURL.class] ? [url absoluteString] : url;
        for (NSString *k in @[@"visibility", @"audible", @"isLoading", @"isFullscreen", @"hadFormOrUserEdits", @"tabTraits"]) s[k] = [page valueForKey:k];
        // The selected tab of a minimized window or another Space isn't "visible", but its page is still in the window.
        NSView *v = ((id (*)(id, SEL))objc_msgSend)(page, @selector(nativeView));
        s[@"attached"] = @(v.window != nil && !v.isHiddenOrHasHiddenAncestor);
    } @catch (__unused NSException *e) {}   // a missing signal keeps the tab awake
    return s;
}

static void tick(void) {
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970, delay = MAX(0.25, [d doubleForKey:TweakKeyTabSleepMinutes]) * 60;
    NSArray *never = [d stringArrayForKey:TweakKeyTabSleepNever] ?: @[];
    NSMutableString *log = [d boolForKey:kDebugKey] ? [NSMutableString string] : nil;
    for (id page in TweakTabsLivePages()) {
        NSInteger state = -1;
        @try { state = [[page valueForKey:@"state"] integerValue]; } @catch (__unused NSException *e) {}
        NSDictionary *s = signalsOf(page);
        NSString *why = state == 1 ? @"asleep" : TweakSleepBlocker(s, never);
        NSNumber *since = [gSince objectForKey:page];
        if (why || !since) [gSince setObject:(since = @(now)) forKey:page];
        BOOL due = !why && now - since.doubleValue >= delay;
        [log appendFormat:@"%@ | %@\n", [NSURL URLWithString:s[@"url"] ?: @""].host ?: @"-", why ?: due ? @"put to sleep" : [NSString stringWithFormat:@"idle %.0f s", now - since.doubleValue]];
        if (!due) continue;
        [gSince setObject:@(now) forKey:page];   // if Dia declines, wait a full delay before asking again
        ((void (*)(id, SEL))objc_msgSend)(page, @selector(discard));
    }
    if (log) [log writeToFile:[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/diaplus/tabsleep.log"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

static void syncTimer(void) {
    BOOL on = [TweakSettings boolForKey:TweakKeyTabSleep];
    if (on == (gTimer != nil)) return;
    [gTimer invalidate];
    gTimer = nil;
    [gSince removeAllObjects];
    if (!on) return;
    gTimer = [NSTimer scheduledTimerWithTimeInterval:15 repeats:YES block:^(__unused NSTimer *t) { tick(); }];
    gTimer.tolerance = 5;
}

void TweakTabSleepInstall(void) {
    if (!TweakTabSleepAvailable()) { NSLog(@"[daypatch] ArcWebContents changed; tab sleep inactive"); return; }
    gSince = [NSMapTable weakToStrongObjectsMapTable];
    [NSNotificationCenter.defaultCenter addObserverForName:TweakSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
                                                usingBlock:^(__unused NSNotification *n) { syncTimer(); }];
    syncTimer();
}
