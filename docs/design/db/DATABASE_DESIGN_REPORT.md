# 辰光 Agent Platform 数据库设计报告

| 项目 | 内容 |
|---|---|
| 文档名称 | 辰光 Agent Platform 数据库设计报告 |
| 文档版本 | V1.0 |
| 编制日期 | 2026-12-18 |
| 设计角色 | 资深数据库设计师 |
| 上游依据 | `docs/prd/PROJECT_SPEC_V3.md`（PRD V3.0）、`docs/design/plans/**/*.md`（17 份模块计划）、现有代码基线 `src/modules/*/model.py`、`alembic/versions/*.py`、`init_data.py` |
| 目标数据库 | 关系型：**MySQL 8.0+**（生产）/ **SQLite 3**（本地开发）；NoSQL：**Redis**（生产）/ fakeredis（本地开发） |
| 交付目录 | `docs/design/db/` |

### 交付物清单

| 文件 | 说明 |
|---|---|
| `script.sql` | MySQL 8.0+ 建库建表脚本（31 张表：一期核心库 15 张 + 后续规划 16 张，含主键、唯一键、索引、外键与注释） |
| `script_sqlite.sql` | SQLite 3 本地开发等价建表脚本（与 `script.sql` 一一对应，含 `updated_at` 触发器） |
| `init_data.sql` | 初始化数据脚本（MySQL / SQLite 通用：48 条权限、admin/operator 角色权限、admin 账号与业务演示数据） |
| `DATABASE_DESIGN_REPORT.md` | 本报告 |
| `er-conceptual.png` / `.html` | 概念数据模型 ER 图（高清 PNG 5312×3032 + HTML/SVG 源，内联 SVG 与样式、字体含本地回退） |
| `er-physical.png` / `.html` | 物理数据模型 ER 图 · 一期核心库 15 张表（高清 PNG 4992×2552 + HTML 源） |
| `er-physical-roadmap.png` / `.html` | 物理数据模型 ER 图 · 后续规划 16 张表草案（高清 PNG 4992×2664 + HTML 源） |

> 说明：Redis 属于 schema-less 键值存储，无需建库/建表脚本；键命名、TTL 与读写约定见第 4 章。

---

## 1. 概述

### 1.1 设计目标

1. 以 PRD V3 与 17 份模块计划书为需求输入，结合现有 SQLAlchemy 2.0 模型与 Alembic 迁移基线，形成**可直接落地的 MySQL 生产建库脚本**与**免 Docker 的 SQLite 本地开发脚本**，两者表结构一一对应。
2. 覆盖两类数据库：**关系型数据库（MySQL / SQLite）** 承担全部持久化业务数据；**NoSQL 数据库（Redis / fakeredis）** 承担验证码等短生命周期键值与可选缓存。
3. 明确概念模型与物理模型：概念模型（`er-conceptual.png`）表达 27 个逻辑实体与基数关系；物理模型（`er-physical.png`、`er-physical-roadmap.png`）表达 31 张表的字段、类型、主键、外键、索引与删除策略。
4. 提供与 PRD V3 4.4/4.5 一致的初始化数据（48 条权限、admin 48 项、operator 31 项、admin/123456 账号与业务演示数据）。

### 1.2 设计范围

| 类别 | 范围 |
|---|---|
| 一期核心库（15 张表） | `users`、`roles`、`permissions`、`user_roles`、`role_permissions`、`model_providers`、`models`、`prompts`、`prompt_versions`、`knowledge_bases`、`documents`、`segments`、`tools`、`agents`、`agent_versions` |
| 后续迭代规划库（16 张表，草案） | 对话日志 5 张、数据统计 4 张、系统扩展 5 张、智能助手 2 张（PRD V3 O-4 / O-5，对应 `docs/design/plans/` 草案；`script.sql` 第二部分、`er-physical-roadmap.png`） |
| NoSQL（Redis） | 现有验证码键 `captcha:{uuid}`；规划建议键前缀（限流、可选缓存） |
| 初始化数据 | RBAC 基础数据（必需）+ 演示业务数据（可按需裁剪） |

> **一期上线建议只执行 `script.sql` 第一部分（15 张核心表）**；第二部分的 16 张规划表已列入脚本与报告，后续随对应模块立项评审后启用（可在评审后拆分/调整），一期应用不会读写这些表。

### 1.3 需求与设计输入

- `docs/prd/PROJECT_SPEC_V3.md`：3.5 数据模型、4.3~4.5 权限模型与权限清单、7.3 接口权限映射（76 个接口 / 72 个需权限接口）、O-4/O-5 规划范围。
- `docs/design/plans/*.md`：17 份模块计划书第 3 章「数据库设计」的概念模型、物理模型、约束与数据规则。
- 现有实现基线：`src/modules/*/model.py`（15 张表 ORM 模型）、`alembic/versions/*.py`（最终 revision `d858feccac09`）、`src/core/base_model.py`（`id`/`created_at`/`updated_at` 约定）、`src/infra/*`（SQLite + fakeredis）、`init_data.py`（原有演示数据）、`docker/docker-compose.yaml`（MySQL 8.4 / Redis / MinIO 配置）。

## 2. 总体架构与数据库选型

### 2.1 存储选型

| 存储 | 选型 | 本地开发 | 生产环境 | 用途 |
|---|---|---|---|---|
| 关系型数据库 | **MySQL 8.0+** | **SQLite 3**（`sqlite+aiosqlite:///./chenguang.db`） | MySQL 8.4（`docker-compose.yaml` 提供 mysql:8.4） | 全部持久化业务数据、RBAC、版本快照、规划中的日志/统计表 |
| NoSQL 数据库 | **Redis** | fakeredis（内存实现，接口与 Redis 一致） | Redis（`redis:latest`，`requirepass 123456`，`appendonly yes`） | 图形验证码键值（TTL 300s）；规划中的限流/可选缓存 |

### 2.2 MySQL 与 SQLite 的差异处理

设计脚本采用「**MySQL 为生产标准、SQLite 为开发等价镜像**」策略：同一份逻辑模型、同一份初始化数据脚本在两套数据库上可得到一致的表结构、约束与种子数据。

| 差异点 | MySQL（`script.sql`） | SQLite（`script_sqlite.sql`） | 说明 |
|---|---|---|---|
| 自增主键 | `BIGINT NOT NULL AUTO_INCREMENT` | `INTEGER PRIMARY KEY AUTOINCREMENT` | SQLite 仅 `INTEGER PRIMARY KEY` 支持自增；与 ORM `BigInteger().with_variant(Integer, "sqlite")` 一致 |
| 布尔类型 | `TINYINT(1)` | `INTEGER`（0/1） | ORM `Boolean` 映射 |
| 字符集 / 排序 | `utf8mb4` / `utf8mb4_unicode_ci`，`ENGINE=InnoDB` | UTF-8（SQLite 默认） | 与 `docker-compose.yaml` 的 `MYSQL_CHARSET=utf8mb4` 一致 |
| 时间字段 | `DATETIME DEFAULT CURRENT_TIMESTAMP`，`updated_at` 加 `ON UPDATE CURRENT_TIMESTAMP` | `DATETIME DEFAULT CURRENT_TIMESTAMP`；`updated_at` 用触发器维护 | SQLite 不支持 `ON UPDATE CURRENT_TIMESTAMP` |
| 注释 | 列 `COMMENT` 与表 `COMMENT` | 列尾 `-- 注释` | SQLite 不支持 COMMENT 语法 |
| JSON | 原生 `JSON` 类型 | `JSON`（TEXT 亲和） | SQLAlchemy `JSON` 两端兼容 |
| 外键执行 | InnoDB 默认强制 | 脚本顶部 `PRAGMA foreign_keys = ON` | 应用连接需自行开启 PRAGMA（见 11.2） |
| 索引定义 | 建表语句内 `UNIQUE KEY` / `KEY` | 独立 `CREATE [UNIQUE] INDEX IF NOT EXISTS` | 两边索引名与列完全一致 |
| 字符集命名 | 库名 `chenguang`（与 `.env.example` / docker compose 一致） | 数据库文件 `chenguang.db` | — |

### 2.3 部署拓扑（生产建议）

```
应用（FastAPI + SQLAlchemy async）
  ├── asyncmy → MySQL 8.x（chenguang 库，私有网络）
  ├── redis.asyncio → Redis（requirepass / ACL，持久化 AOF）
  └── MinIO → 知识库文档对象存储（可选）
```

- MySQL 连接参数沿用 `config.py` 的 `DB_HOST` / `DB_PORT` / `DB_USER` / `DB_PASSWORD` / `DB_NAME`（当前 `DATABASE_URL` 在 `config.py` 中硬编码 SQLite；上线切换需改为按环境变量拼装 MySQL URL，见 11.3）。
- `docker/docker-compose.yaml` 已提供 MySQL 8.4、Redis、MinIO 的本地可选服务；其 `init` 目录可挂载 `script.sql` 与 `init_data.sql` 作为容器首次启动初始化脚本。

## 3. 关系型数据库设计规范

### 3.1 命名规范

| 对象 | 规则 | 示例 |
|---|---|---|
| 表名 | 小写下划线、复数名词 | `model_providers`、`knowledge_bases`、`agent_versions` |
| 字段 | 小写下划线 | `hashed_password`、`similarity_threshold` |
| 主键 | `id`（BIGINT 自增）；统计表使用业务复合/自然主键 | `users.id`；`analytics_agent_daily_stats(stat_date, agent_id)` |
| 外键约束 | `fk_<表名>_<列名>` | `fk_models_provider_id` |
| 唯一约束/索引 | `uk_<表名>_<列名>`；沿用 ORM 既有名称的 `ix_users_username` / `ix_users_email` | `uk_roles_code`、`ix_users_username` |
| 普通索引 | `ix_<表名>_<列名>` | `ix_models_provider_id` |
| 关联表 | `<a>_<b>` 复数小写，复合主键 | `user_roles`、`role_permissions` |

### 3.2 数据类型规范

| 场景 | 类型 | 说明 |
|---|---|---|
| 主键 / 外键 ID | `BIGINT` | MySQL 为 `BIGINT`；SQLite 脚本降级为 `INTEGER` |
| 布尔 | `TINYINT(1)` | 默认 `0/1` |
| 短文本（名称/编码/枚举值） | `VARCHAR(n)` | 长度按现有 ORM 字段定义保留（如 `username VARCHAR(50)`、`code VARCHAR(100)`） |
| 长文本 | `TEXT` | Prompt 正文、分段内容、描述、错误信息 |
| 结构化配置 | `JSON` | `tags`、`variables`、`config`、`function_definition`、`detail`、告警 `tags` 等 |
| 金额 / 单价 | `DECIMAL(10,6)`（模型单价）、`DECIMAL(12,4)`（费用汇总） | 禁止用 FLOAT 存金额 |
| 比率 / 百分比 | `DECIMAL(5,2)` | `success_rate`、`similarity_threshold` 使用 `FLOAT` 沿用现有模型 |
| 计数 | `INT` / `BIGINT` | Token 累计使用 `BIGINT` |
| 时间 | `DATETIME` / `DATE` | 现有模型使用无时区日期时间；统一由应用层按同一时区写入（见 12.1 时间规范建议） |
| 审计字段 | `created_at`、`updated_at` | `NOT NULL DEFAULT CURRENT_TIMESTAMP`；MySQL `updated_at` 自动更新；SQLite 由触发器维护（仅 `audit_logs` 只追加不设 `updated_at`） |

### 3.3 主键与关联约定

- 业务表统一使用无业务含义的自增 `id` 作为主键（`BaseModel` 约定）。
- 多对多关系通过两张关联表（`user_roles`、`role_permissions`）落地，复合主键天然防重。
- 所有外键均显式声明 `ON DELETE` 策略：聚合内子表 `CASCADE`；保留历史价值的引用 `SET NULL`（外键列可空）。
- 所有外键列均建立索引（MySQL 会自动为外键创建索引，本脚本显式命名 `ix_*` 以便两端一致与后续维护）。
- 不在核心库引入软删除字段；业务删除按外键策略物理删除或在应用层校验（如审计日志只追加）。

## 4. NoSQL（Redis）设计

### 4.1 定位与运行形态

Redis 在本平台中承担**短生命周期、可过期、无需事务持久化**的键值数据，不替代关系型数据库。当前实现见 `src/infra/redis_cache.py`、`src/modules/captcha/service.py`：

