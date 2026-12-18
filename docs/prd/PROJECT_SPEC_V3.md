# 辰光 Agent 平台产品需求文档（PRD）V3.0（全量版）

| 项目 | 内容 |
|---|---|
| 文档名称 | 辰光 Agent 平台产品需求文档（PRD） |
| 文档版本 | V3.0（全量版） |
| 编制日期 | 2026-12-18 |
| 文档状态 | 待评审（整合 V1 + V2，待业务方审查） |
| 上游文档 | `docs/PROJECT_SPEC.md`（V1.0 项目说明书）、`docs/prd/PROJECT_SPEC_V2.md`（V2.0 增量 PRD） |
| 读者对象 | 产品、后端开发、前端开发、测试 |

### 修订记录

| 版本 | 日期 | 修订说明 |
|---|---|---|
| V1.0 | — | 初始项目说明书：平台架构、已实现的 RBAC 基础模块、前端页面与 Mock 数据层（见 `docs/PROJECT_SPEC.md`） |
| V2.0 | 2026-12-17 | 增量 PRD：1）新增 **RBAC 授权** 需求；2）明确 **认证** 沿用现有实现；3）登记 **智能助手** 为后续迭代规划；4）整理平台现状与范围边界 |
| V3.0 | 2026-12-18 | **全量整合版**：合并 V1 项目说明书（系统架构、数据模型、开发约定）与 V2 增量 PRD（RBAC 授权 + 智能助手），以代码基线核对后的现状统一口径，更新已过时的开发状态与基础设施描述（MySQL/Redis → 本地免 Docker 的 SQLite/fakeredis），形成一份反映当前真实状态的完整 PRD |

---

## 1. 背景与目标

### 1.1 项目概述

辰光 Agent 平台是一个**企业级 AI Agent 管理平台**，提供 Agent 全生命周期管理、知识库（RAG）管理、Prompt 工程、模型管理、工具编排、对话日志分析、数据统计等能力。

项目采用**前后端分离**架构：

- **后端**：Python 3.13 + FastAPI（异步）+ SQLAlchemy 2.0 异步 ORM，位于根目录 `src/`
- **前端**：React 19 + TypeScript + Vite，位于 `app/` 目录
- **数据库**：本地开发默认 SQLite（`sqlite+aiosqlite:///./chenguang.db`），可选 MySQL
- **缓存**：本地开发默认 fakeredis（内存实现，接口与 Redis 一致），可选 Redis
- **对象存储**：MinIO（可选，用于知识库文件上传/下载）
- **数据库迁移**：Alembic

本地开发**免 Docker**：通过 `start.bat` 一键启动（创建虚拟环境 → 安装前后端依赖 → 准备数据库 → 启动前后端 → 打开浏览器），无需安装 MySQL/Redis。演示账号 `admin` / `123456`。

### 1.2 现状与基线

截至当前基线，平台的业务功能已实现并测试通过：

- **已有后端模块（11 个）**：`auth`（登录）、`captcha`（验证码）、`user`（用户）、`role`（角色）、`permission`（权限）、`provider`（模型供应商）、`model`（模型）、`prompt`（Prompt）、`knowledge`（知识库）、`tool`（工具）、`agent`（Agent）。
- **已有前端**：全部模块页面与 Mock/API 双数据层；登录页、路由守卫（仅判断是否持有 token）；系统管理的用户、角色、权限页面已对接真实后端。
- **已有 RBAC 基础**：`users`、`roles`、`permissions` 三张表及 `user_roles`、`role_permissions` 两张关联表；用户-角色、角色-权限的分配接口；登录流程（验证码 + 用户名密码 + JWT，30 分钟有效）；初始化角色 `admin`（管理员）与 `operator`（运营人员）；超级管理员账号 `admin` / `123456`。
- **接口规模**：现有 `/api/v1` 路由共 **76 个**（当前仅 `/users/me` 与知识库"上传文档"接入登录校验；本期将划分为公开 3 个 + 仅需登录 1 个 + 需权限 72 个，详见 7.3）。

**现存缺口（本期要解决的）：**

1. 除知识库"上传文档"和 `/users/me` 外，所有业务接口（agent / model / prompt / knowledge / tool / provider）以及用户、角色、权限管理接口都没有接入登录校验，任何人都可以直接调用。
2. 系统里没有任何"判断某用户是否拥有操作某资源权限"的机制：角色和权限只是数据库里的数据，没有被用来拦截请求。
3. 前端只判断"有没有 token"，不区分用户能做什么：侧边栏菜单对所有登录用户一致展示，页面内的新建/编辑/删除等操作按钮也不做权限控制；无权限时没有 403 处理（当前前端仅在 HTTP 401 时跳转登录页）。
4. 初始化数据中的权限编码粒度不统一（部分模块只有 `模块:*` 通配，部分系统权限缺少增删改动作），不足以支撑按动作授权。

### 1.3 本期目标

在**现有 RBAC 数据模型和登录流程的基础上**，补齐**功能级 RBAC**：

1. **认证（登录）**：保持现有登录流程可用，行为不变；本期不新增认证能力。
2. **授权（权限判断）**：建立统一的权限校验机制——后端每个受保护接口声明所需权限；前端依据当前用户权限控制菜单、路由访问与操作按钮；无权限时给出明确的 403 反馈。
3. **产出物**：本 PRD（`docs/prd/PROJECT_SPEC_V3.md`）及审查记录；登记"智能助手"为后续迭代规划。

### 1.4 成功标准

- 除公开接口白名单与"仅需登录"的接口外，**100%** 的 `/api/v1` 接口都声明了所需权限，并由自动化测试保证不会遗漏。
- 四类典型场景可验证：有权限可访问、无权限被拒绝（403）、超级管理员放行、通过角色分配/回收权限后**无需重新登录即时生效**。
- 前端：无权限的菜单不显示；直接访问无权限页面显示"无权限"提示而不是跳转登录；无权限的操作按钮不展示。
- 现有登录、验证码及全部业务 CRUD 功能回归通过。

---

## 2. 范围

### 2.1 本期范围（In Scope）

| 编号 | 内容 |
|---|---|
| S-1 | 后端：权限校验依赖与统一 403 响应；公开接口白名单；`/api/v1/users/me` 返回当前用户的角色与权限编码 |
| S-2 | 后端：为全部现有 `/api/v1` 接口（共 76 个路由）声明所需权限，明细见 7.3 |
| S-3 | 后端：权限编码规范与完整权限清单（42 个动作级编码 + 6 个模块通配编码），初始化/升级脚本幂等补齐 |
| S-4 | 后端：权限校验相关的自动化测试（含"路由权限声明覆盖"检查、权限匹配规则、权限即时生效） |
| S-5 | 前端：基于当前用户权限的菜单显隐、路由访问控制、操作按钮权限控制、401/403 统一处理 |
| S-6 | 文档：本 PRD V3.0 及审查记录 |

### 2.2 非本期范围（Out of Scope）

| 编号 | 内容 | 说明 |
|---|---|---|
| O-1 | 数据级/行级权限 | 不做"只能操作自己创建的资源"这类资源归属控制；当前模型不含 `creator_id` 等字段 |
| O-2 | 组织架构（部门、岗位）、用户组 | 不在本期模型内 |
| O-3 | 认证增强 | 不新增刷新 token、登出后 token 立即失效、修改密码、找回密码、登录日志、账号锁定、记住我、SSO/OAuth 等能力 |
| O-4 | 智能助手实现 | 仅登记需求方向（见 5.5），本期不产出代码、接口、数据表 |
| O-5 | 尚无后端接口的页面的权限控制 | 前端已有页面但后端无接口或未对接的模块：工作台、对话日志、数据统计、系统扩展（API 密钥、审计日志、告警规则、系统配置）。这些页面本期不新增权限控制（登录即可访问），也不修复其既有接口/类型缺失问题 |
| O-6 | 模型接口的"测试"动作 | 后端 `model` 模块无独立测试接口，前端模型测试页沿用现状，不新增接口 |
| O-7 | 权限缓存/多租户/接口级限流 | 保持每次请求实时查库校验，不引入缓存与分布式方案 |
| O-8 | 既有质量基线与缺失路由 | 不修复前端既有 TypeScript/ESLint 历史错误与后端既有测试的历史失败（见 2.4）；不新增/补齐缺失的前端页面路由（如 `/tools/:id/edit` 当前未定义） |
| O-9 | Mock 模式的角色权限模拟 | 前端 Mock 模式不模拟多角色权限差异，按超级管理员处理（见 5.4 FR-FE-01） |

### 2.3 后续规划（不属于本期验收）

- **智能助手**：见 5.5，后续单独立项、评审、实现。
- 对话日志、数据统计、系统扩展的后端接口及其权限接入，随对应模块实现时按本 PRD 的权限编码规范补充。

### 2.4 已知基线问题（非本期范围）

以下为基线实测确认的既有问题，**均不是本期引入，也不在本期修复范围**；本期验收不得因这些历史问题受阻。

