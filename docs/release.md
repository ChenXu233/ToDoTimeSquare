# ToDoTimeSquare Release History

---

## ✨ V0.11.10

**发布日期:** 2026-12-22

**版本号:** 0.11.9 → 0.11.10

---

## 🪟 统一托盘菜单

- **托盘右键菜单改为应用自绘统一 Flutter 窗口**：Windows、macOS 与 Linux X11 默认弹出独立无边框置顶菜单窗口，复用 GlassContainer 玻璃风格；禁用信息行保持置灰不可点，支持分隔线、hover 高亮、↑/↓ 导航、Enter/Space 确认、Esc 关闭以及点击外部或失焦收起；菜单跟随当前主题与界面语言即时重建；
- **首次右键懒创建、之后隐藏复用**：菜单由 `desktop_multi_window` 独立子引擎承载，主窗口经跨窗口通道发送菜单项、主题与语言并等待选中下标；首次创建约 0.5–0.8 秒，之后通常 18–31ms 复用同一窗口；首次显示前在隐藏状态完成内容帧渲染与尺寸设置，避免旧帧或空白闪烁；
- **多屏与 DPI 精确定位**：以光标为右下角向上展开并夹取到当前显示器工作区，支持副屏负坐标；弹出前按文本测量逻辑尺寸，并预留边框与物理像素取整余量，修复小尺寸/125% 缩放下 1.6px 的布局溢出；
- **Linux Wayland 原生 DBusMenu 兜底**：检测到 Wayland 会话（或 `GDK_BACKEND=wayland`）时继续使用桌面宿主导出的原生菜单；X11 会话或 `GDK_BACKEND=x11` 仍使用自绘窗口；自绘窗口创建/显示失败也会自动回退原生菜单，不丢失托盘菜单能力；
- **子窗口精确识别与键盘焦点**：Windows / macOS / Linux runner 为每个多窗口子引擎提供自身的原生窗口句柄通道（`todotimesquare/window_native`），托盘菜单与专注悬浮窗可同时存在，不再按窗口类名误认；Windows 额外将键盘焦点交给 Flutter 子视图，右键弹出后无需先点击即可使用 Esc、方向键与 Enter，并增加焦点看门狗，超时未获焦点时自动收起，避免留下无法失焦关闭的孤儿菜单；
- **退出与窗口生命周期修复**：托盘菜单“退出应用”先销毁菜单子引擎、悬浮窗子引擎（不修改悬浮窗开启设置，供下次启动恢复），再关闭主窗口，必要时 500ms 兜底结束进程；修复退出时菜单/悬浮窗短暂残留与主窗口关闭缓慢的问题；隐藏主窗口到托盘后菜单仍可正常弹出并执行“打开主窗口”等动作；
- **移除 Windows 专用 Win32 菜单桥接**：删除 `windows/runner/flutter_window.cpp` 中的 `TrackPopupMenuEx` 菜单代码、`todotimesquare/tray_menu` 通道及 `tray_menu_opener*.dart`；托盘图标仍由原生宿主提供，三端菜单交互与样式共用一套 Flutter 实现；

## 🧪 质量

- `flutter analyze` 0 issue；全量 **279 个测试通过**（新增 11 个测试，覆盖菜单协议、平台选择、布局定位、交互与键盘导航、面板层级、自动尺寸等）；
- Windows Release 实机验证：右键弹出、禁用信息行、点击操作项、Esc、点击外部/切换窗口关闭、方向键 + Enter、隐藏到托盘后打开主窗口、与专注悬浮窗并存并切换、退出应用关闭全部窗口与进程、重启恢复悬浮窗；首次弹出约 0.5–0.8 秒，复用弹出约 18–31ms；
- Windows Release 与 Web Release 本地构建通过；macOS/Linux runner 与多窗口通道已接入，由 GitHub Actions 多平台 Release 构建验证（本地无 macOS/Linux 运行环境）；

---

## 🔖 V0.11.9

**发布日期:** 2026-12-21

**版本号:** 0.11.8 → 0.11.9

---

## ✨ 启动体验

