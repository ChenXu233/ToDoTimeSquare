# 架构与模块边界

> **状态**：已实施
> **日期**：2026-12-22
> **读者**：需要理解客户端、桌面子窗口、AI 排期与同步如何协作的开发者与维护者
> **上游材料**：[README](../../README.md)、[服务端配置与接口参考](../reference/server.md)、[ADR 索引](../adr/README.md)
> **测量时间与范围**：无实测统计；窗口尺寸、超时、并发/请求上限等常量以对应源码文件中的常量为唯一出处

## 一句话心智模型

**本地 Drift 数据库驱动界面，Provider 管页面与领域状态；AI 由客户端直连外部模型生成草稿，确认后才写本地库；云同步在「本地多表」与「服务端通用 JSON 记录」之间做增量交换；桌面悬浮窗与自绘托盘菜单是独立 Flutter 引擎，通过通道向主窗口取状态、发命令。**

```text
┌──────────────────────────── Flutter 客户端 ────────────────────────────┐
│ screens / widgets ──► Provider ──► repositories ──► Drift / SQLite      │
│      │                  │  ▲                              ▲           │
│      │                  ▼  │ 同步合并后 reload             │ 增量映射   │
│  TaskPlanningAgent ──► 预览确认后写 todos / 依赖表          │           │
│      │                                                   │           │
│      └── 直连 Claude / OpenAI 兼容 API（Key 存安全存储）   │           │
└──────────────────────────────────────────────────────────┼───────────┘
                                                           ▼
                              backend-rs（线上，内嵌 Web）或 backend（Python）
                              users + sync_entities（通用 JSON 记录）+ sync_logs

桌面主引擎 ◄── WindowMethodChannel / 原生句柄通道 ──► 悬浮窗子引擎、托盘菜单子引擎
```

注意两条边界：自建后端**只负责账号、用户资料与同步**，不转发也不保存 AI API Key；AI 请求从客户端直接发往用户配置的模型服务。

## 应用入口与客户端分层

`lib/main.dart` 的 `main()` 先做子引擎分流：若 `WindowController` 参数表明当前引擎是专注悬浮窗或托盘菜单窗口，就分别进入 `maybeRunFocusFloatingWindow()` 或 `maybeRunTrayMenuWindow()` 并结束主界面启动；只有主引擎才初始化数据库、桌面后台服务、消息泵并 `runApp` 挂载 `MultiProvider`。

| 目录 | 职责 | 不负责什么 |
| --- | --- | --- |
| `lib/screens/`、`lib/widgets/` | 页面、对话框与展示组件（含 `widgets/glass/` 玻璃组件与专注悬浮卡片 `focus_floating_card.dart`） | 不直接拼 SQL，不绕过 Provider 改库 |
| `lib/providers/` | 页面与领域状态（Todo、Habit、Statistics、Pomodoro、Auth、Tag、AI 设置、同步设置等）与业务写入校验 | 不负责网络协议字节细节（交给 `services/`） |
| `lib/services/` | AI 提供方与排期 Agent、认证/同步 HTTP、导出、安全存储、通知、桌面托盘与悬浮窗生命周期 | 不持有跨页面 UI 布局状态 |
| `lib/models/schema/`、`repositories/`、`dtos/` | Drift 表定义、仓储查询与数据 DTO；`repositories/*.g.dart` 为生成代码 | 仓储只做数据访问，业务规则入口在 Provider / Service |
| `lib/models/database/` | `AppDatabase` 单例、schema 迁移与数据库工厂（`drift_flutter` 隐藏平台差异） | 测试时通过 `setInstanceForTesting` 注入隔离实例 |
| `lib/windows/`、`lib/services/*protocol.dart` | 子引擎入口、原生窗口材质/缩放辅助与跨窗口通道协议常量 | 协议文件只放通道名、参数编解码与纯数据，便于两端共用 |
| `lib/theme/`、`lib/i18n/` | 设计 token、主题与国际化（`l10n.yaml` 生成 `APPi18n`） | 不在页面散落硬编码字符串与色值（新增文案优先走 ARB） |

