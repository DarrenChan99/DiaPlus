// daypatch's own command bar: an Arc-style palette over the window that finds
// open tabs, history, bookmarks, Dia's menu commands, chrome:// pages, or searches.
//   ⌘T          new-tab mode (results open in a new tab)
//   ⌘L / pill   current-tab mode, pre-filled with the current URL
#import "Common.h"
#import "CommandSources.h"
#import <QuartzCore/QuartzCore.h>

typedef NS_ENUM(NSInteger, TweakCommandBarMode) { TweakCommandBarNewTab, TweakCommandBarCurrentTab };

static const CGFloat kWidth = 760;
static const CGFloat kInputHeight = 64;
static const CGFloat kRowHeight = 44;
static const CGFloat kListInset = 8;
static const NSUInteger kMaxRows = 8;

static NSColor *dyn(CGFloat dw, CGFloat da, CGFloat lw, CGFloat la) {
    return [NSColor colorWithName:nil dynamicProvider:^NSColor *(NSAppearance *a) {
        BOOL dark = [[a bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]] isEqualToString:NSAppearanceNameDarkAqua];
        return dark ? [NSColor colorWithWhite:dw alpha:da] : [NSColor colorWithWhite:lw alpha:la];
    }];
}

/// Secondary text in the bar (URLs, "— Search Google", shortcuts, inactive "Switch to Tab").
/// Tuned to ~6.4:1 contrast on the bar in both dark and light mode (macOS's tertiary label was ~2:1).
static NSColor *detailColor(void) { return dyn(1, 0.58, 0, 0.64); }

#pragma mark - Results list

@class TweakResultsView;
@protocol TweakResultsViewDelegate
- (void)resultsView:(TweakResultsView *)v activate:(NSInteger)row;
- (void)resultsView:(TweakResultsView *)v remove:(NSInteger)row;
- (NSImage *)iconForItem:(TweakItem *)item;
@end

@interface TweakResultsView : NSView
@property (nonatomic, copy) NSArray<TweakItem *> *items;
@property (nonatomic) NSInteger selected;
@property (nonatomic, weak) id<TweakResultsViewDelegate> delegate;
- (void)refreshHover;
@end

@implementation TweakResultsView {
    NSInteger _hover;     // row under the pointer, -1 if none
    BOOL _overRemove;     // pointer on that row's ✕
    NSInteger _fadeRow;   // row fading out after its ✕ was clicked, -1 if none
    CGFloat _fadeAlpha;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }

- (void)setItems:(NSArray<TweakItem *> *)items { _items = [items copy]; _selected = items.count ? 0 : -1; _hover = -1; _fadeRow = -1; self.needsDisplay = YES; }

// History rows get a ✕ on hover that stops the bar suggesting them.
static BOOL removable(TweakItem *it) { return it.kind == TweakItemHistory; }
- (NSRect)removeRectForRow:(NSInteger)r {
    NSRect row = [self rectForRow:r];
    return NSMakeRect(NSMaxX(row) - 12 - 24, NSMidY(row) - 12, 24, 24);
}
- (void)setSelected:(NSInteger)s { _selected = s; self.needsDisplay = YES; }

// After the rows change under a still pointer: hover (and select) whatever is under it now.
- (void)refreshHover {
    NSPoint p = [self convertPoint:self.window.mouseLocationOutsideOfEventStream fromView:nil];
    NSInteger r = [self rowAt:p];
    _hover = r;
    _overRemove = r >= 0 && removable(self.items[r]) && NSPointInRect(p, [self removeRectForRow:r]);
    if (r >= 0) _selected = r;
    self.needsDisplay = YES;
}

- (NSRect)rectForRow:(NSInteger)r {
    return NSMakeRect(kListInset, kListInset + r * kRowHeight, NSWidth(self.bounds) - kListInset * 2, kRowHeight);
}

- (NSInteger)rowAt:(NSPoint)p {
    for (NSInteger r = 0; r < (NSInteger)self.items.count; r++) if (NSPointInRect(p, [self rectForRow:r])) return r;
    return -1;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}

- (void)mouseMoved:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    NSInteger r = [self rowAt:p];
    BOOL over = r >= 0 && removable(self.items[r]) && NSPointInRect(p, [self removeRectForRow:r]);
    if (r != _hover || over != _overRemove) { _hover = r; _overRemove = over; self.needsDisplay = YES; }
    if (r >= 0 && r != self.selected) self.selected = r;
}

- (void)mouseExited:(NSEvent *)e { _hover = -1; _overRemove = NO; self.needsDisplay = YES; }

- (void)mouseDown:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    NSInteger r = [self rowAt:p];
    if (r < 0 || _fadeRow >= 0) return;
    if (removable(self.items[r]) && NSPointInRect(p, [self removeRectForRow:r])) [self fadeOutRow:r];
    else [self.delegate resultsView:self activate:r];
}

// A quick fade so a removal visibly lands, then the delegate drops the row.
- (void)fadeOutRow:(NSInteger)r {
    _fadeRow = r;
    _fadeAlpha = 1;
    NSDate *start = NSDate.date;
    [NSTimer scheduledTimerWithTimeInterval:1.0 / 60 repeats:YES block:^(NSTimer *t) {
        CGFloat k = MIN(1, -start.timeIntervalSinceNow / 0.15);
        if (self->_fadeRow != r) { [t invalidate]; return; }   // rows were replaced mid-fade
        self->_fadeAlpha = 1 - k * k;   // ease in
        self.needsDisplay = YES;
        if (k < 1) return;
        [t invalidate];
        [self.delegate resultsView:self remove:r];
    }];
}

