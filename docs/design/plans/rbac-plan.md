# RBAC 授权模块实施计划（rbac-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在现有用户/角色/权限数据模型与登录流程的基础上，落地功能级 RBAC 授权：后端统一权限校验、当前用户权限输出、权限种子幂等升级、前端菜单/路由/按钮权限控制与 401/403 统一处理。

**Architecture:** 前后端分离。后端在 FastAPI 依赖注入层新增 `require_permission(code)` 依赖，对全部受保护 `/api/v1` 接口显式声明权限；权限判断每次请求实时查库（不写 JWT、不缓存）。前端登录后调用 `/api/v1/users/me` 获取 `is_superuser`、`roles`、`permissions`，通过统一 `hasPermission(code)` 控制侧边栏菜单、路由访问和操作按钮，并对业务码 401/403 分流处理。**不新增或修改任何数据库表结构**。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web，无移动端/小程序）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地开发 `sqlite+aiosqlite:///./chenguang.db`）/ MySQL（可选）；Redis/fakeredis（缓存，本模块不依赖）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（重点：3.3 权限编码规范、3.4 权限编码清单、3.5 默认角色权限、4.3 RBAC 授权、6 接口需求、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，前端 React 生态（PC），后端 Python + FastAPI + SQLAlchemy + Pydantic；不做移动端/小程序。
- 权限编码格式 `模块:动作`；本期共 48 条权限记录（42 个动作级 + 6 个模块通配），模块通配 `模块:*` 在匹配时等价于该模块全部动作编码。
- 匹配规则（PRD 3.3 第 5 条，从宽到窄）：`is_superuser=true` 放行 → 权限含 `*` 放行 → 精确匹配 → `模块:*` 通配 → 其余拒绝（403）。
- 业务错误沿用 `BizException`：HTTP 200 + `{code, message, data}`；未登录/认证失败 `code=401`，无权限 `code=403, message="无权限执行此操作"`。
- 权限校验先于业务处理执行；每次请求实时读库计算有效权限，调整角色/权限后下一请求即生效；禁用用户在下一请求即 401。
- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次；不引入缓存等额外基础设施；实现方式为直接复用 `get_current_user` 已预加载的 `user.roles` → `role.permissions`（现有 `lazy="selectin"`：相对用户主查询的额外关联查询为角色、权限 2 条，不随角色数量增加），`require_permission` 不再新增聚合查询、不逐角色懒加载。
- 公开接口白名单：`GET /health`、`POST /api/v1/auth/login`、`GET /api/v1/captcha`、`POST /api/v1/captcha`；`GET /api/v1/users/me` 仅需登录。
- 本期不做（PRD O-1～O-9）：数据级/行级权限、组织架构、认证增强、智能助手实现、无后端接口页面的权限控制、模型测试接口、权限缓存/多租户/限流、既有质量基线修复、Mock 角色权限模拟。
- 本文档为设计与实施计划，**不包含代码实现**；实现阶段新增代码须遵守现有分层（API → Service → Repository → Model）与类型提示规范。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程执行，commit message 由用户指定，推送目标 `git@gitee.com:hu-heng11/huh.git` 的 `master` 分支。

## Review Focus

1. **无 Authorization 头 / 非 Bearer 请求头**：受保护接口必须返回业务码 401（HTTP 200 + `{code:401}`），不能是框架默认的 HTTP 401 `{"detail":"Not authenticated"}`。
2. **权限变更即时生效**：给角色加/减权限、给用户换角色后，用户无需重新登录，下一次请求即按新权限判定；禁用用户下一次请求立即 401。
3. **通配与越权边界**：拥有 `agent:*` 可访问 Agent 全部动作；拥有 `agent:list` 不能访问 `agent:create`；拥有 `agent:list` 不能访问其他模块接口。
4. **权限种子的幂等与兼容**：全新库、已有库、缺 `alembic_version` 表的已初始化库三种路径执行后都得到 48 条权限；重复执行不产生重复关联；`operator` 默认权限可补齐，自定义角色与手动添加的额外权限不被删除。
5. **前端 403 与 401 分流**：403 只提示“无权限执行此操作”，不清 token、不跳登录页；401 才清登录态并跳转 `/login`；Mock 模式下按超级管理员展示全部功能。
6. **权限校验查询次数（PRD NFR-03）**：单次受保护请求的权限校验额外数据库查询不超过 2 次（直接复用 `get_current_user` 的 selectin 预加载：角色查询 + 权限查询共 2 条；不新增聚合查询、不随角色数量增加）；通过查询计数测试/日志断言验证。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`users`、`roles`、`permissions` 三张表及 `user_roles`、`role_permissions` 关联表已存在；`src/core/deps.py:get_current_user()` 已实现 JWT 解析；除登录、验证码、`/users/me`、知识库上传文档外，其余接口未接入登录与权限校验；前端只有检查 token 是否存在的 `AuthGuard`，菜单与按钮不区分权限。

