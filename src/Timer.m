// Timer for the sidebar footer (specs/002-timer-and-lock-in): replaces Dia's left footer
// button ("Chats") with a DiaPlus timer button, a popover that parses "tea 4m" / "4pm tmrw",
// small footer pills (specs/003), and a done card that never takes focus.
#import "Common.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <objc/message.h>

static NSString *const kHostClass = @"DiaLibrary.LibraryButtonView";
static const void *kButtonKey = &kButtonKey;
static const CGFloat kPanelW = 320, kFieldH = 34, kRowH = 58, kMaxRows = 5;

#pragma mark - Look

static NSColor *dyn(CGFloat darkWhite, CGFloat darkAlpha, CGFloat lightWhite, CGFloat lightAlpha) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *a) {
        BOOL dark = [[a bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua];
        return dark ? [NSColor colorWithWhite:darkWhite alpha:darkAlpha] : [NSColor colorWithWhite:lightWhite alpha:lightAlpha];
    }];
}
static NSColor *orange(void) { return [NSColor colorWithSRGBRed:1.00 green:0.62 blue:0.04 alpha:1]; }
static NSColor *crimson(void) { return [NSColor colorWithSRGBRed:0.90 green:0.26 blue:0.36 alpha:1]; }
static NSColor *fillWeak(void) { return dyn(1, 0.07, 0, 0.05); }
static NSColor *fillStrong(void) { return dyn(1, 0.11, 0, 0.09); }
static NSColor *orangeWash(void) { return [orange() colorWithAlphaComponent:0.15]; }

static NSImage *symbol(NSString *name, CGFloat size, NSFontWeight weight) {
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:weight]];
}
static BOOL reduceMotion(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }
static void round_(CALayer *l, CGFloat r) { l.cornerRadius = r; l.cornerCurve = kCACornerCurveContinuous; }

// Dynamic colors resolve at the moment of use, so layers must be repainted in the view's own appearance.
static void paint(NSView *v, void (^body)(void)) { [v.effectiveAppearance performAsCurrentDrawingAppearance:body]; }

// Critically damped spring (damping ratio 1, response 0.3 s). Callers set the model value first
// and pass the on-screen value as `from`; Reduce Motion keeps opacity fades and drops movement.
static id presented(CALayer *l, NSString *key) { return [(l.presentationLayer ?: l) valueForKeyPath:key]; }
static void spring(CALayer *l, NSString *key, id from, id to, NSString *name) {
    BOOL fade = [key isEqualToString:@"opacity"];
    if (reduceMotion() && !fade) return;
    CABasicAnimation *plain = nil;
    CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:key];
    if (reduceMotion()) { plain = [CABasicAnimation animationWithKeyPath:key]; plain.duration = 0.2; }
    else { a.mass = 1; a.stiffness = pow(2 * M_PI / 0.3, 2); a.damping = 4 * M_PI / 0.3; a.duration = a.settlingDuration; }
    CABasicAnimation *use = plain ?: (CABasicAnimation *)a;
    use.fromValue = from;
    use.toValue = to;
    [l addAnimation:use forKey:name];
}

static void shake(NSView *v) {
    CALayer *l = v.layer;
    if (!l) return;
    if (reduceMotion()) {   // a short dip instead of movement
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
        a.fromValue = @0.5; a.toValue = @1; a.duration = 0.15;
        [l addAnimation:a forKey:@"shake"];
        return;
    }
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    a.values = @[@0, @-6, @6, @-4, @4, @-2, @0];
    a.duration = 0.32;
    [l addAnimation:a forKey:@"shake"];
}

#pragma mark - Model

typedef NS_ENUM(NSInteger, TweakTimerKind) { TweakTimerCountdown, TweakTimerClock, TweakTimerStopwatch };

@interface TweakTimerItem : NSObject
@property (nonatomic, copy) NSString *uid, *name;
@property (nonatomic) TweakTimerKind kind;
@property (nonatomic) NSTimeInterval length, remaining, swAccum;   // remaining: only while a countdown is paused
@property (nonatomic, strong) NSDate *end, *started, *swStart, *doneAt;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *laps;
@property (nonatomic) BOOL acked, chimedAgain, hidden;             // chimedAgain is not persisted; hidden: no footer pill
@property (nonatomic, readonly) BOOL done, stopwatch, paused, running;
@end

@implementation TweakTimerItem
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _uid = NSUUID.UUID.UUIDString;
    _laps = [NSMutableArray array];
    _started = NSDate.date;
    return self;
}
- (BOOL)done { return self.doneAt != nil; }
- (BOOL)stopwatch { return self.kind == TweakTimerStopwatch; }
- (BOOL)paused { return !self.done && (self.stopwatch ? self.swStart == nil : self.end == nil); }
- (BOOL)running { return !self.done && !self.paused; }
- (NSTimeInterval)remainingAt:(NSDate *)now { return self.end ? [self.end timeIntervalSinceDate:now] : self.remaining; }
- (NSTimeInterval)elapsedAt:(NSDate *)now { return self.swAccum + (self.swStart ? [now timeIntervalSinceDate:self.swStart] : 0); }

- (NSDictionary *)dict {
    NSMutableDictionary *d = [@{@"id": self.uid, @"kind": @[@"countdown", @"clock", @"stopwatch"][self.kind],
                                @"length": @(self.length), @"started": @(self.started.timeIntervalSince1970),
                                @"swAccum": @(self.swAccum), @"laps": self.laps, @"acked": @(self.acked)} mutableCopy];
    if (self.name) d[@"name"] = self.name;
    if (self.hidden) d[@"hidden"] = @YES;
    if (self.end) d[@"end"] = @(self.end.timeIntervalSince1970);
    else if (!self.stopwatch && !self.done) d[@"remaining"] = @(self.remaining);
    if (self.swStart) d[@"swStart"] = @(self.swStart.timeIntervalSince1970);
    if (self.doneAt) d[@"doneAt"] = @(self.doneAt.timeIntervalSince1970);
    return d;
}
+ (instancetype)fromDict:(NSDictionary *)d {
    if (![d isKindOfClass:NSDictionary.class] || ![d[@"id"] isKindOfClass:NSString.class]) return nil;
    TweakTimerItem *t = [TweakTimerItem new];
    t.uid = d[@"id"];
    NSUInteger k = [@[@"countdown", @"clock", @"stopwatch"] indexOfObject:d[@"kind"]];
    t.kind = k == NSNotFound ? TweakTimerCountdown : (TweakTimerKind)k;
    t.name = [d[@"name"] isKindOfClass:NSString.class] ? d[@"name"] : nil;
    t.length = [d[@"length"] doubleValue];
    t.remaining = [d[@"remaining"] doubleValue];
    t.swAccum = [d[@"swAccum"] doubleValue];
    t.started = [NSDate dateWithTimeIntervalSince1970:[d[@"started"] doubleValue]];
    if (d[@"end"]) t.end = [NSDate dateWithTimeIntervalSince1970:[d[@"end"] doubleValue]];
    if (d[@"swStart"]) t.swStart = [NSDate dateWithTimeIntervalSince1970:[d[@"swStart"] doubleValue]];
    if (d[@"doneAt"]) { t.doneAt = [NSDate dateWithTimeIntervalSince1970:[d[@"doneAt"] doubleValue]]; t.chimedAgain = YES; }
    for (id l in [d[@"laps"] isKindOfClass:NSArray.class] ? d[@"laps"] : @[]) if ([l isKindOfClass:NSNumber.class]) [t.laps addObject:l];
    t.acked = [d[@"acked"] boolValue];
    t.hidden = [d[@"hidden"] boolValue];
    return t;
}
@end

static NSMutableArray<TweakTimerItem *> *gItems;
static NSMutableDictionary<NSString *, NSMutableArray<NSNumber *> *> *gUsage;   // "<seconds>" → use dates

