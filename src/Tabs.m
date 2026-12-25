// Tidies the sidebar's tabs: sort by domain, group by domain. Uses the tab-group calls
// Dia's sidebar answers for Chromium (ArcBrowserDelegate): there is no call to move a
// tab, but grouping tabs lays them out in the order given, and ungrouping leaves them
// there, so sorting is "group in order, then ungroup".
//
// Web contents are tracked as Dia creates or restores them (with the ArcBrowser that
// owns them); scripting supplies which tabs belong to the active profile and are pinned.
#import "Common.h"
#import <objc/message.h>

static NSMapTable *gDelegates;   // ArcBrowser -> its delegate
static NSMapTable *gOwners;      // ArcWebContents -> ArcBrowser

static void (*origSetDelegate)(id, SEL, id);
static void hookedSetDelegate(id self, SEL _cmd, id delegate) {
    [gDelegates setObject:delegate forKey:self];
    origSetDelegate(self, _cmd, delegate);
}

static void (*origTakeOwnership)(id, SEL, id);
static void hookedTakeOwnership(id self, SEL _cmd, id webContents) {
    if (webContents) [gOwners setObject:self forKey:webContents];
    origTakeOwnership(self, _cmd, webContents);
}

static id (*origCreateWebContents)(id, SEL, id);
static id hookedCreateWebContents(id self, SEL _cmd, id params) {
    id webContents = origCreateWebContents(self, _cmd, params);
    if (webContents) [gOwners setObject:self forKey:webContents];
    return webContents;
}

static void (*origDidCreate)(id, SEL, id, id, BOOL);
static void hookedDidCreate(id self, SEL _cmd, id browser, id webContents, BOOL active) {
    if (browser && webContents) [gOwners setObject:browser forKey:webContents];
    origDidCreate(self, _cmd, browser, webContents, active);
    if (webContents) TweakAgentTabCreated(webContents);   // created only: restored tabs aren't re-placed
}

static void (*origDidRestore)(id, SEL, id, id, id);
static void hookedDidRestore(id self, SEL _cmd, id browser, id webContents, id sessionId) {
    if (browser && webContents) [gOwners setObject:browser forKey:webContents];
    origDidRestore(self, _cmd, browser, webContents, sessionId);
}

void TweakTabsInstall(void) {
    gDelegates = [NSMapTable weakToWeakObjectsMapTable];
    gOwners = [NSMapTable weakToWeakObjectsMapTable];
    Class browser = NSClassFromString(@"ArcBrowser"), chromium = NSClassFromString(@"ADK.ChromiumBrowser");
    if (!browser || !chromium) { NSLog(@"[daypatch] ArcBrowser not found; tab sorting inactive"); return; }
    origSetDelegate = (void *)TweakHook(browser, @selector(setDelegate:), (IMP)hookedSetDelegate);
    origTakeOwnership = (void *)TweakHook(browser, @selector(takeOwnershipOfWebContents:), (IMP)hookedTakeOwnership);
    origCreateWebContents = (void *)TweakHook(browser, @selector(createWebContents:), (IMP)hookedCreateWebContents);
    origDidCreate = (void *)TweakHook(chromium, @selector(browser:didCreateNewWebContents:isActive:), (IMP)hookedDidCreate);
    origDidRestore = (void *)TweakHook(chromium, @selector(browser:didRestoreWebContents:withSessionId:), (IMP)hookedDidRestore);
}

NSArray *TweakTabsLivePages(void) { return gOwners.keyEnumerator.allObjects ?: @[]; }

BOOL TweakTabsAvailable(void) {
    return origSetDelegate && origDidCreate && origDidRestore &&
        [NSClassFromString(@"ADK.ChromiumBrowser") instancesRespondToSelector:@selector(browser:createTabGroupWithSessionIds:properties:completion:)];
}

#pragma mark - Model

@interface TweakTab : NSObject
@property (nonatomic, strong) NSNumber *sessionId;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSString *host;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) id browser;
@end
@implementation TweakTab
@end

static NSString *urlString(id url) {
    if ([url isKindOfClass:NSURL.class]) return [url absoluteString];
    return [url isKindOfClass:NSString.class] ? url : nil;
}