本期范围（PRD 2.1）：S-1 权限校验依赖与 403 响应、`/users/me` 扩展；S-2 全部 76 个 `/api/v1` 路由的权限映射（公开 3 + 仅登录 1 + 需权限 72）；S-3 权限编码规范与 48 条权限清单 + 初始化/升级；S-4 权限相关自动化测试；S-5 前端权限控制；S-6 文档。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-公共 | 权限常量定义 | 定义 48 条权限编码（编码、名称、描述）、模块通配查询、匹配判定 | `src/core/permissions.py`（新增） |
| 后端-公共 | 认证与权限依赖 | `get_current_user` 归一化 401；新增 `require_permission(code)` 依赖工厂；403 日志 | `src/core/deps.py`（修改）、`src/utils/jwt_utils.py`（修改 `oauth2_scheme` 为 `auto_error=False`） |
| 后端-用户 | 当前用户权限输出 | `/users/me` 返回 `is_superuser`、角色简要信息、权限编码并集 | `src/modules/user/schema.py`、`src/modules/user/api.py`、`src/modules/user/service.py`、`src/modules/user/repository.py` |
| 后端-种子 | 权限初始化/升级 | 幂等写入 48 条权限；同步 `admin` 全部权限、补齐 `operator` 默认权限；由 `init_data.py` 与 `bootstrap_db.py` 共同调用 | `init_data.py`、`bootstrap_db.py`（修改） |
| 后端-业务路由 | 接口权限声明 | 9 个业务模块共 72 个需权限接口逐个添加 `Depends(require_permission("..."))` | `src/modules/{agent,provider,model,prompt,knowledge,tool,user,role,permission}/api.py` |
| 前端-认证态 | 权限加载与判断 | 登录后/刷新时调用 `/users/me`；提供 `hasPermission(code)`；Mock 模式按超管 | `app/src/contexts/AuthContext.tsx`（新增）、`app/src/hooks/usePermission.ts`（新增）、`app/src/services/api/system.ts`（扩展类型/`getCurrentUser`）、`app/src/services/mock/auth.ts`（Mock 当前用户） |
| 前端-路由守卫 | 路由级访问控制 | 未登录跳 `/login`；已登录无权限展示无权限页 | `app/src/components/AuthGuard.tsx`（修改）、`app/src/App.tsx`（修改）、`app/src/components/NoPermission.tsx`（新增） |
| 前端-布局与页面 | 菜单与按钮显隐 | 侧边栏按权限过滤；页面按钮按对应接口权限隐藏 | `app/src/layouts/DashboardLayout.tsx` 及各业务页面 |
| 前端-网络层 | 401/403 分流 | 识别业务码与 HTTP 状态码：401 清登录态跳登录；403 抛出无权限提示 | `app/src/services/api/client.ts`（修改） |

### 1.3 权限匹配与调用约定

- 依赖工厂：`require_permission(permission_code: str)`，返回一个 FastAPI 依赖，依赖 `get_current_user` 拿到当前用户后执行判定；校验通过返回 `User`（供路由函数复用当前用户），失败抛 `BizException(code=403, message="无权限执行此操作")`。
- 用户有效权限：查询该用户所有角色的权限编码并集（去重）；`is_superuser=true` 直接放行；`permissions` 含 `*` 放行；含目标编码或 `目标编码冒号前缀 + :*` 放行。
- 权限校验必须写在接口依赖链上，FastAPI 会在执行路由函数前完成校验，从而满足“先于业务处理、不读取不修改业务数据”。
- 401 归一化：`oauth2_scheme` 设为 `auto_error=False`，`get_current_user` 对缺失/非 Bearer 凭证与无效 token 统一抛 `BizException(code=401)`，保持 HTTP 200 响应约定。
- 403 日志：拒绝时记录 warning 日志，字段包含用户 ID、用户名、所需权限编码、HTTP 方法、请求路径。

