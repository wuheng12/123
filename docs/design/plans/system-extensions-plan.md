# 系统扩展模块实施计划（system-extensions-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 明确系统扩展模块（API 密钥、审计日志、告警规则、系统配置）的现状基线、架构设计、页面原型与数据模型设计；按 PRD O-5，本期**不新增权限控制、不修复既有接口缺失**，保持前端 Mock 页面现状，并登记后续迭代的后端接口与数据库设计。

**Architecture:** 前后端分离。系统扩展目前**只有前端页面**：`app/src/pages/system/ApiKeys.tsx`、`Audit.tsx`、`Alerts.tsx`、`Settings.tsx` 调用数据服务层（`app/src/services/system.ts`）；后端尚无对应模块与接口；`apiSystemService` 也缺少这些方法（PRD 4.5 B-03）。前端路由 `/system/api-keys`、`/system/audit`、`/system/alerts`、`/system/settings` 本期仅登录即可访问（PRD 4.3.3 表 1/表 2：本期不受控）。

**Tech Stack:** 前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web）；后端（后续迭代）Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2；SQLite（本地）/ MySQL（可选）。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（4.1 模块总览、O-5、4.3.3 表 1/表 2、4.5 B-03、AC-REG-03）；现状基线 `docs/PROJECT_SPEC.md` 与 `app/docs/09-系统管理.md`。

## Global Constraints

- 架构固定为前后端分离，PC Web（React 生态），无移动端/小程序；后端 Python + FastAPI + SQLAlchemy + Pydantic。
- 本期系统扩展**不在权限控制范围**：系统管理下的 API 密钥/审计日志/告警规则/系统配置菜单与路由登录即可访问（PRD 表 1/表 2）；用户/角色/权限管理页仍分别受 `user:list`/`role:list`/`permission:list` 控制（见各自计划）。
- 本期不修复系统扩展后端接口缺失、`apiSystemService` 方法缺失及类型历史问题（O-5、4.5 B-01/B-03）；不新增数据库表。
- 本计划只产出文档，不编写源码。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **菜单分组与不受控项**：API 密钥/审计日志/告警规则/系统配置四个菜单始终显示（登录即可），不因权限过滤被隐藏；因此“系统管理”分组始终可见。
2. **未登录访问**：访问四个页面任一未登录时重定向 `/login`；登录后任意权限角色可进入（不受控）。
3. **接口缺失时的降级**：真实后端模式下相关接口不存在、`apiSystemService` 无对应方法（B-03），页面应展示错误/空态而不崩溃，不影响其他导航。
4. **系统配置空值/保存**：设置表单字段（系统名称、默认模型、默认温度/最大 Tokens、SMTP 等）空值/非法数值输入有校验提示，不出现未处理异常。
5. **审计日志与告警筛选**：按模块/动作/关键词/时间筛选（如原型已有）返回空结果时展示空态；分页边界正常。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：前端类型定义见 `app/src/services/types/system.ts`：`ApiKey`（id、name、key、permissions：all/readonly/agent_only、status、rateLimit、callCount、lastUsedAt、createdBy、createdAt）、`AuditLog`（userId、username、action、module、targetId、targetName、detail、ipAddress、createdAt）、`AlertRule`（name、description、condition：metric/operator/threshold/duration、status、createdBy）、`ActiveAlert`、`SystemAlert`、`SystemSettings`（systemName、systemDescription、defaultLanguage、defaultModel、defaultTemperature、defaultMaxTokens、smtpServer、smtpPort、senderEmail）。后端没有 api-key/audit/alert/settings 模块；`apiSystemService` 只有用户/角色/权限方法，缺少系统扩展方法（B-03）；前端页面与 Mock 数据存在，原型 `docs/ui/v9_system.html`。

