// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.14.0 (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  ── v1.14.0：废弃启动窗劫持（它才是「聊天记录不显示」的真凶）+ 修底栏刷新跑位 ──
//  实机日志（3 次启动一致）：
//    default_chat: hijack window OPEN
//    passthru setSelectedIndex 0            <- App 想落广场
//    hijack selectTabWithType 1 -> 4        <- 我们把它改写成聊天
//    [vc] SOChatListVC _fetchConversations -> rows=0 total=0
//    [vc] SOChatListVC _updateTableView    -> rows=3 total=3
//        vis=3 [SoulCustomEntranceCell|奇遇铃…] [SoulSystemMessageCell|Soul空间站…]
//              [SoulCustomEntranceCell|宇宙哔哔机特权…]
//  ⇒ 会话列表 VC 一直在正常工作，但**数据源里只有 3 条系统入口**，真实会话没进来。
//    根因：劫持让聊天页在 App 启动初期（数据未就绪）就被激活，会话集合那时是空的，
//    之后也没被重取。v1.10 的「延迟切换」是等 App 就绪后才切，列表因此完整。
//
//  本版改动：
//    1) 删除启动窗劫持（不再 hook selectTabWithType: / setSelectedIndex:）；
//       改为「启动遮罩 + 延迟切换」：先盖一层遮罩挡住广场首帧，2s 后调 App 正规入口
//       selectTabWithType:4（type4 = 聊天），切换完成再撤遮罩 —— 视觉上仍是直接进聊天，
//       但不再打乱 App 的启动节奏。cfg: mask(默认1) / mask_delay(默认2.0)
//    2) 删除「移动图标视图」那一段（问题2 的根源）：图标是按钮的子视图，坐标是相对按钮的，
//       之前却按整条 bar 的坐标去设，导致图标甩出按钮、盖到别的 tab 上；刷新时按钮重建即错乱。
//       按钮本体已在上面移动过，图标会自动跟随。
//
//  ── v1.13.0：修掉诊断观测盲区（之前多轮结论其实被 dump 截断误导）──
//  **重大更正**：v1.8~v1.12 反复出现的「聊天页 pager 只有一个空容器」是假象 ——
//  SSDescribeNode 有 `depth > 14` 截断，而聊天页 pager 的分页容器正好落在第 14 层，
//  它的整棵子树从未被打印。所谓「空容器」一直是 dump 截断，不是真的空。
//  本版：
//    1) 全窗口 dump 深度 14 -> 40、条数 500 -> 6000，并给每个节点加「窗口绝对坐标」
//       absx（用于识别「父容器 + 子视图双重偏移」）；
//    2) 新增 SSDumpSubtree：从聊天页 pager 起用独立预算 dump 整棵子树（含每个页容器）；
//    3) [vc] 行新增：viewAbsX / tableAbsX / tableAbsY / tableF，并打印 pager 的
//       offset/content 与每个页容器的 frame/绝对 x/subviews 数；
//    4) 新增 SSCellsSummary：打印会话表可视 cell 的类名 + 文本（判定 3 行到底是什么）；
//    5) 定时（1.2/2.5/4/6s）自动复查聊天 Tab/列表 VC，不依赖用户操作。
//
//  ── v1.12.0：加「会话列表加载链」运行时探针 + 把启动劫持拆成可独立开关 ──
//  现象：v1.11.0 首帧确实直接落聊天页（不再闪广场），但**多数重启后列表空白**，
//        偶发一次能加载出完整列表 ⇒ 像竞态。
//  已排除：dump 里聊天页 pager（SOChatTabHScrollView）形态在 v1.10.0（列表正常）
//        与 v1.11.0（列表空白）**完全一致**（唯一页容器建在 x=430 且为空），
//        说明那个空容器根本不是会话列表，之前的观察点无效。
//  新探针：直接 hook 会话列表 VC / 聊天 Tab VC 的生命周期与加载方法，打印：
//      -[SOChatTabViewController  viewDidLoad/viewWillAppear:/viewDidAppear:/
//                                  viewWillDisappear:/viewDidDisappear:/
//                                  changeToChatTab/clickChatTab]
//      -[SOChatListViewController viewDidLoad/viewWillAppear:/viewDidAppear:/
//                                  viewWillDisappear:/initData/
//                                  _loadConversationList/_updateTableView/
//                                  _fetchConversationsWithPageIndex:]
//   每条打印 实例指针 + view.frame + subviews 数 + 子孙里第一个 UITableView 的
//   numberOfSections / 每 section 行数 / contentOffset。⇒ 直接判定「列表有没有行」。
//  劫持隔离开关（cfg，缺省见下）：
//     hj_setsel    (默认 0) 启动窗内是否改写 -[UITabBarController setSelectedIndex:]
//     hj_seltype   (默认 1) 启动窗内是否改写 -[NewTabBarController selectTabWithType:...]
//     hj_fallback  (默认 0) 窗口关闭后是否再用正规入口补切一次
//     hj_window    (默认 2.5) 劫持窗秒数
//   一次构建即可通过 cfg 逐项二分，定位「哪一句劫持破坏了列表加载」。
//
//  ───── v1.11.0：不加载广场、直接落聊天页（启动窗内劫持 App 自己的 tab 选择）─────
//  v1.10.0 用「延迟 2s 再切」会先看到广场、再跳一下到聊天。要的是「完全不出现广场」。
//  做法：在 -[NewTabBarController viewDidLoad] 时打开一个 2.5s 的「劫持窗」，
//  窗口内把 App 自己的任何一次 tab 选择改写成聊天页。
//  => App 第一次决定落哪个 tab 时就已经是聊天页，首帧即聊天，无跳变。
//  另修：底部按钮改用「序号」定位（0 星球 / 1 广场 / 2 发布 / 3 聊天 / 4 自己）——
//  原来按 label 文本匹配，双击广场刷新时 App 会把该 tab 文案临时改成「刷新」，
//  匹配不到就不重排，于是那个按钮跑位。序号法不受文案变化影响。
//
//  ─────────── v1.10.0：重新实现「默认进聊天页」——改走 App 自己的正规入口 ──────────
//  v1.9.0 已证明：裸改 UITabBarController.selectedIndex 会把聊天页横向分页容器
//  SOChatTabHScrollView 搞坏（唯一内容容器建到 x=430 且为空，第 1 页从不创建）。
//  本版改用 App 内部切 tab 的正规 API：
//      -[NewTabBarController selectTabWithType:isUpload:withExtension:]
//  由 -[NewTabBarController tabIndex:] 反汇编确认映射：type 4 -> index 3 = 聊天。
//  这是 App 自己跳转（推送/URL/红点）走的路，会做完整 tabbar 准备与页面预热，
//  而不是绕过准备流程裸设 selectedIndex。cfg: default_chat=1 开（默认）/ 0 关。
//  另加诊断 hook tabBarController:didSelectViewController:，每次切 tab 后 dump 视图树。
//
//  ───────────── v1.9.0：彻底移除「默认进聊天页」（它就是聊天页变空的元凶）────
//  实机结论（SSH 导出聊天页视图树 + 逐项 cfg 二分，均已复现）：
//    聊天页横向分页容器  SoulChatList.SOChatTabHScrollView  content={860,761}
//    里始终只有 **一个** 内容容器，且被建在 **x=430（第 2 页）**，第 1 页(x=0)
//    从不创建。所以无论 contentOffset 复位到 0 还是 430，可视区都是空白。
//    触发条件 = 启动期把 UITabBarController.selectedIndex 硬切到聊天页
//    （旧 default_chat 逻辑：v1.7「当场切」/ v1.8「延迟 2.2s 切」—— 都会坏）。
//  数据从未丢失：Documents/SOIMDB/Souler_<uid>.db 完好且一直在写。
//  ⇒ 本版删除整段「强制切 tab」代码（SSEnsureChatTab / SSFixChatTabScroll /
//    gDidDefaultChat 守夜等全部移除），回到 cfg 二分时验证过的正常状态。
//  其余功能（隐藏星球/发布、重排、去 AI 灯泡、去联想表情、隐藏功能条）全部保留，
//  它们已被逐一证清白，与聊天页显示无关。
//
//  ─────────────────── v1.6.0 远程二分（SSH killall+uiopen+cfg）实测结论 ─────────
//  依次关掉各功能、逐项回归「聊天记录是否还在」，结论见上（v1.9.0 已纠正归因）。
//  本版保留 aigc 的 4 个独立子开关，便于后续精确定位：
//     aigc        总开关（1=处理 AI 灯泡）
//     aigc_get    是否覆盖 getter  showAIGCChatTopicBtn -> NO
//     aigc_set    是否强制 setter 参数为 NO
//     aigc_hide   是否把 AIGCChatTopicButton 视图隐藏
//     aigc_action 是否拦截点击 aigcChatTopicAction
//
//  其余功能开关（沙盒 Documents/soulslim.cfg, key=0/1, 缺省=开启）：
//     planet / publish / relayout / default_chat / topfunc / aigc / emoji / diag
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

