// Asserts TweakTimerParse against the grammar in specs/002-timer-and-lock-in/data-model.md.
// now = 2026-12-13 15:00 in the current time zone.
#import "TimerParse.h"

static NSCalendar *cal;
static NSDate *now;
static int failures;

#define CHECK(cond, ...) do { if (!(cond)) { failures++; fprintf(stderr, "FAIL %s:%d  ", __FILE__, __LINE__); fprintf(stderr, __VA_ARGS__); fputc('\n', stderr); } } while (0)

static NSDate *at(int day, int h, int m) {
    return [cal dateWithEra:1 year:2026 month:12 day:day hour:h minute:m second:0 nanosecond:0];
}
static TweakTimerParseResult *P(NSString *s) { return TweakTimerParse(s, now, cal); }

static void duration(NSString *s, NSTimeInterval secs) {
    TweakTimerParseResult *r = P(s);
    CHECK(r.kind == TweakParseDuration && r.seconds == secs, "'%s' -> kind %ld seconds %.0f (want %.0f)", s.UTF8String, (long)r.kind, r.seconds, secs);
}
static void wall(NSString *s, NSDate *target, BOOL passed) {
    TweakTimerParseResult *r = P(s);
    CHECK(r.kind == TweakParseClock && [r.target isEqualToDate:target] && r.passed == passed,
          "'%s' -> kind %ld target %s passed %d (want %s passed %d)", s.UTF8String, (long)r.kind, r.target.description.UTF8String, r.passed,
          target.description.UTF8String, passed);
}
static void bad(NSString *s) {
    TweakTimerParseResult *r = P(s);
    CHECK(r.kind == TweakParseInvalid && r.reading.length == 0, "'%s' should be invalid, got kind %ld reading '%s'", s.UTF8String, (long)r.kind, r.reading.UTF8String);
}

