<div align="center">

# Todo Time Square ⏰✅

[![Flutter](https://img.shields.io/badge/Flutter-3.50+-02569B?logo=flutter)](https://flutter.dev)
[![License](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)

**自由选择 · 专注执行**

</div>

Todo Time Square 是一款面向追求灵活节奏用户的生产力应用：把无强制顺序的开放任务池、可定制的番茄钟、习惯追踪、标签与专注统计结合起来，并支持账号认证与多设备增量同步。

## 功能一览

- **任务管理**：主任务/子任务、拖拽排序（持久化保存）、重要程度、预计时长、计划开始时间、标签；
- **番茄钟**：专注/休息阶段、自定义时长与提醒方式、结束时统计入账，可配合背景音乐；
- **习惯追踪**：每日/每周习惯、连续打卡天数、今日打卡进度；
- **统计报表**：专注概览、近 N 天趋势、任务完成率与排行；
- **云同步**：FastAPI 后端 + JWT 认证，本地变更增量上传、服务端变更事务合并与冲突解决；
- **AI 任务拆解**：在新建任务时可调用 Claude 进行任务分析（需要自行配置 API Key）；
- **数据与界面**：JSON/CSV 导入导出、中英文国际化、浅色/深色主题与 Liquid Glass 风格组件；
- **多平台**：Windows、Linux、macOS、Android、iOS、Web。

## 技术栈

| 层 | 技术 |
| --- | --- |
| 客户端 | Flutter 3.50.3 / Dart 3.14、Provider、go_router |
| 本地存储 | Drift + SQLite（schema v5，含迁移与索引） |
| 敏感数据 | `flutter_secure_storage`（自动迁移旧的 SharedPreferences 令牌/API Key） |
| 后端 | FastAPI、SQLAlchemy Async、SQLite、python-jose、bcrypt、PDM |
| 质量保障 | `flutter analyze`、`flutter test`、`pytest`、GitHub Actions PR 门禁 |

## 快速开始

### 1. 客户端

要求 Flutter `3.50.3`（Dart 3.14）。

```powershell
flutter pub get
flutter run -d windows   # 或 android / ios / macos / linux / chrome
```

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
flutter analyze --no-fatal-infos
flutter test --no-pub --coverage

# Backend
cd backend
pdm run pytest -q
```

- `.github/workflows/ci.yaml`：push（main/dev）与 PR 时执行 Flutter 静态检查 + 测试 + 覆盖率归档，以及后端 pytest；
- `.github/workflows/release.yaml`、`deploy_pages.yaml`：使用 Flutter `3.50.3` 构建发布版本与 GitHub Pages；
- 当前 Flutter 3.50 对 `package:flutter/material.dart` 的弃用提示为 info 级别，因此 CI 使用 `--no-fatal-infos`（error/warning 仍会失败），后续将统一迁移到 `material_ui`。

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
  i18n/                     生成的多语言资源
backend/
  app/                      FastAPI 路由、模型、配置、同步与认证服务
  tests/                    后端配置/安全/认证接口测试
docs/                       AI 任务系统与 Liquid Glass 设计文档
test/                       Flutter 单元/仓储/Provider/服务测试
```

## 数据与同步约定

- 任务手动排序保存在 `todos.sort_order`；同一父任务下未完成任务按 `sort_order` 升序、`created_at` 降序；
- 同步合并服务端记录时保留服务端 `updated_at`，整批合并处于同一事务中；同步完成后会刷新 Todo/Habit/Tag/Statistics Provider 的内存缓存；
- 账号 token 与 Claude API Key 存储在系统安全存储中；旧版本 SharedPreferences 中的明文值会在首次读取时迁移并清理。

## 许可证

MIT，详见 `LICENSE`。
