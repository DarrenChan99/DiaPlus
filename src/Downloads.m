// Replaces Dia's downloads button with a DiaPlus one in the same spot, plus a clean
// panel of recent downloads (specs/001-downloads-panel). Dia's own popover can leave the
// window ignoring clicks after a drag-out (its ClickjackingProtectionOverlay), so it never
// opens; drags go through our own NSDraggingSession instead.
#import "Common.h"
#import "CommandSources.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <sqlite3.h>
#import <sys/stat.h>

static const void *kButtonKey = &kButtonKey;
static const CGFloat kRowH = 48, kHeaderH = 40, kFooterH = 40, kPanelW = 340, kMaxH = 420;

#pragma mark - Model

typedef NS_ENUM(NSInteger, TweakDLDisplay) { TweakDLComplete, TweakDLInProgress, TweakDLMissing, TweakDLCancelled, TweakDLFailed };

@interface TweakDownload : NSObject
@property (nonatomic) int64_t rowId, received, total;
@property (nonatomic) int state;  // Chromium DownloadState: 0 in progress, 1 complete, 2 cancelled, 3 interrupted
@property (nonatomic, copy) NSString *path, *partialPath;
@property (nonatomic, strong) NSDate *finished;
@property (nonatomic) BOOL exists;
@end

@implementation TweakDownload
- (TweakDLDisplay)display {
    switch (self.state) {
        case 0: return TweakDLInProgress;
        case 1: return self.exists ? TweakDLComplete : TweakDLMissing;
        case 2: return TweakDLCancelled;
        default: return TweakDLFailed;
    }
}
- (NSString *)name { return self.path.lastPathComponent; }
@end

static NSString *bytes(int64_t n) { return [NSByteCountFormatter stringFromByteCount:n countStyle:NSByteCountFormatterCountStyleFile]; }

static NSString *age(NSDate *d) {
    if (!d) return @"";
    NSTimeInterval s = -d.timeIntervalSinceNow;
    if (s < 60) return @"Just now";
    if (s < 86400) {
        static NSRelativeDateTimeFormatter *f;
        if (!f) { f = [NSRelativeDateTimeFormatter new]; f.unitsStyle = NSRelativeDateTimeFormatterUnitsStyleAbbreviated; }
        return [f localizedStringForDate:d relativeToDate:NSDate.date];
    }
    if ([NSCalendar.currentCalendar isDateInYesterday:d]) return @"Yesterday";
    return [NSDateFormatter localizedStringFromDate:d dateStyle:NSDateFormatterShortStyle timeStyle:NSDateFormatterNoStyle];
}

static NSString *statusLine(TweakDownload *d) {
    switch (d.display) {
        case TweakDLComplete: return [NSString stringWithFormat:@"%@ · %@", bytes(d.received ?: d.total), age(d.finished)];
        case TweakDLInProgress:
            return d.total > 0 ? [NSString stringWithFormat:@"%@ of %@", bytes(d.received), bytes(d.total)] : bytes(d.received);
        case TweakDLMissing: return @"Moved or deleted";
        case TweakDLCancelled: return @"Cancelled";
        case TweakDLFailed: return @"Failed";
    }
}

// Rows from <profile>/History, newest first. Opened immutable + read-only (Dia holds the file).
static NSArray<TweakDownload *> *readDownloads(NSString *profileDir) {
    NSString *path = [profileDir stringByAppendingPathComponent:@"History"];
    NSString *uri = [NSString stringWithFormat:@"file:%@?immutable=1",
                     [path stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet]];
    sqlite3 *db = NULL;
    if (sqlite3_open_v2(uri.UTF8String, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, NULL) != SQLITE_OK) { sqlite3_close(db); return nil; }
    sqlite3_stmt *st = NULL;
    NSMutableArray *out = [NSMutableArray array];
    const char *sql = "SELECT id, target_path, current_path, received_bytes, total_bytes, state, end_time "
                      "FROM downloads ORDER BY start_time DESC LIMIT 20";
    if (sqlite3_prepare_v2(db, sql, -1, &st, NULL) == SQLITE_OK) {
        while (sqlite3_step(st) == SQLITE_ROW) {
            const char *target = (const char *)sqlite3_column_text(st, 1);
            if (!target || !*target) continue;
            TweakDownload *d = [TweakDownload new];
            d.rowId = sqlite3_column_int64(st, 0);
            d.path = @(target);
            const char *cur = (const char *)sqlite3_column_text(st, 2);
            d.partialPath = cur ? @(cur) : nil;
            d.received = MAX(0, sqlite3_column_int64(st, 3));
            d.total = MAX(0, sqlite3_column_int64(st, 4));
            d.state = sqlite3_column_int(st, 5);
            int64_t end = sqlite3_column_int64(st, 6);  // WebKit µs since 1601
            d.finished = end > 0 ? [NSDate dateWithTimeIntervalSince1970:end / 1e6 - 11644473600.0] : nil;
            [out addObject:d];
        }
    }
    sqlite3_finalize(st);
    sqlite3_close(db);
    return out;
}

