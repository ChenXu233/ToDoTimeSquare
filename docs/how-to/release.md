# 版本发布流程与发布说明

> **状态**：已实施
> **日期**：2026-12-22
> **读者**：准备发布客户端版本、修改发布流水线或撰写发版提交的维护者
> **上游材料**：[README](../../README.md)、[生产部署](deployment.md)、[Commit 提交规范](../reference/commit-convention.md)
> **测量时间与范围**：无实测统计；触发条件、产物名称与构建参数均以 `.github/workflows/release.yaml` 和 `deploy-server.yml` 为准

## 三条发布流水线的边界

| 流水线 | 配置文件 | 触发条件 | 产出 |
| --- | --- | --- | --- |
| 多平台客户端发布 | [`release.yaml`](../../.github/workflows/release.yaml) | 推送 `v*` 标签，或手动 `workflow_dispatch` | GitHub Release 及桌面/移动/Web 安装包 |
| 生产服务端部署 | [`deploy-server.yml`](../../.github/workflows/deploy-server.yml) | 推送 `v*` 标签，或手动 `workflow_dispatch` | 构建并上线 `todotime.chenxu233.cn` 的 Web + Rust 服务 |
| GitHub Pages | [`deploy_pages.yaml`](../../.github/workflows/deploy_pages.yaml) | 推送 `main`，或手动 `workflow_dispatch` | 纯静态 Web 客户端（默认请求 `todotime.chenxu233.cn`，站点本身不含后端） |

前两条工作流互不依赖：推送一个 `v*` 标签会**同时**启动客户端多平台构建和生产服务端部署。生产服务部署细节见[生产部署文档](deployment.md)。

## 版本号与标签硬规则

唯一版本来源是 [`pubspec.yaml`](../../pubspec.yaml) 顶层的 `version:` 字段。`release.yaml` 的 `prepare-release` 作业按以下规则处理（发布时请用 `X.Y.Z` 三段版本号，不带 `+构建号`）：

- 期望标签固定为 `v<version>`（小写 `v` 前缀），例如 `pubspec.yaml` 写 `version: 0.12.0`，标签必须是 `v0.12.0`。
- **推送标签触发**：标签名与 `pubspec.yaml` 推导出的期望标签不一致时，`prepare-release` 直接失败退出，不会构建或发布。
- **手动触发（`workflow_dispatch`）**：在选定提交上读取 `pubspec.yaml`：
  - 标签不存在：在当前提交创建并推送该标签，继续执行本次发布；
  - 标签已存在且指向当前提交：复用该标签；
  - 标签已存在但指向其他提交：拒绝发布并提示先提升版本号。
- **普通开发提交不需要每次 bump 版本**。只在准备发布时修改 `pubspec.yaml` 的版本号并提交发版提交。
- **SDK 版本一致性**：Flutter SDK 版本在各工作流的 `env.FLUTTER_VERSION` 中定义（`ci.yaml`、`release.yaml`、`deploy-server.yml`、`deploy_pages.yaml`）。升级 Flutter SDK 时必须四处同步，避免发布包与 CI 测试使用不同引擎行为。

## 两种发布方式怎么选

| 方式 | 客户端 Release | 生产服务部署 | Release 正文来源 |
| --- | --- | --- | --- |
| 推送 `v*` 标签 | 自动运行 | 同时自动运行 | 标签指向提交的 commit message（`github.event.head_commit.message`） |
| 手动运行 `release.yaml` | 自动运行（自动建/复用标签） | **不自动运行**（`GITHUB_TOKEN` 新建标签不会触发其他 tag-push 工作流） | 手动事件没有 `head_commit.message`，正文为默认的 `Release <标签>` |

因此：

- 想一次发客户端并上线同源服务端：用「推送标签」方式，并把发布说明写进发版提交正文。
- 只想发客户端、暂不更新线上服务：用手动运行 `release.yaml` 的方式；发布完成后到 GitHub Release 页面补写正文，如需上线服务再单独运行 `Deploy Server (Web + Rust)`。

## 推送标签发布步骤

### 1. 准备干净且 CI 通过的基线

确认本地分支与远端一致，且目标提交的 PR CI（`ci.yaml`）已通过。PR CI 包含 Flutter analyze/test/覆盖率、Python pytest 与 Rust `cargo test --locked` 三个作业；本地推送前仍建议按 README 先跑对应检查。

