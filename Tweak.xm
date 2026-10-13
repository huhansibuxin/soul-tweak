// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.26.0 (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  ── v1.26.0：手势收窄到「中间格」+ 删除 hitTest 夺回 —— 根治「三格全点不动 / 穿透」──
//    v1.25.0 设备日志实锤：`[tap] MID hit` + `switch to CHAT tab` 大量打印，且落点
//    (134,14)/(137,7)/(141,9)（广场侧）与 (235,33)/(287,21)（自己侧）**全被判成 MID**
//    ⇒ 中间判定 0.20W（±86pt）太宽，把左右两格一起吞进「中间」；又因 tap 手势挂在整个
//    bar 且 cancelsTouchesInView=YES ⇒ 左右两格触摸被一并取消、还都去切了聊天
//    ⇒ 老板实机「点哪都点不动（全穿到聊天）」。
//    修法：
//      · 抽 `SSIsMidZone()`：**只覆盖中间格**（±0.115W，屏宽 428 时 ≈165~263，
//        对齐聊天按钮 {174,1,82,48}）；左右两格彻底不在判定内。
//      · 给 tap 手势加 delegate `gestureRecognizerShouldBegin:`：只在中间格返回 YES；
//        左右两格返回 NO ⇒ 手势根本不启动 ⇒ 触摸原样交给系统原生按钮 ⇒ 广场/自己能点。
//      · **删除 hitTest 夺回分支**：v1.24 已证明「把命中还给按钮」对原生选中无用，
//        却是「穿透」的纯副作用来源（点别处也被改道）⇒ 中间格改由 tap 手势切 tab，
//        hitTest 只保留只读诊断。
//    保留：v1.24 位置守护、v1.23 掐长按手势、v1.22 硬屏蔽 + 复活守护。
//
//  ── v1.25.0：改为「主动切 tab」—— 根治「中间聊天按钮点不动 / 穿透」──
//    v1.24 设备日志实锤三条（推翻了前几版的两个假设）：
//      ① `TAKE-BACK` **打了 34 次**、`chat=UITabBarButton cf={{174,1},{82,48}} ctr=1`
//         ⇒ 命中夺回**其实已经生效**（mid 的命中确实还给了聊天按钮）；
//      ② 但老板实机**仍然点不动** ⇒ **UITabBar 的选中根本不看 hitTest 返回的是哪个按钮**
//         （SOTabBar 方法表里没有 hitTest / touchesEnded / pointInside 重写，拦截在更下层）
//         —— 「把命中还给按钮」这条路走到头也是无用功；
//      ③ `frame guard` **一次都没打印** ⇒ Soul 从没动过按钮 center ⇒
//         「按钮被挪走 ⇒ 中间点不动」这个假设**也是错的**（v1.24 的位置守护方向跑偏）。
//    修法（不依赖 Soul 任何内部机制）：
//      · 给 bar 装一个 `UITapGestureRecognizer`（手势识别器不看 hitTest 返回值，Soul 拦不住），
//        落点在中间区 ⇒ 直接调 App 自己的切 tab API：
//        `-[NewTabBarController selectTabWithType:isUpload:withExtension:]`（type 4 = 聊天），
//        VC 取 `bar.tabbarViewController`，兜底从 window 里找 NewTabBarController。
//      · `cancelsTouchesInView = YES`：由我们接管中间区点击，避免 Soul 抢去当「发布」。
//      · hitTest 中间区判定放宽（y 覆盖凸起 ±30、x 放宽到 0.20W），保证 touch 落进 bar 子树。
//    保留：v1.24 位置守护 + hitTest 夺回（无害）、v1.23 掐长按手势、v1.22 硬屏蔽 + 复活守护。
//
//  ── v1.24.0：位置守护（KVO 盯 center.x）—— 根治「刷新态后中间点不动 / 聊天字消失」──
//    v1.23 设备日志实锤：`hitTest MID` 从未打印过 TAKE-BACK，即**夺回分支一次没进**
//    （chat=null 或 contains=false）；而 dump[refresh]/[+0.5s]/[+1.4s] 三次快照底栏**都正常**
//    （BTN[3] label=聊天、frame={174,1,82,48}、hid=0），且 [refresh+1.4s] 之后日志又冒出一次
//    `hide publish button (idx2)` ⇒ **Soul 在 1.4s 之后还有异步重布局**，把我们已经摆到
//    1/6 · 1/2 · 5/6 的按钮/图标覆盖回原位：
//      · 按钮被挪走 ⇒ 中间没按钮 ⇒ 点不动、「聊天」两字跑到别处（用户看到「字不见」）；
//      · 图标留在新位、文字被挪走 ⇒ 文字与图标错位。
//    仅在 0.5s / 1.4s 各纠一次**够不着**更晚的动作（上一版正因此一直没修好）。
//    修法：
//      ① 新增 SSFrameGuard（KVO 盯 center.x，单例观察者 + 关联对象去重）：谁来改、何时改，
//         一旦偏离目标即刻拨回；拨回后位置已对 ⇒ 自动收敛，不会死循环（规避 v1.17.1 教训）。
//         挂了「广场/聊天/自己」三个按钮 + 对应三个图标。
//      ② hitTest 夺回改为**几何判定**（|x-0.5W| 而非依赖按钮当前 frame，frame 可能已被挪走），
//         并把聊天按钮识别加**序号兜底**（btns[3]），保证 chat 永不为 nil；找不到也**绝不返回 nil**
//         （返回 nil 会穿透到内容层 —— 老板实测「点中间又穿透回聊天界面」）。
//      ③ 刷新态后的异步纠正点由 0.5/1.4s 扩到 0.5/1.4/3/6s，覆盖 Soul 的更晚动作。
//    v1.22 的硬屏蔽 + 复活守护、v1.23 的掐长按手势全部保留。
//
//  ── v1.23.0：命中夺回 —— 根治「中间聊天点不动 / 长按弹发帖」──
//    v1.22 日志实锤：点击底栏中间时，SOTabBar 的 hitTest:withEvent: 返回的是
//    **SOTabBar 自身**（甚至 nil），而不是聊天按钮（启动早期曾返回 UITabBarButton，之后变了）：
//      hitTest mid p=(220,28) -> UITabBarButton        （启动早期，正常）
//      hitTest mid p=(214,23) -> (nil)                 （之后：点击被完全吃掉）
//      hitTest mid p=(217,22) -> SOTabBar              （命中 bar 自己，不是按钮）
//    即 Soul 把中间区域（原「发布」凸起按钮处）的命中交给了 bar 自身处理 ⇒
//    点击落到 bar（不切 tab ⇒ 聊天点不动）、长按也落到 bar（触发发帖逻辑 ⇒ 弹发帖，
//    与刷新态无关 —— 老板实测「没进刷新态长按中间也弹」正印证）。
//    隐藏子按钮根本拦不住，因为 Soul 压根不走子按钮。
//    修法：hook SOTabBar 的 hitTest:withEvent:，把落在**聊天按钮 frame 内**的命中
//    强制还给聊天按钮（其它区域一律原样返回）；并掐掉 bar 自身的长按手势。
//    ⚠️ 与 v1.19 被否决的「返回 nil 穿透」方向相反：这里是「夺回命中」，只覆盖
//       聊天按钮自己的矩形，不会误伤私聊页/右侧。
//    另：v1.22 的硬屏蔽（SSHardKillView）+ KVO 复活守护保留（防「发布」异步复活期可交互）。
//
//  ── v1.21.0：修「自己 文字/头像错位（userItem 从未记到槽位）+ 刷新态聊天点不动」──
//   日志实锤（bar 宽 430，5 等分 unit=86）：
//     · userItem（自己头像容器 30×30）在 `icon slot:` 系列日志里**从未出现** ⇒ slot=(null) ⇒
//       SSRelayoutTabBarIcons 对未记录者一律 continue，头像永远留在原始 0.9W=387.5，
//       而「自己」按钮已在 5/6=358.33 ⇒ 文字/头像错位。
//       真因：userItem 由 _setupTabBarUserItem 创建，**晚于 _setupTabBarLottieItems**；
//       而槽位只在 _setupTabBarLottieItems 里记一次（字典非空后 layoutSubviews 也不再补记）
//       ⇒ userItem 永远漏记。
//       修法：① SSRecordIconSlots 改为「逐步补记」——对**尚未记录**的 outlet，仅当位置仍接近
//              该槽位原始中心时才记录（避免把已被挪动的图标记错）；layoutSubviews 每次都调它。
//             ② 另对 userItem 加语义兜底：名字唯一 = 自己头像容器，固定 slot4。
//     · 刷新态「聊天点不动 / 文字不见」：dump[refresh] 显示**那一刻**按钮位置
//       (71.7 / 215 / 358.3) 与文字(广场/聊天/自己) 全都正常 ⇒ **坏发生在刷新态之后**
//       （Soul 在刷新态后续还会继续改底栏）。本轮动作：
//         ① 刷新态后 0.5s / 1.4s **异步**再重排一次，把 Soul 后续改动纠回来
//            （异步脱离当前 layout 时序 + 重排内部「位置已对则不改」的收敛判断 ⇒ 不会死循环）；
//         ② dump 增加 bar.superview 子树 —— 此前只 dump SOTabBar 自己，
//            看不到「tab bar 之外」是否有浮层盖住底栏（这很可能才是点不动的真凶）。
//
//  ── v1.20.0：修两个「改了多次都没对」的底栏硬伤（均由 v1.19 设备日志实锤）──
//   日志数据（bar 宽 430，5 等分每格 86）：
//     · 本机是 B 分支：firstItem=slot0(星球)、secondItem=slot1(广场)、fourthItem=slot3(聊天)，
//       partyItem_* 全是 nil。
//     · 坑1「自己 文字与头像错位」：v1.19 重写 kIconOutlets 时把 **userItem（自己头像容器 30×30）漏了**，
//       它一直留在原始 0.9W=387.5 不动；而「自己」UITabBarButton（含文字）已被移到 5/6=358.33
//       ⇒ 文字在 358、头像在 387，错位。修法：把 userItem 纳入图标重排（slot4 → 5/6）。
//     · 坑2「广场滑到刷新态后，正中聊天点不动」：dump 显示 bar 的**直系**非按钮子视图 ui 都已是 0，
//       只剩三个按钮 ui=1 —— 却仍点不动 ⇒ **吃触摸的是「深层」子视图**（装饰容器的孙辈），
//       而 v1.19 的 SSNeutralizeDecor 只关了「直系」一层，够不着深层。
//       修法：把去交互改成**递归**（关 bar 整棵树里所有非按钮视图的 ui），触摸必然落到按钮；
//       另补：隐藏位于正中(±30px)的 SOTabAnimatedImageView（发布凸起大图 46×46，位于 0.5W，
//       刷新态若被 Soul 放出会正好压住被移到正中的「聊天」按钮 ⇒ 点不动）。
//     · 另加下钻 dump：把每个 UITabBarButton 内部 label/文字 打进日志，定位「聊天文字不见」。
//
//  ── v1.19.0：删掉 hitTest 穿透（会误伤）→ 改「装饰去交互」真修点击 + 广场图标按槽位恢复 ──
//   老板实测 v1.18 的 hitTest:withEvent: 兜底方向错了：它把「落点在某 tab 按钮框内」的触摸
//   一律改判给该按钮，结果①私聊页点聊天栏中间会跳回聊天列表；②点右侧某处会触发「自己」。
//   设备日志实锤：`hitTest guard: decoration intercepted, redirect to tab button 4/3`。
//   ⇒ 本版**彻底删除 hitTest**，改用只碰属性、不碰 frame、不 hook 业务方法的真修法：
//     · SOTabBar 是 UITabBar 子类，点击由原生 UITabBarButton 处理；其余直系子视图
//       （Lottie 图标 / 发布图 / 背景图）都是装饰（无一实现手势，addTouchActionType 只打点），
//       把它们一律 userInteractionEnabled=NO ⇒ 触摸自然落到按钮，且绝不误伤 tab bar 之外的视图。
//     · 三个可见按钮（广场/聊天/自己）保持 userInteractionEnabled=YES。
//   刷新态：不再调用任何会触发 layout 的重排（v1.17.1 的死循环教训），只「setCenter + 关交互」。
//   广场图标：按「图标原始槽位」而非 outlet 名字决定移动/隐藏（不同 AB 分支同名 outlet 槽位不同）；
//     并在 _setupTabBarLottieItems 之后记录原始槽位。另加一次性层级 dump（diag）便于定位图标去向。
//
//  ── v1.18.0：修正闪退真因（id vs BOOL 签名）+ hitTest 兜底 + 快捷条高度归零 ──
//   闪退真因（.ips 实锤，不再是猜测）：
//     v1.17.x 为修「广场滑到刷新态后正中聊天点不动」，hook 了
//     -[SOTabBar updateTabbarSquareUploadView:]。该方法真实签名第 3 参是 **BOOL**
//     （- (void)updateTabbarSquareUploadView:(BOOL)x），v1.17.x 却误声明成 (id)。
//     ARC 会对 `id` 入参做 objc_retain，而调用方传进来的是 BOOL 值 1
//     ⇒ objc_retain(0x1) ⇒ EXC_BAD_ACCESS 段错误（连崩，无 CrashReporter 之外的表象）。
//     崩溃栈：objc_retain ← objc_storeStrong ← SoulSlim.dylib hook_updateSquareUploadView。
//     ⇒ 教训：私有方法第 3 参是标量(BOOL/NSInteger)时，**绝不能写成 id**。
//   修法：① 该 hook 用**正确的 BOOL 签名**保留 —— 跑完原实现后把刷新图标挪到广场那格
//          （1/6 最左，老板要求）并禁其触摸；位置只挪一次（守卫），不会与 layout 互相触发。
//         ② 另加 SOTabBar 的 hitTest:withEvent: 兜底（用 class_addMethod 只加到它自己、
//            绝不污染 UIView）：触摸若被「非按钮」的装饰子视图命中、但落点在某个可见 tab
//            按钮框内，就改判给该按钮 ⇒ 任何浮层都抢不走触摸。
//   反汇编确认：-updateTabbarSquareUploadView: 末尾只做 [secondItem_upload play]（放 Lottie），
//     **完全不触发 layout**，所以刷新图标只能靠上面这个入口纠正（layout 路径够不着它）。
//   另：快捷功能条 SAKeyboardTopFuncListView（实测自身有 height==44 的 MASLayoutConstraint）
//     之前只把 cell 淡出、留了条空白横条 → 本版把它的高度约束 constant 置 0 真正收掉，
//     并关掉它自身触摸，保证下面的聊天输入框点得动。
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