### 1.4 接口权限映射（与 PRD 4.3.2 一致）

| 模块 | 需权限接口数 | 权限编码集合 |
|---|---|---|
| Agent（`/agents`） | 10 | `agent:create`、`agent:list`、`agent:update`、`agent:delete`、`agent:publish` |
| 模型供应商（`/providers`） | 6 | `provider:create`、`provider:list`、`provider:update`、`provider:delete`、`provider:test` |
| 模型（`/models`） | 5 | `model:create`、`model:list`、`model:update`、`model:delete` |
| Prompt（`/prompts`） | 8 | `prompt:create`、`prompt:list`、`prompt:update`、`prompt:delete`、`prompt:publish` |
| 知识库（`/knowledge-bases`） | 15 | `knowledge:create`、`knowledge:list`、`knowledge:update`、`knowledge:delete` |
| 工具（`/tools`） | 8 | `tool:create`、`tool:list`、`tool:update`、`tool:delete`、`tool:test` |
| 用户（`/users`，除 `/users/me`） | 7 | `user:create`、`user:list`、`user:assign`、`user:delete` |
| 角色（`/roles`） | 7 | `role:create`、`role:list`、`role:update`、`role:delete`、`role:assign` |
| 权限（`/permissions`） | 6 | `permission:create`、`permission:list`、`permission:update`、`permission:delete` |
| 合计 | 72 | 42 个动作级编码 + 6 个模块通配编码（共 48 条权限记录） |

公开接口 3 个（`POST /auth/login`、`GET/POST /captcha`；`GET /health` 在 `/api/v1` 外）；仅需登录 1 个（`GET /users/me`）。逐接口明细见 PRD 4.3.2，各模块计划书（user/role/permission/agent/model/provider/prompt/knowledge/tool-plan.md）分别给出本模块的接口权限表。

### 1.5 关键流程

1. **登录**：`POST /api/v1/auth/login`（公开）→ 校验验证码 → 校验用户/密码/启用状态 → 更新 `last_login` → 返回 JWT。
2. **接口鉴权**：请求进入受保护接口 → `require_permission(code)` → `get_current_user` 解析 token 并查用户 → 超管放行 / 查用户角色权限并集 → 匹配（精确 / 通配）→ 通过注入用户执行业务，否则 403。
3. **前端权限加载**：登录成功或页面刷新 → 若 token 存在则调用 `GET /api/v1/users/me` → 保存 `is_superuser/roles/permissions` → 渲染菜单与页面；401 跳登录。
4. **前端访问控制**：菜单项按表 1 过滤；路由进入前按表 2 校验（支持 `+` 组合权限）；按钮按表 3 校验（无权限隐藏）。
5. **权限回收**：管理员在角色/用户页面调整权限 → 用户下一次请求按数据库最新数据判定（无需重新登录）。
6. **种子升级**：`init_data.py` 建库或 `bootstrap_db.py` 处理已有库（含缺 `alembic_version` 分支）→ 幂等补齐权限与默认角色授权。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面/路由 | 说明 | 所需权限（PRD 表 2） | 对应原型 |
|---|---|---|---|
| `/login` | 登录页（验证码 + 用户名密码） | 公开 | `app/src/pages/Login.tsx`（建议补充静态原型 `docs/ui/v0_login.html`） |
| `/`（工作台） | 登录即可访问 | 仅登录 | `docs/ui/v1_dashboard.html` |
| `/agents*`、`/models*`、`/prompts*`、`/knowledge*`、`/tools*` | 各业务模块页面 | 各模块 `模块:list`（创建/编辑页需对应动作权限） | `docs/ui/v2_agents.html`～`v6_tools.html` |
| `/system/users`、`/system/roles`、`/system/permissions` | 用户/角色/权限管理 | `user:list`、`role:list`、`permission:list` | `docs/ui/v9_system.html` |
| 全局无权限页 | 内容区展示“无权限访问”提示，不跳登录 | 无权限直接访问页面时展示 | 新增 `app/src/components/NoPermission.tsx`；状态原型见 `docs/ui/v11_rbac_states.html`（计划新增） |

> 原型形态：静态 HTML + CSS + 原生 JavaScript，可直接用浏览器打开；已有原型见 `docs/ui/`，本模块只增量定义权限相关状态（菜单隐藏、无权限页、403 提示、按钮隐藏），不改动既有页面视觉结构。本期计划新增 `docs/ui/v11_rbac_states.html` 作为 RBAC 新增交互状态的增量静态原型（含：无权限菜单隐藏态、无权限页面、403 提示、按钮隐藏态）。