| 编号 | 基线问题 | 本期处理 |
|---|---|---|
| B-01 | 前端 `npm run build` 存在既有 TypeScript 类型错误、`npm run lint` 存在既有错误/警告（集中在 mock 数据层与部分页面），基线非绿 | 本期只要求修改/新增文件不引入新错误（NFR-07、AC-FE-06） |
| B-02 | 后端 `pytest` 基线非全绿：`test/test_file_uploader.py::test_upload`（依赖本机 MinIO 与固定路径）、`test/test_jwt.py::test_my_token`（硬编码 token 已过期）失败；其余用例通过 | 本期新增权限测试独立可运行；上述历史失败项不纳入验收（AC-BE-11） |
| B-03 | 工作台、对话日志、数据统计、系统扩展页面依赖的后端接口不存在或未对接；在真实后端模式（`VITE_USE_MOCK=false`）下这些页面不可用；`apiSystemService` 也缺少系统扩展对应方法 | 本期不新增权限控制、不修复（O-5、AC-REG-03） |
| B-04 | 工具详情页"编辑"按钮跳转的 `/tools/:id/edit` 路由未定义（落入占位页） | 本期不补齐（O-8） |
| B-05 | 默认 `VITE_USE_MOCK=true` 时 Mock 层不提供角色/权限信息 | Mock 模式按超级管理员处理（FR-FE-01） |
| B-06 | 后端测试无统一 pytest 配置/测试夹具（无测试数据库与异步客户端封装） | 本期新增权限测试自建最小夹具（临时 SQLite、依赖覆盖、fakeredis 等），不依赖外部服务 |
| B-07 | 前端"表单校验（React Hook Form + Zod）"与"图表集成（Recharts）"两项仍未实现（依赖未引入） | 本期不追踪，保持现状 |

---

## 3. 系统架构

> 本章整合自 V1 项目说明书，并更新为当前真实状态（11 个后端模块全部实现、本地免 Docker 的 SQLite/fakeredis）。

### 3.1 技术栈

| 层 | 技术 | 说明 |
|---|---|---|
| 后端框架 | Python 3.13 + FastAPI | 异步 Web 框架 |
| ORM | SQLAlchemy 2.0（async） | 异步 ORM，类型化 |
| 数据校验 | Pydantic v2 / pydantic-settings | 请求体校验 / 配置管理 |
| 数据库 | SQLite（本地默认）/ MySQL（可选） | 本地免 Docker；`config.py` 硬编码 SQLite |
| 缓存 | fakeredis（本地默认）/ Redis（可选） | 接口一致，内存实现 |
| 对象存储 | MinIO（可选） | 知识库文件上传/下载 |
| 迁移 | Alembic | 复用 `settings.DATABASE_URL` |
| 前端框架 | React 19 + TypeScript 5.9 | 严格模式 |
| 构建 | Vite 7 | — |
| 路由 | React Router v7 | — |
| UI | Shadcn UI（Radix UI）+ Tailwind CSS v4 | — |
| 图标 | Lucide React | — |
| 状态管理 | React useState（无全局状态库） | — |
| HTTP | 原生 fetch 封装 | — |

### 3.2 目录结构

```
chenguang-agent-platform/
├── .env / .env.example          # 后端环境变量
├── start.bat                    # 一键启动（GBK 编码 + CRLF 换行）
├── bootstrap_db.py              # 数据库引导脚本（建库/迁移/损坏备份重建）
├── init_data.py                 # 演示数据（幂等）
├── wait_ready.py                # 等待前后端服务就绪
├── alembic.ini                  # Alembic 配置
├── alembic/                     # 数据库迁移脚本
│   ├── env.py                   # 迁移环境（异步引擎）
│   └── versions/                # 迁移版本文件
├── docker/                      # 可选基础设施（MySQL/Redis/MinIO）
│   └── docker-compose.yaml
├── requirements.txt             # Python 依赖
├── src/                         # ===== 后端源码 =====
│   ├── main.py                  # FastAPI 入口（应用工厂：lifespan、CORS、路由、异常处理）
│   ├── core/                    # 核心基础设施
│   │   ├── config.py            # 配置管理（pydantic-settings，DATABASE_URL 硬编码 SQLite）
│   │   ├── base_model.py        # ORM 基类（id + created_at + updated_at）
│   │   ├── base_repository.py   # 通用 Repository（CRUD + 分页搜索）
│   │   ├── base_schema.py       # 通用响应 Schema（ResponseSchema + PageResult）
│   │   ├── deps.py              # 依赖注入（get_db、get_current_user、PageParams）
│   │   ├── exceptions.py        # 业务异常 BizException + 全局异常处理器
│   │   └── logger.py            # Loguru 日志配置
│   ├── infra/                   # 基础设施
│   │   ├── database.py          # SQLAlchemy 异步引擎 + 会话工厂
│   │   ├── redis_cache.py       # 缓存客户端（fakeredis 内存实现）
│   │   └── minio_client.py      # MinIO 客户端
│   ├── middlewares/
│   │   └── logging.py           # 请求日志中间件
│   ├── modules/                 # ===== 业务模块（11 个，五件套）=====
│   │   ├── auth/                # 认证模块
│   │   ├── captcha/             # 验证码模块
│   │   ├── user/                # 用户模块
│   │   ├── role/                # 角色模块
│   │   ├── permission/          # 权限模块
│   │   ├── provider/            # 模型供应商模块
│   │   ├── model/               # 模型模块
│   │   ├── prompt/              # Prompt 模块
│   │   ├── knowledge/           # 知识库模块
│   │   ├── tool/                # 工具模块
│   │   └── agent/               # Agent 模块
│   └── utils/
│       ├── jwt_utils.py         # JWT 编解码
│       └── password_utils.py    # bcrypt 密码加密
├── app/                         # ===== 前端源码 =====
│   ├── package.json             # 前端依赖
│   └── src/
│       ├── main.tsx             # 入口
│       ├── App.tsx              # 路由定义
│       ├── layouts/
│       │   └── DashboardLayout.tsx  # 主布局（侧边栏 + 面包屑 + 内容区）
│       ├── pages/               # 页面组件（按模块分目录）
│       ├── components/ui/       # Shadcn UI 组件
│       ├── services/            # 数据服务层（Mock/API 切换核心抽象）
│       └── hooks/               # 自定义 Hooks
└── README.md
```

### 3.3 后端架构

#### 3.3.1 启动入口（`src/main.py`）

```bash
# 启动命令
uvicorn src.main:app --port 8080 --reload
```

`create_app()` 函数中：
1. 创建 FastAPI 实例
2. 注册 `LoggingMiddleware`（请求耗时日志）
3. 注册全局异常处理器（`BizException` → 200 + 业务码，`Exception` → 500）
4. 注册路由（所有模块统一 `/api/v1` 前缀）
5. `lifespan` 上下文管理器负责启动/关闭时的资源管理

#### 3.3.2 已注册的 API 路由（76 个）

| 前缀 | 模块 | 接口数 | 关键接口 |
|------|------|--------|---------|
| `/api/v1/auth` | 认证 | 1 | `POST /login` |
| `/api/v1/captcha` | 验证码 | 2 | `GET /`（获取）、`POST /`（验证） |
| `/api/v1/users` | 用户 | 8 | 创建/查询/删除、`GET /me`、`GET /search`、`PUT /{id}/roles`（无更新接口） |
| `/api/v1/roles` | 角色 | 7 | CRUD、`GET /search`、`PUT /{id}/permissions` |
| `/api/v1/permissions` | 权限 | 6 | CRUD、`GET /search` |
| `/api/v1/providers` | 供应商 | 6 | CRUD、`POST /{id}/test` |
| `/api/v1/models` | 模型 | 5 | CRUD |
| `/api/v1/prompts` | Prompt | 8 | CRUD、发布/版本/回滚 |
| `/api/v1/knowledge-bases` | 知识库 | 15 | CRUD、配置、文档、分段、检索测试 |
| `/api/v1/tools` | 工具 | 8 | CRUD、启停、测试 |
| `/api/v1/agents` | Agent | 10 | CRUD、启停、发布/版本/回滚 |

完整接口权限映射见 7.3。

#### 3.3.3 分层架构（每个模块统一"五件套"）

```
modules/<module_name>/
├── api.py          # 路由层：接收请求 → 调用 Service → 封装 ResponseSchema 返回
├── service.py      # 业务层：业务逻辑 + 校验 → 调用 Repository
├── repository.py   # 数据层：继承 BaseRepository，提供特定查询方法
├── model.py        # ORM 模型：继承 BaseModel（自带 id/created_at/updated_at）
└── schema.py       # Pydantic 模型：请求体(Create/Update) + 响应体(Read)
```

**依赖注入链**：

```
API 层 ← Depends(get_xxx_service)
  └── Service ← __init__(db: AsyncSession)
        └── Repository ← __init__(Model, db)
              └── BaseRepository（通用 CRUD + 分页搜索）
```

#### 3.3.4 核心基类

**BaseModel**（`src/core/base_model.py`）：
- 所有 ORM 模型继承此类
- 自带字段：`id`（主键，`BigInteger().with_variant(Integer, "sqlite")`，自增；SQLite 只有 `INTEGER PRIMARY KEY` 才支持自增，故用 `with_variant` 让 SQLite 用 `Integer`、MySQL 仍用 `BigInteger`）、`created_at`、`updated_at`（数据库自动维护）