- (void)drawRect:(NSRect)dirty {
    NSFont *titleFont = [NSFont systemFontOfSize:15 weight:NSFontWeightMedium];
    NSFont *detailFont = [NSFont systemFontOfSize:15 weight:NSFontWeightRegular];
    NSMutableParagraphStyle *trunc = [NSMutableParagraphStyle new];
    trunc.lineBreakMode = NSLineBreakByTruncatingMiddle;
    TweakBarLook look = TweakBarLookForView(self);
    for (NSInteger r = 0; r < (NSInteger)self.items.count; r++) {
        TweakItem *it = self.items[r];
        NSRect row = [self rectForRow:r];
        BOOL sel = r == self.selected;
        CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
        BOOL fading = r == _fadeRow;
        if (fading) { CGContextSetAlpha(ctx, _fadeAlpha); CGContextBeginTransparencyLayer(ctx, NULL); }
        NSColor *label = sel && look.selectedText ? look.selectedText : NSColor.labelColor;
        NSColor *detailC = sel && look.selectedText ? [look.selectedText colorWithAlphaComponent:0.7] : detailColor();
        if (sel) {
            [look.selection setFill];
            [[NSBezierPath bezierPathWithRoundedRect:row xRadius:10 yRadius:10] fill];
        }

        // Icon: favicon, or a symbol (commands get a filled tile, like Arc).
        NSRect iconRect = NSMakeRect(NSMinX(row) + 14, NSMidY(row) - 10, 20, 20);
        NSImage *icon = [self.delegate iconForItem:it];
        if (it.kind == TweakItemCommand || it.kind == TweakItemPage) {
            NSRect tile = NSInsetRect(iconRect, -4, -4);
            // On a tile-colored selection (Dia Warm) the command tile inverts, like the arrow chip.
            BOOL invert = sel && look.selectedText && it.kind == TweakItemCommand;
            [(invert ? look.selectedText : it.kind == TweakItemCommand ? look.tile : look.subtle) setFill];
            [[NSBezierPath bezierPathWithRoundedRect:tile xRadius:7 yRadius:7] fill];
            NSImage *sym = [[NSImage imageWithSystemSymbolName:it.symbol accessibilityDescription:nil]
                            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:13 weight:NSFontWeightMedium]];
            NSColor *tint = invert ? look.selection : it.kind == TweakItemCommand ? look.onTile : label;
            [self drawSymbol:sym in:iconRect tint:tint];
        } else if (icon) {
            if (sel) {
                // Selected favicons sit on a white tile, like Arc.
                [NSColor.whiteColor setFill];
                [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(iconRect, -4, -4) xRadius:7 yRadius:7] fill];
            }
            [icon drawInRect:iconRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        } else {
            NSImage *sym = [[NSImage imageWithSystemSymbolName:it.symbol accessibilityDescription:nil]
                            imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:15 weight:NSFontWeightRegular]];
            [self drawSymbol:sym in:iconRect tint:sel && look.selectedText ? label : NSColor.secondaryLabelColor];
        }

        // Title — detail, with the detail truncated first.
        CGFloat x = NSMaxX(iconRect) + 16, maxX = NSMaxX(row) - 16;
        if (r == _hover && removable(it)) {
            NSRect xr = [self removeRectForRow:r];
            if (_overRemove) {
                [look.hover setFill];
                [[NSBezierPath bezierPathWithRoundedRect:xr xRadius:6 yRadius:6] fill];
            }
            NSImage *xm = [[NSImage imageWithSystemSymbolName:@"xmark" accessibilityDescription:@"Remove from suggestions"]
                           imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:11 weight:NSFontWeightSemibold]];
            [self drawSymbol:xm in:xr tint:_overRemove ? label : detailC];
            maxX = NSMinX(xr) - 8;
        }
        NSString *right = it.kind == TweakItemCommand ? it.detail : nil;
        if (it.kind == TweakItemTab) {
            // "Switch to Tab" + arrow chip; bright when selected.
            NSRect chip = NSMakeRect(maxX - 28 + 4, NSMidY(row) - 14, 28, 28);
            // On a tile-colored selection (Dia Warm) the chip inverts so it stays visible.
            [(sel ? (look.selectedText ? look.selectedText : look.tile) : look.chip) setFill];
            [[NSBezierPath bezierPathWithRoundedRect:chip xRadius:7 yRadius:7] fill];
            NSImage *arrow = [[NSImage imageWithSystemSymbolName:@"arrow.right" accessibilityDescription:@"Switch to Tab"]
                              imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:13 weight:NSFontWeightSemibold]];
            [self drawSymbol:arrow in:chip tint:sel ? (look.selectedText ? look.selection : look.onTile) : NSColor.secondaryLabelColor];
            NSDictionary *ra = @{NSFontAttributeName: sel ? titleFont : detailFont,
                                 NSForegroundColorAttributeName: sel ? label : detailColor()};
            NSSize rs = [it.detail sizeWithAttributes:ra];
            [it.detail drawAtPoint:NSMakePoint(NSMinX(chip) - 12 - rs.width, NSMidY(row) - rs.height / 2) withAttributes:ra];
            maxX = NSMinX(chip) - 12 - rs.width - 16;
        }
        if (right.length) {
            NSDictionary *ra = @{NSFontAttributeName: detailFont, NSForegroundColorAttributeName: detailC};
            NSSize rs = [right sizeWithAttributes:ra];
            [right drawAtPoint:NSMakePoint(maxX - rs.width, NSMidY(row) - rs.height / 2) withAttributes:ra];
            maxX -= rs.width + 16;
        }
        NSDictionary *ta = @{NSFontAttributeName: titleFont, NSForegroundColorAttributeName: label, NSParagraphStyleAttributeName: trunc};
        NSString *title = it.title ?: @"";
        NSSize ts = [title sizeWithAttributes:ta];
        CGFloat titleW = MIN(ts.width, (maxX - x) * 0.6);
        if (!(it.kind == TweakItemHistory || it.kind == TweakItemBookmark || it.kind == TweakItemPage || it.kind == TweakItemSearch || it.kind == TweakItemURL)) titleW = MIN(ts.width, maxX - x);
        [title drawInRect:NSMakeRect(x, NSMidY(row) - ts.height / 2, titleW, ts.height) withAttributes:ta];
        NSString *detail = nil;
        if (it.kind == TweakItemHistory || it.kind == TweakItemBookmark || it.kind == TweakItemPage) detail = [self prettyURL:it.url];
        else if (it.kind == TweakItemSearch || it.kind == TweakItemURL) detail = it.detail;
        if (detail.length) {
            NSDictionary *da = @{NSFontAttributeName: detailFont, NSForegroundColorAttributeName: detailC, NSParagraphStyleAttributeName: trunc};
            NSString *d = [@"— " stringByAppendingString:detail];
            NSSize ds = [d sizeWithAttributes:da];
            CGFloat dx = x + titleW + 8;
            [d drawInRect:NSMakeRect(dx, NSMidY(row) - ds.height / 2, MAX(0, maxX - dx), ds.height) withAttributes:da];
        }
        if (fading) { CGContextEndTransparencyLayer(ctx); CGContextSetAlpha(ctx, 1); }
    }
}

