// The stacked chart as parts of a whole (Sprint 38 K3; board 02 ② „Teile
// eines Ganzen“, variant A; ADR-0062's amendment of 2026-12-08, point 1,
// rules 2, 4 and 5; polish list #1358's open line „the stacked chart's
// values on its bands“), driven in a real Chromium by
// test/browser/stacked_parts_test.exs, which boots the endpoint on the
// review seed, stores a dashboard with „Wertentwicklung nach Kategorien“
// (performance XL) and passes the base URL, the dashboard's id and the
// signed locale cookie as JSON in the only argument. LiveViewTest
// applies no CSS, so where a value lands and how strong a band is drawn is
// measured here.
//
// Cases, each page opened once and its window narrowed, the phone's aside:
// - `wealth`: Wealth's stack at „Kategorien“ (/portfolio?level=category),
//   at 1200, 834, 760 and 390 px;
// - `dashboard`: the XL tile on its dashboard, at 1200, 834 and 760 px.
//
// In each, in the page's Inter and in DejaVu Sans (fonts.js), the stack:
// - stands every axis value beside its plot: a value's box never reaches
//   into the plot's area, so never onto a band, and never leaves the
//   chart; at least two values;
// - draws its values at 12 px or more in the interface's type;
// - draws every band as a wash of 45 % without a rim, with an edge
//   (`path.stack-band__edge`) in the band's own colour, 1.5 px wide
//   whatever the chart's scale, that fills nothing; and in the legend a
//   swatch in the edge's colour at its full strength. In both themes and
//   with the amounts hidden the same; a band that opens its level
//   strengthens its wash under the pointer.
//
// The plot's area is the chart language's (`.chart-plot__area`), or for
// a chart drawn before it, the extent of its first hairline; a value is
// `.chart-plot__value` or the older `.chart-axis-y`, so the check reads
// the chart before the story as well as after it.
//
// Prints one JSON object on stdout: what breaks a rule, by case.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { resize } = require("./walk");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;

const WEALTH = { name: "wealth", path: "/portfolio?level=category", root: "#performance-figure-stack" };
const TILE = { name: "dashboard", path: "/dashboards/" + args.dashboard_id, root: "[data-widget-kind='performance'] .stack-figure" };
const PAGES = [
  { ...WEALTH, opens: true, widths: [1200, 834, 760] },
  { ...WEALTH, widths: [390] },
  { ...TILE, widths: [1200, 834, 760] }
];

async function context(browser, width) {
  const host = new URL(base).hostname;
  const phone = width < 600;
  const ctx = await browser.newContext({
    viewport: { width, height: phone ? 844 : 900 },
    hasTouch: phone,
    isMobile: phone
  });
  await ctx.addCookies([{ name: "portfolixir_locale", value: args.locale, domain: host, path: "/" }]);
  return ctx;
}

