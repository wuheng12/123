# 模型管理模块实施计划（model-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让模型管理模块（模型 CRUD）接入 RBAC 权限校验，并在前端模型管理页面按 `model:*` 权限与 `provider:list` 依赖权限控制入口与操作按钮。

**Architecture:** 前后端分离。后端 `model` 模块沿用五件套分层（`api.py` → `ModelService` → `ModelRepository` → `LLMModel` 模型），路由层通过 `Depends(require_permission("model:xxx"))` 声明权限；模型属于某个供应商（`models.provider_id` 外键，N:1）。前端 `/models` 页面调用模型服务层完成列表/详情/创建/编辑/删除，创建与编辑页面需要加载供应商下拉（`provider:list`）。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.4 权限编码清单、4.3.2 模型接口映射、4.3.3 前端权限控制与跨模块依赖、O-6 模型测试接口不做、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 模型模块权限编码：`model:list`、`model:create`、`model:update`、`model:delete`；模块通配 `model:*`。
- 统一响应 `ResponseSchema`；分页 `PageResult`；业务错误 `BizException(code, message)`；权限拒绝 `code=403, message="无权限执行此操作"`；未登录 `code=401`。
- 本期不修改 `models` 表结构；不新增模型测试接口（PRD O-6）；`/models/:id/test` 页面沿用现状，路由权限为 `model:list`。
- 本计划只产出文档，不编写源码；实现阶段遵循分层与类型提示规范。
- 已知现状（本地 SQLite 外键）：`src/infra/database.py` 未启用 SQLite `PRAGMA foreign_keys=ON`，SQLite 默认不执行 `ON DELETE CASCADE / SET NULL`；依赖数据库外键的级联/置空在本地不生效（既有行为，本期不修复，PRD O-8）；相关验证按现状记录，ER 外键语义以 MySQL/启用外键时为设计标准。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **组合权限（模型创建/编辑页）**：`/models/create` 需 `model:create` + `provider:list`；`/models/:id/edit` 需 `model:update` + `model:list` + `provider:list`，缺任一权限时路由显示无权限页、对应入口隐藏。
2. **供应商下拉不可用**：缺少 `provider:list` 时不应渲染创建/编辑页面并触发无权限的供应商列表请求；页面不得崩溃或白屏。
3. **模型 CRUD 越权**：无 `model:create/update/delete` 调用对应接口返回 403 且数据不变；仅有 `model:list` 只能查看。
4. **唯一标识与供应商校验（既有行为）**：`create_model` 时校验 `model_id` 唯一与供应商存在（按现状）；`ModelUpdate` 不含 `provider_id`/`model_id` 字段，更新接口不接受/不校验这两个字段（既有行为，本期不修复；编辑页供应商下拉仅回显/满足 PRD 组合权限，不提交变更）。
5. **默认模型与删除影响（既有行为）**：删除模型后按外键设计关联 Agent 的 `model_id` 置空（不级联删 Agent）；本地 SQLite 未启用外键且 `delete_model` 走批量 `delete_by_id`，置空不生效（既有行为，本期不修复）；`is_default` 唯一性行为按现状验证记录。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/model/` 已实现模型的添加、分页列表、详情、更新、删除（5 个接口）；`LLMModel` 模型定义了 `name`、`model_id`（唯一）、`provider_id`、`capabilities`（逗号分隔字符串）、`context_length`、`status`、`input_price`/`output_price`、`currency`、`is_default`、`description` 等字段。前端有 `/models`、`/models/create`、`/models/:id/edit`、`/models/:id/test` 页面（原型见 `docs/ui/v3_models.html`）；创建/编辑页调用 `getProviders` 加载供应商下拉。

本期范围（PRD 4.3.2 模型接口表、4.3.3 前端权限）：为 5 个 `/models` 接口声明权限；前端模型页面按钮与路由按权限（含组合权限）显隐；补测试与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 模型路由 | 5 个路由：创建、列表、详情、更新、删除；逐个声明权限 | `src/modules/model/api.py` |
| 后端-服务 | `ModelService` | 模型 CRUD、分页查询、供应商关联校验/默认模型处理 | `src/modules/model/service.py` |
| 后端-仓储 | `ModelRepository` | `BaseRepository[LLMModel]` 子类、分页搜索 | `src/modules/model/repository.py` |
| 后端-模型 | `LLMModel` ORM | `models` 表映射；`provider` 关系 `lazy="selectin"` | `src/modules/model/model.py` |
| 后端-Schema | 请求/响应模型 | `ModelCreate`、`ModelUpdate`、`ModelRead` | `src/modules/model/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权依赖工厂 | `src/core/deps.py` |
| 前端-页面 | 模型列表/创建/测试 | 模型列表（增删改查入口）、创建/编辑表单、测试页 | `app/src/pages/model/List.tsx`、`Create.tsx`、`Test.tsx` |
| 前端-服务 | 模型服务 | 模型 CRUD 与供应商列表接口 | `app/src/services/model.ts`、`app/src/services/api/model.ts`、`app/src/services/mock/model.ts` |
| 前端-路由/菜单 | 模型管理入口 | `/models` 菜单需 `model:list`；`/models/create`、`/models/:id/edit` 按组合权限 | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| POST | `/models` | 添加模型 | `model:create` |
| GET | `/models` | 模型列表 | `model:list` |
| GET | `/models/{model_id}` | 模型详情 | `model:list` |
| PUT | `/models/{model_id}` | 更新模型 | `model:update` |
| DELETE | `/models/{model_id}` | 删除模型 | `model:delete` |