- **新增 Flutter 启动加载画面**：`main.dart` 新增 `AppStartupGate`，先显示 `StartupLoadingApp` / `StartupLoadingScreen`，首帧后即可播放四色方块脉动标识与加载圆点；数据库迁移和服务初始化在加载画面背后异步完成，完成后 320ms 淡入主界面。启动页包含实时区域无障碍语义、窄屏单列自适应、系统“减少动画”下停用缩放/闪烁，首次启动超过 8 秒显示“首次启动可能需要一点时间，请稍候…”提示；
- **启动画面品牌形象统一**：Flutter 启动页与 Web 首屏共用同一套四色方块（青绿 / 黄 / 珊瑚 / 红）、圆角玻璃底座、渐变背景与中英文案；新增 `loading`、`startupSlowHint` 国际化文案（正在加载 / Loading，流窗拾刻 / Todo Time Square）；
- **Web 首屏增强**：`web/index.html` 在 Flutter 引擎下载前就渲染 HTML/CSS 启动画面，支持系统深色模式、浏览器语言判断和 `prefers-reduced-motion`；`flutter-first-frame` 后淡出并在过渡结束移除；30 秒仍未完成时显示错误说明与“重新加载”按钮，`flutter_bootstrap.js` 加载失败触发 `startup-boot-error` 提示，`<noscript>` 给出启用 JavaScript 提示；`web/manifest.json` 的背景色与主题色同步为启动页配色；
- **Android 原生启动画面适配**：Android 12+ 通过 `values-v31` / `values-night-v31` 启用 `windowSplashScreenAnimatedIcon`，使用 `splash_mark.xml` 四色方块矢量与 `splash_animated_icon.xml` 依次弹出动画（总时长 590ms）；普通与夜间 `launch_background`、`NormalTheme` 窗口背景改为 `@color/launch_background`（浅色 `#E3FFE7` / 深色 `#0F2027`），减少冷启动白闪与主题突变；

## 🧪 质量

- `flutter analyze` 0 issue；全量 268 个测试通过（新增启动页测试覆盖中文窄屏、语义标签、脉动动画多帧无异常、英文慢启动提示从透明到显示）；
- Web Release 与 Windows Release 本地构建通过；GitHub Actions 多平台 Release 由 `v0.11.9` 标签触发并构建全部平台产物；

---

## 🔖 V0.11.8

**发布日期:** 2026-12-21

**版本号:** 0.11.7 → 0.11.8

---

## 🐛 修复

- **悬浮卡片调整尺寸时更顺滑**：根因是拖拽缩放角时每次指针移动都在 Dart UI 线程同步调用 `window.setSize`（同步 `SetWindowPos` 会阻塞悬浮窗 UI 线程），同时原生悬浮窗内叠加了多层实时 `BackdropFilter`；现在 Windows 悬浮窗尺寸调整改由 runner 平台线程通过 `todotimesquare/floating_window` 通道异步执行 `SetWindowPos`，Dart 侧按约 60Hz 合并、去重缩放请求并在松开时应用最终尺寸；原生悬浮窗背景毛玻璃由系统亚克力负责，传入 `backdropBlur: 0` 跳过冗余 Flutter 模糊；每秒倒计时仅通过 `ValueNotifier` 重建卡片而不是整个 `MaterialApp`；`GlassContainer` 在 `blur <= 0` 时跳过 `BackdropFilter`；
- **托盘右键菜单打开期间计时继续渲染**：根因是 `nativeapi` 的 `Menu.open` 在 Windows 直接调用阻塞的 `TrackPopupMenu`，菜单关闭前一直占用 Dart UI 线程，悬浮窗轮询与主窗口动画都会停住；现在 Windows 托盘右键菜单改由 runner 平台线程构建并弹出原生 Win32 菜单（保留动态条目、置灰信息行、分隔线、深色主题与光标上方右对齐），选中结果经 `todotimesquare/tray_menu` 通道返回后执行对应动作；同一时间只允许一个菜单打开，原生通道不可用时保留原 `nativeapi` 回退实现；

## 🧪 质量

- `flutter analyze` 0 issue；全量 268 个测试通过（新增 `backdropBlur: 0` 不产生 `BackdropFilter`、`GlassContainer` 玻璃层、`FocusFloatingData` 相等性等回归断言）；
- Windows Release 与 Debug 实机验证：托盘右键菜单保持打开 3.6 秒期间悬浮窗倒计时从 24:59 持续走到 24:55，菜单「暂停」生效，主窗口隐藏时菜单打开与「打开主窗口」正常；拖拽缩放角可放大到 691×563 物理像素并正常切换展开布局，全程无异常日志；
- Windows Release 与 Web Release 本地构建通过；