int main(void) {
    @autoreleasepool {
        cal = NSCalendar.currentCalendar;
        now = at(13, 15, 0);

        duration(@"25", 1500);
        duration(@"25m", 1500);
        duration(@"1h15", 4500);
        duration(@"1h 15m", 4500);
        duration(@"1h", 3600);
        duration(@"90s", 90);
        duration(@"1:30", 90);
        duration(@"1:00:00", 3600);
        duration(@"24h", 86400);

        wall(@"4pm", at(13, 16, 0), NO);
        wall(@"4 pm", at(13, 16, 0), NO);
        wall(@"4:30pm", at(13, 16, 30), NO);
        wall(@"4:00pm", at(13, 16, 0), NO);
        wall(@"16:00", at(13, 16, 0), NO);
        wall(@"09:00", at(13, 9, 0), YES);
        wall(@"noon", at(13, 12, 0), YES);
        wall(@"midnight", at(14, 0, 0), NO);
        wall(@"12am", at(13, 0, 0), YES);
        wall(@"12pm", at(13, 12, 0), YES);
        wall(@"4pm tmrw", at(14, 16, 0), NO);
        wall(@"tmr 4pm", at(14, 16, 0), NO);
        wall(@"tomorrow 4pm", at(14, 16, 0), NO);
        wall(@"9am", at(13, 9, 0), YES);
        wall(@"3pm", at(13, 15, 0), YES);   // exactly now has passed
        wall(@"midnight tomorrow", at(15, 0, 0), NO);

        TweakTimerParseResult *r = P(@"tea 4m");
        CHECK(r.kind == TweakParseDuration && r.seconds == 240 && [r.name isEqualToString:@"Tea"], "tea 4m");
        CHECK([r.reading isEqualToString:@"Tea · 4 min"], "reading '%s'", r.reading.UTF8String);
        r = P(@"4m tea");
        CHECK(r.kind == TweakParseDuration && [r.name isEqualToString:@"Tea"], "4m tea");
        r = P(@"standup 4pm");
        CHECK(r.kind == TweakParseClock && [r.name isEqualToString:@"Standup"], "standup 4pm");
        CHECK(P(@"25m").name == nil, "unnamed has no name");

        CHECK(P(@"sw").kind == TweakParseStopwatch, "sw");
        CHECK(P(@"Stopwatch").kind == TweakParseStopwatch, "stopwatch");
        CHECK(P(@"sw 5m").kind == TweakParseDuration, "sw as a name word");

        r = P(@"25h");
        CHECK(r.kind == TweakParseInvalid && [r.error isEqualToString:@"Up to 24 h"], "25h error");
        r = P(@"4pm tmrw");
        CHECK(r.error == nil, "no error on a valid clock");
        bad(@"0");
        bad(@"0m");
        bad(@"-5");
        bad(@"tmrw");
        bad(@"5m 4pm");
        bad(@"5m tmrw");
        bad(@"");
        bad(@"   ");
        bad(@"tea");
        bad(@"13pm");
        bad(@"0pm");
        bad(@"4:75pm");
        bad(@"1:75");
        bad(@"25:00");
        bad(@"5m 6m");

        // Readings (time text follows the system locale, so build the expectation the same way).
        NSDateFormatter *f = [NSDateFormatter new];
        f.calendar = cal; f.timeZone = cal.timeZone; f.locale = NSLocale.currentLocale;
        f.dateStyle = NSDateFormatterNoStyle; f.timeStyle = NSDateFormatterShortStyle;
        NSString *four = [f stringFromDate:at(13, 16, 0)], *nine = [f stringFromDate:at(13, 9, 0)];
        CHECK([P(@"4pm").reading isEqualToString:[@"Today, " stringByAppendingString:four]], "reading '%s'", P(@"4pm").reading.UTF8String);
        CHECK([P(@"4pm tmrw").reading isEqualToString:[@"Tomorrow, " stringByAppendingString:four]], "reading '%s'", P(@"4pm tmrw").reading.UTF8String);
        CHECK([P(@"9am").reading isEqualToString:[nine stringByAppendingString:@" has passed · ↩ for tomorrow"]], "reading '%s'", P(@"9am").reading.UTF8String);
        CHECK([P(@"25").reading isEqualToString:@"25 min"], "25 min");
        CHECK([P(@"1h15").reading isEqualToString:@"1 h 15 min"], "1 h 15 min");
        CHECK([P(@"90s").reading isEqualToString:@"1 min 30 s"], "1 min 30 s");
        CHECK([P(@"sw").reading isEqualToString:@"Stopwatch"], "Stopwatch");
        CHECK([TweakTimerFormatDuration(300) isEqualToString:@"5 min"], "format 300");
        CHECK([TweakTimerFormatDuration(3600) isEqualToString:@"1 h"], "format 3600");
        CHECK([TweakTimerFormatDuration(45) isEqualToString:@"45 s"], "format 45");

        // Footer pick (specs/003 R2).
        {
            #define IT(sw, hid, run, rem, st) @{@"stopwatch": @(sw), @"hidden": @(hid), @"running": @(run), @"remaining": @(rem), @"started": [now dateByAddingTimeInterval:st]}
            NSUInteger t, s;
            TweakTimerFooterPick(@[], &t, &s);
            CHECK(t == NSNotFound && s == NSNotFound, "empty pick");
            TweakTimerFooterPick(@[IT(0,0,1,600,0), IT(0,0,1,300,1), IT(1,0,1,0,0), IT(1,0,1,0,5)], &t, &s);
            CHECK(t == 1, "soonest timer wins (%lu)", (unsigned long)t);
            CHECK(s == 3, "newest stopwatch wins (%lu)", (unsigned long)s);
            TweakTimerFooterPick(@[IT(0,1,1,10,0), IT(0,0,0,20,0), IT(0,0,1,900,0), IT(1,1,1,0,9), IT(1,0,0,0,9)], &t, &s);
            CHECK(t == 2, "hidden and paused skipped (%lu)", (unsigned long)t);
            CHECK(s == NSNotFound, "hidden/paused stopwatch skipped");
            TweakTimerFooterPick(@[IT(0,0,1,300,5), IT(0,0,1,300,2)], &t, &s);
            CHECK(t == 1, "tie goes to earliest started (%lu)", (unsigned long)t);
        }
    }
    if (failures) { fprintf(stderr, "%d failure(s)\n", failures); return 1; }
    return 0;
}
