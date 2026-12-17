# 知识库管理模块实施计划（knowledge-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让知识库管理模块（知识库 CRUD、文档上传/重试/删除、分段列表/编辑/删除、检索测试）接入 RBAC 权限校验，并在前端知识库页面按 `knowledge:*` 权限控制入口与操作按钮。

**Architecture:** 前后端分离。后端 `knowledge` 模块沿用五件套分层（`api.py` → `KnowledgeService` → `KnowledgeRepository` → `KnowledgeBase`/`Document`/`Segment` 模型），路由层通过 `Depends(require_permission("knowledge:xxx"))` 声明权限；知识库、文档、分段为逐级 1:N 关系（外键级联），文档文件存 MinIO（`documents.minio_path`），文本切分为 `segments`。前端 `/knowledge` 系列页面调用知识库服务层，按 `knowledge:*` 控制按钮与路由。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）；MinIO 对象存储（本地可选容器）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（3.4 权限编码清单、4.3.2 知识库接口映射、4.3.3 前端权限控制、4.5 B-03、8 验收标准）；现状基线 `docs/PROJECT_SPEC.md` 及 `app/docs/05-知识库管理.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 知识库模块权限编码：`knowledge:list`、`knowledge:create`、`knowledge:update`（含配置修改、上传/重试文档、编辑分段）、`knowledge:delete`（含删除知识库、文档、分段）；模块通配 `knowledge:*`。
- 统一响应 `ResponseSchema`；分页 `PageResult`；业务错误 `BizException(code, message)`；权限拒绝 `code=403, message="无权限执行此操作"`；未登录 `code=401`。
- 本期不修改 `knowledge_bases`、`documents`、`segments` 表结构；不改动文档异步处理与 MinIO 存储逻辑（仅将上传文档接口的登录校验升级为权限校验并保留当前用户）。
- 本计划只产出文档，不编写源码；实现阶段遵循分层与类型提示规范。
- 已知现状（本地 SQLite 外键与文档处理）：`src/infra/database.py` 未启用 `PRAGMA foreign_keys=ON`，数据库外键级联在本地 SQLite 不生效（知识库/文档删除由 ORM `cascade="all, delete-orphan"` 清理，有效）；文档异步切分与检索测试为 TODO/空实现，本期不实现、不修复（PRD O-8）。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **上传文档接口的权限升级**：现有 `POST /knowledge-bases/{kb_id}/documents` 使用 `get_current_user`（仅登录）；本期改为 `require_permission("knowledge:update")`，同时仍要能把当前用户 ID 传给 `uploaded_by`；无 `knowledge:update` 返回 403 且不进入路由处理函数：不调用 `KnowledgeService.upload_document`、不写 MinIO、不创建文档记录（注：FastAPI/Starlette 在依赖执行前已解析 multipart 文件）；测试用依赖覆盖/打桩断言 `upload_document` 未被调用。
2. **跨层权限边界**：拥有 `knowledge:list` 可看知识库/文档/分段列表与检索测试（只读），但上传/重试/编辑分段/改配置/删除均需 `knowledge:update`/`knowledge:delete`，只读用户越权调用返回 403。
3. **检索测试接口**：`POST /knowledge-bases/{kb_id}/retrieval-test` 映射为 `knowledge:list`（只读操作），无 `knowledge:list` 返回 403。
4. **级联删除（既有行为）**：`KnowledgeService.delete_kb/delete_document` 走 ORM `repo.delete(obj)`，模型关系 `cascade="all, delete-orphan"` 在 SQLite 下会清理文档与分段（与数据库外键无关）；`segments.knowledge_base_id` 的数据库外键级联在本地 SQLite 不生效（既有环境限制，不修复）；不存在的 kb/doc/seg 的既有行为据实记录（不要求本期修复）。
5. **前端按钮与依赖**：上传/重试/编辑分段/保存配置按钮需 `knowledge:update`；删除按钮需 `knowledge:delete`；`/knowledge/create` 需 `knowledge:create`；无权限时隐藏按钮、直访路由显示无权限页、403 提示不崩溃。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：`src/modules/knowledge/` 已实现知识库 CRUD、配置更新、文档上传（当前用 `Depends(get_current_user)`，参数含 `UploadFile`、`BackgroundTasks`）、文档列表/删除/重试、文档分段/分段列表/编辑/删除、检索测试共 15 个接口；前端有 `/knowledge`、`/knowledge/create`、`/knowledge/:id`、`/knowledge/:id/documents`、`/knowledge/:id/segments`、`/knowledge/:id/test` 页面（原型 `docs/ui/v5_kb.html`）。文档上传依赖 MinIO；既有现状：`upload_document` 末尾后台异步处理为 TODO 未挂起、`retry_document` 的 `background_tasks.add_task` 被注释、`retrieval_test` 为 TODO 且返回 `None`（文档状态停留在 pending）；本期仅接入权限、不实现或修复上述能力（PRD O-8）。

本期范围（PRD 4.3.2 知识库接口表、4.3.3 前端权限）：为 15 个 `/knowledge-bases` 接口声明权限（上传文档从登录校验升级为 `knowledge:update`）；前端知识库页面按钮按权限显隐；补测试与回归。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 知识库路由 | 15 个路由（知识库 CRUD/配置、文档、分段、检索测试）；逐个声明权限 | `src/modules/knowledge/api.py` |
| 后端-服务 | `KnowledgeService` | 知识库管理、文档上传/重试/删除、分段查询与编辑、检索测试、异步分段处理 | `src/modules/knowledge/service.py` |
| 后端-仓储 | `KnowledgeRepository` | 知识库/文档/分段数据访问与分页查询 | `src/modules/knowledge/repository.py` |
| 后端-模型 | `KnowledgeBase`、`Document`、`Segment` ORM | `knowledge_bases`、`documents`、`segments` 表映射与关系 | `src/modules/knowledge/model.py` |
| 后端-Schema | 请求/响应模型 | `KnowledgeBaseRead`、`KnowledgeBaseConfig`、`DocumentRead`、`SegmentRead`、`RetrievalTestResult` 等 | `src/modules/knowledge/schema.py` |
| 后端-权限依赖 | `require_permission` | RBAC 授权依赖工厂 | `src/core/deps.py` |
| 前端-页面 | 知识库列表/创建/详情/文档/分段/测试 | 知识库列表、创建（分段/检索策略）、详情（文档/概览/配置）、文档列表与分段预览、分段管理、检索测试 | `app/src/pages/knowledge/List.tsx`、`Create.tsx`、`Detail.tsx`、`Documents.tsx`、`Segments.tsx`、`Test.tsx` |
| 前端-服务 | 知识库服务 | 知识库 CRUD、配置更新、文档上传/重试、分段查询/编辑、检索测试接口与类型 | `app/src/services/knowledge.ts`、`app/src/services/api/knowledge.ts`、`app/src/services/mock/knowledge.ts` |
| 前端-路由/菜单 | 知识库入口 | `/knowledge` 菜单需 `knowledge:list`；`/knowledge/create` 需 `knowledge:create` | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |

### 1.3 接口与权限映射（PRD 4.3.2）

| 方法 | 路径（省略 `/api/v1`） | 说明 | 所需权限 |
|---|---|---|---|
| POST | `/knowledge-bases` | 创建知识库 | `knowledge:create` |
| GET | `/knowledge-bases` | 知识库列表 | `knowledge:list` |
| GET | `/knowledge-bases/{kb_id}` | 知识库详情 | `knowledge:list` |
| PUT | `/knowledge-bases/{kb_id}` | 更新知识库 | `knowledge:update` |
| PUT | `/knowledge-bases/{kb_id}/config` | 更新分段/检索配置 | `knowledge:update` |
| DELETE | `/knowledge-bases/{kb_id}` | 删除知识库 | `knowledge:delete` |
| POST | `/knowledge-bases/{kb_id}/documents` | 上传文档 | `knowledge:update` |
| GET | `/knowledge-bases/{kb_id}/documents` | 文档列表 | `knowledge:list` |
| DELETE | `/knowledge-bases/{kb_id}/documents/{doc_id}` | 删除文档 | `knowledge:delete` |
| POST | `/knowledge-bases/{kb_id}/documents/{doc_id}/retry` | 重试失败文档 | `knowledge:update` |
| GET | `/knowledge-bases/{kb_id}/documents/{doc_id}/segments` | 文档分段列表 | `knowledge:list` |
| GET | `/knowledge-bases/{kb_id}/segments` | 分段列表 | `knowledge:list` |
| PUT | `/knowledge-bases/{kb_id}/segments/{seg_id}` | 编辑分段 | `knowledge:update` |
| DELETE | `/knowledge-bases/{kb_id}/segments/{seg_id}` | 删除分段 | `knowledge:delete` |
| POST | `/knowledge-bases/{kb_id}/retrieval-test` | 检索测试 | `knowledge:list` |

### 1.4 关键流程

1. **知识库列表/详情**：`/knowledge` → `GET /knowledge-bases`（`knowledge:list`）；`/knowledge/:id` → `GET /knowledge-bases/{kb_id}` + 文档列表/概览（`knowledge:list`）。
2. **创建知识库**：`/knowledge/create`（`knowledge:create`）→ 填写基本信息、Embedding 模型、分段策略（chunk_method/size/overlap）、检索策略（strategy/top_k/similarity_threshold）→ `POST /knowledge-bases`。
3. **上传文档**：`POST /knowledge-bases/{kb_id}/documents`（`knowledge:update`）→ `require_permission` 注入当前用户 → `KnowledgeService.upload_document(..., current_user=str(user.id))` → 保存 MinIO 路径、创建 `Document`（pending）（现状：后台切分写入 `Segment` 为 TODO 未实现，文档保持 pending，本期不实现）。
4. **重试/删除文档**：`POST .../documents/{doc_id}/retry`（`knowledge:update`）（现状：重试后后台任务被注释，未实际重新处理）；`DELETE .../documents/{doc_id}`（`knowledge:delete`）级联删除分段。
5. **分段管理**：`GET .../segments`（`knowledge:list`）按 `document_id` 过滤；`PUT .../segments/{seg_id}`（`knowledge:update`）编辑内容；`DELETE .../segments/{seg_id}`（`knowledge:delete`）删除。
6. **检索测试**：`/knowledge/:id/test` → `POST /knowledge-bases/{kb_id}/retrieval-test`（`knowledge:list`）→ 返回检索结果（现状：`retrieval_test` 为 TODO 并返回 `None`，本期仅接入权限不实现检索）。
7. **配置更新**：详情页“配置”Tab → `PUT /knowledge-bases/{kb_id}/config`（`knowledge:update`）。

### 1.5 本期改动点

- 15 个 `/knowledge-bases` 接口添加 `require_permission(...)` 依赖；上传文档接口以 `require_permission("knowledge:update")` 替代现有 `get_current_user`，并保留当前用户用于 `uploaded_by`。
- 前端知识库页：创建 → `knowledge:create`；上传文档/重试/编辑分段/保存配置 → `knowledge:update`；删除知识库/文档/分段 → `knowledge:delete`；检索测试 → `knowledge:list`；列表/文档/分段页面 → `knowledge:list`。
- 补测试：15 个接口权限、上传文档权限与用户注入、前端按钮显隐、回归。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 知识库列表 | `/knowledge` | `knowledge:list` | 知识库列表、搜索、分页、新建入口 | `docs/ui/v5_kb.html` |
| 创建知识库 | `/knowledge/create` | `knowledge:create` | 基本信息 + Embedding + 分段策略 + 检索策略（左右两栏） | `docs/ui/v5_kb.html`（表单参考） |
| 知识库详情 | `/knowledge/:id` | `knowledge:list` | 文档管理 Tab、概览 Tab、配置 Tab（可编辑需 `knowledge:update`） | `docs/ui/v5_kb.html`（详情参考） |
| 文档列表 | `/knowledge/:id/documents` | `knowledge:list` | 文档列表、分页、“查看分段”抽屉、重试失败文档（`knowledge:update`）、删除（`knowledge:delete`） | `docs/ui/v5_kb.html`（文档视图参考） |
| 分段管理 | `/knowledge/:id/segments` | `knowledge:list` | 分段列表、文档下拉过滤、编辑（`knowledge:update`）、删除（`knowledge:delete`） | `docs/ui/v5_kb.html`（分段视图参考） |
| 检索测试 | `/knowledge/:id/test` | `knowledge:list` | 左右两栏：检索输入 + 命中结果列表 | `docs/ui/v5_kb.html`（测试视图参考） |

### 2.2 布局与组件

- **知识库列表**：标题“知识库”、搜索框、“新建知识库”按钮（`knowledge:create`）；卡片/表格展示名称、状态（ready/indexing/error/empty）、文档数、分段数、Embedding 模型、操作列（查看详情、删除 `knowledge:delete`）；分页。
- **创建知识库**：左栏基本信息（名称、描述）+ Embedding 模型；右栏分段策略（分段方式 fixed/sentence/paragraph、分段大小、重叠大小）与检索策略（vector/fulltext/hybrid、top_k、相似度阈值）；提交/取消按钮。
- **详情页**：Tab 切换（文档管理、概览、配置）；文档管理表格（文件名、类型、状态、分段数、字数、上传时间、操作：查看分段、重试、删除）；上传文档按钮（`knowledge:update`）；上传进度/处理中状态展示；概览展示统计卡片；配置 Tab 的保存按钮（`knowledge:update`）。
- **文档分段抽屉**：Sheet 展示某文档的分段列表（分页）、编辑/删除分段按钮按权限。
- **分段页**：文档下拉过滤 + 分段表格（位置、内容、字数、token 数、命中次数、操作：编辑 `knowledge:update`、删除 `knowledge:delete`）。
- **检索测试页**：查询输入框、TopK/策略参数（如页面已有）、检索按钮、结果卡片（分段内容、相似度分数、来源文档；现状检索接口为 TODO 返回 null，本期不实现检索能力）。
- **无权限态**：无 `knowledge:list` 菜单隐藏、直访知识库相关页面显示无权限页；操作按钮按 2.4 表隐藏；接口 403 提示“无权限执行此操作”不崩溃。

### 2.3 交互与状态

- 列表/分页/搜索：loading、空态；搜索重置页码。
- 创建知识库成功：跳转详情页并提示成功。
- 上传文档：选择文件后按钮 loading/进度；成功创建 pending 文档、列表刷新显示 pending（现状：后台处理未实现，状态不会变为 completed/failed）；失败文档重试入口按权限控制（后台处理为 TODO，本期不实现）。
- 编辑分段/配置保存成功：刷新对应数据并提示。
- 删除操作：二次确认；成功后刷新列表（页空回退）。
- 权限变更后刷新页面：菜单/按钮/路由按最新权限生效。

### 2.4 权限控制映射

| 元素 | 权限要求 |
|---|---|
| 侧边栏“知识库”、路由 `/knowledge`、`/knowledge/:id`、`/:id/documents`、`/:id/segments`、`/:id/test` | `knowledge:list` |
| 路由 `/knowledge/create`、“新建知识库”按钮 | `knowledge:create` |
| “上传文档”“重试”“编辑分段”“保存配置”“保存知识库”按钮 | `knowledge:update` |
| “删除知识库”“删除文档”“删除分段”按钮 | `knowledge:delete` |
| 检索测试按钮/接口 | `knowledge:list` |
| 知识库/文档/分段列表与详情 | `knowledge:list` |

---

## 3. 数据库设计

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class KnowledgeBase {
        +int id
        +string name
        +string description
        +string status
        +int document_count
        +int segment_count
        +string embedding_model
        +string chunk_method
        +int chunk_size
        +int chunk_overlap
        +string retrieval_strategy
        +int top_k
        +float similarity_threshold
        +string created_by
        +datetime created_at
        +datetime updated_at
        +documents() list~Document~
        +retrieval_test(query, top_k) list~RetrievalTestResult~
    }

    class Document {
        +int id
        +int knowledge_base_id
        +string file_name
        +string file_type
        +string file_size
        +string minio_path
        +string status
        +int segment_count
        +int word_count
        +string error_message
        +string uploaded_by
        +datetime processed_at
        +datetime created_at
        +datetime updated_at
        +segments() list~Segment~
        +retry() void
    }

    class Segment {
        +int id
        +int knowledge_base_id
        +int document_id
        +int position
        +string content
        +int word_count
        +int token_count
        +int hit_count
        +datetime created_at
        +datetime updated_at
    }

    KnowledgeBase "1" -- "0..*" Document : documents.knowledge_base_id (CASCADE)
    Document "1" -- "0..*" Segment : segments.document_id (CASCADE)
    KnowledgeBase "1" -- "0..*" Segment : segments.knowledge_base_id (CASCADE)
```

