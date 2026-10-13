// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.1.0  (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  目标：
//   1) 底部栏「星球」      —— 隐藏视图 + 拦截点击回调
//   2) 底部栏「发布瞬间」  —— 隐藏视图 + 拦截 presentPublishPage / publish tab
//   3) 聊天输入栏 AI 灯泡  —— SOInputBar（已生效）
//   4) 聊天输入文字自动弹「联想表情」—— 拦截 SOAssociateEmoji* playShow
//
//  挂钩策略：**只挂精确类名**（运行时日志已确认：SOTabBar / NewTabBarController /
//  SOInputBar），不再做多候选枚举。
//
//  静态依据（Soul_New, chained-fixups dump / 反汇编）：
//   SOTabBar._setupTabBarLottieItems: 装配顺序 first(星球)/party/second(广场)/fourth(聊天)，
//        publishItem 为中间发布项；firstItem_select / firstItem_unselect = 星球容器
//   SOTabBar._setupTabBarBgForPlanetAB2: PlanetAB2 另一条渲染路径（同样 setFirstItem_*）
//   SOTabBar.addTouchActionType: 遍历 subviews 匹配容器类 + 文本，把点击派发给
//        NewTabBarController 的 xxxItemSingleTapped
//   NewTabBarController: planetItemSingleTapped / presentPublishPage /
//        tabBarPublishTabDidclicked: / getPublishButtonView
//   SOAssociateEmojiShowView(私聊, 宿主 SOPrivateChatViewController.emojishowView)
//        -playShow / -updateShowViewWithEmojiModels:EmojiKey:
//        / -updateShowViewWithExpressionModels:expressionKey:
//   SOAssociateEmojiNewShowView(群聊, 宿主 SOGCChatKeyBoardView.emojiAssociateView)
//   SOGCChatKeyBoardView / SOVoiceRoomKeyboardView -requestEmojiAssociateWithText:
// ============================================================================

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <substrate.h>
#include <unistd.h>

#pragma mark - 开关

static BOOL kHidePlanet   = YES;   // 星球
static BOOL kHidePublish  = YES;   // 发布瞬间
static BOOL kHideAIGCBtn  = YES;   // AI 灯泡
static BOOL kHideEmojiAssoc = YES; // 输入文字自动弹联想表情
static BOOL kVerboseLog   = YES;
static BOOL kDumpTabBar   = YES;   // 一次性 dump 底部栏视图树（定位星球真实视图）

#pragma mark - 日志（写 App 沙盒 Documents）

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
    if (![v isKindOfClass:[UIView class]]) return [NSString stringWithFormat:@"<%@ %p>", NSStringFromClass([v class]), v];
    UIView *view = (UIView *)v;
    NSString *text = nil;
    id t = SSCall0(view, @"text");
    if ([t isKindOfClass:[NSString class]]) text = t;
    return [NSString stringWithFormat:@"<%@ %p f=%@ hidden=%d alpha=%.1f%@>",
            NSStringFromClass([view class]), view,
            NSStringFromCGRect(view.frame), view.hidden, view.alpha,
            text ? [NSString stringWithFormat:@" text=%@", text] : @""];
}

static void SSDumpTree(UIView *v, int depth) {
    if (!v || depth > 4) return;
    NSMutableString *pad = [NSMutableString string];
    for (int i = 0; i < depth; i++) [pad appendString:@"  "];
    SSLog(@"%@%@", pad, SSDescOf(v));
    for (UIView *s in v.subviews) SSDumpTree(s, depth + 1);
}

// 一次性 dump：钉死「星球」在屏幕上到底是哪一个视图
static void SSDumpTabBarOnce(id tabBar) {
    static BOOL done = NO;
    if (done || !kDumpTabBar) return;
    if (![tabBar isKindOfClass:[UIView class]]) return;
    done = YES;
    SSLog(@"======== SOTabBar tree dump ======== tabBar=%@", NSStringFromClass([tabBar class]));
    SSDumpTree((UIView *)tabBar, 0);
    NSArray *sel = SSCall0(tabBar, @"selectItems");
    NSArray *unsel = SSCall0(tabBar, @"unselectItems");
    SSLog(@"selectItems(%lu):", (unsigned long)sel.count);
    for (id it in sel) SSLog(@"   %@", SSDescOf(it));
    SSLog(@"unselectItems(%lu):", (unsigned long)unsel.count);
    for (id it in unsel) SSLog(@"   %@", SSDescOf(it));
    SSLog(@"firstItem_select=%@", SSDescOf(SSCall0(tabBar, @"firstItem_select")));
    SSLog(@"firstItem_unselect=%@", SSDescOf(SSCall0(tabBar, @"firstItem_unselect")));
    SSLog(@"publishItem=%@", SSDescOf(SSCall0(tabBar, @"publishItem")));
    SSLog(@"tarbbarBGViewForPlanet2=%@", SSDescOf(SSCall0(tabBar, @"tarbbarBGViewForPlanet2")));
    SSLog(@"======== dump end ========");
}

