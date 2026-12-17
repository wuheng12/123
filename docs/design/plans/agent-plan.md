# Agent 管理模块实施计划（agent-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让 Agent 管理模块（Agent CRUD、启动/停止、发布/回滚、版本列表）接入 RBAC 权限校验，并在前端 Agent 管理页面按 `agent:*` 权限控制入口与操作按钮。

**Architecture:** 前后端分离。后端 `agent` 模块沿用五件套分层（`api.py` → `AgentService` → `AgentRepository` → `Agent`/`AgentVersion` 模型），路由层通过 `Depends(require_permission("agent:xxx"))` 声明权限；Agent 关联模型（`agents.model_id`，N:1，`ON DELETE SET NULL`）并拥有一对多版本快照（`agent_versions.agent_id`，级联删除、`order_by=id desc`）。前端 `/agents` 系列页面调用 Agent 服务层，按 `agent:list/create/update/delete/publish` 控制按钮与路由。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.4 权限编码清单、4.3.2 Agent 接口映射、4.3.3 前端权限控制与跨模块依赖、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- Agent 模块权限编码：`agent:list`、`agent:create`、`agent:update`（含启动/停止）、`agent:delete`、`agent:publish`（发布与回滚）；模块通配 `agent:*`。
- 统一响应 `ResponseSchema`；分页 `PageResult`；业务错误 `BizException(code, message)`；权限拒绝 `code=403, message="无权限执行此操作"`；未登录 `code=401`。
- 本期不修改 `agents`、`agent_versions` 表结构；不新增 Agent 相关接口或数据级权限；不改动 `config`（JSON）内部结构。
- 本计划只产出文档，不编写源码；实现阶段遵循分层与类型提示规范。
- 已知现状（本地 SQLite 外键）：`src/infra/database.py` 未启用 SQLite `PRAGMA foreign_keys=ON`，SQLite 默认不执行 `ON DELETE CASCADE / SET NULL`；依赖数据库外键的级联/置空在本地不生效（既有行为，本期不修复，PRD O-8）；相关验证按现状记录，ER 外键语义以 MySQL/启用外键时为设计标准。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **发布/回滚越权**：无 `agent:publish` 调用 `POST /agents/{id}/publish` 或 `/rollback` 返回 403，版本状态与当前版本不变；仅有 `agent:update` 不能发布。
2. **编辑页组合权限**：`/agents/:id/edit` 需 `agent:update` + `agent:list`（回填详情）；缺任一权限显示无权限页，不发起 `GET /agents/{id}`。
3. **启动/停止权限**：`POST /agents/{id}/start`、`/stop` 映射为 `agent:update`，无权限返回 403 且状态不变。
4. **删除 Agent 的级联（既有行为）**：删除 Agent 走 `AgentService.delete_agent` → ORM `cascade="all, delete-orphan"`，在 SQLite 下可清理 `agent_versions`；模型删除时 `agents.model_id` 的 `ON DELETE SET NULL` 依赖数据库外键，本地 SQLite 未启用外键时不生效（既有行为，本期不修复）。
5. **版本发布/回滚一致性**：发布后仅新版本 `is_current=true`，Agent `version` 与 `status` 更新；回滚后当前版本指向目标版本并同步 Agent 配置（按现有实现验证）。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/agent/` 已实现 Agent 创建、分页列表、详情、更新、删除、启动、停止、发布版本、版本列表、回滚版本（10 个接口）；`Agent` 模型含 `name`、`description`、`type`、`status`（`draft`/`active`/`inactive`/`error`）、`model_id`、`config`（JSON）、`success_rate`、`call_count_7d`、`version`、`created_by`；`AgentVersion` 保存 `config` 快照、`changelog`、`is_current`、`published_by`、`published_at`。前端有 `/agents`、`/agents/create`、`/agents/:id`、`/agents/:id/edit`、`/agents/:id/test`、`/agents/:id/versions`、`/agents/:id/monitor` 页面（原型 `docs/ui/v2_agents.html`）。

本期范围（PRD 4.3.2 Agent 接口表、4.3.3 前端权限）：为 10 个 `/agents` 接口声明权限；前端 Agent 页面按钮与路由按权限（含组合权限）显隐；补测试与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | Agent 路由 | 10 个路由：创建、列表、详情、更新、删除、启动、停止、发布、版本列表、回滚；逐个声明权限 | `src/modules/agent/api.py` |
| 后端-服务 | `AgentService` | Agent CRUD、启停、发布快照、版本列表、回滚 | `src/modules/agent/service.py` |
| 后端-仓储 | `AgentRepository` | `BaseRepository[Agent]` 子类、分页搜索 | `src/modules/agent/repository.py` |
| 后端-模型 | `Agent`、`AgentVersion` ORM | `agents`、`agent_versions` 表映射与关系 | `src/modules/agent/model.py` |
| 后端-Schema | 请求/响应模型 | `AgentCreate`、`AgentUpdate`、`AgentRead`、`AgentVersionRead` 等 | `src/modules/agent/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权依赖工厂 | `src/core/deps.py` |
| 前端-页面 | Agent 列表/创建编辑/详情/测试/版本/监控 | 列表、创建/编辑表单、详情、测试、版本发布/回滚、监控 | `app/src/pages/agent/List.tsx`、`Create.tsx`、`Detail.tsx`、`Test.tsx`、`Versions.tsx`、`Monitor.tsx` |
| 前端-服务 | Agent 服务 | Agent CRUD、启动/停止、发布、版本、回滚接口与类型 | `app/src/services/agent.ts`、`app/src/services/api/agent.ts`、`app/src/services/mock/agent.ts` |
| 前端-路由/菜单 | Agent 管理入口 | `/agents` 菜单需 `agent:list`；创建/编辑/其他页面按权限 | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| POST | `/agents` | 创建 Agent | `agent:create` |
| GET | `/agents` | Agent 列表 | `agent:list` |
| GET | `/agents/{agent_id}` | Agent 详情 | `agent:list` |
| PUT | `/agents/{agent_id}` | 更新 Agent | `agent:update` |
| DELETE | `/agents/{agent_id}` | 删除 Agent | `agent:delete` |
| POST | `/agents/{agent_id}/start` | 启动 Agent | `agent:update` |
| POST | `/agents/{agent_id}/stop` | 停止 Agent | `agent:update` |
| POST | `/agents/{agent_id}/publish` | 发布版本 | `agent:publish` |
| GET | `/agents/{agent_id}/versions` | 版本列表 | `agent:list` |
| POST | `/agents/{agent_id}/rollback` | 回滚版本 | `agent:publish` |

