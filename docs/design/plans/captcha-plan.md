# 验证码模块实施计划（captcha-plan）

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 保持现有图形验证码能力（获取/校验、Redis 存储、5 分钟有效）并确保其作为公开接口与登录流程、RBAC 白名单一致，不引入回归。

**Architecture:** 前后端分离。后端 `captcha` 模块由 `api.py` → `CaptchaService` → Redis 客户端组成：`GET /api/v1/captcha` 生成 4 位随机字符与 UUID key，存入 Redis（`captcha:{uuid}` → code，TTL 5 分钟）并返回 base64 图片；`POST /api/v1/captcha` 校验验证码；`AuthService.login` 通过 `CaptchaService.verify_captcha` 复用校验逻辑。前端登录页负责展示与刷新验证码。

**Tech Stack:** 前端 React 19 + TypeScript + Vite（PC Web）；后端 Python 3.13 + FastAPI + Pydantic v2；Redis 客户端（本地开发为 fakeredis，内存实现，接口与 Redis 一致）；`captcha` 库 + Pillow 生成图片。

**Spec:** `docs/prd/PROJECT_SPEC_V2.md`（4.1 模块总览、4.2 FR-AUTH-01/04、4.3.2 公开接口、8.3 回归）；现状基线 `docs/PROJECT_SPEC.md` 3.5 验证码。

## Global Constraints

