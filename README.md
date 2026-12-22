# Todo Time Square

[![CI](https://github.com/ChenXu233/ToDoTimeSquare/actions/workflows/ci.yaml/badge.svg)](https://github.com/ChenXu233/ToDoTimeSquare/actions/workflows/ci.yaml)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)](https://flutter.dev)

**自由选择 · 专注执行**

Todo Time Square 是一款把开放任务池、番茄钟、任务依赖规划、习惯追踪与专注统计结合起来的跨平台应用。任务默认保存在本地数据库，不强制预先排完一整天；需要多设备同步时可登录账号做增量同步。

## 在线体验与下载

- **在线完整版（Web + 后端同源服务）**：<https://todotime.chenxu233.cn>
- **GitHub Pages 静态预览**：<https://chenxu233.github.io/ToDoTimeSquare/>（纯静态 Web 客户端，构建时不注入后端地址，默认请求 `http://localhost:8000`，适合界面预览；需要完整云同步请用上方在线完整版或本地同源服务）
- **桌面与移动端安装包**：[GitHub Releases](https://github.com/ChenXu233/ToDoTimeSquare/releases)

## 功能概览

- **任务管理**：开放任务池、父子子任务、拖拽排序、重要程度、预计时长、计划开始时间、标签；DAG 前置依赖与自依赖/成环校验。
- **任务规划与 AI 拆解**：依赖图与按天甘特图；支持 Claude 与 OpenAI 兼容服务（自定义 API Key / Base URL / 模型），将大任务拆解为带依赖与时间块的子任务草稿，预览确认后写入计划。
- **番茄钟与提醒**：专注/休息计时、自定义时长与提醒方式，支持背景音乐、系统通知或全屏强制停止提示；结束自动记入专注记录。
- **桌面后台与托盘**：桌面端系统托盘、关闭窗口隐藏后台继续计时；托盘右键优先使用应用自绘统一菜单（Linux Wayland 等场景回退系统原生菜单）。
- **专注悬浮窗**：桌面优先打开置顶无边框迷你窗（支持亚克力毛玻璃与拖拽缩放），其他平台或原生窗口不可用时回退为应用内悬浮卡片。
- **习惯与统计**：每日/每周习惯、打卡与连续天数；今日概览、趋势、任务完成率与重要性分布、专注排行。
- **数据与个性化**：账号认证、增量云同步与冲突处理；JSON/CSV 数据导出（不提供文件导入）；中英文界面、浅色/深色主题、玻璃拟态组件；支持 Windows、macOS、Linux、Android、iOS、Web。

## 技术栈

| 层 | 选型与说明 | 版本与依赖出处 |
| --- | --- | --- |
| 客户端 | Flutter / Dart、`provider`、`go_router`、`material_ui` / `cupertino_ui` | [`pubspec.yaml`](pubspec.yaml)；CI 固定的 Flutter SDK 见 [`ci.yaml`](.github/workflows/ci.yaml) |
| 本地数据 | Drift + SQLite；令牌与 AI Key 存于 `flutter_secure_storage` | [`app_database.dart`](lib/models/database/app_database.dart)、[`secure_storage_service.dart`](lib/services/secure_storage_service.dart) |
| 桌面集成 | `desktop_multi_window`、`tray_manager`、`window_manager`、`nativeapi` 与平台通道 / Win32 FFI | [`pubspec.yaml`](pubspec.yaml)、[`lib/windows/`](lib/windows/) |
| 线上服务端 | Rust：`axum` + `rusqlite` + `rust-embed`（内嵌 Flutter Web 与 API 同进程服务） | [`backend-rs/Cargo.toml`](backend-rs/Cargo.toml)、[`backend-rs/`](backend-rs/) |
| Python 服务端 | FastAPI + SQLAlchemy Async + PDM（仓库内保留实现，PR CI 仍执行其测试） | [`backend/pyproject.toml`](backend/pyproject.toml)、[`backend/`](backend/) |

## 快速开始

### 环境要求

- **Flutter SDK**：桌面端多窗口共用 ANGLE，旧稳定版存在双引擎同时重绘崩溃问题（`flutter/flutter#197347`）。请使用包含该修复的 SDK；仓库与 CI 当前使用 `3.52.0-0.2.pre`（beta，Dart 3.15）。版本号与 CI 保持一致：`ci.yaml` / `release.yaml` / `deploy-server.yml` 中的 `FLUTTER_VERSION`。
- **Rust 工具链**（运行 `backend-rs` 需要）：stable 版 `cargo` / `rustc`。
- **Python 3.11 与 PDM**（仅在运行 Python 版 `backend` 时需要）。
- **Linux 桌面构建依赖**（Ubuntu/Debian 示例）：

```bash
sudo apt-get update
sudo apt-get install -y clang cmake ninja-build pkg-config \
  libgtk-3-dev libx11-dev libxi-dev libsecret-1-dev libjsoncpp-dev \
  libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev
```

其中 `libgtk-3-dev libx11-dev libxi-dev` 也是 CI 中 `nativeapi` / 托盘构建钩子的系统依赖。

### 1. 运行客户端

```powershell
flutter pub get
flutter run -d windows   # 也可换成 macos / linux / android / ios / chrome
```

- Drift 生成的 `.g.dart` 已提交在仓库中，普通运行无需先跑代码生成；修改 Drift 表或 `@DriftAccessor` 仓储后执行：

```powershell
dart run build_runner build --delete-conflicting-outputs
```

- 修改 `lib/i18n/*.arb` 后执行 `flutter gen-l10n`（配置见 [`l10n.yaml`](l10n.yaml)）。

### 2. 启动本地后端（二选一）

两者默认都监听 `http://localhost:8000`，接口契约保持一致；不要同时启动在同一端口上。

**方式 A：Rust 服务 `backend-rs`（与线上一致，推荐）**

```powershell
cd backend-rs
cargo run
```

- 开发环境未设置 `JWT_SECRET_KEY` 时使用内置开发密钥即可启动；`backend-rs` 只读取进程环境变量，不自动加载 `.env` 文件。配置项与接口见 [`docs/reference/server.md`](docs/reference/server.md)。
- 直接 `cargo run` 编译进二进制的 `backend-rs/web_dist` 默认只有占位页，因此此时主要用 API；把 Flutter Web 一并内嵌访问同源页面的步骤见 [`docs/reference/server.md`](docs/reference/server.md#本地内嵌-web-联调)。

**方式 B：Python 服务 `backend`（FastAPI）**

```powershell
cd backend
Copy-Item .env.example .env   # Linux/macOS: cp .env.example .env
pdm install -G dev
pdm run dev                   # uvicorn --reload，http://localhost:8000
```

Python 服务会读取 `backend/.env` 与环境变量；接口文档可在启动后打开 `/docs`（仅 FastAPI 提供 Swagger UI）。

### 3. 让客户端连接后端与云同步

- 默认服务端地址是 `http://localhost:8000`。编译/运行时可统一指定初始认证与同步地址：

```powershell
flutter run -d windows --dart-define=TODOTIME_API_BASE=http://localhost:8000
# Android 模拟器访问宿主机：
flutter run -d emulator-5554 --dart-define=TODOTIME_API_BASE=http://10.0.2.2:8000
```

- 登录后在「设置」中手动同步，或打开自动同步；同步请求会带上登录获得的 Bearer Token。`--dart-define=TODOTIME_API_BASE=...` 决定编译期默认地址；在设置页填入合法 `http(s)` 地址后，认证与同步请求都会立即使用新地址，重启后也会自动恢复已保存地址。跨端口 Web 联调需在后端 `CORS_ORIGINS` 中加入前端来源，详见 [`docs/reference/server.md`](docs/reference/server.md)。
- AI 拆解在「设置」中配置服务商与 API Key 后使用；Key 保存在系统安全存储中，不经过自建后端转发。

## 常用检查

```powershell
# Flutter 静态检查、测试与覆盖率门槛（排除生成文件）
flutter analyze
flutter test --no-pub --coverage
dart run tool/check_coverage.dart 50

# Rust 后端测试（PR CI 与部署工作流都会执行）
cargo test --locked --manifest-path backend-rs/Cargo.toml

# Python 后端测试（PR CI 执行）
cd backend
pdm install -G dev
pdm run pytest -q
```

仅在统计页 UI 变更需要更新截图基线时运行：

```powershell
flutter test --no-pub --update-goldens test/screens/statistics/statistics_golden_test.dart
```

## 仓库地图

| 目录 | 职责 |
| --- | --- |
| `lib/` | Flutter 客户端：入口装配、路由、页面、Provider、仓储、服务、玻璃组件与桌面子窗口入口 |
| `test/` | Flutter 单元、仓储、服务、Widget 与 Golden 测试 |
| `backend-rs/` | Rust 服务端（API + 内嵌 Web 静态资源）及 Docker 构建上下文 |
| `backend/` | Python FastAPI 服务端实现与 pytest 测试 |
| `deploy/server/` | 生产 Compose、Caddy、OpenResty 配置模板与环境变量示例 |
| `.github/workflows/` | PR CI、多平台 Release、生产服务部署与 GitHub Pages 部署 |
| `tool/` | 覆盖率门槛检查脚本 |
| `docs/` | 项目文档（导航见下节） |

## 文档导航

文档按读者需要放在不同目录，不在文件名上加优先级编号：

- **快速上手（tutorial）**：由上方「快速开始」承担，暂不单独建 `docs/tutorial/`；出现超越快速开始、面向新手的完整演练教程时再建。
- **完成任务（how-to）**：
  - [生产部署、首次初始化与回滚](docs/how-to/deployment.md)
  - [版本发布流程与发布说明](docs/how-to/release.md)
- **查阅事实（reference）**：
  - [服务端配置、接口与同步参考](docs/reference/server.md)
  - [Commit 提交规范](docs/reference/commit-convention.md)
- **理解设计（explanation）**：
  - [架构与模块边界](docs/explanation/architecture.md)
- **决策与实施进度**：
  - [ADR 索引与状态](docs/adr/README.md)
- **给 AI agent 的规则**：
  - [AGENTS.md](AGENTS.md)（文档同步责任、仓库约束与裁决流程；人类上手命令不在此重复）

## 许可证

MIT，详见 [LICENSE](LICENSE)。
