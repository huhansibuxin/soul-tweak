// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.17.0 (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  ── v1.17.0：修「广场进入刷新态后，正中聊天点不动」 ──
//   根因：广场往下滑会进「刷新/上传」态，走的是
//     -[SOTabBar setSquareTabbarUpdateStatus:] → -[SOTabBar updateTabbarSquareUploadView:]
//   把刷新图标 secondItem_upload（_createLottie... widthScale=2.5 → 正中 0.5W，28×28，
//   UIView 默认吃触摸）setHidden:NO 放出来。v1.16 只挂了 _setupTabBarLottieItems 等，
//   没挂这条刷新链 → 刷新图标在正中冒出来，正好压住被挪到正中的「聊天」按钮 ⇒ 点聊天没反应
//   （广场 1/6、自己 5/6 不重叠所以正常）。
//   修法：① 补挂刷新态入口（setSquareTabbarUpdateStatus: / updateTabbarSquareUploadView: /
//   updateLottieTabBarItem / _setupTabBarPublishItem / _tryUpdateReleaseItemShow），跑完全都重纠正；
//   ② 加兜底 SSNeutralizeTabBarDecor：tab bar 里所有「非 tab 按钮」的直系子视图一律
//   userInteractionEnabled=NO，hitTest 自然穿透到下面的按钮，不再依赖 z-order。
//
//  ── v1.16.0：底栏图标跟随重排 + 消加载延迟 + 防重建 + 禁用单聊页右滑进空间 ──
//   1) 底栏「图标位置不对 / 中间聊天点不动」根治：
//      SOTabBar 的可见图标不是系统按钮的图，而是它自己 addSubview 上去的绝对定位子视图：
//        · _createLottieTabBarItemWithDisappear:widthScale:lottieName:
//          每个 28×28，center = ( widthScale * 屏宽/5 , 19 )，widthScale 0.5/1.5/2.5/3.5
//          → 槽位 0/1/2/3（0.1W/0.3W/0.5W/0.7W）
//        · _setupTabBarUserItem：自己头像容器 30×30，center = (4.5*W/5+0.5, 19) → 0.9W
//        它们只在创建时定位一次、之后永不重排。v1.15 只挪了系统 UITabBarButton（文字+点击），
//        图标没跟着挪 → 图标与文字/点击区错位；中间 0.5W 原属「发布」那格、占位吃掉触摸 →
//        聊天按钮被挪到正中却点不动。
//        本版把图标/头像也一起挪到 1/6 · 1/2 · 5/6，并隐藏 firstItem(星球)/secondItem(发布)。
//        槽位↔tab：firstItem=星球(0)、partyItem=广场(1)、secondItem=发布(2)、
//                  fourthItem=聊天(3)、userItem=自己(4)。
//   2) 防重建：Soul 切 tab / 改主题 / 上传态会重跑 Lottie 显隐与重建，故在
//      _setupTabBarLottieItems / layoutSubviews / _updateTabBarLottieItems / updateUI /
//      updateUIWithNeedLoad: / playAnimationAppearIndex:disappearIndex: 之后都重摆一次。
//   3) 消延迟：chat_reload 由「固定 2s 一次」改为 0.3 / 0.9 / 1.8s 三次重试。
//   4) 新功能：禁用「单聊页右滑进入对方空间」——
//      该手势在 -[SOPrivateChatViewController createUI] 里用 initWithActionBlock: 创建、
//      setDirection:2（右），加到 self.view；动作块调 sopc_handleSwipeToTargetHomePage。
//      本版：在单聊页出现时把 self.view 上 direction==2 的手势 setEnabled:NO，
//      并把 sopc_handleSwipeToTargetHomePage 直接吞掉（双保险）。
//      左滑返回聊天列表（addBackSwipeGesture，direction 1）不动。
//      cfg home_swipe=0 可关闭本功能。
//
//  ── v1.15.0：删掉「启动遮罩 / 延迟切换 / 全部诊断探针」，改为「默认就落聊天页」 ──
//  老板指令：遮罩会黑屏半天、列表仍不显示，把刚加的那些全部去掉；
//            首次打开既然默认落广场，就把「默认落哪个 tab」改成聊天。
//
//  历史教训（血泪，务必保留）：
//    · v1.11~v1.14 试过三种「让首页进聊天」的做法，全部失败：
//        v1.11 启动窗劫持（改写 tab 选择）→ 首帧即聊天，但会话列表只剩 3 条系统入口
//        v1.12/1.13 探针 + 自我修复        → 判据无效（dump 曾截断误导），列表仍空
//        v1.14 启动遮罩 + 延迟切换         → 黑屏，且列表仍空
//    · v1.10 的「延迟 2s 再切」是唯一验过列表完整的做法，但会先亮一眼广场。
//    · 根因（实机日志）：聊天页若在 App 启动早期就被激活，会话列表 VC 的
//      _fetchConversations 返回 0，_updateTableView 只拿到 3 条系统入口
//      （奇遇铃 / Soul空间站 / 宇宙哔哔机），并且之后**不会自动重试**。
//      等 App 就绪后再激活（手动点 / 延迟 2s），会话数据才进得来。
//
//  本版做法：
//    1) 删除：启动遮罩、延迟切换、二次 recheck、会话列表探针、heal、tab 切换 dump。
//    2) 「默认进聊天」= 在 App 启动期，把它的 tab 选择改写成聊天页（只改写一次，
//       且限定在启动后 4 秒内），走 App 自己的正规入口
//       -[NewTabBarController selectTabWithType:isUpload:withExtension:]，type 4 = 聊天。
//       （由 -[NewTabBarController tabIndex:] 反汇编确认：type 4 -> index 3 = 聊天。）
//    3) 针对上面那条「早激活拿不到会话且不重试」的死穴，加一个补丁：
//       聊天列表页首次出现后 2 秒，主动调一次它自己的 _loadConversationList，
//       把此时已就绪的会话数据重新灌进列表。
//       开关 chat_reload（默认 1）。
//
//  cfg 开关（沙盒 Documents/soulslim.cfg，key=数值，缺省见下）：
//    planet=1 publish=1 relayout=1 default_chat=1 topfunc=1 aigc=1 emoji=1
//    chat_reload=1 diag=1 home_swipe=1
//    aigc 子开关：aigc_get / aigc_set / aigc_hide / aigc_action（缺省=1）
//  临时想回到「落广场、不折腾」：写 default_chat=0 即可，其余功能不受影响。
//  想恢复单聊页右滑进空间：写 home_swipe=0。
// ============================================================================

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <substrate.h>
#include <unistd.h>
#include <math.h>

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
static BOOL kDefaultToChat  = YES;   // 默认落聊天页（启动期改写 App 的 tab 选择）
static BOOL kChatReload     = YES;   // 聊天列表页出现后补数据重载（多次重试）
static BOOL kBlockHomeSwipe = YES;   // 禁用单聊页「右滑进入对方空间」
static BOOL kVerboseLog     = YES;
static BOOL kDiag           = YES;

