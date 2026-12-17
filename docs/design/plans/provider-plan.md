# 模型供应商模块实施计划（provider-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让模型供应商模块（供应商 CRUD、连接测试）接入 RBAC 权限校验，并在前端“模型管理 → 供应商”页面按 `provider:*` 权限控制操作入口。

**Architecture:** 前后端分离。后端 `provider` 模块沿用五件套分层（`api.py` → `ProviderService` → `ProviderRepository` → `ModelProvider` 模型），路由层通过 `Depends(require_permission("provider:xxx"))` 声明权限；供应商与模型为 1:N 关系（`models.provider_id`）。前端 `/models/providers` 页面调用模型服务中的供应用接口，按 `provider:list/create/update/delete/test` 控制按钮显隐。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.4 权限编码清单、4.3.2 供应商接口映射、4.3.3 前端权限控制、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 供应商模块权限编码：`provider:list`、`provider:create`、`provider:update`、`provider:delete`、`provider:test`；模块通配 `provider:*`。
- 统一响应 `ResponseSchema`；分页 `PageResult`；业务错误 `BizException(code, message)`；权限拒绝 `code=403, message="无权限执行此操作"`；未登录 `code=401`。
- 本期不修改 `model_providers` 表结构；不新增供应商相关接口或数据级权限。
- 本计划只产出文档，不编写源码；实现阶段遵循分层与类型提示规范。
- 已知现状（本地 SQLite 外键）：`src/infra/database.py` 未启用 SQLite `PRAGMA foreign_keys=ON`，SQLite 默认不执行 `ON DELETE CASCADE / SET NULL`；依赖数据库外键的级联/置空在本地不生效（既有行为，本期不修复，PRD O-8）；相关验证按现状记录，ER 外键语义以 MySQL/启用外键时为设计标准。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **连接测试越权**：无 `provider:test` 调用 `POST /providers/{id}/test` 返回 403，不发起任何外部连接/探测；有 `provider:test` 时保持现有测试行为。
2. **供应商删除与模型关联（既有行为）**：外键设计为 `models.provider_id` `ON DELETE CASCADE`；本地 SQLite 未启用外键且 `delete_provider` 走批量 `delete_by_id`，模型级联删除不生效（既有行为，本期不修复）；前端删除确认提示按现状保留，验证测试据实记录。
3. **供应商 CRUD 权限**：无 `provider:create/update/delete` 调用对应接口返回 403 且数据不被修改；仅有 `provider:list` 只能查看列表/详情。
4. **敏感字段**：供应商响应数据中 `api_key` 的展示/脱敏按现有实现保持，不因新增权限逻辑而扩大暴露范围。
5. **分页与搜索**：`GET /providers` 返回 `PageResult<ProviderRead>`，空数据、关键词搜索与分页边界（page 超出总页数）返回正常空结果，不报 500。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/provider/` 已实现供应商创建、分页列表、详情、更新、删除、测试连接（6 个接口）；`ModelProvider` 模型与 `LLMModel` 通过 `models.provider_id` 形成 1:N 关系。前端模型管理包含 `/models/providers` 页面（`app/src/pages/model/Providers.tsx`），通过模型服务层调用供应商接口。

本期范围（PRD 4.3.2 供应商接口表、4.3.3 前端权限）：为 6 个 `/providers` 接口声明权限；前端供应商页面按钮按权限显隐（新建/编辑/删除/测试连接）；补测试与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 供应商路由 | 6 个路由：创建、列表、详情、更新、删除、测试连接；逐个声明权限 | `src/modules/provider/api.py` |
| 后端-服务 | `ProviderService` | 供应商 CRUD、连接测试、分页查询 | `src/modules/provider/service.py` |
| 后端-仓储 | `ProviderRepository` | `BaseRepository[ModelProvider]` 子类、分页搜索 | `src/modules/provider/repository.py` |
| 后端-模型 | `ModelProvider` ORM | `model_providers` 表映射 | `src/modules/provider/model.py` |
| 后端-Schema | 请求/响应模型 | `ProviderCreate`、`ProviderUpdate`、`ProviderRead` | `src/modules/provider/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权依赖工厂 | `src/core/deps.py` |
| 前端-页面 | 供应商管理页 | 供应商列表、创建/编辑弹窗、删除确认、测试连接 | `app/src/pages/model/Providers.tsx` |
| 前端-服务 | 模型服务 | `modelService` 中供应商相关方法（列表/详情/创建/更新/删除/测试）与类型 | `app/src/services/model.ts`、`app/src/services/api/model.ts`、`app/src/services/mock/model.ts` |
| 前端-路由/菜单 | 模型管理入口 | `/models/providers` 路由需 `provider:list` | `app/src/App.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| POST | `/providers` | 创建供应商 | `provider:create` |
| GET | `/providers` | 供应商列表 | `provider:list` |
| GET | `/providers/{provider_id}` | 供应商详情 | `provider:list` |
| PUT | `/providers/{provider_id}` | 更新供应商 | `provider:update` |
| DELETE | `/providers/{provider_id}` | 删除供应商 | `provider:delete` |
| POST | `/providers/{provider_id}/test` | 测试连接 | `provider:test` |

### 1.4 关键流程

1. **列表**：进入 `/models/providers` → `GET /providers?page&page_size&keyword`（`provider:list`）→ `PageResult<ProviderRead>`。
2. **创建/更新**：弹窗填写名称、类型（openai/anthropic/aliyun/azure/local/custom）、端点地址、API Key、描述 → `POST /providers`（`provider:create`）或 `PUT /providers/{id}`（`provider:update`）。
3. **测试连接**：点击“测试连接” → `POST /providers/{id}/test`（`provider:test`）→ 返回测试结果（成功/失败信息）并在页面提示。
4. **删除**：确认弹窗提示影响（外键设计为关联模型级联删除；本地 SQLite 现状见 Global Constraints）→ `DELETE /providers/{id}`（`provider:delete`）。
5. **权限变更**：无权限操作返回 403，前端按 `hasPermission` 隐藏入口，接口返回 403 时提示“无权限执行此操作”不崩溃。

### 1.5 本期改动点

- 6 个 `/providers` 接口添加 `require_permission(...)` 依赖。
- 前端供应商页面：新建 → `provider:create`；编辑/保存 → `provider:update`；删除 → `provider:delete`；测试连接 → `provider:test`；页面路由 → `provider:list`。
- 补测试：供应商权限接口、前端按钮显隐、回归。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 模型供应商 | `/models/providers` | `provider:list` | 供应商列表、搜索/分页、创建/编辑、删除、测试连接 | `docs/ui/v3_models.html`（模型管理原型，含供应商入口/列表样式参考） |

### 2.2 布局与组件

- **页面头部**：标题“模型供应商”，返回模型管理的入口，按权限显示的“添加供应商”按钮（`provider:create`）。
- **供应商表格**：列包含名称、类型（徽标）、连接状态（已连接/未连接/异常）、端点地址、描述、操作列（测试连接 `provider:test`、编辑 `provider:update`、删除 `provider:delete`）。
- **创建/编辑供应商弹窗**：字段 `name`、`type`（下拉：openai/anthropic/aliyun/azure/local/custom）、`endpoint`、`api_key`、`description`；提交按钮 loading 态；校验错误提示。
- **测试连接反馈**：测试按钮 loading 态，结果 toast/内联提示（成功/失败原因）。
- **删除确认弹窗**：提示“供应商下的模型可能受影响”，确认按钮危险样式。
- **无权限态**：无 `provider:list` 直访 `/models/providers` 显示无权限页；无对应动作权限隐藏按钮；接口 403 提示不崩溃。

### 2.3 交互与状态

- 列表加载/分页/搜索：loading、空态；关键词搜索（如页面已有）重置页码。
- 创建/编辑成功：关闭弹窗、刷新列表、成功提示；失败展示后端业务错误。
- 测试连接：请求中禁用按钮；成功/失败结果在页面内可见。
- 删除成功：刷新列表；失败提示原因。
- 权限变更后刷新页面：菜单/按钮按最新权限渲染。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 路由 `/models/providers` | `provider:list` |
| “添加供应商”按钮、创建弹窗 | `provider:create` |
| “编辑”按钮、编辑弹窗 | `provider:update` |
| “删除”按钮 | `provider:delete` |
| “测试连接”按钮 | `provider:test` |
| 供应商列表/详情 | `provider:list` |

---

## 3. 数据库设计

> 本期不修改表结构；供应商模块使用现有 `model_providers` 表，并与 `models` 形成 1:N 关系。

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class ModelProvider {
        +int id
        +string name
        +string type
        +string status
        +string endpoint
        +string api_key
        +string description
        +datetime created_at
        +datetime updated_at
        +models() list~LLMModel~
        +test_connection() bool
    }

    class LLMModel {
        +int id
        +string name
        +string model_id
        +int provider_id
        +string status
        +int context_length
        +float input_price
        +float output_price
        +string currency
        +bool is_default
    }

    ModelProvider "1" -- "0..*" LLMModel : models.provider_id (CASCADE)
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    MODEL_PROVIDERS ||--o{ MODELS : "provider_id (ON DELETE CASCADE)"

    MODEL_PROVIDERS {
        bigint id PK "自增主键"
        varchar name "供应商名称；最大100"
        varchar type "类型：openai/anthropic/aliyun/azure/local/custom；最大50"
        varchar status "状态：connected/disconnected/error；默认 disconnected；最大50"
        varchar endpoint "API端点地址；最大500"
        text api_key "API密钥（加密存储），可空"
        varchar description "供应商描述；最大500，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    MODELS {
        bigint id PK
        varchar name "模型名称；最大100"
        varchar model_id UK "模型标识符；最大100；唯一"
        bigint provider_id FK "→ model_providers.id ON DELETE CASCADE"
        varchar capabilities "能力标签，逗号分隔；最大500；可空"
        int context_length "上下文窗口大小；默认 4096"
        varchar status "状态：available/unavailable/rate_limited；最大50"
        numeric input_price "输入价格（每1K tokens）；Numeric(10,6)"
        numeric output_price "输出价格（每1K tokens）；Numeric(10,6)"
        varchar currency "货币单位；默认 USD；最大10"
        boolean is_default "是否默认模型；默认 false"
        text description "模型描述；可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }
```

