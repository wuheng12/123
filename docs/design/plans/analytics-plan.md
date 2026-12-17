# 数据统计模块实施计划（analytics-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 明确数据统计模块的现状基线、架构设计、页面原型与数据模型设计；按 PRD O-5，本期**不新增权限控制、不修复既有接口缺失**，保持前端 Mock 页面现状，并登记后续迭代的后端统计接口与数据库设计。

**Architecture:** 前后端分离。数据统计目前**只有前端实现**：`app/src/pages/analytics/Usage.tsx`、`Costs.tsx`、`Evaluation.tsx` 通过数据服务层（`app/src/services/analytics.ts`，Mock/API 切换）获取统计数据；后端尚无 `analytics` 模块与接口。前端路由 `/analytics`、`/analytics/costs`、`/analytics/evaluation` 本期仅登录即可访问（PRD 4.3.3 表 1/表 2：本期不受控）。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web；图表后续集成 Recharts）；后端（后续迭代）Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（4.1 模块总览、O-5、4.3.3 表 1/表 2、4.5 B-03、AC-REG-03）；现状基线 `docs/PROJECT_SPEC.md` 与 `app/docs/08-数据统计.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 本期数据统计**不在权限控制范围**：菜单“数据统计”与路由 `/analytics*` 登录即可访问（PRD 表 1/表 2）。
- 本期不修复数据统计后端接口缺失/类型历史问题（O-5、4.5 B-01/B-03）；不新增数据库表。
- 本计划只产出文档，不编写源码。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **未登录访问 `/analytics`**：重定向 `/login`；登录后任意权限角色都能看到“数据统计”菜单并进入三个子页面（不受控）。
2. **无权限用户访问**：无任何权限的角色直接访问 `/analytics/costs`、`/analytics/evaluation` 不显示无权限页（本期仅登录）。
3. **接口缺失时的降级**：真实后端模式下 `/analytics/*` 接口不存在（B-03），页面应展示加载失败/空态而不崩溃、不影响其他导航。
4. **统计数值边界**：费用/单价等数值精度（小数位、货币单位）、百分比、空数据（除零/无数据）展示为 `0`/`--` 而非 `NaN`/`Infinity`。
5. **Mock 与真实模式切换**：`VITE_USE_MOCK` 切换后页面行为一致，类型定义与组件字段一致。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：前端类型定义见 `app/src/services/types/analytics.ts`：`AnalyticsOverview`（totalCalls、totalTokens、totalCost、avgLatency 及趋势）、`DailyStats`（date、calls、inputTokens、outputTokens、cost、avgLatency、successRate）、`AgentAnalytics`（agentId、agentName、calls、tokens、cost、successRate、avgLatency）、`ModelAnalytics`（modelId、modelName、calls、inputTokens、outputTokens、cost）、`CostAnalysis`（monthCost、dailyAvgCost、projectedCost、budgetRemaining、costByModel[]、costByAgent[]）、`Evaluation`（avgSatisfaction、annotationCoverage、needsOptimization、avgRating、agentEvaluations[]、commonIssues[]）、`AgentEvaluation`、`CommonIssue`。后端没有 analytics 模块；前端三个页面与原型 `docs/ui/v8_analytics.html` 存在。

本期范围（PRD）：O-5 不受控页面——保持现有行为不变，不加权限门槛，不修复接口缺失（AC-REG-03）。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 前端-页面 | 用量统计 | 总览指标卡、趋势、Agent/模型维度统计 | `app/src/pages/analytics/Usage.tsx` |
| 前端-页面 | 费用分析 | 月度费用、日均、预测、预算剩余、按模型/Agent 费用分布 | `app/src/pages/analytics/Costs.tsx` |
| 前端-页面 | 效果评估 | 满意度、标注覆盖率、待优化数、Agent 评估表、常见问题 | `app/src/pages/analytics/Evaluation.tsx` |
| 前端-服务 | 数据服务入口 | `USE_MOCK` 切换 Mock/API；导出 `analyticsService` | `app/src/services/analytics.ts` |
| 前端-服务 | Mock / API 实现 | 统计接口数据获取 | `app/src/services/mock/analytics.ts`、`app/src/services/api/analytics.ts` |
| 前端-类型 | 类型定义 | 上述 8 个统计类型 | `app/src/services/types/analytics.ts` |
| 前端-路由/菜单 | 入口 | `/analytics`、`/analytics/costs`、`/analytics/evaluation` 与菜单，登录即可 | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |
| 后端（后续） | 统计分析模块 | 用量/费用/评估聚合接口（尚未实现） | 规划中，无现有文件 |

### 1.3 接口规划（后续迭代，本期不实现）

| 方法 | 路径（规划） | 说明 | 本期状态 |
|---|---|---|---|
| GET | `/analytics/overview` | 用量总览指标与环比趋势 | 不存在 |
| GET | `/analytics/daily` | 按日统计（调用、Token、费用、延迟、成功率） | 不存在 |
| GET | `/analytics/agents` | 按 Agent 维度统计 | 不存在 |
| GET | `/analytics/models` | 按模型维度统计 | 不存在 |
| GET | `/analytics/costs` | 费用分析（月度/日均/预测/预算/分布） | 不存在 |
| GET | `/analytics/evaluation` | 效果评估汇总 | 不存在 |

> 后续迭代实现时需按 PRD 权限编码规范补充 `analytics:list` 等权限编码并纳入 RBAC 菜单/路由/接口控制。

### 1.4 关键流程（现状）

1. 登录后侧边栏点击“数据统计” → 进入 `/analytics`（仅登录，无权限检查）；子导航进入费用分析 `/analytics/costs` 与效果评估 `/analytics/evaluation`。
2. 页面调用 `analyticsService` 获取对应数据并展示指标卡、图表占位/表格、排行与问题列表。
3. 真实后端模式下接口不存在，页面展示加载失败/空态（B-03，本期不修复）。

### 1.5 本期改动点

- 无功能改动；确认菜单与路由不纳入权限控制（登录即可）。
- 若全局 `apiClient` 401/403 处理变更影响本页面：401 仍跳登录；403 仅提示（本期本页面不应出现 403）。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| 用量统计 | `/analytics` | 仅登录（本期不受控） | 总览指标、趋势、维度统计 | `docs/ui/v8_analytics.html` |
| 费用分析 | `/analytics/costs` | 仅登录（本期不受控） | 费用总览、预算、按模型/Agent 分布 | `docs/ui/v8_analytics.html`（费用视图参考） |
| 效果评估 | `/analytics/evaluation` | 仅登录（本期不受控） | 满意度、评估表、常见问题 | `docs/ui/v8_analytics.html`（评估视图参考） |

### 2.2 布局与组件

- **用量统计**：指标卡片（总调用次数、总 Token、总费用、平均延迟，各含趋势涨跌）；时间趋势图（调用量/Token，后续用 Recharts 绘制）；Agent 维度表格（调用、Token、费用、成功率、平均延迟）；模型维度表格（调用、输入/输出 Token、费用）。
- **费用分析**：指标卡（本月费用、日均费用、预计费用、预算剩余）；费用按模型/Agent 分布（饼图/柱状/列表）；费用趋势。
- **效果评估**：指标卡（平均满意度、标注覆盖率、待优化数量、平均评分）；Agent 评估表格（满意度、平均评分、标注数、待优化数、趋势 up/down/stable）；常见问题列表（类型、次数、占比、趋势）。
- **页面公共**：筛选/时间范围（如原型已有）、加载态、空态、错误重试；数字格式（货币、百分比、千分位）。

### 2.3 交互与状态

- 切换 Tab/子页面按路由进入对应页面；筛选条件变化重新请求。
- 图表/列表加载失败仅影响该区块，不拖垮整页（目标设计，后续迭代；现状按页面既有实现保持，本期不修改）。
- 无数据时展示空态/零值，不出现 `NaN`、`Infinity`。
- 401 由全局处理跳登录；权限项不受控。

### 2.4 权限与访问

- 菜单“数据统计”、路由 `/analytics*`：登录即可，本期不接入 `hasPermission`。
- 页面内暂无可权限控制的写操作（本期不受控）。

---

## 3. 数据库设计

> 本期数据统计**无数据库表**（O-5、5.1 无结构变更）。以下为前端类型的概念模型与后续迭代物理模型规划草案（非本期实施）。

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class AnalyticsOverview {
        +int totalCalls
        +int totalTokens
        +float totalCost
        +float avgLatency
        +float callsTrend
        +float tokensTrend
        +float costTrend
        +float latencyTrend
    }

    class DailyStats {
        +string date
        +int calls
        +int inputTokens
        +int outputTokens
        +float cost
        +float avgLatency
        +float successRate
    }

    class AgentAnalytics {
        +string agentId
        +string agentName
        +int calls
        +int tokens
        +float cost
        +float successRate
        +float avgLatency
    }

    class ModelAnalytics {
        +string modelId
        +string modelName
        +int calls
        +int inputTokens
        +int outputTokens
        +float cost
    }

    class CostAnalysis {
        +float monthCost
        +float dailyAvgCost
        +float projectedCost
        +float budgetRemaining
        +list costByModel
        +list costByAgent
    }

    class Evaluation {
        +float avgSatisfaction
        +float annotationCoverage
        +int needsOptimization
        +float avgRating
        +list agentEvaluations
        +list commonIssues
    }

    AnalyticsOverview "1" -- "0..*" DailyStats : 按日趋势
    AnalyticsOverview "1" -- "0..*" AgentAnalytics : 维度统计
    AnalyticsOverview "1" -- "0..*" ModelAnalytics : 维度统计
    CostAnalysis "1" -- "0..*" ModelAnalytics : 费用来源
    CostAnalysis "1" -- "0..*" AgentAnalytics : 费用来源
    Evaluation "1" -- "0..*" AgentAnalytics : 评估
```

### 3.2 物理模型（ER 模型 / 后续迭代规划草案）

> 以下为后续迭代**规划草案**，本期不建表、不写迁移；统计表可由对话日志/用量明细按日聚合生成，实际实现前需重新评审。

```mermaid
erDiagram
    ANALYTICS_DAILY_STATS {
        date stat_date PK "统计日期"
        int calls "调用次数"
        bigint input_tokens "输入 Token"
        bigint output_tokens "输出 Token"
        numeric cost "费用"
        int avg_latency_ms "平均延迟 ms"
        numeric success_rate "成功率 %"
        datetime updated_at "更新时间"
    }

    ANALYTICS_AGENT_DAILY_STATS {
        date stat_date PK "统计日期"
        bigint agent_id PK, FK "Agent ID"
        int calls "调用次数"
        bigint tokens "Token"
        numeric cost "费用"
        numeric success_rate "成功率 %"
        int avg_latency_ms "平均延迟 ms"
    }

    ANALYTICS_MODEL_DAILY_STATS {
        date stat_date PK "统计日期"
        bigint model_id PK, FK "模型 ID"
        int calls "调用次数"
        bigint input_tokens "输入 Token"
        bigint output_tokens "输出 Token"
        numeric cost "费用"
    }

    ANALYTICS_EVALUATION_SUMMARIES {
        date stat_date PK "统计日期"
        numeric avg_satisfaction "平均满意度"
        numeric annotation_coverage "标注覆盖率"
        int needs_optimization "待优化数量"
        numeric avg_rating "平均评分"
    }

    AGENTS {
        bigint id PK
        varchar name "Agent名称"
    }

    MODELS {
        bigint id PK
        varchar name "模型名称"
    }

    ANALYTICS_AGENT_DAILY_STATS }o--|| AGENTS : "agent_id"
    ANALYTICS_MODEL_DAILY_STATS }o--|| MODELS : "model_id"
```

### 3.3 数据规则（现状 / 规划）

- 现状：无后端表；统计数据来自前端 Mock 数据层（`app/src/services/mock/analytics.ts`）。
- 规划：统计表按 `stat_date`（+ 维度 ID）聚合；费用/Token/成功率由对话日志与模型调用明细汇总；评估汇总由标注数据计算。实际字段与汇总策略以后续迭代评审为准。
- 本期不修改任何表结构与种子数据。

---

## 4. 实施任务（本期保持现状，TDD，小步提交）

### Task 1: 确认数据统计不纳入权限控制

**Files:**
- Verify: `app/src/pages/analytics/Usage.tsx`、`Costs.tsx`、`Evaluation.tsx`（无权限判断）
- Verify: `app/src/App.tsx`（`/analytics*` 路由仅受 `AuthGuard` 登录校验）
- Verify: `app/src/layouts/DashboardLayout.tsx`（“数据统计”菜单登录即可见）

**Interfaces:**
- Consumes: `hasPermission`（`rbac-plan.md` Task 5）——不应用于数据统计菜单/路由。
- Produces: 数据统计是“登录即可”页面，无权限编码依赖；AC-REG-03 要求保持现有行为。

- [ ] Step 1: 按 2.4 表列出验收清单：未登录访问 `/analytics` 重定向 `/login`；任意已登录角色能看见菜单并进入三个子页面；不被 403/无权限页拦截。
- [ ] Step 2: 核对实现：菜单与路由未接入权限判断；若被误接入则移除权限判断（保持登录即可）。
- [ ] Step 3: 手工验证真实后端模式与 Mock 模式下访问三个统计页面（接口缺失时显示错误/空态而不崩溃，不影响其他导航）。
- [ ] Step 4: 按用户指定的 commit message 提交。

### Task 2: 数据统计模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` O-5、4.3.3 表 1/表 2、AC-REG-03、4.5 B-03

**Interfaces:**
- Consumes: Task 1 的核对结果。
- Produces: AC-REG-03 中数据统计“保持现有行为不变”的验证记录。

- [ ] Step 1: 启动前后端，使用管理员与无权限角色分别访问三个统计页面并记录表现。
- [ ] Step 2: 确认未新增统计相关数据库表、未修改 `docs/ui/v8_analytics.html`。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