**BaseRepository**（`src/core/base_repository.py`）：
- 泛型类 `BaseRepository[T]`，T 必须是 BaseModel 子类
- 提供：`get_by_id`、`get_all`、`create`、`update`、`delete`、`delete_by_id`
- 核心方法 `get_page(offset, limit, keyword, search_fields)` → 通用分页 + 模糊搜索

**ResponseSchema**（`src/core/base_schema.py`）：

```python
class ResponseSchema(BaseModel, Generic[T]):
    code: int = 200
    message: str = "success"
    data: Optional[T] = None

class PageResult(BaseModel, Generic[T]):
    items: list[T] = []
    total: int = 0
    page: int = 1
    page_size: int = 20
```

#### 3.3.5 认证机制

1. **登录流程**：`POST /api/v1/auth/login`
   - 前端提交 `{username, password, captcha_key, captcha_code}`
   - 后端先验证验证码（Redis/fakeredis 存储，5 分钟过期）
   - 再校验用户名/密码（bcrypt）
   - 成功返回 JWT token（30 分钟有效期，HS256 算法）

2. **接口鉴权**：通过 `Depends(get_current_user)` 注入
   - 从 `Authorization: Bearer <token>` 提取 token
   - 解码 JWT 获取 `user_id`
   - 查询数据库返回完整 User 对象（含角色信息，`lazy="selectin"` 立即加载）

3. **验证码**：`GET /api/v1/captcha`
   - 生成 4 位随机字符 + UUID key
   - 存入缓存（`captcha:{uuid}` → code，5 分钟过期）
   - 返回 base64 图片 + key

#### 3.3.6 配置管理

通过 `.env` 文件 + `pydantic-settings` 管理。本地免 Docker 开发下，`DATABASE_URL` 硬编码为 SQLite，缓存用 fakeredis：

```python
@property
def DATABASE_URL(self) -> str:
    # 本地免 Docker 开发：直接使用 SQLite 文件库，无需安装 MySQL
    return "sqlite+aiosqlite:///./chenguang.db"
```

> 注意：`DATABASE_URL` 当前为硬编码（见上），切换 MySQL/Redis 需修改 `config.py` 代码而非仅改环境变量；`docker-compose.yaml` 仅提供可选的真实服务。

MinIO 相关配置（可选，用于知识库文件上传）仍通过环境变量配置：

```env
MINIO_ENDPOINT=localhost:9000
MINIO_ACCESS_KEY=minioadmin
MINIO_SECRET_KEY=minioadmin
MINIO_BUCKET=knowledge-docs
MINIO_SECURE=false
```

#### 3.3.7 数据库迁移（Alembic）

```bash
# 生成迁移脚本
alembic revision --autogenerate -m "描述本次变更"
# 执行迁移
alembic upgrade head
# 回滚
alembic downgrade -1
```

`alembic/env.py` 已配置异步引擎，复用 `settings.DATABASE_URL`。

### 3.4 前端架构

#### 3.4.1 启动方式

```bash
cd app
npm install
npm run dev          # Mock 模式（默认）

# 连接真实后端
VITE_USE_MOCK=false VITE_API_BASE=http://localhost:8080/api/v1 npm run dev
```

#### 3.4.2 路由结构（`App.tsx`）

```
/login                          → Login（独立页面，无侧边栏）
/                               → DashboardLayout 包裹
  ├── /                         → Dashboard（工作台）
  ├── /profile                  → Profile（个人信息）
  ├── /settings                 → Settings（个人设置）
  ├── /agents                   → AgentList
  ├── /agents/create            → AgentCreate
  ├── /agents/:id               → AgentDetail
  ├── /agents/:id/edit          → AgentCreate（复用）
  ├── /agents/:id/test          → AgentTest
  ├── /agents/:id/versions      → AgentVersions
  ├── /agents/:id/monitor       → AgentMonitor
  ├── /models                   → ModelList
  ├── /models/create            → ModelCreate
  ├── /models/:id/edit          → ModelCreate（复用）
  ├── /models/:id/test          → ModelTest
  ├── /models/providers         → ModelProviders
  ├── /prompts                  → PromptList
  ├── /prompts/create           → PromptCreate
  ├── /prompts/:id/edit         → PromptCreate（复用）
  ├── /prompts/:id/versions     → PromptVersions
  ├── /knowledge                → KnowledgeList
  ├── /knowledge/create         → KnowledgeCreate
  ├── /knowledge/:id            → KnowledgeDetail
  ├── /knowledge/:id/documents  → KnowledgeDocuments
  ├── /knowledge/:id/segments   → KnowledgeSegments
  ├── /knowledge/:id/test       → KnowledgeTest
  ├── /tools                    → ToolList
  ├── /tools/create             → ToolCreate
  ├── /tools/:id                → ToolDetail
  ├── /conversations            → ConversationList
  ├── /conversations/:id        → ConversationDetail
  ├── /analytics                → AnalyticsUsage
  ├── /analytics/costs          → AnalyticsCosts
  ├── /analytics/evaluation     → AnalyticsEvaluation
  ├── /system/users             → SystemUsers
  ├── /system/roles             → SystemRoles
  ├── /system/permissions       → SystemPermissions
  ├── /system/api-keys          → SystemApiKeys
  ├── /system/audit             → SystemAudit
  ├── /system/alerts            → SystemAlerts
  └── /system/settings          → SystemSettings
```

#### 3.4.3 数据服务层（Mock/API 无缝切换）

这是前端最重要的架构设计——**Mock/API 无缝切换**。

```
app/src/services/
├── config.ts              # USE_MOCK 开关 + API_BASE
├── auth.ts                # 认证服务（登录/登出/验证码，Mock/API 切换）
├── agent.ts               # 对外暴露：export const agentService = USE_MOCK ? mock : api
├── model.ts               # 同上模式
├── prompt.ts / knowledge.ts / tool.ts / conversation.ts / analytics.ts / dashboard.ts / system.ts
├── types/                 # TypeScript 类型定义（所有接口的数据结构）
├── mock/                  # Mock 实现（带模拟延迟，内存数据操作）
│   └── data/              # Mock 静态数据（中文内容）
└── api/                   # 真实 API 实现（调用 apiClient）
    └── client.ts          # fetch 封装（GET/POST/PUT/DELETE，自动解析 data 字段）
```

**切换原理**：

```typescript
// services/config.ts
export const USE_MOCK = import.meta.env.VITE_USE_MOCK !== 'false'
export const API_BASE = import.meta.env.VITE_API_BASE || 'http://localhost:8080/api'

// services/agent.ts（每个模块都是这个模式）
import { USE_MOCK } from './config'
import { mockAgentService } from './mock/agent'
import { apiAgentService } from './api/agent'
export const agentService = USE_MOCK ? mockAgentService : apiAgentService
```

> 注：`VITE_API_BASE` 的代码默认值为 `http://localhost:8080/api`（不含 `/v1`）；本仓库 `app/.env.local` 已覆盖为 `VITE_API_BASE=http://localhost:8080/api/v1`。

#### 3.4.4 API 客户端（`services/api/client.ts`）

基于原生 `fetch` 封装的 `ApiClient` 类：
- 支持 `get`、`post`、`put`、`delete` 方法
- GET 请求自动拼接 query params
- 自动解析响应中的 `data` 字段
- 统一 `Content-Type: application/json`
- **自动注入 `Authorization: Bearer <token>`**（从 `localStorage` 读取）
- **401 自动跳转 `/login`**（token 过期处理）
- 业务错误码（`code !== 200`）自动抛出 `Error`

Token 管理通过 `tokenStorage` 工具统一操作。

#### 3.4.5 主布局（`layouts/DashboardLayout.tsx`）

- 左侧固定侧边栏：导航菜单（工作台/Agent 管理/模型管理/...）+ 系统管理子菜单
- 顶部面包屑导航（根据路由自动生成）
- 右上角用户头像下拉菜单（个人信息/设置/退出）
- 内容区通过 `<Outlet />` 渲染子路由

### 3.5 数据模型

#### 3.5.1 后端 ORM 模型

**RBAC 核心表**：

| 表名 | 模型类 | 关键字段 |
|------|--------|---------|
| `users` | `User` | username, email, hashed_password, is_active, is_superuser, last_login, roles(M:N) |
| `roles` | `Role` | code, name, description, permissions(M:N) |
| `permissions` | `Permission` | code, name, description |
| `user_roles` | 关联表 | user_id, role_id（复合主键） |
| `role_permissions` | 关联表 | role_id, permission_id（复合主键） |

**业务表**（已实现）：

| 表名 | 模型类 | 关键字段 |
|------|--------|---------|
| `providers` | `ModelProvider` | name, type, endpoint, status, api_key |
| `models` | `LLMModel` | name, model_id, provider_id, capabilities, context_length, status |
| `prompts` | `Prompt` | name, description, category, content, variables, status, version |
| `prompt_versions` | `PromptVersion` | prompt_id, content, version, changelog |
| `knowledge_bases` | `KnowledgeBase` | name, description, status, embedding_model, 分段/检索配置 |
| `documents` | `Document` | kb_id, file_name, file_type, status, minio_path |
| `segments` | `Segment` | doc_id, content, word_count, token_count |
| `tools` | `Tool` | name, description, type, status, config, function_definition |
| `agents` | `Agent` | name, description, type, status, model_id, config, version |
| `agent_versions` | `AgentVersion` | agent_id, config, version, changelog |

