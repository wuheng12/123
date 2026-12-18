# 辰光 Agent · UI 原型设计说明（V3.0 全量版）

> 本文件描述 `docs/design/ui/` 下这套 HTML + CSS + JavaScript 原型的设计系统、页面清单与交互约定。
> 原型依据 `docs/prd/PROJECT_SPEC_V3.md` 与 `docs/design/plans/*.md` 设计，覆盖 15 个静态页面与对应高清 PNG。

---

## 1. 设计主题：Aurora Control Room（极夜控制台）

从「辰光 = 晨光」出发，视觉母题是**地平线上的第一道光**：

- **极夜导航轨**：深海军蓝侧边栏（`#06172B → #0B2949`）承担品牌与导航，带细网格与顶部极光晕染；
- **冰蓝画布**：主内容区以 `#F2F7FC` 冰蓝为底、26px 点阵网格作肌理，卡片为纯白；
- **光谱只出现在一处**：蓝→青渐变仅用于品牌标记、侧边栏激活指示条、主趋势线，不做大面积装饰性渐变；
- **数据仪表感**：核心指标用「遥测读数条」（一块面板、发丝线分隔四项读数 + 迷你趋势线）代替四张重复的 KPI 圆角卡片。

## 2. 设计令牌

### 2.1 颜色

| 角色 | 令牌 | 色值 | 说明 |
|---|---|---|---|
| 导航深色 | `--navy-950` / `--navy-900` / `--navy-800` | `#06172B` / `#081D36` / `#0B2949` | 侧边栏渐变 |
| 画布 | `--canvas` | `#F2F7FC` | 主背景（叠加点阵） |
| 表面 | `--surface` / `--surface-soft` | `#FFFFFF` / `#F7FBFF` | 面板、表头 |
| 主文字 | `--ink-900` / `--ink-800` / `--ink-700` | `#0F2238` / `#1C3350` / `#334B69` | 标题 / 正文 / 次级 |
| 辅助文字 | `--ink-500` / `--ink-400` | `#5B7190` / `#8AA0BA` | 说明、占位 |
| 发丝线 | `--line` / `--line-soft` / `--line-strong` | `#DCE7F3` / `#E9F1F9` / `#C2D5E9` | 面板边框、分隔 |
| 主色 | `--blue-600` / `--blue-700` / `--blue-500` | `#1E6FE0` / `#1659BD` / `#3B8BFF` | 主按钮、链接、激活 |
| 科技青 | `--sky-500` / `--sky-400` | `#0EA5E9` / `#38BDF8` | 图表第二序列、高亮 |
| 靛蓝 | `--indigo-500` | `#5B6EE8` | 图表第三序列 |
| 成功 | `--emerald-700` / `--emerald-600` / `--emerald-50` | `#0A7D5B` / `#0C9B70` / `#E6F7F1` | 「运行中 / 就绪 / 已完成」 |
| 警示 | `--amber-700` / `--amber-600` / `--amber-50` | `#A85F08` / `#D97706` / `#FFF5E5` | 「异常 / 待处理 / 确认删除」 |

> **无红色、无粉色**：破坏性操作与异常状态统一使用琥珀色系（`--amber-*`），主视觉仅使用蓝色家族（蓝 / 青 / 靛）与少量翡翠绿 / 琥珀作为语义色。

### 2.2 字体

| 角色 | 字族 | 用途 |
|---|---|---|
| 展示 / 数字 | **Space Grotesk**（400–700） | 页面标题、指标数值、品牌名 |
| 中文 / 正文 | **Noto Sans SC**（400–700） | 界面正文、表格、说明（回退 微软雅黑） |
| 代码 / 数据 | **JetBrains Mono**（400–600） | 模型标识、权限编码、ID、价格、图表刻度 |

字号：标题 28px / 面板标题 15.5px / 正文 14px / 表格 13.5px（紧凑表格 12.5px）/ 辅助说明 12px。行高 1.55–1.6。

### 2.3 版式与形状

| 元素 | 规格 |
|---|---|
| 侧边栏 | 252px 固定宽；折叠后 76px 仅保留图标 |
| 顶栏 | 64px 高，半透明毛玻璃（`backdrop-filter`），含面包屑 / 全局搜索（Ctrl/⌘ K）/ 环境胶囊 / 通知 / 用户菜单 |
| 内容区 | 最大 1500px，内边距 26px 32px |
| 面板圆角 | 14px；控件 10px；标签 / 筛选胶囊 999px |
| 阴影 | 蓝色调低对比：`0 14px 34px -22px rgba(16,50,92,.22)`，不使用灰色大阴影 |
| 状态胶囊 | 圆点 + 文字 + 浅色底，`ok` 绿 / `info` 蓝 / `warn` 琥珀 / `idle` 灰蓝 / `draft` 浅灰 |

