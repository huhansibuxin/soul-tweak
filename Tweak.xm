// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.3.0  (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  目标：
//   1) 底部栏「星球」      —— 隐藏真正的 UITabBarButton(星球) + 禁用交互
//   2) 底部栏「发布瞬间」  —— 隐藏中心按钮 + 拦截 presentPublishPage
//   3) 聊天输入栏 AI 灯泡  —— SOInputBar
//   4) 输入文字自动弹「联想表情」—— SOAssociateEmoji* playShow / 键盘 request
//   5) 未开键盘时那一排功能（下午好啊/礼物/桌球/烛光晚餐/送他惊喜…）
//                         —— SAKeyboardTopFuncListView（键盘上方功能条）
//   6) 底部重排：广场(1/6) / 聊天(1/2) / 自己(5/6) 平均分布
//   7) 默认进入「聊天」页（原来默认是「广场」）
//
//  v1.3.0 关键修正（依据设备运行时视图树 dump）：
//   * SOTabBar 是 UITabBar 子类，底部真正的可点按钮是系统 UITabBarButton，
//     Lottie(SOLOTAnimationView) 只是叠在上面的装饰图标 —— 之前只隐藏 Lottie
//     所以图标消失但按钮仍可点。现在直接隐藏 UITabBarButton。
//   * 重排改为移动 UITabBarButton 本体（之前误移 label，且中心坐标取错坐标系）。
//   * 挂钩策略：只挂精确类名。
// ============================================================================

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <substrate.h>
#include <unistd.h>

#pragma mark - 开关

static BOOL kHidePlanet     = YES;
static BOOL kHidePublish    = YES;
static BOOL kHideAIGCBtn    = YES;
static BOOL kHideEmojiAssoc = YES;
static BOOL kHideTopFunc    = YES;   // 未开键盘时那一排功能
static BOOL kRelayoutTabBar = YES;   // 广场/聊天/自己 平均分布
static BOOL kDefaultToChat  = YES;   // 默认进入「聊天」
static BOOL kVerboseLog     = YES;
static BOOL kDumpTabBar     = YES;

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

static NSString *SSDescOf(id v) {
    if (!v) return @"(nil)";
    if (![v isKindOfClass:[UIView class]])
        return [NSString stringWithFormat:@"<%@ %p>", NSStringFromClass([v class]), v];
    UIView *view = (UIView *)v;
    NSString *text = nil;
    id t = SSCall0(view, @"text");
    if ([t isKindOfClass:[NSString class]]) text = t;
    return [NSString stringWithFormat:@"<%@ %p f=%@ hidden=%d alpha=%.1f%@>",
            NSStringFromClass([view class]), view,
            NSStringFromCGRect(view.frame), view.hidden, view.alpha,
            text.length ? [NSString stringWithFormat:@" text=%@", text] : @""];
}

static void SSDumpTree(UIView *v, int depth) {
    if (!v || depth > 6) return;
    NSMutableString *pad = [NSMutableString string];
    for (int i = 0; i < depth; i++) [pad appendString:@"  "];
    SSLog(@"%@%@", pad, SSDescOf(v));
    for (UIView *s in v.subviews) SSDumpTree(s, depth + 1);
}

// 递归找 text == 目标的视图
static void SSFindTextViews(UIView *root, NSString *want, NSMutableArray *out) {
    for (UIView *v in root.subviews) {
        id t = SSCall0(v, @"text");
        if ([t isKindOfClass:[NSString class]] && [t isEqualToString:want]) [out addObject:v];
        SSFindTextViews(v, want, out);
    }
}

// 取一个 UITabBarButton 的文案（其内部 UITabBarButtonLabel）
static NSString *SSButtonLabelText(UIView *btn) {
    for (UIView *sv in btn.subviews) {
        id t = SSCall0(sv, @"text");
        if ([t isKindOfClass:[NSString class]] && [(NSString *)t length] > 0) return t;
        // 再深一层
        for (UIView *sv2 in sv.subviews) {
            id t2 = SSCall0(sv2, @"text");
            if ([t2 isKindOfClass:[NSString class]] && [(NSString *)t2 length] > 0) return t2;
        }
    }
    return nil;
}

// 判断是否是系统 tab 按钮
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

/// 隐藏星球 / 发布（★ 直接作用在真正的 UITabBarButton 上）
static void SSApplyTabBarHiding(id bar) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;

    if (kHidePlanet || kHidePublish) {
        for (UIView *sv in barV.subviews) {
            if (!SSIsTabBarButton(sv)) continue;
            NSString *lab = SSButtonLabelText(sv);
            if (kHidePlanet && lab && [lab isEqualToString:@"星球"]) {
                SSHideView(sv);
                SSLog(@"hide planet button (%@)", lab);
            } else if (kHidePublish && (lab == nil || lab.length == 0)) {
                // 中心无文案的按钮 = 发布位
                SSHideView(sv);
                SSLog(@"hide publish/center button");
            }
        }
    }
    // 叠加的 Lottie 装饰图标也一并隐藏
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

