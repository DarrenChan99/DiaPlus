// Dev tool: renders README screenshots of the command bar and the Settings pane
// from the real view code, with generic demo content (no personal data, no
// third-party logos). Output: <dir>/commandbar.png, <dir>/settings.png (2x), and the
// theme review set: <dir>/themes/{classic,liquid-glass,solid,dia-warm}-{dark,light}.png
// and <dir>/themes/settings.png; the ideas mockups: <dir>/ideas/*.png.
//
//   clang -fobjc-arc -framework AppKit -framework QuartzCore -lsqlite3 \
//     tools/screenshots/shots.m $(ls src/*.m | grep -v DayPatch.m) -o build/shots && build/shots build/shots-out
#import <AppKit/AppKit.h>
#import <CoreImage/CoreImage.h>
#import "../../src/CommandSources.h"
#import "../../src/Common.h"

static NSImage *letterIcon(NSString *letter, NSColor *color) {
    return [NSImage imageWithSize:NSMakeSize(20, 20) flipped:NO drawingHandler:^BOOL(NSRect r) {
        [color setFill];
        [[NSBezierPath bezierPathWithRoundedRect:r xRadius:5 yRadius:5] fill];
        NSDictionary *a = @{NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightBold], NSForegroundColorAttributeName: NSColor.whiteColor};
        NSSize s = [letter sizeWithAttributes:a];
        [letter drawAtPoint:NSMakePoint(NSMidX(r) - s.width / 2, NSMidY(r) - s.height / 2) withAttributes:a];
        return YES;
    }];
}

@interface DemoDelegate : NSObject
@property (nonatomic, strong) NSDictionary<NSString *, NSImage *> *icons;
@end
@implementation DemoDelegate
- (NSImage *)iconForItem:(TweakItem *)item { return item.url ? self.icons[item.url] : nil; }
- (void)resultsView:(id)v activate:(NSInteger)row {}
- (NSImage *)faviconFor:(NSString *)url { return self.icons[url]; }
- (void)openBookmark:(NSString *)url {}
@end

static TweakItem *item(TweakItemKind kind, NSString *title, NSString *detail, NSString *url, NSString *symbol) {
    TweakItem *i = [TweakItem new];
    i.kind = kind; i.title = title; i.detail = detail; i.url = url; i.symbol = symbol;
    return i;
}

@interface BarBackground : NSView
@end
@implementation BarBackground
- (BOOL)isFlipped { return YES; }
- (void)drawRect:(NSRect)r {
    NSBezierPath *p = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 0.5, 0.5) xRadius:16 yRadius:16];
    [[NSColor colorWithSRGBRed:0.12 green:0.12 blue:0.13 alpha:0.97] setFill]; [p fill];
    [[NSColor colorWithWhite:1 alpha:0.12] setStroke]; p.lineWidth = 1; [p stroke];
}
@end

static void writePNG(NSView *v, NSString *path) {
    NSBitmapImageRep *rep = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
    // Render at 2x for crisp README images.
    rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)NSWidth(v.bounds) * 2 pixelsHigh:(NSInteger)NSHeight(v.bounds) * 2
                                               bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    rep.size = v.bounds.size;
    [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
    [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES];
}