---

## 🔖 V0.11.7

**发布日期:** 2026-12-21

**版本号:** 0.11.6 → 0.11.7

---

## 🐛 修复

- **修复托盘右键无反应**：现象是托盘右键不弹菜单，实际连左键唤回主窗口也收不到——`tray_manager 0.9`（nativeapi）把托盘宿主窗口建在 Dart UI 线程上，而 runner 启用了 `RunOnSeparateThread`，该线程没有 Win32 消息循环，任务栏发来的托盘点击消息不会被派发。新增 `windows_message_pump.dart`，桌面端以 16ms 轻量定时 `PeekMessageW` / `TranslateMessage` / `DispatchMessageW` 抽送该线程消息，托盘左右键事件恢复；
- **托盘右键新增类似 QQ / 网盘的动态菜单**：右键托盘图标弹出“倒计时 · 状态”“任务：xxx / 未绑定任务”，以及打开主窗口、打开/关闭悬浮窗、继续/暂停/开始计时/停止提示、退出应用；菜单每次弹出前按 Provider 最新状态重建，并使用 `Placement.topEnd` 向光标上方展开；左键仍可唤回主窗口；
- **修复关闭主窗口与悬浮窗后残留“幽灵悬浮窗”**：旧逻辑关闭时只是把子窗口停靠到屏幕外（-30000,-30000）而不销毁，子引擎与窗口仍然存活；系统之后把窗口移回屏幕，就出现一个与主窗口状态脱节、点什么都没反应的悬浮窗。现在关闭悬浮窗时主窗口经 `focus_floating_host` 通道发送 `closeSelf`，子窗口真正关闭、引擎随之销毁，主窗口丢弃 controller；再次开启时重新创建子窗口；host 通道注册失败会重试，健康检查放宽到 8 秒；
- **关闭流程防重入与兜底**：`closeSelf` 触发的关闭请求会被放行，用户从其他途径关闭时仍先同步关闭悬浮窗模式；主窗口未响应时 800ms 后自行销毁，不再留下无响应窗口；
- **保持 Web 构建可用**：Win32 消息抽送拆分为 `windows_message_pump_io.dart`（`dart:ffi`）与 `windows_message_pump_stub.dart`，经 `windows_message_pump.dart` 条件导出，Web 产物不引入 `dart:ffi`；

## 🎨 悬浮窗改版

- **默认缩小为 132×132 的紧凑方形**：只显示倒计时、细进度条、两个 38×38 等大的纯图标玻璃按钮（打开主窗口、继续/暂停/开始/停止提示）与右上角小关闭按钮；去掉“专注悬浮窗”标题、logo、状态文字（已暂停/专注中/休息中…）以及可拖动的六个圆点；整个卡片空白区域都能拖动窗口；
- **支持鼠标拖拽缩放与扩展布局**：右下角新增缩放角标（最小 132×132、最大 560×560，由 `window.setSize` 驱动，不启用系统边框）；放大到 220×168 后切换为扩展布局，显示 logo、标题、状态胶囊与任务面板（未绑定任务显示“未绑定任务”，高度不足 212 时自动省略），倒计时随尺寸自适应；应用内兜底悬浮卡片同步为紧凑方形；
- 新增/更新中英文文案与设置说明、README 功能与架构约定；

## 🧪 质量

- `flutter analyze` 0 issue；全量 264 个测试通过（新增紧凑/扩展布局、等大按钮、缩放角标手势、托盘菜单条目等断言）；
- Windows Debug 与 Release 实机验证：132×132 紧凑窗显示、拖拽缩放到约 254×238 逻辑像素后切换扩展布局、点关闭后子窗口与子引擎消失、主窗口隐藏时等待无窗口重新出现、托盘右键逐项验证“关闭悬浮窗 / 打开悬浮窗 / 继续 / 打开主窗口 / 退出应用”均生效，退出后进程正常结束；
- Web Release 构建本地验证通过（条件导入后 Web 产物不加载 `dart:ffi`）；

---

## 🎨 V0.11.6