### 1.4 关键流程

1. **列表/详情**：`/agents` → `GET /agents`（`agent:list`）；`/agents/:id` → `GET /agents/{id}`（`agent:list`）。
2. **创建 Agent**：`/agents/create`（`agent:create`）→ 填写名称/描述/类型/模型/配置（system prompt、RAG、工具、高级设置）→ `POST /agents`（`agent:create`）→ 返回 `AgentRead`。
3. **编辑 Agent**：`/agents/:id/edit`（`agent:update` + `agent:list`）→ `GET /agents/{id}` 回填 → `PUT /agents/{id}`（`agent:update`）。
4. **启动/停止**：`POST /agents/{id}/start` / `/stop`（`agent:update`）→ 更新 Agent 状态。
5. **发布/回滚**：`POST /agents/{id}/publish`（`agent:publish`）创建 `AgentVersion` 快照；`GET /agents/{id}/versions`（`agent:list`）查看版本；`POST /agents/{id}/rollback`（`agent:publish`）回滚到指定版本并同步 Agent 配置。
6. **删除 Agent**：确认弹窗 → `DELETE /agents/{id}`（`agent:delete`）→ ORM 级联清理版本（现有实现）。
7. **测试/监控页**：`/agents/:id/test`、`/agents/:id/monitor` 路由权限为 `agent:list`，沿用现状页面。

### 1.5 本期改动点

- 10 个 `/agents` 接口添加 `require_permission(...)` 依赖。
- 前端 Agent 页：新建 → `agent:create`；编辑 → `agent:update`（编辑页另需 `agent:list`）；删除 → `agent:delete`；启动/停止 → `agent:update`；发布/回滚 → `agent:publish`；菜单/列表/详情/版本/测试/监控 → `agent:list`。
- 补测试：Agent 接口权限、组合权限路由、版本发布/回滚、回归。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| Agent 列表 | `/agents` | `agent:list` | 列表、搜索/筛选、新建/详情/编辑/删除/启停入口 | `docs/ui/v2_agents.html` |
| 创建 Agent | `/agents/create` | `agent:create` | Agent 类型、模型、配置、提示词、RAG、工具、高级设置 | `docs/ui/v2_agents.html`（表单参考） |
| Agent 详情 | `/agents/:id` | `agent:list` | 基本信息、统计、内嵌版本历史 | `docs/ui/v2_agents.html`（详情参考） |
| 编辑 Agent | `/agents/:id/edit` | `agent:update` + `agent:list` | 回填详情后编辑 | `docs/ui/v2_agents.html`（表单参考） |
| 测试 Agent | `/agents/:id/test` | `agent:list` | 沿用现状 | `docs/ui/v2_agents.html`（测试视图参考） |
| 版本管理 | `/agents/:id/versions` | `agent:list` | 版本列表、查看、发布/回滚按钮（`agent:publish`） | `docs/ui/v2_agents.html`（版本视图参考） |
| 监控 | `/agents/:id/monitor` | `agent:list` | 沿用现状 | `docs/ui/v2_agents.html`（监控视图参考） |

