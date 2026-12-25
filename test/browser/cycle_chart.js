// The halving cycles on the security chart in a real browser (Sprint 29 H7;
// ADR-0060 §11; board ux-design-2026-11-12-sprint29/07, ③ and ⑧), driven
// by test/browser/cycle_chart_test.exs, which boots the endpoint and passes
// the coin's chart URL. For each theme at 1200 and 390 px, and once more
// in the privacy mode at each width, it does what the operator does: „Max“,
// „Zyklen“, „Top – Top“, „Ausgerichtet“ and back, then opens „Bänder und
// ihre Teile“, and checks after each step that the page does not scroll
// sideways, that the bar's labels stand over their controls at 390 px, that
// the cycle labels keep a legible size, and that the privacy mode shows no
// price. The chain is read a moment ago, so „Jetzt lesen“ waits: in the bar
// and in „Bearbeiten“ it looks disabled and follows the health line.
// CYCLE_CHART_SHOTS=<dir> also writes a screenshot of each run.
//
// The cycle bar's labelled controls are the shared control bar
// (`PortfolixirWeb.ControlBar.bar/1`, issue 1435), so each layout check
// runs in Inter and in DejaVu Sans, the fallback a device without Inter
// draws in (fonts.js), and the labelled controls start on one edge.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "..."}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const path = require("path");
const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");

const url = process.argv[2];
const PANEL = "#detail-tab-panel-chart";
const THEMES = ["light", "dark"];
const WIDTHS = [
  { width: 1200, height: 900 },
  { width: 390, height: 844 }
];
const shots = process.env.CYCLE_CHART_SHOTS || null;

async function click(page, selector) {
  await page.click(selector);
  await settle(page);
}

// What the page shows at this step, measured in CSS pixels.
async function measure(page) {
  return page.evaluate((panel) => {
    const root = document.querySelector(panel);
    const rect = (node) => node && node.getBoundingClientRect();
    const groups = Array.from(root.querySelectorAll("[data-role='cycle-bar'] .control-bar__group")).map((group) => {
      const label = rect(group.querySelector(".control-bar__label"));
      const control = rect(group.querySelector("button"));
      return { labelBottom: label && label.bottom, labelRight: label && label.right, controlTop: control && control.top, controlLeft: control && control.left };
    });
    const labels = Array.from(root.querySelectorAll("text.cycle-label, .chart-axis-labels text"))
      .filter((node) => getComputedStyle(node).display !== "none")
      .map((node) => ({ text: node.textContent.replace(/\s+/g, " ").trim(), height: rect(node).height }));
    const band = rect(root.querySelector("rect.cycle-band"));
    return {
      overflow: document.documentElement.scrollWidth - window.innerWidth,
      bar: rect(root.querySelector("[data-role='cycle-bar']")),
      // The controls' own width on one line (`width: auto` there): the bar's
      // fold, 760 px, must stand at least 16 px above it (ControlBar).
      line: (() => {
        const controls = root.querySelector("[data-role='cycle-bar'] .control-bar__controls");
        return controls && getComputedStyle(controls).display === "flex" ? rect(controls).width : null;
      })(),
      groups,
      labels,
      band: band && { width: band.width, height: band.height },
      halvings: root.querySelectorAll("line.cycle-halving").length,
      axis: Array.from(root.querySelectorAll(".chart-axis-y")).map((node) => node.textContent.trim()),
      // What the cycles add: their bar, labels, tables and the aligned
      // chart; the pane's other lines name the currency, which is no price.
      text: Array.from(
        root.querySelectorAll(
          "[data-role='cycle-bar'], text.cycle-label, .cycle-intervals, [data-role='cycle-bands'], [data-role='cycle-aligned']"
        )
      )
        .map((node) => node.textContent)
        .join(" ")
    };
  }, PANEL);
}