// v1.14.0：废弃「启动窗劫持」（v1.11~v1.13 实测有害）——它把 App 第一次的 tab 选择
//   改写成聊天页，导致会话列表在数据就绪前被激活，只加载到 3 条系统入口（total=3），
//   真实会话不再进入数据源。改回 v1.10 已验证可用的「延迟切换」，
//   并用一层「启动遮罩」盖住广场首帧，做到视觉上不闪跳。
static BOOL     kMask        = YES;  // 启动遮罩（=0 关闭，则能看见广场闪一下）
static double   kMaskDelay   = 2.0;  // 启动后多久切到聊天页（秒）；遮罩随之撤除

// v1.13.0 自我修复开关：仅当检测到「聊天列表表被顶到屏幕外」时才动手（健康时不触发）
static BOOL     kHealPager   = YES;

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

static CGFloat SSBarWidth(id bar) {
    CGFloat w = ((UIView *)bar).bounds.size.width;
    return (w > 0) ? w : 430.0;
}

#pragma mark - 底部 tab 按钮定位（按「序号」，不按 label 文本）

// 真实顺序（UITabBarButton 在 subviews 中的出现顺序 = tab 顺序）：
//   [0] 星球   [1] 广场   [2] 发布(中间凸起)   [3] 聊天   [4] 自己
// 用序号而非 label 文本：双击广场刷新时 App 会把该 tab 文案临时改成「刷新」，
// 文本匹配会失效导致按钮跑位；序号不受文案变化影响。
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
        // 序号定位（稳）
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
        // 兜底：文本 / 位置匹配
        CGFloat barCenterX = barV.bounds.size.width / 2.0;
        for (UIView *sv in btns) {
            NSString *lab = SSButtonLabelText(sv);
            if (kHidePlanet && lab && ([lab isEqualToString:@"星球"] || [lab isEqualToString:@"刷新"])) {
                if (!sv.hidden) SSLog(@"hide planet button (text %@)", lab);
                SSHideView(sv); continue;
            }
            if (kHidePublish && (lab == nil || lab.length == 0) &&
                fabs(sv.center.x - barCenterX) < 60.0) {
                if (!sv.hidden) SSLog(@"hide publish/center button (text)");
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
    }
}

