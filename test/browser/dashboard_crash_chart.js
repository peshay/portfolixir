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
// overprint; a window's name stands on the plot, above its wash, exactly
// where it fits its room whole (its window, up to the next named one's
// start), at 12 px or more and over no other; over the year every window
// begins inside the period and has its name, and the manual dip's, with
// three days of room, is left out of the plot and whole in the legend.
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
        // A window's name on the plot (board 02 ③): drawn only where it
        // fits its room whole; measured here apart from the page's own
        // measure, so a name drawn too long, or one left out that fits, is
        // named.
        const plot = figure.querySelector("figure[data-chart]");
        const area = plot.querySelector(".chart-plot__area").getBoundingClientRect();
        const labels = [...figure.querySelectorAll("[data-role='plot-span-label']")].map((label) => {
          const words = label.firstElementChild;
          const room = label.getBoundingClientRect();
          const drawn = words.getBoundingClientRect();
          const wash = figure.querySelector("[data-role='plot-span'][data-key='" + label.dataset.key + "'] rect").getBoundingClientRect();
          return {
            key: label.dataset.key,
            text: label.textContent.trim(),
            shown: label.checkVisibility({ visibilityProperty: true }) && drawn.width > 0,
            fits: room.width > 0 && drawn.left >= room.left - 0.5 && drawn.right <= room.right + 0.5,
            inWash: drawn.left >= wash.left - 0.5 && drawn.right <= wash.right + 0.5,
            size: parseFloat(getComputedStyle(words).fontSize),
            words: { left: drawn.left, right: drawn.right, top: drawn.top, bottom: drawn.bottom },
            plot: rect(plot),
            area: { left: area.left, right: area.right, top: area.top }
          };
        });
        return {
          widget: tile.id,
          labels: labels,
          box: { left: box.left, right: box.right, top: box.top, bottom: box.bottom },
          spans: [...figure.querySelectorAll("[data-role='plot-span']")].map((span) => span.dataset.key),
          // How strong a window's wash and its swatch are drawn.
          washes: [...figure.querySelectorAll("[data-role='plot-span']")].map((span) => {
            const swatch = figure.querySelector(
              "[data-role='crash-chart-legend-row'][data-key='" + span.dataset.key + "'] [data-role='crash-chart-swatch']"
            );
            const alpha = swatch && getComputedStyle(swatch).backgroundColor.match(/[/,]\s*([\d.]+)\)$/);
            return {
              key: span.dataset.key,
              wash: parseFloat(getComputedStyle(span.querySelector("rect")).fillOpacity),
              swatch: alpha ? parseFloat(alpha[1]) : 1
            };
          }),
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
    for (const chart of charts) {
      // Over the year (XL) every window begins inside the period, so each
      // has its name in the markup; whether it stands on the plot is the
      // fit's.
      if (!chart.widget.endsWith("-2")) {
        const labelled = chart.labels.map((label) => label.key);
        for (const key of chart.spans) {
          if (!labelled.includes(key)) broken.push(chart.widget + ": the window " + key + " has no name on its plot");
        }
        // The manual dip has three days of room before the running window
        // begins: too narrow for its name, which stands whole in the legend.
        const manual = chart.labels.find((label) => label.key.startsWith("m:"));
        if (!manual) broken.push(chart.widget + ": the manual window has no name to leave out");
        else if (manual.shown) broken.push(chart.widget + ": „" + manual.text + "“ stands on the plot without room");
        const row = chart.rows.find((r) => manual && r.key === manual.key);
        if (manual && (!row || row.cut || !row.text.includes("Synthetic manual dip"))) {
          broken.push(chart.widget + ": the manual window is not named whole in the legend");
        }
      }
      const shown = chart.labels.filter((label) => label.shown);
      for (const label of chart.labels) {
        if (label.shown !== label.fits) {
          broken.push(chart.widget + ": „" + label.text + "“ " + (label.shown ? "stands on the plot without room" : "fits and is left out"));
        }
      }
      for (const label of shown) {
        if (label.size < FLOOR - 0.05) broken.push(chart.widget + ": „" + label.text + "“ is drawn at " + label.size.toFixed(1) + " px");
        if (!label.inWash) broken.push(chart.widget + ": „" + label.text + "“ leaves its window");
        const p = label.plot;
        const w = label.words;
        if (w.left < p.left - 0.5 || w.right > p.right + 0.5 || w.top < p.top - 0.5 || w.bottom > label.area.top + 0.5) {
          broken.push(chart.widget + ": „" + label.text + "“ leaves the room above its plot");
        }
      }
      shown.forEach((a, i) =>
        shown.slice(i + 1).forEach((b) => {
          const meet = a.words.left < b.words.right - 0.5 && b.words.left < a.words.right - 0.5;
          if (meet) broken.push(chart.widget + ": „" + a.text + "“ and „" + b.text + "“ overprint");
        })
      );
    }
    // Sprint 44 C1: the dip of the year beside its crashes.
    const year = charts.find((chart) => !chart.widget.endsWith("-2"));
    const dips = year.rows.filter((row) => /(^|· )Dip ·/.test(row.text)).map((row) => row.key);
    if (dips.length !== 1) broken.push(year.widget + ": " + dips.length + " rows say „Dip“, one window is a dip");
    const pale = year.washes.find((span) => span.key === dips[0]);
    for (const span of year.washes) {
      if (pale && span.key !== pale.key && !(pale.wash < span.wash && pale.swatch < span.swatch)) {
        broken.push(year.widget + ": the dip " + JSON.stringify(pale) + " is not paler than " + JSON.stringify(span));
      }
    }
    await page.click("#" + year.widget + " [data-role='crash-depth'] [data-depth='crash']");
    const drawn = (role) =>
      page.$$eval("#" + year.widget + " [data-role='" + role + "']", (all) => all.map((one) => one.dataset.key));
    await page
      .waitForFunction(
        ([id, key]) => !document.querySelector("#" + id + " [data-role='plot-span'][data-key='" + key + "']"),
        [year.widget, dips[0]],
        { timeout: 15000 }
      )
      .catch(() => broken.push(year.widget + ": „Ab 10 %“ leaves the dip on the plot"));
    const rest = year.spans.filter((key) => key !== dips[0]).sort().join();
    for (const role of ["plot-span", "crash-chart-legend-row"]) {
      const left = (await drawn(role)).sort().join();
      if (left !== rest) broken.push(year.widget + ": „Ab 10 %“ leaves " + left + " as " + role + ", not " + rest);
    }
    check(broken.length === 0, "the crash chart's names: " + broken.join("; "));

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