// One profile's downloads, re-read only when History's mtime moves (rollback journal,
// so every commit touches the main file). In-progress bytes come from the .crdownload.
@interface TweakDLProfile : NSObject
@property (nonatomic, copy) NSString *dir;
@property (nonatomic, copy) NSArray<TweakDownload *> *items;
@property (nonatomic, copy) NSString *signature;
@property (nonatomic) struct timespec mtime;
@property (nonatomic) BOOL readFailed;
@end

@implementation TweakDLProfile
- (NSArray<TweakDownload *> *)active {
    return [self.items filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(TweakDownload *d, id _) { return d.state == 0; }]];
}
// Returns YES when anything visible changed.
- (BOOL)refreshForce:(BOOL)force {
    struct stat s;
    NSString *history = [self.dir stringByAppendingPathComponent:@"History"];
    if (stat(history.fileSystemRepresentation, &s) != 0) return NO;
    BOOL moved = s.st_mtimespec.tv_sec != _mtime.tv_sec || s.st_mtimespec.tv_nsec != _mtime.tv_nsec;
    if (moved || force || !self.items) {
        NSArray *rows = readDownloads(self.dir);
        self.readFailed = rows == nil;
        if (rows) { self.items = rows; _mtime = s.st_mtimespec; }  // keep the last good list on failure
        for (TweakDownload *d in self.items) d.exists = access(d.path.fileSystemRepresentation, F_OK) == 0;
    }
    NSMutableString *sig = [NSMutableString string];
    for (TweakDownload *d in self.items) {
        if (d.state == 0 && d.partialPath.length) {
            struct stat p;
            if (stat(d.partialPath.fileSystemRepresentation, &p) == 0) d.received = MAX(d.received, (int64_t)p.st_size);
        }
        [sig appendFormat:@"%lld:%d:%lld:%d;", d.rowId, d.state, d.received, d.exists];
    }
    BOOL changed = ![sig isEqualToString:self.signature ?: @""];
    self.signature = sig;
    return changed;
}
@end

static NSMutableDictionary<NSString *, TweakDLProfile *> *gProfiles;
static TweakDLProfile *profileFor(NSString *dir) {
    if (!dir) return nil;
    if (!gProfiles) gProfiles = [NSMutableDictionary dictionary];
    TweakDLProfile *p = gProfiles[dir];
    if (!p) { p = [TweakDLProfile new]; p.dir = dir; gProfiles[dir] = p; }
    return p;
}

static NSColor *hoverFill(void) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *a) {
        BOOL dark = [[a bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua];
        return [NSColor colorWithWhite:dark ? 1 : 0 alpha:dark ? 0.08 : 0.06];
    }];
}
static NSImage *symbol(NSString *name, CGFloat size, NSFontWeight weight) {
    return [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:weight]];
}
static BOOL reduceMotion(void) { return NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion; }

#pragma mark - Row

@class TweakDownloadsPanel;
@interface TweakDownloadsPanel : NSViewController
@property (nonatomic, weak) NSPopover *popover;
@property (nonatomic, weak) NSWindow *browserWindow;
@property (nonatomic, strong) TweakDLProfile *profile;
@property (nonatomic) NSInteger selected;
- (void)reload;
- (void)select:(NSInteger)i;
- (void)dragStarted;
- (void)dragEnded;
@end

static id gDraggingRow;  // keeps the source alive for the whole session, even if the panel closes

@interface TweakDownloadRow : NSView <NSDraggingSource>
@property (nonatomic, strong) TweakDownload *item;
@property (nonatomic, weak) TweakDownloadsPanel *panel;
@property (nonatomic) NSInteger index;
@property (nonatomic) BOOL selected;
@property (nonatomic, strong) NSImageView *icon;
@property (nonatomic, strong) NSTextField *name, *status;
@property (nonatomic, strong) NSButton *reveal;
@property (nonatomic, strong) CALayer *bar, *barFill;
@property (nonatomic) NSPoint downAt;
@property (nonatomic) BOOL dragging;
@end