// The site: "help.github.com" and "github.com" are both "github.com"; keeps one more
// label for two-letter country domains like "bbc.co.uk".
static NSString *hostOf(NSString *url) {
    NSString *h = [NSURL URLWithString:url].host.lowercaseString ?: @"";
    if ([h hasSuffix:@"."]) h = [h substringToIndex:h.length - 1];
    NSArray *labels = [h componentsSeparatedByString:@"."];
    if (labels.count < 3 || [h rangeOfCharacterFromSet:NSCharacterSet.letterCharacterSet].location == NSNotFound) return h;
    NSUInteger keep = 2;
    NSString *tld = labels.lastObject, *second = labels[labels.count - 2];
    if (tld.length == 2 && [@[@"co", @"com", @"org", @"net", @"ac", @"gov", @"edu"] containsObject:second]) keep = 3;
    return [[labels subarrayWithRange:NSMakeRange(labels.count - MIN(keep, labels.count), MIN(keep, labels.count))] componentsJoinedByString:@"."];
}

// groups: Dia's ArcTabGroupInfo (groupId, title, tabSessionIds).
typedef void (^TweakTabsBlock)(id browser, id delegate, NSArray<TweakTab *> *loose, NSArray *groups);

// The window's loose tabs (not pinned, not in a group) in the active profile, per
// owning browser, then `body` on the main queue.
static void withLooseTabs(NSWindow *window, TweakTabsBlock body) {
    // Scripting lists the active profile's tabs: count their unpinned URLs.
    NSCountedSet *wanted = [NSCountedSet set];
    NSMutableSet *pinned = [NSMutableSet set];
    NSMutableDictionary<NSString *, NSString *> *titles = [NSMutableDictionary dictionary];
    @try {
        for (id sw in [NSApp valueForKey:@"appleScriptWindows"]) {
            if (![[sw valueForKey:@"windowId"] isEqual:window.identifier]) continue;
            for (id t in [sw valueForKey:@"appleScriptTabs"]) {
                NSString *url = urlString([t valueForKey:@"URL"]);
                if (url) [[[t valueForKey:@"isPinned"] boolValue] ? pinned : wanted addObject:url];
                id title = [t valueForKey:@"title"];
                if (url && [title isKindOfClass:NSString.class]) titles[url] = title;
            }
        }
    } @catch (__unused NSException *e) { return; }

    // This window's web contents. A URL also open in a pinned tab, another profile or any
    // other web contents can't be told apart, so it is left alone.
    NSMutableArray<TweakTab *> *candidates = [NSMutableArray array];
    NSCountedSet *found = [NSCountedSet set];
    for (id wc in gOwners.keyEnumerator.allObjects) {
        id browser = [gOwners objectForKey:wc];
        NSString *url = nil;
        NSInteger sid = -1;
        @try {
            if (![[browser valueForKey:@"windowIdentifier"] isEqual:window.identifier]) continue;
            url = urlString([wc valueForKey:@"url"]);
            if (url) [found addObject:url];
            sid = ((NSInteger (*)(id, SEL))objc_msgSend)([wc valueForKey:@"sessionId"], @selector(identifier));
        } @catch (__unused NSException *e) { continue; }
        if (!url || sid < 0) continue;
        TweakTab *t = [TweakTab new];
        t.sessionId = @(sid);
        t.url = url;
        t.host = hostOf(url);
        t.title = titles[url] ?: @"";
        t.browser = browser;
        [candidates addObject:t];
    }

    NSMapTable<id, NSMutableArray<TweakTab *> *> *byBrowser = [NSMapTable strongToStrongObjectsMapTable];
    for (TweakTab *t in candidates) {
        if ([pinned containsObject:t.url] || [found countForObject:t.url] != [wanted countForObject:t.url]) continue;
        NSMutableArray *list = [byBrowser objectForKey:t.browser] ?: [NSMutableArray array];
        [list addObject:t];
        [byBrowser setObject:list forKey:t.browser];
    }

    for (id browser in byBrowser) {
        id delegate = [gDelegates objectForKey:browser];
        if (![delegate respondsToSelector:@selector(browser:getAllTabGroupsWithCompletion:)]) continue;
        NSArray *tabs = [byBrowser objectForKey:browser];
        ((void (*)(id, SEL, id, id))objc_msgSend)(delegate, @selector(browser:getAllTabGroupsWithCompletion:), browser, ^(NSArray *groups) {
            NSMutableSet *grouped = [NSMutableSet set];
            for (id g in groups) [grouped addObjectsFromArray:[g valueForKey:@"tabSessionIds"] ?: @[]];
            NSArray *loose = [tabs filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(TweakTab *t, id b) { return ![grouped containsObject:t.sessionId]; }]];
            dispatch_async(dispatch_get_main_queue(), ^{ body(browser, delegate, loose, groups ?: @[]); });
        });
    }
}

