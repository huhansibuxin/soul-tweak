// ============================================================================
//  SoulSlim — SOUL 精简插件   (rootless / ElleKit / TrollFools)
//  v1.49.3 (SOUL 6.34.0, bundle id com.soulapp.cn)
//
//  ── v1.49.3：只动日志（无功能变化，纯净版行为与 v1.49.2 完全一致）──
//    ① `topFunc: found height con` 每开一个会话打一条（一次 20 个会话占日志 15%）⇒ 去重到 6 条；
//    ② 底栏探针首次布局必然误报「被它挡住」（按钮还没上屏）、下一轮就正常 ⇒ 只对异常去重，正常一次性打印。
//
//  ── v1.49.2：按真机日志补三处 ──
//    ① 带后缀的图片变体（...-<ts>_m50c70.png / _w430h2 / _4x3zd6 …）原来解析不出时间戳 ⇒ 永远不落盘，
//       现在取「最后一段里的前 13 位数字」，变体也能存、也能被 msgId 反查；
//    ② msgId 兜底容差 3000ms → 800ms（域名白名单已 100% 覆盖真闪照，3 秒太宽会误收广场图，
//       缓存目录里已实证混进 2 张 china-img/avif 的广场图）；
//    ③ 修底栏探针 BAR hit 的坐标换算（年久误报「被它挡住」，纯诊断日志）。
//
//  ── v1.49.1：缓存清理加总字节上限（150MB / 200 张，最旧先删）──
//    实测私聊图平均 1MB/张，只按张数封顶会到 250MB，改为双上限。
//
//  ── v1.49.0：缓存只认「好友私聊图」，广场/社区的图不再落盘（老板点名）──
//    之前判据是「文件名带 13 位毫秒时间戳就存」，结果广场里滑到的图也全被存下来了。
//    区分依据（从 App 二进制里挖出来的，不是猜）：**私聊图片走专用域名 china-chat-img.soulapp.cn**
//    —— 这个域名在二进制里紧挨着埋点串 `image_load_event_pricate_chat...`（私聊图片加载事件），
//    而广场/社区/头像/运营位全部走 china-img.soulapp.cn 或 img.soulapp.cn。
//    现在的闸门：① 域名白名单 chat-img ⇒ 存；② URL 时间戳能对上最近登记过的闪照 msgId（±3s）⇒ 存
//    （防哪天换 CDN 域名漏掉真闪照，广场图时间戳跟闪照 msgId 无关，不会被这条带进来）；
//    其余一律不存。顺带清理：GC 会删掉所有「不是 <13位时间戳>.<ext>」的历史文件（v1.45~v1.48 的 md5 命名），
//    上限 400 → 250 张。
//
//  ── v1.48.0：按真机日志收尾（查看器取图改精确 / 日志轮转 / 降噪）──
//    ① 查看器取图 **不再靠时间戳近似猜**：点开时直接读 cell 上 imageView 的 sd_imageURL，
//       拿到这张闪照的真实地址再取本地文件，精确到张；msgId/100000 的模糊匹配只留兜底
//       （实测该偏差 42ms~11773ms 不稳，密集消息下可能把 A 图配给 B 消息）。
//    ② 日志轮转：启动时读首行 banner，版本号对不上就清空 soulslim.log。
//       上一份日志 543 行里 v1.46.0 占 400 行、v1.47.0 只剩 143 行，混在一起极易看串。
//    ③ 降噪：topFunc/auto_keyboard/home_swipe 三条高频日志改 SSLogOnce（各上限 6 条），
//       实测它们占了 543 行里的 153 行（28%）。
//    ④ 缓存过滤再收紧：/admin/ 是运营位/UI 素材，即使 ≥400×400 也不存
//       （实测一次会话白存 3 张 230~256KB 的活动图）。
//    ⑤ 修掉落盘日志里的乱码：中文窄字符串（C 字面量）走 %s 会变成「ÂéüÂßã」，改英文标记。
//
//  ── v1.47.0：缓存改址 + 纯净版真正剥离日志（老板点名）──
//    ① 缓存目录 Documents/ss_img_cache → **Library/SoulSlim**
//       旧位置会被 App 的「清理缓存 / 清理聊天文件」扫到，一清图片全没；
//       Library 是私有数据目录（只有 Library/Caches 与 tmp 算缓存），系统和 App 的清理都
//       不碰这里，卸载/重装除外。文件名直接用真实扩展名（<13位毫秒时间戳>.jpg/.png/…），
//       在 Filza 里能直接预览缩略图 —— 老板要能自己翻看。
//       v1.45.0 的「硬链接 idx_<ts>.img」索引随之取消：文件名本身就是 msgId 索引，
//       目录里不再有重复项。启动时后台迁移一次：只搬能对上 msg 的图，老垃圾（头像/图标，
//       当年缓存没过滤攒下的）随老目录一起删掉。
//    ② 纯净版改为**编译期剥离**（对齐 airpods-volume 的 APVLog.h / SOISM 的 sm_log）：
//       诊断版 SS_LOG_DEFAULT=1 → SSLog/SSLogOnce/SSLogChange 转发真实实现，运行期还能 cfg 关；
//       纯净版 SS_LOG_DEFAULT=0 → 三个入口宏展开成 ((void)0)，**调用点参数不求值**，
//       格式化字面量根本不进二进制；日志实现整段（#if SS_LOG_ON）不编译；
//       诊断用的 SSLogBarState/SSHitChain 也整段剔除，kVerboseLog 退化成常量 0。
//       ⇒ 纯净版才是真正的「没有日志代码」，不再是「有代码但默认不执行」。
//
//  ── v1.46.0：定稿版 —— 只留真机实测命中的链路，删掉全部零命中代码 ──
//    真机日志（v1.45.0，522KB）实测命中（第一次走原生、第二次起走自带查看器，老板已确认可用）：
//      pp_state ×21    snapchatState 恒 3（唯一「能不能看」的客户端判据）
//      pp_protect ×18  privacyProtect 恒 NO
//      pp_audit_setup ×18  setupScreenshotAuditManager 不装
//      cap_secure ×18  UITextField.setSecureTextEntry:YES 一律放行（截图不再黑屏）
//      pp_finish ×12   privacy_protect_finish_view 不转发（不标记已看）
//      idx_link ×6 / cap_viewer ×6 / cap_viewer_miss ×6   第一次原生、之后自带查看器
//    零命中 ⇒ 全删（v1.43.0 焚毁定时器 + v1.44.0 收回/持久化拦截，共 9 个 hook）：
//      SOSnapMsgBurnTimer.scheduleBurnForMsgId:delay:burnBlock: / isBurningForMsgId:
//      SOSnapBurnDelayCalculator.calculateFinalDelayWithBaseDelay:msgId:scene:
//      SOPCSnapBurnRecallScheduler.scheduleWithMsgId:delay:reason:completion:
//      SOGCViewController.p_persistSnapBurnedState: / handleGroupSnapMsgBurned:
//      SOPCMessageSender.sendSnapBurnRecallIMMessageWithMsgId:to:
//      SOPrivateChatIMManager.p_scheduleSnapBurnRecallIfNeededWithMsgId:... / p_applySnapBurnUpdate...
//      销毁已实锤在服务端（token 到期），这些客户端状态机根本没参与 ⇒ 留着只是噪音+攻击面。
//      只保留 2 个读取闸门（isSnapBurned→NO、snapBurnState→0）当保险，不打印任何日志。
//    缓存层去噪（本版最大优化）：
//      实测一次会话 506 次落盘，真正有用只有 23 张（聊天/闪照图），其余是
//      头像 119 + 随机头像 24 + App 内置图标 46 + 3~20KB 静态小图 262；
//      同一张头像还被反复重写 6 次（SDWebImage 每次回调都写）。
//      ⇒ ① ss_should_cache：/heads/、/randomAvatar/、/app-source-prod/ 一律不存；
//            文件名带 13 位毫秒时间戳（聊天/闪照图特征）直接存；其余只有 ≥400×400 大图才存；
//         ② 目标文件已存在就只补索引、不重写（顺带省掉一次 UIImageJPEGRepresentation）；
//         ③ 清理改为每 60 次写检查、上限 500 张，并在启动时后台跑一次（清历史垃圾）。
//    日志瘦身：pp_state 只在原值 ≠ 3 时才构造字符串，缓存 tag 从 80 字符截到 56 字符，
//      一次会话日志从 522KB 降到 ~20KB 量级。
//
//  ── v1.45.0：查清「销毁到底在服务器还是本地」= 服务器（token 到期），改用自带查看器──
//    老板实测 v1.44.0：不点叉、等 5 秒走完，图还是被销毁。真机日志（313KB）证据链：
//      · `[销毁]` 相关日志 0 条：isSnapBurned / snapBurnState / setSnapBurnState: /
//        p_persistSnapBurnedState: / sendSnapBurnRecallIMMessageWithMsgId:to: 全部没被调用
//        ⇒ 客户端的销毁状态机根本没参与，v1.44.0 的拦截打在了空处；
//      · `真失败` 0 条、空白图一次加载都没有 ⇒ 不是加载失败，是 UI 压根没发起加载；
//      · 直接查设备上的 IM 数据库 Documents/SOIMDB/Souler_*.db：
//        snap 消息（msgType=32）的 ext 里 `token` 完整、`state`/`snapchatState`=4，
//        mediaString 为空 ⇒ 本地什么都没删，图片从来不是本地资源。
//    机制（二进制字符串实锤）：snap 图片要靠 token 调 `snapchat/url` 现换地址
//      （`] requestPreview: calling snapchat/url, token=`），换不出来就渲染
//      `privatechat_resource/ic_snap_pic_bg_expired`（到期占位图）⇒ 老板看到的空白。
//      所以销毁 = 服务端 token 到期，本地无解，只能自己留底再自己显示。
//    本版做法：
//      ① 缓存落盘时按 URL 末尾 13 位时间戳建硬链接索引 idx_<ts>.img（同 inode，不占额外空间；
//         实测该时间戳 ≈ msgId/100000，误差几十毫秒）；
//      ② 点开 snap 图时用 msgId 反查本地图，命中就用自己的全屏查看器（黑底/缩放/单击关闭），
//         完全不触发服务端的换图接口 ⇒ token 到期也照看不误，且天然可反复查看、可截图；
//      ③ 没命中（第一次看）才走原生预览，看完自动落盘，之后就走②。
//
//  ── v1.44.0：真正的销毁判据是 snapBurnState（v1.43.0 的定时器 hook 全部零命中）──
//    真机日志（v1.43.0，68KB）实锤：`[销毁]` 一条都没有 ⇒ 5 秒倒计时 + 缩小动画
//    根本不是 SOSnapMsgBurnTimer 驱动的，v1.43.0 的三处定时器 hook 全部打空。
//    重新反汇编拿到真正的判据：
//      -[SOGCMsgLayoutModel isSnapBurned]  机器码就是 `snapBurnState == 2`（cmp #2 / cset eq）
//      ⇒ 整个 UI「显示成已焚毁 / 允不允许点开」只认这一个整数。
//    老板观察到的两段式销毁正好对应两条写入口：
//      ① 本地：-[SOGCViewController p_persistSnapBurnedState:] 把「已焚毁」写进本地库
//         ⇒ 重启 App 也永久打不开（老板说的「本地也有销毁机制」）；
//      ② 服务端：-[SOPCMessageSender sendSnapBurnRecallIMMessageWithMsgId:to:] 主动给服务端
//         发「收回」⇒ 服务端销原图 ⇒ 十几分钟后 CDN 也没图（老板说的「联网也有销毁机制」）。
//    本版三条同时掐：闸门恒 NO/0、本地持久化不转发、服务端收回指令不发。
//    闸门一开，UI 就会正常走图片加载 ⇒ 本地缓存兜底才有机会生效（此前图是"不加载"，缓存无从介入）。
//
//  ── v1.43.0：掐掉「倒数 5 秒 → 缩小 → 真实销毁」的焚毁定时器 ──
//    老板实测的关键行为：隐私图打开后倒数 5 秒，走完图会慢慢缩小然后真实销毁；
//    5 秒内点叉关掉就没事，下次还能打开 ⇒ 这是标准的阅后即焚定时器。
//    此前日志里完全没有销毁记录，是因为 hook 错了对象（旧的 SOPCSnapBurnRecallScheduler 零命中）。
//    真正的主路径：
//      -[SOSnapMsgBurnTimer scheduleBurnForMsgId:delay:burnBlock:]      ← burnBlock 才是销毁动作
//      -[SOSnapBurnDelayCalculator calculateFinalDelayWithBaseDelay:msgId:scene:]  ← 5 秒从这来
//      -[SOSnapMsgBurnTimer isBurningForMsgId:]                          ← UI 是否切成焚毁态
//    本版三处同时掐：不排期（burnBlock 永不执行）、延迟恒一年、isBurning 恒 NO。
//
//  ── v1.42.0：缓存层去噪（v1.41.0 已实测生效）──
//    真机日志（v1.41.0，39KB）：
//      cap_secure ×17 全部「放行 secure」⇒ 截图正常（老板已确认能截出来）；
//      pp_finish ×6 全部跳过（6 个不同 msgId）⇒ 销毁回执拦截成功；
//      img_restore ×15 ⇒ 服务端确实已无图，本地兜底把图救了回来。
//    但暴露三个瑕疵，本版修掉：
//      ① img_cached 24 条全是 file:// 的 tab_*.json —— SDWebImage 也管 App 内置 Lottie 动画，
//         没过滤本地资源，白占磁盘还吃光了 SSLogOnce 额度 ⇒ 只处理 http/https；
//      ② img_miss 把 SDWebImage 的「Operation cancelled」（列表复用取消）当失败 ⇒ 排除；
//      ③ 命中 SDWebImage 内存/磁盘缓存时只给 image、data 为 nil，老逻辑不落盘 ⇒
//         改为用 UIImageJPEGRepresentation 重编码兜住，并只接受图片魔数的 data。
//
//  ── v1.41.0：截图仍黑屏的真正原因 + 阅后销毁兜底 ──
//    · 日志 cap_secure ×6 全是 `bounds={{0,0},{0,0}} -> 保持`：v1.40.0 在 setSecureTextEntry:
//      被调用的瞬间按「≥40% 屏占比」判断，那时容器还没布局、尺寸恒为 0 ⇒ 条件永不成立。
//      本版改成「先放行、交互即恢复」：secure 一律先设 NO，一旦该 tf becomeFirstResponder
//      或 text 变非空就立刻恢复 YES（用户触摸密码框的瞬间就恢复，实际零泄露）。
//    · SOSnapInfoModel 只有 token 没有 URL ⇒ 图片是一次性 token 换来的资源，服务端在
//      「查看完成」后销毁文件，老图再打开就是空白。
//      本版加客户端兜底：SDWebImage 下载成功即按 URL md5 落盘 Documents/ss_img_cache/，
//      加载失败时从本地取回 ⇒ 从本版起看过的图可以永久反复查看 + 截图。
//      （装本版之前就已经被服务端销毁的旧图无法恢复，那时还没有本地副本。）
//
//  ── v1.40.0：截图黑屏解除（思路对、判定错，见 v1.41.0）──
//    隐私图能截到，但截出来是黑的/空白 —— Soul 用 iOS 通用防截屏套路：内容塞进 secure
//    UITextField 容器，系统在截屏 / 录屏时把 secure 层抹成黑屏。
//    证据：主程序有 setSecureTextEntry: 的 selref 但无任何 ObjC 类归属它（调用点落在 Swift 侧，
//    属性类型串 _TtC13SoulChatUIKit13SOCPImageView + screenShotView）；
//    isSecure / captureDisabled 只属于 socket / YYTextMagnifier，不是私有窗口 secure。
//
//  ── v1.39.0：隐私图功能定稿（正式版）──
//    v1.38.1 老板实测「可以一直查看了」，按真机日志只留 4 条真实命中链路：
//    snapchatState -> 3（唯一判据）、privacyProtect -> NO、privacy_protect_finish_view 不转发、
//    setupScreenshotAuditManager 不安装（+ 截图上报兜底）。零命中的 8 个 hook 全部删除。
//
//  ── v1.38.1：修 v1.38.0「隐私图点了没反应」 ──
//    真机日志（v1.38.0 log 版，27KB）实锤：点图时 `snapchatState` 原值 = 3，另有 4 / 0；
//    v1.38.0 把它钉死成 0 ⇒ 点击判定拿到非法状态 ⇒ 图片「点不动」（自己发/对方发都中招）。
//    privacyRemainCount / limitViewTimes 全程零命中 ⇒ 不是点击判据（v1.39.0 已删除）。
//    本版：snapchatState 恒返回 3（可查看态），看过一次被写成 4 也还原成 3 ⇒ 可反复点开。
//
//  ── v1.38.0：隐私图「上传」与「只能看一次」分层解耦 ──
//    · v1.36.0 能反复查看，是因为整条 _handleIMPushMsg_snapchat_state_change: 被 no-op，
//      而它内部含 setMsgStatus: ⇒ 上传卡「发送中」。两者是同一条方法的副作用。
//    · v1.37.0 恢复该方法修好上传，状态被正常写回 ⇒ 查看次数限制复活（老板实测）。
//    · 本版：状态推送链路保持原生；读层钉死 snapchatState=3 / privacyRemainCount=999 /
//      limitViewTimes=999 ⇒ UI 永远认为「未查看、还能看」。
//  ── v1.37.0：隐私图片「只留实测命中链路」+ 修「自己发图一直上传中」──
//    · 真机日志（v1.36.0 log 版 pid=45242）实测命中只有 4 条：
//        SOSnapInfoModel.privacyProtect、setupScreenshotAuditManager、
//        snapchatState（仅观察）、_handleIMPushMsg_snapchat_state_change:（被拦）
//      其余 13 个 hook 全部零命中 ⇒ 本版整块删除、恢复原生。
//    · 「自己发图一直显示上传中」根因：_handleIMPushMsg_snapchat_state_change: 内部
//      调 setMsgStatus:（消息状态写回），v1.36.0 把它整条 no-op ⇒ 上传完成后服务端推来的
//      状态变更收不到 ⇒ 消息卡在发送中。本版放开该方法，上传状态立刻正常。
//    · 本版只做两层：① 读层改写（privacyProtect/banScreenshotAndSave→NO，
//      burnState→0、shouldBeBurnedForScene:→NO、remainingTimeForScene:→999999、
//      snapBurnState→0）；② 只拦「销毁/审计」四件事（焚毁排期、finish_view、截图审计、截图上报）。
//      发送 / 上传 / 状态推送一律原生。
//
//  ── v1.36.0：隐私图片修正 —— 只解接收侧，发送侧恢复原生 ──
//    · v1.35.0 实测两个问题（老板反馈 + 设备日志实锤）：
//      ① 「自己点隐私图发送点不了」：v1.35.0 误 hook 了**发送侧** ——
//         SOPhotoPrivacyProtectConfig.shouldUsePrivacyMode（本机隐私模式总开关）
//         + 相册/底栏隐私入口（supportPrivacyProtect / showPrivacyProtectSheet /
//         privateSupportPrivacyProtect）。sheet 被 no-op ⇒ 点击无响应。
//      ② 「第二次打开还是打不开」：v1.35.0 的目标打偏 —— 日志零命中证明
//         SOSnapMsgBurnTimer / SOPCSnapBurnRecallScheduler / SOSnapInfoModel.banScreenshotAndSave /
//         limitViewTimes / privacyRemainCount 在私聊图片路径一次都没被调用。
//         真正判据是 SOSnapMsgStateModel（反汇编）：
//           shouldBeBurnedForScene: == (burnState==2) || (remainingTimeForScene: <= 0)
//         再叠加服务端 _handleIMPushMsg_snapchat_state_change: 推状态、
//         本地 p_applySnapBurnUpdateForRecallMessageOnMainThread: / p_scheduleSnapBurnRecallIfNeeded... 更新。
//    · 本版做法：
//      A. 发送侧 5 个 hook 全部移除（SOPhotoPrivacyProtectConfig 整组 + 相册三入口）；
//      B. 接收侧状态机钉死：burnState→0、shouldBeBurnedForScene:→NO、
//         remainingTimeForScene:→999999、setBurnState: 不转发；群聊 snapBurnState 同理；
//      C. 服务端状态变更推送 + 本地焚毁更新/召回调度 → no-op；
//      D. 保留 SOSnapInfoModel.privacyProtect / banScreenshotAndSave → NO；
//         snapchatState 只诊断打印、不改值。
//    · 诊断：新增 SSLogChange（同 key 内容变化才落盘，上限 40 条），
//      这样「第一次点开 / 第二次点开」的状态值都能在日志里看到，不会被 SSLogOnce 的 6 条上限吃掉。
//
//  ── v1.35.0：隐私保护图片/闪照 → 普通图片（首版，方向有误，见上）──
//
//  ── v1.34.2：删除未成年拦截轨迹日志（正式版，此后零写盘）──
//    · 背景：v1.34.1 的常开拦截轨迹已实测确证防护生效——私聊页 showTeenagerModeAlert /
//      showVirtualChatTeenRestrictAlertIfNeeded 被持续 BLOCK（每 2~3 秒一对），伞图弹窗不再出现。
//      目的已达，无需再留痕。
//    · 改动：整段轨迹日志代码（SSTeenTrail / SSTeenFormatter / 全部 BLOCK 与 GUARD_ACTIVE 埋点）
//      全部删除；拦截本身（no-op hook）完全保持不动。此后 teen 拦截零日志、零磁盘 IO。
//      常规诊断日志仍由 soulslim.cfg 的 log=1 控制（默认关）。
//
//  ── v1.34.1：未成年弹窗覆盖补全 + 常开「拦截轨迹」日志（确证弹窗已死）──
//    · 背景：v1.34.0 只 hook 了 SOMainSquareViewController 的 4 个公开呈现入口，但静态枚举
//      Soul_New 发现**还有别的类/内部方法会直接弹青少年提醒**——这正是「偶尔才弹」的另一来源：
//        - SOPrivateChatViewController: showTeenagerModeAlert /
//          showVirtualChatTeenRestrictAlertIfNeeded
//        - SOAccountGlobalBusinessManager: showTeenagerCompliance / showTeenagerGuardian
//        - SOMainSquareViewController 内部呈现: _showYoungAlert / readyToShowYoungAlertView: /
//          readyToShowYoungAlertView:useGlobalQ: / globalAlertQueueShowYoungAlert:alertItem:closeHandler: /
//          globalQueueShowTeenagerNotionPopupView:alertItem:closeHandler: /
//          globalAlertQueueShowYoungAnwserPageWithCompletion:alertItem:closeHandler: /
//          showNewTeenagerNotionGuideWithCompletion:
//      本版把上述全部 no-op，与「Soul未成年模式」弹窗彻底解耦（实名认证弹窗 showYoungRealPopVC
//      属另一合规流程，不碰）。
//    · 确证手段（老板疑虑：弹窗偶发，怎么知道真死了）：
//      新增**常开**拦截轨迹日志（绕开 soulslim.cfg 的 log=0 门控），dylib 装载时写
//      [SoulSlim][teen] <ts> GUARD_ACTIVE，每次拦截到一次弹窗呈现写
//      [SoulSlim][teen] <ts> BLOCK <方法名>。打开 Documents/soulslim.log 即可看到防护已装 +
//      历史拦截留痕；弹窗偶发触发必留痕、而弹窗不再出现 = 实锤。
//      （v1.34.2 已确认防护生效，该轨迹日志连同埋点全部删除，拦截逻辑不变。）
//
//  ── v1.34.0：根治「Soul未成年模式」弹窗 + 快捷条 collectionView 再精确化（CPU）──
//    · 弹窗根治（老板需求：每次启动都弹的「Soul未成年模式」伞图弹窗必须干掉）：
//      静态分析实锤（Soul_New 反汇编）：Soul 内部把「未成年模式」叫 Young。
//      弹窗链路：-[SOMainSquareViewController showYoungAlertWithCompletion:] 按
//      youngModel（YoungConfigModel）分四路 —— globalBeLimited / isSubmitTeenMeasure×
//      isPopTeenWindow 组合，最终落到 showYoungPopViewWithCompletion:useGlobalQ:（加载
//      服务端下发的 teenageModelText + teenageModeImageUrl，正是伞图+文案）和
//      showPopViewWithCompletion:（通用弹窗路由，teen window 类型）。
//      本版五处精确命中（全部 no-op，不动通用弹窗路由本身，其他弹窗零影响）：
//        ① showYoungAlert                          → 吞
//        ② showYoungAlertWithCompletion:           → 吞
//        ③ showYoungPopViewWithCompletion:         → 吞
//        ④ showYoungPopViewWithCompletion:useGlobalQ: → 吞
//        ⑤ -[YoungConfigModel setIsPopTeenWindow:] → 强制 NO（teen window 在弹窗路由
//          的候选集里就进不去，双保险）
//      无开关、无条件直接生效（与插件其他功能一致）。
//    · 快捷条 collectionView 再精确化（CPU，老板要求继续压缩开销）：
//      v1.33.3 每轮 layoutSubviews 都 NSSelectorFromString + respondsToSelector +
//      performSelector + 3 次 respondsToSelector+set —— 键盘路径 layout 极频繁，纯浪费。
//      本版：SEL 进程内只查一次（interned）；collectionView 弱引用按容器实例缓存、
//      禁滚动/禁交互**只在实例首次解析时应用一次**（alpha=0 已让整树不可见，Soul 无缘由
//      再去重开一个不可见 collection 的滚动；若实测右滑复露第二页则回退为每轮应用）。
//
//  ── v1.33.3：回退高度归零 + 删诊断日志（老板拍板，输入框必须正常）──
//    三轮实测（v1.33.0 → 1.33.1 → 1.33.2）结论：
//      · 左右滑动/点击失效（容器 alpha=0 + 禁交互 + 禁 collectionView 滚动）—— 稳；
//      · 高度归零一做就卡输入框：v1.33.2 每轮直接改 frame.height=0 + setNeedsLayout 与
//        Auto Layout 约束（height==44 + bottom 锚输入框 top+1）反复冲突，实测点不动。
//    老板拍板：**高度不归零了（白条可接受），输入框必须正常**。
//    本版：① 高度逻辑回到 v1.33.1「解析一次、置一次 constant」，不每轮重应用、不直接改
//    frame、不 setNeedsLayout、不校验约束对象 —— 与布局系统零冲突；② v1.33.1 的无条件
//    诊断 dump（SSDiag，实锤 height==44 就在 self.constraints、真因是改 constant 不触发
//    重排）使命完成，**整段删除**，不再往设备写诊断日志；③ CPU 优化全部保留（本线重点）：
//    精确命中零递归 + 标签缓存 + 角色快路径 + bringSubviewToFront 守卫。
//
//  ── v1.33.2：高度归零实证修复（已回退，仅存档）──
//    v1.33.1 诊断 dump（无条件落盘）抓到铁证：容器约束其实是
//      · `self` 上：`SAKeyboardTopFuncListView.height == 44`（Masonry 约束）；
//      · `superview` 上：`container.left == parent.left` + `container.bottom == 输入框.top + 1`
//        ⇒ 容器 = left+bottom 定位 + height==44。
//    所以 v1.33.1「找不到 height 约束」的判断是错的（约束就在 self.constraints 里，
//    也找到了、也置 0 了）——真正没归零的原因：**改 constraint.constant 不会自动重排**，
//    Auto Layout 只在下一轮布局时才读 constant；改完不 setNeedsLayout、Soul 也不再触发
//    布局 ⇒ frame 永远停在 44。
//    v1.33.2 修法（三管齐下 + 一道保险）：
//      ① 每轮 layout 都把 height 约束 constant 压回 0（Soul 重置就再压，幂等零开销）；
//      ② 每轮直接改 frame.height=0 —— 视觉立即生效，不等布局周期；
//      ③ setNeedsLayout，让下一轮布局按 constant=0 重算，与 frame 一致（不闪）；
//      ④ 保险：每轮 containsObject 校验缓存的约束还在不在 tv.constraints 里 ——
//         防 Soul 用 Masonry remakeConstraints 换掉约束对象（改旧对象没用）。
//
//  ── v1.33.1：快捷条 CPU 精确化 + 高度仍未塌陷的运行时报错 ──
//    · v1.33.0 实测：左右滑动/点击已失效（alpha=0 + 禁交互生效），但**高度还在没归 0**。
//      静态分析实锤（initWithFrame: 反汇编）：collectionView 是 `.edges.equalTo(容器)` 钉上去的，
//      `setViewHeight:` 只往 ivar 存 float、不碰任何约束 ⇒ 容器自身没有高度约束，高度只能由
//      **父容器**决定（height 约束 / top+bottom 定位 / stack view 皆有可能，不能猜）。
//    · CPU 精确化（老板要求「不要递归、精确命中、省开销」）：
//        ① 删掉 v1.33.0 的递归 SSCollapseTopFuncList —— 键盘路径 layoutSubviews 触发极频繁，
//           而容器 alpha=0 已让整棵子树不可见、UI=NO 已让其不吃触摸，递归逐个子视图再设一遍
//           完全是多余开销 ⇒ 改为容器 + collectionView（属性精确取）O(1) 命中；
//        ② 高度约束解析一次后弱引用缓存（换容器实例自动失效重解析，绝不跨实例复用约束指针）；
//        ③ 阶梯式塌陷：先找 height 约束；找不到就把 bottom 约束 constant 上移「当前高度」
//           （等价高度 0，不动 top，聊天窗口随之顶上来）；
//        ④ 新增**无条件落盘**的诊断 dump（不依赖 log=1）：换容器实例时把父链 3 层 + 涉及本
//           容器的全部约束写进 soulslim.log —— 一次搞清高度到底谁在管，不再纸上谈兵。
//    · 底栏热路径继续省：SSLabelViewOf / SSButtonLabelText 每轮 layout 都遍历按钮整棵子树 +
//      每视图 performSelector 取值 ⇒ 改为按按钮实例缓存（关联对象随实例销毁自动失效，
//      换新按钮自动重解析，superview 链校验防 Soul 换 label 实例后拿到 stale）；
//      SSClassifyRoles 四角色全部已解析且存活时直接返回，跳过整轮子树遍历；
//      bringSubviewToFront: 加「已在最前」守卫（会重排 subviews 数组、还可能触发 layout）。
//    · SSNeutralizeDecorRecursive 保持递归不动：底栏树小（约 20-40 节点）、写入有守卫，
//      且 v1.20 教训是「必须递归关深层装饰吃触摸」—— 为 <2% 的收益引入正确性风险不值。
//
//  ── v1.33.0：移除「聊天列表点头像进私聊」+ 根治聊天输入栏上方快捷条残留（视觉/交互侧）──
//    · 移除 v1.32.x 的「点头像进私聊」功能：hook meetTap / tapHead 整段删除（函数 + 指针 +
//      %ctor 注册 + 段落注释全部清掉）。老板实测不需要，已删干净。
//    · 根治聊天输入栏上方「快捷功能条」(SAKeyboardTopFuncListView) 残留。之前只把 cell 淡出 +
//      把自己高度约束置 0，有两问题：
//        (a) 容器自身可能残留背景/边框，且高度约束若装在 superview 上（或 secondItem==self）
//            就漏找、塌不掉 ⇒ 留一条空白横条；
//        (b) 内部 collectionView 横向滚动/翻页未禁，右滑仍能露出第二页（掷骰子/AI礼物/猜拳等）。
//      本版做法（见 hook_topFuncList_layoutSubviews）：
//        ① 整条容器 alpha=0 —— UIView 的 alpha<0.01 自动移出命中测试+渲染，顺手灭掉空白条，
//           并防止「只归零高度、子视图溢出到下方聊天输入区截走触摸」的回归（聊天窗点不动）；
//        ② 递归把所有子视图（collectionView / cell / guideView）alpha=0 且禁交互；
//        ③ 禁掉 collectionView 的 scrollEnabled/bounces/交互/hidden，防右滑翻页露项；
//        ④ 把 self 上、以及 superview 上「引用 self」的高度约束都塌 0（清空白占位），
//           且每次 layout 重应用（防 Soul 重置）。全程不碰下方聊天输入/键盘区域。
//    【说明】AI 小助手提示条（「小助手将提供实时聊天建议」）老板已在 App 内找到开关手动关闭，
//      本插件不再处理。
//
//  ── v1.31.0：新增「私聊打开自动弹键盘」（TrollFools 注入 App，无条件生效，无开关）──
//    【需求】仿 wctweak 的「进入聊天自动呼出键盘」，做成所有私聊（SOPrivateChatViewController）
//      打开即自动弹出键盘。
//    【实现】Soul 自己就有现成入口 `-[SOPrivateChatViewController popupKeyBoard]`：反汇编确认
//      其内部 = 把主窗口设为 key/visible + `[keyBoardViewVC becomeFirstResponder]`。直接复用它，
//      不自己猜输入框属性（避免版本升级后属性名/层级变动失效）。
//      · 触发点（v1.31.3）：以 v1.31.1（单弹干净）为基线做提速 —— 在 `hook_pcViewDidAppear`
//        末尾 `dispatch_async` 下一帧触发。viewDidAppear 时 push 转场已结束、聊天栏
//        （inputAccessoryView）已上屏，再延一个 runloop tick 即弹，单次干净、不双弹；
//        相比 v1.31.1 的「viewDidAppear + 0.15s 固定延迟」，去掉了那 0.15s 多余等待，更快。
//        （v1.31.2 试过「viewWillAppear 下一帧」仿 wctweak 抢转场帧，但 Soul 聊天栏滞后上屏
//          被 iOS 重渲染 ⇒ 双弹，故回退到 viewDidAppear 时序。）
//      · 幂等（已是首响应者则无副作用）；离场 / 未上屏 / 正在 dismiss 一律早退，绝不误弹。
//      · 只 hook `popupKeyBoard` 这个**无参、无私有签名**的公开入口；不去碰它内部的
//        `keyboardWillShow:` / `keyBoardViewVC` 之类（class-dump 常把标量参数写成 id ⇒ ARC retain 崩溃）。
//      · 排查时 `log=1` 看 `auto_keyboard:` 那条。
//
//  ── v1.30.0：修复「广场刷新后『自己』点不动」—— 底栏按钮判定与 subviews 顺序彻底解耦 ──
//    【根因（v1.29 自己引入的回归）】v1.29 为让聊天文字不被浮层盖住，加了
//    `[barV bringSubviewToFront:chatBtn]`。它会把聊天按钮**移到 bar.subviews 数组末尾**
//    （v1.27 设备 dump：底栏 16 个子视图、5 个 UITabBarButton 在 sv[11..15]，
//     即 sv[11]=星球 sv[12]=广场 sv[13]=发布 sv[14]=聊天 sv[15]=自己），
//    于是数组顺序从 [星球 广场 发布 聊天 自己] 变成 [星球 广场 发布 自己 聊天]。
//    而 v1.28 及以前的代码处处**按序号**取义：`btns[0]`=星球、`btns[2]`=发布、
//    兜底 `idxMap{1,3,4}`=「广场/聊天/自己」。顺序一变，序号语义全错：
//      · 任一轮某个按钮文案取不到时（Soul 刷新态会短暂重建 label），兜底分支就会把
//        **「自己」按钮搬到正中**、聊天搬到 5/6 ⇒ 表现正是「广场滑到刷新位后，
//        自己这个按钮点不动」（按钮已被搬走，原地只剩不可交互的头像图标）；
//      · 还可能误判「发布」⇒ 误杀/漏杀。
//    【修法】
//      · **不再动底栏按钮顺序**：删掉 bar 级 bringSubviewToFront，改为只把 label 提到
//        **它自己按钮内部**的最前；
//      · 底栏按钮**角色化**：按文案一次归类（星球/广场·刷新/聊天/自己）→ 弱引用缓存
//        （`SSClassifyRoles` / `SSRoleView`），此后 hiding / 摆位 / 文字 / 命中判定全部走角色；
//      · **识别不到就保持原位**（`SSLogOnce` 记一条），彻底删掉「按序号猜」的兜底 ——
//        宁可这一轮不动，也绝不把按钮搬错位；
//      · 「发布」改为**几何规则**识别：无任何文案 + 贴近正中 + 不是已知角色（三重保险）；
//      · 中间点击判定格由「±0.115W 估算」改为**聊天按钮真实半宽**（与按钮严格重合）；
//      · 撤销 v1.29 的「长按手势只关一次」短路：Soul 之后还会往底栏加手势，
//        必须每轮幂等关（成本可忽略）。
//    【文字消失】仍按「字色不可见」修，但改为**只在 alpha<0.05 / nil 时才纠正** ——
//      不再无条件把聊天字色改成别的按钮的颜色（那会盖掉选中态高亮）。
//    【诊断】log=1 时新增：角色表快照（状态不变不写）+「自己」「聊天」按钮中心的
//      hitTest 命中链 + 底栏手势清单 + tap 判定日志。复现一次即可判定
//      「按钮被搬走」还是「被浮层吃掉」。
//
//  ── v1.29.0：性能清理（底栏热路径零字符串分配 / 幂等短路）+ 重写「聊天文字可见」──
//    【CPU 审计结论】全工程**没有任何轮询**：无 NSTimer / CADisplayLink / while 循环；
//    仅有 3 处一次性 dispatch_after（刷新态后 0.6s/3s 各纠一次、聊天列表 0.3/0.9/1.8s
//    补救重载），每进程各只排一轮，可忽略。真正的主线程开销在**底栏 layoutSubviews 热路径**：
//      · `SSIsTabBarButton` 原来每次 `NSStringFromClass + containsString` ⇒ 每轮 layout 对
//        十几个子视图各分配一个字符串；**而且 hiding / relayout / neutralize 各扫一遍 subviews**，
//        等于每轮扫 3 遍、分配几十个字符串。
//      · `SSHardKillView` 每轮对同一批视图重复遍历整棵子树（明明早已杀过）。
//      · 键盘快捷条 layoutSubviews（触发更频繁）v1.33.0 的 `SSCollapseTopFuncList` 递归遍历
//        整棵子树；v1.33.1 进一步精确化：容器 alpha=0 已让整棵子树不可见、UI=NO 已让其不吃
//        触摸，递归逐个子视图再设一遍纯属浪费 ⇒ 改为容器 + collectionView 属性精确命中（O(1)），
//        高度约束解析一次后弱引用缓存（换容器实例自动失效重解析）。
//    修法：
//      · `SSIsTabBarButton` 改**缓存类 + isKindOfClass:** ⇒ 零字符串分配；
//        类名判断统一改 `object_getClassName + strstr`（零分配）。
//      · `SSHardKillView` 加**「已隐藏」短路**：已隐藏 ⇒ 整棵子树不可见 ⇒ 直接返回，
//        不再每轮重复遍历（被 Soul 重新显示时下次调用会走完整流程再拆一次）。
//      · 新增 `SSRefreshTabBar`：**按钮列表每轮只算一次**，hiding / relayout / neutralize
//        复用同一份（原来扫 3 遍 → 现在 1 遍）。`SSKillBarLongPress` 加「已处理」标记短路。
//      · **日志默认关闭**（`kVerboseLog = NO`）：干净版零磁盘 IO；排查时 cfg 写 `log=1`。
//    【聊天文字消失】v1.27 日志实锤矛盾点：dump 里聊天 label 始终 `hid=0 a=1.00 txt=聊天`
//      —— **文字对象本身没被隐藏**。所以「消失」只可能是 (a) 字色被改透明，或 (b) 被同层
//      浮层盖住。v1.28 只挂了 KVO 盯 hidden ⇒ 对这两种情况都无效（所以仍消失）。本版改为：
//      · `SSEnsureChatLabelVisible`：把聊天按钮文字色**同步成另一个可见按钮的同主题色**
//        （绝不透明）+ 把聊天按钮 **bringSubviewToFront**（同层浮层盖不住）+ 兜 hidden/alpha。
//      · 新增 hook `-[SOTabBar _updateTabbarItemsTitleColor]`：App 每次刷新标题色后立刻再同步一次。
//
//  ── v1.28.0：清理「干净版」——删死代码 / 去诊断 / 降主线程开销 ──
//    功能已全部正常（三格各就各位、中间可点、不穿透、长按不弹发帖、右滑进空间已禁）。
//    v1.27 设备日志复核：**无 fail / error / 异常**，三格槽位、tap 切 tab、revive guard、
//    home_swipe 全部正常。本版据「删掉没命中的探针 / 冗余」要求做无障碍清理：
//      · **删除 `hitTest:withEvent:` 诊断 hook**（v1.26 后它已无任何功能，却把每次触摸的
//        热路径都 hook 一遍只做打印）⇒ 主线程开销直接归零的那一刀。
//      · **删除整套层级 dump `SSDumpTabBar` + 全部调用点 + 计数器**（纯开发期快照，含
//        `NSStringFromClass` / `NSStringFromCGRect` 等昂贵字符串构造）。
//      · **删除因 hitTest 移除而失效的 `SSFindChatButton` / `SSChatButton` / `gChatBtn`**。
//      · **删除已无用的 `kDiag` 开关**（其唯一的消费者是上面两项诊断）。
//      · 精简噪声日志：去掉每次点击都打的 `[tap] MID hit` / `[tap] switch via`
//        （保留 `[tap] ... FAILED` 供异常时定位）。
//      · 新增「聊天文字保持可见」守护：给聊天按钮的文字 label 挂 KVO，被 Soul 隐藏
//        （刷新态后中间只剩图标没文字）时即刻拨回 —— 事件驱动、零轮询。
//    保留：主动切 tab（tap 手势 + delegate 只在中间格）、掐长按手势、硬屏蔽 + 复活守护。
//
//  ── v1.27.0：修「刷新态聊天文字消失」+ 清理死代码 + 降主线程开销 ──
//    v1.26 设备日志实锤：三格重排全部正确、聊天 label 从 refresh 到 +3s 一直是
//    `txt=聊天 hid=0 a=1.00`；但 **[refresh+3s] dump 之后**日志又冒出一次
//    `hide publish button (idx2)` ⇒ **Soul 在 3 秒后仍在动底栏**，而 dump 到此为止拍不到。
//    真凶：中间那个 `SOTabAnimatedImageView`（46×46，压在 0.5W，覆盖 y≈-4~42，与聊天文字
//    y≈34~47 在 y=34~42 重叠）**只被「一次性 SSHideView」藏了一次**、没挂复活守护 ⇒
//    Soul 晚一点把它再放出来，就盖住了聊天文字（用户看到「聊天两字消失」）。
//    修法：
//      · 中间的 SOTabAnimatedImageView 由「一次性隐藏」升级为 **SSHardKillView +
//        SSGuardAgainstRevive**（硬屏蔽 + KVO 复活守护）⇒ 一被显示就即刻再杀，永不盖字。
//      · 刷新态后的异步纠正点由 0.5/1.4/3/6s 四次**精简为 0.6s / 3s 两次**（dump 证明中间
//        两次无实际作用）。
//    清理（死代码 / 主线程开销）：
//      · **删除整套 KVO 位置守护 `SSFrameGuard` / `SSGuardFrame` / `gGuardTargetX`** ——
//        v1.24 日志证明 `frame guard` 从未触发（Soul 从不挪按钮 center），纯属给多个视图
//        白挂 KVO 观察者的开销。
//      · `SSNeutralizeDecorRecursive` 增加 `hidden` 子树跳过（隐藏子树不参与 hitTest，
//        无需下钻）⇒ 减少每次 layout 的整树递归。
//    保留：v1.26 手势收窄（中间格才切 tab）+ 删除 hitTest 夺回、v1.23 掐长按手势、
//    v1.22 硬屏蔽 + 复活守护。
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
//    chat_reload=1 home_swipe=1 log=0
//    aigc 子开关：aigc_get / aigc_set / aigc_hide / aigc_action（缺省=1）
//  临时想回到「落广场、不折腾」：写 default_chat=0 即可，其余功能不影响。
//  想恢复单聊页右滑进空间：写 home_swipe=0。
//  想看日志排查：写 log=1（会往 Documents/soulslim.log 追加；默认关闭＝零磁盘 IO）。
// ============================================================================

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <substrate.h>
#include <unistd.h>
#include <math.h>
#include <CommonCrypto/CommonDigest.h>
#include <string.h>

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
#ifndef SS_LOG_DEFAULT
#define SS_LOG_DEFAULT 0   // 0=纯净版（编译期完全剥离日志）  1=诊断版（CI 传 -DSS_LOG_DEFAULT=1）
#endif
// v1.47.0：对齐 airpods-volume / SOISM 的「编译期剥离」做法 ——
//   诊断版：三个日志入口转发到真实实现，运行期还能被 cfg log=0/1 关掉；
//   纯净版：入口宏展开成 ((void)0)，**调用点参数不求值**，格式化字面量根本不进二进制，
//          日志实现整段（#if SS_LOG_ON）连编译都不编译 ⇒ 真正的"无日志版"，不是运行时开关。
#define SS_LOG_ON (SS_LOG_DEFAULT != 0)

