// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//
//  目标（SOUL 6.34.0, bundle id com.soulapp.cn）：
//   1) 底部栏隐藏「星球」  —— SOTabBar.firstItem_select / firstItem_unselect
//   2) 底部栏隐藏「发布瞬间」—— SOTabBar.publishItem（中间凸起大按钮）
//   3) 聊天输入栏隐藏 AI 灯泡按钮 —— SOInputBar.AIGCChatTopicButton
//
//  静态依据（主二进制 Soul_New, chained-fixups dump）：
//   - SOTabBar._setupTabBarLottieItems:
//        SOAppThemeConfig.firstItemConfig.selectLottieName
//        -> _createLottieTabBarItemWithDisappear:widthScale:lottieName:
//        -> setFirstItem_select:
//     装配顺序 first / party / second(+upload) / fourth / user，中间为 publishItem
//   - SOTabBar._setupTabBarPublishItem:
//        publishItem -> addSubview: -> _updateReleaseItemWithItemUrl:startAnimation:
//   - SOInputBar.setShowAIGCChatTopicBtn:(BOOL)b:
//        ivar = b; [AIGCChatTopicButton setHidden:!b]; [self soUpdateConstraints]
//   - SOInputBar.aigcChatTopicAction:
//        [delegate inputBarAIGCChatTopicClicked:self]
// ============================================================================

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <substrate.h>
#include <unistd.h>

#pragma mark - 开关

static BOOL kHidePlanet  = YES;   // 隐藏「星球」
static BOOL kHidePublish = YES;   // 隐藏「发布瞬间」
static BOOL kHideAIGCBtn = YES;   // 隐藏聊天输入栏 AI 灯泡
static BOOL kVerboseLog  = YES;

#pragma mark - 日志（写 App 沙盒 Documents，TrollFools 注入场景全局路径不可写）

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

static Class SSFindClass(NSArray<NSString *> *names) {
    for (NSString *n in names) {
        Class c = objc_getClass(n.UTF8String);
        if (c) return c;
    }
    return Nil;
}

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

/// 统一隐藏底部两个按钮（幂等，可在任意时机重复调用）
static void SSApplyTabBarHiding(id tabBar) {
    if (!tabBar) return;
    if (kHidePlanet) {
        SSHideView(SSCall0(tabBar, @"firstItem_select"));
        SSHideView(SSCall0(tabBar, @"firstItem_unselect"));
    }
    if (kHidePublish) {
        SSHideView(SSCall0(tabBar, @"publishItem"));
    }
}

#pragma mark - SOTabBar hooks

static void (*orig_setupTabBarLottieItems)(id, SEL);
static void hook_setupTabBarLottieItems(id self, SEL _cmd) {
    orig_setupTabBarLottieItems(self, _cmd);
    SSApplyTabBarHiding(self);
    SSLog(@"tabbar lottie items setup -> hide applied");
}

static void (*orig_updateTabBarLottieItems)(id, SEL);
static void hook_updateTabBarLottieItems(id self, SEL _cmd) {
    orig_updateTabBarLottieItems(self, _cmd);
    SSApplyTabBarHiding(self);
}

static void (*orig_setupTabBarPublishItem)(id, SEL);
static void hook_setupTabBarPublishItem(id self, SEL _cmd) {
    orig_setupTabBarPublishItem(self, _cmd);
    SSApplyTabBarHiding(self);
    SSLog(@"tabbar publish item setup -> hide applied");
}

static void (*orig_updateTabBarPublishItem)(id, SEL);
static void hook_updateTabBarPublishItem(id self, SEL _cmd) {
    orig_updateTabBarPublishItem(self, _cmd);
    SSApplyTabBarHiding(self);
}

static void (*orig_tryUpdateReleaseItemShow)(id, SEL);
static void hook_tryUpdateReleaseItemShow(id self, SEL _cmd) {
    orig_tryUpdateReleaseItemShow(self, _cmd);
    SSApplyTabBarHiding(self);
}

static void (*orig_updateUI)(id, SEL);
static void hook_updateUI(id self, SEL _cmd) {
    orig_updateUI(self, _cmd);
    SSApplyTabBarHiding(self);
}

static void (*orig_updateTabbarItemsTitleColor)(id, SEL);
static void hook_updateTabbarItemsTitleColor(id self, SEL _cmd) {
    orig_updateTabbarItemsTitleColor(self, _cmd);
    SSApplyTabBarHiding(self);
}

static void (*orig_playAnimationAppearIndex)(id, SEL, long, long);
static void hook_playAnimationAppearIndex(id self, SEL _cmd, long appear, long disappear) {
    orig_playAnimationAppearIndex(self, _cmd, appear, disappear);
    SSApplyTabBarHiding(self);
}

// 兜底：布局后保证隐藏（开销极小）
static void (*orig_tabBarLayoutSubviews)(id, SEL);
static void hook_tabBarLayoutSubviews(id self, SEL _cmd) {
    orig_tabBarLayoutSubviews(self, _cmd);
    SSApplyTabBarHiding(self);
}

// setter 级拦截：即便 App 主动把视图设回来也压住
static void (*orig_setFirstItem_select)(id, SEL, id);
static void hook_setFirstItem_select(id self, SEL _cmd, id v) {
    orig_setFirstItem_select(self, _cmd, v);
    if (kHidePlanet) SSHideView(v);
}

static void (*orig_setFirstItem_unselect)(id, SEL, id);
static void hook_setFirstItem_unselect(id self, SEL _cmd, id v) {
    orig_setFirstItem_unselect(self, _cmd, v);
    if (kHidePlanet) SSHideView(v);
}

