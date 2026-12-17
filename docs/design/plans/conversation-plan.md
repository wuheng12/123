# 对话日志模块实施计划（conversation-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 明确对话日志模块的现状基线、架构设计、页面原型与数据模型设计；按 PRD O-5，本期**不新增权限控制、不修复既有接口缺失**，保持前端 Mock 页面现状，并登记后续迭代的后端接口与数据库设计。

**Architecture:** 前后端分离。对话日志目前**只有前端实现**：`app/src/pages/conversation/List.tsx` 与 `Detail.tsx` 通过数据服务层（`app/src/services/conversation.ts`，Mock/API 切换）读取会话列表与详情；后端尚无 `conversation` 模块与接口。前端路由 `/conversations`、`/conversations/:id` 本期仅登录即可访问（PRD 4.3.3 表 1/表 2：本期不受控）。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端（后续迭代）Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（4.1 模块总览、O-5、4.3.3 表 1/表 2、4.5 B-03、AC-REG-03）；现状基线 `docs/PROJECT_SPEC.md` 与 `app/docs/07-对话日志.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 本期对话日志**不在权限控制范围**：菜单“对话日志”与路由 `/conversations*` 登录即可访问（PRD 表 1/表 2）。
- 本期不修复对话日志后端接口缺失/类型历史问题（O-5、4.5 B-01/B-03）；不新增数据库表。
- 本计划只产出文档，不编写源码。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **未登录访问 `/conversations`**：重定向 `/login`；登录后任意权限角色都能看到“对话日志”菜单并进入页面（不受控）。
2. **无权限用户访问详情**：无任何权限的角色直接访问 `/conversations/:id` 不显示无权限页（本期仅登录）。
3. **接口缺失时的降级**：真实后端模式下 `/conversations` 接口不存在（B-03），页面应展示加载失败/空态而不崩溃、不影响其他导航。
4. **会话详情数据结构**：轮次（`ConversationTurn`）按 `timestamp` 顺序展示，`trace` 存在时展示链路步骤，`annotation` 存在时展示标注；空值/缺省不报错。
5. **Mock 与真实模式切换**：`VITE_USE_MOCK` 切换后页面行为一致；类型定义与组件调用字段名一致（`snake_case`/`camelCase` 以现有服务层为准）。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：前端类型定义见 `app/src/services/types/conversation.ts`：`Conversation`（id、agentId、agentName、userId、status、turnCount、totalTokens、totalCost、totalDuration、satisfaction、startedAt、endedAt）、`ConversationDetail`（含 `turns`、`annotation`）、`ConversationTurn`（role、content、timestamp、trace）、`TurnTrace`（steps、inputTokens、outputTokens、totalDuration、model）、`TraceStep`（type：receive/retrieval/tool_call/prompt_build/llm_call/response；name、duration、detail）、`ConversationAnnotation`（rating、tags、notes、annotatedBy、annotatedAt）。后端没有 conversation 模块；前端页面（列表/详情）与原型 `docs/ui/v7_conversations.html` 存在。

本期范围（PRD）：O-5 不受控页面——保持现有行为不变，不加权限门槛，不修复接口缺失（AC-REG-03）。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 前端-页面 | 会话列表 | 搜索/筛选、列表、分页、跳转详情 | `app/src/pages/conversation/List.tsx` |
| 前端-页面 | 会话详情 | 会话信息、轮次对话、链路追踪、标注展示 | `app/src/pages/conversation/Detail.tsx` |
| 前端-服务 | 数据服务入口 | `USE_MOCK` 切换 Mock/API；导出 `conversationService` | `app/src/services/conversation.ts` |
| 前端-服务 | Mock / API 实现 | 内存/接口数据获取 | `app/src/services/mock/conversation.ts`、`app/src/services/api/conversation.ts` |
| 前端-类型 | 类型定义 | `Conversation` 等 6 个类型/接口 | `app/src/services/types/conversation.ts` |
| 前端-路由/菜单 | 入口 | `/conversations`、`/conversations/:id` 与菜单项，登录即可 | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |
| 后端（后续） | 对话日志模块 | 会话/轮次/链路/标注接口（尚未实现） | 规划中，无现有文件 |

### 1.3 接口规划（后续迭代，本期不实现）

| 方法 | 路径（规划） | 说明 | 本期状态 |
|---|---|---|---|
| GET | `/conversations` | 会话列表（分页、关键词/Agent/状态/满意度筛选） | 不存在 |
| GET | `/conversations/{id}` | 会话详情（轮次、链路、标注） | 不存在 |
| PUT | `/conversations/{id}/annotation` | 提交/更新人工标注 | 不存在 |
| GET | `/conversations/export` | 导出会话记录（按筛选条件） | 不存在 |

> 后续迭代实现时需按 PRD 权限编码规范补充 `conversation:list`、`conversation:annotate` 等权限编码并纳入 RBAC 菜单/路由/接口控制。

### 1.4 关键流程（现状）

1. 登录后侧边栏点击“对话日志” → 进入 `/conversations`（仅登录，无权限检查）。
2. 列表页调用 `conversationService` 获取会话分页数据，展示 Agent 名称、轮次数、总 Token、总费用、满意度、开始时间等。
3. 点击某行进入 `/conversations/:id` → 获取 `ConversationDetail`，按轮次展示用户/助手消息；点击/展开轮次查看 `TurnTrace` 步骤（retrieval、tool_call、prompt_build、llm_call 等）与 Token 统计；如存在 `annotation` 则展示评分、标签与备注。
4. 真实后端模式下接口不存在，页面展示加载失败/空态（B-03，本期不修复）。

### 1.5 本期改动点

- 无功能改动；确认菜单与路由不纳入权限控制（登录即可）。
- 若全局 `apiClient` 401/403 处理变更影响本页面：401 仍跳登录；403 仅提示（本期本页面不应出现 403）。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 对话日志列表 | `/conversations` | 仅登录（本期不受控） | 会话列表、筛选、分页 | `docs/ui/v7_conversations.html` |
| 对话详情 | `/conversations/:id` | 仅登录（本期不受控） | 会话信息、轮次对话、链路追踪、标注 | `docs/ui/v7_conversations.html`（详情视图参考） |

### 2.2 布局与组件

- **列表页**：标题“对话日志”；筛选区（关键词、Agent、状态 active/completed/error、满意度 positive/negative）；表格列：会话 ID、Agent、用户、轮次数、总 Token、总费用、总耗时、满意度、状态、开始时间、操作（查看详情）；分页组件。
- **详情页**：顶部会话摘要卡片（Agent、状态、轮次数、Token/费用/耗时）；消息轮次时间线（user/assistant 角色气泡、内容、时间戳）；每条助手轮次可展开 `TurnTrace`：步骤时间线（receive → retrieval → tool_call → prompt_build → llm_call → response，各步骤耗时与 detail 展开）、inputTokens/outputTokens、model；右侧/底部标注面板（评分 1~5、标签、备注、标注人、时间）；返回列表按钮。
- **状态**：loading、空态、接口错误提示与重试。
- **无权限态**：无（本期不受控；仅登录校验）。

### 2.3 交互与状态

- 列表中筛选变化重置第 1 页并重新请求；点击行或“查看详情”跳转详情页。
- 详情页加载失败显示错误提示，不白屏；无 `trace` 的轮次只展示内容；无 `annotation` 时标注区域展示空态（后续迭代再加标注提交）。
- 返回列表保留原筛选/分页状态（按现有实现）。
- 401 由全局处理跳登录。

### 2.4 权限与访问

- 菜单“对话日志”、路由 `/conversations*`：登录即可，本期不接入 `hasPermission`。
- 页面内暂无可权限控制的写操作（本期不受控）。

---

## 3. 数据库设计

> 本期对话日志**无数据库表**（O-5、5.1 无结构变更）。以下为前端类型的概念模型与后续迭代的物理模型规划草案（非本期实施）。

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class Conversation {
        +string id
        +string agentId
        +string agentName
        +string userId
        +string status
        +int turnCount
        +int totalTokens
        +float totalCost
        +int totalDuration
        +string satisfaction
        +datetime startedAt
        +datetime endedAt
    }

    class ConversationTurn {
        +string id
        +string role
        +string content
        +datetime timestamp
    }

    class TurnTrace {
        +int inputTokens
        +int outputTokens
        +int totalDuration
        +string model
    }

    class TraceStep {
        +string type
        +string name
        +int duration
        +dict detail
    }

    class ConversationAnnotation {
        +int rating
        +list~string~ tags
        +string notes
        +string annotatedBy
        +datetime annotatedAt
    }

    Conversation "1" -- "0..*" ConversationTurn : turns
    ConversationTurn "1" -- "0..1" TurnTrace : trace
    TurnTrace "1" -- "0..*" TraceStep : steps
    Conversation "1" -- "0..1" ConversationAnnotation : annotation
```

