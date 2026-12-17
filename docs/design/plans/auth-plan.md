# 认证模块实施计划（auth-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 保持现有“验证码 + 用户名密码 + JWT”登录认证流程可用且行为不变，并让认证失败响应与 RBAC 权限体系对齐（无 token 统一业务码 401），为前端登录态与后续权限控制提供可靠入口。

**Architecture:** 前后端分离。后端 `auth` 模块由 API 路由 → `AuthService` → `UserRepository`/`CaptchaService` 组成；登录成功后签发 JWT（HS256，30 分钟），后续请求在 `src/core/deps.py:get_current_user()` 解析 `Authorization: Bearer <token>` 并注入当前 `User`。前端 `Login` 页面调用 `authService.login()` 后把 `access_token` 写入 `localStorage`，`AuthGuard` 负责未登录跳转；本期不新增任何认证能力。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；JWT（PyJWT，HS256）；bcrypt 密码哈希；Redis/fakeredis（验证码，配合 captcha 模块）；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（重点：1.1 现存缺口、2.2 O-3、4.2 RBAC—认证 FR-AUTH-01～06、6.2 错误码、8.3 回归 AC-REG-01/02）；现状基线 `docs/PROJECT_SPEC.md` 3.5 认证机制。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 认证流程与 V1 保持一致：`POST /api/v1/auth/login` 为公开接口；请求体 `{username, password, captcha_key, captcha_code}`；验证码先行校验，随后用户存在性（10002）、启用状态（10004）、密码（10003）校验，更新 `last_login`，签发 JWT。
- JWT：HS256，30 分钟过期，`sub` 为字符串用户 ID；前端存入 `localStorage.access_token`；请求头 `Authorization: Bearer <token>`。
- 认证失败统一返回 `BizException`（HTTP 200 + 响应体业务码）：`code=401`（未登录/令牌失效/用户不存在/账号禁用）。须处理“请求头缺失、非 Bearer 格式”场景，返回业务码 401，而不是框架默认的 HTTP 401 `{"detail":...}`。
- 本期不新增认证能力（PRD O-3）：不做刷新 token、登出黑名单、修改密码、找回密码、登录日志、账号锁定、记住我、SSO/OAuth。
- 仅文档/计划阶段，不编写任何源码。
- 已知现状（本地 SQLite 外键）：`src/infra/database.py` 未启用 `PRAGMA foreign_keys=ON`，ER 图中的 `ON DELETE CASCADE` 为数据库外键设计语义，本地 SQLite 默认不生效（既有现状，本期不修复，PRD O-8）；本模块无级联删除测试断言。
- 提交与推送遵循 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **缺少 `Authorization` 请求头或非 Bearer 格式**：访问受保护接口应得到业务码 401（HTTP 200），而不是 FastAPI 默认的 HTTP 401 `detail` 响应。
2. **过期 token / 用户被禁用 / 用户被删除**：分别返回业务码 401，不应 500 或泄露堆栈。
3. **错误凭据场景**：用户不存在 `10002`、密码错误 `10003`、用户禁用 `10004`，登录接口返回对应业务码且不签发 token。
4. **未登录访问受保护页面**：前端重定向 `/login`，登录后回到平台；已登录访问 `/login` 重定向首页。
5. **退出登录**：清除 token 与缓存的用户/权限信息，之后访问受保护接口返回 401、受保护页面跳回登录页。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：后端 `src/modules/auth/` 已实现登录（`api.py`、`service.py`、`schema.py`），`src/utils/jwt_utils.py` 提供 `encode_jwt`/`verify_jwt`/`oauth2_scheme`，`src/core/deps.py:get_current_user()` 解析 token 并查用户；前端 `app/src/pages/Login.tsx`、`app/src/services/api/auth.ts`、`app/src/services/mock/auth.ts`、`app/src/services/auth.ts`、`app/src/components/AuthGuard.tsx`、`app/src/services/api/client.ts` 已实现登录页、验证码、token 存储与 401 跳转的基础能力。