#pragma mark - 底部栏：重排（广场1/6 · 聊天1/2 · 自己5/6）

static void SSRelayoutTabBar(id bar) {
    if (!kRelayoutTabBar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    CGFloat W = SSBarWidth(bar);
    NSArray<UIView *> *btns = SSOrderedTabBarButtons(barV);

    CGFloat   target[3] = { W * (1.0 / 6.0), W * 0.5, W * (5.0 / 6.0) };
    NSInteger idxMap[3] = { 1, 3, 4 };            // 广场 / 聊天 / 自己
    NSString *names[3]  = { @"广场", @"聊天", @"自己" };

    // 把一个 tab 按钮移到目标中心（只动按钮本体，不动它的子视图/图标）
    #define SS_MOVE_BTN(sv, tcx) do { \
        UIView *_v = (sv); \
        CGRect _f = _v.frame; \
        CGFloat _nx = (tcx) - _f.size.width / 2.0; \
        if (fabs(_f.origin.x - _nx) > 0.5) { _f.origin.x = _nx; _v.frame = _f; } \
    } while (0)

    // ★ v1.14.0：优先「按文案」定位 —— 双击广场刷新时该 tab 文案会临时变成「刷新」，
    //   所以「刷新」也认作广场；聊天/自己 文案稳定。找不到的再用序号兜底。
    //   （序号法在 App 重建/重排 tab 子视图时会错配，故降级为兜底。）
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
            SSLog(@"relayout btn(%@)->center %.1f (text)", lab, target[i]);
        }
        for (int i = 0; i < 3; i++) {
            if (found[i]) continue;
            SS_MOVE_BTN(btns[idxMap[i]], target[i]);
            SSLog(@"relayout btn idx%ld(%@)->center %.1f (index fallback)", (long)idxMap[i], names[i], target[i]);
        }
    } else if (btns.count >= 3) {
        // 极端兜底：只有 3 个按钮时按出现顺序铺开
        for (int i = 0; i < 3 && i < (int)btns.count; i++) {
            SS_MOVE_BTN(btns[i], target[i]);
        }
    }
    #undef SS_MOVE_BTN

    // ★ v1.14.0：删掉「移动图标视图」那段。
    //   图标（firstItem_select / secondItem_select / userItem …）是 UITabBarButton 的子视图，
    //   它的 center 是「相对按钮」的坐标；之前却按整条 bar 的坐标（71.7 / 215 / 358）去设，
    //   图标被甩到按钮之外、盖到别的 tab 上 —— 刷新时按钮重建，就表现为
    //   「中间变成自己、广场跑到右边、左边一个眼睛」。
    //   按钮本体已经在上面移动过了，图标会自动跟随，无需再动。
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

static void SSDescribeNode(UIView *v, int depth, int maxDepth, NSMutableString *out, int *count, int maxCount) {
    if (*count > maxCount || depth > maxDepth) return;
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
    // 窗口绝对坐标（防止「父容器和子视图双重偏移」这类问题被忽略）
    CGRect ab = [v convertRect:v.bounds toView:nil];
    [extra appendFormat:@" |absx=%.0f w=%.0f", ab.origin.x, ab.size.width];
    [out appendFormat:@"%*s%@ f=%@ h=%d a=%.1f%@\n",
        depth * 2, "", cn, NSStringFromCGRect(v.frame), v.hidden, v.alpha, extra];
    for (UIView *sv in v.subviews) SSDescribeNode(sv, depth + 1, maxDepth, out, count, maxCount);
}

// 聚焦 dump：从任意视图起，用独立预算（不受全窗口 dump 的层数/条数限制影响）。
// 之前 v1.8~v1.12 的「聊天页 pager 内容是空的」结论，其实是全窗口 dump 在第 14 层截断
// 造成的假象 —— 聊天页 pager 的页容器正好在第 14 层，子树从未被打印。
static void SSDumpSubtree(NSString *tag, UIView *root) {
    if (!kDiag || !root) return;
    NSMutableString *out = [NSMutableString stringWithFormat:@"\n==== subtree[%@] root=%@ ====",
                            tag, NSStringFromClass([root class])];
    int count = 0;
    SSDescribeNode(root, 0, 30, out, &count, 2000);
    [out appendString:@"\n==== subtree end ===="];
    SSLogBlock(out);
}