// The stack's values, its plot's area and its bands, as the page draws
// them.
function measure(page, root) {
  return page.evaluate((selector) => {
    const figure = document.querySelector(selector);
    if (!figure) return { missing: true };
    const shown = (el) => el.getClientRects().length > 0 && el.checkVisibility({ visibilityProperty: true });
    const box = (r) => ({ left: r.left, right: r.right, top: r.top, bottom: r.bottom });
    const area = figure.querySelector(".chart-plot__area");
    const hairline = figure.querySelector(".chart-plot__rule, g.chart-axes line");
    let plot = null;
    if (area) plot = box(area.getBoundingClientRect());
    else if (hairline) {
      const line = hairline.getBoundingClientRect();
      const svg = hairline.ownerSVGElement.getBoundingClientRect();
      plot = { left: line.left, right: line.right, top: svg.top, bottom: svg.bottom };
    }
    const chart = (figure.querySelector(".stack-figure__chart") || figure).getBoundingClientRect();
    const bodyFamily = getComputedStyle(document.body).fontFamily.split(",")[0].trim().replace(/^["']|["']$/g, "");
    const values = [...figure.querySelectorAll(".chart-plot__value, .chart-axis-y")]
      .filter((el) => shown(el) && el.textContent.trim())
      .map((el) => {
        const style = getComputedStyle(el);
        const size = parseFloat(style.fontSize);
        const drawn = el instanceof SVGElement ? size * el.ownerSVGElement.getScreenCTM().d : size;
        return {
          text: el.textContent.trim(),
          ...box(el.getBoundingClientRect()),
          size: drawn,
          family: style.fontFamily.split(",")[0].trim().replace(/^["']|["']$/g, "")
        };
      });
    const bands = [...figure.querySelectorAll("path.stack-band")].filter(shown).map((path) => {
      const style = getComputedStyle(path);
      const key = path.getAttribute("data-band");
      const part = path.getAttribute("data-part");
      const edge = [...figure.querySelectorAll("path.stack-band__edge")].find(
        (e) => e.getAttribute("data-edge") === key && e.getAttribute("data-part") === part
      );
      const line = edge && getComputedStyle(edge);
      const scale = edge ? edge.getScreenCTM().d : 1;
      const swatch = figure.querySelector("tr[data-band='" + CSS.escape(key) + "'] .stack-swatch");
      let strength = 1;
      for (let el = swatch; el && el !== figure; el = el.parentElement) strength *= Number(getComputedStyle(el).opacity);
      return {
        key: key + (part ? " " + part : ""),
        fill: style.fill,
        rim: style.stroke,
        opacity: Number(style.fillOpacity) * Number(style.opacity),
        edge: line ? line.stroke : null,
        edgeFill: line ? line.fill : null,
        edgeStrength: line ? Number(line.strokeOpacity) * Number(line.opacity) : null,
        edgeWidth: line ? parseFloat(line.strokeWidth) * (line.vectorEffect === "non-scaling-stroke" ? 1 : scale) : null,
        swatch: swatch ? getComputedStyle(swatch).backgroundColor : null,
        swatchStrength: strength
      };
    });
    return { plot, chart: box(chart), values, bands, bodyFamily };
  }, root);
}

const LOOKS = [
  { name: "light", theme: "light", privacy: null },
  { name: "dark", theme: "dark", privacy: null },
  { name: "dark, amounts hidden", theme: "dark", privacy: "on" }
];

function look(page, { theme, privacy }) {
  return page.evaluate(({ theme, privacy }) => {
    const html = document.documentElement;
    html.setAttribute("data-theme", theme);
    if (privacy) html.setAttribute("data-privacy", privacy);
    else html.removeAttribute("data-privacy");
    return new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)));
  }, { theme, privacy });
}

// The bands, their edges and their swatches in each look the page has.
async function bands(page, root, label, errors) {
  for (const drawn of LOOKS) {
    await look(page, drawn);
    const { bands: found } = await measure(page, root);
    const tag = label + drawn.name + ": ";
    if (found.length < 2) errors.push(tag + "fewer than two bands");
    for (const b of found) {
      if (Math.abs(b.opacity - 0.45) > 0.001) errors.push(tag + b.key + " drawn at " + b.opacity.toFixed(2) + ", not a wash of 0.45");
      if (b.rim !== "none") errors.push(tag + b.key + " has a rim, " + b.rim);
      if (b.edge !== b.fill) errors.push(tag + b.key + " has no edge in its colour (" + b.edge + " for " + b.fill + ")");
      if (b.edgeStrength !== 1) errors.push(tag + b.key + "'s edge at " + b.edgeStrength + ", not in full colour");
      if (b.edgeFill !== "none") errors.push(tag + b.key + "'s edge fills its area, " + b.edgeFill);
      if (b.edgeWidth === null || Math.abs(b.edgeWidth - 1.5) > 0.01) errors.push(tag + b.key + "'s edge is " + b.edgeWidth + " px wide, not 1.5");
      if (b.swatch !== b.edge) errors.push(tag + b.key + "'s swatch is " + b.swatch + ", its edge " + b.edge);
      if (b.swatchStrength !== 1) errors.push(tag + b.key + "'s swatch at " + b.swatchStrength + ", not in full colour");
    }
  }
  await look(page, LOOKS[0]);
}

// The pointer on a band that opens its level: the wash is stronger there.
async function hover(page, root, label, errors) {
  const spot = await page.evaluate((selector) => {
    for (const band of document.querySelectorAll(selector + " path.stack-band[phx-click]")) {
      const r = band.getBoundingClientRect();
      for (let i = 1; i < 20; i++) {
        for (let j = 1; j < 20; j++) {
          const x = r.left + (r.width * i) / 20;
          const y = r.top + (r.height * j) / 20;
          if (document.elementFromPoint(x, y) === band) return { x, y };
        }
      }
    }
    return null;
  }, root);
  if (!spot) return errors.push(label + "no band under the pointer");
  await page.mouse.move(spot.x, spot.y);
  const opacity = await page.evaluate(
    ({ x, y }) =>
      new Promise((resolve) =>
        requestAnimationFrame(() => resolve(Number(getComputedStyle(document.elementFromPoint(x, y)).fillOpacity)))
      ),
    spot
  );
  if (Math.abs(opacity - 0.62) > 0.001) errors.push(label + "a band under the pointer drawn at " + opacity + ", not 0.62");
  await page.mouse.move(0, 0);
}

async function run(browser, spec) {
  const errors = [];
  const ctx = await context(browser, spec.widths[0]);
  const page = await ctx.newPage();
  await visit(page, base + spec.path);
  await page.waitForSelector("[data-phx-main].phx-connected");
  await settle(page);
  await page.waitForSelector(spec.root + " path.stack-band", { timeout: 30000 });
  for (const width of spec.widths) {
    if (width !== spec.widths[0]) await resize(page, width);
    await page.locator(spec.root).first().scrollIntoViewIfNeeded();
    await eachFont(page, async (font) => {
      await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
      const m = await measure(page, spec.root);
      const label = width + " px in " + font.name + ": ";
      if (m.missing || !m.plot) {
        errors.push(label + "no stack drawn");
        return;
      }
      if (m.values.length < 2) errors.push(label + "fewer than two axis values");
      for (const v of m.values) {
        const onPlot = v.right > m.plot.left + 0.5 && v.left < m.plot.right - 0.5 && v.bottom > m.plot.top + 0.5 && v.top < m.plot.bottom - 0.5;
        if (onPlot) errors.push(label + "„" + v.text + "“ stands on the plot");
        if (v.left < m.chart.left - 0.5) errors.push(label + "„" + v.text + "“ leaves the chart");
        if (v.size < 11.95) errors.push(label + "„" + v.text + "“ at " + v.size.toFixed(1) + " px");
        if (v.family !== m.bodyFamily) errors.push(label + "„" + v.text + "“ in " + v.family);
      }
    });
    if (spec.opens && width === 1200) await hover(page, spec.root, width + " px, ", errors);
    await bands(page, spec.root, width + " px, ", errors);
  }
  await leave(ctx);
  return errors;
}

(async () => {
  const browser = await launchChromium();
  const found = { wealth: [], dashboard: [] };
  try {
    await Promise.all(
      PAGES.map((spec) =>
        run(browser, spec)
          .catch((error) => [String(error && error.message)])
          .then((errors) => found[spec.name].push(...errors))
      )
    );
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(found) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
