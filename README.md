# 眠屿 1.2

iPhone 上的离线睡眠声景，本版安装包只需 iPhone，源码保留可选 Apple Watch 伴侣。iOS 17、watchOS 10 起可用。声音由本地合成器生成，无需网络或账号。没有导入 Endel 录音。

## 1.2 新增功能

- **锁屏星球**。在前台开始正式播放后，允许「实时活动」。锁屏和灵动岛显示声景，锁屏及展开状态还显示声音阶段、渐强目标时间（如有）。不展示心率和睡眠记录。暂停会结束活动。系统可能优先显示媒体控件，或将活动收起。[Apple 规定单次活动最多运行 8 小时](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)，之后锁屏可能保留最后的快照。音乐与渐强计时独立运行。
- **呼吸引导**。播放时月面和海浪、和弦等共用音频合成器的起伏相位。上方提示「吸气」「呼气」。在「入睡引导」中关闭「跟随星球呼吸」隐藏提示和缩放。系统「减弱动态效果」会关闭缩放，保留文字。
- **晨间苏醒**。音乐渐强时月面逐渐变为暖色太阳。进入「渐强唤醒」可用 20 秒试听预览。
- **睡眠回放**。轻点首页右上方的时钟，选择日期，轻触或横滑任一曲线，对照当时的声景、应用内音量、附近心率和睡眠阶段。声强由合成器输出的平滑功率计算，未使用麦克风，与耳边实际声压不同。心率显示所选时刻前后三分钟内的样本及实际时间，睡眠仅展示已有记录。无数据时保留空缺，下拉可重新读取。
- **记录范围**。每次正式播放按开始时间归入当晚，中午 12 点之前计入前一晚。只保留最近 7 个有播放记录的夜晚，试听不单独建档。一般每 30 秒取样，渐强时加密。播放日志保存在本机应用支持目录，排除备份，通常每两分钟及暂停时写入。应用异常退出可能丢失末尾的变化。在回放页点垃圾桶逐晚删除，删除正在播放的当晚也会停止该次记录，音乐照常继续。删除不影响系统「健康」。
- **健康权限**。在「入睡引导」开启「根据心率与睡眠调节」，允许 iPhone 读取心率与睡眠。无需安装手表端。回放按所选夜晚首尾播放时间从 HealthKit 查询，不把读数、睡眠阶段或个人基线写入播放日志。预览目录的回放截图使用专门的模拟数据，发布版不附带模拟记录。

## 从睡前到早晨

1. 点声景名下方的「入睡引导」。可在暂停时点「两分钟试听入睡过程」，听旋律如何退去。试听压缩了变化时间，使用本地演示曲线，不读取健康数据。
2. 左右滑动星空或点切换按钮选择声景。用左上角的混音调整海浪、细雨、林风和和弦。右上角选择音频输出。
3. 在「渐强唤醒」设置起床时间、提前多久渐强与夜间、清晨音量。默认 07:30 起床，提前 15 分钟。按下一次本地起床时刻计算。进入渐强窗口后再启动也会从夜间音量开始。
4. 保存后回到首页，点播放并确认能听见声音。夜间的音乐以约 30 分钟为过渡时间。开场声部缓缓浮现，和弦起伏逐步拉长，高音退出后以较低音区和环境声为主。期间可以锁屏。
5. 到点后继续播放直到手动停止。下次需要重新点播放。晨醒优先于入睡调节。

## 使用手表（可选，需从工程另行构建）

- 在 iPhone 的「入睡引导」打开「根据心率与睡眠调节」，按系统提示允许读取心率和睡眠。首次使用手表伴侣时也要打开手表上的眠屿并授权。手表需要已经与 iPhone 配对。没有手表伴侣时仍可读取手机健康中可用的记录。
- 手机播放且开启调节时，手机向手表同步本次播放标识。手表根据系统提供的新样本，向可达的配对手机直接发送近期心率、睡眠状态和个人睡眠心率参考值。手机端也查询本地 HealthKit。记录只保留在运行内存，停止后清除。仅保存偏好与用于手表后台重启的临时会话标识、有效期。手机关闭调节可停止使用两端数据，手表关闭同步可停止手表伴侣传递记录。健康的系统同步和授权由用户在系统设置里单独管理。
- 过去 36 小时内、结束超过一小时的睡眠片段里，若至少有三条心率样本，则以中位数作为参考。只把本次开始后结束且最近 10 分钟内的睡眠记录当作当前调节依据。近期心率取样合并去重，剔除手填记录和异常值。心率下降时略微放缓音乐和星轨。收到睡眠片段后进一步淡去高音。后续清醒记录不会重新引入开场旋律。
- 这是声景调节规则，不能判断本人是否睡着。Apple Watch 被动心率间隔不固定，睡眠阶段可能在醒后才写入，锁屏时 HealthKit 读取也可能受限。没有样本、失联或拒绝授权时，时间过渡和音乐渐强仍可使用。应用不启动体能训练、不写健康记录、不上传至服务器。
- 手机不会打开系统铃声或更改媒体音量。系统媒体音量为零、暂停播放、关闭应用、系统终止进程或耳机断开都会影响音乐唤醒。来电后只在系统允许时尝试继续。重要日程建议另外设置闹钟。