// 从任意视图向上找聊天页的分页容器（SoulChatList.SOChatTabHScrollView）
static UIView *SSPagerAncestor(UIView *v) {
    UIView *cur = v;
    int guard = 0;
    while (cur && guard++ < 40) {
        NSString *cn = NSStringFromClass([cur class]);
        if ([cn containsString:@"SOChatTabHScrollView"]) return cur;
        cur = cur.superview;
    }
    return nil;
}

// 会话列表 table 的可视 cell 摘要（类名 + 文本），判定「行里到底是什么」
static NSString *SSCellsSummary(UITableView *tv) {
    if (!tv) return @"";
    NSArray<NSIndexPath *> *ips = [tv indexPathsForVisibleRows];
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@" vis=%lu", (unsigned long)ips.count];
    NSInteger n = 0;
    for (NSIndexPath *ip in ips) {
        UITableViewCell *c = [tv cellForRowAtIndexPath:ip];
        if (!c) continue;
        NSMutableString *txt = [NSMutableString string];
        for (UIView *sv in c.contentView.subviews) {
            if ([sv isKindOfClass:[UILabel class]]) {
                UILabel *l = (UILabel *)sv;
                if (l.text.length) [txt appendFormat:@"|%@", l.text];
            }
        }
        [s appendFormat:@" [%ld:%@%@]", (long)ip.row, NSStringFromClass([c class]), txt];
        if (++n >= 6) break;
    }
    return s;
}

static void SSRunLayoutDump(NSString *tag) {
    NSMutableString *out = [NSMutableString stringWithFormat:@"\n==== dump[%@] ====", tag];
    NSArray<UIWindow *> *wins = [UIApplication sharedApplication].windows;
    for (NSUInteger i = 0; i < wins.count; i++) {
        UIWindow *w = wins[i];
        [out appendFormat:@"\n-- window[%lu] %@ key=%d hidden=%d --",
            (unsigned long)i, NSStringFromClass([w class]), w.isKeyWindow, w.hidden];
        int count = 0;
        SSDescribeNode(w, 0, 40, out, &count, 6000);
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

// ★ 走 App 自己的切 tab 入口（不要裸设 selectedIndex）
// 由 -[NewTabBarController tabIndex:] 反汇编确认：type 4 -> index 3 = 聊天
static NSInteger const SSChatTabIndex = 3;   // 聊天在 tab 中的序号
static NSInteger const SSChatTabType  = 4;   // App 内部 type 枚举：4 = 聊天

// ---- 启动遮罩：盖住广场首帧，等我们切到聊天页后再撤 ----
// v1.11~v1.13 的「启动窗劫持」（在 App 第一次决定落哪个 tab 时把它改写成聊天页）
// 实测有害：聊天页在数据未就绪时被激活，会话列表只拿到 3 条系统入口。
// 现在改回「延迟切换」（v1.10 实测列表正常），用遮罩消除视觉上的广场闪跳。
static UIView *gLaunchMask = nil;

static UIWindow *SSAppKeyWindow(void) {
    for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) {
        if (![sc isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *w in ((UIWindowScene *)sc).windows) {
            if (w.isKeyWindow) return w;
        }
    }
    return [UIApplication sharedApplication].keyWindow;
}

static void SSShowLaunchMask(void) {
    if (!kMask || !kDefaultToChat || gLaunchMask) return;
    UIWindow *w = SSAppKeyWindow();
    if (!w) return;
    UIView *m = [[UIView alloc] initWithFrame:w.bounds];
    m.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    m.backgroundColor = [UIColor colorWithWhite:0.05 alpha:1.0];   // 与 SOUL 深色底接近
    m.userInteractionEnabled = NO;                                  // 绝不吞掉用户操作
    m.tag = 0x53534C4D;                                             // "SSLM"
    [w addSubview:m];
    [w bringSubviewToFront:m];
    gLaunchMask = m;
    SSLog(@"default_chat: launch mask shown");
}

static void SSHideLaunchMask(void) {
    UIView *m = gLaunchMask;
    gLaunchMask = nil;
    if (!m) return;
    SSLog(@"default_chat: launch mask removing");
    [UIView animateWithDuration:0.18 animations:^{
        m.alpha = 0.0;
    } completion:^(BOOL finished) {
        [m removeFromSuperview];
    }];
}

static void SSSelectChatTab(id ctrl);

static void SSSelectChatTab(id ctrl) {
    if (!kDefaultToChat) return;
    if (![ctrl isKindOfClass:[UITabBarController class]]) return;
    SEL s = NSSelectorFromString(@"selectTabWithType:isUpload:withExtension:");
    if (![ctrl respondsToSelector:s]) {
        SSLog(@"selectTabWithType: not found on %@", NSStringFromClass([ctrl class]));
        return;
    }
    SSLog(@"default_chat: -> selectTabWithType:4 isUpload:NO (cur=%ld)",
          (long)((UITabBarController *)ctrl).selectedIndex);
    ((void (*)(id, SEL, NSInteger, BOOL, id))objc_msgSend)(ctrl, s, 4, NO, nil);
}

static void (*orig_tabCtrlViewDidLoad)(id, SEL);
static void hook_tabCtrlViewDidLoad(id self, SEL _cmd) {
    orig_tabCtrlViewDidLoad(self, _cmd);
    SSLogTabVCs(self);
}

static void (*orig_tabCtrlViewDidAppear)(id, SEL, BOOL);
static void SSProbeChatVCs(NSString *tag);   // 前置声明（定义在探针段）
static void hook_tabCtrlViewDidAppear(id self, SEL _cmd, BOOL animated) {
    orig_tabCtrlViewDidAppear(self, _cmd, animated);
    SSLogTabVCs(self);

    // ★ v1.14.0：改回「延迟切换」（v1.10 实测会话列表完整）。
    //   v1.11~v1.13 的启动窗劫持会在数据未就绪时激活聊天页，列表只剩 3 条系统入口。
    //   这里先盖一层遮罩盖住广场首帧，等 App 启动流程走完（kMaskDelay 秒）再切到聊天页，
    //   切换完成后撤除遮罩 —— 视觉上就是"直接进聊天"，且不给 App 打乱节奏。
    __block id c = self;
    if (kDefaultToChat) {
        SSShowLaunchMask();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kMaskDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SSLogTabVCs(c);
            UIWindow *w = SSAppKeyWindow();          // 遮罩保持在最上层（App 可能又插了新视图）
            if (w && gLaunchMask) [w bringSubviewToFront:gLaunchMask];
            SSSelectChatTab(c);
            // 再确认一次（App 启动后段可能把 tab 拨回广场），然后撤遮罩
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                UITabBarController *tc = (UITabBarController *)c;
                if ([tc isKindOfClass:[UITabBarController class]] && tc.selectedIndex != SSChatTabIndex) {
                    SSLog(@"default_chat: recheck -> chat (cur=%ld)", (long)tc.selectedIndex);
                    SSSelectChatTab(c);
                }
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                    SSHideLaunchMask();
                });
            });
        });
    }

    static BOOL scheduled = NO;
    if (!scheduled && kDiag) {
        scheduled = YES;
        NSArray *times = @[@1.2, @2.5, @4.0, @6.0];
        for (NSNumber *t in times) {
            NSString *tag = [t stringValue];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(t.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                SSLogTabVCs(c);
                SSProbeChatVCs([NSString stringWithFormat:@"t%@", tag]);
                SSRunLayoutDump(tag);
            });
        }
    }
}

