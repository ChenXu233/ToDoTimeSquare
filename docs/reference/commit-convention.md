# Commit 提交规范

> **状态**：已实施
> **日期**：2026-12-22
> **读者**：向本仓库提交代码或撰写 PR 提交信息的开发者与 agent
> **上游材料**：[README](../../README.md)、[版本发布流程](../how-to/release.md)、[.gitmessage.txt](../../.gitmessage.txt)
> **测量时间与范围**：无实测数字；主题长度上限为规范阈值

## 提交头部格式

普通提交使用字面 emoji（直接写 `✨`，不写 `:sparkles:` 这类短代码文本），与 `.gitmessage.txt` 一致：

```text
<emoji> <type>(<scope>): <主题>

<可选正文：为什么改、怎么改>

<可选页脚：BREAKING CHANGE: ... 或 关闭 #123>
```

| 部分 | 规则与判据 |
| --- | --- |
| `emoji` | 使用字面 emoji，与下表 `type` 一一对应，后接一个空格 |
| `type` | 必须属于下方 10 个类型之一，全小写 |
| `scope` | 可选；小写英文模块/领域名（允许字母、数字、`-`），如 `db`、`floating`、`server` |
| `主题` | 推荐中文，说明「做了什么」，不超过 50 个字符，末尾不加句号 |
| 正文 / 页脚 | 可选，与主题间空一行；正文写原因与关键取舍，不罗列文件名清单；破坏性变更以 `BREAKING CHANGE:` 开头 |

## 类型表（唯一出处）

| emoji | type | 适用场景 |
| --- | --- | --- |
| ✨ | `feat` | 用户可感知的新功能 |
| 🐛 | `fix` | 缺陷修复 |
| 📝 | `docs` | 只改文档、注释说明或提交规范 |
| 💄 | `style` | 代码格式、排版或纯视觉样式调整（不改变业务逻辑） |
| ♻️ | `refactor` | 重构，既不新增功能也不修 bug |
| ⚡ | `perf` | 性能优化 |
| ✅ | `test` | 新增或修改测试 |
| 🏗️ | `build` | 构建系统、打包配置或构建依赖变更 |
| 🔧 | `chore` | 工具链、配置、依赖锁文件等杂项维护 |
| 🚀 | `ci` | GitHub Actions 工作流与 CI 配置 |

发版提交不使用上表 type，而使用专用头部 `🔖 V<版本>: <主题>`（完整规则见[版本发布流程](../how-to/release.md)）。

## 作用域怎么选

scope 用于快速定位受影响区域，不设封闭白名单。优先使用与代码领域一致的短词：

- 客户端领域：`core`、`db`、`ui`、`todo`、`pomodoro`、`statistics`、`habit`、`planning`、`floating`、`ai`、`auth`、`sync`、`server`
- 基础设施与横向能力：`i18n`、`router`、`deps`、`build`、`ci`、`server`、`docker`

判据：scope 用 `[a-z0-9-]+` 能表达清楚的模块名；跨多个模块说不清主语时直接省略 scope，不要硬编一个含糊词。

## 原子提交与版本号

- 一个提交只做一件事：功能、重构、格式化、纯依赖升级尽量分开，方便审查与 `git revert`。
- **普通提交不要求修改 `pubspec.yaml` 的 `version`**。只有准备发版时才在发版提交中 bump 版本；标签与版本号的约束只看[发布流程](../how-to/release.md)。
- 仓库不使用 `semantic-release` 或 npm 自动发版脚本，不要在工作流之外引入这类版本生成命令。

## 示例

```text
✨ feat(planning): 支持 AI 拆解结果预览后写入依赖
🐛 fix(floating): 修复原生窗口未就绪时的回退闪烁
📝 docs: 精简 README 快速开始并补全文档导航
♻️ refactor(db): 统一幂等索引创建辅助函数
🚀 ci: 同步各工作流的 Flutter SDK 版本配置
🔖 V0.12.0: 优化专注悬浮窗交互与多设备同步稳定性
```

带正文与 issue 关联的例子：

```text
🐛 fix(sync): 合并服务端记录后刷新统计缓存

同步直接写入本地 Drift 表，绕过 Provider 内存状态，导致统计页仍显示旧值。
在同步成功后统一触发相关 Provider reload。

关闭 #123
```

## 使用本地 Commit Template

仓库根目录的 [`.gitmessage.txt`](../../.gitmessage.txt) 保存了与本规范一致的注释模板。如需让 `git commit` 自动加载它，在仓库根目录执行一次：

```powershell
git config commit.template .gitmessage.txt
```

模板只含 `#` 注释，Git 提交时会自动剔除。修改类型表时，同步修改本文件与 `.gitmessage.txt` 两处，保持一一对应。

## 参考

- [Conventional Commits](https://www.conventionalcommits.org/)
- [gitmoji](https://gitmoji.carloscuesta.me/)