// 彻底屏蔽一个视图：除隐藏外，把「自身 + 整棵子树」的一切交互能力都拆掉
// （UIControl.enabled / 全部手势识别器 / userInteractionEnabled）。
//
// 为什么单纯 hidden 不够（v1.21 实测）：Soul 在「广场→刷新态」之后会用一次异步 layout
// 把中间的「发布」按钮重新 setHidden:NO；从它复活到我们下一次纠正之间的窗口里，
// 它仍能被点、能被长按 —— 这正是「中间长按弹出已被屏蔽的发帖」的来源。
// 把手势 / enabled 也一并拆掉后，即便它复活也不再有交互能力。
static void SSHardKillView(UIView *v) {
    if (!v) return;
    if ([v isKindOfClass:[UIControl class]]) ((UIControl *)v).enabled = NO;
    for (UIGestureRecognizer *g in v.gestureRecognizers) g.enabled = NO;
    v.userInteractionEnabled = NO;
    v.alpha  = 0.0;
    v.hidden = YES;
    for (UIView *sv in v.subviews) SSHardKillView(sv);
}

// ---- 复活守护（事件驱动，零轮询）---------------------------------------------
// 用 KVO 盯住「发布 / 星球」两个控件的 hidden：一旦被 Soul 改回 NO，立即再硬杀一次。
// 观察者用单例且永不释放 ⇒ 满足 KVO「观察者 dealloc 前必须移除」的约束（不会崩）；
// 被观察控件销毁时其观察信息一并失效，也不会有问题。
@interface SSAntiReviveGuard : NSObject
@end
@implementation SSAntiReviveGuard
- (void)observeValueForKeyPath:(NSString *)kp ofObject:(id)obj
                        change:(NSDictionary *)ch context:(void *)ctx {
    if (![obj isKindOfClass:[UIView class]]) return;
    UIView *v = (UIView *)obj;
    if (!v.hidden) {                 // 被重新显示 → 立刻再杀（再杀会把 hidden 设回 YES，
        static int gRevives = 0;     //   下次回调进来 hidden 已 YES，天然不会递归）
        if (gRevives < 30) { gRevives++; SSLog(@"revive guard: %@ hidden->NO, re-kill", NSStringFromClass([v class])); }
        SSHardKillView(v);
    }
}
@end

