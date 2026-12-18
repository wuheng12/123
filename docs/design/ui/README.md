# 辰光 Agent · UI 原型（docs/design/ui）

基于 `docs/prd/PROJECT_SPEC_V3.md` 与 `docs/design/plans/*.md` 生成的静态 UI 原型：**HTML + CSS + JavaScript**，并附带每个页面的高清 PNG 截图。

## 快速查看

直接用浏览器打开任意 `.html` 文件即可（推荐 1600×1000 及以上视口）：

| 页面 | 文件 |
|---|---|
| 登录页 | [login.html](login.html) |
| 工作台 | [dashboard.html](dashboard.html) |
| Agent 管理 | [agents.html](agents.html) |
| 模型管理 | [models.html](models.html) |
| 模型供应商 | [providers.html](providers.html) |
| Prompt 管理 | [prompts.html](prompts.html) |
| 知识库 | [knowledge.html](knowledge.html) |
| 工具管理 | [tools.html](tools.html) |
| 对话日志 | [conversations.html](conversations.html) |
| 数据统计 | [analytics.html](analytics.html) |
| 用户管理 | [users.html](users.html) |
| 角色管理 | [roles.html](roles.html) |
| 权限管理 | [permissions.html](permissions.html) |
| RBAC 权限状态 | [rbac-states.html](rbac-states.html) |
| 智能助手（规划） | [assistant.html](assistant.html) |

- 演示账号：`admin` / `123456`，验证码演示值 `8F4K`（点击验证码图片可刷新）。
- 所有页面通过侧边栏 / 面包屑 / 按钮互相链接；业务列表数据来自 `assets/mock-data.js`，少量汇总指标与演示账号在 `assets/app.js` 中（口径详见设计文档第 6 节）。
- 设计系统与页面说明见 [ChenguangAgentDesign.md](ChenguangAgentDesign.md)。

## 目录

```
docs/design/ui/
├── *.html              # 15 个静态页面（不含内联 <style> / <script>）
├── assets/             # base/shell/components/pages CSS + mock-data/charts/shell/app JS
└── screenshots/        # 15 张高清 PNG（3200×2000）
```

## 重新生成截图

截图使用 Windows 自带的 Microsoft Edge 无头模式生成（视口 1600×1000，2× 缩放 → 3200×2000）：

```bash
cd docs/design/ui
EDGE="/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"
BASE="$(pwd -W)"
for f in login dashboard agents models providers prompts knowledge tools conversations analytics users roles permissions rbac-states assistant; do
  "$EDGE" --headless=new --disable-gpu --hide-scrollbars --no-sandbox \
    --force-device-scale-factor=2 --window-size=1600,1000 --virtual-time-budget=4000 \
    --screenshot="$BASE/screenshots/$f.png" "file:///$BASE/$f.html"
done
```

> 截图依赖 Google Fonts（Space Grotesk / Noto Sans SC / JetBrains Mono）；离线环境会回退到本机字体，版式保持一致。