static NSArray *sessionIds(NSArray<TweakTab *> *tabs) { return [tabs valueForKey:@"sessionId"]; }

static void createGroup(id browser, id delegate, NSArray<TweakTab *> *tabs, NSString *title, dispatch_block_t done) {
    id props = [NSClassFromString(@"ArcTabGroupProperties") new];
    [props setValue:title forKey:@"title"];
    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(delegate, @selector(browser:createTabGroupWithSessionIds:properties:completion:),
        browser, sessionIds(tabs), props, ^(__unused id result) { dispatch_async(dispatch_get_main_queue(), done); });
}

#pragma mark - Actions

void TweakTabsSortByDomain(NSWindow *window) {
    withLooseTabs(window, ^(id browser, id delegate, NSArray<TweakTab *> *loose, __unused NSArray *groups) {
        if (loose.count < 2) return;
        NSArray *sorted = [loose sortedArrayUsingComparator:^NSComparisonResult(TweakTab *a, TweakTab *b) {
            NSComparisonResult r = [a.host localizedStandardCompare:b.host];
            return r != NSOrderedSame ? r : [a.url localizedStandardCompare:b.url];
        }];
        createGroup(browser, delegate, sorted, @"", ^{
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(delegate, @selector(browser:removeTabsFromGroupWithSessionIds:completion:),
                browser, sessionIds(sorted), ^(__unused id result) {});
        });
    });
}

void TweakTabsGroupByDomain(NSWindow *window) {
    withLooseTabs(window, ^(id browser, id delegate, NSArray<TweakTab *> *loose, __unused NSArray *groups) {
        NSMutableDictionary<NSString *, NSMutableArray<TweakTab *> *> *byHost = [NSMutableDictionary dictionary];
        NSMutableArray<NSString *> *order = [NSMutableArray array];   // first appearance, top to bottom
        for (TweakTab *t in loose) {
            if (!t.host.length) continue;
            if (!byHost[t.host]) { byHost[t.host] = [NSMutableArray array]; [order addObject:t.host]; }
            [byHost[t.host] addObject:t];
        }
        // One at a time: Dia applies group changes in order.
        __block void (^next)(NSUInteger);
        void (^step)(NSUInteger) = ^(NSUInteger i) {
            while (i < order.count && byHost[order[i]].count < 2) i++;
            if (i >= order.count) { next = nil; return; }
            createGroup(browser, delegate, byHost[order[i]], order[i], ^{ next(i + 1); });
        };
        next = step;
        next(0);
    });
}

#pragma mark - Agent