@implementation TweakDownloadRow

- (instancetype)initWithItem:(TweakDownload *)item {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, kPanelW, kRowH)])) return nil;
    self.wantsLayer = YES;
    self.layer.cornerRadius = 7;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _icon = [NSImageView new];
    _icon.imageScaling = NSImageScaleProportionallyUpOrDown;
    [self addSubview:_icon];
    _name = [NSTextField labelWithString:@""];
    _name.font = [NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    _name.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [self addSubview:_name];
    _status = [NSTextField labelWithString:@""];
    _status.font = [NSFont monospacedDigitSystemFontOfSize:11 weight:NSFontWeightRegular];
    _status.textColor = NSColor.secondaryLabelColor;
    _status.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_status];
    _reveal = [NSButton buttonWithImage:symbol(@"magnifyingglass", 11, NSFontWeightSemibold) target:self action:@selector(revealFile)];
    _reveal.bordered = NO;
    _reveal.wantsLayer = YES;
    _reveal.layer.cornerRadius = 6;
    _reveal.layer.backgroundColor = hoverFill().CGColor;
    _reveal.contentTintColor = NSColor.labelColor;
    _reveal.toolTip = @"Show in Finder";
    _reveal.hidden = YES;
    [self addSubview:_reveal];
    _bar = [CALayer layer];
    _bar.cornerRadius = 2;
    _barFill = [CALayer layer];
    _barFill.cornerRadius = 2;
    _barFill.anchorPoint = CGPointZero;
    [_bar addSublayer:_barFill];
    [self.layer addSublayer:_bar];
    self.item = item;
    return self;
}

- (BOOL)isFlipped { return YES; }

- (void)setItem:(TweakDownload *)item {
    _item = item;
    TweakDLDisplay disp = item.display;
    self.icon.image = [NSWorkspace.sharedWorkspace iconForFile:item.path];  // a missing path gets the generic document icon
    self.icon.alphaValue = disp == TweakDLMissing ? 0.45 : 1;
    self.name.stringValue = item.name ?: @"";
    self.name.textColor = disp == TweakDLMissing ? NSColor.tertiaryLabelColor : NSColor.labelColor;
    self.status.stringValue = statusLine(item);
    self.status.textColor = disp == TweakDLMissing ? NSColor.tertiaryLabelColor : NSColor.secondaryLabelColor;
    self.bar.hidden = disp != TweakDLInProgress;
    self.toolTip = item.path;
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", self.name.stringValue, self.status.stringValue];
    [self updateLayer];
    self.needsLayout = YES;
}

- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer {
    self.layer.backgroundColor = self.selected ? hoverFill().CGColor : NSColor.clearColor.CGColor;
    self.reveal.layer.backgroundColor = hoverFill().CGColor;
    self.bar.backgroundColor = [NSColor.labelColor colorWithAlphaComponent:0.12].CGColor;
    self.barFill.backgroundColor = NSColor.controlAccentColor.CGColor;
}

- (void)setSelected:(BOOL)selected {
    _selected = selected;
    self.reveal.hidden = !(selected && self.item.display == TweakDLComplete);
    self.needsDisplay = YES;
    self.needsLayout = YES;
}

- (void)layout {
    [super layout];
    CGFloat w = NSWidth(self.bounds);
    self.icon.frame = NSMakeRect(8, 8, 32, 32);
    CGFloat x = 48, right = self.reveal.hidden ? 10 : 42;
    self.reveal.frame = NSMakeRect(w - 34, 12, 24, 24);
    self.name.frame = NSMakeRect(x, 7, w - x - right, 17);
    BOOL progress = !self.bar.hidden;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (progress) {
        self.bar.frame = CGRectMake(x, 31, 150, 4);
        double f = self.item.total > 0 ? MIN(1.0, (double)self.item.received / self.item.total) : 0;
        self.barFill.frame = CGRectMake(0, 0, 150 * f, 4);
        self.status.frame = NSMakeRect(x + 160, 25, w - x - 160 - 10, 15);
    } else {
        self.status.frame = NSMakeRect(x, 26, w - x - right, 15);
    }
    [CATransaction commit];
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { [self.panel select:self.index]; }

- (BOOL)canUse { return self.item.display == TweakDLComplete; }
- (void)openFile { if (self.canUse) { [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:self.item.path]]; [self.panel.popover close]; } }
- (void)revealFile { if (self.canUse) { [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:self.item.path]]]; [self.panel.popover close]; } }