### 2.2 布局与组件

- 沿用 `DashboardLayout`：左侧导航（240px）+ 顶部面包屑 + 右上角用户下拉 + 内容区 `<Outlet />`。
- **无权限页（NoPermission）**：内容区居中展示“无权限访问”图标/标题/说明与“返回工作台”按钮；不渲染业务内容；与登录页重定向区分。
- **403 提示**：接口返回业务码 403 时使用全局轻提示（toast/message）显示“无权限执行此操作”，停留在当前页面，不清除登录态。
- **加载态**：前端获取 `/users/me` 期间显示加载占位，避免菜单闪烁；获取失败（网络/500）给出可重试提示，不清 token；401 走登录跳转。

### 2.3 交互与状态

- 登录成功进入 `/`：若用户无任何权限，仍可看到工作台与“登录即可”菜单（对话日志、数据统计、系统扩展四菜单），无权限业务菜单隐藏。
- 直接输入无权限 URL（如 `agent:list` 缺失时访问 `/agents`）：内容区显示无权限页；顶栏个人菜单仍可用。
- 权限变更后刷新页面：重新请求 `/users/me`，菜单与按钮按最新权限渲染。
- 页面内跨模块依赖权限（PRD 4.3.3 说明）：编辑页需 `模块:list` + `模块:update`；模型创建/编辑页需 `provider:list`；用户分配角色弹窗需 `user:assign` + `role:list`；角色分配权限弹窗需 `role:assign` + `permission:list`；缺任一权限隐藏入口或显示无权限页。
- Mock 模式（`VITE_USE_MOCK` 非 `false`）：视为超级管理员（`is_superuser=true`、`permissions=["*"]`），展示全部菜单与按钮，不模拟多角色差异。

### 2.4 权限控制映射摘要

- **侧边栏菜单**：按 PRD 4.3.3 表 1（Agent/模型/Prompt/知识库/工具菜单分别需 `agent:list`/`model:list`/`prompt:list`/`knowledge:list`/`tool:list`；系统管理下用户/角色/权限菜单分别需 `user:list`/`role:list`/`permission:list`；工作台、对话日志、数据统计、系统扩展四菜单登录即可；系统管理分组始终可见）。
- **页面路由**：按 PRD 4.3.3 表 2，支持 `+` 组合权限（同时满足）。
- **操作按钮**：按 PRD 4.3.3 表 3，无权限隐藏（删除类必须隐藏）；前端隐藏仅用于体验，后端校验是最终防线。

---

## 3. 数据库设计

> 本期不新增表、不修改任何表结构；下列模型为现有 RBAC 五张表的概念模型与物理模型，供权限种子、`/users/me` 权限聚合与校验实现对照。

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
        +effective_permissions() list~string~
    }

    class Role {
        +int id
        +string code
        +string name
        +string description
        +datetime created_at
        +datetime updated_at
        +permissions() list~Permission~
    }

    class Permission {
        +int id
        +string code
        +string name
        +string description
        +datetime created_at
        +datetime updated_at
    }

    class UserRole {
        <<association>>
        +int user_id
        +int role_id
    }

    class RolePermission {
        <<association>>
        +int role_id
        +int permission_id
    }

    User "0..*" -- "0..*" Role : user_roles (UserRole)
    Role "0..*" -- "0..*" Permission : role_permissions (RolePermission)
    User ..> UserRole : 拥有
    Role ..> UserRole : 被分配
    Role ..> RolePermission : 授予
    Permission ..> RolePermission : 被包含
