# 角色管理模块实施计划（role-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让角色管理模块（角色 CRUD、给角色分配权限）接入 RBAC 权限校验，并与前端角色管理页面（含权限分配弹窗）权限控制联动。

**Architecture:** 前后端分离。后端 `role` 模块沿用五件套分层（`api.py` → `RoleService` → `RoleRepository` → `Role`/`Permission` 模型），路由层通过 `Depends(require_permission("role:xxx"))` 声明权限；角色-权限为多对多关系（`role_permissions`），分配权限采用整表替换语义。前端 `/system/roles` 页面调用 `apiSystemService` 的角色与权限接口，按钮按角色模块各动作编码（`role:create`/`role:update`/`role:delete`/`role:assign`）与 `permission:list` 组合权限控制。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.4 权限编码清单、3.5 默认角色权限、4.3.2 角色接口映射、4.3.3 前端权限控制、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md` 3.6 数据库模型关系。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 角色模块权限编码：`role:list`、`role:create`、`role:update`、`role:delete`、`role:assign`（给角色分配权限）。
- 统一响应 `ResponseSchema`；分页 `PageResult`；业务错误 `BizException(code, message)`；权限拒绝 `code=403, message="无权限执行此操作"`；未登录 `code=401`。
- 本期不修改 `roles`、`role_permissions` 表结构；不删除初始系统角色 `admin`/`operator`（按现有服务逻辑处理）。
- 本计划只产出文档，不编写源码；实现阶段遵循分层与类型提示规范。
- 已知现状（本地 SQLite 外键）：`src/infra/database.py` 未启用 SQLite `PRAGMA foreign_keys=ON`，SQLite 默认不执行 `ON DELETE CASCADE / SET NULL`；依赖数据库外键的级联/置空在本地不生效（既有行为，本期不修复，PRD O-8）；相关验证按现状记录，ER 外键语义以 MySQL/启用外键时为设计标准。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **给角色分配权限的越权**：无 `role:assign` 调用 `PUT /roles/{id}/permissions` 返回 403，角色权限保持不变；有 `role:assign` 但缺 `permission:list` 时前端“分配权限”入口隐藏。
2. **模块通配与角色权限变更**：给角色分配 `agent:*` 后该角色用户可访问 Agent 全部动作；给角色分配 `agent:list` 后仍不能访问 `agent:create`；权限变更后该角色用户下一次请求立即生效。
3. **角色 CRUD 权限**：无 `role:create`/`role:update`/`role:delete` 对相应接口返回 403；拥有 `role:list` 仅能查询列表/详情。
4. **不存在的角色/权限 ID（既有行为）**：`GET`/`PUT`/分配权限接口对不存在的角色按既有行为抛业务错误；`DELETE /roles/{id}` 现有 `delete_role` 直接 `delete_by_id`，删除不存在角色返回成功（既有行为/缺陷，本期记录不修复）；`assign_permissions` 传入不存在权限 ID 的既有行为通过测试记录（不要求本期修复）。
5. **角色被删除的关联清理（既有行为）**：设计上删除角色后 `user_roles`、`role_permissions` 关联随外键级联清理；但本地 SQLite 未启用外键且 `delete_role` 走批量 `delete_by_id`，关联清理不生效（既有行为，本期不修复）；测试按现状记录，不将级联清理作为必过断言。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/role/` 已实现角色 CRUD、分页搜索、给角色分配权限（`assign_permissions`）、角色列表/详情（返回嵌套 `permissions`）；`Role` 模型与 `Permission` 模型通过 `role_permissions` 多对多关联；`user_roles` 维护用户与角色关联。前端 `app/src/pages/system/Roles.tsx` 已对接真实后端角色 CRUD 与分配权限，分配权限弹窗调用 `GET /permissions/` 加载全部权限。