- 本地开发：`fakeredis.aioredis.FakeRedis(decode_responses=True)`（内存实现，进程退出即失效，无需 Docker）。
- 生产/可选：`docker/docker-compose.yaml` 中 Redis 服务（`requirepass 123456`、`appendonly yes`、端口 6379）；`config.py` 保留 `REDIS_HOST`、`REDIS_PORT`、`REDIS_PASSWORD`、`REDIS_DB` 配置，切换真实 Redis 需在 `redis_cache.py` 改用配置连接。
- 客户端：`redis.asyncio` 异步接口；数据库编号默认 `REDIS_DB=0`。

### 4.2 键设计（现状）

| Key 模式 | 数据类型 | Value 示例 | TTL | 写入场景 | 读取 / 消费 | 说明 |
|---|---|---|---|---|---|---|
| `captcha:{uuid}` | String | `8F4K`（4 位大写字母/数字） | **300 秒**（5 分钟） | `GET /api/v1/captcha` 生成：UUID 作为 `key` 返回前端，验证码写入 `captcha:{uuid}` | 登录 `POST /api/v1/auth/login` 或 `POST /api/v1/captcha` 校验：读取比较（忽略大小写），**校验成功后 `DEL` 一次性失效** | 字符生成规则：从 `A-Z0-9` 随机 4 位，并将 `0→O`、`1→I`、`5→S` 规避易混淆字符；过期或不存在返回业务码 `10001`，不匹配返回业务码 `10002` |

**键生命周期与行为约定：**

1. 获取验证码：`SET captcha:{uuid} <code> EX 300`；前端拿到 `{key: uuid, image: base64}`。
2. 校验成功：`GET` 命中后比较（`lower()` 忽略大小写），一致则 `DEL`（一次性失效，见 `docs/design/plans/README.md` 第 5 节待确认事项 5）。
3. 校验失败：验证码错误不删除键，可重试；键不存在（过期/已消费）返回 `10001`。
4. 并发安全：`GET` + `DEL` 非原子组合，极端并发下同一验证码可能被校验两次；当前登录场景风险可接受，若需强一次性语义可改为 `GETDEL`（Redis 6.2+）或 Lua 脚本。
5. 容量：每个验证码键极小（< 200 B），按峰值登录并发 × 300s 估算即可，无需持久化；即使开启 AOF 也会随过期自动清理。

### 4.3 规划建议键（本期未实现，仅作为后续扩展约定）

| 建议 Key 前缀 | 用途 | 建议数据结构 / TTL | 备注 |
|---|---|---|---|
| `rate_limit:{scope}:{identity}` | 登录/接口限流 | String 计数或 ZSet 滑动窗口，TTL 与窗口一致 | 当前未引入限流（PRD O-7） |
| `cache:user:{user_id}:perms` | 权限缓存（可选） | String/Set，短 TTL；权限变更主动失效 | **当前禁止使用**：PRD NFR-02/03 要求权限每次实时查库、不缓存 |
| `session:{jti}` | JWT 主动失效/登出黑名单（可选） | String，TTL 为 JWT 剩余有效期 | 当前 JWT 30 分钟无状态、登出仅清前端（PRD O-3） |
| `lock:{resource}:{id}` | 发布/回滚等互斥锁（可选） | String `NX PX` | 后续需要时引入 |

> 命名统一建议：业务前缀 + 冒号分层，键名全部小写、使用稳定 ID（不使用用户名/邮箱等 PII 作为键）。

### 4.4 Redis 与关系库的分工边界

- 验证码属于临时凭证，**不落关系库**；登录成功后签发 JWT（30 分钟，HS256），JWT 中不携带权限编码。
- 用户、角色、权限每次请求从 MySQL/SQLite 实时读取（`lazy="selectin"` 预加载），调整权限下一次请求即生效（PRD FR-AUTHZ-05）。
- Redis 故障降级：验证码依赖 Redis/fakeredis，不可用时登录流程应返回验证码错误/服务异常；不影响已登录用户的业务请求（无 Redis 强依赖）。

## 5. 概念模型设计（ER Diagram）

### 5.1 概念模型图

> 产品概念模型覆盖一期核心域与后续规划域，共 **27 个逻辑实体**；实色框为「一期核心域」，虚线框为「后续规划域（PRD O-4/O-5 草案）」；`→` 表示对外引用字段。
>
> 图片规格：**5312 × 3032 px**（SVG 视口 2560 × 1420，2× 高清导出，页面居中）；源文件：[er-conceptual.html](er-conceptual.html)。

![概念数据模型（ER Diagram）](er-conceptual.png)

### 5.2 概念模型与物理表的映射

| 概念域 | 概念实体 | 对应物理表 | 阶段 | 说明 |
|---|---|---|---|---|
| 访问控制 | `USER` | `users` | 一期 | 用户账号 |
| 访问控制 | `ROLE` | `roles` | 一期 | 角色 |
| 访问控制 | `PERMISSION` | `permissions` | 一期 | 权限编码 |
| 访问控制 | （M:N 关系） | `user_roles`、`role_permissions` | 一期 | 概念模型中以 M:N 关系表达，物理模型落地为关联表 |
| 核心资产 | `MODEL_PROVIDER` | `model_providers` | 一期 | 模型供应商 |
| 核心资产 | `LLM_MODEL` | `models` | 一期 | 大语言模型 |
| 核心资产 | `AGENT`（聚合根 / FOCAL） | `agents` | 一期 | Agent 主实体 |
| 核心资产 | `AGENT_VERSION` | `agent_versions` | 一期 | Agent 版本快照 |
| 核心资产 | `TOOL` | `tools` | 一期 | 工具 |
| 核心资产 | `PROMPT` | `prompts` | 一期 | Prompt 模板 |
| 核心资产 | `PROMPT_VERSION` | `prompt_versions` | 一期 | Prompt 版本快照 |
| 核心资产 | `KNOWLEDGE_BASE` | `knowledge_bases` | 一期 | 知识库 |
| 核心资产 | `DOCUMENT` | `documents` | 一期 | 知识库文档 |
| 核心资产 | `SEGMENT` | `segments` | 一期 | 文档分段 |
| 运营洞察（规划） | `CONVERSATION` | `conversations` | 规划 | 对话会话 |
| 运营洞察（规划） | `CONVERSATION_TURN` | `conversation_turns` | 规划 | 对话轮次 |
| 运营洞察（规划） | `TURN_TRACE` | `turn_traces` | 规划 | 轮次链路追踪 |
| 运营洞察（规划） | `TURN_TRACE_STEP` | `turn_trace_steps` | 规划 | 链路步骤 |
| 运营洞察（规划） | `CONVERSATION_ANNOTATION` | `conversation_annotations` | 规划 | 会话人工标注 |
| 运营洞察（规划） | `ANALYTICS_DAILY_STATS` | `analytics_daily_stats` + `analytics_agent_daily_stats` + `analytics_model_daily_stats` | 规划 | 概念层合并为「按日统计」实体；物理层按总览 / Agent / 模型拆 3 张聚合表 |
| 运营洞察（规划） | `ANALYTICS_EVALUATION_SUMMARY` | `analytics_evaluation_summaries` | 规划 | 评估每日汇总 |
| 系统治理（规划） | `API_KEY` | `api_keys` | 规划 | API 密钥 |
| 系统治理（规划） | `AUDIT_LOG` | `audit_logs` | 规划 | 审计日志 |
| 系统治理（规划） | `ALERT_RULE` | `alert_rules` | 规划 | 告警规则 |
| 系统治理（规划） | `SYSTEM_ALERT` | `system_alerts` | 规划 | 系统告警事件 |
| 系统治理（规划） | `SYSTEM_SETTING` | `system_settings` | 规划 | 系统配置（单行） |
| 智能助手（规划） | `ASSISTANT_SESSION` | `assistant_sessions` | 规划 | 助手会话 |
| 智能助手（规划） | `ASSISTANT_MESSAGE` | `assistant_messages` | 规划 | 助手消息 |

### 5.3 概念关系清单

**一期核心关系（实线）**

| 关系 | 基数 | 落地方式 / 删除策略 |
|---|---|---|
| USER — ROLE | M : N | `user_roles(user_id, role_id)`，两侧 `ON DELETE CASCADE` |
| ROLE — PERMISSION | M : N | `role_permissions(role_id, permission_id)`，两侧 `ON DELETE CASCADE` |
| MODEL_PROVIDER — LLM_MODEL | 1 : N | `models.provider_id`，`CASCADE` |
| LLM_MODEL — AGENT | 1 : N | `agents.model_id`（可空），`SET NULL` |
| AGENT — AGENT_VERSION | 1 : N | `agent_versions.agent_id`，`CASCADE` |
| PROMPT — PROMPT_VERSION | 1 : N | `prompt_versions.prompt_id`，`CASCADE` |
| KNOWLEDGE_BASE — DOCUMENT | 1 : N | `documents.knowledge_base_id`，`CASCADE` |
| DOCUMENT — SEGMENT | 1 : N | `segments.document_id`，`CASCADE` |
| KNOWLEDGE_BASE — SEGMENT | 1 : N | `segments.knowledge_base_id`，`CASCADE`（冗余外键，便于按知识库直接过滤） |
| AGENT — TOOL / PROMPT / KNOWLEDGE_BASE | 逻辑引用 | 通过 `agents.config` JSON 引用，无物理外键（概念图以脚注说明） |

**后续规划关系（跨域引用以 `→` 标注）**

| 关系 | 基数 | 落地方式 / 删除策略 |
|---|---|---|
| CONVERSATION — CONVERSATION_TURN | 1 : N | `conversation_turns.conversation_id`，`CASCADE` |
| CONVERSATION_TURN — TURN_TRACE | 1 : 0..1 | `turn_traces.turn_id`（唯一），`CASCADE` |
| TURN_TRACE — TURN_TRACE_STEP | 1 : N | `turn_trace_steps.trace_id`，`CASCADE` |
| CONVERSATION — CONVERSATION_ANNOTATION | 1 : 0..1 | `conversation_annotations.conversation_id`（唯一），`CASCADE` |
| USER / AGENT — CONVERSATION | 1 : N | `conversations.user_id` / `agent_id`（可空），`SET NULL` 保留日志 |
| ALERT_RULE — SYSTEM_ALERT | 1 : N | `system_alerts.rule_id`（可空），`SET NULL` 保留历史告警 |
| ASSISTANT_SESSION — ASSISTANT_MESSAGE | 1 : N | `assistant_messages.session_id`，`CASCADE` |
| USER — ASSISTANT_SESSION | 1 : N | `assistant_sessions.user_id`，`CASCADE` |
| LLM_MODEL / KNOWLEDGE_BASE — ASSISTANT_SESSION | 1 : N | `model_id` / `knowledge_base_id`（可空），`SET NULL` |
| AGENT — ANALYTICS_AGENT_DAILY_STATS | 1 : N | `agent_id` 复合主键之一，`CASCADE` |
| LLM_MODEL — ANALYTICS_MODEL_DAILY_STATS | 1 : N | `model_id` 复合主键之一，`CASCADE` |
| USER — API_KEY / AUDIT_LOG | 1 : N | `created_by` / `user_id`（可空），`SET NULL` |
| LLM_MODEL — SYSTEM_SETTING | 1 : 0..1 | `default_model_id`（可空），`SET NULL` |

### 5.4 概念模型设计说明

- 以 **AGENT** 为核心聚合根（概念图 FOCAL），模型供应商 → 模型 → Agent → Agent 版本构成核心资产主链；知识库与 Prompt 各自维护「主表 + 版本/子表」聚合。
- **权限模型**保持 PRD 4.2 的既有 5 张表不变，不新增组织架构、数据级权限表（PRD O-1/O-2 明确不做）。
- 规划域中的对话日志、统计汇总、系统扩展与智能助手仅做概念登记与草案物理模型，**不纳入一期建表**。
- 规划域统计表采用**按日预聚合**思路，概念上由会话/调用明细与标注数据派生，不与会话明细建立物理外键以保证聚合表可独立重建。

## 6. 物理模型设计（ER Diagram）

### 6.1 物理模型总览

- **一期核心库（15 张表）**：与当前 ORM 模型一一对应，是生产上线必须创建的物理表；ER 图见 `er-physical.png`（4992 × 2552 px，SVG 视口 2400 × 1180，2× 高清，居中）。
- **后续规划库（16 张表，草案）**：来自 `docs/design/plans/` 后续模块草案，列入 `script.sql` 第二部分与 `er-physical-roadmap.png`（4992 × 2664 px，SVG 视口 2400 × 1236，2× 高清，居中），随对应模块立项启用。