static void commandBar(NSString *dir) {
    NSArray *items = @[
        item(TweakItemCommand, @"Settings", @"⌘,", nil, @"gearshape"),
        item(TweakItemSearch, @"set", @"Search Google", @"https://www.google.com/search?q=set", @"magnifyingglass"),
        item(TweakItemTab, @"Settings · Project board", @"Switch to Tab", @"https://board.example.com/settings", @"square.on.square"),
        item(TweakItemHistory, @"Account settings", nil, @"https://example.com/account/settings", @"globe"),
        item(TweakItemPage, @"Site Settings", nil, @"chrome://settings/content", @"slider.horizontal.3"),
        item(TweakItemHistory, @"Settings reference", nil, @"https://docs.example.org/reference/settings", @"globe"),
    ];
    DemoDelegate *del = [DemoDelegate new];
    del.icons = @{
        @"https://board.example.com/settings": letterIcon(@"P", [NSColor colorWithSRGBRed:0.36 green:0.47 blue:0.98 alpha:1]),
        @"https://example.com/account/settings": letterIcon(@"E", [NSColor colorWithSRGBRed:0.95 green:0.55 blue:0.25 alpha:1]),
        @"https://docs.example.org/reference/settings": letterIcon(@"D", [NSColor colorWithSRGBRed:0.20 green:0.70 blue:0.55 alpha:1]),
    };

    CGFloat width = 760, input = 64, rows = items.count * 44 + 16;
    BarBackground *bar = [[BarBackground alloc] initWithFrame:NSMakeRect(0, 0, width, input + 1 + rows)];
    bar.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];

    NSImageView *icon = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:@"gearshape" accessibilityDescription:nil]];
    icon.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:18 weight:NSFontWeightRegular];
    icon.contentTintColor = NSColor.secondaryLabelColor;
    icon.frame = NSMakeRect(22, input / 2 - 12, 24, 24);
    [bar addSubview:icon];

    NSTextField *field = [NSTextField labelWithString:@""];
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:@"set"
        attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:22 weight:NSFontWeightMedium], NSForegroundColorAttributeName: NSColor.labelColor}];
    field.attributedStringValue = text;
    field.frame = NSMakeRect(58, input / 2 - 14, 200, 30);
    [bar addSubview:field];
    NSBox *caret = [[NSBox alloc] initWithFrame:NSMakeRect(58 + [text size].width + 2, input / 2 - 12, 2, 26)];
    caret.boxType = NSBoxCustom; caret.borderWidth = 0; caret.fillColor = NSColor.controlAccentColor;
    [bar addSubview:caret];

    NSBox *divider = [[NSBox alloc] initWithFrame:NSMakeRect(0, input, width, 1)];
    divider.boxType = NSBoxSeparator;
    [bar addSubview:divider];

    NSView *results = [[NSClassFromString(@"TweakResultsView") alloc] initWithFrame:NSMakeRect(0, input + 1, width, rows)];
    [results setValue:del forKey:@"delegate"];
    [results setValue:items forKey:@"items"];
    [bar addSubview:results];

    writePNG(bar, [dir stringByAppendingPathComponent:@"commandbar.png"]);
}

#pragma mark - Themes

static NSBitmapImageRep *rep2x(NSSize size) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)size.width * 2 pixelsHigh:(NSInteger)size.height * 2
                                               bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    rep.size = size;
    return rep;
}

static NSImage *snapshot(NSView *v) {
    NSBitmapImageRep *rep = rep2x(v.bounds.size);
    [v cacheDisplayInRect:v.bounds toBitmapImageRep:rep];
    NSImage *img = [[NSImage alloc] initWithSize:v.bounds.size];
    [img addRepresentation:rep];
    return img;
}

static NSBitmapImageRep *drawn(NSSize size, void (^draw)(void)) {
    NSBitmapImageRep *rep = rep2x(size);
    NSGraphicsContext *ctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = ctx;
    draw();
    [NSGraphicsContext restoreGraphicsState];
    return rep;
}

static NSColor *rgb(CGFloat r, CGFloat g, CGFloat b, CGFloat a) { return [NSColor colorWithSRGBRed:r green:g blue:b alpha:a]; }