- 验证码接口为**公开接口**：`GET /api/v1/captcha`、`POST /api/v1/captcha` 无需登录与权限；`GET /health`、`POST /api/v1/auth/login` 同为公开白名单。
- 验证码规则保持现状：4 位随机字符 + UUID `key`；Redis 键 `captcha:{uuid}` → code，5 分钟过期。
- 统一响应格式 `ResponseSchema`：`GET` 返回 `{key, image(base64)}`；`POST` 接收 `{key, code}` 返回布尔值；业务错误沿用 `BizException`。
- 不新增验证码相关的数据库表；不修改现有表结构。
- 本计划仅输出文档，不编写源码；实现阶段遵循现有模块分层与类型提示规范。
- 提交与推送按 `CLAUDE.md` 的 `rongchuang-review-commit-push` 流程，commit message 由用户指定，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master`。

- 权限校验性能（PRD NFR-03）：单次请求的权限校验额外数据库查询不超过 2 次，不引入缓存（公共实现与验证见 `rbac-plan.md`）。

## Review Focus

1. **未登录调用验证码接口**：`GET /api/v1/captcha` 与 `POST /api/v1/captcha` 必须成功（不返回 401），不能因为接入 RBAC 权限校验而被误拦截。
2. **验证码过期或不存在**：5 分钟后（或 key 不存在）校验应失败并返回明确业务错误，登录流程据此拒绝签发 token。
3. **验证码一次性失效**：现有 `CaptchaService.verify_captcha` 校验成功后会删除 Redis key（即校验成功即失效，需重新获取）；本期保持现状并在测试中固定该行为，如需改为可重复校验须另行确认。
4. **大小写/空格输入**：验证码校验对明显格式错误输入应安全返回失败而非 500。
5. **登录页验证码刷新**：点击验证码图片重新获取新 key 与图片，提交登录时使用最新 key/code。

---

## 1. 架构设计

### 1.1 现状与本期范围

现状：后端 `src/modules/captcha/`（`api.py`、`service.py`、`schema.py`）与 `src/infra/redis_cache.py` 已实现获取/校验验证码；`src/modules/auth/service.py` 的 `AuthService.login` 在密码校验前调用 `CaptchaService.verify_captcha`；前端 `apiAuthService.getCaptcha()` 在登录页加载时调用 `GET /captcha`。

本期范围（PRD）：无功能新增。仅确认验证码接口位于 RBAC 公开白名单（FR-AUTH-04、4.3.2）并补充回归测试；保持验证码校验规则与现有登录流程一致。

### 1.2 分层与组件

| 层次 | 组件 | 职责 | 文件位置 |
|---|---|---|---|
| 后端-路由 | 验证码路由 | `GET /captcha` 获取验证码；`POST /captcha` 校验验证码；公开路由 | `src/modules/captcha/api.py` |
| 后端-服务 | `CaptchaService` | 生成 4 位随机字符 + UUID key、生成 base64 图片、写入 Redis（TTL 300s）、校验并消费验证码 | `src/modules/captcha/service.py` |
| 后端-Schema | `CaptchaRead` / `CaptchaVerifyRequest` | 响应 `{key, image}`；请求 `{key, code}` | `src/modules/captcha/schema.py` |
| 后端-缓存 | Redis 客户端 | fakeredis（本地）/ Redis（可选）；键 `captcha:{uuid}` | `src/infra/redis_cache.py` |
| 后端-登录集成 | `AuthService.login` | 登录第一步调用 `CaptchaService.verify_captcha` | `src/modules/auth/service.py` |
| 前端-登录页 | 验证码展示与刷新 | 加载时请求验证码、点击图片刷新、随登录表单提交 | `app/src/pages/Login.tsx`、`app/src/services/api/auth.ts`、`app/src/services/mock/auth.ts` |

### 1.3 接口与权限映射

| 方法 | 路径（省略 `/api/v1`） | 说明 | 权限 | 响应 data |
|---|---|---|---|---|
| GET | `/captcha` | 获取验证码 | 公开（无需登录与权限） | `{key: string, image: string(base64)}` |
| POST | `/captcha` | 验证验证码 | 公开（无需登录与权限） | `boolean`（校验是否通过） |

> 说明：登录接口 `POST /api/v1/auth/login` 内部也会调用验证码校验，但登录路由本身的公开白名单归 `auth-plan.md`；本模块的两个路由必须同时在路由覆盖测试的公开白名单中。

### 1.4 关键流程

1. **获取**：前端 `GET /api/v1/captcha` → `CaptchaService.create_captcha()` 生成 `uuid` 与 4 位随机字符 → 存入 Redis `captcha:{uuid}`（TTL 300 秒）→ 生成对应图片（base64）→ 返回 `{key: uuid, image}`。
2. **校验**：`POST /api/v1/captcha`（或登录时的 `AuthService.login`）→ 读取 Redis `captcha:{uuid}` 与提交 `code` 比较（忽略合理规范化，按现有实现）→ 一致则通过并消费/删除 key；否则返回失败/业务异常。
3. **登录集成**：`AuthService.login` 先执行验证码校验，未通过直接返回失败（不进入用户查询与密码校验）；通过后继续登录流程。
4. **无 Redis 依赖开发环境**：使用 `src/infra/redis_cache.py` 提供的 fakeredis 内存实现，接口与 Redis 保持一致。

---

## 2. UI 设计（静态页面原型）

### 2.1 页面与路由

| 页面 | 路由 | 说明 | 原型 |
|---|---|---|---|
| 登录页（验证码区域） | `/login` | 验证码输入框 + 图片 + 点击刷新；随登录请求提交 `captcha_key`、`captcha_code` | 现状 `app/src/pages/Login.tsx`；计划补充 `docs/ui/v0_login.html`（见 `auth-plan.md` Task 3） |

### 2.2 布局与组件

- **验证码区块**：4 位验证码输入框（限制 4 位）与验证码图片并排；图片尺寸 162×54（现有 `ImageCaptcha(width=162, height=54)`），可点击刷新；加载时显示占位/loading，失败时显示重试。
- **错误反馈**：验证码错误或过期时在表单项下方/全局提示错误信息，并自动刷新验证码、清空验证码输入。
- **可访问性**：验证码图片提供替代说明（aria-label）；提供刷新按钮的可点击区域。

### 2.3 交互与状态

- 页面加载时自动获取验证码；点击图片或“换一张”重新请求 `GET /api/v1/captcha`，用新 `key` 替换旧 key。
- 提交登录失败（验证码错误/过期）后：刷新验证码并保留用户名、清空验证码输入。
- 主动刷新验证码时建议等待旧请求取消或忽略过期响应，避免旧图覆盖新图（按前端现有实现核对）。
- 验证码输入框仅接受 4 位字符，超长截断；提交按钮在请求中禁用。

### 2.4 权限与访问

- 登录页公开，无需权限；验证码接口为公开白名单，不参与 RBAC 权限校验。
- 登录后不再使用验证码；无其他页面使用验证码。

---

## 3. 数据库设计

> 验证码模块**无关系型数据库表**，数据存储在 Redis（开发环境为 fakeredis 内存实现）。以下给出概念模型与键值存储结构。

### 3.1 概念模型（类图）

```mermaid
classDiagram
    class Captcha {
        +string key
        +string code
        +string image
        +datetime expires_at
    }

    class CaptchaService {
        +create_captcha() CaptchaRead
        +verify_captcha(req CaptchaVerifyRequest) bool
    }

    class CaptchaRead {
        <<response>>
        +string key
        +string image
    }

    class CaptchaVerifyRequest {
        <<request>>
        +string key
        +string code
    }

    class RedisStore {
        +set(key, value, ttl_seconds)
        +get(key)
        +delete(key)
    }

    CaptchaService ..> Captcha : 生成
    CaptchaService ..> RedisStore : 存储 captcha:{uuid}
    CaptchaService ..> CaptchaRead : 返回
    CaptchaService ..> CaptchaVerifyRequest : 校验入参
    Captcha "1" -- "1" RedisStore : 对应一条键值记录
```

### 3.2 物理模型（存储结构 / ER 视图）

验证码无关系表、无外键关系；物理存储为 Redis 键值结构：

| 存储 | Key 模式 | Value | 数据类型 | TTL | 说明 |
|---|---|---|---|---|---|
| Redis / fakeredis | `captcha:{uuid}` | 4 位验证码字符串（如 `A7K2`） | String | 300 秒 | UUID 由获取验证码接口生成并作为 `key` 返回前端 |

```mermaid
erDiagram
    CAPTCHA_ENTRY {
        string key PK "captcha:{uuid}"
        string code "4位随机字符"
        int ttl_seconds "300"
    }
