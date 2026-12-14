#import "FocusRules.h"
#include <arpa/inet.h>

NSString *TweakFocusDomain(NSString *input) {
    NSString *s = [[input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    if (!s.length) return nil;
    if ([s rangeOfString:@"://"].location == NSNotFound) s = [@"https://" stringByAppendingString:s];
    NSString *h = [NSURLComponents componentsWithString:s].host.lowercaseString;
    if ([h hasPrefix:@"www."]) h = [h substringFromIndex:4];
    if ([h hasPrefix:@"["] && [h hasSuffix:@"]"]) h = [h substringWithRange:NSMakeRange(1, h.length - 2)];
    if (!h.length || [h hasSuffix:@"."] || [h hasPrefix:@"."] || [h containsString:@".."]) return nil;
    struct in_addr a4; struct in6_addr a6;
    BOOL ip = inet_pton(AF_INET, h.UTF8String, &a4) == 1 || inet_pton(AF_INET6, h.UTF8String, &a6) == 1;
    return ip || [h isEqualToString:@"localhost"] || [h containsString:@"."] ? h : nil;
}

BOOL TweakFocusHostMatches(NSString *host, NSString *domain) {
    return host.length && domain.length && ([host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]]);
}

static BOOL listHas(NSDictionary *l, NSString *host) {
    for (NSString *d in l[@"domains"]) if (TweakFocusHostMatches(host, d)) return YES;
    return NO;
}

NSString *TweakFocusVerdict(NSString *url, NSArray<NSDictionary *> *lists) {
    NSURLComponents *c = url.length ? [NSURLComponents componentsWithString:url] : nil;
    NSString *sch = c.scheme.lowercaseString, *host = c.host.lowercaseString;
    if (!host.length || !([sch isEqualToString:@"http"] || [sch isEqualToString:@"https"])) return nil;
    NSString *allowName = nil; BOOL allowed = NO;
    for (NSDictionary *l in lists) {
        BOOL allow = [l[@"mode"] isEqual:@"allow"];
        if (!allow && listHas(l, host)) return l[@"name"];
        if (allow && [l[@"domains"] count]) { if (!allowName) allowName = l[@"name"]; if (listHas(l, host)) allowed = YES; }
    }
    return allowName && !allowed ? allowName : nil;
}
