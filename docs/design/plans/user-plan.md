# 用户管理模块实施计划（user-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让用户管理模块（用户 CRUD、分配角色、当前用户接口）在现有功能上接入 RBAC 权限校验，并将 `GET /api/v1/users/me` 扩展为返回当前用户的角色与权限编码，支撑前端权限控制。

**Architecture:** 前后端分离。后端沿用 `user` 模块五件套（`model.py`/`schema.py`/`repository.py`/`service.py`/`api.py`），路由层通过 `Depends(require_permission("user:xxx"))` 声明权限；`/users/me` 仅需登录，返回扩展的用户信息与有效权限。前端 `/system/users` 页面调用 `apiSystemService` 的用户接口，界面按用户模块各动作编码（`user:create`/`user:delete`/`user:assign` 等）与 `role:list` 控制按钮与弹窗。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；bcrypt 密码哈希；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.4 权限编码清单、3.5 默认角色权限、4.3.1 后端权限校验、4.3.2 用户接口映射、4.3.3 前端权限控制、6.1 `/users/me` 响应结构、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 权限编码格式 `模块:动作`；用户模块编码为 `user:list`、`user:create`、`user:update`（预留，当前无对应接口）、`user:delete`、`user:assign`。
- 所有响应统一 `ResponseSchema`；分页使用 `PageResult{items,total,page,page_size}`；业务错误用 `BizException(code, message)`（HTTP 200 + 业务码）；权限拒绝 `code=403, message="无权限执行此操作"`；未登录/失效 `code=401`。
- 本期不新增或修改用户相关表结构（`users`、`user_roles` 保持不变）；不新增数据级/组织架构权限。
- `GET /api/v1/users/me` 仅需登录，不需要权限编码；其余 `/users` 接口全部需要权限声明。
- 本计划只产出文档，不编写源码；实现阶段遵守分层与类型提示规范。
- 已知现状（本地 SQLite 外键）：`src/infra/database.py` 未启用 SQLite `PRAGMA foreign_keys=ON`，SQLite 默认不执行 `ON DELETE CASCADE / SET NULL`；依赖数据库外键的级联/置空在本地不生效（既有行为，本期不修复，PRD O-8）；相关验证按现状记录，ER 外键语义以 MySQL/启用外键时为设计标准。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **`/users/me` 的访问与返回**：任意已登录用户（哪怕没有任何角色/权限）都能访问 `/users/me`，返回 `roles: []`、`permissions: []`、`is_superuser: false`，不应因缺少某权限而 403。
2. **分配角色接口的权限边界**：无 `user:assign` 的用户调用 `PUT /users/{id}/roles` 返回 403，目标用户的角色不被修改；仅有 `user:assign` 但无 `role:list` 时前端按钮隐藏（组合权限）。
3. **越权删除/创建**：无 `user:delete` 调用 `DELETE /users/{id}` 返回 403 且用户仍存在；无 `user:create` 调用 `POST /users` 返回 403。
4. **敏感字段不泄露**：任何用户响应（`UserRead`、`UserWithRolesRead`、`CurrentUserRead`）不得返回 `hashed_password`。
5. **权限实时生效**：给用户分配或移除角色后，该用户下一次请求 `/users/me` 或受保护接口立即反映最新权限，无需重新登录。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/user/` 已有 `User` 模型与 `UserCreate`/`UserRead`/`UserWithRolesRead`/`UserAssignRoles` 等 Schema；`UserRepository` 继承 `BaseRepository`，`UserService` 负责创建（bcrypt 哈希）、分页搜索、分配角色、删除等；`api.py` 已有 8 个路由，仅 `/users/me` 使用了 `get_current_user`。前端 `app/src/pages/system/Users.tsx` 已对接真实后端用户 CRUD、分页搜索与分配角色；`app/src/services/api/system.ts` 定义了 `BackendUser`/`BackendRole` 等类型与接口方法。

本期范围（PRD 4.3.2 用户接口表、4.3.3 前端权限、6.1 `/users/me`）：为 7 个 `/users` 接口声明权限；扩展 `/users/me` 响应；前端用户页面按钮按权限显隐（新建/删除/分配角色）；补测试与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 用户路由 | 8 个路由：创建、分页搜索、`/me`、详情、列表、分配角色、查询用户角色列表、删除；逐个声明权限 | `src/modules/user/api.py` |
| 后端-服务 | `UserService` | 创建用户（哈希密码）、列表/搜索、分配角色、删除、查询角色；`/users/me` 聚合角色与权限编码 | `src/modules/user/service.py` |
| 后端-仓储 | `UserRepository` | 按用户名查询、通用 CRUD、分页搜索；角色关系 `selectin` 加载 | `src/modules/user/repository.py` |
| 后端-模型 | `User` ORM | `users` 表映射；`roles` 多对多关系 | `src/modules/user/model.py` |
| 后端-Schema | 请求/响应模型 | `UserCreate`、`UserRead`、`UserWithRolesRead`、`UserAssignRoles`；扩展 `CurrentUserRead` | `src/modules/user/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权模块提供的依赖工厂 | `src/core/deps.py` |
| 前端-页面 | 用户管理页 | 用户列表、搜索、分页、创建弹窗、删除确认、分配角色弹窗；按钮按权限显隐 | `app/src/pages/system/Users.tsx` |
| 前端-服务 | 系统服务 | `apiSystemService` 用户相关方法（搜索列表、创建、删除、分配角色、用户详情、当前用户）及类型 | `app/src/services/api/system.ts`、`app/src/services/system.ts` |
| 前端-路由/菜单 | 系统管理入口 | `/system/users` 路由与菜单需 `user:list` | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| POST | `/users` | 创建用户 | `user:create` |
| GET | `/users/search` | 分页搜索用户 | `user:list` |
| GET | `/users/me` | 获取当前登录用户信息（含角色与权限） | 仅登录 |
| GET | `/users/{user_id}` | 用户详情（含角色） | `user:list` |
| GET | `/users` | 用户列表 | `user:list` |
| PUT | `/users/{user_id}/roles` | 给用户分配角色 | `user:assign` |
| GET | `/users/{user_id}/roles` | 查看用户的角色列表 | `user:list` |
| DELETE | `/users/{user_id}` | 删除用户 | `user:delete` |

