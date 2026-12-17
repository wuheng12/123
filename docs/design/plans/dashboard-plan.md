# 工作台模块实施计划（dashboard-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 明确工作台（Dashboard）模块的现状基线、架构设计、页面原型与数据模型设计；按 PRD O-5，本期**不新增权限控制、不修复既有接口缺失**，仅保持现有行为，并登记后续迭代的后端统计与数据模型规划。

**Architecture:** 前后端分离。工作台目前**只有前端实现**：`app/src/pages/Dashboard.tsx` 通过数据服务层（`app/src/services/dashboard.ts`，Mock/API 切换）获取统计数据；后端尚无 `dashboard` 模块与接口。前端工作台页面在登录后即可访问（PRD 4.3.3 表 1/表 2：仅登录，不受控），不参与权限校验。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端（后续迭代）Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（4.1 模块总览、O-5 非本期范围、4.3.3 表 1/表 2、4.5 B-03、AC-REG-03）；现状基线 `docs/PROJECT_SPEC.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 本期工作台**不在权限控制范围**：工作台菜单与路由 `/` 登录即可访问（PRD 表 1/表 2）。
- 本期不修复工作台后端接口缺失、TypeScript 类型历史问题（PRD O-5、4.5 B-01/B-03）；不新增数据库表。
- 本计划只产出文档，不编写源码。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **未登录访问 `/`**：应重定向 `/login`（由 `AuthGuard` 负责）；登录后无论权限多少都能看到工作台。
2. **无权限用户的工作台**：角色无任何权限的用户仍可访问工作台，页面不得因权限控制出现白屏或 403。
3. **后端接口缺失**：真实后端模式（`VITE_USE_MOCK=false`）下工作台统计接口当前不存在（B-03）；设计上应展示错误/空态而不影响其他菜单使用（本期不修复）。
4. **数据为空/加载中**：Mock 数据或未来后端数据为空时统计卡片、趋势、排行、告警展示空态而非崩溃。
5. **权限变更不影响工作台**：修改角色权限后工作台仍可访问，不受菜单/按钮权限逻辑误伤。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：前端路由 `/` 渲染 `Dashboard` 页面，页面调用 `dashboardService`（Mock 实现 + API 实现按 `VITE_USE_MOCK` 切换）；类型定义见 `app/src/services/types/dashboard.ts`：`DashboardStats`（今日调用、Token 用量、费用、活跃 Agent 及趋势）、`TrendData`（日期、调用、Token）、`AgentRanking`（Agent、调用、成功率、平均延迟）、`Alert`（级别、消息、时间、状态）、`ResourceUsage`（资源使用量/总量/百分比/单位）。后端没有 `dashboard` 模块，`/dashboard/*` 接口不存在。

本期范围（PRD）：属于 O-5 不受控页面——保持现有行为不变，不新增权限门槛，不修复接口/类型缺失（AC-REG-03）。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 前端-页面 | 工作台页面 | 展示统计卡片、趋势、Agent 排行、告警、资源使用；加载/错误/空态 | `app/src/pages/Dashboard.tsx` |
| 前端-服务 | 数据服务入口 | `USE_MOCK` 切换 Mock/API；导出 `dashboardService` | `app/src/services/dashboard.ts` |
| 前端-服务 | Mock 实现 | 生成/返回演示统计数据 | `app/src/services/mock/dashboard.ts` |
| 前端-服务 | API 实现 | 调用 `/dashboard/*` 接口（后端当前未实现） | `app/src/services/api/dashboard.ts` |
| 前端-类型 | 类型定义 | `DashboardStats`、`TrendData`、`AgentRanking`、`Alert`、`ResourceUsage` | `app/src/services/types/dashboard.ts` |
| 前端-路由/菜单 | 入口 | `/` 路由与“工作台”菜单登录即可访问 | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |
| 后端（后续） | 统计模块 | 聚合用量/费用/调用统计接口（尚未实现） | 规划中，无现有文件 |

### 1.3 接口规划（后续迭代，本期不实现）

| 方法 | 路径（规划） | 说明 | 本期状态 |
|---|---|---|---|
| GET | `/dashboard/stats` | 工作台概览统计（今日调用、Token、费用、活跃 Agent） | 不存在 |
| GET | `/dashboard/trends` | 用量趋势（按日期） | 不存在 |
| GET | `/dashboard/top-agents` | Agent 调用排行 | 不存在 |
| GET | `/dashboard/recent-alerts` | 活跃告警列表 | 不存在 |
| GET | `/dashboard/resource-usage` | 资源使用情况 | 不存在 |

> 路径按现有前端 API 实现 `app/src/services/api/dashboard.ts` 的调用对齐（趋势 `/dashboard/trends`、排行 `/dashboard/top-agents`、告警 `/dashboard/recent-alerts`），后续迭代实际实现时以届时契约为准重新设计。后续迭代实现时需按 PRD 权限编码规范补充 `dashboard:list` 等权限编码并纳入 RBAC 菜单/路由/接口控制；本期不做设计定稿。

### 1.4 关键流程（现状）

1. 用户登录后进入 `/` → `AuthGuard` 校验已登录 → 渲染 `Dashboard`。
2. 页面初始化调用 `dashboardService` 获取统计、趋势、排行、告警、资源用量数据（当前真实后端模式下接口缺失，可能展示加载失败/空态）。
3. 数据展示：统计卡片、趋势图、Agent 排行表格、告警列表、资源使用进度条。
4. 用户可在侧边栏切换到其他有权限的业务页面；工作台本身无权限要求。

### 1.5 本期改动点

- 无功能改动；仅确认菜单/路由不纳入权限控制（登录即可）。
- 不在工作台展示无权限提示（它不属于权限控制页面）。
- 若其他模块的全局改造（如 `apiClient` 401/403 处理）影响到工作台，需保证 401 仍能跳转登录、403 仅提示不崩溃（按 `rbac-plan.md`）。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 工作台 | `/` | 仅登录（本期不受控） | 平台数据总览首页 | `docs/ui/v1_dashboard.html` |

### 2.2 布局与组件

- **整体布局**：沿用 `DashboardLayout`（左侧导航 + 顶部面包屑 + 内容区）。
- **顶部统计卡片区**：4 个指标卡片——今日调用次数、Token 用量、费用、活跃 Agent（含环比趋势箭头/颜色）。
- **趋势图区域**：调用量/Token 用量随时间变化（折线/面积图；项目后续集成 Recharts，见 PRD 前端待完善项）。
- **Agent 排行表格**：Agent 名称、调用次数、成功率、平均延迟。
- **告警列表**：级别徽标（info/warning/error/critical）、消息、时间、状态（active/acknowledged/resolved）。
- **资源使用区**：资源名称、已用/总量、百分比进度条、单位。
- **加载/空/错误态（目标设计，后续迭代）**：骨架屏或 loading；无数据时展示空态；请求失败展示错误提示与重试。现状：`Dashboard.tsx` 使用 `Promise.all` 单 catch，无独立错误/重试 UI，本期不修改。

### 2.3 交互与状态

- 页面加载（目标设计，后续迭代）：并行请求各数据区块；任一区块失败只影响该区块（展示空态/重试），不拖垮整页。现状：`Promise.all` 单 catch，按现状保持，本期不修改。
- 时间范围/刷新（如原型已有）：切换后重新拉取数据。
- 告警条目可点击（如原型已有）跳转或展开详情（后续迭代完善）。
- 数据刷新不强制登出；401 按 `rbac-plan.md` 统一处理。

### 2.4 权限与访问

- 侧边栏“工作台”菜单：登录即可见（不隐藏）。
- 路由 `/`：仅需登录；无权限角色仍可访问。
- 页面内暂无可权限控制的写操作（本期不受控）。

---

## 3. 数据库设计

> 本期工作台**无数据库表**（PRD O-5、5.1 无结构变更）。以下给出前端数据模型的概念模型（类图）以及后续迭代的物理模型规划草案（非本期实施）。

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class DashboardStats {
        +int todayCalls
        +float todayCallsTrend
        +int tokenUsage
        +float tokenUsageTrend
        +float cost
        +float costTrend
        +int activeAgents
        +int totalAgents
        +float activeAgentsTrend
    }

    class TrendData {
        +string date
        +int calls
        +int tokens
    }

    class AgentRanking {
        +string agentId
        +string agentName
        +int calls
        +float successRate
        +float avgLatency
    }

    class Alert {
        +string id
        +string level
        +string message
        +string time
        +string status
    }

    class ResourceUsage {
        +string name
        +float used
        +float total
        +float percentage
        +string unit
    }

    DashboardStats "1" -- "0..*" TrendData : 展示
    DashboardStats "1" -- "0..*" AgentRanking : 排行
    DashboardStats "1" -- "0..*" Alert : 告警
    DashboardStats "1" -- "0..*" ResourceUsage : 资源使用
```

### 3.2 物理模型（ER 模型 / 后续迭代规划草案）

> 以下为后续迭代**规划草案**，本期不建表、不写迁移；字段以聚合统计与告警为主，实际实现时需结合对话日志/用量数据来源重新评审。

```mermaid
erDiagram
    METRIC_DAILY_STATS {
        date stat_date PK "统计日期"
        int calls "当日调用次数"
        bigint input_tokens "输入 Token"
        bigint output_tokens "输出 Token"
        numeric cost "当日费用"
        int avg_latency_ms "平均延迟 ms"
        numeric success_rate "成功率 %"
        datetime updated_at "更新时间"
    }

    ALERT_EVENTS {
        bigint id PK "自增主键"
        varchar level "级别：info/warning/error/critical"
        varchar title "告警标题"
        text message "告警内容"
        varchar status "状态：active/acknowledged/resolved"
        datetime triggered_at "触发时间"
        datetime resolved_at "解决时间，可空"
    }
```

### 3.3 数据规则（现状 / 规划）

- 现状：无后端表；工作台展示数据来自前端 Mock 数据层（`app/src/services/mock/dashboard.ts`）。
- 规划：用量/费用统计建议以按日聚合表 `metric_daily_stats` 存储，供趋势与总览查询；告警建议落地为 `alert_events`；两者均由后续统计/对话日志模块写入。
- 本期不修改任何表结构与种子数据。

---

## 4. 实施任务（本期保持现状，TDD，小步提交）

### Task 1: 确认工作台不纳入权限控制

**Files:**
- Verify: `app/src/App.tsx`（`/` 路由仅受 `AuthGuard` 保护）
- Verify: `app/src/layouts/DashboardLayout.tsx`（“工作台”菜单登录即可见，无权限判断）
- Verify: `app/src/components/AuthGuard.tsx`（未登录重定向 `/login`）

**Interfaces:**
- Consumes: `hasPermission`（`rbac-plan.md` Task 5）——仅用于其他菜单/按钮，不应用于工作台菜单与路由。
- Produces: 工作台是“登录即可”页面，无权限编码依赖；AC-REG-03 要求其保持现有行为。

- [ ] Step 1: 按 2.4 表列出验收清单：未登录访问 `/` 重定向 `/login`；无任何权限的用户登录后可访问 `/`；侧边栏“工作台”始终可见。
- [ ] Step 2: 核对实现：菜单与路由未接入权限判断；若被误接入则移除权限判断（保持登录即可）。
- [ ] Step 3: 手工验证：在真实后端模式与 Mock 模式下分别登录访问 `/`，确认不被 403/无权限页拦截；页面加载失败时不影响其他导航。
- [ ] Step 4: 按用户指定的 commit message 提交。

### Task 2: 工作台模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` O-5、4.3.3 表 1/表 2、AC-REG-03、4.5 B-03

**Interfaces:**
- Consumes: Task 1 的核对结果。
- Produces: AC-REG-03 中工作台“保持现有行为不变”的验证记录。

- [ ] Step 1: 启动前后端，使用管理员与无权限角色分别访问工作台，记录页面表现（不因权限改造出现回归）。
- [ ] Step 2: 确认未新增工作台数据库表，且未修改任何原型文件（包括既有 `docs/ui/v1_dashboard.html`）。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
