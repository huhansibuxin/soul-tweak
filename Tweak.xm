// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.2.0  (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  目标：
//   1) 底部栏「星球」      —— 隐藏视图 + 拦截系统 tab 选择 + 埋点回调
//   2) 底部栏「发布瞬间」  —— 隐藏视图 + 拦截 presentPublishPage / publish tab
//   3) 聊天输入栏 AI 灯泡  —— SOInputBar
//   4) 输入文字自动弹「联想表情」—— SOAssociateEmoji* playShow / 键盘 request
//   5) 未开键盘时那一排「快捷回复」气泡（下午好啊/礼物/桌球/烛光晚餐…）
//                         —— SOPCMomentQuickReplyView / SOGCMomentQuickReplyView
//   6) 底部重排：广场(1) / 聊天(中) / 自己(末) 平均分布
//
//  挂钩策略：只挂精确类名（运行时日志确认过 SOTabBar / NewTabBarController /
//  SOInputBar）。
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
static BOOL kHideQuickReply = YES;
static BOOL kRelayoutTabBar = YES;   // 广场/聊天/自己 平均分布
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

// 递归找 x 中心接近 c 的 SOLOTAnimationView（tab 图标）
static void SSFindIconNearX(UIView *root, CGFloat c, CGFloat tol, NSMutableArray *out) {
    for (UIView *v in root.subviews) {
        if ([NSStringFromClass([v class]) containsString:@"LOTAnimationView"]) {
            if (fabs(CGRectGetMidX(v.frame) - c) <= tol && v.hidden == NO) [out addObject:v];
        }
        SSFindIconNearX(v, c, tol, out);
    }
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

/// 隐藏星球 / 发布
static void SSApplyTabBarHiding(id bar) {
    if (!bar) return;
    if (kHidePlanet) {
        SSHideView(SSCall0(bar, @"firstItem_select"));
        SSHideView(SSCall0(bar, @"firstItem_unselect"));
        NSArray *sel = SSCall0(bar, @"selectItems");
        NSArray *unsel = SSCall0(bar, @"unselectItems");
        if ([sel isKindOfClass:[NSArray class]] && sel.count > 0) SSHideView(sel.firstObject);
        if ([unsel isKindOfClass:[NSArray class]] && unsel.count > 0) SSHideView(unsel.firstObject);
        // 星球文字（若有独立 label）
        NSMutableArray *lv = [NSMutableArray array];
        SSFindTextViews((UIView *)bar, @"星球", lv);
        for (id v in lv) SSHideView(v);
    }
    if (kHidePublish) {
        SSHideView(SSCall0(bar, @"publishItem"));
        SSHideView(SSCall0(bar, @"publishImgView"));
    }
}

/// 重排：广场(1) / 聊天(中) / 自己(末) 平均分布
/// 找不到 3 个文本标签就跳过（不乱动），并记录原因
static void SSRelayoutTabBar(id bar) {
    if (!kRelayoutTabBar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    CGFloat W = SSBarWidth(bar);

    NSArray *titles = @[@"广场", @"聊天", @"自己"];
    NSMutableArray *labels = [NSMutableArray array];
    for (NSString *t in titles) {
        NSMutableArray *one = [NSMutableArray array];
        SSFindTextViews(barV, t, one);
        [labels addObject:one];
    }
    NSArray *l0 = labels[0], *l1 = labels[1], *l2 = labels[2];
    if (l0.count == 0 || l1.count == 0 || l2.count == 0) {
        SSLog(@"relayout skipped: labels not found (广场=%lu 聊天=%lu 自己=%lu)",
              (unsigned long)l0.count, (unsigned long)l1.count, (unsigned long)l2.count);
        return;
    }

    CGFloat targetX[3] = { W * (1.0 / 6.0), W * 0.5, W * (5.0 / 6.0) };

    // 属性直取的三组图标视图（更精确）
    NSArray *iconGroups = @[
        @[SSCall0(bar, @"secondItem_select"), SSCall0(bar, @"secondItem_unselect")],   // 广场
        @[SSCall0(bar, @"fourthItem_select"), SSCall0(bar, @"fourthItem_unselect")],   // 聊天
        @[SSCall0(bar, @"userItem"),        SSCall0(bar, @"headPortraitView")],        // 自己
    ];

    NSArray *allLabels = @[l0, l1, l2];
    for (int i = 0; i < 3; i++) {
        NSArray *grp = allLabels[i];
        // 标签：全部同名 label 一起移动
        CGFloat oldX = ((UIView *)grp[0]).center.x;
        for (id lv in grp) {
            SSLog(@"relayout label %@ : x %.1f -> %.1f", titles[i], ((UIView *)lv).center.x, targetX[i]);
            SSMoveCenterX(lv, targetX[i]);
        }
        // 图标：优先用属性；否则用“离旧标签最近”的 Lottie
        NSMutableArray *icons = [NSMutableArray array];
        for (id iv in iconGroups[i]) if (iv) [icons addObject:iv];
        if (icons.count == 0) SSFindIconNearX(barV, oldX, 45.0, icons);
        for (id iv in icons) {
            SSLog(@"relayout icon  %@ : x %.1f -> %.1f", titles[i],
                  ((UIView *)iv).center.x, targetX[i]);
            SSMoveCenterX(iv, targetX[i]);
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
    for (NSString *p in @[@"firstItem_select",@"firstItem_unselect",@"secondItem_select",@"secondItem_unselect",
                           @"fourthItem_select",@"fourthItem_unselect",@"partyItem_select",@"partyItem_unselect",
                           @"userItem",@"headPortraitView",@"publishItem",@"planetMarkView",@"chatLottieBadgeView"]) {
        SSLog(@"  %@ = %@", p, SSDescOf(SSCall0(bar, p)));
    }
    SSLog(@"selectItems / unselectItems:");
    for (id it in (SSCall0(bar, @"selectItems") ?: @[]))   SSLog(@"   sel  %@", SSDescOf(it));
    for (id it in (SSCall0(bar, @"unselectItems") ?: @[])) SSLog(@"   unsel %@", SSDescOf(it));
    SSLog(@"======== steady dump end ========");
}

#pragma mark - SOTabBar hooks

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
}

static void (*orig_setFirstItem_select)(id, SEL, id);
static void hook_setFirstItem_select(id self, SEL _cmd, id v) { orig_setFirstItem_select(self, _cmd, v); if (kHidePlanet) SSHideView(v); }

static void (*orig_setFirstItem_unselect)(id, SEL, id);
static void hook_setFirstItem_unselect(id self, SEL _cmd, id v) { orig_setFirstItem_unselect(self, _cmd, v); if (kHidePlanet) SSHideView(v); }

static void (*orig_setPublishItem)(id, SEL, id);
static void hook_setPublishItem(id self, SEL _cmd, id v) { orig_setPublishItem(self, _cmd, v); if (kHidePublish) SSHideView(v); }

#pragma mark - NewTabBarController hooks（★功能性闸门）

static void (*orig_planetItemSingleTapped)(id, SEL);
static void hook_planetItemSingleTapped(id self, SEL _cmd) { if (kHidePlanet) { SSLog(@"BLOCK planetItemSingleTapped"); return; } orig_planetItemSingleTapped(self, _cmd); }

static void (*orig_presentPublishPage)(id, SEL);
static void hook_presentPublishPage(id self, SEL _cmd) { if (kHidePublish) { SSLog(@"BLOCK presentPublishPage"); return; } orig_presentPublishPage(self, _cmd); }

static void (*orig_tabBarPublishTabDidclicked)(id, SEL, id);
static void hook_tabBarPublishTabDidclicked(id self, SEL _cmd, id arg) { if (kHidePublish) { SSLog(@"BLOCK tabBarPublishTabDidclicked:"); return; } orig_tabBarPublishTabDidclicked(self, _cmd, arg); }

static id (*orig_getPublishButtonView)(id, SEL);
static id hook_getPublishButtonView(id self, SEL _cmd) { id v = orig_getPublishButtonView(self, _cmd); if (kHidePublish) SSHideView(v); return v; }

// ★ 系统 tab 选择闸门：星球 VC 不允许被选中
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

static void (*orig_didSelectVC)(id, SEL, id, id);
static void hook_didSelectVC(id self, SEL _cmd, id tabBarController, id viewController) {
    NSString *cls = viewController ? NSStringFromClass([viewController class]) : @"";
    if (kHidePlanet && [cls containsString:@"Planet"]) {
        SSLog(@"BLOCK didSelect -> %@", cls);
        return;
    }
    orig_didSelectVC(self, _cmd, tabBarController, viewController);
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

#pragma mark - 快捷回复气泡 hooks（★未开键盘时那一排功能）

static void (*orig_pcQuickReply_configure)(id, SEL, id, BOOL);
static void hook_pcQuickReply_configure(id self, SEL _cmd, id items, BOOL useNewUI) {
    if (kHideQuickReply) { SSLog(@"BLOCK SOPCMomentQuickReplyView.configureWithItems:useNewUI:"); orig_pcQuickReply_configure(self, _cmd, @[], useNewUI); return; }
    orig_pcQuickReply_configure(self, _cmd, items, useNewUI);
}
static void (*orig_gcQuickReply_configure)(id, SEL, id);
static void hook_gcQuickReply_configure(id self, SEL _cmd, id items) {
    if (kHideQuickReply) { SSLog(@"BLOCK SOGCMomentQuickReplyView.configureWithItems:"); orig_gcQuickReply_configure(self, _cmd, @[]); return; }
    orig_gcQuickReply_configure(self, _cmd, items);
}

#pragma mark - 装载

static Class SSClass(NSString *name) {
    Class c = objc_getClass(name.UTF8String);
    SSLog(@"class %@ -> %s", name, c ? "OK" : "NOT FOUND");
    return c;
}
static void SSHook(Class c, NSString *sel, IMP imp, IMP *orig) {
    if (!c) return;
    MSHookMessageEx(c, NSSelectorFromString(sel), imp, orig);
}

%ctor {
    @autoreleasepool {
        SSLog(@"=== SoulSlim v1.2.0 loaded (pid=%d) ===", getpid());

        Class tabBar = SSClass(@"SOTabBar");
        SSHook(tabBar, @"_setupTabBarLottieItems", (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
        SSHook(tabBar, @"updateUI",           (IMP)&hook_updateUI,           (IMP *)&orig_updateUI);
        SSHook(tabBar, @"updateLottieTabBarItem", (IMP)&hook_updateLottieTabBarItem, (IMP *)&orig_updateLottieTabBarItem);
        SSHook(tabBar, @"setFirstItem_select:",   (IMP)&hook_setFirstItem_select,   (IMP *)&orig_setFirstItem_select);
        SSHook(tabBar, @"setFirstItem_unselect:", (IMP)&hook_setFirstItem_unselect, (IMP *)&orig_setFirstItem_unselect);
        SSHook(tabBar, @"setPublishItem:",        (IMP)&hook_setPublishItem,        (IMP *)&orig_setPublishItem);

        Class tabCtrl = SSClass(@"NewTabBarController");
        SSHook(tabCtrl, @"planetItemSingleTapped",      (IMP)&hook_planetItemSingleTapped,      (IMP *)&orig_planetItemSingleTapped);
        SSHook(tabCtrl, @"presentPublishPage",          (IMP)&hook_presentPublishPage,          (IMP *)&orig_presentPublishPage);
        SSHook(tabCtrl, @"tabBarPublishTabDidclicked:", (IMP)&hook_tabBarPublishTabDidclicked, (IMP *)&orig_tabBarPublishTabDidclicked);
        SSHook(tabCtrl, @"getPublishButtonView",        (IMP)&hook_getPublishButtonView,        (IMP *)&orig_getPublishButtonView);
        SSHook(tabCtrl, @"tabBarController:shouldSelectViewController:", (IMP)&hook_shouldSelectVC, (IMP *)&orig_shouldSelectVC);
        SSHook(tabCtrl, @"tabBarController:didSelectViewController:",    (IMP)&hook_didSelectVC,    (IMP *)&orig_didSelectVC);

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

        // 快捷回复气泡
        SSHook(SSClass(@"SOPCMomentQuickReplyView"), @"configureWithItems:useNewUI:", (IMP)&hook_pcQuickReply_configure, (IMP *)&orig_pcQuickReply_configure);
        SSHook(SSClass(@"SOGCMomentQuickReplyView"), @"configureWithItems:",          (IMP)&hook_gcQuickReply_configure, (IMP *)&orig_gcQuickReply_configure);
    }
}
