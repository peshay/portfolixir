// The chart language measured in a real browser (ADR-0062's amendment of
// 2026-12-08, point 1; board 02 A of
// `design-language/mockups/ux-design-2026-12-08-sprint38/`; Sprint 38 K1),
// driven by test/browser/chart_language_test.exs, which boots the
// endpoint on the review seed, stores a fresh copy of each starter
// dashboard and the gallery's dashboards (every kind in every grid size),
// and passes the base URL, the mode and the dashboards' ids as JSON in the
// only argument.
//
// A plot is a figure the language draws (`[data-chart]`) or, outside one,
// an `svg` in a tile at least 48 px high and 120 px wide (a plot the
// language does not draw yet; the miniature of an S is 32 px and none).
// In a „Zeile“ item (`data-size='row'`) the language's own plots are
// measured (the allocation's ring, Sprint 38 K3; the closing act: the walk
// left row items out, and the ring went unmeasured), by every rule but the
// slot's and the course's weight, and so are the page sections' charts,
// the shared chart's frame (`.chart-frame`: „Wertentwicklung“'s return
// chart and the snapshot comparison, Sprint 39 A1, #1594), by the same
// rules: their type is the language's, their values beside the plot. A row
// item's layout and its line weights are the page sections' own. On
// each dashboard, light and dark, at windows of
// 1200 x 900, 834 x 1112 and 760 x 580 (the 12-column grid) and of
// 700 x 900, 360 x 800 and 393 x 852 (the two narrow classes, Sprint 39
// W2; 360 px, the narrowest phone, since the closing act: the section's
// values touched there and nothing measured it), in the page's own Inter
// and in DejaVu Sans (fonts.js), every plot:
//
// - draws its type at 12 px or more, in the interface's type (the first
//   family the body's font names), inside its plot and across no rule
//   (rule 5; a hairline, a span's edge, a halving), and no text over
//   another (Sprint 39 A1: at 393 px a value and a date lay over each
//   other at the section's origin);
// - sets its axis' values and dates beside the plot (rule 4): no value
//   (`plot-value`, `plot-date`, the shared chart's `chart-axis-y` and
//   `chart-axis-x`) reaches into the drawing area, the box its hairlines
//   span (Sprint 39 A1: the section's values stood on the plot under
//   760 px);
// - in a page section's chart, keeps a gap of at least half a line
//   between two neighbouring values of its gutter, so their centres stand
//   one and a half lines apart or more (the closing act's design critic:
//   at 360 px the section's five values overlapped by 0.7 px, at 393 px
//   they stood 2 px apart, on a plot 60 and 71 px high);
// - is at least 95 % as high as its slot (rule 8): the closest
//   `[data-plot-slot]` around it, else its tile's body slot; and where it
//   has such a slot of its own, the slot and its legend beside it stand
//   whole inside the body;
// - off the grid, where its tile has no fixed height (a dashboard under
//   720 px), the plot of an L or an XL is 56 % of its tile's width high,
//   at least 160 px and at most 280 px (rule 8 as ADR-0062's amendment of
//   2026-12-10, point 2, makes it precise: „fills its slot“ has no
//   meaning where the slot has no height; Sprint 39 W2). Its slot rule
//   above still holds: the slot is then as high as the plot. In a tile
//   under 440 px nothing of the tile stands beside the plot, and the
//   plot stands inside its tile (point 4: a plot beside its legend, the
//   bands beside the cycle, stand one under the other there);
// - draws no opaque block (rules 2 and 3): no filled shape larger than a
//   twentieth of the plot whose fill reaches an opacity of 0.5;
// - draws the day's mark, which its legend names, and the legend's swatch
//   at 3:1 or more against their ground, and sets a box's name in
//   proportional figures;
// - draws its course with the page's one line weight for a course
//   (rule 1): every `[data-role='plot-course']` and every unfilled path of
//   a plot outside the language takes one stroke width per page.
//
// `pending` (a kind, or a kind and a size: "performance XL") is the
// build's own: the tiles a later story of the sprint rebuilds, their plots
// measured and not failed. A pending plot's course weight is compared with
// the rebuilt plots' and a difference is named on the pending plot, never
// on a rebuilt one (Sprint 38 K2). The sprint ends with it empty.
//
// mode "walk" measures and fails naming every plot that breaks a rule;
// mode "survey" measures every kind, `pending` ignored, and answers what
// it found without failing (the red the stories start from); mode
// "attack" is the walk's own check: it draws the plot it is handed
// (`attack_html`, the component's own markup) into a tile's body, shrinks
// a value's type to 10 px, moves a date across a hairline, sets a value
// in monospace, halves the plot's height, lays an opaque block on it and
// draws a second course at 3 px, and answers what the rules named; at
// 393 px it draws the plot into an L tile's body at 120 px, a plot off
// the grid that is not its rule's height, with a legend beside it. Into
// the „Zeile“ item it makes it also draws a page section's chart
// (`attack_section_html`, the shared chart's own markup with its axis in
// the gutter), moves a value onto the plot, lays a second value over a
// third and sets one in monospace (Sprint 39 A1), and moves the last
// value 2 px under its neighbour (the closing act).
//
// Prints one JSON object on stdout: {"ok": true, "measured": {...}} or
// {"ok": false, "error": "..."}; the exit status is 0 either way unless the
// browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const mode = args.mode || "walk";
const ids = args.ids;
const pending = new Set(mode === "survey" ? [] : args.pending || []);