- (void)mouseDown:(NSEvent *)e {
    self.downAt = e.locationInWindow;
    self.dragging = NO;
    [self.panel select:self.index];
}
- (void)mouseDragged:(NSEvent *)e {
    if (self.dragging || !self.canUse) return;
    if (hypot(e.locationInWindow.x - self.downAt.x, e.locationInWindow.y - self.downAt.y) < 4) return;
    self.dragging = YES;
    NSDraggingItem *item = [[NSDraggingItem alloc] initWithPasteboardWriter:[NSURL fileURLWithPath:self.item.path]];
    [item setDraggingFrame:self.icon.frame contents:self.icon.image];
    gDraggingRow = self;
    [self.panel dragStarted];
    [self beginDraggingSessionWithItems:@[item] event:e source:self];
}
- (void)mouseUp:(NSEvent *)e {
    if (!self.dragging && NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) [self openFile];
}

// Copy everywhere, including web pages inside Dia (uploads).
- (NSDragOperation)draggingSession:(NSDraggingSession *)s sourceOperationMaskForDraggingContext:(NSDraggingContext)c {
    return NSDragOperationCopy | NSDragOperationGeneric;
}
- (void)draggingSession:(NSDraggingSession *)s endedAtPoint:(NSPoint)p operation:(NSDragOperation)op {
    self.dragging = NO;
    [self.panel dragEnded];
    dispatch_async(dispatch_get_main_queue(), ^{ gDraggingRow = nil; });
}

- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }
- (BOOL)accessibilityPerformPress { [self openFile]; return YES; }
@end

#pragma mark - Panel

@interface TweakPanelRoot : NSView
@property (nonatomic, weak) TweakDownloadsPanel *panel;
@end

@interface TweakDownloadsPanel ()
@property (nonatomic, strong) NSTextField *heading, *count, *empty;
@property (nonatomic, strong) NSScrollView *scroll;
@property (nonatomic, strong) NSView *list;
@property (nonatomic, strong) NSBox *rule;
@property (nonatomic, strong) NSButton *folder, *all;
@property (nonatomic, strong) NSMutableArray<TweakDownloadRow *> *rows;
@end

@implementation TweakPanelRoot
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (void)keyDown:(NSEvent *)e {
    TweakDownloadsPanel *p = self.panel;
    NSInteger n = (NSInteger)p.rows.count;
    switch (e.keyCode) {
        case 125: if (n) [p select:MIN(n - 1, p.selected + 1)]; return;   // ↓
        case 126: if (n) [p select:MAX(0, p.selected - 1)]; return;       // ↑
        case 36: case 76:                                                   // ↩
            if (p.selected >= 0 && p.selected < n) {
                if (e.modifierFlags & NSEventModifierFlagCommand) [p.rows[p.selected] revealFile];
                else [p.rows[p.selected] openFile];
            }
            return;
        case 53: [p.popover close]; return;                                 // esc
    }
    [super keyDown:e];
}
- (void)cancelOperation:(id)sender { [self.panel.popover close]; }
@end

@implementation TweakDownloadsPanel

- (void)loadView {
    TweakPanelRoot *root = [[TweakPanelRoot alloc] initWithFrame:NSMakeRect(0, 0, kPanelW, 200)];
    root.panel = self;
    self.view = root;
    self.selected = -1;
    self.rows = [NSMutableArray array];

    _heading = [NSTextField labelWithString:@"Downloads"];
    _heading.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
    [root addSubview:_heading];
    _count = [NSTextField labelWithString:@""];
    _count.font = [NSFont systemFontOfSize:11];
    _count.textColor = NSColor.secondaryLabelColor;
    _count.alignment = NSTextAlignmentRight;
    [root addSubview:_count];

    _list = [[TweakPanelRoot alloc] initWithFrame:NSZeroRect];  // flipped document view
    _scroll = [NSScrollView new];
    _scroll.drawsBackground = NO;
    _scroll.hasVerticalScroller = YES;
    _scroll.autohidesScrollers = YES;
    _scroll.documentView = _list;
    [root addSubview:_scroll];

    _empty = [NSTextField labelWithString:@"No downloads yet"];
    _empty.font = [NSFont systemFontOfSize:12];
    _empty.textColor = NSColor.secondaryLabelColor;
    _empty.alignment = NSTextAlignmentCenter;
    [root addSubview:_empty];

    _rule = [NSBox new];
    _rule.boxType = NSBoxSeparator;
    [root addSubview:_rule];
    _folder = [self footerButton:@"Downloads folder" action:@selector(openFolder)];
    _all = [self footerButton:@"Show all" action:@selector(showAll)];
}