#### 3.5.2 前端类型定义（对应后端模型）

- **Agent**：`Agent`（含 type、status、model_id、config、success_rate、call_count_7d、version）、`AgentConfig`（model/prompt/rag/tools/advanced）、`AgentVersion`
- **Model**：`Model`（含 capabilities、context_length、status、价格）、`ModelProvider`
- **Prompt**：`Prompt`（含 category、tags、content、variables、version、status）、`PromptVariable`、`PromptVersion`
- **KnowledgeBase**：`KnowledgeBase`（含 status、document_count、segment_count、embedding_model）、`Document`、`Segment`
- **Tool**：`Tool`（含 type、status、call_count_7d、success_rate）、`ToolDetail`、`HttpApiConfig`、`FunctionDefinition`
- **Conversation**：`Conversation`、`ConversationTurn`、`TurnTrace`
- **System**：`User`、`Role`、`Permission`、`ApiKey`、`AuditLog`、`AlertRule`、`SystemSettings`

---

## 4. 角色与权限模型

### 4.1 概念定义

| 术语 | 定义 |
|---|---|
| 认证（Authentication） | 确认"你是谁"：本平台指 **登录**，即通过验证码 + 用户名密码换取 JWT，并在后续请求中校验 token |
| 授权（Authorization） | 确认"你能做什么"：判断已登录用户是否拥有操作某资源的权限 |
| 权限（Permission） | 一个可分配的最小权限单元，用权限编码 `模块:动作` 表示，例如 `agent:create` |
| 角色（Role） | 一组权限的集合，例如 `admin`、`operator`；可自定义增删改查 |
| 用户（User） | 平台的登录账号；一个用户可关联多个角色 |
| 超级管理员 | `users.is_superuser = true` 的用户，绕过所有权限校验 |
| 有效权限 | 用户所有角色所关联权限的并集 |

### 4.2 权限模型（沿用现有数据表，不新增表）

```
Users ──M:N (user_roles)──> Roles ──M:N (role_permissions)──> Permissions
```

- `users`：`id, username, email, hashed_password, is_active, is_superuser, last_login`
- `roles`：`id, code, name, description`
- `permissions`：`id, code, name, description`
- `user_roles`：`(user_id, role_id)` 复合主键
- `role_permissions`：`(role_id, permission_id)` 复合主键

**本期不修改以上任何表结构。**

### 4.3 权限编码规范

1. **格式**：`模块:动作`，全小写英文，冒号分隔。如 `user:list`、`agent:publish`。
2. **标准动作**：
   - `list`：查询（列表、详情、版本列表等所有只读操作）
   - `create`：新增
   - `update`：修改（含配置、启停、上传/重试文档、编辑分段、回滚与发布等归入 `update` 的写操作除外，见第 3 点）
   - `delete`：删除
3. **特殊动作**（按业务语义单列）：
   - `publish`：发布/回滚（Agent、Prompt）
   - `assign`：授权分配（`user:assign` 给用户分配角色；`role:assign` 给角色分配权限）
   - `test`：连接/工具测试（`provider:test`、`tool:test`）
4. **通配编码**：`模块:*` 表示该模块下全部动作权限（例如拥有 `agent:*` 等价于拥有 `agent` 模块全部动作编码）。通配编码作为普通权限记录存入 `permissions` 表，直接分配给角色。
5. **匹配规则**（从宽到窄）：
   1. 用户 `is_superuser = true` → 直接放行；
   2. 用户有效权限中包含通配 `*` → 放行（预留给超级管理员，不随默认数据分配）；
   3. 用户有效权限中包含与所需权限**完全相同**的编码 → 放行；
   4. 用户有效权限中包含 `模块:*`（所需权限冒号前的部分 + `:*`）→ 放行；
   5. 其余情况 → 拒绝（403）。
6. **生效时机**：每次请求按数据库当前数据实时计算用户有效权限；角色调整、权限分配/回收后**下一次请求即生效**，不依赖 JWT 中携带权限，不需要用户重新登录。

### 4.4 权限编码完整清单

> 本期初始化数据共 48 条权限记录（42 个动作级编码 + 6 个模块通配编码）。`user:update` 为 V1 已存在的预留编码（当前无对应接口），保留不删除。

| 模块 | 编码 | 名称 | 说明 |
|---|---|---|---|
| 用户 | `user:list` | 查看用户 | 用户列表、详情、用户角色查询 |
| 用户 | `user:create` | 创建用户 | |
| 用户 | `user:update` | 修改用户 | 预留，当前无对应接口 |
| 用户 | `user:delete` | 删除用户 | |
| 用户 | `user:assign` | 分配用户角色 | 给用户分配/调整角色 |
| 角色 | `role:list` | 查看角色 | |
| 角色 | `role:create` | 创建角色 | |
| 角色 | `role:update` | 修改角色 | |
| 角色 | `role:delete` | 删除角色 | |
| 角色 | `role:assign` | 分配角色权限 | 给角色分配/调整权限 |
| 权限 | `permission:list` | 查看权限 | |
| 权限 | `permission:create` | 创建权限 | |
| 权限 | `permission:update` | 修改权限 | |
| 权限 | `permission:delete` | 删除权限 | |
| 供应商 | `provider:list` | 查看供应商 | |
| 供应商 | `provider:create` | 创建供应商 | |
| 供应商 | `provider:update` | 修改供应商 | |
| 供应商 | `provider:delete` | 删除供应商 | |
| 供应商 | `provider:test` | 测试供应商连接 | |
| 模型 | `model:list` | 查看模型 | |
| 模型 | `model:create` | 添加模型 | |
| 模型 | `model:update` | 修改模型 | |
| 模型 | `model:delete` | 删除模型 | |
| Prompt | `prompt:list` | 查看 Prompt | 含版本列表 |
| Prompt | `prompt:create` | 创建 Prompt | |
| Prompt | `prompt:update` | 修改 Prompt | |
| Prompt | `prompt:delete` | 删除 Prompt | |
| Prompt | `prompt:publish` | 发布 Prompt | 含发布新版本与回滚 |
| 知识库 | `knowledge:list` | 查看知识库 | 含文档、分段列表与检索测试 |
| 知识库 | `knowledge:create` | 创建知识库 | |
| 知识库 | `knowledge:update` | 编辑知识库 | 含配置修改、上传/重试文档、编辑分段 |
| 知识库 | `knowledge:delete` | 删除知识库 | 含删除文档、分段 |
| 工具 | `tool:list` | 查看工具 | |
| 工具 | `tool:create` | 注册工具 | |
| 工具 | `tool:update` | 修改工具 | 含启用/禁用 |
| 工具 | `tool:delete` | 删除工具 | |
| 工具 | `tool:test` | 测试工具 | |
| Agent | `agent:list` | 查看 Agent | 含详情、版本列表 |
| Agent | `agent:create` | 创建 Agent | |
| Agent | `agent:update` | 修改 Agent | 含启动/停止 |
| Agent | `agent:delete` | 删除 Agent | |
| Agent | `agent:publish` | 发布 Agent | 含发布版本与回滚 |
| 通配 | `agent:*` | Agent 模块全部权限 | 等价于该模块全部动作编码 |
| 通配 | `model:*` | 模型模块全部权限 | 同上 |
| 通配 | `prompt:*` | Prompt 模块全部权限 | 同上 |
| 通配 | `knowledge:*` | 知识库模块全部权限 | 同上 |
| 通配 | `tool:*` | 工具模块全部权限 | 同上 |
| 通配 | `provider:*` | 供应商模块全部权限 | 同上 |

> 说明：V1 初始化数据中已有 `user:list/create/update/delete`、`role:list`、`role:assign`、`permission:list`、`agent:*`、`model:*`、`prompt:*`、`knowledge:*`、`tool:*`。V2 在此基础补齐其余动作编码和 `provider:*`。

### 4.5 默认角色权限（初始化数据）

| 角色 | 默认权限 |
|---|---|
| `admin`（管理员） | 全部 48 条权限；初始管理员账号 `admin` 同时 `is_superuser = true` |
| `operator`（运营人员） | 业务模块（`agent`、`provider`、`model`、`prompt`、`knowledge`、`tool`）的全部动作级权限（含 `publish`/`test`）；系统管理只读：`user:list`、`role:list`、`permission:list`。不含任何系统管理的写/分配权限 |

- 上述默认授权仅用于初始化数据；管理员登录后可在"系统管理 → 用户/角色/权限"中按需调整。
- 既有数据库升级时：补齐缺失的权限记录；`admin` 角色始终同步为全部权限；`operator` 角色每次执行都会补齐缺失的默认权限（管理员若手动移除了 `operator` 的默认权限，下次执行初始化/升级脚本会恢复）；其他自定义角色的权限保持不变；不删除管理员给 `operator` 或自定义角色手动添加的额外权限。
- 初始化/升级必须**幂等**：重复执行不产生重复权限记录、不重复绑定关联、不覆盖管理员手动添加的非默认授权（`admin` 角色除外，始终保证拥有全部权限）。

---

## 5. 功能需求

### 5.1 模块总览