### 3.3 字段说明与约束

| 字段 | 类型/长度 | 说明 |
|---|---|---|
| `model_providers.name` | `VARCHAR(100)` | 供应商名称（如 OpenAI） |
| `model_providers.type` | `VARCHAR(50)` | 枚举：`openai` / `anthropic` / `aliyun` / `azure` / `local` / `custom` |
| `model_providers.status` | `VARCHAR(50)` | 枚举：`connected` / `disconnected` / `error`，默认 `disconnected` |
| `model_providers.endpoint` | `VARCHAR(500)` | API 端点地址；必填 |
| `model_providers.api_key` | `TEXT` | 可空；敏感信息，响应按现有契约处理，不新增泄露 |
| `model_providers.description` | `VARCHAR(500)` | 可空 |

- 一个供应商拥有多个模型；模型删除不影响供应商；外键设计为删除供应商时其模型随 `ON DELETE CASCADE` 删除；本地 SQLite 未启用外键且批量删除时不生效（既有行为，本期不修复）。
- 无额外唯一约束与索引（按现有模型定义）。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 供应商模块接口权限声明

**Files:**
- Modify: `src/modules/provider/api.py`
- Test: `test/test_provider_permissions.py`（新增）、`test/test_route_permission_coverage.py`（共用）

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`）。
- Produces: 6 个 `/providers` 接口按 1.3 表声明权限。

- [ ] Step 1: 编写测试：无权限用户调用创建/列表/详情/更新/删除/测试连接分别返回 403；具备对应权限可正常调用；无 `provider:test` 调用测试连接时不触发连接测试逻辑。
- [ ] Step 2: 运行 `pytest test/test_provider_permissions.py -v`，确认失败。
- [ ] Step 3: 按 1.3 表为 6 个接口添加 `require_permission` 依赖。
- [ ] Step 4: 运行 `pytest test/test_provider_permissions.py test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 2: 前端供应商页面权限控制