### 3.2 物理模型（ER 模型 / 后续迭代规划草案）

> 以下为后续迭代**规划草案**，本期不建表、不写迁移。

```mermaid
erDiagram
    AGENTS ||--o{ CONVERSATIONS : "agent_id"
    USERS ||--o{ CONVERSATIONS : "user_id"
    CONVERSATIONS ||--o{ CONVERSATION_TURNS : "conversation_id (CASCADE)"
    CONVERSATION_TURNS ||--o| TURN_TRACES : "turn_id (CASCADE)"
    TURN_TRACES ||--o{ TURN_TRACE_STEPS : "trace_id (CASCADE)"
    CONVERSATIONS ||--o| CONVERSATION_ANNOTATIONS : "conversation_id (CASCADE)"

    CONVERSATIONS {
        bigint id PK "会话ID"
        bigint agent_id FK "Agent ID"
        bigint user_id FK "用户ID"
        varchar status "状态：active/completed/error"
        int turn_count "轮次数"
        bigint total_tokens "总 Token"
        numeric total_cost "总费用"
        int total_duration "总耗时（ms）"
        varchar satisfaction "满意度：positive/negative/空"
        datetime started_at "开始时间"
        datetime ended_at "结束时间，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    CONVERSATION_TURNS {
        bigint id PK "轮次ID"
        bigint conversation_id FK "→ conversations.id ON DELETE CASCADE"
        varchar role "角色：user/assistant"
        text content "消息内容"
        datetime timestamp "消息时间"
        int position "轮次序号"
    }

    TURN_TRACES {
        bigint id PK "链路ID"
        bigint turn_id FK "→ conversation_turns.id ON DELETE CASCADE"
        int input_tokens "输入 Token"
        int output_tokens "输出 Token"
        int total_duration "总耗时（ms）"
        varchar model "模型标识"
    }

    TURN_TRACE_STEPS {
        bigint id PK "步骤ID"
        bigint trace_id FK "→ turn_traces.id ON DELETE CASCADE"
        varchar type "步骤类型：receive/retrieval/tool_call/prompt_build/llm_call/response"
        varchar name "步骤名称"
        int duration "耗时（ms）"
        json detail "步骤明细"
        int position "步骤顺序"
    }

    CONVERSATION_ANNOTATIONS {
        bigint id PK "标注ID"
        bigint conversation_id FK "→ conversations.id ON DELETE CASCADE"
        int rating "评分"
        json tags "标签列表"
        text notes "备注"
        varchar annotated_by "标注人"
        datetime annotated_at "标注时间"
    }

    AGENTS {
        bigint id PK
        varchar name "Agent名称"
    }

    USERS {
        bigint id PK
        varchar username "用户名"
    }
```

