// Result sources and ranking for the daypatch command bar.
#import <AppKit/AppKit.h>

typedef NS_ENUM(NSInteger, TweakItemKind) {
    TweakItemSearch,
    TweakItemURL,       // what was typed, when it looks like an address
    TweakItemCommand,   // a Dia menu command
    TweakItemPage,      // a chrome:// page
    TweakItemTab,       // an open tab
    TweakItemBookmark,
    TweakItemHistory,
};

@interface TweakItem : NSObject
@property (nonatomic) TweakItemKind kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *detail;     // URL, shortcut, or "Switch to tab"
@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSString *symbol;     // SF Symbol when there's no favicon
@property (nonatomic, strong) NSMenuItem *menuItem;
@property (nonatomic, copy) NSString *tabId;
@property (nonatomic, copy) NSString *windowId;
@property (nonatomic) double score;
@property (nonatomic) double frecency;            // history/bookmark/tab prior
@end

@interface TweakCommandSources : NSObject
// Snapshot of commands, tabs, bookmarks taken when the bar opens.
- (void)prepareForWindow:(NSWindow *)window;
// Reloads tabs, bookmarks and search engine if `window` has switched space since; YES if it did.
- (BOOL)reloadIfSpaceChangedInWindow:(NSWindow *)window;
// The bookmarks bar's nodes, raw from Chromium's Bookmarks JSON: {type: url|folder, name, url, children}.
@property (nonatomic, readonly) NSArray<NSDictionary *> *barNodes;
// Ranked results for a query. History is queried off the main thread; `done` runs on main.
- (void)query:(NSString *)text done:(void (^)(NSArray<TweakItem *> *items))done;
// The site to complete inline for `text`, if any ("git" -> "github.com", "home" ->
// "homeassistant.local:8123"), and in `url` the address it stands for, with its scheme.
- (NSString *)completionFor:(NSString *)text inItems:(NSArray<TweakItem *> *)items url:(NSString **)url;
- (NSString *)searchURLFor:(NSString *)text;
// Stop suggesting this history URL in the bar (Dia's history keeps it).
- (void)hideSuggestion:(NSString *)url;
+ (void)learnSiteIcons;   // keep a copy of recent sites' favicons (Chromium drops them), from the last-used profile
+ (void)learnSiteIconsIn:(NSString *)profileDir;
- (NSImage *)faviconFor:(NSString *)url;  // cached; nil if unknown
@end

NSString *TweakShortcutString(NSMenuItem *item);
// The Chromium profile folder of the space focused in `window` (nil: the last-used profile).
NSString *TweakProfileDirFor(NSWindow *window);