**发布日期:** 2026-12-20

**版本号:** 0.11.5 → 0.11.6

---

## 💅 悬浮窗界面按反馈重做

- **修复四角露出深色方块**：根因是 `SetWindowRgn` 只能裁剪客户区内容，裁不到 DWM 直接绘制的亚克力底层；自定义窗口形状与卡片圆角不一致时四角就露出方形亚克力底色。现改为 Win32 无边框样式 + `DwmSetWindowAttribute(DWMWA_WINDOW_CORNER_PREFERENCE=ROUND)` 让 DWM 原生裁剪亚克力，卡片圆角改用 `DesignTokens.radiusSmall` 与系统圆角一致，不再绘制自定多边形 region；
- **恢复应有的透明度与模糊**：卡片直接采用应用现有 `GlassContainer` 的通用参数——`opacity: 0.10`、`blur: 20`、默认白色 0.2 透明边框，不再叠加额外黑色渐变层；实时亚克力修正为 `accentFlags = 0`（此前 flags=2 会被系统近乎绘成黑色），让下方颜色真实透出；
- **未绑定任务时不再显示任务占位条**：无任务时直接省略整个任务面板与“未绑定任务/自由专注”提示，只展示计时与操作；绑定任务时才显示任务条；
- **移除空闲“准备专注”状态胶囊**：空闲时不再渲染该胶囊也不占右侧空间，计时区域更紧凑；仅在运行/暂停/时间到/响铃等有状态时显示小型玻璃状态胶囊；
- **操作按钮统一为透明玻璃拟态**：开始/暂停/继续按钮与打开番茄钟、关闭按钮全部基于 `GlassContainer`（透明白色玻璃，深色模式 0.09–0.18 不透明度，模糊 20），去掉原来的实色青色填充与深色文字；开始计时现在就是透明玻璃按钮；
- 在本地 Windows Release 构建 + 小范围彩色背景上实际截图验证：四角干净无方块、背景色透过毛玻璃可见、空闲态无任务条/无状态胶囊/透明按钮；

## 🧪 质量

- `flutter analyze` 0 issue；全量 256 个测试通过（更新悬浮窗与玻璃按钮组件测试断言）；Windows Release 与 Web Release 构建成功；

---

## 🩹 V0.11.5

**发布日期:** 2026-12-20

**版本号:** 0.11.4 → 0.11.5

---

## 🐛 修复

- **修复统计页显示“发生错误”、所有统计数字为 0 的问题**：历史数据库（`user_version = 4`）结构不一致——`todos.sort_order` 列已存在、`habits` 缺少 `linked_todo_id`、`sync_metadata_table` 表缺失。旧迁移无条件 `ADD COLUMN sort_order` 直接抛出 `duplicate column name: sort_order`，随后还会因缺失列/表在创建索引时失败；数据库停留在 v4，统计 Provider 初始化失败，只显示通用错误横幅；
- **数据库迁移改为幂等**：新增列前检查 `PRAGMA table_info`（`todos.sort_order`、`habits.linked_todo_id` 仅在缺失时添加）；补齐缺失的 `task_tags`、`task_tag_relations`、`sync_metadata_table` 表；所有迁移索引改为 `CREATE INDEX IF NOT EXISTS`；现有任务与专注记录完整保留；
- 新增 v4 结构不一致数据库迁移回归测试；并使用用户真实数据库副本验证：迁移后 `user_version = 6`，统计读取正常（2 次专注、50 分钟、7 个任务、3 个已完成、2 条专注记录）；未修改原数据库文件。

## 🧪 质量

- `flutter analyze` 0 issue；全量测试通过；Windows Release 与 Web Release 构建成功；
- 本修复不要求用户删除或重建数据库，安装更新并重启应用后会自动补齐结构。

---

## 🩹 V0.11.4

**发布日期:** 2026-12-20

**版本号:** 0.11.3 → 0.11.4

---

## 🐛 修复