### 3.2 物理模型（ER 模型）

```mermaid
erDiagram
    KNOWLEDGE_BASES ||--o{ DOCUMENTS : "knowledge_base_id (CASCADE)"
    DOCUMENTS ||--o{ SEGMENTS : "document_id (CASCADE)"
    KNOWLEDGE_BASES ||--o{ SEGMENTS : "knowledge_base_id (CASCADE)"

    KNOWLEDGE_BASES {
        bigint id PK "自增主键"
        varchar name "知识库名称；最大200"
        varchar description "描述；最大500，可空"
        varchar status "状态：ready/indexing/error/empty；默认 empty；最大50"
        int document_count "文档数量；默认 0"
        int segment_count "分段数量；默认 0"
        varchar embedding_model "向量化模型；最大100；默认 text-embedding-ada-002"
        varchar chunk_method "分段方式：fixed/sentence/paragraph；最大20；默认 fixed"
        int chunk_size "分段大小（tokens）；默认 500"
        int chunk_overlap "重叠大小（tokens）；默认 50"
        varchar retrieval_strategy "检索策略：vector/fulltext/hybrid；最大20；默认 hybrid"
        int top_k "返回结果数；默认 5"
        float similarity_threshold "相似度阈值；默认 0.7"
        varchar created_by "创建者；最大100，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    DOCUMENTS {
        bigint id PK "自增主键"
        bigint knowledge_base_id FK "所属知识库ID → knowledge_bases.id ON DELETE CASCADE"
        varchar file_name "文件名；最大500"
        varchar file_type "文件类型：pdf/docx/md/txt/html/csv；最大50"
        varchar file_size "文件大小；最大50，可空"
        varchar minio_path "MinIO 存储路径；最大1000，可空"
        varchar status "处理状态：pending/processing/completed/failed；默认 pending；最大50"
        int segment_count "分段数量；默认 0"
        int word_count "字数；默认 0"
        text error_message "错误信息；可空"
        varchar uploaded_by "上传者；最大100，可空"
        datetime processed_at "处理完成时间，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    SEGMENTS {
        bigint id PK "自增主键"
        bigint knowledge_base_id FK "所属知识库ID → knowledge_bases.id ON DELETE CASCADE"
        bigint document_id FK "所属文档ID → documents.id ON DELETE CASCADE"
        int position "在文档中的位置序号"
        text content "分段内容"
        int word_count "字数；默认 0"
        int token_count "Token 数；默认 0"
        int hit_count "检索命中次数；默认 0"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }
```