**Files:**
- Modify: `app/src/pages/model/Providers.tsx`
- Verify/Modify: `app/src/services/model.ts`、`app/src/services/api/model.ts`、`app/src/services/mock/model.ts`（类型与方法保持一致）
- Verify: `app/src/App.tsx`（`/models/providers` 路由由 `rbac-plan.md` Task 6 统一加 `provider:list`）

**Interfaces:**
- Consumes: `hasPermission(code)`（`rbac-plan.md` Task 5）。
- Produces: 供应商页按钮显隐：新建 → `provider:create`；编辑 → `provider:update`；删除 → `provider:delete`；测试连接 → `provider:test`。

- [ ] Step 1: 按 2.4 表列出验收清单（含无权限隐藏与 403 提示不崩溃）。
- [ ] Step 2: 实现按钮权限判断；无权限入口不渲染。
- [ ] Step 3: 手工验证：管理员可完成供应商列表/创建/编辑/测试/删除；受限角色看不到无权限按钮，直访 `/models/providers` 无 `provider:list` 时显示无权限页。
- [ ] Step 4: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 3: 供应商模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 4.3.2 供应商映射、8 验收标准

**Interfaces:**
- Consumes: Task 1～2 产出。
- Produces: AC-BE-08/09 与 AC-REG-01 中供应商功能回归验证通过。

- [ ] Step 1: 运行 `pytest test/test_provider_permissions.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归供应商页面及测试连接。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
