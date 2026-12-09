// „Crashes im Vergleich“ L (Sprint 38 C2; board 03 of
// `ux-design-2026-12-08-sprint38/`; board 01, finding 7: names broken into
// three and four lines), driven in a real Chromium by
// test/browser/dashboard_crashes_test.exs, which boots the endpoint, seeds
// a synthetic crash world of five windows with long names and a dashboard
// with the tile at L, and passes the base URL, the dashboard's path and
// the mode as JSON in the only argument.
//
// mode "walk" measures, at 1200 x 900 (the L 462 px wide), 834 x 1112 and
// 760 x 580, in Inter and in DejaVu Sans (fonts.js), and at 1200 x 900 in
// a body narrowed to 288 px:
// - every name cell of the table (a row's window, `th[scope='row']`, and
//   its lowest security, `[data-role='crash-lowest']`) stands on at most
//   two lines — the name on one, the dates or the figure on the second;
// - the table draws four rows, each whole inside the tile's body;
// - in a body held 40 px shorter than it is at 1200 x 900 (a neighbour's
//   taller companions take its room), the rows that no longer fit are
//   left out whole: three rows, each whole.
// mode "attack" is the walk's own check: one window's name let wrap and
// lengthened, so its cell stands on three lines or more, seen named.
//
// With DASHBOARD_CRASHES_SHOTS naming a directory, the walk also saves the
// tile there at each window, in the page's own font.
//
// Prints one JSON object on stdout: {"ok": true, ...} or {"ok": false,
// "error": "..."}; the exit status is 0 either way unless the browser
// itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const path = require("path");
const { eachFont } = require("./fonts");

const args = JSON.parse(process.argv[2]);
const base = args.base_url;
const board = args.path;
const mode = args.mode || "walk";
const shots = process.env.DASHBOARD_CRASHES_SHOTS;

const SIZES = [
  { width: 1200, height: 900 },
  { width: 834, height: 1112 },
  { width: 760, height: 580 }
];
// The narrowest body a tile is laid out for (the Sprint 38 plan: from
// 288 px, `@container tile`).
const NARROW = 288;
// The rows an L draws (board 03).
const ROWS = 4;

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function open(page) {
  await visit(page, base + board + "?locale=de");
  const state = await settle(page);
  check(state.connected && state.settled, board + " did not settle: " + JSON.stringify(state));
  try {
    await page.waitForSelector("#dashboard-crashes [data-role='crashes-table']", { timeout: 15000 });
  } catch (_timeout) {
    throw new Error("the crash table was not drawn");
  }
}

// A resize starts the shell's transitions (the frame's padding follows the
// sidebar in 180 ms): measure once they ran (dashboard_widths.js).
async function resize(page, size) {
  await page.setViewportSize(size);
  await page.waitForFunction(
    () =>
      document
        .getAnimations()
        .every((a) => a.playState !== "running" || a.effect.getTiming().iterations === Infinity),
    null,
    { timeout: 5000, polling: 50 }
  );
}

// The table's rows: per row, the lines of each name cell (the distinct
// tops of its text's line boxes) and whether the row stands whole inside
// the tile's body.
function measure(page) {
  return page.evaluate(() => {
    const tile = document.getElementById("dashboard-crashes");
    const table = tile.querySelector("[data-form='wide'] [data-role='crashes-table']");
    const body = table.closest("[data-slot='body']") || table.parentElement;
    const box = body.getBoundingClientRect();
    const lines = (cell) => {
      const tops = [];
      const walker = document.createTreeWalker(cell, NodeFilter.SHOW_TEXT);
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        if (node.textContent.trim() === "") continue;
        const range = document.createRange();
        range.selectNodeContents(node);
        for (const r of range.getClientRects()) {
          if (r.width < 0.5 || r.height < 0.5) continue;
          if (!tops.some((t) => Math.abs(t - r.top) < 4)) tops.push(r.top);
        }
      }
      return tops.length;
    };
    const rows = [...table.querySelectorAll("tbody > tr")].map((tr) => {
      const r = tr.getBoundingClientRect();
      const window = tr.querySelector("th[scope='row']");
      const lowest = tr.querySelector("[data-role='crash-lowest']");
      return {
        key: tr.dataset.key,
        name: window.textContent.replace(/\s+/g, " ").trim().slice(0, 60),
        window: lines(window),
        lowest: lowest ? lines(lowest) : 0,
        whole: r.top >= box.top - 0.5 && r.bottom <= box.bottom + 0.5 && r.left >= box.left - 0.5 && r.right <= box.right + 0.5,
        drawn: r.height > 0 && tr.checkVisibility()
      };
    });
    return { body: { width: Math.round(box.width), height: Math.round(box.height) }, rows };
  });
}

