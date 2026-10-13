// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.8.0  (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  ─────────────── v1.8.0 实机定位 & 修复「聊天记录消失」真根因 ───────────────
//  设备实测：聊天数据一直都在（Documents/SOIMDB/Souler_<uid>.db 7.5MB，启动时仍在写），
//  不是数据被删，而是 UI 被"隐藏"。
//  导出聊天页视图树后看到：
//      SoulChatList.SOChatTabHScrollView  content={860,761}  offset={430,0}
//        UIView f={{430,0},{430,761}}      ← 空的第 2 页（无任何 cell）
//  聊天页是个横向分页容器，被"提前硬切"后 contentOffset 停在半宽(≈430)的空页。
//  元凶 = default_chat：v1.7 及以前在 NewTabBarController.viewDidAppear: 里当场
//  设 selectedIndex=聊天页，此刻 App 启动流程未完成 + App 之后又把 tab 改回广场，
//  两方竞争把聊天页分页 offset 顶歪。
//  （此前把锅推给 aigc 是误判：每次二分 dump 里 default_chat 都恰好是 1，从未单独关过。）
//
//  修复：default_chat 改为「延迟 2.2s 到 App 稳定后再切」+「分页 offset 兜底复位」
//        + 「短暂守夜(共5拍)」防止 App 启动后段把 tab 改回广场。
//  同时把 aigc 恢复为完整功能（aigc_get 缺省恢复为 1）—— 已证清白。
//
//  ─────────────────── v1.6.0 远程二分（SSH killall+uiopen+cfg）实测结论 ─────────
//  依次关掉各功能、逐项回归「聊天记录是否还在」，得到：
//    planet=0 publish=0 relayout=0 topfunc=0 aigc=0 emoji=0  →  聊天记录正常 ✔
//    逐项打开后，**只有 `aigc` 一开就复现「聊天记录消失」**（emoji 关掉也照样复现）。
//  ⇒ 真凶是聊天输入栏 AI 灯泡这一组 hook（SOInputBar），与底部栏/重排/功能条无关。
//     （老板原来以为的「星球修好后才坏」是巧合。）
//
//  本版把 aigc 拆成 4 个独立子开关，一次构建即可精确到「哪一句」：
//     aigc        总开关（1=处理 AI 灯泡）
//     aigc_get    是否覆盖 getter  showAIGCChatTopicBtn -> NO   （v1.6 默认 YES，头号嫌疑）
//     aigc_set    是否强制 setter 参数为 NO
//     aigc_hide   是否把 AIGCChatTopicButton 视图隐藏
//     aigc_action 是否拦截点击 aigcChatTopicAction
//  缺省值已改为：get=0 set=1 hide=1 action=1（即先去掉最可疑的 getter 覆盖）。
//
//  其余功能开关（沙盒 Documents/soulslim.cfg, key=0/1, 缺省=开启）：
//     planet / publish / relayout / default_chat / topfunc / emoji / diag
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

// aigc 子开关（v1.7.0，用于精确定位是哪一句干掉聊天记录）
static BOOL kAigcGet        = YES;  // 覆盖 getter showAIGCChatTopicBtn -> NO（已证与聊天记录无关，恢复）
static BOOL kAigcSet        = YES;  // 强制 setter 参数为 NO
static BOOL kAigcHide       = YES;  // 隐藏 AIGCChatTopicButton 视图
static BOOL kAigcAction     = YES;  // 拦截点击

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

// 找"聊天"tab 的索引
static NSInteger SSFindChatTabIndex(UITabBarController *tc) {
    NSArray *items = tc.tabBar.items;
    NSInteger idx = NSNotFound;
    NSMutableString *titles = [NSMutableString string];
    for (NSInteger i = 0; i < (NSInteger)items.count; i++) {
        UITabBarItem *it = items[i];
        [titles appendFormat:@"[%ld]%@ ", (long)i, it.title ?: @"(nil)"];
        if (it.title && [it.title containsString:@"聊天"]) idx = i;
    }
    SSLog(@"tab items: %@ (selected=%ld)", titles, (long)tc.selectedIndex);
    if (idx == NSNotFound) {
        NSArray *vcs = tc.viewControllers;
        for (NSInteger i = 0; i < (NSInteger)vcs.count; i++) {
            NSString *cn = NSStringFromClass([vcs[i] class]);
            if ([cn containsString:@"Chat"] || [cn containsString:@"Message"] || [cn containsString:@"Session"]) { idx = i; break; }
        }
    }
    return idx;
}

