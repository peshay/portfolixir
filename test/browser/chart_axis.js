// The words and pins on a chart, measured as they are drawn and driven by
// test/browser/chart_axis_test.exs, which boots the endpoint and passes the
// base URL, the signed locale cookie and the ids it needs as JSON in the only
// argument. A chart is drawn in the units of its viewBox and scaled to the
// page; a client script writes the scale its words undo. LiveViewTest runs no
// script and scales nothing, so no other test sees a label of 3 px, a value
// cut off at the chart's edge or an exported file without its words.
//
// Each page is opened once, in German, and asked for its rows of every
// question (`measuring`, measure.js).
"use strict";

const fs = require("fs");
const { settle } = require("./settle");
const { PHONE, DESKTOP, measuring } = require("./measure");

const { ids, open, resize, row, survey } = measuring(["sizes", "places", "halos", "file"]);

const SECURITY = ".chart-frame svg.security-chart";
const LINES = ".stack-figure__chart svg.lines-chart";

// In the page: what a measurement asks of a chart, whose units become CSS
// pixels through the matrix each of its elements is drawn with.
function charts() {
  const scale = (el) => el.getScreenCTM().a;
  const point = (text, at) => new DOMPoint(at.x, at.y).matrixTransform(text.getScreenCTM());
  const words = (text) => text.textContent.trim();
  const start = (text) => point(text, text.getStartPositionOfChar(0));
  // How large a text of the chart is on the page.
  const size = (text) => parseFloat(getComputedStyle(text).fontSize) * scale(text);
  // Each value with the grid line it names: where its words start, end and
  // stand, in CSS pixels, and whether it is the top one.
  const values = (svg) => {
    const lines = Array.from(svg.querySelectorAll(".chart-axes line")).map((line) => {
      const [m, x, y] = [line.getScreenCTM(), line.x1.baseVal.value, line.y1.baseVal.value];
      const at = new DOMPoint(x, y).matrixTransform(m);
      return { left: at.x, y: at.y, unit: y };
    });
    return Array.from(svg.querySelectorAll(".chart-axis-labels .chart-axis-y")).map((text) => {
      const line = lines.find((line) => Math.abs(line.unit - text.y.baseVal[0].value) < 0.5);
      const [first, last] = [start(text), point(text, text.getEndPositionOfChar(text.getNumberOfChars() - 1))];
      const box = text.getBBox();
      const [middle, foot] = [box.height / 2, box.height].map((down) => point(text, { x: box.x, y: box.y + down }).y);
      return { words: words(text), top: text.classList.contains("is-top"), start: first.x, end: last.x, base: first.y, middle, foot, line };
    });
  };
  // A chart of the page, or the exported one beside it.
  const find = (svg) => (svg === "the file" ? window.file : document.querySelector(svg));
  window.chart = { scale, size, start, values, words, find };
}

async function visit(page, path, width = DESKTOP) {
  await open(page, path);
  if (width !== DESKTOP) await resize(page, width);
  await page.evaluate(charts);
}

// Every word of a chart as large as the page draws it, whatever the chart's
// own width; the words' own colour and font.
function sizes(page, label, svg, selector, size, { wanted = {}, question = "sizes" } = {}) {
  return row(page, question, label, ({ svg, selector, size, wanted }) => {
    const texts = Array.from(chart.find(svg).querySelectorAll(selector));
    if (texts.length === 0) return ["it has no words"];
    return texts.flatMap((text) => {
      const [name, drawn] = ["„" + chart.words(text) + "“", chart.size(text)];
      return [
        ...(Math.abs(drawn - size) > 0.15 ? [name + " is " + drawn.toFixed(1) + " px, not " + size] : []),
        ...layout.differs(text, wanted).map((finding) => name + ": " + finding)
      ];
    });
  }, { svg, selector, size, wanted });
}

// Where the values stand: left of the plot, ending at its edge, level with
// their line; or in the plot, starting 4 px in, 3 px above it, the top one
// level with its own.
function places(page, label, svg, inside, question = "places") {
  return row(page, question, label, ({ svg, inside }) => {
    const el = chart.find(svg);
    const box = layout.box(el);
    const values = chart.values(el);
    if (values.length < 3) return ["it has " + values.length + " values"];
    return values.flatMap(({ words, top, start, end, base, middle, foot, line }) => {
      const name = "„" + words + "“ ";
      if (!line) return [name + "names no line"];
      const findings = [];
      if (start < box.left - 0.5 || end > box.right + 0.5) findings.push(name + "is cut off");
      if (inside && Math.abs(start - line.left - 4) > 1) findings.push(name + "starts " + (start - line.left).toFixed(1) + " px into the plot, not 4");
      if (!inside && (end > line.left || line.left - end > 8)) findings.push(name + "ends " + (line.left - end).toFixed(1) + " px left of the plot");
      if (inside && !top && Math.abs(line.y - base - 3) > 0.5) findings.push(name + "stands " + (line.y - base).toFixed(1) + " px above its line, not 3");
      if (inside && !top && foot > line.y + 0.5) findings.push(name + "is struck through by its line");
      if ((top || !inside) && Math.abs(middle - line.y) > 2.5) findings.push(name + "is " + Math.abs(middle - line.y).toFixed(1) + " px off its line");
      return findings;
    });
  }, { svg, inside });
}

