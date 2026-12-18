# ToDoTimeSquare Release History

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