本期范围（PRD 4.3.2 角色接口表、4.3.3 前端权限）：为 7 个 `/roles` 接口声明权限；前端角色管理页按钮与弹窗按权限显隐；补测试与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 角色路由 | 7 个路由：分页搜索、创建、详情、列表、更新、删除、分配权限；逐个声明权限 | `src/modules/role/api.py` |
| 后端-服务 | `RoleService` | 角色 CRUD、`assign_permissions`（校验权限 ID 后整表替换 `role.permissions`） | `src/modules/role/service.py` |
| 后端-仓储 | `RoleRepository` / `PermissionRepository` | 角色通用查询；按 ID 批量查询权限 | `src/modules/role/repository.py`、`src/modules/permission/repository.py` |
| 后端-模型 | `Role`、`role_permissions`、`user_roles` | 角色与权限、用户的 M:N 关联 | `src/modules/role/model.py` |
| 后端-Schema | 请求/响应模型 | `RoleCreate`、`RoleUpdate`、`RoleRead`（含 `permissions`）、`RoleAssignPermissions` | `src/modules/role/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权依赖工厂 | `src/core/deps.py` |
| 前端-页面 | 角色管理页 | 角色列表、搜索、分页、创建/编辑/删除、分配权限弹窗 | `app/src/pages/system/Roles.tsx` |
| 前端-服务 | 系统服务 | `apiSystemService` 角色相关方法（搜索/列表、创建、更新、删除、分配权限、获取权限） | `app/src/services/api/system.ts`、`app/src/services/system.ts` |
| 前端-路由/菜单 | 系统管理入口 | `/system/roles` 路由与菜单需 `role:list` | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| GET | `/roles/search` | 分页搜索角色 | `role:list` |
| POST | `/roles` | 创建角色 | `role:create` |
| GET | `/roles/{role_id}` | 角色详情（含权限） | `role:list` |
| GET | `/roles/` | 角色列表 | `role:list` |
| PUT | `/roles/{role_id}` | 更新角色 | `role:update` |
| DELETE | `/roles/{role_id}` | 删除角色 | `role:delete` |
| PUT | `/roles/{role_id}/permissions` | 给角色分配权限 | `role:assign` |

### 1.4 关键流程

1. **角色列表/搜索**：进入 `/system/roles` → `GET /roles/search?page&page_size&keyword`（`role:list`）→ 分页返回 `RoleRead`（含权限列表）。
2. **新建/编辑角色**：点击新建/编辑 → 弹窗填写 `code`（新建时）、`name`、`description` → `POST /roles`（`role:create`）或 `PUT /roles/{id}`（`role:update`）→ 返回 `RoleRead`。
3. **分配权限**：点击“分配权限” → 前端调用 `GET /permissions/`（需 `permission:list`）加载权限清单 → 弹窗勾选权限 → `PUT /roles/{id}/permissions`（`role:assign`）→ `RoleService.assign_permissions` 校验权限 ID 数量一致后替换 `role.permissions`。
4. **删除角色**：确认弹窗 → `DELETE /roles/{id}`（`role:delete`）→ 返回成功（关联清理按外键设计；本地 SQLite 现状见 Global Constraints / 3.3 说明）。
5. **权限生效**：角色权限变更后，拥有该角色的用户下一次请求由 `require_permission` 实时查库判定。

### 1.5 本期改动点

- 7 个 `/roles` 接口添加 `require_permission(...)` 依赖。
- 前端角色管理页：新建 → `role:create`；编辑 → `role:update`；删除 → `role:delete`；分配权限 → `role:assign` + `permission:list`；菜单/路由 → `role:list`。
- 补测试：角色权限接口越权/授权、分配权限后用户权限即时生效、前端组合权限显隐。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 角色管理 | `/system/roles` | `role:list` | 角色列表、搜索、分页、新建/编辑/删除、分配权限 | `docs/ui/v9_system.html`（系统管理原型） |

### 2.2 布局与组件

- **页面头部**：标题“角色管理”、搜索框、按权限显示的“新建角色”按钮（`role:create`）。
- **角色表格**：列包含角色编码、角色名称、描述、权限数量/权限标签、操作列；行操作：编辑（`role:update`）、分配权限（`role:assign` + `permission:list`）、删除（`role:delete`，二次确认）。
- **创建/编辑角色弹窗**：`code`（仅创建可填）、`name`、`description`；提交按钮 loading；错误提示（如编码重复）。
- **分配权限弹窗**：权限清单按模块分组/标签展示（来自 `GET /permissions/`，需 `permission:list`）；当前角色已选权限回填；确认后提交权限 ID 列表。
- **分页**：`Pagination` 组件（每页 5 条，沿用页面现有 `PAGE_SIZE`）；搜索时重置页码。
- **无权限态**：无 `role:list` 时 `/system/roles` 显示无权限页；操作按钮按权限隐藏；接口 403 时页面内提示且不崩溃。

### 2.3 交互与状态

- 列表加载/搜索/分页：loading 态、空态提示；搜索关键词变更重置第 1 页。
- 新建/编辑成功：关闭弹窗、刷新列表、成功提示；失败展示后端业务错误消息。
- 分配权限成功：刷新角色列表或角色详情，提示成功；失败保持弹窗并提示。
- 删除角色成功：刷新当前页（页空回退）；后端返回业务错误时提示业务消息（删除不存在角色的既有行为见 Review Focus 4）。
- 权限变更后（如管理员给自己调整权限）：下次请求/刷新页面按最新权限展示菜单与按钮。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 侧边栏“系统管理 → 角色管理”、路由 `/system/roles` | `role:list` |
| “新建角色”按钮、新建弹窗 | `role:create` |
| “编辑”按钮、编辑弹窗 | `role:update` |
| “删除”按钮 | `role:delete` |
| “分配权限”按钮、分配权限弹窗 | `role:assign` + `permission:list` |
| 角色列表/搜索/详情 | `role:list` |

---

## 3. 数据库设计

> 本期不修改表结构；角色模块涉及 `roles`、`role_permissions`，并关联 `permissions` 与 `user_roles`。

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class Role {
        +int id
        +string code
        +string name
        +string description
        +datetime created_at
        +datetime updated_at
        +permissions() list~Permission~
        +assign_permissions(permission_ids) void
    }

    class Permission {
        +int id
        +string code
        +string name
        +string description
        +datetime created_at
        +datetime updated_at
    }

    class User {
        +int id
        +string username
        +string email
        +bool is_active
        +bool is_superuser
        +roles() list~Role~
    }

    class RolePermission {
        <<association>>
        +int role_id
        +int permission_id
    }

    class UserRole {
        <<association>>
        +int user_id
        +int role_id
    }

    Role "0..*" -- "0..*" Permission : role_permissions (RolePermission)
    Role "0..*" -- "0..*" User : user_roles (UserRole)
    Role ..> RolePermission : 授予
    Permission ..> RolePermission : 被包含
    User ..> UserRole : 拥有
    Role ..> UserRole : 被分配
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    ROLES ||--o{ ROLE_PERMISSIONS : "role_id (CASCADE)"
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : "permission_id (CASCADE)"
    ROLES ||--o{ USER_ROLES : "role_id (CASCADE)"
    USERS ||--o{ USER_ROLES : "user_id (CASCADE)"

    ROLES {
        bigint id PK "自增主键"
        varchar code UK "角色编码；最大100；唯一"
        varchar name "角色名称；最大100"
        varchar description "角色描述；最大200，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    PERMISSIONS {
        bigint id PK "自增主键"
        varchar code UK "权限编码；最大100；唯一"
        varchar name "权限名称；最大100"
        varchar description "权限描述；最大200，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    ROLE_PERMISSIONS {
        bigint role_id PK, FK "→ roles.id ON DELETE CASCADE"
        bigint permission_id PK, FK "→ permissions.id ON DELETE CASCADE"
    }

    USER_ROLES {
        bigint user_id PK, FK "→ users.id ON DELETE CASCADE"
        bigint role_id PK, FK "→ roles.id ON DELETE CASCADE"
    }

    USERS {
        bigint id PK
        varchar username UK
        varchar email UK
        varchar hashed_password
        boolean is_active
        boolean is_superuser
        datetime last_login
        datetime created_at
        datetime updated_at
    }
```