```

### 3.3 数据规则与约束

- key 为服务端生成的 UUID，前端不可预测；value 为 4 位随机字符。
- TTL 300 秒（5 分钟）；过期后 Redis 自动删除，校验按“验证码不存在或已过期”处理。
- 现状：`CaptchaService.verify_captcha` 校验成功后删除 Redis key（一次性失效，需重新获取验证码）；本期保持现状，并在测试中固定该行为。
- 现状业务码：验证码不存在或已过期返回 `10001`；验证码错误返回 `10002`（与登录“用户不存在”的 `10002` 相同，依赖 message 文案区分）；PRD 未要求修改，本期保持现状，如需调整另立单处理。
- 无持久化表、无迁移脚本变更；不引入新的存储依赖（继续使用现有 `redis_cache`）。

---

## 4. 实施任务（TDD，小步提交）

### Task 1: 公开白名单与验证码路由回归测试

**Files:**
- Test: `test/test_captcha_public.py`（新增）
- Verify: `src/modules/captcha/api.py`、`src/modules/captcha/service.py`（不改业务逻辑）

**Interfaces:**
- Consumes: FastAPI 应用路由、`src/infra/redis_cache.py`（fakeredis）。
- Produces: 可重复、无外部 Redis 依赖的验证码测试；确认路由覆盖测试的公开白名单包含 `GET /api/v1/captcha`、`POST /api/v1/captcha`。

- [ ] Step 1: 编写测试：未登录调用 `GET /api/v1/captcha` 返回 `{code:200, data:{key, image}}` 且 `key` 非空、`image` 非空；未登录调用 `POST /api/v1/captcha` 不返回 401（按当前实现验证成功/失败语义）；同一 key 校验过期/不存在时返回失败。
- [ ] Step 2: 运行 `pytest test/test_captcha_public.py -v`，确认通过或暴露与 PRD 不符之处。
- [ ] Step 3: 仅当因接入 RBAC 公开白名单导致验证码接口被权限校验误拦截时做白名单适配；其他与 PRD 不符的既有行为记录为既有缺陷并另立单处理，**不在本期修复**，不改变验证码规则。
- [ ] Step 4: 运行 `pytest test/test_captcha_public.py -v` 确认通过；按用户指定的 commit message 提交。

### Task 2: 登录流程集成验证（与 auth 模块协同）

**Files:**
- Test: `test/test_auth_login.py`（`auth-plan.md` Task 2 创建，本计划 Task 2 追加验证码集成用例，不重复创建）
- Verify: `src/modules/auth/service.py`（`CaptchaService.verify_captcha` 调用顺序）

**Interfaces:**
- Consumes: `CaptchaService.verify_captcha`、`AuthService.login`。
- Produces: 登录必须验证码通过后才能校验用户/密码；验证码错误时不签发 token。

- [ ] Step 1: 编写测试：验证码错误时 `POST /api/v1/auth/login` 返回失败且无 `access_token`；验证码通过但密码错误返回 `10003`。
- [ ] Step 2: 运行测试确认既有行为（按现状固定）；若与预期不符，记录为既有缺陷并另立单处理，**不在本期修复**。
- [ ] Step 3: 运行测试通过后，按用户指定的 commit message 提交。

### Task 3: 前端登录页验证码交互与原型对齐

**Files:**
- Verify/Modify: `app/src/pages/Login.tsx`、`app/src/services/api/auth.ts`、`app/src/services/mock/auth.ts`
- Verify: `docs/ui/v0_login.html`（由 `auth-plan.md` Task 3 唯一创建，本计划仅核对验证码区域，不重复创建）

**Interfaces:**
- Consumes: `authService.getCaptcha()` → `{key, image}`；`authService.login({...captcha_key, captcha_code})`。
- Produces: 验证码加载/刷新/错误重置行为；原型包含验证码区块与刷新交互。

- [ ] Step 1: 核对前端：页面加载取验证码；点击刷新更新 key/image；登录失败后刷新验证码并清空输入（若缺失则补充）。
- [ ] Step 2: 手工验证：用错误验证码提交得到错误提示；用正确验证码 + 错误密码得到 10003；Mock 模式验证码行为可用。
- [ ] Step 3: 核对原型 `docs/ui/v0_login.html` 的验证码区块与交互说明一致。
- [ ] Step 4: 自查修改文件不引入新的 TypeScript/ESLint 错误；按用户指定的 commit message 提交。

### Task 4: 验证码模块回归与文档收尾

**Files:**
- Verify: `docs/prd/PROJECT_SPEC_V2.md` FR-AUTH-01/04、4.3.2 公开接口白名单

**Interfaces:**
- Consumes: Task 1～3 产出。
- Produces: 满足 AC-BE-06（公开接口无需登录即可访问）中验证码部分与 AC-REG-01 回归。

- [ ] Step 1: 运行 `pytest test/test_captcha_public.py -v` 确认通过。
- [ ] Step 2: 启动前后端，手工回归登录页验证码获取、刷新、校验失败与登录成功路径。
- [ ] Step 3: 按用户指定的 commit message 提交并推送。
