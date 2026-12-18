/* =========================================================
   辰光 Agent · 应用外壳（侧边栏 + 顶栏）与全局交互
   ========================================================= */
(function () {
  var ICONS = {
    grid: '<rect x="3" y="3" width="7.5" height="7.5" rx="1.8"/><rect x="13.5" y="3" width="7.5" height="7.5" rx="1.8"/><rect x="3" y="13.5" width="7.5" height="7.5" rx="1.8"/><rect x="13.5" y="13.5" width="7.5" height="7.5" rx="1.8"/>',
    bot: '<rect x="4" y="8" width="16" height="11" rx="3"/><path d="M12 8V4.5M9.5 4.5h5"/><circle cx="9.2" cy="13.2" r="1.1" fill="currentColor" stroke="none"/><circle cx="14.8" cy="13.2" r="1.1" fill="currentColor" stroke="none"/><path d="M9 16.5h6"/>',
    cpu: '<rect x="6" y="6" width="12" height="12" rx="2.5"/><path d="M9.5 2.5v3.5M14.5 2.5v3.5M9.5 18v3.5M14.5 18v3.5M2.5 9.5H6M2.5 14.5H6M18 9.5h3.5M18 14.5h3.5"/><rect x="10" y="10" width="4" height="4" rx="1"/>',
    terminal: '<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M7 9.5l3 2.5-3 2.5M12.5 15H17"/>',
    book: '<path d="M4 5.5A2.5 2.5 0 016.5 3H20v15.5H6.5A2.5 2.5 0 004 21V5.5z"/><path d="M4 18.5A2.5 2.5 0 016.5 16H20"/><path d="M8 7.5h7"/>',
    wrench: '<path d="M14.7 6.3a4 4 0 00-5.2 5.2L4 17l3 3 5.5-5.5a4 4 0 005.2-5.2l-2.6 2.6-2.5-.5-.5-2.5 2.6-2.6z"/>',
    message: '<path d="M4 6.5A2.5 2.5 0 016.5 4h11A2.5 2.5 0 0120 6.5v7a2.5 2.5 0 01-2.5 2.5H10l-4.5 3.5V16H6.5A2.5 2.5 0 014 13.5v-7z"/>',
    chart: '<path d="M5 19V11M10.5 19V5M16 19v-6"/><path d="M3 19.5h18"/>',
    users: '<circle cx="9" cy="8" r="3"/><path d="M3.5 19.5a5.5 5.5 0 0111 0"/><path d="M15.5 5.6a3 3 0 010 4.8M16.5 19.5a5.5 5.5 0 00-1.6-3.9"/>',
    shield: '<path d="M12 3l7 2.8v5.4c0 4.4-2.9 7.9-7 9.8-4.1-1.9-7-5.4-7-9.8V5.8L12 3z"/><path d="M9 12l2 2 4-4"/>',
    key: '<circle cx="8" cy="15" r="4"/><path d="M11 12l8-8M16.5 6.5l3 3M14 9l2 2"/>',
    spark: '<path d="M12 3l1.9 5.3L19 10l-5.1 1.7L12 17l-1.9-5.3L5 10l5.1-1.7L12 3z"/><path d="M19 16l.8 2.2L22 19l-2.2.8L19 22l-.8-2.2L16 19l2.2-.8L19 16z"/>',
    layers: '<path d="M12 3l9 5-9 5-9-5 9-5z"/><path d="M3 13l9 5 9-5"/>',
    search: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>',
    bell: '<path d="M6 16V11a6 6 0 1112 0v5l1.5 2.5h-15L6 16z"/><path d="M10 20.5a2.2 2.2 0 004 0"/>',
    chevron: '<path d="M6 9l6 6 6-6"/>',
    menu: '<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M9 4v16"/>',
    check: '<path d="M5 12.5l4.5 4.5L19 6.5"/>',
    x: '<path d="M6 6l12 12M18 6L6 18"/>',
    alert: '<path d="M12 4l9 16H3L12 4z"/><path d="M12 10v4M12 17.2v.3"/>',
    info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 7.8v.3"/>',
    arrow: '<path d="M5 12h14M13 6l6 6-6 6"/>',
  };

  var NAV = [
    {
      label: "总览",
      items: [{ key: "dashboard", href: "dashboard.html", label: "工作台", icon: "grid" }],
    },
    {
      label: "核心资产",
      items: [
        { key: "agents", href: "agents.html", label: "Agent 管理", icon: "bot", count: "12" },
        { key: "models", href: "models.html", label: "模型管理", icon: "cpu" },
        { key: "prompts", href: "prompts.html", label: "Prompt 管理", icon: "terminal" },
        { key: "knowledge", href: "knowledge.html", label: "知识库", icon: "book", count: "6" },
        { key: "tools", href: "tools.html", label: "工具管理", icon: "wrench" },
      ],
    },
    {
      label: "运营洞察",
      items: [
        { key: "conversations", href: "conversations.html", label: "对话日志", icon: "message" },
        { key: "analytics", href: "analytics.html", label: "数据统计", icon: "chart" },
      ],
    },
    {
      label: "系统与权限",
      items: [
        { key: "users", href: "users.html", label: "用户管理", icon: "users" },
        { key: "roles", href: "roles.html", label: "角色管理", icon: "shield" },
        { key: "permissions", href: "permissions.html", label: "权限管理", icon: "key" },
      ],
    },
    {
      label: "原型与规划",
      items: [
        { key: "assistant", href: "assistant.html", label: "智能助手", icon: "spark", tag: "规划" },
        { key: "rbac-states", href: "rbac-states.html", label: "RBAC 权限状态", icon: "layers", tag: "原型" },
      ],
    },
  ];

  var CRUMBS = {
    dashboard: ["工作台"],
    agents: ["核心资产", "Agent 管理"],
    models: ["核心资产", "模型管理"],
    providers: ["核心资产", "模型管理", "模型供应商"],
    prompts: ["核心资产", "Prompt 管理"],
    knowledge: ["核心资产", "知识库"],
    tools: ["核心资产", "工具管理"],
    conversations: ["运营洞察", "对话日志"],
    analytics: ["运营洞察", "数据统计"],
    users: ["系统与权限", "用户管理"],
    roles: ["系统与权限", "角色管理"],
    permissions: ["系统与权限", "权限管理"],
    assistant: ["原型与规划", "智能助手"],
    "rbac-states": ["原型与规划", "RBAC 权限状态"],
  };

  function icon(name, cls) {
    var body = ICONS[name] || "";
    return (
      '<svg class="' + (cls || "icon") + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
      body +
      "</svg>"
    );
  }

  var BRAND_MARK =
    '<span class="brand-mark" aria-hidden="true">' +
    '<svg viewBox="0 0 32 32" fill="none">' +
    '<path d="M5 21c0-6.2 5-11.2 11-11.2S27 14.8 27 21" stroke="#bfeaff" stroke-width="2.4" stroke-linecap="round"/>' +
    '<path d="M10 24h12" stroke="#ffffff" stroke-width="2.4" stroke-linecap="round" opacity=".92"/>' +
    '<circle cx="16" cy="9.4" r="2" fill="#bff0ff"/>' +
    "</svg></span>";

  function buildSidebar() {
    var host = document.querySelector('[data-shell="sidebar"]');
    if (!host) return;
    var active = document.body.dataset.page || "dashboard";
    var activeKey = active === "providers" ? "models" : active;
    var html = '<a class="brand" href="dashboard.html">' + BRAND_MARK + '<span class="brand-text"><strong>辰光 Agent</strong><small>CHENGUANG PLATFORM</small></span></a>';
    html += '<nav class="nav" aria-label="主导航">';
    NAV.forEach(function (group) {
      html += '<div class="nav-group"><p class="nav-label">' + group.label + "</p>";
      group.items.forEach(function (item) {
        var isActive = item.key === activeKey;
        var count = item.count;
        if (item.key === "agents" && window.MOCK && window.MOCK.agents) count = String(window.MOCK.agents.length);
        if (item.key === "knowledge" && window.MOCK && window.MOCK.knowledgeBases) count = String(window.MOCK.knowledgeBases.length);
        html +=
          '<a class="nav-item' + (isActive ? " active" : "") + '" href="' + item.href + '"' + (isActive ? ' aria-current="page"' : "") + ">" +
          icon(item.icon) +
          "<span>" + item.label + "</span>" +
          (count ? '<em class="nav-count">' + count + "</em>" : "") +
          (item.tag ? '<em class="nav-tag">' + item.tag + "</em>" : "") +
          "</a>";
      });
      html += "</div>";
    });
    html += "</nav>";
    html +=
      '<div class="sidebar-foot">' +
      '<div class="env-card"><span class="env-dot" aria-hidden="true"></span><div><strong>本地开发环境</strong><small>SQLite · fakeredis</small></div></div>' +
      '<a class="sidebar-link" href="rbac-states.html">权限状态演示</a>' +
      '<a class="sidebar-link" href="login.html">退出登录</a>' +
      "</div>";
    host.innerHTML = html;
  }

  function buildTopbar() {
    var host = document.querySelector('[data-shell="topbar"]');
    if (!host) return;
    var page = document.body.dataset.page || "dashboard";
    var crumbs = CRUMBS[page] || ["工作台"];
    var crumbHtml = '<a href="dashboard.html">辰光 Agent</a>';
    crumbs.forEach(function (crumb, idx) {
      crumbHtml += '<span class="sep">/</span>' + (idx === crumbs.length - 1 ? '<span class="current">' + crumb + "</span>" : "<span>" + crumb + "</span>");
    });
    var shortcut = /Mac|iPhone|iPad/i.test(navigator.platform || "") ? "⌘K" : "Ctrl K";

    host.innerHTML =
      '<div class="topbar-left">' +
      '<button class="icon-btn" type="button" id="sidebar-toggle" aria-label="折叠或展开侧边栏">' + icon("menu") + "</button>" +
      '<nav class="crumbs" aria-label="面包屑">' + crumbHtml + "</nav>" +
      "</div>" +
      '<div class="topbar-right">' +
      '<label class="global-search">' + icon("search") +
      '<input id="global-search-input" type="search" placeholder="搜索 Agent、模型、Prompt…" aria-label="全局搜索"><kbd>' + shortcut + '</kbd></label>' +
      '<span class="top-chip"><i></i>本地</span>' +
      '<button class="icon-btn has-dot" type="button" id="notify-btn" aria-label="通知">' + icon("bell") + "</button>" +
      '<div class="user-menu">' +
      '<button class="user-btn" type="button" id="user-menu-btn" aria-haspopup="true" aria-expanded="false">' +
      '<span class="avatar" aria-hidden="true">周</span>' +
      '<span class="user-meta"><strong>admin</strong><small>超级管理员</small></span>' +
      icon("chevron") +
      "</button>" +
      '<div class="dropdown" id="user-menu" hidden>' +
      '<a href="users.html">用户管理</a>' +
      '<a href="roles.html">角色管理</a>' +
      '<a href="rbac-states.html">权限状态演示</a>' +
      '<div class="dropdown-sep"></div>' +
      '<a class="is-danger" href="login.html">退出登录</a>' +
      "</div>" +
      "</div>" +
      "</div>";

    bindTopbar();
  }

  function bindTopbar() {
    var toggle = document.getElementById("sidebar-toggle");
    if (toggle) {
      toggle.addEventListener("click", function () {
        document.body.classList.toggle("sidebar-collapsed");
      });
    }
    var btn = document.getElementById("user-menu-btn");
    var menu = document.getElementById("user-menu");
    if (btn && menu) {
      btn.addEventListener("click", function (e) {
        e.stopPropagation();
        var open = !menu.hidden;
        menu.hidden = open;
        btn.setAttribute("aria-expanded", String(!open));
      });
      document.addEventListener("click", function (e) {
        if (!menu.hidden && !menu.contains(e.target) && e.target !== btn) {
          menu.hidden = true;
          btn.setAttribute("aria-expanded", "false");
        }
      });
      document.addEventListener("keydown", function (e) {
        if (e.key === "Escape" && !menu.hidden) {
          menu.hidden = true;
          btn.setAttribute("aria-expanded", "false");
        }
      });
    }
    var notify = document.getElementById("notify-btn");
    if (notify) {
      notify.addEventListener("click", function () {
        window.showToast("3 条新通知 · 1 个告警待处理");
      });
    }
    var search = document.getElementById("global-search-input");
    if (search) {
      search.addEventListener("keydown", function (e) {
        if (e.key === "Enter") {
          e.preventDefault();
          var q = search.value.trim();
          window.showToast(q ? "全局搜索「" + q + "」（原型演示）" : "请输入搜索关键词");
        }
      });
      document.addEventListener("keydown", function (e) {
        if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
          e.preventDefault();
          search.focus();
        }
      });
    }
  }

  /* ---------- 全局 toast ---------- */
  window.showToast = function (message, kind) {
    var stack = document.getElementById("toast-stack");
    if (!stack) return;
    var node = document.createElement("div");
    node.className = "toast" + (kind === "warn" ? " warn" : "");
    node.setAttribute("role", "status");
    node.innerHTML = icon(kind === "warn" ? "alert" : "check") + "<span>" + String(message) + "</span>";
    stack.appendChild(node);
    window.setTimeout(function () {
      if (node.parentNode) node.parentNode.removeChild(node);
    }, 3200);
  };

  /* 供其它脚本复用 */
  window.SHELL = { icon: icon };

  function boot() {
    buildSidebar();
    buildTopbar();
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", boot);
  } else {
    boot();
  }
})();