// A halo in the colour that is painted under it, beneath the glyph it
// surrounds.
function halo(page, label, svg, selector, width, question = "halos") {
  return row(page, question, label, ({ svg, selector, width }) => {
    const root = chart.find(svg);
    const el = root.querySelector(selector);
    if (!el) return ["it is not drawn"];
    const s = getComputedStyle(el);
    const findings = [];
    const [stroke, ground] = [layout.painted([s.stroke]), layout.ground(root)];
    if (stroke.slice(0, 3).join(", ") !== ground) findings.push("it is " + stroke.slice(0, 3).join(", ") + " on " + ground);
    if (width !== null) {
      const drawn = parseFloat(s.strokeWidth) * chart.scale(el);
      if (Math.abs(drawn - width) > 0.1) findings.push("it is " + drawn.toFixed(1) + " px wide, not " + width);
      if (!s.paintOrder.startsWith("stroke") || s.strokeLinejoin !== "round") findings.push("it lies over the words");
    }
    return findings;
  }, { svg, selector, width });
}

// The file a press on an export button saves.
async function exported(page, format) {
  const [download] = await Promise.all([page.waitForEvent("download"), page.click("[data-chart-export='" + format + "']")]);
  return fs.readFileSync(await download.path());
}

// The exported drawing beside the page, out of the reach of its stylesheet,
// as a viewer shows it.
async function show(page) {
  const text = (await exported(page, "svg")).toString("utf8");
  await page.evaluate((text) => {
    const host = document.createElement("div");
    host.style.cssText = "all: initial; position: absolute; top: 0; left: 0;";
    const svg = new DOMParser().parseFromString(text, "image/svg+xml").documentElement;
    host.attachShadow({ mode: "open" }).append(document.importNode(svg, true));
    document.body.append(host);
    window.file = host.shadowRoot.firstElementChild;
  }, text);
}

// A note's pin: its head 12 px across in a rim of 1.5 px, its glyph 5 px in
// the head's middle, its count 9 px right of that.
function pin(page, label, svg, question) {
  return row(page, question, label, (svg) => {
    const el = chart.find(svg).querySelector(".note-pin:has(.note-pin__count):has(.note-pin__glyph)");
    if (!el) return ["no pin has a glyph and a count"];
    const [head, glyph, count] = [".note-pin__head", ".note-pin__glyph", ".note-pin__count"].map((part) => el.querySelector(part));
    const s = getComputedStyle(head);
    const m = head.getScreenCTM();
    const middle = new DOMPoint(head.cx.baseVal.value, head.cy.baseVal.value).matrixTransform(m);
    const box = glyph.getBBox();
    const centre = new DOMPoint(box.x + box.width / 2, box.y + box.height / 2).matrixTransform(glyph.getScreenCTM());
    const drawn = {
      "its head's radius": [parseFloat(s.r) * m.a, 6],
      "its rim": [parseFloat(s.strokeWidth) * m.a, 1.5],
      "its glyph's width": [box.width * chart.scale(glyph), 5],
      "from its middle to its glyph's": [centre.x - middle.x, 0],
      "from its middle to its count": [chart.start(count).x - middle.x, 9],
      "its count's size": [chart.size(count), 10]
    };
    return Object.entries(drawn).filter(([, [is, should]]) => Math.abs(is - should) > 0.3).map(([what, [is, should]]) => what + ": " + is.toFixed(1) + " px, not " + should);
  }, svg);
}

async function desktop(page) {
  await visit(page, "/securities/" + ids.noted + "?tab=chart");
  await sizes(page, "a security's axis", SECURITY, ".chart-axis-labels text", 9);
  await places(page, "a security's values", SECURITY, false);
  await show(page);
  // On a wide page the file has the chart's own size: each part of it is
  // where the page draws it, and looks the same.
  await row(page, "file", "a wide chart", (svg) => {
    const [source, file] = [document.querySelector(svg), window.file];
    const [from, to] = [source, file].map((el) => Array.from(el.querySelectorAll("*")));
    if (from.length !== to.length) return ["it has " + to.length + " parts, the chart " + from.length];
    const at = (el, root) => {
      const [box, edge] = [layout.box(el), layout.box(root)];
      return [box.left - edge.left, box.top - edge.top, box.width, box.height];
    };
    const drawn = (el) => layout.drawn(el) && typeof el.getBBox === "function" && !el.closest("title, defs, clipPath");
    return from.flatMap((el, i) => {
      if (!drawn(el)) return [];
      const name = el.tagName + "." + el.getAttribute("class") + (el.tagName === "text" ? " „" + chart.words(el) + "“" : "");
      const [here, there] = [at(el, source), at(to[i], file)];
      const [a, b] = [getComputedStyle(el), getComputedStyle(to[i])];
      const look = ["fill", "stroke", "strokeWidth", "strokeDasharray", "paintOrder", "opacity", "fontFamily", "fontWeight"].filter((p) => a[p] !== b[p]);
      return [
        ...(here.some((v, k) => Math.abs(v - there[k]) > 1) ? [name + " is at " + there.map((v) => v.toFixed(0)) + ", not " + here.map((v) => v.toFixed(0))] : []),
        ...look.map((p) => name + ": " + p + " is " + b[p] + ", not " + a[p])
      ];
    }).slice(0, 12);
  }, SECURITY);
}