static SSAntiReviveGuard *gReviveGuard = nil;
static void SSGuardAgainstRevive(UIView *v) {
    if (!v) return;
    static const void *kGuardKey = &kGuardKey;
    if (objc_getAssociatedObject(v, kGuardKey)) return;   // 已守护 → 不重复注册
    if (!gReviveGuard) gReviveGuard = [SSAntiReviveGuard new];
    objc_setAssociatedObject(v, kGuardKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [v addObserver:gReviveGuard forKeyPath:@"hidden"
           options:NSKeyValueObservingOptionNew
           context:NULL];
}

// ---- 位置守护（KVO 盯 center.x，事件驱动、零轮询）--------------------------------
// 真因（v1.23 设备日志 + 老板实测）：dump[refresh] / [+0.5s] / [+1.4s] 三次快照底栏都正常，
// 但 [refresh+1.4s] 之后日志里又冒出一次 `hide publish button (idx2)` —— 说明 **Soul 在刷新态
// 之后还会异步重新布局 tab 按钮 / 图标**，把我们已经摆到 1/6 · 1/2 · 5/6 的位置覆盖回原位：
//   · 按钮被挪走 ⇒ 中间没按钮 ⇒ 点不动、「聊天」两字跑到别处（用户看到「字不见」）；
//   · 图标留在新位、文字被挪走 ⇒ 图标与文字错位。
// 仅在 0.5s / 1.4s 各纠一次**够不着**更晚的动作。改用 KVO 盯住每个目标视图的 center：
// 一旦偏离目标即刻拨回。拨回后位置已对，下次回调 |Δ|<=1 不再动 ⇒ 自动收敛，不会死循环
// （规避 v1.17.1「改 frame 触发 layout 再改」的死循环教训）。
static NSMutableDictionary<NSString *, NSNumber *> *gGuardTargetX = nil;

@interface SSFrameGuard : NSObject
@end
@implementation SSFrameGuard
- (void)observeValueForKeyPath:(NSString *)kp ofObject:(id)obj
                        change:(NSDictionary *)ch context:(void *)ctx {
    if (![obj isKindOfClass:[UIView class]]) return;
    UIView *v = (UIView *)obj;
    if (v.hidden || v.alpha < 0.01) return;
    NSNumber *tn = gGuardTargetX[[NSString stringWithFormat:@"%p", v]];
    if (!tn) return;
    CGFloat tx = tn.doubleValue, cx = v.center.x;
    if (fabs(cx - tx) > 1.0) {
        static int gFixedFrames = 0;
        if (gFixedFrames < 60) { gFixedFrames++;
            SSLog(@"frame guard: %@ cx %.0f -> %.0f", NSStringFromClass([v class]), cx, tx); }
        CGPoint c = v.center; c.x = tx; v.center = c;
    }
}
@end

static SSFrameGuard *gFrameGuard = nil;
static void SSGuardFrame(UIView *v, CGFloat tx) {
    if (!v) return;
    static const void *kFrameGuardKey = &kFrameGuardKey;
    if (objc_getAssociatedObject(v, kFrameGuardKey)) {
        gGuardTargetX[[NSString stringWithFormat:@"%p", v]] = @(tx);   // 目标可能因屏宽变化更新
        return;
    }
    if (!gFrameGuard)   gFrameGuard = [SSFrameGuard new];
    if (!gGuardTargetX) gGuardTargetX = [NSMutableDictionary dictionary];
    gGuardTargetX[[NSString stringWithFormat:@"%p", v]] = @(tx);
    objc_setAssociatedObject(v, kFrameGuardKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [v addObserver:gFrameGuard forKeyPath:@"center"
           options:NSKeyValueObservingOptionNew context:NULL];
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

// 找到「聊天」按钮（按文案；聊天 label 恒为「聊天」，不像广场会变「刷新」）。
// 命中重定向要频繁调用，故用 gChatBtn 缓存（weak，重建时自动失效并回落查找）。
static UIView *gChatBtn = nil;
static UIView *SSFindChatButton(UIView *barV) {
    NSArray<UIView *> *btns = SSOrderedTabBarButtons(barV);
    for (UIView *b in btns) {
        NSString *lab = SSButtonLabelText(b);
        if ([lab isEqualToString:@"聊天"]) return b;
    }
    // 序号兜底（不依赖文案）：设备 dump 铁证 —— UITabBarButton[3] 即「聊天」。
    // 文案比较在极端时机可能取不到 text（label 尚未建好 / 被临时清空），兜底可保证
    // 夺回逻辑永远拿得到按钮，不会因 chat=nil 而静默失效。
    if (btns.count >= 4) return btns[3];
    return nil;
}
static UIView *SSChatButton(UIView *barV) {
    if (gChatBtn && gChatBtn.superview == barV) return gChatBtn;
    gChatBtn = SSFindChatButton(barV);
    return gChatBtn;
}

// Soul 会把中间区域（原「发布」凸起按钮处）的触摸命中交给 SOTabBar 自身处理
// （由 v1.22 日志实锤：点击中间时 hitTest 返回 SOTabBar / nil，而非聊天按钮）⇒
// 点击被 bar 吃掉（聊天点不动）、长按被 bar 吃掉（长按弹出发帖）。
// 这里把落在「聊天按钮 frame 内」的命中强制还给聊天按钮。
// ⚠️ 与被否决的「返回 nil 穿透」方向相反：这是「夺回命中」，只覆盖聊天按钮自己的矩形，
//    其它任何区域一律原样返回，不会误伤私聊页/右侧。
static void SSKillBarLongPress(UIView *barV) {
    for (UIGestureRecognizer *g in barV.gestureRecognizers) {
        if ([g isKindOfClass:[UILongPressGestureRecognizer class]] ||
            [NSStringFromClass([g class]) rangeOfString:@"LongPress"].location != NSNotFound) {
            if (g.enabled) { g.enabled = NO; SSLog(@"bar: disable long-press recognizer %@", NSStringFromClass([g class])); }
        }
    }
}

#pragma mark - 主动切「聊天」tab（v1.25.0 正解）

// v1.24 设备日志实锤（决定性的三条）：
//   · `TAKE-BACK` 打了 34 次、`chat=UITabBarButton cf={{174,1},{82,48}} ctr=1`
//     ⇒ **命中夺回其实已经生效**（把 mid 的命中成功还给了聊天按钮）；
//   · 但老板实机**仍然点不动** ⇒ **UITabBar 的选中根本不看 hitTest 返回的是哪个按钮**
//     （SOTabBar 方法表里没有 hitTest / touchesEnded / pointInside 重写，拦截在更下层）；
//   · `frame guard` **一次都没打印** ⇒ Soul 从没动过按钮 center ⇒
//     「按钮被挪走 ⇒ 中间点不动」这个假设**也是错的**（v1.24 的位置守护方向跑偏了）。
// ⇒ 结论：**「把命中还给按钮」这条路走到头也是无用功**，必须**主动切 tab**。
// 做法：给 bar 装一个 tap 手势（手势识别器不看 hitTest 返回值、Soul 也拦不住），
// 落点在中间区就直接调用 App 自己的切 tab API（NewTabBarController 的
// selectTabWithType:isUpload:withExtension:，type 4 = 聊天）。
// 中间区判定：**只覆盖「聊天」那一格**（±0.115W，屏宽 428 时 ≈ 165~263，
// 与聊天按钮 {174,1,82,48} 对齐）。⚠️ 绝不能放宽到 0.20W —— 那会把左（广场）
// 右（自己）两格一起吞进「中间」，配合手势 cancelsTouchesInView 会让点哪都切聊天
// （v1.25.0 的 bug：三格全点不动）。左右两格必须完全放行给系统原生按钮。
static BOOL SSIsMidZone(UIView *barV, CGPoint p) {
    if (!barV) return NO;
    CGFloat W = barV.bounds.size.width, H = barV.bounds.size.height;
    if (W <= 1.0) return NO;
    if (fabs(p.x - W / 2.0) > W * 0.115) return NO;   // 横向：仅中间格
    if (p.y < -24.0 || p.y > H + 8.0) return NO;      // 纵向：底栏范围（含上方小幅凸起）
    return YES;
}

static void SSSwitchToChatTab(UIView *barV) {
    SEL sel = NSSelectorFromString(@"selectTabWithType:isUpload:withExtension:");
    id tvc = SSCall0(barV, @"tabbarViewController");      // SOTabBar 自带该指针
    if (!tvc || ![tvc respondsToSelector:sel]) {          // 兜底：从 window 里找
        UIViewController *root = barV.window.rootViewController;
        if ([root isKindOfClass:NSClassFromString(@"NewTabBarController")]) tvc = root;
        else {
            for (UIViewController *c in root.childViewControllers) {
                if ([c isKindOfClass:NSClassFromString(@"NewTabBarController")]) { tvc = c; break; }
            }
        }
    }
    if (tvc && [tvc respondsToSelector:sel]) {
        typedef void (*SSSelTabFn)(id, SEL, NSInteger, BOOL, id);
        ((SSSelTabFn)objc_msgSend)(tvc, sel, 4 /* = SSChatTabType，见后文常量 */, NO, nil);
        SSLog(@"[tap] switch to CHAT tab via %@", NSStringFromClass([tvc class]));
    } else {
        SSLog(@"[tap] switch to CHAT tab FAILED (tvc=%@)", tvc ? NSStringFromClass([tvc class]) : @"nil");
    }
}

@interface SSTabBarTapHandler : NSObject <UIGestureRecognizerDelegate>
@end
@implementation SSTabBarTapHandler
// ⚠️ 关键：手势只在**中间格**识别。左右两格（广场/自己）返回 NO ⇒ 手势根本不
//    启动 ⇒ 触摸原样交给系统原生按钮 ⇒ 广场/自己能点。
//    （v1.25.0 的 bug：没有这个方法，手势整个 bar 都识别 + cancelsTouchesInView=YES，
//     于是左右两格的触摸被一起吞掉、还都去切了聊天 ⇒「点哪都点不动、还全穿到聊天」。）
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)g {
    UIView *bar = g.view;
    if (!bar) return NO;
    return SSIsMidZone(bar, [g locationInView:bar]);
}
- (void)onTap:(UITapGestureRecognizer *)g {
    UIView *bar = g.view;
    if (!bar) return;
    CGPoint p = [g locationInView:bar];
    if (SSIsMidZone(bar, p)) {
        SSLog(@"[tap] MID hit at (%.0f,%.0f)", p.x, p.y);
        SSSwitchToChatTab(bar);
    }
}
@end

static void SSInstallTapGesture(UIView *barV) {
    if (!barV) return;
    static const void *kTapInstalledKey = &kTapInstalledKey;
    if (objc_getAssociatedObject(barV, kTapInstalledKey)) return;
    objc_setAssociatedObject(barV, kTapInstalledKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    static SSTabBarTapHandler *h = nil;
    if (!h) h = [SSTabBarTapHandler new];
    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:h action:@selector(onTap:)];
    tap.delegate = h;                 // ⚠️ 只在中间格识别（见 gestureRecognizerShouldBegin:），
                                      //    左右两格放行给系统原生按钮
    tap.cancelsTouchesInView = YES;   // 仅对中间格生效：由我们接管中间点击 ⇒ 切到聊天
    tap.delaysTouchesEnded   = NO;
    [barV addGestureRecognizer:tap];
    SSLog(@"install tap gesture on tab bar (主动切聊天)");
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
            SSHardKillView(b);               // 硬屏蔽：复活也不再有交互能力
            SSGuardAgainstRevive(b);         // 复活即刻再杀
        }
        if (kHidePublish) {
            UIView *b = btns[2];
            if (!b.hidden) SSLog(@"hide publish button (idx2)");
            SSHardKillView(b);
            SSGuardAgainstRevive(b);
        }
    } else {
        CGFloat barCenterX = barV.bounds.size.width / 2.0;
        for (UIView *sv in btns) {
            NSString *lab = SSButtonLabelText(sv);
            if (kHidePlanet && lab && [lab isEqualToString:@"星球"]) {
                SSHideView(sv); continue;
            }
            if (kHidePublish && (lab == nil || lab.length == 0) &&
                fabs(sv.center.x - barCenterX) < 60.0) {
                SSHideView(sv); continue;
            }
        }
    }

    // ⚠️ 这里**只**藏「发布」自己的两张图（publishItem / publishImgView，正中凸起按钮）。
    // 切勿再按名字藏 firstItem_*/secondItem_* 这些 Lottie 图标 —— Soul 有 AB 分支，
    // 同名 outlet 在别的分支里可能是「广场」图标，盲藏会把广场图标干掉（老板实测：只剩文字）。
    // 图标（哪个藏、哪个挪）一律由 SSRelayoutTabBarIcons 按「原始槽位」决定。
    if (kHidePublish) {
        // publishItem / publishImgView 才是中间「发布」凸起按钮的真身
        // （dump 里 UITabBarButton[idx2] 是空壳、无子视图）——它同样会被 Soul 异步复活，
        // 一样硬屏蔽 + 挂复活守护。
        UIView *pi = (UIView *)SSCall0(bar, @"publishItem");
        UIView *pv = (UIView *)SSCall0(bar, @"publishImgView");
        if ([pi isKindOfClass:[UIView class]]) { SSHardKillView(pi); SSGuardAgainstRevive(pi); }
        if ([pv isKindOfClass:[UIView class]]) { SSHardKillView(pv); SSGuardAgainstRevive(pv); }
    }
}