// A generic article page: nav bar, colorful hero, headline, text lines, thumbnails.
static void drawPage(NSRect r, BOOL dark) {
    [(dark ? rgb(0.07, 0.07, 0.08, 1) : NSColor.whiteColor) setFill]; [NSBezierPath fillRect:r];
    NSColor *ink = dark ? [NSColor colorWithWhite:1 alpha:0.85] : [NSColor colorWithWhite:0.1 alpha:1];
    NSColor *line = dark ? [NSColor colorWithWhite:1 alpha:0.14] : [NSColor colorWithWhite:0 alpha:0.10];
    CGFloat top = NSMaxY(r);
    [(dark ? rgb(0.11, 0.11, 0.13, 1) : rgb(0.97, 0.97, 0.98, 1)) setFill]; [NSBezierPath fillRect:NSMakeRect(0, top - 56, NSWidth(r), 56)];
    [@"Field Notes" drawAtPoint:NSMakePoint(40, top - 38) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:18 weight:NSFontWeightBold], NSForegroundColorAttributeName: ink}];
    for (int i = 0; i < 4; i++) {
        [line setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(NSWidth(r) - 380 + i * 86, top - 34, 66, 12) xRadius:6 yRadius:6] fill];
    }
    NSRect hero = NSMakeRect(40, top - 330, NSWidth(r) - 80, 250);
    NSGradient *g = [[NSGradient alloc] initWithColors:@[rgb(0.98, 0.45, 0.30, 1), rgb(0.85, 0.30, 0.60, 1), rgb(0.30, 0.40, 0.95, 1), rgb(0.15, 0.75, 0.70, 1)]];
    [g drawInBezierPath:[NSBezierPath bezierPathWithRoundedRect:hero xRadius:14 yRadius:14] angle:-20];
    [[NSColor colorWithWhite:1 alpha:0.9] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(NSMaxX(hero) - 230, NSMinY(hero) + 40, 160, 160)] fill];
    [@"Notes on building small tools" drawAtPoint:NSMakePoint(40, top - 388) withAttributes:@{NSFontAttributeName: [NSFont systemFontOfSize:30 weight:NSFontWeightBold], NSForegroundColorAttributeName: ink}];
    for (int i = 0; i < 9; i++) {
        [line setFill];
        CGFloat w = (i % 3 == 2 ? 0.55 : 0.9) * (NSWidth(r) - 340);
        [NSBezierPath fillRect:NSMakeRect(40, top - 430 - i * 24, w, 10)];
    }
    NSArray *thumbs = @[rgb(0.95, 0.75, 0.25, 1), rgb(0.35, 0.70, 0.45, 1), rgb(0.40, 0.55, 0.95, 1)];
    for (int i = 0; i < 3; i++) {
        [thumbs[i] setFill];
        [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(NSWidth(r) - 260, top - 470 - i * 80, 220, 64) xRadius:10 yRadius:10] fill];
    }
}

static NSImage *blurred(NSBitmapImageRep *page, NSRect crop, CGFloat radius, CGFloat saturation) {
    CIImage *ci = [[CIImage alloc] initWithBitmapImageRep:page];
    CIFilter *blur = [CIFilter filterWithName:@"CIGaussianBlur"];
    [blur setValue:ci.imageByClampingToExtent forKey:kCIInputImageKey];
    [blur setValue:@(radius * 2) forKey:kCIInputRadiusKey];   // the page is 2x
    CIFilter *color = [CIFilter filterWithName:@"CIColorControls"];
    [color setValue:blur.outputImage forKey:kCIInputImageKey];
    [color setValue:@(saturation) forKey:kCIInputSaturationKey];
    CIImage *out = [[color.outputImage imageByCroppingToRect:CGRectMake(NSMinX(crop) * 2, NSMinY(crop) * 2, NSWidth(crop) * 2, NSHeight(crop) * 2)]
                    imageByApplyingTransform:CGAffineTransformMakeTranslation(-NSMinX(crop) * 2, -NSMinY(crop) * 2)];
    NSCIImageRep *rep = [NSCIImageRep imageRepWithCIImage:out];
    NSImage *img = [[NSImage alloc] initWithSize:crop.size];
    [img addRepresentation:rep];
    return img;
}

@interface FlippedView : NSView
@end
@implementation FlippedView
- (BOOL)isFlipped { return YES; }
@end

static DemoDelegate *demoDelegate(void) {
    DemoDelegate *del = [DemoDelegate new];
    del.icons = @{
        @"https://board.example.com/settings": letterIcon(@"P", rgb(0.36, 0.47, 0.98, 1)),
        @"https://example.com/account/settings": letterIcon(@"E", rgb(0.95, 0.55, 0.25, 1)),
        @"https://docs.example.org/reference/settings": letterIcon(@"D", rgb(0.20, 0.70, 0.55, 1)),
        @"https://mail.example.com/": letterIcon(@"M", rgb(0.85, 0.30, 0.35, 1)),
        @"https://calendar.example.com/": letterIcon(@"C", rgb(0.30, 0.60, 0.95, 1)),
        @"https://news.example.net/": letterIcon(@"N", rgb(0.55, 0.40, 0.90, 1)),
        @"https://code.example.dev/": letterIcon(@"G", rgb(0.25, 0.25, 0.28, 1)),
    };
    return del;
}

static NSArray<NSDictionary *> *demoBookmarks(void) {
    return @[@{@"type": @"url", @"name": @"Mail", @"url": @"https://mail.example.com/"},
             @{@"type": @"url", @"name": @"Calendar", @"url": @"https://calendar.example.com/"},
             @{@"type": @"url", @"name": @"Board", @"url": @"https://board.example.com/settings"},
             @{@"type": @"folder", @"name": @"Reading", @"children": @[]},
             @{@"type": @"url", @"name": @"News", @"url": @"https://news.example.net/"},
             @{@"type": @"url", @"name": @"Code", @"url": @"https://code.example.dev/"},
             @{@"type": @"folder", @"name": @"Projects", @"children": @[]}];
}

