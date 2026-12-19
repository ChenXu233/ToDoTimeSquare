# todotime.chenxu233.cn 部署说明

## 架构

```
浏览器 / App
   │ HTTPS 443
   ▼
1Panel OpenResty (TLS 终止，/opt/1panel/www/conf.d/todotime.conf)
   │ http://127.0.0.1:3210
   ▼
todotime-caddy (Caddy 2 alpine, 32MB 内存上限)
   │ http://backend:8080 (docker 内网)
   ▼
todotime-backend (Rust axum + rusqlite + rust-embed, 20MB 内存上限)
   ├── /auth /users /sync /health  → JSON API
   └── 其余路径 → Flutter Web 静态资源（编译进二进制）
```

部署目录：`/opt/todotime`（服务器上）

| 路径 | 说明 |
|---|---|
| `/opt/todotime/docker-compose.yml` | 由 CI 下发 |
| `/opt/todotime/Caddyfile` | 由 CI 下发 |
| `/opt/todotime/.env` | 仅首次初始化时手工创建，存放 JWT 密钥等，CI 不覆盖 |
| `/opt/todotime/data/` | SQLite 数据文件（todo_time_square.db），需归属 uid 65532 |

## CI/CD（.github/workflows/deploy-server.yml）

push 到 `main`（或手动 workflow_dispatch）时在 GitHub Actions 中完成：

1. `flutter build web --release --dart-define=TODOTIME_API_BASE=https://todotime.chenxu233.cn`
2. 把 web 产物放入 `backend-rs/web_dist`，`cargo test --locked`
3. `docker build` 多阶段构建：Rust release 二进制（内嵌静态资源）→ distroless 运行镜像
4. 推送到 GHCR：`ghcr.io/chenxu233/todotime-backend:latest` 与 `:sha-<12位提交>`
5. 通过 SSH 把 compose/Caddyfile 下发到 `/opt/todotime`，在服务器上仅执行
   `docker compose pull backend` 与 `docker compose up -d --remove-orphans`
   （服务器不安装 Rust/Flutter，也不构建镜像）
6. `curl http://127.0.0.1:3210/health` 验证

需要的 GitHub 配置：

- Variables: `ALIYUN_SSH_HOST`, `ALIYUN_SSH_USER`, `ALIYUN_SSH_PORT`
- Secrets: `ALIYUN_SSH_PRIVATE_KEY`（专用部署私钥）, `ALIYUN_SSH_KNOWN_HOSTS`

## 首次初始化（已完成，供迁移参考）

服务器 `/opt/todotime`：

```bash
mkdir -p /opt/todotime/data
chown -R 65532:65532 /opt/todotime/data
cat > /opt/todotime/.env <<'EOF'
JWT_SECRET_KEY=<openssl rand -hex 32>
CORS_ORIGINS=https://todotime.chenxu233.cn
EOF
chmod 600 /opt/todotime/.env
```

1Panel OpenResty 站点配置见 `deploy/server/openresty-todotime.conf`，证书由 acme.sh 通过
阿里云 DNS-01 签发到 `/opt/1panel/www/sites/todotime/ssl/` 并自动续期。