### 3.3 字段说明与约束

| 表 | 字段 | 类型/长度 | 约束与说明 |
|---|---|---|---|
| `roles` | `code` | `VARCHAR(100)` | 唯一；角色编码（如 `admin`、`operator`、自定义编码）；创建后不可修改（`RoleUpdate` 仅允许 `name`、`description`） |
| `roles` | `name` | `VARCHAR(100)` | 角色名称 |
| `roles` | `description` | `VARCHAR(200)` | 可空 |
| `role_permissions` | `role_id` + `permission_id` | `BIGINT` | 复合主键防重复；外键 `ON DELETE CASCADE` |
| `user_roles` | `user_id` + `role_id` | `BIGINT` | 复合主键防重复；外键 `ON DELETE CASCADE` |

- `assign_permissions` 采用整表替换：先清空该角色已有 `role_permissions`，再写入新权限集合；若权限 ID 列表中存在不存在的权限，应抛业务错误（现有实现校验数量一致），避免部分写入（事务回滚）。
- 初始角色 `admin`/`operator` 及其默认权限见 PRD 3.5；权限种子升级规则见 `rbac-plan.md` Task 1。
- 查询角色详情/列表返回 `RoleRead`，其中 `permissions` 嵌套 `PermissionRead` 列表。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 角色模块接口权限声明