static NSString *storePath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/diaplus/timers.json"];
}
static void save(void) {
    NSMutableArray *rows = [NSMutableArray array];
    for (TweakTimerItem *t in gItems) [rows addObject:t.dict];
    NSData *data = [NSJSONSerialization dataWithJSONObject:@{@"timers": rows, @"usage": gUsage} options:0 error:nil];
    NSString *path = storePath();
    [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    if (data && ![data writeToFile:path atomically:YES]) NSLog(@"[daypatch] timer: couldn't write %@", path);
}
// A missing or corrupt file reads as empty.
static void load(void) {
    gItems = [NSMutableArray array];
    gUsage = [NSMutableDictionary dictionary];
    NSData *data = [NSData dataWithContentsOfFile:storePath()];
    id root = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![root isKindOfClass:NSDictionary.class]) return;
    for (id d in [root[@"timers"] isKindOfClass:NSArray.class] ? root[@"timers"] : @[]) {
        TweakTimerItem *t = [TweakTimerItem fromDict:d];
        if (t) [gItems addObject:t];
    }
    NSDictionary *usage = [root[@"usage"] isKindOfClass:NSDictionary.class] ? root[@"usage"] : @{};
    for (NSString *k in usage) if ([usage[k] isKindOfClass:NSArray.class]) gUsage[k] = [usage[k] mutableCopy];
}

#pragma mark - Formatting and actions

// 3:42, 1:41:56. Rounds up so a fresh "4 min" timer reads 4:00.
static NSString *clockText(NSTimeInterval s) {
    long n = (long)ceil(MAX(0, s));
    return n >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", n / 3600, n / 60 % 60, n % 60]
                     : [NSString stringWithFormat:@"%ld:%02ld", n / 60, n % 60];
}
static NSString *stopwatchText(NSTimeInterval s, BOOL tenths) {
    long n = (long)floor(MAX(0, s));
    NSString *base = n >= 3600 ? [NSString stringWithFormat:@"%ld:%02ld:%02ld", n / 3600, n / 60 % 60, n % 60]
                               : [NSString stringWithFormat:@"%ld:%02ld", n / 60, n % 60];
    return tenths ? [NSString stringWithFormat:@"%@.%ld", base, (long)((s - floor(s)) * 10)] : base;
}
// Footer pills are narrow: hours read "1h41".
static NSString *capsuleText(TweakTimerItem *t, NSDate *now) {
    if (t.stopwatch) return stopwatchText([t elapsedAt:now], NO);
    long n = (long)ceil(MAX(0, [t remainingAt:now]));
    return n >= 3600 ? [NSString stringWithFormat:@"%ldh%02ld", n / 3600, n / 60 % 60] : clockText(n);
}
static NSString *timeOf(NSDate *d) { return [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle]; }
// "Tea" or "5 min": exactly what the done card says.
static NSString *titleOf(TweakTimerItem *t) { return t.name.length ? t.name : TweakTimerFormatDuration(t.length); }

static NSString *captionOf(TweakTimerItem *t, NSDate *now) {
    NSMutableArray *parts = [NSMutableArray array];
    if (t.stopwatch) {
        [parts addObject:t.paused ? @"Stopwatch · paused" : @"Stopwatch"];
        if (t.laps.count) [parts addObject:[NSString stringWithFormat:@"%lu lap%@", (unsigned long)t.laps.count, t.laps.count == 1 ? @"" : @"s"]];
        return [parts componentsJoinedByString:@" · "];
    }
    if (t.name.length) [parts addObject:t.name];
    if (t.done) {
        NSTimeInterval ago = -[t.doneAt timeIntervalSinceNow];
        [parts addObject:TweakTimerFormatDuration(t.length)];
        [parts addObject:ago < 60 ? @"done just now" : [NSString stringWithFormat:@"done %@ ago", TweakTimerFormatDuration(floor(ago / 60) * 60)]];
    } else if (t.paused) {
        [parts addObject:@"Paused"];
    } else if (t.kind == TweakTimerClock) {
        [parts addObject:[@"Until " stringByAppendingString:timeOf(t.end)]];
    } else {
        [parts addObject:TweakTimerFormatDuration(t.length)];
        [parts addObject:[@"ends " stringByAppendingString:timeOf(t.end)]];
    }
    return [parts componentsJoinedByString:@" · "];
}

static void recordUsage(NSTimeInterval seconds) {
    NSString *k = [NSString stringWithFormat:@"%ld", lround(seconds)];
    NSMutableArray *a = gUsage[k] ?: (gUsage[k] = [NSMutableArray array]);
    [a addObject:@(NSDate.date.timeIntervalSince1970)];
}
// The four most-used lengths over 30 days (ties: most recent), padded with 5m 15m 25m 1h.
static NSArray<NSNumber *> *chipDurations(void) {
    NSTimeInterval cutoff = NSDate.date.timeIntervalSince1970 - 30 * 86400;
    NSMutableArray *ranked = [NSMutableArray array];
    for (NSString *k in gUsage.allKeys) {
        NSMutableArray *recent = [NSMutableArray array];
        for (NSNumber *d in gUsage[k]) if (d.doubleValue >= cutoff) [recent addObject:d];
        if (!recent.count) { [gUsage removeObjectForKey:k]; continue; }
        gUsage[k] = recent;
        [ranked addObject:@{@"s": @(k.doubleValue), @"n": @(recent.count), @"last": [recent valueForKeyPath:@"@max.self"]}];
    }
    [ranked sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSComparisonResult c = [b[@"n"] compare:a[@"n"]];
        return c ?: [b[@"last"] compare:a[@"last"]];
    }];
    NSMutableArray<NSNumber *> *out = [NSMutableArray array];
    for (NSDictionary *r in ranked) if (out.count < 4) [out addObject:r[@"s"]];
    for (NSNumber *d in @[@300, @900, @1500, @3600]) if (out.count < 4 && ![out containsObject:d]) [out addObject:d];
    return out;
}
static NSString *chipTitle(NSTimeInterval s) {
    long n = lround(s);
    if (n < 60) return [NSString stringWithFormat:@"%lds", n];
    if (n % 3600 == 0) return [NSString stringWithFormat:@"%ldh", n / 3600];
    if (n < 3600 && n % 60 == 0) return [NSString stringWithFormat:@"%ldm", n / 60];
    if (n % 60 == 0) return [NSString stringWithFormat:@"%ldh%02ld", n / 3600, n / 60 % 60];
    return clockText(n);
}

static TweakTimerItem *startItem(TweakTimerKind kind, NSString *name, NSTimeInterval length, NSDate *end) {
    TweakTimerItem *t = [TweakTimerItem new];
    t.kind = kind; t.name = name; t.length = length; t.end = end;
    if (kind == TweakTimerStopwatch) t.swStart = t.started;
    [gItems addObject:t];
    save();
    return t;
}
static TweakTimerItem *startParsed(TweakTimerParseResult *r) {
    NSDate *now = NSDate.date;
    switch (r.kind) {
        case TweakParseDuration:
            recordUsage(r.seconds);
            return startItem(TweakTimerCountdown, r.name, r.seconds, [now dateByAddingTimeInterval:r.seconds]);
        case TweakParseClock: {   // "9am" after 9 AM commits as tomorrow, as the field said
            NSDate *target = r.passed ? [NSCalendar.currentCalendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:r.target options:0] : r.target;
            return startItem(TweakTimerClock, r.name, MAX(1, [target timeIntervalSinceDate:now]), target);
        }
        case TweakParseStopwatch: return startItem(TweakTimerStopwatch, nil, 0, nil);
        default: return nil;
    }
}
static void togglePause(TweakTimerItem *t) {
    NSDate *now = NSDate.date;
    if (t.done) return;
    if (t.stopwatch) {
        if (t.swStart) { t.swAccum += [now timeIntervalSinceDate:t.swStart]; t.swStart = nil; }
        else t.swStart = now;
    } else if (t.end) { t.remaining = MAX(0, [t.end timeIntervalSinceNow]); t.end = nil; }
    else t.end = [now dateByAddingTimeInterval:t.remaining];
    save();
}
static void addMinute(TweakTimerItem *t) {
    t.end = [NSDate dateWithTimeIntervalSinceNow:60];
    t.doneAt = nil; t.acked = NO; t.chimedAgain = NO;
    save();
}
static void restart(TweakTimerItem *t) {   // same length; a clock target becomes a plain countdown
    t.kind = TweakTimerCountdown;
    t.end = [NSDate dateWithTimeIntervalSinceNow:t.length];
    t.started = NSDate.date;
    t.doneAt = nil; t.acked = NO; t.chimedAgain = NO;
    save();
}

