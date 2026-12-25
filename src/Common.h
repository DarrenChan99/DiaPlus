// Shared helpers for daypatch.
#import <AppKit/AppKit.h>
#import "TimerParse.h"
#import "FocusRules.h"

typedef NS_ENUM(NSInteger, TweakURLBarMode) {
    TweakURLBarModeTop = 0,      // Dia's stock bar above each pane
    TweakURLBarModeHidden = 1,   // bar hidden, optionally revealed on hover
    TweakURLBarModeSidebar = 2,  // bar hidden, URL field shown in the tab sidebar
};

// Settings (stored in Dia's own defaults domain under "daypatch.*").
@interface TweakSettings : NSObject
+ (TweakURLBarMode)urlBarMode;
+ (void)setURLBarMode:(TweakURLBarMode)mode;
+ (BOOL)revealOnHover;
+ (BOOL)cmdLFocusesSidebar;
+ (BOOL)sidebarShowsFullURL;
+ (BOOL)topBarWhenSidebarHidden;
+ (BOOL)boolForKey:(NSString *)key;
+ (void)setBool:(BOOL)value forKey:(NSString *)key;
+ (void)setString:(NSString *)value forKey:(NSString *)key;
+ (void)toggleHiding;                    // ⌃⌘U
@end

extern NSNotificationName const TweakSettingsDidChangeNotification;
extern NSString *const TweakKeyRevealOnHover;
extern NSString *const TweakKeyCmdLFocusesSidebar;
extern NSString *const TweakKeySidebarFullURL;
extern NSString *const TweakKeyTopBarWhenSidebarHidden;
extern NSString *const TweakKeyHideAI;
extern NSString *const TweakKeyBlockAI;
extern NSString *const TweakKeyBlockTelemetry;
extern NSString *const TweakKeyDisableOnDeviceAI;
extern NSString *const TweakKeyNoBackgroundNetworking;
extern NSString *const TweakKeyRendererLimit;
extern NSString *const TweakKeyNewTabPalette;
extern NSString *const TweakKeyCommandBarStyle;
extern NSString *const TweakKeyExtraShortcuts;
extern NSString *const TweakKeyProfileNumberMods;

typedef NS_ENUM(NSInteger, TweakCommandBarStyle) {
    TweakCommandBarStyleOff = 0,       // Dia's defaults
    TweakCommandBarStyleDiaEditor = 1, // Dia's own editor, re-anchored (TweakPalette)
    TweakCommandBarStyleNative = 2,    // daypatch's Arc-style command bar
};

// The DiaPlus command bar's look. Changes colors, material and corners only, never layout.
extern NSString *const TweakKeyCommandBarTheme;
typedef NS_ENUM(NSInteger, TweakCommandBarTheme) {
    TweakCommandBarThemeClassic = 0,
    TweakCommandBarThemeLiquidGlass = 1,  // macOS 26+; Classic below
    TweakCommandBarThemeSolid = 2,
    TweakCommandBarThemeDiaWarm = 3,
};
typedef NS_ENUM(NSInteger, TweakBarMaterial) { TweakBarMaterialVibrancy, TweakBarMaterialGlass, TweakBarMaterialNone };
typedef struct {
    TweakBarMaterial material;
    NSColor *fill;          // over the material
    NSColor *selection;     // selected row
    NSColor *selectedText;  // text on the selected row
    NSColor *hover;         // hovered bookmark chip
    NSColor *tile;          // command tile, selected arrow chip
    NSColor *onTile;        // symbol on a tile
    NSColor *subtle;        // chrome:// page tile
    NSColor *chip;          // unselected arrow chip
    NSColor *border;
    CGFloat radius;
} TweakBarLook;
TweakCommandBarTheme TweakCommandBarCurrentTheme(void);   // Liquid Glass falls back to Classic without NSGlassEffectView
TweakBarLook TweakBarLookFor(TweakCommandBarTheme theme, BOOL dark);
TweakBarLook TweakBarLookForView(NSView *view);           // current theme, view's appearance

// Runtime helpers.
NSView *TweakChildOfClass(NSView *parent, NSString *className);
NSView *TweakDescendantOfClass(NSView *root, NSString *className);
Class TweakFindClass(NSString *prefix, NSString *suffix);
// Replaces -[cls sel] with imp, returning the previous implementation
// (the inherited one if cls didn't override sel).
IMP TweakHook(Class cls, SEL sel, IMP imp);

// Dia scripting bridge: the scripting window (DiaAppleScriptWindow) for a window, or nil.
id TweakScriptWindowFor(NSWindow *window);
// Dia scripting bridge: the active tab object for a window (DiaAppleScriptTab), or nil.
id TweakActiveTabForWindow(NSWindow *window);
NSString *TweakURLForWindow(NSWindow *window);
void TweakNavigateWindow(NSWindow *window, NSString *url);  // url is final; typed text goes through TweakResolveInput first
void TweakOpenInNewTab(NSWindow *window, NSString *url);
void TweakFocusTab(NSString *windowId, NSString *tabId);
NSString *TweakResolveURL(NSString *input);     // typed text → URL, or nil if it reads as a search
NSString *TweakResolveInput(NSString *input);   // same, but searches fall back to Google
BOOL TweakLooksLikeAddress(NSString *input);    // "github.com", "localhost:3000", "nas:5000/x", "[::1]"

// Modules.
void TweakNavBarInstall(void);
BOOL TweakNavBarShouldHideInWindow(NSWindow *window);
BOOL TweakNavBarIsRevealed(NSWindow *window);   // the hover bar is down in this window
void TweakNavBarPerform(NSWindow *window, NSInteger index);  // 0 back, 1 forward, 2 reload
BOOL TweakNavBarOpenEditor(NSWindow *window, NSRect anchorInWindow);  // Dia's URL editor, placed at anchor
void TweakSidebarInstall(void);
void TweakDownloadsInstall(void);