### 3.3 数据规则（现状 / 规划）

- 现状：无后端表；列表/详情数据来自前端 Mock 层（`app/src/services/mock/conversation.ts`）。
- 规划：一条会话包含多个轮次；助手轮次可有一条链路追踪，链路包含多个步骤；会话可有一条标注记录（或独立标注历史表，后续评审）。所有子表外键对父表 `ON DELETE CASCADE`。
- 本期不修改任何表结构与种子数据。

---

## 4. 实施任务（本期保持现状，TDD，小步提交）

### Task 1: 确认对话日志不纳入权限控制

**Files:**
- Verify: `app/src/pages/conversation/List.tsx`、`Detail.tsx`（无权限判断）
- Verify: `app/src/App.tsx`（`/conversations*` 路由仅受 `AuthGuard` 登录校验）
- Verify: `app/src/layouts/DashboardLayout.tsx`（“对话日志”菜单登录即可见）

**Interfaces:**
- Consumes: `hasPermission`（`rbac-plan.md` Task 5）——不应用于对话日志菜单/路由。
- Produces: 对话日志是“登录即可”页面，无权限编码依赖；AC-REG-03 要求保持现有行为。

- [ ] Step 1: 按 2.4 表列出验收清单：未登录访问 `/conversations` 重定向 `/login`；任意已登录角色能看见菜单并进入列表/详情；不被 403/无权限页拦截。
- [ ] Step 2: 核对实现：菜单与路由未接入权限判断；若被误接入则移除权限判断（保持登录即可）。
- [ ] Step 3: 手工验证真实后端模式与 Mock 模式下访问列表/详情页面的行为（接口缺失时显示错误/空态而不崩溃，不影响其他导航）。
- [ ] Step 4: 按用户指定的 commit message 提交。

### Task 2: 对话日志模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` O-5、4.3.3 表 1/表 2、AC-REG-03、4.5 B-03

**Interfaces:**
- Consumes: Task 1 的核对结果。
- Produces: AC-REG-03 中对话日志“保持现有行为不变”的验证记录。

- [ ] Step 1: 启动前后端，使用管理员与无权限角色分别访问对话日志列表/详情，记录页面表现。
- [ ] Step 2: 确认未新增对话日志数据库表、未修改 `docs/ui/v7_conversations.html`。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