### 1.4 关键流程

1. **创建用户**：管理员在 `/system/users` 点击新建 → 填写 `username`、`email`、`password` → 前端 `POST /users` → 路由校验 `user:create` → `UserService` 校验用户名/邮箱唯一、bcrypt 哈希密码、写 `users` → 返回 `UserRead`。
2. **用户列表/搜索**：进入页面 → `GET /users/search?page&page_size&keyword` → 校验 `user:list` → `UserRepository` 分页模糊搜索 → 返回 `PageResult<UserRead>`。
3. **查看详情与角色**：点击分配角色 → 前端调用 `GET /users/{id}`（`user:list`）与 `GET /roles/`（需 `role:list`）→ 弹窗勾选角色 → `PUT /users/{id}/roles`（`user:assign`）→ `UserService.assign_roles` 替换用户角色关联。
4. **删除用户**：确认对话框 → `DELETE /users/{id}`（`user:delete`）→ `UserService.delete_user` → 返回成功/失败。
5. **当前用户**：前端登录后/刷新时调用 `GET /users/me`（仅登录）→ `UserService` 读取当前用户及其角色权限并集 → 返回 `CurrentUserRead`（见 3.3 字段说明）→ 前端权限上下文使用。

### 1.5 本期改动点

- 7 个受保护 `/users` 接口添加 `require_permission(...)` 依赖（`/users/me` 仅需登录）。
- `UserService`/Schema 新增 `/users/me` 权限聚合输出（`is_superuser`、`roles`、`permissions`）。
- 前端用户管理页按钮/弹窗权限显隐（创建 → `user:create`；删除 → `user:delete`；分配角色 → `user:assign` + `role:list`；页面菜单/路由 → `user:list`）。
- 路由覆盖测试与用户接口权限测试。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 用户管理 | `/system/users` | `user:list` | 用户列表、搜索、分页、创建用户、删除用户、分配角色 | `docs/ui/v9_system.html`（系统管理原型） |

### 2.2 布局与组件

- **页面头部**：标题“用户管理”、搜索框（按用户名/邮箱关键词，输入变化即时触发搜索并重置页码，按页面现有实现）、按权限显示的“新建用户”按钮（`user:create`）。
- **用户表格**：列包含用户名、邮箱、状态（启用/禁用徽标）、角色（可选展示）、操作列；行操作：分配角色（`user:assign` + `role:list`）、删除（`user:delete`，二次确认弹窗）；表格底部 `Pagination` 组件（`page`、`pageSize=5`、`total`）。
- **创建用户弹窗**：字段 `username`、`email`、`password`；提交按钮 loading 态；校验错误（重复用户名/邮箱、必填）在弹窗内展示。
- **分配角色弹窗**：角色多选/复选列表（来自 `GET /roles/`，需要 `role:list`）；已选角色回填需要读取用户详情（`user:list`）；确认后调用 `PUT /users/{id}/roles`。
- **删除确认弹窗**：显示目标用户名与影响提示，确认按钮为红色危险样式。
- **无权限态**：无 `user:list` 时该页面路由显示无权限页；无操作权限时对应按钮隐藏（不显示禁用按钮，降低误操作）；接口返回 403 时页面内提示“无权限执行此操作”并可继续浏览列表。