本期范围（PRD 4.2）：FR-AUTH-01～06。其中登录流程、验证码、JWT 及前端登录态保持现状；仅修正“缺失/非 Bearer 凭证”的 401 响应归一化（与 RBAC 授权模块共用）并完成认证态回归验证。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 登录路由 | `POST /auth/login`，公开；调用 `AuthService.login` | `src/modules/auth/api.py` |
| 后端-服务 | `AuthService` | 校验验证码 → 查用户 → 校验启用状态与密码 → 更新 `last_login` → 生成 JWT | `src/modules/auth/service.py` |
| 后端-仓储 | `UserRepository` | 按用户名查用户（`get_by_username`） | `src/modules/user/repository.py` |
| 后端-验证码 | `CaptchaService` | 校验验证码（Redis 存储，5 分钟） | `src/modules/captcha/service.py` |
| 后端-工具 | JWT 与密码 | `encode_jwt` / `verify_jwt`；`oauth2_scheme`；bcrypt 校验 | `src/utils/jwt_utils.py`、`src/utils/password_utils.py` |
| 后端-依赖 | 当前用户依赖 | `get_current_user` 解析 Bearer token、查用户、检查 `is_active`；缺失凭证与无效 token 统一抛 `BizException(code=401)` | `src/core/deps.py` |
| 前端-页面 | 登录页 | 输入用户名/密码/验证码，提交登录，错误提示，已登录跳首页 | `app/src/pages/Login.tsx` |
| 前端-服务 | 认证服务 | Mock/API 切换；`getCaptcha`、`login`、`logout`、`isLoggedIn`；登录成功存 token | `app/src/services/auth.ts`、`app/src/services/api/auth.ts`、`app/src/services/mock/auth.ts`、`app/src/services/api/client.ts`（`tokenStorage`） |
| 前端-守卫 | `AuthGuard` | 未登录重定向 `/login`（带来源路径）；已登录访问受保护页面放行 | `app/src/components/AuthGuard.tsx` |
| 前端-布局 | 退出登录 | 清除 token 与用户缓存，跳转登录页 | `app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射

| 方法 | 路径（省略 `/api/v1`） | 说明 | 权限 | 请求 | 响应 data |
|---|---|---|---|---|---|
| POST | `/auth/login` | 用户登录 | 公开（无需登录与权限） | `LoginRequest{username, password, captcha_key, captcha_code}` | `TokenResponse{access_token, token_type}` |

完整行为约束（PRD FR-AUTH-01/02）：验证码校验失败按验证码错误处理；用户不存在 `10002`；密码错误 `10003`；用户禁用 `10004`；成功后更新 `last_login` 并签发 30 分钟有效期 JWT（`sub` 为字符串用户 ID，包含 `username`、`email`）。

### 1.4 关键流程

1. **获取验证码**：前端登录页加载时调用 `GET /api/v1/captcha`（公开）拿到 `{key, image}`；用户点击验证码图片刷新。
2. **提交登录**：前端调用 `POST /api/v1/auth/login`，携带 `{username, password, captcha_key, captcha_code}`。
3. **后端校验**：`AuthService.login` 依次校验验证码（`CaptchaService`）→ 按用户名查用户 → 检查 `is_active` → bcrypt 校验密码 → 更新 `last_login` → `encode_jwt` 生成 token。
4. **前端存 token**：`apiAuthService.login` 收到 `access_token` 后写入 `localStorage.access_token`，随后跳转 `/`。
5. **后续请求**：`apiClient` 自动附加 `Authorization: Bearer <token>`；后端 `get_current_user` 解析 token → 查用户 → 检查启用状态。
6. **认证失败分流**：业务码 401 → 前端清除 token 与用户/权限缓存并跳转 `/login`；登录接口的 10002/10003/10004 在登录页展示对应错误提示。
7. **退出**：`authService.logout()` 清除 token 与用户缓存 → 跳转登录页；再次访问受保护页面由 `AuthGuard` 拦截。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 可见条件 | 说明 | 原型 |
|---|---|---|---|---|
| 登录页 | `/login` | 公开 | 独立页面，无侧边栏；已登录访问重定向 `/` | 现状见 `app/src/pages/Login.tsx`；建议补充静态原型 `docs/ui/v0_login.html`（HTML + CSS + JS，与现有原型风格一致） |

### 2.2 布局与组件

- **整体布局**：居中卡片（品牌 Logo/平台名 + 登录表单），桌面端单栏，背景与 `docs/design/ui/ChenguangAgentDesign.md` 设计规范一致（主色 `#2C3E50`、强调色 `#EFA47F`）。
- **表单组件**：用户名输入框、密码输入框（掩码）、验证码输入框 + 验证码图片（点击刷新）、登录按钮（提交中禁用并显示 loading）。
- **反馈组件**：表单字段错误提示、接口业务码错误提示（10002 用户不存在 / 10003 密码错误 / 10004 用户已被禁用 / 验证码错误）；网络错误提示可重试。
- **其他**：不提供“忘记密码”“注册”“第三方登录”等入口（PRD O-3 明确本期不做）。

