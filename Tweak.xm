// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.4.1  (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  功能：
//   1) 底部栏「星球」      —— 隐藏真正的 UITabBarButton(星球)
//   2) 底部栏「发布瞬间」  —— 隐藏中心位的 UITabBarButton
//   3) 聊天输入栏 AI 灯泡  —— SOInputBar
//   4) 输入文字自动弹「联想表情」—— SOAssociateEmoji* playShow
//   5) 未开键盘时那一排功能（下午好啊/礼物/桌球/烛光晚餐/送他惊喜…）
//                        —— SAKeyboardTopFuncListView（键盘上方功能条，只喂空数据）
//   6) 底部重排：广场(1/6) / 聊天(1/2) / 自己(5/6) 平均分布
//   7) 默认进入「聊天」页（原来默认是「广场」）
//
//  v1.4.1 修正（依据 v1.3.0 / v1.4.0 两版运行日志的差异比对）：
//   * 【真·根因】"聊天消息被干掉"= `SAKeyboardTopFuncListView.setFuncList:` 喂空数组。
//     v1.2.0 没有这个 hook ⇒ 没症状；v1.3.0(VC侧block + setFuncList + setHidden) 与
//     v1.4.0(仅 setFuncList) 都有 ⇒ 两版唯一共有的聊天相关 hook 就是它。
//     App 在 changeDisplayUIFrameWhenTopFuncListViewChange:tableFrame: 里用
//     [keyboardTopFuncListView viewHeight] -> setCosTableViewHeightChange:
//     -> updateDisplayUIFrame:/scrollToBottomWithAnimated: 计算并调整**聊天消息表格**；
//     数据被喂空后这条链算错，消息被顶出可视区。
//   * 现在**完全不动数据**：改为 hook `viewHeight` 返回 0 + 布局后自身高度压 0。
//     那排功能高度归零（不占位），聊天表格按"无功能条"正常布局。
//
//  v1.4.0 修正：
//   * 撤销 SOPrivateChatViewController 侧 topFunc 拦截（那步是误判，真凶见上）。
//   * 删除全部"从未命中"的冗余 hook：
//       NewTabBarController: planetItemSingleTapped / presentPublishPage /
//         tabBarPublishTabDidclicked: / getPublishButtonView / tabBarController:shouldSelectViewController:
//       SOTabBar: updateUI / updateLottieTabBarItem / setFirstItem_select:(unselect:) / setPublishItem:
//       （星球/发布靠 layoutSubviews 直接隐藏 UITabBarButton 已足够）
//   * 删除视图树 dump 相关辅助代码。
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

// 取一个 UITabBarButton 的文案（其内部 UITabBarButtonLabel）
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

/// 隐藏星球 / 发布（作用在真正的 UITabBarButton 上，这是唯一可点/可见目标）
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
        // 发布位 = 无文案 且 位于 bar 中心附近（凸起大按钮）
        if (kHidePublish && (lab == nil || lab.length == 0) &&
            fabs(sv.center.x - barCenterX) < 60.0) {
            if (!sv.hidden) SSLog(@"hide publish/center button");
            SSHideView(sv);
            continue;
        }
    }

    // 叠加在按钮上的 Lottie 装饰图标也一并隐藏（属性直取）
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

    // 1) 移动系统按钮本体（bar 坐标系）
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

    // 2) 移动叠加的 Lottie 图标（属性直取）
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

#pragma mark - SOTabBar hooks（底部栏唯一入口）

static BOOL gInTabBarLayout = NO;