// Panel order: running and paused first, then done.
static NSArray<TweakTimerItem *> *panelItems(void) {
    NSDate *now = NSDate.date;
    NSMutableArray *live = [NSMutableArray array], *done = [NSMutableArray array];
    for (TweakTimerItem *t in gItems) [t.done ? done : live addObject:t];
    [live sortUsingComparator:^NSComparisonResult(TweakTimerItem *x, TweakTimerItem *y) {
        if (x.stopwatch != y.stopwatch) return x.stopwatch ? NSOrderedDescending : NSOrderedAscending;
        return x.stopwatch ? [x.started compare:y.started] : [@([x remainingAt:now]) compare:@([y remainingAt:now])];
    }];
    [done sortUsingComparator:^NSComparisonResult(TweakTimerItem *x, TweakTimerItem *y) { return [y.doneAt compare:x.doneAt]; }];
    return [live arrayByAddingObjectsFromArray:done];
}
static TweakTimerItem *itemWithId(NSString *uid) {
    for (TweakTimerItem *t in gItems) if ([t.uid isEqualToString:uid]) return t;
    return nil;
}

#pragma mark - Ring

// A ring that starts at 12 o'clock and shrinks clockwise as time runs out.
@interface TweakTimerRing : NSView
@property (nonatomic, strong) NSColor *color;
@property (nonatomic) double progress;
@property (nonatomic, strong) CAShapeLayer *track, *arc;
@property (nonatomic) CGFloat lineWidth;
@end

@implementation TweakTimerRing
- (instancetype)initWithLineWidth:(CGFloat)w {
    if (!(self = [super initWithFrame:NSZeroRect])) return nil;
    self.wantsLayer = YES;
    _lineWidth = w;
    _color = orange();
    _track = [CAShapeLayer layer];
    _arc = [CAShapeLayer layer];
    for (CAShapeLayer *l in @[_track, _arc]) {
        l.fillColor = NSColor.clearColor.CGColor;
        l.lineWidth = w;
        l.lineCap = kCALineCapRound;
        [self.layer addSublayer:l];
    }
    _progress = 1;
    return self;
}
- (void)layout {
    [super layout];
    NSRect b = self.bounds;
    CGFloat r = (MIN(NSWidth(b), NSHeight(b)) - self.lineWidth) / 2;
    NSBezierPath *p = [NSBezierPath bezierPath];
    [p appendBezierPathWithArcWithCenter:NSMakePoint(NSMidX(b), NSMidY(b)) radius:r startAngle:90 endAngle:-270 clockwise:YES];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (CAShapeLayer *l in @[self.track, self.arc]) { l.frame = b; l.path = p.CGPath; }
    [CATransaction commit];
    [self updateLayer];
}
- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer {
    paint(self, ^{
        self.track.strokeColor = [NSColor.labelColor colorWithAlphaComponent:0.14].CGColor;
        self.arc.strokeColor = self.color.CGColor;
    });
}
- (void)viewDidChangeEffectiveAppearance { [self updateLayer]; }
- (void)setColor:(NSColor *)color { _color = color; [self updateLayer]; }
- (void)setProgress:(double)p {
    _progress = MIN(1, MAX(0, p));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.arc.strokeEnd = _progress;
    [CATransaction commit];
}
@end

#pragma mark - Controls

@interface TweakIconButton : NSButton
@end
@implementation TweakIconButton
- (instancetype)initWithSymbol:(NSString *)name label:(NSString *)label target:(id)t action:(SEL)a {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, 28, 28)])) return nil;
    self.bordered = NO;
    self.target = t; self.action = a;
    self.image = symbol(name, 11, NSFontWeightSemibold);
    self.imagePosition = NSImageOnly;
    self.contentTintColor = NSColor.labelColor;
    self.refusesFirstResponder = YES;   // the field keeps the keyboard
    self.wantsLayer = YES;
    round_(self.layer, 14);
    self.accessibilityLabel = label;
    self.toolTip = label;
    [self updateLayer];
    return self;
}
- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer { paint(self, ^{ self.layer.backgroundColor = fillStrong().CGColor; }); }
- (void)viewDidChangeEffectiveAppearance { [self updateLayer]; }
- (void)setSymbol:(NSString *)name { self.image = symbol(name, 11, NSFontWeightSemibold); }
@end

#pragma mark - Panel rows

@class TweakTimerPanel;

@interface TweakTimerRow : NSView
@property (nonatomic, strong) TweakTimerItem *item;
@property (nonatomic, weak) TweakTimerPanel *panel;
@property (nonatomic) BOOL selected;
@property (nonatomic) NSInteger index;
@property (nonatomic, strong) TweakTimerRing *ring;
@property (nonatomic, strong) NSImageView *glyph;
@property (nonatomic, strong) NSTextField *time, *caption;
@property (nonatomic, strong) TweakIconButton *pause, *lap, *remove, *restart, *eye;
@property (nonatomic, strong) NSButton *plus;
@property (nonatomic, copy) NSString *stateKey;
- (void)update;
@end

@interface TweakTimerPanel : NSViewController <NSTextFieldDelegate>
@property (nonatomic, weak) NSPopover *popover;
@property (nonatomic, weak) NSView *anchor;
@property (nonatomic, copy) NSString *selectedId;
@property (nonatomic, strong) NSMutableArray<TweakTimerRow *> *rows;
@property (nonatomic, readonly) BOOL wantsFastClock;
- (void)reload;
- (void)refresh;
- (void)select:(NSString *)uid;
- (void)act:(void (^)(TweakTimerItem *))body on:(TweakTimerItem *)t;
- (void)remove:(TweakTimerItem *)t;
@end

@implementation TweakTimerRow

- (instancetype)initWithItem:(TweakTimerItem *)item {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, kPanelW - 12, kRowH)])) return nil;
    self.wantsLayer = YES;
    round_(self.layer, 9);
    _ring = [[TweakTimerRing alloc] initWithLineWidth:3];
    _glyph = [NSImageView new];
    _time = [NSTextField labelWithString:@""];
    _time.font = [NSFont monospacedDigitSystemFontOfSize:20 weight:NSFontWeightMedium];
    _caption = [NSTextField labelWithString:@""];
    _caption.font = [NSFont systemFontOfSize:11];
    _caption.textColor = NSColor.secondaryLabelColor;
    _caption.lineBreakMode = NSLineBreakByTruncatingTail;
    _pause = [[TweakIconButton alloc] initWithSymbol:@"pause.fill" label:@"Pause" target:self action:@selector(togglePause)];
    _lap = [[TweakIconButton alloc] initWithSymbol:@"flag.fill" label:@"Lap" target:self action:@selector(addLap)];
    _remove = [[TweakIconButton alloc] initWithSymbol:@"xmark" label:@"Remove" target:self action:@selector(removeSelf)];
    _restart = [[TweakIconButton alloc] initWithSymbol:@"arrow.counterclockwise" label:@"Restart" target:self action:@selector(restartSelf)];
    _eye = [[TweakIconButton alloc] initWithSymbol:@"eye" label:@"Hide from footer" target:self action:@selector(toggleHidden)];
    _plus = [NSButton buttonWithTitle:@"+1" target:self action:@selector(plusOne)];
    _plus.bordered = NO;
    _plus.refusesFirstResponder = YES;
    _plus.font = [NSFont systemFontOfSize:12 weight:NSFontWeightSemibold];
    _plus.wantsLayer = YES;
    round_(_plus.layer, 14);
    _plus.accessibilityLabel = @"Add one minute";
    for (NSView *v in @[_ring, _glyph, _time, _caption, _pause, _lap, _remove, _restart, _eye, _plus]) [self addSubview:v];
    _restart.contentTintColor = NSColor.blackColor;
    self.item = item;
    return self;
}

- (BOOL)isFlipped { return YES; }

- (void)setItem:(TweakTimerItem *)item { _item = item; self.stateKey = nil; [self update]; }
- (void)setSelected:(BOOL)selected { _selected = selected; [self updateControlVisibility]; [self updateLayer]; }

- (void)updateControlVisibility {
    TweakTimerItem *t = self.item;
    BOOL show = self.selected;
    self.pause.hidden = t.done || !show;
    self.lap.hidden = !t.stopwatch || t.done || !show;
    self.remove.hidden = !(show || t.done);
    self.eye.hidden = t.done || !(show || t.hidden);
    self.restart.hidden = !t.done;
    self.plus.hidden = !t.done;
    self.needsLayout = YES;
}