/// 统一隐藏底部两个按钮（幂等）
static void SSApplyTabBarHiding(id tabBar) {
    if (!tabBar) return;
    if (kHidePlanet) {
        SSHideView(SSCall0(tabBar, @"firstItem_select"));
        SSHideView(SSCall0(tabBar, @"firstItem_unselect"));
        // 数组里第 0 个即星球，双保险
        NSArray *sel = SSCall0(tabBar, @"selectItems");
        NSArray *unsel = SSCall0(tabBar, @"unselectItems");
        if ([sel isKindOfClass:[NSArray class]] && sel.count > 0) SSHideView(sel.firstObject);
        if ([unsel isKindOfClass:[NSArray class]] && unsel.count > 0) SSHideView(unsel.firstObject);
    }
    if (kHidePublish) {
        SSHideView(SSCall0(tabBar, @"publishItem"));
        SSHideView(SSCall0(tabBar, @"publishImgView"));
    }
}

#pragma mark - SOTabBar hooks（仅隐藏视图 / 兜底重压）

static void (*orig_setupTabBarLottieItems)(id, SEL);
static void hook_setupTabBarLottieItems(id self, SEL _cmd) {
    orig_setupTabBarLottieItems(self, _cmd);
    SSApplyTabBarHiding(self);
    SSDumpTabBarOnce(self);
    SSLog(@"tabbar lottie items setup -> hide applied");
}

static void (*orig_setupTabBarPublishItem)(id, SEL);
static void hook_setupTabBarPublishItem(id self, SEL _cmd) {
    orig_setupTabBarPublishItem(self, _cmd);
    SSApplyTabBarHiding(self);
    SSLog(@"tabbar publish item setup -> hide applied");
}

static void (*orig_updateTabBarLottieItems)(id, SEL);
static void hook_updateTabBarLottieItems(id self, SEL _cmd) {
    orig_updateTabBarLottieItems(self, _cmd);
    SSApplyTabBarHiding(self);
}

static void (*orig_updateLottieTabBarItem)(id, SEL);
static void hook_updateLottieTabBarItem(id self, SEL _cmd) {
    orig_updateLottieTabBarItem(self, _cmd);
    SSApplyTabBarHiding(self);
}

static void (*orig_updateUI)(id, SEL);
static void hook_updateUI(id self, SEL _cmd) {
    orig_updateUI(self, _cmd);
    SSApplyTabBarHiding(self);
}

static void (*orig_tabBarLayoutSubviews)(id, SEL);
static void hook_tabBarLayoutSubviews(id self, SEL _cmd) {
    orig_tabBarLayoutSubviews(self, _cmd);
    SSApplyTabBarHiding(self);
}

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

#pragma mark - NewTabBarController hooks（★功能性闸门：让点击失效）

static void (*orig_planetItemSingleTapped)(id, SEL);
static void hook_planetItemSingleTapped(id self, SEL _cmd) {
    if (kHidePlanet) { SSLog(@"BLOCK planetItemSingleTapped"); return; }
    orig_planetItemSingleTapped(self, _cmd);
}

static void (*orig_presentPublishPage)(id, SEL);
static void hook_presentPublishPage(id self, SEL _cmd) {
    if (kHidePublish) { SSLog(@"BLOCK presentPublishPage"); return; }
    orig_presentPublishPage(self, _cmd);
}

static void (*orig_tabBarPublishTabDidclicked)(id, SEL, id);
static void hook_tabBarPublishTabDidclicked(id self, SEL _cmd, id arg) {
    if (kHidePublish) { SSLog(@"BLOCK tabBarPublishTabDidclicked:"); return; }
    orig_tabBarPublishTabDidclicked(self, _cmd, arg);
}