#pragma mark - 底部栏：重排（广场1/6 · 聊天1/2 · 自己5/6）

// 关键：**按「图标原始槽位」决定去向，而不是按 outlet 名字** —— Soul 有 AB 分支，
// 不同分支同名 outlet 落不同槽位（例：secondItem 在 A 分支 = 槽2「发布」，B 分支 = 槽1「广场」）。
// 槽位才是语义：槽1=广场、槽3=聊天、槽4=自己、槽0=星球、槽2=发布。
// 槽位在 _setupTabBarLottieItems 之后、图标仍处于原始位置时记录。
static NSMutableDictionary<NSString *, NSNumber *> *gOutletSlot = nil;   // outlet 名 -> 槽位(0..4)

static const char *kIconOutlets[] = {
    "firstItem_select",  "firstItem_unselect",
    "partyItem_select",  "partyItem_unselect",
    "secondItem_select", "secondItem_unselect", "secondItem_upload",
    "fourthItem_select", "fourthItem_unselect",
    "userItem",          // 自己头像容器（30×30，原始槽4 = 0.9W）—— v1.19 曾漏掉，导致文字/头像错位
};
static const int kIconOutletCount = 10;

// _createLottie...:widthScale: 里 center.x = widthScale * 屏宽/5 - 1，widthScale = 槽位 + 0.5。
static int SSSlotOfCenterX(CGFloat cx, CGFloat unit) {
    if (unit <= 1.0) return -1;
    int slot = (int)floor((cx + 1.0) / unit);
    if (slot < 0) slot = 0;
    if (slot > 4) slot = 4;
    return slot;
}