**图例与约定**：`TABLE` 卡片标题行右侧为中文表名；列名前 `#` 为主键、`→` 为外键；右侧标记 `PK / FK / UK / NULL`；连线端点 `1 / N` 表示父 / 子基数；实线框为一期核心表，虚线框为规划表（FOCAL 为聚合根高亮）。

> 命名说明：PRD V3 3.5.1 表格中将供应商表简写为 `providers`（ORM 类名 `ModelProvider`），实际物理表名为 `model_providers`；本设计以代码模型与现有迁移基线为准。

### 6.2 一期核心库 ER 图（15 张表）

![一期核心库物理模型（ER Diagram）](er-physical.png)

> 源文件：[er-physical.html](er-physical.html)（内联 SVG，可直接修改重导出）。

### 6.3 一期核心库表结构（15 张表）

#### 6.3.1 RBAC 访问控制

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `users` | 用户 | 9 | id | 用户表 |
| `roles` | 角色 | 6 | id | 角色表 |
| `permissions` | 权限 | 6 | id | 权限表 |
| `user_roles` | 用户角色关联 | 2 | user_id, role_id | 用户角色关联表 |
| `role_permissions` | 角色权限关联 | 2 | role_id, permission_id | 角色权限关联表 |

#### users · 用户表

平台登录账号；`is_superuser=true` 绕过全部权限校验；`roles` 通过 `user_roles` 多对多关联。

> 主键：`id` ｜ 唯一键：`username` (`ix_users_username`)；`email` (`ix_users_email`) ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `username` | `VARCHAR(50)` | 否 | — | UK | 用户名（唯一索引） |
| `email` | `VARCHAR(100)` | 否 | — | UK | 邮箱（唯一索引） |
| `hashed_password` | `VARCHAR(255)` | 否 | — | — | bcrypt 密码哈希 |
| `is_active` | `TINYINT(1)` | 否 | `1` | — | 是否启用 |
| `is_superuser` | `TINYINT(1)` | 否 | `0` | — | 是否为超级管理员 |
| `last_login` | `DATETIME` | 是 | — | — | 最后登录时间 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### roles · 角色表

权限集合；内置 `admin`（管理员）与 `operator`（运营人员），可自定义扩展。

> 主键：`id` ｜ 唯一键：`code` (`uk_roles_code`) ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `code` | `VARCHAR(100)` | 否 | — | UK | 角色编码 |
| `name` | `VARCHAR(100)` | 否 | — | — | 角色名称 |
| `description` | `VARCHAR(200)` | 是 | — | — | 角色描述 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### permissions · 权限表

权限编码采用 `模块:动作` 与 `模块:*` 通配两种形式，共 48 条（PRD V3 4.4）。

> 主键：`id` ｜ 唯一键：`code` (`uk_permissions_code`) ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `code` | `VARCHAR(100)` | 否 | — | UK | 权限编码（模块:动作 / 模块:*） |
| `name` | `VARCHAR(100)` | 否 | — | — | 权限名称 |
| `description` | `VARCHAR(200)` | 是 | — | — | 权限描述 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### user_roles · 用户角色关联表

M:N 关联表，复合主键 `(user_id, role_id)` 天然去重；两侧外键 `ON DELETE CASCADE`。

> 主键：`user_id`、`role_id` ｜ 普通索引：`role_id` (`ix_user_roles_role_id`) ｜ 外键：`user_id` → `users`(`id`) `ON DELETE CASCADE`；`role_id` → `roles`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `user_id` | `BIGINT` | 否 | — | PK FK → `users.id` (CASCADE) | 用户ID → users.id |
| `role_id` | `BIGINT` | 否 | — | PK FK → `roles.id` (CASCADE) | 角色ID → roles.id |

#### role_permissions · 角色权限关联表

M:N 关联表，复合主键 `(role_id, permission_id)`；两侧外键 `ON DELETE CASCADE`。

> 主键：`role_id`、`permission_id` ｜ 普通索引：`permission_id` (`ix_role_permissions_permission_id`) ｜ 外键：`role_id` → `roles`(`id`) `ON DELETE CASCADE`；`permission_id` → `permissions`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `role_id` | `BIGINT` | 否 | — | PK FK → `roles.id` (CASCADE) | 角色ID → roles.id |
| `permission_id` | `BIGINT` | 否 | — | PK FK → `permissions.id` (CASCADE) | 权限ID → permissions.id |

#### 6.3.2 模型域

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `model_providers` | 模型供应商 | 9 | id | 模型供应商表 |
| `models` | 模型 | 14 | id | 大语言模型表 |

#### model_providers · 模型供应商表

模型服务接入配置；`api_key` 设计为加密存储（当前演示数据为明文占位，见第 9 节）。

> 主键：`id` ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `name` | `VARCHAR(100)` | 否 | — | — | 供应商名称 |
| `type` | `VARCHAR(50)` | 否 | — | — | 供应商类型: openai/anthropic/aliyun/azure/local/custom |
| `status` | `VARCHAR(50)` | 否 | `'disconnected'` | — | 连接状态: connected/disconnected/error |
| `endpoint` | `VARCHAR(500)` | 否 | — | — | API 端点地址 |
| `api_key` | `TEXT` | 是 | — | — | API 密钥（建议应用层加密存储） |
| `description` | `VARCHAR(500)` | 是 | — | — | 供应商描述 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### models · 大语言模型表

模型标识 `model_id` 唯一；关联供应商 `ON DELETE CASCADE`；被 Agent 引用时 `SET NULL`。

> 主键：`id` ｜ 唯一键：`model_id` (`uk_models_model_id`) ｜ 普通索引：`provider_id` (`ix_models_provider_id`) ｜ 外键：`provider_id` → `model_providers`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `name` | `VARCHAR(100)` | 否 | — | — | 模型显示名称 |
| `model_id` | `VARCHAR(100)` | 否 | — | UK | 模型标识符，如 gpt-4o |
| `provider_id` | `BIGINT` | 否 | — | FK → `model_providers.id` (CASCADE) | 所属供应商ID → model_providers.id |
| `capabilities` | `VARCHAR(500)` | 是 | — | — | 能力标签，逗号分隔: function_call,vision,streaming |
| `context_length` | `INT` | 否 | `4096` | — | 上下文窗口大小 |
| `status` | `VARCHAR(50)` | 否 | `'available'` | — | 状态: available/unavailable/rate_limited |
| `input_price` | `DECIMAL(10,6)` | 否 | `0` | — | 输入价格（每 1K tokens） |
| `output_price` | `DECIMAL(10,6)` | 否 | `0` | — | 输出价格（每 1K tokens） |
| `currency` | `VARCHAR(10)` | 否 | `'USD'` | — | 货币单位 |
| `is_default` | `TINYINT(1)` | 否 | `0` | — | 是否为默认模型 |
| `description` | `TEXT` | 是 | — | — | 模型描述 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### 6.3.3 Prompt 域

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `prompts` | Prompt | 12 | id | Prompt 模板表 |
| `prompt_versions` | Prompt 版本 | 10 | id | Prompt 版本表 |

#### prompts · Prompt 模板表

`tags`、`variables` 以 JSON 数组存储；`version` 为当前版本号，`status` 为 `draft/published`。

> 主键：`id` ｜ 普通索引：`category` (`ix_prompts_category`) ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `name` | `VARCHAR(200)` | 否 | — | — | Prompt 名称 |
| `description` | `VARCHAR(500)` | 是 | — | — | 描述 |
| `category` | `VARCHAR(50)` | 否 | `'general'` | — | 分类 |
| `tags` | `JSON` | 是 | — | — | 标签列表，JSON 数组 |
| `content` | `TEXT` | 否 | — | — | Prompt 正文内容 |
| `variables` | `JSON` | 是 | — | — | 变量定义，JSON 数组 |
| `version` | `VARCHAR(50)` | 否 | `'v0.1'` | — | 当前版本号 |
| `status` | `VARCHAR(50)` | 否 | `'draft'` | — | 状态: draft/published |
| `created_by` | `VARCHAR(100)` | 是 | — | — | 创建者 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### prompt_versions · Prompt 版本表

每次发布生成内容快照；`is_current=true` 表示当前版本（唯一性由应用事务维护，见第 12 节）。

> 主键：`id` ｜ 普通索引：`prompt_id` (`ix_prompt_versions_prompt_id`) ｜ 外键：`prompt_id` → `prompts`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `prompt_id` | `BIGINT` | 否 | — | FK → `prompts.id` (CASCADE) | 所属 Prompt ID → prompts.id |
| `version` | `VARCHAR(50)` | 否 | — | — | 版本号 |
| `content` | `TEXT` | 否 | — | — | 该版本的内容快照 |
| `changelog` | `VARCHAR(500)` | 是 | — | — | 变更说明 |
| `is_current` | `TINYINT(1)` | 否 | `0` | — | 是否为当前版本 |
| `published_by` | `VARCHAR(100)` | 是 | — | — | 发布者 |
| `published_at` | `DATETIME` | 是 | — | — | 发布时间 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### 6.3.4 知识库域

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `knowledge_bases` | 知识库 | 16 | id | 知识库表 |
| `documents` | 文档 | 14 | id | 知识库文档表 |
| `segments` | 文档分段 | 10 | id | 文档分段表 |

#### knowledge_bases · 知识库表

包含分段策略（`chunk_*`）与检索策略（`retrieval_strategy`/`top_k`/`similarity_threshold`）；`document_count`、`segment_count` 为冗余计数。

> 主键：`id` ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `name` | `VARCHAR(200)` | 否 | — | — | 知识库名称 |
| `description` | `VARCHAR(500)` | 是 | — | — | 描述 |
| `status` | `VARCHAR(50)` | 否 | `'empty'` | — | 状态: ready/indexing/error/empty |
| `document_count` | `INT` | 否 | `0` | — | 文档数量 |
| `segment_count` | `INT` | 否 | `0` | — | 分段数量 |
| `embedding_model` | `VARCHAR(100)` | 否 | `'text-embedding-ada-002'` | — | 向量化模型 |
| `chunk_method` | `VARCHAR(20)` | 否 | `'fixed'` | — | 分段方式: fixed/sentence/paragraph |
| `chunk_size` | `INT` | 否 | `500` | — | 分段大小（tokens） |
| `chunk_overlap` | `INT` | 否 | `50` | — | 重叠大小（tokens） |
| `retrieval_strategy` | `VARCHAR(20)` | 否 | `'hybrid'` | — | 检索策略: vector/fulltext/hybrid |
| `top_k` | `INT` | 否 | `5` | — | 返回结果数 |
| `similarity_threshold` | `FLOAT` | 否 | `0.7` | — | 相似度阈值 |
| `created_by` | `VARCHAR(100)` | 是 | — | — | 创建者 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### documents · 知识库文档表

记录上传文件元数据、MinIO 路径与解析状态；删除知识库时级联删除。

> 主键：`id` ｜ 普通索引：`knowledge_base_id` (`ix_documents_knowledge_base_id`)；`status` (`ix_documents_status`) ｜ 外键：`knowledge_base_id` → `knowledge_bases`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `knowledge_base_id` | `BIGINT` | 否 | — | FK → `knowledge_bases.id` (CASCADE) | 所属知识库ID → knowledge_bases.id |
| `file_name` | `VARCHAR(500)` | 否 | — | — | 文件名 |
| `file_type` | `VARCHAR(50)` | 否 | — | — | 文件类型: pdf/docx/md/txt/html/csv |
| `file_size` | `VARCHAR(50)` | 是 | — | — | 文件大小 |
| `minio_path` | `VARCHAR(1000)` | 是 | — | — | MinIO 存储路径 |
| `status` | `VARCHAR(50)` | 否 | `'pending'` | — | 处理状态: pending/processing/completed/failed |
| `segment_count` | `INT` | 否 | `0` | — | 分段数量 |
| `word_count` | `INT` | 否 | `0` | — | 字数 |
| `error_message` | `TEXT` | 是 | — | — | 错误信息 |
| `uploaded_by` | `VARCHAR(100)` | 是 | — | — | 上传者 |
| `processed_at` | `DATETIME` | 是 | — | — | 处理完成时间 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### segments · 文档分段表

同时保留 `knowledge_base_id` 与 `document_id` 两个外键，便于按知识库维度直接过滤；两外键均级联删除。