// 版本号（v1.48.0 起集中在这里）：只用于启动 banner 与日志轮转判断
#define SS_VER "1.49.3"

#if SS_LOG_ON
static BOOL kVerboseLog = SS_LOG_DEFAULT;   // 编译期默认；运行期 cfg log=1/0 可覆盖
#else
#define kVerboseLog 0                       // 纯净版：常量 0，所有 if (kVerboseLog) 恒假
#endif

// 编译期水印：下载后 `strings SoulSlim.dylib | grep SoulSlim_BUILD` 即可确认
// -DSS_LOG_DEFAULT 是否真的送达 clang（v1.38.0 踩过一次：两个包字节完全相同）
__attribute__((used)) static const char kBuildTag[] =
#if SS_LOG_DEFAULT
    "SoulSlim_BUILD=LOG";
#else
    "SoulSlim_BUILD=NOLOG";
#endif

// aigc 子开关（v1.7.0 起的细分，已证与聊天记录无关）
static BOOL kAigcGet        = YES;
static BOOL kAigcSet        = YES;
static BOOL kAigcHide       = YES;
static BOOL kAigcAction     = YES;

#pragma mark - 日志

// 三个入口的宏：必须在函数定义之前声明，纯净版才能把调用点整个抹掉。
#if SS_LOG_ON
static void SSLogImpl(NSString *fmt, ...);
static void SSLogOnceImpl(NSString *key, NSString *fmt, ...);
static void SSLogChangeImpl(NSString *key, NSString *fmt, ...);
#define SSLog(...)            SSLogImpl(__VA_ARGS__)
#define SSLogOnce(key, ...)   SSLogOnceImpl((key), __VA_ARGS__)
#define SSLogChange(key, ...) SSLogChangeImpl((key), __VA_ARGS__)
#else
// 纯净版：宏什么都不做，参数不求值 ⇒ 字符串字面量、stringWithFormat 全部被预处理丢弃
#define SSLog(...)            ((void)0)
#define SSLogOnce(key, ...)   ((void)0)
#define SSLogChange(key, ...) ((void)0)
#endif