### 3.3 字段说明与约束

| 表 | 关键字段 | 说明 |
|---|---|---|
| `knowledge_bases` | `status` | `ready` / `indexing` / `error` / `empty`；随文档处理状态更新 |
| `knowledge_bases` | `chunk_method` / `chunk_size` / `chunk_overlap` | 分段策略；`fixed` / `sentence` / `paragraph`，默认 500/50 |
| `knowledge_bases` | `retrieval_strategy` / `top_k` / `similarity_threshold` | 检索策略；`vector` / `fulltext` / `hybrid`，默认 `top_k=5`、阈值 0.7 |
| `documents` | `minio_path` | 文件在 MinIO 的存储路径（如 `{kb_id}/{file_name}`） |
| `documents` | `status` | `pending` / `processing` / `completed` / `failed`；失败时 `error_message` 记录原因 |
| `documents` | `file_type` | 支持 `pdf`/`docx`/`md`/`txt`/`html`/`csv` |
| `segments` | `knowledge_base_id` + `document_id` | 同时冗余知识库 ID 便于按库过滤；两个外键均 `ON DELETE CASCADE` |
| `segments` | `position` | 分段在文档中的序号（从 0/1 按现有实现） |
| `segments` | `hit_count` | 检索命中次数统计（默认 0） |

