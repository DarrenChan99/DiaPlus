// Tab sleep rules (specs/005-tab-sleep): Foundation only, so tests/sleep_rules.m can build it without AppKit.
#import <Foundation/Foundation.h>

// Why a tab must stay awake, or nil if it may sleep. A signal that is missing or not a number keeps it awake.
// signals: url, visibility, attached, audible, isLoading, isFullscreen, hadFormOrUserEdits, tabTraits (NSIndexSet).
NSString *TweakSleepBlocker(NSDictionary *signals, NSArray<NSString *> *neverSleep);
NSArray<NSString *> *TweakSleepParseSites(NSString *text);   // "claude.ai, https://x.com/a" → ["claude.ai", "x.com"]