#if SS_LOG_ON
static NSString *SSLogPath(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/soulslim.log"];
}

// 日志轮转（v1.48.0）：真机日志实测「换版本不清日志」会把好几版混在一个文件里
// （上一次 543 行里 v1.46.0 占 400 行、v1.47.0 只剩 143 行，排查时极易看串）。
// 这里在启动最早期读首行 banner：版本号对得上就继续追加（同一版本多次启停仍是完整现场），
// 对不上说明是旧版本留下的，直接清空重来。只动本插件自己的 soulslim.log。
static void ss_log_rotate(void) {
    NSString *p = SSLogPath();
    NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:p];
    if (!fh) return;
    NSData *head = [fh readDataOfLength:128];
    [fh closeFile];
    NSString *first = head.length ? [[NSString alloc] initWithData:head encoding:NSUTF8StringEncoding] : nil;
    if (first && [first containsString:[NSString stringWithFormat:@"v%s loaded", SS_VER]]) return;
    [[NSFileManager defaultManager] removeItemAtPath:p error:NULL];
}

static void SSLogImpl(NSString *fmt, ...) {
    if (!kVerboseLog) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[SoulSlim] %@", msg);
    NSString *line = [NSString stringWithFormat:@"[SoulSlim] %@\n", msg];
    FILE *f = fopen(SSLogPath().UTF8String, "a");
    if (f) { fputs(line.UTF8String, f); fclose(f); }
}

// 去重日志：同一个 key 最多写 N 条（底栏 layoutSubviews 是高频路径，排查时不能刷爆日志）。
// 专门给「状态快照 / 未识别角色 / 命中探针」这类会反复触发的诊断用。
static void SSLogOnceImpl(NSString *key, NSString *fmt, ...) {
    if (!kVerboseLog) return;
    static NSMutableDictionary<NSString *, NSNumber *> *seen = nil;
    if (!seen) seen = [NSMutableDictionary dictionary];
    NSInteger n = [seen[key] integerValue];
    if (n >= 6) return;
    seen[key] = @(n + 1);
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    SSLogImpl(@"[%@] %@", key, msg);
}