- (void)drawSymbol:(NSImage *)sym in:(NSRect)r tint:(NSColor *)tint {
    if (!sym) return;
    NSImage *tinted = [NSImage imageWithSize:sym.size flipped:NO drawingHandler:^BOOL(NSRect dst) {
        [sym drawInRect:dst];
        [tint set];
        NSRectFillUsingOperation(dst, NSCompositingOperationSourceAtop);
        return YES;
    }];
    NSSize s = sym.size;
    NSRect fit = NSMakeRect(NSMidX(r) - s.width / 2, NSMidY(r) - s.height / 2, s.width, s.height);
    [tinted drawInRect:fit fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}

- (NSString *)prettyURL:(NSString *)u {
    NSString *s = u;
    for (NSString *p in @[@"https://", @"http://"]) if ([s hasPrefix:p]) s = [s substringFromIndex:p.length];
    if ([s hasPrefix:@"www."]) s = [s substringFromIndex:4];
    if ([s hasSuffix:@"/"]) s = [s substringToIndex:s.length - 1];
    return s;
}

@end

#pragma mark - Bookmarks bar

// The profile's bookmarks bar as one row of chips under the field. A link opens in a new
// tab on one click; a folder opens a menu (subfolders nest). Swipe or scroll to see the rest.
static const CGFloat kStripHeight = 44;
static const CGFloat kStripInset = 12;   // strip's distance from the bar's sides
static const CGFloat kStripFade = 20;    // fade width at a side with more chips past it
static const CGFloat kChipHeight = 30;

@protocol TweakBookmarkStripDelegate
- (void)openBookmark:(NSString *)url;
- (NSImage *)faviconFor:(NSString *)url;
@end

@interface TweakBookmarkStrip : NSView
@property (nonatomic, copy) NSArray<NSDictionary *> *nodes;
@property (nonatomic, weak) id<TweakBookmarkStripDelegate> delegate;
@property (nonatomic, readonly) CGFloat contentWidth;
@end

@implementation TweakBookmarkStrip {
    NSArray<NSValue *> *_rects;   // chip rects for nodes[0..n)
    NSInteger _hover;
}

static BOOL isFolder(NSDictionary *n) { return [n[@"type"] isEqual:@"folder"]; }
static BOOL isLink(NSDictionary *n) { return [n[@"type"] isEqual:@"url"] && [n[@"url"] isKindOfClass:NSString.class]; }
static NSString *nodeName(NSDictionary *n) {
    NSString *name = [n[@"name"] isKindOfClass:NSString.class] ? n[@"name"] : @"";
    if (name.length || !isLink(n)) return name;
    return [NSURL URLWithString:n[@"url"]].host ?: n[@"url"];
}
static NSArray<NSDictionary *> *children(NSDictionary *n) {
    NSMutableArray *out = [NSMutableArray array];
    for (id c in [n[@"children"] isKindOfClass:NSArray.class] ? n[@"children"] : @[])
        if ([c isKindOfClass:NSDictionary.class] && (isFolder(c) || isLink(c))) [out addObject:c];
    return out;
}

- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)e { return YES; }

- (void)setNodes:(NSArray<NSDictionary *> *)nodes {
    _nodes = children(@{@"children": nodes ?: @[]});
    _hover = -1;
    [self relayout];
}

- (NSDictionary *)titleAttrs {
    NSMutableParagraphStyle *p = [NSMutableParagraphStyle new];
    p.lineBreakMode = NSLineBreakByTruncatingTail;
    return @{NSFontAttributeName: [NSFont systemFontOfSize:13 weight:NSFontWeightMedium],
             NSForegroundColorAttributeName: NSColor.labelColor, NSParagraphStyleAttributeName: p};
}

- (CGFloat)chipWidth:(NSDictionary *)n {
    NSString *name = nodeName(n);
    CGFloat textW = name.length ? MIN(140, ceil([name sizeWithAttributes:self.titleAttrs].width)) + 6 : 0;
    return 10 + 16 + textW + 10;
}

- (void)relayout {
    // 10 + kStripInset puts the first chip under the search icon.
    CGFloat x = 10, y = (kStripHeight - kChipHeight) / 2, gap = 4;
    NSMutableArray *rects = [NSMutableArray array];
    for (NSDictionary *n in self.nodes) {
        CGFloat w = [self chipWidth:n];
        [rects addObject:[NSValue valueWithRect:NSMakeRect(x, y, w, kChipHeight)]];
        x += w + gap;
    }
    _rects = rects;
    _contentWidth = x - gap + 10;
    self.needsDisplay = YES;
}

