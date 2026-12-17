# 模块计划书总览（docs/design/plans）

本目录基于 `docs/prd/PROJECT_SPEC_V2.md`（PRD V2.0）与现状基线 `docs/PROJECT_SPEC.md` 编写，按模块独立输出计划书。

- 架构（已确定）：前后端分离，非单体。前端 React 19 + TypeScript + Vite + Tailwind CSS + shadcn/Radix（PC Web，无移动端/小程序）；后端 Python 3.13 + FastAPI + SQLAlchemy 2.0 async + Pydantic v2。
- UI 设计：静态页面原型（HTML + CSS + JavaScript），沿用 `docs/ui/v1`～`v9` 原型；本期计划补充 `docs/ui/v0_login.html`（登录页）与 `docs/ui/v11_rbac_states.html`（RBAC 权限状态）。
- 数据库设计：每份计划书含概念模型（Mermaid 类图）与物理模型（Mermaid ER 模型）；本期不新增/修改表结构，工作台/对话日志/数据统计/系统扩展/智能助手的物理模型为后续迭代规划草案。
- 本目录**只含文档**，不含源码实现；计划书里的代码围栏仅用于 Mermaid 图。

## 1. 模块计划书清单（17 份，对应 PRD 4.1 模块总览）

| 模块 | 计划书 | PRD 对应 | 本期性质 |
|---|---|---|---|
| 工作台 | `dashboard-plan.md` | 4.1、O-5 | 本期不受控，保持现状＋后续规划 |
| 认证 | `auth-plan.md` | 4.2 | 保持现状＋401 响应归一化 |
| 验证码 | `captcha-plan.md` | 4.1、4.3.2 | 保持现状（公开接口） |
| 用户 | `user-plan.md` | 4.3.2、6.1 | 接入权限校验＋`/users/me` 扩展 |
| 角色 | `role-plan.md` | 4.3.2 | 接入权限校验 |
| 权限 | `permission-plan.md` | 3.4、4.3.2 | 接入权限校验＋编码一致性 |
| 模型供应商 | `provider-plan.md` | 4.3.2 | 接入权限校验 |
| 模型 | `model-plan.md` | 4.3.2 | 接入权限校验（含组合权限） |
| Prompt | `prompt-plan.md` | 4.3.2 | 接入权限校验 |
| 知识库 | `knowledge-plan.md` | 4.3.2 | 接入权限校验（上传文档升级） |
| 工具 | `tool-plan.md` | 4.3.2 | 接入权限校验 |
| Agent | `agent-plan.md` | 4.3.2 | 接入权限校验 |
| RBAC 授权 | `rbac-plan.md` | 3.3～3.5、4.3、6、7、8 | **本期核心**：公共权限基础设施 |
| 对话日志 | `conversation-plan.md` | O-5 | 本期不受控，保持现状＋后续规划 |
| 数据统计 | `analytics-plan.md` | O-5 | 本期不受控，保持现状＋后续规划 |
| 系统扩展 | `system-extensions-plan.md` | O-5 | 本期不受控，保持现状＋后续规划 |
| 智能助手 | `intelligent-assistant-plan.md` | 4.4、O-4 | 后续迭代规划，本期不实现 |

## 2. 任务归属与推荐执行顺序

**职责划分（避免重复实施）**
- 公共基础设施（权限编码与种子、401 归一化与 `require_permission`、前端权限上下文/`hasPermission`/401-403 分流、路由覆盖与编码一致性测试、侧边栏菜单/路由守卫/无权限页与 RBAC 状态原型）：**`rbac-plan.md`**。
- 各模块 72 个接口的 `require_permission` 声明与各业务页面按钮权限：**各模块计划**（user/role/permission/provider/model/prompt/knowledge/tool/agent-plan.md）。
- `/users/me` 扩展：**`user-plan.md` Task 2**（`rbac-plan.md` Task 3 仅验收，不重复实现）。
- 各模块既有业务行为的验证测试：记录现状，不在本期修复既有缺陷（本期范围 S-1～S-6；PRD O-8）。
- 不受控页面（工作台/对话日志/数据统计/系统扩展）：不纳入权限控制、不修复既有接口缺失；智能助手仅登记规划。
- 已知现状：本地 SQLite 未启用 `PRAGMA foreign_keys=ON`，数据库外键级联/置空在本地不生效；知识库/Agent 删除经 ORM cascade 生效。相关计划已按现状调整验证预期（记录、不修复；见各计划 Global Constraints 与 3.3 说明）。
- model/provider/tool 等模块的既有业务校验（唯一性、删除级联等）在各模块 Review Focus 中列为验证项，仅验证记录、不修复。

**推荐执行顺序**
1. `rbac-plan.md` Task 1（权限定义与幂等种子升级）、Task 2（`require_permission` 与 401 归一化）。
2. `user-plan.md` Task 2（`/users/me` 扩展）＋ `rbac-plan.md` Task 5（前端权限上下文与 401/403）。
3. 9 个模块计划 Task 1（接口权限声明，共 72 个接口）→ `rbac-plan.md` Task 4（路由覆盖与编码一致性测试转绿）。
4. 9 个模块计划的前端按钮权限任务 ＋ `rbac-plan.md` Task 6（公共菜单/路由守卫/无权限页/`docs/ui/v11_rbac_states.html`）。
5. `rbac-plan.md` Task 7 与各模块的回归任务；`auth-plan.md`、`captcha-plan.md` 回归；不受控模块（dashboard/conversation/analytics/system-extensions）现状核对。
6. 智能助手按 `intelligent-assistant-plan.md` 仅作后续迭代参考，本期不执行。