static void (*orig_setPublishItem)(id, SEL, id);
static void hook_setPublishItem(id self, SEL _cmd, id v) {
    orig_setPublishItem(self, _cmd, v);
    if (kHidePublish) SSHideView(v);
}

#pragma mark - NewTabBarController hooks（发布入口兜底）

static id (*orig_getPublishButtonView)(id, SEL);
static id hook_getPublishButtonView(id self, SEL _cmd) {
    id v = orig_getPublishButtonView(self, _cmd);
    if (kHidePublish) SSHideView(v);
    return v;
}

#pragma mark - SOInputBar hooks（AI 灯泡按钮）

static void (*orig_setShowAIGCChatTopicBtn)(id, SEL, BOOL);
static void hook_setShowAIGCChatTopicBtn(id self, SEL _cmd, BOOL show) {
    BOOL finalShow = kHideAIGCBtn ? NO : show;
    orig_setShowAIGCChatTopicBtn(self, _cmd, finalShow);
    if (kHideAIGCBtn) {
        SSHideView(SSCall0(self, @"AIGCChatTopicButton"));
    }
}

static BOOL (*orig_showAIGCChatTopicBtn)(id, SEL);
static BOOL hook_showAIGCChatTopicBtn(id self, SEL _cmd) {
    if (kHideAIGCBtn) return NO;
    return orig_showAIGCChatTopicBtn(self, _cmd);
}

static void (*orig_aigcChatTopicAction)(id, SEL);
static void hook_aigcChatTopicAction(id self, SEL _cmd) {
    if (kHideAIGCBtn) {
        SSLog(@"blocked aigcChatTopicAction (AI button)");
        return;
    }
    orig_aigcChatTopicAction(self, _cmd);
}

#pragma mark - 装载

%ctor {
    @autoreleasepool {
        SSLog(@"=== SoulSlim loaded (pid=%d) ===", getpid());

        // ---------- SOTabBar ----------
        Class tabBar = SSFindClass(@[@"SOTabBar", @"SOUL.SOTabBar", @"Soul_New.SOTabBar"]);
        if (tabBar) {
            SSLog(@"SOTabBar resolved: %@", NSStringFromClass(tabBar));
            MSHookMessageEx(tabBar, NSSelectorFromString(@"_setupTabBarLottieItems"),
                            (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"_updateTabBarLottieItems"),
                            (IMP)&hook_updateTabBarLottieItems, (IMP *)&orig_updateTabBarLottieItems);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"_setupTabBarPublishItem"),
                            (IMP)&hook_setupTabBarPublishItem, (IMP *)&orig_setupTabBarPublishItem);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"_updateTabBarPublishItem"),
                            (IMP)&hook_updateTabBarPublishItem, (IMP *)&orig_updateTabBarPublishItem);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"_tryUpdateReleaseItemShow"),
                            (IMP)&hook_tryUpdateReleaseItemShow, (IMP *)&orig_tryUpdateReleaseItemShow);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"updateUI"),
                            (IMP)&hook_updateUI, (IMP *)&orig_updateUI);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"_updateTabbarItemsTitleColor"),
                            (IMP)&hook_updateTabbarItemsTitleColor, (IMP *)&orig_updateTabbarItemsTitleColor);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"playAnimationAppearIndex:disappearIndex:"),
                            (IMP)&hook_playAnimationAppearIndex, (IMP *)&orig_playAnimationAppearIndex);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"layoutSubviews"),
                            (IMP)&hook_tabBarLayoutSubviews, (IMP *)&orig_tabBarLayoutSubviews);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"setFirstItem_select:"),
                            (IMP)&hook_setFirstItem_select, (IMP *)&orig_setFirstItem_select);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"setFirstItem_unselect:"),
                            (IMP)&hook_setFirstItem_unselect, (IMP *)&orig_setFirstItem_unselect);
            MSHookMessageEx(tabBar, NSSelectorFromString(@"setPublishItem:"),
                            (IMP)&hook_setPublishItem, (IMP *)&orig_setPublishItem);
        } else {
            SSLog(@"ERROR: SOTabBar NOT FOUND");
        }

        // ---------- NewTabBarController ----------
        Class tabCtrl = SSFindClass(@[@"NewTabBarController", @"SOUL.NewTabBarController", @"Soul_New.NewTabBarController"]);
        if (tabCtrl) {
            SSLog(@"NewTabBarController resolved: %@", NSStringFromClass(tabCtrl));
            MSHookMessageEx(tabCtrl, NSSelectorFromString(@"getPublishButtonView"),
                            (IMP)&hook_getPublishButtonView, (IMP *)&orig_getPublishButtonView);
        } else {
            SSLog(@"WARN: NewTabBarController NOT FOUND");
        }

        // ---------- SOInputBar ----------
        Class inputBar = SSFindClass(@[@"SOInputBar", @"SOUL.SOInputBar", @"Soul_New.SOInputBar"]);
        if (inputBar) {
            SSLog(@"SOInputBar resolved: %@", NSStringFromClass(inputBar));
            MSHookMessageEx(inputBar, NSSelectorFromString(@"setShowAIGCChatTopicBtn:"),
                            (IMP)&hook_setShowAIGCChatTopicBtn, (IMP *)&orig_setShowAIGCChatTopicBtn);
            MSHookMessageEx(inputBar, NSSelectorFromString(@"showAIGCChatTopicBtn"),
                            (IMP)&hook_showAIGCChatTopicBtn, (IMP *)&orig_showAIGCChatTopicBtn);
            MSHookMessageEx(inputBar, NSSelectorFromString(@"aigcChatTopicAction"),
                            (IMP)&hook_aigcChatTopicAction, (IMP *)&orig_aigcChatTopicAction);
        } else {
            SSLog(@"ERROR: SOInputBar NOT FOUND");
        }
    }
}