// The window's loose tabs (minus the active one) as an agent request, with short ids
// 1…n standing in for session ids. `apply` maps the agent's actions back and runs them
// one at a time. `only`, if given, limits the tabs to those session ids.
void TweakTabsSnapshot(NSWindow *window, NSSet<NSNumber *> *only, TweakTabsSnapshotBlock body) {
    NSString *activeURL = urlString([TweakActiveTabForWindow(window) valueForKey:@"URL"]);
    withLooseTabs(window, ^(id browser, id delegate, NSArray<TweakTab *> *loose, NSArray *groups) {
        NSMutableArray *tabs = [NSMutableArray array];
        NSMutableDictionary<NSNumber *, TweakTab *> *byShortId = [NSMutableDictionary dictionary];
        for (TweakTab *t in loose) {
            if ([t.url isEqualToString:activeURL] || (only && ![only containsObject:t.sessionId])) continue;
            NSURL *u = [NSURL URLWithString:t.url];
            if (![@[@"http", @"https"] containsObject:u.scheme.lowercaseString ?: @""]) continue;
            NSNumber *sid = @(byShortId.count + 1);
            byShortId[sid] = t;
            [tabs addObject:@{@"id": sid, @"title": t.title, @"host": u.host ?: @"", @"path": u.path ?: @""}];
        }
        NSMutableArray *groupList = [NSMutableArray array];
        NSMutableDictionary<NSString *, NSString *> *groupIds = [NSMutableDictionary dictionary];   // lowercased title -> id
        for (id g in groups) {
            NSString *title = [g valueForKey:@"title"], *gid = [g valueForKey:@"groupId"];
            if (![title isKindOfClass:NSString.class] || !title.length || !gid) continue;
            [groupList addObject:@{@"title": title, @"count": @([[g valueForKey:@"tabSessionIds"] count])}];
            groupIds[title.lowercaseString] = gid;
        }
        body(@{@"tabs": tabs, @"groups": groupList}, ^(NSArray *actions) {
            __block void (^next)(NSUInteger);
            void (^step)(NSUInteger) = ^(NSUInteger i) {
                if (i >= actions.count) { next = nil; return; }
                NSDictionary *a = actions[i];
                NSString *title = a[@"title"];
                NSMutableArray<TweakTab *> *members = [NSMutableArray array];
                if ([a isKindOfClass:NSDictionary.class] && [a[@"type"] isEqual:@"group"] && [title isKindOfClass:NSString.class] &&
                    [a[@"tabs"] isKindOfClass:NSArray.class])
                    for (id n in a[@"tabs"]) if (byShortId[n]) [members addObject:byShortId[n]];
                if (!members.count) { next(i + 1); return; }   // unknown action types are skipped
                NSString *gid = groupIds[title.lowercaseString];
                if (gid) {
                    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(delegate, @selector(browser:addTabsToGroupWithId:sessionIds:completion:),
                        browser, gid, sessionIds(members), ^(__unused id result) { dispatch_async(dispatch_get_main_queue(), ^{ next(i + 1); }); });
                } else {
                    createGroup(browser, delegate, members, title, ^{ next(i + 1); });
                }
            };
            next = step;
            next(0);
        });
    });
}

#pragma mark - Lock-in helpers

static NSInteger sessionIdOf(id wc) {
    @try { return ((NSInteger (*)(id, SEL))objc_msgSend)([wc valueForKey:@"sessionId"], @selector(identifier)); }
    @catch (__unused NSException *e) { return -1; }
}

// The window's browsers that have a delegate (normally one per profile).
static NSArray *browsersForWindow(NSWindow *window) {
    NSMutableOrderedSet *set = [NSMutableOrderedSet orderedSet];
    for (id wc in gOwners.keyEnumerator.allObjects) {
        id b = [gOwners objectForKey:wc];
        @try { if (b && [gDelegates objectForKey:b] && [[b valueForKey:@"windowIdentifier"] isEqual:window.identifier]) [set addObject:b]; }
        @catch (__unused NSException *e) {}
    }
    return set.array;
}

// The browser owning the web contents with this session id, in this window.
static id ownerOfSession(NSWindow *window, NSNumber *sid) {
    for (id wc in gOwners.keyEnumerator.allObjects) {
        id b = [gOwners objectForKey:wc];
        @try { if (b && sessionIdOf(wc) == sid.integerValue && [[b valueForKey:@"windowIdentifier"] isEqual:window.identifier]) return b; }
        @catch (__unused NSException *e) {}
    }
    return nil;
}

// Dia's tab groups for a browser (ArcTabGroupInfo), then `body` on the main queue.
static void groupsOfBrowser(id browser, void (^body)(NSArray *groups)) {
    id delegate = [gDelegates objectForKey:browser];
    if (![delegate respondsToSelector:@selector(browser:getAllTabGroupsWithCompletion:)]) { dispatch_async(dispatch_get_main_queue(), ^{ body(@[]); }); return; }
    ((void (*)(id, SEL, id, id))objc_msgSend)(delegate, @selector(browser:getAllTabGroupsWithCompletion:), browser, ^(NSArray *groups) {
        dispatch_async(dispatch_get_main_queue(), ^{ body(groups ?: @[]); });
    });
}