static void SSRecordIconSlots(id bar) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    CGFloat unit = SSBarWidth(bar) / 5.0;
    if (unit <= 1.0) return;
    if (!gOutletSlot) gOutletSlot = [NSMutableDictionary dictionary];
    for (int i = 0; i < kIconOutletCount; i++) {
        NSString *nm = @(kIconOutlets[i]);
        UIView *v = (UIView *)SSCall0(bar, nm);
        if (!v || ![v isKindOfClass:[UIView class]]) continue;
        CGFloat cx = v.center.x;
        if (cx < 1.0) continue;                        // 尚未定位
        if (gOutletSlot[nm]) continue;                 // 已记录 → 跳过
        // ⚠️ 只记原始槽位：图标一旦被我们挪过，它的 center 就不再是原始位置，重复记录会
        //    把「已挪到 1/6 的广场图标」误判成 slot0 从而被隐藏。所以这里做「位置校验」：
        //    只有当 cx 仍接近该槽位的原始中心（(slot+0.5)*unit）时才记录。
        //    ⇒ 支持「后创建的 outlet 逐步补记」（userItem 由 _setupTabBarUserItem 晚于
        //      _setupTabBarLottieItems 创建，此前一直漏记 → 头像是 0.9W、文字是 5/6 错位）。
        int slot = SSSlotOfCenterX(cx, unit);
        CGFloat origCx = (slot + 0.5) * unit;
        if (fabs(cx - origCx) > unit * 0.25) continue;  // 已被挪动 / 非常规位置 → 不记
        gOutletSlot[nm] = @(slot);
        SSLog(@"icon slot: %@ -> slot%d (cx=%.1f)", nm, slot, cx);
    }
}

static void SSMoveIconCenterX(id v, CGFloat cx) {
    if (!v || ![v isKindOfClass:[UIView class]]) return;
    CGPoint c = ((UIView *)v).center;
    if (fabs(c.x - cx) > 0.5) { c.x = cx; ((UIView *)v).center = c; }
}

