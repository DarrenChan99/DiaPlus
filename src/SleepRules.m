#import "SleepRules.h"
#import "FocusRules.h"

NSString *TweakSleepBlocker(NSDictionary *s, NSArray<NSString *> *neverSleep) {
    NSString *url = s[@"url"];
    NSURLComponents *c = [url isKindOfClass:NSString.class] ? [NSURLComponents componentsWithString:url] : nil;
    NSString *scheme = c.scheme.lowercaseString, *host = c.host.lowercaseString;
    if (!host.length || !([scheme isEqual:@"http"] || [scheme isEqual:@"https"])) return @"not a web page";
    for (NSString *d in neverSleep) if (TweakFocusHostMatches(host, d)) return @"never-sleep list";
    for (NSArray *r in @[@[@"visibility", @"visible"], @[@"attached", @"open in a window"], @[@"audible", @"playing sound"], @[@"isLoading", @"loading"],
                         @[@"isFullscreen", @"full screen"], @[@"hadFormOrUserEdits", @"typed in"]]) {
        NSNumber *v = s[r[0]];
        if (![v isKindOfClass:NSNumber.class]) return [@"unknown " stringByAppendingString:r[0]];
        if (v.integerValue) return r[1];
    }
    // ArcWebContentsTabTrait: recording, capturing, sound, connected devices, picture in picture, calls.
    // Only 4 (muted) lets a tab sleep; traits a later Dia adds keep it awake.
    NSIndexSet *traits = s[@"tabTraits"];
    if (![traits isKindOfClass:NSIndexSet.class]) return @"unknown tabTraits";
    NSMutableIndexSet *busy = [traits mutableCopy];
    [busy removeIndex:4];
    return busy.count ? [NSString stringWithFormat:@"in use (trait %lu)", (unsigned long)busy.firstIndex] : nil;
}

NSArray<NSString *> *TweakSleepParseSites(NSString *text) {
    NSMutableOrderedSet *out = [NSMutableOrderedSet orderedSet];
    NSMutableCharacterSet *sep = [NSMutableCharacterSet characterSetWithCharactersInString:@",;"];
    [sep formUnionWithCharacterSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    for (NSString *p in [text componentsSeparatedByCharactersInSet:sep]) {
        NSString *d = TweakFocusDomain(p);
        if (d) [out addObject:d];
    }
    return out.array;
}