| 模块 | 后端实现 | 前端页面 | 本期变更 |
|---|---|---|---|
| 工作台（Dashboard） | ❌ 后端未实现（前端 Mock） | ✅ | 本期不受控，保持现状 |
| 认证（auth） | ✅ 登录接口 | ✅ 登录页 | 保持现状（纳入权限体系） |
| 验证码（captcha） | ✅ | ✅ | 保持现状（公开接口） |
| 用户（user） | ✅ 创建/查询/删除 + 角色分配（无更新接口） | ✅ 系统管理/用户管理 | 接入权限校验；`/users/me` 扩展返回权限 |
| 角色（role） | ✅ CRUD + 权限分配 | ✅ 系统管理/角色管理 | 接入权限校验 |
| 权限（permission） | ✅ CRUD | ✅ 系统管理/权限管理 | 接入权限校验 |
| 模型供应商（provider） | ✅ | ✅ 模型管理/供应商 | 接入权限校验 |
| 模型（model） | ✅ | ✅ 模型管理 | 接入权限校验 |
| Prompt | ✅ | ✅ Prompt 管理 | 接入权限校验 |
| 知识库（knowledge） | ✅ | ✅ 知识库 | 接入权限校验（上传文档已有登录校验，补充权限校验） |
| 工具（tool） | ✅ | ✅ 工具管理 | 接入权限校验 |
| Agent | ✅ | ✅ Agent 管理 | 接入权限校验 |
| **RBAC 授权（本期新增）** | 权限校验依赖、权限声明、权限种子 | 菜单/路由/按钮权限控制、403 处理 | **本期核心** |
| 对话日志 | ❌ 后端未实现（前端 Mock） | ✅ | 本期不受控，保持现状 |
| 数据统计 | ❌ 后端未实现（前端 Mock） | ✅ | 本期不受控，保持现状 |
| 系统扩展（API 密钥/审计日志/告警规则/系统配置） | ❌ 后端未实现（前端 Mock） | ✅ | 本期不受控，保持现状 |
| 智能助手 | — | — | 后续迭代规划，见 5.5 |

### 5.2 RBAC — 认证（保持现状）

| 编号 | 需求 |
|---|---|
| FR-AUTH-01 | **登录**：`POST /api/v1/auth/login`，前端提交 `{username, password, captcha_key, captcha_code}`。后端依次：校验验证码（4 位字符，缓存存储，5 分钟有效）→ 按用户名查用户（不存在返回业务码 `10002`）→ 校验启用状态（禁用返回 `10004`）→ 校验密码（错误返回 `10003`，bcrypt）→ 更新 `last_login` → 签发 JWT。 |
| FR-AUTH-02 | **令牌**：JWT，HS256，有效期 30 分钟；`sub` 为用户 ID 的字符串；登录返回 `{access_token, token_type}`，前端存入 `localStorage` 的 `access_token`。 |
| FR-AUTH-03 | **接口认证**：受保护接口从请求头 `Authorization: Bearer <token>` 提取 token 并解析当前用户；**请求头缺失、非 Bearer 格式**、token 无效/过期、用户不存在/被禁用，统一返回业务码 `401`（HTTP 200 + `{code: 401, message, data: null}`）。为此需调整 `oauth2_scheme`（`auto_error=False`）并在解析函数中显式处理缺少凭证的情况，不让框架直接返回 HTTP 401 的 `{"detail": ...}`。 |
| FR-AUTH-04 | **公开接口**：`GET /health`、`GET /api/v1/captcha`、`POST /api/v1/captcha`、`POST /api/v1/auth/login` 无需登录即可访问。 |
| FR-AUTH-05 | **前端登录态**：未登录访问受保护页面重定向 `/login`；退出登录清除 token 与缓存的用户信息。 |
| FR-AUTH-06 | 本期**不新增**认证相关接口与能力（见 O-3）。 |

### 5.3 RBAC — 授权（本期新增）

#### 5.3.1 后端权限校验需求

| 编号 | 需求 |
|---|---|
| FR-AUTHZ-01 | 提供统一的权限校验依赖 `require_permission("权限编码")`（置于 `src/core/deps.py`）：先完成登录认证（复用现有 `get_current_user`）；若用户为超级管理员则直接放行；否则按 4.3 匹配规则校验用户有效权限；校验通过放行并注入当前用户，校验失败抛 `BizException(code=403, message="无权限执行此操作")`。 |
| FR-AUTHZ-02 | 权限校验必须先于业务处理执行；无权限请求不得读取或返回任何业务数据、不得产生任何写操作。 |
| FR-AUTHZ-03 | 除 7.3 中标记为"公开"或"仅需登录"的接口外，**所有** `/api/v1` 接口必须逐个显式声明所需权限，按 7.3 的映射执行。 |
| FR-AUTHZ-04 | **响应约定**：沿用项目 `BizException` 约定，业务错误返回 HTTP 200 + 响应体 `{code, message, data: null}`：未登录/令牌失效 `code=401`；无权限 `code=403, message="无权限执行此操作"`。不改变 HTTP 状态码约定。 |
| FR-AUTHZ-05 | **权限实时生效**：每次请求从数据库读取用户当前角色及权限；不将权限写入 JWT，不缓存权限结果。调整用户角色、角色权限或用户启用状态后，下一次请求立即生效（用户被禁用则下一请求即 401）。 |
| FR-AUTHZ-06 | **当前用户接口**：扩展 `GET /api/v1/users/me`（仅需登录，无需特定权限编码），返回当前用户的 `roles`、`permissions`（有效权限编码，去重）与 `is_superuser`，供前端做展示控制。响应结构见 7.1。 |
| FR-AUTHZ-07 | **403 日志**：权限校验拒绝时记录 warning 级别日志，至少包含用户 ID、用户名、所需权限编码、请求方法与路径，便于排查。 |
| FR-AUTHZ-08 | **权限种子与升级**：提供幂等的权限种子/补齐逻辑，维护 4.4 的完整权限清单和 4.5 的默认角色权限；该逻辑由 `init_data.py` 与 `bootstrap_db.py` 共同调用，覆盖新建库及已有库的全部处理分支（包括缺少 `alembic_version` 表、走 `alembic stamp head` 的已初始化库），不得仅依赖 Alembic 数据迁移。 |

### 5.4 前端权限控制需求

| 编号 | 需求 |
|---|---|
| FR-FE-01 | **加载当前用户权限**：登录成功进入平台后（以及刷新页面时），前端调用 `GET /api/v1/users/me` 获取当前用户的 `is_superuser`、`roles`、`permissions`，并保存到全局登录态（如认证上下文/本地存储）。接口返回业务码 401 时按 FR-FE-06 处理（清除登录态并跳转登录页）。**Mock 模式下**（`VITE_USE_MOCK` 未设为 `false`）视为超级管理员（`is_superuser=true`、`permissions=["*"]`），不模拟多角色权限差异，保证现有 Mock 演示可用。 |
| FR-FE-02 | **权限判断函数**：提供统一的 `hasPermission(code)` 判断：`is_superuser === true` 返回通过；`permissions` 含 `*`、含完整 `code`、或含 `模块:*`（`code` 冒号前部分 + `:*`）返回通过；否则不通过。前端判断规则必须与后端 4.3 第 5 条一致。 |
| FR-FE-03 | **侧边栏菜单显隐**：按 5.4-表 1 控制；无权限的菜单项不显示。（本期"系统管理"分组中的系统扩展四个菜单为不受控项、始终显示，因此"系统管理"分组始终可见。） |
| FR-FE-04 | **路由访问控制**：用户直接输入 URL 访问页面时，按 5.4-表 2 检查所需权限；无权限时在内容区展示"无权限访问"提示页面（不跳转登录页、不清除登录态）；未登录仍跳转 `/login`。 |
| FR-FE-05 | **操作按钮控制**：页面内操作按钮按 5.4-表 3 对应接口权限控制：无权限时**隐藏**（删除等破坏性操作必须隐藏，不得仅禁用）；页面主体仍可正常查看。前端发出的越权请求即使被绕过后端也必须拒绝（后端为最终防线）。 |
| FR-FE-06 | **401/403 统一处理**：`apiClient` 识别业务响应体 `code`（以及 HTTP 状态码）：`401` → 清除 token 与用户缓存并跳转 `/login`；`403` → 在当前页给出"无权限执行此操作"提示（消息/tooltip/toast），**不**清除登录态、**不**跳转登录页。 |

**表 1：侧边栏菜单权限映射**

| 菜单项 | 路径 | 可见条件 | 无权限时 |
|---|---|---|---|
| 工作台 | `/` | 登录即可 | — |
| Agent 管理 | `/agents` | `agent:list` | 隐藏 |
| 模型管理 | `/models` | `model:list` | 隐藏 |
| Prompt 管理 | `/prompts` | `prompt:list` | 隐藏 |
| 知识库 | `/knowledge` | `knowledge:list` | 隐藏 |
| 工具管理 | `/tools` | `tool:list` | 隐藏 |
| 对话日志 | `/conversations` | 登录即可（本期不受控） | — |
| 数据统计 | `/analytics` | 登录即可（本期不受控） | — |
| 系统管理 → 用户管理 | `/system/users` | `user:list` | 隐藏 |
| 系统管理 → 角色管理 | `/system/roles` | `role:list` | 隐藏 |
| 系统管理 → 权限管理 | `/system/permissions` | `permission:list` | 隐藏 |
| 系统管理 → API 密钥 / 审计日志 / 告警规则 / 系统配置 | 对应路径 | 登录即可（本期不受控） | — |

