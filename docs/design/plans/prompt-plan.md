# Prompt 管理模块实施计划（prompt-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让 Prompt 管理模块（Prompt CRUD、版本发布/回滚、版本列表）接入 RBAC 权限校验，并在前端 Prompt 管理页面按 `prompt:*` 权限控制入口与操作按钮。

**Architecture:** 前后端分离。后端 `prompt` 模块沿用五件套分层（`api.py` → `PromptService` → `PromptRepository` → `Prompt`/`PromptVersion` 模型），路由层通过 `Depends(require_permission("prompt:xxx"))` 声明权限；Prompt 与版本为 1:N 关系（`prompt_versions.prompt_id` 外键级联）。前端 `/prompts`、创建/编辑、版本页调用 Prompt 服务层，按 `prompt:list/create/update/delete/publish` 控制按钮与路由。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.4 权限编码清单、4.3.2 Prompt 接口映射、4.3.3 前端权限控制、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- Prompt 模块权限编码：`prompt:list`、`prompt:create`、`prompt:update`、`prompt:delete`、`prompt:publish`（发布与回滚）；模块通配 `prompt:*`。
- 统一响应 `ResponseSchema`；分页 `PageResult`；业务错误 `BizException(code, message)`；权限拒绝 `code=403, message="无权限执行此操作"`；未登录 `code=401`。
- 本期不修改 `prompts`、`prompt_versions` 表结构；不新增 Prompt 相关接口或数据级权限。
- 本计划只产出文档，不编写源码；实现阶段遵循分层与类型提示规范。
- 已知现状（本地 SQLite 外键）：`src/infra/database.py` 未启用 SQLite `PRAGMA foreign_keys=ON`，SQLite 默认不执行 `ON DELETE CASCADE / SET NULL`；依赖数据库外键的级联/置空在本地不生效（既有行为，本期不修复，PRD O-8）；相关验证按现状记录，ER 外键语义以 MySQL/启用外键时为设计标准。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **发布/回滚越权**：无 `prompt:publish` 调用 `POST /prompts/{id}/publish` 或 `/rollback` 返回 403，版本状态与当前版本不变；仅有 `prompt:update` 不能发布。
2. **编辑页组合权限**：`/prompts/:id/edit` 需 `prompt:update` + `prompt:list`（回填详情）；缺任一权限显示无权限页，且不发起 `GET /prompts/{id}`。
3. **版本号与当前版本唯一性**：发布新版本后 `prompt_versions` 中原 `is_current=true` 记录被置为 false、新记录为 true；回滚后当前版本指向目标版本，`Prompt.version` 同步更新（按现有实现验证，不出现两个当前版本）。
4. **删除 Prompt 的级联（既有行为）**：外键设计为 `prompt_versions.prompt_id` `ON DELETE CASCADE`；本地 SQLite 未启用外键且 `delete_prompt` 走批量 `delete_by_id`，版本清理不生效（既有行为，本期不修复）；不存在的 Prompt 删除行为按现状记录（可能返回成功），不要求报错。
5. **创建/编辑校验**：`name`、`content` 必填；`tags`/`variables` 为 JSON 数组结构按现有 Schema 校验，非法结构返回参数错误而非 500。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/prompt/` 已实现 Prompt 创建、分页列表、详情、更新、删除、发布新版本、版本列表、回滚版本（8 个接口）；`Prompt` 与 `PromptVersion` 模型通过 `versions` 关系（`order_by=PromptVersion.id.desc()`、`lazy="selectin"`）关联，`PromptVersion` 保存 `content` 快照、`changelog`、`is_current`、`published_by`、`published_at`。前端有 `/prompts`、`/prompts/create`、`/prompts/:id/edit`、`/prompts/:id/versions` 页面（原型 `docs/ui/v4_prompts.html`）。

本期范围（PRD 4.3.2 Prompt 接口表、4.3.3 前端权限）：为 8 个 `/prompts` 接口声明权限；前端 Prompt 页面按钮与路由按权限（含组合权限）显隐；补测试与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | Prompt 路由 | 8 个路由：创建、列表、详情、更新、删除、发布、版本列表、回滚；逐个声明权限 | `src/modules/prompt/api.py` |
| 后端-服务 | `PromptService` | Prompt CRUD、发布新版本（生成快照）、回滚、版本列表 | `src/modules/prompt/service.py` |
| 后端-仓储 | `PromptRepository` | `BaseRepository[Prompt]` 子类、分页搜索 | `src/modules/prompt/repository.py` |
| 后端-模型 | `Prompt`、`PromptVersion` ORM | `prompts`、`prompt_versions` 表映射与关系 | `src/modules/prompt/model.py` |
| 后端-Schema | 请求/响应模型 | `PromptCreate`、`PromptUpdate`、`PromptRead`、`PromptVersionRead`、`PromptVariableSchema` 等 | `src/modules/prompt/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权依赖工厂 | `src/core/deps.py` |
| 前端-页面 | Prompt 列表/创建编辑/版本 | 列表、创建/编辑表单、变量管理+预览、版本列表与回滚 | `app/src/pages/prompt/List.tsx`、`Create.tsx`、`Versions.tsx` |
| 前端-服务 | Prompt 服务 | Prompt CRUD、发布、版本、回滚接口与类型 | `app/src/services/prompt.ts`、`app/src/services/api/prompt.ts`、`app/src/services/mock/prompt.ts` |
| 前端-路由/菜单 | Prompt 管理入口 | `/prompts` 菜单需 `prompt:list`；创建/编辑/版本路由按权限 | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| POST | `/prompts` | 创建 Prompt | `prompt:create` |
| GET | `/prompts` | Prompt 列表 | `prompt:list` |
| GET | `/prompts/{prompt_id}` | Prompt 详情 | `prompt:list` |
| PUT | `/prompts/{prompt_id}` | 更新 Prompt | `prompt:update` |
| DELETE | `/prompts/{prompt_id}` | 删除 Prompt | `prompt:delete` |
| POST | `/prompts/{prompt_id}/publish` | 发布新版本 | `prompt:publish` |
| GET | `/prompts/{prompt_id}/versions` | 版本列表 | `prompt:list` |
| POST | `/prompts/{prompt_id}/rollback` | 回滚版本 | `prompt:publish` |

