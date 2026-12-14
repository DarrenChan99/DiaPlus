// Site-list rules (specs/003-site-lists-and-timer-pills): Foundation only, so tests/focus_rules.m
// can build it without AppKit. Contract: specs/003-site-lists-and-timer-pills/contracts/ui.md C1.
#import <Foundation/Foundation.h>

NSString *TweakFocusDomain(NSString *input);                          // "https://www.X.com/a" → "x.com", nil if not a site
BOOL TweakFocusHostMatches(NSString *host, NSString *domain);         // domain or a subdomain of it
NSString *TweakFocusVerdict(NSString *url, NSArray<NSDictionary *> *lists);   // blocking list's name, or nil