// 按记录到的槽位摆放：槽1→1/6、槽3→1/2、槽4→5/6；槽0/槽2（星球/发布）隐藏。
// 特例：secondItem_upload = 广场「刷新」图标（由 updateTabbarSquareUploadView: 放出），
//   永远挪到广场那格（1/6）且不隐藏 —— 让它显示在最左、不再压住正中的「聊天」。
static void SSRelayoutTabBarIcons(id bar) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    CGFloat W = SSBarWidth(bar);

    SSMoveIconCenterX(SSCall0(bar, @"secondItem_upload"), W * (1.0 / 6.0));
    SSGuardFrame((UIView *)SSCall0(bar, @"secondItem_upload"), W * (1.0 / 6.0));

    // 兜底：userItem 名字唯一 = 「自己」头像容器（30×30），语义固定 slot4=0.9W→5/6。
    // 它由 _setupTabBarUserItem 创建，晚于 _setupTabBarLottieItems，历史上一直漏记槽位
    // （实测 dump slot=(null)）⇒ 头像留在 0.9W、文字已被挪到 5/6 ⇒ 错位。这里直接补上。
    if (!gOutletSlot) gOutletSlot = [NSMutableDictionary dictionary];
    if (!gOutletSlot[@"userItem"]) gOutletSlot[@"userItem"] = @(4);

    for (int i = 0; i < kIconOutletCount; i++) {
        NSString *nm = @(kIconOutlets[i]);
        if ([nm isEqualToString:@"secondItem_upload"]) continue;   // 上面已处理
        UIView *v = (UIView *)SSCall0(bar, nm);
        if (!v || ![v isKindOfClass:[UIView class]]) continue;
        NSNumber *sn = gOutletSlot ? gOutletSlot[nm] : nil;
        if (!sn) continue;                             // 槽位未知 → 一律不动，避免误伤
        switch (sn.intValue) {
            case 1: SSMoveIconCenterX(v, W * (1.0 / 6.0)); SSGuardFrame(v, W * (1.0 / 6.0)); break;
            case 3: SSMoveIconCenterX(v, W * 0.5);         SSGuardFrame(v, W * 0.5);         break;
            case 4: SSMoveIconCenterX(v, W * (5.0 / 6.0)); SSGuardFrame(v, W * (5.0 / 6.0)); break;
            default:   // slot0 星球 / slot2 发布 → 彻底屏蔽（含子树交互/手势）
                SSHardKillView(v);
                SSGuardAgainstRevive(v);
                break;
        }
    }
}

// 真修点击：SOTabBar 是 UITabBar 子类，点击由原生 UITabBarButton 处理；其余视图
// （Lottie 图标 / 发布图 / 背景图 / 各种装饰容器）都是装饰，本就不需要响应触摸。
//
// ⚠️ 关键（v1.20 教训）：必须**递归**关闭，只关「直系」一层不够 —— 实测刷新态点不动，
//    吃触摸的正是「深层」子视图（装饰容器的孙辈）；v1.19 只关直系，够不着它，所以一直没修好。
static void SSNeutralizeDecorRecursive(UIView *v) {
    for (UIView *sv in v.subviews) {
        if (SSIsTabBarButton(sv)) continue;                 // 按钮自身保留可交互
        if (sv.userInteractionEnabled) sv.userInteractionEnabled = NO;
        SSNeutralizeDecorRecursive(sv);                     // 继续下钻，关掉深层装饰
    }
}

static void SSNeutralizeDecor(id bar) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    NSArray<UIView *> *btns = SSOrderedTabBarButtons(barV);
    if (btns.count < 3) return;                 // 按钮还没建好 → 先不动，避免误伤

    // ① 隐藏「正中」的发布凸起大图（SOTabAnimatedImageView，46×46，位于 0.5W）：
    //    它不属于任何 outlet，发布被隐藏时它也必须藏；否则刷新态一旦被 Soul 放出，
    //    就正好压在「被移到正中的聊天按钮」上 ⇒ 点聊天没反应。
    CGFloat midX = barV.bounds.size.width / 2.0;
    for (UIView *sv in barV.subviews) {
        if ([NSStringFromClass([sv class]) containsString:@"SOTabAnimatedImageView"] &&
            fabs(sv.center.x - midX) < 30.0) {
            if (!sv.hidden || sv.alpha > 0.01) SSLog(@"hide center publish image view (0.5W)");
            SSHideView(sv);
        }
    }

    // ② 递归去交互（含深层），再确保三个可见按钮可交互。
    SSNeutralizeDecorRecursive(barV);
    for (UIView *b in btns) {
        if (!b.hidden && b.alpha > 0.01) b.userInteractionEnabled = YES;
    }
}