## 3. 页面清单（15 个静态页面 + 15 张 PNG）

| # | 页面 | 文件 | 路由（PRD 参考） | 所需权限 | 对应截图 |
|---|---|---|---|---|---|
| 01 | 登录 | `login.html` | `/login` | 公开 | `screenshots/login.png` |
| 02 | 工作台 | `dashboard.html` | `/` | 仅登录 | `screenshots/dashboard.png` |
| 03 | Agent 管理 | `agents.html` | `/agents` | `agent:list` | `screenshots/agents.png` |
| 04 | 模型管理 | `models.html` | `/models` | `model:list` | `screenshots/models.png` |
| 05 | 模型供应商 | `providers.html` | `/models/providers` | `provider:list` | `screenshots/providers.png` |
| 06 | Prompt 管理 | `prompts.html` | `/prompts` | `prompt:list` | `screenshots/prompts.png` |
| 07 | 知识库 | `knowledge.html` | `/knowledge` | `knowledge:list` | `screenshots/knowledge.png` |
| 08 | 工具管理 | `tools.html` | `/tools` | `tool:list` | `screenshots/tools.png` |
| 09 | 对话日志 | `conversations.html` | `/conversations` | 仅登录（本期不受控） | `screenshots/conversations.png` |
| 10 | 数据统计 | `analytics.html` | `/analytics` | 仅登录（本期不受控） | `screenshots/analytics.png` |
| 11 | 用户管理 | `users.html` | `/system/users` | `user:list` | `screenshots/users.png` |
| 12 | 角色管理 | `roles.html` | `/system/roles` | `role:list` | `screenshots/roles.png` |
| 13 | 权限管理 | `permissions.html` | `/system/permissions` | `permission:list` | `screenshots/permissions.png` |
| 14 | RBAC 权限状态 | `rbac-states.html` | 原型态（PRD 5.4） | 仅登录 | `screenshots/rbac-states.png` |
| 15 | 智能助手（规划） | `assistant.html` | `/assistant`（规划） | 规划中 | `screenshots/assistant.png` |

> 说明：`providers.html` 为模型管理子页面（`models.html` 顶部标签可切换）；`rbac-states.html` 为权限状态演示页（身份切换 / 菜单显隐 / 按钮隐藏 / 无权限页 / 403 提示）；`assistant.html` 对应 PRD 5.5 的后续迭代规划，仅作原型构想。PRD 3.4.2 中的详情 / 创建 / 版本 / 测试子路由、`/profile`、`/settings` 与系统扩展 4 页未单独出静态页，以弹窗或页内演示呈现，本期原型聚焦各模块主列表页。

## 4. 文件结构

```
docs/design/ui/
├── ChenguangAgentDesign.md      # 本设计说明
├── README.md                    # 原型使用与截图说明
├── login.html                 ┐
├── dashboard.html             │
├── agents.html                │ 15 个静态页面：仅结构，无内联 <style> / <script>
├── ...                        │
├── assistant.html             ┘
├── assets/
│   ├── base.css                 # 设计令牌 + reset + 基础排版
│   ├── shell.css                # 侧边栏 / 顶栏 / 页面框架
│   ├── components.css           # 按钮、面板、表格、表单、胶囊、分页、弹窗、Toast
│   ├── pages.css                # 页面专属样式 + 响应式 + 辅助类
│   ├── mock-data.js             # 模拟数据（与 PRD V3 口径一致）
│   ├── charts.js                # 零依赖 SVG 图表（迷你趋势线 / 面积图 / 环形图）
│   ├── shell.js                 # 侧边栏与顶栏渲染、全局交互、toast
│   └── app.js                   # 各页面渲染、筛选/分页/切换/弹窗/聊天演示
└── screenshots/
    └── *.png                    # 15 张 3200×2000 高清截图（1600×1000 CSS @2x）
```

## 5. 交互与状态