- (NSButton *)footerButton:(NSString *)title action:(SEL)action {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:action];
    b.bordered = NO;
    b.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: NSColor.controlAccentColor}];
    [b sizeToFit];
    [self.view addSubview:b];
    return b;
}

- (void)openFolder {
    NSURL *dl = [NSFileManager.defaultManager URLsForDirectory:NSDownloadsDirectory inDomains:NSUserDomainMask].firstObject;
    if (dl) [NSWorkspace.sharedWorkspace openURL:dl];
    [self.popover close];
}
- (void)showAll {
    NSWindow *w = self.browserWindow;
    [self.popover close];
    if (w) TweakOpenInNewTab(w, @"chrome://downloads");
}

- (void)reload {
    [self view];
    NSArray<TweakDownload *> *items = self.profile.items ?: @[];
    // Reuse rows by id so hover/selection don't flicker on progress ticks.
    NSMutableDictionary<NSNumber *, TweakDownloadRow *> *old = [NSMutableDictionary dictionary];
    for (TweakDownloadRow *r in self.rows) old[@(r.item.rowId)] = r;
    NSMutableArray *rows = [NSMutableArray array];
    for (NSUInteger i = 0; i < items.count; i++) {
        TweakDownloadRow *r = old[@(items[i].rowId)];
        if (r) { [old removeObjectForKey:@(items[i].rowId)]; r.item = items[i]; }
        else {
            r = [[TweakDownloadRow alloc] initWithItem:items[i]];
            r.panel = self;
            [self.list addSubview:r];
            if (self.rows.count) {  // a new row while open: cross-fade in, nothing slides
                r.alphaValue = 0;
                [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.15; r.animator.alphaValue = 1; }];
            }
        }
        r.index = (NSInteger)i;
        [rows addObject:r];
    }
    for (TweakDownloadRow *r in old.allValues) [r removeFromSuperview];
    self.rows = rows;
    if (self.selected >= (NSInteger)rows.count) self.selected = (NSInteger)rows.count - 1;
    for (TweakDownloadRow *r in rows) r.selected = r.index == self.selected;

    NSUInteger active = self.profile.active.count;
    self.count.stringValue = active ? [NSString stringWithFormat:@"%lu in progress", (unsigned long)active]
                                    : (self.profile.readFailed && !items.count ? @"Couldn't read downloads" : @"");
    self.empty.hidden = items.count > 0;
    [self layoutPanel];
}

- (void)layoutPanel {
    CGFloat listH = self.rows.count ? self.rows.count * kRowH + 8 : 56;
    CGFloat h = MIN(kHeaderH + listH + kFooterH, kMaxH);
    CGFloat visibleList = h - kHeaderH - kFooterH;
    self.heading.frame = NSMakeRect(16, 13, 160, 17);
    self.count.frame = NSMakeRect(kPanelW - 16 - 160, 14, 160, 15);
    self.scroll.frame = NSMakeRect(0, kHeaderH, kPanelW, visibleList);
    self.list.frame = NSMakeRect(0, 0, kPanelW, MAX(listH, visibleList));
    for (TweakDownloadRow *r in self.rows) r.frame = NSMakeRect(6, r.index * kRowH, kPanelW - 12, kRowH);
    self.empty.frame = NSMakeRect(0, kHeaderH + 18, kPanelW, 17);
    self.rule.frame = NSMakeRect(0, h - kFooterH, kPanelW, 1);
    CGFloat by = h - kFooterH + (kFooterH - NSHeight(self.folder.frame)) / 2;
    [self.folder setFrameOrigin:NSMakePoint(14, by)];
    [self.all setFrameOrigin:NSMakePoint(kPanelW - 14 - NSWidth(self.all.frame), by)];
    self.preferredContentSize = NSMakeSize(kPanelW, h);
    if (self.popover) self.popover.contentSize = self.preferredContentSize;
}

- (void)select:(NSInteger)i {
    self.selected = i;
    for (TweakDownloadRow *r in self.rows) r.selected = r.index == i;
    if (i >= 0 && i < (NSInteger)self.rows.count) [self.rows[i] scrollRectToVisible:self.rows[i].bounds];
}

// A transient popover can close mid-drag (the app deactivates when you drop on Finder);
// hold it open until the session ends so the source stays put.
- (void)dragStarted { self.popover.behavior = NSPopoverBehaviorApplicationDefined; }
- (void)dragEnded { self.popover.behavior = NSPopoverBehaviorTransient; }
@end