### 1.4 关键流程

1. **列表**：`/prompts` → `GET /prompts?page&page_size&keyword`（`prompt:list`）→ `PageResult<PromptRead>`。
2. **创建 Prompt**：`/prompts/create`（`prompt:create`）→ 填写名称、描述、分类、标签、正文、变量定义 → `POST /prompts`（`prompt:create`）；页面提供变量管理与预览。
3. **编辑 Prompt**：`/prompts/:id/edit`（`prompt:update` + `prompt:list`）→ `GET /prompts/{id}` 回填 → `PUT /prompts/{id}`（`prompt:update`）；支持编辑保存并发布（发布需 `prompt:publish`）。
4. **发布新版本**：`POST /prompts/{id}/publish`（`prompt:publish`）→ 生成版本快照、更新 `Prompt.version`/`status`、`PromptVersion.is_current`。
5. **版本列表/回滚**：`GET /prompts/{id}/versions`（`prompt:list`）→ 选择版本 → `POST /prompts/{id}/rollback`（`prompt:publish`）→ 将目标版本设为当前并更新 Prompt 内容/版本。
6. **删除 Prompt**：`DELETE /prompts/{id}`（`prompt:delete`）→ 按外键设计版本级联删除（本地 SQLite 现状见 Global Constraints）。

### 1.5 本期改动点

- 8 个 `/prompts` 接口添加 `require_permission(...)` 依赖。
- 前端 Prompt 页：新建 → `prompt:create`；编辑/保存 → `prompt:update`（编辑页另需 `prompt:list`）；删除 → `prompt:delete`；发布/回滚 → `prompt:publish`；菜单/路由 `/prompts`、版本页 → `prompt:list`。
- 补测试：Prompt 接口权限、发布/回滚与组合权限、回归。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| Prompt 列表 | `/prompts` | `prompt:list` | 列表、搜索/筛选、新建/编辑/删除/版本入口 | `docs/ui/v4_prompts.html` |
| 创建 Prompt | `/prompts/create` | `prompt:create` | 名称、描述、分类、标签、正文、变量管理与预览 | `docs/ui/v4_prompts.html`（表单样式参考） |
| 编辑 Prompt | `/prompts/:id/edit` | `prompt:update` + `prompt:list` | 回填详情后编辑/保存/发布 | `docs/ui/v4_prompts.html`（表单样式参考） |
| 版本列表 | `/prompts/:id/versions` | `prompt:list` | 版本列表、查看内容、回滚（按钮需 `prompt:publish`） | `docs/ui/v4_prompts.html`（版本视图参考） |