- **修复开始计时后仍会崩溃（`0xC0000005`）**：进一步确认根因仍是上游 `flutter/flutter#197347` —— Flutter 3.50.x Windows 上多个引擎共用同一 ANGLE `StateManager11`，**即使关闭 Impeller 改用 Skia 也仍走 ANGLE**；进入计时后主窗口与悬浮窗子引擎每秒同时重绘，竞争再次触发访问冲突。Flutter 3.50.3 稳定版不包含修复，仅关闭 Impeller 或调整隐藏方式无法根治；
- **升级到包含上游修复的 Flutter SDK**：项目与 CI/发布工作流全部升级到 `Flutter 3.52.0-0.2.pre`（beta，Dart 3.15，引擎 `a85e30c61f`，已包含 ANGLE/D3D11 多线程修复）。移除 `third_party/desktop_multi_window` 兼容副本和主/子引擎关闭 Impeller 的临时开关，恢复 pub 版 `desktop_multi_window ^0.3.1` 与默认 Impeller 渲染；
- 保留并验证隐藏创建、按窗口类查找 HWND、实时亚克力透明、圆角裁剪以及屏外停靠/恢复机制，避免默认窗口闪现和反复原生 ShowWindow 生命周期问题；
- 顺带修复习惯打卡 `isCheckedIn` 在跨 UTC 日期边界（本地凌晨）查询失败的问题：改用本地自然日的半开区间查询，不再用 SQL 年/月/日分量比较。

## 🧪 质量

- 使用 **Flutter 3.52 beta 的本地 Windows Release 构建**完成离屏压力验证：启用悬浮窗 → 开始计时并持续重绘 8 秒 → 暂停 → 停靠屏幕外 → 恢复 → 再次开始计时 → 完成流程；全程进程存活、正常退出码、无 `0xC0000005`，测试窗口始终位于屏幕外；
- `flutter analyze` 0 issue；全量 255 个测试通过；Windows Release 与 Web Release 构建通过；
- 说明：`3.52.0-0.2.pre` 为 beta 通道版本，待包含上游修复的稳定版发布后可直接切换回 stable；

---

## 🩹 V0.11.3

**发布日期:** 2026-12-19

**版本号:** 0.11.2 → 0.11.3

---

## 🐛 修复

- **彻底修复悬浮窗关闭/重新开启时仍会闪退（`0xC0000005`）**：v0.11.2 即便已把 Impeller 切换为 Skia，只要通过 `desktop_multi_window` 的原生 `ShowWindow` 隐藏后再次显示悬浮窗，Flutter 3.50.x Windows 多引擎仍会在 `flutter_windows.dll` 访问冲突。现在悬浮窗首次显示后不再调用原生隐藏/重显：关闭时由子引擎通过 `WindowState`/原生窗口 API 把窗口停靠到屏幕外并暂停轮询，再次开启时恢复原位置并继续同步；应用退出前始终保持同一引擎与窗口存活；
- **Windows 隐藏创建 + 独立 HWND 查找**：Windows 子窗口以 `hiddenAtLaunch` 创建，由子引擎枚举当前进程窗口类 `FLUTTER_MULTI_WINDOW_WIN32_WINDOW` 定位自身 HWND，不依赖前台/焦点状态；完成透明、圆角、尺寸配置后只显示一次，消除默认 800×600 空白窗口闪现，也使“重启后恢复悬浮窗”和后台启动保持可靠；macOS/Linux 保持原有可见创建流程；
- 健康检查回退不再强行调用原生隐藏，未报到的隐藏窗口天然不可见，主窗口自动显示应用内悬浮卡片。

## 🧪 质量

- 使用**本地 Windows Release 构建**（非仅 Debug）完成离屏自动化验证：启用 → 停靠屏幕外 → 恢复，进程全程存活、无 `0xC0000005`、子引擎正常报到且无回退日志；所有测试窗口均位于屏幕外，不遮挡桌面；
- `flutter analyze` 0 issue；全量 255 个测试通过；覆盖率 68.6%；Windows/Web 构建与 CI、Pages、多平台 Release、服务器部署均通过。

---

## 🩹 V0.11.2

**发布日期:** 2026-12-19

**版本号:** 0.11.1 → 0.11.2

---

## 🐛 修复