> 主键：`id` ｜ 普通索引：`knowledge_base_id` (`ix_segments_knowledge_base_id`)；`document_id` (`ix_segments_document_id`) ｜ 外键：`knowledge_base_id` → `knowledge_bases`(`id`) `ON DELETE CASCADE`；`document_id` → `documents`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `knowledge_base_id` | `BIGINT` | 否 | — | FK → `knowledge_bases.id` (CASCADE) | 所属知识库ID → knowledge_bases.id |
| `document_id` | `BIGINT` | 否 | — | FK → `documents.id` (CASCADE) | 所属文档ID → documents.id |
| `position` | `INT` | 否 | — | — | 在文档中的位置序号 |
| `content` | `TEXT` | 否 | — | — | 分段内容 |
| `word_count` | `INT` | 否 | `0` | — | 字数 |
| `token_count` | `INT` | 否 | `0` | — | Token 数 |
| `hit_count` | `INT` | 否 | `0` | — | 检索命中次数 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### 6.3.5 工具域

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `tools` | 工具 | 13 | id | 工具表 |

#### tools · 工具表

`type` 区分 `builtin/http_api/custom_function`；`config`、`function_definition` 使用 JSON；工具名唯一。

> 主键：`id` ｜ 唯一键：`name` (`uk_tools_name`) ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `name` | `VARCHAR(200)` | 否 | — | UK | 工具名称 |
| `description` | `TEXT` | 是 | — | — | 工具描述 |
| `type` | `VARCHAR(50)` | 否 | — | — | 工具类型: builtin/http_api/custom_function |
| `status` | `VARCHAR(50)` | 否 | `'disabled'` | — | 状态: enabled/disabled/error |
| `config` | `JSON` | 是 | — | — | 工具配置（因类型而异） |
| `function_definition` | `JSON` | 是 | — | — | Function Calling 定义（OpenAI 格式） |
| `call_count_7d` | `INT` | 否 | `0` | — | 近 7 天调用次数 |
| `success_rate` | `DECIMAL(5,2)` | 否 | `0` | — | 成功率 % |
| `avg_latency` | `INT` | 否 | `0` | — | 平均延迟 ms |
| `created_by` | `VARCHAR(100)` | 是 | — | — | 创建者 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### 6.3.6 Agent 域

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `agents` | Agent | 13 | id | Agent 表 |
| `agent_versions` | Agent 版本 | 10 | id | Agent 版本表 |

#### agents · Agent 表

`config` 以 JSON 保存 system_prompt、temperature、knowledge_base、tools 等编排配置；`model_id` 可空、模型删除时 `SET NULL`。

> 主键：`id` ｜ 普通索引：`model_id` (`ix_agents_model_id`) ｜ 外键：`model_id` → `models`(`id`) `ON DELETE SET NULL`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `name` | `VARCHAR(200)` | 否 | — | — | Agent 名称 |
| `description` | `TEXT` | 是 | — | — | 描述 |
| `type` | `VARCHAR(50)` | 否 | — | — | 类型: conversation/tool/analysis/creative/workflow |
| `status` | `VARCHAR(50)` | 否 | `'draft'` | — | 状态: active/inactive/error/draft |
| `model_id` | `BIGINT` | 是 | — | FK → `models.id` (SET NULL) | 关联模型ID → models.id |
| `config` | `JSON` | 是 | — | — | Agent 完整配置（system_prompt/temperature/knowledge_base/tools 等） |
| `success_rate` | `DECIMAL(5,2)` | 否 | `0` | — | 成功率 % |
| `call_count_7d` | `INT` | 否 | `0` | — | 近 7 天调用次数 |
| `version` | `VARCHAR(50)` | 否 | `'v0.1'` | — | 当前版本号 |
| `created_by` | `VARCHAR(100)` | 是 | — | — | 创建者 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### agent_versions · Agent 版本表

发布时保存 `config` 快照；按 `agent_id` 级联删除。

> 主键：`id` ｜ 普通索引：`agent_id` (`ix_agent_versions_agent_id`) ｜ 外键：`agent_id` → `agents`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `agent_id` | `BIGINT` | 否 | — | FK → `agents.id` (CASCADE) | 所属 Agent ID → agents.id |
| `version` | `VARCHAR(50)` | 否 | — | — | 版本号 |
| `config` | `JSON` | 是 | — | — | 该版本的配置快照 |
| `changelog` | `VARCHAR(500)` | 是 | — | — | 变更说明 |
| `is_current` | `TINYINT(1)` | 否 | `0` | — | 是否为当前版本 |
| `published_by` | `VARCHAR(100)` | 是 | — | — | 发布者 |
| `published_at` | `DATETIME` | 是 | — | — | 发布时间 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |


### 6.4 后续规划库 ER 图（16 张表，草案）

![后续规划物理模型（ER Diagram）](er-physical-roadmap.png)

> 源文件：[er-physical-roadmap.html](er-physical-roadmap.html)。

规划表的字段类型、长度与默认值依据 `docs/design/plans/` 中各模块的物理模型草案，并做了如下统合：

1. **合并重复草案表**：`dashboard-plan.md` 的 `metric_daily_stats` 与 `analytics-plan.md` 的 `analytics_daily_stats` 字段一致，合并为 `analytics_daily_stats`；`dashboard-plan.md` 的 `alert_events` 与 `system-extensions-plan.md` 的 `system_alerts` 合并为 `system_alerts`（保留 `title`、`rule_id`、`rule_name` 等字段，兼顾两处需求）。
2. **统一主键与审计字段**：规划表统一使用 `id BIGINT` 自增主键与 `created_at` / `updated_at`（统计表按业务保留业务主键 `stat_date` 组合键）。
3. **补全删除策略**：`conversations.agent_id` / `user_id` 使用 `SET NULL` 保留历史会话；`analytics_agent_daily_stats` / `analytics_model_daily_stats` 随维度删除 `CASCADE`；`assistant_sessions.user_id` 按规划 `CASCADE`，`model_id` / `knowledge_base_id` 按规划 `SET NULL`。
4. **1:0..1 语义落地**：`turn_traces.turn_id`、`conversation_annotations.conversation_id` 增加唯一约束。
5. **跨核心表外键**：规划表对 `users`、`models`、`agents`、`knowledge_bases` 的引用均建立外键约束（物理模型中列出列标注，未逐一连线）。

### 6.5 后续规划库表结构（16 张表，草案）

#### 6.5.1 对话日志域（规划）

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `conversations` | 对话会话 | 13 | id | 对话会话表（规划） |
| `conversation_turns` | 对话轮次 | 8 | id | 对话轮次表（规划） |
| `turn_traces` | 轮次链路 | 8 | id | 轮次链路表（规划） |
| `turn_trace_steps` | 链路步骤 | 9 | id | 链路步骤表（规划） |
| `conversation_annotations` | 会话标注 | 9 | id | 会话标注表（规划） |

#### conversations · 对话会话表（规划）

记录一次完整会话的汇总指标；关联 Agent / 用户，删除时 `SET NULL` 以保留日志。