static id (*orig_getPublishButtonView)(id, SEL);
static id hook_getPublishButtonView(id self, SEL _cmd) {
    id v = orig_getPublishButtonView(self, _cmd);
    if (kHidePublish) SSHideView(v);
    return v;
}

#pragma mark - SOInputBar hooks（AI 灯泡，已生效，保留）

static void (*orig_setShowAIGCChatTopicBtn)(id, SEL, BOOL);
static void hook_setShowAIGCChatTopicBtn(id self, SEL _cmd, BOOL show) {
    orig_setShowAIGCChatTopicBtn(self, _cmd, kHideAIGCBtn ? NO : show);
    if (kHideAIGCBtn) SSHideView(SSCall0(self, @"AIGCChatTopicButton"));
}

static BOOL (*orig_showAIGCChatTopicBtn)(id, SEL);
static BOOL hook_showAIGCChatTopicBtn(id self, SEL _cmd) {
    if (kHideAIGCBtn) return NO;
    return orig_showAIGCChatTopicBtn(self, _cmd);
}

static void (*orig_aigcChatTopicAction)(id, SEL);
static void hook_aigcChatTopicAction(id self, SEL _cmd) {
    if (kHideAIGCBtn) { SSLog(@"BLOCK aigcChatTopicAction"); return; }
    orig_aigcChatTopicAction(self, _cmd);
}

#pragma mark - 联想表情 hooks（输入文字自动弹）

// 展示层总闸：playShow 直接不播
static void (*orig_assocShow_playShow)(id, SEL);
static void hook_assocShow_playShow(id self, SEL _cmd) {
    if (kHideEmojiAssoc) { SSLog(@"BLOCK SOAssociateEmojiShowView.playShow"); return; }
    orig_assocShow_playShow(self, _cmd);
}

static void (*orig_assocNewShow_playShow)(id, SEL);
static void hook_assocNewShow_playShow(id self, SEL _cmd) {
    if (kHideEmojiAssoc) { SSLog(@"BLOCK SOAssociateEmojiNewShowView.playShow"); return; }
    orig_assocNewShow_playShow(self, _cmd);
}

// 数据灌入层：即便上游拿到模型也不上屏
static void (*orig_assocShow_updateEmoji)(id, SEL, id, id);
static void hook_assocShow_updateEmoji(id self, SEL _cmd, id models, id key) {
    if (kHideEmojiAssoc) return;
    orig_assocShow_updateEmoji(self, _cmd, models, key);
}

static void (*orig_assocShow_updateExpr)(id, SEL, id, id);
static void hook_assocShow_updateExpr(id self, SEL _cmd, id models, id key) {
    if (kHideEmojiAssoc) return;
    orig_assocShow_updateExpr(self, _cmd, models, key);
}

static void (*orig_assocNewShow_updateExpr)(id, SEL, id, id);
static void hook_assocNewShow_updateExpr(id self, SEL _cmd, id models, id key) {
    if (kHideEmojiAssoc) return;
    orig_assocNewShow_updateExpr(self, _cmd, models, key);
}

// 请求层：键盘根本不发联想请求
static void (*orig_gcKb_request)(id, SEL, id);
static void hook_gcKb_request(id self, SEL _cmd, id text) {
    if (kHideEmojiAssoc) { SSLog(@"BLOCK SOGCChatKeyBoardView.requestEmojiAssociateWithText:"); return; }
    orig_gcKb_request(self, _cmd, text);
}