- (void)update {
    TweakTimerItem *t = self.item;
    NSDate *now = NSDate.date;
    NSString *key = [NSString stringWithFormat:@"%d%d%d%d", t.done, t.paused, (int)t.kind, t.hidden];
    if (![key isEqualToString:self.stateKey]) {
        self.stateKey = key;
        BOOL gray = t.paused;
        self.ring.hidden = t.stopwatch || t.done;
        self.glyph.hidden = !(t.stopwatch || t.done);
        self.ring.color = gray ? NSColor.tertiaryLabelColor : orange();
        self.glyph.image = symbol(t.done ? @"checkmark.circle.fill" : @"stopwatch", t.done ? 26 : 22, NSFontWeightRegular);
        self.glyph.contentTintColor = gray ? NSColor.tertiaryLabelColor : orange();
        [self.eye setSymbol:t.hidden ? @"eye.slash" : @"eye"];
        self.eye.accessibilityLabel = self.eye.toolTip = t.hidden ? @"Show in footer" : @"Hide from footer";
        [self.pause setSymbol:t.paused ? @"play.fill" : @"pause.fill"];
        self.pause.accessibilityLabel = self.pause.toolTip = t.paused ? @"Resume" : @"Pause";
        [self updateControlVisibility];
        [self updateLayer];
    }
    NSString *time;
    if (t.stopwatch) time = stopwatchText([t elapsedAt:now], YES);
    else if (t.done) time = @"0:00";
    else time = clockText([t remainingAt:now]);
    self.time.stringValue = time;
    self.time.textColor = t.hidden ? NSColor.tertiaryLabelColor : t.paused ? NSColor.secondaryLabelColor : NSColor.labelColor;
    self.caption.stringValue = captionOf(t, now);
    if (!t.stopwatch && !t.done) self.ring.progress = t.length > 0 ? [t remainingAt:now] / t.length : 0;
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", time, self.caption.stringValue];
}

- (void)layout {
    [super layout];
    CGFloat w = NSWidth(self.bounds);
    self.ring.frame = NSMakeRect(12, 12, 34, 34);
    self.glyph.frame = NSMakeRect(12, 12, 34, 34);
    // Controls pack from the right.
    CGFloat x = w - 12;
    for (NSView *v in @[self.remove, self.restart, self.plus, self.eye, self.pause, self.lap]) {
        if (v.hidden) continue;
        CGFloat bw = v == self.plus ? 44 : 28;
        x -= bw;
        v.frame = NSMakeRect(x, (kRowH - 28) / 2, bw, 28);
        x -= 6;
    }
    self.time.frame = NSMakeRect(56, 8, MAX(40, x - 56), 24);
    self.caption.frame = NSMakeRect(56, 33, w - 56 - 12, 15);
}

- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer {
    paint(self, ^{
        self.layer.backgroundColor = (self.item.done ? orangeWash() : self.selected ? fillWeak() : NSColor.clearColor).CGColor;
        self.plus.layer.backgroundColor = fillStrong().CGColor;
        self.restart.layer.backgroundColor = orange().CGColor;
    });
    self.plus.contentTintColor = NSColor.labelColor;
}
- (void)viewDidChangeEffectiveAppearance { [self updateLayer]; }

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { [self.panel select:self.item.uid]; }
- (void)mouseDown:(NSEvent *)e { [self.panel select:self.item.uid]; }

- (void)togglePause { [self.panel act:^(TweakTimerItem *t) { togglePause(t); } on:self.item]; }
- (void)addLap {
    [self.panel act:^(TweakTimerItem *t) { [t.laps addObject:@([t elapsedAt:NSDate.date])]; save(); } on:self.item];
}
- (void)plusOne { [self.panel act:^(TweakTimerItem *t) { addMinute(t); } on:self.item]; }
- (void)restartSelf { [self.panel act:^(TweakTimerItem *t) { restart(t); } on:self.item]; }
- (void)toggleHidden { [self.panel act:^(TweakTimerItem *t) { t.hidden = !t.hidden; save(); } on:self.item]; }
- (void)removeSelf { [self.panel remove:self.item]; }

- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityGroupRole; }
@end

#pragma mark - Done card

@class TweakTimerButton;

@interface TweakDoneCard : NSView
@property (nonatomic, copy) NSString *itemId;
@property (nonatomic, weak) TweakTimerButton *button;
@property (nonatomic, strong) NSTextField *title, *subtitle;
@property (nonatomic, strong) NSImageView *check;
@property (nonatomic, strong) TweakIconButton *restart, *dismiss;
@property (nonatomic, strong) NSVisualEffectView *backdrop;
- (void)configure:(TweakTimerItem *)t;
@end

#pragma mark - Panel

@interface TweakTimerFlipView : NSView
@end
@implementation TweakTimerFlipView
- (BOOL)isFlipped { return YES; }
@end

@interface TweakTimerPanel ()
@property (nonatomic, strong) NSView *fieldBox;
@property (nonatomic, strong) NSImageView *plusGlyph;
@property (nonatomic, strong) NSTextField *field, *reading;
@property (nonatomic, strong) NSMutableArray<NSButton *> *chips;
@property (nonatomic, strong) NSScrollView *scroll;
@property (nonatomic, strong) NSView *list;
@property (nonatomic, copy) NSArray<NSNumber *> *chipSeconds;
@end

static void refreshAll(void);

@implementation TweakTimerPanel

- (void)loadView {
    TweakTimerFlipView *root = [[TweakTimerFlipView alloc] initWithFrame:NSMakeRect(0, 0, kPanelW, 200)];
    self.view = root;
    self.rows = [NSMutableArray array];
    self.chips = [NSMutableArray array];

    _fieldBox = [NSView new];
    _fieldBox.wantsLayer = YES;
    round_(_fieldBox.layer, 9);
    [root addSubview:_fieldBox];
    _plusGlyph = [NSImageView imageViewWithImage:symbol(@"plus", 12, NSFontWeightMedium)];
    _plusGlyph.contentTintColor = NSColor.tertiaryLabelColor;
    [_fieldBox addSubview:_plusGlyph];
    _field = [NSTextField new];
    _field.bordered = NO;
    _field.drawsBackground = NO;
    _field.focusRingType = NSFocusRingTypeNone;
    _field.font = [NSFont systemFontOfSize:15];
    _field.placeholderAttributedString = [[NSAttributedString alloc] initWithString:@"25m, 1:30, 4pm tmrw" attributes:@{
        NSFontAttributeName: _field.font, NSForegroundColorAttributeName: NSColor.tertiaryLabelColor}];
    _field.delegate = self;
    _field.accessibilityLabel = @"New timer";
    [_fieldBox addSubview:_field];
    _reading = [NSTextField labelWithString:@""];
    _reading.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    _reading.alignment = NSTextAlignmentRight;
    _reading.lineBreakMode = NSLineBreakByTruncatingTail;
    [_fieldBox addSubview:_reading];

    _list = [TweakTimerFlipView new];
    _scroll = [NSScrollView new];
    _scroll.drawsBackground = NO;
    _scroll.hasVerticalScroller = YES;
    _scroll.autohidesScrollers = YES;
    _scroll.documentView = _list;
    [root addSubview:_scroll];

    [self paintField];
}

- (void)paintField { paint(self.fieldBox, ^{ self.fieldBox.layer.backgroundColor = fillWeak().CGColor; }); }
- (void)viewDidLayout { [super viewDidLayout]; [self paintField]; }

#pragma mark Field

- (void)controlTextDidChange:(NSNotification *)n {
    NSString *text = self.field.stringValue;
    if ([text isEqualToString:@" "] && self.selectedId) {   // space on an empty field pauses the selected row
        self.field.stringValue = @"";
        TweakTimerItem *t = itemWithId(self.selectedId);
        if (t) [self act:^(TweakTimerItem *i) { togglePause(i); } on:t];
        return;
    }
    if (text.length) self.selectedId = nil;
    [self updateReading];
}