## 3. 共用测试文件归属

| 测试文件 | 归属 |
|---|---|
| `test/test_permission_seed.py` | `rbac-plan.md` Task 1 |
| `test/test_rbac_permissions.py` | `rbac-plan.md` Task 2 |
| `test/test_route_permission_coverage.py` | `rbac-plan.md` Task 4（共用覆盖测试） |
| `test/test_users_me.py` | `user-plan.md` Task 2 |
| `test/test_auth_login.py` | `auth-plan.md` Task 2 主责（登录/登录态验证）；`captcha-plan.md` Task 2 追加验证码集成用例，不重复创建 |
| 各模块权限测试（`test_<module>_permissions.py`）及既有行为验证测试 | 对应模块计划 |

**原型产物归属**

| 原型文件 | 归属 |
|---|---|
| `docs/ui/v0_login.html` | `auth-plan.md` Task 3 唯一创建；`captcha-plan.md` Task 3 仅核对验证码区域 |
| `docs/ui/v11_rbac_states.html` | `rbac-plan.md` Task 6 创建 |
| `docs/ui/v10_assistant.html` | `intelligent-assistant-plan.md` Task 3（后续迭代，本期不执行） |

> 既有测试历史失败项（PRD 4.5 B-02：`test_file_uploader.py::test_upload`、`test_jwt.py::test_my_token`）不纳入本期验收；`test_rbac_permissions.py` 的查询次数断言对应 PRD NFR-03（单次权限校验额外查询 ≤ 2 次：复用 `get_current_user` 的 selectin 预加载，角色查询 + 权限查询共 2 条，不新增聚合查询、不随角色数量增长）。

## 4. PRD 验收标准对照

| PRD 验收标准 | 主要对应计划 |
|---|---|
| AC-BE-01、AC-BE-02、AC-BE-03、AC-BE-04、AC-BE-05、AC-BE-06、AC-BE-08、AC-BE-09、AC-BE-11、AC-BE-12 | `rbac-plan.md` Task 2、Task 4、Task 7（结合各模块 Task 1） |
| AC-BE-07 | `user-plan.md` Task 2 + `rbac-plan.md` Task 3 |
| AC-BE-10 | `rbac-plan.md` Task 1 |
| AC-FE-01、AC-FE-02、AC-FE-04、AC-FE-05、AC-FE-06 | `rbac-plan.md` Task 5、Task 6 |
| AC-FE-03（按钮/组合权限） | 各模块计划的 Task 2/3 + `rbac-plan.md` Task 5/6 |
| AC-REG-01、AC-REG-02 | 各模块回归任务 + `rbac-plan.md` Task 7 |
| AC-REG-03 | `dashboard-plan.md`、`conversation-plan.md`、`analytics-plan.md`、`system-extensions-plan.md` |

## 5. 待用户确认事项（评审汇总）

以下为评审阶段识别、计划书已按 PRD 与代码现状先行统一的默认决定，请业务方确认：

1. **不受控/后续模块的处理**：工作台、对话日志、数据统计、系统扩展按 PRD O-5 仅保持现状（不做权限控制、不修复既有接口缺失）；智能助手按 PRD O-4 仅登记规划。确认是否以 PRD V2 的 RBAC 迭代范围为准。
2. **不附带修复既有业务缺陷**：各模块计划中的既有业务行为（版本发布/回滚 `is_current` 唯一性、分配权限对不存在权限 ID 的处理、权限编码唯一性、知识库级联删除等）仅编写验证测试并记录现状，不在本期修复；发现缺陷另立单处理。
3. **模型创建按钮组合权限**：`/models/create` 及列表页“添加模型”按钮统一需 `model:create` + `provider:list`（缺任一隐藏/无权限页），与 PRD 4.3.3 跨模块依赖注释一致。
4. **UI 静态原型范围**：复用现有 `docs/ui/v1`～`v9` 原型，本期计划新增 `docs/ui/v0_login.html`（登录页）与 `docs/ui/v11_rbac_states.html`（RBAC 权限状态增量原型）；智能助手后续迭代计划新增 `docs/ui/v10_assistant.html`。
5. **验证码一次性失效**：现状 `CaptchaService.verify_captcha` 校验成功后即删除 Redis key（一次性失效），本期保持现状并在测试中固定该行为；PRD 未要求改动。
6. **推送目标**：按 `CLAUDE.md` 的 `rongchuang-review-commit-push`，推送 `git@gitee.com:hu-heng11/huh.git` 的 `master` 分支（本地 `origin` 仍指向原仓库，推送使用显式 URL，不改动 `origin`）。
7. **验证码错误业务码**：现状验证码不存在/过期返回 `10001`、验证码错误返回 `10002`（与登录“用户不存在”的 `10002` 相同，依赖 message 文案区分）；PRD 未要求修改，本期保持现状，如需调整另立单处理。
8. **SQLite 外键未启用**：`src/infra/database.py` 未设置 `PRAGMA foreign_keys=ON`，依赖数据库外键的级联/置空在本地 SQLite 不生效（既有现状）；本期不修复，验证测试按现状记录（ER 图外键语义为 MySQL/启用外键时的设计标准）。