- 关系：知识库 1:N 文档；文档 1:N 分段；知识库 1:N 分段（冗余外键便于按知识库查询）。
- 删除知识库/文档的级联清理由 ORM relationship `cascade="all, delete-orphan"` 在 SQLite 下生效（`KnowledgeService.delete_kb/delete_document` 走 `repo.delete(obj)`）；`segments.knowledge_base_id` 的数据库外键级联在本地 SQLite 未启用外键时不生效（既有环境限制，不修复）。
- 无表结构变更；无新增索引/约束。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 知识库模块接口权限声明（含上传文档权限升级）

**Files:**
- Modify: `src/modules/knowledge/api.py`
- Test: `test/test_knowledge_permissions.py`（新增）、`test/test_route_permission_coverage.py`（共用）

**Interfaces:**
- Consumes: `require_permission(code)`（`src/core/deps.py`）；`User`（用于上传文档 `uploaded_by`）。
- Produces: 15 个 `/knowledge-bases` 接口按 1.3 表声明权限；上传文档接口使用 `require_permission("knowledge:update")` 注入当前用户，`uploaded_by` 仍可获取当前用户 ID。

- [ ] Step 1: 编写测试：无权限用户调用 15 个接口中对应越权场景返回 403（至少覆盖列表、创建、上传文档、删除知识库、编辑分段、检索测试）；具备对应权限时调用通过。
- [ ] Step 2: 运行 `pytest test/test_knowledge_permissions.py -v`，确认失败。
- [ ] Step 3: 按 1.3 表为 15 个接口添加 `require_permission` 依赖；上传文档接口用 `require_permission("knowledge:update")` 替代现有 `get_current_user` 并保留当前用户参数。
- [ ] Step 4: 确认无 `knowledge:update` 用户上传文档返回 403，且不会调用 `KnowledgeService.upload_document`（不写 MinIO、不建文档）。
- [ ] Step 5: 运行 `pytest test/test_knowledge_permissions.py test/test_route_permission_coverage.py -v`，确认通过。
- [ ] Step 6: 按用户指定的 commit message 提交。