#pragma mark - Button

static NSHashTable *gButtons;

@interface TweakDownloadsButton : NSView <NSPopoverDelegate>
@property (nonatomic, strong) NSImageView *glyph;
@property (nonatomic, strong) CALayer *fill;
@property (nonatomic, strong) CAShapeLayer *track, *ring;
@property (nonatomic, strong) NSPopover *popover;
@property (nonatomic, strong) TweakDownloadsPanel *panel;
@property (nonatomic, copy) NSString *profileDir;
@property (nonatomic) NSUInteger ticks, lastActive;
@property (nonatomic) BOOL hovering, pressed, spinning;
@property (nonatomic) double progress;
@end

@implementation TweakDownloadsButton

- (instancetype)initWithFrame:(NSRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.wantsLayer = YES;
    _fill = [CALayer layer];
    _fill.cornerRadius = 6;
    _fill.cornerCurve = kCACornerCurveContinuous;
    [self.layer addSublayer:_fill];
    _track = [CAShapeLayer layer];
    _ring = [CAShapeLayer layer];
    for (CAShapeLayer *l in @[_track, _ring]) {
        l.fillColor = NSColor.clearColor.CGColor;
        l.lineWidth = 2;
        l.lineCap = kCALineCapRound;
        l.hidden = YES;
        [self.layer addSublayer:l];
    }
    _ring.strokeEnd = 0;
    _glyph = [NSImageView new];
    _glyph.contentTintColor = NSColor.secondaryLabelColor;
    [self addSubview:_glyph];
    [self updateGlyph];
    return self;
}

- (void)layout {
    [super layout];
    NSRect b = self.bounds;
    CGFloat d = MIN(28, MIN(NSWidth(b), NSHeight(b)));
    NSRect sq = NSMakeRect(NSMidX(b) - d / 2, NSMidY(b) - d / 2, d, d);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.fill.frame = sq;
    CGFloat r = 9;
    CGRect ringBox = CGRectMake(NSMidX(b) - r - 1, NSMidY(b) - r - 1, 2 * r + 2, 2 * r + 2);
    for (CAShapeLayer *l in @[self.track, self.ring]) {
        l.frame = ringBox;
        // Starts at 12 o'clock, clockwise (layer is not flipped: y up).
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p appendBezierPathWithArcWithCenter:NSMakePoint(r + 1, r + 1) radius:r startAngle:90 endAngle:-270 clockwise:YES];
        l.path = p.CGPath;
    }
    [CATransaction commit];
    NSSize s = self.glyph.image.size;
    self.glyph.frame = NSMakeRect(round(NSMidX(b) - s.width / 2), round(NSMidY(b) - s.height / 2), s.width, s.height);
    [self updateLayer];
}

- (BOOL)wantsUpdateLayer { return YES; }
- (void)updateLayer {
    self.fill.backgroundColor = (self.pressed ? [NSColor.labelColor colorWithAlphaComponent:0.14]
                                 : self.hovering ? hoverFill() : NSColor.clearColor).CGColor;
    self.track.strokeColor = [NSColor.labelColor colorWithAlphaComponent:0.15].CGColor;
    self.ring.strokeColor = NSColor.controlAccentColor.CGColor;
}

- (void)updateGlyph {
    BOOL active = self.lastActive > 0;
    self.glyph.image = active ? symbol(@"arrow.down", 9, NSFontWeightSemibold) : symbol(@"arrow.down.circle", 13, NSFontWeightMedium);
    if (!active) self.glyph.contentTintColor = self.hovering ? NSColor.labelColor : NSColor.secondaryLabelColor;
    else self.glyph.contentTintColor = NSColor.labelColor;
    self.needsLayout = YES;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseEntered:(NSEvent *)e { self.hovering = YES; self.needsDisplay = YES; [self updateGlyph]; }
- (void)mouseExited:(NSEvent *)e { self.hovering = NO; self.needsDisplay = YES; [self updateGlyph]; }

// Feedback on pointer-down; act on pointer-up inside.
- (void)mouseDown:(NSEvent *)e {
    self.pressed = YES;
    self.needsDisplay = YES;
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.1];
    self.fill.transform = CATransform3DMakeScale(0.94, 0.94, 1);
    [CATransaction commit];
}
- (void)mouseUp:(NSEvent *)e {
    self.pressed = NO;
    self.needsDisplay = YES;
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.15];
    self.fill.transform = CATransform3DIdentity;
    [CATransaction commit];
    if (NSPointInRect([self convertPoint:e.locationInWindow fromView:nil], self.bounds)) [self togglePanel];
}
- (BOOL)mouseDownCanMoveWindow { return NO; }
- (NSView *)hitTest:(NSPoint)p { return self.isHidden ? nil : (NSPointInRect([self convertPoint:p fromView:self.superview], self.bounds) ? self : nil); }

