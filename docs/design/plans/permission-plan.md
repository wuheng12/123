# 权限管理模块实施计划（permission-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让权限管理模块（权限 CRUD、权限清单查询）接入 RBAC 权限校验，并确保权限编码清单与后端 `require_permission` 引用、前端 `hasPermission` 引用保持一致。

**Architecture:** 前后端分离。后端 `permission` 模块沿用五件套分层（`api.py` → `PermissionService` → `PermissionRepository` → `Permission` 模型），路由层通过 `Depends(require_permission("permission:xxx"))` 声明权限；权限记录是角色授权的原子单元，也是 `require_permission` 的校验依据。前端 `/system/permissions` 页面提供权限列表、搜索、分页、创建/编辑/删除。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.3 权限编码规范、3.4 权限编码完整清单、4.3.2 权限接口映射、4.3.3 前端权限控制、5.3 权限编码引用一致性、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 权限模块编码：`permission:list`、`permission:create`、`permission:update`、`permission:delete`。
- 权限编码格式 `模块:动作`；本期种子清单固定 48 条（42 动作级 + 6 模块通配）；`require_permission` 与前端 `hasPermission` 使用的编码必须存在于清单（自动测试保证）。
- 统一响应 `ResponseSchema`；分页 `PageResult`；业务错误 `BizException(code, message)`；权限拒绝 `code=403, message="无权限执行此操作"`；未登录 `code=401`。
- 本期不修改 `permissions` 表结构；不新增权限缓存/多租户/接口级限流。
- 本计划只产出文档，不编写源码；实现阶段遵循分层与类型提示规范。
- 已知现状（本地 SQLite 外键）：`src/infra/database.py` 未启用 SQLite `PRAGMA foreign_keys=ON`，SQLite 默认不执行 `ON DELETE CASCADE / SET NULL`；依赖数据库外键的级联/置空在本地不生效（既有行为，本期不修复，PRD O-8）；相关验证按现状记录，ER 外键语义以 MySQL/启用外键时为设计标准。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **权限编码唯一性**：创建权限时重复的 `code` 返回业务错误（`permissions.code` 唯一约束）；更新接口 `PermissionUpdate` 无 `code` 字段（`code` 不可修改），不涉及重名更新。
2. **删除被角色引用的权限（既有行为）**：设计上删除权限后 `role_permissions` 关联随 `ON DELETE CASCADE` 清理；本地 SQLite 默认未启用外键且 `delete_permission` 走批量 `delete_by_id`，关联行可能残留（既有行为，本期不修复）；权限记录删除后权限校验不再匹配该编码，角色实时失去该权限。
3. **权限接口越权**：无 `permission:create/update/delete` 分别调用对应接口返回 403；仅有 `permission:list` 仅能查看。
4. **权限编码引用一致性**：`require_permission` 与前端页面使用的所有编码都存在于权限清单（AC-BE-09）；新增接口漏声明权限由路由覆盖测试发现（AC-BE-08）。
5. **列表/分页/搜索**：权限列表返回结构正确，分页参数与关键词过滤按现有 `PageParams` 约定工作，空结果返回空数组而非报错。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/permission/` 已有 `Permission` 模型（`code` 唯一、`name`、`description`）、Schema（`PermissionCreate`/`Update`/`Read`）、Repository（继承 `BaseRepository`、支持分页搜索）与 API 路由（6 个：搜索、详情、列表、创建、更新、删除）。前端 `app/src/pages/system/Permissions.tsx` 已对接真实后端权限 CRUD，使用 `Pagination`、模块标签与搜索。

本期范围（PRD 4.3.2 权限接口表、4.3.3 前端权限）：为 6 个 `/permissions` 接口声明权限；前端权限管理页按钮按权限显隐；补测试（含权限编码引用一致性）与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 权限路由 | 6 个路由：分页搜索、详情、全部列表、创建、更新、删除；逐个声明权限 | `src/modules/permission/api.py` |
| 后端-服务 | `PermissionService` | 权限 CRUD、唯一性校验、分页搜索 | `src/modules/permission/service.py` |
| 后端-仓储 | `PermissionRepository` | `BaseRepository[Permission]` 子类、通用 CRUD 与分页搜索 | `src/modules/permission/repository.py` |
| 后端-模型 | `Permission` ORM | `permissions` 表映射：`code`（唯一）、`name`、`description` | `src/modules/permission/model.py` |
| 后端-Schema | 请求/响应模型 | `PermissionCreate`、`PermissionUpdate`、`PermissionRead` | `src/modules/permission/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权依赖工厂 | `src/core/deps.py` |
| 前端-页面 | 权限管理页 | 权限列表、搜索、分页、模块分类标签、创建/编辑/删除弹窗 | `app/src/pages/system/Permissions.tsx` |
| 前端-服务 | 系统服务 | `apiSystemService` 权限相关方法（获取列表、创建、更新、删除） | `app/src/services/api/system.ts`、`app/src/services/system.ts` |
| 前端-路由/菜单 | 系统管理入口 | `/system/permissions` 路由与菜单需 `permission:list` | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| GET | `/permissions/search` | 分页搜索权限 | `permission:list` |
| GET | `/permissions/{permission_id}` | 权限详情 | `permission:list` |
| GET | `/permissions/` | 获取所有权限列表 | `permission:list` |
| POST | `/permissions` | 创建权限 | `permission:create` |
| PUT | `/permissions/{permission_id}` | 更新权限 | `permission:update` |
| DELETE | `/permissions/{permission_id}` | 删除权限 | `permission:delete` |