### 2.2 布局与组件

- **Prompt 列表页**：标题“Prompt 管理”、搜索框、分类筛选、按权限显示的“新建 Prompt”按钮（`prompt:create`）；表格列：名称、描述、分类、标签、版本、状态（草稿/已发布徽标）、操作列（编辑 `prompt:update`、版本 `prompt:list`、删除 `prompt:delete`）；分页组件。
- **创建/编辑表单**：基础信息（名称、描述、分类、标签）、正文编辑器（等宽文本域）、变量管理（添加/删除变量：名称、类型 string/number/boolean/text、描述、默认值、必填）、实时预览（变量替换高亮）；保存按钮、发布按钮（需 `prompt:publish`）。
- **版本列表**：版本号、变更说明、是否当前版本、发布人/发布时间、查看内容（抽屉/弹窗）；回滚按钮（`prompt:publish`）+ 二次确认。
- **删除确认弹窗**：提示版本历史一并删除。
- **无权限态**：无 `prompt:list` 菜单隐藏、直访 `/prompts` 无权限页；无 `prompt:create` 不渲染新建按钮；无 `prompt:update` 不渲染编辑按钮；缺组合权限时对应路由显示无权限页；403 提示不崩溃。

### 2.3 交互与状态

- 列表/搜索/分页：loading、空态；筛选变化重置页码。
- 创建/编辑成功：跳转列表/详情并提示；失败展示业务错误。
- 发布成功：刷新版本状态/当前版本号；回滚成功：刷新详情与版本列表。
- 删除成功：刷新当前页（页空回退）。
- 权限变更后刷新页面：菜单、按钮、路由按最新权限生效。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 侧边栏“Prompt 管理”、路由 `/prompts`、`/prompts/:id/versions` | `prompt:list` |
| 路由 `/prompts/create`、“新建 Prompt”按钮 | `prompt:create` |
| 路由 `/prompts/:id/edit`、“编辑”按钮 | `prompt:update` + `prompt:list` |
| “删除”按钮 | `prompt:delete` |
| “发布”按钮、版本页“回滚”按钮 | `prompt:publish` |
| Prompt 列表/搜索/详情/版本列表 | `prompt:list` |

---