- (NSInteger)chipAt:(NSPoint)p {
    for (NSUInteger i = 0; i < _rects.count; i++) if (NSPointInRect(p, _rects[i].rectValue)) return i;
    return -1;
}

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    for (NSTrackingArea *t in self.trackingAreas) [self removeTrackingArea:t];
    [self addTrackingArea:[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingActiveAlways | NSTrackingInVisibleRect owner:self userInfo:nil]];
}
- (void)mouseMoved:(NSEvent *)e {
    NSInteger h = [self chipAt:[self convertPoint:e.locationInWindow fromView:nil]];
    if (h != _hover) { _hover = h; self.needsDisplay = YES; }
    NSDictionary *n = h >= 0 ? self.nodes[h] : nil;
    self.toolTip = n ? (isLink(n) ? [NSString stringWithFormat:@"%@\n%@", nodeName(n), n[@"url"]] : nodeName(n)) : nil;
}
- (void)mouseExited:(NSEvent *)e { _hover = -1; self.needsDisplay = YES; }

- (void)mouseDown:(NSEvent *)e {
    NSInteger i = [self chipAt:[self convertPoint:e.locationInWindow fromView:nil]];
    if (i < 0) return;
    NSRect r = _rects[i].rectValue;
    NSDictionary *n = self.nodes[i];
    if (isLink(n)) { [self.delegate openBookmark:n[@"url"]]; return; }
    NSMenu *menu = [self menuFor:children(n)];
    _hover = i;
    [menu popUpMenuPositioningItem:nil atLocation:NSMakePoint(NSMinX(r), NSMaxY(r) + 4) inView:self];
    _hover = -1;
    self.needsDisplay = YES;
}

- (NSMenu *)menuFor:(NSArray<NSDictionary *> *)nodes {
    NSMenu *menu = [NSMenu new];
    menu.autoenablesItems = NO;
    for (NSDictionary *n in nodes) {
        NSString *title = nodeName(n);
        NSMenuItem *mi = [[NSMenuItem alloc] initWithTitle:title.length ? title : @"Untitled" action:nil keyEquivalent:@""];
        if (isFolder(n)) {
            mi.image = [NSImage imageWithSystemSymbolName:@"folder" accessibilityDescription:nil];
            mi.submenu = [self menuFor:children(n)];
        } else {
            mi.action = @selector(openFromMenu:);
            mi.target = self;
            mi.representedObject = n[@"url"];
            mi.toolTip = n[@"url"];
            NSImage *icon = [[self.delegate faviconFor:n[@"url"]] copy] ?: [NSImage imageWithSystemSymbolName:@"globe" accessibilityDescription:nil];
            icon.size = NSMakeSize(16, 16);
            mi.image = icon;
        }
        [menu addItem:mi];
    }
    if (!nodes.count) {
        NSMenuItem *empty = [[NSMenuItem alloc] initWithTitle:@"Empty" action:nil keyEquivalent:@""];
        empty.enabled = NO;
        [menu addItem:empty];
    }
    return menu;
}

- (void)openFromMenu:(NSMenuItem *)mi { [self.delegate openBookmark:mi.representedObject]; }