```

- 一个用户可关联多个角色，一个角色可关联多个用户（多对多，通过 `user_roles`）。
- 一个角色可关联多个权限，一个权限可被多个角色关联（多对多，通过 `role_permissions`）。
- 用户的有效权限 = 其所有角色的权限编码并集；`is_superuser=true` 绕过权限并集直接放行。

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    USERS ||--o{ USER_ROLES : "user_id (CASCADE)"
    ROLES ||--o{ USER_ROLES : "role_id (CASCADE)"
    ROLES ||--o{ ROLE_PERMISSIONS : "role_id (CASCADE)"
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : "permission_id (CASCADE)"

    USERS {
        bigint id PK
        varchar username UK "唯一，索引；最大50"
        varchar email UK "唯一，索引；最大100"
        varchar hashed_password "bcrypt 哈希；最大255"
        boolean is_active "是否启用"
        boolean is_superuser "是否超级管理员"
        datetime last_login "最后登录时间，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    ROLES {
        bigint id PK
        varchar code UK "角色编码；最大100"
        varchar name "角色名称；最大100"
        varchar description "角色描述；最大200，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    PERMISSIONS {
        bigint id PK
        varchar code UK "权限编码；最大100"
        varchar name "权限名称；最大100"
        varchar description "权限描述；最大200，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    USER_ROLES {
        bigint user_id PK, FK "→ users.id ON DELETE CASCADE"
        bigint role_id PK, FK "→ roles.id ON DELETE CASCADE"
    }

    ROLE_PERMISSIONS {
        bigint role_id PK, FK "→ roles.id ON DELETE CASCADE"
        bigint permission_id PK, FK "→ permissions.id ON DELETE CASCADE"
    }
```

### 3.3 约束、索引与数据规则

| 表 | 主键 | 唯一约束/索引 | 外键与删除策略 | 备注 |
|---|---|---|---|---|
| `users` | `id` (BIGINT 自增；SQLite 变体 INTEGER) | `username` 唯一+索引；`email` 唯一+索引 | — | 所有表带 `created_at`、`updated_at`（`server_default=now()`，更新时自动维护） |
| `roles` | `id` | `code` 唯一 | — | 初始角色 `admin`、`operator` |
| `permissions` | `id` | `code` 唯一 | — | 本期初始化 48 条（42 动作 + 6 通配） |
| `user_roles` | `(user_id, role_id)` 复合主键 | 复合主键天然去重 | `user_id`→`users.id` CASCADE；`role_id`→`roles.id` CASCADE | M:N 关联 |
| `role_permissions` | `(role_id, permission_id)` 复合主键 | 复合主键天然去重 | `role_id`→`roles.id` CASCADE；`permission_id`→`permissions.id` CASCADE | M:N 关联 |

> 注：本地 SQLite 默认未启用 `PRAGMA foreign_keys=ON`，数据库外键级联在本地不生效（既有现状，本期不修复，PRD O-8）；上述外键规则以 MySQL/启用外键时为设计语义。

### 3.4 权限种子数据规则

- 权限编码清单见 PRD 3.4，共 48 条；`user:update` 为 V1 预留编码，保留。
- 默认角色权限（PRD 3.5）：`admin` 拥有全部 48 条；`operator` 拥有业务模块（agent/provider/model/prompt/knowledge/tool）全部动作级权限 + 系统管理只读（`user:list`、`role:list`、`permission:list`）。
- 升级语义：补齐缺失权限记录；`admin` 始终同步全部权限；`operator` 每次补齐缺失默认权限；其他自定义角色权限不变；不删除管理员手动添加的额外权限；重复执行不重复绑定。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 权限编码集中定义与幂等种子升级

**Files:**
- Create: `src/core/permissions.py`（48 条权限定义常量 + 通配/匹配辅助）
- Modify: `init_data.py`（`PERM_DEFS` 与角色授权逻辑改为引用集中定义，幂等补齐）
- Create: `seed_permissions.py`（async 幂等权限种子/补齐入口，复用 `src/core/permissions.py`，供 `bootstrap_db.py` 子进程调用）
- Modify: `bootstrap_db.py`（保持仅标准库约束：已有库各分支通过 `run("seed_permissions.py")` 子进程调用幂等补齐逻辑，不直接 import SQLAlchemy）

**Interfaces:**
- Produces: 48 条权限定义数据（编码 `模块:动作`、名称、描述，含 6 个 `模块:*` 通配）；供后续任务与测试引用的权限编码常量；`ensure_permissions` 类幂等补齐能力（`init_data.py` 直接调用；`seed_permissions.py` 作为 async 入口供 `bootstrap_db.py` 子进程调用，保持 bootstrap 仅依赖标准库）。