void TweakTabsGroupsSnapshot(NSWindow *window, void (^body)(NSArray<NSDictionary *> *, NSDictionary<NSString *, NSNumber *> *)) {
    // Scripting lists the active profile's tabs; only their URLs count as "this space".
    NSCountedSet *wanted = [NSCountedSet set];
    NSMutableSet *pinned = [NSMutableSet set];
    @try {
        for (id sw in [NSApp valueForKey:@"appleScriptWindows"]) {
            if (![[sw valueForKey:@"windowId"] isEqual:window.identifier]) continue;
            for (id t in [sw valueForKey:@"appleScriptTabs"]) {
                NSString *url = urlString([t valueForKey:@"URL"]);
                if (!url) continue;
                [wanted addObject:url];
                if ([[t valueForKey:@"isPinned"] boolValue]) [pinned addObject:url];
            }
        }
    } @catch (__unused NSException *e) {}

    NSMutableSet<NSNumber *> *mine = [NSMutableSet set];
    NSMutableDictionary<NSString *, NSNumber *> *byURL = [NSMutableDictionary dictionary];
    NSCountedSet *found = [NSCountedSet set];
    for (id wc in gOwners.keyEnumerator.allObjects) {
        id browser = [gOwners objectForKey:wc];
        @try {
            if (![[browser valueForKey:@"windowIdentifier"] isEqual:window.identifier]) continue;
            NSString *url = urlString([wc valueForKey:@"url"]);
            NSInteger sid = sessionIdOf(wc);
            if (!url || sid < 0 || ![wanted containsObject:url]) continue;
            [found addObject:url];
            [mine addObject:@(sid)];
            byURL[url] = @(sid);
        } @catch (__unused NSException *e) {}
    }
    // Ambiguous URLs (open twice, or also in another profile) can't be told apart.
    NSMutableDictionary<NSString *, NSNumber *> *map = [NSMutableDictionary dictionary];
    for (NSString *url in byURL)
        if ([found countForObject:url] == 1 && [wanted countForObject:url] == 1 && ![pinned containsObject:url]) map[url] = byURL[url];

    NSArray *browsers = browsersForWindow(window);
    NSMutableArray *out = [NSMutableArray array];
    __block void (^next)(NSUInteger);
    void (^step)(NSUInteger) = ^(NSUInteger i) {
        if (i >= browsers.count) {
            // Hold what we need: clearing `next` frees this very block and its captures.
            void (^b)(NSArray *, NSDictionary *) = body; NSArray *o = out; NSDictionary *m = map;
            next = nil; b(o, m); return;
        }
        groupsOfBrowser(browsers[i], ^(NSArray *groups) {
            for (id g in groups) {
                @try {
                    NSString *gid = [g valueForKey:@"groupId"], *title = [g valueForKey:@"title"];
                    NSArray *sids = [g valueForKey:@"tabSessionIds"];
                    if (![gid isKindOfClass:NSString.class] || ![sids isKindOfClass:NSArray.class]) continue;
                    BOOL inSpace = NO;
                    for (NSNumber *s in sids) if ([mine containsObject:s]) { inSpace = YES; break; }
                    if (!inSpace) continue;
                    NSMutableDictionary *rec = [@{@"groupId": gid, @"title": [title isKindOfClass:NSString.class] ? title : @"", @"sessionIds": sids} mutableCopy];
                    id color = [g valueForKey:@"color"], collapsed = [g valueForKey:@"collapsed"];
                    if ([color isKindOfClass:NSNumber.class] || [color isKindOfClass:NSString.class]) rec[@"color"] = color;
                    if ([collapsed isKindOfClass:NSNumber.class]) rec[@"collapsed"] = collapsed;
                    [out addObject:rec];
                } @catch (__unused NSException *e) {}
            }
            next(i + 1);
        });
    };
    next = step;
    next(0);
}

void TweakTabsLock(NSWindow *window, NSArray<NSNumber *> *sessionIds, void (^done)(NSString *)) {
    id browser = sessionIds.count ? ownerOfSession(window, sessionIds.firstObject) : nil;
    id delegate = browser ? [gDelegates objectForKey:browser] : nil;
    Class propsClass = NSClassFromString(@"ArcTabGroupProperties");
    if (!delegate || !propsClass) { NSLog(@"[daypatch] lock: no browser or ArcTabGroupProperties"); dispatch_async(dispatch_get_main_queue(), ^{ done(nil); }); return; }
    id props = [propsClass new];
    @try { [props setValue:@"Locked" forKey:@"title"]; [props setValue:@YES forKey:@"collapsed"]; }
    @catch (NSException *e) { NSLog(@"[daypatch] lock props: %@", e); }
    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(delegate, @selector(browser:createTabGroupWithSessionIds:properties:completion:),
        browser, sessionIds, props, ^(__unused id result) {
            // Find the new group by its first member rather than guessing the result's type.
            groupsOfBrowser(browser, ^(NSArray *groups) {
                NSString *gid = nil;
                for (id g in groups) {
                    @try {
                        if ([[g valueForKey:@"tabSessionIds"] containsObject:sessionIds.firstObject]) gid = [g valueForKey:@"groupId"];
                    } @catch (__unused NSException *e) {}
                }
                done([gid isKindOfClass:NSString.class] ? gid : nil);
            });
        });
}