- (void)drawRect:(NSRect)dirty {
    NSDictionary *ta = self.titleAttrs;
    for (NSUInteger i = 0; i < _rects.count; i++) {
        NSRect r = _rects[i].rectValue;
        if ((NSInteger)i == _hover) {
            [TweakBarLookForView(self).hover setFill];
            [[NSBezierPath bezierPathWithRoundedRect:r xRadius:8 yRadius:8] fill];
        }
        NSRect iconRect = NSMakeRect(NSMinX(r) + 10, NSMidY(r) - 8, 16, 16);
        NSDictionary *n = self.nodes[i];
        NSImage *icon = isLink(n) ? [self.delegate faviconFor:n[@"url"]] : nil;
        if (icon) [icon drawInRect:iconRect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        else [self drawSymbol:isFolder(n) ? @"folder" : @"globe" in:iconRect];
        NSString *name = nodeName(n);
        if (!name.length) continue;
        CGFloat x = NSMaxX(iconRect) + 6, h = [name sizeWithAttributes:ta].height;
        [name drawInRect:NSMakeRect(x, NSMidY(r) - h / 2, NSMaxX(r) - 10 - x, h) withAttributes:ta];
    }
}

- (void)drawSymbol:(NSString *)name in:(NSRect)r {
    NSImage *sym = [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
                    imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:13 weight:NSFontWeightMedium]];
    if (!sym) return;
    NSImage *tinted = [NSImage imageWithSize:sym.size flipped:NO drawingHandler:^BOOL(NSRect dst) {
        [sym drawInRect:dst];
        [NSColor.secondaryLabelColor set];
        NSRectFillUsingOperation(dst, NSCompositingOperationSourceAtop);
        return YES;
    }];
    NSSize s = sym.size;
    [tinted drawInRect:NSMakeRect(NSMidX(r) - s.width / 2, NSMidY(r) - s.height / 2, s.width, s.height)
              fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}

@end

// A mouse wheel scrolls vertically; turn that into horizontal for the one-row strip.
// Trackpad swipes (precise deltas) go to NSScrollView as-is for momentum and bounce.
@interface TweakHScrollView : NSScrollView
@end

@implementation TweakHScrollView
- (void)scrollWheel:(NSEvent *)e {
    if (e.hasPreciseScrollingDeltas || fabs(e.scrollingDeltaY) <= fabs(e.scrollingDeltaX)) { [super scrollWheel:e]; return; }
    NSClipView *clip = self.contentView;
    CGFloat maxX = MAX(0, NSWidth(self.documentView.frame) - NSWidth(clip.bounds));
    NSPoint p = clip.bounds.origin;
    p.x = MIN(maxX, MAX(0, p.x - e.scrollingDeltaY * self.horizontalLineScroll));
    [clip scrollToPoint:p];
    [self reflectScrolledClipView:clip];
}
@end

#pragma mark - Panel

@interface TweakCommandPanel : NSPanel
@end

@implementation TweakCommandPanel
- (BOOL)canBecomeKeyWindow { return YES; }
- (BOOL)canBecomeMainWindow { return NO; }
@end

// Near-opaque fill over the blur. The blur alone takes on the page behind it, so a
// white page turned the dark bar light gray and its white text unreadable.
@interface TweakTintView : NSView
@end

@implementation TweakTintView
- (BOOL)isOpaque { return NO; }
- (NSView *)hitTest:(NSPoint)p { return nil; }
- (void)drawRect:(NSRect)r {
    [TweakBarLookForView(self).fill setFill];
    NSRectFillUsingOperation(r, NSCompositingOperationSourceOver);
}
@end

@interface TweakCommandBar : NSObject <NSTextFieldDelegate, NSWindowDelegate, TweakResultsViewDelegate, TweakBookmarkStripDelegate>
@property (nonatomic, strong) TweakCommandPanel *panel;
@property (nonatomic, strong) NSView *container;              // every subview; inside the theme's background
@property (nonatomic, strong) NSVisualEffectView *vibrancy;   // Classic, Dia Warm
@property (nonatomic, strong) NSView *glass;                  // Liquid Glass: NSGlassEffectView (macOS 26+)
@property (nonatomic, strong) NSTextField *field;
@property (nonatomic, strong) NSImageView *fieldIcon;
@property (nonatomic, strong) NSBox *divider;
@property (nonatomic, strong) TweakResultsView *results;
@property (nonatomic, strong) TweakBookmarkStrip *strip;
@property (nonatomic, strong) NSScrollView *stripScroll;
@property (nonatomic, strong) TweakCommandSources *sources;
@property (nonatomic, weak) NSWindow *host;
@property (nonatomic) TweakCommandBarMode mode;
@property (nonatomic, copy) NSString *typed;       // what the user typed (without inline completion)
@property (nonatomic) BOOL suppressCompletion;     // after a deletion
@property (nonatomic, copy) NSString *completionText;   // the field with the inline completion accepted
@property (nonatomic, copy) NSString *completionURL;    // where that goes
@property (nonatomic, copy) NSString *shownQuery;       // the query the listed results belong to
@property (nonatomic) NSInteger keepRow;                // after a ✕ removal: row to stay on, else -1
@property (nonatomic, strong) NSTimer *spaceTimer;      // while shown: follows space switches
@property (nonatomic, copy) NSString *filledURL;        // the page URL ⌘L put in the field
@end

@implementation TweakCommandBar

+ (instancetype)shared {
    static TweakCommandBar *bar;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ bar = [TweakCommandBar new]; });
    return bar;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _sources = [TweakCommandSources new];
    _keepRow = -1;

    _panel = [[TweakCommandPanel alloc] initWithContentRect:NSMakeRect(0, 0, kWidth, kInputHeight)
                                               styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskFullSizeContentView
                                                 backing:NSBackingStoreBuffered defer:YES];
    _panel.opaque = NO;
    _panel.backgroundColor = NSColor.clearColor;
    _panel.hasShadow = YES;
    _panel.level = NSFloatingWindowLevel;
    _panel.delegate = self;
    _panel.releasedWhenClosed = NO;
    _panel.hidesOnDeactivate = YES;

    _vibrancy = [[NSVisualEffectView alloc] initWithFrame:_panel.contentView.bounds];
    _vibrancy.blendingMode = NSVisualEffectBlendingModeBehindWindow;
    _vibrancy.state = NSVisualEffectStateActive;
    _vibrancy.wantsLayer = YES;
    _vibrancy.layer.cornerCurve = kCACornerCurveContinuous;
    _vibrancy.layer.masksToBounds = YES;

    _container = [[NSView alloc] initWithFrame:_panel.contentView.bounds];
    _container.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _container.wantsLayer = YES;
    _container.layer.cornerCurve = kCACornerCurveContinuous;
    _container.layer.masksToBounds = YES;
    _container.layer.borderWidth = 1;

    TweakTintView *tint = [[TweakTintView alloc] initWithFrame:_container.bounds];
    tint.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [_container addSubview:tint];

    _fieldIcon = [[NSImageView alloc] initWithFrame:NSZeroRect];
    _fieldIcon.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:18 weight:NSFontWeightRegular];
    _fieldIcon.contentTintColor = NSColor.secondaryLabelColor;
    [_container addSubview:_fieldIcon];

    _field = [[NSTextField alloc] initWithFrame:NSZeroRect];
    _field.bezeled = NO;
    _field.drawsBackground = NO;
    _field.focusRingType = NSFocusRingTypeNone;
    _field.font = [NSFont systemFontOfSize:22 weight:NSFontWeightMedium];
    _field.placeholderString = @"Search or enter URL";
    _field.cell.scrollable = YES;
    _field.cell.wraps = NO;
    _field.delegate = self;
    [_container addSubview:_field];

    _divider = [[NSBox alloc] initWithFrame:NSZeroRect];
    _divider.boxType = NSBoxSeparator;
    [_container addSubview:_divider];

    _results = [[TweakResultsView alloc] initWithFrame:NSZeroRect];
    _results.delegate = self;
    [_container addSubview:_results];

    _strip = [[TweakBookmarkStrip alloc] initWithFrame:NSZeroRect];
    _strip.delegate = self;
    _stripScroll = [[TweakHScrollView alloc] initWithFrame:NSZeroRect];
    _stripScroll.drawsBackground = NO;
    _stripScroll.hasHorizontalScroller = NO;   // swipe/wheel still scroll; no bar
    _stripScroll.hasVerticalScroller = NO;
    _stripScroll.horizontalScrollElasticity = NSScrollElasticityAllowed;
    _stripScroll.verticalScrollElasticity = NSScrollElasticityNone;
    _stripScroll.documentView = _strip;
    _stripScroll.wantsLayer = YES;
    _stripScroll.layer.mask = [CAGradientLayer layer];
    ((CAGradientLayer *)_stripScroll.layer.mask).startPoint = CGPointMake(0, 0.5);
    ((CAGradientLayer *)_stripScroll.layer.mask).endPoint = CGPointMake(1, 0.5);
    _stripScroll.contentView.postsBoundsChangedNotifications = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(updateStripFade)
        name:NSViewBoundsDidChangeNotification object:_stripScroll.contentView];
    [_container addSubview:_stripScroll];
    return self;
}