### 1.4 关键流程

1. **模型列表**：进入 `/models` → `GET /models?page&page_size&keyword`（`model:list`）→ 分页返回 `ModelRead`。
2. **添加模型**：`/models/create`（需 `model:create` + `provider:list`）→ 页面加载供应商列表 `GET /providers`（`provider:list`）→ 填写名称、模型标识、供应商、能力、上下文长度、价格、默认标记、描述 → `POST /models`（`model:create`）。
3. **编辑模型**：`/models/:id/edit`（需 `model:update` + `model:list` + `provider:list`）→ 先 `GET /models/{id}` 回填（`model:list`）→ 加载供应商下拉（`provider:list`）→ `PUT /models/{id}`（`model:update`）。
4. **删除模型**：确认弹窗 → `DELETE /models/{id}`（`model:delete`）→ 按外键设计置空关联 Agent 的 `model_id`（本地 SQLite 现状见 Global Constraints）。
5. **模型测试页**：`/models/:id/test` 需 `model:list`；后端无独立测试接口（O-6），沿用现状。
6. **权限变更**：越权请求 403，前端隐藏入口/展示无权限页。

### 1.5 本期改动点

- 5 个 `/models` 接口添加 `require_permission(...)` 依赖。
- 前端模型页：新建 → `model:create`（另需 `provider:list`）；编辑 → `model:update` + `model:list` + `provider:list`；删除 → `model:delete`；菜单/路由 `/models` → `model:list`。
- 补测试：模型接口权限、组合权限路由、回归。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 模型列表 | `/models` | `model:list` | 模型列表、搜索/筛选、新建/编辑/删除/测试入口 | `docs/ui/v3_models.html` |
| 添加模型 | `/models/create` | `model:create` + `provider:list` | 模型表单（含供应商下拉） | `docs/ui/v3_models.html`（表单样式参考） |
| 编辑模型 | `/models/:id/edit` | `model:update` + `model:list` + `provider:list` | 回填模型详情后编辑 | `docs/ui/v3_models.html`（表单样式参考） |
| 模型测试 | `/models/:id/test` | `model:list` | 沿用现状，无新增后端接口 | `docs/ui/v3_models.html`（测试视图参考） |
| 模型供应商 | `/models/providers` | `provider:list` | 见 `provider-plan.md` | `docs/ui/v3_models.html` |

### 2.2 布局与组件