### 2.3 交互与状态

- 页面加载时自动获取验证码；验证码图片加载失败/过期时点击可重新获取。
- 提交前前端做非空校验；提交中禁用按钮避免重复请求。
- 登录成功：存储 token → 跳转 `/`（若有来源路径可回跳）；登录失败：停留在登录页并给出提示，刷新验证码（验证码一次有效场景）并清空验证码输入。
- 已登录状态访问 `/login`：自动重定向 `/`。
- 退出登录：清空 token 与用户/权限缓存，跳转 `/login`。
- 无权限（403）不会在登录页出现；登录后无权限的菜单/按钮由 RBAC 授权模块（`rbac-plan.md`）控制。

### 2.4 权限相关状态

- 登录页本身公开，不需要权限编码；登录成功后 `GET /api/v1/users/me` 由 RBAC 授权模块负责加载，用于菜单/按钮控制。
- 登录失败不写入 token；token 过期/缺失时受保护页面统一跳转本页。

---

## 3. 数据库设计

> 认证模块不涉及独立业务表；登录与鉴权读取 `users` 表（及关联的 `roles`/`user_roles` 用于后续权限聚合）。表结构无变更。

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class User {
        +int id
        +string username
        +string email
        +string hashed_password
        +bool is_active
        +bool is_superuser
        +datetime last_login
        +datetime created_at
        +datetime updated_at
        +roles() list~Role~
    }

    class Role {
        +int id
        +string code
        +string name
        +string description
    }

    class AuthSession {
        <<value object>>
        +string sub
        +string username
        +string email
        +datetime iat
        +datetime exp
    }

    class TokenResponse {
        <<response>>
        +string access_token
        +string token_type
    }

    User "0..*" -- "0..*" Role : user_roles
    User ..> AuthSession : 登录成功后签发
    AuthSession ..> TokenResponse : 序列化为 JWT
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    USERS ||--o{ USER_ROLES : "user_id (CASCADE)"
    ROLES ||--o{ USER_ROLES : "role_id (CASCADE)"

    USERS {
        bigint id PK "自增主键"
        varchar username UK "用户名；最大50；唯一+索引"
        varchar email UK "邮箱；最大100；唯一+索引"
        varchar hashed_password "bcrypt 哈希；最大255"
        boolean is_active "是否启用"
        boolean is_superuser "是否超级管理员"
        datetime last_login "最后登录时间；登录成功后更新"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    ROLES {
        bigint id PK
        varchar code UK "角色编码"
        varchar name "角色名称"
        varchar description "角色描述"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    USER_ROLES {
        bigint user_id PK, FK "→ users.id ON DELETE CASCADE"
        bigint role_id PK, FK "→ roles.id ON DELETE CASCADE"
    }
```

### 3.3 字段说明与约束

| 字段 | 类型/长度 | 约束/说明 |
|---|---|---|
| `users.username` | `VARCHAR(50)` | 唯一、索引；登录账号（如 `admin`） |
| `users.email` | `VARCHAR(100)` | 唯一、索引；同时写入 JWT payload |
| `users.hashed_password` | `VARCHAR(255)` | bcrypt 哈希，永不返回前端（`UserRead` 不包含） |
| `users.is_active` | `BOOLEAN` | 禁用用户在登录时返回 10004，在 token 解析时返回 401 |
| `users.last_login` | `DATETIME NULL` | 登录成功时更新为当前时间 |
| `users.created_at` / `updated_at` | `DATETIME` | 数据库默认值 `now()`，更新时自动维护 |

> JWT 不入库、不建表；其声明为：`sub`（用户 ID 字符串）、`username`、`email`、`iat`、`exp`（30 分钟）。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 认证失败响应归一化（协作项——由 `rbac-plan.md` Task 2 实施）

**Files:**
- 由 `rbac-plan.md` Task 2 实施：`src/utils/jwt_utils.py`、`src/core/deps.py`
- Test: `test/test_rbac_permissions.py`（由 `rbac-plan.md` Task 2 编写）
- 本计划**不重复实现**，仅做验收。

**Interfaces:**
- Consumes: 现有 `verify_jwt`、`User` 模型。
- Produces: `get_current_user` 对无 `Authorization` 头、非 Bearer 格式、无效/过期 token、用户不存在/被禁用统一抛 `BizException(code=401, message=...)`（HTTP 200 + 业务码）。

- [ ] Step 1: 等待 `rbac-plan.md` Task 2 完成 401 归一化实现（本计划不重复修改 `jwt_utils.py` / `deps.py`）。
- [ ] Step 2: 运行 `pytest test/test_rbac_permissions.py -v`，确认无 `Authorization` 头/非 Bearer 格式/无效 token/过期 token/禁用用户均返回业务码 401。
- [ ] Step 3: 运行 `pytest test/test_jwt.py::test_encode_jwt test/test_jwt.py::test_verify_jwt -v` 确认未回归；本协作项不单独提交代码。若无需改动则记录验收结果即可。

### Task 2: 登录接口与前端登录态行为固定与验证

**Files:**
- Verify/Modify: `src/modules/auth/api.py`、`src/modules/auth/service.py`（保持现状；仅确认契约）
- Verify/Modify: `app/src/pages/Login.tsx`、`app/src/services/auth.ts`、`app/src/services/api/auth.ts`、`app/src/services/mock/auth.ts`、`app/src/components/AuthGuard.tsx`
- Test: `test/test_auth_login.py`（新增）

**Interfaces:**
- Consumes: `AuthService.login`、`CaptchaService`、`UserRepository`、`tokenStorage`。
- Produces: `POST /api/v1/auth/login` 保持公开与既有契约；错误码 10002/10003/10004 与验证码失败行为不变；前端登录成功存 token、退出清缓存、未登录跳 `/login`。

- [ ] Step 1: 编写测试（或使用依赖覆盖模拟验证码/用户）：登录成功返回 `access_token` 且更新 `last_login`；用户不存在返回 10002；密码错误返回 10003；禁用用户返回 10004；验证码错误不签发 token。
- [ ] Step 2: 运行 `pytest test/test_auth_login.py -v`，确认既有行为与期望一致。
- [ ] Step 3: 若既有行为与 PRD FR-AUTH-01/02/05 不符，记录为既有缺陷并另立单处理，**不在本期修复**（PRD 4.2 认证保持现状）；确保 `LoginRequest`/`TokenResponse` 字段不变。
- [ ] Step 4: 前端手工验证：未登录访问 `/` 重定向 `/login`；登录成功进入 `/`；退出后访问受保护页面跳回 `/login`；刷新页面仍保持登录态；Mock 模式登录可用。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 3: 登录页静态原型完善（无代码改动，仅文档/原型产物）

**Files:**
- Create: `docs/ui/v0_login.html`（静态 HTML + CSS + JavaScript 原型，复用现有 `docs/ui/` 风格的纯静态页面）

**Interfaces:**
- Consumes: 现有 UI 设计规范 `docs/design/ui/ChenguangAgentDesign.md`、已有原型 `docs/ui/v1_dashboard.html` 的样式体系。
- Produces: 登录页静态原型，覆盖用户名/密码/验证码/登录按钮/错误提示/loading 状态；仅原型，不接真实后端。

- [ ] Step 1: 依据 2.2 组件与 2.3 交互在 `docs/ui/v0_login.html` 中补齐静态页面（不引入构建工具与后端调用）。
- [ ] Step 2: 用浏览器打开原型，验证 1280×800 与 1440×900 下布局正常、错误提示与 loading 态可展示、验证码刷新交互可点。
- [ ] Step 3: 按用户指定的 commit message 提交。

### Task 4: 认证模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` FR-AUTH 对应条目
- Test: `test/test_auth_login.py`、`test/test_rbac_permissions.py`（由 `rbac-plan.md` Task 2 提供）及现有 `test/test_jwt.py`

**Interfaces:**
- Consumes: Task 1～3 产出。
- Produces: 满足 AC-REG-01（登录功能与 V1 一致）与 AC-REG-02（`admin / 123456` 可登录访问全部功能）；确认 FR-AUTH-01～06 全部满足。

- [ ] Step 1: 运行 `pytest test/test_auth_login.py test/test_rbac_permissions.py -q` 并确认通过。
- [ ] Step 2: 启动后端与前端，手工验证登录/退出/刷新/未登录跳转/禁用用户/错误密码/验证码失效场景。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