本期范围（PRD）：O-5 不受控页面——保持现有行为不变，不加权限门槛，不修复接口缺失（AC-REG-03）。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 前端-页面 | API 密钥 | 密钥列表、创建、启停/删除（Mock） | `app/src/pages/system/ApiKeys.tsx` |
| 前端-页面 | 审计日志 | 日志列表、筛选、分页 | `app/src/pages/system/Audit.tsx` |
| 前端-页面 | 告警规则 | 规则列表、创建/编辑/启停、活跃告警 | `app/src/pages/system/Alerts.tsx` |
| 前端-页面 | 系统配置 | 系统信息、默认模型、SMTP 等设置表单 | `app/src/pages/system/Settings.tsx` |
| 前端-服务 | Mock / API 实现 | 系统扩展数据（Mock 实现完整；API 实现缺少方法，B-03） | `app/src/services/mock/system.ts`、`app/src/services/api/system.ts`、`app/src/services/system.ts` |
| 前端-类型 | 类型定义 | `ApiKey`、`AuditLog`、`AlertRule`、`ActiveAlert`、`SystemAlert`、`SystemSettings` | `app/src/services/types/system.ts` |
| 前端-路由/菜单 | 入口 | `/system/api-keys`、`/system/audit`、`/system/alerts`、`/system/settings` 与菜单项，登录即可 | `app/src/App.tsx`、`app/src/layouts/DashboardLayout.tsx` |
| 后端（后续） | 系统扩展模块 | API Key/审计/告警/系统配置接口（尚未实现） | 规划中，无现有文件 |

### 1.3 接口规划（后续迭代，本期不实现）

| 方法 | 路径（规划） | 说明 | 本期状态 |
|---|---|---|---|
| GET/POST/PUT/DELETE | `/api-keys`、`/api-keys/{id}` | API 密钥管理（创建返回明文一次、列表/详情脱敏） | 不存在 |
| GET | `/audit-logs` | 审计日志分页查询/筛选 | 不存在 |
| GET/POST/PUT/DELETE | `/alert-rules`、`/alert-rules/{id}` | 告警规则 CRUD、启停 | 不存在 |
| GET | `/alerts` | 活跃/历史告警列表、确认/解决 | 不存在 |
| GET/PUT | `/system/settings` | 系统配置读取与保存 | 不存在 |

> 后续迭代实现时需按 PRD 权限编码规范补充 `api-key:*`、`audit:list`、`alert:*`、`settings:*` 等权限编码并纳入 RBAC 控制；本期不做定稿。

### 1.4 关键流程（现状）

1. 登录后进入系统管理分组，点击 API 密钥/审计日志/告警规则/系统配置菜单进入对应页面（仅登录，无权限检查；四个菜单始终可见）。
2. 页面调用 `systemService`（当前 `apiSystemService` 缺少系统扩展方法，真实后端模式下运行时报错，B-03，不修复）。
3. Mock 模式下页面可展示演示数据。

### 1.5 本期改动点

- 无功能改动；确认这四个菜单/路由不接入权限判断（登录即可）；系统管理分组始终可见。
- 若全局 `apiClient` 401/403 处理变更影响这些页面：401 仍跳登录；403 仅提示（本期不受控页面不应出现 403）。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 所需权限 | 说明 | 原型 |
|---|---|---|---|---|
| API 密钥 | `/system/api-keys` | 仅登录（本期不受控） | 密钥列表、创建/启停/删除（Mock） | `docs/ui/v9_system.html` |
| 审计日志 | `/system/audit` | 仅登录（本期不受控） | 操作日志列表、筛选、分页 | `docs/ui/v9_system.html` |
| 告警规则 | `/system/alerts` | 仅登录（本期不受控） | 规则管理、活跃告警 | `docs/ui/v9_system.html` |
| 系统配置 | `/system/settings` | 仅登录（本期不受控） | 系统信息、默认模型参数、SMTP 配置 | `docs/ui/v9_system.html` |

### 2.2 布局与组件

- **API 密钥页**：标题“API 密钥”、创建密钥按钮；表格列：名称、密钥（脱敏）、权限范围（all/readonly/agent_only）、状态、速率限制、调用次数、最后使用时间、创建人/时间、操作（启用/禁用、删除）；创建弹窗（名称、权限范围、速率限制）。
- **审计日志页**：筛选区（动作类型 create/update/delete/publish/login/logout/config/upload、模块、关键词、时间范围）；表格列：时间、用户、动作、模块、目标、详情、IP；分页。
- **告警规则页**：规则列表（名称、描述、条件：metric/operator/threshold/duration、状态、创建人、操作：编辑/启停/删除）；活跃告警/告警事件列表（级别、消息、触发时间、状态、确认/解决）；新建/编辑规则弹窗。
- **系统配置页**：系统信息（systemName、systemDescription、defaultLanguage）、默认模型/参数（defaultModel、defaultTemperature、defaultMaxTokens）、SMTP（smtpServer、smtpPort、senderEmail）表单；保存/重置按钮；成功/失败提示。
- **公共**：loading、空态、错误提示与重试；无权限态不适用（本期仅登录）。

