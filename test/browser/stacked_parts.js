// The stacked chart as parts of a whole (Sprint 38 K3; board 02 ② „Teile
// eines Ganzen“, variant A; ADR-0062's amendment of 2026-12-08, point 1,
// rules 2, 4 and 5; polish list #1358's open line „the stacked chart's
// values on its bands“), driven in a real Chromium by
// test/browser/stacked_parts_test.exs, which boots the endpoint on the
// review seed, stores a dashboard with „Wertentwicklung nach Kategorien“
// (performance XL) and passes the base URL, the case, the dashboard's id
// and the signed locale cookie as JSON in the only argument. LiveViewTest
// applies no CSS, so where a value lands and how strong a band is drawn is
// measured here.
//
// Cases:
// - `wealth`: Wealth's stack at „Kategorien“ (/portfolio?level=category),
//   at 1200, 834, 760 and 390 px;
// - `dashboard`: the XL tile on its dashboard, at 1200, 834 and 760 px.
//
// In each, in the page's Inter and in DejaVu Sans (fonts.js), the stack:
// - stands every axis value beside its plot: a value's box never reaches
//   into the plot's area, so never onto a band, and never leaves the
//   chart; at least two values;
// - draws its values at 12 px or more in the interface's type;
// - draws every band as a wash, its fill-opacity at most 0.5, with an
//   edge (`path.stack-band__edge`) in the band's own colour.
//
// The plot's area is the chart language's (`.chart-plot__area`), or for
// a chart drawn before it, the extent of its first hairline; a value is
// `.chart-plot__value` or the older `.chart-axis-y`, so the check reads
// the chart before the story as well as after it.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "..."}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;

const CASES = {
  wealth: { path: "/portfolio?level=category", root: "#performance-figure-stack", widths: [1200, 834, 760, 390] },
  dashboard: {
    path: "/dashboards/" + args.dashboard_id,
    root: "[data-widget-kind='performance'] .stack-figure",
    widths: [1200, 834, 760]
  }
};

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
      return {
        key: key + (part ? " " + part : ""),
        fill: style.fill,
        opacity: Number(style.fillOpacity) * Number(style.opacity),
        edge: edge ? getComputedStyle(edge).stroke : null
      };
    });
    return { plot, chart: box(chart), values, bands, bodyFamily };
  }, root);
}

async function run(browser, spec) {
  const errors = [];
  for (const width of spec.widths) {
    const ctx = await context(browser, width);
    const page = await ctx.newPage();
    await visit(page, base + spec.path);
    await page.waitForSelector("[data-phx-main].phx-connected");
    await settle(page);
    await page.waitForSelector(spec.root + " path.stack-band", { timeout: 30000 });
    await page.locator(spec.root).first().scrollIntoViewIfNeeded();
    await eachFont(page, async (font) => {
      await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
      const m = await measure(page, spec.root);
      const label = args.case + " " + width + " px in " + font.name + ": ";
      console.error(label + JSON.stringify(m));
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
      for (const b of m.bands) {
        if (b.opacity > 0.5) errors.push(label + b.key + " drawn at " + b.opacity.toFixed(2) + ", not a wash");
        if (b.edge !== b.fill) errors.push(label + b.key + " has no edge in its colour (" + b.edge + " for " + b.fill + ")");
      }
    });
    await leave(ctx);
  }
  if (errors.length > 0) throw new Error(errors.slice(0, 40).join("; "));
}

(async () => {
  const browser = await launchChromium();
  try {
    await run(browser, CASES[args.case]);
    process.stdout.write(JSON.stringify({ ok: true }) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