- **修复原生悬浮窗导致应用随机闪退/访问冲突（0xC0000005）**：根因是 Flutter 3.50.x 在 Windows 上多引擎默认共用 Impeller/ANGLE 的 `StateManager11`（`flutter/flutter#197347`），主窗口与悬浮窗子引擎同时渲染时在显示/隐藏/重绘阶段随机崩溃。Windows 主引擎与悬浮窗子引擎均关闭 Impeller、改用 Skia；为子引擎在 `third_party/desktop_multi_window` 的 Windows 工程中设置 `ImpellerSwitch::Disabled`（其余平台保持上游实现，仅增加该兼容开关；待上游修复进入稳定版后可移除）；
- **修复悬浮窗尺寸错误**：此前测量的是外层 `Material` 包裹层导致窗口被拉到 800px 宽；现在测量实际卡片，窗口尺寸精确贴合卡片（约 336×238）并按相同圆角裁剪，不再出现大面积空白/底座；
- **修复“无法透视桌面”**：Windows 11 的 DWM 系统 backdrop 不能实时采样窗口下方内容，替换为 `SetWindowCompositionAttribute` + `ACCENT_ENABLE_ACRYLICBLURBEHIND` 实时毛玻璃，并在窗口显示后再次应用；按深浅主题更新色调；透明窗口背景与卡片透明层生效；
- **重做悬浮窗界面并统一复用现有透明组件**：删除自定义渐变块按钮，卡片、任务区、状态胶囊、开始/暂停/停止提示、打开番茄钟、关闭按钮全部基于应用现有的 `GlassContainer` 与 `DesignTokens` 构建；保留点击/悬停/禁用状态与可访问标签；修复原生窗口脱离 Navigator 时文字继承黄色下划线兜底样式的问题。

![悬浮窗实拍效果](focus-floating-glass.png)

## 🧪 质量

- 本地 Windows Debug 验证：原生悬浮窗显示、隐藏、再次显示完整周期进程保持存活（包括离屏自动化切换测试），无访问冲突；高饱和背景上确认毛玻璃实时采样桌面下方颜色；
- `flutter analyze` 0 issue；全量 widget 测试通过；覆盖率 68.6%；Windows 主引擎与子引擎均由同一份本地副本构建。

---

## 💅 V0.11.1

**发布日期:** 2026-12-19

**版本号:** 0.11.0 → 0.11.1

---

## 💄 UI 优化

- **Windows 原生悬浮窗真实透视 / 亚克力玻璃效果**：子窗口改用透明背景与系统 Acrylic 视觉特效（macOS 使用 HUD 玻璃材质，Linux 保持透明背景），下方桌面/应用内容可透过窗口显示；窗口形状按 28px 圆角裁剪，并按 Flutter 卡片内容自适应尺寸，去除外部深色矩形底板与多余留白；
- **统一玻璃按钮组件**：新增可复用 `GlassButton` / `GlassIconButton`（半透明渐变玻璃、镜面高光描边、柔和投影、悬停与按压缩放反馈、禁用态与语义标签），悬浮卡片内开始/暂停/停止提示、打开番茄钟、关闭按钮全部替换为玻璃按钮；
- **玻璃质感卡片重制**：卡片采用真实半透明渐变 + 背景模糊、镜面高光层、环境色光晕与柔和边框；倒计时、状态胶囊、进度条与任务信息层级重新排版，绑定/未绑定任务与深浅主题均有完整适配；
- 修复原生悬浮窗直接位于 `MaterialApp` 根部时文字继承黄色双下划线兜底样式的问题，以及应用内悬浮卡片高度增加后右下角被视口裁切的问题；窄宽度下倒计时自适应缩放不溢出。

## 🧪 质量

- 新增玻璃按钮悬停/按压/点击/禁用态、玻璃卡片窄宽度布局与背景模糊测试；Windows Debug 与 Web Release 构建通过，并在本地与线上 Web 端实际验证开启、开始/暂停及明暗主题显示。

---

## 📦 V0.11.0

**发布日期:** 2026-12-19

**版本号:** 0.10.0 → 0.11.0

---

## ✨ 新功能