- [ ] Step 1: 编写测试 `test/test_permission_seed.py`：断言权限定义数量为 48（42 动作 + 6 通配）且编码唯一；断言 `admin` 得到全部权限、`operator` 得到 3.5 规定的默认权限集合；断言连续执行两次种子逻辑后权限记录数与关联数不变；编写入口级自动化用例（使用临时 SQLite 文件 / 可注入调用），覆盖 `init_data.py` 与 `bootstrap_db.py` 两个入口（bootstrap 经 `seed_permissions.py` 子进程）以及“已有库缺 `alembic_version` 表”分支，断言每种场景均得到 48 条权限、`admin`/`operator` 默认授权正确、重复执行幂等、自定义角色及手动额外授权未被改动（AC-BE-10）。
- [ ] Step 2: 运行 `pytest test/test_permission_seed.py -v`，确认失败（当前无集中定义与补齐逻辑）。
- [ ] Step 3: 按 PRD 3.4 在 `src/core/permissions.py` 定义全部 48 条权限；实现模块通配匹配与精确匹配辅助函数；在 `init_data.py` 调用幂等补齐；新增 `seed_permissions.py` 作为 async 入口，并在 `bootstrap_db.py` 各已有库分支（含缺少 `alembic_version` 表分支）通过 `run("seed_permissions.py")` 子进程调用（保持 `bootstrap_db.py` 仅依赖标准库）。
- [ ] Step 4: 运行 `pytest test/test_permission_seed.py -v`，确认通过。
- [ ] Step 5: 在自动化用例之外，再分别对“全新库、已有库、已有库缺 alembic_version”三种场景实际执行初始化/升级脚本各两次，人工核对 `permissions` 表 48 行无重复、`role_permissions` 无重复、自定义角色授权未被改动。
- [ ] Step 6: 按用户指定的 commit message 提交并推送（`rongchuang-review-commit-push` 流程）。

### Task 2: 统一 401 归一化与 `require_permission` 权限依赖

**Files:**
- Modify: `src/utils/jwt_utils.py`（`oauth2_scheme = OAuth2PasswordBearer(..., auto_error=False)`）
- Modify: `src/core/deps.py`（`get_current_user` 显式处理缺失/非法凭证；新增 `require_permission(permission_code: str)`）
- Test: `test/test_rbac_permissions.py`

**Interfaces:**
- Consumes: Task 1 的权限定义与匹配辅助；`get_current_user` 已加载当前用户。
- Produces: `require_permission(permission_code: str)` 依赖工厂，校验通过返回当前 `User`，失败抛 `BizException(code=403, message="无权限执行此操作")`；`get_current_user` 对缺失/非 Bearer 凭证、无效/过期 token、用户不存在、禁用用户统一抛 `BizException(code=401, message="未登录或 token 已过期")`（禁用文案沿用现状）；403 时记录 warning 日志。有效权限聚合**直接复用 `get_current_user` 已加载的 `user.roles` 与各角色的 `permissions`**（现有 `lazy="selectin"` 预加载：用户主查询之外的权限相关额外查询为角色、权限 2 条关联查询，满足 NFR-03 额外查询 ≤ 2 次，且不随角色数量增长）；`require_permission` 中不再新增聚合查询、不逐角色懒加载、不读 JWT 内权限、不缓存。`require_permission` 返回的依赖函数带可识别标记（如 `_require_permission = True`、`_permission_code = permission_code`），供 Task 4 覆盖测试扫描 `route.dependant.dependencies` 识别。

- [ ] Step 1: 编写测试（`test/test_rbac_permissions.py` 等）：无登录请求受保护接口 → `{code:401}` 且 HTTP 200；无效/过期 token → `code=401`；`is_superuser=true` 放行；拥有精确权限放行；拥有 `模块:*` 放行；拥有 `agent:list` 访问 `agent:create` 返回 403；跨模块访问返回 403；调整角色权限后同一用户下一请求立即按新权限判定；用 SQLAlchemy 事件监听/查询计数夹具断言单次受保护请求的权限校验**额外查询 ≤ 2 次**（基线：用户主查询之外的角色、权限 2 条关联查询，且不随角色数量增加）。
- [ ] Step 2: 运行 `pytest test/test_rbac_permissions.py -v`，确认失败。
- [ ] Step 3: 在 `src/utils/jwt_utils.py` 调整 `oauth2_scheme`；在 `src/core/deps.py` 实现 401 归一化与 `require_permission`（直接遍历 `get_current_user` 已预加载的 `user.roles` → `role.permissions` 计算有效权限，不新增聚合查询、不逐角色懒加载，不读 JWT 内权限、不缓存；403 记录 warning 日志）。
- [ ] Step 4: 运行 `pytest test/test_rbac_permissions.py -v`，确认通过（含额外查询次数断言 ≤ 2）；再运行既有 `test/test_jwt.py` 中 `test_encode_jwt`、`test_verify_jwt` 确认未回归（`test_my_token` 属既有历史失败，不纳入验收）。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 3: （协作项）`GET /api/v1/users/me` 扩展任务归属说明

