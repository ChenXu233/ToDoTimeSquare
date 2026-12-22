# 生产部署、首次初始化与回滚

> **状态**：已实施
> **日期**：2026-12-22
> **读者**：部署或维护 `todotime.chenxu233.cn` 生产服务的维护者
> **上游材料**：[README](../../README.md)、[服务端配置与接口参考](../reference/server.md)
> **测量时间与范围**：无实测统计；内存上限、请求体上限、目录与超时均为 Compose / Nginx / Dockerfile / 工作流中的配置阈值

## 生产架构与服务器布局

生产环境运行的是 **Rust 后端 + 内嵌 Flutter Web**（不是 Python FastAPI）：

```text
浏览器 / App
  │ HTTPS 443
  ▼
1Panel OpenResty（TLS 终止；宿主机配置 /opt/1panel/www/conf.d/todotime.conf）
  │ http://127.0.0.1:3210
  ▼
todotime-caddy（Caddy 2 alpine，内存上限 32MB）
  │ http://backend:8080（Docker 内部网络）
  ▼
todotime-backend（Rust axum 静态 musl 二进制 + rust-embed 内嵌 Web，内存上限 20MB）
  ├── /auth /users /sync /health → JSON API
  └── 其余路径 → Flutter Web 静态资源与 SPA 回退
```

