# 服务端配置、接口与同步参考

> **状态**：已实施
> **日期**：2026-12-22
> **读者**：本地联调后端、修改认证/同步接口或排查服务端行为的开发者
> **上游材料**：[README](../../README.md)、[架构与模块边界](../explanation/architecture.md)、[生产部署](../how-to/deployment.md)
> **测量时间与范围**：无实测统计；默认值、端口与上限均摘自源码常量或部署配置（出处见各节链接）

## 两个服务端实现的分工

| 目录 | 技术栈 | 角色 | 默认数据库位置 | 配置加载方式 |
| --- | --- | --- | --- | --- |
| `backend-rs/` | Rust：axum、rusqlite（bundled SQLite）、rust-embed、jsonwebtoken、bcrypt | **线上生产服务**；同进程内嵌 Flutter Web 静态资源 | `data/todo_time_square.db`（相对启动工作目录；Docker 镜像内设为 `/data/todo_time_square.db`） | 只读进程环境变量，不自动加载 `.env` |
| `backend/` | Python 3.11：FastAPI、SQLAlchemy Async（aiosqlite）、pydantic-settings、python-jose、bcrypt | 保留的服务端实现；PR CI（`ci.yaml`）运行其 pytest 套件 | `backend/database/todo_time_square.db` | 环境变量 + `backend/.env`（pydantic-settings 自动读取） |

两者暴露相同的认证、用户与同步路由，并共用 SQLite 表结构（`users`、`sync_entities`、`sync_logs`）与 naive UTC 时间存储格式，因此客户端可以用同一套 `AuthService` / `SyncService` 对接。Rust 服务不生成 Swagger UI；FastAPI 服务在 `/docs` 提供交互式接口文档。

