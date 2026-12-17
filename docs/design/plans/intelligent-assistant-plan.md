# 智能助手模块实施计划（intelligent-assistant-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 登记智能助手模块的后续迭代规划（PRD 4.4）：明确定位、架构设计方向、页面原型构想与数据模型草案；**本期不实现**，不产出任何代码、接口与数据表，后续按 RBAC 权限编码规范单独立项评审。

**Architecture:** 前后端分离。后续迭代拟新增后端 `assistant` 模块（沿用 `api.py`/`service.py`/`repository.py`/`schema.py`/`model.py` 分层），通过平台已配置的模型供应商/模型（及可选知识库）调用 LLM，前端提供平台内入口（侧边栏或悬浮入口）与对话窗口，支持多轮对话、流式输出与会话历史；权限接入 RBAC（建议权限编码 `assistant:use`），菜单/路由/接口按 `require_permission("assistant:use")` 控制。**本期（V2.0）不实现**（PRD O-4）。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端（后续）Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SSE/流式传输；复用现有 `models` 表与 `knowledge_bases` 表；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md` 4.4 智能助手（后续迭代规划，本期不实现）、O-4、2.3 后续规划；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- **本期边界**：不产出任何代码、接口与数据表；不在本期验收范围；后续迭代按 PRD 的权限编码规范单独立项评审。
- 后续权限接入：新增权限编码 `assistant:use`（规划），纳入 RBAC 菜单/路由/接口控制；未授权用户不可见入口、调用接口返回 403。
- 后续实现需复用现有模型/知识库能力，不新增供应商/模型配置体系；智能助手的对话记录持久化与用量统计为规划内容。
- 本计划只产出文档，不编写源码。
- 后续实现提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **本期边界**：本轮迭代不得出现任何 `assistant` 相关后端接口、数据表、前端路由/菜单或原型代码；PRD 4.4 仅为规划占位。
2. **权限编码接入（后续）**：建议 `assistant:use` 加入权限清单并通过 `require_permission("assistant:use")` 控制对话/会话接口；未授权访问返回 403，未登录返回 401；不影响现有 48 条权限种子（后续迭代再增量补充）。
3. **模型/知识库引用完整性（后续）**：会话引用的模型被删除（`SET NULL`）或知识库被删除（`SET NULL`）时，会话仍可读取历史记录，提示模型不可用，不得 500。
4. **流式输出异常（后续）**：流式中断/模型调用失败应保存已生成内容并给出错误提示，允许重试；空输入/超长输入做校验。
5. **会话隔离与隐私（后续）**：普通用户仅能看到自己的会话（按 `user_id` 过滤；超级管理员/审计场景另议），会话与消息随用户删除级联清理。

---

## 1. 架构设计

### 1.1 定位与本期边界

PRD 4.4 定义：平台内的智能对话助手——用户从平台入口进入，用自然语言提问，由平台中已配置的模型（可结合知识库 / Agent）作答，帮助用户完成平台使用答疑与业务问题解答。规划能力包括：平台内入口（侧边栏或悬浮入口）；对话窗口（发送消息、多轮对话、流式输出、会话历史）；模型与知识库绑定；权限（接入 RBAC，新增 `assistant:use`）；对话记录持久化与用量统计。待后续确认事项：具体交互形态与入口位置、是否需要多轮会话持久化、调用模型的后端接入方式、面向对象的范围。

**本期（V2.0）**：仅登记规划，不产出代码、接口与数据表（PRD O-4、4.4）。

### 1.2 架构分层规划（后续迭代）

| 层次 | 组件 | 职责 | 规划文件位置 |
|---|---|---|---|
| 后端-路由 | 助手路由 | 会话 CRUD、消息发送（流式）、历史查询；声明 `require_permission("assistant:use")` | `src/modules/assistant/api.py`（后续新建） |
| 后端-服务 | `AssistantService` | 会话管理、组装上下文、调用模型/知识库、保存消息与用量 | `src/modules/assistant/service.py` |
| 后端-仓储 | `AssistantRepository` | 会话/消息数据访问 | `src/modules/assistant/repository.py` |
| 后端-模型 | `AssistantSession`、`AssistantMessage` ORM | 会话与消息表映射 | `src/modules/assistant/model.py` |
| 后端-Schema | 请求/响应模型 | 会话/消息的 Create/Read Schema | `src/modules/assistant/schema.py` |
| 后端-权限 | `require_permission("assistant:use")` | 接入 RBAC（本期已建） | `src/core/deps.py`（复用） |
| 前端-入口 | 侧边栏或悬浮入口 | 按 `assistant:use` 权限显示入口 | `app/src/layouts/DashboardLayout.tsx` / 悬浮组件（后续） |
| 前端-页面 | 对话页面/抽屉 | 消息列表、输入框、流式输出、会话历史、模型/知识库选择 | `app/src/pages/assistant/*`（后续） |
| 前端-服务 | 智能助手服务 | Mock/API 切换，SSE 流式接收 | `app/src/services/assistant.ts`（后续） |

### 1.3 接口规划（后续迭代，本期不实现）

| 方法 | 路径（规划，未实现） | 说明 | 权限（规划） |
|---|---|---|---|
| POST | `/api/v1/assistant/sessions` | 新建会话（可选指定模型/知识库） | `assistant:use` |
| GET | `/api/v1/assistant/sessions` | 当前用户会话列表（分页） | `assistant:use` |
| GET | `/api/v1/assistant/sessions/{session_id}` | 会话详情与消息历史 | `assistant:use` |
| DELETE | `/api/v1/assistant/sessions/{session_id}` | 删除会话 | `assistant:use` |
| POST | `/api/v1/assistant/sessions/{session_id}/messages` | 发送消息（SSE 流式返回） | `assistant:use` |

> 以上为方向性规划，接口路径、请求响应结构后续迭代评审定稿；当前代码中不存在这些路由。

### 1.4 关键流程规划（后续迭代）

1. 用户登录后若具备 `assistant:use` 权限，可见助手入口 → 进入对话窗口/抽屉。
2. 新建会话（可选模型、可选知识库）→ 发送消息 → 后端组装上下文（系统提示 + 历史消息 + 可选知识库检索结果）→ 调用已配置模型（流式）→ 前端逐字显示。
3. 消息持久化（用户消息、助手回复、Token 用量、耗时）→ 会话历史可回看。
4. 权限：无 `assistant:use` 隐藏入口，直接调用接口 403；未登录 401。
5. 后续迭代需考虑：模型不可用/超时/流式中断的提示与重试。

### 1.5 本期改动点

- 无（仅本文档登记）。

---

## 2. UI 设计（静态页面原型构想，后续迭代）

### 2.1 页面与路由（规划）

| 页面/入口 | 路由（规划） | 所需权限（规划） | 说明 | 原型 |
|---|---|---|---|---|
| 智能助手入口 | 侧边栏菜单或悬浮按钮 | `assistant:use` | 点击打开对话页面/抽屉 | 拟新增 `docs/ui/v10_assistant.html`（后续） |
| 智能助手对话页 | `/assistant`（或抽屉） | `assistant:use` | 对话窗口、会话历史、模型/知识库选择 | 拟新增 `docs/ui/v10_assistant.html`（后续） |

### 2.2 布局与组件（规划）

- **入口**：侧边栏底部/顶部入口或右下角悬浮按钮（图标 + “智能助手”文案），按 `assistant:use` 权限显隐。
- **对话窗口**：顶部标题与当前模型/知识库选择器、新建会话按钮、会话历史列表（可切换/删除）；消息区（用户/助手气泡、Markdown 渲染、代码块、流式输出状态、复制按钮）；底部输入区（多行输入、发送按钮、停止生成按钮、字数/Enter 发送提示）。
- **空态与错误态**：无会话时显示欢迎语与建议问题；模型不可用/请求失败展示错误提示与重试。
- **权限态**：无 `assistant:use` 时隐藏入口，直接访问路由显示无权限页。

### 2.3 交互与状态（规划）

- 新建会话 → 发送首条消息后自动生成会话标题（取首条消息摘要）；切换历史会话加载消息。
- 发送消息：Enter 发送（Shift+Enter 换行）；请求中显示“生成中/停止”；流式增量渲染；失败保留已生成内容并提示重试。
- 会话删除二次确认；删除当前会话后回到新会话/空态。
- 模型/知识库选择仅展示当前用户可用的模型/知识库（后续结合权限）。

### 2.4 权限控制映射（规划）

| 元素 | 权限要求 |
|---|---|
| 助手入口菜单/悬浮按钮 | `assistant:use` |
| 对话路由 `/assistant`（或抽屉入口） | `assistant:use` |
| 会话/消息接口 | `assistant:use`（后端 `require_permission`） |

---

## 3. 数据库设计（后续迭代规划草案，本期不建表）

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class User {
        +int id
        +string username
        +string email
    }

    class LLMModel {
        +int id
        +string name
        +string model_id
        +int provider_id
    }

    class KnowledgeBase {
        +int id
        +string name
        +string status
    }

    class AssistantSession {
        +int id
        +int user_id
        +string title
        +int model_id
        +int knowledge_base_id
        +datetime created_at
        +datetime updated_at
        +messages() list~AssistantMessage~
    }

    class AssistantMessage {
        +int id
        +int session_id
        +string role
        +string content
        +int input_tokens
        +int output_tokens
        +int duration_ms
        +datetime created_at
    }

    User "1" -- "0..*" AssistantSession : 拥有
    LLMModel "0..1" -- "0..*" AssistantSession : 会话使用模型（SET NULL）
    KnowledgeBase "0..1" -- "0..*" AssistantSession : 会话绑定知识库（SET NULL）
    AssistantSession "1" -- "0..*" AssistantMessage : 包含（CASCADE）
```

### 3.2 物理模型（ER 模型 / 后续迭代规划草案）

> 以下为后续迭代**规划草案**，本期不建表、不写迁移；字段与关系需在后续迭代立项时评审定稿。

```mermaid
erDiagram
    USERS ||--o{ ASSISTANT_SESSIONS : "user_id (CASCADE)"
    MODELS ||--o{ ASSISTANT_SESSIONS : "model_id (SET NULL)"
    KNOWLEDGE_BASES ||--o{ ASSISTANT_SESSIONS : "knowledge_base_id (SET NULL)"
    ASSISTANT_SESSIONS ||--o{ ASSISTANT_MESSAGES : "session_id (CASCADE)"

    ASSISTANT_SESSIONS {
        bigint id PK "自增主键"
        bigint user_id FK "所属用户ID → users.id ON DELETE CASCADE"
        varchar title "会话标题；可空"
        bigint model_id FK "使用模型ID → models.id ON DELETE SET NULL，可空"
        bigint knowledge_base_id FK "绑定知识库ID → knowledge_bases.id ON DELETE SET NULL，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    ASSISTANT_MESSAGES {
        bigint id PK "自增主键"
        bigint session_id FK "所属会话ID → assistant_sessions.id ON DELETE CASCADE"
        varchar role "角色：user/assistant/system"
        text content "消息内容"
        int input_tokens "输入 Token，可空"
        int output_tokens "输出 Token，可空"
        int duration_ms "耗时 ms，可空"
        datetime created_at "创建时间"
    }

    USERS {
        bigint id PK
        varchar username "用户名"
    }

    MODELS {
        bigint id PK
        varchar name "模型名称"
        varchar model_id UK "模型标识符"
    }

    KNOWLEDGE_BASES {
        bigint id PK
        varchar name "知识库名称"
        varchar status "状态"
    }
```

### 3.3 数据规则（规划草案）

- 会话归属用户（`user_id`）；普通用户仅能访问自己的会话（按 `user_id` 过滤）。
- 会话可绑定模型与知识库（可空）；模型/知识库删除时会话保留（`SET NULL`）。
- 消息持久化：role（user/assistant/system）、content、可选 Token 用量与耗时。
- 后续迭代建议新增权限编码 `assistant:use` 并纳入 RBAC 权限清单与种子升级；本期 48 条清单不变。

---

## 4. 实施任务（后续迭代草案，本期不执行）

> 以下任务为后续迭代参考，**本期（V2.0）不执行**；需在后续迭代单独立项、评审并更新 PRD 后再实施。每一步执行时遵循 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程。

### Task 1: 需求细化与权限编码确认（后续迭代）

**Files:**
- 后续评审更新：`docs/prd/PROJECT_SPEC_V2.md` 4.4 或新版本 PRD

**Interfaces:**
- Consumes: PRD 4.4 规划方向、RBAC 权限编码规范（`模块:动作`）。
- Produces: 确认入口形态、多轮持久化范围、模型接入方式、面向对象范围、`assistant:use` 权限编码及菜单/路由/接口控制方案。

- [ ] Step 1: 与需求方确认 4.4 待定事项（入口位置、会话持久化、模型接入方式、面向对象）。
- [ ] Step 2: 输出细化需求并评审；确认新增权限编码 `assistant:use` 及权限种子升级方案（`rbac-plan.md` Task 1 流程复用）。
- [ ] Step 3: 按评审后的 PRD 进入后续实施计划编写（不在本期执行）。

### Task 2: 后端模块与数据表（后续迭代，本期不执行）

**Files:**
- Create（后续）：`src/modules/assistant/model.py`、`schema.py`、`repository.py`、`service.py`、`api.py`
- Create（后续）：`alembic` 迁移（`assistant_sessions`、`assistant_messages` 表）
- Modify（后续）：`src/main.py`（注册路由）、`src/core/permissions.py` 与 `init_data.py`/`bootstrap_db.py`（权限种子）、`src/core/deps.py`（复用 `require_permission`）

**Interfaces:**
- Produces: 助手会话/消息接口（按 1.3 规划）；SSE 流式输出；`assistant:use` 权限校验；会话按 `user_id` 隔离。

- [ ] Step 1: 按更新后的 PRD 编写测试（未登录 401、无 `assistant:use` 403、有权限可新建会话/发送消息/查看历史、会话隔离）。
- [ ] Step 2: 创建表结构与迁移；实现模型、Schema、Repository、Service、API；接入 `require_permission("assistant:use")`。
- [ ] Step 3: 运行后端测试通过；按用户指定的 commit message 提交。

### Task 3: 前端入口、对话页面与原型（后续迭代，本期不执行）

**Files:**
- Create（后续）：`docs/ui/v10_assistant.html`（静态原型：HTML + CSS + JS）
- Create（后续）：`app/src/pages/assistant/*`、`app/src/services/assistant.ts`、`app/src/services/api/assistant.ts`、`app/src/services/mock/assistant.ts`
- Modify（后续）：`app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx`（入口按 `assistant:use` 显隐）

**Interfaces:**
- Consumes: `hasPermission(code)`（RBAC）、后端助手接口（Task 2）。
- Produces: 助手入口、对话窗口、会话历史、流式输出、模型/知识库选择；无权限隐藏入口/显示无权限页。

- [ ] Step 1: 产出 `docs/ui/v10_assistant.html` 静态原型并确认交互。
- [ ] Step 2: 实现前端页面与服务层，接入权限控制与 401/403 处理。
- [ ] Step 3: 手工验证与回归；按用户指定的 commit message 提交并推送。

### Task 4: 验收与文档（后续迭代，本期不执行）

**Files:**
- 后续更新：PRD / 审查记录 / 本计划状态。

**Interfaces:**
- Consumes: Task 1～3 产出。
- Produces: 智能助手后续迭代的验收标准、测试报告与文档定稿。

- [ ] Step 1: 按后续 PRD 验收标准完成功能、权限、会话隔离与异常场景验收。
- [ ] Step 2: 更新文档并提交、推送。
