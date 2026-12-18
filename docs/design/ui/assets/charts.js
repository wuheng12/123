/* =========================================================
   辰光 Agent · 轻量 SVG 图表（零依赖）
   ========================================================= */
(function () {
  var NS = "http://www.w3.org/2000/svg";
  var uid = 0;

  function svgEl(tag, attrs) {
    var node = document.createElementNS(NS, tag);
    if (attrs) {
      Object.keys(attrs).forEach(function (k) {
        node.setAttribute(k, attrs[k]);
      });
    }
    return node;
  }

  function clear(node) {
    while (node.firstChild) node.removeChild(node.firstChild);
  }

  function smoothPath(points) {
    if (!points.length) return "";
    if (points.length === 1) return "M" + points[0].x + "," + points[0].y;
    var d = "M" + points[0].x + " " + points[0].y;
    for (var i = 0; i < points.length - 1; i++) {
      var p0 = points[i - 1] || points[i];
      var p1 = points[i];
      var p2 = points[i + 1];
      var p3 = points[i + 2] || p2;
      var c1x = p1.x + (p2.x - p0.x) / 6;
      var c1y = p1.y + (p2.y - p0.y) / 6;
      var c2x = p2.x - (p3.x - p1.x) / 6;
      var c2y = p2.y - (p3.y - p1.y) / 6;
      d += " C" + c1x + " " + c1y + " " + c2x + " " + c2y + " " + p2.x + " " + p2.y;
    }
    return d;
  }

  function niceMax(value) {
    if (value <= 0) return 1;
    var exp = Math.pow(10, Math.floor(Math.log(value) / Math.LN10));
    var f = value / exp;
    var nice = f <= 1 ? 1 : f <= 2 ? 2 : f <= 2.5 ? 2.5 : f <= 5 ? 5 : 10;
    return nice * exp;
  }

  window.Charts = {
    /* 迷你趋势线 */
    sparkline: function (container, data, opts) {
      opts = opts || {};
      clear(container);
      if (!data || data.length < 2) return;
      var w = 160;
      var h = 34;
      var pad = 2;
      var min = Math.min.apply(null, data);
      var max = Math.max.apply(null, data);
      var span = max - min || 1;
      var color = opts.color || "#1e6fe0";
      var id = "spark-grad-" + uid++;
      var svg = svgEl("svg", {
        viewBox: "0 0 " + w + " " + h,
        preserveAspectRatio: "none",
        role: "img",
        "aria-hidden": "true",
      });
      var defs = svgEl("defs");
      var grad = svgEl("linearGradient", { id: id, x1: "0", y1: "0", x2: "0", y2: "1" });
      grad.appendChild(svgEl("stop", { offset: "0%", "stop-color": color, "stop-opacity": "0.22" }));
      grad.appendChild(svgEl("stop", { offset: "100%", "stop-color": color, "stop-opacity": "0" }));
      defs.appendChild(grad);
      svg.appendChild(defs);

      var pts = data.map(function (v, i) {
        return {
          x: pad + (i * (w - pad * 2)) / (data.length - 1),
          y: h - pad - ((v - min) / span) * (h - pad * 2),
        };
      });
      var line = smoothPath(pts);
      var area = line + " L" + (w - pad) + " " + h + " L" + pad + " " + h + " Z";
      svg.appendChild(svgEl("path", { d: area, fill: "url(#" + id + ")" }));
      svg.appendChild(
        svgEl("path", {
          d: line,
          fill: "none",
          stroke: color,
          "stroke-width": "1.8",
          "stroke-linecap": "round",
          "stroke-linejoin": "round",
        })
      );
      var last = pts[pts.length - 1];
      svg.appendChild(svgEl("circle", { cx: last.x, cy: last.y, r: "2.2", fill: color }));
      container.appendChild(svg);
    },

    /* 面积 / 折线图 */
    area: function (container, cfg) {
      clear(container);
      var width = container.clientWidth || 640;
      var height = container.clientHeight || 220;
      if (width < 40) width = 640;
      if (height < 40) height = 220;
      var pad = { top: 14, right: 16, bottom: 26, left: 42 };
      var innerW = width - pad.left - pad.right;
      var innerH = height - pad.top - pad.bottom;
      var labels = cfg.labels || [];
      var series = cfg.series || [];
      var all = [];
      series.forEach(function (s) {
        all = all.concat(s.data || []);
      });
      if (!all.length) return;
      var max = niceMax(Math.max.apply(null, all) * 1.08);
      var min = 0;
      var svg = svgEl("svg", {
        viewBox: "0 0 " + width + " " + height,
        preserveAspectRatio: "none",
        role: "img",
        "aria-hidden": "true",
      });

      // 水平网格
      var ticks = 4;
      for (var t = 0; t <= ticks; t++) {
        var val = min + ((max - min) * t) / ticks;
        var y = pad.top + innerH - (innerH * t) / ticks;
        svg.appendChild(
          svgEl("line", {
            x1: pad.left,
            y1: y.toFixed(1),
            x2: width - pad.right,
            y2: y.toFixed(1),
            stroke: t === 0 ? "#c2d5e9" : "#e9f1f9",
            "stroke-width": "1",
            "stroke-dasharray": t === 0 ? "" : "3 5",
          })
        );
        var label = svgEl("text", {
          x: pad.left - 8,
          y: (y + 3.5).toFixed(1),
          "text-anchor": "end",
          "font-size": "10.5",
          "font-family": "JetBrains Mono, Consolas, monospace",
          fill: "#8aa0ba",
        });
        label.textContent = val >= 100 ? Math.round(val) : val.toFixed(val < 10 ? 1 : 0);
        svg.appendChild(label);
      }

      // X 轴标签
      var step = Math.max(1, Math.ceil(labels.length / 8));
      var lastIdx = labels.length - 1;
      var shown = [];
      for (var li = 0; li < labels.length; li += step) shown.push(li);
      if (shown[shown.length - 1] !== lastIdx) {
        if (lastIdx - shown[shown.length - 1] <= 1) shown.pop();
        shown.push(lastIdx);
      }
      shown.forEach(function (i) {
        var lb = labels[i];
        var x = pad.left + (labels.length > 1 ? (i * innerW) / (labels.length - 1) : 0);
        var text = svgEl("text", {
          x: x.toFixed(1),
          y: height - 7,
          "text-anchor": i === lastIdx ? "end" : i === 0 ? "start" : "middle",
          "font-size": "10.5",
          "font-family": "JetBrains Mono, Consolas, monospace",
          fill: "#8aa0ba",
        });
        text.textContent = lb;
        svg.appendChild(text);
      });

      var defs = svgEl("defs");
      series.forEach(function (s, si) {
        var gid = "area-grad-" + uid++;
        var grad = svgEl("linearGradient", { id: gid, x1: "0", y1: "0", x2: "0", y2: "1" });
        grad.appendChild(svgEl("stop", { offset: "0%", "stop-color": s.color, "stop-opacity": si === 0 ? "0.24" : "0.1" }));
        grad.appendChild(svgEl("stop", { offset: "100%", "stop-color": s.color, "stop-opacity": "0" }));
        defs.appendChild(grad);
      });
      svg.appendChild(defs);

      series.forEach(function (s, si) {
        var pts = (s.data || []).map(function (v, i) {
          return {
            x: pad.left + (s.data.length > 1 ? (i * innerW) / (s.data.length - 1) : 0),
            y: pad.top + innerH - ((v - min) / (max - min)) * innerH,
          };
        });
        if (!pts.length) return;
        var line = smoothPath(pts);
        // 最后一个可见渐变需要引用本次循环内追加的 defs 顺序：重新查找
        var grads = svg.querySelectorAll("linearGradient");
        var gid = grads[si] ? grads[si].getAttribute("id") : "";
        var areaPath = line + " L" + pts[pts.length - 1].x + " " + (pad.top + innerH) + " L" + pts[0].x + " " + (pad.top + innerH) + " Z";
        svg.appendChild(svgEl("path", { d: areaPath, fill: "url(#" + gid + ")" }));
        svg.appendChild(
          svgEl("path", {
            d: line,
            fill: "none",
            stroke: s.color,
            "stroke-width": si === 0 ? "2.4" : "2",
            "stroke-linecap": "round",
            "stroke-linejoin": "round",
            "stroke-dasharray": s.dashed ? "5 5" : "",
          })
        );
        // 末端高亮圆点
        var last = pts[pts.length - 1];
        svg.appendChild(svgEl("circle", { cx: last.x, cy: last.y, r: "3.6", fill: "#fff", stroke: s.color, "stroke-width": "2.2" }));
      });

      container.appendChild(svg);
    },

    /* 环形图 */
    donut: function (container, data, opts) {
      opts = opts || {};
      clear(container);
      var size = 164;
      var cx = 82;
      var cy = 82;
      var r = 58;
      var stroke = 18;
      var circ = 2 * Math.PI * r;
      var total = data.reduce(function (sum, d) {
        return sum + d.value;
      }, 0) || 1;
      var svg = svgEl("svg", {
        viewBox: "0 0 " + size + " " + size,
        role: "img",
        "aria-hidden": "true",
      });
      svg.appendChild(
        svgEl("circle", {
          cx: cx,
          cy: cy,
          r: r,
          fill: "none",
          stroke: "#eaf2fb",
          "stroke-width": stroke,
        })
      );
      var offset = 0;
      data.forEach(function (d) {
        var len = (d.value / total) * circ;
        var seg = svgEl("circle", {
          cx: cx,
          cy: cy,
          r: r,
          fill: "none",
          stroke: d.color,
          "stroke-width": stroke,
          "stroke-dasharray": len.toFixed(2) + " " + (circ - len).toFixed(2),
          "stroke-dashoffset": (-offset).toFixed(2),
          transform: "rotate(-90 " + cx + " " + cy + ")",
        });
        svg.appendChild(seg);
        offset += len;
      });
      var val = svgEl("text", {
        x: cx,
        y: cy + 2,
        "text-anchor": "middle",
        "font-size": "22",
        "font-weight": "600",
        "font-family": "Space Grotesk, Noto Sans SC, sans-serif",
        fill: "#0f2238",
      });
      val.textContent = opts.centerValue || "";
      svg.appendChild(val);
      var lab = svgEl("text", {
        x: cx,
        y: cy + 18,
        "text-anchor": "middle",
        "font-size": "10.5",
        "font-family": "Noto Sans SC, sans-serif",
        fill: "#647c99",
      });
      lab.textContent = opts.centerLabel || "";
      svg.appendChild(lab);
      container.appendChild(svg);
    },
  };
})();