**Files:**
- 由 `user-plan.md` Task 2 实施：`src/modules/user/schema.py`、`src/modules/user/service.py`、`src/modules/user/api.py`、`test/test_users_me.py`
- 本计划**不重复实现**该任务，仅做验收。

**Interfaces:**
- Consumes: 本计划 Task 2 的 401 归一化与 `get_current_user`。
- Produces: `GET /api/v1/users/me` 仅需登录，响应含 `is_superuser`、`roles`、`permissions`（与 PRD 6.1 一致）；作为 Task 5 前端权限加载的数据来源。

- [ ] Step 1: 由 `user-plan.md` Task 2 实现 `/users/me` 扩展（本计划不重复修改代码）。
- [ ] Step 2: 运行 `pytest test/test_users_me.py -v` 确认通过（对应 AC-BE-07），再进入 Task 5。

### Task 4: 路由权限声明覆盖与权限编码一致性测试（共用测试）

**Files:**
- Test: `test/test_route_permission_coverage.py`
- 说明：72 个受保护接口的 `require_permission` 声明由 9 个模块计划各自的 Task 1 实施（`user/role/permission/provider/model/prompt/knowledge/tool/agent-plan.md`），本计划**不重复修改各 `api.py`**，只拥有覆盖测试与统一验收。

**Interfaces:**
- Consumes: Task 1 权限清单、Task 2 `require_permission`、各模块计划 Task 1 的接口权限声明。
- Produces: 76 个 `/api/v1` 路由中 72 个声明权限、4 个为公开/仅登录；与 PRD 4.3.2 映射逐条一致。

- [ ] Step 1: 编写覆盖测试：遍历 FastAPI `app.routes` 中全部 `/api/v1` 路由，公开白名单（`/auth/login`、`/captcha` GET/POST）与 `/users/me` 之外，每个路由的依赖中必须包含带 `_require_permission = True` 标记的 `require_permission` 依赖（扫描 `route.dependant.dependencies` 的 `call` 属性）；再校验所有声明的权限编码均存在于 Task 1 的 48 条清单中（对照 PRD 4.3.2 逐模块核对 72 个接口的权限编码）。
- [ ] Step 2: 运行 `pytest test/test_route_permission_coverage.py -v`，预期在模块计划 Task 1 完成前失败（用于证明测试有效）。
- [ ] Step 3: 待各模块计划 Task 1（72 个接口权限声明）全部完成后，运行 `pytest test/test_route_permission_coverage.py -v`，确认通过；如需修正，反馈给对应模块计划处理。
- [ ] Step 4: 运行 `pytest test/test_rbac_permissions.py test/test_users_me.py -v` 确认全部通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 5: 前端权限上下文、权限加载与 401/403 分流

**Files:**
- Modify: `app/src/services/api/client.ts`（识别业务码 401/403；401 清 token 与用户缓存并跳 `/login`；403 抛出无权限错误/提示，保留登录态）
- Modify: `app/src/services/api/system.ts`（`getCurrentUser` 返回类型增加 `is_superuser`、`roles`、`permissions`）
- Modify: `app/src/services/mock/auth.ts`（Mock 模式返回超管身份：`is_superuser=true`、`permissions=["*"]`）
- Create: `app/src/contexts/AuthContext.tsx`（保存 `currentUser`、权限列表；登录后与刷新时加载 `/users/me`）
- Create: `app/src/hooks/usePermission.ts`（`hasPermission(code)`：超管→放行；含 `*`→放行；精确匹配；`模块:*` 通配）
- Modify: `app/src/components/AuthGuard.tsx`（未登录跳 `/login`；加载失败/401 处理）

**Interfaces:**
- Consumes: Task 3 的 `/users/me` 响应结构。
- Produces: `hasPermission(code: string): boolean`（与 PRD 3.3 匹配规则一致）、全局 `currentUser`/权限状态、统一的 401/403 处理行为。