// The bar's contents (field, bookmarks strip, results) built from the real views, unclipped and
// with no material: the caller composites it over a stand-in for the blur.
static NSView *barContents(NSString *typed, NSString *iconSymbol, NSArray<TweakItem *> *items, NSInteger selected, DemoDelegate *del, BOOL strip) {
    CGFloat width = 760, input = 64, stripH = strip ? 44 : 0, rows = items.count * 44 + 16;
    FlippedView *bar = [[FlippedView alloc] initWithFrame:NSMakeRect(0, 0, width, input + 1 + stripH + rows)];
    NSView *tint = [[NSClassFromString(@"TweakTintView") alloc] initWithFrame:bar.bounds];
    [bar addSubview:tint];

    NSImageView *icon = [NSImageView imageViewWithImage:[NSImage imageWithSystemSymbolName:iconSymbol accessibilityDescription:nil]];
    icon.symbolConfiguration = [NSImageSymbolConfiguration configurationWithPointSize:18 weight:NSFontWeightRegular];
    icon.contentTintColor = NSColor.secondaryLabelColor;
    icon.frame = NSMakeRect(22, input / 2 - 12, 24, 24);
    [bar addSubview:icon];
    NSDictionary *fa = @{NSFontAttributeName: [NSFont systemFontOfSize:22 weight:NSFontWeightMedium], NSForegroundColorAttributeName: NSColor.labelColor};
    NSTextField *field = [NSTextField labelWithString:@""];
    field.attributedStringValue = typed.length ? [[NSAttributedString alloc] initWithString:typed attributes:fa]
        : [[NSAttributedString alloc] initWithString:@"Search or enter URL" attributes:@{NSFontAttributeName: fa[NSFontAttributeName], NSForegroundColorAttributeName: NSColor.placeholderTextColor}];
    field.frame = NSMakeRect(58, input / 2 - 14, 600, 30);
    [bar addSubview:field];
    NSBox *caret = [[NSBox alloc] initWithFrame:NSMakeRect(58 + [typed sizeWithAttributes:fa].width + 2, input / 2 - 12, 2, 26)];
    caret.boxType = NSBoxCustom; caret.borderWidth = 0; caret.fillColor = NSColor.controlAccentColor;
    [bar addSubview:caret];
    NSBox *divider = [[NSBox alloc] initWithFrame:NSMakeRect(0, input, width, 1)];
    divider.boxType = NSBoxSeparator;
    [bar addSubview:divider];
    if (strip) {
        NSView *s = [[NSClassFromString(@"TweakBookmarkStrip") alloc] initWithFrame:NSMakeRect(0, input + 1, width, stripH)];
        [s setValue:del forKey:@"delegate"];
        [s setValue:demoBookmarks() forKey:@"nodes"];
        [bar addSubview:s];
    }
    NSView *results = [[NSClassFromString(@"TweakResultsView") alloc] initWithFrame:NSMakeRect(0, input + 1 + stripH, width, rows)];
    [results setValue:del forKey:@"delegate"];
    [results setValue:items forKey:@"items"];
    [results setValue:@(selected) forKey:@"selected"];
    [bar addSubview:results];
    return bar;
}