- (void)updateReading {
    TweakTimerParseResult *r = TweakTimerParse(self.field.stringValue, NSDate.date, NSCalendar.currentCalendar);
    NSString *text = r.kind == TweakParseInvalid ? (r.error ?: @"") : r.reading;
    self.reading.stringValue = text;
    self.reading.textColor = r.kind == TweakParseInvalid ? NSColor.secondaryLabelColor : r.passed ? NSColor.secondaryLabelColor : orange();
    [self layoutField];
}

- (BOOL)control:(NSControl *)c textView:(NSTextView *)tv doCommandBySelector:(SEL)sel {
    NSArray<TweakTimerItem *> *items = panelItems();
    NSInteger idx = -1;
    for (NSUInteger i = 0; i < items.count; i++) if ([items[i].uid isEqualToString:self.selectedId]) idx = (NSInteger)i;
    if (sel == @selector(moveDown:) && items.count) { [self select:items[MIN((NSInteger)items.count - 1, idx + 1)].uid]; return YES; }
    if (sel == @selector(moveUp:) && items.count) {
        if (idx <= 0) [self select:nil]; else [self select:items[idx - 1].uid];
        return YES;
    }
    if (sel == @selector(insertNewline:)) { [self commit]; return YES; }
    if (sel == @selector(cancelOperation:)) { [self.popover close]; return YES; }
    if ((sel == @selector(deleteBackward:) || sel == @selector(deleteForward:)) && !self.field.stringValue.length && idx >= 0) {
        [self remove:items[idx]];
        return YES;
    }
    return NO;
}

- (void)commit {
    TweakTimerParseResult *r = TweakTimerParse(self.field.stringValue, NSDate.date, NSCalendar.currentCalendar);
    if (r.kind == TweakParseInvalid) { shake(self.fieldBox); return; }
    [self startParsed:r];
}

- (void)startParsed:(TweakTimerParseResult *)r {
    TweakTimerItem *t = startParsed(r);
    if (!t) return;
    self.field.stringValue = @"";
    self.selectedId = nil;
    [self updateReading];
    [self reload];
    refreshAll();
}

- (void)chipTapped:(NSButton *)b {
    TweakTimerParseResult *r = [TweakTimerParseResult new];
    if (b.tag < 0) r.kind = TweakParseStopwatch;
    else { r.kind = TweakParseDuration; r.seconds = self.chipSeconds[b.tag].doubleValue; }
    [self startParsed:r];
}

#pragma mark Rows

- (void)act:(void (^)(TweakTimerItem *))body on:(TweakTimerItem *)t {
    body(t);
    [self reload];
    refreshAll();
}
- (void)remove:(TweakTimerItem *)t {
    [gItems removeObject:t];
    save();
    [self reload];
    refreshAll();
}

- (void)select:(NSString *)uid {
    self.selectedId = uid;
    for (TweakTimerRow *r in self.rows) r.selected = [r.item.uid isEqualToString:uid];
    for (TweakTimerRow *r in self.rows) if (r.selected) [r scrollRectToVisible:r.bounds];
}

- (BOOL)wantsFastClock {
    for (TweakTimerItem *t in gItems) if (t.stopwatch && t.running) return YES;
    return NO;
}

- (NSButton *)chipWithTitle:(NSString *)title image:(NSImage *)image tag:(NSInteger)tag {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:@selector(chipTapped:)];
    b.bordered = NO;
    b.tag = tag;
    b.refusesFirstResponder = YES;
    b.wantsLayer = YES;
    round_(b.layer, 14);
    paint(b, ^{ b.layer.backgroundColor = fillStrong().CGColor; });
    if (image) { b.image = image; b.imagePosition = NSImageOnly; b.contentTintColor = NSColor.secondaryLabelColor; b.accessibilityLabel = @"Stopwatch"; }
    else b.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:13 weight:NSFontWeightMedium], NSForegroundColorAttributeName: NSColor.labelColor}];
    return b;
}

- (void)reload {
    [self view];
    for (NSButton *b in self.chips) [b removeFromSuperview];
    [self.chips removeAllObjects];
    self.chipSeconds = chipDurations();
    for (NSUInteger i = 0; i < self.chipSeconds.count; i++) {
        NSButton *b = [self chipWithTitle:chipTitle(self.chipSeconds[i].doubleValue) image:nil tag:(NSInteger)i];
        b.accessibilityLabel = TweakTimerFormatDuration(self.chipSeconds[i].doubleValue);
        [self.view addSubview:b];
        [self.chips addObject:b];
    }
    NSButton *sw = [self chipWithTitle:@"" image:symbol(@"stopwatch", 12, NSFontWeightMedium) tag:-1];
    [self.view addSubview:sw];
    [self.chips addObject:sw];

    NSArray<TweakTimerItem *> *items = panelItems();
    NSMutableDictionary *old = [NSMutableDictionary dictionary];
    for (TweakTimerRow *r in self.rows) old[r.item.uid] = r;
    NSMutableArray *rows = [NSMutableArray array];
    BOOL animateIn = self.rows.count > 0;
    for (NSUInteger i = 0; i < items.count; i++) {
        TweakTimerRow *r = old[items[i].uid];
        if (r) { [old removeObjectForKey:items[i].uid]; r.item = items[i]; }
        else {
            r = [[TweakTimerRow alloc] initWithItem:items[i]];
            r.panel = self;
            [self.list addSubview:r];
            if (animateIn) {   // new rows cross-fade in; nothing slides
                r.alphaValue = 0;
                [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.15; r.animator.alphaValue = 1; }];
            }
        }
        r.index = (NSInteger)i;
        [rows addObject:r];
    }
    for (TweakTimerRow *r in old.allValues) [r removeFromSuperview];
    self.rows = rows;
    if (self.selectedId && !itemWithId(self.selectedId)) self.selectedId = nil;
    for (TweakTimerRow *r in rows) r.selected = [r.item.uid isEqualToString:self.selectedId];
    [self layoutPanel];
    [self refresh];
}

// Every tick: labels only.
- (void)refresh { for (TweakTimerRow *r in self.rows) [r update]; }

- (void)layoutField {
    CGFloat w = kPanelW - 24;
    [self.reading sizeToFit];
    CGFloat rw = MIN(NSWidth(self.reading.frame), w * 0.55);
    self.plusGlyph.frame = NSMakeRect(10, (kFieldH - 16) / 2, 16, 16);
    self.reading.frame = NSMakeRect(w - 12 - rw, (kFieldH - 17) / 2, rw, 17);
    self.field.frame = NSMakeRect(34, (kFieldH - 20) / 2, MAX(60, w - 34 - rw - 20), 20);
}

- (void)layoutPanel {
    NSUInteger n = self.rows.count;
    CGFloat listH = n ? MIN(n, (NSUInteger)kMaxRows) * kRowH + 8 : 0;
    CGFloat top = 12 + kFieldH + 10 + 28 + 10;
    CGFloat h = top + listH;
    self.fieldBox.frame = NSMakeRect(12, 12, kPanelW - 24, kFieldH);
    [self layoutField];
    CGFloat x = 12;
    for (NSButton *b in self.chips) {
        CGFloat bw = b.tag < 0 ? 36 : ceil([b.attributedTitle size].width) + 26;
        b.frame = NSMakeRect(x, 12 + kFieldH + 10, bw, 28);
        x += bw + 8;
    }
    self.scroll.frame = NSMakeRect(0, top, kPanelW, listH);
    self.list.frame = NSMakeRect(0, 0, kPanelW, n ? n * kRowH + 8 : 0);
    for (TweakTimerRow *r in self.rows) r.frame = NSMakeRect(6, 4 + r.index * kRowH, kPanelW - 12, kRowH);
    self.preferredContentSize = NSMakeSize(kPanelW, h);
    if (self.popover.isShown) self.popover.contentSize = self.preferredContentSize;
}
@end

#pragma mark - Button

static NSHashTable<TweakTimerButton *> *gButtons;

