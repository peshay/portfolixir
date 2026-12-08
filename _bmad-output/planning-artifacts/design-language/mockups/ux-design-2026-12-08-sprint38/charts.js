// The boards' chart drawings, run in the page: every `.plot[data-chart]`
// is drawn as inline SVG at its box's own size, so a plot fills its slot
// and its type never scales (rule 8 of board 02). Synthetic series only;
// build.js embeds this file and the series into each board.
(function () {
  "use strict";
  var NS = "http://www.w3.org/2000/svg";
  var uid = 0;
  var de = function (min, max) {
    return new Intl.NumberFormat("de-DE", { minimumFractionDigits: min, maximumFractionDigits: max });
  };
  var FMT = {
    eur0: function (v) { return de(0, 0).format(v); },
    num2: function (v) { return de(2, 2).format(v); },
    num0: function (v) { return de(0, 0).format(v); },
    pct1: function (v) { return (v > 0 ? "+" : v < 0 ? "−" : "") + de(1, 1).format(Math.abs(v)) + " %"; },
  };
  function el(name, attrs, parent) {
    var n = document.createElementNS(NS, name);
    for (var k in attrs) n.setAttribute(k, attrs[k]);
    if (parent) parent.appendChild(n);
    return n;
  }
  function text(parent, x, y, cls, s, anchor) {
    var t = el("text", { x: x, y: y, class: cls, "text-anchor": anchor || "start" }, parent);
    t.textContent = s;
    return t;
  }
  // Round steps for an axis: 1, 2, 2.5 or 5 times a power of ten.
  function niceTicks(lo, hi, count) {
    var span = hi - lo || 1;
    var raw = span / (count + 1);
    var pow = Math.pow(10, Math.floor(Math.log10(raw)));
    var step = [1, 2, 2.5, 5, 10].map(function (m) { return m * pow; }).filter(function (s) { return s >= raw; })[0];
    var out = [];
    for (var v = Math.ceil(lo / step) * step; v <= hi + 1e-9; v += step) out.push(Math.round(v / step) * step);
    return out;
  }
  function svgFor(box) {
    var w = Math.floor(box.clientWidth);
    var h = Math.floor(box.clientHeight);
    box.textContent = "";
    var svg = el("svg", { viewBox: "0 0 " + w + " " + h, width: w, height: h, class: "ch", "aria-hidden": "true" }, box);
    return { svg: svg, w: w, h: h };
  }
  // The gutter left of a plot: as wide as its widest value, measured in the
  // page's own type, so a value never stands on the plot or leaves the box.
  function gutterFor(svg, labels, least) {
    var widest = 0;
    labels.forEach(function (s) {
      var t = text(svg, 0, 0, "ch-ax", s);
      widest = Math.max(widest, t.getComputedTextLength());
      svg.removeChild(t);
    });
    return Math.max(least || 0, Math.ceil(widest) + 10);
  }
  function pathOf(xs, ys) {
    return xs.map(function (x, i) { return (i ? "L" : "M") + x.toFixed(1) + " " + ys[i].toFixed(1); }).join("");
  }

  // A course: one line with the area under it, hairlines at round values,
  // the labels outside the plot. spec.mini draws the miniature (no axis).
  function course(box, spec) {
    var c = svgFor(box), svg = c.svg, w = c.w, h = c.h;
    var v = spec.v, n = v.length;
    var mini = !!spec.mini;
    var fmt = FMT[spec.fmt || "eur0"];
    var gut = 0;
    var top = mini ? 3 : spec.spans && spec.spans.some(function (s) { return s.label; }) ? 20 : 8;
    var bot = mini ? 3 : 22;
    var right = mini ? 2 : 8;
    var lo = Math.min.apply(null, v.concat(spec.cmp || [])), hi = Math.max.apply(null, v.concat(spec.cmp || []));
    var pad = (hi - lo || 1) * (mini ? 0.12 : 0.08);
    var y0 = spec.zero ? Math.min(0, lo - pad) : lo - pad, y1 = hi + pad;
    var ticks = mini ? [] : niceTicks(y0, y1, spec.ticks || 3);
    if (ticks.length) { y0 = Math.min(y0, ticks[0]); gut = gutterFor(svg, ticks.map(fmt)); }
    var X = function (i) { return gut + (i / (n - 1)) * (w - gut - right); };
    var Y = function (val) { return top + (1 - (val - y0) / (y1 - y0)) * (h - top - bot); };
    var base = h - bot;
    var id = "g" + ++uid;
    var defs = el("defs", {}, svg);
    var grad = el("linearGradient", { id: id, x1: 0, y1: 0, x2: 0, y2: 1 }, defs);
    el("stop", { offset: "0", class: "ch-stop-a" }, grad);
    el("stop", { offset: "1", class: "ch-stop-b" }, grad);
    ticks.forEach(function (t) {
      el("line", { x1: gut, x2: w - right, y1: Y(t), y2: Y(t), class: "ch-grid" }, svg);
      text(svg, gut - 8, Y(t) + 4, "ch-ax", fmt(t), "end");
    });
    (spec.spans || []).forEach(function (s) {
      var xa = X(s.a * (n - 1)), xb = X(s.b * (n - 1));
      el("rect", { x: xa, y: top, width: xb - xa, height: base - top, class: "ch-span" + (s.run ? " is-open" : "") }, svg);
      el("line", { x1: xa, x2: xa, y1: top, y2: base, class: "ch-span-edge" }, svg);
      if (!s.run) el("line", { x1: xb, x2: xb, y1: top, y2: base, class: "ch-span-edge" }, svg);
      // A span's name stands on the plot only where it fits whole inside
      // its own span; the legend under the plot names every span.
      if (s.label) {
        var lab = text(svg, xa + 4, 13, "ch-ax ch-span-label", s.label);
        if (lab.getComputedTextLength() + 8 > xb - xa) svg.removeChild(lab);
      }
    });
    var xs = v.map(function (_, i) { return X(i); }), ys = v.map(Y);
    if (spec.area !== "none") {
      el("path", { d: pathOf(xs, ys) + "L" + xs[n - 1].toFixed(1) + " " + base + "L" + xs[0].toFixed(1) + " " + base + "Z", fill: "url(#" + id + ")", class: "ch-area" }, svg);
    }
    if (spec.cmp) el("path", { d: pathOf(xs, spec.cmp.map(Y)), class: "ch-cmp" }, svg);
    el("path", { d: pathOf(xs, ys), class: "ch-line" }, svg);
    if (!mini && spec.dot !== false) el("circle", { cx: xs[n - 1], cy: ys[n - 1], r: 4, class: "ch-dot" }, svg);
    if (!mini && spec.xl) {
      spec.xl.forEach(function (lab, i) {
        var x = gut + (i / (spec.xl.length - 1)) * (w - gut - right);
        text(svg, x, h - 5, "ch-ax", lab, i === 0 ? "start" : i === spec.xl.length - 1 ? "end" : "middle");
      });
    }
  }

  // Parts of a whole over time: stacked bands in each category's colour at
  // one strength, each with its own colour as the top edge.
  function bands(box, spec) {
    var c = svgFor(box), svg = c.svg, w = c.w, h = c.h;
    var S = spec.series, n = S[0].v.length;
    var gut = 0, top = 8, bot = 22, right = 8;
    var tot = S[0].v.map(function (_, i) { return S.reduce(function (a, s) { return a + s.v[i]; }, 0); });
    var hi = Math.max.apply(null, tot) * 1.05;
    var ticks = niceTicks(0, hi, 3);
    gut = gutterFor(svg, ticks.map(FMT.eur0));
    var X = function (i) { return gut + (i / (n - 1)) * (w - gut - right); };
    var Y = function (val) { return top + (1 - val / hi) * (h - top - bot); };
    ticks.forEach(function (t) {
      el("line", { x1: gut, x2: w - right, y1: Y(t), y2: Y(t), class: "ch-grid" }, svg);
      text(svg, gut - 8, Y(t) + 4, "ch-ax", FMT.eur0(t), "end");
    });
    var acc = S[0].v.map(function () { return 0; });
    S.forEach(function (s) {
      var lower = acc.slice();
      acc = acc.map(function (a, i) { return a + s.v[i]; });
      var upper = acc;
      var xs = upper.map(function (_, i) { return X(i); });
      var d = pathOf(xs, upper.map(Y));
      for (var i = n - 1; i >= 0; i--) d += "L" + xs[i].toFixed(1) + " " + Y(lower[i]).toFixed(1);
      el("path", { d: d + "Z", fill: s.c, class: "ch-part", style: spec.strength ? "fill-opacity:" + spec.strength : "" }, svg);
      if (spec.edge !== false) el("path", { d: pathOf(xs, upper.map(Y)), stroke: s.c, class: "ch-part-edge" }, svg);
    });
    (spec.xl || []).forEach(function (lab, i) {
      var x = gut + (i / (spec.xl.length - 1)) * (w - gut - right);
      text(svg, x, h - 5, "ch-ax", lab, i === 0 ? "start" : i === spec.xl.length - 1 ? "end" : "middle");
    });
  }

  // The cycle's course since the last halving on a logarithmic axis, the
  // halvings as rules and the two analog bands as spans: a window in time
  // by a range in price. spec.labels names the bands outside the lines.
  function cycle(box, spec) {
    var c = svgFor(box), svg = c.svg, w = c.w, h = c.h;
    var lab = !!spec.labels;
    var gut = gutterFor(svg, spec.ticks.map(FMT.num0)), top = lab ? 22 : 8, bot = 22, right = 8;
    var lo = Math.log(spec.min), hi = Math.log(spec.max);
    var X = function (t) { return gut + t * (w - gut - right); };
    var Y = function (p) { return top + (1 - (Math.log(p) - lo) / (hi - lo)) * (h - top - bot); };
    var base = h - bot;
    var id = "g" + ++uid;
    var grad = el("linearGradient", { id: id, x1: 0, y1: 0, x2: 0, y2: 1 }, el("defs", {}, svg));
    el("stop", { offset: "0", class: "ch-stop-a" }, grad);
    el("stop", { offset: "1", class: "ch-stop-b" }, grad);
    spec.ticks.forEach(function (t) {
      el("line", { x1: gut, x2: w - right, y1: Y(t), y2: Y(t), class: "ch-grid" }, svg);
      text(svg, gut - 8, Y(t) + 4, "ch-ax", FMT.num0(t), "end");
    });
    spec.bands.forEach(function (b) {
      el("rect", { x: X(b.a), y: Y(b.hi), width: X(b.b) - X(b.a), height: Y(b.lo) - Y(b.hi), class: "ch-band" + (b.open ? " is-open" : "") }, svg);
      // A band's name stands in the free room beside its band (b.lt, a
      // point in time), never across a rule.
      if (lab) text(svg, X(b.lt === undefined ? b.a : b.lt), b.lt === undefined ? Y(b.hi) - 6 : (Y(b.hi) + Y(b.lo)) / 2 + 4, "ch-ax ch-band-label", b.label);
    });
    spec.halvings.forEach(function (hv) {
      el("line", { x1: X(hv.t), x2: X(hv.t), y1: top, y2: base, class: "ch-rule" + (hv.est ? " is-est" : "") }, svg);
      if (hv.label) text(svg, X(hv.t), h - 5, "ch-ax", hv.label, hv.t < 0.1 ? "start" : "middle");
    });
    var n = spec.v.length;
    var from = spec.from || 0;
    var xs = spec.v.map(function (_, i) { return X(from + (i / (n - 1)) * (spec.today - from)); }), ys = spec.v.map(Y);
    el("path", { d: pathOf(xs, ys) + "L" + xs[n - 1].toFixed(1) + " " + base + "L" + xs[0].toFixed(1) + " " + base + "Z", fill: "url(#" + id + ")" }, svg);
    el("path", { d: pathOf(xs, ys), class: "ch-line" }, svg);
    el("circle", { cx: xs[n - 1], cy: ys[n - 1], r: 4, class: "ch-dot" }, svg);
    el("line", { x1: X(spec.today), x2: X(spec.today), y1: top, y2: base, class: "ch-today" }, svg);
    if (lab) text(svg, X(spec.today), h - 5, "ch-ax", "heute", "middle");
    if (spec.end) text(svg, w - right, h - 5, "ch-ax", spec.end, "end");
  }

  var KIND = { course: course, bands: bands, cycle: cycle };
  function drawAll() {
    document.querySelectorAll(".plot[data-chart]").forEach(function (box) {
      var spec = JSON.parse(box.getAttribute("data-chart"));
      KIND[spec.type](box, spec);
    });
  }
  // Drawn once the page's own font is in, so a measured label is measured
  // in the type it is shown in.
  var ready = document.fonts && document.fonts.ready ? document.fonts.ready : Promise.resolve();
  window.addEventListener("load", function () {
    ready.then(function () { drawAll(); document.documentElement.setAttribute("data-charts", "drawn"); });
  });
})();