// The bar over a sample page, with the theme's material approximated: offscreen rendering
// can't capture real vibrancy or Liquid Glass, so the page under the bar is blurred instead.
static void writeOverPage(NSView *bar, BOOL dark, TweakBarLook look, NSString *path) {
    NSSize size = NSMakeSize(900, NSHeight(bar.bounds) + 150);
    NSBitmapImageRep *page = drawn(size, ^{ drawPage(NSMakeRect(0, 0, size.width, size.height), dark); });
    NSImage *barImage = snapshot(bar);
    NSRect r = NSMakeRect(70, size.height - 70 - NSHeight(bar.bounds), NSWidth(bar.bounds), NSHeight(bar.bounds));
    NSImage *under = look.material == TweakBarMaterialNone ? nil
        : look.material == TweakBarMaterialGlass ? blurred(page, r, 7, 1.5) : blurred(page, r, 28, 1.2);
    NSBitmapImageRep *out = drawn(size, ^{
        [page drawInRect:NSMakeRect(0, 0, size.width, size.height)];
        NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:r xRadius:look.radius yRadius:look.radius];
        [NSGraphicsContext saveGraphicsState];
        NSShadow *sh = [NSShadow new];
        sh.shadowColor = [NSColor colorWithWhite:0 alpha:dark ? 0.55 : 0.28];
        sh.shadowBlurRadius = 36; sh.shadowOffset = NSMakeSize(0, -14);
        [sh set];
        [NSColor.blackColor setFill]; [shape fill];
        [NSGraphicsContext restoreGraphicsState];
        [NSGraphicsContext saveGraphicsState];
        [shape addClip];
        if (under) [under drawInRect:r];
        else { [NSColor.blackColor setFill]; NSRectFill(r); }
        [barImage drawInRect:r];
        if (look.material == TweakBarMaterialGlass) {
            // Liquid Glass's specular edge: brighter along the top.
            NSGradient *edge = [[NSGradient alloc] initWithStartingColor:[NSColor colorWithWhite:1 alpha:0.35] endingColor:[NSColor colorWithWhite:1 alpha:0]];
            [edge drawInRect:NSMakeRect(NSMinX(r), NSMaxY(r) - 18, NSWidth(r), 18) angle:-90];
        }
        [NSGraphicsContext restoreGraphicsState];
        NSBezierPath *rim = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, 0.5, 0.5) xRadius:look.radius - 0.5 yRadius:look.radius - 0.5];
        [bar.effectiveAppearance performAsCurrentDrawingAppearance:^{ [look.border setStroke]; }];
        rim.lineWidth = 1; [rim stroke];
    });
    [[out representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:path atomically:YES];
}

static NSArray<TweakItem *> *demoResults(void) {
    return @[
        item(TweakItemCommand, @"Settings", @"⌘,", nil, @"gearshape"),
        item(TweakItemSearch, @"set", @"Search Google", @"https://www.google.com/search?q=set", @"magnifyingglass"),
        item(TweakItemTab, @"Settings · Project board", @"Switch to Tab", @"https://board.example.com/settings", @"square.on.square"),
        item(TweakItemHistory, @"Account settings", nil, @"https://example.com/account/settings", @"globe"),
        item(TweakItemPage, @"Site Settings", nil, @"chrome://settings/content", @"slider.horizontal.3"),
        item(TweakItemHistory, @"Settings reference", nil, @"https://docs.example.org/reference/settings", @"globe"),
    ];
}

static void themes(NSString *dir) {
    NSString *out = [dir stringByAppendingPathComponent:@"themes"];
    [NSFileManager.defaultManager createDirectoryAtPath:out withIntermediateDirectories:YES attributes:nil error:nil];
    NSArray *names = @[@"classic", @"liquid-glass", @"solid", @"dia-warm"];
    DemoDelegate *del = demoDelegate();
    for (NSInteger t = 0; t < 4; t++)
        for (NSNumber *darkN in @[@YES, @NO]) {
            BOOL dark = darkN.boolValue;
            [NSUserDefaults.standardUserDefaults setInteger:t forKey:TweakKeyCommandBarTheme];
            NSAppearance *ap = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua : NSAppearanceNameAqua];
            [ap performAsCurrentDrawingAppearance:^{
                // Selection on the tab row, so the selected chip and text show too.
                NSView *bar = barContents(@"set", @"gearshape", demoResults(), 2, del, YES);
                bar.appearance = ap;
                writeOverPage(bar, dark, TweakBarLookFor(t, dark),
                              [out stringByAppendingPathComponent:[NSString stringWithFormat:@"%@-%@.png", names[t], dark ? @"dark" : @"light"]]);
            }];
        }
    [NSUserDefaults.standardUserDefaults removeObjectForKey:TweakKeyCommandBarTheme];
}

#pragma mark - Ideas

@interface DrawView : FlippedView
@property (nonatomic, copy) void (^draw)(void);
@end
@implementation DrawView
- (void)drawRect:(NSRect)r { if (self.draw) self.draw(); }
@end

static TweakItem *labeled(NSString *title, NSString *label, NSString *url, NSString *symbol) {
    return item(TweakItemSearch, title, label, url, symbol);   // a Search row draws "title — label"
}

// Row r of the results list, in bar coordinates.
static NSRect rowRect(NSView *bar, BOOL strip, NSInteger r) {
    return NSMakeRect(8, 64 + 1 + (strip ? 44 : 0) + 8 + r * 44, NSWidth(bar.bounds) - 16, 44);
}