## 试听文件

- Preview/Drift.m4a 为默认声景实际速度的前 60 秒。
- Preview/Transition.m4a 为 120 秒加速入睡演示。
- Preview/Morning.m4a 为 20 秒晨醒演示。试听文件尾部另加淡出，整夜播放不会自动淡出停机。

## 编译和测试

使用 Xcode 26.4 打开 Nocturne.xcodeproj，安装 iOS 和 watchOS 平台与模拟器，选择 Nocturne 运行手机端，NocturneWatch 运行手表端。真机需为两个 target 配置同一团队。若需更换包名，请在 Project 的 Build Settings 里统一修改 NOCTURNE_APP_ID，Debug 和 Release 都要改。手机包名、手表包名和 WKCompanionAppBundleIdentifier 会一起更新。实时活动扩展使用 `$(NOCTURNE_APP_ID).live`，与主程序使用同一团队。手机需要 HealthKit，选装手表需要 HealthKit 与 HealthKit Background Delivery。

执行 `Tools/Package.sh` 生成 `Build/Nocturne-iPhone-unsigned.ipa`。该文件未签名，安装前需签名。请保留并分别签名 `PlugIns/NocturneLive.appex` 和 `Nocturne.app`，匹配各自 App ID 和描述文件，先扩展再主程序。移除扩展将失去实时活动。手表包检查脚本只适用于另行制作的含 Watch 版本。

- Shared/Guide.swift 包含独立于系统接口的声音调节算法。
- Shared/HealthFeed.swift 处理健康查询和观察，Shared/Link.swift 负责配对通信，Watch/WatchApp.swift 是手表入口。
- Nocturne/Player.swift 负责音频会话、试听、媒体控制和中断，Nocturne/Tide.c 实现相位连续的立体声合成器。音频回调只读取原子参数，不访问健康数据库。
- Nocturne/Sky.swift 绘制星空与轨道。Tools/Engrave.swift 生成月面和图标，Tools/Listen.c 可导出试听所需的双声道 PCM。

在工程根目录运行 `Tests/check.sh` 完成时间、调节曲线、端到端合成和四套预设测试。运行 `Tests/check.sh overnight` 追加默认声景 8 小时离线合成测试。模拟器不能验证系统在真机上的整晚后台投递。

## 检查另行重签的手表安装包

开发与 Ad Hoc 分发时，先在同一开发团队登记手机和手表各自的 UDID。为两个 App ID 分别生成匹配的描述文件。先签内层手表应用，再签外层 iPhone 应用。只登记 iPhone 的描述文件无法授权手表安装。参见 [Apple 的 Ad Hoc 配置说明](https://developer.apple.com/help/account/provisioning-profiles/create-an-ad-hoc-provisioning-profile/)。

在装有 Xcode 的 Mac 上执行 `python3 Tools/CheckWatch.py "/路径/重签后的.ipa"`，检查包名、配对、签名、描述文件和健康权限。若本机只记录了一台对应平台的设备，脚本还会核对它的 UDID。设备记录可能过时，需要确认对应当前使用的设备。加 `--structure-only` 只检查未签名包的结构。脚本不会安装应用，静态检查结果不能替代真机验证。

## 技术依据

- [Apple Watch 心率采样](https://support.apple.com/en-lamr/120277)
- [HealthKit 在设备锁定时的限制](https://developer.apple.com/documentation/healthkit/hkerror/errordatabaseinaccessible)
- [HealthKit 后台投递](https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery(for:frequency:withcompletion:))
- [WatchConnectivity 会话](https://developer.apple.com/documentation/watchconnectivity/wcsession)
- [听感参考，Endel 的 Sleep Onset: Slow Down](https://music.apple.com/us/album/sleep-onset-slow-down/1847877688)
