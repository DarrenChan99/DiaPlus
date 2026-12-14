#import "FocusRules.h"
#include <assert.h>

static NSDictionary *L(NSString *n, NSString *m, NSArray *d) { return @{@"name": n, @"mode": m, @"domains": d}; }

int main(void) {
    @autoreleasepool {
        assert([TweakFocusDomain(@"https://www.Discord.com:443/x?y#z") isEqual:@"discord.com"]);
        assert([TweakFocusDomain(@"x.com") isEqual:@"x.com"]);
        assert([TweakFocusDomain(@"WWW.X.COM/") isEqual:@"x.com"]);
        assert([TweakFocusDomain(@"localhost:3000") isEqual:@"localhost"]);
        assert([TweakFocusDomain(@"192.168.1.2") isEqual:@"192.168.1.2"]);
        assert(!TweakFocusDomain(@"hello"));
        assert(!TweakFocusDomain(@""));
        assert(!TweakFocusDomain(@"http://"));

        assert(TweakFocusHostMatches(@"ptb.discord.com", @"discord.com"));
        assert(TweakFocusHostMatches(@"discord.com", @"discord.com"));
        assert(!TweakFocusHostMatches(@"notdiscord.com", @"discord.com"));

        NSArray *blk = @[L(@"Social", @"block", @[@"discord.com"])];
        assert([TweakFocusVerdict(@"https://discord.com/app", blk) isEqual:@"Social"]);
        assert(!TweakFocusVerdict(@"https://example.com", blk));
        assert(!TweakFocusVerdict(@"dia://newtab", blk));
        assert(!TweakFocusVerdict(@"about:blank", blk));
        assert(!TweakFocusVerdict(@"file:///x", blk));
        assert(!TweakFocusVerdict(nil, blk));

        NSArray *alw = @[L(@"Work", @"allow", @[@"github.com"])];
        assert([TweakFocusVerdict(@"https://news.ycombinator.com", alw) isEqual:@"Work"]);
        assert(!TweakFocusVerdict(@"https://gist.github.com", alw));
        assert(!TweakFocusVerdict(@"dia://newtab", alw));

        NSArray *both = @[alw[0], L(@"B", @"block", @[@"gist.github.com"])];
        assert([TweakFocusVerdict(@"https://gist.github.com", both) isEqual:@"B"]);

        NSArray *two = @[alw[0], L(@"W2", @"allow", @[@"docs.rs"])];
        assert(!TweakFocusVerdict(@"https://docs.rs/x", two));
        assert(!TweakFocusVerdict(@"https://github.com", two));
        assert([TweakFocusVerdict(@"https://example.com", two) isEqual:@"Work"]);

        assert(!TweakFocusVerdict(@"https://example.com", @[L(@"E", @"allow", @[])]));
        assert(!TweakFocusVerdict(@"https://example.com", @[]));
    }
    return 0;
}