### 2.2 布局与组件

- **Agent 列表**：标题“Agent 管理”、搜索/筛选（类型、状态）、按权限显示的“新建 Agent”按钮（`agent:create`）；表格/卡片列：名称、描述、类型、状态、关联模型、成功率、近7天调用次数、版本、操作列（启动/停止 `agent:update`、编辑 `agent:update`、删除 `agent:delete`、版本 `agent:list`）；分页组件。
- **创建/编辑表单**：名称、描述、类型（conversation/tool/analysis/creative/workflow）、模型选择、系统提示词、RAG（知识库检索配置）、工具列表、高级设置（欢迎语、建议问题、超时）；保存按钮；错误校验提示。
- **详情页**：基本信息、配置摘要、统计指标、版本历史列表；操作按钮按权限显示。
- **版本页**：版本号、变更说明、是否当前版本、发布人/时间；查看内容；回滚按钮（`agent:publish`）+ 二次确认。
- **无权限态**：无 `agent:list` 菜单隐藏、直访 `/agents` 无权限页；无 `agent:create` 不渲染新建；无 `agent:update` 不渲染编辑/启停；无 `agent:delete` 不渲染删除；无 `agent:publish` 不渲染发布/回滚；编辑页缺 `agent:list` 时显示无权限页且不请求详情；403 提示不崩溃。

### 2.3 交互与状态

- 列表/搜索/分页：loading、空态；筛选变化重置页码。
- 创建/编辑成功：跳转列表/详情并提示；失败展示业务错误。
- 启动/停止成功：刷新状态；失败提示。
- 发布/回滚成功：刷新版本列表、当前版本号与详情；失败提示。
- 删除成功：刷新当前页（页空回退）。
- 权限变更后刷新页面：菜单、按钮、路由按最新权限生效。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 侧边栏“Agent 管理”、`/agents`、`/agents/:id`、`/:id/test`、`/:id/versions`、`/:id/monitor` | `agent:list` |
| 路由 `/agents/create`、“新建 Agent”按钮 | `agent:create` |
| 路由 `/agents/:id/edit`、“编辑”按钮 | `agent:update` + `agent:list` |
| “启动/停止”按钮 | `agent:update` |
| “删除”按钮 | `agent:delete` |
| “发布/回滚”按钮 | `agent:publish` |
| 列表/搜索/详情/版本列表 | `agent:list` |

---