> 主键：`id` ｜ 普通索引：`agent_id` (`ix_conversations_agent_id`)；`user_id` (`ix_conversations_user_id`)；`started_at` (`ix_conversations_started_at`) ｜ 外键：`agent_id` → `agents`(`id`) `ON DELETE SET NULL`；`user_id` → `users`(`id`) `ON DELETE SET NULL`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `agent_id` | `BIGINT` | 是 | — | FK → `agents.id` (SET NULL) | Agent ID → agents.id（删除 Agent 时置空，保留日志） |
| `user_id` | `BIGINT` | 是 | — | FK → `users.id` (SET NULL) | 用户ID → users.id（删除用户时置空，保留日志） |
| `status` | `VARCHAR(20)` | 否 | `'active'` | — | 状态：active/completed/error |
| `turn_count` | `INT` | 否 | `0` | — | 轮次数 |
| `total_tokens` | `BIGINT` | 否 | `0` | — | 总 Token |
| `total_cost` | `DECIMAL(12,4)` | 否 | `0` | — | 总费用 |
| `total_duration` | `INT` | 否 | `0` | — | 总耗时（ms） |
| `satisfaction` | `VARCHAR(20)` | 是 | — | — | 满意度：positive/negative/空 |
| `started_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 开始时间 |
| `ended_at` | `DATETIME` | 是 | — | — | 结束时间 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### conversation_turns · 对话轮次表（规划）

一条会话包含多轮消息；随会话级联删除。

> 主键：`id` ｜ 普通索引：`conversation_id` (`ix_conversation_turns_conversation_id`) ｜ 外键：`conversation_id` → `conversations`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `conversation_id` | `BIGINT` | 否 | — | FK → `conversations.id` (CASCADE) | 所属会话ID → conversations.id |
| `role` | `VARCHAR(20)` | 否 | — | — | 角色：user/assistant |
| `content` | `TEXT` | 否 | — | — | 消息内容 |
| `timestamp` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 消息时间 |
| `position` | `INT` | 否 | `0` | — | 轮次序号 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### turn_traces · 轮次链路表（规划）

助手轮次的链路追踪主记录；`turn_id` 唯一，保证一轮次至多一条链路。

> 主键：`id` ｜ 唯一键：`turn_id` (`uk_turn_traces_turn_id`) ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：`turn_id` → `conversation_turns`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `turn_id` | `BIGINT` | 否 | — | UK FK → `conversation_turns.id` (CASCADE) | 所属轮次ID → conversation_turns.id |
| `input_tokens` | `INT` | 否 | `0` | — | 输入 Token |
| `output_tokens` | `INT` | 否 | `0` | — | 输出 Token |
| `total_duration` | `INT` | 否 | `0` | — | 总耗时（ms） |
| `model` | `VARCHAR(100)` | 是 | — | — | 模型标识 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### turn_trace_steps · 链路步骤表（规划）

记录 retrieval / tool_call / llm_call 等步骤耗时与明细 JSON；随链路级联删除。

> 主键：`id` ｜ 普通索引：`trace_id` (`ix_turn_trace_steps_trace_id`) ｜ 外键：`trace_id` → `turn_traces`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `trace_id` | `BIGINT` | 否 | — | FK → `turn_traces.id` (CASCADE) | 所属链路ID → turn_traces.id |
| `type` | `VARCHAR(50)` | 否 | — | — | 步骤类型：receive/retrieval/tool_call/prompt_build/llm_call/response |
| `name` | `VARCHAR(100)` | 是 | — | — | 步骤名称 |
| `duration` | `INT` | 否 | `0` | — | 耗时（ms） |
| `detail` | `JSON` | 是 | — | — | 步骤明细 |
| `position` | `INT` | 否 | `0` | — | 步骤顺序 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### conversation_annotations · 会话标注表（规划）

人工评分、标签与备注；`conversation_id` 唯一，一条会话至多一条标注。

> 主键：`id` ｜ 唯一键：`conversation_id` (`uk_conversation_annotations_conversation_id`) ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：`conversation_id` → `conversations`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `conversation_id` | `BIGINT` | 否 | — | UK FK → `conversations.id` (CASCADE) | 所属会话ID → conversations.id |
| `rating` | `INT` | 是 | — | — | 评分 |
| `tags` | `JSON` | 是 | — | — | 标签列表 |
| `notes` | `TEXT` | 是 | — | — | 备注 |
| `annotated_by` | `VARCHAR(100)` | 是 | — | — | 标注人 |
| `annotated_at` | `DATETIME` | 是 | — | — | 标注时间 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### 6.5.2 数据统计域（规划）

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `analytics_daily_stats` | 每日总览统计 | 9 | stat_date | 每日总览统计表（规划） |
| `analytics_agent_daily_stats` | Agent 每日统计 | 9 | stat_date, agent_id | Agent 每日统计表（规划） |
| `analytics_model_daily_stats` | 模型每日统计 | 8 | stat_date, model_id | 模型每日统计表（规划） |
| `analytics_evaluation_summaries` | 评估每日汇总 | 7 | stat_date | 评估每日汇总表（规划） |

#### analytics_daily_stats · 每日总览统计表（规划）

按日聚合的全平台指标（合并原 `metric_daily_stats` 与 `analytics_daily_stats` 草案）；主键为 `stat_date`。

> 主键：`stat_date` ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `stat_date` | `DATE` | 否 | — | PK | 统计日期（主键） |
| `calls` | `INT` | 否 | `0` | — | 调用次数 |
| `input_tokens` | `BIGINT` | 否 | `0` | — | 输入 Token |
| `output_tokens` | `BIGINT` | 否 | `0` | — | 输出 Token |
| `cost` | `DECIMAL(12,4)` | 否 | `0` | — | 费用 |
| `avg_latency_ms` | `INT` | 否 | `0` | — | 平均延迟（ms） |
| `success_rate` | `DECIMAL(5,2)` | 否 | `0` | — | 成功率 % |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### analytics_agent_daily_stats · Agent 每日统计表（规划）

按 `stat_date + agent_id` 聚合；随 Agent 删除级联清理。

> 主键：`stat_date`、`agent_id` ｜ 普通索引：`agent_id` (`ix_analytics_agent_daily_stats_agent_id`) ｜ 外键：`agent_id` → `agents`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `stat_date` | `DATE` | 否 | — | PK | 统计日期 |
| `agent_id` | `BIGINT` | 否 | — | PK FK → `agents.id` (CASCADE) | Agent ID → agents.id |
| `calls` | `INT` | 否 | `0` | — | 调用次数 |
| `tokens` | `BIGINT` | 否 | `0` | — | Token |
| `cost` | `DECIMAL(12,4)` | 否 | `0` | — | 费用 |
| `success_rate` | `DECIMAL(5,2)` | 否 | `0` | — | 成功率 % |
| `avg_latency_ms` | `INT` | 否 | `0` | — | 平均延迟（ms） |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### analytics_model_daily_stats · 模型每日统计表（规划）

按 `stat_date + model_id` 聚合，区分输入/输出 Token；随模型删除级联清理。

> 主键：`stat_date`、`model_id` ｜ 普通索引：`model_id` (`ix_analytics_model_daily_stats_model_id`) ｜ 外键：`model_id` → `models`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `stat_date` | `DATE` | 否 | — | PK | 统计日期 |
| `model_id` | `BIGINT` | 否 | — | PK FK → `models.id` (CASCADE) | 模型 ID → models.id |
| `calls` | `INT` | 否 | `0` | — | 调用次数 |
| `input_tokens` | `BIGINT` | 否 | `0` | — | 输入 Token |
| `output_tokens` | `BIGINT` | 否 | `0` | — | 输出 Token |
| `cost` | `DECIMAL(12,4)` | 否 | `0` | — | 费用 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### analytics_evaluation_summaries · 评估每日汇总表（规划）

按日汇总满意度、标注覆盖率、待优化数量与平均评分。

> 主键：`stat_date` ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `stat_date` | `DATE` | 否 | — | PK | 统计日期（主键） |
| `avg_satisfaction` | `DECIMAL(5,2)` | 否 | `0` | — | 平均满意度 |
| `annotation_coverage` | `DECIMAL(5,2)` | 否 | `0` | — | 标注覆盖率 % |
| `needs_optimization` | `INT` | 否 | `0` | — | 待优化数量 |
| `avg_rating` | `DECIMAL(5,2)` | 否 | `0` | — | 平均评分 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### 6.5.3 系统扩展域（规划）

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `api_keys` | API 密钥 | 12 | id | API 密钥表（规划） |
| `audit_logs` | 审计日志 | 10 | id | 审计日志表（规划） |
| `alert_rules` | 告警规则 | 11 | id | 告警规则表（规划） |
| `system_alerts` | 系统告警 | 13 | id | 系统告警表（规划） |
| `system_settings` | 系统配置 | 12 | id | 系统配置表（规划） |

#### api_keys · API 密钥表（规划）

仅保存密钥前缀与哈希，明文只在创建时返回一次；`created_by` 指向 users，删除用户时 `SET NULL`。

> 主键：`id` ｜ 唯一键：`key_prefix` (`uk_api_keys_key_prefix`)；`key_hash` (`uk_api_keys_key_hash`) ｜ 普通索引：`created_by` (`ix_api_keys_created_by`) ｜ 外键：`created_by` → `users`(`id`) `ON DELETE SET NULL`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `name` | `VARCHAR(100)` | 否 | — | — | 密钥名称 |
| `key_prefix` | `VARCHAR(32)` | 否 | — | UK | 密钥前缀/标识（明文仅创建时返回一次） |
| `key_hash` | `VARCHAR(255)` | 否 | — | UK | 密钥哈希 |
| `permissions` | `VARCHAR(50)` | 否 | `'readonly'` | — | 权限范围：all/readonly/agent_only |
| `status` | `VARCHAR(20)` | 否 | `'active'` | — | 状态：active/disabled/expired |
| `rate_limit` | `INT` | 否 | `60` | — | 速率限制（次/分钟） |
| `call_count` | `BIGINT` | 否 | `0` | — | 调用次数 |
| `last_used_at` | `DATETIME` | 是 | — | — | 最后使用时间 |
| `created_by` | `BIGINT` | 是 | — | FK → `users.id` (SET NULL) | 创建人 → users.id |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### audit_logs · 审计日志表（规划）

只追加不修改；记录操作人、动作、模块、目标与 IP；`user_id` 删除时 `SET NULL`。

> 主键：`id` ｜ 普通索引：`user_id` (`ix_audit_logs_user_id`)；`created_at` (`ix_audit_logs_created_at`) ｜ 外键：`user_id` → `users`(`id`) `ON DELETE SET NULL`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `user_id` | `BIGINT` | 是 | — | FK → `users.id` (SET NULL) | 操作人 → users.id |
| `username` | `VARCHAR(100)` | 是 | — | — | 操作人用户名 |
| `action` | `VARCHAR(50)` | 否 | — | — | 动作：create/update/delete/publish/login/logout/config/upload |
| `module` | `VARCHAR(50)` | 否 | — | — | 模块：agent/model/prompt/knowledge/tool/system/user |
| `target_id` | `VARCHAR(100)` | 是 | — | — | 目标ID |
| `target_name` | `VARCHAR(255)` | 是 | — | — | 目标名称 |
| `detail` | `TEXT` | 是 | — | — | 详情 |
| `ip_address` | `VARCHAR(64)` | 是 | — | — | IP 地址 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 操作时间 |

#### alert_rules · 告警规则表（规划）

定义监控指标、比较符、阈值与持续时长。

> 主键：`id` ｜ 普通索引：无（仅主键/唯一键） ｜ 外键：无

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `name` | `VARCHAR(100)` | 否 | — | — | 规则名称 |
| `description` | `VARCHAR(500)` | 是 | — | — | 规则描述 |
| `metric` | `VARCHAR(100)` | 否 | — | — | 指标 |
| `operator` | `VARCHAR(10)` | 否 | — | — | 比较符：gt/lt/eq/gte/lte |
| `threshold` | `DECIMAL(12,4)` | 否 | — | — | 阈值 |
| `duration` | `INT` | 否 | `0` | — | 持续时长（秒） |
| `status` | `VARCHAR(20)` | 否 | `'enabled'` | — | 状态：enabled/disabled |
| `created_by` | `VARCHAR(100)` | 是 | — | — | 创建人 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### system_alerts · 系统告警表（规划）

合并原 `alert_events` 与 `system_alerts` 草案；`rule_id` 可空，删除规则时 `SET NULL`。

> 主键：`id` ｜ 普通索引：`rule_id` (`ix_system_alerts_rule_id`)；`status` (`ix_system_alerts_status`) ｜ 外键：`rule_id` → `alert_rules`(`id`) `ON DELETE SET NULL`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `rule_id` | `BIGINT` | 是 | — | FK → `alert_rules.id` (SET NULL) | 规则ID → alert_rules.id |
| `rule_name` | `VARCHAR(100)` | 是 | — | — | 规则名称 |
| `title` | `VARCHAR(200)` | 是 | — | — | 告警标题 |
| `level` | `VARCHAR(20)` | 否 | `'warning'` | — | 级别：info/warning/error/critical |
| `message` | `TEXT` | 否 | — | — | 告警内容 |
| `triggered_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 触发时间 |
| `status` | `VARCHAR(20)` | 否 | `'active'` | — | 状态：active/acknowledged/resolved |
| `acknowledged_by` | `VARCHAR(100)` | 是 | — | — | 确认人 |
| `acknowledged_at` | `DATETIME` | 是 | — | — | 确认时间 |
| `resolved_at` | `DATETIME` | 是 | — | — | 解决时间 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### system_settings · 系统配置表（规划）

单行配置表，约定 `id = 1`；`default_model_id` 引用 models，`SET NULL`。

> 主键：`id` ｜ 普通索引：`default_model_id` (`ix_system_settings_default_model_id`) ｜ 外键：`default_model_id` → `models`(`id`) `ON DELETE SET NULL`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `system_name` | `VARCHAR(100)` | 否 | — | — | 系统名称 |
| `system_description` | `VARCHAR(500)` | 是 | — | — | 系统描述 |
| `default_language` | `VARCHAR(20)` | 否 | `'zh-CN'` | — | 默认语言 |
| `default_model_id` | `BIGINT` | 是 | — | FK → `models.id` (SET NULL) | 默认模型ID → models.id |
| `default_temperature` | `DECIMAL(3,2)` | 否 | `0.70` | — | 默认温度 |
| `default_max_tokens` | `INT` | 否 | `2048` | — | 默认最大 Tokens |
| `smtp_server` | `VARCHAR(255)` | 是 | — | — | SMTP 服务器 |
| `smtp_port` | `INT` | 是 | — | — | SMTP 端口 |
| `sender_email` | `VARCHAR(255)` | 是 | — | — | 发件邮箱 |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### 6.5.4 智能助手域（规划）

| 表名 | 中文名 | 字段数 | 主键 | 说明 |
|---|---|---|---|---|
| `assistant_sessions` | 助手会话 | 7 | id | 智能助手会话表（规划） |
| `assistant_messages` | 助手消息 | 9 | id | 智能助手消息表（规划） |

#### assistant_sessions · 智能助手会话表（规划）

归属于用户，可绑定模型与知识库；删除用户级联删除，模型 / 知识库删除时 `SET NULL`。

> 主键：`id` ｜ 普通索引：`user_id` (`ix_assistant_sessions_user_id`)；`model_id` (`ix_assistant_sessions_model_id`)；`knowledge_base_id` (`ix_assistant_sessions_knowledge_base_id`) ｜ 外键：`user_id` → `users`(`id`) `ON DELETE CASCADE`；`model_id` → `models`(`id`) `ON DELETE SET NULL`；`knowledge_base_id` → `knowledge_bases`(`id`) `ON DELETE SET NULL`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `user_id` | `BIGINT` | 否 | — | FK → `users.id` (CASCADE) | 所属用户ID → users.id |
| `title` | `VARCHAR(200)` | 是 | — | — | 会话标题 |
| `model_id` | `BIGINT` | 是 | — | FK → `models.id` (SET NULL) | 使用模型ID → models.id |
| `knowledge_base_id` | `BIGINT` | 是 | — | FK → `knowledge_bases.id` (SET NULL) | 绑定知识库ID → knowledge_bases.id |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

#### assistant_messages · 智能助手消息表（规划）

保存角色、内容与可选 Token / 耗时指标；随会话级联删除。

> 主键：`id` ｜ 普通索引：`session_id` (`ix_assistant_messages_session_id`) ｜ 外键：`session_id` → `assistant_sessions`(`id`) `ON DELETE CASCADE`

