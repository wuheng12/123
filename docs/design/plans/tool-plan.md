# 工具管理模块实施计划（tool-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让工具管理模块（工具注册、CRUD、启用/禁用、测试）接入 RBAC 权限校验，并在前端工具管理页面按 `tool:*` 权限控制入口与操作按钮。

**Architecture:** 前后端分离。后端 `tool` 模块沿用五件套分层（`api.py` → `ToolService` → `ToolRepository` → `Tool` 模型），路由层通过 `Depends(require_permission("tool:xxx"))` 声明权限；工具通过 `config`（JSON）与 `function_definition`（JSON，OpenAI Function Calling 格式）描述调用方式。前端 `/tools` 系列页面调用工具服务层，按 `tool:list/create/update/delete/test` 控制按钮与路由。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.4 权限编码清单、4.3.2 工具接口映射、4.3.3 前端权限控制、4.5 B-04 缺失路由、O-8、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 工具模块权限编码：`tool:list`、`tool:create`、`tool:update`（含启用/禁用）、`tool:delete`、`tool:test`；模块通配 `tool:*`。
- 统一响应 `ResponseSchema`；分页 `PageResult`；业务错误 `BizException(code, message)`；权限拒绝 `code=403, message="无权限执行此操作"`；未登录 `code=401`。
- 本期不修改 `tools` 表结构；不新增缺失的 `/tools/:id/edit` 前端路由（PRD O-8/B-04）。
- 本计划只产出文档，不编写源码；实现阶段遵循分层与类型提示规范。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **工具测试越权**：无 `tool:test` 调用 `POST /tools/{id}/test` 返回 403，不执行工具函数/不发起外部请求；有 `tool:test` 时保持现有测试行为。
2. **启用/禁用权限**：`POST /tools/{id}/enable` 与 `/disable` 映射为 `tool:update`，无 `tool:update` 返回 403 且状态不变。
3. **工具名称唯一性（既有行为）**：`POST /tools` 创建时校验重名并返回业务错误；现有 `update_tool` 未查重名，`PUT` 重名可能触发数据库唯一约束异常（既有缺陷，本期记录不修复）；工具不存在时按既有行为处理并记录。
4. **缺失路由保持现状**：`/tools/:id/edit` 仍无路由定义（落入占位页），本期不新增路由；工具详情页“编辑”按钮现状不因权限改造而崩溃（无 `tool:update` 时按表 3 隐藏）。
5. **JSON 字段与响应**：`config` / `function_definition` 以 JSON 存取，创建时自动生成 `function_definition`（按现有 `Create.tsx` 行为）；列表读取不因 JSON 结构差异报错。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/tool/` 已实现工具注册、分页列表、详情、更新、删除、启用、禁用、测试（8 个接口）；`Tool` 模型含 `name`（唯一）、`description`、`type`（`builtin`/`http_api`/`custom_function`）、`status`（`enabled`/`disabled`/`error`）、`config`（JSON）、`function_definition`（JSON）、`call_count_7d`、`success_rate`、`avg_latency`、`created_by`。前端有 `/tools`、`/tools/create`、`/tools/:id` 页面（原型 `docs/ui/v6_tools.html`）；`/tools/:id/edit` 路由未定义（PRD B-04，本期不补齐）。

本期范围（PRD 4.3.2 工具接口表、4.3.3 前端权限）：为 8 个 `/tools` 接口声明权限；前端工具页面按钮按权限显隐；补测试与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 工具路由 | 8 个路由：注册、列表、详情、更新、删除、启用、禁用、测试；逐个声明权限 | `src/modules/tool/api.py` |
| 后端-服务 | `ToolService` | 工具 CRUD、启用/禁用、测试调用、分页查询 | `src/modules/tool/service.py` |
| 后端-仓储 | `ToolRepository` | `BaseRepository[Tool]` 子类、分页搜索 | `src/modules/tool/repository.py` |
| 后端-模型 | `Tool` ORM | `tools` 表映射 | `src/modules/tool/model.py` |
| 后端-Schema | 请求/响应模型 | `ToolCreate`、`ToolUpdate`、`ToolRead`、`ToolTestResponse` 等 | `src/modules/tool/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权依赖工厂 | `src/core/deps.py` |
| 前端-页面 | 工具列表/创建/详情 | 工具列表、注册表单、详情与 JSON 参数测试 | `app/src/pages/tool/List.tsx`、`Create.tsx`、`Detail.tsx` |
| 前端-服务 | 工具服务 | 工具 CRUD、启停、测试接口与类型 | `app/src/services/tool.ts`、`app/src/services/api/tool.ts`、`app/src/services/mock/tool.ts` |
| 前端-路由/菜单 | 工具管理入口 | `/tools` 菜单需 `tool:list`；`/tools/create` 需 `tool:create` | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| POST | `/tools` | 注册工具 | `tool:create` |
| GET | `/tools` | 工具列表 | `tool:list` |
| GET | `/tools/{tool_id}` | 工具详情 | `tool:list` |
| PUT | `/tools/{tool_id}` | 更新工具 | `tool:update` |
| DELETE | `/tools/{tool_id}` | 删除工具 | `tool:delete` |
| POST | `/tools/{tool_id}/enable` | 启用工具 | `tool:update` |
| POST | `/tools/{tool_id}/disable` | 禁用工具 | `tool:update` |
| POST | `/tools/{tool_id}/test` | 测试工具 | `tool:test` |