#pragma mark Showing

- (void)showInWindow:(NSWindow *)window mode:(TweakCommandBarMode)mode {
    if (!window) return;
    if (self.panel.isVisible) [self close];
    self.host = window;
    self.mode = mode;
    self.panel.appearance = window.effectiveAppearance;
    [self applyTheme];
    [self.sources prepareForWindow:window];
    self.strip.nodes = self.sources.barNodes;
    [self.stripScroll.contentView scrollToPoint:NSZeroPoint];
    [self.stripScroll reflectScrolledClipView:self.stripScroll.contentView];

    NSString *initial = @"";
    if (mode == TweakCommandBarCurrentTab) {
        NSString *u = TweakURLForWindow(window);
        if (u.length && ![u hasPrefix:@"dia://"]) initial = u;
    }
    self.field.stringValue = initial;
    self.typed = initial;
    self.filledURL = initial;
    self.completionText = nil;
    self.completionURL = nil;
    self.shownQuery = nil;
    [self layoutForRows:0];
    [window addChildWindow:self.panel ordered:NSWindowAbove];
    [self.panel makeKeyAndOrderFront:nil];
    [self.panel makeFirstResponder:self.field];
    // The system highlight (e.g. a light accent) under white text was unreadable in dark mode.
    if ([self.field.currentEditor isKindOfClass:NSTextView.class])
        ((NSTextView *)self.field.currentEditor).selectedTextAttributes = @{
            NSBackgroundColorAttributeName: TweakBarLookForView(self.field).hover,
            NSForegroundColorAttributeName: NSColor.labelColor,
        };
    [self.field.currentEditor selectAll:nil];
    // Current-tab mode starts with the URL selected and no list (like Arc's ⌘L).
    if (mode == TweakCommandBarNewTab) [self runQuery];
    else [self showItems:@[]];
    // Dia posts nothing when the space changes (swipe, click, ⌃→), so check while the bar is up.
    // ponytail: 0.15 s poll of one KVC read; switch to a Dia notification if one turns up.
    [self.spaceTimer invalidate];
    __weak typeof(self) weakSelf = self;
    self.spaceTimer = [NSTimer scheduledTimerWithTimeInterval:0.15 repeats:YES block:^(__unused NSTimer *t) {
        [weakSelf followSpace];
    }];
}

- (void)followSpace {
    if (!self.panel.isVisible || !self.host) { [self.spaceTimer invalidate]; return; }
    if (![self.sources reloadIfSpaceChangedInWindow:self.host]) return;
    // ⌘L opened with the old space's page in the field: show the new space's, or Enter would load
    // the old page over it. Leave anything the user has typed.
    if (self.mode == TweakCommandBarCurrentTab && [self.typed isEqualToString:self.filledURL]) {
        NSString *u = TweakURLForWindow(self.host);
        if (!u.length || [u hasPrefix:@"dia://"]) u = @"";
        self.field.stringValue = u;
        self.typed = u;
        self.filledURL = u;
        self.completionText = nil;
        self.completionURL = nil;
        [self.field.currentEditor selectAll:nil];
    }
    self.strip.nodes = self.sources.barNodes;
    [self.stripScroll.contentView scrollToPoint:NSZeroPoint];
    [self.stripScroll reflectScrolledClipView:self.stripScroll.contentView];
    [self updateStripFade];
    if (self.shownQuery) [self runQuery];   // the list showing belongs to the old space
}

// The theme is read on every open, so a change in Settings shows on the next ⌘T.
- (void)applyTheme {
    BOOL dark = [[self.panel.appearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]]
                 isEqualToString:NSAppearanceNameDarkAqua];
    TweakBarLook look = TweakBarLookFor(TweakCommandBarCurrentTheme(), dark);
    NSView *root = self.container;
    if (self.glass && look.material != TweakBarMaterialGlass) [self.glass setValue:nil forKey:@"contentView"];
    if (look.material == TweakBarMaterialGlass) {
        if (!self.glass) {
            self.glass = [[NSClassFromString(@"NSGlassEffectView") alloc] initWithFrame:self.container.frame];
            [self.glass setValue:@0 forKey:@"style"];   // NSGlassEffectViewStyleRegular
        }
        [self.glass setValue:@(look.radius) forKey:@"cornerRadius"];
        [self.glass setValue:(dark ? [NSColor colorWithWhite:0 alpha:0.12] : [NSColor colorWithWhite:1 alpha:0.12]) forKey:@"tintColor"];
        // Re-setting the same contentView after removeFromSuperview is a no-op that leaves it detached.
        if ([self.glass valueForKey:@"contentView"] != self.container) {
            [self.container removeFromSuperview];
            [self.glass setValue:self.container forKey:@"contentView"];
        }
        self.container.frame = self.glass.bounds;
        root = self.glass;
    } else if (look.material == TweakBarMaterialVibrancy) {
        // HUD material is always dark; use the light popover material in light mode so text stays readable.
        self.vibrancy.material = dark ? NSVisualEffectMaterialHUDWindow : NSVisualEffectMaterialPopover;
        self.vibrancy.layer.cornerRadius = look.radius;
        if (self.container.superview != self.vibrancy) {
            [self.container removeFromSuperview];
            self.container.frame = self.vibrancy.bounds;
            [self.vibrancy addSubview:self.container];
        }
        root = self.vibrancy;
    } else if (self.panel.contentView != self.container) {
        [self.container removeFromSuperview];
    }
    if (self.panel.contentView != root) self.panel.contentView = root;
    self.container.layer.cornerRadius = look.radius;
    [self.panel.appearance performAsCurrentDrawingAppearance:^{
        self.container.layer.borderColor = look.border.CGColor;
    }];
    [self.container setNeedsDisplay:YES];
    for (NSView *v in self.container.subviews) v.needsDisplay = YES;
    self.strip.needsDisplay = YES;
}