| 字段 | 类型 | 可空 | 默认 | 键 / 约束 | 说明 |
|---|---|---|---|---|---|
| `id` | `BIGINT` | 否 | AUTO_INCREMENT | PK | 主键（自增） |
| `session_id` | `BIGINT` | 否 | — | FK → `assistant_sessions.id` (CASCADE) | 所属会话ID → assistant_sessions.id |
| `role` | `VARCHAR(20)` | 否 | — | — | 角色：user/assistant/system |
| `content` | `TEXT` | 否 | — | — | 消息内容 |
| `input_tokens` | `INT` | 是 | — | — | 输入 Token |
| `output_tokens` | `INT` | 是 | — | — | 输出 Token |
| `duration_ms` | `INT` | 是 | — | — | 耗时（ms） |
| `created_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 创建时间 |
| `updated_at` | `DATETIME` | 否 | `CURRENT_TIMESTAMP` | — | 更新时间 |

## 7. 索引、约束与级联策略

### 7.1 全库表清单与规模

| # | 表名 | 中文名 | 域 | 阶段 | 字段数 | 主键 | 外键数 |
|---|---|---|---|---|---|---|---|
| 1 | `users` | 用户 | RBAC 访问控制 | 一期核心库 | 9 | id | 0 |
| 2 | `roles` | 角色 | RBAC 访问控制 | 一期核心库 | 6 | id | 0 |
| 3 | `permissions` | 权限 | RBAC 访问控制 | 一期核心库 | 6 | id | 0 |
| 4 | `user_roles` | 用户角色关联 | RBAC 访问控制 | 一期核心库 | 2 | user_id, role_id | 2 |
| 5 | `role_permissions` | 角色权限关联 | RBAC 访问控制 | 一期核心库 | 2 | role_id, permission_id | 2 |
| 6 | `model_providers` | 模型供应商 | 模型域 | 一期核心库 | 9 | id | 0 |
| 7 | `models` | 模型 | 模型域 | 一期核心库 | 14 | id | 1 |
| 8 | `prompts` | Prompt | Prompt 域 | 一期核心库 | 12 | id | 0 |
| 9 | `prompt_versions` | Prompt 版本 | Prompt 域 | 一期核心库 | 10 | id | 1 |
| 10 | `knowledge_bases` | 知识库 | 知识库域 | 一期核心库 | 16 | id | 0 |
| 11 | `documents` | 文档 | 知识库域 | 一期核心库 | 14 | id | 1 |
| 12 | `segments` | 文档分段 | 知识库域 | 一期核心库 | 10 | id | 2 |
| 13 | `tools` | 工具 | 工具域 | 一期核心库 | 13 | id | 0 |
| 14 | `agents` | Agent | Agent 域 | 一期核心库 | 13 | id | 1 |
| 15 | `agent_versions` | Agent 版本 | Agent 域 | 一期核心库 | 10 | id | 1 |
| 16 | `conversations` | 对话会话 | 对话日志域 | 后续规划 | 13 | id | 2 |
| 17 | `conversation_turns` | 对话轮次 | 对话日志域 | 后续规划 | 8 | id | 1 |
| 18 | `turn_traces` | 轮次链路 | 对话日志域 | 后续规划 | 8 | id | 1 |
| 19 | `turn_trace_steps` | 链路步骤 | 对话日志域 | 后续规划 | 9 | id | 1 |
| 20 | `conversation_annotations` | 会话标注 | 对话日志域 | 后续规划 | 9 | id | 1 |
| 21 | `analytics_daily_stats` | 每日总览统计 | 数据统计域 | 后续规划 | 9 | stat_date | 0 |
| 22 | `analytics_agent_daily_stats` | Agent 每日统计 | 数据统计域 | 后续规划 | 9 | stat_date, agent_id | 1 |
| 23 | `analytics_model_daily_stats` | 模型每日统计 | 数据统计域 | 后续规划 | 8 | stat_date, model_id | 1 |
| 24 | `analytics_evaluation_summaries` | 评估每日汇总 | 数据统计域 | 后续规划 | 7 | stat_date | 0 |
| 25 | `api_keys` | API 密钥 | 系统扩展域 | 后续规划 | 12 | id | 1 |
| 26 | `audit_logs` | 审计日志 | 系统扩展域 | 后续规划 | 10 | id | 1 |
| 27 | `alert_rules` | 告警规则 | 系统扩展域 | 后续规划 | 11 | id | 0 |
| 28 | `system_alerts` | 系统告警 | 系统扩展域 | 后续规划 | 13 | id | 1 |
| 29 | `system_settings` | 系统配置 | 系统扩展域 | 后续规划 | 12 | id | 1 |
| 30 | `assistant_sessions` | 助手会话 | 智能助手域 | 后续规划 | 7 | id | 3 |
| 31 | `assistant_messages` | 助手消息 | 智能助手域 | 后续规划 | 9 | id | 1 |

> 统计：**31 张表**（一期核心 15 + 后续规划 16），一期核心库合计 **146** 个字段、规划库 **154** 个字段（详见附录 A）。规划表不纳入一期建表，仅作为脚本第二部分与 ER 草案。

### 7.2 外键与删除策略矩阵

全库共 **27 个外键约束**（一期 11 + 规划 16），按列建立 `fk_<表>_<列>` 命名约束并确保外键列均有索引：

| 子表 | 外键列 | 父表 | ON DELETE | 设计考量 |
|---|---|---|---|---|
| `user_roles` | `user_id` | `users` | `CASCADE` | M:N 关联记录随用户删除清理 |
| `user_roles` | `role_id` | `roles` | `CASCADE` | M:N 关联记录随角色删除清理 |
| `role_permissions` | `role_id` | `roles` | `CASCADE` | M:N 关联记录随角色删除清理 |
| `role_permissions` | `permission_id` | `permissions` | `CASCADE` | M:N 关联记录随权限删除清理 |
| `models` | `provider_id` | `model_providers` | `CASCADE` | 供应商删除时其模型一并清理 |
| `prompt_versions` | `prompt_id` | `prompts` | `CASCADE` | 版本快照属于 Prompt 聚合，随 Prompt 删除 |
| `documents` | `knowledge_base_id` | `knowledge_bases` | `CASCADE` | 文档属于知识库聚合，随知识库删除 |
| `segments` | `knowledge_base_id` | `knowledge_bases` | `CASCADE` | 分段属于知识库聚合，随知识库删除 |
| `segments` | `document_id` | `documents` | `CASCADE` | 分段属于文档聚合，随文档删除 |
| `agents` | `model_id` | `models` | `SET NULL` | 模型删除时保留 Agent，仅清空 model_id（可重新绑定） |
| `agent_versions` | `agent_id` | `agents` | `CASCADE` | 版本快照属于 Agent 聚合，随 Agent 删除 |
| `conversations` | `agent_id` | `agents` | `SET NULL` | 删除 Agent 时保留历史会话，仅将 agent_id 置空 |
| `conversations` | `user_id` | `users` | `SET NULL` | 删除用户时保留历史会话，仅将 user_id 置空 |
| `conversation_turns` | `conversation_id` | `conversations` | `CASCADE` | 对话轮次随会话删除 |
| `turn_traces` | `turn_id` | `conversation_turns` | `CASCADE` | 链路追踪随轮次删除 |
| `turn_trace_steps` | `trace_id` | `turn_traces` | `CASCADE` | 链路步骤随链路删除 |
| `conversation_annotations` | `conversation_id` | `conversations` | `CASCADE` | 会话标注随会话删除 |
| `analytics_agent_daily_stats` | `agent_id` | `agents` | `CASCADE` | Agent 维度统计随 Agent 删除（复合主键要求维度非空） |
| `analytics_model_daily_stats` | `model_id` | `models` | `CASCADE` | 模型维度统计随模型删除（复合主键要求维度非空） |
| `api_keys` | `created_by` | `users` | `SET NULL` | 创建人删除后保留密钥记录，created_by 置空 |
| `audit_logs` | `user_id` | `users` | `SET NULL` | 操作人删除后审计日志仍保留，user_id 置空 |
| `system_alerts` | `rule_id` | `alert_rules` | `SET NULL` | 删除告警规则后历史告警仍保留，rule_id 置空 |
| `system_settings` | `default_model_id` | `models` | `SET NULL` | 默认模型删除后配置项置空，由业务兜底默认值 |
| `assistant_sessions` | `user_id` | `users` | `CASCADE` | 助手会话归属用户，随用户删除 |
| `assistant_sessions` | `model_id` | `models` | `SET NULL` | 模型删除后保留会话，model_id 置空 |
| `assistant_sessions` | `knowledge_base_id` | `knowledge_bases` | `SET NULL` | 知识库删除后保留会话，knowledge_base_id 置空 |
| `assistant_messages` | `session_id` | `assistant_sessions` | `CASCADE` | 助手消息随会话删除 |

### 7.3 唯一约束与关键索引

| 表 | 唯一约束 / 索引名 | 列 | 设计目的 |
|---|---|---|---|
| `users` | `ix_users_username`（UK） | `username` | 登录账号唯一 |
| `users` | `ix_users_email`（UK） | `email` | 邮箱唯一（沿用现有索引名） |
| `roles` | `uk_roles_code` | `code` | 角色编码唯一 |
| `permissions` | `uk_permissions_code` | `code` | 权限编码唯一，支撑权限匹配 |
| `models` | `uk_models_model_id`；`ix_models_provider_id` | `model_id`；`provider_id` | 模型标识唯一；按供应商筛选/连接 |
| `tools` | `uk_tools_name` | `name` | 工具名称唯一 |
| `prompts` | `ix_prompts_category` | `category` | 分类筛选 |
| `prompt_versions` | `ix_prompt_versions_prompt_id` | `prompt_id` | 版本列表按 Prompt 查询（`ORDER BY id DESC`） |
| `knowledge_bases` | —（主键） | — | 管理列表分页 |
| `documents` | `ix_documents_knowledge_base_id`、`ix_documents_status` | `knowledge_base_id`、`status` | 文档列表与状态筛选/重试处理 |
| `segments` | `ix_segments_knowledge_base_id`、`ix_segments_document_id` | `knowledge_base_id`、`document_id` | 分段列表、按库检索 |
| `agents` | `ix_agents_model_id` | `model_id` | 按模型关联查询 |
| `agent_versions` | `ix_agent_versions_agent_id` | `agent_id` | 版本历史查询 |
| `user_roles` / `role_permissions` | `ix_user_roles_role_id`、`ix_role_permissions_permission_id` | 反向关联列 | 复合主键覆盖正向查询，补充反向查询索引 |
| 规划表 | `uk_turn_traces_turn_id`、`uk_conversation_annotations_conversation_id`、`uk_api_keys_key_prefix`、`uk_api_keys_key_hash`、`ix_conversations_started_at`、`ix_audit_logs_created_at` 等 | 见脚本 | 1:0..1 语义、密钥检索、日志按时间查询 |

**MySQL 索引实践补充**：

- 所有外键列均已显式建索引（`KEY`），避免 InnoDB 自动生成不可控名称的索引；
- `LIKE '%keyword%'` 模糊搜索无法利用 B-Tree 索引（`BaseRepository.get_page` 现状）；数据量增大后可将 `name`/`title` 等列改为 MySQL FULLTEXT 或接入 ES（当前不引入新组件）；
- 周期增长的日志/统计表（`audit_logs`、`conversations`、`analytics_*`）按 `created_at` / `started_at` / `stat_date` 建索引，便于归档与范围查询；
- 分页采用 `LIMIT/OFFSET`（`PageParams` 现有实现），规划中的对话日志 / 审计日志若超过百万级建议改为基于 `(created_at, id)` 的游标分页。

### 7.4 约束与数据完整性规则

1. **数据库级约束**：主键、唯一键、外键、`NOT NULL`、默认值由 DDL 保证；MySQL 采用 InnoDB 外键强校验，SQLite 脚本启用 `PRAGMA foreign_keys = ON`。
2. **状态枚举**：`status`、`type`、`role` 等使用 `VARCHAR` + 注释约定取值（与现有 ORM 一致，便于后续扩展枚举值）；取值合法性由 Service 层校验。如需更强约束，可在 MySQL 8.0 上追加 `CHECK` 约束或字典表（当前未加入以保持与 ORM/迁移兼容）。
3. **当前版本唯一性**：`prompt_versions.is_current`、`agent_versions.is_current` 的「同一父记录仅一条当前版本」由应用事务维护（发布时先置旧版本 `false` 再插入新版本）；MySQL 无原生部分唯一索引，可作为后续优化项采用生成列（仅 `is_current=1` 时取 `prompt_id`，建唯一索引）或触发器。
4. **冗余计数一致性**：`knowledge_bases.document_count/segment_count`、`agents.call_count_7d`、`tools.call_count_7d` 为冗余统计字段，由业务事务/定时任务维护；建议在文档上传/删除/分段变更事务内同步更新，并定期校对。
5. **权限种子幂等**：`init_data.sql` 为一次性初始化脚本；运行期/升级期的幂等补齐由 `rbac-plan.md` Task 1 规划的权限种子升级实现（升级 `init_data.py`，并新增 `seed_permissions.py`；两者目前尚未落地，需按计划实施）——重复执行不产生重复权限记录与关联，`admin` 始终拥有全部 48 条，`operator` 补齐 31 条默认权限且保留手动追加的额外权限。
6. **审计日志只追加**：`audit_logs` 仅 `INSERT`，不提供更新与物理删除接口（规划）。
7. **API 密钥**：`api_keys` 仅存储 `key_prefix` 与 `key_hash`，明文只在创建响应中返回一次（规划）；`model_providers.api_key` 建议在应用层加密存储（见第 9 节）。

## 8. 初始化数据与执行指南

### 8.1 初始化数据概览（`init_data.sql`）

| 表 | 初始化记录数 | 说明 |
|---|---|---|
| `roles` | 2 | `admin`（管理员）、`operator`（运营人员） |
| `permissions` | **48** | 42 条动作级 + 6 条模块通配（PRD V3 4.4 完整清单） |
| `role_permissions` | **79** | `admin` 48 条 + `operator` 31 条（业务模块全部动作 + 系统管理只读） |
| `users` | 1 | `admin / 123456`（bcrypt，`is_superuser = 1`，`is_active = 1`） |
| `user_roles` | 1 | `admin` → 管理员角色 |
| `model_providers` | 5 | OpenAI、Anthropic、阿里云通义千问、智谱AI、DeepSeek（演示配置） |
| `models` | 10 | GPT-4o、GPT-4o Mini、Claude 3.5 Sonnet/Haiku、Qwen-Max/Plus、GLM-4/GLM-4-Flash、DeepSeek Chat/Coder |
| `prompts` / `prompt_versions` | 4 / 4 | 智能客服助手、代码审查专家、文案润色助手、多语言翻译（初始版本 v1.0） |
| `knowledge_bases` / `documents` / `segments` | 3 / 4 / 8 | 产品帮助中心、公司规章制度、技术知识库 |
| `tools` | 4 | 天气查询、网络搜索、计算器、代码执行器 |
| `agents` / `agent_versions` | 4 / 4 | 智能客服助手、代码审查助手、营销文案生成器、数据分析助手 |

> 演示数据来自现有 `init_data.py` 基线（供应商、模型、Prompt、知识库、文档、分段、工具、Agent 及版本），并使用 `init_data.sql` 中的固定 ID（1..n）便于可重复的演示环境；`admin` 密码以 bcrypt 哈希写入（对应明文 `123456`，已校验可登录）；`published_at` / `processed_at` 使用 `CURRENT_TIMESTAMP`，与 `created_at` 默认值保持同一时间基准；`draft` 状态的 Prompt 也保留 v1.0 初始版本，与现有 `init_data.py` 行为一致。

### 8.2 权限数据（PRD V3 4.4 / 4.5）

| 模块 | 动作级权限（42 条） | 通配权限（6 条） |
|---|---|---|
| 用户 `user` | `user:list`、`user:create`、`user:update`、`user:delete`、`user:assign` | — |
| 角色 `role` | `role:list`、`role:create`、`role:update`、`role:delete`、`role:assign` | — |
| 权限 `permission` | `permission:list`、`permission:create`、`permission:update`、`permission:delete` | — |
| 供应商 `provider` | `provider:list`、`provider:create`、`provider:update`、`provider:delete`、`provider:test` | `provider:*` |
| 模型 `model` | `model:list`、`model:create`、`model:update`、`model:delete` | `model:*` |
| Prompt `prompt` | `prompt:list`、`prompt:create`、`prompt:update`、`prompt:delete`、`prompt:publish` | `prompt:*` |
| 知识库 `knowledge` | `knowledge:list`、`knowledge:create`、`knowledge:update`、`knowledge:delete` | `knowledge:*` |
| 工具 `tool` | `tool:list`、`tool:create`、`tool:update`、`tool:delete`、`tool:test` | `tool:*` |
| Agent `agent` | `agent:list`、`agent:create`、`agent:update`、`agent:delete`、`agent:publish` | `agent:*` |
| 合计 | **42 条** | **6 条** |

- `admin` 角色：绑定全部 48 条权限；初始化账号 `admin / 123456` 同时 `is_superuser = 1`。
- `operator` 角色：绑定 31 条（6 个业务模块的 28 条动作级权限 + 系统管理只读 `user:list`、`role:list`、`permission:list`）；不含任何系统管理写/分配权限。
- `role_permissions` 初始化共 48 + 31 = **79 条**关联记录。

### 8.3 执行步骤

**A. MySQL 8.0+（生产 / 可选 Docker MySQL）**

```bash
# 1) 建库建表（脚本内含 CREATE DATABASE chenguang / USE chenguang）
mysql -uroot -p --default-character-set=utf8mb4 < docs/design/db/script.sql
# 2) 写入初始化数据
mysql -uroot -p --default-character-set=utf8mb4 chenguang < docs/design/db/init_data.sql
# 3) 校验
mysql -uroot -p -e "USE chenguang; SHOW TABLES; SELECT COUNT(*) AS permissions FROM permissions;"
```

> `script.sql` 分为两部分：第一部分是一期核心库 15 张表；第二部分为后续规划 16 张表草案。**一期上线建议仅执行第一部分**（规划表随对应模块立项评审后启用）；若希望一次性建齐全部 31 张表，执行完整脚本亦可，但需知悉规划表当前不被一期应用读写。

**B. SQLite 3（本地开发，免 Docker）**

```bash
# 全新库
sqlite3 chenguang.db < docs/design/db/script_sqlite.sql
sqlite3 chenguang.db < docs/design/db/init_data.sql
# 校验
sqlite3 chenguang.db ".tables"
sqlite3 chenguang.db "PRAGMA foreign_key_check;"
```

> 已有 `chenguang.db`（应用 `init_data.py` 创建的演示库）无需重复执行初始化脚本；`init_data.sql` 针对空库设计，重复执行会因主键/唯一键冲突报错。应用启动仍应优先使用 `init_data.py` 的幂等种子逻辑；如需以 `init_data.sql` 为初始化标准，请注意与应用层种子数据保持一致。

**C. Docker 可选基础设施（MySQL 8.4 / Redis / MinIO）**

```bash
docker compose -f docker/docker-compose.yaml up -d
```

> `docker-compose.yaml` 挂载 `./docker/mysql/init` 为 MySQL 首次启动初始化目录；可将 `script.sql`、`init_data.sql` 拷贝/挂载至该目录（Docker 官方镜像会按文件名顺序执行 `.sql` 文件）。

### 8.4 初始化脚本幂等性说明

- `init_data.sql` 为**一次性初始化 SQL**（显式主键 + 唯一键约束）；在空库首次执行成功；若要重复运行，需先按外键逆序清空或重建库。
- 应用运行期升级必须使用幂等逻辑（`init_data.py` / `seed_permissions.py`）：`INSERT ... ON DUPLICATE / 存在性检查`，不重复插入权限记录与角色权限关联；该口径与 PRD V3 AC-BE-10 一致。
- 若管理员手动调整过 `operator` 或自定义角色权限，`init_data.sql` 仅用于空库初始化，不会覆盖已有数据库；生产环境应在迁移/升级脚本中执行幂等补齐。

## 9. 安全、性能与运维建议

### 9.1 安全设计

| 项 | 现状 / 设计 | 建议 |
|---|---|---|
| 用户密码 | `users.hashed_password` 使用 bcrypt（cost 12）存储；初始化账号 `admin / 123456` | 生产环境首次登录后强制修改默认口令；登录接口已通过验证码防暴力破解 |
| 模型供应商密钥 | `model_providers.api_key` 字段注释为「加密存储」，当前演示数据为明文占位 | 应用层使用 KMS/对称加密（如 Fernet/AES-GCM）加密后写入；列表/详情响应不返回 `api_key`（现有 `ProviderRead` 已排除） |
| API 密钥（规划） | `api_keys` 仅保存 `key_prefix` 与 `key_hash`，明文只在创建时返回一次 | 使用强哈希（SHA-256 + 随机前缀/盐）与可撤销状态；启用 `rate_limit` |
| 数据库账号 | 开发环境使用 root/123456（docker-compose 演示配置） | 生产创建专用账号：应用账号仅授予 `SELECT/INSERT/UPDATE/DELETE` 与必要序列权限，迁移账号单独管理 DDL；禁止应用使用 root |
| 网络与传输 | 本地 SQLite / Docker 内部网络 | MySQL、Redis、MinIO 不暴露公网；启用 TLS/SSH 隧道；MySQL 强制强密码 |
| Redis | 开发 fakeredis 无认证；docker compose 演示 `requirepass 123456` | 生产启用 ACL/requirepass、禁止公网访问、仅内网绑定；键值不含敏感业务数据 |
| 审计与日志 | 规划 `audit_logs`；后端 Loguru 请求日志与 403 warning 日志 | 审计日志只追加、限制访问权限；敏感字段脱敏（如 `api_key`、密码、Token） |
| SQL 注入 | SQLAlchemy 参数化查询 | 禁止字符串拼接 SQL（除既有安全校验外）；`LIKE` 搜索参数走绑定变量 |

### 9.2 性能与容量规划

- **连接池**：`src/infra/database.py` 设置 `pool_size=10`、`max_overflow=20`、`pool_timeout=30`、`pool_recycle=300`、`pool_pre_ping=True`；MySQL 生产需按并发与实例规格评估连接数上限，避免超过 `max_connections`。
- **索引**：核心查询路径已覆盖外键列、唯一列与时间排序列；避免为低基数列（如 `status`、`type`）单独建过多索引，规划表中的 `ix_documents_status` 可根据写入量评估保留或合并到复合索引。
- **分页查询**：当前 `BaseRepository.get_page` 使用 `OFFSET/LIMIT`；对高频列表建议限制 `page_size`（现有最大 100）并结合稳定排序字段（`id DESC`）。
- **写放大**：`documents` 上传/分段处理、`agents`/`prompts` 发布版本涉及事务内多表写入；建议在 Service 层单事务提交，避免部分成功；版本快照表按 `prompt_id`/`agent_id` 建索引以支撑历史查询。
- **统计数据量**：`analytics_*` 采用按日预聚合（每日最多 1 行/维度），避免实时扫描明细；`conversations`、`conversation_turns` 会持续增长，建议按 `started_at`/`conversation_id` 分区归档或定期清理策略（后续规划评审确定保留期）。
- **缓存**：权限校验遵循 PRD NFR-02/03 **不缓存**；Redis 仅用于验证码。若后续引入热点缓存，必须明确失效策略，避免权限回收延迟。

### 9.3 备份、迁移与运维

- MySQL 生产：开启 binlog，定期全量备份 + 增量 binlog；DDL 变更统一走 Alembic 迁移并评审；禁止手工修改生产表结构。
- SQLite 开发：`bootstrap_db.py` 已具备损坏备份重建能力（`chenguang.db.bak_*`）；新增表结构需同步更新 Alembic 迁移与 `script*.sql`。
- 字符集：全库统一 `utf8mb4 / utf8mb4_unicode_ci`，连接参数设置 `charset=utf8mb4`，避免中文乱码。
- 时区：建议统一 UTC 存储 + 应用层按用户时区展示，或在应用与数据库统一 `Asia/Shanghai`；当前模型使用无时区 `datetime.now()`，迁移到 MySQL 前应确认 `time_zone` 参数与连接串时区配置一致。
- 监控：关注 MySQL 慢查询日志、连接数、InnoDB 行锁等待；Redis 内存与过期键数量；磁盘与备份成功率。

## 10. 验证记录

### 10.1 SQLite 端到端实测

在临时 SQLite 数据库中依次执行 `script_sqlite.sql`、`init_data.sql` 进行验证：

| 验证项 | 结果 |
|---|---|
| 建表数量 | **31 张表**（核心 15 + 规划 16），全部创建成功 |
| 索引数量 | 38 个（含 10 个唯一索引 + 28 个普通索引，不含 SQLite 自动索引） |
| 触发器数量 | 28 个（`updated_at` 自动更新触发器，覆盖全部含 `updated_at` 的表） |
| 外键完整性检查 | `PRAGMA foreign_key_check;` 返回空（无违反） |
| 初始化数据行数 | users 1、roles 2、permissions 48、role_permissions 79、user_roles 1、model_providers 5、models 10、prompts 4、prompt_versions 4、knowledge_bases 3、documents 4、segments 8、tools 4、agents 4、agent_versions 4 |
| 默认授权核对 | `admin` 角色 48 条权限；`operator` 角色 31 条权限 |
| 级联删除验证 | 删除 `prompts.id=1` 后 `prompt_versions` 由 4 条变为 3 条（`CASCADE` 生效） |
| 置空策略验证 | 删除 `models.id=1` 后关联 `agents.model_id` 变为 `NULL`（`SET NULL` 生效） |
| `updated_at` 触发器验证 | 更新 `users` 行后触发器正常执行 |
| 时间一致性 | `published_at` / `processed_at` 均使用 `CURRENT_TIMESTAMP`，与 `created_at` 默认值同一时间基准，无时间倒挂 |
| 幂等 / 重复执行说明 | `init_data.sql` 为空库一次性脚本；二次执行将因主键/唯一键冲突失败，符合预期（幂等升级由应用脚本负责） |

### 10.2 MySQL 脚本静态校验

本机无运行中的 MySQL 服务，`script.sql` 未连接真机执行；已完成静态校验：

| 校验项 | 结果 |
|---|---|
| `CREATE TABLE` 数量 / 唯一性 | 31 / 31，无重名 |
| 外键约束数量 | 27 个，引用父表全部存在 |
| `ON DELETE SET NULL` 外键列可空性 | 全部通过（无 NOT NULL 列被置空） |
| 外键索引覆盖 | 全部 27 个外键列均建索引 |
| 索引/约束命名重复 | 无重复 |
| 初始化脚本转义 | 无未转义反斜杠；引号已转义 |

> **上线前建议**：在测试环境启动 MySQL 8.0+（或 `docker compose -f docker/docker-compose.yaml up -d mysql`）执行 `script.sql` + `init_data.sql` 做一次真机验证，并运行 `mysqlcheck` / `SHOW ENGINE INNODB STATUS` 确认无误。

### 10.3 ER 图检查

| 文件 | 尺寸 | 居中 | 检查结果 |
|---|---|---|---|
| `er-conceptual.png` | 5312 × 3032 px | 是（HTML body flex 居中，四周 48px 留白） | 27 个实体、4 个域面板、关系端点与图例完整 |
| `er-physical.png` | 4992 × 2552 px | 是 | 一期 15 张表、11 条外键关系、全部字段与类型完整 |
| `er-physical-roadmap.png` | 4992 × 2664 px | 是 | 规划 16 张表、6 条表间关系、跨核心引用卡与说明完整 |

## 11. 与现有 ORM / 迁移基线的差异及落地建议

### 11.1 差异对照

| 项目 | 现有 ORM / Alembic 基线 | 本设计脚本 | 说明 |
|---|---|---|---|
| 表与字段 | 15 张核心表（`chenguang.db`） | 15 张核心表 + 16 张规划表 | 核心表字段名、类型、长度、可空性与模型一致；规划表来自 plans 草案 |
| 主键类型 | `BigInteger().with_variant(Integer, "sqlite")` | MySQL `BIGINT` / SQLite `INTEGER` | 一致，SQLite 保证自增 |
| 数据库级默认值 | ORM `default` 多为 Python 端默认；DDL 中多数列无 `DEFAULT` | DDL 补齐与模型语义一致的 `DEFAULT` | 便于直接 SQL 写入 / 数据修复；应用层 ORM 仍可覆盖 |
| 索引 | 仅 `users.username`、`users.email` 及唯一约束自带索引；多数外键列无显式索引 | 所有外键列补 `ix_*` 索引；补充复合/反向索引 | 提升 JOIN、级联与列表查询性能；命名统一 |
| 时间维护 | MySQL：无 `ON UPDATE`；SQLite：无触发器 | MySQL `updated_at ON UPDATE CURRENT_TIMESTAMP`；SQLite 触发器 | 与模型「更新时间自动维护」语义对齐；应用 ORM `onupdate` 仍可工作 |
| 约束命名 | 数据库自动命名 | 显式命名 `fk_*` / `uk_*` / `ix_*` | 便于迁移、排障与文档对照 |
| 历史迁移遗留 | `d858feccac09` 中存在 `documents.file_path`、`segments.keywords` 的加列/删列历史 | 最终模型中不包含这两个已删除字段 | 本脚本反映最终结构，不重复历史中间态 |
| 权限种子 | 当前 `init_data.py` 为 12 条权限（V1 基线） | `init_data.sql` 按 PRD V3 4.4 提供 48 条 + operator 31 条 | 需按 `rbac-plan.md` 将应用种子升级为 48 条（另立开发任务，不属于本次数据库脚本变更） |
| SQLite 外键开关 | `src/infra/database.py` 连接未执行 `PRAGMA foreign_keys=ON` | `script_sqlite.sql` 已包含 `PRAGMA foreign_keys=ON` | 脚本连接/CLI 生效；应用连接需补充事件监听器才能与 MySQL 语义一致 |

### 11.2 SQLite 应用连接开启外键的建议方式

如希望本地 SQLite 的 `ON DELETE CASCADE / SET NULL` 与 MySQL 一致，可在 `src/infra/database.py` 创建异步引擎后为连接事件注册：

```python
from sqlalchemy import event