### 1.4 关键流程

1. **权限列表/搜索**：进入 `/system/permissions` → `GET /permissions/search?page&page_size&keyword`（`permission:list`）→ 分页返回 `PermissionRead`；模块分类标签由前端按 `code` 的 `模块:` 前缀聚合。
2. **全部权限列表**：角色管理页分配权限弹窗调用 `GET /permissions/`（需 `permission:list`）。
3. **创建权限**：点击“新建权限” → 填写 `code`（建议格式 `模块:操作`）、`name`、`description` → `POST /permissions`（`permission:create`）→ 校验唯一编码后写入。
4. **编辑权限**：`PUT /permissions/{id}`（`permission:update`）→ 仅允许修改 `name`、`description`（`code` 不可改）。
5. **删除权限**：确认弹窗 → `DELETE /permissions/{id}`（`permission:delete`）→ 删除权限记录（关联清理按外键设计；本地 SQLite 现状见 3.3 说明）。
6. **权限校验引用**：后端 `require_permission("模块:动作")` 与前端 `hasPermission` 使用固定编码；权限清单（3.4）与种子数据（`rbac-plan.md` Task 1）为唯一来源。

### 1.5 本期改动点

- 6 个 `/permissions` 接口添加 `require_permission(...)` 依赖。
- 前端权限管理页：新建 → `permission:create`；编辑 → `permission:update`；删除 → `permission:delete`；菜单/路由 → `permission:list`。
- 补测试：权限接口越权/授权、权限编码一致性、前端按钮权限显隐。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 权限管理 | `/system/permissions` | `permission:list` | 权限列表、搜索、分页、模块标签、创建/编辑/删除 | `docs/ui/v9_system.html`（系统管理原型） |

### 2.2 布局与组件

- **页面头部**：标题“权限管理”、搜索框、按权限显示的“新建权限”按钮（`permission:create`）。
- **统计卡片**：总权限数与模块分布（如前端已有统计卡片则沿用，样式参考 `docs/ui/v9_system.html`）。
- **权限表格**：列包含 ID、模块标签（颜色区分）、权限编码（`code` 等宽字体）、名称、描述、操作列（编辑 `permission:update`、删除 `permission:delete`）。
- **创建/编辑权限弹窗**：创建字段 `code`（`模块:操作` 格式提示）、`name`、`description`；编辑时 `code` 只读；提交按钮 loading；编码重复错误提示。
- **删除确认弹窗**：显示权限编码/名称与影响提示（“角色权限关联将被移除”），确认按钮危险样式。
- **分页与搜索**：搜索按编码/名称关键词过滤并重置第 1 页；`Pagination` 每页 5 条（沿用页面现有 `PAGE_SIZE`）。
- **无权限态**：无 `permission:list` 时路由显示无权限页；无操作权限时按钮隐藏；接口 403 时提示且不崩溃。