async function phone(page) {
  await visit(page, "/securities/" + ids.noted + "?tab=chart", PHONE);
  await sizes(page, "a security's axis", SECURITY, ".chart-axis-labels text", 9);
  await places(page, "a security's values", SECURITY, true);
  await pin(page, "a note's pin", SECURITY, "sizes");
  // A patch rewrites the frame, and the words keep their size and place.
  await page.click("[phx-click='set_detail_range'][phx-value-range='1Y']");
  await settle(page);
  await sizes(page, "a security's axis over a year", SECURITY, ".chart-axis-labels text", 9);
  await places(page, "a security's values over a year", SECURITY, true);

  for (const theme of ["light", "dark"]) {
    await page.emulateMedia({ colorScheme: theme });
    await halo(page, "a value's, " + theme, SECURITY, ".chart-axis-y", 3);
    await halo(page, "a booking's, " + theme, SECURITY, ".tx-marker", null);
  }
  // The file of a phone's chart is 640 px wide: its words have their size in
  // it, and its ground is the chart's own, in the dark as well.
  await show(page);
  await sizes(page, "a phone's words", "the file", ".chart-axis-labels text", 9, { question: "file" });
  await places(page, "a phone's values", "the file", true, "file");
  await pin(page, "a phone's pin", "the file", "file");
  await halo(page, "a value's halo", "the file", ".chart-axis-y", 3, "file");
  await sizes(page, "the chart that was exported", SECURITY, ".chart-axis-labels text", 9, { question: "file" });
  const png = (await exported(page, "png")).toString("base64");
  await row(page, "file", "a phone's picture", async ({ png, svg }) => {
    const image = new Image();
    image.src = "data:image/png;base64," + png;
    await image.decode();
    const canvas = Object.assign(document.createElement("canvas"), { width: image.width, height: image.height });
    const pen = canvas.getContext("2d");
    pen.drawImage(image, 0, 0);
    const [corner, ground] = [Array.from(pen.getImageData(1, 1, 1, 1).data).slice(0, 3).join(", "), layout.ground(document.querySelector(svg))];
    return [
      ...(image.width === 640 ? [] : ["it is " + image.width + " px wide"]),
      ...(corner === ground ? [] : ["its ground is " + corner + ", the chart's " + ground])
    ];
  }, { png, svg: SECURITY });
  await page.emulateMedia({ colorScheme: "light" });
}

async function edges(page) {
  // A value too wide for the gutter moves in on a wide page too.
  await visit(page, "/securities/" + ids.dear + "?tab=chart");
  await places(page, "a dear security's values", SECURITY, true);
  await visit(page, "/securities/" + ids.quiet + "?tab=chart", PHONE);
  await sizes(page, "a chart without quotes", SECURITY, ".no-quotes text", 13);
}

// The chart of the levels' returns, which has a script of its own.
async function levels(page) {
  const voice = { fill: "var(--color-text-muted)", fontFamily: "var(--font-mono, ui-monospace, monospace)" };
  await visit(page, "/portfolio?level=category&scale=ttwror&period=1y");
  await sizes(page, "the levels' axis", LINES, ".chart-axis-labels text", 9, { wanted: voice });
  await places(page, "the levels' values", LINES, true);
  await resize(page, PHONE);
  await sizes(page, "the levels' axis", LINES, ".chart-axis-labels text", 9, { wanted: voice });
  await places(page, "the levels' values", LINES, true);
  await halo(page, "a level value's", LINES, ".chart-axis-y", 3);
  // Back in a period it has read, the chart is patched in its place.
  const first = await page.evaluate((lines) => layout.one(lines + " .chart-axis-x").textContent, LINES);
  const days = (same) => page.waitForFunction(([lines, first, same]) => {
    const day = document.querySelector(lines + " .chart-axis-x");
    return day && (day.textContent === first) === same;
  }, [LINES, first, same]);
  const period = (name) => page.click("[phx-click='select_period'][phx-value-period='" + name + "']");
  await period("max");
  await days(false);
  await period("1y");
  await days(true);
  await settle(page);
  await sizes(page, "the levels' axis back in its period", LINES, ".chart-axis-labels text", 9);
}

survey([desktop, phone, edges, levels]);