UI 组件从 `package:material_ui/material_ui.dart` 与 `package:cupertino_ui/cupertino_ui.dart` 引入；`GlassContainer` 等玻璃组件内部使用半透明渐变、边框阴影与可选 `BackdropFilter`（`blur <= 0` 时直接跳过模糊滤镜，避免与系统亚克力叠加双倍模糊）。

## 本地数据模型：两种「依赖」与排序

理解任务模块最容易混淆的是三套互不替代的关系字段：

| 概念 | 存储位置 | 作用与约束入口 |
| --- | --- | --- |
| 父子层级（子任务树） | `todos.parent_id` | 任务归属与树形列表；`TodoProvider` 在改父节点时用 `_wouldCreateCycle` 防环 |
| 前置依赖（DAG 边） | `task_dependencies(todo_id, depends_on_todo_id)` | 「必须先完成谁」；`TodoProvider.addDependency` / `setDependenciesFor` 校验自依赖、目标存在与全局无环 |
| 手动排序与排期 | `todos.sort_order`、`planned_start_time`、`estimated_duration` | 拖拽顺序与计划时间块；AI 排期把时间块写进 `planned_start_time` |

DAG 的图视图与甘特图在 `lib/screens/planning/`（`dag_graph_view.dart`、`gantt_view.dart`、`task_planning_layout.dart`）。规划页顶部与画布、依赖编辑、AI 拆解弹窗统一使用 `lib/widgets/glass/` 下的玻璃组件；点击 DAG 节点或甘特任务打开任务详情弹窗（`task_detail_dialog.dart`），可直接开始专注、完成/恢复任务、编辑、进入玻璃依赖弹窗或跳转到前置/后续任务，右键（或长按）弹出与 Todo 列表共用的 `showTaskContextMenu`；Todo 列表项通过 `TodoProvider.isBlockedByDependencies` 展示前置阻塞徽标，并从右键菜单或 DAG 入口与规划页互相跳转（`go_router` 的 `/plan` 支持通过 `extra` 传任务 ID 定位）。布局计算对脏数据有兜底（即使读到历史遗留环也不会把界面卡死），但**正常写入路径必须在 Provider 层拒绝成环**。

### Drift 迁移为什么强调幂等

`AppDatabase` 的版本号由 `schemaVersion` 定义。历史上部分用户的 SQLite 文件出现过「表/列已经存在，但 `user_version` 仍停在旧值」的情况；因此升级迁移不能假设 `from` 版本一定对应纯净 DDL。`app_database.dart` 用 `_addColumnIfMissing`（查 `PRAGMA table_info`）和 `_createIndexIfNotExists`（改写为 `IF NOT EXISTS`）保护升级路径，同时用 `createTable` 的幂等行为补建缺失表。

### 同步在本地表上的边界

