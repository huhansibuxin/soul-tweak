// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.6.0  (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  ───────────────────────────── 本版为「诊断 + 可远程 bisect」版 ─────────────
//  v1.5.0 实机结论：高度归零取消后输入栏正常，但「聊天记录不在」依旧。
//  老板新证据（关键）：**星球没修好的版本(v1.2)聊天记录是好的；星球修好之后(v1.3+)
//  聊天记录就没了** ⇒ 元凶在「修星球」那一批改动里（隐藏 UITabBarButton / 重排 /
//  默认进聊天 / SOTabBar 的 layoutSubviews hook），**不是**那排快捷功能。
//
//  本版做两件事：
//   1) 【可远程 bisect】所有功能开关改从沙盒文件读取：
//        Documents/soulslim.cfg   (key=0/1, 缺省=开启)
//        planet / publish / relayout / default_chat / topfunc / aigc / emoji
//      ⇒ 改完 cfg 用 killall+uiopen 重启即可逐项排除，无需重新编译。
//   2) 【完整视图树 dump】装载后 / tab 控制器出现后 / 延迟 2.5s / 6s 各 dump 一次：
//        所有 UIWindow 的完整子视图树（类名 + frame + hidden + alpha），
//        UIScrollView 附 contentSize/contentOffset，UITableView 附 sections/rows。
//      ⇒ 直接看聊天页到底有没有消息列表、行数是多少、被谁挡了。
// ============================================================================

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <substrate.h>
#include <unistd.h>

#pragma mark - 开关（从 Documents/soulslim.cfg 读取；缺省=开启）

static NSString *SSCfgPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/soulslim.cfg"];
}