@event.listens_for(engine.sync_engine, "connect")
def _set_sqlite_pragma(dbapi_connection, connection_record):
    cursor = dbapi_connection.cursor()
    cursor.execute("PRAGMA foreign_keys=ON")
    cursor.close()
```

> 该改动属于应用代码改造，本报告仅给出建议；现有 plans 已明确本地 SQLite 外键未启用为既有现状（PRD O-8）。

### 11.3 MySQL 上线切换检查清单

1. `src/core/config.py`：将 `DATABASE_URL` 从硬编码 SQLite 改为按 `DB_HOST/DB_PORT/DB_USER/DB_PASSWORD/DB_NAME` 拼装（如 `mysql+asyncmy://...`），并补齐 `charset=utf8mb4` 参数。
2. 在 MySQL 中执行 `script.sql`（至少第一部分）与 `init_data.sql`（或等价的幂等种子脚本）。
3. 核对 `permissions` 48 条、`role_permissions` 79 条、管理员账号与演示数据。
4. 运行 Alembic：如以 ORM 为源，执行 `alembic upgrade head` 并核对与 `script.sql` 差异（索引/默认值/约束命名以 DBA 评审为准统一）。
5. 同步更新 `init_data.py` 权限种子（48 条 + operator 31 条），保持应用初始化与 SQL 初始化口径一致。
6. 将模型/供应商密钥改为加密存储（或接入密钥管理服务）；更换默认管理员密码与数据库账号密码。
7. 配置备份策略、慢查询日志、连接池参数与监控告警。