// Draws `draw` over the bar, plus a key hint in a footer grown below the rows.
static void overlay(NSView *bar, NSString *hintText, void (^draw)(void)) {
    if (hintText) {
        NSRect f = bar.frame;
        f.size.height += 30;   // the bar is flipped, so the rows stay put
        bar.frame = f;
        bar.subviews.firstObject.frame = bar.bounds;   // the tint
    }
    DrawView *v = [[DrawView alloc] initWithFrame:bar.bounds];
    v.draw = ^{
        draw();
        if (!hintText) return;
        NSDictionary *a = @{NSFontAttributeName: [NSFont systemFontOfSize:12 weight:NSFontWeightMedium], NSForegroundColorAttributeName: NSColor.secondaryLabelColor};
        NSSize s = [hintText sizeWithAttributes:a];
        [hintText drawAtPoint:NSMakePoint(NSWidth(bar.bounds) - 22 - s.width, NSHeight(bar.bounds) - 28) withAttributes:a];
    };
    [bar addSubview:v];
}

// Makes room for a token at the start of the field: moves the typed text and caret right.
static void shiftField(NSView *bar, CGFloat dx) {
    for (NSInteger i = 2; i <= 3; i++) {   // field, caret (after tint, icon)
        NSView *v = bar.subviews[i];
        v.frame = NSOffsetRect(v.frame, dx, 0);
    }
}

static void pill(NSString *text, NSRect r, NSColor *fill, NSColor *ink, CGFloat size) {
    [fill setFill];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:NSHeight(r) / 2 yRadius:NSHeight(r) / 2] fill];
    NSDictionary *a = @{NSFontAttributeName: [NSFont systemFontOfSize:size weight:NSFontWeightMedium], NSForegroundColorAttributeName: ink};
    NSSize s = [text sizeWithAttributes:a];
    [text drawAtPoint:NSMakePoint(NSMidX(r) - s.width / 2, NSMidY(r) - s.height / 2) withAttributes:a];
}

static void symbolAt(NSString *name, NSRect r, NSColor *tint, CGFloat size) {
    NSImage *sym = [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
                    imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:NSFontWeightSemibold]];
    NSImage *tinted = [NSImage imageWithSize:sym.size flipped:NO drawingHandler:^BOOL(NSRect dst) {
        [sym drawInRect:dst]; [tint set]; NSRectFillUsingOperation(dst, NSCompositingOperationSourceAtop); return YES;
    }];
    [tinted drawInRect:NSMakeRect(NSMidX(r) - sym.size.width / 2, NSMidY(r) - sym.size.height / 2, sym.size.width, sym.size.height)
              fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}