- **模型列表页**：标题“模型管理”、搜索/筛选区（供应商、状态、关键词）、按权限显示的“添加模型”按钮（`model:create` + `provider:list`）；表格列：模型名称、模型标识、供应商、能力标签、上下文长度、状态、价格、操作列（编辑 `model:update`、删除 `model:delete`、测试入口 `model:list`）；分页组件。
- **添加/编辑表单**：字段 `name`、`model_id`、`provider_id`（仅创建时可选，数据来自供应商列表；编辑时只读回显，`ModelUpdate` 不接受）、`capabilities`（多选/标签）、`context_length`、`status`、`input_price`、`output_price`、`currency`、`is_default`、`description`；提交按钮 loading；校验错误提示。
- **删除确认弹窗**：提示“关联 Agent 的模型绑定将被置空”等影响说明，确认按钮危险样式。
- **无权限态**：无 `model:list` 时不显示菜单、直访 `/models` 显示无权限页；无 `model:create` 或 `provider:list` 时不渲染“添加模型”按钮；无 `model:update` 不渲染编辑入口；缺组合权限（如 `model:create` 但无 `provider:list`）时按钮隐藏、直访 `/models/create` 或编辑页显示无权限页。

### 2.3 交互与状态

- 列表加载/筛选/分页：loading、空态；筛选条件变化重置第 1 页。
- 添加/编辑成功：跳转列表或详情并提示成功；失败展示后端业务错误（如 `model_id` 重复）。
- 删除成功：刷新列表；当前页删空回退上一页。
- 供应商下拉加载失败（403 之外错误）：显示错误提示不白屏；403 按无权限处理。
- 权限变更后刷新页面：菜单、按钮、路由按最新权限生效。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 侧边栏“模型管理”、路由 `/models`、`/models/:id/test` | `model:list` |
| 路由 `/models/create`、“添加模型”按钮 | `model:create` + `provider:list`（缺任一则隐藏按钮，路由显示无权限页） |
| 路由 `/models/:id/edit`、“编辑”按钮 | `model:update` + `model:list` + `provider:list` |
| “删除”按钮 | `model:delete` |
| 模型列表/搜索/详情 | `model:list` |

---