// Timer (Timer.m): footer button in Dia's left footer slot, panel, Now shelf, done card.
void TweakTimerInstall(void);
BOOL TweakTimerAvailable(void);
BOOL TweakTimerTogglePanel(NSWindow *window);   // ⌥⌘T; NO if that window has no timer button

// Lock-in (LockIn.m): footer button in Dia's right footer slot, session engine.
void TweakLockInInstall(void);
BOOL TweakLockInAvailable(void);
extern NSNotificationName const TweakLockInDidChangeNotification;

// Tab groups (Tabs.m). groups: @{groupId, title, sessionIds} in Dia order; sessionIdByURL omits ambiguous URLs.
void TweakTabsGroupsSnapshot(NSWindow *window, void (^body)(NSArray<NSDictionary *> *groups, NSDictionary<NSString *, NSNumber *> *sessionIdByURL));
void TweakTabsLock(NSWindow *window, NSArray<NSNumber *> *sessionIds, void (^done)(NSString *groupId));   // one collapsed "Locked" group
void TweakTabsRestore(NSWindow *window, NSArray<NSDictionary *> *entries, void (^done)(void));          // @{sessionId, groupId?}

// Sidebar URL pill notice (Sidebar.m): lock glyph + text in `tint` for 2 s with one shake; NO if no pill.
BOOL TweakSidebarShowNotice(NSWindow *window, NSString *text, NSColor *tint);
BOOL TweakDownloadsAvailable(void);       // Dia's downloads button class was found
BOOL TweakSidebarHasURLBar(NSWindow *window);
void TweakSidebarSyncCorner(NSWindow *window);  // window buttons follow the sidebar and the hover bar
BOOL TweakSidebarFocusURLBar(NSWindow *window);
void TweakPreferencesInstall(void);
void TweakPrivacyPatchArgv(void);   // call before main()
void TweakPrivacyInstall(void);
NSUInteger TweakBlockedRequestCount(void);
NSArray<NSString *> *TweakAIHosts(void);
NSArray<NSString *> *TweakTelemetryHosts(void);
void TweakPerformanceInstall(void);   // call before main()
NSArray<NSString *> *TweakPerformanceSwitches(void);
// Tab sleep (TabSleep.m): unloads pages left in the background.
extern NSString *const TweakKeyTabSleep;
extern NSString *const TweakKeyTabSleepMinutes;
extern NSString *const TweakKeyTabSleepNever;    // array of domains
BOOL TweakTabSleepAvailable(void);
void TweakTabSleepInstall(void);
// Hardware video (VideoFormat.m): the launch switch that keeps YouTube off AV1, or nil if not needed.
extern NSString *const TweakKeyHardwareVideo;
NSString *TweakHardwareVideoSwitch(void);
void TweakPaletteInstall(void);
void TweakHandoffInstall(void);       // "Use Passkeys in Original Dia…"
void TweakSiteIconsInstall(void);     // the command bar's own copy of site favicons
BOOL TweakPaletteOpen(NSWindow *window);          // ⌘T: Dia's editor centred, commits open a new tab
void TweakPaletteEditorClosed(NSWindow *window);
BOOL TweakCommandBarShow(NSWindow *window, BOOL newTab);
TweakCommandBarStyle TweakCommandBarCurrentStyle(void);
NSString *TweakPatchVersion(void);
void TweakHealthWrite(void);
void TweakKickCompanionOnQuit(void);

// Extra shortcuts (Shortcuts.m): actions are {id, title, detail, run, default}.
NSArray<NSDictionary *> *TweakShortcutActions(void);
NSDictionary *TweakShortcutFor(NSString *actionId);        // nil if cleared
void TweakSetShortcut(NSString *actionId, NSDictionary *shortcut);
NSString *TweakShortcutDisplay(NSDictionary *shortcut);
NSEventModifierFlags TweakProfileNumberMods(void);         // 0: off
BOOL TweakShortcutsHandle(NSEvent *keyDown);
// Click, then press a shortcut; saves it for the action.
@interface TweakShortcutRecorder : NSButton
@property (nonatomic, copy, readonly) NSString *actionId;
- (instancetype)initWithActionId:(NSString *)actionId;
- (void)sync;
@end

// Tab tidying (Tabs.m), for the window's active profile.
void TweakTabsInstall(void);   // call before main()
BOOL TweakTabsAvailable(void);
NSArray *TweakTabsLivePages(void);   // every ArcWebContents Dia has made for a tab, asleep or not
void TweakTabsSortByDomain(NSWindow *window);
void TweakTabsGroupByDomain(NSWindow *window);
// request: {"tabs":[{id,title,host,path}], "groups":[{title,count}]}; apply runs the agent's actions.
typedef void (^TweakTabsSnapshotBlock)(NSDictionary *request, void (^apply)(NSArray *actions));
void TweakTabsSnapshot(NSWindow *window, NSSet<NSNumber *> *only, TweakTabsSnapshotBlock body);

// Local AI agent (Agent.m): talks to diaplus-agent over ~/Library/Application Support/diaplus/agent.sock.
extern NSString *const TweakKeyAITabs;
extern NSString *const TweakKeyAITabsAutoPlace;
void TweakAgentInstall(void);
void TweakAgentOrganize(NSWindow *window);     // "Organize Tabs with AI"
void TweakAgentTabCreated(id webContents);     // from Tabs.m: maybe place it once it settles
void TweakAgentEditPreferences(void);
// ⌘G (GroupShortcut.m): current or selected tabs into a new group via Dia's own command.
void TweakGroupShortcutInstall(void);
BOOL TweakGroupSelectedTabs(NSWindow *window);