**表 2：页面路由权限映射**

| 页面路由 | 所需权限 |
|---|---|
| `/`、`/profile`、`/settings` | 仅登录 |
| `/agents`、`/agents/:id`、`/agents/:id/test`、`/agents/:id/versions`、`/agents/:id/monitor` | `agent:list` |
| `/agents/create` | `agent:create` |
| `/agents/:id/edit` | `agent:update` + `agent:list` |
| `/models`、`/models/:id/test` | `model:list` |
| `/models/create` | `model:create` + `provider:list` |
| `/models/:id/edit` | `model:update` + `model:list` + `provider:list` |
| `/models/providers` | `provider:list` |
| `/prompts`、`/prompts/:id/versions` | `prompt:list` |
| `/prompts/create` | `prompt:create` |
| `/prompts/:id/edit` | `prompt:update` + `prompt:list` |
| `/knowledge`、`/knowledge/:id`、`/knowledge/:id/documents`、`/knowledge/:id/segments`、`/knowledge/:id/test` | `knowledge:list` |
| `/knowledge/create` | `knowledge:create` |
| `/tools`、`/tools/:id` | `tool:list` |
| `/tools/create` | `tool:create` |
| `/conversations*`、`/analytics*` | 仅登录（本期不受控） |
| `/system/users` | `user:list` |
| `/system/roles` | `role:list` |
| `/system/permissions` | `permission:list` |
| `/system/api-keys`、`/system/audit`、`/system/alerts`、`/system/settings` | 仅登录（本期不受控） |

**表 3：操作按钮与接口权限对应（示例，按对应接口权限控制）**

| 页面/操作 | 所需权限 |
|---|---|
| Agent/供应商/模型/Prompt/知识库/工具/用户/角色/权限 的"新建/创建"按钮 | 对应模块 `模块:create` |
| 各模块"编辑/保存/配置"按钮 | 对应模块 `模块:update` |
| 各模块"删除"按钮 | 对应模块 `模块:delete` |
| Agent 列表"启动/停止" | `agent:update` |
| Agent 版本"发布/回滚" | `agent:publish` |
| Prompt"发布/回滚" | `prompt:publish` |
| 用户管理"分配角色" | `user:assign` + `role:list` |
| 角色管理"分配权限" | `role:assign` + `permission:list` |
| 供应商"测试连接" | `provider:test` |
| 工具"测试" | `tool:test` |
| 工具"启用/禁用" | `tool:update` |
| 知识库"上传文档/重试/编辑分段" | `knowledge:update` |
| 知识库"检索测试" | `knowledge:list` |

> **表 2 与表 3 中 `+` 的含义**：需要同时具备所列全部权限。
> **页面内跨模块依赖权限**：编辑页需先读取详情回填表单，因此同时需要 `模块:list`（Agent/Prompt/模型编辑页）；模型创建/编辑页需加载供应商下拉，还需要 `provider:list`；用户管理"分配角色"弹窗需要 `role:list`；角色管理"分配权限"弹窗需要 `permission:list`。缺少任一依赖权限时，按钮隐藏、对应路由显示无权限页；页面内接口返回 403 时按 FR-FE-06 提示，页面不得崩溃。

#### 用户故事与验收场景

1. **作为管理员**，我在"系统管理"里给一个新角色分配 `agent:list`，把该角色分配给用户甲；甲登录后能在侧边栏看到"Agent 管理"并查看列表与详情，但看到不到"新建"按钮，直接调用 `POST /api/v1/agents` 返回业务码 403。
2. **作为运营人员（operator）**，我能正常使用 Agent、模型、供应商、Prompt、知识库、工具的全部业务功能，但进入用户/角色/权限管理页面时只能查看，没有新建、删除、分配角色/权限的按钮。
3. **作为普通用户**，如果我的角色没有任何权限，我登录后仍能看到工作台，侧边栏只显示不受控的菜单（对话日志、数据统计、API 密钥等），直接访问 `/agents` 看到"无权限访问"。
4. **作为管理员**，我收回用户甲的 `agent:list` 权限后，甲**不需要重新登录**，下一次请求即被拒绝（403），刷新页面后菜单立即消失。
5. **权限校验必须先于业务**：用户甲没有 `user:delete`，调用 `DELETE /api/v1/users/2` 返回 403 且用户 2 未被删除。

### 5.5 智能助手（后续迭代规划，本期不实现）

> 本节仅登记需求方向，用于后续迭代立项；**不纳入本期开发与验收范围**。

- **定位**：平台内的智能对话助手，用户从平台入口进入，用自然语言提问，由平台中已配置的模型（可结合知识库 / Agent）作答，帮助用户完成平台使用答疑与业务问题解答。
- **规划能力（待后续细化确认）**：
  - 平台内入口（侧边栏或悬浮入口）；
  - 对话窗口：发送消息、多轮对话、流式输出、会话历史；
  - 模型与知识库绑定：选择平台已配置的模型/供应商及可选知识库；
  - 权限：接入本期 RBAC 体系，新增对应权限编码（如 `assistant:use`）并纳入菜单/接口权限控制；
  - 对话记录持久化与用量统计。
- **待后续确认事项**：具体交互形态与入口位置；是否需要多轮会话持久化；调用模型的后端接入方式；面向对象的范围（平台操作人员还是终端用户）。
- **本期边界**：不产出任何代码、接口与数据表；后续迭代按本 PRD 的权限编码规范单独立项评审。

---

## 6. 数据需求

### 6.1 数据表变更

| 表 | 变更 |
|---|---|
| `users` / `roles` / `permissions` / `user_roles` / `role_permissions` | **无结构变更** |
| 其他业务表（供应商、模型、Prompt 及版本、知识库/文档/分段、工具、Agent 及版本） | 无结构变更 |

### 6.2 初始化与升级数据

- `permissions` 表需存在 4.4 列出的 48 条权限记录（42 个动作级 + 6 个通配）。
- `role_permissions` 按 4.5 默认角色权限初始化。
- 对已有数据库的升级：幂等补齐缺失权限记录与默认授权；重复执行不产生重复数据。
- 初始超级管理员账号 `admin` / `123456` 保持不变。

### 6.3 权限编码引用一致性

- 后端所有 `require_permission(...)` 使用的权限编码必须存在于 4.4 权限清单中；前端所有权限判断使用的编码也必须在清单内（由自动化测试/检查保证）。

---

## 7. 接口需求

### 7.1 接口契约变更

- **既有接口**：除 `/users/me` 外，所有接口的路径、请求参数与响应体结构保持不变（仅新增权限校验）。
- **`GET /api/v1/users/me`**：仅需登录。响应 `data` 结构扩展为：

```json
{
  "code": 200,
  "message": "success",
  "data": {
    "id": 1,
    "username": "admin",
    "email": "admin@example.com",
    "is_active": true,
    "is_superuser": true,
    "roles": [
      { "id": 1, "code": "admin", "name": "管理员" }
    ],
    "permissions": ["agent:list", "agent:create", "user:list", "..."]
  }
}
```

- 字段说明：
  - `is_superuser`：是否超级管理员，`true` 时前端视为拥有全部权限；
  - `roles`：用户关联的角色简要信息（`id`、`code`、`name`）；
  - `permissions`：用户所有角色关联权限编码的去重并集（按字典序排序），超级管理员同样返回其角色权限并集，不返回伪编码 `*`。

### 7.2 错误码约定

| 业务码 `code` | 含义 | 触发场景 | 前端处理 |
|---|---|---|---|
| `401` | 未登录 / 认证失败 | 无 token、token 无效或过期、用户不存在、用户已禁用 | 清除登录态，跳转 `/login` |
| `403` | 无权限 | 已登录但缺少所需权限编码 | 提示"无权限执行此操作"，保留登录态 |
| `10001` | 验证码不存在或已过期 | 验证码校验 | 前端重新获取验证码 |
| `10002` / `10003` / `10004` | 用户不存在 / 密码错误 / 用户已被禁用 | 登录接口（保持现状） | 登录页提示 |
| 其他既有业务码 | 保持现状 | 保持现状 | 保持现状 |

> 注：`10001`（验证码不存在或已过期）为验证码模块业务码；`10002` 在验证码模块表示"验证码错误"、在登录模块表示"用户不存在"，为既有代码复用，本期不调整。
>
> 响应保持 HTTP 200 + 响应体业务码的既有约定；"HTTP 状态码 401/403" 如出现，前端同样按上表处理。

### 7.3 接口权限映射表

> 路径均省略统一前缀 `/api/v1`。除下表外的所有 `/api/v1` 路由（当前不存在）后续新增时必须声明权限。

**公开接口（无需登录与权限）**

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| GET | `/health`（无 `/api/v1` 前缀） | 健康检查 | 公开 |
| POST | `/auth/login` | 用户登录 | 公开 |
| GET | `/captcha` | 获取验证码 | 公开 |
| POST | `/captcha` | 验证验证码 | 公开 |

**仅需登录**

