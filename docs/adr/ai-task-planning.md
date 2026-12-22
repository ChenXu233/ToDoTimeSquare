# ADR：AI 任务拆解、规则验证与专注悬浮球

> **决策状态**：proposed
> **实施状态**：进行中
> **日期**：2026-04-13
> **读者**：计划修改 AI 拆解、任务依赖、完成验证、番茄钟联动或悬浮窗交互的维护者与 agent
> **上游材料**：[ADR 索引](README.md)、[架构与模块边界](../explanation/architecture.md)

本文件由原《AI 线性任务系统 + 游戏化番茄钟设计方案》压缩整理而来（整理核对：2026-12-22）。头部状态、「实施状态说明」与 ADR 索引是随进度更新的活字段；下方「提案决策」保留 2026-04-13 提案的技术判断，不把未落地的模块名误读为现有代码。

## 实施状态说明（2026-12-22 核对）

| 原提案子项 | 当前落地状态 | 代码依据与差异 |
| --- | --- | --- |
| AI 拆解子任务 + 依赖 + 时长 | 已落地（采用不同契约） | `lib/services/task_planning_agent.dart` 输出 `summary` 与带 `depends_on` 索引的 `subtasks`；确认后写普通 `todos` 子任务与 `task_dependencies`，不生成 `completion_rule`，也不写独立的 `TaskNodes` 表 |
| DAG 拓扑、依赖阻塞与可视化 | 已落地（采用派生阻塞） | `task_dependencies` 表、`TodoProvider` 写入前成环/自依赖/存在性校验、`isBlockedByDependencies` 派生阻塞判断；规划页有 DAG 图与甘特图。未持久化 `blocked / ready / in_progress` 状态整数列 |
| 专注悬浮窗 | 已落地（采用极简方窗而非文字球） | `FocusFloatingWindowService` + `focus_floating_window_app.dart`（原生置顶透明小窗，Windows 亚克力）与共用 `FocusFloatingCard`（紧凑/展开两档）；无独立 `FloatingBall` 路由或 AI 欢呼动画流 |
| 完成规则引擎（`RuleEngine` / `CompletionRule`） | 未开始 | 仓库无规则表、`fileExists` / `clipboardMatch` / `urlVisit` / `aiCheck` / `timerCount` 验证器或规则轮询循环 |
| 番茄钟拆 `PomodoroEngine` 并放入 Isolate | 未开始 | 计时逻辑仍在 `lib/providers/pomodoro_provider.dart`（`PomodoroProvider`），未引入 Isolate 计时消息层 |
| 流式展示拆解过程、拆解缓存表、LlamaEdge 本地模型 | 未开始 | `TaskPlanningAgent` 调用非流式 `_provider.complete()`，未建 `TaskDecompositionCache` 表，无本地模型推理集成 |

因此本 ADR 整体保持 `proposed`：它不是一个已整体批准的实现规范。拆解、DAG 与悬浮窗的现行设计以[架构说明](../explanation/architecture.md)和代码为准；下表未开始的子项只有经维护者批准（改为 `accepted` 或另写新 ADR）后才应进入开发。

## 背景：提案要解决的五个问题

| 用户问题 | 提案归因 | 原提案对应手段 |
| --- | --- | --- |
| 任务太大，无从下手 | 缺少可执行颗粒度的拆解 | AI 把目标拆成带顺序与依赖的子步骤 |
| 不知道算不算做完 | 完成标准模糊 | 子任务绑定明确 `completion_rule` |
| 依赖关系看不清 | 只有扁平列表或父子层级 | 前置依赖图、拓扑顺序与阻塞状态传播 |
| 容易忽略番茄钟 / 计时无反馈 | 执行阶段缺少轻量在场提示 | 屏幕常驻极简悬浮提示与快捷操作 |
| 长时间 hyperfocus 后缺乏正向反馈 | 缺少阶段成果确认与奖励感 | 验证通过触发解锁反馈与完成计数激励 |

## 提案决策（2026-04-13 原意保留）

### 1. 任务图与状态传播（概念模型）

- 节点状态设想：`blocked`（有前置未完成）→ `ready`（前置完成、可开始）→ `in_progress` → `completed`（验证通过）。
- 完成一个任务时减少下游节点入度，入度归零的任务解锁；依赖关系禁止成环，写入前拦截。
- 原提案设想独立的 `TaskGraphEngine` / `AIController` / `RuleEngine` / `PomodoroEngine` 服务层以及 `TaskNodes`、`TaskChains`、`CompletionRule` 等表；当前代码选择了直接复用 `todos` + `task_dependencies` 的轻量路线（见上方实施对照）。