本地启动命令唯一出处是 [README 快速开始](../../README.md#快速开始)，本文不重复启动命令块。

## 环境变量与运行约束

默认值与校验逻辑出处：[`backend-rs/src/config.rs`](../../backend-rs/src/config.rs)、[`backend/app/config.py`](../../backend/app/config.py)。

| 环境变量 | 作用与默认值 | 说明 |
| --- | --- | --- |
| `ENVIRONMENT` | `development` | `production` 或 `prod`（忽略大小写与首尾空白）启用生产密钥强校验 |
| `JWT_SECRET_KEY` | 非生产默认内置开发密钥 | 也接受别名 `SECRET_KEY`；生产必须非占位值且长度 ≥ 16 字符 |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | `15` | Access Token 有效期（分钟） |
| `REFRESH_TOKEN_EXPIRE_DAYS` | `7` | Refresh Token 有效期（天） |
| `DATABASE_PATH` | 见上表两实现各自默认值 | SQLite 文件路径；Rust 会自动创建父目录并开启 WAL |
| `CORS_ORIGINS` | `http://localhost:8000,http://127.0.0.1:8000` | 逗号分隔来源列表；自动去掉首尾空白与末尾 `/` |
| `HOST` / `PORT` | Rust：`0.0.0.0` / `8000`（Docker 镜像内设 `PORT=8080`） | Python 的监听地址与端口由 PDM script 或 uvicorn 参数决定（`pdm run dev` 为 `0.0.0.0:8000`） |

安全与 CORS 边界（按代码核对）：

- 生产拒绝的占位密钥包括内置开发密钥、`your-secret-key-change-in-production`、`change-me`、`secret`（忽略大小写）及长度不足 16 的字符串。
- **生产环境（`ENVIRONMENT=production` / `prod`）只要 `CORS_ORIGINS` 中包含 `*` 就会拒绝启动**（报错 `CORS_ORIGINS must list explicit origins in production`），必须把 `CORS_ORIGINS` 配成逗号分隔的显式域名。开发与测试环境仍允许 `*`，但此时关闭 credentials 模式。两端的配置校验分别见 `resolve_cors_origins` 与 `Settings._validate_secret_key`。
- Rust 服务请求体硬上限为 16 MiB（[`lib.rs`](../../backend-rs/src/lib.rs) 的 `DefaultBodyLimit`）。生产链路另有 OpenResty / Caddy 代理层限制，见[部署文档](../how-to/deployment.md)。
- 生产部署前检查命令（在服务器 `/opt/todotime` 或本地临时环境）：确认 `ENVIRONMENT=production` 与 `JWT_SECRET_KEY` 已注入进程环境，再请求 `/health` 验证返回 `status: healthy`。

## HTTP 接口

路由定义出处：[`backend-rs/src/lib.rs`](../../backend-rs/src/lib.rs)、[`backend/app/routers/`](../../backend/app/routers/)。

| 方法 | 路径 | 请求体 / 参数 | 用途 |
| --- | --- | --- | --- |
| `GET` | `/health` | 无 | 健康检查，返回 `status: healthy` 与 JWT 配置摘要 |
| `POST` | `/auth/register` | JSON：`username`、`email`、`password` | 注册，成功返回 201 与用户资料 |
| `POST` | `/auth/login` | `application/x-www-form-urlencoded`：`username`、`password` | 登录，返回 access / refresh token |
| `POST` | `/auth/refresh` | JSON：`refresh_token` | 刷新令牌对 |
| `POST` | `/auth/logout` | 无 | 返回登出消息（客户端自行清理本地令牌） |
| `GET` | `/auth/me` | Bearer Token | 当前登录用户资料 |
| `GET` / `PUT` | `/users/me` | `PUT` 为 JSON 资料字段 | 查询 / 更新当前用户资料 |
| `GET` | `/users/{user_id}` | 路径参数为整数用户 ID | 按 ID 查询用户资料 |
| `POST` | `/sync` | JSON：`SyncRequest`（见下节） | 增量上传与拉取，需 Bearer Token |
| `POST` | `/sync/resolve` | JSON：`entity_type`、`entity_id`、`keep_local`（可选 `local_data`） | 提交冲突处理选择 |
| `GET` | `/sync/status` | Bearer Token | 服务端视角的同步状态摘要 |
| `GET` | `/sync/logs` | 可选查询参数 `limit` | 当前用户的同步日志 |

静态资源与回退行为（仅 Rust `backend-rs`，[`static_files.rs`](../../backend-rs/src/static_files.rs)）：

- 非 API 路径优先从内嵌资源取文件；最后一段不含 `.` 的未知路径回退到 `index.html`（SPA 路由回退），其余未命中返回 404 JSON。
- `/auth`、`/users`、`/sync`、`/health` 前缀下未定义的路径返回 JSON 404，不会误回退成 HTML 页面。
- 非 API 路径只接受 `GET` / `HEAD`，其余方法返回 405。Python FastAPI 没有内嵌 SPA，未定义路由统一 404。

## 同步协议与数据边界

字段结构出处：客户端 [`sync_dto.dart`](../../lib/models/dtos/sync_dto.dart)、[`sync_service.dart`](../../lib/services/sync_service.dart)；服务端 [`backend-rs/src/sync_service.rs`](../../backend-rs/src/sync_service.rs)、[`backend/app/schemas/sync.py`](../../backend/app/schemas/sync.py)。

### 存储模型

服务端**不是**客户端业务表的关系型镜像，而是通用记录存储：

- `users`：账号（用户名、邮箱、bcrypt 密码哈希、时间戳）。
- `sync_entities`：按 `(user_id, entity_type, entity_id)` 标识一条同步实体，`data` 存 JSON 文本，另有 `version`、`is_deleted`、`created_at`、`updated_at`。
- `sync_logs`：每次同步请求的统计与状态日志（按 `user_id` 与 `device_id` 记录）。

客户端本地 Drift 库则是多表关系结构（任务、专注记录、习惯、习惯日志、标签、标签关联、任务依赖、同步元数据）。因此同步过程是「本地业务表 ↔ 通用 JSON 记录」的双向映射，转换代码在客户端与服务端各自维护。

### 请求与合并流程

`POST /sync` 请求体（`SyncRequest`）：

- `client_timestamp`：客户端上次同步得到的服务端时间戳（毫秒；首次为 0）。
- `records`：本次上传的 `SyncRecord` 数组，每条含 `id`、`entity_type`、`entity_id`、`operation`（`create` / `update` / `delete`）、`data`、`timestamp`、`version`。
- `user_id`、`device_id`：`user_id` 必须等于当前 Bearer Token 对应用户的 ID 字符串，否则 Rust 服务返回 403。

客户端收集以下 7 类 `entity_type`：`todo`、`focus_record`、`habit`、`habit_log`、`tag`、`tag_relation`、`task_dependency`。

服务端处理顺序（[`sync_service.rs`](../../backend-rs/src/sync_service.rs)）：

1. 逐条应用客户端记录：非 `delete` 写入或覆盖 `sync_entities`，`delete` 标记 `is_deleted = 1`（软删除）。
2. 查询服务端 `updated_at > client_timestamp` 的记录，组装为 `server_records`（已删除项的 `operation` 转为 `delete`、`data` 置空对象）。
3. 冲突检测与日志记录后返回 `SyncResponse`（`server_timestamp`、`client_applied`、`server_records`、`conflicts`、`success` 等）。
4. 客户端收到响应后在一个本地 Drift 事务内合并 `server_records` 到各业务表，保存 `server_timestamp` 作为下次 `client_timestamp`，并刷新 Todo / Habit / Tag / Statistics 等 Provider 内存缓存（[`sync_settings_provider.dart`](../../lib/providers/sync_settings_provider.dart)）。未决冲突通过 `/sync/resolve` 提交保留本地或服务端的决定。

### 集成方容易忽略的边界

- **DAG 图约束在客户端维护**：服务端只按通用键值记录存取 JSON，不解析任务图；`task_dependency` 合并到本地表时跳过自依赖，但不会重跑全局拓扑校验。UI 写入路径的成环与存在性校验见 `TodoProvider`。
- **增量筛选时间字段**：可变实体 `todos`、`tags`、`task_dependencies` 按 `updatedAt` 筛选；`habits` 按 `updatedAt`（为 null 的历史行回退 `createdAt`）筛选；追加型记录（`focus_record`、`habit_log`、`tag_relation`）按 `createdAt` 筛选。比较统一用 `>=` 与 `lastSyncTime` 比较，因为 Drift 默认按秒存储 `DateTime`，`>=` 覆盖同一秒内晚于上次水位的写入（代价是同秒记录最多幂等多传一次，避免永久漏传）。
- **DAG 删除通过墓碑传播**：`TaskDependencyRepository` 的 `removeDependency`、`replaceDependencies`（仅真正被移除的边）和 `deleteForTask(s)`（含删除任务的级联清理）在同一事务内删除依赖行并写入 `sync_metadata_table` 墓碑；重新添加边会清除旧墓碑。增量同步把墓碑作为 `operation: 'delete'` 上传，服务端软删除后向其他客户端下发 `delete`。本地删除墓碑目前只为 `task_dependency` 生成；其他实体类型收到服务端 `delete` 时会删除本地行，但本地整行删除这些表不会生成 `delete` 上传。
- **所有实体的合并都处理 `delete`**：收到 `operation == 'delete'` 时从对应本地表删除该行（而不是用空 `data` 覆盖字段），且合并过程不写本地删除墓碑，避免删除回声循环。合并写入的 `updatedAt` 始终取服务端负载里的 `updated_at`（缺省回退 `created_at`），不写本地 `now`。

### 服务器地址在客户端如何生效

- `TODOTIME_API_BASE` 是编译期 `--dart-define` 常量：同时作为 `AuthServiceConfig` 与 `SyncSettingsProvider` 的初始默认地址。
- 设置页服务器地址输入框只调用 `SyncSettingsProvider.setServerUrl`：该方法校验 `http`/`https` 与主机名、去除首尾空白和末尾 `/`，校验通过后同步更新 `AuthServiceConfig.baseUrl` 并 `notifyListeners`；非法输入只设置错误提示，不改动已生效地址。连续输入时仅最后一次有效地址写入 SharedPreferences。
- `lib/main.dart` 用 `ChangeNotifierProxyProvider<SyncSettingsProvider, SyncService>` 把 `SyncSettingsProvider` 的变化转发给 `SyncService.updateBaseUrl`，因此已创建的 `SyncService` 实例也会立即改用新地址。
- 冷启动时 `SyncSettingsProvider._loadSettings` 从 SharedPreferences 读取已保存地址并同时应用到 `AuthServiceConfig`；若保存值非法则回退到默认地址。恢复默认设置会同时重置认证地址。

## 本地 Web 联调

### 跨端口热重载联调（浏览器 CORS）

Flutter Web 开发服务器与后端不在同一端口时，必须把前端来源加入后端 `CORS_ORIGINS`。以固定前端端口 3000 为例：

```powershell
# 终端 1：在仓库根目录启动 Rust 后端（8000），放行 Web 来源
$env:CORS_ORIGINS = "http://localhost:3000,http://127.0.0.1:3000"
cargo run --manifest-path backend-rs/Cargo.toml
```

```powershell
# 终端 2：在仓库根目录启动固定端口的 Flutter Web
flutter pub get
flutter run -d chrome --web-port=3000 --dart-define=TODOTIME_API_BASE=http://localhost:8000
```

用 Python 后端时同样在启动前设置 `CORS_ORIGINS`（或在 `backend/.env` 中写入）。桌面与移动客户端不走浏览器 CORS，无需设置 `CORS_ORIGINS` 白名单即可访问本地后端。

### 本地内嵌 Web 联调

验证与生产一致的「同源单进程服务 Web + API」时，先把 Web 产物放进 `backend-rs/web_dist` 再编译 Rust：

```powershell
# 在仓库根目录执行
flutter pub get
flutter build web --release --dart-define=TODOTIME_API_BASE=http://localhost:8000
Copy-Item -Recurse -Force build/web/* backend-rs/web_dist/
cargo run --manifest-path backend-rs/Cargo.toml
```

打开 <http://localhost:8000>，页面与 API 同源，不受 CORS 限制；健康检查可执行 `curl.exe http://localhost:8000/health` 验证。

完成后清理本地内嵌构建痕迹：

```powershell
# 还原被 git 跟踪的占位首页；其余复制进去的构建文件已被 backend-rs/.gitignore 忽略
git checkout -- backend-rs/web_dist/index.html
git clean -fdX backend-rs/web_dist
```

> 注意：`rust-embed` 在编译时打包资源，修改 `build/web` 后必须重新执行 `Copy-Item` 并重新编译 Rust 才会生效；`backend-rs/web_dist` 下的构建产物不要 `git add` 提交。