| 方法 | 路径 | 说明 | 权限 |
|---|---|---|---|
| GET | `/users/me` | 获取当前登录用户信息（含角色与权限） | 仅登录 |

**Agent（前缀 `/agents`，10 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
|---|---|---|---|
| POST | `/agents` | 创建 Agent | `agent:create` |
| GET | `/agents` | Agent 列表 | `agent:list` |
| GET | `/agents/{agent_id}` | Agent 详情 | `agent:list` |
| PUT | `/agents/{agent_id}` | 更新 Agent | `agent:update` |
| DELETE | `/agents/{agent_id}` | 删除 Agent | `agent:delete` |
| POST | `/agents/{agent_id}/start` | 启动 Agent | `agent:update` |
| POST | `/agents/{agent_id}/stop` | 停止 Agent | `agent:update` |
| POST | `/agents/{agent_id}/publish` | 发布版本 | `agent:publish` |
| GET | `/agents/{agent_id}/versions` | 版本列表 | `agent:list` |
| POST | `/agents/{agent_id}/rollback` | 回滚版本 | `agent:publish` |

**模型供应商（前缀 `/providers`，6 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
|---|---|---|---|
| POST | `/providers` | 创建供应商 | `provider:create` |
| GET | `/providers` | 供应商列表 | `provider:list` |
| GET | `/providers/{provider_id}` | 供应商详情 | `provider:list` |
| PUT | `/providers/{provider_id}` | 更新供应商 | `provider:update` |
| DELETE | `/providers/{provider_id}` | 删除供应商 | `provider:delete` |
| POST | `/providers/{provider_id}/test` | 测试连接 | `provider:test` |

**模型（前缀 `/models`，5 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
|---|---|---|---|
| POST | `/models` | 添加模型 | `model:create` |
| GET | `/models` | 模型列表 | `model:list` |
| GET | `/models/{model_id}` | 模型详情 | `model:list` |
| PUT | `/models/{model_id}` | 更新模型 | `model:update` |
| DELETE | `/models/{model_id}` | 删除模型 | `model:delete` |

**Prompt（前缀 `/prompts`，8 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
|---|---|---|---|
| POST | `/prompts` | 创建 Prompt | `prompt:create` |
| GET | `/prompts` | Prompt 列表 | `prompt:list` |
| GET | `/prompts/{prompt_id}` | Prompt 详情 | `prompt:list` |
| PUT | `/prompts/{prompt_id}` | 更新 Prompt | `prompt:update` |
| DELETE | `/prompts/{prompt_id}` | 删除 Prompt | `prompt:delete` |
| POST | `/prompts/{prompt_id}/publish` | 发布新版本 | `prompt:publish` |
| GET | `/prompts/{prompt_id}/versions` | 版本列表 | `prompt:list` |
| POST | `/prompts/{prompt_id}/rollback` | 回滚版本 | `prompt:publish` |

**知识库（前缀 `/knowledge-bases`，15 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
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

**工具（前缀 `/tools`，8 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
|---|---|---|---|
| POST | `/tools` | 注册工具 | `tool:create` |
| GET | `/tools` | 工具列表 | `tool:list` |
| GET | `/tools/{tool_id}` | 工具详情 | `tool:list` |
| PUT | `/tools/{tool_id}` | 更新工具 | `tool:update` |
| DELETE | `/tools/{tool_id}` | 删除工具 | `tool:delete` |
| POST | `/tools/{tool_id}/enable` | 启用工具 | `tool:update` |
| POST | `/tools/{tool_id}/disable` | 禁用工具 | `tool:update` |
| POST | `/tools/{tool_id}/test` | 测试工具 | `tool:test` |

**用户（前缀 `/users`，除 `/users/me` 外 7 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
|---|---|---|---|
| POST | `/users` | 创建用户 | `user:create` |
| GET | `/users/search` | 分页搜索用户 | `user:list` |
| GET | `/users/{user_id}` | 用户详情（含角色） | `user:list` |
| GET | `/users` | 用户列表 | `user:list` |
| PUT | `/users/{user_id}/roles` | 给用户分配角色 | `user:assign` |
| GET | `/users/{user_id}/roles` | 查看用户的角色列表 | `user:list` |
| DELETE | `/users/{user_id}` | 删除用户 | `user:delete` |

**角色（前缀 `/roles`，7 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
|---|---|---|---|
| GET | `/roles/search` | 分页搜索角色 | `role:list` |
| POST | `/roles` | 创建角色 | `role:create` |
| GET | `/roles/{role_id}` | 角色详情（含权限） | `role:list` |
| GET | `/roles/` | 角色列表 | `role:list` |
| PUT | `/roles/{role_id}` | 更新角色 | `role:update` |
| DELETE | `/roles/{role_id}` | 删除角色 | `role:delete` |
| PUT | `/roles/{role_id}/permissions` | 给角色分配权限 | `role:assign` |

**权限（前缀 `/permissions`，6 个接口）**

| 方法 | 路径 | 说明 | 权限编码 |
|---|---|---|---|
| GET | `/permissions/search` | 分页搜索权限 | `permission:list` |
| GET | `/permissions/{permission_id}` | 权限详情 | `permission:list` |
| GET | `/permissions/` | 获取所有权限列表 | `permission:list` |
| POST | `/permissions` | 创建权限 | `permission:create` |
| PUT | `/permissions/{permission_id}` | 更新权限 | `permission:update` |
| DELETE | `/permissions/{permission_id}` | 删除权限 | `permission:delete` |

**汇总**：现有 `/api/v1` 路由共 76 个 = 公开 3 个（登录、验证码 2 个，`/health` 不在 `/api/v1` 前缀下）+ 仅需登录 1 个（`/users/me`）+ 需权限 72 个（Agent 10 + 供应商 6 + 模型 5 + Prompt 8 + 知识库 15 + 工具 8 + 用户 7 + 角色 7 + 权限 6 = 72）。

> 注：本表接口数量以文档编写时的代码为准（2026-12-18）。后续新增接口必须纳入本表并声明权限。

---

## 8. 非功能需求

| 编号 | 类别 | 要求 |
|---|---|---|
| NFR-01 | 安全 | 授权为最终防线：前端隐藏按钮不等于安全，所有受保护接口必须在服务端校验；权限校验先于业务处理，越权请求不泄露任何业务数据；用户禁用后下一个请求即被拒绝（401）。 |
| NFR-02 | 安全 | 权限判断实时读取数据库，不依赖 JWT 内声明的权限；调整权限立即生效。 |
| NFR-03 | 性能 | 单次请求的权限校验额外数据库查询不超过 2 次；不引入缓存等额外基础设施。 |
| NFR-04 | 兼容性 | 既有接口契约兼容（除 `/users/me` 的向后兼容字段扩展）；兼容本地 SQLite 与可选 MySQL；既有数据升级不丢失用户手动配置的权限。 |
| NFR-05 | 可维护性 | 权限编码集中定义与校验，路由覆盖由自动化测试兜底；新增接口漏声明权限时测试失败。 |
| NFR-06 | 可观测性 | 403 拒绝记录 warning 日志（用户、权限编码、请求方法与路径）。 |
| NFR-07 | 质量 | 后端：本期新增的权限相关测试全部通过且不依赖外部服务（可用临时 SQLite / fakeredis / 依赖覆盖）；既有历史失败用例见 2.4 B-02，不纳入本期验收。前端：本期修改/新增的文件不引入新的 TypeScript 与 ESLint 错误；全量既有历史错误不全量清零（见 2.4 B-01）。 |

---

## 9. 验收标准（Definition of Done）

### 9.1 后端

| 编号 | 验收标准 |
|---|---|
| AC-BE-01 | 未登录（无 token / 无效 token / 过期 token）访问任意受保护接口，返回业务码 `401`。 |
| AC-BE-02 | 已登录但缺少所需权限时访问接口，返回业务码 `403`，`message` 为"无权限执行此操作"，且业务数据未被读取或修改。 |
| AC-BE-03 | `is_superuser=true` 的用户访问任意受保护接口均放行。 |
| AC-BE-04 | 权限精确匹配生效；拥有 `模块:*` 通配编码时可访问该模块全部动作接口；拥有其他模块权限不越权。 |
| AC-BE-05 | 修改用户的角色、或修改角色的权限后，该用户无需重新登录，下一次请求即按新权限判定。 |
| AC-BE-06 | 公开接口（登录、验证码 GET/POST、`/health`）无需登录即可访问。 |
| AC-BE-07 | `GET /api/v1/users/me` 返回 `roles`、`permissions`、`is_superuser` 字段，结构与 7.1 一致；仅需登录即可访问。 |
| AC-BE-08 | **路由覆盖自动化测试**：扫描全部 `/api/v1` 路由，除公开白名单和 `/users/me` 外，每个路由都声明了权限；存在未声明权限的路由时测试失败。 |
| AC-BE-09 | **权限编码一致性测试**：所有接口声明的权限编码都存在于权限清单（4.4）中。 |
| AC-BE-10 | 初始化/升级脚本可重复执行且幂等（覆盖 `init_data.py` 与 `bootstrap_db.py` 两个入口，以及已有库缺 `alembic_version` 表分支）：权限记录无重复、`admin` 拥有全部权限、`operator` 拥有 4.5 默认权限、自定义角色及手动添加的额外权限不被改。 |
| AC-BE-11 | 本期新增的权限校验测试全部通过（不依赖外部 MinIO 等环境），覆盖 AC-BE-01～AC-BE-10 所述场景；既有测试除 2.4 B-02 列出的历史失败项外通过。 |
| AC-BE-12 | 7.3 映射表中 72 个需权限接口的权限编码与文档一致（可用接口权限导出或测试逐项核对）。 |