- (NSString *)resolveProfile {
    NSString *dir = self.window ? TweakProfileDirFor(self.window) : nil;
    if (dir) self.profileDir = dir;
    return self.profileDir;
}

- (void)togglePanel {
    if (self.popover.isShown) { [self.popover close]; return; }
    [self openPanel];
}

- (void)openPanel {
    if (self.popover.isShown) return;
    TweakDLProfile *profile = profileFor([self resolveProfile]);
    [profile refreshForce:YES];
    self.panel = [TweakDownloadsPanel new];
    self.panel.profile = profile;
    self.panel.browserWindow = self.window;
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
    [self.panel.view.window makeFirstResponder:self.panel.view];
}

- (void)popoverDidClose:(NSNotification *)n {
    if (gDraggingRow) return;  // the row still owns a live drag session
    self.popover = nil;
    self.panel = nil;
}

// Called once a second by the shared timer.
- (void)tick {
    if (!self.window) return;
    if (!self.profileDir || ++self.ticks % 5 == 0) [self resolveProfile];
    TweakDLProfile *p = profileFor(self.profileDir);
    if (!p) return;
    if ([p refreshForce:NO] || self.popover.isShown) [self.panel reload];
    [self showProgress:p.active];
}

- (void)showProgress:(NSArray<TweakDownload *> *)active {
    NSUInteger was = self.lastActive;
    self.lastActive = active.count;
    BOOL any = active.count > 0;
    if ((was > 0) != any) [self updateGlyph];
    self.track.hidden = self.ring.hidden = !any;
    int64_t got = 0, total = 0;
    BOOL unknown = NO;
    for (TweakDownload *d in active) { got += d.received; total += d.total; if (d.total <= 0) unknown = YES; }
    if (any && unknown) [self startIndeterminate];
    else {
        [self stopIndeterminate];
        if (any) [self animateProgressTo:total > 0 ? MIN(1.0, (double)got / total) : 0];
    }
    if (was > active.count) [self flashFinished];
    self.accessibilityValue = any ? [NSString stringWithFormat:@"%lu downloading%@", (unsigned long)active.count,
                                     unknown ? @"" : [NSString stringWithFormat:@", %d%%", (int)round(self.progress * 100)]] : nil;
}

// Critically damped spring (damping ratio 1, response 0.3 s), starting from what's on screen.
- (void)animateProgressTo:(double)value {
    if (fabs(value - self.progress) < 0.001) return;
    self.progress = value;
    CGFloat from = ((CAShapeLayer *)self.ring.presentationLayer ?: self.ring).strokeEnd;
    self.ring.strokeEnd = value;
    if (reduceMotion()) return;
    CASpringAnimation *a = [CASpringAnimation animationWithKeyPath:@"strokeEnd"];
    a.mass = 1;
    a.stiffness = pow(2 * M_PI / 0.3, 2);
    a.damping = 4 * M_PI / 0.3;
    a.fromValue = @(from);
    a.toValue = @(value);
    a.duration = a.settlingDuration;
    [self.ring addAnimation:a forKey:@"progress"];
}

- (void)startIndeterminate {
    if (self.spinning) return;
    self.spinning = YES;
    [self.ring removeAnimationForKey:@"progress"];
    self.ring.strokeEnd = 0.25;
    if (reduceMotion()) {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"opacity"];
        a.fromValue = @0.4; a.toValue = @1; a.duration = 1.2; a.autoreverses = YES; a.repeatCount = HUGE_VALF;
        [self.ring addAnimation:a forKey:@"spin"];
    } else {
        CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
        a.fromValue = @0; a.toValue = @(-2 * M_PI); a.duration = 1; a.repeatCount = HUGE_VALF;
        [self.ring addAnimation:a forKey:@"spin"];
    }
}
- (void)stopIndeterminate {
    if (!self.spinning) return;
    self.spinning = NO;
    [self.ring removeAnimationForKey:@"spin"];
    self.ring.strokeEnd = self.progress;
}

// Status feedback: a brief accent tint when a download finishes.
- (void)flashFinished {
    self.glyph.contentTintColor = NSColor.controlAccentColor;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *c) { c.duration = 0.2; [self updateGlyph]; }];
    });
}