- **专注悬浮窗模式（第 5 项）**：在番茄钟页右上角或设置页一键开启；实时显示本次专注的任务标题、倒计时、进度与状态（专注中 / 休息中 / 已暂停 / 时间到），可直接开始、暂停、停止提示或打开番茄钟页；
- **未绑定任务状态**：未在番茄钟页绑定任务时，悬浮窗显示“未绑定任务 / 自由专注 · 可在番茄钟页选择任务”，绑定后立即切换为任务标题；
- **Windows / macOS / Linux 原生置顶迷你窗**：桌面端通过独立 Flutter 子引擎创建始终置顶、无边框、不可缩放的小窗，可拖动并脱离主窗口悬浮在其他应用之上；主窗口状态通过跨窗口通道实时同步；
- **应用内可拖动悬浮卡片**：Web、Android、iOS 或原生小窗不可用/未响应时自动回退到应用内悬浮卡片，可在任意页面悬浮停留并拖动位置；
- 悬浮窗开关持久化保存，重启后恢复；完整重置设置时关闭悬浮窗模式。

## 🧪 质量

- 新增悬浮窗状态模型、跨窗口控制协议、服务持久化与命令处理、应用内悬浮卡片交互（未绑定/绑定任务、计时切换、拖动、关闭、时间到）测试；
- 桌面子引擎注册 `desktop_multi_window` 插件；Windows/macOS/Linux 构建由多平台发布工作流验证。

---

## 📦 V0.10.0

**发布日期:** 2026-12-19

**版本号:** 0.9.1 → 0.10.0

---

## ✨ 新功能

- **桌面后台运行（Windows / macOS / Linux）**：系统托盘图标与菜单；关闭窗口时隐藏到托盘并保持番茄钟计时、通知继续运行，可在设置中开关“关闭窗口后后台运行”，托盘菜单可重新显示主窗口或真正退出应用；
- **结束提示方式可选**：系统通知或强制停止提示。系统通知在各桌面平台与移动端发送原生通知；强制停止提示在计时结束时把桌面窗口带到前台并显示全屏遮罩，需用户确认后才会停止提示并进入下一阶段；
- **AI 任务 Agent**：任务右键菜单与规划页可打开“AI 拆解与排期”，由 AI 输出结构化子任务、时长与前置依赖；支持配置 Claude 或 OpenAI 兼容服务（API Key 安全存储，Base URL / 模型可编辑），应用前可预览并自动拆分为时间块排期；
- **DAG 依赖图与甘特图**：新增任务规划页（首页入口），DAG 按拓扑层级显示任务节点、依赖箭头与阻塞/可开始/完成状态，点击节点管理前置任务（自动阻止自依赖与成环）；甘特图按天展示时间块、支持前后一天/回到今天与未排期任务列表；
- 任务依赖通过 SQLite schema v6 的 `task_dependencies` 表持久化，并接入现有增量同步。

## 🧪 质量

- 新增依赖仓储/Provider 校验、AI 规划调度、OpenAI 兼容提供方、提示模式、桌面后台服务、DAG/甘特图布局与界面测试。

---

## 📦 V0.9.1

**发布日期:** 2026-12-18

**版本号:** 0.9.0 → 0.9.1

---

## 🐛 Bug 修复

- 修复统计页在窗口较高、内容较短时渐变背景未铺满视口、底部露出 Scaffold 底色（深色主题下为黑块）的问题；
- `GradientBackground` 改为始终填满可用约束，所有使用该背景的页面在内容较短或大屏/缩放下保持背景完整；
- 新增 `GradientBackground` 铺满约束的组件测试，以及统计页高视口（1280×1600）回归测试。

---
## 📦 V0.9.0

**发布日期:** 2026-12-17

**版本号:** 0.8.0 → 0.9.0

---

## ✨ 新功能

- 统计页全面重做：统一玻璃拟态响应式布局、今日专注 Hero 概览、7/30 天趋势切换、环形任务完成率与重要性分布、可展开 Top 5 排行、紧凑习惯打卡区；
- 7/30 天趋势支持缺失日期补零、本地化星期、悬浮详情与合计/日均/最佳日摘要；
- 统计页加载骨架屏、错误重试、空状态“开始专注”入口与下拉刷新；
- 全量迁移到 `material_ui` / `cupertino_ui` 新版本库。

## ⚡ 性能与数据

- 统计查询全面下推 SQL：概览、每日趋势、任务完成率、重要性分布与全历史任务排行均在数据库聚合；
- 任务排行不再受最近 100 条限制；任务完成趋势同时覆盖范围内创建与范围内完成的任务；
- 习惯统计一次批量查询替代 N+1 查询；
- 修复习惯最近打卡日期/完成率的自然日边界问题。