function check(tag, m, viewport, privacy, errors) {
  if (m.overflow > 1) errors.push(tag + ": the page scrolls sideways by " + m.overflow + " px");
  if (!m.bar || m.bar.right > viewport.width + 1) errors.push(tag + ": the cycle bar leaves the viewport");
  if (viewport.width >= 1200 && (m.line == null || m.line > 760 - 16))
    errors.push(tag + ": the cycle bar's line is " + m.line + " px, not 16 px under its fold of 760");
  if (m.groups.length === 0 || m.groups.some((g) => g.labelBottom == null || g.controlTop == null))
    errors.push(tag + ": the cycle bar's labelled groups were not found");
  if (viewport.width <= 560) {
    for (const g of m.groups) {
      if (g.labelBottom > g.controlTop + 1) errors.push(tag + ": a bar label does not stand over its controls");
    }
  }
  // Labelled controls start on one edge (DESIGN.md): once the groups no
  // longer share a line, every group's controls start where the first's do.
  const lefts = m.groups.map((g) => g.controlLeft).filter((x) => x != null);
  const tops = m.groups.map((g) => g.controlTop).filter((x) => x != null);
  if (lefts.length > 1 && Math.max(...tops) - Math.min(...tops) > 4) {
    if (Math.max(...lefts) - Math.min(...lefts) > 1) errors.push(tag + ": the bar's controls do not start on one edge");
  }
  for (const label of m.labels) {
    if (label.height < 7) errors.push(tag + ": the label „" + label.text + "“ is under 7 px");
  }
  if (privacy) {
    if (/USD|\d[.,]\d\d\b/.test(m.text.replace(/\d{2}\.\d{2}\.\d{4}/g, "").replace(/×[\d.,]+/g, "")))
      errors.push(tag + ": a price shows in the privacy mode");
  }
}

// `check` in Inter and in DejaVu Sans (fonts.js); answers the measure in
// the page's own font.
async function checkFonts(page, tag, viewport, privacy, errors) {
  const [own] = await eachFont(page, async (font) => {
    const m = await measure(page);
    check(tag + " " + font.name, m, viewport, privacy, errors);
    return m;
  });
  return own;
}

// The waiting „Jetzt lesen“ in `place`: its ink and cursor, and where it
// stands from the health line it belongs to, which is as wide as its text:
// right behind it, or at the start of the next line where the sentence that
// says when it is ready again leaves no room.
async function checkRead(page, tag, place, errors) {
  const seen = await page.evaluate((selector) => {
    const root = document.querySelector(selector);
    const button = root && root.querySelector("button[data-role='chain-read-now']");
    const health = root && root.querySelector("[data-role='cycle-health']");
    if (!button || !health) return null;
    const probe = document.createElement("span");
    probe.style.color = "var(--color-text-muted)";
    document.body.appendChild(probe);
    const muted = getComputedStyle(probe).color;
    probe.remove();
    const style = getComputedStyle(button);
    const text = document.createRange();
    text.selectNodeContents(health);
    const [line, at] = [text.getBoundingClientRect(), button.getBoundingClientRect()];
    return {
      disabled: button.disabled,
      muted: style.color === muted,
      cursor: style.cursor,
      spare: Math.round(health.getBoundingClientRect().right - line.right),
      gap: Math.round(at.top < line.bottom ? at.left - line.right : at.left - line.left)
    };
  }, place);
  if (!seen) errors.push(tag + ": no „Jetzt lesen“ beside a health line");
  else {
    if (!seen.disabled || !seen.muted || seen.cursor !== "not-allowed") errors.push(tag + ": the waiting „Jetzt lesen“ looks ready, " + JSON.stringify(seen));
    if (seen.spare > 1 || seen.gap < 0 || seen.gap > 24) errors.push(tag + ": „Jetzt lesen“ stands apart from its health line, " + JSON.stringify(seen));
  }
}