// A footer pill: 12 pt tall, digits only. Clicks fall through to the button.
@interface TweakPill : NSView
@property (nonatomic, strong) NSTextField *label;
@property (nonatomic) BOOL shown;
@end
@implementation TweakPill
- (instancetype)init {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, 30, 12)])) return nil;
    self.wantsLayer = YES;
    round_(self.layer, 4);
    self.alphaValue = 0;
    self.hidden = YES;
    _label = [NSTextField labelWithString:@""];
    _label.font = [NSFont monospacedDigitSystemFontOfSize:10 weight:NSFontWeightMedium];
    _label.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self addSubview:_label];
    return self;
}
- (NSView *)hitTest:(NSPoint)p { return nil; }
- (void)layout {
    [super layout];
    CGFloat h = NSHeight(self.label.frame);
    self.label.frame = NSMakeRect(5, round((NSHeight(self.bounds) - h) / 2), MAX(0, NSWidth(self.bounds) - 10), h);
}
@end

// Scale about the layer's center whatever its anchorPoint is.
static CATransform3D scaleAbout(CALayer *l, CGFloat s) {
    CGFloat dx = NSWidth(l.bounds) * (0.5 - l.anchorPoint.x), dy = NSHeight(l.bounds) * (0.5 - l.anchorPoint.y);
    return CATransform3DConcat(CATransform3DConcat(CATransform3DMakeTranslation(-dx, -dy, 0), CATransform3DMakeScale(s, s, 1)), CATransform3DMakeTranslation(dx, dy, 0));
}
static NSValue *xform(CATransform3D t) { return [NSValue valueWithCATransform3D:t]; }

@interface TweakTimerButton : NSView <NSPopoverDelegate>
@property (nonatomic, weak) NSView *host;
@property (nonatomic, strong) NSImageView *glyph;
@property (nonatomic, strong) CALayer *fill;
@property (nonatomic, strong) NSArray<TweakPill *> *pills;   // timer (top), stopwatch (below)
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) TweakTimerPanel *panel;
@property (nonatomic, strong) TweakDoneCard *card;
@property (nonatomic) BOOL hovering, pressed, glyphShown;
@property (nonatomic) CGFloat pillW;   // 0 while there are no pills
- (void)placeOverHost;
- (void)tick;
- (void)refreshState;
- (void)openPanelSelecting:(NSString *)uid;
- (void)togglePanel;
@end

@implementation TweakTimerButton

- (instancetype)init {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, 28, 28)])) return nil;
    self.wantsLayer = YES;
    _fill = [CALayer layer];
    round_(_fill, 7);
    [self.layer addSublayer:_fill];
    _pills = @[[TweakPill new], [TweakPill new]];
    for (TweakPill *p in _pills) [self addSubview:p];
    _glyph = [NSImageView imageViewWithImage:symbol(@"timer", 13, NSFontWeightMedium)];
    _glyphShown = YES;
    [self addSubview:_glyph];
    [self applyColors];
    return self;
}

- (NSSize)desiredSize { return NSMakeSize(self.pillW ?: 28, 28); }

// The host view is only 16 pt wide and AppKit won't deliver clicks outside a parent's bounds,
// so we live in the footer (host.superview): pills left-aligned at the host's minX (clear of the
// spaces bar), the bare glyph centered on the host.
- (void)placeOverHost {
    NSView *host = self.host;
    if (!host || !host.superview) return;
    NSSize s = [self desiredSize];
    // Pills start where the glyph tile starts, so the left edge never jumps.
    CGFloat x = self.pillW ? NSMidX(host.frame) - 14 : NSMidX(host.frame) - s.width / 2;
    NSRect f = NSMakeRect(round(x), round(NSMidY(host.frame) - s.height / 2), s.width, s.height);
    if (!NSEqualRects(self.frame, f)) self.frame = f;
}

- (void)layout {
    [super layout];
    NSRect b = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.fill.frame = b;
    [CATransaction commit];
    NSSize g = self.glyph.image.size;
    self.glyph.frame = NSMakeRect(round(NSMidX(b) - g.width / 2), round(NSMidY(b) - g.height / 2), g.width, g.height);
}

- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer { [self applyColors]; }
- (void)viewDidChangeEffectiveAppearance { [self applyColors]; }
- (void)applyColors {
    paint(self, ^{
        self.fill.backgroundColor = (self.glyphShown ? (self.pressed ? [NSColor.labelColor colorWithAlphaComponent:0.14] : self.hovering ? fillStrong() : NSColor.clearColor)
                                                     : NSColor.clearColor).CGColor;
        NSColor *pill = self.pressed ? [NSColor.labelColor colorWithAlphaComponent:0.14] : self.hovering ? dyn(1, 0.12, 0, 0.08) : dyn(1, 0.08, 0, 0.055);
        for (TweakPill *p in self.pills) {
            p.layer.backgroundColor = pill.CGColor;
            p.label.textColor = self.hovering ? NSColor.labelColor : NSColor.secondaryLabelColor;
        }
    });
    self.glyph.contentTintColor = self.hovering ? NSColor.labelColor : NSColor.secondaryLabelColor;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { self.hovering = YES; [self applyColors]; }
- (void)mouseExited:(NSEvent *)e { self.hovering = NO; [self applyColors]; }
// Press feedback on mouse-down: 0.96 for 0.1 s, then back.
- (void)pressTo:(CGFloat)s duration:(CFTimeInterval)d {
    self.pressed = s < 1;
    [self applyColors];
    if (reduceMotion()) return;
    [CATransaction begin];
    [CATransaction setAnimationDuration:d];
    self.fill.transform = CATransform3DMakeScale(s, s, 1);
    [CATransaction commit];
    for (TweakPill *p in self.pills) {
        CALayer *l = p.layer;
        CATransform3D to = scaleAbout(l, s);
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform"];
        a.fromValue = presented(l, @"transform");
        a.toValue = xform(to);
        a.duration = d;
        l.transform = to;
        [l addAnimation:a forKey:@"press"];
    }
}
- (void)mouseDown:(NSEvent *)e { [self pressTo:0.96 duration:0.1]; }
- (void)mouseUp:(NSEvent *)e {
    [self pressTo:1 duration:0.15];
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) [self togglePanel];
}
- (BOOL)mouseDownCanMoveWindow { return NO; }

#pragma mark State

// Shows, hides or moves one pill. Returns its width, or 0 when it isn't wanted.
- (CGFloat)setPill:(TweakPill *)p text:(NSString *)text y:(CGFloat)y {
    CALayer *l = p.layer;
    if (!text) {
        if (p.shown) {   // the entry in reverse
            p.shown = NO;
            p.alphaValue = 0;
            spring(l, @"opacity", presented(l, @"opacity"), @0, @"show");
            spring(l, @"transform", presented(l, @"transform"), xform(scaleAbout(l, 0.9)), @"scale");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ if (!p.shown) p.hidden = YES; });
        }
        return 0;
    }
    p.label.stringValue = text;
    [p.label sizeToFit];
    CGFloat w = MIN(44, ceil(NSWidth(p.label.frame)) + 10);
    id fromB = presented(l, @"bounds"), fromP = presented(l, @"position");
    NSRect old = p.frame, nf = NSMakeRect(0, y, w, 12);
    if (!NSEqualRects(old, nf)) p.frame = nf;
    if (!p.shown) {
        p.shown = YES;
        p.hidden = NO;
        p.alphaValue = 1;
        [p layoutSubtreeIfNeeded];
        spring(l, @"opacity", @0, @1, @"show");
        spring(l, @"transform", xform(scaleAbout(l, 0.9)), xform(CATransform3DIdentity), @"scale");
    } else if (!NSEqualRects(old, nf)) {
        spring(l, @"bounds", fromB, [NSValue valueWithRect:l.bounds], @"move");
        spring(l, @"position", fromP, [NSValue valueWithPoint:l.position], @"move");
    }
    return w;
}