### Task 2: 知识库既有业务行为验证与前端权限控制

**Files:**
- Verify: `src/modules/knowledge/service.py`（仅验证既有行为，不在本期修改或修复）
- Modify: `app/src/pages/knowledge/List.tsx`、`Create.tsx`、`Detail.tsx`、`Documents.tsx`、`Segments.tsx`、`Test.tsx`
- Verify/Modify: `app/src/services/knowledge.ts`、`app/src/services/api/knowledge.ts`、`app/src/services/mock/knowledge.ts`
- Test: `test/test_knowledge_service.py`（新增验证测试）

**Interfaces:**
- Consumes: `require_permission`（Task 1）、`hasPermission`（`rbac-plan.md` Task 5）。
- Produces: 验证并记录既有知识库业务行为（级联删除、重试、检索测试）与权限行为；前端按钮按权限显隐。

- [ ] Step 1: 编写后端验证测试（固定既有行为，不修改业务逻辑）：删除知识库经 ORM cascade 删除文档与分段；删除文档经 ORM cascade 删除分段；不存在的 kb/doc/seg 既有行为据实记录（不要求修复）；检索测试接口有 `knowledge:list` 可通过、无权限 403（接口内部返回 `None` 为现状，不要求修复）。
- [ ] Step 2: 运行 `pytest test/test_knowledge_service.py -v` 确认现状；如与预期不符记录为既有缺陷，**不在本期修复**（本期范围仅 S-1～S-6）。
- [ ] Step 3: 前端按 2.4 表实现按钮权限判断：创建 → `knowledge:create`；上传/重试/编辑分段/保存配置 → `knowledge:update`；删除（知识库/文档/分段）→ `knowledge:delete`；检索测试 → `knowledge:list`；无权限入口不渲染。
- [ ] Step 4: 手工验证管理员可完成知识库既有可验证流程（创建、查看/编辑/删除知识库与分段/文档记录、删除）及上传/检索测试的权限拦截与按钮显隐；后台切分与检索结果为 TODO 的现状不纳入验收；受限角色按钮不可见；403 提示不崩溃。
- [ ] Step 5: 自查修改文件无新增 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 3: 知识库模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` 4.3.2 知识库映射、8 验收标准

**Interfaces:**
- Consumes: Task 1～2 产出。
- Produces: AC-BE-08/09 与 AC-REG-01 中知识库功能回归验证通过。

- [ ] Step 1: 运行 `pytest test/test_knowledge_permissions.py test/test_knowledge_service.py -v` 确认通过。
- [ ] Step 2: 启动前后端，用管理员与受限角色手工回归知识库管理全流程。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