### 2.3 交互与状态

- 列表加载/搜索/分页：loading 态、空态提示；错误显示接口消息。
- 创建/编辑成功：关闭弹窗、刷新列表、提示成功；编码重复时展示业务错误。
- 删除成功：刷新当前页（页空回退）；被引用权限删除后相关角色下一次权限校验立即生效。
- 权限变更后刷新页面：菜单与按钮按最新权限重新渲染。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 侧边栏“系统管理 → 权限管理”、路由 `/system/permissions` | `permission:list` |
| “新建权限”按钮、创建弹窗 | `permission:create` |
| “编辑”按钮、编辑弹窗 | `permission:update` |
| “删除”按钮 | `permission:delete` |
| 权限列表/搜索/详情 | `permission:list` |

---

## 3. 数据库设计

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class Permission {
        +int id
        +string code
        +string name
        +string description
        +datetime created_at
        +datetime updated_at
        +is_wildcard() bool
        +module_prefix() string
    }

    class Role {
        +int id
        +string code
        +string name
        +string description
        +permissions() list~Permission~
    }

    class RolePermission {
        <<association>>
        +int role_id
        +int permission_id
    }

    class PermissionRead {
        <<response>>
        +int id
        +string code
        +string name
        +string description
    }

    Permission "0..*" -- "0..*" Role : role_permissions (RolePermission)
    Permission ..> PermissionRead : 返回
    Role ..> RolePermission : 授予
    Permission ..> RolePermission : 被包含
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    PERMISSIONS ||--o{ ROLE_PERMISSIONS : "permission_id (CASCADE)"
    ROLES ||--o{ ROLE_PERMISSIONS : "role_id (CASCADE)"

    PERMISSIONS {
        bigint id PK "自增主键"
        varchar code UK "权限编码；最大100；唯一"
        varchar name "权限名称；最大100"
        varchar description "权限描述；最大200，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    ROLES {
        bigint id PK
        varchar code UK "角色编码；最大100"
        varchar name "角色名称；最大100"
        varchar description "角色描述；最大200；可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    ROLE_PERMISSIONS {
        bigint role_id PK, FK "→ roles.id ON DELETE CASCADE"
        bigint permission_id PK, FK "→ permissions.id ON DELETE CASCADE"
    }
```

### 3.3 字段说明与约束

| 字段 | 类型/长度 | 约束与说明 |
|---|---|---|
| `permissions.id` | `BIGINT` 自增 | 主键（SQLite 变体 INTEGER） |
| `permissions.code` | `VARCHAR(100)` | 唯一；格式 `模块:动作`（如 `user:list`、`agent:publish`、`agent:*`） |
| `permissions.name` | `VARCHAR(100)` | 权限名称（如“查看用户”） |
| `permissions.description` | `VARCHAR(200)` | 可空；权限说明 |
| `permissions.created_at` / `updated_at` | `DATETIME` | 自动维护 |

- 权限清单（种子）共 48 条：动作级编码 42 条 + 模块通配编码 6 条（`agent:*`、`model:*`、`prompt:*`、`knowledge:*`、`tool:*`、`provider:*`）；`user:update` 为预留编码保留。
- 删除权限时按设计通过外键 `ON DELETE CASCADE` 清理 `role_permissions`；本地 SQLite 未启用外键时关联行可能残留（既有行为，不修复）；权限记录删除后对应角色权限校验不再匹配该编码。
- 编码引用一致性：后端 `require_permission` 与前端 `hasPermission` 使用的编码必须存在于本表清单（`rbac-plan.md` Task 1/4 测试保证）。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 权限模块接口权限声明

**Files:**
- Modify: `src/modules/permission/api.py`
- Test: `test/test_permission_permissions.py`（新增）；编码一致性由 `rbac-plan.md` Task 4 的共用测试 `test/test_route_permission_coverage.py` 验证

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`）、权限清单（`src/core/permissions.py`）。
- Produces: 6 个 `/permissions` 接口按 1.3 表声明权限；编码一致性由 `rbac-plan.md` Task 4 的共用测试验证。

- [ ] Step 1: 编写测试：无权限用户调用搜索/详情/列表/创建/更新/删除返回 403；具备对应权限可正常调用。
- [ ] Step 2: 等待/运行共用测试 `test/test_route_permission_coverage.py`（由 `rbac-plan.md` Task 4 实现）验证权限编码引用一致性（AC-BE-09）；本模块的 `test/test_permission_permissions.py` 仅覆盖 `/permissions` 接口越权/授权，不重复实现一致性测试。
- [ ] Step 3: 运行 `pytest test/test_permission_permissions.py -v`，确认失败。
- [ ] Step 4: 按 1.3 表为 6 个接口添加 `require_permission` 依赖；修正权限清单与引用不一致处（如有）。
- [ ] Step 5: 运行 `pytest test/test_permission_permissions.py test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 6: 按用户指定的 commit message 提交。

### Task 2: 权限 CRUD 既有行为验证与删除联动测试

**Files:**
- Verify: `src/modules/permission/service.py`、`src/modules/permission/repository.py`、`src/modules/permission/schema.py`（仅验证既有行为，不在本期修改）
- Test: `test/test_permission_service.py`（新增验证测试）

**Interfaces:**
- Consumes: `PermissionService`、`PermissionRepository`、`RoleService.assign_permissions`。
- Produces: 验证并记录权限编码唯一性校验、权限 CRUD 行为、删除权限后的关联残留现状（本地 SQLite 可能残留关联行，据实记录）及用户权限即时变化（缺陷不在本期修复）。

- [ ] Step 1: 编写验证测试：创建重复 `code` 的既有行为（业务错误）；创建成功后可查询；更新仅改 `name`/`description`；删除权限的既有行为据实记录（本地 SQLite 下 `role_permissions` 可能残留关联行，不修复）；权限记录删除后拥有该角色用户下一次权限校验失去该权限。
- [ ] Step 2: 运行 `pytest test/test_permission_service.py -v` 确认现状；若有缺陷记录并另立单处理，**不在本期修复**（本期范围仅 S-1～S-6）。
- [ ] Step 3: 运行测试后，按用户指定的 commit message 提交。

### Task 3: 前端权限管理页权限控制

**Files:**
- Modify: `app/src/pages/system/Permissions.tsx`
- Verify/Modify: `app/src/services/api/system.ts`（权限接口返回类型）

**Interfaces:**
- Consumes: `hasPermission(code)`（`rbac-plan.md` Task 5）。
- Produces: 权限页按钮显隐：新建 → `permission:create`；编辑 → `permission:update`；删除 → `permission:delete`；页面/菜单 → `permission:list`。

- [ ] Step 1: 按 2.4 表列出验收清单（含无权限隐藏与 403 提示）。
- [ ] Step 2: 实现按钮与弹窗权限判断；无权限入口不渲染。
- [ ] Step 3: 手工验证：管理员可完成权限列表/搜索/分页/创建/编辑/删除；受限角色看不到无权限按钮，直访 `/system/permissions` 显示无权限页（无 `permission:list` 时）。
- [ ] Step 4: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 4: 权限模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 3.4、4.3.2 权限映射、8 验收标准

**Interfaces:**
- Consumes: Task 1～3 产出。
- Produces: AC-BE-09（编码一致性）、AC-REG-01（权限管理行为与 V1 一致）验证通过。

- [ ] Step 1: 运行 `pytest test/test_permission_permissions.py test/test_permission_service.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归权限管理页面。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