// aigc 子开关（v1.7.0 起的细分，已证与聊天记录无关）
static BOOL kAigcGet        = YES;
static BOOL kAigcSet        = YES;
static BOOL kAigcHide       = YES;
static BOOL kAigcAction     = YES;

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

static CGFloat SSBarWidth(id bar) {
    CGFloat w = ((UIView *)bar).bounds.size.width;
    return (w > 0) ? w : 430.0;
}

#pragma mark - 底部 tab 按钮

// 真实顺序（UITabBarButton 在 subviews 中的出现顺序 = tab 顺序）：
//   [0] 星球   [1] 广场   [2] 发布(中间凸起)   [3] 聊天   [4] 自己
static NSArray<UIView *> *SSOrderedTabBarButtons(UIView *barV) {
    NSMutableArray<UIView *> *a = [NSMutableArray array];
    for (UIView *sv in barV.subviews) {
        if (SSIsTabBarButton(sv)) [a addObject:sv];
    }
    return a;
}

#pragma mark - 底部栏：隐藏星球 / 发布

static void SSApplyTabBarHiding(id bar) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    NSArray<UIView *> *btns = SSOrderedTabBarButtons(barV);

    if (btns.count >= 5) {
        if (kHidePlanet) {
            UIView *b = btns[0];
            if (!b.hidden) SSLog(@"hide planet button (idx0)");
            SSHideView(b);
        }
        if (kHidePublish) {
            UIView *b = btns[2];
            if (!b.hidden) SSLog(@"hide publish button (idx2)");
            SSHideView(b);
        }
    } else {
        CGFloat barCenterX = barV.bounds.size.width / 2.0;
        for (UIView *sv in btns) {
            NSString *lab = SSButtonLabelText(sv);
            if (kHidePlanet && lab && ([lab isEqualToString:@"星球"] || [lab isEqualToString:@"刷新"])) {
                SSHideView(sv); continue;
            }
            if (kHidePublish && (lab == nil || lab.length == 0) &&
                fabs(sv.center.x - barCenterX) < 60.0) {
                SSHideView(sv); continue;
            }
        }
    }

    if (kHidePlanet) {
        SSHideView(SSCall0(bar, @"firstItem_select"));
        SSHideView(SSCall0(bar, @"firstItem_unselect"));
    }
    if (kHidePublish) {
        SSHideView(SSCall0(bar, @"publishItem"));
        SSHideView(SSCall0(bar, @"publishImgView"));
        // 发布那一格自己的 Lottie（secondItem，槽2 = 正中）——必须一起藏，
        // 否则它占着 0.5W 吃触摸，导致「聊天按钮挪到正中却点不动」。
        SSHideView(SSCall0(bar, @"secondItem_select"));
        SSHideView(SSCall0(bar, @"secondItem_unselect"));
    }
}