- (void)refreshState {
    NSDate *now = NSDate.date;
    NSMutableArray *descs = [NSMutableArray array];
    for (TweakTimerItem *t in gItems)
        [descs addObject:@{@"stopwatch": @(t.stopwatch), @"hidden": @(t.hidden), @"running": @(t.running),
                           @"remaining": @(t.running && !t.stopwatch ? [t remainingAt:now] : 0), @"started": t.started}];
    NSUInteger pick[2];
    TweakTimerFooterPick(descs, &pick[0], &pick[1]);
    int n = (pick[0] != NSNotFound) + (pick[1] != NSNotFound);
    CGFloat w = 0;
    NSMutableArray *say = [NSMutableArray array];
    for (int i = 0; i < 2; i++) {
        TweakTimerItem *t = pick[i] == NSNotFound ? nil : gItems[pick[i]];
        w = MAX(w, [self setPill:self.pills[i] text:t ? capsuleText(t, now) : nil y:n == 2 ? (i == 0 ? 15 : 1) : 8]);
        if (t) [say addObject:t.stopwatch ? [@"stopwatch " stringByAppendingString:TweakTimerFormatDuration(MAX(1, [t elapsedAt:now]))]
                                          : [TweakTimerFormatDuration(MAX(1, [t remainingAt:now])) stringByAppendingString:@" left"]];
    }
    self.pillW = w;
    BOOL glyph = n == 0;
    if (glyph != self.glyphShown) {   // the glyph and the pills cross-fade
        self.glyphShown = glyph;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) {
            c.duration = reduceMotion() ? 0.2 : 0.25;
            self.glyph.animator.alphaValue = glyph ? 1 : 0;
        }];
        [self applyColors];
    }
    [self placeOverHost];
    self.needsLayout = YES;
    self.accessibilityValue = say.count ? [say componentsJoinedByString:@", "] : nil;
}

#pragma mark Overlay (done card)

static NSView *sidebarRootFor(NSView *footer) {
    for (NSView *v = footer.superview; v; v = v.superview)
        if ([NSStringFromClass(v.class) isEqualToString:@"TabSidebar.SidebarContainerRootView"]) return v;
    return nil;
}

// Frame in the sidebar root for something `height` tall that sits directly above the footer
// (or above `above`), whichever way the root's y axis points.
static NSRect aboveFooter(NSView *root, NSView *footer, CGFloat height, CGFloat gap, CGFloat inset) {
    NSRect f = [root convertRect:footer.bounds fromView:footer];
    CGFloat y = root.isFlipped ? NSMinY(f) - gap - height : NSMaxY(f) + gap;
    return NSMakeRect(inset, y, NSWidth(root.bounds) - 2 * inset, height);
}

- (void)layoutOverlays {
    NSView *footer = self.superview;
    NSView *root = footer ? sidebarRootFor(footer) : nil;
    if (!root || !self.window) return;
    [self layoutCardInRoot:root footer:footer];
}

- (TweakTimerItem *)pendingDone {
    for (TweakTimerItem *t in gItems) if (t.done && !t.acked) return t;
    return nil;
}

- (void)layoutCardInRoot:(NSView *)root footer:(NSView *)footer {
    TweakTimerItem *t = NSApp.isActive ? [self pendingDone] : nil;   // a card waits until Dia is in front
    if (self.card && (!t || ![self.card.itemId isEqualToString:t.uid])) {
        // The item was acted on elsewhere, or a different one is next.
        TweakDoneCard *old = self.card;
        self.card = nil;
        [self retire:old animated:YES];
    }
    if (!self.card && t) {
        TweakDoneCard *c = [TweakDoneCard new];
        c.button = self;
        [c configure:t];
        self.card = c;
        [root addSubview:c positioned:NSWindowAbove relativeTo:nil];
        c.frame = aboveFooter(root, footer, 52, 6, 8);
        [c layoutSubtreeIfNeeded];
        c.alphaValue = 1;
        spring(c.layer, @"opacity", @0, @1, @"in");
        spring(c.layer, @"transform.translation.y", root.isFlipped ? @8 : @-8, @0, @"in");   // rises 8 pt from the button
        NSAccessibilityPostNotificationWithUserInfo(c, NSAccessibilityAnnouncementRequestedNotification,
            @{NSAccessibilityAnnouncementKey: titleOf(t), NSAccessibilityPriorityKey: @(NSAccessibilityPriorityHigh)});
    } else if (self.card) {
        NSRect f = aboveFooter(root, footer, 52, 6, 8);
        if (!NSEqualRects(self.card.frame, f)) self.card.frame = f;
        [self.card configure:t];
    }
}

// The card goes back the way it came.
- (void)retire:(TweakDoneCard *)c animated:(BOOL)animated {
    if (animated && c.superview) {
        BOOL flipped = c.superview.isFlipped;
        id from = presented(c.layer, @"opacity");
        c.alphaValue = 0;
        spring(c.layer, @"opacity", from, @0, @"out");
        spring(c.layer, @"transform.translation.y", @0, flipped ? @8 : @-8, @"out");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [c removeFromSuperview]; });
    } else [c removeFromSuperview];
}

// Acting on the card (↻, ✕) acknowledges it, which also cancels the second chime.
- (void)cardAction:(BOOL)restartIt {
    TweakTimerItem *t = itemWithId(self.card.itemId);
    if (t) { if (restartIt) restart(t); else t.acked = YES; save(); }
    refreshAll();
}

#pragma mark Panel

- (void)togglePanel {
    if (self.popover.isShown) { [self.popover close]; return; }
    [self openPanelSelecting:nil];
}

- (void)openPanelSelecting:(NSString *)uid {
    if (!self.window) return;
    if (!self.popover.isShown) {
        self.panel = [TweakTimerPanel new];
        self.panel.anchor = self;
        self.popover = [NSPopover new];
        self.popover.behavior = NSPopoverBehaviorTransient;
        self.popover.animates = !reduceMotion();
        self.popover.delegate = self;
        self.popover.contentViewController = self.panel;
        self.panel.popover = self.popover;
        [self.panel reload];
        // Open toward the window's middle; AppKit flips it if there's no room.
        NSRect inWin = [self convertRect:self.bounds toView:nil];
        NSRectEdge edge = NSMidY(inWin) < NSHeight(self.window.contentView.bounds) / 2 ? NSRectEdgeMaxY : NSRectEdgeMinY;
        @try { [self.popover setValue:@YES forKey:@"shouldHideAnchor"]; } @catch (__unused NSException *e) {}
        [self.popover showRelativeToRect:self.bounds ofView:self preferredEdge:edge];
        [self.panel.view.window makeFirstResponder:self.panel.field];
    }
    if (uid) [self.panel select:uid];
    refreshAll();
}

- (void)popoverDidClose:(NSNotification *)n {
    // Done rows have been seen; they leave with the panel.
    NSMutableArray *gone = [NSMutableArray array];
    for (TweakTimerItem *t in gItems) if (t.done && t.acked) [gone addObject:t];
    [gItems removeObjectsInArray:gone];
    save();
    self.popover = nil;
    self.panel = nil;
    refreshAll();
}

#pragma mark Tick

- (void)tick {
    if (!self.window) return;
    [self refreshState];
    [self layoutOverlays];
    if (self.popover.isShown) [self.panel refresh];
}

- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }
- (NSString *)accessibilityLabel { return @"Timer"; }
- (BOOL)accessibilityPerformPress { [self togglePanel]; return YES; }
@end

#pragma mark - Done card implementation