static void ideas(NSString *dir) {
    NSString *out = [dir stringByAppendingPathComponent:@"ideas"];
    [NSFileManager.defaultManager createDirectoryAtPath:out withIntermediateDirectories:YES attributes:nil error:nil];
    [NSUserDefaults.standardUserDefaults setInteger:TweakCommandBarThemeClassic forKey:TweakKeyCommandBarTheme];
    NSAppearance *ap = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    DemoDelegate *del = demoDelegate();
    NSMutableDictionary *icons = [del.icons mutableCopy];
    icons[@"https://video.example.com/"] = letterIcon(@"V", rgb(0.90, 0.20, 0.20, 1));
    icons[@"https://docs.example.org/q3-planning"] = letterIcon(@"D", rgb(0.20, 0.70, 0.55, 1));
    icons[@"https://board.example.com/sprint-14"] = icons[@"https://board.example.com/settings"];
    icons[@"https://board.example.com/roadmap"] = icons[@"https://board.example.com/settings"];
    icons[@"https://board.example.com/roadmap#dup"] = icons[@"https://board.example.com/settings"];
    del.icons = icons;
    NSColor *subtle = [NSColor colorWithWhite:1 alpha:0.12], *ink = [NSColor colorWithWhite:1 alpha:0.85];
    void (^write)(NSView *, NSString *) = ^(NSView *bar, NSString *name) {
        bar.appearance = ap;
        writeOverPage(bar, YES, TweakBarLookFor(TweakCommandBarThemeClassic, YES), [out stringByAppendingPathComponent:name]);
    };
    [ap performAsCurrentDrawingAppearance:^{
        // 1. Close tabs from the results.
        NSArray *closeItems = @[
            item(TweakItemTab, @"Roadmap · Project board", @"Switch to Tab", @"https://board.example.com/roadmap", @"square.on.square"),
            item(TweakItemTab, @"Sprint 14 · Project board", @"Switch to Tab", @"https://board.example.com/sprint-14", @"square.on.square"),
            item(TweakItemTab, @"Roadmap · Project board", @"Switch to Tab", @"https://board.example.com/roadmap#dup", @"square.on.square"),
            item(TweakItemCommand, @"Close 3 tabs from board.example.com", @"", nil, @"xmark.square"),
            item(TweakItemCommand, @"Close duplicate tabs (1)", @"", nil, @"square.on.square.dashed"),
            item(TweakItemSearch, @"board", @"Search Google", @"https://www.google.com/search?q=board", @"magnifyingglass"),
        ];
        NSView *bar = barContents(@"board", @"square.on.square", closeItems, 0, del, NO);
        overlay(bar, @"⌘⌫ close tab   ⇧⌘⌫ close all from site", ^{
            NSDictionary *sel = @{NSFontAttributeName: [NSFont systemFontOfSize:15 weight:NSFontWeightMedium]};
            NSDictionary *reg = @{NSFontAttributeName: [NSFont systemFontOfSize:15 weight:NSFontWeightRegular]};
            for (NSInteger r = 0; r < 3; r++) {
                NSRect row = rowRect(bar, NO, r);
                CGFloat labelW = [@"Switch to Tab" sizeWithAttributes:r == 0 ? sel : reg].width;
                CGFloat chipX = NSMaxX(row) - 16 - 28 + 4;
                NSRect x = NSMakeRect(chipX - 12 - labelW - 12 - 28, NSMidY(row) - 14, 28, 28);
                [(r == 0 ? [NSColor colorWithWhite:1 alpha:0.18] : subtle) setFill];
                [[NSBezierPath bezierPathWithRoundedRect:x xRadius:7 yRadius:7] fill];
                symbolAt(@"xmark", x, r == 0 ? NSColor.whiteColor : NSColor.secondaryLabelColor, 12);
            }
            pill(@"duplicate", NSMakeRect(300, NSMidY(rowRect(bar, NO, 2)) - 10, 74, 20), [NSColor colorWithSRGBRed:0.95 green:0.6 blue:0.2 alpha:0.25], [NSColor colorWithSRGBRed:1 green:0.75 blue:0.4 alpha:1], 11);});
        write(bar, @"close-tabs.png");

        // 2. Smarter empty state.
        NSArray *empty = @[
            labeled(@"Mail", @"Usually open around 9 AM", @"https://mail.example.com/", @"globe"),
            labeled(@"Calendar", @"Usually open around 9 AM", @"https://calendar.example.com/", @"globe"),
            labeled(@"Q3 planning", @"Closed 4 minutes ago · ⌘⇧T", @"https://docs.example.org/q3-planning", @"arrow.uturn.backward"),
            labeled(@"Sprint 14 · Project board", @"Not opened in 9 days", @"https://board.example.com/sprint-14", @"moon.zzz"),
            labeled(@"report-final.pdf", @"Downloaded 2 minutes ago · 2.4 MB", nil, @"doc.richtext"),
        ];
        bar = barContents(@"", @"magnifyingglass", empty, 0, del, YES);
        overlay(bar, @"Suggestions for this space · Robotics", ^{
            NSRect stale = rowRect(bar, YES, 3);
            pill(@"Close", NSMakeRect(NSMaxX(stale) - 16 - 64, NSMidY(stale) - 13, 64, 26), subtle, ink, 13);
            NSRect dl = rowRect(bar, YES, 4);
            pill(@"Show in Finder", NSMakeRect(NSMaxX(dl) - 16 - 120, NSMidY(dl) - 13, 120, 26), subtle, ink, 13);});
        write(bar, @"empty-state.png");

        // 3a. Keyword prefixes from the space's search engines.
        NSArray *kw = @[
            labeled(@"cats", @"Search Video", @"https://video.example.com/", @"magnifyingglass"),
            item(TweakItemHistory, @"Cats compilation, part 2", nil, @"https://video.example.com/watch?v=cats2", @"globe"),
            item(TweakItemSearch, @"yt cats", @"Search Google", @"https://www.google.com/search?q=yt+cats", @"magnifyingglass"),
        ];
        bar = barContents(@"cats", @"magnifyingglass", kw, 0, del, NO);
        shiftField(bar, 76);
        overlay(bar, @"yt ⇥ searches Video · keywords from this space's search engines", ^{
            pill(@"Video", NSMakeRect(56, 64 / 2 - 14, 68, 28), [NSColor colorWithSRGBRed:0.9 green:0.2 blue:0.2 alpha:0.9], NSColor.whiteColor, 14);});
        write(bar, @"search-keyword.png");

        // 3b. Scope prefixes.
        NSArray *scoped = @[
            item(TweakItemTab, @"Roadmap · Project board", @"Switch to Tab", @"https://board.example.com/roadmap", @"square.on.square"),
            item(TweakItemTab, @"Sprint 14 · Project board", @"Switch to Tab", @"https://board.example.com/sprint-14", @"square.on.square"),
            item(TweakItemTab, @"Settings · Project board", @"Switch to Tab", @"https://board.example.com/settings", @"square.on.square"),
        ];
        bar = barContents(@"board", @"square.on.square", scoped, 0, del, NO);
        shiftField(bar, 88);
        overlay(bar, @"@tabs  @history  @bookmarks  >commands", ^{
            pill(@"@tabs", NSMakeRect(56, 64 / 2 - 14, 80, 28), [NSColor colorWithSRGBRed:0.36 green:0.47 blue:0.98 alpha:0.9], NSColor.whiteColor, 14);});
        write(bar, @"search-scope.png");

        // 4. Downloads in the bar.
        NSArray *dls = @[
            labeled(@"report-final.pdf", @"2.4 MB · 2 minutes ago", nil, @"doc.richtext"),
            labeled(@"dataset-2026-12.zip", @"184 MB · today, 8:12", nil, @"doc.zipper"),
            labeled(@"screenshot-board.png", @"612 KB · yesterday", nil, @"photo"),
            labeled(@"installer.dmg", @"96 MB · failed · retry", nil, @"exclamationmark.triangle"),
            item(TweakItemPage, @"All downloads", nil, @"chrome://downloads", @"arrow.down.circle"),
        ];
        bar = barContents(@"dl", @"arrow.down.circle", dls, 0, del, NO);
        overlay(bar, @"From this space's download history", ^{
            NSRect r0 = rowRect(bar, NO, 0);
            pill(@"Show in Finder", NSMakeRect(NSMaxX(r0) - 16 - 120, NSMidY(r0) - 13, 120, 26), subtle, ink, 13);
            pill(@"Open ↩", NSMakeRect(NSMaxX(r0) - 16 - 120 - 8 - 72, NSMidY(r0) - 13, 72, 26), NSColor.whiteColor, NSColor.blackColor, 13);});
        write(bar, @"downloads.png");
    }];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:TweakKeyCommandBarTheme];
}