static void (*orig_vrKb_request)(id, SEL, id);
static void hook_vrKb_request(id self, SEL _cmd, id text) {
    if (kHideEmojiAssoc) { SSLog(@"BLOCK SOVoiceRoomKeyboardView.requestEmojiAssociateWithText:"); return; }
    orig_vrKb_request(self, _cmd, text);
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
        SSLog(@"=== SoulSlim v1.1.0 loaded (pid=%d) ===", getpid());

        // ---------- SOTabBar（视图隐藏 / 兜底） ----------
        Class tabBar = SSClass(@"SOTabBar");
        SSHook(tabBar, @"_setupTabBarLottieItems", (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
        SSHook(tabBar, @"_setupTabBarPublishItem", (IMP)&hook_setupTabBarPublishItem, (IMP *)&orig_setupTabBarPublishItem);
        SSHook(tabBar, @"_updateTabBarLottieItems", (IMP)&hook_updateTabBarLottieItems, (IMP *)&orig_updateTabBarLottieItems);
        SSHook(tabBar, @"updateLottieTabBarItem",   (IMP)&hook_updateLottieTabBarItem,   (IMP *)&orig_updateLottieTabBarItem);
        SSHook(tabBar, @"updateUI",                 (IMP)&hook_updateUI,                 (IMP *)&orig_updateUI);
        SSHook(tabBar, @"layoutSubviews",           (IMP)&hook_tabBarLayoutSubviews,     (IMP *)&orig_tabBarLayoutSubviews);
        SSHook(tabBar, @"setFirstItem_select:",     (IMP)&hook_setFirstItem_select,      (IMP *)&orig_setFirstItem_select);
        SSHook(tabBar, @"setFirstItem_unselect:",   (IMP)&hook_setFirstItem_unselect,    (IMP *)&orig_setFirstItem_unselect);
        SSHook(tabBar, @"setPublishItem:",          (IMP)&hook_setPublishItem,           (IMP *)&orig_setPublishItem);

        // ---------- NewTabBarController（★功能闸门） ----------
        Class tabCtrl = SSClass(@"NewTabBarController");
        SSHook(tabCtrl, @"planetItemSingleTapped",     (IMP)&hook_planetItemSingleTapped,     (IMP *)&orig_planetItemSingleTapped);
        SSHook(tabCtrl, @"presentPublishPage",         (IMP)&hook_presentPublishPage,         (IMP *)&orig_presentPublishPage);
        SSHook(tabCtrl, @"tabBarPublishTabDidclicked:",(IMP)&hook_tabBarPublishTabDidclicked, (IMP *)&orig_tabBarPublishTabDidclicked);
        SSHook(tabCtrl, @"getPublishButtonView",       (IMP)&hook_getPublishButtonView,       (IMP *)&orig_getPublishButtonView);

        // ---------- SOInputBar（AI 灯泡） ----------
        Class inputBar = SSClass(@"SOInputBar");
        SSHook(inputBar, @"setShowAIGCChatTopicBtn:", (IMP)&hook_setShowAIGCChatTopicBtn, (IMP *)&orig_setShowAIGCChatTopicBtn);
        SSHook(inputBar, @"showAIGCChatTopicBtn",     (IMP)&hook_showAIGCChatTopicBtn,     (IMP *)&orig_showAIGCChatTopicBtn);
        SSHook(inputBar, @"aigcChatTopicAction",      (IMP)&hook_aigcChatTopicAction,      (IMP *)&orig_aigcChatTopicAction);

        // ---------- 联想表情 ----------
        Class assocShow = SSClass(@"SOAssociateEmojiShowView");
        SSHook(assocShow, @"playShow", (IMP)&hook_assocShow_playShow, (IMP *)&orig_assocShow_playShow);
        SSHook(assocShow, @"updateShowViewWithEmojiModels:EmojiKey:",            (IMP)&hook_assocShow_updateEmoji, (IMP *)&orig_assocShow_updateEmoji);
        SSHook(assocShow, @"updateShowViewWithExpressionModels:expressionKey:",  (IMP)&hook_assocShow_updateExpr,  (IMP *)&orig_assocShow_updateExpr);

        Class assocNewShow = SSClass(@"SOAssociateEmojiNewShowView");
        SSHook(assocNewShow, @"playShow", (IMP)&hook_assocNewShow_playShow, (IMP *)&orig_assocNewShow_playShow);
        SSHook(assocNewShow, @"updateShowViewWithExpressionModels:expressionKey:", (IMP)&hook_assocNewShow_updateExpr, (IMP *)&orig_assocNewShow_updateExpr);

        Class gcKb = SSClass(@"SOGCChatKeyBoardView");
        SSHook(gcKb, @"requestEmojiAssociateWithText:", (IMP)&hook_gcKb_request, (IMP *)&orig_gcKb_request);

        Class vrKb = SSClass(@"SOVoiceRoomKeyboardView");
        SSHook(vrKb, @"requestEmojiAssociateWithText:", (IMP)&hook_vrKb_request, (IMP *)&orig_vrKb_request);
    }
}