### 2.3 交互与状态

- 列表/筛选/分页：loading、空态；筛选变化重置页码。
- 创建/保存/删除成功：刷新数据并提示；失败展示错误。
- 系统配置保存：表单必填/数值范围校验（温度、端口、最大 Tokens）；保存失败保持表单值。
- 真实后端模式下接口缺失：页面展示错误提示/空态，不崩溃、不影响其他导航。

### 2.4 权限与访问

- 菜单“系统管理 → API 密钥 / 审计日志 / 告警规则 / 系统配置”与对应路由：登录即可，本期不接入 `hasPermission`（PRD 表 1/表 2）。
- 系统管理分组始终可见（其余未被授予 `user:list`/`role:list`/`permission:list` 的子菜单被隐藏，但这些不受控项始终保留）。

---

## 3. 数据库设计

> 本期系统扩展**无数据库表**（O-5、5.1 无结构变更）。以下为前端类型的概念模型与后续迭代物理模型规划草案（非本期实施）。

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class ApiKey {
        +string id
        +string name
        +string key
        +string permissions
        +string status
        +int rateLimit
        +int callCount
        +datetime lastUsedAt
        +string createdBy
        +datetime createdAt
    }

    class AuditLog {
        +string id
        +string userId
        +string username
        +string action
        +string module
        +string targetId
        +string targetName
        +string detail
        +string ipAddress
        +datetime createdAt
    }

    class AlertRule {
        +string id
        +string name
        +string description
        +string metric
        +string operator
        +float threshold
        +int duration
        +string status
        +string createdBy
        +datetime createdAt
        +datetime updatedAt
    }

    class SystemAlert {
        +string id
        +string ruleId
        +string ruleName
        +string level
        +string message
        +datetime triggeredAt
        +string status
        +string acknowledgedBy
        +datetime resolvedAt
    }

    class SystemSettings {
        +string systemName
        +string systemDescription
        +string defaultLanguage
        +string defaultModel
        +float defaultTemperature
        +int defaultMaxTokens
        +string smtpServer
        +int smtpPort
        +string senderEmail
    }

    AlertRule "1" -- "0..*" SystemAlert : 触发
    AuditLog "0..*" --> ApiKey : 操作记录