// 诊断：每次底部 tab 切换后 dump 一次视图树（用于对比「程序切」vs「手动点」）
static void (*orig_tabCtrlDidSelectVC)(id, SEL, UITabBarController *, UIViewController *);
static void hook_tabCtrlDidSelectVC(id self, SEL _cmd, UITabBarController *tbc, UIViewController *vc) {
    orig_tabCtrlDidSelectVC(self, _cmd, tbc, vc);
    NSInteger idx = tbc.selectedIndex;
    SSLog(@"didSelect: index=%ld (%@)", (long)idx, NSStringFromClass([vc class]));
    if (!kDiag) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SSRunLayoutDump([NSString stringWithFormat:@"after_sel_%ld", (long)idx]);
    });
}

#pragma mark - v1.12.0 会话列表加载链探针

// 找到 view 子树里第一个 UITableView
static UITableView *SSFindTableIn(UIView *v, int depth) {
    if (!v || depth > 40) return nil;
    if ([v isKindOfClass:[UITableView class]]) return (UITableView *)v;
    for (UIView *s in v.subviews) {
        UITableView *t = SSFindTableIn(s, depth + 1);
        if (t) return t;
    }
    return nil;
}

static NSString *SSRowSummary(UITableView *tv) {
    if (!tv) return @"table=-";
    NSInteger secs = [tv numberOfSections];
    NSMutableString *r = [NSMutableString string];
    NSInteger total = 0;
    for (NSInteger i = 0; i < secs && i < 5; i++) {
        NSInteger n = [tv numberOfRowsInSection:i];
        total += n;
        [r appendFormat:@"%ld,", (long)n];
    }
    return [NSString stringWithFormat:@"table=%@ sv=%lu secs=%ld rows=[%@] total=%ld off=%.0f",
            NSStringFromClass([tv class]), (unsigned long)tv.subviews.count,
            (long)secs, r, (long)total, tv.contentOffset.y];
}