- (BOOL)isAccessibilityElement { return YES; }
- (NSAccessibilityRole)accessibilityRole { return NSAccessibilityButtonRole; }
- (NSString *)accessibilityLabel { return @"Downloads"; }
- (BOOL)accessibilityPerformPress { [self togglePanel]; return YES; }
@end

#pragma mark - Dia hooks

// Public Swift classes register under their readable names; the private overlay keeps its mangled one.
static Class buttonViewClass(void) { return NSClassFromString(@"TabSurface.DownloadsButtonView"); }

BOOL TweakDownloadsAvailable(void) { return buttonViewClass() != nil; }

// Dia's view stays (it owns the frame and show/hide logic); its contents are hidden
// and ours sits on top.
static void adopt(NSView *host) {
    TweakDownloadsButton *b = objc_getAssociatedObject(host, kButtonKey);
    if (!b) {
        b = [[TweakDownloadsButton alloc] initWithFrame:host.bounds];
        objc_setAssociatedObject(host, kButtonKey, b, OBJC_ASSOCIATION_RETAIN);
        [gButtons addObject:b];
    }
    if (host.subviews.lastObject != b) [host addSubview:b positioned:NSWindowAbove relativeTo:nil];
    if (!NSEqualRects(b.frame, host.bounds)) b.frame = host.bounds;
    for (NSView *v in host.subviews) if (v != b && !v.hidden) v.hidden = YES;
}

static void (*origButtonLayout)(id, SEL);
static void hookedButtonLayout(NSView *self, SEL _cmd) {
    origButtonLayout(self, _cmd);
    adopt(self);
}

static TweakDownloadsButton *buttonInWindow(NSWindow *w) {
    for (TweakDownloadsButton *b in gButtons)
        if (b.window == w && !b.isHiddenOrHasHiddenAncestor) return b;
    return nil;
}

// Dia's list never shows. If a person asked for it (a click or key), open ours instead;
// if Dia popped it on its own (a download started), the button's ring is enough.
static void (*origPopoverShow)(id, SEL, NSRect, NSView *, NSRectEdge);
static void hookedPopoverShow(NSPopover *self, SEL _cmd, NSRect rect, NSView *view, NSRectEdge edge) {
    TweakDownloadsButton *b = buttonInWindow(view.window) ?: buttonInWindow(NSApp.keyWindow);
    if (!b) { origPopoverShow(self, _cmd, rect, view, edge); return; }
    NSEventType t = NSApp.currentEvent.type;
    if (t == NSEventTypeKeyDown || t == NSEventTypeLeftMouseDown || t == NSEventTypeLeftMouseUp) [b openPanel];
}

static NSView *hookedOverlayHitTest(NSView *self, SEL _cmd, NSPoint p) { return nil; }
static BOOL hookedOverlayIgnoresMouse(NSWindow *self, SEL _cmd) { return YES; }

void TweakDownloadsInstall(void) {
    Class host = buttonViewClass();
    if (!host) { NSLog(@"[daypatch] TabSurface.DownloadsButtonView not found; Dia's downloads button stays"); return; }
    gButtons = [NSHashTable weakObjectsHashTable];
    origButtonLayout = (void *)TweakHook(host, @selector(layout), (IMP)hookedButtonLayout);

    Class pop = NSClassFromString(@"DownloadsButton.DownloadsMenuPopover");
    if (pop && [pop isSubclassOfClass:NSPopover.class])
        origPopoverShow = (void *)TweakHook(pop, @selector(showRelativeToRect:ofView:preferredEdge:), (IMP)hookedPopoverShow);
    else NSLog(@"[daypatch] downloads: Dia's popover not hooked");

    Class overlay = TweakFindClass(@"_TtC15DownloadsButtonP", @"ClickjackingProtectionOverlay");
    if ([overlay isSubclassOfClass:NSView.class]) TweakHook(overlay, @selector(hitTest:), (IMP)hookedOverlayHitTest);
    else if ([overlay isSubclassOfClass:NSWindow.class]) TweakHook(overlay, @selector(ignoresMouseEvents), (IMP)hookedOverlayIgnoresMouse);

    // One shared clock: re-reads History only when it changes, updates rings and open panels,
    // and re-hides Dia's contents if it un-hid them.
    NSTimer *t = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(__unused NSTimer *timer) {
        for (TweakDownloadsButton *b in gButtons.allObjects) {
            if (b.superview) adopt(b.superview);
            [b tick];
        }
    }];
    t.tolerance = 0.3;
}