- (void)layoutForRows:(NSUInteger)rows {
    NSWindow *w = self.host;
    // Centered on the screen, like Spotlight, whatever the window's size or position.
    NSRect wf = (w.screen ?: NSScreen.mainScreen).visibleFrame;
    CGFloat width = MIN(kWidth, NSWidth(wf) - 80);
    CGFloat listH = rows ? rows * kRowHeight + kListInset * 2 : 0;
    CGFloat stripH = self.strip.nodes.count ? kStripHeight : 0;
    CGFloat height = kInputHeight + (rows || stripH ? 1 : 0) + stripH + listH;
    CGFloat top = NSMaxY(wf) - NSHeight(wf) * 0.20;  // about a fifth of the way down
    [self.panel setFrame:NSMakeRect(NSMidX(wf) - width / 2, top - height, width, height) display:YES];

    self.fieldIcon.frame = NSMakeRect(22, height - kInputHeight / 2 - 12, 24, 24);
    self.field.frame = NSMakeRect(58, height - kInputHeight / 2 - 15, width - 58 - 22, 30);
    self.divider.hidden = rows == 0 && stripH == 0;
    self.divider.frame = NSMakeRect(0, height - kInputHeight - 1, width, 1);
    self.stripScroll.hidden = stripH == 0;
    // Inset from the rounded edges; chips fade out at the ends instead of being cut off.
    CGFloat stripW = width - kStripInset * 2;
    self.stripScroll.frame = NSMakeRect(kStripInset, listH, stripW, stripH);
    self.strip.frame = NSMakeRect(0, 0, MAX(self.strip.contentWidth, stripW), stripH);
    [self updateStripFade];
    self.results.frame = NSMakeRect(0, 0, width, listH);
}

// Fade only a side that has chips scrolled past it, so the strip at rest has crisp ends.
- (void)updateStripFade {
    CAGradientLayer *m = (CAGradientLayer *)self.stripScroll.layer.mask;
    NSRect clip = self.stripScroll.contentView.bounds;
    CGFloat w = NSWidth(clip), docW = NSWidth(self.strip.frame);
    if (w <= 0) return;
    CGFloat f = MIN(0.5, kStripFade / w);
    BOOL left = NSMinX(clip) > 1, right = NSMaxX(clip) < docW - 1;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    m.frame = self.stripScroll.layer.bounds;
    CGColorRef on = NSColor.blackColor.CGColor, off = NSColor.clearColor.CGColor;
    m.colors = @[(__bridge id)(left ? off : on), (__bridge id)on, (__bridge id)on, (__bridge id)(right ? off : on)];
    m.locations = @[@0, @(f), @(1 - f), @1];
    [CATransaction commit];
}

- (void)close {
    [self.spaceTimer invalidate];
    [self.host removeChildWindow:self.panel];
    [self.panel orderOut:nil];
    [self.host makeKeyAndOrderFront:nil];
}

- (void)windowDidResignKey:(NSNotification *)n {
    // Clicking outside closes it, like Arc; the window that took key keeps it.
    if (!self.panel.isVisible) return;
    [self.spaceTimer invalidate];
    [self.host removeChildWindow:self.panel];
    [self.panel orderOut:nil];
}

#pragma mark Querying

- (void)runQuery {
    NSString *q = self.typed ?: @"";
    __weak typeof(self) weakSelf = self;
    [self.sources query:q done:^(NSArray<TweakItem *> *items) {
        typeof(self) s = weakSelf;
        if (![s.typed isEqualToString:q]) return;
        s.shownQuery = q;
        [s showItems:items];
        if (s.keepRow >= 0 && items.count) {
            // Stay where the removed row was (or on the row now under the pointer), not back at the top.
            s.results.selected = MIN(s.keepRow, (NSInteger)items.count - 1);
            [s.results refreshHover];
            [s updateFieldIcon];
        }
        s.keepRow = -1;
        [s applyCompletionFrom:items];
    }];
}

- (void)showItems:(NSArray<TweakItem *> *)items {
    self.results.items = items;
    [self layoutForRows:MIN(kMaxRows, items.count)];
    [self updateFieldIcon];
}

- (void)updateFieldIcon {
    TweakItem *top = self.results.selected >= 0 ? self.results.items[self.results.selected] : nil;
    NSImage *img = top ? [self iconForItem:top] : nil;
    // While typing, show the site the field will open: its inline completion, or the address typed.
    if (self.results.selected <= 0) {
        NSString *field = self.field.currentEditor.string.lowercaseString ?: self.field.stringValue.lowercaseString;
        NSString *site = self.completionURL && [field isEqualToString:self.completionText] ? self.completionURL
                       : (TweakLooksLikeAddress(field) ? TweakResolveInput(field) : nil);
        NSImage *favicon = site ? [self.sources faviconFor:site] : nil;
        if (favicon) { self.fieldIcon.image = favicon; return; }
    }
    if (!img || top.kind == TweakItemCommand || top.kind == TweakItemPage)
        img = [NSImage imageWithSystemSymbolName:top ? top.symbol : @"magnifyingglass" accessibilityDescription:nil];
    self.fieldIcon.image = img;
}

// Inline completion: "git" -> "git|hub.com" with the suffix selected.
- (void)applyCompletionFrom:(NSArray<TweakItem *> *)items {
    if (self.suppressCompletion) return;
    NSString *url = nil;
    NSString *host = [self.sources completionFor:self.typed inItems:items url:&url];
    NSText *editor = self.field.currentEditor;
    if (!host || !editor || ![editor.string isEqualToString:self.typed]) return;
    self.completionText = host;
    self.completionURL = url;
    NSString *suffix = [host substringFromIndex:self.typed.length];
    editor.string = [self.typed stringByAppendingString:suffix];
    editor.selectedRange = NSMakeRange(self.typed.length, suffix.length);
    [self updateFieldIcon];
}