/// 重排：把 UITabBarButton 本体 + 对应 Lottie 装饰图标移到等分位
static void SSRelayoutTabBar(id bar) {
    if (!kRelayoutTabBar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    CGFloat W = SSBarWidth(bar);

    NSString *titles[3] = { @"广场", @"聊天", @"自己" };
    CGFloat   target[3] = { W * (1.0 / 6.0), W * 0.5, W * (5.0 / 6.0) };

    // ---- 1) 移动系统按钮本体 ----
    for (UIView *sv in barV.subviews) {
        if (!SSIsTabBarButton(sv)) continue;
        NSString *lab = SSButtonLabelText(sv);
        if (!lab) continue;
        for (int i = 0; i < 3; i++) {
            if ([lab isEqualToString:titles[i]]) {
                CGRect f = sv.frame;
                CGFloat newX = target[i] - f.size.width / 2.0;
                if (fabs(f.origin.x - newX) > 0.5) {
                    f.origin.x = newX;
                    sv.frame = f;
                    SSLog(@"relayout button %@ -> center %.1f", lab, target[i]);
                }
            }
        }
    }

    // ---- 2) 移动叠加的 Lottie 图标（属性直取，最精确）----
    NSArray *groups = @[
        @[ SSCall0(bar, @"secondItem_select") ?: [NSNull null],
           SSCall0(bar, @"secondItem_unselect") ?: [NSNull null] ],   // 广场
        @[ SSCall0(bar, @"fourthItem_select") ?: [NSNull null],
           SSCall0(bar, @"fourthItem_unselect") ?: [NSNull null] ],   // 聊天
        @[ SSCall0(bar, @"userItem") ?: [NSNull null] ],              // 自己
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

// steady-state 一次性 dump（延迟执行，抓真实结构）
static void SSDumpSteady(id bar) {
    static BOOL done = NO;
    if (done || !kDumpTabBar) return;
    if (![bar isKindOfClass:[UIView class]]) return;
    done = YES;
    SSLog(@"======== steady dump ========");
    SSLog(@"bar superclass chain:");
    for (Class c = [bar class]; c && c != [NSObject class]; c = class_getSuperclass(c))
        SSLog(@"   %@", NSStringFromClass(c));
    SSLog(@"isKindOf UITabBar=%d", [bar isKindOfClass:[UITabBar class]]);
    SSDumpTree((UIView *)bar, 0);
    SSLog(@"======== steady dump end ========");
}

#pragma mark - SOTabBar hooks

static BOOL gInTabBarLayout = NO;

static void (*orig_setupTabBarLottieItems)(id, SEL);
static void hook_setupTabBarLottieItems(id self, SEL _cmd) {
    orig_setupTabBarLottieItems(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
    __block id b = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SSDumpSteady(b);
        SSApplyTabBarHiding(b);
        SSRelayoutTabBar(b);
    });
}

static void (*orig_updateUI)(id, SEL);
static void hook_updateUI(id self, SEL _cmd) {
    orig_updateUI(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}

static void (*orig_updateLottieTabBarItem)(id, SEL);
static void hook_updateLottieTabBarItem(id self, SEL _cmd) {
    orig_updateLottieTabBarItem(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}

// ★ 布局后重压：系统每次重排后，我们再修正一次（否则位置会被系统拉回）
static void (*orig_tabBarLayoutSubviews)(id, SEL);
static void hook_tabBarLayoutSubviews(id self, SEL _cmd) {
    orig_tabBarLayoutSubviews(self, _cmd);
    if (gInTabBarLayout) return;
    gInTabBarLayout = YES;
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
    gInTabBarLayout = NO;
}

static void (*orig_setFirstItem_select)(id, SEL, id);
static void hook_setFirstItem_select(id self, SEL _cmd, id v) { orig_setFirstItem_select(self, _cmd, v); if (kHidePlanet) SSHideView(v); }

static void (*orig_setFirstItem_unselect)(id, SEL, id);
static void hook_setFirstItem_unselect(id self, SEL _cmd, id v) { orig_setFirstItem_unselect(self, _cmd, v); if (kHidePlanet) SSHideView(v); }

static void (*orig_setPublishItem)(id, SEL, id);
static void hook_setPublishItem(id self, SEL _cmd, id v) { orig_setPublishItem(self, _cmd, v); if (kHidePublish) SSHideView(v); }

#pragma mark - NewTabBarController hooks

static void (*orig_planetItemSingleTapped)(id, SEL);
static void hook_planetItemSingleTapped(id self, SEL _cmd) { if (kHidePlanet) { SSLog(@"BLOCK planetItemSingleTapped"); return; } orig_planetItemSingleTapped(self, _cmd); }

static void (*orig_presentPublishPage)(id, SEL);
static void hook_presentPublishPage(id self, SEL _cmd) { if (kHidePublish) { SSLog(@"BLOCK presentPublishPage"); return; } orig_presentPublishPage(self, _cmd); }

static void (*orig_tabBarPublishTabDidclicked)(id, SEL, id);
static void hook_tabBarPublishTabDidclicked(id self, SEL _cmd, id arg) { if (kHidePublish) { SSLog(@"BLOCK tabBarPublishTabDidclicked:"); return; } orig_tabBarPublishTabDidclicked(self, _cmd, arg); }

static id (*orig_getPublishButtonView)(id, SEL);
static id hook_getPublishButtonView(id self, SEL _cmd) { id v = orig_getPublishButtonView(self, _cmd); if (kHidePublish) SSHideView(v); return v; }

// ★ 系统 tab 选择闸门（记录类名，便于核实是否命中）
static BOOL (*orig_shouldSelectVC)(id, SEL, id, id);
static BOOL hook_shouldSelectVC(id self, SEL _cmd, id tabBarController, id viewController) {
    if (kHidePlanet) {
        NSString *cls = viewController ? NSStringFromClass([viewController class]) : @"";
        if ([cls containsString:@"Planet"]) {
            SSLog(@"BLOCK tab select -> %@", cls);
            return NO;
        }
    }
    return orig_shouldSelectVC(self, _cmd, tabBarController, viewController);
}

// ★ 默认进入「聊天」：首次出现后强制切到聊天 tab
static void SSForceDefaultTab(id ctrl) {
    static int attempts = 0;
    if (!kDefaultToChat || attempts >= 3) return;
    attempts++;
    if (![ctrl isKindOfClass:[UITabBarController class]]) return;
    UITabBarController *tc = (UITabBarController *)ctrl;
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
    if (idx != NSNotFound && tc.selectedIndex != idx) {
        SSLog(@"force default tab -> %ld", (long)idx);
        tc.selectedIndex = idx;
    }
}

static void (*orig_tabCtrlViewDidAppear)(id, SEL, BOOL);
static void hook_tabCtrlViewDidAppear(id self, SEL _cmd, BOOL animated) {
    orig_tabCtrlViewDidAppear(self, _cmd, animated);
    SSForceDefaultTab(self);
    __block id c = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SSForceDefaultTab(c); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SSForceDefaultTab(c); });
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
static void hook_aigcChatTopicAction(id self, SEL _cmd) { if (kHideAIGCBtn) { SSLog(@"BLOCK aigcChatTopicAction"); return; } orig_aigcChatTopicAction(self, _cmd); }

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
static void hook_gcKb_request(id self, SEL _cmd, id text) { if (kHideEmojiAssoc) { SSLog(@"BLOCK SOGCChatKeyBoardView.requestEmojiAssociateWithText:"); return; } orig_gcKb_request(self, _cmd, text); }
static void (*orig_vrKb_request)(id, SEL, id);
static void hook_vrKb_request(id self, SEL _cmd, id text) { if (kHideEmojiAssoc) { SSLog(@"BLOCK SOVoiceRoomKeyboardView.requestEmojiAssociateWithText:"); return; } orig_vrKb_request(self, _cmd, text); }

#pragma mark - 快捷功能条 hooks（★ 未开键盘时那一排功能）

// VC 侧：不创建 / 不更新 / 不显示
static void (*orig_setupTopFuncListView)(id, SEL);
static void hook_setupTopFuncListView(id self, SEL _cmd) {
    if (kHideTopFunc) { SSLog(@"BLOCK setupTopFuncListView"); return; }
    orig_setupTopFuncListView(self, _cmd);
}
static void (*orig_setupTopFuncListViewWithFuncList)(id, SEL, id);
static void hook_setupTopFuncListViewWithFuncList(id self, SEL _cmd, id list) {
    if (kHideTopFunc) { SSLog(@"BLOCK setupTopFuncListViewWithFuncList:"); return; }
    orig_setupTopFuncListViewWithFuncList(self, _cmd, list);
}
static void (*orig_updateTopFuncListViewWithFuncList)(id, SEL, id);
static void hook_updateTopFuncListViewWithFuncList(id self, SEL _cmd, id list) {
    if (kHideTopFunc) { SSLog(@"BLOCK updateTopFuncListViewWithFuncList:"); return; }
    orig_updateTopFuncListViewWithFuncList(self, _cmd, list);
}
static BOOL (*orig_topFuncListViewIsShow)(id, SEL);
static BOOL hook_topFuncListViewIsShow(id self, SEL _cmd) {
    if (kHideTopFunc) return NO;
    return orig_topFuncListViewIsShow(self, _cmd);
}

// 视图侧：兜底 —— 无论谁调用都强制隐藏 / 清空数据
static void (*orig_topFuncList_setHidden)(id, SEL, BOOL);
static void hook_topFuncList_setHidden(id self, SEL _cmd, BOOL hidden) {
    orig_topFuncList_setHidden(self, _cmd, kHideTopFunc ? YES : hidden);
}
static void (*orig_topFuncList_setFuncList)(id, SEL, id);
static void hook_topFuncList_setFuncList(id self, SEL _cmd, id list) {
    orig_topFuncList_setFuncList(self, _cmd, kHideTopFunc ? @[] : list);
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
        SSLog(@"=== SoulSlim v1.3.0 loaded (pid=%d) ===", getpid());

        Class tabBar = SSClass(@"SOTabBar");
        SSHook(tabBar, @"_setupTabBarLottieItems", (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
        SSHook(tabBar, @"updateUI",           (IMP)&hook_updateUI,           (IMP *)&orig_updateUI);
        SSHook(tabBar, @"updateLottieTabBarItem", (IMP)&hook_updateLottieTabBarItem, (IMP *)&orig_updateLottieTabBarItem);
        SSHook(tabBar, @"layoutSubviews",     (IMP)&hook_tabBarLayoutSubviews, (IMP *)&orig_tabBarLayoutSubviews);
        SSHook(tabBar, @"setFirstItem_select:",   (IMP)&hook_setFirstItem_select,   (IMP *)&orig_setFirstItem_select);
        SSHook(tabBar, @"setFirstItem_unselect:", (IMP)&hook_setFirstItem_unselect, (IMP *)&orig_setFirstItem_unselect);
        SSHook(tabBar, @"setPublishItem:",        (IMP)&hook_setPublishItem,        (IMP *)&orig_setPublishItem);

        Class tabCtrl = SSClass(@"NewTabBarController");
        SSHook(tabCtrl, @"planetItemSingleTapped",      (IMP)&hook_planetItemSingleTapped,      (IMP *)&orig_planetItemSingleTapped);
        SSHook(tabCtrl, @"presentPublishPage",          (IMP)&hook_presentPublishPage,          (IMP *)&orig_presentPublishPage);
        SSHook(tabCtrl, @"tabBarPublishTabDidclicked:", (IMP)&hook_tabBarPublishTabDidclicked, (IMP *)&orig_tabBarPublishTabDidclicked);
        SSHook(tabCtrl, @"getPublishButtonView",        (IMP)&hook_getPublishButtonView,        (IMP *)&orig_getPublishButtonView);
        SSHook(tabCtrl, @"tabBarController:shouldSelectViewController:", (IMP)&hook_shouldSelectVC, (IMP *)&orig_shouldSelectVC);
        SSHook(tabCtrl, @"viewDidAppear:", (IMP)&hook_tabCtrlViewDidAppear, (IMP *)&orig_tabCtrlViewDidAppear);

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

        SSHook(SSClass(@"SOGCChatKeyBoardView"),     @"requestEmojiAssociateWithText:", (IMP)&hook_gcKb_request, (IMP *)&orig_gcKb_request);
        SSHook(SSClass(@"SOVoiceRoomKeyboardView"),  @"requestEmojiAssociateWithText:", (IMP)&hook_vrKb_request, (IMP *)&orig_vrKb_request);

        // ★ 未开键盘时那一排功能（SAKeyboardTopFuncListView）
        Class pcVC = SSClass(@"SOPrivateChatViewController");
        SSHook(pcVC, @"setupTopFuncListView",              (IMP)&hook_setupTopFuncListView,              (IMP *)&orig_setupTopFuncListView);
        SSHook(pcVC, @"setupTopFuncListViewWithFuncList:", (IMP)&hook_setupTopFuncListViewWithFuncList, (IMP *)&orig_setupTopFuncListViewWithFuncList);
        SSHook(pcVC, @"updateTopFuncListViewWithFuncList:",(IMP)&hook_updateTopFuncListViewWithFuncList,(IMP *)&orig_updateTopFuncListViewWithFuncList);
        SSHook(pcVC, @"topFuncListViewIsShow",             (IMP)&hook_topFuncListViewIsShow,             (IMP *)&orig_topFuncListViewIsShow);

        Class topFuncView = SSClass(@"SAKeyboardTopFuncListView");
        SSHook(topFuncView, @"setHidden:",   (IMP)&hook_topFuncList_setHidden,   (IMP *)&orig_topFuncList_setHidden);
        SSHook(topFuncView, @"setFuncList:", (IMP)&hook_topFuncList_setFuncList, (IMP *)&orig_topFuncList_setFuncList);
    }
}
