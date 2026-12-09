// The widget „Crash-Chart“ (Sprint 32 S5; board
// ux-design-2026-11-25-sprint32/11 ① and ②), driven in a real Chromium by
// test/browser/dashboard_crash_chart_test.exs, which boots the endpoint,
// seeds a synthetic crash world and a copy of „Rücksetzer“ (the chart over
// the year and pinned to 1M as the zoom) and passes the base URL and the
// dashboard's path as JSON in the only argument. LiveViewTest lays nothing
// out, so this is where the windows' names are measured (the S32 closing
// act; Sprint 38 K4, board 02 ③): in both charts every window the plot
// washes has its row in the legend under the plot, with its swatch, drawn
// whole at 12 px or more inside the tile's body, and no two rows
// overprint.
//
// With DASHBOARD_CRASH_CHART_SHOTS naming a directory, it also saves the
// page there.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "..."}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const path = require("path");
const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const board = args.path;
const DESKTOP = { width: 1200, height: 900 };
const shots = process.env.DASHBOARD_CRASH_CHART_SHOTS;
// ADR-0062 §6's floor, in CSS px.
const FLOOR = 12;

function check(condition, message) {
  if (!condition) throw new Error(message);
}

(async () => {
  const browser = await launchChromium();
  try {
    const ctx = await browser.newContext({ viewport: DESKTOP });
    const page = await ctx.newPage();
    const errors = [];
    page.on("pageerror", (error) => errors.push(String(error && error.message)));
    await visit(page, base + board + "?locale=de");
    const state = await settle(page);
    check(state.connected && state.settled, board + " did not settle: " + JSON.stringify(state));
    try {
      await page.waitForFunction(() => document.querySelectorAll("[data-role='crash-chart']").length === 2, null, {
        timeout: 15000
      });
    } catch (_timeout) {
      throw new Error("the two crash charts were not drawn");
    }

    const charts = await page.evaluate(() =>
      [...document.querySelectorAll("[data-role='crash-chart']")].map((figure) => {
        const tile = figure.closest(".dashboard-widget");
        const slot = tile.querySelector("[data-slot='body']") || figure;
        const box = slot.getBoundingClientRect();
        const rect = (el) => {
          const r = el.getBoundingClientRect();
          return { left: r.left, right: r.right, top: r.top, bottom: r.bottom };
        };
        const rows = [...figure.querySelectorAll("[data-role='crash-chart-legend-row']")].map((row) => {
          const words = row.querySelector(".crash-chart__legend-words");
          return {
            key: row.dataset.key,
            text: row.textContent.trim(),
            size: parseFloat(getComputedStyle(words).fontSize),
            cut: words.scrollWidth > words.clientWidth + 1,
            swatch: !!row.querySelector("[data-role='crash-chart-swatch']"),
            ...rect(row)
          };
        });
        return {
          widget: tile.id,
          box: { left: box.left, right: box.right, top: box.top, bottom: box.bottom },
          spans: [...figure.querySelectorAll("[data-role='plot-span']")].map((span) => span.dataset.key),
          rows: rows
        };
      })
    );
    console.error("charts: " + JSON.stringify(charts));
    if (shots) {
      await page.screenshot({ path: path.join(shots, "crash-chart-1200.png"), fullPage: true });
    }

    const broken = [];
    for (const chart of charts) {
      check(chart.spans.length > 0, chart.widget + " draws no window");
      const named = chart.rows.map((row) => row.key);
      for (const key of chart.spans) {
        if (!named.includes(key)) broken.push(chart.widget + ": the window " + key + " has no legend row");
      }
      for (const row of chart.rows) {
        if (row.size < FLOOR - 0.05) broken.push(chart.widget + ": „" + row.text + "“ is drawn at " + row.size.toFixed(1) + " px");
        if (row.cut) broken.push(chart.widget + ": „" + row.text + "“ is cut");
        if (!row.swatch) broken.push(chart.widget + ": „" + row.text + "“ has no swatch");
        const b = chart.box;
        if (row.left < b.left - 0.5 || row.right > b.right + 0.5 || row.top < b.top - 0.5 || row.bottom > b.bottom + 0.5) {
          broken.push(chart.widget + ": „" + row.text + "“ leaves the tile's body");
        }
      }
      chart.rows.forEach((a, i) =>
        chart.rows.slice(i + 1).forEach((b) => {
          const meet = a.left < b.right - 0.5 && b.left < a.right - 0.5 && a.top < b.bottom - 0.5 && b.top < a.bottom - 0.5;
          if (meet) broken.push(chart.widget + ": „" + a.text + "“ and „" + b.text + "“ overprint");
        })
      );
    }
    check(broken.length === 0, "the crash chart's legend: " + broken.join("; "));

    check(errors.length === 0, "the page raised a script error: " + errors.join(" | "));
    await leave(ctx);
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