// 打印一个 VC 的身份 + 其 view 里第一个 UITableView 的行数（判定「列表有没有行」）
// 注意：只在 view 已加载时读取，避免在非 view 方法里提前触发 loadView 扰动被观测对象。
static void SSLogVC(NSString *tag, id vc) {
    if (!kDiag) return;
    if (![vc isKindOfClass:[UIViewController class]]) { SSLog(@"[vc] %@ <not VC>", tag); return; }
    UIViewController *c = (UIViewController *)vc;
    if (![c isViewLoaded]) { SSLog(@"[vc] %@ %p %@ view=NOT_LOADED", tag, c, NSStringFromClass([c class])); return; }
    UIView *v = c.view;
    UITableView *tv = SSFindTableIn(v, 0);
    NSString *extra = @"";
    if ([NSStringFromClass([c class]) containsString:@"ChatList"] && tv) {
        extra = SSCellsSummary(tv);
    }
    CGRect vAbs = [v convertRect:v.bounds toView:nil];
    CGRect tAbs = tv ? [tv convertRect:tv.bounds toView:nil] : CGRectZero;
    SSLog(@"[vc] %@ %p %@ view=(%.0f,%.0f,%.0f,%.0f) viewAbsX=%.0f svc=%lu | %@%@ tableAbsX=%.0f tableAbsY=%.0f(tableF=%@)",
          tag, c, NSStringFromClass([c class]),
          v.frame.origin.x, v.frame.origin.y, v.frame.size.width, v.frame.size.height,
          vAbs.origin.x, (unsigned long)v.subviews.count, SSRowSummary(tv), extra,
          tAbs.origin.x, tAbs.origin.y, tv ? NSStringFromCGRect(tv.frame) : @"-");

    // 聊天页：把 pager 子树（含每个页容器）完整 dump 出来，看清内容到底挂在第几页。
    // 节流 1.5s，避免 VC 生命周期高频回调把日志刷爆。
    UIView *pager = SSPagerAncestor(v);
    if (pager) {
        // 紧凑一行：pager 的 offset/content 与每个页容器的 frame/绝对 x（每次都打）
        if ([pager isKindOfClass:[UIScrollView class]]) {
            UIScrollView *ps = (UIScrollView *)pager;
            NSMutableString *kids = [NSMutableString string];
            for (UIView *pg in pager.subviews) {
                CGRect ab = [pg convertRect:pg.bounds toView:nil];
                [kids appendFormat:@" [%@ f=%@ absx=%.0f sv=%lu]",
                 NSStringFromClass([pg class]), NSStringFromCGRect(pg.frame),
                 ab.origin.x, (unsigned long)pg.subviews.count];
            }
            SSLog(@"[vc]   pager off=%.0f content=%.0f n=%lu%@",
                  ps.contentOffset.x, ps.contentSize.width,
                  (unsigned long)pager.subviews.count, kids);
        }
        static NSTimeInterval lastDump = 0;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if (now - lastDump > 1.5) {
            lastDump = now;
            SSDumpSubtree(tag, pager);
        }
    }
}

// 保留最近一次出现过的聊天 Tab / 会话列表 VC，供定时探针复查（无需用户操作）
static __weak id gChatTabVC = nil;
static __weak id gChatListVC = nil;

// ---------------------------------------------------------------------------
// 自我修复（受守卫保护）：只有「聊天列表表被顶到屏幕外」时才动手。
// 判据：表格在窗口坐标系里的可视横向区间与 [0, winW] 无交集 → 说明它被顶出屏幕
//（典型成因：pager 页容器已在 x=430，而列表 VC 的 view 自身又带 430 偏移 → 双重偏移）。
// 健康状态下判据恒不成立 ⇒ 绝不会误伤。
// ---------------------------------------------------------------------------
static void SSHealChatListOffscreen(void) {
    if (!kHealPager || !gChatListVC) return;
    if (![gChatListVC isKindOfClass:[UIViewController class]]) return;
    UIViewController *c = (UIViewController *)gChatListVC;
    if (![c isViewLoaded]) return;
    UIView *v = c.view;
    UITableView *tv = SSFindTableIn(v, 0);
    if (!tv) return;

    CGFloat winW = [UIScreen mainScreen].bounds.size.width;
    CGRect tAbs = [tv convertRect:tv.bounds toView:nil];
    BOOL visible = (tAbs.origin.x < winW - 20.0) && (tAbs.origin.x + tAbs.size.width > 20.0);
    if (visible) return;

    SSLog(@"[heal] chat table OFFSCREEN absX=%.0f w=%.0f winW=%.0f viewAbsX=%.0f -> correcting",
          tAbs.origin.x, tAbs.size.width, winW, [v convertRect:v.bounds toView:nil].origin.x);

    UIView *sup = v.superview;
    if (sup) {
        CGFloat targetX = 0;
        if ([sup isKindOfClass:[UIScrollView class]]) {
            targetX = ((UIScrollView *)sup).contentOffset.x;   // 与视口槽对齐
        }
        CGRect f = v.frame;
        CGFloat oldX = f.origin.x;
        if (fabs(oldX - targetX) > 1.0) {
            f.origin.x = targetX;
            v.frame = f;
            SSLog(@"[heal]   listVC.view.x %.0f -> %.0f", oldX, targetX);
        }
    }

    // 兜底：把 pager 滚到「真正含这张表」的页
    UIView *pager = SSPagerAncestor(v);
    if (pager && [pager isKindOfClass:[UIScrollView class]]) {
        UIScrollView *ps = (UIScrollView *)pager;
        CGRect inPager = [tv convertRect:tv.bounds toView:pager];
        CGFloat want = inPager.origin.x;
        CGFloat maxOff = MAX(0.0, ps.contentSize.width - ps.bounds.size.width);
        want = MAX(0.0, MIN(want, maxOff));
        if (fabs(ps.contentOffset.x - want) > 1.0) {
            SSLog(@"[heal]   pager offset %.0f -> %.0f (want=%.0f max=%.0f)", ps.contentOffset.x, want, inPager.origin.x, maxOff);
            [ps setContentOffset:CGPointMake(want, ps.contentOffset.y) animated:NO];
        }
    }

    CGRect tAbs2 = [tv convertRect:tv.bounds toView:nil];
    SSLog(@"[heal]   after: table absX=%.0f viewAbsX=%.0f",
          tAbs2.origin.x, [v convertRect:v.bounds toView:nil].origin.x);
}

