// Local AI for tabs. The dylib only senses and acts: it sends the window's loose tabs to
// diaplus-agent (an on-device model in a separate, launchd-started process) over a
// private Unix socket, and applies the actions it sends back. Every decision lives in
// the agent, so a new skill there needs, at most, a new action type here.
//
//   organize: "Organize Tabs with AI" (app menu, so the command bar finds it) or ⌃⌥A
//   place:    a newly created tab, once it has settled, joins a matching existing group
#import "Common.h"
#import <objc/message.h>
#include <sys/socket.h>
#include <sys/un.h>

NSString *const TweakKeyAITabs = @"daypatch.aiTabs";
NSString *const TweakKeyAITabsAutoPlace = @"daypatch.aiTabsAutoPlace";
static const NSInteger kItemTag = 0x44504149;   // 'DPAI'
static NSInteger gBusy;                         // organize requests in flight
static NSMapTable *gPending;                    // new ArcWebContents (weak) -> NSDate created
static NSTimer *gPlaceTimer;

static NSString *supportPath(NSString *name) {
    return [[NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/diaplus"] stringByAppendingPathComponent:name];
}

// One request per connection: a JSON line out, the reply read until the agent closes.
// Runs off the main thread; `done` gets the reply on the main queue, or nil on any failure.
static void ask(NSDictionary *request, void (^done)(NSDictionary *reply)) {
    NSMutableData *out = [[NSJSONSerialization dataWithJSONObject:request options:0 error:nil] mutableCopy];
    [out appendBytes:"\n" length:1];
    NSString *sockPath = supportPath(@"agent.sock");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *reply = nil;
        int fd = socket(AF_UNIX, SOCK_STREAM, 0);
        struct sockaddr_un addr = {.sun_family = AF_UNIX};
        strlcpy(addr.sun_path, sockPath.fileSystemRepresentation, sizeof addr.sun_path);
        struct timeval tv = {.tv_sec = 120};   // a cold start loads ~3 GB of weights first
        int one = 1;
        if (fd >= 0) {
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof one);
        }
        if (fd >= 0 && connect(fd, (struct sockaddr *)&addr, sizeof addr) == 0 &&
            write(fd, out.bytes, out.length) == (ssize_t)out.length) {
            NSMutableData *in = [NSMutableData data];
            char buf[65536];
            ssize_t n;
            while (in.length < (1 << 20) && (n = read(fd, buf, sizeof buf)) > 0) [in appendBytes:buf length:(NSUInteger)n];
            id obj = in.length ? [NSJSONSerialization JSONObjectWithData:in options:0 error:nil] : nil;
            if ([obj isKindOfClass:NSDictionary.class]) reply = obj;
        }
        if (fd >= 0) close(fd);
        dispatch_async(dispatch_get_main_queue(), ^{ done(reply); });
    });
}

static NSArray *actionsOf(NSDictionary *reply) {
    if (!reply || reply[@"error"]) {
        NSLog(@"[daypatch] agent: %@", reply ? reply[@"error"] : @"unreachable");
        return nil;
    }
    return [reply[@"actions"] isKindOfClass:NSArray.class] ? reply[@"actions"] : @[];
}

static BOOL enabled(void) { return [TweakSettings boolForKey:TweakKeyAITabs]; }

#pragma mark - Organize

void TweakAgentOrganize(NSWindow *window) {
    if (!enabled() || gBusy || !window) { NSBeep(); return; }
    TweakTabsSnapshot(window, nil, ^(NSDictionary *request, void (^apply)(NSArray *)) {
        if (![request[@"tabs"] count]) return;
        NSMutableDictionary *r = [request mutableCopy];
        r[@"skill"] = @"organize";
        gBusy++;
        ask(r, ^(NSDictionary *reply) {
            gBusy--;
            NSArray *actions = actionsOf(reply);
            if (actions) apply(actions); else NSBeep();
        });
    });
}

#pragma mark - Place new tabs

static NSInteger sessionIdOf(id webContents) {
    @try {
        return ((NSInteger (*)(id, SEL))objc_msgSend)([webContents valueForKey:@"sessionId"], @selector(identifier));
    } @catch (__unused NSException *e) { return -1; }
}

static void stopPlacing(void) {
    [gPending removeAllObjects];
    [gPlaceTimer invalidate];
    gPlaceTimer = nil;
}