```

### 3.2 物理模型（ER 模型 / 后续迭代规划草案）

> 以下为后续迭代**规划草案**，本期不建表、不写迁移；字段以现有前端类型为蓝本，实际实现前需重新评审。
> 类型说明：3.1 类图字段类型沿用前端类型（`string` id）；3.2 ER 字段类型为后续物理模型规划类型（`bigint` id）。

```mermaid
erDiagram
    USERS |o--o{ API_KEYS : "created_by (SET NULL)"
    USERS |o--o{ AUDIT_LOGS : "user_id (SET NULL)"
    ALERT_RULES |o--o{ SYSTEM_ALERTS : "rule_id (SET NULL)"
    MODELS |o--o| SYSTEM_SETTINGS : "default_model_id (SET NULL)"
    SYSTEM_SETTINGS {
        bigint id PK "单行配置主键"
        varchar system_name "系统名称"
        varchar system_description "系统描述"
        varchar default_language "默认语言"
        bigint default_model_id FK "默认模型ID，可空"
        numeric default_temperature "默认温度"
        int default_max_tokens "默认最大 Tokens"
        varchar smtp_server "SMTP 服务器"
        int smtp_port "SMTP 端口"
        varchar sender_email "发件邮箱"
        datetime updated_at "更新时间"
    }

    API_KEYS {
        bigint id PK "自增主键"
        varchar name "密钥名称"
        varchar key_prefix "密钥前缀/标识（明文仅创建时返回一次）"
        varchar key_hash "密钥哈希"
        varchar permissions "权限范围：all/readonly/agent_only"
        varchar status "状态：active/disabled/expired"
        int rate_limit "速率限制"
        bigint call_count "调用次数"
        datetime last_used_at "最后使用时间，可空"
        bigint created_by FK "创建人 → users.id，可空"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    AUDIT_LOGS {
        bigint id PK "自增主键"
        bigint user_id FK "操作人 → users.id，可空"
        varchar username "操作人用户名"
        varchar action "动作：create/update/delete/publish/login/logout/config/upload"
        varchar module "模块：agent/model/prompt/knowledge/tool/system/user"
        varchar target_id "目标ID，可空"
        varchar target_name "目标名称，可空"
        text detail "详情"
        varchar ip_address "IP 地址"
        datetime created_at "操作时间"
    }

    ALERT_RULES {
        bigint id PK "自增主键"
        varchar name "规则名称"
        varchar description "规则描述"
        varchar metric "指标"
        varchar operator "比较符：gt/lt/eq/gte/lte"
        numeric threshold "阈值"
        int duration "持续时长"
        varchar status "状态：enabled/disabled"
        varchar created_by "创建人"
        datetime created_at "创建时间"
        datetime updated_at "更新时间"
    }

    SYSTEM_ALERTS {
        bigint id PK "自增主键"
        bigint rule_id FK "规则ID → alert_rules.id ON DELETE SET NULL，可空"
        varchar rule_name "规则名称"
        varchar level "级别：info/warning/error/critical"
        text message "告警内容"
        datetime triggered_at "触发时间"
        varchar status "状态：active/acknowledged/resolved"
        varchar acknowledged_by "确认人，可空"
        datetime acknowledged_at "确认时间，可空"
        datetime resolved_at "解决时间，可空"
    }

    USERS {
        bigint id PK
        varchar username "用户名"
    }

    MODELS {
        bigint id PK
        varchar name "模型名称"
    }
```

### 3.3 数据规则（现状 / 规划）

- 现状：无后端表；页面数据来自 Mock 数据层（`app/src/services/mock/system.ts`）或接口缺失（B-03）。
- 规划：API 密钥仅存哈希、明文只在创建时返回一次；审计日志只追加不修改；告警规则与告警事件 1:N（`rule_id` 可空，删除规则时置 SET NULL）；`api_keys.created_by`、`audit_logs.user_id` 可空（SET NULL）；系统配置单行记录，`default_model_id` 可空（引用 `models.id`，SET NULL）。实际字段以后续迭代评审为准。
- 本期不修改任何表结构与种子数据。

---

## 4. 实施任务（本期保持现状，TDD，小步提交）

### Task 1: 确认系统扩展菜单/路由不受权限控制

**Files:**
- Verify: `app/src/App.tsx`（`/system/api-keys`、`/system/audit`、`/system/alerts`、`/system/settings` 路由仅受 `AuthGuard` 登录校验）
- Verify: `app/src/layouts/DashboardLayout.tsx`（四个菜单项始终显示，不接入 `hasPermission`）
- Verify: `app/src/pages/system/ApiKeys.tsx`、`Audit.tsx`、`Alerts.tsx`、`Settings.tsx`（无权限判断）

**Interfaces:**
- Consumes: `hasPermission`（`rbac-plan.md` Task 5）——不应用于系统扩展四个菜单与路由。
- Produces: 系统扩展页面为“登录即可”，系统管理分组始终可见；AC-REG-03 要求保持现有行为。

- [ ] Step 1: 按 2.4 表与 Review Focus 列出验收清单：未登录访问四个路由跳登录；任意已登录角色可进入且菜单可见；用户/角色/权限三个菜单仍按各自权限显隐；系统管理分组始终显示。
- [ ] Step 2: 核对实现：四个菜单/路由未接入权限判断；若被误接入则移除权限判断（保持登录即可）。
- [ ] Step 3: 手工验证真实后端模式（接口缺失时页面报错但不崩溃）与 Mock 模式下的页面表现。
- [ ] Step 4: 按用户指定的 commit message 提交。

### Task 2: 系统扩展模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` O-5、4.3.3 表 1/表 2、AC-REG-03、4.5 B-03

**Interfaces:**
- Consumes: Task 1 的核对结果。
- Produces: AC-REG-03 中系统扩展“保持现有行为不变”的验证记录。

- [ ] Step 1: 启动前后端，使用管理员与无权限角色分别访问四个系统扩展页面并记录表现。
- [ ] Step 2: 确认未新增相关数据库表、未修改 `docs/ui/v9_system.html`。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