## 3. 数据库设计

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class Agent {
        +int id
        +string name
        +string description
        +string type
        +string status
        +int model_id
        +dict config
        +float success_rate
        +int call_count_7d
        +string version
        +string created_by
        +datetime created_at
        +datetime updated_at
        +versions() list~AgentVersion~
        +start() void
        +stop() void
        +publish(changelog, published_by) AgentVersion
        +rollback(version) void
    }

    class AgentVersion {
        +int id
        +int agent_id
        +string version
        +dict config
        +string changelog
        +bool is_current
        +string published_by
        +datetime published_at
        +datetime created_at
        +datetime updated_at
        +agent() Agent
    }

    class LLMModel {
        +int id
        +string name
        +string model_id
        +int provider_id
        +string status
    }

    Agent "1" -- "0..*" AgentVersion : agent_versions.agent_id (CASCADE)
    LLMModel "1" -- "0..*" Agent : agents.model_id (SET NULL)
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    AGENTS ||--o{ AGENT_VERSIONS : "agent_id (ON DELETE CASCADE)"
    MODELS ||--o{ AGENTS : "model_id (ON DELETE SET NULL)"

    AGENTS {
        bigint id PK "自增主键"
        varchar name "Agent 名称；最大200"
        text description "描述，可空"
        varchar type "类型：conversation/tool/analysis/creative/workflow；最大50"
        varchar status "状态：active/inactive/error/draft；默认 draft；最大50"
        bigint model_id FK "关联的模型ID → models.id ON DELETE SET NULL，可空"
        json config "Agent 完整配置，可空"
        numeric success_rate "成功率 %；Numeric(5,2)；默认 0"
        int call_count_7d "近7天调用次数；默认 0"
        varchar version "当前版本号；最大50；默认 v0.1"
        varchar created_by "创建者；最大100，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    AGENT_VERSIONS {
        bigint id PK "自增主键"
        bigint agent_id FK "所属 Agent ID → agents.id ON DELETE CASCADE"
        varchar version "版本号；最大50"
        json config "该版本的配置快照，可空"
        varchar changelog "变更说明；最大500，可空"
        boolean is_current "是否为当前版本；默认 false"
        varchar published_by "发布者；最大100，可空"
        datetime published_at "发布时间，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    MODELS {
        bigint id PK
        varchar name "模型显示名称；最大100"
        varchar model_id UK "模型标识符；最大100；唯一"
        bigint provider_id FK "所属供应商ID"
        varchar capabilities "能力标签；最大500；可空"
        int context_length "上下文窗口大小"
        varchar status "状态；最大50"
        numeric input_price "输入价格"
        numeric output_price "输出价格"
        varchar currency "货币单位"
        boolean is_default "是否默认模型"
        text description "描述，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }
```

### 3.3 字段说明与约束

| 表 | 关键字段 | 说明 |
|---|---|---|
| `agents` | `type` | `conversation` / `tool` / `analysis` / `creative` / `workflow` |
| `agents` | `status` | `active` / `inactive` / `error` / `draft`，默认 `draft` |
| `agents` | `model_id` | 外键 `models.id`，`ON DELETE SET NULL`，可空 |
| `agents` | `config` | JSON 完整配置：模型参数、系统提示词、RAG、工具、高级设置等（现有 `AgentConfig` 结构） |
| `agents` | `success_rate` / `call_count_7d` | 运行统计（`Numeric(5,2)` / `Integer`），默认 0 |
| `agents` | `version` | 当前版本号，默认 `v0.1` |
| `agent_versions` | `agent_id` | 外键 `agents.id`，`ON DELETE CASCADE` |
| `agent_versions` | `config` | 该版本配置快照（JSON，可空） |
| `agent_versions` | `is_current` | 当前版本标记（同一 Agent 只应有一个 true） |
| `agent_versions` | `published_by` / `published_at` | 发布者/发布时间（可空） |

- 关系：Agent 1:N AgentVersion（`cascade="all, delete-orphan"`，按 `id desc` 排序）；LLMModel 1:N Agent（`model_id` 可空、`SET NULL`）。
- 无表结构变更。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: Agent 模块接口权限声明

**Files:**
- Modify: `src/modules/agent/api.py`
- Test: `test/test_agent_permissions.py`（新增）、`test/test_route_permission_coverage.py`（共用）

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`）。
- Produces: 10 个 `/agents` 接口按 1.3 表声明权限。

- [ ] Step 1: 编写测试：无权限用户调用创建/列表/详情/更新/删除/启动/停止/发布/版本列表/回滚分别返回 403；具备对应权限可正常调用；无 `agent:publish` 调用发布与回滚返回 403。
- [ ] Step 2: 运行 `pytest test/test_agent_permissions.py -v`，确认失败。
- [ ] Step 3: 按 1.3 表为 10 个接口添加 `require_permission` 依赖。
- [ ] Step 4: 运行 `pytest test/test_agent_permissions.py test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 2: Agent 版本发布/回滚既有行为验证与前端权限控制

**Files:**
- Verify: `src/modules/agent/service.py`（仅验证既有行为，不在本期修改或修复）
- Modify: `app/src/pages/agent/List.tsx`、`Create.tsx`、`Detail.tsx`、`Test.tsx`、`Versions.tsx`、`Monitor.tsx`
- Verify/Modify: `app/src/services/agent.ts`、`app/src/services/api/agent.ts`、`app/src/services/mock/agent.ts`
- Test: `test/test_agent_versions.py`（新增验证测试）

**Interfaces:**
- Consumes: `require_permission`（Task 1）、`hasPermission`（`rbac-plan.md` Task 5）。
- Produces: 验证并记录既有发布/回滚/启停行为（不在本期修改业务逻辑）；前端按钮显隐符合 2.4 表。

- [ ] Step 1: 编写后端验证测试（固定既有行为，不修改业务逻辑）：发布新版本后版本列表新增记录且仅新版本 `is_current=true`，Agent `version` 更新；回滚后当前版本、Agent 配置与版本号一致；删除 Agent 后版本级联清除；启动/停止更新状态。
- [ ] Step 2: 运行 `pytest test/test_agent_versions.py -v` 确认现状；若发现既有缺陷，记录在测试/问题清单中并另立单处理，**不在本期修复**（本期范围仅 S-1～S-6）。
- [ ] Step 3: 前端按 2.4 表实现按钮权限判断：新建 → `agent:create`；编辑 → `agent:update`（页面另需 `agent:list`）；启动/停止 → `agent:update`；删除 → `agent:delete`；发布/回滚 → `agent:publish`；无权限入口不渲染。
- [ ] Step 4: 手工验证管理员与受限角色在 Agent 列表/创建/详情/编辑/版本/测试/监控页的行为；403 提示不崩溃。
- [ ] Step 5: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 3: Agent 模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 4.3.2 Agent 映射、8 验收标准

**Interfaces:**
- Consumes: Task 1～2 产出。
- Produces: AC-BE-08/09 与 AC-REG-01 中 Agent 功能回归验证通过。

- [ ] Step 1: 运行 `pytest test/test_agent_permissions.py test/test_agent_versions.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归 Agent 管理全流程。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
