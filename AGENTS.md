# AGENTS.md

> 给编码 agent 的项目规则。人类入口、安装与测试命令统一见 [README.md](README.md)。
> 最后核对：2026-12-22，依据 `pubspec.yaml`、`backend-rs/Cargo.toml`、`backend/pyproject.toml`、`.github/workflows/`、`deploy/server/docker-compose.yml`、`lib/main.dart`。

## 元规则：本文件怎么演进

| # | 规则 | 判据 |
| --- | --- | --- |
| M1 | 新增规则必须经维护者同意 | 先说明不加会出什么错，获批准后再写入；agent 不得自行扩写禁令 |
| M2 | 只写「不看就会做错」的稳定规则 | 能从代码、配置或工具直接推出的不写；版本号、行数、当前进度、文件计数不写 |
| M3 | 规则必须可判 | 每条都有明确判据；脚本和门禁不是必需品，人读代码/文档能判即可，不为此新造检查器 |
| M4 | 同一规则只写一处，其余留指针 | 新增前先搜索本文件与目标文档；已存在的规则只链接、不改写一份近似副本 |
| M5 | 失效规则直接删除 | 不保留过时规则说明，历史交给 git |

能被结构强制的（类型、schema、测试失败、权限）才叫控制；靠自觉的只有文档。不要为了满足 M3 给仓库加 CI 门禁。

## 1. 心智模型（30 秒）

这个仓库 = **本地优先的 Flutter 客户端 + 两个接口兼容的服务端实现 + 桌面多引擎窗口 + CI/CD 流水线**。

| 部分 | 位置 | 稳定边界 |
| --- | --- | --- |
| 客户端 | `lib/` | UI 读本地 Drift/SQLite；Provider 管状态；服务类封装 AI、同步、桌面窗口与导出 |
| 线上服务端 | `backend-rs/` | Rust axum + rusqlite；同时内嵌 Flutter Web 静态资源；生产唯一部署目标 |
| Python 服务端 | `backend/` | FastAPI 实现，保留在仓库且由 PR CI 跑 pytest；不是当前线上部署产物 |
| 发布与部署 | `.github/workflows/`、`deploy/server/` | 工作流定义事实上的触发条件与流水线步骤；运维说明在 `docs/how-to/` |

## 2. 代码与文档不一致时：不设优先级

代码和文档都会错：代码可能有 bug 或半成品，文档可能过期。两者回答不同问题：

- **现在实际会怎样**（行为、返回值、路由是否存在、字段名）：读代码、配置与测试。
- **本来该怎样、为什么这样定**（意图、否决过的方案）：读 ADR 与规范文档。

发现不一致时按顺序处理：

1. 判定偏差方向：实现错了 / 文档错了 / 两者在谈不同层次的事（意图 vs 当前实现）。
2. 实现错：改代码（若本次任务范围允许）或向维护者报告并附最小复现依据，**不要改文档把 bug 洗成特性**。
3. 文档错：本次直接改文档为正确事实，不留纠错段落。
4. 不确定该改哪边或任务只授权改文档：**文档只写已核实的代码事实，偏差在回复中明确提请维护者裁决**，不静默改产品代码。

## 3. 本仓库特有的稳定约束（不看容易改坏）

1. **双后端的同步契约**：改动 `/auth`、`/users`、`/sync` 的字段或语义时，同时检查 `backend-rs/`、`backend/` 与客户端 `lib/services/auth_service.dart`、`lib/services/sync_service.dart`、`lib/models/dtos/`。判据：若只改其中一端，提交说明必须写明兼容性影响；文档不得把其中一个实现写成全部后端。
2. **同步墓碑与合并时间戳纪律**：需要跨端同步删除的依赖边必须由 `TaskDependencyRepository` 写入墓碑（`sync_metadata_table`），不能绕过仓储裸删行；`SyncService` 合并服务端记录时必须保留服务端 `updated_at`、按 `operation == 'delete'` 删行且不写本地墓碑，增量查询用 `>=` 覆盖秒精度同秒边界（判据：合并函数里 `updatedAt` 只取 `data['updated_at']` / `createdAt`，新增删除路径有墓碑上传测试）。
3. **`web_dist` 是编译期内嵌**：`backend-rs` 用 `rust-embed` 在编译时打包 `backend-rs/web_dist`。仓库只跟踪占位的 `web_dist/index.html`（其余构建产物被 `backend-rs/.gitignore` 忽略），不要把本机构建的 Web 产物提交进仓库。
4. **子引擎不共享内存**：专注悬浮窗和自绘托盘菜单由 `desktop_multi_window` 启动独立 Flutter 引擎。跨窗口状态与命令必须走 `lib/services/focus_floating_protocol.dart` 或 `tray_menu_protocol.dart` 的 `WindowMethodChannel`；子窗口获取自身原生句柄走 `todotimesquare/window_native`（`lib/windows/child_window_resolver_io.dart`），不得退回按窗口类名猜测（该类名查找仅是兜底）。
5. **Windows 托盘消息泵与悬浮窗缩放**：`startWindowsUiThreadMessagePump()`（`lib/main.dart` 调用）负责给建在 Dart UI 线程上的 `nativeapi` 托盘宿主窗口派发 Win32 消息，没有替代消息循环时不得删除。Windows 悬浮窗拖拽缩放走 `todotimesquare/floating_window` 平台线程通道并节流合并，不要在指针回调里逐次同步 `SetWindowPos`。
6. **UI 组件库来源**：`lib/` 下统一使用 `material_ui` / `cupertino_ui`，不直接导入 `package:flutter/material.dart` 或 `package:flutter/cupertino.dart`（可用 grep 判）。
7. **Drift 迁移幂等**：历史数据库可能存在列/表已建而 `user_version` 未跟进的情况。迁移新增列用 `_addColumnIfMissing` 或等价 `PRAGMA table_info` 检查，建表/索引用 `IF NOT EXISTS`（参考 `_createIndexIfNotExists`）；同步更新已跟踪的 `.g.dart` 与迁移测试。
8. **两种依赖关系不可混用**：父子层级是 `todos.parent_id`，前置依赖是 `task_dependencies(todo_id, depends_on_todo_id)`。写前置依赖必须走 `TodoProvider.addDependency` / `setDependenciesFor` 的校验路径，不能绕过成环与存在性检查直插仓储。
9. **桌面多引擎 SDK 约束**：Windows 多引擎构建使用 README 与 CI `FLUTTER_VERSION` 指定、含 `flutter/flutter#197347` 修复的 SDK。调整 Flutter 版本、Impeller 开关或 `desktop_multi_window` 来源时，必须在 Windows 多窗口同时计时/重绘场景验证不崩溃。