## 3. 数据库设计

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class LLMModel {
        +int id
        +string name
        +string model_id
        +int provider_id
        +string capabilities
        +int context_length
        +string status
        +float input_price
        +float output_price
        +string currency
        +bool is_default
        +string description
        +datetime created_at
        +datetime updated_at
        +provider() ModelProvider
    }

    class ModelProvider {
        +int id
        +string name
        +string type
        +string status
        +string endpoint
        +string description
        +models() list~LLMModel~
    }

    class Agent {
        +int id
        +string name
        +int model_id
        +string status
    }

    ModelProvider "1" -- "0..*" LLMModel : provider_id (CASCADE)
    LLMModel "1" -- "0..*" Agent : model_id (SET NULL)
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    MODEL_PROVIDERS ||--o{ MODELS : "provider_id (ON DELETE CASCADE)"
    MODELS ||--o{ AGENTS : "model_id (ON DELETE SET NULL)"

    MODELS {
        bigint id PK "自增主键"
        varchar name "模型显示名称；最大100"
        varchar model_id UK "模型标识符，如 gpt-4；最大100；唯一"
        bigint provider_id FK "所属供应商ID → model_providers.id ON DELETE CASCADE"
        varchar capabilities "能力标签，逗号分隔（function_call,vision,streaming）；最大500；可空"
        int context_length "上下文窗口大小；默认 4096"
        varchar status "状态：available/unavailable/rate_limited；默认 available；最大50"
        numeric input_price "输入价格（每1K tokens）；Numeric(10,6)；默认 0"
        numeric output_price "输出价格（每1K tokens）；Numeric(10,6)；默认 0"
        varchar currency "货币单位；默认 USD；最大10"
        boolean is_default "是否默认模型；默认 false"
        text description "模型描述；可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    MODEL_PROVIDERS {
        bigint id PK
        varchar name "供应商名称；最大100"
        varchar type "供应商类型；最大50"
        varchar status "连接状态；最大50"
        varchar endpoint "API端点地址；最大500"
        text api_key "API密钥（加密存储），可空"
        varchar description "描述；最大500，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    AGENTS {
        bigint id PK
        varchar name "Agent名称；最大200"
        text description "描述，可空"
        varchar type "类型；最大50"
        varchar status "状态；最大50"
        bigint model_id FK "关联模型ID → models.id ON DELETE SET NULL，可空"
        json config "完整配置，可空"
        numeric success_rate "成功率 %；Numeric(5,2)"
        int call_count_7d "近7天调用次数"
        varchar version "当前版本号；最大50"
        varchar created_by "创建者；最大100，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }
```

### 3.3 字段说明与约束

| 字段 | 类型/长度 | 说明 |
|---|---|---|
| `models.name` | `VARCHAR(100)` | 模型显示名称 |
| `models.model_id` | `VARCHAR(100)` | 模型标识符（如 `gpt-4`），唯一 |
| `models.provider_id` | `BIGINT` | 外键 `model_providers.id`，`ON DELETE CASCADE`；`provider` 关系 `lazy="selectin"` |
| `models.capabilities` | `VARCHAR(500)` | 逗号分隔能力标签：`function_call`、`vision`、`streaming` |
| `models.context_length` | `INT` | 上下文窗口大小，默认 4096 |
| `models.status` | `VARCHAR(50)` | `available` / `unavailable` / `rate_limited`，默认 `available` |
| `models.input_price` / `output_price` | `NUMERIC(10,6)` | 每 1K tokens 价格，默认 0 |
| `models.currency` | `VARCHAR(10)` | 默认 `USD` |
| `models.is_default` | `BOOLEAN` | 是否默认模型，默认 `false` |
| `models.description` | `TEXT` | 可空 |

- 约束：`model_id` 唯一；外键设计：删除供应商时模型级联删除、删除模型时关联 `agents.model_id` 置空（`ON DELETE SET NULL`）；本地 SQLite 未启用外键且部分服务走批量 `delete_by_id`，级联/置空不生效（既有行为，本期不修复）。
- 无新增索引/表结构变更。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 模型模块接口权限声明

**Files:**
- Modify: `src/modules/model/api.py`
- Test: `test/test_model_permissions.py`（新增）、`test/test_route_permission_coverage.py`（共用）

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`）。
- Produces: 5 个 `/models` 接口按 1.3 表声明权限。

- [ ] Step 1: 编写测试：无权限用户调用创建/列表/详情/更新/删除分别返回 403；具备对应权限可正常调用。
- [ ] Step 2: 运行 `pytest test/test_model_permissions.py -v`，确认失败。
- [ ] Step 3: 按 1.3 表为 5 个接口添加 `require_permission` 依赖。
- [ ] Step 4: 运行 `pytest test/test_model_permissions.py test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 2: 前端模型页面权限控制（含组合权限）

**Files:**
- Modify: `app/src/pages/model/List.tsx`、`app/src/pages/model/Create.tsx`
- Verify/Modify: `app/src/pages/model/Test.tsx`（只读页面，权限由路由守卫控制）
- Verify/Modify: `app/src/services/model.ts`、`app/src/services/api/model.ts`、`app/src/services/mock/model.ts`
- Verify: `app/src/App.tsx`（路由组合权限由 `rbac-plan.md` Task 6 统一接入）

**Interfaces:**
- Consumes: `hasPermission(code)`（`rbac-plan.md` Task 5）。
- Produces: 模型页按钮显隐：新建 → `model:create` + `provider:list`（缺任一隐藏）；编辑 → `model:update` + `model:list` + `provider:list`；删除 → `model:delete`；路由组合权限按 PRD 表 2。

- [ ] Step 1: 按 2.4 表列出验收清单，特别覆盖组合权限缺失场景（有 `model:create` 无 `provider:list`）。
- [ ] Step 2: 实现列表页按钮权限判断与创建/编辑页依赖权限判断；缺 `provider:list` 时“添加模型”按钮隐藏、进入创建/编辑页显示无权限页，不发起供应商列表请求。
- [ ] Step 3: 手工验证：管理员可完成模型列表/创建/编辑/删除；受限角色按钮不可见；直访无权限路由显示无权限页；403 提示不崩溃。
- [ ] Step 4: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 3: 模型模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 4.3.2 模型映射、4.3.3 表 2 跨模块依赖、8 验收标准

**Interfaces:**
- Consumes: Task 1～2 产出。
- Produces: AC-BE-08/09 与 AC-REG-01 中模型功能回归验证通过。

- [ ] Step 1: 运行 `pytest test/test_model_permissions.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归模型管理页面及组合权限场景。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