**Files:**
- Modify: `src/modules/role/api.py`
- Test: `test/test_route_permission_coverage.py`（与 `rbac-plan.md` Task 4 共用）、`test/test_role_permissions.py`（新增）

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`）。
- Produces: 7 个 `/roles` 接口按 1.3 表声明权限；无 `role:list` 不能查询角色，无 `role:assign` 不能分配权限等。

- [ ] Step 1: 编写测试：无权限用户调用搜索/创建/详情/列表/更新/删除/分配权限分别返回 403；具备对应权限时可正常调用。
- [ ] Step 2: 运行 `pytest test/test_role_permissions.py -v`，确认失败。
- [ ] Step 3: 按 1.3 表为 7 个接口添加 `require_permission` 依赖。
- [ ] Step 4: 运行 `pytest test/test_role_permissions.py test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 2: 角色权限变更即时生效验证与既有分配权限行为记录

**Files:**
- Test: `test/test_role_permissions.py`
- Verify: `src/modules/role/service.py`、`src/modules/permission/repository.py`（只验证不改动）

**Interfaces:**
- Consumes: `RoleService.assign_permissions(role_id, permission_ids)`、`require_permission` 的实时查库逻辑（`rbac-plan.md` Task 2）。
- Produces: 分配权限后，拥有该角色的用户下一请求权限立即变化（AC-BE-05 在本模块的验证）；既有分配权限行为（如不存在的权限 ID）通过测试固定并记录。

- [ ] Step 1: 编写测试：角色原拥有 `agent:list`，用户访问 `GET /agents` 通过、访问 `POST /agents` 返回 403；给角色补 `agent:create` 后同一用户下一请求 `POST /agents` 通过；移除后立即返回 403。
- [ ] Step 2: 编写验证测试：`assign_permissions` 传入不存在的权限 ID 的既有行为（返回业务错误且不部分写入等）记录在测试中。
- [ ] Step 3: 运行测试确认现状；若既有行为与预期不符，记录为既有缺陷并另立单处理，**不在本期修复**（本期范围仅 S-1～S-6）。
- [ ] Step 4: 按用户指定的 commit message 提交。

### Task 3: 前端角色管理页权限控制

**Files:**
- Modify: `app/src/pages/system/Roles.tsx`
- Verify/Modify: `app/src/services/api/system.ts`（角色接口返回类型与权限字段）
- Verify: `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx`（`role:list` 接入由 `rbac-plan.md` Task 6 统一完成）

**Interfaces:**
- Consumes: `hasPermission(code)`（`rbac-plan.md` Task 5）。
- Produces: 角色页按钮显隐：新建 → `role:create`；编辑 → `role:update`；删除 → `role:delete`；分配权限 → `role:assign` + `permission:list`。

- [ ] Step 1: 按 2.4 表列出验收清单（含组合权限与 403 提示）。
- [ ] Step 2: 实现按钮与弹窗权限判断；无权限入口不渲染。
- [ ] Step 3: 手工验证：管理员可完成角色列表/搜索/分页/新建/编辑/删除/分配权限；受限角色看不到无权限按钮，直访 `/system/roles` 显示无权限页（无 `role:list` 时）。
- [ ] Step 4: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 4: 角色模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 4.3.2 角色映射、8 验收标准

**Interfaces:**
- Consumes: Task 1～3 产出。
- Produces: AC-BE-04（模块通配）、AC-BE-05（权限即时生效）、AC-REG-01（角色 CRUD 行为与 V1 一致）验证通过。

- [ ] Step 1: 运行 `pytest test/test_role_permissions.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归角色管理页面及权限分配流程。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