- (void)controlTextDidChange:(NSNotification *)n {
    NSString *now = self.field.stringValue;
    // Deleting shouldn't immediately re-complete what was just removed.
    self.suppressCompletion = now.length <= self.typed.length && [self.typed hasPrefix:now];
    self.typed = now;
    [self runQuery];
}

- (BOOL)control:(NSControl *)c textView:(NSTextView *)tv doCommandBySelector:(SEL)sel {
    NSInteger n = self.results.items.count;
    if (sel == @selector(moveDown:) || sel == @selector(moveUp:)) {
        if (!n) return YES;
        NSInteger s = self.results.selected + (sel == @selector(moveDown:) ? 1 : -1);
        self.results.selected = (s + n) % n;
        [self updateFieldIcon];
        return YES;
    }
    if (sel == @selector(insertTab:)) {  // accept the inline completion
        tv.selectedRange = NSMakeRange(tv.string.length, 0);
        self.typed = tv.string;
        [self runQuery];
        return YES;
    }
    if (sel == @selector(insertNewline:)) {
        BOOL newTab = (NSApp.currentEvent.modifierFlags & NSEventModifierFlagCommand) != 0;
        // An inline completion is showing and the top row is still selected: go to it.
        BOOL completed = ![tv.string isEqualToString:self.typed] && self.results.selected == 0;
        // Results for what's typed haven't arrived yet: the listed rows are for older text.
        BOOL stale = ![self.shownQuery isEqualToString:self.typed];
        [self activateRow:completed || stale ? -1 : self.results.selected forceNewTab:newTab];
        return YES;
    }
    if (sel == @selector(cancelOperation:)) { [self close]; return YES; }
    return NO;
}

#pragma mark Activation

- (void)resultsView:(TweakResultsView *)v activate:(NSInteger)row { [self activateRow:row forceNewTab:NO]; }

- (void)resultsView:(TweakResultsView *)v remove:(NSInteger)row {
    [self.sources hideSuggestion:v.items[row].url];
    // Drop an inline completion that may have come from the removed page, then re-rank.
    NSText *ed = self.field.currentEditor;
    if (ed && ![ed.string isEqualToString:self.typed]) {
        ed.string = self.typed;
        ed.selectedRange = NSMakeRange(self.typed.length, 0);
    }
    self.completionText = nil;
    self.completionURL = nil;
    self.suppressCompletion = YES;
    self.keepRow = row;
    [self runQuery];
}

- (void)activateRow:(NSInteger)row forceNewTab:(BOOL)forceNewTab {
    NSWindow *w = self.host;
    TweakItem *it = row >= 0 && row < (NSInteger)self.results.items.count ? self.results.items[row] : nil;
    NSString *typedText = self.field.stringValue, *query = self.typed;
    [self close];
    if (!it) {
        // Nothing listed (e.g. ⌘L with the URL untouched): treat the field as an address/search.
        // A "!" tab/bookmark query with no match searches the words, not "!words".
        NSString *t = [typedText hasPrefix:@"!"] ? [[typedText substringFromIndex:1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet] : typedText;
        if (!t.length) return;
        it = [TweakItem new];
        it.kind = TweakItemURL;
        it.url = TweakResolveURL(t) ?: [self.sources searchURLFor:t];  // the user's search engine, not Google
    }
    // An inline completion, accepted or not, goes where its page was (keeping http and the port).
    BOOL completion = self.completionURL && [typedText.lowercaseString isEqualToString:self.completionText];
    switch (it.kind) {
        case TweakItemCommand: {
            NSMenuItem *m = it.menuItem;
            dispatch_async(dispatch_get_main_queue(), ^{ [NSApp sendAction:m.action to:m.target from:m]; });
            break;
        }
        case TweakItemTab:
            TweakFocusTab(it.windowId, it.tabId);
            break;
        default: {
            NSString *url = it.url;
            // The URL row reflects what's in the field, including an accepted completion.
            if (it.kind == TweakItemURL && ![typedText isEqualToString:it.title])
                url = TweakResolveURL(typedText) ?: [self.sources searchURLFor:typedText];
            if (it.kind == TweakItemURL && completion) url = self.completionURL;
            // A Search row clicked before its results refreshed searches what's typed now (without the completion).
            if (it.kind == TweakItemSearch && ![query isEqualToString:it.title]) url = [self.sources searchURLFor:query];
            if (!url) return;
            if (self.mode == TweakCommandBarNewTab || forceNewTab) TweakOpenInNewTab(w, url);
            else TweakNavigateWindow(w, url);
        }
    }
}

// Bookmarks always open in a new tab, whatever the mode, so the page you're on stays put.
- (void)openBookmark:(NSString *)url {
    NSWindow *w = self.host;
    [self close];
    if (url.length) TweakOpenInNewTab(w, url);
}

- (NSImage *)faviconFor:(NSString *)url { return [self.sources faviconFor:url]; }

- (NSImage *)iconForItem:(TweakItem *)item {
    if (item.kind == TweakItemCommand || item.kind == TweakItemPage || item.kind == TweakItemSearch) return nil;
    return [self.sources faviconFor:item.url];
}

@end

#pragma mark - Public

BOOL TweakCommandBarShow(NSWindow *window, BOOL newTab) {
    if (!window || ![NSStringFromClass(window.class) isEqualToString:@"Window.PlatformWindow"]) return NO;
    [[TweakCommandBar shared] showInWindow:window mode:newTab ? TweakCommandBarNewTab : TweakCommandBarCurrentTab];
    return YES;
}