## 12. 风险、设计决策与后续建议

### 12.1 关键设计决策与待确认项

| 编号 | 决策 / 待确认事项 | 当前决定 | 影响与后续动作 |
|---|---|---|---|
| D-01 | 规划表是否写入 `script.sql` | 保留在脚本第二部分并明确标注「规划草案」，一期应用不依赖 | 如一期只执行核心 15 张表，可在评审后拆分脚本；不影响一期上线 |
| D-02 | 规划表合并去重 | 合并 `metric_daily_stats → analytics_daily_stats`、`alert_events → system_alerts` | 避免重复表与口径分裂；需后续模块实现时严格使用合并后的表名 |
| D-03 | `conversations.agent_id/user_id` 删除策略 | `SET NULL`（规划草案原关系未明确） | 保留历史会话数据；若业务要求删除用户即清除会话，可改为 `CASCADE` |
| D-04 | 规划统计表维度删除策略 | `analytics_agent/model_daily_stats` 对维度 `CASCADE` | 与复合主键含非空维度 ID 兼容；若需保留历史统计需改为无外键或不删维度（后续评审） |
| D-05 | 状态/类型枚举约束 | 使用 `VARCHAR` + 应用层校验，暂不建 `CHECK`/字典表 | 与现有 ORM 兼容；后续可在 MySQL 8.0 评估加 `CHECK` |
| D-06 | 版本 `is_current` 唯一性 | 应用事务维护，暂不建数据库部分唯一索引 | 后续可用生成列唯一索引强化（仅 `is_current=1` 时生效） |
| D-07 | 时区策略 | 沿用现有无时区 `DATETIME` + 应用层同一时区写入 | 建议在上线前统一为 UTC 或 `Asia/Shanghai` 并在连接串显式配置 |
| D-08 | `permissions` 种子数量 | 以 PRD V3 48 条为准写入 `init_data.sql` | 应用 `init_data.py` 仍为 V1 的 12 条，需按 `rbac-plan.md` Task 1 升级 |
| D-09 | SQLite 外键开关 | 脚本启用 `PRAGMA`；应用连接暂未启用（基线现状） | 建议按 11.2 补充事件监听器，使本地与生产行为一致 |
| D-10 | 模型/供应商密钥安全 | 字段保留 `TEXT`，注释要求加密；演示值明文占位 | 上线前实现应用层加密（KMS/Fernet）并清理演示数据 |

### 12.2 后续演进而非本期范围

- 组织架构、用户组、数据级权限表（PRD O-1/O-2 明确不做）。
- 对话日志、数据统计、系统扩展、智能助手后端接口与持久化（PRD O-4/O-5），待各自模块立项评审后按本报告规划表落地并更新迁移。
- 读写分离、分库分表、冷热数据归档、Redis 权限缓存等架构级优化（PRD O-7 明确本期不引入）。
- 数据脱敏、审计留存周期、GDPR/合规删除流程等合规能力需业务方确认后另行设计。

---

## 附录 A：全表字段总数与对象统计


| 指标 | 数值 |
|---|---|
| 总表数 | 31（一期核心 15 + 后续规划 16） |
| 总字段数 | 300（一期核心 146 + 规划 154） |
| 主键数 | 31（每表一个主键定义，其中 4 张为复合主键：`user_roles`、`role_permissions`、`analytics_agent_daily_stats`、`analytics_model_daily_stats`） |
| 唯一约束 / 唯一索引 | 10 |
| 普通索引 | 28 |
| 外键约束 | 27（一期 11 + 规划 16） |
| 初始化权限记录 | 48（42 动作级 + 6 模块通配） |
| 初始化角色权限关联 | 79（admin 48 + operator 31） |

### 附录 B：权限编码完整清单（`init_data.sql` 与 PRD V3 4.4 一致）

| 模块 | 动作级权限（42 条） | 通配权限（6 条） |
|---|---|---|
| 用户 `user` | `user:list`、`user:create`、`user:update`、`user:delete`、`user:assign` | — |
| 角色 `role` | `role:list`、`role:create`、`role:update`、`role:delete`、`role:assign` | — |
| 权限 `permission` | `permission:list`、`permission:create`、`permission:update`、`permission:delete` | — |
| 供应商 `provider` | `provider:list`、`provider:create`、`provider:update`、`provider:delete`、`provider:test` | `provider:*` |
| 模型 `model` | `model:list`、`model:create`、`model:update`、`model:delete` | `model:*` |
| Prompt `prompt` | `prompt:list`、`prompt:create`、`prompt:update`、`prompt:delete`、`prompt:publish` | `prompt:*` |
| 知识库 `knowledge` | `knowledge:list`、`knowledge:create`、`knowledge:update`、`knowledge:delete` | `knowledge:*` |
| 工具 `tool` | `tool:list`、`tool:create`、`tool:update`、`tool:delete`、`tool:test` | `tool:*` |
| Agent `agent` | `agent:list`、`agent:create`、`agent:update`、`agent:delete`、`agent:publish` | `agent:*` |
| 合计 | **42 条** | **6 条** |

- `admin` 角色：绑定全部 48 条权限；初始化账号 `admin / 123456` 同时 `is_superuser = 1`。
- `operator` 角色：绑定 31 条（6 个业务模块的 28 条动作级权限 + 系统管理只读 `user:list`、`role:list`、`permission:list`）；不含任何系统管理写/分配权限。
- `role_permissions` 初始化共 48 + 31 = **79 条**关联记录。

### 附录 C：ER 图再生成命令

```bash
cd docs/design/db
EDGE="/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"
# 概念模型：SVG 视口 2560×1420，HTML 四周 48px 留白，2× 导出 → 5312×3032
"$EDGE" --headless=new --disable-gpu --hide-scrollbars --no-sandbox \
  --force-device-scale-factor=2 --window-size=2656,1516 --virtual-time-budget=5000 \
  --screenshot="$(pwd -W)/er-conceptual.png" "file:///$(pwd -W)/er-conceptual.html"
# 物理模型（一期核心）：SVG 视口 2400×1180 → 窗口 2496×1276 → 4992×2552
"$EDGE" --headless=new --disable-gpu --hide-scrollbars --no-sandbox \
  --force-device-scale-factor=2 --window-size=2496,1276 --virtual-time-budget=5000 \
  --screenshot="$(pwd -W)/er-physical.png" "file:///$(pwd -W)/er-physical.html"
# 物理模型（后续规划）：SVG 视口 2400×1236 → 窗口 2496×1332 → 4992×2664
"$EDGE" --headless=new --disable-gpu --hide-scrollbars --no-sandbox \
  --force-device-scale-factor=2 --window-size=2496,1332 --virtual-time-budget=5000 \
  --screenshot="$(pwd -W)/er-physical-roadmap.png" "file:///$(pwd -W)/er-physical-roadmap.html"
```

> 说明：本报告中的 PNG 使用 Microsoft Edge Headless 2× 设备像素比导出，图像内容在 HTML 中通过 flex 居中，48px 纸色留白保证居中与截屏安全边距。ER 图遵循 `diagram-design` 的 ER 类型规范（实体框、`#` 主键、`→` 外键、端点基数、底部图例、无阴影、4px 网格、可访问的 SVG `title/desc`），并采用与项目 UI 一致的浅蓝 Aurora 配色（paper `#F2F7FC`、ink `#0F2238`、accent `#1659BD`）；HTML 可编辑源文件见同目录 `er-*.html`（内联 SVG 与样式；字体通过 Google Fonts 加载并配置本地回退，离线时自动回退系统字体）。