// 聊天页是横向分页容器 SoulChatList.SOChatTabHScrollView（content=2*屏宽）。
// 被"提前硬切"时它的 contentOffset 会被顶到半宽(≈430)，停在空的第 2 页，
// 表现就是"聊天记录空了"。这里把它复位回第 1 页。
static void SSWalkFixChatOffset(UIView *v, int depth) {
    if (depth > 40) return;
    NSString *cn = NSStringFromClass([v class]);
    if ([v isKindOfClass:[UIScrollView class]] && [cn containsString:@"SOChatTabHScrollView"]) {
        UIScrollView *sv = (UIScrollView *)v;
        if (sv.contentOffset.x != 0) {
            SSLog(@"fix chat tab offset x=%.1f -> 0 (%@)", sv.contentOffset.x, cn);
            [sv setContentOffset:CGPointMake(0, sv.contentOffset.y) animated:NO];
        }
    }
    for (UIView *sub in v.subviews) SSWalkFixChatOffset(sub, depth + 1);
}

static UIWindow *SSKeyWindow(void) {
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (w.isKeyWindow) return w;
        }
    }
    return [UIApplication sharedApplication].keyWindow;
}

static void SSFixChatTabScroll(void) {
    UIWindow *w = SSKeyWindow();
    if (w) SSWalkFixChatOffset(w, 0);
}

static BOOL gDidDefaultChat = NO;
static int  gChatGuardTicks = 0;

// 延迟到 App 就绪后再切（不再在 viewDidAppear 当场硬切），并做短暂"守夜"，
// 因为 App 启动流程后段可能把 selectedIndex 改回默认广场页。
static void SSEnsureChatTab(id ctrl) {
    if (!kDefaultToChat) return;
    if (![ctrl isKindOfClass:[UITabBarController class]]) return;
    UITabBarController *tc = (UITabBarController *)ctrl;
    NSInteger idx = SSFindChatTabIndex(tc);
    if (idx == NSNotFound) return;
    if (tc.selectedIndex != idx) {
        SSLog(@"default_chat: select chat tab %ld (was %ld)", (long)idx, (long)tc.selectedIndex);
        tc.selectedIndex = idx;
    }
    // 切过去之后 contentOffset 才有意义 -> 兜底复位分页
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SSFixChatTabScroll();
    });
    if (++gChatGuardTicks < 5) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SSEnsureChatTab(ctrl);
        });
    }
}

static void (*orig_tabCtrlViewDidAppear)(id, SEL, BOOL);
static void hook_tabCtrlViewDidAppear(id self, SEL _cmd, BOOL animated) {
    orig_tabCtrlViewDidAppear(self, _cmd, animated);
    SSLogTabVCs(self);

    // ★ v1.8.0 修复：不再在 viewDidAppear 当场硬切 selectedIndex —— 那时 App
    //   还没就绪，会把聊天页横向分页 SOChatTabHScrollView 的 contentOffset 顶到
    //   半宽(≈430)，停在空的第 2 页，表现就是"聊天记录没了"。
    //   改为延迟到 App 稳定后再切，并做 offset 兜底复位 + 短暂守夜。
    if (kDefaultToChat && !gDidDefaultChat) {
        gDidDefaultChat = YES;
        gChatGuardTicks = 0;
        __block id c = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SSEnsureChatTab(c);
        });
    }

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
    if (!kHideAIGCBtn) { orig_setShowAIGCChatTopicBtn(self, _cmd, show); return; }
    orig_setShowAIGCChatTopicBtn(self, _cmd, kAigcSet ? NO : show);
    if (kAigcHide) SSHideView(SSCall0(self, @"AIGCChatTopicButton"));
}
static BOOL (*orig_showAIGCChatTopicBtn)(id, SEL);
static BOOL hook_showAIGCChatTopicBtn(id self, SEL _cmd) {
    if (kHideAIGCBtn && kAigcGet) return NO;
    return orig_showAIGCChatTopicBtn(self, _cmd);
}
static void (*orig_aigcChatTopicAction)(id, SEL);
static void hook_aigcChatTopicAction(id self, SEL _cmd) {
    if (kHideAIGCBtn && kAigcAction) return;
    orig_aigcChatTopicAction(self, _cmd);
}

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
        kAigcGet        = SSFlag(@"aigc_get",     YES);
        kAigcSet        = SSFlag(@"aigc_set",     YES);
        kAigcHide       = SSFlag(@"aigc_hide",    YES);
        kAigcAction     = SSFlag(@"aigc_action",  YES);

        SSLog(@"=== SoulSlim v1.8.0 loaded (pid=%d) ===", getpid());
        SSLog(@"flags: planet=%d publish=%d relayout=%d default_chat=%d topfunc=%d aigc=%d emoji=%d diag=%d | aigc_get=%d aigc_set=%d aigc_hide=%d aigc_action=%d",
              kHidePlanet, kHidePublish, kRelayoutTabBar, kDefaultToChat,
              kHideTopFunc, kHideAIGCBtn, kHideEmojiAssoc, kDiag,
              kAigcGet, kAigcSet, kAigcHide, kAigcAction);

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