async function walk(browser, theme, viewport, privacy, errors) {
  const tag = theme + " " + viewport.width + (privacy ? " privacy" : "");
  const context = await browser.newContext({ viewport, locale: "de-DE" });
  await context.addInitScript((th) => {
    try {
      localStorage.setItem("portfolixir-theme", th);
    } catch (_) {}
  }, theme);
  const page = await context.newPage();
  await visit(page, url + (privacy ? "&privacy=on" : ""));
  await settle(page);
  await click(page, PANEL + " button[phx-click='set_detail_range'][phx-value-range='MAX']");
  await click(page, "#toggle-cycles");
  await page.waitForSelector(PANEL + " g.cycle-layer");
  await page.waitForFunction(
    (panel) => {
      const frame = document.querySelector(panel + " .chart-frame");
      return frame && frame.style.getPropertyValue("--chart-upx") !== "";
    },
    PANEL,
    { timeout: 10000, polling: "raf" }
  );

  const timeline = await checkFonts(page, tag + " Zeitachse", viewport, privacy, errors);
  if (timeline.halvings !== 4) errors.push(tag + ": expected 4 halvings, saw " + timeline.halvings);
  if (!timeline.band || timeline.band.width < 2 || timeline.band.height < 2) errors.push(tag + ": the band is not drawn");
  if (privacy && !timeline.axis.every((value) => value.includes("%"))) errors.push(tag + ": the axis is not in percent");
  // Board 07 ⑨ item 4, on the desk.
  const desk = viewport.width >= 1200 && !privacy;
  if (desk) await checkRead(page, tag + " bar", "[data-role='cycle-bar']", errors);

  await click(page, "#cycle-line-top_top");
  await page.waitForSelector(PANEL + " g.cycle-cone[data-line='top_top']");
  await checkFonts(page, tag + " Top – Top", viewport, privacy, errors);
  if (shots) await page.screenshot({ path: path.join(shots, tag.replace(/ /g, "-") + "-timeline.png"), fullPage: true });

  await click(page, "#cycle-mode-aligned");
  await page.waitForSelector("[data-role='cycle-aligned'] polyline.cycle-aligned__line");
  await checkFonts(page, tag + " Ausgerichtet", viewport, privacy, errors);
  if (shots) await page.screenshot({ path: path.join(shots, tag.replace(/ /g, "-") + "-aligned.png"), fullPage: true });

  await click(page, "#cycle-mode-timeline");
  await page.click("details[data-role='cycle-bands'] > summary");
  await page.waitForSelector("details[data-role='cycle-bands'][open] table", { state: "visible" });
  await checkFonts(page, tag + " Bänder", viewport, privacy, errors);
  // The closing act (board 07 ⑨): at 1200 px the bands table fits its
  // frame, no column behind a scroll; under the chart the basis line ends
  // „keine Prognose“ (the labels' anchors are pinned in
  // components/cycle_chart_test.exs).
  await eachFont(page, async (font) => {
    const fit = await page.evaluate((panel) => {
      const table = document.querySelector(panel + " table.cycle-bands-table");
      const wrapper = table && table.closest(".data-table-wrapper");
      const basis = document.querySelector(panel + " [data-role='cycle-basis']");
      // Board 07 ⑩: the visible sentence, the method behind its ⓘ left out.
      const line = basis && basis.cloneNode(true);
      if (line) line.querySelectorAll("details").forEach((d) => d.remove());
      return {
        excess: table && wrapper ? table.scrollWidth - wrapper.clientWidth : null,
        broken: Array.from(document.querySelectorAll(panel + " .cycle-intervals-table td, " + panel + " .cycle-bands-table td.num"))
          .filter((cell) => {
            const text = document.createRange();
            text.selectNodeContents(cell);
            const tops = Array.from(text.getClientRects()).filter((r) => r.width > 0).map((r) => r.bottom);
            return Math.max(...tops) - Math.min(...tops) > 8;
          })
          .map((cell) => cell.textContent.replace(/\s+/g, " ").trim()),
        basis: line && line.textContent.replace(/\s+/g, " ").trim()
      };
    }, PANEL);
    const where = tag + " " + font.name;
    if (viewport.width >= 1200 && fit.excess > 1) errors.push(where + ": the bands table is " + fit.excess + " px wider than its frame");
    if (!fit.basis || !/keine Prognose\.$/.test(fit.basis)) errors.push(where + ": no basis line ending „keine Prognose“ under the chart");
    // Board 07 ⑨ item 5: a figure keeps its line, in both tables.
    if (fit.broken.length > 0) errors.push(where + ": broken over two lines: " + fit.broken.join(", "));
  });
  if (shots) await page.screenshot({ path: path.join(shots, tag.replace(/ /g, "-") + "-bands.png"), fullPage: true });

  if (desk) {
    await click(page, "#detail-edit");
    await page.waitForSelector("#security-dialog-form");
    await settle(page);
    await checkRead(page, tag + " Bearbeiten", ".halving-chain__health", errors);
  }

  await leave(context);
}

(async () => {
  const browser = await launchChromium();
  const errors = [];
  try {
    for (const theme of THEMES) {
      for (const viewport of WIDTHS) {
        await walk(browser, theme, viewport, false, errors);
      }
    }
    for (const viewport of WIDTHS) {
      await walk(browser, "light", viewport, true, errors);
    }
    process.stdout.write(JSON.stringify(errors.length === 0 ? { ok: true } : { ok: false, error: errors.join("; ") }) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message), before: errors }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