const SIZES = [
  { width: 1200, height: 900 },
  { width: 834, height: 1112 },
  { width: 760, height: 580 },
  // The two narrow classes (ADR-0062's amendment of 2026-12-08, point 3):
  // a grid of two units, and one column.
  { width: 700, height: 900 },
  // The narrowest phone (the closing act), before 393 px, so the attack's
  // narrow window stays the last.
  { width: 360, height: 800 },
  { width: 393, height: 852 }
];
// Off the grid, an L's or an XL's plot is this share of its tile's width
// high, within these bounds (the amendment of 2026-12-10, point 2).
const OFF_GRID = { share: 0.56, min: 160, max: 280 };
// The dashboard's width from which the 12-column grid gives a tile its
// height (ADR-0062 §6).
const GRID = 720;
// Under this tile width what stands side by side stands one under the
// other (the amendment of 2026-12-10, point 4).
const NARROW_TILE = 440;
const THEMES = ["light", "dark"];
// The share of its slot a plot fills at least (rule 8).
const FILL = 0.95;
// The smallest type in a plot (rule 5).
const TYPE = 12;
// The smallest gap between two neighbouring values of a page section's
// gutter, in lines of the value's own box (12 px type at a line height of
// 1.25: 7.5 px), so their centres stand one and a half lines apart or
// more (the closing act's design critic).
const GUTTER_GAP = 0.5;

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function open(page, path) {
  await visit(page, base + path + (path.includes("?") ? "&" : "?") + "locale=de");
  const state = await settle(page);
  check(state.connected && state.settled, path + " did not settle: " + JSON.stringify(state));
}

// Walks the page down, so every widget below the fold has drawn its body,
// then back to its top, and waits until nothing is busy.
async function walkDown(page) {
  const height = await page.evaluate(() => document.documentElement.scrollHeight);
  const step = Math.round(page.viewportSize().height / 2);
  for (let y = 0; y < height; y += step) {
    await page.evaluate((top) => window.scrollTo(0, top), y);
    await page.waitForTimeout(100);
  }
  await page.evaluate(() => window.scrollTo(0, 0));
  const state = await settle(page);
  check(state.connected && state.settled, "the page did not settle after the walk down: " + JSON.stringify(state));
}