## 3. 数据库设计

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class Prompt {
        +int id
        +string name
        +string description
        +string category
        +list tags
        +string content
        +list variables
        +string version
        +string status
        +string created_by
        +datetime created_at
        +datetime updated_at
        +versions() list~PromptVersion~
        +publish(changelog, published_by) PromptVersion
        +rollback(version) void
    }

    class PromptVersion {
        +int id
        +int prompt_id
        +string version
        +string content
        +string changelog
        +bool is_current
        +string published_by
        +datetime published_at
        +datetime created_at
        +datetime updated_at
        +prompt() Prompt
    }

    Prompt "1" -- "0..*" PromptVersion : prompt_versions.prompt_id (CASCADE)
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    PROMPTS ||--o{ PROMPT_VERSIONS : "prompt_id (ON DELETE CASCADE)"

    PROMPTS {
        bigint id PK "自增主键"
        varchar name "Prompt名称；最大200"
        varchar description "描述；最大500，可空"
        varchar category "分类；最大50；默认 general"
        json tags "标签列表，JSON 数组；可空"
        text content "Prompt 正文内容"
        json variables "变量定义，JSON 数组；可空"
        varchar version "当前版本号；最大50；默认 v0.1"
        varchar status "状态：draft/published；最大50；默认 draft"
        varchar created_by "创建者；最大100，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    PROMPT_VERSIONS {
        bigint id PK "自增主键"
        bigint prompt_id FK "所属 Prompt ID → prompts.id ON DELETE CASCADE"
        varchar version "版本号；最大50"
        text content "该版本的内容快照"
        varchar changelog "变更说明；最大500，可空"
        boolean is_current "是否为当前版本；默认 false"
        varchar published_by "发布者；最大100，可空"
        datetime published_at "发布时间，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }
```

### 3.3 字段说明与约束

| 表 | 字段 | 类型/长度 | 说明 |
|---|---|---|---|
| `prompts` | `category` | `VARCHAR(50)` | 默认 `general`；可分类/筛选 |
| `prompts` | `tags` | `JSON` | 标签数组，可空 |
| `prompts` | `variables` | `JSON` | 变量定义数组：`{name, type, description, defaultValue, required}`（对应前端 `PromptVariableSchema`） |
| `prompts` | `version` | `VARCHAR(50)` | 默认 `v0.1`，发布/回滚后同步 |
| `prompts` | `status` | `VARCHAR(50)` | `draft` / `published`，默认 `draft` |
| `prompt_versions` | `prompt_id` | `BIGINT` | 外键 `prompts.id`，`ON DELETE CASCADE` |
| `prompt_versions` | `version` | `VARCHAR(50)` | 版本号（如 `v1.0`）；同一 Prompt 下当前版本由 `is_current` 标识 |
| `prompt_versions` | `content` | `TEXT` | 该版本正文快照（与 `prompts.content` 发布时一致） |
| `prompt_versions` | `is_current` | `BOOLEAN` | 当前版本标记，默认 false；同一 Prompt 只应有一个 true |
| `prompt_versions` | `published_by` / `published_at` | `VARCHAR(100)` / `DATETIME` | 发布人与发布时间（可空） |

- 关系：1 个 Prompt 拥有 0..N 个版本；按外键设计删除 Prompt 级联删除版本（本地 SQLite 现状见 Global Constraints）。
- 查询关系：`Prompt.versions` 按 `id desc` 排序、`lazy="selectin"` 预加载。
- 无新增表；不改变索引/约束（外键级联为设计定义，本地 SQLite 现状见 Global Constraints）。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: Prompt 模块接口权限声明

**Files:**
- Modify: `src/modules/prompt/api.py`
- Test: `test/test_prompt_permissions.py`（新增）、`test/test_route_permission_coverage.py`（共用）

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`）。
- Produces: 8 个 `/prompts` 接口按 1.3 表声明权限。

- [ ] Step 1: 编写测试：无权限用户调用创建/列表/详情/更新/删除/发布/版本列表/回滚分别返回 403；具备对应权限可正常调用；无 `prompt:publish` 调用发布与回滚返回 403。
- [ ] Step 2: 运行 `pytest test/test_prompt_permissions.py -v`，确认失败。
- [ ] Step 3: 按 1.3 表为 8 个接口添加 `require_permission` 依赖。
- [ ] Step 4: 运行 `pytest test/test_prompt_permissions.py test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 5: 按用户指定的 commit message 提交。

### Task 2: Prompt 版本发布/回滚既有行为验证与前端权限控制

**Files:**
- Verify: `src/modules/prompt/service.py`（仅验证既有行为，不在本期修改或修复）
- Modify: `app/src/pages/prompt/List.tsx`、`app/src/pages/prompt/Create.tsx`、`app/src/pages/prompt/Versions.tsx`
- Verify/Modify: `app/src/services/prompt.ts`、`app/src/services/api/prompt.ts`、`app/src/services/mock/prompt.ts`
- Test: `test/test_prompt_versions.py`（新增验证测试）

**Interfaces:**
- Consumes: `require_permission`（Task 1）、`hasPermission`（`rbac-plan.md` Task 5）。
- Produces: 验证并记录既有发布/回滚行为（不在本期修改业务逻辑）；前端按钮显隐符合 2.4 表。

- [ ] Step 1: 编写后端验证测试（固定既有行为，不修改业务逻辑）：发布新版本后版本列表新增记录且当前版本唯一；回滚后当前版本、Prompt 内容与版本号一致；删除 Prompt 后版本现状据实记录（本地 SQLite 下可能不清理，既有行为，不修复）。
- [ ] Step 2: 运行 `pytest test/test_prompt_versions.py -v` 确认现状；若发现既有缺陷，记录在测试/问题清单中并另立单处理，**不在本期修复**（本期范围仅 S-1～S-6）。
- [ ] Step 3: 前端按 2.4 表实现按钮权限判断：新建 → `prompt:create`；编辑 → `prompt:update`（页面另需 `prompt:list`）；删除 → `prompt:delete`；发布/回滚 → `prompt:publish`；无权限入口不渲染。
- [ ] Step 4: 手工验证管理员与受限角色在 Prompt 列表/创建/编辑/版本页的行为；403 提示不崩溃。
- [ ] Step 5: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 3: Prompt 模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 4.3.2 Prompt 映射、8 验收标准

**Interfaces:**
- Consumes: Task 1～2 产出。
- Produces: AC-BE-08/09 与 AC-REG-01 中 Prompt 功能回归验证通过。

- [ ] Step 1: 运行 `pytest test/test_prompt_permissions.py test/test_prompt_versions.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归 Prompt 管理全流程。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