### 9.2 前端

| 编号 | 验收标准 |
|---|---|
| AC-FE-01 | 侧边栏菜单按表 1 显示/隐藏（本期"系统管理"分组因含不受控菜单项始终可见）。 |
| AC-FE-02 | 无权限直接访问表 2 中页面路由时，页面展示"无权限访问"提示，不跳转登录页、不退出登录；表 2 中以 `+` 连接的权限须同时具备。 |
| AC-FE-03 | 无权限的操作按钮按表 3（含跨模块依赖权限）隐藏（删除类必须隐藏）；`hasPermission` 支持超级管理员、精确编码、`模块:*` 三种放行规则。 |
| AC-FE-04 | 接口返回业务码 `401` 时清除登录态并跳转 `/login`；返回 `403` 时提示"无权限执行此操作"，保留登录态。 |
| AC-FE-05 | 刷新页面后仍能正确恢复用户权限并按权限展示菜单与按钮；Mock 模式下按超级管理员展示全部功能。 |
| AC-FE-06 | 本期修改/新增的前端文件不引入新的 TypeScript 类型错误与 ESLint 错误（全量 build/lint 的既有历史错误见 2.4 B-01，不作为本期门槛）。 |

### 9.3 回归

| 编号 | 验收标准 |
|---|---|
| AC-REG-01 | 原有登录、验证码、用户/角色/权限管理、Agent/模型/供应商/Prompt/知识库/工具业务功能在拥有对应权限时行为与 V1 一致。 |
| AC-REG-02 | 默认超级管理员 `admin / 123456` 登录后可访问全部功能。 |
| AC-REG-03 | 工作台、对话日志、数据统计、系统扩展页面（本期不受控）保持现有行为不变（不新增权限门槛）；其既有接口/类型缺失问题不在本期修复范围（见 2.4 B-03）。 |

---

## 10. 里程碑与交付物

| 阶段 | 内容 |
|---|---|
| M1 后端 | 权限校验依赖、`/users/me` 扩展、72 个接口权限声明、权限种子与升级脚本、后端自动化测试 |
| M2 前端 | 登录态权限加载、`hasPermission`、菜单/路由/按钮权限控制、401/403 统一处理、无权限提示页 |
| M3 联调与回归 | 全量用例回归、前后端联调、文档更新 |

**文档交付物**：`docs/prd/PROJECT_SPEC_V3.md`（本文件）、审查记录（`docs/prd/PROJECT_SPEC_V3_REVIEW.md`）。

---

## 11. 风险、约束与待确认项

| 类型 | 说明 | 应对 |
|---|---|---|
| 风险 | 现有接口数量多（72 个需权限接口），逐个声明可能遗漏 | 自动化测试扫描路由，未声明权限即失败（AC-BE-08） |
| 风险 | 前端权限判断与后端匹配规则不一致，导致"看得到但点不了/看不到却能调" | 4.3 匹配规则前后端统一实现，并用同一组用例验证 |
| 约束 | 响应遵循既有 `BizException` 约定（HTTP 200 + 业务码），不改为 HTTP 403 | 前端 `apiClient` 按业务码分流处理 401/403（FR-FE-06） |
| 约束 | 对话日志、数据统计、系统扩展等前端页面后端尚未实现 | 明确列为本期不受控范围（O-5） |
| 约束 | 既有基线非绿：前端 build/lint 历史错误、后端 `test_file_uploader` / `test_jwt::test_my_token` 既有失败 | 明确排除在本期验收之外（2.4），本期改动不新增错误 |
| 待确认 | 智能助手的具体形态、入口与范围 | 后续迭代单独立项确认（5.5） |

---

## 12. 附录

### 12.1 开发约定与规范

#### 后端开发规范

**新增业务模块的标准步骤**：
1. 在 `src/modules/` 下创建模块目录
2. 创建 `model.py`（继承 `BaseModel`）
3. 创建 `schema.py`（Pydantic: XxxCreate, XxxUpdate, XxxRead）
4. 创建 `repository.py`（继承 `BaseRepository[Model]`，定义 `SEARCH_FIELDS`）
5. 创建 `service.py`（注入 Repository，实现业务逻辑）
6. 创建 `api.py`（定义路由，通过 `Depends` 注入 Service）
7. 在 `src/main.py` 中注册路由：`app.include_router(router, prefix="/api/v1")`
8. 在 `alembic/env.py` 中导入新模型
9. 执行 `alembic revision --autogenerate -m "xxx"` + `alembic upgrade head`

**API 响应格式**（统一）：

```json
{ "code": 200, "message": "success", "data": { ... } }
```

**分页响应**：

```json
{ "code": 200, "message": "success", "data": { "items": [...], "total": 100, "page": 1, "page_size": 20 } }
```

**业务异常**：

```python
raise BizException(code=10001, message="验证码不存在或已过期")
# 返回 HTTP 200，body: {"code": 10001, "message": "...", "data": null}
```

#### 前端开发规范

**新增页面的标准步骤**：
1. 在 `app/src/pages/<module>/` 下创建页面组件
2. 在 `index.ts` 中导出
3. 在 `App.tsx` 中添加路由
4. 在 `DashboardLayout.tsx` 中添加导航菜单项（如需要）

**新增服务接口的标准步骤**：
1. 在 `services/types/<module>.ts` 中定义类型
2. 在 `services/mock/<module>.ts` 中实现 Mock 版本
3. 在 `services/api/<module>.ts` 中实现 API 版本
4. 在 `services/<module>.ts` 中做 Mock/API 切换导出

**文件命名**：页面组件 PascalCase（`AgentList.tsx`）、服务文件 camelCase（`agent.ts`）、类型文件 camelCase（`agent.ts`）。
**路径别名**：`@/` 映射到 `app/src/`。

### 12.2 环境搭建

本地免 Docker 一键启动：

```bash
# Windows 双击 start.bat，或手动执行：
# 后端
uvicorn src.main:app --port 8080 --reload
# 前端
cd app && npm run dev
```

可选基础设施（MySQL/Redis/MinIO，仅当需要真实服务时）：

```bash
docker compose -f docker/docker-compose.yaml up -d
```

健康检查：
- 后端：`GET http://localhost:8080/health`
- 前端：浏览器访问 `http://localhost:5173`

### 12.3 关键依赖清单

**后端（Python）**：

| 包 | 用途 |
|---|---|
| fastapi / uvicorn | Web 框架 / ASGI 服务器 |
| sqlalchemy / aiosqlite | 异步 ORM / SQLite 异步驱动 |
| asyncmy | MySQL 异步驱动（可选） |
| alembic | 数据库迁移 |
| pydantic / pydantic-settings | 数据校验 / 配置管理 |
| fakeredis / redis | 缓存（本地内存实现 / 真实 Redis） |
| minio | 对象存储客户端 |
| PyJWT | JWT 编解码 |
| bcrypt | 密码加密 |
| captcha + pillow | 图片验证码生成 |
| loguru | 日志 |

**前端（Node.js）**：

| 包 | 用途 |
|---|---|
| react / react-dom | UI 框架 |
| react-router-dom | 路由 |
| radix-ui | 无样式 UI 原语（Shadcn 底层） |
| tailwindcss | 原子 CSS |
| lucide-react | 图标库 |
| class-variance-authority + clsx + tailwind-merge | 样式工具 |
| vite | 构建工具 |
| typescript | 类型系统 |

### 12.4 参考文档

- `docs/PROJECT_SPEC.md`：V1 项目说明书（本 PRD 的架构背景来源）
- `docs/prd/PROJECT_SPEC_V2.md`：V2 增量 PRD（本 PRD 的 RBAC 需求来源）
- `docs/prd/PROJECT_SPEC_V2_REVIEW.md`：V2 审查记录
- `app/docs/`：前端设计文档索引（`00-架构总览.md`、`01-工作台.md`、`02-Agent管理.md`、`03-模型管理.md`、`04-Prompt管理.md`、`05-知识库管理.md`、`06-工具管理.md`、`07-对话日志.md`、`08-数据统计.md`、`09-系统管理.md`、`10-API接口规范.md`）
- `docs/ui/`：前端 UI 原型

### 12.5 术语表

| 术语 | 释义 |
|---|---|
| RBAC | 基于角色的访问控制（Role-Based Access Control）：用户绑定角色，角色绑定权限 |
| 认证 | 确认用户身份，本平台指登录 |
| 授权 | 判断已登录用户是否有操作某资源的权限 |
| 权限编码 | `模块:动作` 格式的权限标识 |
| 模块通配 | `模块:*`，代表某模块下全部动作权限 |
| 超级管理员 | `is_superuser = true`，拥有全部权限 |
| 免 Docker | 本地开发无需 Docker，用 SQLite/fakeredis 内存实现替代 MySQL/Redis |