// Every plot of the page's tiles and what breaks a rule, as
// {plots, faults: [{kind, text}]}.
function measure(page) {
  return page.evaluate(
    ({ FILL, TYPE, PENDING, OFF_GRID, GRID, NARROW_TILE, GUTTER_GAP }) => {
      const faults = [];
      // The dashboard's own width decides the class, never the window's.
      const dashboard = document.querySelector(".dashboard");
      const ds = dashboard && getComputedStyle(dashboard);
      const offGrid =
        !!dashboard && dashboard.clientWidth - parseFloat(ds.paddingLeft) - parseFloat(ds.paddingRight) < GRID;
      const shown = (el) => el.getClientRects().length > 0 && el.checkVisibility({ visibilityProperty: true });
      const tiles = [...document.querySelectorAll(".dashboard-widget")].filter(shown);
      const bodyFamily = getComputedStyle(document.body).fontFamily.split(",")[0].trim().replace(/^["']|["']$/g, "");
      const plots = [];
      for (const tile of tiles) {
        const name = tile.dataset.widgetKind + " " + tile.dataset.size;
        const language = [...tile.querySelectorAll("[data-chart]")].filter(shown);
        // A row item's plots outside the language are the page sections'
        // (see the header).
        const outside = (tile.dataset.size === "row" ? [] : [...tile.querySelectorAll("svg")]).filter((svg) => {
          if (!shown(svg) || svg.closest("[data-chart]")) return false;
          const r = svg.getBoundingClientRect();
          return r.height >= 48 && r.width >= 120;
        });
        for (const plot of [...language, ...outside]) plots.push({ tile, name, plot, language: language.includes(plot) });
        // A row item's page section draws the shared chart (Sprint 39 A1):
        // its frame, values and dates included, is the plot.
        const sections = tile.dataset.size === "row" ? [...tile.querySelectorAll(".chart-frame")].filter(shown) : [];
        for (const plot of sections) plots.push({ tile, name, plot, language: true, section: true });
      }

      const fault = (p, text) => faults.push({ kind: p.tile.dataset.widgetKind, size: p.tile.dataset.size, text: p.name + ": " + text });
      const inside = (r, box) => r.left >= box.left - 0.5 && r.right <= box.right + 0.5 && r.top >= box.top - 0.5 && r.bottom <= box.bottom + 0.5;
      const crosses = (r, line) =>
        line.left <= r.right - 1 && line.right >= r.left + 1 && line.top <= r.bottom - 1 && line.bottom >= r.top + 1;
      const alpha = (color) => {
        const m = color.match(/rgba?\(([^)]+)\)/);
        if (!m) return color === "none" || color === "transparent" ? 0 : 1;
        const parts = m[1].split(/[\s,/]+/).filter(Boolean);
        return parts.length > 3 ? Number(parts[3]) : 1;
      };
      // The WCAG 2.x contrast of two opaque colours, and the opaque colour an
      // element stands on.
      const rgb = (color) => color.match(/[\d.]+/g).slice(0, 3).map(Number);
      const luminance = (color) => {
        const [r, g, b] = rgb(color).map((v) => (v / 255 <= 0.03928 ? v / 255 / 12.92 : ((v / 255 + 0.055) / 1.055) ** 2.4));
        return 0.2126 * r + 0.7152 * g + 0.0722 * b;
      };
      const contrast = (a, b) => {
        const [low, high] = [luminance(a), luminance(b)].sort((x, y) => x - y);
        return (high + 0.05) / (low + 0.05);
      };
      const ground = (el) => {
        for (let node = el; node; node = node.parentElement) {
          const color = getComputedStyle(node).backgroundColor;
          if (alpha(color) === 1) return color;
        }
        return "rgb(255, 255, 255)";
      };
      // The day's marks and the boxes' names measured.
      let today = 0;
      let notes = 0;
      // The courses' weights, the plots a later story rebuilds apart: a
      // pending plot is measured and named against the rebuilt ones, and
      // never names a rebuilt one for its own old weight (Sprint 38 K2).
      const courses = new Map();
      // The plots the height rule off the grid measured.
      let offGridPlots = 0;
      // The page sections' charts measured (their kinds) and the axis
      // values rule 4 measured against their drawing area.
      const sectionKinds = [];
      let axisValues = 0;
      // The gutter values the gap rule measured, by the section's kind.
      const gutters = {};
      const overlaps = (a, b) =>
        Math.min(a.right, b.right) - Math.max(a.left, b.left) > 1 && Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top) > 1;
      const pendingCourses = new Map();
      const isPending = (p) => PENDING.includes(p.tile.dataset.widgetKind) || PENDING.includes(p.name);

      for (const p of plots) {
        const box = p.plot.getBoundingClientRect();
        // Rule 5: the type.
        const texts = p.language
          ? [...p.plot.querySelectorAll("span, text")].filter((el) => shown(el) && [...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim()))
          : [...p.plot.querySelectorAll("text")].filter((el) => shown(el) && el.textContent.trim());
        const rules = [...p.plot.querySelectorAll("line, .chart-plot__rule, .chart-plot__span-edge")]
          .filter(shown)
          .map((el) => el.getBoundingClientRect());
        if (p.section) sectionKinds.push(p.tile.dataset.widgetKind);
        // No text over another (Sprint 39 A1).
        const boxes = texts.map((el) => [el, el.getBoundingClientRect()]);
        for (let i = 0; i < boxes.length; i++) {
          for (let j = i + 1; j < boxes.length; j++) {
            if (boxes[i][0].contains(boxes[j][0]) || boxes[j][0].contains(boxes[i][0])) continue;
            if (overlaps(boxes[i][1], boxes[j][1]))
              fault(p, "type over type: " + boxes[i][0].textContent.trim().slice(0, 24) + " and " + boxes[j][0].textContent.trim().slice(0, 24));
          }
        }
        // Rule 4: the axis' values and dates stand beside the drawing area,
        // the language's `.chart-plot__area`, else the box the hairlines
        // span (the shared chart's `.chart-axes`).
        const areaEl = p.plot.querySelector(".chart-plot__area");
        const hairlines = [...p.plot.querySelectorAll(".chart-plot__rule, .chart-axes line")].filter(shown).map((el) => el.getBoundingClientRect());
        const drawing = areaEl
          ? areaEl.getBoundingClientRect()
          : hairlines.length > 0
            ? {
                left: Math.min(...hairlines.map((r) => r.left)),
                right: Math.max(...hairlines.map((r) => r.right)),
                top: Math.min(...hairlines.map((r) => r.top)),
                bottom: Math.max(...hairlines.map((r) => r.bottom))
              }
            : null;
        // The gutter's values keep half a line between neighbours (the
        // closing act): sorted top to bottom, each value's box against the
        // next one's.
        if (p.section) {
          const marks = [...p.plot.querySelectorAll(".chart-plot__y [data-role='plot-value']")]
            .filter(shown)
            .map((el) => ({ el, r: el.getBoundingClientRect() }))
            .sort((a, b) => a.r.top - b.r.top);
          const kind = p.tile.dataset.widgetKind;
          gutters[kind] = (gutters[kind] || 0) + marks.length;
          for (let i = 1; i < marks.length; i++) {
            const above = marks[i - 1];
            const below = marks[i];
            const gap = below.r.top - above.r.bottom;
            const want = GUTTER_GAP * above.r.height;
            if (gap < want - 0.05)
              fault(
                p,
                "a gap of " + gap.toFixed(1) + " px between gutter values, under half a line (" + want.toFixed(1) + " px): " +
                  above.el.textContent.trim() + " and " + below.el.textContent.trim() + " on a plot " +
                  Math.round(p.plot.getBoundingClientRect().height) + " px high"
              );
          }
        }
        if (drawing) {
          for (const el of p.plot.querySelectorAll("[data-role='plot-value'], [data-role='plot-date'], .chart-axis-y, .chart-axis-x")) {
            if (!shown(el)) continue;
            axisValues += 1;
            if (overlaps(el.getBoundingClientRect(), drawing)) fault(p, "a value on the plot: " + el.textContent.trim().slice(0, 24));
          }
        }
        for (const el of texts) {
          const style = getComputedStyle(el);
          const size = parseFloat(style.fontSize);
          // A text in an SVG drawn to its view box: its size on the screen.
          const r = el.getBoundingClientRect();
          const drawn = el instanceof SVGElement ? size * (el.ownerSVGElement ? el.ownerSVGElement.getScreenCTM().d : 1) : size;
          const words = el.textContent.trim().slice(0, 24);
          if (drawn < TYPE - 0.05) fault(p, "type under 12 px: " + words + " at " + drawn.toFixed(1) + " px");
          const family = style.fontFamily.split(",")[0].trim().replace(/^["']|["']$/g, "");
          if (family !== bodyFamily) fault(p, "type not in the interface's type: " + words + " in " + family);
          if (!inside(r, box)) fault(p, "type leaves its plot: " + words);
          if (rules.some((line) => crosses(r, line))) fault(p, "type across a rule: " + words);
        }
        // Rule 1: the last value's dot stands whole on its plot, never cut
        // at the plot's edge (Sprint 38's first slice).
        for (const dot of p.plot.querySelectorAll("[data-role='plot-last']")) {
          if (shown(dot) && !inside(dot.getBoundingClientRect(), box)) fault(p, "the last value's dot leaves its plot");
        }
        // Rule 8: the slot, but in a „Zeile“ item (see the header).
        const slot =
          p.tile.dataset.size !== "row" &&
          (p.plot.closest("[data-plot-slot]") || p.plot.closest("[data-slot='body']") || p.plot.closest(".widget__wide"));
        if (slot) {
          const s = getComputedStyle(slot);
          const height = slot.getBoundingClientRect().height - parseFloat(s.paddingTop) - parseFloat(s.paddingBottom);
          if (height > 0 && box.height < FILL * height - 0.5)
            fault(p, "plot fills " + Math.round((box.height / height) * 100) + " % of its slot (" + Math.round(box.height) + " of " + Math.round(height) + " px)");
        }
        // Rule 8 off the grid: an L's or an XL's plot is 56 % of its
        // tile's width high, 160 to 280 px (the amendment of 2026-12-10,
        // point 2).
        if (offGrid && ["L", "XL"].includes(p.tile.dataset.size)) {
          offGridPlots += 1;
          const width = p.tile.getBoundingClientRect().width;
          const want = Math.min(OFF_GRID.max, Math.max(OFF_GRID.min, OFF_GRID.share * width));
          if (Math.abs(box.height - want) > 1)
            fault(p, "plot " + Math.round(box.height) + " px high off the grid, not 56 % of its tile's " + Math.round(width) + " px within 160 to 280 px (" + Math.round(want) + " px)");
        }
        // What stands side by side stands one under the other under a tile
        // width of 440 px (the amendment of 2026-12-10, point 4: a plot
        // beside its legend, the bands beside the cycle): nothing of the
        // tile stands beside the plot there, and the plot stands inside
        // its tile.
        const tileBox = p.tile.getBoundingClientRect();
        if (offGrid && tileBox.width < NARROW_TILE) {
          if (!inside(box, tileBox)) fault(p, "the plot leaves its tile of " + Math.round(tileBox.width) + " px");
          for (let node = p.plot; node && node !== p.tile; node = node.parentElement) {
            for (const other of node.parentElement ? node.parentElement.children : []) {
              if (other === node || !shown(other)) continue;
              const r = other.getBoundingClientRect();
              const level = Math.min(r.bottom, box.bottom) - Math.max(r.top, box.top);
              if (r.width > 0 && level > 1 && (r.right <= box.left + 0.5 || r.left >= box.right - 0.5))
                fault(p, "stands beside its plot in a tile of " + Math.round(tileBox.width) + " px: " + (other.dataset.role || other.className || other.tagName));
            }
          }
        }
        // Rule 8's other half: where a plot has a slot of its own, the
        // slot and what stands beside it (its legend) stand whole inside
        // the body; the plot filling its own slot says nothing about the
        // legend under it (the closing act: „Bitcoin-Zyklus“ L's legend
        // fell below a short body on „Überblick“).
        const own = p.plot.closest("[data-plot-slot]");
        const holder = own && (own.closest("[data-slot='body']") || own.closest(".widget__wide"));
        if (own && holder && own.parentElement && p.tile.dataset.size !== "row") {
          const hr = holder.getBoundingClientRect();
          const foot = hr.bottom - parseFloat(getComputedStyle(holder).paddingBottom);
          for (const part of own.parentElement.children) {
            if (!shown(part)) continue;
            const below = part.getBoundingClientRect().bottom - foot;
            if (below > 0.5) fault(p, "its legend leaves its body: " + (part.dataset.role || part.className || part.tagName) + " " + Math.round(below) + " px below");
          }
        }
        // The day's mark is named in the legend, so it and its swatch stand
        // at 3:1 against their ground like the words naming it (WCAG
        // 1.4.11); a hairline nothing names may be fainter.
        const named = [
          ...[...p.plot.querySelectorAll(".chart-plot__mark.is-today")].map((el) => [el, "stroke"]),
          ...[...(p.plot.closest("[data-plot-slot]") || p.plot).parentElement.querySelectorAll(".cycle-plot__swatch--today")].map((el) => [el, "backgroundColor"])
        ];
        for (const [el, property] of named) {
          today += 1;
          const ratio = contrast(getComputedStyle(el)[property], ground(el.parentElement));
          if (ratio < 3) fault(p, "the day's mark at " + ratio.toFixed(2) + ":1, under 3:1: " + el.getAttribute("class"));
        }
        // A box's name is a word: tabular figures set its hyphen as wide as
        // a digit.
        for (const note of p.plot.querySelectorAll(".chart-plot__note")) {
          notes += 1;
          const digits = getComputedStyle(note).fontVariantNumeric;
          if (digits !== "normal") fault(p, "a box's name in " + digits + ": " + note.textContent.trim());
        }
        // Rules 2 and 3: no opaque block.
        const area = box.width * box.height;
        for (const shape of p.plot.querySelectorAll("rect, path, polygon, circle")) {
          if (!shown(shape)) continue;
          const style = getComputedStyle(shape);
          if (style.fill === "none" || style.fill.startsWith("url(")) continue;
          const r = shape.getBoundingClientRect();
          if (r.width * r.height < area / 20) continue;
          const opacity = alpha(style.fill) * Number(style.fillOpacity) * Number(style.opacity);
          if (opacity >= 0.5) fault(p, "an opaque block: " + (shape.getAttribute("class") || shape.tagName) + " at " + opacity.toFixed(2));
        }
        // Rule 1: the course's one weight; a row item's is the page
        // sections' (see the header).
        const lines = p.tile.dataset.size === "row" ? [] : p.language
          ? [...p.plot.querySelectorAll("[data-role='plot-course']")]
          : [...p.plot.querySelectorAll("path, polyline")].filter((el) => getComputedStyle(el).fill === "none");
        for (const line of lines.filter(shown)) {
          const width = parseFloat(getComputedStyle(line).strokeWidth).toFixed(1);
          const weights = isPending(p) ? pendingCourses : courses;
          if (!weights.has(width)) weights.set(width, p);
        }
      }
      if (courses.size > 1) {
        for (const [width, p] of courses) fault(p, "a course drawn at " + width + " px beside another weight");
      }
      for (const [width, p] of pendingCourses) {
        if ((courses.size > 0 && !courses.has(width)) || pendingCourses.size > 1)
          fault(p, "a course drawn at " + width + " px beside another weight");
      }
      return { plots: plots.length, offGrid: offGridPlots, sections: sectionKinds, values: axisValues, gutters, today, notes, faults };
    },
    { FILL, TYPE, PENDING: [...pending], OFF_GRID, GRID, NARROW_TILE, GUTTER_GAP }
  );
}

// The attack: the plot it is handed, drawn into the first tile's body and
// broken in each way a rule names.
async function attack(page) {
  return page.evaluate(([html, sectionHtml]) => {
    const tile = document.querySelector(".dashboard-widget:not([data-size='row'])");
    const body = tile.querySelector("[data-slot='body']") || tile.querySelector(".widget__wide");
    const holder = document.createElement("div");
    holder.setAttribute("data-plot-slot", "");
    holder.style.height = "240px";
    holder.innerHTML = html + html;
    body.replaceChildren(holder);
    const [first, second] = holder.querySelectorAll("[data-chart]");
    first.style.height = "240px";
    second.style.height = "120px";
    // A value's type at 10 px, one in monospace.
    const values = first.querySelectorAll(".chart-plot__value");
    values[0].style.fontSize = "10px";
    values[values.length - 1].style.fontFamily = "monospace";
    // A date moved up across the plot's lowest hairline.
    const date = first.querySelector(".chart-plot__date");
    date.style.transform = "translate(-50%, -14px)";
    // An opaque block over the plot, and a course at 3 px.
    const svg = first.querySelector("svg");
    const block = document.createElementNS("http://www.w3.org/2000/svg", "rect");
    Object.entries({ x: "0", y: "0", width: "1000", height: "1000", fill: "#888888", class: "attack-block" }).forEach(([k, v]) => block.setAttribute(k, v));
    svg.appendChild(block);
    second.querySelector("[data-role='plot-course']").style.strokeWidth = "3px";
    // The day's mark as faint as a hairline, and a box's name in tabular figures.
    const mark = document.createElementNS("http://www.w3.org/2000/svg", "line");
    Object.entries({ x1: "10", x2: "10", y1: "0", y2: "100", class: "chart-plot__mark is-today" }).forEach(([k, v]) => mark.setAttribute(k, v));
    mark.style.stroke = "rgb(228, 232, 239)";
    svg.appendChild(mark);
    const note = document.createElement("span");
    note.className = "chart-plot__note";
    note.style.fontVariantNumeric = "tabular-nums";
    note.textContent = "Top - Band";
    first.appendChild(note);
    // A legend under the plot's own slot taller than the body leaves.
    const legend = document.createElement("ul");
    legend.className = "attack-legend";
    legend.style.cssText = "display: block; flex: none; height: 2000px; margin: 0";
    body.appendChild(legend);
    // The last value's dot pushed past the plot's right edge.
    second.querySelector("[data-role='plot-last']").style.left = "calc(100% + 24px)";
    // A „Zeile“ item's plot of the language with an opaque block: another
    // tile made a row, a figure of the language drawn into it.
    const row = [...document.querySelectorAll(".dashboard-widget")].find((t) => t !== tile);
    row.dataset.size = "row";
    const figure = document.createElement("figure");
    figure.setAttribute("data-chart", "");
    figure.style.cssText = "display: block; width: 200px; height: 200px; margin: 0";
    figure.innerHTML =
      "<svg viewBox='0 0 100 100' style='display: block; width: 200px; height: 200px'>" +
      "<rect class='attack-row-block' x='0' y='0' width='100' height='100' fill='#888888'></rect></svg>";
    (row.querySelector("[data-slot='body']") || row.querySelector(".widget__wide") || row).appendChild(figure);
    // A page section's chart in the „Zeile“ item (Sprint 39 A1): a value
    // moved onto the plot, a second laid over a third, one in monospace.
    const section = document.createElement("div");
    section.innerHTML = sectionHtml;
    (row.querySelector("[data-slot='body']") || row.querySelector(".widget__wide") || row).appendChild(section);
    const marks = section.querySelectorAll(".chart-frame [data-role='plot-value']");
    marks[0].classList.add("attack-on-plot");
    marks[0].style.right = "auto";
    marks[0].style.left = "calc(100% + 48px)";
    marks[2].style.top = marks[1].style.top;
    marks[marks.length - 1].style.fontFamily = "monospace";
    // The last value 2 px under its neighbour's box (15 px high): under
    // half a line apart, over no other (the closing act).
    marks[marks.length - 1].style.top = "calc(" + marks[marks.length - 2].style.top + " + 17px)";
  }, [args.attack_html, args.attack_section_html]);
}

// The attack off the grid: the plot drawn into an L tile's body at 120 px,
// where its rule asks 56 % of the tile's width (at 393 px, 201 px).
async function attackOffGrid(page) {
  return page.evaluate((html) => {
    const tiles = [...document.querySelectorAll(".dashboard-widget:not([data-size='row'], [data-size='full'])")].filter(
      (t) => t.getClientRects().length > 0
    );
    const tile = tiles[tiles.length - 1];
    tile.dataset.size = "L";
    const body = tile.querySelector("[data-slot='body']") || tile.querySelector(".widget__wide") || tile;
    const holder = document.createElement("div");
    holder.setAttribute("data-plot-slot", "");
    holder.innerHTML = html;
    body.replaceChildren(holder);
    holder.querySelector("[data-chart]").style.height = "120px";
    // A legend beside the plot, in a tile under 440 px.
    holder.style.cssText = "display: flex; align-items: start";
    holder.firstElementChild.style.flex = "1 1 auto";
    const beside = document.createElement("div");
    beside.className = "attack-beside";
    beside.style.cssText = "flex: none; width: 80px; height: 60px";
    holder.appendChild(beside);
  }, args.attack_html);
}

// One dashboard in each of `themes`, on one page: at each window the page
// is walked down once and measured in each theme in turn, the theme set
// as the page sets it (`data-theme` on the root), since a theme changes a
// plot's paint, never its layout. Until the closing act the page was
// opened and walked down again for each theme (the browser job's time).
async function walk(browser, id, themes, measured) {
  const context = await browser.newContext({ viewport: SIZES[0], locale: "de-DE" });
  await context.addInitScript((th) => {
    try {
      localStorage.setItem("portfolixir-theme", th);
    } catch (_) {}
  }, themes[0]);
  const page = await context.newPage();
  await open(page, "/dashboards/" + id);
  const sizes = mode === "attack" ? [SIZES[0], SIZES[SIZES.length - 1]] : SIZES;
  for (const size of sizes) {
    await page.setViewportSize(size);
    if (size === sizes[0]) await walkDown(page);
    else {
      const state = await settle(page);
      check(state.connected && state.settled, "the page did not settle at " + size.width + " px: " + JSON.stringify(state));
    }
    if (mode === "attack") await (size === SIZES[0] ? attack(page) : attackOffGrid(page));
    for (const theme of themes) {
      await page.evaluate((th) => document.documentElement.setAttribute("data-theme", th), theme);
      const results = await eachFont(page, async (font) => ({ font: font.name, ...(await measure(page)) }));
      for (const result of results) {
        const key = id + " " + theme + " " + size.width + " " + result.font;
        measured[key] = {
          plots: result.plots,
          off_grid: result.offGrid,
          sections: result.sections,
          values: result.values,
          gutters: result.gutters,
          today: result.today,
          notes: result.notes,
          faults: result.faults.map((f) => f.text)
        };
        for (const f of result.faults) {
          if (!pending.has(f.kind) && !pending.has(f.kind + " " + f.size)) measured.failures.push(key + ": " + f.text);
        }
      }
    }
  }
  await leave(context);
}

(async () => {
  const browser = await launchChromium();
  const measured = { failures: [] };
  try {
    for (const id of ids) {
      await walk(browser, id, mode === "attack" ? ["light"] : THEMES, measured);
    }
    if (mode === "walk" && measured.failures.length > 0) {
      console.log(JSON.stringify({ ok: false, error: measured.failures.join("\n"), measured }));
    } else {
      console.log(JSON.stringify({ ok: true, measured }));
    }
  } catch (error) {
    console.log(JSON.stringify({ ok: false, error: String(error && error.stack) }));
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