static void SSProbeChatVCs(NSString *tag) {
    SSHealChatListOffscreen();
    if (gChatTabVC)  SSLogVC([tag stringByAppendingString:@" tabVC"], gChatTabVC);
    if (gChatListVC) SSLogVC([tag stringByAppendingString:@" listVC"], gChatListVC);
}

// —— SOChatTabViewController（聊天 Tab 根 VC）——
static void (*orig_ctvc_viewDidLoad)(id, SEL);
static void hook_ctvc_viewDidLoad(id s, SEL c) { orig_ctvc_viewDidLoad(s, c); SSLogVC(@"SOChatTabVC viewDidLoad", s); }
static void (*orig_ctvc_viewWillAppear)(id, SEL, BOOL);
static void hook_ctvc_viewWillAppear(id s, SEL c, BOOL a) { orig_ctvc_viewWillAppear(s, c, a); SSLogVC(@"SOChatTabVC viewWillAppear", s); }
static void (*orig_ctvc_viewDidAppear)(id, SEL, BOOL);
static void hook_ctvc_viewDidAppear(id s, SEL c, BOOL a) { orig_ctvc_viewDidAppear(s, c, a); gChatTabVC = s; SSLogVC(@"SOChatTabVC viewDidAppear", s); }
static void (*orig_ctvc_viewWillDisappear)(id, SEL, BOOL);
static void hook_ctvc_viewWillDisappear(id s, SEL c, BOOL a) { orig_ctvc_viewWillDisappear(s, c, a); SSLogVC(@"SOChatTabVC viewWillDisappear", s); }
static void (*orig_ctvc_viewDidDisappear)(id, SEL, BOOL);
static void hook_ctvc_viewDidDisappear(id s, SEL c, BOOL a) { orig_ctvc_viewDidDisappear(s, c, a); SSLogVC(@"SOChatTabVC viewDidDisappear", s); }
static void (*orig_ctvc_changeToChatTab)(id, SEL);
static void hook_ctvc_changeToChatTab(id s, SEL c) { SSLogVC(@"SOChatTabVC changeToChatTab ->", s); orig_ctvc_changeToChatTab(s, c); }
static void (*orig_ctvc_clickChatTab)(id, SEL);
static void hook_ctvc_clickChatTab(id s, SEL c) { SSLogVC(@"SOChatTabVC clickChatTab ->", s); orig_ctvc_clickChatTab(s, c); }