#pragma mark - 底部栏：重排（广场1/6 · 聊天1/2 · 自己5/6）

// 可见图标（SOTabBar 自己的绝对定位子视图）也要跟着按钮挪，否则图标与文字/点击区错位：
//   partyItem_*       = 广场（原槽1 = 0.3W）
//   fourthItem_*      = 聊天（原槽3 = 0.7W）
//   userItem          = 自己（头像容器 30×30，原 0.9W）
//   secondItem_upload = 广场「刷新」态图标（Soul 自己放在槽2 = 0.5W）
// 只改 center.x，保留各自 center.y（Lottie 是 19，头像也是 19）。
static void SSMoveIconCenterX(id v, CGFloat cx) {
    if (!v || ![v isKindOfClass:[UIView class]]) return;
    CGPoint c = ((UIView *)v).center;
    if (fabs(c.x - cx) > 0.5) { c.x = cx; ((UIView *)v).center = c; }
}

static void SSRelayoutTabBarIcons(id bar) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    CGFloat W = SSBarWidth(bar);
    CGFloat xP = W * (1.0 / 6.0);
    CGFloat xC = W * 0.5;
    CGFloat xM = W * (5.0 / 6.0);

    SSMoveIconCenterX(SSCall0(bar, @"partyItem_select"),   xP);
    SSMoveIconCenterX(SSCall0(bar, @"partyItem_unselect"), xP);

    SSMoveIconCenterX(SSCall0(bar, @"fourthItem_select"),   xC);
    SSMoveIconCenterX(SSCall0(bar, @"fourthItem_unselect"), xC);

    SSMoveIconCenterX(SSCall0(bar, @"userItem"), xM);

    // 广场那块「刷新」态图标，跟着广场走
    SSMoveIconCenterX(SSCall0(bar, @"secondItem_upload"), xP);
}

// 兜底：让 tab bar 里「所有非 tab 按钮」的直系子视图都不吃触摸。
// 广场进入「刷新」态时，Soul 走 setSquareTabbarUpdateStatus: → updateTabbarSquareUploadView:
// 把刷新图标 secondItem_upload（widthScale=2.5 → 正中 0.5W，28×28，UIView 默认吃触摸）放出来，
// 正好压在挪到正中的「聊天」按钮上 ⇒ 点聊天没反应（广场 1/6、自己 5/6 不重叠所以正常）。
// 把装饰视图统一置为非交互后，hitTest 会自然穿透到下面的按钮，且不依赖 z-order。
// 同时确保三个可见按钮可交互（防止被别处关掉）。
static void SSNeutralizeTabBarDecor(UIView *barV) {
    if (!barV) return;
    for (UIView *sv in barV.subviews) {
        if (!SSIsTabBarButton(sv) && sv.userInteractionEnabled) {
            sv.userInteractionEnabled = NO;
        }
    }
    NSArray<UIView *> *btns = SSOrderedTabBarButtons(barV);
    if (btns.count >= 5) {
        NSInteger ids[3] = { 1, 3, 4 };   // 广场 / 聊天 / 自己
        for (int i = 0; i < 3; i++) {
            UIView *b = btns[ids[i]];
            if (!b.hidden && !b.userInteractionEnabled) b.userInteractionEnabled = YES;
        }
    }
}

