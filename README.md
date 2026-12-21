<div align="center">

# Todo Time Square ⏰✅

[![Flutter](https://img.shields.io/badge/Flutter-3.52%20beta-02569B?logo=flutter)](https://flutter.dev)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

**自由选择 · 专注执行**

</div>

Todo Time Square 是一款面向追求灵活节奏用户的生产力应用：把无强制顺序的开放任务池、可定制的番茄钟、习惯追踪、标签与专注统计结合起来，并支持账号认证与多设备增量同步。

## 功能一览

- **任务管理**：主任务/子任务、拖拽排序（持久化保存）、重要程度、预计时长、计划开始时间、标签；DAG 前置依赖（成环校验、阻塞/可开始状态）；
- **任务规划**：DAG 依赖图与按天甘特图视图，统一查看任务依赖与时间块排期；
- **桌面后台运行与系统提示**：Windows/macOS/Linux 支持系统托盘；关闭窗口可隐藏到托盘继续计时；托盘右键弹出动态菜单（当前倒计时/状态、任务、打开主窗口、打开/关闭悬浮窗、继续/暂停、退出应用），左键可唤回主窗口；结束提示可选系统通知或全屏强制停止提示；
- **专注悬浮窗**：番茄钟页或设置页一键开启；桌面端默认是 132×132 的始终置顶、实时毛玻璃透明方形迷你窗——只显示倒计时、进度条与两个等大的图标按钮（打开主窗口、开始/继续/暂停）及关闭按钮，不显示标题、logo、状态文字与拖拽圆点；拖动空白处移动，拖动右下角可缩放，放大后自适应展示标题、任务与状态；其他平台/原生窗口不可用时显示同样紧凑的应用内可拖动悬浮卡片；
- **番茄钟**：专注/休息阶段、自定义时长与提醒方式、结束时统计入账，可配合背景音乐；
- **习惯追踪**：每日/每周习惯、连续打卡天数、今日打卡进度；
- **统计报表**：统一玻璃拟态的响应式统计页——今日专注 Hero 概览、7/30 天趋势切换（缺失日期补零、本地化星期、悬浮详情、合计/日均/最佳日）、任务完成率环与重要性分布、Top 5 可展开专注排行、紧凑习惯打卡区；
- **云同步**：FastAPI 后端 + JWT 认证，本地变更增量上传、服务端变更事务合并与冲突解决；
- **AI 任务拆解与排期 Agent**：支持 Claude 与 OpenAI 兼容服务（自定义 API Key / Base URL / 模型），AI 将任务拆解为子任务并给出依赖与时长，自动拆成时间块、避开已有排期并写入计划开始时间；
- **数据与界面**：JSON/CSV 导入导出、中英文国际化、浅色/深色主题与 Liquid Glass 风格组件；
- **多平台**：Windows、Linux、macOS、Android、iOS、Web。

## 技术栈

| 层 | 技术 |
| --- | --- |
| 客户端 | Flutter 3.52.0-0.2.pre (beta) / Dart 3.15、Provider、go_router |
| 桌面悬浮窗 | `desktop_multi_window` 子引擎 + `nativeapi`/`window_manager` 原生窗口控制 |
| 本地存储 | Drift + SQLite（schema v6，含任务依赖表、迁移与索引） |
| 敏感数据 | `flutter_secure_storage`（自动迁移旧的 SharedPreferences 令牌/API Key） |
| 后端 | FastAPI、SQLAlchemy Async、SQLite、python-jose、bcrypt、PDM |
| 质量保障 | `flutter analyze`、`flutter test`、`pytest`、GitHub Actions PR 门禁 |

## 快速开始

### 1. 客户端

要求 Flutter `3.52.0-0.2.pre`（beta，Dart 3.15）或包含 `flutter/flutter#197347` 多引擎 ANGLE 崩溃修复的更新版本；Flutter `3.50.3` 稳定版存在 Windows 双引擎同时重绘时随机闪退的问题，请勿用于构建桌面端。

```powershell
flutter pub get
flutter run -d windows   # 或 android / ios / macos / linux / chrome
```

> Linux 构建桌面后台托盘使用 `nativeapi`/`tray_manager`，需要额外安装 `libx11-dev libxi-dev`（以及 GTK 3 开发库）。

生成 Drift 数据库代码：

```powershell
dart run build_runner build --delete-conflicting-outputs
```

### 2. 后端

要求 Python 3.11 与 PDM。

```powershell
cd backend
Copy-Item .env.example .env
# 编辑 .env：JWT_SECRET_KEY 填入强随机值；CORS_ORIGINS 填允许访问的 Web 来源
pdm install --dev
pdm run dev              # http://localhost:8000
```

生产环境请设置 `ENVIRONMENT=production`：此时缺少 `JWT_SECRET_KEY`、使用占位符或长度不足 16 的密钥都会导致服务拒绝启动；CORS 不再允许通配符 `*`。

## 测试与 CI

```powershell
# Flutter
flutter analyze
flutter test --no-pub --coverage
dart run tool/check_coverage.dart 50   # 可维护源码覆盖率门槛（排除 .g.dart / i18n 生成文件）

# 仅在 UI 变化需要更新统计页截图基线时运行
flutter test --no-pub --update-goldens test/screens/statistics/statistics_golden_test.dart

# Backend
cd backend
pdm run pytest -q
```

- `.github/workflows/ci.yaml`：push（main/dev）与 PR 时执行 Flutter 静态检查 + 测试 + 覆盖率门槛（50%，排除生成文件）+ 覆盖率归档，以及后端 pytest（配置、CORS、认证接口与 `/sync` 上传/鉴权/权限）；Flutter SDK 与 pub 缓存由 `subosito/flutter-action` 的 `cache: true` 自动管理，后端额外用 `actions/cache` 缓存 PDM/pip 下载；
- 发布工作流中 Android 额外缓存 Gradle caches + wrapper（按 Gradle 配置与 lockfile 哈希）；
- `.github/workflows/release.yaml`：仅在推送 `v*` 标签或手动触发（`workflow_dispatch`）时运行；标签名必须与 `pubspec.yaml` 的 `version` 一致（例如 `version: 0.12.0` ↔ 标签 `v0.12.0`），手动触发时若标签不存在则自动在所选提交上创建，若已指向其他提交则拒绝发布并提示升级版本号；iOS、macOS、Android（有/无 Impeller）、Web、Linux、Windows 全部构建成功后才发布 GitHub Release；普通 main/dev push 不触发多平台 Release；
- `.github/workflows/deploy_pages.yaml`：推送 main 或手动触发时构建并部署 GitHub Pages；`.github/workflows/deploy-server.yml`：推送 `v*` 标签或手动触发时构建 Web + Rust 镜像并部署生产服务；
- 客户端已迁移到 `package:material_ui/material_ui.dart` / `package:cupertino_ui/cupertino_ui.dart`，`flutter analyze` 当前为 0 issue，CI 直接以严格模式作为门禁。

## 项目结构

```text
lib/
  main.dart                 应用入口与 Provider 组装
  routes/                   路由配置
  models/                   Drift 表定义/数据库/实体/仓库/统计 DTO
  providers/                页面状态与领域逻辑（Todo/Habit/Statistics/Pomodoro/Sync 等）
  services/                 同步、认证、AI、导出、通知、安全存储等
  screens/                  页面与组件
  widgets/                  通用玻璃拟态、错误态、同步冲突等组件
  windows/                  桌面专注悬浮窗子应用与悬浮窗协议辅助
  i18n/                     生成的多语言资源
backend/
  app/                      FastAPI 路由、模型、配置、同步与认证服务
  tests/                    后端配置/安全/认证/同步接口测试
docs/                       AI 任务系统与 Liquid Glass 设计文档
test/                       Flutter 单元/仓储/Provider/服务/Widget/Golden 测试
tool/                       CI 辅助脚本（覆盖率门槛检查）
```

## 数据与同步约定

- 任务手动排序保存在 `todos.sort_order`；同一父任务下未完成任务按 `sort_order` 升序、`created_at` 降序；
- 任务 DAG 依赖保存在 `task_dependencies(todo_id, depends_on_todo_id)`；Provider 在写入前统一校验自依赖、缺失任务与循环依赖；AI 排期会避开未完成任务的已有时间块，并将超长任务拆为有顺序依赖的时间块；
- 桌面后台运行由 `tray_manager` 与 `nativeapi` 窗口事件实现；关闭窗口请求在后台模式下被取消并隐藏到托盘，托盘右键菜单按最新状态重建并以 `Placement.topEnd` 弹出，菜单里的“退出应用”才会真正关闭进程；由于 tray_manager 0.9（nativeapi）的托盘宿主窗口建在 Dart UI 线程上，而该线程没有 Win32 消息循环，桌面端由 `windows_message_pump.dart` 定时 `PeekMessageW`/`DispatchMessageW` 抽送该线程的消息，否则托盘左右键事件不会到达；
专注悬浮窗开启状态保存在 `focus_floating_window_enabled`；桌面子引擎通过 `mixin.one/desktop_multi_window` 创建独立窗口，通过 `WindowMethodChannel` 的 `focus_floating_control` 通道读取主窗口状态并发送开始/暂停、打开番茄钟、关闭悬浮窗命令；子引擎 8 秒内未报到时主窗口自动回退到应用内悬浮卡片；Windows 原生窗口以 `hiddenAtLaunch` 创建并由子引擎按窗口类名查找 HWND，默认尺寸 132×132，使用 `SetWindowCompositionAttribute` 的 `ACCENT_ENABLE_ACRYLICBLURBEHIND`（`accentFlags=0`，不叠高不透明度深色层）实时采样窗口下方内容并在显示后再次应用；圆角使用 Win32 无边框样式 + DWM 原生圆角偏好（`SetWindowRgn` 裁不到 DWM 亚克力层），卡片复用 `GlassContainer` 的 `0.10` 透明度/默认模糊 20/默认白边；关闭悬浮窗时主窗口经 `focus_floating_host` 通道发送 `closeSelf` 让子窗口真正销毁（不是停在屏外），再次开启时重新创建子窗口；右下角角标通过 `window.setSize` 拖拽缩放（最小 132×132，最大 560×560），达到 220×168 后切换为展示标题、logo、任务、状态的扩展布局；macOS 使用 HUD 材质，Linux 使用透明背景；
- **Windows 多引擎 ANGLE 崩溃修复（Flutter 3.52 beta）**：`flutter/flutter#197347` 中多个 Flutter 引擎共用 ANGLE `StateManager11`，在计时器等双引擎同时重绘时会随机 `0xC0000005` 崩溃；Flutter 3.50.3 即使关闭 Impeller 改用 Skia 仍共用 ANGLE，无法根治。项目与 CI 升级到包含上游 ANGLE/多线程修复的 `3.52.0-0.2.pre` beta，移除 `third_party/desktop_multi_window` 副本与关闭 Impeller 的临时开关，恢复 pub 版 `desktop_multi_window ^0.3.1` 和默认 Impeller。等包含该修复的稳定版发布后可直接改用稳定版；
- 同步合并服务端记录时保留服务端 `updated_at`，整批合并处于同一事务中；同步完成后会刷新 Todo/Habit/Tag/Statistics Provider 的内存缓存；
- 账号 token 与 Claude API Key 存储在系统安全存储中；旧版本 SharedPreferences 中的明文值会在首次读取时迁移并清理。

## 统计页约定

- `StatisticsRepository.getDailyStats(days)` 总是返回从今天向前连续的 `days` 个自然日（无记录补零），趋势图按真实日期绑定；
- 概览、任务完成率与专注排行均在 SQL 层聚合：排行按 `task_id` 分组统计全部历史记录，不再只取最近 100 条；
- 趋势范围由 `StatisticsProvider.range`（7/30 天）控制，切换只重载趋势相关查询；
- 统计页 Widget 测试覆盖 390/800/1280 三种宽度、范围切换、排行展开、空状态、打卡交互与中文本地化，并包含三张 screenshot golden 基线。

## 许可证

MIT，详见 `LICENSE`。