void TweakTabsRestore(NSWindow *window, NSArray<NSDictionary *> *entries, void (^done)(void)) {
    // Tabs that no longer exist (closed meanwhile) drop out.
    id browser = nil;
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    NSMutableDictionary<NSString *, NSMutableArray *> *byGroup = [NSMutableDictionary dictionary];
    NSMutableArray *loose = [NSMutableArray array];
    for (NSDictionary *e in entries) {
        NSNumber *sid = e[@"sessionId"];
        id owner = [sid isKindOfClass:NSNumber.class] ? ownerOfSession(window, sid) : nil;
        if (!owner) continue;
        browser = browser ?: owner;
        NSString *gid = e[@"groupId"];
        if ([gid isKindOfClass:NSString.class] && gid.length) {
            if (!byGroup[gid]) { byGroup[gid] = [NSMutableArray array]; [order addObject:gid]; }
            [byGroup[gid] addObject:sid];
        } else [loose addObject:sid];
    }
    id delegate = browser ? [gDelegates objectForKey:browser] : nil;
    if (!delegate) { dispatch_async(dispatch_get_main_queue(), ^{ done(); }); return; }
    // How each group looked, so one Dia dropped when it emptied can be rebuilt.
    NSMutableDictionary<NSString *, NSDictionary *> *looks = [NSMutableDictionary dictionary];
    for (NSDictionary *e in entries) if ([e[@"groupId"] isKindOfClass:NSString.class] && !looks[e[@"groupId"]]) looks[e[@"groupId"]] = e;
    groupsOfBrowser(browser, ^(NSArray *groups) {
    NSMutableSet *alive = [NSMutableSet set];
    for (id g in groups) { @try { id gid = [g valueForKey:@"groupId"]; if (gid) [alive addObject:gid]; } @catch (__unused NSException *e) {} }
    Class propsClass = NSClassFromString(@"ArcTabGroupProperties");
    // One call at a time: Dia applies group changes in order.
    __block void (^next)(NSUInteger);
    void (^step)(NSUInteger) = ^(NSUInteger i) {
        void (^after)(id) = ^(__unused id result) { dispatch_async(dispatch_get_main_queue(), ^{ next(i + 1); }); };
        if (i < order.count && ![alive containsObject:order[i]] && propsClass) {
            NSDictionary *look = looks[order[i]];
            id props = [propsClass new];
            @try {
                [props setValue:look[@"title"] ?: @"" forKey:@"title"];
                if (look[@"color"]) [props setValue:look[@"color"] forKey:@"color"];
                if (look[@"collapsed"]) [props setValue:look[@"collapsed"] forKey:@"collapsed"];
            } @catch (NSException *e) { NSLog(@"[daypatch] restore props: %@", e); }
            ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(delegate, @selector(browser:createTabGroupWithSessionIds:properties:completion:),
                browser, byGroup[order[i]], props, after);
        } else if (i < order.count) {
            ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(delegate, @selector(browser:addTabsToGroupWithId:sessionIds:completion:),
                browser, order[i], byGroup[order[i]], after);
        } else if (i == order.count && loose.count) {
            ((void (*)(id, SEL, id, id, id))objc_msgSend)(delegate, @selector(browser:removeTabsFromGroupWithSessionIds:completion:),
                browser, loose, ^(__unused id result) { dispatch_async(dispatch_get_main_queue(), ^{ next(i + 1); }); });
        } else { void (^d)(void) = done; next = nil; d(); }   // `d` outlives this block once `next` drops it
    };
    next = step;
    next(0);
    });
}