## 🔒 安全与稳定性

- 生产环境强制 `JWT_SECRET_KEY`、CORS 白名单配置化；
- 登录令牌与 Claude API Key 迁移至 `flutter_secure_storage`，自动迁移旧 SharedPreferences 明文；
- 任务手动排序持久化（schema v5）、任务 UUID、新建/编辑/清空字段与父子任务变更修复；
- 同步合并保留服务端 `updated_at`、事务合并与同步后 Provider 缓存刷新。

## 🧪 工程与 CI

- 新增 Flutter Widget 测试、三尺寸 Golden 基线、后端 `/sync` 接口测试；
- CI 启用覆盖率门槛（可维护源码 50%，当前 56.6%）与严格 `flutter analyze`（0 issue）；
- 发布 / Pages 工作流升级至 Flutter 3.50.3。

---
## 📦 V0.8.0

**发布日期:** 2026-01-10

**版本号:** 0.7.3 → 0.8.0

---

## ✨ 新功能

### 用户认证
- :sparkles: feat(auth): 实现用户认证系统
- :sparkles: feat(ui): 添加用户登录功能

### 标签系统
- :sparkles: feat(tags): 实现任务标签系统功能
- :sparkles: feat(tags): 重构标签选择器 UI 为响应式布局

### 数据导出
- :sparkles: feat(export): 添加数据导出功能

### 国际化
- :globe_with_meridians: feat(i18n): 实现国际化框架
- :globe_with_meridians: feat(i18n): 添加中英文资源文件

### 后端服务
- :sparkles: feat(backend): 新增 FastAPI 后端服务
- :sparkles: feat(sync): 恢复同步功能核心文件
- :sparkles: feat(sync): 恢复同步记录模型
- :sparkles: feat(settings): 新增设置页面和同步功能

---

## ♻️ 重构优化

- :recycle: refactor: 代码质量优化
- ✨ feat(ui): 重构登录注册界面，优化输入框和按钮样式
- ✨ feat(ui): 优化 TaskTray 展开动画效果

---

## 🐛 Bug 修复

- :bug: fix(backend): 修复 bcrypt 兼容性并清理依赖
- 🐛 fix(ui): 优化滑动阈值和按钮样式

---

## 🔧 其他变更

- :fire: chore: 移除 Python 后端代码

---

## 📦 新增文件

- `backend/` - FastAPI 后端服务
- `lib/features/auth/` - 用户认证模块
- `lib/features/tags/` - 标签系统
- `lib/features/export/` - 数据导出功能
- `lib/features/settings/` - 设置页面
- `lib/i18n/` - 国际化资源
- `l10n.yaml` - 国际化配置

---

## 📝 提交记录

| 提交 | 描述 |
|:---:|------|
| `92ab4e8` | :bug: fix(backend): 修复 bcrypt 兼容性并清理依赖 |
| `c29088b` | :sparkles: feat(sync): 恢复同步记录模型 |
| `1dda48a` | :sparkles: feat(sync): 恢复同步功能核心文件 |
| `ddd93aa` | :sparkles: feat(backend): 新增 FastAPI 后端服务 |
| `1482457` | :sparkles: feat(settings): 新增设置页面和同步功能 |
| `b7db202` | :globe_with_meridians: feat(i18n): 添加中英文资源文件 |
| `a98ce70` | :globe_with_meridians: feat(i18n): 实现国际化框架 |
| `3d690d9` | :fire: chore: 移除 Python 后端代码 |
| `391859e` | ✨ feat(ui): 重构登录注册界面，优化输入框和按钮样式 |
| `690ff0a` | ✨ feat(ui): 优化 TaskTray 展开动画效果 |
| `619cb8c` | 🐛 fix(ui): 优化滑动阈值和按钮样式 |
| `76eabed` | ✨ feat(tags): 重构标签选择器 UI 为响应式布局 |
| `68b748d` | ✨ feat(tags): 实现任务标签系统功能 |
| `7f118c5` | ♻️ refactor: 代码质量优化 |
| `a0c9966` | ✨ feat(export): 添加数据导出功能 |
| `becf6eb` | ✨ feat(ui): 添加用户登录功能 |
| `75edfd7` | ✨ feat(auth): 实现用户认证系统 |

---