请求体大小限制分层生效：OpenResty `client_max_body_size` 为 20m，后端 Rust `DefaultBodyLimit` 为 16 MiB（见 [服务端参考](../reference/server.md#环境变量与运行约束)）。

服务器部署目录固定为 `/opt/todotime`：

| 路径（服务器宿主机） | 来源与维护方式 |
| --- | --- |
| `/opt/todotime/docker-compose.yml` | CI 从 `deploy/server/docker-compose.yml` 用 `scp` 覆盖下发 |
| `/opt/todotime/Caddyfile` | CI 从 `deploy/server/Caddyfile` 用 `scp` 覆盖下发 |
| `/opt/todotime/.env` | **只在初始化时手工创建**；CI 从不覆盖，供 Compose 变量插值读取 |
| `/opt/todotime/data/` | SQLite 数据目录（`todo_time_square.db`）；容器以 uid/gid `65532:65532` 运行，目录属主必须匹配 |

Compose 关键配置（[`docker-compose.yml`](../../deploy/server/docker-compose.yml)、[`Dockerfile`](../../backend-rs/Dockerfile)）：

- 后端与 Caddy 容器都设置 `no-new-privileges:true` 与 JSON 日志滚动上限（单文件 5MB、最多 3 个文件）。
- 后端 `mem_limit` / `memswap_limit` 为 20m，Caddy 为 32m；这是内存上限阈值，不是常驻占用承诺。
- 后端容器只 `expose` 8080，不直接对宿主机发布端口；宿主机只暴露 `127.0.0.1:3210:80` 给本机 OpenResty 反代。
- Compose 设置 `pull_policy: never`：**服务器既不构建也不拉取镜像**，镜像必须先通过 `docker load` 出现在服务器本地。

## CI/CD 部署流程

工作流：[`deploy-server.yml`](../../.github/workflows/deploy-server.yml)（GitHub Actions 中名为 `Deploy Server (Web + Rust)`）。

### 触发条件

- 推送匹配 `v*` 的 Git 标签，或在 GitHub Actions 页面手动运行（`workflow_dispatch`，可选分支/提交）。
- 推送 `main` **不会**部署生产服务（`main` 推送只触发静态 GitHub Pages 与 CI）。
- 注意级联限制：如果在 `release.yaml` 中手动触发发布并由它用 `GITHUB_TOKEN` 新建标签，GitHub 不会因此标签推送再触发本工作流；需要部署生产时单独手动运行本工作流（详见[发布流程](release.md)）。

### 工作流执行顺序

1. 构建 Flutter Web：`flutter build web --release --dart-define=TODOTIME_API_BASE=https://todotime.chenxu233.cn`。
2. 用 `build/web` 覆盖 `backend-rs/web_dist`（CI 临时构建目录，不提交回仓库），在 `backend-rs` 执行 `cargo test --locked`——测试失败即终止部署。
3. 用 Buildx 按 `backend-rs/Dockerfile` 构建多阶段镜像：Alpine 编译静态 musl release 二进制，`scratch` 阶段只放二进制；打 `:latest` 与 `:sha-<12位提交SHA>` 两个标签。
4. 用内置 `GITHUB_TOKEN`（工作流权限 `packages: write`）把两个标签推送到 GHCR `ghcr.io/chenxu233/todotime-backend` 归档。
5. 通过 `docker save` + `gzip` 经 SSH 管道直接 `docker load` 到服务器（不依赖服务器访问 GHCR）。
6. 用 `scp` 下发 `docker-compose.yml` 与 `Caddyfile`，确保 `data` 目录存在且属主为 `65532:65532`。
7. 在 `/opt/todotime` 以 `IMAGE_TAG=sha-<本次12位SHA>` 执行 `docker compose up -d --remove-orphans --force-recreate`，随后轮询本机 `http://127.0.0.1:3210/health`（最多等待约 2 分钟），再检查公网 `https://todotime.chenxu233.cn/health` 与容器内存状态。

### GitHub 仓库配置

| 类型 | 名称 | 用途 |
| --- | --- | --- |
| Actions Variable | `ALIYUN_SSH_HOST` | 服务器地址 |
| Actions Variable | `ALIYUN_SSH_USER` | SSH 登录用户（必须能直接执行 `docker` / `docker compose`，例如属于 `docker` 组，因为工作流不使用 `sudo`） |
| Actions Variable | `ALIYUN_SSH_PORT` | SSH 端口 |
| Actions Secret | `ALIYUN_SSH_PRIVATE_KEY` | 专用部署私钥（CI 写到 runner 的 `~/.ssh/aliyun_deploy`） |
| Actions Secret | `ALIYUN_SSH_KNOWN_HOSTS` | 预置主机指纹，用于 `StrictHostKeyChecking=yes` |

工作流声明了 `environment: production`；若仓库在 GitHub 上给 `production` 环境配置了保护规则或环境级密钥，需保证手动/标签触发账号能使用该环境。

## 首次初始化（新服务器）

以下步骤只在新服务器或全新部署目录执行一次；已有环境不要重复覆盖 `.env` 与 `data/`。

### 1. 准备目录、密钥与属主

在服务器上以有权限管理 Docker 与目录的用户执行：

```bash
mkdir -p /opt/todotime/data
chown -R 65532:65532 /opt/todotime/data
cat > /opt/todotime/.env <<'EOF'
JWT_SECRET_KEY=<用 openssl rand -hex 32 生成的值替换>
CORS_ORIGINS=https://todotime.chenxu233.cn,https://chenxu233.github.io
ACCESS_TOKEN_EXPIRE_MINUTES=15
REFRESH_TOKEN_EXPIRE_DAYS=7
EOF
chmod 600 /opt/todotime/.env
```

也可以把仓库的 [`deploy/server/.env.example`](../../deploy/server/.env.example) 复制为 `/opt/todotime/.env` 后编辑，把 `JWT_SECRET_KEY` 换成 `openssl rand -hex 32` 的真实输出。`CORS_ORIGINS` 需要同时包含 `https://todotime.chenxu233.cn` 与 GitHub Pages 来源 `https://chenxu233.github.io`（后者跨域调用 API 依赖它）。注意生产环境的 `CORS_ORIGINS` 若包含 `*`，后端会拒绝启动；升级已有服务器前请确认 `/opt/todotime/.env` 里的 `CORS_ORIGINS` 是显式域名。密钥与 CORS 校验规则见[服务端参考](../reference/server.md#环境变量与运行约束)。

确认部署用的 SSH 公钥已加入服务器用户的 `authorized_keys`，且 GitHub Secrets 中的私钥与之配对、`ALIYUN_SSH_KNOWN_HOSTS` 对应目标主机。私钥只需要存在于 GitHub Secrets 与管理员本机，不需要放在服务器 `/opt/todotime` 下。

### 2. 配置外层 OpenResty 与证书

- 将仓库的 [`openresty-todotime.conf`](../../deploy/server/openresty-todotime.conf) 安装到**宿主机** `/opt/1panel/www/conf.d/todotime.conf`。
- 注意配置内部的 `/www/...` 是 OpenResty 容器内路径，对应宿主机 `/opt/1panel/www/...`；证书文件位于容器内 `/www/sites/todotime/ssl/{fullchain,privkey}.pem`（宿主机 `/opt/1panel/www/sites/todotime/ssl/`）。
- 配置中保留 `/.well-known/acme-challenge/` webroot（`/www/sites/todotime/acme`），证书可用 acme.sh 以阿里云 DNS-01 签发并配置自动续期（复用 1Panel 的 DNS 凭据配置）。
- 安装或修改后测试并重载 OpenResty，确保宿主机 80/443 正常转发到 `127.0.0.1:3210`。

### 3. 首次启动交给 CI

由于 `pull_policy: never`，**不要**在服务器还没有镜像时手工执行 `docker compose up`（会直接报镜像不存在）。在 GitHub Actions 页面选择 `Deploy Server (Web + Rust)` → `Run workflow`，选择要部署的分支提交运行一次；工作流会把镜像 `docker load` 进服务器并自动完成 Compose 启动与健康检查。

## 日常手动部署与回滚

### 不推标签、手动部署某个提交

在 GitHub Actions 中手动运行 `Deploy Server (Web + Rust)`，选择目标分支/提交即可；镜像标签按本次 `GITHUB_SHA` 前 12 位生成，服务器上的 `IMAGE_TAG` 也会被设为该 `sha-...` 标签。

### 回滚到服务器已有的镜像版本

服务器本地会保留历次经 `docker load` 加载的 `:sha-<12位SHA>` 镜像。先在服务器确认目标镜像仍在：

```bash
docker images ghcr.io/chenxu233/todotime-backend --format '{{.Tag}} {{.ID}}'
cd /opt/todotime
export IMAGE_TAG=sha-<目标提交的12位SHA>
docker compose up -d --remove-orphans --force-recreate
curl -fsS http://127.0.0.1:3210/health
curl -fsS https://todotime.chenxu233.cn/health
```

- `.env` 不会被回滚命令改动，但之后任何一次新的 CI 部署都会把 `IMAGE_TAG` 切到新版本，因此回滚是「运行态回滚」，不是修改 Git 分支。
- **数据库不回滚**：SQLite 文件保留在 `/opt/todotime/data/`。回滚二进制前确认旧版本能读取现有 `users` / `sync_entities` / `sync_logs` 数据结构；操作前可先备份该目录。

## 排障与日常检查

以下命令在服务器执行（或 SSH 到服务器后执行）：

```bash
cd /opt/todotime
docker compose ps
curl -fsS http://127.0.0.1:3210/health    # 经本机 Caddy 网关
curl -fsS https://todotime.chenxu233.cn/health   # 经公网 OpenResty + TLS
docker logs --tail 100 todotime-backend
docker logs --tail 100 todotime-caddy
docker stats --no-stream todotime-backend todotime-caddy
```

按现象分层定位：

- **公网 502 / 504，本机 `127.0.0.1:3210` 也不通**：检查 `todotime-caddy` 与 `todotime-backend` 是否在运行、容器日志是否报 `JWT_SECRET_KEY` 或数据目录权限错误。
- **本机通、公网不通**：检查外层 1Panel OpenResty 站点配置、证书有效期与 HTTPS 证书路径映射。
- **镜像找不到 / pull 被拒绝**：正常设计就是不在服务器拉镜像；改用手动触发 GitHub Actions 工作流把镜像从 CI 推过去。
- **GitHub Pages 登录/同步报跨域（CORS）错误**：检查 `/opt/todotime/.env` 的 `CORS_ORIGINS` 是否包含 `https://chenxu233.github.io`。若缺少，补上该行后执行 `IMAGE_TAG=$(docker inspect todotime-backend --format '{{.Config.Image}}' | cut -d: -f2) docker compose up -d` 重建后端容器，再用 `curl -i -X OPTIONS https://todotime.chenxu233.cn/auth/login -H "Origin: https://chenxu233.github.io" -H "Access-Control-Request-Method: POST"` 确认响应带 `Access-Control-Allow-Origin: https://chenxu233.github.io`。

## 另一条静态 Web 发布线（GitHub Pages）

[`deploy_pages.yaml`](../../.github/workflows/deploy_pages.yaml) 在推送 `main` 或手动触发时构建纯静态 Flutter Web（带 `--base-href` 子路径），部署到 GitHub Pages。它不打包 `backend-rs`（站点本身不含后端进程），但构建时注入 `--dart-define=TODOTIME_API_BASE=https://todotime.chenxu233.cn`，因此默认 API 地址是 `https://todotime.chenxu233.cn`，跨域访问依赖后端 `CORS_ORIGINS` 放行 `https://chenxu233.github.io`。注意它默认与主站共用同一后端账号与同步数据，而浏览器已保存的服务器地址优先于编译期默认值（见 [服务端参考](../reference/server.md#服务器地址在客户端如何生效)）。