static void settings(NSString *path, CGFloat cropH) {
    NSView *pane = [[NSClassFromString(@"TweakPrefsPane") alloc] initWithFrame:NSMakeRect(0, 0, 600, 1080)];
    pane.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    NSView *bg = [[NSView alloc] initWithFrame:pane.frame];
    bg.wantsLayer = YES;
    bg.layer.backgroundColor = [NSColor colorWithSRGBRed:0.12 green:0.12 blue:0.13 alpha:1].CGColor;
    bg.appearance = pane.appearance;
    [bg addSubview:pane];
    [bg layoutSubtreeIfNeeded];
    // Keep the first three groups (URL bar, Sidebar URL bar, Privacy): crop to the top.
    NSView *crop = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 600, cropH)];
    crop.wantsLayer = YES;
    crop.layer.backgroundColor = bg.layer.backgroundColor;
    crop.appearance = pane.appearance;
    bg.frame = NSMakeRect(0, cropH - 1080, 600, 1080);
    [crop addSubview:bg];
    writePNG(crop, path);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSApp.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
        NSString *dir = argc > 1 ? @(argv[1]) : @".";
        [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
        [NSAppearance setCurrentAppearance:NSApp.appearance];
        commandBar(dir);
        settings([dir stringByAppendingPathComponent:@"settings.png"], 760);
        themes(dir);
        ideas(dir);
        settings([dir stringByAppendingPathComponent:@"themes/settings.png"], 330);
        printf("wrote %s/commandbar.png, settings.png, themes/*.png\n", dir.UTF8String);
    }
    return 0;
}