function broken(m, at, rows = ROWS) {
  const errors = [];
  const drawn = m.rows.filter((r) => r.drawn);
  if (drawn.length !== rows) errors.push(at + ": the table draws " + drawn.length + " rows, not " + rows);
  for (const r of drawn) {
    if (r.window > 2) errors.push(at + ": the window cell „" + r.name + "“ stands on " + r.window + " lines");
    if (r.lowest > 2) errors.push(at + ": the lowest cell of „" + r.name + "“ stands on " + r.lowest + " lines");
    if (!r.whole) errors.push(at + ": the row „" + r.name + "“ is not whole inside the body");
  }
  return errors;
}

// The body narrowed to `width`, its table laid out by the body's width.
async function narrow(page, width) {
  await page.evaluate((width) => {
    const body = document.querySelector("#dashboard-crashes [data-form='wide']");
    body.style.width = width + "px";
    body.style.justifySelf = "start";
  }, width);
}

// The body held `by` px shorter than the grid makes it, its companions'
// room taken.
async function shorten(page, by) {
  await page.evaluate((by) => {
    const body = document.querySelector("#dashboard-crashes [data-form='wide']");
    body.style.maxHeight = body.getBoundingClientRect().height - by + "px";
  }, by);
}

async function walk(browser) {
  const errors = [];
  const measured = [];
  const context = await browser.newContext({ viewport: SIZES[0] });
  const page = await context.newPage();
  await open(page);
  for (const size of SIZES) {
    await resize(page, size);
    if (shots) await page.locator("#dashboard-crashes").screenshot({ path: path.join(shots, "crashes-" + size.width + ".png") });
    const results = await eachFont(page, async (font) => ({ at: size.width + " x " + size.height + " (" + font.name + ")", m: await measure(page) }));
    for (const r of results) {
      errors.push(...broken(r.m, r.at));
      measured.push({ at: r.at, body: r.m.body, rows: r.m.rows.map((row) => [row.window, row.lowest]) });
    }
  }
  await resize(page, SIZES[0]);
  await narrow(page, NARROW);
  if (shots) await page.locator("#dashboard-crashes").screenshot({ path: path.join(shots, "crashes-body-" + NARROW + ".png") });
  const results = await eachFont(page, async (font) => ({ at: "a body of " + NARROW + " px (" + font.name + ")", m: await measure(page) }));
  for (const r of results) {
    errors.push(...broken(r.m, r.at));
    measured.push({ at: r.at, body: r.m.body, rows: r.m.rows.map((row) => [row.window, row.lowest]) });
  }
  await open(page);
  await shorten(page, 40);
  const short = await eachFont(page, async (font) => ({ at: "a body 40 px shorter (" + font.name + ")", m: await measure(page) }));
  for (const r of short) {
    errors.push(...broken(r.m, r.at, ROWS - 1));
    measured.push({ at: r.at, body: r.m.body, rows: r.m.rows.map((row) => [row.window, row.lowest]) });
  }
  await leave(context);
  return { errors, measured };
}

async function attack(browser) {
  const context = await browser.newContext({ viewport: SIZES[0] });
  const page = await context.newPage();
  await open(page);
  await page.evaluate(() => {
    const cell = document.querySelector("#dashboard-crashes [data-form='wide'] tbody > tr th[scope='row']");
    const name = cell.querySelector("[data-name-slot]") || cell.firstElementChild;
    name.style.cssText += "display: block !important; white-space: normal !important; overflow: visible !important; width: auto !important;";
    name.textContent = "A synthetic window name far too long to stand on one line of its narrow column";
  });
  const m = await measure(page);
  await leave(context);
  return broken(m, "attack at 1200 x 900").filter((e) => e.includes("window cell"));
}

(async () => {
  const browser = await launchChromium();
  try {
    if (mode === "attack") {
      const caught = await attack(browser);
      process.stdout.write(JSON.stringify({ ok: true, caught }) + "\n");
    } else {
      const { errors, measured } = await walk(browser);
      if (errors.length > 0) {
        process.stdout.write(JSON.stringify({ ok: false, error: errors.join("\n"), measured }) + "\n");
      } else {
        process.stdout.write(JSON.stringify({ ok: true, measured }) + "\n");
      }
    }
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