static void SSRelayoutTabBar(id bar) {
    if (!kRelayoutTabBar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    CGFloat W = SSBarWidth(bar);
    NSArray<UIView *> *btns = SSOrderedTabBarButtons(barV);

    CGFloat   target[3] = { W * (1.0 / 6.0), W * 0.5, W * (5.0 / 6.0) };
    NSInteger idxMap[3] = { 1, 3, 4 };            // 广场 / 聊天 / 自己
    NSString *names[3]  = { @"广场", @"聊天", @"自己" };

    // 移动 tab 按钮本体（承载文字 + 点击区）。注意：可见图标**不是**按钮的子视图，
    // 是 SOTabBar 自己绝对定位的 Lottie/头像视图，所以下面还要单独挪图标（SSRelayoutTabBarIcons），
    // 两者必须挪到同一批坐标，否则图标与文字/点击区错位。
    // （切勿按整条 bar 的坐标去设置「按钮内部图标子视图」的 center —— 那是相对按钮的坐标，会甩飞。）
    #define SS_MOVE_BTN(sv, tcx) do { \
        UIView *_v = (sv); \
        CGRect _f = _v.frame; \
        CGFloat _nx = (tcx) - _f.size.width / 2.0; \
        if (fabs(_f.origin.x - _nx) > 0.5) { _f.origin.x = _nx; _v.frame = _f; } \
    } while (0)

    // 优先按文案定位（刷新态下广场文案会变成「刷新」，也认作广场）；找不到的用序号兜底。
    BOOL found[3] = { NO, NO, NO };
    if (btns.count >= 5) {
        for (UIView *sv in btns) {
            NSString *lab = SSButtonLabelText(sv);
            if (!lab.length) continue;
            int i = -1;
            if ([lab isEqualToString:@"广场"] || [lab isEqualToString:@"刷新"]) i = 0;
            else if ([lab isEqualToString:@"聊天"]) i = 1;
            else if ([lab isEqualToString:@"自己"]) i = 2;
            if (i < 0 || found[i]) continue;
            found[i] = YES;
            SS_MOVE_BTN(sv, target[i]);
        }
        for (int i = 0; i < 3; i++) {
            if (found[i]) continue;
            SS_MOVE_BTN(btns[idxMap[i]], target[i]);
        }
    } else if (btns.count >= 3) {
        for (int i = 0; i < 3 && i < (int)btns.count; i++) {
            SS_MOVE_BTN(btns[i], target[i]);
        }
    }
    #undef SS_MOVE_BTN

    // 图标/头像跟按钮一起走（关键：否则图标留在 5 等分位，中间 0.5W 点不动）
    SSRelayoutTabBarIcons(barV);

    // 最后兜底：装饰视图一律不吃触摸，杜绝任何图标/浮层压住挪过来的按钮。
    SSNeutralizeTabBarDecor(barV);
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

// 防重建：Soul 重建/刷新 Lottie、切主题、切 tab、进上传态时都会重摆这些图标，
// 每次跑完原实现后我们都再纠正一次隐藏 + 位置。
static void (*orig_updateTabBarLottieItems)(id, SEL);
static void hook_updateTabBarLottieItems(id self, SEL _cmd) {
    if (orig_updateTabBarLottieItems) orig_updateTabBarLottieItems(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}
static void (*orig_tabBarUpdateUI)(id, SEL);
static void hook_tabBarUpdateUI(id self, SEL _cmd) {
    if (orig_tabBarUpdateUI) orig_tabBarUpdateUI(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}
static void (*orig_tabBarUpdateUIWithNeedLoad)(id, SEL, BOOL);
static void hook_tabBarUpdateUIWithNeedLoad(id self, SEL _cmd, BOOL need) {
    if (orig_tabBarUpdateUIWithNeedLoad) orig_tabBarUpdateUIWithNeedLoad(self, _cmd, need);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}
// playAnimationAppearIndex:disappearIndex: 会按索引 setHidden: 各 Lottie（可能把发布/刷新的
// 图标又放出来），跑完必须再纠正一次。
static void (*orig_tabBarPlayAnimation)(id, SEL, NSInteger, NSInteger);
static void hook_tabBarPlayAnimation(id self, SEL _cmd, NSInteger appear, NSInteger disappear) {
    if (orig_tabBarPlayAnimation) orig_tabBarPlayAnimation(self, _cmd, appear, disappear);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}

// 广场「刷新 / 上传」态入口 —— v1.16 漏挂这条链，导致刷新态里 Soul 把刷新图标
// (secondItem_upload，正中 0.5W) 放出来压住正中的「聊天」按钮：点聊天没反应。
// 下面这些方法跑完都重新纠一遍隐藏 + 位置 + 去交互。
static void (*orig_setSquareUpdateStatus)(id, SEL, id);
static void hook_setSquareUpdateStatus(id self, SEL _cmd, id x) {
    if (orig_setSquareUpdateStatus) orig_setSquareUpdateStatus(self, _cmd, x);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}
static void (*orig_updateSquareUploadView)(id, SEL, id);
static void hook_updateSquareUploadView(id self, SEL _cmd, id x) {
    if (orig_updateSquareUploadView) orig_updateSquareUploadView(self, _cmd, x);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}
static void (*orig_updateLottieTabBarItem)(id, SEL);
static void hook_updateLottieTabBarItem(id self, SEL _cmd) {
    if (orig_updateLottieTabBarItem) orig_updateLottieTabBarItem(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}
static void (*orig_setupTabBarPublishItem)(id, SEL);
static void hook_setupTabBarPublishItem(id self, SEL _cmd) {
    if (orig_setupTabBarPublishItem) orig_setupTabBarPublishItem(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}
static void (*orig_tryUpdateReleaseItemShow)(id, SEL);
static void hook_tryUpdateReleaseItemShow(id self, SEL _cmd) {
    if (orig_tryUpdateReleaseItemShow) orig_tryUpdateReleaseItemShow(self, _cmd);
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);
}

#pragma mark - 「默认落聊天页」：启动期改写 App 的 tab 选择

// App 内部 type 枚举（由 -[NewTabBarController tabIndex:] 反汇编确认）：
//   type 4 -> index 3 = 聊天        type 5 -> index 4 = 自己
//   type 1 -> index 1/2（广场/星球）  type 3 -> index 2
static NSInteger const SSChatTabType  = 4;
static NSInteger const SSChatTabIndex = 3;

static BOOL       gLaunchTabDone = NO;     // 已改写一次
static NSTimeInterval gLaunchTime = 0;     // 进程启动时刻（%ctor 里赋值）

// 由 -[NewTabBarController selectTabWithType:isUpload:withExtension:] 触发。
// 只在「启动后 4 秒内 + 尚未改写」时把首个非聊天选择改写成聊天页 ——
// 这样 App 第一次决定落哪个 tab 时就已经是聊天，首帧即聊天，不闪广场；
// 4 秒之后（含用户手动点击）一律放行，不做任何干预。
static void (*orig_selTabExt)(id, SEL, NSInteger, BOOL, id);
static void hook_selTabExt(id self, SEL _cmd, NSInteger type, BOOL up, id ext) {
    if (kDefaultToChat && !gLaunchTabDone && type != SSChatTabType &&
        (CFAbsoluteTimeGetCurrent() - gLaunchTime) < 4.0) {
        gLaunchTabDone = YES;
        SSLog(@"default_chat: rewrite selectTabWithType %ld -> %ld (%@)",
              (long)type, (long)SSChatTabType, NSStringFromClass([self class]));
        orig_selTabExt(self, _cmd, SSChatTabType, up, ext);
        return;
    }
    orig_selTabExt(self, _cmd, type, up, ext);
}

#pragma mark - 聊天列表「补救重载」

// 死穴：聊天页若在 App 启动早期就激活，会话列表 VC 的 _fetchConversations 返回 0，
// 之后**不会自动重试**。这里在聊天列表页出现后按 0.3 / 0.9 / 1.8 秒重试几次
// _loadConversationList，把此时已就绪的会话数据尽早灌进列表（v1.15 固定 2s 一次 → 可见延迟）。
static BOOL gChatReloadScheduled = NO;
static IMP  gOrigChatListViewDidAppear = NULL;

static void hook_chatList_viewDidAppear_thenReload(id self, SEL _cmd, BOOL animated) {
    // 先跑原实现
    if (gOrigChatListViewDidAppear)
        ((void (*)(id, SEL, BOOL))gOrigChatListViewDidAppear)(self, _cmd, animated);

    if (!kChatReload || !kDefaultToChat || gChatReloadScheduled) return;
    gChatReloadScheduled = YES;

    static const double kDelays[] = { 0.3, 0.9, 1.8 };
    for (int i = 0; i < 3; i++) {
        __weak id wvc = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kDelays[i] * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            id vc = wvc;
            if (!vc) return;
            SEL s = NSSelectorFromString(@"_loadConversationList");
            if ([vc respondsToSelector:s]) {
                SSLog(@"chat_reload[%d] @%.2fs: re-invoke _loadConversationList", i, kDelays[i]);
                ((void (*)(id, SEL))objc_msgSend)(vc, s);
            } else {
                SEL s2 = NSSelectorFromString(@"initData");
                if ([vc respondsToSelector:s2]) {
                    SSLog(@"chat_reload[%d]: re-invoke initData", i);
                    ((void (*)(id, SEL))objc_msgSend)(vc, s2);
                }
            }
        });
    }
}

#pragma mark - 禁用「单聊页右滑进入对方空间」

// 该手势在 -[SOPrivateChatViewController createUI] 里 initWithActionBlock: 创建、
// setDirection:2（右）后 [self.view addGestureRecognizer:]；动作块调
// sopc_handleSwipeToTargetHomePage（→ 报点 SoulMatchViewProfile → instant/legacy 打开对方主页）。
// 左滑返回聊天列表是 addBackSwipeGesture（direction 1），保留不碰。
static void SSDisableHomeSwipe(id vc) {
    if (!kBlockHomeSwipe || ![vc isKindOfClass:[UIViewController class]]) return;
    UIView *v = ((UIViewController *)vc).view;
    if (!v) return;
    NSInteger n = 0;
    for (UIGestureRecognizer *g in [v.gestureRecognizers copy]) {
        if (![g respondsToSelector:@selector(direction)]) continue;
        NSInteger dir = ((NSInteger (*)(id, SEL))objc_msgSend)(g, @selector(direction));
        if (dir == 2 && g.enabled) { g.enabled = NO; n++; }
    }
    if (n) SSLog(@"home_swipe: disabled %ld right-swipe recognizer(s) on %@",
                 (long)n, NSStringFromClass([vc class]));
}

static void (*orig_pcViewWillAppear)(id, SEL, BOOL);
static void hook_pcViewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (orig_pcViewWillAppear) orig_pcViewWillAppear(self, _cmd, animated);
    SSDisableHomeSwipe(self);
}
static void (*orig_pcViewDidAppear)(id, SEL, BOOL);
static void hook_pcViewDidAppear(id self, SEL _cmd, BOOL animated) {
    if (orig_pcViewDidAppear) orig_pcViewDidAppear(self, _cmd, animated);
    SSDisableHomeSwipe(self);
}

// 双保险：把右滑进空间的动作直接吞掉（该方法只有那条手势块会调）。
static void (*orig_pcHandleSwipeHome)(id, SEL);
static void hook_pcHandleSwipeHome(id self, SEL _cmd) {
    if (kBlockHomeSwipe) { SSLog(@"home_swipe: blocked sopc_handleSwipeToTargetHomePage"); return; }
    if (orig_pcHandleSwipeHome) orig_pcHandleSwipeHome(self, _cmd);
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
        gLaunchTime = CFAbsoluteTimeGetCurrent();

        // ---- 先读沙盒开关（缺省=全开；写 Documents/soulslim.cfg 可逐项关闭）----
        kHidePlanet     = SSFlag(@"planet",       YES);
        kHidePublish    = SSFlag(@"publish",      YES);
        kRelayoutTabBar = SSFlag(@"relayout",     YES);
        kDefaultToChat  = SSFlag(@"default_chat", YES);
        kHideTopFunc    = SSFlag(@"topfunc",      YES);
        kHideAIGCBtn    = SSFlag(@"aigc",         YES);
        kHideEmojiAssoc = SSFlag(@"emoji",        YES);
        kChatReload     = SSFlag(@"chat_reload",  YES);
        kBlockHomeSwipe = SSFlag(@"home_swipe",   YES);
        kDiag           = SSFlag(@"diag",         YES);
        kAigcGet        = SSFlag(@"aigc_get",     YES);
        kAigcSet        = SSFlag(@"aigc_set",     YES);
        kAigcHide       = SSFlag(@"aigc_hide",    YES);
        kAigcAction     = SSFlag(@"aigc_action",  YES);

        SSLog(@"=== SoulSlim v1.17.0 loaded (pid=%d) ===", getpid());
        SSLog(@"flags: planet=%d publish=%d relayout=%d default_chat=%d topfunc=%d aigc=%d emoji=%d chat_reload=%d home_swipe=%d diag=%d",
              kHidePlanet, kHidePublish, kRelayoutTabBar, kDefaultToChat,
              kHideTopFunc, kHideAIGCBtn, kHideEmojiAssoc, kChatReload, kBlockHomeSwipe, kDiag);

        Class tabBar = SSClass(@"SOTabBar");
        SSHook(tabBar, @"_setupTabBarLottieItems", (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
        SSHook(tabBar, @"layoutSubviews",          (IMP)&hook_tabBarLayoutSubviews,     (IMP *)&orig_tabBarLayoutSubviews);
        // 防重建：这些也会重建/重摆 Lottie，跑完都纠正一次
        SSHook(tabBar, @"_updateTabBarLottieItems",       (IMP)&hook_updateTabBarLottieItems,      (IMP *)&orig_updateTabBarLottieItems);
        SSHook(tabBar, @"updateUI",                       (IMP)&hook_tabBarUpdateUI,              (IMP *)&orig_tabBarUpdateUI);
        SSHook(tabBar, @"updateUIWithNeedLoad:",          (IMP)&hook_tabBarUpdateUIWithNeedLoad,  (IMP *)&orig_tabBarUpdateUIWithNeedLoad);
        SSHook(tabBar, @"playAnimationAppearIndex:disappearIndex:",
               (IMP)&hook_tabBarPlayAnimation, (IMP *)&orig_tabBarPlayAnimation);

        // 广场「刷新 / 上传」态：这些方法会把刷新图标(正中 0.5W)重新放出来，跑完必须再纠正一次
        SSHook(tabBar, @"setSquareTabbarUpdateStatus:", (IMP)&hook_setSquareUpdateStatus, (IMP *)&orig_setSquareUpdateStatus);
        SSHook(tabBar, @"updateTabbarSquareUploadView:", (IMP)&hook_updateSquareUploadView, (IMP *)&orig_updateSquareUploadView);
        SSHook(tabBar, @"updateLottieTabBarItem",        (IMP)&hook_updateLottieTabBarItem,  (IMP *)&orig_updateLottieTabBarItem);
        SSHook(tabBar, @"_setupTabBarPublishItem",        (IMP)&hook_setupTabBarPublishItem,  (IMP *)&orig_setupTabBarPublishItem);
        SSHook(tabBar, @"_tryUpdateReleaseItemShow",      (IMP)&hook_tryUpdateReleaseItemShow,(IMP *)&orig_tryUpdateReleaseItemShow);

        // 「默认落聊天页」：启动期改写 App 的 tab 选择
        SSHook(SSClass(@"NewTabBarController"), @"selectTabWithType:isUpload:withExtension:",
               (IMP)&hook_selTabExt, (IMP *)&orig_selTabExt);

        // 聊天列表补救重载
        SSHook(SSClass(@"SOChatListViewController"), @"viewDidAppear:",
               (IMP)&hook_chatList_viewDidAppear_thenReload, (IMP *)&gOrigChatListViewDidAppear);

        // 禁用单聊页「右滑进入对方空间」
        Class pcvc = SSClass(@"SOPrivateChatViewController");
        SSHook(pcvc, @"viewWillAppear:", (IMP)&hook_pcViewWillAppear, (IMP *)&orig_pcViewWillAppear);
        SSHook(pcvc, @"viewDidAppear:",  (IMP)&hook_pcViewDidAppear,  (IMP *)&orig_pcViewDidAppear);
        SSHook(pcvc, @"sopc_handleSwipeToTargetHomePage",
               (IMP)&hook_pcHandleSwipeHome, (IMP *)&orig_pcHandleSwipeHome);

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