### 1.4 关键流程

1. **工具列表**：`/tools` → `GET /tools?page&page_size&keyword`（`tool:list`）→ `PageResult<ToolRead>`。
2. **注册工具**：`/tools/create`（`tool:create`）→ 填写名称、描述、类型（builtin/http_api/custom_function）、配置（HTTP API 配置或自定义函数配置）→ 前端自动生成 `function_definition` → `POST /tools`（`tool:create`）。
3. **详情与测试**：`/tools/:id` → `GET /tools/{id}`（`tool:list`）→ 输入 JSON 参数 → `POST /tools/{id}/test`（`tool:test`）→ 返回测试结果。
4. **启用/禁用**：`POST /tools/{id}/enable` / `/disable`（`tool:update`）→ 更新工具状态。
5. **编辑工具**：`PUT /tools/{id}`（`tool:update`）可用（注：前端 `/tools/:id/edit` 路由未定义，本期不补齐路由，按 PRD O-8）。
6. **删除工具**：确认弹窗 → `DELETE /tools/{id}`（`tool:delete`）。

### 1.5 本期改动点

- 8 个 `/tools` 接口添加 `require_permission(...)` 依赖。
- 前端工具页：新建 → `tool:create`；编辑/启用/禁用 → `tool:update`；删除 → `tool:delete`；测试 → `tool:test`；列表/详情 → `tool:list`。
- 补测试：工具接口权限、前端按钮显隐、回归。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 工具列表 | `/tools` | `tool:list` | 工具列表、搜索/筛选、注册入口、启停、删除 | `docs/ui/v6_tools.html` |
| 注册工具 | `/tools/create` | `tool:create` | 工具类型、配置表单、Function Calling 定义预览 | `docs/ui/v6_tools.html`（表单参考） |
| 工具详情 | `/tools/:id` | `tool:list` | 工具信息与统计、JSON 参数测试（按钮需 `tool:test`） | `docs/ui/v6_tools.html`（详情参考） |
| 编辑工具（缺失） | `/tools/:id/edit` | — | 路由未定义，本期不补齐（O-8/B-04） | — |

### 2.2 布局与组件

- **工具列表**：标题“工具管理”、搜索框、按权限显示的“注册工具”按钮（`tool:create`）；表格列：名称、描述、类型（内置/HTTP API/自定义函数徽标）、状态（启用/禁用/异常）、近7天调用次数、成功率、平均延迟、操作列（查看详情、启用/禁用 `tool:update`、删除 `tool:delete`）；分页组件。
- **注册工具表单**：字段 `name`、`description`、`type` 下拉；按类型展示配置区（HTTP API：method、url、headers、params；自定义函数：代码/定义）；`function_definition` 自动生成预览（JSON 只读）；提交/取消。
- **工具详情**：基本信息卡片（名称、类型、状态、描述、统计指标：调用次数、成功率、平均延迟）；`function_definition` 展示（JSON 格式化）；测试面板（JSON 参数输入框、测试按钮 `tool:test`、结果/错误输出区）；编辑按钮（现状跳转缺失路由，本期不新增路由，按 PRD O-8 保持现状；无 `tool:update` 时隐藏）。
- **无权限态**：无 `tool:list` 菜单隐藏、直访 `/tools` 显示无权限页；无 `tool:create` 不渲染注册按钮；无 `tool:test` 不渲染测试按钮；无 `tool:update` 不渲染启停/编辑按钮；无 `tool:delete` 不渲染删除按钮；403 提示不崩溃。

### 2.3 交互与状态

- 列表/搜索/分页：loading、空态；筛选变化重置页码。
- 注册成功：跳转列表或详情并提示成功；失败展示业务错误（如名称重复）。
- 测试工具：请求中按钮 loading/禁用；成功展示结果，失败展示错误信息（不破坏页面）。
- 启用/禁用成功：刷新列表状态并提示。
- 删除成功：刷新当前页（页空回退）。
- 权限变更后刷新页面：菜单/按钮/路由按最新权限生效。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 侧边栏“工具管理”、路由 `/tools`、`/tools/:id` | `tool:list` |
| 路由 `/tools/create`、“注册工具”按钮 | `tool:create` |
| “编辑/保存”“启用/禁用”按钮 | `tool:update` |
| “删除”按钮 | `tool:delete` |
| “测试”按钮 / 测试接口 | `tool:test` |
| 工具列表/搜索/详情 | `tool:list` |

---