## 4. 事实唯一归属与同步责任

同一个事实只允许一个正文出处；其他文档需要提及时写一句结论加链接。

| 改动或事实 | 唯一正文归属 | 改动时的同步动作 |
| --- | --- | --- |
| 快速开始、环境版本要求、测试命令、仓库地图、文档导航 | `README.md` | 命令或环境要求变化只改这里；AGENTS.md 不复制命令块 |
| 服务端环境变量、HTTP 路由、CORS/密钥规则、本地内嵌 Web 联调、同步协议说明 | `docs/reference/server.md` | 改路由/配置/同步协议时同步核对代码表；依赖版本只写包名不写死版本号 |
| 生产拓扑、服务器目录、初始化、回滚 | `docs/how-to/deployment.md` | 改 `deploy/server/` 或 `deploy-server.yml` 行为时同步更新；`deploy/server/README.md` 只保留指路链接 |
| 发布触发、标签规则、产物清单、发布说明来源 | `docs/how-to/release.md` | 改 `release.yaml` 时同步；不在 README 或 commit 规范里复制发布步骤 |
| Commit 格式、类型、scope 约定 | `docs/reference/commit-convention.md` | 同步更新根目录 `.gitmessage.txt` 模板注释，二者不得矛盾 |
| 客户端分层、模块职责与边界解释 | `docs/explanation/architecture.md` | 改变跨模块边界或通道协议时更新；函数签名与逐行实现细节直接指向源码 |
| 架构决策与提案实施进度 | 对应 ADR 与 `docs/adr/README.md` 状态表 | 修改实施状态或推进提案时同步状态字段；新决策写新 ADR |
| 依赖版本、SDK 版本、内存/请求体上限等常量 | `pubspec.lock` / `pubspec.yaml` / `Cargo.lock` / `Cargo.toml` / 工作流与 Compose 文件 | 文档只写阈值含义并指向配置文件，不抄快照数字 |

## 5. 文档写作规则

1. 每份文档一个 H1，标题不跳级、不超过 `####`；代码围栏必须标语言；相对链接必须可解析，禁止盘符绝对路径；超过 300 行必须有目录。
2. `docs/` 下非 ADR 的文档开头放 Markdown 引用块元信息（状态、日期、读者、上游材料、测量时间与范围），不用 YAML front matter；ADR 状态使用「决策状态 + 实施状态」两轴，并同步 `docs/adr/README.md`。
3. 只写当前有效的事实、规范与决策理由。变更历史、纠错记录、旧版对比、未核实的占位清单、目录树、文件清单与实测数字不写进正文；历史看 git，发行记录看 GitHub Releases，实时行为看代码。
4. 写不下的确需长期引用的数据才建测量记录（放 `reference/`，写清数值、测量时间、范围）；默认现算用完即弃。
5. 新增内容默认折进现有文档的某一节，不新建平铺编号文件；只有形成独立象限职责且非空时才建新文件/目录，不建空目录。
6. 删除文档前先确认独有内容已折入他处，并用搜索确认仓库内无残留入链；过时文档直接删，不建 `archive/`。
7. 模块说明（替读者省翻目录成本的职责与边界说明）允许保留，代价是改相关模块时按第 4 节矩阵同步更新它。
8. 提交消息规范只约束 commit 文本；不要把历史 commit 罗列、全量 hash 表格当成发布模板必填项（发布正文来源见 `docs/how-to/release.md`）。

## 6. 测试准入判据

新增测试前必须能回答四问，答不上来就是覆盖率装饰：

| # | 问题 | 反例 |
| --- | --- | --- |
| 1 | 防哪一种用户可见的破损？ | 「某函数被调用了」——调用了不代表数据落库或窗口显示正确 |
| 2 | 最小现场是什么？ | 要拉起整棵桌面多引擎树才能测的分支，通常先拆纯逻辑 |
| 3 | 更便宜的检查为什么抓不到？ | 类型系统或编译期常量就能挡的错误，不写运行时测试 |
| 4 | 每次跑的成本值不值？ | 为极低频边缘场景在每次 CI 起多个重型进程 |

- 低频但不可逆的破损（凭据泄漏、并发丢数据、迁移毁库）值得一条便宜的守卫；判断看成本与收益，不看概率大小。
- 「代码里调用了某函数」「文件里没出现某字符串」这类断言拦不住绕过，不算守卫；测试要断言可观测的行为与输出。
- 改完代码跑 README 列出的现有检查；没有真实检出、又能被随手绕过的文档检查脚本不要新增，更不要接进 CI。
