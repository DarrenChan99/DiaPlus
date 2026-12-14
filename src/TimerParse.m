// Timer input parsing. Grammar and readings: specs/002-timer-and-lock-in/data-model.md.
#import "TimerParse.h"

@implementation TweakTimerParseResult
@end

NSString *TweakTimerFormatDuration(NSTimeInterval seconds) {
    long s = lround(seconds);
    long h = s / 3600, m = s % 3600 / 60, sec = s % 60;
    NSMutableArray *parts = [NSMutableArray array];
    if (h) [parts addObject:[NSString stringWithFormat:@"%ld h", h]];
    if (m) [parts addObject:[NSString stringWithFormat:@"%ld min", m]];
    if (sec || !parts.count) [parts addObject:[NSString stringWithFormat:@"%ld s", sec]];
    return [parts componentsJoinedByString:@" "];
}

// Capture groups of an anchored match, or nil. Patterns are tiny; the cache keeps typing cheap.
static NSArray<NSString *> *captures(NSString *pattern, NSString *s) {
    static NSMutableDictionary<NSString *, NSRegularExpression *> *cache;
    if (!cache) cache = [NSMutableDictionary dictionary];
    NSRegularExpression *re = cache[pattern];
    if (!re) { re = [NSRegularExpression regularExpressionWithPattern:[NSString stringWithFormat:@"^%@$", pattern] options:0 error:nil]; cache[pattern] = re; }
    NSTextCheckingResult *m = [re firstMatchInString:s options:0 range:NSMakeRange(0, s.length)];
    if (!m) return nil;
    NSMutableArray *out = [NSMutableArray array];
    for (NSUInteger i = 1; i < m.numberOfRanges; i++) {
        NSRange r = [m rangeAtIndex:i];
        [out addObject:r.location == NSNotFound ? @"" : [s substringWithRange:r]];
    }
    return out;
}

static TweakTimerParseResult *invalid(NSString *error) {
    TweakTimerParseResult *r = [TweakTimerParseResult new];
    r.kind = TweakParseInvalid;
    r.reading = @"";
    r.error = error;
    return r;
}

static NSString *capitalized(NSString *s) {
    return s.length ? [[s substringToIndex:1].uppercaseString stringByAppendingString:[s substringFromIndex:1]] : s;
}

static NSString *timeString(NSDate *d, NSCalendar *cal) {
    NSDateFormatter *f = [NSDateFormatter new];
    f.calendar = cal;
    f.timeZone = cal.timeZone;
    f.locale = NSLocale.currentLocale;
    f.dateStyle = NSDateFormatterNoStyle;
    f.timeStyle = NSDateFormatterShortStyle;
    return [f stringFromDate:d];
}

// Unit bits for combining "1h" + "15m" tokens.
enum { UnitH = 1, UnitM = 2, UnitS = 4, UnitAll = 7 };

