/* =========================================================
   辰光 Agent · 页面渲染与交互（Mock 数据驱动）
   ========================================================= */
(function () {
  var $ = function (sel, root) {
    return (root || document).querySelector(sel);
  };
  var $$ = function (sel, root) {
    return Array.prototype.slice.call((root || document).querySelectorAll(sel));
  };
  function esc(value) {
    return String(value == null ? "" : value).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }
  function ico(name) {
    return window.SHELL ? window.SHELL.icon(name) : "";
  }
  function fmtInt(n) {
    return Number(n).toLocaleString("en-US");
  }
  function toast(msg, kind) {
    if (window.showToast) window.showToast(msg, kind);
  }
  function byId(list, id) {
    for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i];
    return null;
  }

  /* ---------------- 地图：类型 / 状态展示 ---------------- */
  var AGENT_TYPE = {
    conversation: { label: "对话", tone: "blue", icon: "message" },
    analysis: { label: "分析", tone: "sky", icon: "chart" },
    creative: { label: "创作", tone: "indigo", icon: "spark" },
    workflow: { label: "工作流", tone: "emerald", icon: "layers" },
    tool: { label: "工具", tone: "amber", icon: "wrench" },
  };
  var AGENT_STATUS = {
    running: { label: "运行中", cls: "ok" },
    paused: { label: "已暂停", cls: "idle" },
    draft: { label: "草稿", cls: "draft" },
    error: { label: "异常", cls: "warn" },
  };
  var MODEL_STATUS = {
    active: { label: "启用", cls: "ok" },
    disabled: { label: "停用", cls: "idle" },
  };
  var PROVIDER_STATUS = {
    connected: { label: "已连接", cls: "ok" },
    pending: { label: "待配置", cls: "idle" },
    error: { label: "连接异常", cls: "warn" },
  };
  var PROMPT_STATUS = {
    published: { label: "已发布", cls: "ok" },
    draft: { label: "草稿", cls: "draft" },
  };
  var KB_STATUS = {
    ready: { label: "就绪", cls: "ok" },
    indexing: { label: "索引中", cls: "info" },
    error: { label: "异常", cls: "warn" },
    empty: { label: "空", cls: "idle" },
  };
  var TOOL_TYPE = { builtin: "内置工具", http_api: "HTTP API", custom_function: "自定义函数" };
  var TOOL_STATUS = {
    enabled: { label: "已启用", cls: "ok" },
    disabled: { label: "已禁用", cls: "idle" },
  };
  var CONV_STATUS = {
    completed: { label: "已完成", cls: "ok" },
    active: { label: "进行中", cls: "info" },
    error: { label: "异常", cls: "warn" },
  };
  var USER_STATUS = {
    active: { label: "启用", cls: "ok" },
    disabled: { label: "已禁用", cls: "idle" },
  };
  var DOC_STATUS = {
    completed: { label: "已完成", cls: "ok" },
    processing: { label: "处理中", cls: "info" },
    pending: { label: "等待处理", cls: "draft" },
    failed: { label: "失败", cls: "warn" },
  };

  function statusPill(map, key) {
    var s = map[key] || { label: key, cls: "idle" };
    return '<span class="status ' + s.cls + '">' + esc(s.label) + "</span>";
  }
  function tag(text, cls) {
    return '<span class="tag ' + (cls || "") + '">' + esc(text) + "</span>";
  }

  /* ---------------- 通用分页 ---------------- */
  function pagerHtml(page, totalPages, total, size) {
    var start = total ? (page - 1) * size + 1 : 0;
    var end = Math.min(total, page * size);
    var html = '<div class="pagination"><span>显示第 ' + start + "–" + end + " 条，共 " + total + " 条</span>";
    html += '<div class="pager">';
    html += '<button class="prev" type="button" data-page="' + (page - 1) + '"' + (page <= 1 ? " disabled" : "") + ' aria-label="上一页">' + ico("chevron") + "</button>";
    for (var i = 1; i <= totalPages; i++) {
      html += '<button type="button" data-page="' + i + '"' + (i === page ? ' aria-current="page"' : "") + ">" + i + "</button>";
    }
    html += '<button class="next" type="button" data-page="' + (page + 1) + '"' + (page >= totalPages ? " disabled" : "") + ' aria-label="下一页">' + ico("chevron") + "</button>";
    html += "</div></div>";
    return html;
  }

  function emptyRow(cols, text) {
    return '<tr><td colspan="' + cols + '"><div class="empty-state"><strong>' + esc(text || "暂无数据") + "</strong><p>调整筛选条件后再试试。</p></div></td></tr>";
  }

  function bindPager(container, onChange) {
    if (!container) return;
    container.addEventListener("click", function (e) {
      var btn = e.target.closest ? e.target.closest("button[data-page]") : null;
      if (!btn || btn.disabled) return;
      onChange(parseInt(btn.getAttribute("data-page"), 10));
    });
  }

  function bindChipGroup(container, onPick) {
    if (!container) return;
    container.addEventListener("click", function (e) {
      var chip = e.target.closest ? e.target.closest(".chip") : null;
      if (!chip || !container.contains(chip)) return;
      $$(".chip", container).forEach(function (c) {
        c.classList.remove("active");
        c.setAttribute("aria-pressed", "false");
      });
      chip.classList.add("active");
      chip.setAttribute("aria-pressed", "true");
      onPick(chip.getAttribute("data-value"));
    });
  }

  function chipsHtml(items, active, prefix) {
    return items
      .map(function (it) {
        return (
          '<button type="button" class="chip' + (it.value === active ? " active" : "") + '" data-value="' + esc(it.value) + '" aria-pressed="' + (it.value === active ? "true" : "false") + '">' +
          esc(it.label) +
          (it.count != null ? '<span class="chip-count">' + esc(it.count) + "</span>" : "") +
          "</button>"
        );
      })
      .join("");
  }

  /* ---------------- 弹窗 ---------------- */
  function closeModal() {
    var old = document.getElementById("app-modal");
    if (old && old.parentNode) old.parentNode.removeChild(old);
  }

  function openModal(opts) {
    closeModal();
    var wrap = document.createElement("div");
    wrap.className = "modal-backdrop";
    wrap.id = "app-modal";
    wrap.innerHTML =
      '<div class="modal' + (opts.wide ? " wide" : "") + '" role="dialog" aria-modal="true">' +
      '<div class="modal-head"><div>' +
      '<div class="modal-title">' + esc(opts.title) + "</div>" +
      (opts.sub ? '<div class="modal-sub">' + esc(opts.sub) + "</div>" : "") +
      '</div><button class="modal-close" type="button" aria-label="关闭">' + ico("x") + "</button></div>" +
      '<div class="modal-body">' + (opts.body || "") + "</div>" +
      (opts.foot ? '<div class="modal-foot">' + opts.foot + "</div>" : "") +
      "</div>";
    document.body.appendChild(wrap);
    wrap.addEventListener("click", function (e) {
      if (e.target === wrap) closeModal();
    });
    var x = wrap.querySelector(".modal-close");
    if (x) x.addEventListener("click", closeModal);
    document.addEventListener("keydown", function escClose(e) {
      if (e.key === "Escape") {
        closeModal();
        document.removeEventListener("keydown", escClose);
      }
    });
    return wrap;
  }

  function demoToast(text) {
    toast(text + "（原型演示）");
  }

  /* =========================================================
     页面：登录
     ========================================================= */
  function initLogin() {
    var form = $("#login-form");
    if (!form) return;
    var canvas = $("#captcha-canvas");
    var code = "8F4K";

    function drawCaptcha() {
      if (!canvas) return;
      var w = 140;
      var h = 48;
      var dpr = window.devicePixelRatio || 1;
      canvas.width = w * dpr;
      canvas.height = h * dpr;
      var ctx = canvas.getContext("2d");
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      var grad = ctx.createLinearGradient(0, 0, w, h);
      grad.addColorStop(0, "#e8f4ff");
      grad.addColorStop(1, "#d5eaff");
      ctx.fillStyle = grad;
      ctx.fillRect(0, 0, w, h);
      // 干扰线
      for (var i = 0; i < 4; i++) {
        ctx.strokeStyle = "rgba(30, 111, 224, " + (0.12 + Math.random() * 0.16) + ")";
        ctx.lineWidth = 1.2;
        ctx.beginPath();
        ctx.moveTo(Math.random() * w, Math.random() * h);
        ctx.bezierCurveTo(Math.random() * w, Math.random() * h, Math.random() * w, Math.random() * h, Math.random() * w, Math.random() * h);
        ctx.stroke();
      }
      // 字符
      var colors = ["#0f2238", "#1659bd", "#0ea5e9", "#0b2949"];
      code.split("").forEach(function (ch, idx) {
        ctx.save();
        ctx.translate(22 + idx * 26, 31);
        ctx.rotate((Math.random() - 0.5) * 0.32);
        ctx.font = '600 23px "JetBrains Mono", Consolas, monospace';
        ctx.textAlign = "center";
        ctx.fillStyle = colors[idx % colors.length];
        ctx.fillText(ch, 0, 0);
        ctx.restore();
      });
      // 噪点
      for (var j = 0; j < 30; j++) {
        ctx.fillStyle = "rgba(30, 111, 224, 0.25)";
        ctx.fillRect(Math.random() * w, Math.random() * h, 1.4, 1.4);
      }
    }

    drawCaptcha();
    var box = $("#captcha-box");
    if (box) {
      box.addEventListener("click", function () {
        drawCaptcha();
        var input = $("#login-captcha");
        if (input) input.value = "";
        toast("已刷新验证码");
      });
    }

    var username = $("#login-username");
    var password = $("#login-password");
    var captcha = $("#login-captcha");
    var errorEl = $("#login-error");
    var submit = $("#login-submit");

    form.addEventListener("submit", function (e) {
      e.preventDefault();
      errorEl.textContent = "";
      if (!username.value.trim()) {
        errorEl.textContent = "请输入用户名";
        username.focus();
        return;
      }
      if (!password.value) {
        errorEl.textContent = "请输入密码";
        password.focus();
        return;
      }
      if (!captcha.value.trim()) {
        errorEl.textContent = "请输入 4 位验证码";
        captcha.focus();
        return;
      }
      if (captcha.value.trim().toUpperCase() !== code) {
        errorEl.textContent = "验证码错误，请重新输入（演示验证码：" + code + "）";
        drawCaptcha();
        captcha.focus();
        return;
      }
      if (username.value.trim() !== "admin" || password.value !== "123456") {
        errorEl.textContent = "用户名或密码错误（演示账号 admin / 123456）";
        drawCaptcha();
        return;
      }
      submit.classList.add("is-loading");
      submit.textContent = "登录中…";
      window.setTimeout(function () {
        window.location.href = "dashboard.html";
      }, 420);
    });
  }

  /* =========================================================
     页面：工作台
     ========================================================= */
  function initDashboard() {
    var host = $("#dashboard-metrics");
    if (!host) return;
    var d = MOCK.dashboard;
    var runningAgents = MOCK.agents.filter(function (a) { return a.status === "running"; }).length;

    host.innerHTML = d.metrics
      .map(function (m, i) {
        var dirClass = m.dir === "up" ? "up" : m.dir === "down" ? "down" : "flat";
        var arrow = m.dir === "up" ? "▲ " : m.dir === "down" ? "▼ " : "";
        var value = m.label === "活跃 Agent" ? String(runningAgents) : m.value;
        var unit = m.label === "活跃 Agent" ? "/ " + MOCK.agents.length : m.unit;
        return (
          '<article class="metric">' +
          '<div class="metric-label">' + esc(m.label) + "</div>" +
          '<div class="metric-value">' + esc(value) + ' <span class="metric-unit">' + esc(unit) + "</span></div>" +
          '<div class="metric-spark" data-spark="' + m.spark.join(",") + '" data-tone="' + i + '"></div>' +
          '<div class="metric-foot"><span class="delta ' + dirClass + '">' + arrow + esc(m.delta) + "</span><span class=\"metric-note\">较上一周期</span></div>" +
          "</article>"
        );
      })
      .join("");

    var sparkColors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
    $$(".metric-spark", host).forEach(function (node, i) {
      var data = node.getAttribute("data-spark").split(",").map(Number);
      window.Charts.sparkline(node, data, { color: sparkColors[i % sparkColors.length] });
    });

    var trend = $("#dashboard-trend");
    if (trend) {
      window.Charts.area(trend, {
        labels: d.trend.labels,
        series: [
          { name: "调用量", color: "#1e6fe0", data: d.trend.calls },
          { name: "Token", color: "#38bdf8", data: d.trend.tokens, dashed: true },
        ],
      });
    }

    var donut = $("#model-donut");
    if (donut) {
      window.Charts.donut(donut, d.modelDistribution, { centerValue: "146.5K", centerLabel: "近 7 天调用" });
    }
    var legend = $("#model-donut-legend");
    if (legend) {
      legend.innerHTML = d.modelDistribution
        .map(function (item, idx) {
          return (
            "<li>" +
            '<span class="legend-dot dot-' + idx + '"></span>' +
            esc(item.label) +
            '<span class="val">' + item.value + "%</span></li>"
          );
        })
        .join("");
    }

    var tbody = $("#dashboard-agents");
    if (tbody) {
      var top = MOCK.agents
        .slice()
        .sort(function (a, b) {
          return b.calls - a.calls;
        })
        .slice(0, 5);
      tbody.innerHTML = top
        .map(function (a, idx) {
          var t = AGENT_TYPE[a.type] || AGENT_TYPE.conversation;
          var st = AGENT_STATUS[a.status] || AGENT_STATUS.draft;
          var lat = (0.62 + ((a.calls % 15) + idx) / 10).toFixed(2) + "s";
          var seed = [4, 5, 4.4, 6, 5.6, 7, 6.6, 8].map(function (v) {
            return (v * (a.calls / 1000) + idx).toFixed(1);
          });
          return (
            "<tr>" +
            '<td><div class="cell-main"><span class="cell-icon tone-' + t.tone + '">' + ico(t.icon) + '</span><div><strong>' + esc(a.name) + "</strong><small>" + esc(a.desc) + "</small></div></div></td>" +
            '<td><span class="num">' + fmtInt(a.calls) + "</span></td>" +
            '<td><span class="status ' + st.cls + '">' + esc(st.label) + "</span></td>" +
            '<td><span class="num">' + a.success.toFixed(1) + "%</span></td>" +
            '<td><span class="num">' + lat + "</span></td>" +
            '<td class="is-right"><span class="metric-spark" data-spark="' + seed.join(",") + '"></span></td>' +
            "</tr>"
          );
        })
        .join("");
      $$(".metric-spark", tbody).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), {
          color: i % 2 === 0 ? "#1e6fe0" : "#38bdf8",
        });
      });
    }

    var alerts = $("#dashboard-alerts");
    if (alerts) {
      alerts.innerHTML = d.alerts
        .map(function (a) {
          return (
            '<li class="alert-item">' +
            '<span class="alert-ico ' + (a.level === "warn" ? "warn" : "") + '">' + ico(a.level === "warn" ? "alert" : "info") + "</span>" +
            '<div class="alert-body"><strong>' + esc(a.title) + "</strong><small>" + esc(a.meta) + "</small></div>" +
            '<span class="alert-time">' + esc(a.time) + "</span>" +
            "</li>"
          );
        })
        .join("");
    }
  }

  /* =========================================================
     页面：Agent 管理
     ========================================================= */
  function initAgents() {
    var tbody = $("#agents-tbody");
    if (!tbody) return;
    var state = { q: "", type: "all", status: "all", page: 1, size: 8 };
    var statusCounts = { all: MOCK.agents.length, running: 0, paused: 0, draft: 0, error: 0 };
    MOCK.agents.forEach(function (a) {
      statusCounts[a.status] = (statusCounts[a.status] || 0) + 1;
    });
    var statsHost = $("#agent-stats");
    if (statsHost) {
      statsHost.innerHTML = statusCounts.all != null
        ? '<div class="stat-mini-item"><strong>' + statusCounts.all + "</strong><span>全部 Agent</span></div>" +
          '<div class="stat-mini-item"><strong>' + (statusCounts.running || 0) + "</strong><span>运行中</span></div>" +
          '<div class="stat-mini-item"><strong>' + (statusCounts.paused || 0) + "</strong><span>已暂停</span></div>" +
          '<div class="stat-mini-item"><strong>' + (statusCounts.draft || 0) + "</strong><span>草稿</span></div>" +
          '<div class="stat-mini-item"><strong>' + (statusCounts.error || 0) + "</strong><span>异常</span></div>"
        : "";
    }
    var chipsHost = $("#agent-status-chips");
    if (chipsHost) {
      chipsHost.innerHTML = chipsHtml(
        [
          { value: "all", label: "全部", count: statusCounts.all },
          { value: "running", label: "运行中", count: statusCounts.running || 0 },
          { value: "paused", label: "已暂停", count: statusCounts.paused || 0 },
          { value: "draft", label: "草稿", count: statusCounts.draft || 0 },
          { value: "error", label: "异常", count: statusCounts.error || 0 },
        ],
        state.status
      );
    }
    var search = $("#agent-search");
    var typeSel = $("#agent-type-filter");
    var pagerHost = $("#agents-pagination");
    var countHost = $("#agents-count");

    function draw() {
      var list = MOCK.agents.filter(function (a) {
        var okQ = !state.q || (a.name + a.desc + a.model).toLowerCase().indexOf(state.q.toLowerCase()) !== -1;
        var okT = state.type === "all" || a.type === state.type;
        var okS = state.status === "all" || a.status === state.status;
        return okQ && okT && okS;
      });
      var totalPages = Math.max(1, Math.ceil(list.length / state.size));
      if (state.page > totalPages) state.page = totalPages;
      var rows = list.slice((state.page - 1) * state.size, state.page * state.size);
      tbody.innerHTML = rows.length
        ? rows
            .map(function (a) {
              var t = AGENT_TYPE[a.type] || AGENT_TYPE.conversation;
              return (
                '<tr data-id="' + esc(a.id) + '">' +
                '<td><div class="cell-main"><span class="cell-icon tone-' + t.tone + '">' + ico(t.icon) + '</span><div><strong>' + esc(a.name) + "</strong><small>" + esc(a.desc) + "</small></div></div></td>" +
                "<td>" + tag(t.label, t.tone) + "</td>" +
                "<td>" + statusPill(AGENT_STATUS, a.status) + "</td>" +
                '<td><span class="mono">' + esc(a.model) + "</span></td>" +
                '<td><span class="num">' + (a.calls ? a.success.toFixed(1) + "%" : "—") + "</span></td>" +
                '<td><span class="num">' + (a.calls ? fmtInt(a.calls) : "—") + "</span></td>" +
                '<td><span class="mono-chip">' + esc(a.version) + "</span></td>" +
                '<td class="col-actions"><div class="row-actions">' +
                '<button class="link-btn" type="button" data-action="view" data-id="' + esc(a.id) + '">查看</button>' +
                '<button class="link-btn" type="button" data-action="edit" data-id="' + esc(a.id) + '">编辑</button>' +
                '<button class="link-btn warn" type="button" data-action="delete" data-id="' + esc(a.id) + '">删除</button>' +
                "</div></td></tr>"
              );
            })
            .join("")
        : emptyRow(8, "没有匹配的 Agent");
      if (pagerHost) pagerHost.innerHTML = pagerHtml(state.page, totalPages, list.length, state.size);
      if (countHost) countHost.textContent = "共 " + list.length + " 个 Agent";
    }

    if (search) {
      search.addEventListener("input", function () {
        state.q = search.value.trim();
        state.page = 1;
        draw();
      });
    }
    if (typeSel) {
      typeSel.addEventListener("change", function () {
        state.type = typeSel.value;
        state.page = 1;
        draw();
      });
    }
    bindChipGroup(chipsHost, function (value) {
      state.status = value;
      state.page = 1;
      draw();
    });
    bindPager(pagerHost, function (page) {
      state.page = page;
      draw();
    });

    tbody.addEventListener("click", function (e) {
      var actionBtn = e.target.closest ? e.target.closest("[data-action]") : null;
      var row = e.target.closest ? e.target.closest("tr[data-id]") : null;
      var id = actionBtn ? actionBtn.getAttribute("data-id") : row ? row.getAttribute("data-id") : null;
      if (!id) return;
      var agent = byId(MOCK.agents, id);
      if (!agent) return;
      if (actionBtn) {
        e.stopPropagation();
        var action = actionBtn.getAttribute("data-action");
        if (action === "view") openAgentModal(agent);
        else if (action === "edit") demoToast("打开「" + agent.name + "」编辑表单");
        else if (action === "delete") confirmDelete("删除 Agent", "确认删除「" + agent.name + "」？该操作不可恢复。", function () {
          demoToast("已删除 Agent「" + agent.name + "」");
        });
      } else {
        openAgentModal(agent);
      }
    });

    draw();
  }

  function openAgentModal(agent) {
    var t = AGENT_TYPE[agent.type] || AGENT_TYPE.conversation;
    var body =
      '<p class="detail-desc">' + esc(agent.desc) + "</p>" +
      '<div class="detail-grid">' +
      '<div class="detail-item"><small>Agent ID</small><strong class="mono">' + esc(agent.id) + "</strong></div>" +
      '<div class="detail-item"><small>类型</small><strong>' + esc(t.label) + "</strong></div>" +
      '<div class="detail-item"><small>状态</small><strong>' + statusPill(AGENT_STATUS, agent.status) + "</strong></div>" +
      '<div class="detail-item"><small>关联模型</small><strong class="mono">' + esc(agent.model) + "</strong></div>" +
      '<div class="detail-item"><small>成功率</small><strong>' + (agent.calls ? agent.success.toFixed(1) + "%" : "—") + "</strong></div>" +
      '<div class="detail-item"><small>近 7 天调用</small><strong>' + (agent.calls ? fmtInt(agent.calls) : "—") + "</strong></div>" +
      '<div class="detail-item"><small>当前版本</small><strong class="mono">' + esc(agent.version) + "</strong></div>" +
      '<div class="detail-item"><small>最近更新</small><strong>' + esc(agent.updated) + "</strong></div>" +
      "</div>";
    var foot =
      '<button class="btn btn-ghost btn-sm" type="button" data-modal-close>关闭</button>' +
      '<button class="btn btn-soft btn-sm" type="button" data-demo="打开「' + esc(agent.name) + '」编辑表单">编辑</button>' +
      '<button class="btn btn-primary btn-sm" type="button" data-demo="发布「' + esc(agent.name) + '」新版本">发布版本</button>';
    var wrap = openModal({ title: agent.name, sub: "Agent 详情 · " + t.label, body: body, foot: foot, wide: true });
    bindModalClose(wrap);
  }

  function bindModalClose(wrap) {
    $$("[data-modal-close]", wrap).forEach(function (btn) {
      btn.addEventListener("click", closeModal);
    });
  }

  function confirmDelete(title, message, onConfirm) {
    var wrap = openModal({
      title: title,
      sub: "危险操作确认",
      body: '<p class="detail-desc">' + esc(message) + "</p>",
      foot:
        '<button class="btn btn-ghost btn-sm" type="button" data-modal-close>取消</button>' +
        '<button class="btn btn-warn btn-sm" type="button" id="confirm-ok">确认删除</button>',
    });
    bindModalClose(wrap);
    var ok = wrap.querySelector("#confirm-ok");
    if (ok) {
      ok.addEventListener("click", function () {
        closeModal();
        if (onConfirm) onConfirm();
      });
    }
  }

  /* =========================================================
     页面：模型管理
     ========================================================= */
  function initModels() {
    var tbody = $("#models-tbody");
    if (!tbody) return;
    var metrics = $("#model-metrics");
    if (metrics) {
      var activeCount = MOCK.models.filter(function (m) {
        return m.status === "active";
      }).length;
      var providerCount = MOCK.providers.length;
      metrics.innerHTML =
        '<article class="metric"><div class="metric-label">已接入模型</div><div class="metric-value">' + MOCK.models.length + ' <span class="metric-unit">个</span></div><div class="metric-spark" data-spark="4,5,5,6,7,7,8,9,9,10"></div></article>' +
        '<article class="metric"><div class="metric-label">可用供应商</div><div class="metric-value">' + providerCount + ' <span class="metric-unit">家</span></div><div class="metric-spark" data-spark="2,3,3,4,4,5,5,5,6,6"></div></article>' +
        '<article class="metric"><div class="metric-label">启用模型</div><div class="metric-value">' + activeCount + ' <span class="metric-unit">/ ' + MOCK.models.length + "</span></div><div class=\"metric-spark\" data-spark=\"6,6,7,7,7,8,8,8,9,9\"></div></article>" +
        '<article class="metric"><div class="metric-label">本月模型调用</div><div class="metric-value">612.8K <span class="metric-unit">次</span></div><div class="metric-spark" data-spark="20,24,22,28,26,32,30,36,34,42"></div></article>';
      var colors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
      $$(".metric-spark", metrics).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), { color: colors[i % 4] });
      });
    }
    var state = { q: "", provider: "all", status: "all", page: 1, size: 8 };
    var search = $("#model-search");
    var providerSel = $("#model-provider-filter");
    var chipsHost = $("#model-status-chips");
    var pagerHost = $("#models-pagination");
    if (chipsHost) {
      chipsHost.innerHTML = chipsHtml(
        [
          { value: "all", label: "全部状态", count: MOCK.models.length },
          { value: "active", label: "启用", count: MOCK.models.filter(function (m) { return m.status === "active"; }).length },
          { value: "disabled", label: "停用", count: MOCK.models.filter(function (m) { return m.status === "disabled"; }).length },
        ],
        state.status
      );
    }
    if (providerSel) {
      var provs = [];
      MOCK.models.forEach(function (m) {
        if (provs.indexOf(m.provider) === -1) provs.push(m.provider);
      });
      providerSel.innerHTML = '<option value="all">全部供应商</option>' + provs.map(function (p) { return '<option value="' + esc(p) + '">' + esc(p) + "</option>"; }).join("");
    }

    function draw() {
      var list = MOCK.models.filter(function (m) {
        var okQ = !state.q || (m.name + m.modelId + m.provider).toLowerCase().indexOf(state.q.toLowerCase()) !== -1;
        var okP = state.provider === "all" || m.provider === state.provider;
        var okS = state.status === "all" || m.status === state.status;
        return okQ && okP && okS;
      });
      var totalPages = Math.max(1, Math.ceil(list.length / state.size));
      if (state.page > totalPages) state.page = totalPages;
      var rows = list.slice((state.page - 1) * state.size, state.page * state.size);
      tbody.innerHTML = rows.length
        ? rows
            .map(function (m) {
              return (
                '<tr data-id="' + esc(m.id) + '">' +
                '<td><div class="cell-main"><span class="cell-icon tone-blue">' + ico("cpu") + '</span><div><strong>' + esc(m.name) + (m.isDefault ? ' <span class="tag blue">默认</span>' : "") + "</strong><small class=\"mono\">" + esc(m.modelId) + "</small></div></div></td>" +
                '<td><span class="mono">' + esc(m.provider) + "</span></td>" +
                '<td><div class="tag-row">' + m.caps.map(function (c) { return tag(c); }).join("") + "</div></td>" +
                '<td><span class="num">' + esc(m.context) + "</span></td>" +
                "<td>" + statusPill(MODEL_STATUS, m.status) + "</td>" +
                '<td><span class="mono">' + esc(m.input) + ' / ' + esc(m.output) + "</span></td>" +
                '<td><span class="num">' + fmtInt(m.calls) + "</span></td>" +
                '<td class="col-actions"><div class="row-actions">' +
                '<button class="link-btn" type="button" data-action="edit">编辑</button>' +
                '<button class="link-btn warn" type="button" data-action="delete">删除</button>' +
                "</div></td></tr>"
              );
            })
            .join("")
        : emptyRow(8, "没有匹配的模型");
      if (pagerHost) pagerHost.innerHTML = pagerHtml(state.page, totalPages, list.length, state.size);
    }

    if (search) {
      search.addEventListener("input", function () {
        state.q = search.value.trim();
        state.page = 1;
        draw();
      });
    }
    if (providerSel) {
      providerSel.addEventListener("change", function () {
        state.provider = providerSel.value;
        state.page = 1;
        draw();
      });
    }
    bindChipGroup(chipsHost, function (value) {
      state.status = value;
      state.page = 1;
      draw();
    });
    bindPager(pagerHost, function (page) {
      state.page = page;
      draw();
    });
    tbody.addEventListener("click", function (e) {
      var btn = e.target.closest ? e.target.closest("[data-action]") : null;
      if (!btn) return;
      var row = btn.closest("tr[data-id]");
      var model = byId(MOCK.models, row.getAttribute("data-id"));
      if (!model) return;
      e.stopPropagation();
      if (btn.getAttribute("data-action") === "edit") demoToast("打开「" + model.name + "」编辑表单");
      else confirmDelete("删除模型", "确认删除「" + model.name + "」？已绑定到该模型的 Agent 将无法调用。", function () {
        demoToast("已删除模型「" + model.name + "」");
      });
    });
    draw();
  }

  /* =========================================================
     页面：模型供应商
     ========================================================= */
  function initProviders() {
    var grid = $("#provider-grid");
    if (!grid) return;
    var metrics = $("#provider-metrics");
    if (metrics) {
      var connected = MOCK.providers.filter(function (p) { return p.status === "connected"; }).length;
      var modelTotal = MOCK.providers.reduce(function (sum, p) { return sum + p.models; }, 0);
      metrics.innerHTML =
        '<article class="metric"><div class="metric-label">供应商总数</div><div class="metric-value">' + MOCK.providers.length + ' <span class="metric-unit">家</span></div><div class="metric-spark" data-spark="2,3,3,4,4,5,5,6,6,6"></div></article>' +
        '<article class="metric"><div class="metric-label">已连接</div><div class="metric-value">' + connected + ' <span class="metric-unit">家</span></div><div class="metric-spark" data-spark="2,2,3,3,4,4,5,5,5,5"></div></article>' +
        '<article class="metric"><div class="metric-label">已接入模型</div><div class="metric-value">' + modelTotal + ' <span class="metric-unit">个</span></div><div class="metric-spark" data-spark="4,5,5,6,7,7,8,9,9,10"></div></article>' +
        '<article class="metric"><div class="metric-label">平均响应延迟</div><div class="metric-value">153 <span class="metric-unit">ms</span></div><div class="metric-spark" data-spark="18,16,17,15,16,14,15,14,13,13"></div></article>';
      var colors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
      $$(".metric-spark", metrics).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), { color: colors[i % 4] });
      });
    }
    var TYPE_LABEL = { openai: "OpenAI 兼容", anthropic: "Anthropic 兼容", aliyun: "阿里云兼容模式", custom: "自定义端点", local: "本地模型" };
    grid.innerHTML = MOCK.providers
      .map(function (p) {
        return (
          '<article class="panel provider-card" data-id="' + esc(p.id) + '">' +
          '<div class="provider-head"><span class="provider-logo">' + esc(p.letter) + "</span>" +
          '<div><h3>' + esc(p.name) + " " + statusPill(PROVIDER_STATUS, p.status) + "</h3><small>" + esc(TYPE_LABEL[p.type] || p.type) + "</small></div></div>" +
          '<div class="provider-endpoint">' + esc(p.endpoint) + "</div>" +
          '<div class="provider-stats"><div><strong>' + p.models + "</strong><span>已接入模型</span></div><div><strong>" + (p.latency ? p.latency + " ms" : "—") + "</strong><span>平均延迟</span></div></div>" +
          '<div class="provider-foot"><button class="btn btn-sm btn-soft" type="button" data-action="test">测试连接</button>' +
          '<div class="row-actions"><button class="link-btn" type="button" data-action="edit">编辑</button><button class="link-btn warn" type="button" data-action="delete">删除</button></div></div>' +
          "</article>"
        );
      })
      .join("");
    grid.addEventListener("click", function (e) {
      var btn = e.target.closest ? e.target.closest("[data-action]") : null;
      if (!btn) return;
      var card = btn.closest("[data-id]");
      var p = byId(MOCK.providers, card.getAttribute("data-id"));
      if (!p) return;
      var action = btn.getAttribute("data-action");
      if (action === "test") toast(p.status === "connected" ? "「" + p.name + "」连接测试通过 · " + p.latency + " ms" : "「" + p.name + "」尚未配置，连接测试跳过");
      else if (action === "edit") demoToast("打开「" + p.name + "」编辑表单");
      else confirmDelete("删除供应商", "确认删除「" + p.name + "」？其下 " + p.models + " 个模型将无法调用。", function () {
        demoToast("已删除供应商「" + p.name + "」");
      });
    });
  }

  /* =========================================================
     页面：Prompt 管理
     ========================================================= */
  function initPrompts() {
    var listHost = $("#prompt-list");
    if (!listHost) return;
    var detailHost = $("#prompt-detail");
    var chipsHost = $("#prompt-cat-chips");
    var search = $("#prompt-search");
    var state = { cat: "all", q: "", selected: MOCK.prompts[0].id };
    var cats = [];
    MOCK.prompts.forEach(function (p) {
      if (cats.indexOf(p.category) === -1) cats.push(p.category);
    });
    if (chipsHost) {
      chipsHost.innerHTML = chipsHtml(
        [{ value: "all", label: "全部", count: MOCK.prompts.length }].concat(
          cats.map(function (c) {
            return { value: c, label: c, count: MOCK.prompts.filter(function (p) { return p.category === c; }).length };
          })
        ),
        state.cat
      );
    }
    function drawList() {
      var list = MOCK.prompts.filter(function (p) {
        var okC = state.cat === "all" || p.category === state.cat;
        var okQ = !state.q || (p.name + p.desc + p.tags.join("")).toLowerCase().indexOf(state.q.toLowerCase()) !== -1;
        return okC && okQ;
      });
      if (!list.length) {
        listHost.innerHTML = '<div class="empty-state"><strong>没有匹配的 Prompt</strong><p>换个关键词或分类试试。</p></div>';
        return;
      }
      if (!list.some(function (p) { return p.id === state.selected; })) state.selected = list[0].id;
      listHost.innerHTML = list
        .map(function (p) {
          var st = PROMPT_STATUS[p.status] || PROMPT_STATUS.draft;
          return (
            '<article class="prompt-card' + (p.id === state.selected ? " active" : "") + '" data-id="' + esc(p.id) + '" tabindex="0" role="button">' +
            "<h3>" + esc(p.name) + "</h3><p>" + esc(p.desc) + "</p>" +
            '<div class="prompt-card-foot">' + tag(p.category, "blue") + '<span class="status ' + st.cls + '">' + esc(st.label) + "</span>" +
            '<span class="mono muted">' + esc(p.version) + "</span>" +
            '<span class="muted prompt-uses">' + p.uses + " 次使用</span></div></article>"
          );
        })
        .join("");
      drawDetail();
    }
    function highlight(content) {
      return esc(content).replace(/\{\{(\w+)\}\}/g, '<span class="var">{{$1}}</span>');
    }
    function drawDetail() {
      var p = byId(MOCK.prompts, state.selected);
      if (!p || !detailHost) return;
      var st = PROMPT_STATUS[p.status] || PROMPT_STATUS.draft;
      detailHost.innerHTML =
        '<div class="prompt-detail-head"><div><h2>' + esc(p.name) + "</h2><p class=\"prompt-desc\">" + esc(p.desc) + "</p></div>" +
        '<div class="page-actions"><button class="btn btn-sm btn-ghost" type="button" data-demo="打开 Prompt 编辑表单">编辑</button>' +
        '<button class="btn btn-sm btn-primary" type="button" data-demo="发布 Prompt 新版本">发布</button></div></div>' +
        '<pre class="prompt-code">' + highlight(p.content) + "</pre>" +
        '<div class="prompt-meta">' +
        '<div class="prompt-meta-item"><small>分类</small><strong>' + esc(p.category) + "</strong></div>" +
        '<div class="prompt-meta-item"><small>当前版本</small><strong class="mono">' + esc(p.version) + "</strong></div>" +
        '<div class="prompt-meta-item"><small>状态</small><strong><span class="status ' + st.cls + '">' + esc(st.label) + "</span></strong></div>" +
        '<div class="prompt-meta-item"><small>使用次数</small><strong class="num">' + fmtInt(p.uses) + "</strong></div>" +
        "</div>" +
        '<div class="prompt-vars"><span class="section-label">变量</span>' + p.variables.map(function (v) { return '<span class="tag sky">{{' + esc(v) + "}}</span>"; }).join("") + "</div>";
    }
    listHost.addEventListener("click", function (e) {
      var card = e.target.closest ? e.target.closest(".prompt-card") : null;
      if (!card) return;
      state.selected = card.getAttribute("data-id");
      $$(".prompt-card", listHost).forEach(function (c) {
        c.classList.toggle("active", c === card);
      });
      drawDetail();
    });
    listHost.addEventListener("keydown", function (e) {
      if (e.key !== "Enter" && e.key !== " ") return;
      var card = e.target.closest ? e.target.closest(".prompt-card") : null;
      if (!card) return;
      e.preventDefault();
      card.click();
    });
    bindChipGroup(chipsHost, function (value) {
      state.cat = value;
      drawList();
    });
    if (search) {
      search.addEventListener("input", function () {
        state.q = search.value.trim();
        drawList();
      });
    }
    drawList();
  }

  /* =========================================================
     页面：知识库
     ========================================================= */
  function initKnowledge() {
    var grid = $("#kb-grid");
    if (!grid) return;
    var metrics = $("#knowledge-metrics");
    if (metrics) {
      var docs = MOCK.knowledgeBases.reduce(function (s, k) { return s + k.docs; }, 0);
      var segs = MOCK.knowledgeBases.reduce(function (s, k) { return s + k.segments; }, 0);
      metrics.innerHTML =
        '<article class="metric"><div class="metric-label">知识库</div><div class="metric-value">' + MOCK.knowledgeBases.length + ' <span class="metric-unit">个</span></div><div class="metric-spark" data-spark="1,2,2,3,3,4,4,5,5,6"></div></article>' +
        '<article class="metric"><div class="metric-label">文档总数</div><div class="metric-value">' + fmtInt(docs) + ' <span class="metric-unit">篇</span></div><div class="metric-spark" data-spark="40,52,60,70,82,90,98,110,124,150"></div></article>' +
        '<article class="metric"><div class="metric-label">分段总数</div><div class="metric-value">' + fmtInt(segs) + ' <span class="metric-unit">段</span></div><div class="metric-spark" data-spark="800,1200,1500,1900,2300,2650,3000,3300,3700,4026"></div></article>' +
        '<article class="metric"><div class="metric-label">存储占用</div><div class="metric-value">1.65 <span class="metric-unit">GB</span></div><div class="metric-spark" data-spark="0.4,0.6,0.7,0.9,1.0,1.1,1.3,1.4,1.5,1.65"></div></article>';
      var colors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
      $$(".metric-spark", metrics).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), { color: colors[i % 4] });
      });
    }
    grid.innerHTML = MOCK.knowledgeBases
      .map(function (k) {
        var meterClass = k.status === "ready" ? "emerald" : k.status === "error" ? "amber" : "";
        return (
          '<article class="panel kb-card">' +
          '<div class="kb-card-top"><h3>' + esc(k.name) + "</h3>" + statusPill(KB_STATUS, k.status) + "</div>" +
          '<p class="desc">' + esc(k.desc) + "</p>" +
          '<div class="kb-stats"><div class="kb-stat"><strong>' + k.docs + '</strong><span>文档</span></div><div class="kb-stat"><strong>' + fmtInt(k.segments) + '</strong><span>分段</span></div><div class="kb-stat"><strong>' + k.storage + "</strong><span>存储</span></div></div>" +
          '<div class="meter-row"><div class="meter ' + meterClass + '"><i data-w="' + k.progress + '"></i></div><span class="meter-value">' + (k.status === "ready" ? "100%" : k.progress + "%") + "</span></div>" +
          '<div class="kb-foot"><span class="mono">' + esc(k.embedding) + "</span><span>" + esc(k.updated) + "</span></div>" +
          "</article>"
        );
      })
      .join("");
    $$("#kb-grid .meter > i").forEach(function (bar) {
      bar.style.width = bar.getAttribute("data-w") + "%";
    });
    var tbody = $("#documents-tbody");
    if (tbody) {
      tbody.innerHTML = MOCK.documents
        .slice(0, 3)
        .map(function (d) {
          return (
            '<tr data-id="' + esc(d.id) + '">' +
            '<td><div class="doc-name"><span class="doc-ico">' + esc(d.ext) + "</span>" + esc(d.name) + "</div></td>" +
            "<td>" + esc(d.kb) + "</td>" +
            '<td><span class="num">' + d.segments + "</span></td>" +
            "<td>" + statusPill(DOC_STATUS, d.status) + "</td>" +
            '<td class="muted-cell">' + esc(d.updated) + "</td>" +
            '<td class="col-actions"><button class="link-btn" type="button" data-action="view">查看</button></td>' +
            "</tr>"
          );
        })
        .join("");
      tbody.addEventListener("click", function (e) {
        var btn = e.target.closest ? e.target.closest("[data-action]") : null;
        if (!btn) return;
        var row = btn.closest("tr[data-id]");
        var doc = byId(MOCK.documents, row.getAttribute("data-id"));
        if (doc) toast("打开文档「" + doc.name + "」的分段列表（原型演示）");
      });
    }
  }

  /* =========================================================
     页面：工具管理
     ========================================================= */
  function initTools() {
    var tbody = $("#tools-tbody");
    if (!tbody) return;
    var metrics = $("#tool-metrics");
    if (metrics) {
      var enabled = MOCK.tools.filter(function (t) { return t.status === "enabled"; }).length;
      var calls = MOCK.tools.reduce(function (s, t) { return s + t.calls; }, 0);
      var avgSuccess = MOCK.tools.reduce(function (s, t) { return s + t.success; }, 0) / MOCK.tools.length;
      metrics.innerHTML =
        '<article class="metric"><div class="metric-label">已注册工具</div><div class="metric-value">' + MOCK.tools.length + ' <span class="metric-unit">个</span></div><div class="metric-spark" data-spark="3,4,5,5,6,7,8,8,9,10"></div></article>' +
        '<article class="metric"><div class="metric-label">启用中</div><div class="metric-value">' + enabled + ' <span class="metric-unit">个</span></div><div class="metric-spark" data-spark="2,3,4,4,5,6,6,7,8,8"></div></article>' +
        '<article class="metric"><div class="metric-label">近 7 天调用</div><div class="metric-value">' + fmtInt(calls) + ' <span class="metric-unit">次</span></div><div class="metric-spark" data-spark="12,15,14,18,17,20,19,23,22,25"></div></article>' +
        '<article class="metric"><div class="metric-label">平均成功率</div><div class="metric-value">' + avgSuccess.toFixed(1) + ' <span class="metric-unit">%</span></div><div class="metric-spark" data-spark="96,97,96.5,97.2,97.5,97.1,97.8,97.6,97.7,97.8"></div></article>';
      var colors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
      $$(".metric-spark", metrics).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), { color: colors[i % 4] });
      });
    }
    var state = { q: "", type: "all", page: 1, size: 8 };
    var search = $("#tool-search");
    var chipsHost = $("#tool-type-chips");
    var pagerHost = $("#tools-pagination");
    if (chipsHost) {
      chipsHost.innerHTML = chipsHtml(
        [
          { value: "all", label: "全部", count: MOCK.tools.length },
          { value: "builtin", label: "内置工具", count: MOCK.tools.filter(function (t) { return t.type === "builtin"; }).length },
          { value: "http_api", label: "HTTP API", count: MOCK.tools.filter(function (t) { return t.type === "http_api"; }).length },
          { value: "custom_function", label: "自定义函数", count: MOCK.tools.filter(function (t) { return t.type === "custom_function"; }).length },
        ],
        state.type
      );
    }
    function draw() {
      var list = MOCK.tools.filter(function (t) {
        var okQ = !state.q || (t.name + t.desc).toLowerCase().indexOf(state.q.toLowerCase()) !== -1;
        var okT = state.type === "all" || t.type === state.type;
        return okQ && okT;
      });
      var totalPages = Math.max(1, Math.ceil(list.length / state.size));
      if (state.page > totalPages) state.page = totalPages;
      var rows = list.slice((state.page - 1) * state.size, state.page * state.size);
      tbody.innerHTML = rows.length
        ? rows
            .map(function (t) {
              var tone = t.type === "builtin" ? "blue" : t.type === "http_api" ? "sky" : "indigo";
              return (
                '<tr data-id="' + esc(t.id) + '">' +
                '<td><div class="cell-main"><span class="cell-icon tone-' + tone + '">' + ico("wrench") + '</span><div><strong>' + esc(t.name) + "</strong><small>" + esc(t.desc) + "</small></div></div></td>" +
                "<td>" + tag(TOOL_TYPE[t.type] || t.type, tone) + "</td>" +
                "<td>" + statusPill(TOOL_STATUS, t.status) + "</td>" +
                '<td><span class="num">' + fmtInt(t.calls) + "</span></td>" +
                '<td><span class="num">' + t.success.toFixed(1) + "%</span></td>" +
                '<td><span class="num">' + esc(t.latency) + "</span></td>" +
                '<td class="col-actions"><div class="row-actions">' +
                '<button class="link-btn" type="button" data-action="test">测试</button>' +
                '<button class="link-btn" type="button" data-action="toggle">' + (t.status === "enabled" ? "禁用" : "启用") + "</button>" +
                '<button class="link-btn" type="button" data-action="edit">编辑</button>' +
                '<button class="link-btn warn" type="button" data-action="delete">删除</button>' +
                "</div></td></tr>"
              );
            })
            .join("")
        : emptyRow(7, "没有匹配的工具");
      if (pagerHost) pagerHost.innerHTML = pagerHtml(state.page, totalPages, list.length, state.size);
    }
    if (search) {
      search.addEventListener("input", function () {
        state.q = search.value.trim();
        state.page = 1;
        draw();
      });
    }
    bindChipGroup(chipsHost, function (value) {
      state.type = value;
      state.page = 1;
      draw();
    });
    bindPager(pagerHost, function (page) {
      state.page = page;
      draw();
    });
    tbody.addEventListener("click", function (e) {
      var btn = e.target.closest ? e.target.closest("[data-action]") : null;
      if (!btn) return;
      var row = btn.closest("tr[data-id]");
      var tool = byId(MOCK.tools, row.getAttribute("data-id"));
      if (!tool) return;
      e.stopPropagation();
      var action = btn.getAttribute("data-action");
      if (action === "test") toast("「" + tool.name + "」测试通过 · 延迟 " + tool.latency);
      else if (action === "toggle") demoToast((tool.status === "enabled" ? "禁用" : "启用") + "工具「" + tool.name + "」");
      else if (action === "edit") demoToast("打开「" + tool.name + "」编辑表单");
      else confirmDelete("删除工具", "确认删除「" + tool.name + "」？已引用该工具的 Agent 将无法调用。", function () {
        demoToast("已删除工具「" + tool.name + "」");
      });
    });
    draw();
  }

  /* =========================================================
     页面：对话日志
     ========================================================= */
  function initConversations() {
    var tbody = $("#conversations-tbody");
    if (!tbody) return;
    var metrics = $("#conv-metrics");
    if (metrics) {
      metrics.innerHTML =
        '<article class="metric"><div class="metric-label">会话总数</div><div class="metric-value">3,284 <span class="metric-unit">次</span></div><div class="metric-spark" data-spark="20,24,22,28,26,32,30,36,34,42"></div></article>' +
        '<article class="metric"><div class="metric-label">平均轮次</div><div class="metric-value">5.2 <span class="metric-unit">轮</span></div><div class="metric-spark" data-spark="4,4.5,4.2,4.8,5,4.6,5.1,5.3,5,5.2"></div></article>' +
        '<article class="metric"><div class="metric-label">平均耗时</div><div class="metric-value">14.6 <span class="metric-unit">s</span></div><div class="metric-spark" data-spark="16,15.5,15,15.2,14.8,14.9,14.4,14.6,14.2,14.6"></div></article>' +
        '<article class="metric"><div class="metric-label">好评率</div><div class="metric-value">94.2 <span class="metric-unit">%</span></div><div class="metric-spark" data-spark="90,91,91.5,92,92.6,93,93.4,93.8,94,94.2"></div></article>';
      var colors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
      $$(".metric-spark", metrics).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), { color: colors[i % 4] });
      });
    }
    var state = { q: "", agent: "all", status: "all", page: 1, size: 8 };
    var search = $("#conv-search");
    var agentSel = $("#conv-agent-filter");
    var chipsHost = $("#conv-status-chips");
    var pagerHost = $("#conversations-pagination");
    if (agentSel) {
      var agents = [];
      MOCK.conversations.forEach(function (c) {
        if (agents.indexOf(c.agent) === -1) agents.push(c.agent);
      });
      agentSel.innerHTML = '<option value="all">全部 Agent</option>' + agents.map(function (a) { return '<option value="' + esc(a) + '">' + esc(a) + "</option>"; }).join("");
    }
    if (chipsHost) {
      chipsHost.innerHTML = chipsHtml(
        [
          { value: "all", label: "全部", count: MOCK.conversations.length },
          { value: "completed", label: "已完成", count: MOCK.conversations.filter(function (c) { return c.status === "completed"; }).length },
          { value: "active", label: "进行中", count: MOCK.conversations.filter(function (c) { return c.status === "active"; }).length },
          { value: "error", label: "异常", count: MOCK.conversations.filter(function (c) { return c.status === "error"; }).length },
        ],
        state.status
      );
    }
    function ratingHtml(r) {
      if (r === "positive") return '<span class="tag emerald">好评</span>';
      if (r === "negative") return '<span class="tag amber">差评</span>';
      return '<span class="muted">—</span>';
    }
    function draw() {
      var list = MOCK.conversations.filter(function (c) {
        var okQ = !state.q || (c.id + c.agent + c.user).toLowerCase().indexOf(state.q.toLowerCase()) !== -1;
        var okA = state.agent === "all" || c.agent === state.agent;
        var okS = state.status === "all" || c.status === state.status;
        return okQ && okA && okS;
      });
      var totalPages = Math.max(1, Math.ceil(list.length / state.size));
      if (state.page > totalPages) state.page = totalPages;
      var rows = list.slice((state.page - 1) * state.size, state.page * state.size);
      tbody.innerHTML = rows.length
        ? rows
            .map(function (c) {
              return (
                '<tr data-id="' + esc(c.id) + '">' +
                '<td><span class="mono-chip">' + esc(c.id) + "</span></td>" +
                '<td><span class="truncate agent-name-trunc">' + esc(c.agent) + "</span></td>" +
                "<td>" + esc(c.user) + "</td>" +
                '<td><span class="num">' + c.turns + "</span></td>" +
                '<td><span class="num">' + fmtInt(c.tokens) + "</span></td>" +
                '<td><span class="mono">' + esc(c.cost) + "</span></td>" +
                '<td><span class="num">' + esc(c.duration) + "</span></td>" +
                "<td>" + statusPill(CONV_STATUS, c.status) + "</td>" +
                "<td>" + ratingHtml(c.rating) + "</td>" +
                '<td class="muted-cell">' + esc(c.time) + "</td>" +
                '<td class="col-actions"><button class="link-btn" type="button" data-action="view">查看</button></td>' +
                "</tr>"
              );
            })
            .join("")
        : emptyRow(11, "没有匹配的会话");
      if (pagerHost) pagerHost.innerHTML = pagerHtml(state.page, totalPages, list.length, state.size);
    }
    if (search) {
      search.addEventListener("input", function () {
        state.q = search.value.trim();
        state.page = 1;
        draw();
      });
    }
    if (agentSel) {
      agentSel.addEventListener("change", function () {
        state.agent = agentSel.value;
        state.page = 1;
        draw();
      });
    }
    bindChipGroup(chipsHost, function (value) {
      state.status = value;
      state.page = 1;
      draw();
    });
    bindPager(pagerHost, function (page) {
      state.page = page;
      draw();
    });
    tbody.addEventListener("click", function (e) {
      var row = e.target.closest ? e.target.closest("tr[data-id]") : null;
      if (!row) return;
      var conv = byId(MOCK.conversations, row.getAttribute("data-id"));
      if (conv) openConversationModal(conv);
    });
    draw();
  }

  function openConversationModal(c) {
    var body =
      '<div class="detail-grid">' +
      '<div class="detail-item"><small>会话 ID</small><strong class="mono">' + esc(c.id) + "</strong></div>" +
      '<div class="detail-item"><small>Agent</small><strong>' + esc(c.agent) + "</strong></div>" +
      '<div class="detail-item"><small>用户</small><strong>' + esc(c.user) + "</strong></div>" +
      '<div class="detail-item"><small>状态</small><strong>' + statusPill(CONV_STATUS, c.status) + "</strong></div>" +
      '<div class="detail-item"><small>轮次</small><strong>' + c.turns + "</strong></div>" +
      '<div class="detail-item"><small>Token</small><strong class="num">' + fmtInt(c.tokens) + "</strong></div>" +
      '<div class="detail-item"><small>费用</small><strong class="mono">' + esc(c.cost) + "</strong></div>" +
      '<div class="detail-item"><small>耗时</small><strong class="num">' + esc(c.duration) + "</strong></div>" +
      '</div><div class="divider"></div>' +
      '<p class="detail-desc">此原型未展示完整对话轮次与链路追踪（TurnTrace），真实页面会包含消息流与 retrieve → tool_call → llm_call 的耗时详情。</p>';
    var wrap = openModal({
      title: "会话详情",
      sub: c.time + " · " + c.agent,
      body: body,
      foot: '<button class="btn btn-ghost btn-sm" type="button" data-modal-close>关闭</button>',
      wide: true,
    });
    bindModalClose(wrap);
  }

  /* =========================================================
     页面：数据统计
     ========================================================= */
  function initAnalytics() {
    var host = $("#analytics-panel-usage");
    if (!host) return;
    var metrics = $("#analytics-metrics");
    if (metrics) {
      metrics.innerHTML =
        '<article class="metric"><div class="metric-label">总调用次数</div><div class="metric-value">642,180 <span class="metric-unit">次</span></div><div class="metric-spark" data-spark="30,36,33,40,44,42,50,54,51,58,62,60,68,74"></div></article>' +
        '<article class="metric"><div class="metric-label">总 Token</div><div class="metric-value">24.6 <span class="metric-unit">M</span></div><div class="metric-spark" data-spark="12,14,13,16,18,17,20,22,21,24,26,25,28,31"></div></article>' +
        '<article class="metric"><div class="metric-label">平均延迟</div><div class="metric-value">1.34 <span class="metric-unit">s</span></div><div class="metric-spark" data-spark="1.6,1.5,1.55,1.42,1.4,1.44,1.36,1.38,1.32,1.35,1.3,1.33,1.31,1.34"></div></article>' +
        '<article class="metric"><div class="metric-label">成功率</div><div class="metric-value">96.8 <span class="metric-unit">%</span></div><div class="metric-spark" data-spark="94,94.5,95,95.2,95.8,96,96.1,96.4,96.3,96.6,96.7,96.5,96.8,96.8"></div></article>';
      var colors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
      $$(".metric-spark", metrics).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), { color: colors[i % 4] });
      });
    }
    var trend = $("#analytics-trend");
    if (trend) {
      window.Charts.area(trend, {
        labels: MOCK.analytics.usageTrend.labels,
        series: [
          { name: "调用量", color: "#1e6fe0", data: MOCK.analytics.usageTrend.calls },
          { name: "Token", color: "#38bdf8", data: MOCK.analytics.usageTrend.tokens, dashed: true },
        ],
      });
    }
    var bars = $("#analytics-model-bars");
    if (bars) {
      var max = MOCK.analytics.modelBars[0].value;
      bars.innerHTML = MOCK.analytics.modelBars
        .map(function (b) {
          return (
            '<div><div class="model-bar-head"><span>' + esc(b.label) + "</span><span>" + fmtInt(b.value) + ' 次</span></div><div class="meter"><i data-w="' + Math.round((b.value / max) * 100) + '"></i></div></div>'
          );
        })
        .join("");
      $$(".meter > i", bars).forEach(function (bar) {
        bar.style.width = bar.getAttribute("data-w") + "%";
      });
    }
    var tbody = $("#analytics-agents-tbody");
    if (tbody) {
      tbody.innerHTML = MOCK.analytics.agentRows
        .map(function (a) {
          return (
            "<tr>" +
            '<td><strong class="cell-strong">' + esc(a.name) + "</strong></td>" +
            '<td><span class="num">' + fmtInt(a.calls) + "</span></td>" +
            '<td><span class="num">' + esc(a.tokens) + "</span></td>" +
            '<td><span class="mono">' + esc(a.cost) + "</span></td>" +
            '<td><span class="num">' + a.success.toFixed(1) + "%</span></td>" +
            '<td><span class="num">' + esc(a.latency) + "</span></td>" +
            "</tr>"
          );
        })
        .join("");
    }
    var tabs = $$("[data-analytics-tab]");
    tabs.forEach(function (tab) {
      tab.addEventListener("click", function () {
        var key = tab.getAttribute("data-analytics-tab");
        tabs.forEach(function (t) {
          t.classList.toggle("active", t === tab);
          t.setAttribute("aria-selected", t === tab ? "true" : "false");
        });
        $$(".analytics-panel").forEach(function (panel) {
          panel.classList.toggle("active", panel.id === "analytics-panel-" + key);
        });
      });
    });
  }

  /* =========================================================
     页面：用户管理
     ========================================================= */
  function initUsers() {
    var tbody = $("#users-tbody");
    if (!tbody) return;
    var metrics = $("#user-metrics");
    if (metrics) {
      var active = MOCK.users.filter(function (u) { return u.status === "active"; }).length;
      var activeToday = MOCK.users.filter(function (u) { return u.lastLogin.indexOf("12-18") === 0; }).length;
      metrics.innerHTML =
        '<article class="metric"><div class="metric-label">用户总数</div><div class="metric-value">' + MOCK.users.length + ' <span class="metric-unit">人</span></div><div class="metric-spark" data-spark="2,3,4,4,5,5,6,7,7,8"></div></article>' +
        '<article class="metric"><div class="metric-label">启用账号</div><div class="metric-value">' + active + ' <span class="metric-unit">人</span></div><div class="metric-spark" data-spark="2,3,3,4,4,4,5,6,7,7"></div></article>' +
        '<article class="metric"><div class="metric-label">角色数量</div><div class="metric-value">' + MOCK.roles.length + ' <span class="metric-unit">个</span></div><div class="metric-spark" data-spark="2,2,3,3,4,4,4,5,5,5"></div></article>' +
        '<article class="metric"><div class="metric-label">今日活跃</div><div class="metric-value">' + activeToday + ' <span class="metric-unit">人</span></div><div class="metric-spark" data-spark="1,2,2,3,2,4,3,4,3,3"></div></article>';
      var colors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
      $$(".metric-spark", metrics).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), { color: colors[i % 4] });
      });
    }
    var state = { q: "", role: "all", page: 1, size: 8 };
    var search = $("#user-search");
    var chipsHost = $("#user-role-chips");
    var pagerHost = $("#users-pagination");
    if (chipsHost) {
      chipsHost.innerHTML = chipsHtml(
        [{ value: "all", label: "全部角色", count: MOCK.users.length }].concat(
          MOCK.roles.map(function (r) {
            return { value: r.name, label: r.name, count: MOCK.users.filter(function (u) { return u.roles.indexOf(r.name) !== -1; }).length };
          })
        ),
        state.role
      );
    }
    function draw() {
      var list = MOCK.users.filter(function (u) {
        var okQ = !state.q || (u.name + u.username + u.email).toLowerCase().indexOf(state.q.toLowerCase()) !== -1;
        var okR = state.role === "all" || u.roles.indexOf(state.role) !== -1;
        return okQ && okR;
      });
      var totalPages = Math.max(1, Math.ceil(list.length / state.size));
      if (state.page > totalPages) state.page = totalPages;
      var rows = list.slice((state.page - 1) * state.size, state.page * state.size);
      tbody.innerHTML = rows.length
        ? rows
            .map(function (u) {
              return (
                '<tr data-id="' + esc(u.id) + '">' +
                '<td><div class="cell-main"><span class="avatar soft">' + esc(u.name.charAt(0)) + '</span><div><strong>' + esc(u.name) + '</strong><small class="mono">@' + esc(u.username) + "</small></div></div></td>" +
                '<td><span class="muted">' + esc(u.email) + "</span></td>" +
                '<td><div class="tag-row">' + u.roles.map(function (r) { return tag(r, "blue"); }).join("") + "</div></td>" +
                "<td>" + statusPill(USER_STATUS, u.status) + "</td>" +
                '<td class="muted-cell">' + esc(u.lastLogin) + "</td>" +
                '<td class="col-actions"><div class="row-actions">' +
                '<button class="link-btn" type="button" data-action="assign">分配角色</button>' +
                '<button class="link-btn" type="button" data-action="edit">编辑</button>' +
                '<button class="link-btn warn" type="button" data-action="delete">删除</button>' +
                "</div></td></tr>"
              );
            })
            .join("")
        : emptyRow(6, "没有匹配的用户");
      if (pagerHost) pagerHost.innerHTML = pagerHtml(state.page, totalPages, list.length, state.size);
    }
    if (search) {
      search.addEventListener("input", function () {
        state.q = search.value.trim();
        state.page = 1;
        draw();
      });
    }
    bindChipGroup(chipsHost, function (value) {
      state.role = value;
      state.page = 1;
      draw();
    });
    bindPager(pagerHost, function (page) {
      state.page = page;
      draw();
    });
    tbody.addEventListener("click", function (e) {
      var btn = e.target.closest ? e.target.closest("[data-action]") : null;
      if (!btn) return;
      var row = btn.closest("tr[data-id]");
      var user = byId(MOCK.users, row.getAttribute("data-id"));
      if (!user) return;
      e.stopPropagation();
      var action = btn.getAttribute("data-action");
      if (action === "assign") demoToast("打开「" + user.name + "」分配角色弹窗");
      else if (action === "edit") demoToast("打开「" + user.name + "」编辑表单");
      else confirmDelete("删除用户", "确认删除用户「" + user.name + "」？其登录状态与角色关联将被移除。", function () {
        demoToast("已删除用户「" + user.name + "」");
      });
    });
    draw();
  }

  /* =========================================================
     页面：角色管理
     ========================================================= */
  function initRoles() {
    var listHost = $("#role-list");
    if (!listHost) return;
    var detailHost = $("#role-detail");
    var state = { selected: MOCK.roles[0].id };
    var allCodes = MOCK.allPermissions.map(function (p) { return p.code; });

    function permsOf(role) {
      return role.perms === "ALL" ? allCodes : role.perms;
    }
    function userCountOf(role) {
      return MOCK.users.filter(function (u) { return u.roles.indexOf(role.name) !== -1; }).length;
    }
    function drawList() {
      listHost.innerHTML = MOCK.roles
        .map(function (r) {
          var count = permsOf(r).length;
          return (
            '<article class="role-card' + (r.id === state.selected ? " active" : "") + '" data-id="' + esc(r.id) + '" tabindex="0" role="button">' +
            '<div class="role-card-top"><h3>' + esc(r.name) + " " + (r.system ? tag("系统内置", "blue") : tag("自定义")) + "</h3>" +
            '<span class="mono-chip">' + esc(r.code) + "</span></div>" +
            "<p>" + esc(r.desc) + "</p>" +
            '<div class="role-meta"><span><strong class="mono">' + count + "</strong> 项权限</span><span><strong class=\"mono\">" + userCountOf(r) + "</strong> 位用户</span></div>" +
            "</article>"
          );
        })
        .join("");
    }
    function drawDetail() {
      var role = byId(MOCK.roles, state.selected);
      if (!role || !detailHost) return;
      var perms = permsOf(role);
      var groupsHtml = MOCK.permissionModules
        .map(function (mod) {
          var granted = mod.items.filter(function (item) {
            return perms.indexOf(item.code) !== -1;
          }).length;
          if (mod.key === "wildcard" && granted === 0) return "";
          return (
            '<div><div class="perm-group-title">' + esc(mod.name) + '<span class="count">' + granted + " / " + mod.items.length + "</span></div>" +
            '<div class="perm-chip-list">' +
            mod.items
              .map(function (item) {
                var on = perms.indexOf(item.code) !== -1;
                return '<span class="perm-chip ' + (on ? "on" : "off") + '">' + (on ? ico("check") : "") + esc(item.code) + "</span>";
              })
              .join("") +
            "</div></div>"
          );
        })
        .join("");
      detailHost.innerHTML =
        '<div class="panel-head"><div><h2 class="panel-title">' + esc(role.name) + ' <span class="mono muted mono-soft">' + esc(role.code) + "</span></h2>" +
        '<p class="panel-sub">' + esc(role.desc) + " · 共 " + perms.length + " 项权限</p></div>" +
        '<button class="btn btn-sm btn-primary" type="button" data-demo="打开「' + esc(role.name) + '」分配权限弹窗">分配权限</button></div>' +
        '<div class="perm-groups">' + groupsHtml + "</div>";
    }
    listHost.addEventListener("click", function (e) {
      var card = e.target.closest ? e.target.closest(".role-card") : null;
      if (!card) return;
      state.selected = card.getAttribute("data-id");
      drawList();
      drawDetail();
    });
    listHost.addEventListener("keydown", function (e) {
      if (e.key !== "Enter" && e.key !== " ") return;
      var card = e.target.closest ? e.target.closest(".role-card") : null;
      if (!card) return;
      e.preventDefault();
      card.click();
    });
    drawList();
    drawDetail();
  }

  /* =========================================================
     页面：权限管理
     ========================================================= */
  function initPermissions() {
    var tbody = $("#permissions-tbody");
    if (!tbody) return;
    var metrics = $("#perm-metrics");
    var all = MOCK.allPermissions;
    var actionCount = all.filter(function (p) { return !p.wildcard; }).length;
    var wildcardCount = all.filter(function (p) { return p.wildcard; }).length;
    if (metrics) {
      metrics.innerHTML =
        '<article class="metric"><div class="metric-label">权限总数</div><div class="metric-value">' + all.length + ' <span class="metric-unit">条</span></div><div class="metric-spark" data-spark="20,24,28,30,34,36,40,42,44,48"></div></article>' +
        '<article class="metric"><div class="metric-label">覆盖模块</div><div class="metric-value">9 <span class="metric-unit">个</span></div><div class="metric-spark" data-spark="3,4,5,5,6,6,7,8,8,9"></div></article>' +
        '<article class="metric"><div class="metric-label">动作级编码</div><div class="metric-value">' + actionCount + ' <span class="metric-unit">条</span></div><div class="metric-spark" data-spark="18,22,25,26,30,32,36,38,40,42"></div></article>' +
        '<article class="metric"><div class="metric-label">模块通配</div><div class="metric-value">' + wildcardCount + ' <span class="metric-unit">条</span></div><div class="metric-spark" data-spark="1,2,2,3,3,4,4,5,5,6"></div></article>';
      var colors = ["#1e6fe0", "#0ea5e9", "#0c9b70", "#5b6ee8"];
      $$(".metric-spark", metrics).forEach(function (node, i) {
        window.Charts.sparkline(node, node.getAttribute("data-spark").split(",").map(Number), { color: colors[i % 4] });
      });
    }
    var state = { q: "", module: "all", page: 1, size: 8 };
    var search = $("#perm-search");
    var chipsHost = $("#perm-module-chips");
    var pagerHost = $("#permissions-pagination");
    if (chipsHost) {
      chipsHost.innerHTML = chipsHtml(
        [{ value: "all", label: "全部", count: all.length }].concat(
          MOCK.permissionModules.map(function (mod) {
            return { value: mod.key, label: mod.name, count: mod.items.length };
          })
        ),
        state.module
      );
    }
    function draw() {
      var list = all.filter(function (p) {
        var okQ = !state.q || (p.code + p.name + p.desc).toLowerCase().indexOf(state.q.toLowerCase()) !== -1;
        var okM = state.module === "all" || p.moduleKey === state.module;
        return okQ && okM;
      });
      var totalPages = Math.max(1, Math.ceil(list.length / state.size));
      if (state.page > totalPages) state.page = totalPages;
      var rows = list.slice((state.page - 1) * state.size, state.page * state.size);
      tbody.innerHTML = rows.length
        ? rows
            .map(function (p) {
              return (
                "<tr>" +
                "<td>" + tag(p.module, p.wildcard ? "amber" : "blue") + "</td>" +
                '<td><span class="mono-chip">' + esc(p.code) + "</span></td>" +
                '<td><strong class="cell-strong">' + esc(p.name) + "</strong></td>" +
                '<td class="muted-cell">' + (p.desc ? esc(p.desc) : "—") + "</td>" +
                "<td>" + tag(p.wildcard ? "模块通配" : "动作级", p.wildcard ? "amber" : "sky") + "</td>" +
                '<td class="col-actions"><div class="row-actions">' +
                '<button class="link-btn" type="button" data-action="edit">编辑</button>' +
                '<button class="link-btn warn" type="button" data-action="delete">删除</button>' +
                "</div></td></tr>"
              );
            })
            .join("")
        : emptyRow(6, "没有匹配的权限");
      if (pagerHost) pagerHost.innerHTML = pagerHtml(state.page, totalPages, list.length, state.size);
    }
    if (search) {
      search.addEventListener("input", function () {
        state.q = search.value.trim();
        state.page = 1;
        draw();
      });
    }
    bindChipGroup(chipsHost, function (value) {
      state.module = value;
      state.page = 1;
      draw();
    });
    bindPager(pagerHost, function (page) {
      state.page = page;
      draw();
    });
    tbody.addEventListener("click", function (e) {
      var btn = e.target.closest ? e.target.closest("[data-action]") : null;
      if (!btn) return;
      e.stopPropagation();
      if (btn.getAttribute("data-action") === "edit") demoToast("打开权限编辑弹窗");
      else confirmDelete("删除权限", "确认删除该权限？已分配该权限的角色将失去对应能力。", function () {
        demoToast("已删除权限");
      });
    });
    draw();
  }

  /* =========================================================
     页面：RBAC 权限状态
     ========================================================= */
  function initRbacStates() {
    var tabsHost = $("#rbac-role-tabs");
    if (!tabsHost) return;
    var navHost = $("#rbac-nav-preview");
    var btnHost = $("#rbac-buttons");
    var noteHost = $("#rbac-note");
    var state = { key: "admin" };

    var NAV_PREVIEW = [
      { label: "工作台", icon: "grid", perm: null },
      { label: "Agent 管理", icon: "bot", perm: "agent:list" },
      { label: "模型管理", icon: "cpu", perm: "model:list" },
      { label: "Prompt 管理", icon: "terminal", perm: "prompt:list" },
      { label: "知识库", icon: "book", perm: "knowledge:list" },
      { label: "工具管理", icon: "wrench", perm: "tool:list" },
      { label: "对话日志", icon: "message", perm: null },
      { label: "数据统计", icon: "chart", perm: null },
      { label: "用户管理", icon: "users", perm: "user:list" },
      { label: "角色管理", icon: "shield", perm: "role:list" },
      { label: "权限管理", icon: "key", perm: "permission:list" },
    ];
    var BUTTON_PREVIEW = [
      { label: "查看 Agent", perm: "agent:list" },
      { label: "新建 Agent", perm: "agent:create" },
      { label: "编辑 Agent", perm: "agent:update" },
      { label: "发布版本", perm: "agent:publish" },
      { label: "删除 Agent", perm: "agent:delete" },
      { label: "新建用户", perm: "user:create" },
      { label: "分配角色", perm: ["user:assign", "role:list"] },
      { label: "分配权限", perm: ["role:assign", "permission:list"] },
    ];

    function current() {
      for (var i = 0; i < MOCK.rbacStates.length; i++) if (MOCK.rbacStates[i].key === state.key) return MOCK.rbacStates[i];
      return MOCK.rbacStates[0];
    }
    function hasSingle(role, code) {
      if (role.isSuper) return true;
      if (role.perms.indexOf("*") !== -1) return true;
      if (role.perms.indexOf(code) !== -1) return true;
      var mod = code.split(":")[0] + ":*";
      return role.perms.indexOf(mod) !== -1;
    }
    function hasPerm(role, perm) {
      if (Array.isArray(perm)) {
        return perm.every(function (code) { return hasSingle(role, code); });
      }
      return hasSingle(role, perm);
    }
    function permText(perm) {
      return Array.isArray(perm) ? perm.join(" + ") : perm;
    }
    function draw() {
      var role = current();
      tabsHost.innerHTML = MOCK.rbacStates
        .map(function (r) {
          return '<button type="button" class="tab' + (r.key === state.key ? " active" : "") + '" data-role="' + r.key + '" role="tab" aria-selected="' + (r.key === state.key ? "true" : "false") + '">' + esc(r.label) + "</button>";
        })
        .join("");
      if (noteHost) noteHost.textContent = role.note + "（演示账号：" + role.account + "）";
      if (navHost) {
        navHost.innerHTML = NAV_PREVIEW.map(function (item) {
          var visible = !item.perm || hasPerm(role, item.perm);
          return (
            '<div class="rbac-nav-row' + (visible ? "" : " denied") + '">' +
            ico(item.icon) + "<span>" + esc(item.label) + "</span>" +
            '<span class="vis">' + (visible ? "显示" : "隐藏 · 缺 " + esc(item.perm)) + "</span></div>"
          );
        }).join("");
      }
      if (btnHost) {
        btnHost.innerHTML = BUTTON_PREVIEW.map(function (item) {
          var allowed = hasPerm(role, item.perm);
          if (allowed) {
            return '<button type="button" class="btn btn-sm btn-ghost" data-demo="触发「' + esc(item.label) + '」">' + esc(item.label) + "</button>";
          }
          return '<span class="btn btn-sm btn-ghost btn-demo-hidden" title="缺少 ' + esc(permText(item.perm)) + '">' + esc(item.label) + " · 隐藏</span>";
        }).join("");
      }
      var deniedTitle = $("#denied-title");
      var deniedDesc = $("#denied-desc");
      var deniedPerm = $("#denied-perm");
      if (deniedTitle && deniedDesc && deniedPerm) {
        if (role.isSuper || !role.denied) {
          deniedTitle.textContent = "超级管理员不受权限限制";
          deniedDesc.textContent = "当前身份 is_superuser = true，绕过全部权限校验，不会出现无权限页；此卡片仅用于演示无权限页样式。";
          deniedPerm.style.display = "none";
        } else {
          deniedTitle.textContent = role.denied.title;
          deniedDesc.textContent = role.denied.desc;
          deniedPerm.textContent = role.denied.perm;
          deniedPerm.style.display = "";
        }
      }
      var userMeta = $(".user-meta");
      if (userMeta) {
        var nameEl = $("strong", userMeta);
        var roleEl = $("small", userMeta);
        if (nameEl) nameEl.textContent = role.account;
        if (roleEl) roleEl.textContent = role.label;
      }
      var avatarEl = $(".user-btn .avatar");
      if (avatarEl) avatarEl.textContent = role.avatar || "";
    }
    tabsHost.addEventListener("click", function (e) {
      var tab = e.target.closest ? e.target.closest("[data-role]") : null;
      if (!tab) return;
      state.key = tab.getAttribute("data-role");
      draw();
    });
    draw();
  }

  /* =========================================================
     页面：智能助手（规划原型）
     ========================================================= */
  function initAssistant() {
    var scroll = $("#chat-scroll");
    if (!scroll) return;
    var sessionsHost = $("#chat-sessions");
    var suggestHost = $("#chat-suggest");
    var input = $("#chat-input");
    var sendBtn = $("#chat-send");
    var sessions = MOCK.assistant.sessions;

    sessionsHost.innerHTML = sessions
      .map(function (s) {
        return (
          '<div class="chat-session' + (s.active ? " active" : "") + '" data-id="' + esc(s.id) + '" role="button" tabindex="0">' +
          "<strong>" + esc(s.title) + "</strong><small>" + esc(s.time) + "</small></div>"
        );
      })
      .join("");
    sessionsHost.addEventListener("click", function (e) {
      var item = e.target.closest ? e.target.closest(".chat-session") : null;
      if (!item) return;
      $$(".chat-session", sessionsHost).forEach(function (s) {
        s.classList.toggle("active", s === item);
      });
      toast("已切换会话「" + item.querySelector("strong").textContent + "」（原型演示）");
    });

    function messageHtml(m) {
      var isUser = m.role === "user";
      return (
        '<div class="msg' + (isUser ? " user" : "") + '">' +
        '<span class="msg-avatar' + (isUser ? "" : " ai") + '">' + (isUser ? esc(m.avatar) : ico("spark")) + "</span>" +
        '<div class="msg-body"><div class="msg-bubble">' + m.html + "</div>" +
        (m.meta ? '<div class="msg-meta">' + esc(m.meta) + "</div>" : "") +
        "</div></div>"
      );
    }
    function renderMessages() {
      scroll.innerHTML = MOCK.assistant.messages.map(messageHtml).join("");
      scroll.scrollTop = scroll.scrollHeight;
    }
    function appendMessage(role, html, meta) {
      var m = { role: role, avatar: role === "user" ? "周" : "ai", html: html, meta: meta || "" };
      scroll.insertAdjacentHTML("beforeend", messageHtml(m));
      scroll.scrollTop = scroll.scrollHeight;
    }
    var suggestions = ["查看本周调用量最高的 Agent", "解释 RBAC 权限匹配规则", "生成一条客服 Prompt 模板"];
    suggestHost.innerHTML = suggestions.map(function (s) { return '<button type="button" class="suggest-chip">' + esc(s) + "</button>"; }).join("");
    suggestHost.addEventListener("click", function (e) {
      var chip = e.target.closest ? e.target.closest(".suggest-chip") : null;
      if (!chip) return;
      if (input) {
        input.value = chip.textContent;
        input.focus();
      }
    });
    function send() {
      if (!input) return;
      var text = input.value.trim();
      if (!text) {
        toast("请输入你想问的问题");
        return;
      }
      appendMessage("user", esc(text).replace(/\n/g, "<br>"), "刚刚");
      input.value = "";
      window.setTimeout(function () {
        appendMessage(
          "assistant",
          "<h4>原型演示回复</h4>已收到你的问题：「" + esc(text) + "」。<br>正式版本会结合平台已配置的模型与知识库生成回答，并附上引用来源。",
          "刚刚 · GPT-4o（模拟）"
        );
      }, 450);
    }
    if (sendBtn) sendBtn.addEventListener("click", send);
    if (input) {
      input.addEventListener("keydown", function (e) {
        if (e.key === "Enter" && !e.shiftKey) {
          e.preventDefault();
          send();
        }
      });
    }
    renderMessages();
  }

  /* =========================================================
     全局：data-demo 按钮提示
     ========================================================= */
  document.addEventListener("click", function (e) {
    var el = e.target.closest ? e.target.closest("[data-demo]") : null;
    if (!el) return;
    demoToast(el.getAttribute("data-demo"));
  });

  var RENDERERS = {
    login: initLogin,
    dashboard: initDashboard,
    agents: initAgents,
    models: initModels,
    providers: initProviders,
    prompts: initPrompts,
    knowledge: initKnowledge,
    tools: initTools,
    conversations: initConversations,
    analytics: initAnalytics,
    users: initUsers,
    roles: initRoles,
    permissions: initPermissions,
    "rbac-states": initRbacStates,
    assistant: initAssistant,
  };

  function boot() {
    var page = document.body.dataset.page;
    if (page && RENDERERS[page]) {
      try {
        RENDERERS[page]();
      } catch (err) {
        if (window.console) console.error("[prototype] render error on " + page, err);
      }
    }
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", boot);
  } else {
    boot();
  }
})();