- [ ] Step 1: 为前端权限判断与网络层处理编写验收用例（人工/组件测试方式，见 PRD AC-FE-03、AC-FE-04、AC-FE-05）：超管、精确编码、`模块:*` 三种放行；未知编码拒绝；Mock 模式全放行；401 跳转登录；403 不跳转。
- [ ] Step 2: 实现权限上下文与 `hasPermission`；登录成功和刷新时调用 `/users/me` 加载权限；Mock 模式按超管处理。
- [ ] Step 3: 修改 `apiClient` 的 401/403 分流；修改 `AuthGuard` 与登录页/退出登录联动（退出清除 token 与用户缓存）。
- [ ] Step 4: 自查：本次修改/新增文件不引入新的 TypeScript / ESLint 错误（全量既有历史错误按 4.5 B-01 不纳入）。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 6: 前端公共布局、路由守卫、无权限页与 RBAC 状态原型

**Files:**
- Modify: `app/src/layouts/DashboardLayout.tsx`（按 PRD 4.3.3 表 1 过滤菜单；系统管理分组始终可见）
- Modify: `app/src/App.tsx`（按表 2 对页面路由加权限校验；表 2 中 `+` 表示同时具备）
- Create: `app/src/components/NoPermission.tsx`（无权限提示页：不跳登录、不清登录态）
- Create: `docs/ui/v11_rbac_states.html`（RBAC 权限状态增量静态原型：无权限菜单隐藏、无权限页、403 提示、按钮隐藏）
- 说明：各业务页面内部的操作按钮权限由各模块计划实施（`user/role/permission/provider/model/prompt/knowledge/tool/agent-plan.md`），本计划不重复修改业务页面。

**Interfaces:**
- Consumes: `usePermission`/`hasPermission`（Task 5）。
- Produces: 菜单/路由两级公共权限控制与无权限页组件，逐项对应 PRD 4.3.3 表 1/表 2；组合权限按 `+` 同时校验（编辑页 `模块:list`+`模块:update`；模型创建/编辑另需 `provider:list`；用户分配角色需 `user:assign`+`role:list`；角色分配权限需 `role:assign`+`permission:list`）；页面按钮由模块计划负责（表 3）。

- [ ] Step 1: 按 PRD 表 1/表 2 列出逐菜单、逐路由验收清单（覆盖 AC-FE-01、AC-FE-02）；并向各模块计划确认表 3 按钮权限任务归属（不重复实现）。
- [ ] Step 2: 改造侧边栏菜单与路由守卫：无权限隐藏菜单、无权限路由渲染 `NoPermission`、未登录仍跳 `/login`。
- [ ] Step 3: 产出 `docs/ui/v11_rbac_states.html` 静态原型（HTML + CSS + JavaScript，可用浏览器直接打开），展示无权限菜单隐藏态、无权限页面、403 提示与按钮隐藏态。
- [ ] Step 4: 用无权限账号手工验证：菜单不显示、直访 URL 显示无权限页、接口 403 提示不崩溃；用超级管理员账号回归全部页面可见可用。
- [ ] Step 5: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 7: 后端全量回归与文档收尾

**Files:**
- Modify: `docs/prd/PROJECT_SPEC_V2.md`（如实现中有补充说明则同步；不改变已批准范围）
- Test: `test/test_rbac_permissions.py`、`test/test_users_me.py`、`test/test_route_permission_coverage.py`、`test/test_permission_seed.py`

**Interfaces:**
- Consumes: Task 1～6 的产出，以及各模块计划（`user/role/permission/provider/model/prompt/knowledge/tool/agent-plan.md`）完成的接口权限声明与页面按钮权限实现。
- Produces: 满足 PRD 第 8 节 AC-BE-01～AC-BE-12 的可验证结果；现有功能回归通过（AC-REG-01、AC-REG-02）。

- [ ] Step 1: 运行新增测试 `pytest test/test_rbac_permissions.py test/test_users_me.py test/test_route_permission_coverage.py test/test_permission_seed.py -v`，确认全部通过。
- [ ] Step 2: 运行既有测试 `pytest -q`，核对结果与基线一致（仅 4.5 B-02 列出的历史失败项失败，其余通过）。
- [ ] Step 3: 启动后端（`uvicorn src.main:app --port 8080`）与前端（`cd app && npm.cmd run dev`），按 PRD 4.3.4 的 5 个验收场景与 AC-REG-01～03 手工回归。
- [ ] Step 4: 核对 4.3.2 映射表 72 个需权限接口的权限编码与实现一致（可用路由覆盖测试输出逐项核对）。
- [ ] Step 5: 按用户指定的 commit message 提交并推送。