TweakTimerParseResult *TweakTimerParse(NSString *input, NSDate *now, NSCalendar *cal) {
    NSMutableArray<NSString *> *raw = [NSMutableArray array];
    for (NSString *t in [input componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet])
        if (t.length) [raw addObject:t];
    if (!raw.count) return invalid(nil);

    BOOL hasDuration = NO, hasClock = NO, dayWord = NO, midnight = NO;
    int units = 0;
    NSTimeInterval seconds = 0;
    NSInteger hour = 0, minute = 0;
    NSMutableArray<NSString *> *words = [NSMutableArray array];

    for (NSUInteger i = 0; i < raw.count; i++) {
        NSString *tok = raw[i].lowercaseString;
        NSArray<NSString *> *c;

        // "4 pm" / "4:30 pm": fold the suffix into the number.
        NSString *next = i + 1 < raw.count ? raw[i + 1].lowercaseString : nil;
        if (([next isEqualToString:@"am"] || [next isEqualToString:@"pm"]) && captures(@"\\d{1,2}(:\\d{2})?", tok)) {
            tok = [tok stringByAppendingString:raw[++i].lowercaseString];
        }

        if ([@[@"tomorrow", @"tmrw", @"tmr"] containsObject:tok]) {
            if (dayWord) return invalid(nil);
            dayWord = YES;
        } else if ([tok isEqualToString:@"noon"] || [tok isEqualToString:@"midnight"]) {
            if (hasClock) return invalid(nil);
            hasClock = YES; midnight = [tok isEqualToString:@"midnight"];
            hour = midnight ? 0 : 12; minute = 0;
        } else if ((c = captures(@"(\\d{1,2})(?::(\\d{2}))?(am|pm)", tok))) {
            NSInteger h = c[0].integerValue, m = c[1].integerValue;
            if (hasClock || h < 1 || h > 12 || m > 59) return invalid(nil);
            hasClock = YES;
            hour = h % 12 + ([c[2] isEqualToString:@"pm"] ? 12 : 0); minute = m;
        } else if ((c = captures(@"(\\d{1,2}):(\\d{2})", tok))) {
            NSInteger a = c[0].integerValue, b = c[1].integerValue;
            if (([c[0] hasPrefix:@"0"] && c[0].length == 2) || a >= 13) {   // 09:00, 16:00 → clock
                if (hasClock || a > 23 || b > 59) return invalid(nil);
                hasClock = YES; hour = a; minute = b;
            } else {                                                       // 1:30 → M:SS
                if (hasDuration || b > 59) return invalid(nil);
                hasDuration = YES; units = UnitAll; seconds = a * 60 + b;
            }
        } else if ((c = captures(@"(\\d+):(\\d{2}):(\\d{2})", tok))) {
            if (hasDuration || c[1].integerValue > 59 || c[2].integerValue > 59) return invalid(nil);
            hasDuration = YES; units = UnitAll;
            seconds = c[0].doubleValue * 3600 + c[1].integerValue * 60 + c[2].integerValue;
        } else if ((c = captures(@"(\\d+)", tok))) {
            if (hasDuration) return invalid(nil);
            hasDuration = YES; units = UnitAll; seconds = c[0].doubleValue * 60;
        } else if ((c = captures(@"(\\d+)h(?:(\\d+)m?)?", tok))) {
            if (units & UnitH) return invalid(nil);
            hasDuration = YES; units |= UnitH | (c[1].length ? UnitM : 0);
            seconds += c[0].doubleValue * 3600 + c[1].doubleValue * 60;
        } else if ((c = captures(@"(\\d+)m", tok))) {
            if (units & UnitM) return invalid(nil);
            hasDuration = YES; units |= UnitM; seconds += c[0].doubleValue * 60;
        } else if ((c = captures(@"(\\d+)s", tok))) {
            if (units & UnitS) return invalid(nil);
            hasDuration = YES; units |= UnitS; seconds += c[0].doubleValue;
        } else {
            [words addObject:raw[i]];
        }
        if (seconds > 1e9) return invalid(@"Up to 24 h");   // keep doubles sane
    }

    TweakTimerParseResult *r = [TweakTimerParseResult new];
    NSString *name = words.count ? capitalized([words componentsJoinedByString:@" "]) : nil;

    if (!hasDuration && !hasClock && !dayWord && words.count == 1 &&
        ([words[0].lowercaseString isEqualToString:@"sw"] || [words[0].lowercaseString isEqualToString:@"stopwatch"])) {
        r.kind = TweakParseStopwatch;
        r.reading = @"Stopwatch";
        return r;
    }
    if (hasDuration == hasClock || (dayWord && !hasClock)) return invalid(nil);   // both, neither, or a day word alone
    r.name = name;

    if (hasDuration) {
        if (seconds < 1) return invalid(nil);
        if (seconds > 86400) return invalid(@"Up to 24 h");
        r.kind = TweakParseDuration;
        r.seconds = seconds;
        NSString *len = TweakTimerFormatDuration(seconds);
        r.reading = name ? [NSString stringWithFormat:@"%@ · %@", name, len] : len;
        return r;
    }

    NSDate *day = [cal startOfDayForDate:now];
    NSInteger offset = dayWord ? 1 : 0;
    if (midnight) offset += 1;   // midnight is the start of the next day
    day = [cal dateByAddingUnit:NSCalendarUnitDay value:offset toDate:day options:0];
    NSDate *target = [cal dateBySettingHour:hour minute:minute second:0 ofDate:day options:0];
    if (!target) return invalid(nil);
    r.kind = TweakParseClock;
    r.target = target;
    r.passed = !dayWord && !midnight && [target compare:now] != NSOrderedDescending;

    NSString *time = timeString(target, cal), *reading;
    if (r.passed) reading = [NSString stringWithFormat:@"%@ has passed · ↩ for tomorrow", time];
    else {
        NSInteger days = [cal components:NSCalendarUnitDay fromDate:[cal startOfDayForDate:now] toDate:[cal startOfDayForDate:target] options:0].day;
        NSString *when = days == 0 ? @"Today" : days == 1 ? @"Tomorrow" : ({
            NSDateFormatter *f = [NSDateFormatter new];
            f.calendar = cal; f.timeZone = cal.timeZone; f.locale = NSLocale.currentLocale;
            f.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"EEE" options:0 locale:f.locale];
            [f stringFromDate:target];
        });
        reading = [NSString stringWithFormat:@"%@, %@", when, time];
    }
    r.reading = name ? [NSString stringWithFormat:@"%@ · %@", name, reading] : reading;
    return r;
}

void TweakTimerFooterPick(NSArray<NSDictionary *> *items, NSUInteger *timer, NSUInteger *stopwatch) {
    *timer = NSNotFound; *stopwatch = NSNotFound;
    for (NSUInteger i = 0; i < items.count; i++) {
        NSDictionary *d = items[i];
        if ([d[@"hidden"] boolValue] || ![d[@"running"] boolValue]) continue;
        NSDate *st = d[@"started"];
        if ([d[@"stopwatch"] boolValue]) {
            if (*stopwatch == NSNotFound || [st compare:items[*stopwatch][@"started"]] == NSOrderedDescending) *stopwatch = i;
        } else if (*timer == NSNotFound) *timer = i;
        else {
            NSComparisonResult c = [d[@"remaining"] compare:items[*timer][@"remaining"]];
            if (c == NSOrderedAscending || (c == NSOrderedSame && [st compare:items[*timer][@"started"]] == NSOrderedAscending)) *timer = i;
        }
    }
}