```powershell
git status
git pull --ff-only origin main
git tag --sort=-creatordate | Select-Object -First 5
```

### 2. 提升版本并撰写发版说明

修改 `pubspec.yaml` 中的 `version`。用 Git 汇总上一个标签以来的提交，提炼成面向使用者的分类摘要：

```bash
git log --oneline <上一个版本标签>..HEAD
```

发版提交建议使用以下头部与正文结构（正文会直接成为 GitHub Release 页面正文，不需要堆砌全量 hash 表或文件清单）：

```text
🔖 V0.12.0: <一句话发版主题>

## ✨ 新功能
- <用户可感知的新能力>

## 🐛 问题修复
- <修复的问题与影响场景>

## 🔧 其他改进
- <性能、体验、依赖或架构改进>
```

PowerShell 下可用 here-string 保留换行：

```powershell
git add pubspec.yaml
$msg = @"
🔖 V<版本>: <一句话发版主题>

## ✨ 新功能
- <功能点>

## 🐛 问题修复
- <修复点>
"@
git commit -m $msg
```

### 3. 提交、推送提交与标签

先把版本提交推上分支，再推同名版本标签：

```powershell
git push origin main
git tag v<版本>
git push origin v<版本>
```

标签推送后，在 GitHub Actions 页面观察 `Flutter Multi-Platform Release` 与 `Deploy Server (Web + Rust)` 两条工作流。

## 发布产物与门禁

`release` 作业 `needs` 全部构建作业：任一平台构建失败，GitHub Release 都不会发布。全部通过后由 `softprops/action-gh-release` 创建标题为 `🔖v<版本>` 的 Release，并上传匹配到的产物文件。

| 构建作业 | 构建方式与上传产物 |
| --- | --- |
| Build iOS | `flutter build ios --release --no-codesign`（未签名包），压缩 `ios-release.zip` |
| Build macOS | `flutter build macos --release`，压缩 `macos-release.zip` |
| Build Android (With Impeller) | `flutter build apk --release --flavor with_impeller`，上传 `app-with_impeller-release.apk` |
| Build Android (Without Impeller) | `flutter build apk --release --flavor without_impeller`，上传 `app-without_impeller-release.apk` |
| Build Web | `flutter build web --release`（不传 `TODOTIME_API_BASE`），压缩 `web-release.zip` |
| Build Linux | `flutter build linux --release`，打包 `linux-x64-release.zip`、`linux-x64-release.tar.gz`，并尝试生成 `ToDoTimeSquare.AppImage` |
| Build Windows | `flutter build windows --release` + Inno Setup，上传 `windows-release.zip` 与 `ToDoTimeSquareInstaller.exe` |

发布前需要知道的细节：

- **Android 签名 Secrets**：Android 两个作业需要仓库 Secrets `ANDROID_KEYSTORE_BASE64`、`ANDROID_STORE_PASSWORD`、`ANDROID_KEY_PASSWORD`、`ANDROID_KEY_ALIAS`。
- **Linux AppImage 是非阻断步骤**：打包脚本允许自身失败并以 0 退出，若 AppImage 未生成只会上传 zip / tar.gz 并给出 artifact 警告。
- **Windows 安装脚本以工作流内联内容为准**：`release.yaml` 在 runner 上重新生成 `installer.iss` 并覆盖仓库根目录的同名文件；调整安装器参数请改工作流，只改根目录 `installer.iss` 不会影响发布流水线。
- **手动触发后的产物与标签**：手动运行 `release.yaml` 时，若标签由工作流创建，产物仍正常上传并创建 GitHub Release，只是 Release 正文默认为 `Release v<版本>`，需要手动编辑补充。

## 版本查询与回滚

- 已发布版本列表、发布正文与安装包下载只在 [GitHub Releases](https://github.com/ChenXu233/ToDoTimeSquare/releases) 查看；仓库内不维护按版本累积的发行说明文档。
- 追溯某个版本的代码与变更使用 `git tag`、`git log <tag1>..<tag2>` 或 `git show <tag>`，不靠文档里的 commit 表格。
- 客户端版本回滚让用户到 GitHub Releases 下载旧版安装包；生产服务端回滚见[生产部署文档](deployment.md#日常手动部署与回滚)。