## 3. 数据库设计

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class Tool {
        +int id
        +string name
        +string description
        +string type
        +string status
        +dict config
        +dict function_definition
        +int call_count_7d
        +float success_rate
        +int avg_latency
        +string created_by
        +datetime created_at
        +datetime updated_at
        +enable() void
        +disable() void
        +test(args) ToolTestResponse
    }

    class Agent {
        +int id
        +string name
        +dict config
    }

    Tool "0..*" .. "0..*" Agent : Agent config.tools 引用工具
```

> 说明：工具与 Agent 的关联目前保存在 `agents.config` JSON 中（`config.tools` 工具列表），没有独立关联表；属于概念层面的引用关系。

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    TOOLS {
        bigint id PK "自增主键"
        varchar name UK "工具名称；最大200；唯一"
        text description "工具描述，可空"
        varchar type "工具类型：builtin/http_api/custom_function；最大50"
        varchar status "状态：enabled/disabled/error；默认 disabled；最大50"
        json config "工具配置（因类型而异），可空"
        json function_definition "Function Calling 定义（OpenAI 格式），可空"
        int call_count_7d "近7天调用次数；默认 0"
        numeric success_rate "成功率 %；Numeric(5,2)；默认 0"
        int avg_latency "平均延迟 ms；默认 0"
        varchar created_by "创建者；最大100，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }
```

### 3.3 字段说明与约束

| 字段 | 类型/长度 | 说明 |
|---|---|---|
| `tools.name` | `VARCHAR(200)` | 唯一；工具名称 |
| `tools.type` | `VARCHAR(50)` | `builtin` / `http_api` / `custom_function` |
| `tools.status` | `VARCHAR(50)` | `enabled` / `disabled` / `error`，默认 `disabled` |
| `tools.config` | `JSON` | 类型相关配置：HTTP API 的 URL/方法/header 等；自定义函数配置 |
| `tools.function_definition` | `JSON` | OpenAI Function Calling 格式定义（名称、描述、参数 Schema） |
| `tools.call_count_7d` | `INT` | 近 7 天调用次数，默认 0 |
| `tools.success_rate` | `NUMERIC(5,2)` | 成功率百分比，默认 0 |
| `tools.avg_latency` | `INT` | 平均延迟（ms），默认 0 |
| `tools.created_by` | `VARCHAR(100)` | 可空 |

- 无外键、无子表；工具与 Agent 的关联存于 `agents.config` JSON（不建表）。
- 无表结构变更。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 工具模块接口权限声明

**Files:**
- Modify: `src/modules/tool/api.py`
- Test: `test/test_tool_permissions.py`（新增）、`test/test_route_permission_coverage.py`（共用）

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`）。
- Produces: 8 个 `/tools` 接口按 1.3 表声明权限。

- [ ] Step 1: 编写测试：无权限用户调用注册/列表/详情/更新/删除/启用/禁用/测试分别返回 403；具备对应权限可正常调用；无 `tool:test` 调用测试返回 403 且不执行工具逻辑。
- [ ] Step 2: 运行 `pytest test/test_tool_permissions.py -v`，确认失败。
- [ ] Step 3: 按 1.3 表为 8 个接口添加 `require_permission` 依赖。
- [ ] Step 4: 运行 `pytest test/test_tool_permissions.py test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 2: 前端工具页面权限控制

**Files:**
- Modify: `app/src/pages/tool/List.tsx`、`app/src/pages/tool/Create.tsx`、`app/src/pages/tool/Detail.tsx`
- Verify/Modify: `app/src/services/tool.ts`、`app/src/services/api/tool.ts`、`app/src/services/mock/tool.ts`
- Verify: `app/src/App.tsx`（`/tools`、`/tools/create` 路由权限由 `rbac-plan.md` Task 6 统一接入；`/tools/:id/edit` 不新增）

**Interfaces:**
- Consumes: `hasPermission(code)`（`rbac-plan.md` Task 5）。
- Produces: 工具页按钮显隐：注册 → `tool:create`；编辑/启用/禁用 → `tool:update`；删除 → `tool:delete`；测试 → `tool:test`。

- [ ] Step 1: 按 2.4 表列出验收清单（含无权限隐藏、403 提示不崩溃）。
- [ ] Step 2: 实现按钮权限判断；无权限入口不渲染。
- [ ] Step 3: 手工验证：管理员可完成工具列表/注册/详情/测试/启停/删除；受限角色看不到无权限按钮；直访 `/tools` 无 `tool:list` 时显示无权限页；确认 `/tools/:id/edit` 仍按现状落入占位页（不新增）。
- [ ] Step 4: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 3: 工具模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 4.3.2 工具映射、8 验收标准

**Interfaces:**
- Consumes: Task 1～2 产出。
- Produces: AC-BE-08/09 与 AC-REG-01 中工具功能回归验证通过。

- [ ] Step 1: 运行 `pytest test/test_tool_permissions.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归工具管理页面。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