static NSDictionary *SSFlags(void) {
    static NSDictionary *d = nil;
    if (d) return d;
    NSMutableDictionary *m = [NSMutableDictionary dictionary];
    NSString *s = [NSString stringWithContentsOfFile:SSCfgPath() encoding:NSUTF8StringEncoding error:NULL];
    for (NSString *raw in [s componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (!line.length || [line hasPrefix:@"#"]) continue;
        NSRange eq = [line rangeOfString:@"="];
        if (eq.location == NSNotFound) continue;
        NSString *k = [[line substringToIndex:eq.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        NSString *v = [[line substringFromIndex:eq.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (k.length) m[k] = v;
    }
    d = m; return d;
}

static BOOL SSFlag(NSString *k, BOOL def) {
    id v = SSFlags()[k];
    if (!v) return def;
    return [v integerValue] != 0;
}

static BOOL kHidePlanet     = YES;
static BOOL kHidePublish    = YES;
static BOOL kHideAIGCBtn    = YES;
static BOOL kHideEmojiAssoc = YES;
static BOOL kHideTopFunc    = YES;
static BOOL kRelayoutTabBar = YES;
static BOOL kDefaultToChat  = YES;
static BOOL kVerboseLog     = YES;
static BOOL kDiag           = YES;

#pragma mark - 日志

static NSString *SSLogPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/soulslim.log"];
}

static void SSLog(NSString *fmt, ...) {
    if (!kVerboseLog) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[SoulSlim] %@", msg);
    NSString *line = [NSString stringWithFormat:@"[SoulSlim] %@\n", msg];
    FILE *f = fopen(SSLogPath().UTF8String, "a");
    if (f) { fputs(line.UTF8String, f); fclose(f); }
}

static void SSLogBlock(NSString *block) {
    for (NSString *line in [block componentsSeparatedByString:@"\n"]) {
        if (line.length) SSLog(@"%@", line);
    }
}

#pragma mark - 工具

static id SSCall0(id obj, NSString *selName) {
    SEL s = NSSelectorFromString(selName);
    if (!obj || ![obj respondsToSelector:s]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(obj, s);
}

static void SSHideView(id v) {
    if (!v || ![v isKindOfClass:[UIView class]]) return;
    UIView *view = (UIView *)v;
    view.hidden = YES;
    view.alpha  = 0.0;
    view.userInteractionEnabled = NO;
}

static NSString *SSButtonLabelText(UIView *btn) {
    for (UIView *sv in btn.subviews) {
        id t = SSCall0(sv, @"text");
        if ([t isKindOfClass:[NSString class]] && [(NSString *)t length] > 0) return t;
        for (UIView *sv2 in sv.subviews) {
            id t2 = SSCall0(sv2, @"text");
            if ([t2 isKindOfClass:[NSString class]] && [(NSString *)t2 length] > 0) return t2;
        }
    }
    return nil;
}

static BOOL SSIsTabBarButton(UIView *v) {
    NSString *cls = NSStringFromClass([v class]);
    return [cls isEqualToString:@"UITabBarButton"] || [cls containsString:@"TabBarButton"];
}

static void SSMoveCenterX(id v, CGFloat x) {
    if (!v || ![v isKindOfClass:[UIView class]]) return;
    UIView *view = (UIView *)v;
    CGPoint c = view.center; c.x = x; view.center = c;
}

static CGFloat SSBarWidth(id bar) {
    CGFloat w = ((UIView *)bar).bounds.size.width;
    return (w > 0) ? w : 430.0;
}

#pragma mark - 底部栏：隐藏星球 / 发布

static void SSApplyTabBarHiding(id bar) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    CGFloat barCenterX = barV.bounds.size.width / 2.0;

    for (UIView *sv in barV.subviews) {
        if (!SSIsTabBarButton(sv)) continue;
        NSString *lab = SSButtonLabelText(sv);

        if (kHidePlanet && lab && [lab isEqualToString:@"星球"]) {
            if (!sv.hidden) SSLog(@"hide planet button (星球)");
            SSHideView(sv);
            continue;
        }
        if (kHidePublish && (lab == nil || lab.length == 0) &&
            fabs(sv.center.x - barCenterX) < 60.0) {
            if (!sv.hidden) SSLog(@"hide publish/center button");
            SSHideView(sv);
            continue;
        }
    }

    if (kHidePlanet) {
        SSHideView(SSCall0(bar, @"firstItem_select"));
        SSHideView(SSCall0(bar, @"firstItem_unselect"));
    }
    if (kHidePublish) {
        SSHideView(SSCall0(bar, @"publishItem"));
        SSHideView(SSCall0(bar, @"publishImgView"));
    }
}

#pragma mark - 底部栏：重排（广场1/6 · 聊天1/2 · 自己5/6）

static void SSRelayoutTabBar(id bar) {
    if (!kRelayoutTabBar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    CGFloat W = SSBarWidth(bar);

    NSString *titles[3] = { @"广场", @"聊天", @"自己" };
    CGFloat   target[3] = { W * (1.0 / 6.0), W * 0.5, W * (5.0 / 6.0) };

    for (UIView *sv in barV.subviews) {
        if (!SSIsTabBarButton(sv)) continue;
        NSString *lab = SSButtonLabelText(sv);
        if (!lab.length) continue;
        for (int i = 0; i < 3; i++) {
            if (![lab isEqualToString:titles[i]]) continue;
            CGRect f = sv.frame;
            CGFloat newX = target[i] - f.size.width / 2.0;
            if (fabs(f.origin.x - newX) > 0.5) {
                f.origin.x = newX;
                sv.frame = f;
                SSLog(@"relayout button %@ -> center %.1f", lab, target[i]);
            }
        }
    }

    NSArray *groups = @[
        @[ SSCall0(bar, @"secondItem_select") ?: [NSNull null],
           SSCall0(bar, @"secondItem_unselect") ?: [NSNull null] ],
        @[ SSCall0(bar, @"fourthItem_select") ?: [NSNull null],
           SSCall0(bar, @"fourthItem_unselect") ?: [NSNull null] ],
        @[ SSCall0(bar, @"userItem") ?: [NSNull null] ],
    ];
    for (int i = 0; i < 3; i++) {
        for (id iv in groups[i]) {
            if (![iv isKindOfClass:[UIView class]]) continue;
            CGFloat cur = ((UIView *)iv).center.x;
            if (fabs(cur - target[i]) > 0.5) {
                SSMoveCenterX(iv, target[i]);
                SSLog(@"relayout icon %@ -> center %.1f", titles[i], target[i]);
            }
        }
    }
}

#pragma mark - SOTabBar hooks

static BOOL gInTabBarLayout = NO;

static void (*orig_setupTabBarLottieItems)(id, SEL);
static void hook_setupTabBarLottieItems(id self, SEL _cmd) {
    orig_setupTabBarLottieItems(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}

static void (*orig_tabBarLayoutSubviews)(id, SEL);
static void hook_tabBarLayoutSubviews(id self, SEL _cmd) {
    orig_tabBarLayoutSubviews(self, _cmd);
    if (gInTabBarLayout) return;
    gInTabBarLayout = YES;
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
    gInTabBarLayout = NO;
}

#pragma mark - 诊断：完整视图树 dump

static void SSDescribeNode(UIView *v, int depth, NSMutableString *out, int *count) {
    if (*count > 500 || depth > 14) return;
    (*count)++;
    NSString *cn = NSStringFromClass([v class]);
    NSMutableString *extra = [NSMutableString string];
    if ([v isKindOfClass:[UIScrollView class]]) {
        UIScrollView *sv = (UIScrollView *)v;
        [extra appendFormat:@" content=%@ off=%@",
            NSStringFromCGSize(sv.contentSize), NSStringFromCGPoint(sv.contentOffset)];
    }
    if ([v isKindOfClass:[UITableView class]]) {
        UITableView *tv = (UITableView *)v;
        NSInteger secs = [tv numberOfSections];
        NSMutableString *rows = [NSMutableString string];
        for (NSInteger i = 0; i < secs && i < 4; i++) {
            [rows appendFormat:@"%ld,", (long)[tv numberOfRowsInSection:i]];
        }
        [extra appendFormat:@" secs=%ld rows=[%@]", (long)secs, rows];
    }
    [out appendFormat:@"%*s%@ f=%@ h=%d a=%.1f%@\n",
        depth * 2, "", cn, NSStringFromCGRect(v.frame), v.hidden, v.alpha, extra];
    for (UIView *sv in v.subviews) SSDescribeNode(sv, depth + 1, out, count);
}

static void SSRunLayoutDump(NSString *tag) {
    NSMutableString *out = [NSMutableString stringWithFormat:@"\n==== dump[%@] ====", tag];
    NSArray<UIWindow *> *wins = [UIApplication sharedApplication].windows;
    for (NSUInteger i = 0; i < wins.count; i++) {
        UIWindow *w = wins[i];
        [out appendFormat:@"\n-- window[%lu] %@ key=%d hidden=%d --",
            (unsigned long)i, NSStringFromClass([w class]), w.isKeyWindow, w.hidden];
        int count = 0;
        SSDescribeNode(w, 0, out, &count);
    }
    [out appendString:@"\n==== dump end ===="];
    SSLogBlock(out);
}

#pragma mark - NewTabBarController hooks

static void SSLogTabVCs(id ctrl) {
    if (![ctrl isKindOfClass:[UITabBarController class]]) return;
    UITabBarController *tc = (UITabBarController *)ctrl;
    NSMutableString *s = [NSMutableString string];
    NSArray *vcs = tc.viewControllers;
    for (NSInteger i = 0; i < (NSInteger)vcs.count; i++) {
        [s appendFormat:@"[%ld]%@ ", (long)i, NSStringFromClass([vcs[i] class])];
    }
    SSLog(@"tabVCs: %@ | selected=%ld (%@)", s, (long)tc.selectedIndex,
          NSStringFromClass([tc.selectedViewController class]));
}

static void SSForceDefaultTab(id ctrl) {
    static int attempts = 0;
    if (!kDefaultToChat || attempts >= 3) return;
    if (![ctrl isKindOfClass:[UITabBarController class]]) return;
    attempts++;
    UITabBarController *tc = (UITabBarController *)ctrl;
    NSArray *items = tc.tabBar.items;
    NSInteger idx = NSNotFound;
    NSMutableString *titles = [NSMutableString string];
    for (NSInteger i = 0; i < (NSInteger)items.count; i++) {
        UITabBarItem *it = items[i];
        [titles appendFormat:@"[%ld]%@ ", (long)i, it.title ?: @"(nil)"];
        if (it.title && [it.title containsString:@"聊天"]) idx = i;
    }
    if (attempts == 1) SSLog(@"tab items: %@ (selected=%ld)", titles, (long)tc.selectedIndex);
    if (idx == NSNotFound) {
        NSArray *vcs = tc.viewControllers;
        for (NSInteger i = 0; i < (NSInteger)vcs.count; i++) {
            NSString *cn = NSStringFromClass([vcs[i] class]);
            if ([cn containsString:@"Chat"] || [cn containsString:@"Message"] || [cn containsString:@"Session"]) { idx = i; break; }
        }
    }
    if (idx != NSNotFound && tc.selectedIndex != idx) {
        SSLog(@"force default tab -> %ld", (long)idx);
        tc.selectedIndex = idx;
    }
}

static void (*orig_tabCtrlViewDidAppear)(id, SEL, BOOL);
static void hook_tabCtrlViewDidAppear(id self, SEL _cmd, BOOL animated) {
    orig_tabCtrlViewDidAppear(self, _cmd, animated);
    SSLogTabVCs(self);
    SSForceDefaultTab(self);
    __block id c = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SSForceDefaultTab(c); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SSForceDefaultTab(c); });

    static BOOL scheduled = NO;
    if (!scheduled && kDiag) {
        scheduled = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SSLogTabVCs(c);
            SSRunLayoutDump(@"2.5s");
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SSLogTabVCs(c);
            SSRunLayoutDump(@"6.0s");
        });
    }
}

#pragma mark - SOInputBar hooks（AI 灯泡）

static void (*orig_setShowAIGCChatTopicBtn)(id, SEL, BOOL);
static void hook_setShowAIGCChatTopicBtn(id self, SEL _cmd, BOOL show) {
    orig_setShowAIGCChatTopicBtn(self, _cmd, kHideAIGCBtn ? NO : show);
    if (kHideAIGCBtn) SSHideView(SSCall0(self, @"AIGCChatTopicButton"));
}
static BOOL (*orig_showAIGCChatTopicBtn)(id, SEL);
static BOOL hook_showAIGCChatTopicBtn(id self, SEL _cmd) { if (kHideAIGCBtn) return NO; return orig_showAIGCChatTopicBtn(self, _cmd); }
static void (*orig_aigcChatTopicAction)(id, SEL);
static void hook_aigcChatTopicAction(id self, SEL _cmd) { if (kHideAIGCBtn) return; orig_aigcChatTopicAction(self, _cmd); }

#pragma mark - 联想表情 hooks

static void (*orig_assocShow_playShow)(id, SEL);
static void hook_assocShow_playShow(id self, SEL _cmd) { if (kHideEmojiAssoc) return; orig_assocShow_playShow(self, _cmd); }
static void (*orig_assocNewShow_playShow)(id, SEL);
static void hook_assocNewShow_playShow(id self, SEL _cmd) { if (kHideEmojiAssoc) return; orig_assocNewShow_playShow(self, _cmd); }
static void (*orig_assocShow_updateEmoji)(id, SEL, id, id);
static void hook_assocShow_updateEmoji(id self, SEL _cmd, id m, id k) { if (kHideEmojiAssoc) return; orig_assocShow_updateEmoji(self, _cmd, m, k); }
static void (*orig_assocShow_updateExpr)(id, SEL, id, id);
static void hook_assocShow_updateExpr(id self, SEL _cmd, id m, id k) { if (kHideEmojiAssoc) return; orig_assocShow_updateExpr(self, _cmd, m, k); }
static void (*orig_assocNewShow_updateExpr)(id, SEL, id, id);
static void hook_assocNewShow_updateExpr(id self, SEL _cmd, id m, id k) { if (kHideEmojiAssoc) return; orig_assocNewShow_updateExpr(self, _cmd, m, k); }
static void (*orig_gcKb_request)(id, SEL, id);
static void hook_gcKb_request(id self, SEL _cmd, id text) { if (kHideEmojiAssoc) return; orig_gcKb_request(self, _cmd, text); }
static void (*orig_vrKb_request)(id, SEL, id);
static void hook_vrKb_request(id self, SEL _cmd, id text) { if (kHideEmojiAssoc) return; orig_vrKb_request(self, _cmd, text); }

#pragma mark - 快捷功能条（只视觉淡出）

static void SSFadeTopFuncCells(UIView *v) {
    for (UIView *sv in v.subviews) {
        NSString *cn = NSStringFromClass([sv class]);
        if ([cn containsString:@"TopFuncListCell"] || [cn containsString:@"TopFuncItem"]) {
            sv.alpha = 0.0;
            sv.userInteractionEnabled = NO;
        }
        SSFadeTopFuncCells(sv);
    }
}

static void (*orig_topFuncList_layoutSubviews)(id, SEL);
static void hook_topFuncList_layoutSubviews(id self, SEL _cmd) {
    orig_topFuncList_layoutSubviews(self, _cmd);
    if (!kHideTopFunc) return;
    SSFadeTopFuncCells((UIView *)self);
    static BOOL once = NO;
    if (!once) { once = YES; SSLog(@"topFunc visual fade applied (布局/高度未改动)"); }
}

#pragma mark - 装载

static Class SSClass(NSString *name) {
    Class c = objc_getClass(name.UTF8String);
    SSLog(@"class %@ -> %s", name, c ? "OK" : "NOT FOUND");
    return c;
}
static void SSHook(Class c, NSString *sel, IMP imp, IMP *orig) {
    if (!c) return;
    Method m = class_getInstanceMethod(c, NSSelectorFromString(sel));
    if (!m) { SSLog(@"  (skip %@ : method not found)", sel); return; }
    MSHookMessageEx(c, NSSelectorFromString(sel), imp, orig);
}

%ctor {
    @autoreleasepool {
        // ---- 先读沙盒开关（缺省=全开；写 Documents/soulslim.cfg 可逐项关闭）----
        kHidePlanet     = SSFlag(@"planet",       YES);
        kHidePublish    = SSFlag(@"publish",      YES);
        kRelayoutTabBar = SSFlag(@"relayout",     YES);
        kDefaultToChat  = SSFlag(@"default_chat", YES);
        kHideTopFunc    = SSFlag(@"topfunc",      YES);
        kHideAIGCBtn    = SSFlag(@"aigc",         YES);
        kHideEmojiAssoc = SSFlag(@"emoji",        YES);
        kDiag           = SSFlag(@"diag",         YES);

        SSLog(@"=== SoulSlim v1.6.0 loaded (pid=%d) ===", getpid());
        SSLog(@"flags: planet=%d publish=%d relayout=%d default_chat=%d topfunc=%d aigc=%d emoji=%d diag=%d",
              kHidePlanet, kHidePublish, kRelayoutTabBar, kDefaultToChat,
              kHideTopFunc, kHideAIGCBtn, kHideEmojiAssoc, kDiag);

        Class tabBar = SSClass(@"SOTabBar");
        SSHook(tabBar, @"_setupTabBarLottieItems", (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
        SSHook(tabBar, @"layoutSubviews",          (IMP)&hook_tabBarLayoutSubviews,     (IMP *)&orig_tabBarLayoutSubviews);

        SSHook(SSClass(@"NewTabBarController"), @"viewDidAppear:",
               (IMP)&hook_tabCtrlViewDidAppear, (IMP *)&orig_tabCtrlViewDidAppear);

        Class inputBar = SSClass(@"SOInputBar");
        SSHook(inputBar, @"setShowAIGCChatTopicBtn:", (IMP)&hook_setShowAIGCChatTopicBtn, (IMP *)&orig_setShowAIGCChatTopicBtn);
        SSHook(inputBar, @"showAIGCChatTopicBtn",     (IMP)&hook_showAIGCChatTopicBtn,     (IMP *)&orig_showAIGCChatTopicBtn);
        SSHook(inputBar, @"aigcChatTopicAction",      (IMP)&hook_aigcChatTopicAction,      (IMP *)&orig_aigcChatTopicAction);

        Class assocShow = SSClass(@"SOAssociateEmojiShowView");
        SSHook(assocShow, @"playShow", (IMP)&hook_assocShow_playShow, (IMP *)&orig_assocShow_playShow);
        SSHook(assocShow, @"updateShowViewWithEmojiModels:EmojiKey:",           (IMP)&hook_assocShow_updateEmoji, (IMP *)&orig_assocShow_updateEmoji);
        SSHook(assocShow, @"updateShowViewWithExpressionModels:expressionKey:", (IMP)&hook_assocShow_updateExpr,  (IMP *)&orig_assocShow_updateExpr);

        Class assocNewShow = SSClass(@"SOAssociateEmojiNewShowView");
        SSHook(assocNewShow, @"playShow", (IMP)&hook_assocNewShow_playShow, (IMP *)&orig_assocNewShow_playShow);
        SSHook(assocNewShow, @"updateShowViewWithExpressionModels:expressionKey:", (IMP)&hook_assocNewShow_updateExpr, (IMP *)&orig_assocNewShow_updateExpr);

        SSHook(SSClass(@"SOGCChatKeyBoardView"),    @"requestEmojiAssociateWithText:", (IMP)&hook_gcKb_request, (IMP *)&orig_gcKb_request);
        SSHook(SSClass(@"SOVoiceRoomKeyboardView"), @"requestEmojiAssociateWithText:", (IMP)&hook_vrKb_request, (IMP *)&orig_vrKb_request);

        Class topFuncView = SSClass(@"SAKeyboardTopFuncListView");
        SSHook(topFuncView, @"layoutSubviews", (IMP)&hook_topFuncList_layoutSubviews, (IMP *)&orig_topFuncList_layoutSubviews);
    }
}