// 初次创建 Lottie items 后立刻应用一次
static void (*orig_setupTabBarLottieItems)(id, SEL);
static void hook_setupTabBarLottieItems(id self, SEL _cmd) {
    orig_setupTabBarLottieItems(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}

// ★ 布局后重压：系统每次重排后，我们再修正一次（否则隐藏/位置会被系统拉回）
static void (*orig_tabBarLayoutSubviews)(id, SEL);
static void hook_tabBarLayoutSubviews(id self, SEL _cmd) {
    orig_tabBarLayoutSubviews(self, _cmd);
    if (gInTabBarLayout) return;
    gInTabBarLayout = YES;
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
    gInTabBarLayout = NO;
}

#pragma mark - NewTabBarController hooks

// 默认进入「聊天」：首次出现后强制切到聊天 tab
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

#pragma mark - 快捷功能条 hooks（★ 未开键盘时那一排功能：零逻辑侵入 + 高度归零）

// 递归隐藏功能条里的 cell（兜底）
static void SSHideTopFuncCells(UIView *v) {
    for (UIView *sv in v.subviews) {
        if ([NSStringFromClass([sv class]) containsString:@"TopFuncListCell"]) {
            sv.hidden = YES;
            sv.alpha  = 0.0;
        }
        SSHideTopFuncCells(sv);
    }
}

// ★ 高度归零：App 在 changeDisplayUIFrameWhenTopFuncListViewChange:tableFrame: 里
//   用 [keyboardTopFuncListView viewHeight] 去算**聊天消息表格**的高度，
//   返回 0 ⇒ 那排不占位，且聊天表格按"无功能条"正常布局（v1.4.0 喂空数据就是这个环节出的错）。
static CGFloat (*orig_topFunc_viewHeight)(id, SEL);
static CGFloat hook_topFunc_viewHeight(id self, SEL _cmd) {
    if (kHideTopFunc) {
        static BOOL once = NO;
        if (!once) { once = YES; SSLog(@"topFunc viewHeight -> 0 (高度归零)"); }
        return 0.0;
    }
    return orig_topFunc_viewHeight(self, _cmd);
}

// 布局后：隐藏 cell + 自身高度压 0（防 AutoLayout 约束把高度顶回来）
static void (*orig_topFuncList_layoutSubviews)(id, SEL);
static void hook_topFuncList_layoutSubviews(id self, SEL _cmd) {
    orig_topFuncList_layoutSubviews(self, _cmd);
    if (!kHideTopFunc) return;
    SSHideTopFuncCells((UIView *)self);
    UIView *v = (UIView *)self;
    CGRect f = v.frame;
    if (f.size.height > 0.5) { f.size.height = 0.0; v.frame = f; }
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
        SSLog(@"=== SoulSlim v1.4.1 loaded (pid=%d) ===", getpid());

        // ---- 底部栏（唯一入口：layoutSubviews 每次布局后重压）----
        Class tabBar = SSClass(@"SOTabBar");
        SSHook(tabBar, @"_setupTabBarLottieItems", (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
        SSHook(tabBar, @"layoutSubviews",          (IMP)&hook_tabBarLayoutSubviews,     (IMP *)&orig_tabBarLayoutSubviews);

        // ---- 默认进入聊天 ----
        SSHook(SSClass(@"NewTabBarController"), @"viewDidAppear:",
               (IMP)&hook_tabCtrlViewDidAppear, (IMP *)&orig_tabCtrlViewDidAppear);

        // ---- AI 灯泡 ----
        Class inputBar = SSClass(@"SOInputBar");
        SSHook(inputBar, @"setShowAIGCChatTopicBtn:", (IMP)&hook_setShowAIGCChatTopicBtn, (IMP *)&orig_setShowAIGCChatTopicBtn);
        SSHook(inputBar, @"showAIGCChatTopicBtn",     (IMP)&hook_showAIGCChatTopicBtn,     (IMP *)&orig_showAIGCChatTopicBtn);
        SSHook(inputBar, @"aigcChatTopicAction",      (IMP)&hook_aigcChatTopicAction,      (IMP *)&orig_aigcChatTopicAction);

        // ---- 联想表情 ----
        Class assocShow = SSClass(@"SOAssociateEmojiShowView");
        SSHook(assocShow, @"playShow", (IMP)&hook_assocShow_playShow, (IMP *)&orig_assocShow_playShow);
        SSHook(assocShow, @"updateShowViewWithEmojiModels:EmojiKey:",           (IMP)&hook_assocShow_updateEmoji, (IMP *)&orig_assocShow_updateEmoji);
        SSHook(assocShow, @"updateShowViewWithExpressionModels:expressionKey:", (IMP)&hook_assocShow_updateExpr,  (IMP *)&orig_assocShow_updateExpr);

        Class assocNewShow = SSClass(@"SOAssociateEmojiNewShowView");
        SSHook(assocNewShow, @"playShow", (IMP)&hook_assocNewShow_playShow, (IMP *)&orig_assocNewShow_playShow);
        SSHook(assocNewShow, @"updateShowViewWithExpressionModels:expressionKey:", (IMP)&hook_assocNewShow_updateExpr, (IMP *)&orig_assocNewShow_updateExpr);

        SSHook(SSClass(@"SOGCChatKeyBoardView"),    @"requestEmojiAssociateWithText:", (IMP)&hook_gcKb_request, (IMP *)&orig_gcKb_request);
        SSHook(SSClass(@"SOVoiceRoomKeyboardView"), @"requestEmojiAssociateWithText:", (IMP)&hook_vrKb_request, (IMP *)&orig_vrKb_request);

        // ---- 未开键盘时那一排功能（零逻辑侵入 + 高度归零）----
        Class topFuncView = SSClass(@"SAKeyboardTopFuncListView");
        SSHook(topFuncView, @"viewHeight",     (IMP)&hook_topFunc_viewHeight,         (IMP *)&orig_topFunc_viewHeight);
        SSHook(topFuncView, @"layoutSubviews", (IMP)&hook_topFuncList_layoutSubviews, (IMP *)&orig_topFuncList_layoutSubviews);
    }
}