### 2.3 交互与状态

- 搜索：关键词变化后重置到第 1 页并重新请求；请求期间表格 loading；空数据显示空态提示。
- 分页：切换页码/每页条数（当前 `PAGE_SIZE=5`）重新请求。
- 创建/分配角色成功：关闭弹窗、刷新列表或回填状态、给出成功提示；失败：展示接口错误消息（如用户名已存在）。
- 删除成功：刷新当前页（若当前页删空则回退上一页）。
- 权限变更后刷新页面：菜单、按钮、弹窗依赖项按最新权限更新。
- 跨模块组合权限：分配角色按钮必须同时具备 `user:assign` 与 `role:list`，缺少任一时不显示按钮。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 侧边栏“系统管理 → 用户管理”、路由 `/system/users` | `user:list` |
| “新建用户”按钮、创建弹窗 | `user:create` |
| “删除”按钮 | `user:delete` |
| “分配角色”按钮、分配角色弹窗 | `user:assign` + `role:list` |
| 用户列表/搜索/详情/用户角色查询 | `user:list` |

---

## 3. 数据库设计

> 本期不修改表结构；用户模块涉及 `users` 与 `user_roles`（以及 `roles` 关系），以下为现有模型的概念模型与物理模型。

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
        +assign_roles(role_ids) void
    }

    class Role {
        +int id
        +string code
        +string name
        +string description
        +permissions() list~Permission~
    }

    class Permission {
        +int id
        +string code
        +string name
        +string description
    }

    class CurrentUserRead {
        <<response>>
        +int id
        +string username
        +string email
        +bool is_active
        +bool is_superuser
        +list~RoleBrief~ roles
        +list~string~ permissions
    }

    User "0..*" -- "0..*" Role : user_roles
    Role "0..*" -- "0..*" Permission : role_permissions
    User ..> CurrentUserRead : /users/me 输出
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    USERS ||--o{ USER_ROLES : "user_id (CASCADE)"
    ROLES ||--o{ USER_ROLES : "role_id (CASCADE)"
    ROLES ||--o{ ROLE_PERMISSIONS : "role_id (CASCADE)"
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : "permission_id (CASCADE)"

    USERS {
        bigint id PK "自增主键"
        varchar username UK "用户名；最大50；唯一+索引"
        varchar email UK "邮箱；最大100；唯一+索引"
        varchar hashed_password "bcrypt 哈希；最大255"
        boolean is_active "是否启用；默认 true"
        boolean is_superuser "是否超级管理员；默认 false"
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

    USER_ROLES {
        bigint user_id PK, FK "→ users.id ON DELETE CASCADE"
        bigint role_id PK, FK "→ roles.id ON DELETE CASCADE"
    }

    PERMISSIONS {
        bigint id PK
        varchar code UK "权限编码；最大100"
        varchar name "权限名称；最大100"
        varchar description "权限描述；最大200，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    ROLE_PERMISSIONS {
        bigint role_id PK, FK "→ roles.id ON DELETE CASCADE"
        bigint permission_id PK, FK "→ permissions.id ON DELETE CASCADE"
    }
```

### 3.3 `/users/me` 响应结构（PRD 6.1）

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | int | 用户 ID |
| `username` | string | 用户名 |
| `email` | string | 邮箱 |
| `is_active` | bool | 是否启用 |
| `is_superuser` | bool | 是否超级管理员；`true` 时前端视为拥有全部权限 |
| `roles` | array | 角色简要信息：`{id, code, name}` |
| `permissions` | string[] | 用户所有角色关联权限编码的去重并集，按字典序排序；超级管理员也返回其角色权限并集，不返回伪编码 `*` |

> 敏感字段约束：响应不得包含 `hashed_password`。

### 3.4 约束与索引

- `users.username` 唯一 + 索引；`users.email` 唯一 + 索引（`UserService` 创建用户时需校验重复并返回业务错误）。
- `user_roles` 复合主键 `(user_id, role_id)` 天然防重复；`assign_roles` 采用替换语义按现有实现保持。
- 外键约束：设计上删除用户时 `user_roles` 关联随 `ON DELETE CASCADE` 清理；但本地 SQLite 未启用 `PRAGMA foreign_keys=ON` 且 `UserService.delete_user` 走批量 `delete_by_id`，关联清理不生效（既有行为，本期不修复，PRD O-8）；ER 外键规则以 MySQL/启用外键时为设计语义。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 用户模块接口权限声明

**Files:**
- Modify: `src/modules/user/api.py`
- Test: `test/test_route_permission_coverage.py`（与 `rbac-plan.md` Task 4 共用）、`test/test_user_permissions.py`（新增）

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`，由 `rbac-plan.md` Task 2 提供）。
- Produces: 7 个 `/users` 受保护路由按 1.3 表声明权限；`/users/me` 保持仅需登录（使用 `get_current_user`）。

- [ ] Step 1: 编写测试：无权限用户调用创建/删除/分配角色/列表接口分别返回 403；拥有对应权限的用户可正常调用；`/users/me` 无权限编码也可访问。
- [ ] Step 2: 运行 `pytest test/test_user_permissions.py -v`，确认失败（当前未声明权限）。
- [ ] Step 3: 按 1.3 表为 7 个接口添加 `require_permission` 依赖；`/users/me` 保留仅登录。
- [ ] Step 4: 运行 `pytest test/test_user_permissions.py -v` 与 `pytest test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 2: 扩展 `/users/me` 返回角色与权限编码

**Files:**
- Modify: `src/modules/user/schema.py`（新增 `CurrentUserRead`、`RoleBrief` 或等价结构）
- Modify: `src/modules/user/service.py`（聚合用户角色与权限编码）
- Modify: `src/modules/user/api.py`（`/users/me` 使用新 Schema 返回）
- Test: `test/test_users_me.py`

**Interfaces:**
- Consumes: `User.roles` / `Role.permissions` 关系、`get_current_user`。
- Produces: `GET /api/v1/users/me` 响应 `data` 字段符合 3.3 表；`permissions` 去重并按字典序排序；`roles` 仅含 `id`、`code`、`name`。

- [ ] Step 1: 编写测试：普通用户返回其权限并集且去重排序；无角色用户返回空数组；`is_superuser=true` 用户 `is_superuser` 为 true 且不返回 `*`；未登录返回 `code=401`。
- [ ] Step 2: 运行 `pytest test/test_users_me.py -v`，确认失败。
- [ ] Step 3: 实现 Schema 与 Service 聚合逻辑并更新路由响应模型。
- [ ] Step 4: 运行 `pytest test/test_users_me.py -v`，确认通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 3: 前端用户管理页权限控制

**Files:**
- Modify: `app/src/pages/system/Users.tsx`
- Verify: `app/src/services/api/system.ts`（`getCurrentUser` 返回类型由 `rbac-plan.md` Task 5 扩展）；Verify/Modify: `app/src/services/system.ts`（仅维护本模块用户相关类型，不重复修改 `getCurrentUser` 类型）
- Verify/Modify: `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx`（`user:list` 路由/菜单由 `rbac-plan.md` Task 6 统一接入）

**Interfaces:**
- Consumes: `hasPermission(code)`（`rbac-plan.md` Task 5）。
- Produces: 用户页按钮显隐：新建 → `user:create`；删除 → `user:delete`；分配角色 → `user:assign` + `role:list`；页面内搜索/列表按现状走 `user:list`。

- [ ] Step 1: 按 2.4 表列出验收清单（含无权限隐藏、组合权限隐藏、403 提示不崩溃）。
- [ ] Step 2: 实现按钮与弹窗权限判断；确保无 `user:create` 时不渲染创建入口，无 `user:delete` 时不渲染删除入口，无 `user:assign`+`role:list` 时不渲染分配角色入口。
- [ ] Step 3: 手工验证：有权限管理员可完成列表/搜索/分页/创建/删除/分配角色；无权限用户按钮不可见、直访 `/system/users` 显示无权限页。
- [ ] Step 4: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 4: 用户模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 4.3.2 用户映射、6.1 `/users/me`、8 验收标准

**Interfaces:**
- Consumes: Task 1～3 产出。
- Produces: AC-BE-07（`/users/me` 字段）、AC-BE-08/09（路由覆盖/编码一致性）、AC-REG-01（用户 CRUD 行为与 V1 一致）验证通过。

- [ ] Step 1: 运行 `pytest test/test_user_permissions.py test/test_users_me.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归用户管理页面全部操作及无权限场景。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