// 一次性层级 dump（diag）：把 tab bar 全部子视图 + 各 outlet 的 frame/hidden 打进日志。
static void SSDumpTabBar(id bar, const char *tag) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    SSLog(@"dump[%s]: bounds=%@ subviews=%lu", tag,
          NSStringFromCGRect(barV.bounds), (unsigned long)barV.subviews.count);
    int i = 0;
    for (UIView *sv in barV.subviews) {
        SSLog(@"dump[%s] sv[%d] %@ f=%@ hid=%d a=%.2f ui=%d", tag, i++,
              NSStringFromClass([sv class]), NSStringFromCGRect(sv.frame),
              (int)sv.hidden, sv.alpha, (int)sv.userInteractionEnabled);
    }
    for (int k = 0; k < kIconOutletCount; k++) {
        NSString *nm = @(kIconOutlets[k]);
        UIView *v = (UIView *)SSCall0(bar, nm);
        if (!v || ![v isKindOfClass:[UIView class]]) {
            SSLog(@"dump[%s] outlet %@ = (nil)", tag, nm);
            continue;
        }
        SSLog(@"dump[%s] outlet %@ = %@ f=%@ hid=%d a=%.2f ui=%d slot=%@", tag, nm,
              NSStringFromClass([v class]), NSStringFromCGRect(v.frame),
              (int)v.hidden, v.alpha, (int)v.userInteractionEnabled, gOutletSlot[nm]);
    }

    // 下钻 dump：每个 UITabBarButton 的 frame + 内部子视图（含文字 label），
    // 用来定位「聊天文字不见了 / 文字与图标错位」到底是文字被隐藏还是压根没设。
    NSArray<UIView *> *btns = SSOrderedTabBarButtons(barV);
    for (int bi = 0; bi < (int)btns.count; bi++) {
        UIView *b = btns[bi];
        SSLog(@"dump[%s] BTN[%d] f=%@ hid=%d a=%.2f ui=%d", tag, bi,
              NSStringFromCGRect(b.frame), (int)b.hidden, b.alpha, (int)b.userInteractionEnabled);
        for (int si = 0; si < (int)b.subviews.count; si++) {
            UIView *sv = b.subviews[si];
            NSString *txt = nil;
            if ([sv isKindOfClass:[UILabel class]]) txt = [(UILabel *)sv text];
            if (!txt) { id t = SSCall0(sv, @"text"); if ([t isKindOfClass:[NSString class]]) txt = t; }
            SSLog(@"dump[%s]   BTN[%d].sub[%d] %@ txt=%@ f=%@ hid=%d a=%.2f ui=%d", tag, bi, si,
                  NSStringFromClass([sv class]), txt ?: @"(nil)", NSStringFromCGRect(sv.frame),
                  (int)sv.hidden, sv.alpha, (int)sv.userInteractionEnabled);
        }
    }

    // 关键补充：dump SOTabBar 的 superview，以及它除 bar 之外的其它子视图 ——
    // 排查「tab bar 之外」是否有浮层/容器盖住底栏（此前只 dump bar 自身，看不到外部遮挡，
    // 很可能正是「刷新态后聊天点不动 / 文字不见」的真凶）。
    // 诊断：bar 自身挂的手势（「长按弹发帖」若绑在 bar 上，这里能看到）
    SSLog(@"dump[%s] BAR.gestures=%lu", tag, (unsigned long)barV.gestureRecognizers.count);
    for (UIGestureRecognizer *g in barV.gestureRecognizers)
        SSLog(@"dump[%s]   BAR.gesture %@ en=%d", tag, NSStringFromClass([g class]), (int)g.enabled);

    UIView *sup = barV.superview;
    if (sup) {
        SSLog(@"dump[%s] SUPER %@ f=%@ bounds=%@ subviews=%lu", tag,
              NSStringFromClass([sup class]), NSStringFromCGRect(sup.frame),
              NSStringFromCGRect(sup.bounds), (unsigned long)sup.subviews.count);
        for (UIView *ssv in sup.subviews) {
            if (ssv == barV) continue;
            SSLog(@"dump[%s]   SUPER.sv %@ f=%@ hid=%d a=%.2f ui=%d", tag,
                  NSStringFromClass([ssv class]), NSStringFromCGRect(ssv.frame),
                  (int)ssv.hidden, ssv.alpha, (int)ssv.userInteractionEnabled);
        }
        // 诊断：superview 与 window 上挂的手势 —— 「长按弹发帖」若是绑在这两处的长按，
        // 关子树 userInteractionEnabled 是拦不住的，必须从这里定位。
        SSLog(@"dump[%s] SUPER.gestures=%lu", tag, (unsigned long)sup.gestureRecognizers.count);
        for (UIGestureRecognizer *g in sup.gestureRecognizers)
            SSLog(@"dump[%s]   SUPER.gesture %@ en=%d", tag, NSStringFromClass([g class]), (int)g.enabled);
    }
    UIWindow *win = barV.window;
    if (win) {
        SSLog(@"dump[%s] WINDOW.gestures=%lu", tag, (unsigned long)win.gestureRecognizers.count);
        for (UIGestureRecognizer *g in win.gestureRecognizers)
            SSLog(@"dump[%s]   WINDOW.gesture %@ en=%d", tag, NSStringFromClass([g class]), (int)g.enabled);
    }
}

// ---- 诊断：点击底栏「中间区」时记录真正被命中的视图链（**只读，绝不改返回值**）----
// 用来一锤定音回答「中间点不动到底是谁吃了这一下」。
// 仅 kDiag 时才注册本 hook，正常使用零开销。
static UIView *(*orig_tabBarHitTest)(id, SEL, CGPoint, UIEvent *);
static UIView *hook_tabBarHitTest(id self, SEL _cmd, CGPoint p, UIEvent *e) {
    UIView *hit = orig_tabBarHitTest(self, _cmd, p, e);
    UIView *barV = (UIView *)self;
    CGFloat W = barV.bounds.size.width;
    CGFloat H = barV.bounds.size.height;

    // ---- 已移除「命中夺回」（v1.26.0）----
    // v1.24 设备日志实锤：把中间区命中还给聊天按钮后，实机**依然点不动**
    // （原生 UITabBar 的选中根本不看 hitTest 返回哪个按钮）；且用户反馈「穿透」——
    // 夺回是纯副作用来源（点别处也被改道）。中间格现在改由 tap 手势主动切 tab，
    // 此处**不再干预**，只做只读诊断，彻底消除穿透。
    if (kDiag && SSIsMidZone(barV, p)) {
        static int gMidDumps = 0;
        if (gMidDumps < 40) { gMidDumps++;
            UIView *chat = SSChatButton(barV);
            SSLog(@"hitTest MID p=(%.0f,%.0f) bar=%.0fx%.0f hit=%@ chat=%@",
                  p.x, p.y, W, H,
                  hit ? NSStringFromClass([hit class]) : @"(nil)",
                  chat ? NSStringFromClass([chat class]) : @"(nil)");
        }
    }

    // 非中间区：仅诊断记录（看「点别处会不会返回 nil 造成穿透」），不改返回值。
    if (kDiag) {
        static int gOtherDumps = 0;
        if (gOtherDumps < 15) { gOtherDumps++;
            SSLog(@"hitTest OTHER p=(%.0f,%.0f) hit=%@", p.x, p.y,
                  hit ? NSStringFromClass([hit class]) : @"(nil)");
        }
    }
    return hit;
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

    // 兜底：装饰视图一律不吃触摸，保证任何浮层都抢不走按钮的点击。
    SSNeutralizeDecor(barV);

    // 缓存聊天按钮（供 hitTest 夺回用）+ 掐掉 bar 自身的长按手势（防「长按中间弹发帖」）。
    gChatBtn = SSFindChatButton(barV);
    SSKillBarLongPress(barV);

    // 给三个目标按钮挂位置守护：Soul 在刷新态之后会异步把它们挪回原位（导致「中间没按钮
    // ⇒ 点不动 / 文字跑到别处」，且与已被守护的图标错位）。KVO 一偏离即拨回，收敛无死循环。
    if (btns.count >= 5) {
        if (!btns[1].hidden) SSGuardFrame(btns[1], W * (1.0 / 6.0));
        if (!btns[3].hidden) SSGuardFrame(btns[3], W * 0.5);
        if (!btns[4].hidden) SSGuardFrame(btns[4], W * (5.0 / 6.0));
    }

    // ★ 主动切「聊天」tab：装 tap 手势（v1.25.0 正解，见上方注释）
    SSInstallTapGesture(barV);
}

#pragma mark - SOTabBar hooks

static BOOL gInTabBarLayout = NO;

static void (*orig_setupTabBarLottieItems)(id, SEL);
static void hook_setupTabBarLottieItems(id self, SEL _cmd) {
    orig_setupTabBarLottieItems(self, _cmd);
    SSRecordIconSlots(self);          // 位置仍是原始值 → 先记录槽位
    SSApplyTabBarHiding(self);
    SSRelayoutTabBar(self);

    static BOOL dumped = NO;
    if (kDiag && !dumped) {
        dumped = YES;
        __weak id wb = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ SSDumpTabBar(wb, "after-setup"); });
    }
}

