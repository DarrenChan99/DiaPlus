// Timer input parsing (Foundation only, so tests/timer_parse.m can build it without AppKit).
// Grammar: specs/002-timer-and-lock-in/data-model.md → TimerParseResult.
#import <Foundation/Foundation.h>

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

// Which items get a footer pill (specs/003 research R2). items: @{stopwatch, hidden, running, remaining, started}.
// Writes indexes into *timer / *stopwatch, or NSNotFound.
void TweakTimerFooterPick(NSArray<NSDictionary *> *items, NSUInteger *timer, NSUInteger *stopwatch);