### 2. 完成规则模型（未实施子项的设计草案）

| 规则类型 | 设想触发方式 | 示例 |
| --- | --- | --- |
| `manual` | 用户点击确认 | 「你觉得写好了就点我」 |
| `fileExists` | 监控目标文件创建/修改 | 「检测到 `summary.pdf` 生成」 |
| `clipboardMatch` | 监听剪贴板文本匹配 | 「复制了指定链接或关键字」 |
| `urlVisit` | 用户上报或浏览器上下文 | 「打开了指定 PR 页面」 |
| `aiCheck` | 调用模型评审用户提交内容 | 「检查实验数据是否充分」 |
| `timerCount` | 累计专注番茄数达标 | 「完成 4 个番茄钟」 |

原设想的串联方式是：规则验证器统一产出「验证通过」事件 → 更新任务图状态 → 解锁后续任务 → 悬浮窗展示反馈。AI 输出契约分两类：拆解阶段返回子任务数组（含标题、预计分钟、规则类型与说明）及整体思路 `chain_hint`；评审阶段返回 `passed`、`score`、`feedback`。

### 3. 极简文字优先的悬浮提示

- 原提案选择文字密度优先于图形装饰：核心文案形如 `{任务} · {状态} · {剩余时间}`，配少量快捷操作（继续/暂停/完成）。
- 窗口形态设想为置顶、无边框、可拖动、尺寸收敛的小窗；点击回到主窗口对应任务，右键提供设置/暂停/关闭入口。
- 状态文案允许少量情绪激励，但前提是能一眼读完，不做遮挡工作区的复杂动画。

### 4. 计时与规则联动设想

原提案希望计时逻辑脱离 Widget 生命周期独立运行（当时设想用 Isolate 防 UI 阻塞），番茄钟结束时按规则类型决定后续动作：`manual` 询问进度、`aiCheck` 发起评审、`timerCount` 自动计数，结果交给任务图与悬浮窗。

## 仍有参考价值的设计取舍

1. **「排序」与「判环」分开选算法**：原提案强调 Kahn 拓扑排序的价值在于给出稳定的广度优先顺序、适合多条分支链。核对代码后可以看到现行实现做了更精确的分工——排期放置用 Kahn（`TaskPlanningAgent.schedulePlan`，要顺序），纯成环拦截用三色 DFS（`TodoProvider._hasDependencyCycle` 与 `TaskPlanningAgent._hasIndexCycle`，只要布尔结果）。判环不需要拓扑序列，不要为了判环去构造调度。
2. **轮询还是事件驱动要按目标平台实证**：原提案倾向 1–5 秒级轮询，理由是当时假设 Flutter Desktop 跨平台文件 Watch 能力不足、任务完成检测容忍秒级延迟。这只是提案时的判断前提，**不是永久平台事实**。若未来推进 `RuleEngine`，必须先在目标平台实测系统 Watch / 剪贴板 / 生命周期事件能力、后台限制与耗电量，再选触发机制。
3. **拆解缓存要考虑上下文失效**：原提案提出用输入 MD5 缓存拆解以省调用成本。若重新启用，缓存键除任务文本外还必须包含模型 ID、prompt 模板版本与影响拆解的上下文（如最大时间块长度），否则换了模型或要求仍返回旧方案。

## 风险与未决问题（批准前必须回答）

- **误判完成比不判更糟**：文件生成、剪贴板命中甚至 AI 打分都不能证明任务真的达标。若引入规则引擎，自动验证失败不得锁死用户手动完成；自动解锁与状态回写要可撤销。
- **权限与隐私成本**：剪贴板持续监听、文件路径监控、浏览器历史/URL 访问在移动端与 Web 受限严重，在桌面也涉及敏感权限。提案里的六种规则不能默认全平台可用。
- **Isolate 计时收益未证实**：在计时准确性成为可复现问题（有测量证明 UI 帧阻塞导致计时不准）之前，拆 Isolate 会增加跨 isolate 状态同步与后台生命周期复杂度，收益未必大于成本。
- **本地模型结构化输出能力**：若考虑 LlamaEdge 等本地模型替代云端，需要先验证目标小模型能否稳定输出合法 JSON 与合理依赖，不预设离线等价可用。