static void (*orig_tabBarLayoutSubviews)(id, SEL);
static void hook_tabBarLayoutSubviews(id self, SEL _cmd) {
    orig_tabBarLayoutSubviews(self, _cmd);
    if (gInTabBarLayout) return;
    gInTabBarLayout = YES;
    // 逐步补记槽位：对「尚未记录」的 outlet，仅当位置仍接近某槽位原始中心时才记录
    // （内部按名字去重 + 位置校验）。这样后创建的 userItem 也能被补上。
    SSRecordIconSlots(self);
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

// 广场「刷新」态入口：Soul 走 -[SOTabBar setSquareTabbarUpdateStatus:] →
// -[SOTabBar updateTabbarSquareUploadView:] 放出刷新图标 secondItem_upload（原槽2 = 正中 0.5W）。
// 处理：把它挪到广场那格（1/6，最左）+ 关交互 + 装饰去交互。
// ⚠️ 只做属性/setCenter，**绝不调用 SSRelayoutTabBar**（它会改按钮 frame → 触发 layout →
//    Soul 再回调本方法 → 死循环，v1.17.1 就这么被 watchdog 杀掉）。
//
// ⚠️⚠️ 铁律（v1.17.x 三连崩的真因，已由 .ips 实锤）：
//   本方法真实签名是 - (void)updateTabbarSquareUploadView:(BOOL)x  ← 第 3 参是 BOOL！
//   v1.17.x 误声明成 (id)，ARC 会对 `id` 入参执行 objc_retain，而调用方传的是 BOOL 值 1
//   ⇒ objc_retain(0x1) ⇒ EXC_BAD_ACCESS 立即段错误。
//   私有方法第 3 参是标量(BOOL/NSInteger)时，**绝不能写成 id**，否则必崩。
static int gSquareDumps = 0;
static void (*orig_updateSquareUploadView)(id, SEL, BOOL);
static void hook_updateSquareUploadView(id self, SEL _cmd, BOOL x) {
    if (orig_updateSquareUploadView) orig_updateSquareUploadView(self, _cmd, x);
    if (!kRelayoutTabBar) return;

    UIView *up = (UIView *)SSCall0(self, @"secondItem_upload");
    if (up && [up isKindOfClass:[UIView class]]) {
        CGFloat nx = SSBarWidth(self) / 6.0;
        CGPoint c = up.center;
        if (fabs(c.x - nx) > 0.5) { c.x = nx; up.center = c; }   // 只改 center，不触发 layout
        up.userInteractionEnabled = NO;
    }
    SSNeutralizeDecor(self);

    if (kDiag && gSquareDumps < 3) { gSquareDumps++; SSDumpTabBar(self, "refresh"); }

    // ⚠️ 关键（v1.21 结论）：dump[refresh] 显示「刷新态那一刻」底栏还是好的 ——
    //    说明「聊天点不动 / 文字不见」是**刷新态之后**才发生（Soul 在刷新态后续还会改底栏）。
    //    所以在刷新态后再**异步**纠正两次：0.5s / 1.4s 各重排一次，把 Soul 后续的改动纠回来。
    //    · 异步（脱离当前 layout 时序）⇒ 不会在最外层 layout 内递归改 frame；
    //    · SSRelayoutTabBar 内部「位置已对则不改」（|Δx|>0.5 才动）⇒ 状态收敛、不会死循环
    //      （v1.17.1 的死循环是「改刷新图标 center + 同步触发 layout」互相激发，与此不同）。
    static int gRecheckRounds = 0;
    if (gRecheckRounds < 1) {                 // 每进程最多排一轮（两个时刻）
        gRecheckRounds++;
        __weak UIView *wb = (UIView *)self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *bar = wb; if (!bar) return;
            SSApplyTabBarHiding(bar);
            SSRelayoutTabBar(bar);
            if (kDiag && gSquareDumps < 5) { gSquareDumps++; SSDumpTabBar(bar, "refresh+0.5s"); }
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.4 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *bar = wb; if (!bar) return;
            SSApplyTabBarHiding(bar);
            SSRelayoutTabBar(bar);
            if (kDiag && gSquareDumps < 5) { gSquareDumps++; SSDumpTabBar(bar, "refresh+1.4s"); }
        });
        // +3s / +6s：v1.23 日志显示 [refresh+1.4s] 之后 Soul 还会再动一次底栏
        //（紧接着又打印 hide publish button idx2）⇒ 补两个更晚的纠正点兜住。
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *bar = wb; if (!bar) return;
            SSApplyTabBarHiding(bar);
            SSRelayoutTabBar(bar);
            if (kDiag) SSDumpTabBar(bar, "refresh+3s");
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *bar = wb; if (!bar) return;
            SSApplyTabBarHiding(bar);
            SSRelayoutTabBar(bar);
        });
    }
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

    // 真正把这条横条收掉：它自身有一个 height==44 的 MASLayoutConstraint（实测），
    // 之前只淡出 cell、约束还在 ⇒ 留一条空白横条。这里把高度约束 constant 置 0，
    // 并关掉自身触摸（避免它虽高度 0 仍吃掉下面聊天输入框的触摸）。
    // 只改约束 constant，不碰 frame；改完触发一次 layout 后 gTopFuncCollapsed 为真即不再动。
    static BOOL gTopFuncCollapsed = NO;
    if (!gTopFuncCollapsed) {
        UIView *tv = (UIView *)self;
        for (NSLayoutConstraint *c in tv.constraints) {
            if (c.firstAttribute == NSLayoutAttributeHeight && fabs(c.constant) > 0.5) {
                gTopFuncCollapsed = YES;
                SSLog(@"topFunc: collapse height %.1f -> 0 + disable interaction", c.constant);
                c.constant = 0.0;
                break;
            }
        }
        tv.userInteractionEnabled = NO;
    }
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

        SSLog(@"=== SoulSlim v1.26.0 loaded (pid=%d) ===", getpid());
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

        // 广场「刷新」态入口：把刷新图标挪到广场那格 + 关交互（⚠️第3参必须是 BOOL，见上）
        SSHook(tabBar, @"updateTabbarSquareUploadView:",
               (IMP)&hook_updateSquareUploadView, (IMP *)&orig_updateSquareUploadView);

        // 命中夺回（常开，修复必需）：把落在聊天按钮矩形内的命中从 SOTabBar 手里夺回给聊天按钮。
        //（diag=1 时额外打印中间区命中链，便于诊断。）
        SSHook(tabBar, @"hitTest:withEvent:",
               (IMP)&hook_tabBarHitTest, (IMP *)&orig_tabBarHitTest);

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