@implementation TweakDoneCard
- (instancetype)init {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, 180, 52)])) return nil;
    self.wantsLayer = YES;
    round_(self.layer, 12);
    self.layer.masksToBounds = YES;
    self.layer.borderWidth = 0.5;
    _backdrop = [NSVisualEffectView new];
    _backdrop.material = NSVisualEffectMaterialPopover;
    _backdrop.blendingMode = NSVisualEffectBlendingModeWithinWindow;
    _backdrop.state = NSVisualEffectStateActive;
    [self addSubview:_backdrop];
    _check = [NSImageView imageViewWithImage:symbol(@"checkmark.circle.fill", 22, NSFontWeightRegular)];
    _check.contentTintColor = orange();
    _title = [NSTextField labelWithString:@""];
    _title.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    _title.lineBreakMode = NSLineBreakByTruncatingTail;
    _subtitle = [NSTextField labelWithString:@""];
    _subtitle.font = [NSFont systemFontOfSize:11];
    _subtitle.textColor = NSColor.secondaryLabelColor;
    _restart = [[TweakIconButton alloc] initWithSymbol:@"arrow.counterclockwise" label:@"Restart" target:self action:@selector(restartTapped)];
    _dismiss = [[TweakIconButton alloc] initWithSymbol:@"xmark" label:@"Dismiss" target:self action:@selector(dismissTapped)];
    for (NSView *v in @[_check, _title, _subtitle, _restart, _dismiss]) [self addSubview:v];
    return self;
}
- (BOOL)isFlipped { return YES; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (BOOL)acceptsFirstResponder { return NO; }   // a done card must never take the keyboard

- (void)configure:(TweakTimerItem *)t {
    self.itemId = t.uid;
    self.title.stringValue = titleOf(t);
    self.subtitle.stringValue = [@"Started " stringByAppendingString:timeOf(t.started)];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", self.title.stringValue, self.subtitle.stringValue];
}
- (void)layout {
    [super layout];
    CGFloat w = NSWidth(self.bounds);
    self.backdrop.frame = self.bounds;
    self.check.frame = NSMakeRect(12, 15, 22, 22);
    self.dismiss.frame = NSMakeRect(w - 10 - 28, 12, 28, 28);
    self.restart.frame = NSMakeRect(w - 10 - 28 - 6 - 28, 12, 28, 28);
    CGFloat tw = NSMinX(self.restart.frame) - 8 - 42;
    self.title.frame = NSMakeRect(42, 10, tw, 18);
    self.subtitle.frame = NSMakeRect(42, 28, tw, 15);
    paint(self, ^{ self.layer.borderColor = [NSColor.labelColor colorWithAlphaComponent:0.12].CGColor; });
}
- (void)viewDidChangeEffectiveAppearance { [self layout]; }
- (void)restartTapped { [self.button cardAction:YES]; }
- (void)dismissTapped { [self.button cardAction:NO]; }
@end

#pragma mark - Clock and alerts

static NSTimer *gClock;
static BOOL gFast;

static void adopt(NSView *host);
static TweakTimerButton *buttonInWindow(NSWindow *w) {
    for (TweakTimerButton *b in gButtons)
        if (b.window == w && !b.isHiddenOrHasHiddenAncestor) return b;
    return nil;
}
static TweakTimerButton *frontButton(void) {
    return buttonInWindow(NSApp.keyWindow) ?: buttonInWindow(NSApp.mainWindow) ?: gButtons.allObjects.firstObject;
}

static void playChime(void) { NSSound *s = [NSSound soundNamed:@"Glass"]; [s stop]; [s play]; }

// UserNotifications isn't linked into the dylib; Dia already loads it, so reach it at runtime.
static void postNotification(NSString *title, NSString *body) {
    Class centerClass = NSClassFromString(@"UNUserNotificationCenter");
    Class contentClass = NSClassFromString(@"UNMutableNotificationContent");
    Class requestClass = NSClassFromString(@"UNNotificationRequest");
    if (!centerClass || !contentClass || !requestClass) return;
    id center = ((id (*)(Class, SEL))objc_msgSend)(centerClass, NSSelectorFromString(@"currentNotificationCenter"));
    if (!center) return;
    void (^post)(BOOL, NSError *) = ^(BOOL granted, NSError *error) {
        if (!granted) return;   // denied: the chime is all there is
        id content = [contentClass new];
        [content setValue:title forKey:@"title"];
        [content setValue:body forKey:@"body"];
        id request = ((id (*)(Class, SEL, NSString *, id, id))objc_msgSend)(requestClass, NSSelectorFromString(@"requestWithIdentifier:content:trigger:"),
                                                                           NSUUID.UUID.UUIDString, content, nil);
        ((void (*)(id, SEL, id, id))objc_msgSend)(center, NSSelectorFromString(@"addNotificationRequest:withCompletionHandler:"), request, nil);
    };
    // Alert option (1 << 2). Asks once; later calls return the stored answer.
    ((void (*)(id, SEL, NSUInteger, id))objc_msgSend)(center, NSSelectorFromString(@"requestAuthorizationWithOptions:completionHandler:"), 4, post);
}

static void fire(TweakTimerItem *t) {
    NSDate *now = NSDate.date;
    NSDate *due = t.end ?: now;
    t.doneAt = due;
    t.end = nil;
    if ([now timeIntervalSinceDate:due] >= 60) t.chimedAgain = YES;   // slept through it: one chime is plenty
    save();
    playChime();
    if (!NSApp.isActive) postNotification(titleOf(t), [@"Started " stringByAppendingString:timeOf(t.started)]);
}

static void tickAll(void) {
    NSDate *now = NSDate.date;
    for (TweakTimerItem *t in [gItems copy]) {
        if (t.running && !t.stopwatch && [t.end compare:now] != NSOrderedDescending) fire(t);
        else if (t.done && !t.acked && !t.chimedAgain && [now timeIntervalSinceDate:t.doneAt] >= 60) { t.chimedAgain = YES; playChime(); }
    }
    for (TweakTimerButton *b in gButtons.allObjects) {
        if (b.host) adopt(b.host);   // Dia may re-show its own contents or move views above ours
        [b tick];
    }
    BOOL fast = NO;
    for (TweakTimerButton *b in gButtons) if (b.popover.isShown && b.panel.wantsFastClock) fast = YES;
    if (fast != gFast) {
        gFast = fast;
        [gClock invalidate];
        gClock = [NSTimer scheduledTimerWithTimeInterval:fast ? 0.1 : 1 repeats:YES block:^(NSTimer *t) { tickAll(); }];
        gClock.tolerance = fast ? 0.02 : 0.2;
    }
}

static void refreshAll(void) { for (TweakTimerButton *b in gButtons.allObjects) [b tick]; }

#pragma mark - Dia hooks

BOOL TweakTimerAvailable(void) { return NSClassFromString(kHostClass) != nil; }

// Dia's view stays (it owns the frame and show/hide logic); its contents are hidden and our
// button sits on top, in the footer, because the host is too narrow to receive clicks.
static void adopt(NSView *host) {
    NSView *footer = host.superview;
    if (!footer) return;
    TweakTimerButton *b = objc_getAssociatedObject(host, kButtonKey);
    if (!b) {
        b = [TweakTimerButton new];
        b.host = host;
        objc_setAssociatedObject(host, kButtonKey, b, OBJC_ASSOCIATION_RETAIN);
        [gButtons addObject:b];
    }
    host.clipsToBounds = NO;
    footer.clipsToBounds = NO;
    if (b.superview != footer) [footer addSubview:b positioned:NSWindowAbove relativeTo:nil];
    else {
        // Stay on top, but only of Dia's views: DiaPlus' own sibling buttons coexist.
        NSArray *subs = footer.subviews;
        for (NSUInteger i = [subs indexOfObject:b] + 1; i < subs.count; i++)
            if (![NSStringFromClass([subs[i] class]) hasPrefix:@"Tweak"]) { [footer addSubview:b positioned:NSWindowAbove relativeTo:nil]; break; }
    }
    // Dia 1.62 hides this host when its Library button is off but still lays it out, so the
    // host's own hidden flag says nothing about us. Only yield to Dia's full-width Library row.
    NSView *libraryRow = TweakChildOfClass(footer, @"TabSidebar.LibraryCellView");
    b.hidden = libraryRow && !libraryRow.hidden;
    [b placeOverHost];
    for (NSView *v in host.subviews) if (!v.hidden) v.hidden = YES;
}

static void (*origLayout)(id, SEL);
static void hookedLayout(NSView *self, SEL _cmd) {
    origLayout(self, _cmd);
    adopt(self);
}

BOOL TweakTimerTogglePanel(NSWindow *window) {
    TweakTimerButton *b = buttonInWindow(window);
    if (!b) return NO;
    [b togglePanel];
    return YES;
}

void TweakTimerInstall(void) {
    Class host = NSClassFromString(kHostClass);
    if (!host) { NSLog(@"[daypatch] timer: %@ not found; Dia's left footer button stays", kHostClass); return; }
    origLayout = (void *)TweakHook(host, @selector(layout), (IMP)hookedLayout);
    if (!origLayout) { NSLog(@"[daypatch] timer: %@ has no -layout; Dia's left footer button stays", kHostClass); return; }
    gButtons = [NSHashTable weakObjectsHashTable];
    load();

    // One shared clock: 1 s, or 0.1 s while an open panel shows a running stopwatch.
    gClock = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(__unused NSTimer *t) { tickAll(); }];
    gClock.tolerance = 0.2;

    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    void (^refresh)(NSNotification *) = ^(__unused NSNotification *n) { refreshAll(); };
    [nc addObserverForName:TweakSettingsDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:refresh];
    [nc addObserverForName:TweakLockInDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:refresh];
    [nc addObserverForName:NSApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:refresh];
}
