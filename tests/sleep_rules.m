#import "SleepRules.h"
#include <assert.h>

static NSArray *never;
static NSDictionary *tab(NSString *url, NSDictionary *change) {
    NSMutableDictionary *s = [@{@"url": url, @"visibility": @0, @"attached": @NO, @"audible": @NO, @"isLoading": @NO, @"isFullscreen": @NO,
                                @"hadFormOrUserEdits": @NO, @"tabTraits": [NSIndexSet indexSet]} mutableCopy];
    for (NSString *k in change) { if (change[k] == NSNull.null) [s removeObjectForKey:k]; else s[k] = change[k]; }
    return s;
}
static BOOL sleeps(NSString *url, NSDictionary *change) { return TweakSleepBlocker(tab(url, change), never) == nil; }

int main(void) {
    @autoreleasepool {
        never = @[@"claude.ai"];
        NSString *mail = @"https://mail.google.com/mail/u/0/#inbox";
        assert(sleeps(mail, @{}));
        assert(!sleeps(@"https://claude.ai/new", @{}));
        assert(!sleeps(@"https://www.claude.ai/chat/1", @{}));
        assert(sleeps(@"https://notclaude.ai/", @{}));
        for (NSString *u in @[@"dia://newtab", @"about:blank", @"file:///x.html", @""]) assert(!sleeps(u, @{}));
        // Every signal keeps a tab awake when set, and when it can't be read.
        for (NSString *k in @[@"visibility", @"attached", @"audible", @"isLoading", @"isFullscreen", @"hadFormOrUserEdits"]) {
            assert(!sleeps(mail, @{k: @1}));
            assert(!sleeps(mail, @{k: NSNull.null}));
        }
        assert(!sleeps(mail, @{@"tabTraits": NSNull.null}));
        assert(sleeps(mail, @{@"tabTraits": [NSIndexSet indexSetWithIndex:4]}));     // muted
        for (NSNumber *t in @[@1, @2, @10, @11, @13, @99]) assert(!sleeps(mail, @{@"tabTraits": [NSIndexSet indexSetWithIndex:t.unsignedIntegerValue]}));

        assert([TweakSleepParseSites(@" claude.ai, https://www.X.com/a\nnope claude.ai;") isEqual:(@[@"claude.ai", @"x.com"])]);
        assert(TweakSleepParseSites(@"").count == 0);
    }
    return 0;
}