// Every 5 s: a pending tab is ready once it is loose, not active, on a web page and
// titled. Tabs that never get there are dropped after 10 minutes.
static void placeTick(void) {
    if (!enabled() || ![TweakSettings boolForKey:TweakKeyAITabsAutoPlace]) { stopPlacing(); return; }
    if (gBusy) return;   // organize is regrouping; try again next tick
    NSMutableDictionary<NSNumber *, id> *bySession = [NSMutableDictionary dictionary];
    for (id wc in gPending.keyEnumerator.allObjects) {
        NSInteger sid = sessionIdOf(wc);
        if ([[gPending objectForKey:wc] timeIntervalSinceNow] < -600) [gPending removeObjectForKey:wc];
        else if (sid >= 0) bySession[@(sid)] = wc;
    }
    if (!gPending.count) { stopPlacing(); return; }
    if (!bySession.count) return;
    for (NSNumber *sid in bySession) {
        id wc = bySession[sid];
        for (NSWindow *w in NSApp.windows) {
            if (!w.identifier.length) continue;
            TweakTabsSnapshot(w, [NSSet setWithObject:sid], ^(NSDictionary *request, void (^apply)(NSArray *)) {
                NSDictionary *tab = [request[@"tabs"] firstObject];
                NSString *title = tab[@"title"];
                if (!title.length || [title isEqualToString:tab[@"host"]] || ![gPending objectForKey:wc]) return;   // still loading
                [gPending removeObjectForKey:wc];   // asked about once
                if (![request[@"groups"] count]) return;   // place never creates a group
                ask(@{@"skill": @"place", @"tabs": @[tab], @"groups": request[@"groups"]}, ^(NSDictionary *reply) {
                    NSArray *actions = actionsOf(reply);
                    if (actions.count) apply(actions);
                });
            });
        }
    }
}

void TweakAgentTabCreated(id webContents) {
    if (!enabled() || ![TweakSettings boolForKey:TweakKeyAITabsAutoPlace]) return;
    if (!gPending) gPending = [NSMapTable weakToStrongObjectsMapTable];
    [gPending setObject:[NSDate date] forKey:webContents];
    if (!gPlaceTimer) {
        gPlaceTimer = [NSTimer scheduledTimerWithTimeInterval:5 repeats:YES block:^(__unused NSTimer *t) { placeTick(); }];
        gPlaceTimer.tolerance = 1;
    }
}

#pragma mark - Preferences file and menu

// The agent writes the default preferences on first use, so ask it before opening.
void TweakAgentEditPreferences(void) {
    ask(@{@"skill": @"prefs", @"tabs": @[]}, ^(NSDictionary *reply) {
        NSURL *file = [NSURL fileURLWithPath:supportPath(@"tab-preferences.md")];
        if (![NSFileManager.defaultManager fileExistsAtPath:file.path]) { NSBeep(); return; }
        if ([NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:file]) { [NSWorkspace.sharedWorkspace openURL:file]; return; }
        NSURL *textEdit = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"com.apple.TextEdit"];
        [NSWorkspace.sharedWorkspace openURLs:@[file] withApplicationAtURL:textEdit configuration:[NSWorkspaceOpenConfiguration configuration] completionHandler:nil];
    });
}

@interface TweakAgent : NSObject
@end
@implementation TweakAgent
+ (void)organize:(id)sender { TweakAgentOrganize(NSApp.keyWindow ?: NSApp.mainWindow); }
+ (BOOL)validateMenuItem:(NSMenuItem *)item { return gBusy == 0; }
@end

// Dia rebuilds its menus now and then; put the item back whenever it's missing.
static void syncMenuItem(void) {
    NSMenu *appMenu = NSApp.mainMenu.itemArray.firstObject.submenu;
    if (!appMenu) return;
    NSMenuItem *item = [appMenu itemWithTag:kItemTag];
    if (!item) {
        item = [[NSMenuItem alloc] initWithTitle:@"Organize Tabs with AI" action:@selector(organize:) keyEquivalent:@""];
        item.target = TweakAgent.class;
        item.tag = kItemTag;
        [appMenu insertItem:item atIndex:MIN((NSInteger)1, appMenu.numberOfItems)];
    }
    item.hidden = !enabled();
}

void TweakAgentInstall(void) {
    syncMenuItem();
    for (NSNotificationName n in @[NSApplicationDidBecomeActiveNotification, TweakSettingsDidChangeNotification])
        [NSNotificationCenter.defaultCenter addObserverForName:n object:nil queue:nil usingBlock:^(NSNotification *note) { syncMenuItem(); }];
}