- 可变业务表用 `updated_at` 支撑增量上传（`habits` 的历史行该列为空时回退 `created_at`）；合并服务端记录时写回负载中的 `updated_at` 而不是本地当前时间，避免把刚下载的记录当新修改再传回去。
- DAG 前置依赖的跨端删除由 `TaskDependencyRepository` 在同一事务里写入 `sync_metadata_table` 墓碑并上传 `operation: 'delete'`；接收远端 `delete` 只删除本地行、不再生成新墓碑。其他实体表目前只下发删除、不在本地生成整行删除墓碑（字段级协议见[服务端参考](../reference/server.md#同步协议与数据边界)）。

## 统计与数据导出

- **统计**：概览、完成率与重要性分布在仓储 SQL 层聚合（`selectOnly` + 聚合表达式），避免把全表载入内存；每日趋势查询日期窗口内的行后按本地自然日分组并补齐无记录日期（`statistics_repository.dart`、`task_statistics_repository.dart`）。趋势天数切换与图表展示由 `StatisticsProvider` 和 `lib/screens/statistics/` 管理，具体返回排序与筛选条件以仓储方法为准。
- **导出**：`DataExportService`（[`data_export_service.dart`](../../lib/services/data_export_service.dart)）按 `ExportConfig` 选择的实体与时间范围导出 JSON 或 CSV。支持任务（内含 `tagIds` 与 `dependsOn`）、专注记录、习惯、习惯日志、标签、标签关联六类数据。写出走 `FilePicker` 选路径加 `dart:io` 文件写入；当前仓库**没有对应的文件导入服务**。

## AI 拆解与排期：为什么「模型出草稿，代码做调度」

仓库里有两个容易混淆的 AI 服务：

- `AITaskAnalyzer`（[`ai_task_analyzer.dart`](../../lib/services/ai_task_analyzer.dart)）：针对单个新任务标题给出描述、重要程度、参考现有任务的依赖线索与预计时长，属于字段级建议。
- `TaskPlanningAgent`（[`task_planning_agent.dart`](../../lib/services/task_planning_agent.dart)）：针对一个目标任务产出多步拆解与完整时间块排期，供规划页 `task_agent_dialog.dart` 调用。

`TaskPlanningAgent` 刻意把职责切成两段：

1. **非确定性部分交给模型**：根据任务标题、描述、用户补充指令、最大时间块长度以及最多一小批已有未完成任务排期，让模型返回严格 JSON（`summary` + `subtasks[title/description/estimated_minutes/importance/depends_on]`）。提供方封装在 `ai_claude_provider.dart`（Claude Messages API）与 `ai_openai_provider.dart`（OpenAI 兼容接口），由 `AIConfig.createProvider` 统一创建；`AIConfig.configure` 只让当前启用的提供方保留内存中的 Key，防止切换服务后误用旧 Key。API Key 由 `AISettingsProvider` 存入 `SecureStorageService`。
2. **确定性部分全部在本地 Dart 完成**：
   - **解析与防御校验**（`parseResponse`）：兼容 Markdown 代码围栏与前后杂文本提取 JSON；校验非空子任务、数量上限、索引越界与自依赖；时长与重要程度夹取到合法区间；用 DFS 状态数组 `_hasIndexCycle` 拒绝模型给出的循环依赖。
   - **排期算法**（`schedulePlan`）：把超过 `maxBlockMinutes` 的子任务切成连续时间块（前块是后块前置），跨子任务依赖指向被依赖子任务的最后一个块；用 **Kahn 拓扑排序**（同入度候选按原始索引稳定排序）依次放置时间块；放置时避开所有未完成的已有 `plannedStartTime` 占用区间与已放置时间块，遵守前后缓冲分钟数与每日工作时段窗口，起点向未来对齐并受搜索天数上限保护。
   - **预览与落库分离**：对话框先展示草稿与排期预览，只有用户确认后才遍历创建子任务（`parentId` 设为被拆解的原任务，写入 `plannedStartTime` 与 `estimatedDuration`），再调用 `TodoProvider.addDependency` 写入块间 DAG 边（`task_agent_dialog.dart`）。未确认前数据库零写入。

把调度留在纯函数式本地代码里的原因很直接：碰撞检测、拓扑顺序与日期边界可以用普通单元测试精确验证，而模型只负责它擅长的语义拆解；模型输出不稳定或带幻觉依赖时，会在落库前被拒绝。

## 桌面后台、多窗口与专注悬浮窗

### 为什么不能用单窗口思维改桌面功能

`desktop_multi_window` 为每个子窗口启动独立 Flutter 引擎与 Dart isolate。子引擎里的 `Provider` 树、`ChangeNotifier` 单例都是各自 isolate 内的实例——**在主窗口 `PomodoroProvider` 里改状态，子引擎内存不会自动变**。因此本仓库采用「主窗口是状态真源，子窗口取快照 + 发命令」的模式：

- **专注悬浮窗**：主窗口 `FocusFloatingWindowService` 通过 `focus_floating_control` 通道响应子窗口的 `getState` 拉取，并执行子窗口发来的 `toggleTimer` / `openFocus` / `closeFloating`；主窗口通过 `focus_floating_host` 通道向子窗口下发 `closeSelf`。悬浮窗自己用定时器周期性刷新状态快照并写入 `ValueNotifier`，避免整个 `MaterialApp` 每秒重建。
- **自绘托盘菜单**：`TrayMenuWindowService` 懒创建独立子引擎并复用（关闭只隐藏，退出前才 `closeSelf`），通过 `tray_menu_protocol.dart` 的通道传递菜单展示请求与选中结果，避免原生阻塞式菜单卡住 Dart UI 线程上的计时刷新。
- **精确找自己的原生窗口**：悬浮窗与托盘菜单可能同时存在且共享窗口类名，所以各平台 runner 为每个子引擎提供 `todotimesquare/window_native` 通道返回该引擎自己的窗口句柄（`child_window_resolver_io.dart`）。只有通道不可用时才走兜底查找。

### 专注悬浮窗的显示与回退链

1. `FocusFloatingWindowService` 在桌面三平台且原生窗口支持时优先创建原生置顶无边框子窗口（Windows 先隐藏创建，配好材质与圆角后再显示，避免白框闪现）。
2. 原生窗口创建失败，或子窗口在规定时间内没有与主窗口建立联系（健康检查）时，`showsInAppOverlay` 为真，改由应用内 `FocusFloatingOverlayHost` 显示悬浮卡片。
3. 关闭悬浮窗时通过 host 通道发送 `closeSelf` **销毁子窗口引擎与窗口**，而不是把窗口停在屏幕外——否则系统窗口管理器可能把屏外窗口移回可视区域形成残留窗口。再次开启会重新创建干净的子引擎。
4. 原生悬浮窗与悬浮卡片共用 `FocusFloatingCard`：紧凑尺寸下只展示倒计时、进度与核心图标操作；宽高同时达到源码中的展开阈值（`kFocusFloatingExpandedWidth` / `kFocusFloatingExpandedHeight`）后切换为含标题、任务与状态的扩展布局。具体像素值只看 `focus_floating_card.dart` 常量。

### Windows 透明亚克力与顺滑缩放的物理原因

- **统一由 runner C++ 配置子窗口外观与几何**：Windows 子窗口的原生外观、DWM 参数与位置尺寸由 [`child_window_chrome.cpp`](../../windows/runner/child_window_chrome.cpp) 挂在 `todotimesquare/window_native` 通道上、在窗口所属平台线程统一执行，Dart 侧通过 [`child_window_native.dart`](../../lib/windows/child_window_native.dart) 调用；不在 Dart UI 线程交叉调用 `nativeapi` 的 `setFrameless`/`setVisualEffect`/`setBounds` 与自写 `SetWindowLong`（两套非客户区状态会互相覆盖）。无边框外观保留 `WS_OVERLAPPEDWINDOW` 样式并在子类化 `WM_NCCALCSIZE` 返回 0，使客户区铺满整个窗口矩形，同时让 DWM 按 `DWMWA_WINDOW_CORNER_PREFERENCE`（`DWMWCP_ROUND`，8 逻辑像素）裁剪外轮廓并绘制原生阴影；卡片外层 `borderRadius` 使用原生返回的实际圆角半径，避免卡片圆角与窗口裁剪错位露出外圈底色。
- **为什么用 `accentFlags = 2` 的 `ACCENT_ENABLE_ACRYLICBLURBEHIND` 而不是系统 backdrop**：`SetWindowCompositionAttribute` 的亚克力直接模糊窗口下方的实时画面；使用前把 `DWMWA_SYSTEMBACKDROP_TYPE` 设为 `DWMSBT_NONE`（避免系统 backdrop 覆盖 accent 或退成固定灰色底），`gradientColor` 带实际不透明度（亮色半透明白、暗色半透明深色）且 `accentFlags = 2`（把 `gradientColor` 作为直接 alpha 叠加到模糊层上；`accentFlags = 0` 会走亮度混合材质层，白背景也会被压成灰底）。同时从 `GWL_STYLE` 去掉 `WS_SYSMENU`/最小化/最大化框并在子类化中拦截 `WM_NCPAINT`，防止 DWM/UxTheme 在右上角画出原生关闭按钮残影。原生亚克力不可用时按返回值回退到纯模糊或提高卡片不透明度保证文字可读。
- **为什么缩放走平台线程**：Windows 拖拽角标连续移动时，若每次指针事件都在 Dart UI 线程同步调 `window.setSize`（同步 `SetWindowPos` + 表面重建），窗口会抖动卡顿。现在 `focus_floating_window_app.dart` 先把请求按约 60Hz 节流合并去重，再通过 `todotimesquare/floating_window` 通道交给 runner 平台线程执行 `SetWindowPos`；非 Windows 平台仍走 `window.setSize`。
- **为什么需要 Dart 侧 Win32 消息泵**：`tray_manager` / `nativeapi` 在调用它的 Dart UI 线程上创建托盘消息宿主窗口，而这条线程平时不跑 Win32 消息循环。`windows_message_pump_io.dart` 的 `startWindowsUiThreadMessagePump()` 用轻量定时器做 `PeekMessageW` / `DispatchMessageW`，托盘点击消息才能送达。

### 托盘菜单的平台选择

`tray_menu_platform.dart` 决定菜单渲染方式：Windows、macOS、Linux X11 使用应用自绘统一菜单（`appWindow`）；Linux Wayland（普通顶层窗口不能被应用随意放到全局光标位置）与自绘窗口不可用场景回退原生菜单（`nativeFallback`，Wayland 下走桌面 SNI DBusMenu）。后台运行开关持久化在 `desktop_run_in_background`，开启时关闭主窗口拦截为隐藏到托盘，真正退出走托盘「退出」动作。

### 多引擎 ANGLE 与 Flutter SDK

Windows 多个 Flutter 引擎共用 ANGLE 内部状态，在未含 `flutter/flutter#197347` 修复的 SDK 上，计时器等双引擎同时重绘会触发原生崩溃（即使关闭 Impeller 改 Skia 也共用 ANGLE）。因此项目与 CI 统一使用包含该上游修复的 Flutter SDK，具体版本与命令以 [README 环境要求](../../README.md#环境要求) 和 CI `FLUTTER_VERSION` 为准。

## 服务端与部署形态为什么这样切

- **线上单二进制内嵌 Web**：`backend-rs` 用 `rust-embed` 把 Flutter Web 编译进静态 musl 二进制，Docker 最终阶段只用 `scratch` 加这一个二进制运行；服务器无需装 Flutter、Rust 或静态 Web 服务器，也不用从镜像仓库拉镜像（CI `docker save` 后 SSH `docker load`）。
- **双层反向代理分工**：公网 80/443 与 TLS 由已有 1Panel OpenResty 负责；容器栈前面的 Caddy 负责压缩与安全响应头并把请求转到 Docker 内网的后端 8080。对外只暴露本机回环端口 `127.0.0.1:3210`，减少直接暴露面。
- **Python 实现仍在 CI**：`backend/` 的 FastAPI 实现保留接口兼容性测试（pytest 在 PR CI 跑），而 Rust 的 `cargo test` 放在部署流水线构建镜像前执行。修改同步或认证协议时两端与客户端的同步责任见根目录 `AGENTS.md`；配置、路由与协议字段正文见[服务端参考](../reference/server.md)。

## 当前玻璃视觉与提案中的方案

当前界面的玻璃质感来自 `lib/widgets/glass/` 下的 `GlassContainer` / `GlassButton` 等组件（Flutter `BackdropFilter` + 半透明样式），桌面悬浮窗背景模糊来自系统亚克力/窗口材质。仓库代码中没有自定义 `FragmentProgram` 多 Pass 渲染器，也没有独立的 `RuleEngine` 完成规则系统。

两份尚处于提案状态的设计记录保存在 ADR 目录中（含各自状态与实施进度），供后续评估取舍：

- [AI 任务拆解、规则验证与专注悬浮球提案](../adr/ai-task-planning.md)
- [Liquid Glass 自定义渲染引擎提案](../adr/liquid-glass-renderer.md)

阅读源码时以本页和对应源码入口描述的现行结构为准；ADRs 里的模块名不代表已经存在的类。