// 变化日志：同 key 的内容与上次**不同**才写一条（v1.36.0）。
// 用于 snap 状态机这类「同一方法反复被调、但值会随首次/二次查看变化」的诊断——
// SSLogOnce 有 6 条上限，第一次点开就把额度用光，看不到第二次的状态，故单独一套。
// 每 key 上限 40 条，防滚动列表把日志刷爆。
static void SSLogChangeImpl(NSString *key, NSString *fmt, ...) {
    if (!kVerboseLog || !fmt) return;
    va_list ap; va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    if (!msg) return;
    static NSMutableDictionary<NSString *, NSString *> *lastMsg = nil;
    static NSMutableDictionary<NSString *, NSNumber *> *cnt = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        lastMsg = [NSMutableDictionary dictionary];
        cnt     = [NSMutableDictionary dictionary];
    });
    @synchronized (lastMsg) {
        if ([lastMsg[key] isEqualToString:msg]) return;
        NSInteger n = [cnt[key] integerValue];
        if (n >= 40) return;
        cnt[key]     = @(n + 1);
        lastMsg[key] = msg;
    }
    SSLogImpl(@"[%@] %@", key, msg);
}
#endif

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
// ⚡ 快路径（v1.29.0）：若该视图**已经处于隐藏状态**，整棵子树都不可能被看见，
//    无需再遍历（底栏 layoutSubviews 高频调用，这棵树的 walk 是实打实的主线程开销）。
//    一旦 Soul 把它重新显示（hidden → NO），下次调用就会走完整流程重新拆掉手势/enabled。
//    （这比「关联对象记已杀」更简单，也避免子视图被单独复活时失去兜底。）
static void SSHardKillView(UIView *v) {
    if (!v) return;
    if (v.hidden) return;                    // 已隐藏 ⇒ 子树不可见 ⇒ 短路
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

// ---- 文字可见守护（事件驱动，零轮询）-----------------------------------------
// 「广场往下滑到刷新位后，中间『聊天』两字消失」：Soul 在刷新态之后会用一次异步动作
// 把「聊天」按钮的文字 label setHidden:YES（此时图标仍在，所以只剩图标没文字）。
// 这里给聊天 label 挂 KVO：一旦 hidden 被改成 YES 就立刻拨回可见。
// 采用与复活守护相同的模式：单例观察者永不释放（满足 KVO 约束）、拨回后状态已对 ⇒ 收敛不递归。
@interface SSKeepVisibleGuard : NSObject
@end
@implementation SSKeepVisibleGuard
- (void)observeValueForKeyPath:(NSString *)kp ofObject:(id)obj
                        change:(NSDictionary *)ch context:(void *)ctx {
    if (![obj isKindOfClass:[UIView class]]) return;
    UIView *v = (UIView *)obj;
    if (v.hidden) v.hidden = NO;                 // 被隐藏 → 拨回；拨回后 hidden 已 NO，天然收敛
}
@end

static SSKeepVisibleGuard *gKeepVisibleGuard = nil;
static void SSGuardKeepVisible(UIView *v) {
    if (!v) return;
    static const void *kKeepKey = &kKeepKey;
    if (objc_getAssociatedObject(v, kKeepKey)) return;
    if (!gKeepVisibleGuard) gKeepVisibleGuard = [SSKeepVisibleGuard new];
    objc_setAssociatedObject(v, kKeepKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [v addObserver:gKeepVisibleGuard forKeyPath:@"hidden"
           options:NSKeyValueObservingOptionNew context:NULL];
}

// 取按钮内承载文字的 label 视图（用于文字可见守护 + 置顶）。
// ⚡ v1.33.1 CPU：底栏 layoutSubviews 是高频路径，原实现每轮都遍历按钮整棵子树、
//   每个子视图走一次 performSelector 取值 —— label 实例在按钮生命周期内稳定，
//   解析一次后按按钮实例缓存（关联对象随实例销毁自动失效，换新按钮自动重解析）。
//   缓存命中只做一次指针比较；另加 superview 链校验防 Soul 换 label 实例后拿到 stale。
static const void *kLabelViewCacheKey = &kLabelViewCacheKey;
static const void *kLabelTextCacheKey = &kLabelTextCacheKey;

static UIView *SSLabelViewOf(UIView *btn) {
    if (!btn) return nil;
    id cached = objc_getAssociatedObject(btn, kLabelViewCacheKey);
    if (cached) {
        if (cached == (id)[NSNull null]) return nil;
        UIView *lv = (UIView *)cached;
        if (lv.superview == btn || lv.superview.superview == btn) return lv;  // 仍在按钮内 ⇒ 缓存有效
        objc_setAssociatedObject(btn, kLabelViewCacheKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);  // 被换掉了 ⇒ 重解析
    }
    UIView *found = nil;
    for (UIView *sv in btn.subviews) {
        id t = SSCall0(sv, @"text");
        if ([t isKindOfClass:[NSString class]] && [(NSString *)t length] > 0) { found = sv; break; }
        for (UIView *sv2 in sv.subviews) {
            id t2 = SSCall0(sv2, @"text");
            if ([t2 isKindOfClass:[NSString class]] && [(NSString *)t2 length] > 0) { found = sv2; break; }
        }
        if (found) break;
    }
    objc_setAssociatedObject(btn, kLabelViewCacheKey,
                             found ?: (id)[NSNull null], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return found;
}

// ---- 位置守护已删除（v1.27.0）----
// v1.24 设备日志实锤：`frame guard` **一次都没打印** ⇒ Soul 从没挪过按钮 center，
// 「按钮被挪走 ⇒ 中间点不动」这个假设是错的。整套 KVO 盯 center 的守护（SSFrameGuard /
// SSGuardFrame / gGuardTargetX）属**零触发的死代码**，还平白给多个视图挂了 KVO 观察者
// （每次 center 变化都回调）⇒ 全部删除，减少主线程无谓开销。

static NSString *SSButtonLabelText(UIView *btn) {
    // ⚡ v1.33.1 CPU：同 SSLabelViewOf —— tab 按钮文字静态，解析一次按实例缓存。
    if (!btn) return nil;
    id cached = objc_getAssociatedObject(btn, kLabelTextCacheKey);
    if (cached) return (cached == (id)[NSNull null]) ? nil : (NSString *)cached;
    NSString *found = nil;
    for (UIView *sv in btn.subviews) {
        id t = SSCall0(sv, @"text");
        if ([t isKindOfClass:[NSString class]] && [(NSString *)t length] > 0) { found = t; break; }
        for (UIView *sv2 in sv.subviews) {
            id t2 = SSCall0(sv2, @"text");
            if ([t2 isKindOfClass:[NSString class]] && [(NSString *)t2 length] > 0) { found = t2; break; }
        }
        if (found) break;
    }
    objc_setAssociatedObject(btn, kLabelTextCacheKey,
                             found ?: (id)[NSNull null], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return found;
}

// ⚡ 性能：缓存类对象，用 isKindOfClass:（零字符串分配）替代 NSStringFromClass+containsString。
//    底栏 layoutSubviews 高频触发，每轮都要对十几个子视图判类型 —— 原来每次都在分配字符串。
static Class SSTabBarButtonClass(void) {
    static Class c = NULL;
    if (!c) c = NSClassFromString(@"UITabBarButton");
    return c;
}
static Class SSTabOverlayClass(void) {          // SOTabAnimatedImageView（正中凸起大图）
    static Class c = NULL;
    if (!c) c = NSClassFromString(@"SOTabAnimatedImageView");
    return c;
}
static BOOL SSIsTabBarButton(UIView *v) {
    Class c = SSTabBarButtonClass();
    if (c) return [v isKindOfClass:c];
    return [NSStringFromClass([v class]) containsString:@"TabBarButton"];
}

static CGFloat SSBarWidth(id bar) {
    CGFloat w = ((UIView *)bar).bounds.size.width;
    return (w > 0) ? w : 430.0;
}

#pragma mark - 底栏按钮「角色化」表（v1.30.0：与 subviews 顺序彻底解耦）

// 为什么必须有这张表（v1.29 的「自己点不动」根因）：
//   v1.29 为了让聊天文字不被浮层盖住，加了 `[barV bringSubviewToFront:chatBtn]`。
//   `bringSubviewToFront:` 会把聊天按钮**移到 bar.subviews 数组末尾**（实测底栏 16 个子视图，
//   5 个 UITabBarButton 排在最后：… sv[14]=聊天 sv[15]=自己），于是数组顺序
//   从 [星球 广场 发布 聊天 自己] 变成 [星球 广场 发布 自己 聊天]。
//   而旧代码处处按**序号**取义：`btns[0]`当星球、`btns[2]`当发布、
//   兜底 `idxMap{1,3,4}` 当「广场/聊天/自己」。顺序一变 ⇒ 序号语义全错：
//     · 某一轮如果某个文案取不到（Soul 刷新态会短暂重建 label），兜底分支就会把
//       **「自己」按钮搬到正中**（btns[3]）、把聊天搬到 5/6 ⇒ 看上去就是
//       「广场刷新后，自己这个按钮点不动了」（按钮已被搬走，原地只剩不可交互的头像图标）。
//     · 更糟：`btns[2]` 可能已不是发布 ⇒ 误杀/漏杀。
//   修法（本版）：
//     ① **不再动底栏按钮顺序**（去掉 bringSubviewToFront，改为只把 label 提到它自己按钮内的最前）；
//     ② 归类改成**按文案**一次识别、弱引用缓存（星球/广场·刷新/聊天/自己），此后一切判定走角色；
//     ③ **识别不到就不动**（绝不按序号猜），彻底消除「按钮被搬错位」的可能。
typedef NS_ENUM(NSInteger, SSBtnRole) {
    SSBtnRolePlanet = 0,   // 星球（隐藏）
    SSBtnRoleSquare,       // 广场（刷新态文案会变成「刷新」）
    SSBtnRoleChat,         // 聊天
    SSBtnRoleMine,         // 自己
    SSBtnRoleCount,
};
static const char *kRoleName[SSBtnRoleCount] = { "planet", "square", "chat", "mine" };

static __weak UIView *gRoleBtn[SSBtnRoleCount];   // 角色 -> 按钮（弱引用）
static __weak UIView *gRoleBar = nil;             // 这些角色属于哪条底栏

static BOOL SSRoleAlive(SSBtnRole r, UIView *bar) {
    UIView *v = gRoleBtn[r];
    return (v != nil && v.superview == bar);      // 被移出底栏 / 被重建 ⇒ 缓存失效
}
static void SSRoleSet(SSBtnRole r, UIView *v, NSString *why) {
    if (v == gRoleBtn[r]) return;
    gRoleBtn[r] = v;
    SSLog(@"role: %s = %@ (%@) f=%@", kRoleName[r], NSStringFromClass([v class]), why,
          NSStringFromCGRect(v.frame));
}

// 归类：只认「文案」。识别不到就保留上一次缓存，不猜、不移。
// 「发布」不在这里归类 —— 它是无文案的正中空壳，由 hiding 步骤按几何规则处理。
static void SSClassifyRoles(UIView *bar, NSArray<UIView *> *btns) {
    if (gRoleBar != bar) {                        // 换了一条底栏 ⇒ 清表重来
        gRoleBar = bar;
        for (int i = 0; i < SSBtnRoleCount; i++) gRoleBtn[i] = nil;
    }
    for (int i = 0; i < SSBtnRoleCount; i++) if (!SSRoleAlive((SSBtnRole)i, bar)) gRoleBtn[i] = nil;

    // ⚡ v1.33.1 CPU：四个角色全部已解析且存活 ⇒ 直接返回，跳过整轮「每按钮两深层子树
    //   遍历 + performSelector 取值」。角色失效（重建/被移出）时上一行已清表，自然重解析。
    BOOL allResolved = YES;
    for (int i = 0; i < SSBtnRoleCount; i++) if (!gRoleBtn[i]) { allResolved = NO; break; }
    if (allResolved) return;

    for (UIView *b in btns) {
        NSString *lab = SSButtonLabelText(b);
        if (!lab.length) continue;
        if ([lab isEqualToString:@"星球"])                              SSRoleSet(SSBtnRolePlanet, b, lab);
        else if ([lab isEqualToString:@"广场"] || [lab isEqualToString:@"刷新"]) SSRoleSet(SSBtnRoleSquare, b, lab);
        else if ([lab isEqualToString:@"聊天"])                          SSRoleSet(SSBtnRoleChat,   b, lab);
        else if ([lab isEqualToString:@"自己"])                          SSRoleSet(SSBtnRoleMine,   b, lab);
    }
}

// 取角色按钮（失效返回 nil）——所有使用点都必须走这里，绝不再用 btns[i]。
static UIView *SSRoleView(SSBtnRole r, UIView *bar) {
    return SSRoleAlive(r, bar) ? gRoleBtn[r] : nil;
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

// Soul 会在中间区（原「发布」凸起按钮处）挂一个长按手势（触发发帖）。这里把它关掉，
// 避免「长按中间弹出发贴」。与切 tab 的 tap 手势互不影响。
// ⚠️ v1.30.0：撤销 v1.29 的「已处理就跳过」短路 —— Soul 会在**之后**（如刷新态）再往
//    底栏加手势，一旦提前打了标记，晚到的手势就永远关不掉（关长按是每次 layout 都该做的
//    廉价幂等动作：底栏手势最多两三条，遍历成本可忽略）。
static void SSKillBarLongPress(UIView *barV) {
    for (UIGestureRecognizer *g in barV.gestureRecognizers) {
        // ⚡ 零分配：用 object_getClassName + strstr，避免 NSStringFromClass。
        const char *cn = object_getClassName(g);
        if ([g isKindOfClass:[UILongPressGestureRecognizer class]] || strstr(cn, "LongPress")) {
            if (g.enabled) { g.enabled = NO; SSLog(@"bar: disable long-press recognizer %s", cn); }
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
    // 横向半宽：已知「聊天」按钮时**直接用它的真实半宽**（判定格与按钮严格重合，
    // 绝不会碰到左右两格）；未知时退回 0.115W 兜底。
    CGFloat halfW = W * 0.115;
    UIView *chat = SSRoleView(SSBtnRoleChat, barV);
    if (chat && chat.frame.size.width > 1.0) halfW = chat.frame.size.width / 2.0;
    if (fabs(p.x - W / 2.0) > halfW) return NO;       // 横向：仅中间格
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
    CGPoint p = [g locationInView:bar];
    BOOL mid = SSIsMidZone(bar, p);
    SSLogOnce(@"tapbegin", @"tap shouldBegin p=(%.0f,%.0f) bar=%.0fx%.0f -> %@",
              p.x, p.y, bar.bounds.size.width, bar.bounds.size.height, mid ? @"MID(接手)" : @"放行");
    return mid;
}
- (void)onTap:(UITapGestureRecognizer *)g {
    UIView *bar = g.view;
    if (!bar) return;
    CGPoint p = [g locationInView:bar];
    if (SSIsMidZone(bar, p)) {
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

static void SSApplyTabBarHidingWithButtons(id bar, NSArray<UIView *> *btns) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    if (!btns) btns = SSOrderedTabBarButtons(barV);

    // 星球：按**角色**取（v1.30.0 起不再用 btns[0] —— 序号会被任何重排打乱）。
    if (kHidePlanet) {
        UIView *b = SSRoleView(SSBtnRolePlanet, barV);
        if (b) {
            if (!b.hidden) SSLog(@"hide 星球按钮");
            SSHardKillView(b);               // 硬屏蔽：复活也不再有交互能力
            SSGuardAgainstRevive(b);         // 复活即刻再杀
        }
    }

    // 发布：**按几何规则**识别 —— 无任何文案的正中空壳 UITabBarButton
    //（v1.27 dump：BTN[2] f={174,1,82,48} 无 subviews；聊天按钮有 sub[1] label 文案）。
    // 三重保险，避免误杀：① 必须有文案的按钮一律跳过；② 必须是已知角色之外的按钮；
    // ③ 必须贴近正中（自己/广场离正中 140+px，绝不可能被误判）。
    if (kHidePublish && btns.count >= 5) {
        CGFloat midX = barV.bounds.size.width / 2.0;
        for (UIView *sv in btns) {
            if (sv == gRoleBtn[SSBtnRoleSquare] ||
                sv == gRoleBtn[SSBtnRoleChat]   ||
                sv == gRoleBtn[SSBtnRoleMine]   ||
                sv == gRoleBtn[SSBtnRolePlanet]) continue;
            if (sv.hidden) continue;                       // 已经是死的
            NSString *lab = SSButtonLabelText(sv);
            if (lab.length) continue;                      // 有文案 ⇒ 不是发布空壳
            if (fabs(sv.center.x - midX) > 40.0) continue; // 不在正中
            SSLog(@"hide 发布空壳按钮 f=%@", NSStringFromCGRect(sv.frame));
            SSHardKillView(sv);
            SSGuardAgainstRevive(sv);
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
            case 1: SSMoveIconCenterX(v, W * (1.0 / 6.0)); break;
            case 3: SSMoveIconCenterX(v, W * 0.5);         break;
            case 4: SSMoveIconCenterX(v, W * (5.0 / 6.0)); break;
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
        if (SSIsTabBarButton(sv)) continue;                 // 按钮自身（含内部 label）保留可交互
        if (sv.hidden) continue;                            // ⚡隐藏子树不参与 hitTest，无需下钻（省遍历）
        if (sv.userInteractionEnabled) sv.userInteractionEnabled = NO;
        SSNeutralizeDecorRecursive(sv);                     // 继续下钻，关掉深层装饰
    }
}

static void SSNeutralizeDecorWithButtons(id bar, NSArray<UIView *> *btns) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    if (!btns) btns = SSOrderedTabBarButtons(barV);
    if (btns.count < 3) return;                 // 按钮还没建好 → 先不动，避免误伤

    // ① 硬屏蔽「正中」的发布凸起大图（SOTabAnimatedImageView，46×46，位于 0.5W，覆盖 y≈-4~42）：
    //    它不属于任何 outlet，发布被隐藏时它也必须藏；否则刷新态一旦被 Soul 放出，就正好压在
    //    「被移到正中的聊天按钮」上 —— 既挡点击、也**盖住聊天文字**（用户看到「聊天两字消失」）。
    //    ⚠️ v1.27.0：Soul 会在刷新态之后**很晚**又把它放出来（日志 [refresh+3s] dump 之后又冒出
    //    `hide publish button (idx2)`）⇒ 此前只做「一次性 SSHideView」，晚到的显示没兜住，所以
    //    文字会消失。改为硬屏蔽（连子树交互/手势一起拆）+ **挂复活守护**：一被显示就即刻再杀。
    //    ⚡ v1.29.0：类名判断改用缓存类（零字符串分配）；SSHardKillView 内部有「已杀」标记，
    //    重复调用不再遍历子树。
    Class ovCls = SSTabOverlayClass();
    CGFloat midX = barV.bounds.size.width / 2.0;
    for (UIView *sv in barV.subviews) {
        BOOL isOverlay = ovCls ? [sv isKindOfClass:ovCls]
                               : [NSStringFromClass([sv class]) containsString:@"SOTabAnimatedImageView"];
        if (isOverlay && fabs(sv.center.x - midX) < 40.0) {
            if (!sv.hidden || sv.alpha > 0.01) SSLog(@"hide center publish overlay (0.5W)");
            SSHardKillView(sv);
            SSGuardAgainstRevive(sv);
        }
    }

    // ② 递归去交互（含深层），再确保三个可见按钮可交互。
    SSNeutralizeDecorRecursive(barV);
    for (UIView *b in btns) {
        if (!b.hidden && b.alpha > 0.01) b.userInteractionEnabled = YES;
    }
}
static void SSNeutralizeDecor(id bar) { SSNeutralizeDecorWithButtons(bar, nil); }

// 「聊天」文字保持可见（v1.30.0 重写）
// 现象：广场滑到刷新位后，中间「聊天」两个字消失（图标还在）。
// 设备日志铁证：label 的 hid=0 / alpha=1.00 / text=聊天 —— **文字对象本身没被隐藏**，
// 所以「消失」只可能是「字色被改成了不可见（clear / alpha≈0）」。
// 对策（随 layout 幂等执行、零轮询）：
//   ① 只在字色**确实不可见**时才纠正（alpha≈0 或 nil）⇒ 不去覆盖正常的选中/未选中主题色；
//   ② 顺手兜 hidden/alpha（KVO 守护保留作即时兜底）；
//   ③ 把 label 提到**它自己按钮内**的最前（防按钮内兄弟视图遮挡）——
//      ⚠️ 绝不再 `[barV bringSubviewToFront:chatBtn]`：那会把按钮挪到 subviews 末尾、
//         打乱底栏子视图顺序（v1.29「自己点不动」的元凶，见上方角色表注释）。
static void SSEnsureChatLabelVisible(UIView *barV) {
    UIView *chatBtn = SSRoleView(SSBtnRoleChat, barV);
    if (!chatBtn) return;
    UIView *lv = SSLabelViewOf(chatBtn);
    if (!lv) return;

    if (lv.hidden) { lv.hidden = NO; SSLogOnce(@"chatfix", @"chat label: hidden=YES -> 拨回可见"); }
    if (lv.alpha < 1.0) lv.alpha = 1.0;
    SSGuardKeepVisible(lv);                      // 即时兜底：被隐藏的瞬间拨回

    if ([lv isKindOfClass:[UILabel class]]) {
        UILabel *cl = (UILabel *)lv;
        UIColor *cur = cl.textColor;
        BOOL invisible = (cur == nil) ||
                         (CGColorGetAlpha(cur.CGColor) < 0.05) ||
                         (cur == [UIColor clearColor]);
        if (invisible) {
            UIColor *ref = nil;
            for (int r = 0; r < SSBtnRoleCount && !ref; r++) {
                if (r == SSBtnRoleChat) continue;
                UIView *b = SSRoleView((SSBtnRole)r, barV);
                if (!b || b.hidden || b.alpha < 0.01) continue;
                UIView *rl = SSLabelViewOf(b);
                if ([rl isKindOfClass:[UILabel class]] && ((UILabel *)rl).textColor) {
                    UIColor *c = ((UILabel *)rl).textColor;
                    if (CGColorGetAlpha(c.CGColor) >= 0.05) ref = c;   // 参考色必须本身可见
                }
            }
            if (!ref) ref = [UIColor labelColor];
            cl.textColor = ref;
            SSLog(@"chat label: 字色不可见 %@ -> 修正为 %@", cur, ref);
        }
    }
    // ⚡ v1.33.1 CPU：bringSubviewToFront: 会重排按钮的 subviews 数组、还可能触发 layout，
    //    而底栏 layoutSubviews 是高频路径。原实现每轮无条件调用 —— 加「已在最前」守卫，
    //    绝大多数轮次直接跳过，一次数组操作都不做。
    if (chatBtn.subviews.lastObject != lv) [chatBtn bringSubviewToFront:lv];  // 只在按钮内部置顶，不动底栏按钮顺序
}

static void SSRelayoutTabBarWithButtons(id bar, NSArray<UIView *> *btns) {
    if (!kRelayoutTabBar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    CGFloat W = SSBarWidth(bar);
    if (!btns) btns = SSOrderedTabBarButtons(barV);

    // 先按文案归类（星球/广场·刷新/聊天/自己），再**按角色**摆位。
    SSClassifyRoles(barV, btns);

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

    // ⚠️ v1.30.0：**只按角色搬**，识别不到就保持原位（宁可不动，也绝不按序号猜 ——
    //    序号一错就会把「自己」搬到正中，表现为「自己点不动」）。
    static const SSBtnRole kMoveRoles[3] = { SSBtnRoleSquare, SSBtnRoleChat, SSBtnRoleMine };
    static const CGFloat   kMoveFrac[3]  = { 1.0 / 6.0, 0.5, 5.0 / 6.0 };
    for (int i = 0; i < 3; i++) {
        UIView *v = SSRoleView(kMoveRoles[i], barV);
        if (!v) {
            // 注意：SSLogOnce 现在是宏，第一个参数里不能出现「顶层逗号」——
            // 原来写成 SSLogOnce([NSString stringWithFormat:@"unresolved-%s", x], ...)
            // 会被预处理器按逗号切成两个参数（方括号不参与括号配对）。先拼好再传。
            NSString *uKey = [NSString stringWithFormat:@"unresolved-%s", kRoleName[kMoveRoles[i]]];
            SSLogOnce(uKey, @"relayout: 角色 %s 未识别 → 保持原位（不猜）", kRoleName[kMoveRoles[i]]);
            continue;
        }
        SS_MOVE_BTN(v, W * kMoveFrac[i]);
    }
    #undef SS_MOVE_BTN

    // 「聊天」文字保持可见（只在字色不可见时纠正 + 按钮内置顶 + 兜 hidden/alpha）。
    SSEnsureChatLabelVisible(barV);

    // 图标/头像跟按钮一起走（关键：否则图标留在 5 等分位，中间 0.5W 点不动）
    SSRelayoutTabBarIcons(barV);

    // 兜底：装饰视图一律不吃触摸，保证任何浮层都抢不走按钮的点击（复用同一份按钮列表）。
    SSNeutralizeDecorWithButtons(barV, btns);

    // 掐掉 bar 自身的长按手势（防「长按中间弹发帖」）。
    SSKillBarLongPress(barV);

    // ★ 主动切「聊天」tab：装 tap 手势（v1.25.0 正解，见上方注释）
    SSInstallTapGesture(barV);
}

// 诊断快照（仅 log=1 时写，且**状态不变就不写** ⇒ 不会刷日志）：
//   ① 四个角色的按钮位置/hidden/alpha/交互；
//   ② 「自己」按钮**中心**的命中链 —— 一眼看出它是被自己按钮接住，还是被某个浮层吃掉。
//      （「自己点不动」只要复现一次，这行日志就能判定是「按钮被搬走」还是「被遮挡」。）
#if SS_LOG_ON   // 纯净版整段不编译（连 "BAR hit(自己中心 ..." 这类字面量都不进二进制）
static NSString *SSHitChain(UIView *v) {
    NSMutableString *s = [NSMutableString string];
    int n = 0;
    for (UIView *cur = v; cur && n < 5; cur = cur.superview, n++) {
        if (n) [s appendString:@" < "];
        [s appendFormat:@"%@", NSStringFromClass([cur class])];
    }
    return s.length ? s : @"(nil)";
}

static void SSLogBarState(UIView *barV) {
    if (!kVerboseLog) return;
    NSMutableString *sig = [NSMutableString string];
    for (int r = 0; r < SSBtnRoleCount; r++) {
        UIView *v = SSRoleView((SSBtnRole)r, barV);
        [sig appendFormat:@"%s:%@ ", kRoleName[r],
            v ? [NSString stringWithFormat:@"x=%.1f hid=%d a=%.2f ui=%d",
                 v.frame.origin.x, (int)v.hidden, (int)(v.alpha * 100), (int)v.userInteractionEnabled]
              : @"(nil)"];
    }
    static NSString *last = nil;
    if (last && [last isEqualToString:sig]) return;      // 状态没变 → 不写
    last = [sig copy];
    SSLog(@"BAR %@", sig);

    UIView *mine = SSRoleView(SSBtnRoleMine, barV);
    if (mine && mine.frame.size.width > 1.0) {
        // v1.49.2：用 convertRect:toView: 统一换算（原来 convertPoint:fromView:mine 传的是自己，
        // 角色视图都在 UITabBarButton 内部、坐标空间被中间层套过，算出来 x=705 直接超出 430 宽的底栏，
        // 于是永远打印「被它挡住」。纯诊断日志，但一直误报会误导判断。）
        CGRect r = [mine convertRect:mine.bounds toView:barV];
        CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
        UIView *hit = [barV hitTest:c withEvent:nil];
        BOOL ok = (hit == mine || [hit isDescendantOfView:mine]);
        // v1.49.3：首次布局那一刻按钮还没挂到 bar 上，这里必然报「被它挡住」，
        // 紧接着第二轮布局就正常（真机日志里同一次启动先报 nil/SOTabBar、下一行就「自己按钮(正常)」）。
        // 误报会误导排障，改成去重（最多 6 条），真有拦截时照样看得到。
        if (ok) SSLog(@"BAR hit(自己中心 %.0f,%.0f) -> 自己按钮(正常)", c.x, c.y);
        else SSLogOnce(@"bar_hit_mine_bad", @"BAR hit(自己中心 %.0f,%.0f) -> %@ ⇒ 被它挡住/按钮不在此处！",
                       c.x, c.y, SSHitChain(hit));
    }
    UIView *chat = SSRoleView(SSBtnRoleChat, barV);
    if (chat && chat.frame.size.width > 1.0) {
        CGRect r = [chat convertRect:chat.bounds toView:barV];
        CGPoint c = CGPointMake(CGRectGetMidX(r), CGRectGetMidY(r));
        UIView *hit = [barV hitTest:c withEvent:nil];
        BOOL ok = (hit == chat || [hit isDescendantOfView:chat]);
        SSLog(@"BAR hit(聊天中心 %.0f,%.0f) -> %@", c.x, c.y,
              ok ? @"聊天按钮(正常)" : [NSString stringWithFormat:@"%@", SSHitChain(hit)]);
    }
    SSLog(@"BAR gestures=%lu", (unsigned long)barV.gestureRecognizers.count);
    for (UIGestureRecognizer *g in barV.gestureRecognizers)
        SSLog(@"BAR   gesture %@ en=%d", NSStringFromClass([g class]), (int)g.enabled);
}

#endif

// 每轮 layout 一次到位：按钮列表只扫一遍，hiding / relayout / neutralize 复用同一份。
//（原来 hiding / relayout / neutralize 各自扫一遍 subviews，是底栏最热路径上的重复开销。）
static void SSRefreshTabBar(id bar) {
    if (!bar || ![bar isKindOfClass:[UIView class]]) return;
    UIView *barV = (UIView *)bar;
    NSArray<UIView *> *btns = SSOrderedTabBarButtons(barV);
    if (btns.count < 3) return;                 // 按钮还没建好 → 先不动，避免误伤
    SSClassifyRoles(barV, btns);                // ① 先归类（角色表是全流程的判据）
    SSApplyTabBarHidingWithButtons(bar, btns);  // ② 藏星球 / 发布
    SSRelayoutTabBarWithButtons(bar, btns);     // ③ 按角色摆位 + 文字/图标/手势
#if SS_LOG_ON
    SSLogBarState(barV);                        // ④ 诊断快照（log=1，去重）
#endif
}

#pragma mark - SOTabBar hooks

static BOOL gInTabBarLayout = NO;

static void (*orig_setupTabBarLottieItems)(id, SEL);
static void hook_setupTabBarLottieItems(id self, SEL _cmd) {
    orig_setupTabBarLottieItems(self, _cmd);
    SSRecordIconSlots(self);          // 位置仍是原始值 → 先记录槽位
    SSRefreshTabBar(self);
}

static void (*orig_tabBarLayoutSubviews)(id, SEL);
static void hook_tabBarLayoutSubviews(id self, SEL _cmd) {
    orig_tabBarLayoutSubviews(self, _cmd);
    if (gInTabBarLayout) return;
    gInTabBarLayout = YES;
    // 逐步补记槽位：对「尚未记录」的 outlet，仅当位置仍接近某槽位原始中心时才记录
    // （内部按名字去重 + 位置校验）。这样后创建的 userItem 也能被补上。
    SSRecordIconSlots(self);
    SSRefreshTabBar(self);
    gInTabBarLayout = NO;
}

// 防重建：Soul 重建/刷新 Lottie、切主题、切 tab、进上传态时都会重摆这些图标，
// 每次跑完原实现后我们都再纠正一次隐藏 + 位置。
static void (*orig_updateTabBarLottieItems)(id, SEL);
static void hook_updateTabBarLottieItems(id self, SEL _cmd) {
    if (orig_updateTabBarLottieItems) orig_updateTabBarLottieItems(self, _cmd);
    SSRefreshTabBar(self);
}
static void (*orig_tabBarUpdateUI)(id, SEL);
static void hook_tabBarUpdateUI(id self, SEL _cmd) {
    if (orig_tabBarUpdateUI) orig_tabBarUpdateUI(self, _cmd);
    SSRefreshTabBar(self);
}
static void (*orig_tabBarUpdateUIWithNeedLoad)(id, SEL, BOOL);
static void hook_tabBarUpdateUIWithNeedLoad(id self, SEL _cmd, BOOL need) {
    if (orig_tabBarUpdateUIWithNeedLoad) orig_tabBarUpdateUIWithNeedLoad(self, _cmd, need);
    SSRefreshTabBar(self);
}
// playAnimationAppearIndex:disappearIndex: 会按索引 setHidden: 各 Lottie（可能把发布/刷新的
// 图标又放出来），跑完必须再纠正一次。
static void (*orig_tabBarPlayAnimation)(id, SEL, NSInteger, NSInteger);
static void hook_tabBarPlayAnimation(id self, SEL _cmd, NSInteger appear, NSInteger disappear) {
    if (orig_tabBarPlayAnimation) orig_tabBarPlayAnimation(self, _cmd, appear, disappear);
    SSRefreshTabBar(self);
}

// App 每次刷新 tab 标题色（切主题 / 皮肤 / 刷新态）后，立刻把聊天按钮的文字色同步回来 ——
// 这是「聊天两字消失 ＝ 字色被改成透明」那条路径的正面拦截（v1.29.0）。
static void (*orig_updateTabbarItemsTitleColor)(id, SEL);
static void hook_updateTabbarItemsTitleColor(id self, SEL _cmd) {
    if (orig_updateTabbarItemsTitleColor) orig_updateTabbarItemsTitleColor(self, _cmd);
    if (!kRelayoutTabBar || ![self isKindOfClass:[UIView class]]) return;
    SSEnsureChatLabelVisible((UIView *)self);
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

    // 刷新态后 Soul 还会再动一次底栏（异步），补两个关键纠正点把改动纠回来：
    //   · +0.6s：刷新态动画基本落定；
    //   · +3s  ：Soul 在更晚还会再动一次（日志 [refresh+3s] 后又冒 hide publish）。
    //   晚到的「中间覆盖层被放出」由 SSGuardAgainstRevive 守护兜住，不依赖异步重排。
    //   · 异步（脱离当前 layout 时序）⇒ 不会在最外层 layout 内递归改 frame；
    //   · SSRelayoutTabBar 内部「位置已对则不改」（|Δx|>0.5 才动）⇒ 状态收敛、不会死循环。
    static int gRecheckRounds = 0;
    if (gRecheckRounds < 1) {                 // 每进程最多排一轮
        gRecheckRounds++;
        __weak UIView *wb = (UIView *)self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *bar = wb; if (!bar) return;
            SSRefreshTabBar(bar);
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIView *bar = wb; if (!bar) return;
            SSRefreshTabBar(bar);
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
    if (n) SSLogOnce(@"home_swipe",
                     @"home_swipe: disabled %ld right-swipe recognizer(s) on %@",
                     (long)n, NSStringFromClass([vc class]));
}

// ── 私聊打开自动弹键盘（v1.31.0 新增，v1.31.3 提速优化）──
// 仿 wctweak 的「进入聊天自动呼出键盘」：进私聊页 → 等聊天栏（inputAccessoryView 容器）真正
// 上屏后再让输入框成为第一响应者，键盘随聊天栏一起干净升起（单弹）。Soul 自己就有现成入口
// `-[SOPrivateChatViewController popupKeyBoard]`：反汇编确认其内部 = 把主窗口设为
// key/visible + `[keyBoardViewVC becomeFirstResponder]`，直接复用它，不再自己猜输入框属性
// （避免版本升级后属性名/层级变动失效）。
// ⚠️ 只有 `popupKeyBoard` 这个**无参、无私有签名**的入口可靠；不要去 hook 它的内部
//    `keyboardWillShow:/keyBoardViewVC` 之类（class-dump 常把标量参数写成 id ⇒ ARC retain 崩溃）。
// ⚠️ TrollFools 注入 App，无开关、无条件生效。
static void SSPrivateChatAutoKeyboard(id self) {
    if (!self || ![self respondsToSelector:NSSelectorFromString(@"popupKeyBoard")]) return;
    UIViewController *vc = (UIViewController *)self;
    if (!vc.isViewLoaded || vc.view.window == nil) return;
    if (vc.isBeingDismissed || vc.isMovingFromParentViewController) return;
    @try {
        SEL sel = NSSelectorFromString(@"popupKeyBoard");
        IMP imp = [self methodForSelector:sel];
        if (imp) ((void (*)(id, SEL))imp)(self, sel);
        SSLogOnce(@"auto_keyboard", @"auto_keyboard: popupKeyBoard 已触发（幂等，已是首响应者则无副作用）");
    } @catch (id e) {}
}

static void (*orig_pcViewWillAppear)(id, SEL, BOOL);
static void hook_pcViewWillAppear(id self, SEL _cmd, BOOL animated) {
    if (orig_pcViewWillAppear) orig_pcViewWillAppear(self, _cmd, animated);
    SSDisableHomeSwipe(self);
    // 自动弹键盘不在 viewWillAppear 触发：此刻 push 转场未结束、聊天栏容器还没上屏，
    // 弹了会被 iOS 重渲染 ⇒ 双弹（v1.31.2 实测）。改到 viewDidAppear 触发。
}

static void (*orig_pcViewDidAppear)(id, SEL, BOOL);
static void hook_pcViewDidAppear(id self, SEL _cmd, BOOL animated) {
    if (orig_pcViewDidAppear) orig_pcViewDidAppear(self, _cmd, animated);
    SSDisableHomeSwipe(self);
    // v1.31.3：转场已结束、聊天栏已上屏，再延一个 runloop tick（dispatch_async 下一帧）
    // 即弹。相比 v1.31.1 的「viewDidAppear + 0.15s 固定延迟」去掉了多余等待，更快；
    // 又比 v1.31.2 的「viewWillAppear 下一帧」晚到转场收尾之后，确保单弹干净。
    dispatch_async(dispatch_get_main_queue(), ^{
        SSPrivateChatAutoKeyboard(self);
    });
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

#pragma mark - 「Soul未成年模式」弹窗根治（young 系列精确命中，v1.34.0）

// 链路（Soul_New 反汇编实锤）：Soul 内部把未成年模式叫 Young。
//   -[SOMainSquareViewController showYoungAlertWithCompletion:]
//     ├─ youngModel.globalBeLimited                → showYoungPopViewWithCompletion:
//     ├─ isSubmitTeenMeasure && !isPopTeenWindow   → showYoungPopViewWithCompletion:
//     ├─ isSubmitTeenMeasure &&  isPopTeenWindow   → showPopViewWithCompletion:（teen window）
//     └─ isSubmitTeenMeasure == 0                  → 全局告警（type 999，服务端开关门控）
//   -[SOMainSquareViewController showYoungPopViewWithCompletion:useGlobalQ:]
//       加载服务端 teenageModelText + teenageModeImageUrl —— 正是伞图+文案的那个弹窗。
// 做法：young 呈现入口全部 no-op（completion 是弹窗消失回调，弹窗根本不弹，无需回调），
//       另把 YoungConfigModel.isPopTeenWindow 钉死 NO，让通用弹窗路由的候选集里进不去
//       teen window。不碰 showPopViewWithCompletion: 本身 —— 绑定手机/公告等正常弹窗零影响。
static void (*orig_msYoungAlert)(id, SEL);
static void hook_msYoungAlert(id self, SEL _cmd) {
    return;
}
static void (*orig_msYoungAlertC)(id, SEL, id);
static void hook_msYoungAlertC(id self, SEL _cmd, id completion) {
    return;
}
static void (*orig_msYoungPopC)(id, SEL, id);
static void hook_msYoungPopC(id self, SEL _cmd, id completion) {
    return;
}
static void (*orig_msYoungPopCQ)(id, SEL, id, BOOL);
static void hook_msYoungPopCQ(id self, SEL _cmd, id completion, BOOL useGlobalQ) {
    return;
}
static void (*orig_setIsPopTeenWindow)(id, SEL, BOOL);
static void hook_setIsPopTeenWindow(id self, SEL _cmd, BOOL v) {
    // 钉死 NO：YoungConfigModel.isPopTeenWindow 是 teen window 进通用弹窗路由候选集的开关，
    // 直接置 NO，让弹窗路由永远选不到 teen window（与上面四个 young 呈现入口 no-op 双保险）。
    orig_setIsPopTeenWindow(self, _cmd, NO);
}

// ── 其他类 / 主广场内部：青少年提醒呈现入口（v1.34.1 补漏）──
// 静态枚举 Soul_New 发现，除上面 4 个公开入口外，还有别的类/内部方法会直接呈现青少年提醒，
// 这正是「偶尔才弹」的另一来源。全部 no-op（实名认证弹窗 showYoungRealPopVC 属另一合规流程，不碰）。
static void hook_msYoungInternal(id self, SEL _cmd) {
    return;
}
static void hook_msReadyShow(id self, SEL _cmd, id a) {
    return;
}
static void hook_msReadyShowQ(id self, SEL _cmd, id a, BOOL q) {
    return;
}
static void hook_msGlobalAlertQ(id self, SEL _cmd, id a, id b, id c) {
    return;
}
static void hook_msGlobalNotionQ(id self, SEL _cmd, id a, id b, id c) {
    return;
}
static void hook_msGlobalAnswerQ(id self, SEL _cmd, id a, id b, id c) {
    return;
}
static void hook_msNewGuide(id self, SEL _cmd, id completion) {
    return;
}
static void hook_pcTeenAlert(id self, SEL _cmd) {
    return;
}
static void hook_pcTeenRestrict(id self, SEL _cmd) {
    return;
}
static void hook_acctTeenCompliance(id self, SEL _cmd) {
    return;
}
static void hook_acctTeenGuardian(id self, SEL _cmd) {
    return;
}

#pragma mark - 快捷功能条（整条隐藏：精确命中零递归，v1.33.3 回退版）

// v1.33.3（老板决策，基于实测）：
//   · v1.33.0/1.33.1/1.33.2 三轮实测结论 —— 左右滑动/点击失效（alpha=0 + 禁交互 + 禁
//     collectionView 滚动）稳；但**高度归零一做就卡输入框**：v1.33.2 每轮直接改
//     frame.height=0 + setNeedsLayout 与 Auto Layout 约束（height==44 + bottom 锚输入框）
//     反复冲突，实测输入框点不动。老板拍板：**高度不归零了，留白条可接受，输入框必须正常**。
//   · 因此本版高度逻辑回到 v1.33.1：解析一次、把 height 约束 constant 置 0（能塌则塌、
//     塌不掉就留白条），**不每轮重应用、不直接改 frame、不 setNeedsLayout、不校验约束对象**
//     —— 与布局系统零冲突，输入框不再被搞崩。
//   · v1.33.1 加的无条件诊断 dump（SSDiag）已抓到实锤（height==44 就在 self.constraints、
//     真因是改 constant 不触发重排），使命完成，**整段删除**，不再往设备写任何诊断日志。
//   · CPU 优化全部保留（这才是本线的重点）：精确命中零递归 + 标签缓存 + 角色快路径 +
//     bringSubviewToFront 守卫。

// v1.33.1 精确化（CPU）：
//   · **删掉 v1.33.0 的递归 SSCollapseTopFuncList** —— 它每轮 layout 都遍历整棵子树，
//     collectionView 下几十个 cell 各带子视图，而键盘路径 layoutSubviews 触发极频繁，
//     这是纯浪费：容器 alpha=0 已让整棵子树不可见，userInteractionEnabled=NO 已让整棵子树
//     不吃触摸，递归逐个子视图再设一遍完全是多余的。
//   · collectionView 用**属性精确取到**后禁滚动，不再靠递归找 cell。
//   · 高度约束**只解析一次并缓存**（弱引用按实例失效），之后每轮只读一次 constant；
//     整个 hook 无任何字符串分配、无子树遍历。
static __weak UIView             *sTopFuncOwner    = nil;  // 上次处理的容器实例（换实例自动重解析）
static __weak NSLayoutConstraint *sTopFuncHC       = nil;  // 容器高度约束（缓存）
static BOOL                       sTopFuncResolved = NO;   // 高度约束已解析过
static BOOL                       sTopFuncBotShift = NO;   // 已用 bottom 约束塌过（防重复累减）
static SEL                        sCVSel           = NULL; // "collectionView"（SEL 进程内 interned，只查一次）
static __weak id                  sTopFuncCV       = nil;  // 容器内部 collectionView（按实例缓存，禁滚动只应用一次）

static void (*orig_topFuncList_layoutSubviews)(id, SEL);
static void hook_topFuncList_layoutSubviews(id self, SEL _cmd) {
    orig_topFuncList_layoutSubviews(self, _cmd);
    if (!kHideTopFunc) return;
    UIView *tv = (UIView *)self;

    // ── 换了一个容器实例（每开一次私聊都会重建）⇒ 清缓存重新解析，绝不跨实例复用约束指针 ──
    if (tv != sTopFuncOwner) {
        sTopFuncOwner    = tv;
        sTopFuncHC       = nil;
        sTopFuncResolved = NO;
        sTopFuncBotShift = NO;
        sTopFuncCV       = nil;
    }

    // ── 高度塌陷（解析一次，v1.33.3 回退版）──────────────────────────────────
    //     v1.33.2 教训（老板实测）：每轮直接改 frame.height=0 + setNeedsLayout 与
    //     Auto Layout 约束（height==44 + bottom 锚输入框）反复冲突 ⇒ 输入框点不动。
    //     本版只解析一次、置一次 constant，之后不再碰布局 —— 白条留着也无妨，
    //     输入框必须正常（老板拍板）。v1.33.1 实测本逻辑滑动/点击全失效、输入框正常。
    if (!sTopFuncResolved) {
        sTopFuncResolved = YES;
        // ① 优先找 height 约束（self 上，或 superview 上引用 self 的）
        for (int i = 0; i <= 1 && !sTopFuncHC; i++) {
            UIView *pool = (i == 0) ? tv : tv.superview;
            if (!pool) continue;
            for (NSLayoutConstraint *c in pool.constraints) {
                if (c.firstItem != tv && c.secondItem != tv) continue;
                if (c.firstAttribute == NSLayoutAttributeHeight ||
                    c.secondAttribute == NSLayoutAttributeHeight) {
                    sTopFuncHC = c;
                    // v1.49.3：每开一个会话就新建一个 SAKeyboardTopFuncListView，这行原来每条都打，
                    // 一次 20 个会话就 20 行（占日志 15%）。约束形态固定是 height==44，去重到 6 条足够。
                    SSLogOnce(@"topFunc_found", @"topFunc: found height con: %@", c.description);
                    break;
                }
            }
        }
        if (sTopFuncHC) {
            if (fabs(sTopFuncHC.constant) > 0.5) {
                SSLogOnce(@"topFunc_collapse",
                          @"topFunc: collapse height %.1f -> 0（仅置一次，不每轮重应用）", sTopFuncHC.constant);
                sTopFuncHC.constant = 0.0;
            }
        } else if (!sTopFuncBotShift && tv.superview && tv.frame.size.height > 0.5) {
            // ② 没有 height 约束 ⇒ 容器是被 top/bottom 定位的。把 bottom 约束的 constant
            //    上移「当前高度」，等价于把高度变成 0（不动 top，聊天窗口随之顶上来）。
            //    注意方向：firstItem==tv 时 constant 要减；secondItem==tv 时要加。
            CGFloat h = tv.frame.size.height;
            for (NSLayoutConstraint *c in tv.superview.constraints) {
                BOOL isBot = (c.firstItem == tv   && c.firstAttribute  == NSLayoutAttributeBottom) ||
                             (c.secondItem == tv  && c.secondAttribute == NSLayoutAttributeBottom);
                if (!isBot) continue;
                BOOL forward = (c.firstItem == tv);
                SSLog(@"topFunc: collapse via bottom con %.1f -> %.1f (h=%.1f)",
                      c.constant, c.constant + (forward ? -h : h), h);
                c.constant += (forward ? -h : h);
                sTopFuncBotShift = YES;
                break;
            }
        }
        if (!sTopFuncHC && !sTopFuncBotShift)
            SSLog(@"topFunc: NO height/bottom con found — 高度可能由 stack view 或 frame 布局决定");
    }
    // ── 精确隐身 + 禁交互（O(1)，整棵子树一并失效，无需递归）─────────────────
    if (tv.alpha != 0.0f) tv.alpha = 0.0f;
    if (tv.userInteractionEnabled) tv.userInteractionEnabled = NO;

    // ── 精确禁掉内部 collectionView 的横向滚动/翻页（防右滑露出第二页）────────
    //    SEL 进程内只查一次（interned）；collectionView 弱引用按容器实例缓存，
    //    禁滚动/禁交互只在实例首次解析时应用一次（键盘路径 layout 极频繁，
    //    原来每轮 NSSelectorFromString+performSelector×4 是纯浪费）。
    if (!sCVSel) sCVSel = NSSelectorFromString(@"collectionView");
    id cv = sTopFuncCV;
    if (!cv && [tv respondsToSelector:sCVSel]) {
        cv = [tv performSelector:sCVSel];
        if (cv) {
            sTopFuncCV = cv;
            if ([cv respondsToSelector:@selector(setScrollEnabled:)])          [cv setScrollEnabled:NO];
            if ([cv respondsToSelector:@selector(setBounces:)])                [cv setBounces:NO];
            if ([cv respondsToSelector:@selector(setUserInteractionEnabled:)]) [cv setUserInteractionEnabled:NO];
        }
    }
}

#pragma mark - 隐私图片解除（v1.39.0 正式版：只留真机实测命中的链路）

// 需求（老板）：对方发来的「隐私保护图片 / 阅后即焚（闪照）/ 仅可查看一次」图片
// 改成普通图片 —— 可反复查看、可保存下载、可截图；同时绝不影响自己发图（发送 / 上传）。
//
// ── 真机日志最终实测（v1.38.1 log 版，12.8KB，老板实点 5 张图）──
// 命中并保留：
//   · SOSnapInfoModel.snapchatState   原值 3 -> 3（首次）、4 -> 3（看过之后）  ×10  ← 唯一判据
//   · SOSnapInfoModel.privacyProtect  -> NO                                  ×6
//   · _handleIMPushMsg_privacy_protect_finish_view:msgId:  不转发（不销毁）    ×6
//   · setupScreenshotAuditManager     不安装（截图不审计）                    ×6
// 零命中，本版连同声明与注册一并删除：
//   banScreenshotAndSave / privacyRemainCount / limitViewTimes / burnState /
//   shouldBeBurnedForScene: / remainingTimeForScene: / SOGCMsgLayoutModel.snapBurnState /
//   p_scheduleSnapBurnRecallIfNeededWithMsgId:delaySeconds:reason:
//   —— 这几条在当前 App 版本的图片链路上根本不会被调用，留着只是多余的 hook 点。
//
// ── snapchatState 是唯一判据（两次实机踩坑换来的）──
//   · v1.38.0 恒返回 0 ⇒ 点击判定拿到非法状态 ⇒ 图片「点了没效果、点不动」（自己发 / 对方发都中招）。
//   · v1.38.1 恒返回 3 ⇒ 首次原值本就是 3，看过一次被写成 4 也还原成 3 ⇒ 可反复点开（老板实测通过）。
//   语义：3 = 可查看态、4 = 已查看态、0 = 初始 / 无效态。
//
// ── 为什么不拦 _handleIMPushMsg_snapchat_state_change:（v1.36.0 的教训）──
// 该方法内部会调 setMsgStatus: 写回消息状态；整条 no-op 会让「自己发图」永远停在「上传中」。
// 正确做法：让它原生执行（上传 / 送达显示正常），只在读取端把状态改回可查看。
//
// ── 发送侧：完全原生，一个 hook 都不挂（v1.35.0 的教训）──
// 曾 hook SOPhotoPrivacyProtectConfig 整组（privacyProtect / banScreenshotAndSave /
// limitViewTimes / limitViewTimesEnabled / shouldUsePrivacyMode）与相册三入口，导致
// 「自己点隐私图发送点不了」：shouldUsePrivacyMode 是本机隐私模式总开关，sheet 被吞后点击无响应。

// ---- ① 读取端：UI 判据改为「不隐私 / 可查看」----
static BOOL (*orig_sim_privacyProtect)(id, SEL);
static BOOL hook_sim_privacyProtect(id self, SEL _cmd) {
    if (kVerboseLog) SSLogOnce(@"pp_protect", @"[隐私图] privacyProtect -> NO");
    return NO;
}

// 3 = 可查看态。正式版直接返回，连原方法都不调（零额外开销）；
// 诊断版只在「原值 ≠ 3」时打一条（v1.46.0：原来每次调用都构造字符串，一次会话 21 条全是 `3 -> 3`）。
static NSInteger (*orig_sim_snapchatState)(id, SEL);
static NSInteger hook_sim_snapchatState(id self, SEL _cmd) {
    if (kVerboseLog && orig_sim_snapchatState) {
        NSInteger raw = orig_sim_snapchatState(self, _cmd);
        if (raw != 3) {
            SSLogChange(@"pp_state",
                        [NSString stringWithFormat:@"[隐私图] snapchatState 原值=%ld -> 3", (long)raw]);
        }
    }
    return 3;
}

// ---- ② 动作端：不销毁、不审计 ----
// 服务端「查看完成」推送：不转发，消息不会被标记销毁
static void (*orig_finishView)(id, SEL, id, id);
static void hook_finishView(id self, SEL _cmd, id arg, id msgId) {
    if (kVerboseLog) SSLogOnce(@"pp_finish", @"[隐私图] 跳过 privacy_protect_finish_view msg=%@", msgId);
}
// 截图审计管理器：不安装，截图不被检测
static void (*orig_setupAudit)(id, SEL);
static void hook_setupAudit(id self, SEL _cmd) {
    if (kVerboseLog) SSLogOnce(@"pp_audit_setup", @"[隐私图] 跳过 setupScreenshotAuditManager");
}
// 截图上报：兜底不转发。审计入口已被拦、正常路径到不了这里，留着防绕过路径上报
static void (*orig_reportShot)(id, SEL, id, id, id, id);
static void hook_reportShot(id self, SEL _cmd, id a, id b, id c, id d) {
    if (kVerboseLog) SSLogOnce(@"pp_audit_report", @"[隐私图] 跳过截图上报");
}

// ---- ③ 截屏黑屏解除（v1.41.0）----
// 现象：隐私图能截图，但截出来是全黑/空白 —— Soul 用的是 iOS 通用防截屏套路：
//   把内容塞进一个 secure UITextField 容器，系统在截屏/录屏时把 secure 层抹黑。
// 二进制证据（Soul_New 主程序）：
//   · __objc_methname 里有 setSecureTextEntry: 的 selref，但没有任何 ObjC 类归属它
//     ⇒ 调用点落在 Swift 侧（属性类型串实锤 `_TtC13SoulChatUIKit13SOCPImageView` + `screenShotView`）；
//   · isSecure / captureDisabled 全二进制只属于 socket / YYTextMagnifier，与视图无关 ⇒ 不是私有窗口 secure。
//
// v1.40.0 用「≥40% 屏幕面积」判定失败 —— 真机日志 cap_secure ×6 全是
//   `bounds={{0,0},{0,0}} -> 保持`：setSecureTextEntry: 被调用的那一刻容器还没布局，尺寸恒为 0。
//
// v1.41.0 改为「先放行、交互即恢复」：
//   · setSecureTextEntry:YES 一律先设 NO（不依赖任何尺寸/时序），
//     同时把这个 tf 记进 gSSRelaxedTF；
//   · 一旦该 tf becomeFirstResponder（用户要去打字了）或 text 被写成非空，
//     立刻用原始 IMP 把 secure 恢复成 YES —— 登录/支付密码框在用户触摸的瞬间就恢复，
//     用户还没输入任何字符，实际零泄露；
//   · 防截屏容器永不聚焦、永不输入 ⇒ 永久保持 NO ⇒ 截图为真实内容。
static void (*orig_tf_setSecure)(id, SEL, BOOL);
static BOOL (*orig_tf_becomeFirst)(id, SEL);
static void (*orig_tf_setText)(id, SEL, NSString *);
static NSHashTable *gSSRelaxedTF = nil;

static void ss_tf_restore_secure(UITextField *tf, const char *why) {
    if (!tf || ![gSSRelaxedTF containsObject:tf]) return;
    [gSSRelaxedTF removeObject:tf];
    if (orig_tf_setSecure) orig_tf_setSecure(tf, @selector(setSecureTextEntry:), YES);
    if (kVerboseLog) SSLog(@"cap_secure_restore [截屏] %@ -> 恢复 secure（%@）",
                           NSStringFromClass([tf class]), @(why));
}

static void hook_tf_setSecure(id self, SEL _cmd, BOOL secure) {
    if (!secure) {
        if (gSSRelaxedTF) [gSSRelaxedTF removeObject:self];
        if (orig_tf_setSecure) orig_tf_setSecure(self, _cmd, NO);
        return;
    }
    // 已经是第一响应者 + 有文本 ⇒ 是真实密码框，不动它
    BOOL busy = NO;
    if ([self isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)self;
        busy = ([tf isFirstResponder] || tf.text.length > 0);
    }
    if (busy) {
        if (orig_tf_setSecure) orig_tf_setSecure(self, _cmd, YES);
        return;
    }
    if (gSSRelaxedTF) [gSSRelaxedTF addObject:self];
    if (kVerboseLog) {
        SSLogOnce(@"cap_secure", @"[截屏] 放行 secure：%@ bounds=%@ text=%lu",
                  NSStringFromClass([self class]), NSStringFromCGRect(((UIView *)self).bounds),
                  (unsigned long)([(UITextField *)self text].length));
    }
    if (orig_tf_setSecure) orig_tf_setSecure(self, _cmd, NO);
}

static BOOL hook_tf_becomeFirst(id self, SEL _cmd) {
    if ([self isKindOfClass:[UITextField class]]) ss_tf_restore_secure((UITextField *)self, "聚焦");
    return orig_tf_becomeFirst ? orig_tf_becomeFirst(self, _cmd) : NO;
}

static void hook_tf_setText(id self, SEL _cmd, NSString *text) {
    if ([self isKindOfClass:[UITextField class]] && text.length > 0) {
        ss_tf_restore_secure((UITextField *)self, "写入文本");
    }
    if (orig_tf_setText) orig_tf_setText(self, _cmd, text);
}

// ---- ④ 图片本地缓存兜底（v1.41.0）----
// 背景：SOSnapInfoModel 里只有 token、没有 URL ⇒ 图片地址是拿 token 现换的一次性资源。
// 服务端在「查看完成」后销毁文件，老图再打开就是空白（客户端拿到 404/空数据，UI 只能白屏）。
// 这一步不碰服务端，只在客户端做一层「看过就存」：
//   · SDWebImage 下载成功 ⇒ 按 URL 的 md5 落盘到 Documents/ss_img_cache/<md5>.img；
//   · 之后任何一次加载失败/无图 ⇒ 从本地取回并照常回调 ⇒ 老图也能反复查看 + 截图。
// 对已销毁的历史图无效（那时还没有缓存），从本版起看过的图才保得住。
// 只处理网络图片：file:// 是 App 自带资源（tab 动画 json 也走 SDWebImage），
// v1.41.0 没过滤，把 bundle 里的 .json 全存进了缓存目录（真机日志 img_cached 24 条全是 tab_*.json）。
static BOOL ss_is_net_url(NSURL *url) {
    if (!url || url.isFileURL) return NO;
    NSString *sch = url.scheme.lowercaseString;
    return [sch isEqualToString:@"http"] || [sch isEqualToString:@"https"];
}

// 图片魔数校验，避免把 json / html 错误页当图片存下来
static BOOL ss_data_is_image(NSData *d) {
    if (d.length < 12) return NO;
    const unsigned char *b = (const unsigned char *)d.bytes;
    if (b[0] == 0xFF && b[1] == 0xD8) return YES;                                    // JPEG
    if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return YES;    // PNG
    if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return YES;                    // GIF
    if (memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0) return YES;      // WebP
    if (memcmp(b + 4, "ftyp", 4) == 0) return YES;                                   // HEIC/HEIF
    if (b[0] == 0x42 && b[1] == 0x4D) return YES;                                    // BMP
    return NO;
}

// SDWebImage 的「取消」不是失败：列表复用/滑动会大量取消，v1.41.0 把它记成 img_miss 是误报
static BOOL ss_is_cancel_error(NSError *e) {
    if (!e) return NO;
    if ([e.domain containsString:@"SDWebImage"]) return (e.code == 2002);  // SDWebImageErrorCancelled
    NSString *d = e.localizedDescription.lowercaseString ?: @"";
    return [d containsString:@"cancel"];
}

// ---- 缓存目录（v1.47.0 改址，老板要求）----
//   ① 不能被「清理缓存」清掉：旧位置 Documents/ss_img_cache 会被 App 的清理缓存/清聊天文件扫到，
//      一清就全没；新位置 Library/SoulSlim 属于私有数据目录，系统和 App 的「清理缓存」
//      只清 Library/Caches 与 tmp，不碰这里（卸载/重装除外）；
//   ② 自己能翻看：文件名直接用真实扩展名（<13位毫秒时间戳>.jpg/.png/…），Filza 直接预览。
static NSString *ss_img_dir(void) {
    static NSString *dir = nil;
    if (!dir) {
        NSString *lib = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
        dir = [lib stringByAppendingPathComponent:@"SoulSlim"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                  withIntermediateDirectories:YES attributes:nil error:NULL];
    }
    return dir;
}

// 老目录（v1.45/v1.46 用的）：只在启动迁移时读一次
static NSString *ss_img_dir_legacy(void) {
    NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    return [docs stringByAppendingPathComponent:@"ss_img_cache"];
}

// 无时间戳的普通图按 URL 的 md5 存（只有加载失败的兜底路径会用到）
static NSString *ss_img_path(NSString *url) {
    if (url.length == 0) return nil;
    const char *s = url.UTF8String;
    unsigned char dg[CC_MD5_DIGEST_LENGTH];
    CC_MD5(s, (CC_LONG)strlen(s), dg);
    NSMutableString *hex = [NSMutableString stringWithCapacity:32];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", dg[i]];
    return [ss_img_dir() stringByAppendingPathComponent:[hex stringByAppendingString:@".img"]];
}

// 图片魔数 → 文件扩展名（写盘时用，顺便让 Filza 能预览）
static NSString *ss_img_ext_for_data(NSData *d) {
    if (d.length < 12) return @"img";
    const unsigned char *b = (const unsigned char *)d.bytes;
    if (b[0] == 0xFF && b[1] == 0xD8) return @"jpg";
    if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) return @"png";
    if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return @"gif";
    if (memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WEBP", 4) == 0) return @"webp";
    if (memcmp(b + 4, "ftyp", 4) == 0) return @"heic";
    if (b[0] == 0x42 && b[1] == 0x4D) return @"bmp";
    return @"img";
}

// ---- 消息级索引（v1.45.0 建立，v1.47.0 简化成文件名本身）----
// snap 消息本地只存 token、不存 URL，图片是拿 token 调 snapchat/url 现换地址，
// token 到期后换不出来 ⇒ Swift 侧渲染 ic_snap_pic_bg_expired ⇒ 老板看到的空白。
// 但换到的真实地址形如
//   https://china-chat-img.soulapp.cn/image/2026-12-01/<uuid>-<13位毫秒时间戳>.png
// 且该时间戳 ≈ msgId/100000（实测 msgId 179611393384040128 ↔ URL 1796113933882，差 42ms）。
// v1.45.0 用「硬链接建 idx_<ts>.img」做索引；v1.47.0 直接把文件命名成 <ts>.<ext>：
// 一份文件既是图片也是索引，目录里没有重复项，靠 msgId 反查时按文件名前缀匹配即可。
// v1.49.2：同一张闪照会请求多个处理变体，文件名后缀不同：
//   ...-<uuid>-1796114664973.png          ← 原图
//   ...-<uuid>-1796114664973_m50c70.png   ← 加了水印/裁剪标记的变体
//   ...-<uuid>-1796115233537_w430h2.png
// 旧实现要求「最后一段"-"之后正好 13 位数字」，带后缀的变体直接返回 0 ⇒ 那些变体永远不会落盘，
// 万一某张图只请求了变体版本，查看器就没有本地图可用。现在改成「取最后一段里的前 13 位数字」。
static long long ss_ts_from_url(NSURL *url) {
    NSString *s = url.lastPathComponent;
    if (s.length == 0) return 0;
    NSRange dot = [s rangeOfString:@"." options:NSBackwardsSearch];
    if (dot.location != NSNotFound) s = [s substringToIndex:dot.location];
    NSRange dash = [s rangeOfString:@"-" options:NSBackwardsSearch];
    if (dash.location != NSNotFound) s = [s substringFromIndex:dash.location + 1];
    if (s.length < 13) return 0;
    for (NSUInteger i = 0; i < 13; i++) {
        unichar c = [s characterAtIndex:i];
        if (c < '0' || c > '9') return 0;
    }
    return [[s substringToIndex:13] longLongValue];
}

// ── 哪些图才值得落盘（v1.49.0 重写，老板点名：广场/社区里滑的图也在存，白占磁盘）──
// 我们的查看器只服务「好友私聊的闪照」，广场图存下来毫无用处。
// 区分依据（App 二进制实测，不是猜）：**私聊图片走专用 CDN 域名 china-chat-img.soulapp.cn**
// —— 这个域名在二进制里就紧挨着埋点串 `image_load_event_pricate_chat...`（私聊图片加载事件），
// 而广场/社区/头像/运营位全部走 china-img.soulapp.cn 或 img.soulapp.cn。
// 所以两道闸门：
//   ① 域名白名单：只认 chat-img（好友私聊）；
//   ② msgId 兜底：URL 时间戳能对上「最近出现过的闪照 msgId」（±3s）也放行 ——
//      万一哪天 Chat 换 CDN 域名，真闪照不会被漏掉；广场图的时间戳跟闪照 msgId 毫无关系，
//      照样被挡在外面，不会因为这条兜底漏进来。
static NSMutableDictionary<NSString *, NSNumber *> *gSSTsSet = nil;

// 闪照 cell 配置时登记它的 msgId/100000（= 图片 URL 里的时间戳）
static void ss_note_snap_msgid(NSString *msgId) {
    if (msgId.length < 14) return;
    long long ts = msgId.longLongValue / 100000LL;
    if (ts <= 0) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ gSSTsSet = [NSMutableDictionary dictionary]; });
    @synchronized (gSSTsSet) {
        if (gSSTsSet.count > 300) [gSSTsSet removeAllObjects];   // 简单封顶，够用
        gSSTsSet[[NSString stringWithFormat:@"%lld", ts]] = @1;
    }
}

static BOOL ss_ts_near_snap(long long ts) {
    if (!gSSTsSet || ts <= 0) return NO;
    // v1.49.2：容差 3000ms → 800ms。真闪照走域名白名单 100% 命中（历史日志 134 次落盘全在 chat-img），
    // 这条只是「哪天换 CDN 域名」的保险；容差放 3 秒时，广场里滑到的图有可能刚好落在某张闪照前后 3 秒内被误存
    // （缓存目录里已实证混进过 2 张 china-img/avif 的广场图）。收窄到 800ms，实测真图偏差 42ms，照样覆盖。
    @synchronized (gSSTsSet) {
        for (NSString *k in gSSTsSet) {
            long long v = k.longLongValue;
            long long d = (v > ts) ? (v - ts) : (ts - v);
            if (d <= 800) return YES;
        }
    }
    return NO;
}

static BOOL ss_is_chat_host(NSURL *u) {
    NSString *h = u.host.lowercaseString;
    return h.length > 0 && [h containsString:@"chat-img"];
}

// 值不值得落盘（v1.46.0 加过滤，v1.49.0 改成「只认私聊图」）
static BOOL ss_should_cache(NSURL *url, UIImage *img) {
    if (!ss_is_net_url(url)) return NO;
    NSString *s = url.absoluteString;
    if (s.length == 0) return NO;
    if ([s containsString:@"/heads/"] ||
        [s containsString:@"/randomAvatar/"] ||
        [s containsString:@"/app-source-prod/"] ||
        [s containsString:@"/admin/"]) return NO;
    long long ts = ss_ts_from_url(url);
    if (ts <= 0) return NO;                 // 没有 13 位时间戳 ⇒ 建不了 msgId 索引，存了也用不上
    if (ss_is_chat_host(url)) return YES;   // ① 好友私聊/闪照：存
    if (ss_ts_near_snap(ts)) return YES;    // ② CDN 换域名时的兜底
    (void)img;
    return NO;                              // 其余（广场/社区/推荐流）一律不存
}

// 这个时间戳对应的本地图片（扩展名不定，扫前缀）
static NSString *ss_img_path_for_ts(long long ts) {
    if (ts <= 0) return nil;
    NSString *dir = ss_img_dir();
    NSString *prefix = [NSString stringWithFormat:@"%lld.", ts];
    for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL]) {
        if ([f hasPrefix:prefix]) return [dir stringByAppendingPathComponent:f];
    }
    return nil;
}

// 用 msgId 反查本地图片：msgId/100000 与文件名时间戳比对，允许 3 秒误差
static UIImage *ss_img_for_msgid(NSString *msgId) {
    if (msgId.length < 14) return nil;
    long long ts = msgId.longLongValue / 100000LL;
    if (ts <= 0) return nil;
    NSString *dir = ss_img_dir();
    long long bestDelta = -1;
    NSString *bestPath = nil;
    for (NSString *f in [[NSFileManager defaultManager] contentsOfDirectoryAtPath:dir error:NULL]) {
        NSRange dot = [f rangeOfString:@"."];
        if (dot.location != 13) continue;              // 必须是「13 位时间戳.扩展名」
        long long t = [[f substringToIndex:13] longLongValue];
        if (t <= 0) continue;
        long long d = (t > ts) ? (t - ts) : (ts - t);
        if (d > 3000) continue;
        if (bestPath && d >= bestDelta) continue;
        bestDelta = d;
        bestPath = [dir stringByAppendingPathComponent:f];
    }
    if (!bestPath) return nil;
    NSData *d = [NSData dataWithContentsOfFile:bestPath];
    return d.length ? [UIImage imageWithData:d] : nil;
}

// 一次性迁移（v1.47.0）：把老目录里能对上 msg 的图（idx_<ts>.img）搬到新目录、
// 改名成 <ts>.<ext>；其余都是 v1.45 缓存没过滤时攒下的头像/图标垃圾（几 MB），
// 连同老目录一起删掉。只动 Documents/ss_img_cache 这一个本插件自己建的目录。
static void ss_img_migrate_legacy(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *old = ss_img_dir_legacy();
    if (![fm fileExistsAtPath:old]) return;
    NSString *dir = ss_img_dir();
    NSUInteger moved = 0;
    for (NSString *f in [fm contentsOfDirectoryAtPath:old error:NULL]) {
        if (![f hasPrefix:@"idx_"] || f.length < 12) continue;      // idx_<13 位>.img
        NSString *num = [f substringWithRange:NSMakeRange(4, f.length - 8)];
        if (num.length != 13) continue;
        NSString *src = [old stringByAppendingPathComponent:f];
        NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:src];
        NSData *head = fh ? [fh readDataOfLength:12] : nil;
        [fh closeFile];
        NSString *dst = [dir stringByAppendingPathComponent:
                         [NSString stringWithFormat:@"%@.%@", num, ss_img_ext_for_data(head)]];
        if ([fm fileExistsAtPath:dst]) continue;
        if ([fm moveItemAtPath:src toPath:dst error:NULL]) moved++;
    }
    [fm removeItemAtPath:old error:NULL];
    if (moved && kVerboseLog) SSLog(@"[图缓存] 迁移老缓存 %lu 张 -> Library/SoulSlim", (unsigned long)moved);
}

// 轻量清理（v1.47.0 建立，v1.49.1 加字节上限）：每 30 次写检查一次 + 每次启动后台跑一次。
// v1.49.x 起只缓存私聊闪照，写入量本来就小，但**单张很大**（实测 9 张 = 9.16MB，平均 1MB），
// 光按张数封顶（原来 250 张 ≈ 250MB）还是太占磁盘，所以改成「张数 + 总字节」双上限，
// 超了就从最旧的开始删，直到两个条件都满足。
// 另外顺手清掉「不是 <13 位时间戳>.<ext> 命名」的文件：v1.45~v1.48 用 md5 命名存过一批，
// 现在只按时间戳取图，那些 md5 文件永远不会再被读到，纯垃圾（实测残留 5 个共 0.71MB）。
#define SS_IMG_CACHE_MAX_FILES 200
#define SS_IMG_CACHE_MAX_BYTES (150LL * 1024 * 1024)   // 150MB
static NSInteger gSSCacheWrites = 0;

static BOOL ss_is_ts_filename(NSString *f) {
    if (f.length < 15) return NO;                       // 13 位数字 + '.' + 至少 1 位扩展名
    if ([f characterAtIndex:13] != '.') return NO;
    for (NSUInteger i = 0; i < 13; i++) {
        unichar c = [f characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return YES;
}

static void ss_img_gc_now(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = ss_img_dir();
    NSArray *files = [fm contentsOfDirectoryAtPath:dir error:NULL];
    NSMutableArray *infos = [NSMutableArray arrayWithCapacity:files.count];
    for (NSString *f in files) {
        NSString *p = [dir stringByAppendingPathComponent:f];
        if (!ss_is_ts_filename(f)) {           // md5.img / 其它历史命名 ⇒ 取图路径已不再引用
            [fm removeItemAtPath:p error:NULL];
            continue;
        }
        NSFileHandle *fh = [NSFileHandle fileHandleForReadingAtPath:p];
        NSData *head = fh ? [fh readDataOfLength:12] : nil;
        [fh closeFile];
        if (head && !ss_data_is_image(head)) {   // v1.41.0 误存的 tab json 等，顺手清掉
            [fm removeItemAtPath:p error:NULL];
            continue;
        }
        NSDictionary *a = [fm attributesOfItemAtPath:p error:NULL];
        [infos addObject:@{@"p": p,
                           @"d": a[NSFileModificationDate] ?: [NSDate date],
                           @"s": a[NSFileSize] ?: @0}];
    }
    // 先算总量，两个上限都没超就直接返回（绝大多数情况）
    unsigned long long total = 0;
    for (NSDictionary *m in infos) total += [m[@"s"] unsignedLongLongValue];
    if (infos.count <= SS_IMG_CACHE_MAX_FILES && total <= (unsigned long long)SS_IMG_CACHE_MAX_BYTES) return;

    [infos sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"d"] compare:b[@"d"]];
    }];
    NSUInteger n = infos.count;
    NSUInteger i = 0;
    while (i < n && (n - i > SS_IMG_CACHE_MAX_FILES || total > (unsigned long long)SS_IMG_CACHE_MAX_BYTES)) {
        [fm removeItemAtPath:infos[i][@"p"] error:NULL];
        total -= [infos[i][@"s"] unsignedLongLongValue];
        i++;
    }
    if (kVerboseLog) SSLog(@"[图缓存] 清理 %lu 条，剩 %lu 条 / %.1fMB",
                           (unsigned long)i, (unsigned long)(n - i), total / 1048576.0);
}

static void ss_img_gc(void) {
    if (++gSSCacheWrites % 30 != 0) return;
    ss_img_gc_now();
}

typedef void (^SSSDCompletion)(UIImage *, NSData *, NSError *, NSInteger, BOOL, NSURL *);
static id (*orig_sd_load_ctx)(id, SEL, NSURL *, NSUInteger, id, id, id);
static id hook_sd_load_ctx(id self, SEL _cmd, NSURL *url, NSUInteger options,
                           id context, id progress, SSSDCompletion completed) {
    // 本地资源直接透传，不做任何缓存/日志（否则 tab 动画 json 会把日志额度吃光）
    if (!ss_is_net_url(url) || !orig_sd_load_ctx) {
        return orig_sd_load_ctx ? orig_sd_load_ctx(self, _cmd, url, options, context, progress, completed)
                                : (completed ? (completed(nil, nil, nil, 0, YES, url), nil) : nil);
    }
    NSString *key = url.absoluteString;
    NSString *path = ss_img_path(key);
    NSString *urlTag = key.length > 56 ? [key substringToIndex:56] : key;  // 日志去重用（每个 URL 一条）
    SSSDCompletion done = ^(UIImage *image, NSData *data, NSError *error,
                            NSInteger cacheType, BOOL finished, NSURL *imageURL) {
        if (!finished) {   // 进度回调，原样透传
            if (completed) completed(image, data, error, cacheType, finished, imageURL);
            return;
        }
        if (image && path && ss_should_cache(url, image)) {
            // v1.47.0：有时间戳的图按 <ts>.<ext> 命名（文件名即索引，可在 Filza 直接预览）；
            // 无时间戳的普通图仍按 md5 存（只有兜底路径会用到）。
            NSData *payload = (data.length > 0 && ss_data_is_image(data)) ? data : nil;
            long long ts = ss_ts_from_url(url);
            NSString *dst = nil;
            BOOL needWrite = YES;
            if (ts > 0) {
                NSString *exist = ss_img_path_for_ts(ts);
                if (exist) {
                    // 同一时刻的图已经存过：只有新数据明显更大才覆盖，
                    // 防止列表里的 w_240 缩略图把原图顶掉（覆盖率 <20% 的差异直接忽略）
                    NSDictionary *attr = [[NSFileManager defaultManager] attributesOfItemAtPath:exist error:NULL];
                    long long oldSize = [attr[NSFileSize] longLongValue];
                    if (!(payload.length > 0 && oldSize * 5 < (long long)payload.length * 4)) {
                        needWrite = NO;
                    } else {
                        [[NSFileManager defaultManager] removeItemAtPath:exist error:NULL];
                    }
                }
                if (needWrite) {
                    if (!payload) payload = UIImageJPEGRepresentation(image, 0.95);
                    dst = [ss_img_dir() stringByAppendingPathComponent:
                           [NSString stringWithFormat:@"%lld.%@", ts, ss_img_ext_for_data(payload)]];
                }
            } else {
                dst = path;
                if ([[NSFileManager defaultManager] fileExistsAtPath:dst]) needWrite = NO;  // 已存过，不重写
                if (needWrite && !payload) payload = UIImageJPEGRepresentation(image, 0.95);
            }
            if (needWrite && dst && payload.length > 0 && [payload writeToFile:dst atomically:YES]) {
                ss_img_gc();
                if (kVerboseLog) {
                    SSLogOnce([@"img_cache_" stringByAppendingString:urlTag],
                              @"[图缓存] 落盘 %luB（%s）%@",
                              (unsigned long)payload.length,
                              (payload == data) ? "raw" : "reenc", key);
                }
            }
        } else if (!image && path) {
            NSData *cached = [NSData dataWithContentsOfFile:path];
            // v1.47.0：有 13 位时间戳的图存在 <ts>.<ext>，按时间戳再找一次
            if (cached.length == 0) {
                long long ts = ss_ts_from_url(url);
                NSString *tp = ts > 0 ? ss_img_path_for_ts(ts) : nil;
                if (tp) cached = [NSData dataWithContentsOfFile:tp];
            }
            // 同一张图常带不同的 ?x-oss-process= 变换参数（尺寸/格式），缓存 key 会不同：
            // 主 key 没命中就退一步用「去掉 query」的 key，让不同尺寸共用同一份原图
            if (cached.length == 0) {
                NSRange q = [key rangeOfString:@"?"];
                if (q.location != NSNotFound) {
                    NSString *alt = ss_img_path([key substringToIndex:q.location]);
                    if (alt) cached = [NSData dataWithContentsOfFile:alt];
                }
            }
            UIImage *img = cached.length ? [UIImage imageWithData:cached] : nil;
            if (img) {
                image = img; data = cached; error = nil;
                if (kVerboseLog) {
                    SSLogOnce([@"img_restore_" stringByAppendingString:urlTag],
                              @"[图缓存] 服务端已无图，本地兜底成功 %luB %@",
                              (unsigned long)cached.length, key);
                }
            } else if (!ss_is_cancel_error(error) && kVerboseLog) {
                SSLogOnce([@"img_realmiss_" stringByAppendingString:urlTag],
                          @"[图缓存] 真失败且无本地副本 err=%@ %@",
                          error.localizedDescription ?: @"(nil)", key);
            }
        }
        if (completed) completed(image, data, error, cacheType, finished, imageURL);
    };
    return orig_sd_load_ctx(self, _cmd, url, options, context, progress, done);
}

// ---- ⑤ 焚毁态读取闸门（v1.46.0 精简保留）----
// 结论（v1.45.0 已实锤）：销毁发生在服务端 —— token 到期后 snapchat/url 换不出图片地址，
// 本地数据库里的 token / state / 消息记录一条都没少。所以 v1.43.0 的焚毁定时器（3 个）和
// v1.44.0 的收回/本地持久化/群聊焚毁拦截（6 个）全部零命中，本版已删除。
// 这里只留两个「读取闸门」当保险：UI 判「要不要显示成已焚毁 / 允不允许点开」只认这两个值，
// 钉死之后点开永远能走到我们的查看器。不打印任何日志（正式版零开销）。
static BOOL (*orig_gc_isSnapBurned)(id, SEL);
static BOOL hook_gc_isSnapBurned(id self, SEL _cmd) { return NO; }

static NSInteger (*orig_gc_snapBurnState)(id, SEL);
static NSInteger hook_gc_snapBurnState(id self, SEL _cmd) { return 0; }

// ---- ⑦ 自带查看器（v1.45.0）----
// 结论：销毁发生在服务端（token 到期后 snapchat/url 换不出图片地址），本地数据库里
// token / state / 消息记录一个都没少 ⇒ 客户端没有任何"删除"动作，改客户端状态机无效。
// 唯一可行的路子：图片第一次成功加载时就落到本地（④ 已做），之后点开直接用本地图显示，
// 完全绕开服务端的换图接口。这里给一个极简全屏查看器：黑底、适应屏幕、双指缩放、单击关闭。
@interface SSSnapViewerVC : UIViewController <UIScrollViewDelegate>
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIImageView *imageView;
@end

@implementation SSSnapViewerVC
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    UIScrollView *sv = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    sv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    sv.delegate = self;
    sv.minimumZoomScale = 1.0;
    sv.maximumZoomScale = 4.0;
    sv.showsVerticalScrollIndicator = NO;
    sv.showsHorizontalScrollIndicator = NO;
    [self.view addSubview:sv];

    UIImageView *iv = [[UIImageView alloc] initWithImage:self.image];
    iv.contentMode = UIViewContentModeScaleAspectFit;
    iv.frame = sv.bounds;
    iv.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    iv.userInteractionEnabled = YES;
    [sv addSubview:iv];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(ss_close)];
    [sv addGestureRecognizer:tap];

    self.scrollView = sv;
    self.imageView = iv;
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView {
    return self.imageView;
}

- (void)ss_close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (BOOL)prefersStatusBarHidden { return YES; }
@end

static UIViewController *ss_top_vc(void) {
    UIWindow *key = nil;
    for (UIWindow *w in [UIApplication sharedApplication].windows) {
        if (w.isKeyWindow) { key = w; break; }
    }
    if (!key) key = [UIApplication sharedApplication].keyWindow;
    UIViewController *vc = key.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

// 把 cell 当前的消息模型挂到 cell 上，点击时才拿得到 msgId
static const void *kSSSnapModelKey = &kSSSnapModelKey;
static NSString *ss_cell_msgid(id cell) {
    id model = objc_getAssociatedObject(cell, kSSSnapModelKey);
    if (!model) return nil;
    SEL sel = @selector(msgId);
    if ([model respondsToSelector:sel]) {
        id mid = ((id (*)(id, SEL))objc_msgSend)(model, sel);
        if ([mid isKindOfClass:[NSString class]]) return mid;
        if ([mid isKindOfClass:[NSNumber class]]) return [(NSNumber *)mid stringValue];
    }
    return nil;
}

static void (*orig_snapcell_update)(id, SEL, id);
static void hook_snapcell_update(id self, SEL _cmd, id model) {
    if (orig_snapcell_update) orig_snapcell_update(self, _cmd, model);
    if (model) {
        objc_setAssociatedObject(self, kSSSnapModelKey, model, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        // v1.49.0：登记这个闪照的 msgId，落盘闸门用它做「是不是真闪照」的兜底判据
        NSString *mid = ss_cell_msgid(self);
        if (mid) ss_note_snap_msgid(mid);
    }
}

// ── 精确取图（v1.48.0）──
// 原做法：msgId/100000 ≈ URL 里 13 位时间戳，容差 ±3000ms 去模糊匹配。
// 真机日志实测这个偏差并不稳定（42ms / 1151ms 都出现过），消息密集时既可能漏、
// 也可能把 A 图的文件配给 B 消息。cell 上的 imageView 此刻显示的就是这张闪照的真实地址，
// 直接读 sd_imageURL 即可精确到张 —— 模糊匹配只留作兜底。
static NSURL *ss_iv_remote_url(UIImageView *iv) {
    SEL sel = NSSelectorFromString(@"sd_imageURL");
    if (![iv respondsToSelector:sel]) return nil;
    id u = ((id (*)(id, SEL))objc_msgSend)(iv, sel);
    return [u isKindOfClass:[NSURL class]] ? u : nil;
}

static void ss_collect_img_ts(UIView *v, NSMutableArray<NSNumber *> *out, int depth) {
    if (!v || depth > 4) return;
    if ([v isKindOfClass:[UIImageView class]]) {
        NSURL *u = ss_iv_remote_url((UIImageView *)v);
        long long ts = u ? ss_ts_from_url(u) : 0;
        if (ts > 0 && ![out containsObject:@(ts)]) [out addObject:@(ts)];
    }
    for (UIView *sub in v.subviews) ss_collect_img_ts(sub, out, depth + 1);
}

static UIImage *ss_img_for_cell(id cell, NSString *msgId) {
    if (!cell) return nil;
    NSMutableArray<NSNumber *> *cands = [NSMutableArray array];
    ss_collect_img_ts((UIView *)cell, cands, 0);
    if (cands.count == 0) return nil;
    long long ref = (msgId.length >= 14) ? msgId.longLongValue / 100000LL : 0;
    NSNumber *best = nil;
    long long bestDelta = -1;
    for (NSNumber *n in cands) {
        NSString *p = ss_img_path_for_ts(n.longLongValue);
        if (!p) continue;                                  // 本地还没存过
        long long t = n.longLongValue;
        long long d = (ref > 0) ? ((t > ref) ? (t - ref) : (ref - t)) : 0;
        if (best && d >= bestDelta) continue;
        best = n; bestDelta = d;
    }
    if (!best) return nil;
    NSData *d = [NSData dataWithContentsOfFile:ss_img_path_for_ts(best.longLongValue)];
    return d.length ? [UIImage imageWithData:d] : nil;
}

// tapCover 内部就是 `if (self.tapCoverImageBlock) blk();`，拦住它即可完全接管点击
static void (*orig_snapcell_tapCover)(id, SEL);
static void hook_snapcell_tapCover(id self, SEL _cmd) {
    NSString *mid = ss_cell_msgid(self);
    UIImage *cached = ss_img_for_cell(self, mid);          // ① 精确：cell 当前显示的地址
    if (!cached && mid) cached = ss_img_for_msgid(mid);    // ② 兜底：msgId 近似匹配
    if (cached) {
        UIViewController *top = ss_top_vc();
        // v1.46.0：已经站在查看器上就不再叠一层（同一次点击可能被多个手势/回调重复触发）
        if ([top isKindOfClass:[SSSnapViewerVC class]]) return;
        if (kVerboseLog) SSLogOnce(@"cap_viewer", @"[查看器] 本地命中，走自带查看器 msg=%@", mid);
        SSSnapViewerVC *vc = [[SSSnapViewerVC alloc] init];
        vc.image = cached;
        vc.modalPresentationStyle = UIModalPresentationFullScreen;
        [top presentViewController:vc animated:YES completion:nil];
        return;   // 不转发：Soul 自己的预览会因 token 过期显示空白
    }
    if (kVerboseLog) SSLogOnce(@"cap_viewer_miss", @"[查看器] 本地无图，走原生预览 msg=%@", mid);
    if (orig_snapcell_tapCover) orig_snapcell_tapCover(self, _cmd);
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
        kAigcGet        = SSFlag(@"aigc_get",     YES);
        kAigcSet        = SSFlag(@"aigc_set",     YES);
        kAigcHide       = SSFlag(@"aigc_hide",    YES);
        kAigcAction     = SSFlag(@"aigc_action",  YES);
#if SS_LOG_ON
        kVerboseLog     = SSFlag(@"log",          SS_LOG_DEFAULT);   // 诊断版默认开；cfg 可覆盖。纯净版整段不编译
#endif

#if SS_LOG_ON
        ss_log_rotate();   // 版本变了就清空旧日志（同一版本继续追加）
#endif
        SSLog(@"=== SoulSlim v%s loaded (pid=%d) ===", SS_VER, getpid());
        SSLog(@"flags: planet=%d publish=%d relayout=%d default_chat=%d topfunc=%d aigc=%d emoji=%d chat_reload=%d home_swipe=%d log=%d",
              kHidePlanet, kHidePublish, kRelayoutTabBar, kDefaultToChat,
              kHideTopFunc, kHideAIGCBtn, kHideEmojiAssoc, kChatReload, kBlockHomeSwipe, kVerboseLog);

        Class tabBar = SSClass(@"SOTabBar");
        SSHook(tabBar, @"_setupTabBarLottieItems", (IMP)&hook_setupTabBarLottieItems, (IMP *)&orig_setupTabBarLottieItems);
        SSHook(tabBar, @"layoutSubviews",          (IMP)&hook_tabBarLayoutSubviews,     (IMP *)&orig_tabBarLayoutSubviews);
        // 防重建：这些也会重建/重摆 Lottie，跑完都纠正一次
        SSHook(tabBar, @"_updateTabBarLottieItems",       (IMP)&hook_updateTabBarLottieItems,      (IMP *)&orig_updateTabBarLottieItems);
        SSHook(tabBar, @"updateUI",                       (IMP)&hook_tabBarUpdateUI,              (IMP *)&orig_tabBarUpdateUI);
        SSHook(tabBar, @"updateUIWithNeedLoad:",          (IMP)&hook_tabBarUpdateUIWithNeedLoad,  (IMP *)&orig_tabBarUpdateUIWithNeedLoad);
        SSHook(tabBar, @"playAnimationAppearIndex:disappearIndex:",
               (IMP)&hook_tabBarPlayAnimation, (IMP *)&orig_tabBarPlayAnimation);
        // 标题色刷新后立刻把「聊天」文字色同步回来（拦截「字色被改透明」那条路径）
        SSHook(tabBar, @"_updateTabbarItemsTitleColor",
               (IMP)&hook_updateTabbarItemsTitleColor, (IMP *)&orig_updateTabbarItemsTitleColor);

        // 广场「刷新」态入口：把刷新图标挪到广场那格 + 关交互（⚠️第3参必须是 BOOL，见上）
        SSHook(tabBar, @"updateTabbarSquareUploadView:",
               (IMP)&hook_updateSquareUploadView, (IMP *)&orig_updateSquareUploadView);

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

        // 「Soul未成年模式」弹窗根治（young 系列 four 入口 no-op + isPopTeenWindow 钉死 NO）
        Class msVC = SSClass(@"SOMainSquareViewController");
        SSHook(msVC, @"showYoungAlert",                              (IMP)&hook_msYoungAlert,   (IMP *)&orig_msYoungAlert);
        SSHook(msVC, @"showYoungAlertWithCompletion:",               (IMP)&hook_msYoungAlertC,  (IMP *)&orig_msYoungAlertC);
        SSHook(msVC, @"showYoungPopViewWithCompletion:",             (IMP)&hook_msYoungPopC,    (IMP *)&orig_msYoungPopC);
        SSHook(msVC, @"showYoungPopViewWithCompletion:useGlobalQ:",  (IMP)&hook_msYoungPopCQ,   (IMP *)&orig_msYoungPopCQ);
        // 主广场内部呈现入口（被上面 4 个公开入口调用，也可能被别的路径直接调）
        SSHook(msVC, @"_showYoungAlert",                                     (IMP)&hook_msYoungInternal, NULL);
        SSHook(msVC, @"readyToShowYoungAlertView:",                          (IMP)&hook_msReadyShow,    NULL);
        SSHook(msVC, @"readyToShowYoungAlertView:useGlobalQ:",               (IMP)&hook_msReadyShowQ,   NULL);
        SSHook(msVC, @"globalAlertQueueShowYoungAlert:alertItem:closeHandler:",      (IMP)&hook_msGlobalAlertQ, NULL);
        SSHook(msVC, @"globalQueueShowTeenagerNotionPopupView:alertItem:closeHandler:", (IMP)&hook_msGlobalNotionQ, NULL);
        SSHook(msVC, @"globalAlertQueueShowYoungAnwserPageWithCompletion:alertItem:closeHandler:", (IMP)&hook_msGlobalAnswerQ, NULL);
        SSHook(msVC, @"showNewTeenagerNotionGuideWithCompletion:",           (IMP)&hook_msNewGuide,    NULL);
        // 私聊页 / 账号全局 的青少年提醒呈现入口（偶发弹窗的另一来源）
        SSHook(pcvc, @"showTeenagerModeAlert",                    (IMP)&hook_pcTeenAlert,    NULL);
        SSHook(pcvc, @"showVirtualChatTeenRestrictAlertIfNeeded", (IMP)&hook_pcTeenRestrict, NULL);
        Class acctMgr = SSClass(@"SOAccountGlobalBusinessManager");
        SSHook(acctMgr, @"showTeenagerCompliance", (IMP)&hook_acctTeenCompliance, NULL);
        SSHook(acctMgr, @"showTeenagerGuardian",   (IMP)&hook_acctTeenGuardian,   NULL);
        Class youngCfg = SSClass(@"YoungConfigModel");
        SSHook(youngCfg, @"setIsPopTeenWindow:",                     (IMP)&hook_setIsPopTeenWindow, (IMP *)&orig_setIsPopTeenWindow);

        // ── 隐私图片解除（v1.39.0：只注册真机实测命中的链路）──
        // ① 读取端
        Class snapInfo = SSClass(@"SOSnapInfoModel");
        SSHook(snapInfo, @"privacyProtect", (IMP)&hook_sim_privacyProtect, (IMP *)&orig_sim_privacyProtect);
        SSHook(snapInfo, @"snapchatState",  (IMP)&hook_sim_snapchatState,  (IMP *)&orig_sim_snapchatState);

        // ② 动作端：不销毁、不审计
        //    注意 _handleIMPushMsg_snapchat_state_change: 一律原生（内含 setMsgStatus:，吞掉会卡「上传中」）
        Class pcImMgr = SSClass(@"SOPrivateChatIMManager");
        SSHook(pcImMgr, @"_handleIMPushMsg_privacy_protect_finish_view:msgId:", (IMP)&hook_finishView, (IMP *)&orig_finishView);
        SSHook(pcvc, @"setupScreenshotAuditManager", (IMP)&hook_setupAudit, NULL);
        SSHook(SSClass(@"SOUploadShotScreenRequest"),
               @"requestReportScreenShot:onSuccess:onFailure:onFinish:", (IMP)&hook_reportShot, NULL);

        // ③ 截屏黑屏解除：Soul 把隐私图塞进 secure UITextField 容器 → 先放行、一有交互就恢复
        if (!gSSRelaxedTF) gSSRelaxedTF = [NSHashTable weakObjectsHashTable];
        SSHook(SSClass(@"UITextField"), @"setSecureTextEntry:", (IMP)&hook_tf_setSecure, (IMP *)&orig_tf_setSecure);
        SSHook(SSClass(@"UITextField"), @"becomeFirstResponder", (IMP)&hook_tf_becomeFirst, (IMP *)&orig_tf_becomeFirst);
        SSHook(SSClass(@"UITextField"), @"setText:",             (IMP)&hook_tf_setText,     (IMP *)&orig_tf_setText);

        // ⑤ 焚毁态读取闸门：只钉这两个读取值，UI 就永远不会把消息当成「已焚毁」而拒绝点开
        Class layoutModel = SSClass(@"SOGCMsgLayoutModel");
        SSHook(layoutModel, @"isSnapBurned",  (IMP)&hook_gc_isSnapBurned,  (IMP *)&orig_gc_isSnapBurned);
        SSHook(layoutModel, @"snapBurnState", (IMP)&hook_gc_snapBurnState, (IMP *)&orig_gc_snapBurnState);

        // ⑦ 自带查看器：有本地图就直接显示，彻底绕开服务端换图接口（token 到期也能看）
        Class snapCell = SSClass(@"SOSnapBaseCell");
        SSHook(snapCell, @"updateSubclassingUIWithChatMessageModel:",
               (IMP)&hook_snapcell_update, (IMP *)&orig_snapcell_update);
        SSHook(snapCell, @"tapCover", (IMP)&hook_snapcell_tapCover, (IMP *)&orig_snapcell_tapCover);

        // ④ 图片本地缓存：SDWebImage 下载成功即落盘，加载失败从本地兜底（应对服务端阅后销毁）
        Class sdMgr = SSClass(@"SDWebImageManager");
        SSHook(sdMgr, @"loadImageWithURL:options:context:progress:completed:",
               (IMP)&hook_sd_load_ctx, (IMP *)&orig_sd_load_ctx);

        // 启动时后台跑一次缓存维护：① v1.47.0 把目录从 Documents/ss_img_cache 搬到
        // Library/SoulSlim（只迁移能对上 msg 的图，老垃圾随老目录删除）；② 再按上限裁一次。
        // 只动 Documents/ss_img_cache 与 Library/SoulSlim 这两个本插件自己建的目录。
        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            @autoreleasepool {
                ss_img_migrate_legacy();
                ss_img_gc_now();
            }
        });
    }
}