// —— SOChatListViewController（会话列表 VC）——
static void (*orig_clvc_viewDidLoad)(id, SEL);
static void hook_clvc_viewDidLoad(id s, SEL c) { orig_clvc_viewDidLoad(s, c); SSLogVC(@"SOChatListVC viewDidLoad", s); }
static void (*orig_clvc_viewWillAppear)(id, SEL, BOOL);
static void hook_clvc_viewWillAppear(id s, SEL c, BOOL a) { orig_clvc_viewWillAppear(s, c, a); SSLogVC(@"SOChatListVC viewWillAppear", s); }
static void (*orig_clvc_viewDidAppear)(id, SEL, BOOL);
static void hook_clvc_viewDidAppear(id s, SEL c, BOOL a) {
    orig_clvc_viewDidAppear(s, c, a);
    gChatListVC = s;
    SSLogVC(@"SOChatListVC viewDidAppear", s);
    // 出现后 0.3s 复查一次：若表被顶到屏幕外，立刻拉回来
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SSHealChatListOffscreen();
    });
}
static void (*orig_clvc_viewWillDisappear)(id, SEL, BOOL);
static void hook_clvc_viewWillDisappear(id s, SEL c, BOOL a) { orig_clvc_viewWillDisappear(s, c, a); SSLogVC(@"SOChatListVC viewWillDisappear", s); }
static void (*orig_clvc_initData)(id, SEL);
static void hook_clvc_initData(id s, SEL c) { SSLogVC(@"SOChatListVC initData ->", s); orig_clvc_initData(s, c); SSLogVC(@"SOChatListVC initData <-", s); }
static void (*orig_clvc_loadConvList)(id, SEL);
static void hook_clvc_loadConvList(id s, SEL c) { SSLogVC(@"SOChatListVC _loadConversationList ->", s); orig_clvc_loadConvList(s, c); SSLogVC(@"SOChatListVC _loadConversationList <-", s); }
static void (*orig_clvc_updateTableView)(id, SEL);
static void hook_clvc_updateTableView(id s, SEL c) { orig_clvc_updateTableView(s, c); SSLogVC(@"SOChatListVC _updateTableView", s); }
static void (*orig_clvc_fetchConv)(id, SEL, NSInteger);
static void hook_clvc_fetchConv(id s, SEL c, NSInteger page) { SSLogVC([NSString stringWithFormat:@"SOChatListVC _fetchConversations page=%ld ->", (long)page], s); orig_clvc_fetchConv(s, c, page); SSLogVC(@"SOChatListVC _fetchConversations <-", s); }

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
        // v1.14.0 启动遮罩 + 延迟切换
        kMask           = SSFlag(@"mask",          YES);
        {
            id d = SSFlags()[@"mask_delay"];
            if (d) kMaskDelay = [d doubleValue];
        }
        // v1.13.0 自我修复（有守卫）。v1.14.0 起默认关闭：
        // 劫持已删除（它是列表异常的根因），而这个修复在 pager 过渡动画期间可能误判。
        kHealPager      = SSFlag(@"heal_pager",    NO);

        SSLog(@"=== SoulSlim v1.14.0 loaded (pid=%d) ===", getpid());
        SSLog(@"flags: planet=%d publish=%d relayout=%d default_chat=%d topfunc=%d aigc=%d emoji=%d diag=%d | aigc_get=%d aigc_set=%d aigc_hide=%d aigc_action=%d | mask=%d mask_delay=%.1f | heal=%d",
              kHidePlanet, kHidePublish, kRelayoutTabBar, kDefaultToChat,
              kHideTopFunc, kHideAIGCBtn, kHideEmojiAssoc, kDiag,
              kAigcGet, kAigcSet, kAigcHide, kAigcAction,
              kMask, kMaskDelay, kHealPager);

        Class tabBar = SSClass(@"SOTabBar");
        SSHook(tabBar, @"_setupTabBarLottieItems", (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
        SSHook(tabBar, @"layoutSubviews",          (IMP)&hook_tabBarLayoutSubviews,     (IMP *)&orig_tabBarLayoutSubviews);

        SSHook(SSClass(@"NewTabBarController"), @"viewDidLoad",
               (IMP)&hook_tabCtrlViewDidLoad, (IMP *)&orig_tabCtrlViewDidLoad);
        SSHook(SSClass(@"NewTabBarController"), @"viewDidAppear:",
               (IMP)&hook_tabCtrlViewDidAppear, (IMP *)&orig_tabCtrlViewDidAppear);
        SSHook(SSClass(@"NewTabBarController"), @"tabBarController:didSelectViewController:",
               (IMP)&hook_tabCtrlDidSelectVC, (IMP *)&orig_tabCtrlDidSelectVC);
        // 注：v1.14.0 起不再劫持 selectTabWithType: / setSelectedIndex:
        //     （启动窗劫持会把会话列表打残，见文件头说明）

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

        // ---- v1.12.0：会话列表加载链探针 ----
        Class ctvc = SSClass(@"SOChatTabViewController");
        SSHook(ctvc, @"viewDidLoad",          (IMP)&hook_ctvc_viewDidLoad,          (IMP *)&orig_ctvc_viewDidLoad);
        SSHook(ctvc, @"viewWillAppear:",      (IMP)&hook_ctvc_viewWillAppear,      (IMP *)&orig_ctvc_viewWillAppear);
        SSHook(ctvc, @"viewDidAppear:",       (IMP)&hook_ctvc_viewDidAppear,       (IMP *)&orig_ctvc_viewDidAppear);
        SSHook(ctvc, @"viewWillDisappear:",   (IMP)&hook_ctvc_viewWillDisappear,   (IMP *)&orig_ctvc_viewWillDisappear);
        SSHook(ctvc, @"viewDidDisappear:",    (IMP)&hook_ctvc_viewDidDisappear,    (IMP *)&orig_ctvc_viewDidDisappear);
        SSHook(ctvc, @"changeToChatTab",      (IMP)&hook_ctvc_changeToChatTab,     (IMP *)&orig_ctvc_changeToChatTab);
        SSHook(ctvc, @"clickChatTab",         (IMP)&hook_ctvc_clickChatTab,        (IMP *)&orig_ctvc_clickChatTab);

        Class clvc = SSClass(@"SOChatListViewController");
        SSHook(clvc, @"viewDidLoad",          (IMP)&hook_clvc_viewDidLoad,         (IMP *)&orig_clvc_viewDidLoad);
        SSHook(clvc, @"viewWillAppear:",      (IMP)&hook_clvc_viewWillAppear,      (IMP *)&orig_clvc_viewWillAppear);
        SSHook(clvc, @"viewDidAppear:",       (IMP)&hook_clvc_viewDidAppear,       (IMP *)&orig_clvc_viewDidAppear);
        SSHook(clvc, @"viewWillDisappear:",   (IMP)&hook_clvc_viewWillDisappear,   (IMP *)&orig_clvc_viewWillDisappear);
        SSHook(clvc, @"initData",             (IMP)&hook_clvc_initData,            (IMP *)&orig_clvc_initData);
        SSHook(clvc, @"_loadConversationList",(IMP)&hook_clvc_loadConvList,        (IMP *)&orig_clvc_loadConvList);
        SSHook(clvc, @"_updateTableView",     (IMP)&hook_clvc_updateTableView,     (IMP *)&orig_clvc_updateTableView);
        SSHook(clvc, @"_fetchConversationsWithPageIndex:", (IMP)&hook_clvc_fetchConv, (IMP *)&orig_clvc_fetchConv);
    }
}