| 场景 | 实现 |
|---|---|
| 页面跳转 | 侧边栏、顶栏面包屑、快捷按钮均为相对链接（`dashboard.html` 等），双击任意 HTML 即可完整浏览 |
| 侧边栏折叠 | 顶栏左侧按钮切换 `body.sidebar-collapsed`（收起后仅保留图标） |
| 用户菜单 | 头像下拉：用户管理 / 角色管理 / 权限状态演示 / 退出登录 |
| 全局搜索 | 输入回车弹出演示 toast；`Ctrl/⌘ + K` 聚焦 |
| 列表筛选 | Agent / 模型 / 工具 / 对话日志 / 权限等：关键词即时过滤、状态胶囊、下拉筛选、分页可切页 |
| Prompt 列表 | 左侧列表点击切换右侧详情，变量 `{{name}}` 高亮，分类 / 搜索过滤 |
| 角色管理 | 左侧角色卡片切换右侧权限矩阵（`on`/`off` 胶囊），管理员展示全部 48 项 |
| 权限管理 | 48 条权限（42 动作级 + 6 模块通配）按模块胶囊筛选，每页 8 条 |
| RBAC 权限状态 | 切换「超级管理员 / 运营人员 / 普通用户」，实时重算侧边栏可见性、按钮显示/隐藏、顶栏身份、无权限页文案与 403 提示；按钮权限支持组合校验（如分配角色需 `user:assign + role:list`） |
| 智能助手 | 会话列表、推荐问题、输入框回车发送（模拟回复）；明示「后续迭代规划」 |
| 登录 | 前端校验用户名 / 密码 / 4 位验证码（Canvas 验证码可点击刷新，演示验证码 `8F4K`），通过后跳转 `dashboard.html`；演示账号 `admin / 123456` |
| 删除确认 | 行内「删除」打开确认弹窗（琥珀色 `btn-warn`，不使用红色） |
| 提示反馈 | 右下角 toast；所有演示按钮通过 `data-demo` 统一触发 |

## 6. 模拟数据口径

- 模块与权限：11 个业务模块、76 个 `/api/v1` 路由、48 条权限编码（42 动作级 + 6 模块通配），与 `PROJECT_SPEC_V3.md` 4.4 一致。
- 默认账号：`admin / 123456`（超级管理员）。
- 演示角色：管理员（48 项）、运营人员（业务模块全部动作 + 系统只读）、数据分析、开发者、访客。
- 业务数据：12 个 Agent、10 个模型、6 个供应商、8 个 Prompt、6 个知识库、10 个工具、10 条对话日志、8 个用户、5 个角色。
- 业务列表与统计序列集中在 `assets/mock-data.js`；部分汇总指标（如各页指标卡文案、登录演示账号与验证码 `8F4K`）直接写在 `assets/app.js` 中。
- 跨页面口径：今日调用 22,430 次；近 7 天调用 146.5K 次（与模型「近 7 天调用」合计 146,530 一致）；本月模型调用 612.8K 次；近 30 天总调用 642,180 次；今日趋势按小时合计约 22.4 千次；14 天趋势合计约 269 千次；活跃 Agent 8 / 12；用户与角色人数由 `MOCK.users` 动态统计。

## 7. 可访问性与响应式

- 语义化标签：`<header>`、`<aside>`、`<nav>`、`<main>`、`<section>`、`<article>`、`<table>`、`<button>`、`aria-label` / `aria-current` / `role`。
- 焦点可见：`:focus-visible` 蓝色描边；交互元素提供 hover / active 反馈。
- 对比度：正文、主文字与 `--ink-500` 辅助文字满足 WCAG AA（≥ 4.5:1）；`--ink-400` 仅用于时间戳、占位符等非关键信息，对比度低于 4.5:1。状态胶囊使用深色文字 + 浅色底。
- `prefers-reduced-motion` 下关闭动画与过渡。
- 响应式断点：1180px 折叠侧边栏、1280px 起多列收窄为两列；860px 单列、隐藏全局搜索；登录页 ≤ 860px 仅显示表单面板。

## 8. 截图规格

| 项目 | 规格 |
|---|---|
| 视口 | 1600 × 1000 CSS px |
| 设备像素比 | 2× |
| 输出 | 3200 × 2000 PNG，`screenshots/<页面名>.png` |
| 工具 | Microsoft Edge Headless（见 `README.md` 重生成命令） |

## 9. 变更记录

- **V3.0（2026-12-18）**：全量重做原型系统，采用「Aurora Control Room」浅蓝科技主题（无红色 / 粉色），15 个页面全部拆分为独立 HTML + `assets/*.css` + `assets/*.js`，新增 15 张高清 PNG 截图；取代旧 `docs/ui/v1`～`v9` 内联样式原型与旧版配色（`#2C3E50 / #EFA47F / #D7393B`）。
