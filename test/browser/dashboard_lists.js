// „Tops und Flops“ L and „Beitrag je Position“ L (Sprint 38 C3; board 03
// of `ux-design-2026-12-08-sprint38/`; board 01, findings 3 and 9), driven
// in a real Chromium by test/browser/dashboard_lists_test.exs, which boots
// the endpoint, seeds a synthetic world of twenty ranked funds, a bond
// without a close and a dollar fund without a rate, stores a dashboard
// with both tiles at L side by side, and passes the base URL, the
// dashboard's path and the mode as JSON in the only argument.
//
// mode "walk" measures, in Inter and in DejaVu Sans (fonts.js):
// - at 1200 x 900, where an L is 462 x 448 and the grid gives its body
//   its height: „Tops und Flops“ draws seven rows a half in each ranking
//   (the switch set to each in turn), „Beitrag je Position“ six, every
//   row whole inside its tile's body and its figure inside its row, and
//   the line under them whole;
// - on „Day“ (`?period=1d`), where each price row keeps its two dates on
//   a second line: four price rows a half, each whole, at 1200 x 900 and
//   at 760 x 580;
// - in every row, the name clear of its figure (the closing act; the C
//   lens saw it run over the figure at 760 px in DejaVu Sans);
// - the marks: two rows of the contribution's ranking given „verkauft“,
//   and „verkauft“ with its days at zero („12 Tage mit 0“, the row's
//   short form), as the server draws them, each
//   as tall as `MoversCard.drawn/3` counts it (half a row, 19 px, a line)
//   and its marks inside the row, at 1200 x 900 and 760 x 580;
// - at 834 x 1112 and 760 x 580 (the narrower grid, a body that grows
//   with its rows) and in a body narrowed to 288 px at 1200 x 900: the
//   same rows, each whole.
// mode "attack" is the walk's own check: the rows of „Tops und Flops“
// made 12 px taller, so the last rows of a half no longer fit, seen named.
//
// With DASHBOARD_LISTS_SHOTS naming a directory, the walk also saves both
// tiles there at each window, in the page's own font.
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
const shots = process.env.DASHBOARD_LISTS_SHOTS;

const DESK = { width: 1200, height: 900 };
const NARROWER = [
  { width: 834, height: 1112 },
  { width: 760, height: 580 }
];
// An L at 1200 px (board 03).
const TILE = { width: 462, height: 448 };
// The narrowest body a tile is laid out for (the Sprint 38 plan).
const NARROW = 288;
// The rows each list draws (board 03; the build's count in both fonts).
const MOVERS = 7;
const DAY = 4;
const CONTRIBUTION = 6;

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function open(page, query = "") {
  await visit(page, base + board + "?locale=de" + query);
  const state = await settle(page);
  check(state.connected && state.settled, board + " did not settle: " + JSON.stringify(state));
  for (const selector of ["#dashboard-movers [data-role='movers-row']", "#dashboard-contribution [data-role='contribution-item']"]) {
    try {
      await page.waitForSelector(selector, { timeout: 15000 });
    } catch (_timeout) {
      throw new Error(selector + " was not drawn");
    }
  }
}

// A resize starts the shell's transitions: measure once they ran
// (dashboard_widths.js).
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

// The ranking the head's switch shows.
async function rank(page, side) {
  await page.evaluate((side) => {
    const input = document.querySelector("#dashboard-movers [data-role='movers-switch'] input[value='" + side + "']");
    input.checked = true;
    input.dispatchEvent(new Event("change", { bubbles: true }));
  }, side);
}

// Per tile: its box, and per list (a half of the shown ranking, or the
// contribution's rows) the rows drawn and whether each stands whole
// inside the box its tile's clipping parents leave, its figure inside it;
// and whether the line under them stands whole.
function measure(page) {
  return page.evaluate(() => {
    const clipBox = (el, tile) => {
      const box = { l: -Infinity, t: -Infinity, r: Infinity, b: Infinity };
      for (let n = el.parentElement; n && n !== tile.parentElement; n = n.parentElement) {
        const style = getComputedStyle(n);
        const x = style.overflowX !== "visible";
        const y = style.overflowY !== "visible";
        if (!x && !y) continue;
        const r = n.getBoundingClientRect();
        if (x) {
          box.l = Math.max(box.l, r.left + n.clientLeft);
          box.r = Math.min(box.r, r.left + n.clientLeft + n.clientWidth);
        }
        if (y) {
          box.t = Math.max(box.t, r.top + n.clientTop);
          box.b = Math.min(box.b, r.top + n.clientTop + n.clientHeight);
        }
      }
      return box;
    };
    const inside = (r, box) => r.top >= box.t - 0.5 && r.bottom <= box.b + 0.5 && r.left >= box.l - 0.5 && r.right <= box.r + 0.5;
    const drawn = (el) => el.getClientRects().length > 0 && el.checkVisibility();
    const rows = (list, selector, tile) =>
      [...(list ? list.querySelectorAll(selector) : [])].filter(drawn).map((row) => {
        const r = row.getBoundingClientRect();
        const figure = row.querySelector(".widget-row__figure, [data-role='movers-figure']");
        const f = figure ? figure.getBoundingClientRect() : r;
        const name = row.querySelector("[data-name-slot]") || row;
        const label = row.querySelector(".widget-row__label");
        return {
          name: name.textContent.replace(/\s+/g, " ").trim().slice(0, 40),
          whole: inside(r, clipBox(row, tile)) && f.right <= r.right + 0.5 && f.left >= r.left - 0.5,
          clear: !figure || !label || label.getBoundingClientRect().right <= f.left + 0.5
        };
      });
    const line = (el, tile) => (el && drawn(el) ? inside(el.getBoundingClientRect(), clipBox(el, tile)) : null);
    const movers = document.getElementById("dashboard-movers");
    const contribution = document.getElementById("dashboard-contribution");
    const side = [...movers.querySelectorAll("[data-form='wide'] :is([data-role='movers-return'], [data-role='movers-contribution'])")].find(drawn);
    const box = movers.getBoundingClientRect();
    return {
      tile: { width: Math.round(box.width), height: Math.round(box.height) },
      side: side && side.dataset.role.replace("movers-", ""),
      halves: side ? [...side.querySelectorAll("[data-half]")].map((half) => ({ half: half.dataset.half, rows: rows(half, "[data-role='movers-row']", movers) })) : [],
      moversLine: side ? line(side.querySelector("[data-role='movers-rest']"), movers) : null,
      contribution: rows(contribution.querySelector("[data-form='wide']"), "[data-role='contribution-item']", contribution),
      contributionLine: line(contribution.querySelector("[data-form='wide'] [data-role='contribution-widget-more']"), contribution),
      figure: line(contribution.querySelector("[data-role='contribution-result']"), contribution)
    };
  });
}

function broken(m, at, want) {
  const errors = [];
  for (const h of m.halves) {
    if (want.movers !== null && h.rows.length !== want.movers) errors.push(at + ": „Tops und Flops“ " + m.side + " " + h.half + " draws " + h.rows.length + " rows, not " + want.movers);
    for (const r of h.rows) if (!r.whole) errors.push(at + ": „Tops und Flops“ " + m.side + " " + h.half + ", the row „" + r.name + "“ is not whole inside the body");
    for (const r of h.rows) if (!r.clear) errors.push(at + ": „Tops und Flops“ " + m.side + " " + h.half + ", the name „" + r.name + "“ runs over its figure");
  }
  if (m.halves.length !== 2) errors.push(at + ": „Tops und Flops“ draws " + m.halves.length + " halves");
  if (m.moversLine === false) errors.push(at + ": „Tops und Flops“'s line under the rows is not whole");
  if (want.contribution) {
    if (m.contribution.length !== CONTRIBUTION) errors.push(at + ": „Beitrag je Position“ draws " + m.contribution.length + " rows, not " + CONTRIBUTION);
    for (const r of m.contribution) if (!r.whole) errors.push(at + ": „Beitrag je Position“, the row „" + r.name + "“ is not whole inside the body");
    for (const r of m.contribution) if (!r.clear) errors.push(at + ": „Beitrag je Position“, the name „" + r.name + "“ runs over its figure");
    if (m.contributionLine === false) errors.push(at + ": „Beitrag je Position“'s line under the rows is not whole");
    if (m.figure !== true) errors.push(at + ": „Beitrag je Position“'s figure is not whole");
  }
  return errors;
}

// Both rankings, each in both fonts.
async function both(page, at, want) {
  const errors = [];
  const measured = [];
  for (const side of ["return", "contribution"]) {
    await rank(page, side);
    const results = await eachFont(page, async (font) => ({ at: at + " " + side + " (" + font.name + ")", m: await measure(page) }));
    for (const r of results) {
      const sideWant = side === "contribution" && want.contributionSide !== undefined ? { ...want, movers: want.contributionSide } : want;
      errors.push(...broken(r.m, r.at, sideWant));
      measured.push({ at: r.at, tile: r.m.tile, halves: r.m.halves.map((h) => h.rows.length), contribution: r.m.contribution.length });
    }
  }
  await rank(page, "return");
  return { errors, measured };
}

// The marks (see the header): the first two rows of the contribution's
// highest half given the marks the server draws, then measured against a
// plain row in each font.
async function marks(page, at) {
  await rank(page, "contribution");
  await page.evaluate(() => {
    const rows = document.querySelectorAll("#dashboard-movers [data-form='wide'] [data-role='movers-contribution'] [data-half='highest'] [data-role='movers-row']");
    const sold = "<span class='badge badge--neutral' data-role='movers-sold'>verkauft</span>";
    const zero = "<span class='contribution-unvalued-mark' data-role='movers-unvalued-mark'>12 Tage mit 0</span>";
    [sold, sold + zero].forEach((html, i) => {
      const name = rows[i].querySelector(".widget-row__name");
      for (const old of name.querySelectorAll(".widget-row__sub")) old.remove();
      const sub = document.createElement("small");
      sub.className = "widget-row__sub";
      sub.innerHTML = html;
      name.appendChild(sub);
    });
  });
  const results = await eachFont(page, async (font) => ({
    at: at + " (" + font.name + ")",
    m: await page.evaluate(() => {
      const rows = [...document.querySelectorAll("#dashboard-movers [data-form='wide'] [data-role='movers-contribution'] [data-half='highest'] [data-role='movers-row']")];
      return rows.slice(0, 3).map((row) => {
        const r = row.getBoundingClientRect();
        const sub = row.querySelector(".widget-row__sub");
        const label = row.querySelector(".widget-row__label").getBoundingClientRect();
        const figure = row.querySelector(".widget-row__figure").getBoundingClientRect();
        const marks = sub ? [...sub.children].map((m) => m.getBoundingClientRect()) : [];
        return {
          height: r.height,
          clear: label.right <= figure.left + 0.5,
          inside: marks.every((m) => m.left >= r.left - 0.5 && m.right <= r.right + 0.5 && m.bottom <= r.bottom + 0.5),
          lines: marks.length === 0 ? 0 : new Set(marks.map((m) => Math.round(m.top))).size
        };
      });
    })
  }));
  const errors = [];
  for (const { at: where, m } of results) {
    const [one, two, plain] = m;
    if (Math.abs(one.height - (plain.height + 19)) > 0.5) errors.push(where + ": a row with „verkauft“ is " + one.height + " px, not " + (plain.height + 19));
    if (Math.abs(two.height - (plain.height + 19 * two.lines)) > 0.5 || two.lines > 2)
      errors.push(where + ": a row with both marks is " + two.height + " px on " + two.lines + " lines, not " + (plain.height + 19 * two.lines));
    for (const [i, row] of [one, two].entries()) {
      if (!row.clear) errors.push(where + ": the marked row " + (i + 1) + "'s name runs over its figure");
      if (!row.inside) errors.push(where + ": the marked row " + (i + 1) + "'s marks leave the row");
    }
  }
  return errors;
}

async function narrow(page, width) {
  await page.evaluate((width) => {
    for (const id of ["dashboard-movers", "dashboard-contribution"]) {
      const body = document.querySelector("#" + id + " [data-form='wide']");
      body.style.width = width + "px";
      body.style.justifySelf = "start";
    }
  }, width);
}

async function shoot(page, name) {
  if (!shots) return;
  for (const id of ["dashboard-movers", "dashboard-contribution"]) {
    await page.locator("#" + id).screenshot({ path: path.join(shots, id.replace("dashboard-", "") + "-" + name + ".png") });
  }
}

async function walk(browser) {
  const errors = [];
  const measured = [];
  const context = await browser.newContext({ viewport: DESK });
  const page = await context.newPage();
  const add = (r) => {
    errors.push(...r.errors);
    measured.push(...r.measured);
  };

  await open(page);
  await shoot(page, "1200");
  const tile = (await measure(page)).tile;
  if (Math.abs(tile.width - TILE.width) > 1 || Math.abs(tile.height - TILE.height) > 1)
    errors.push("1200 x 900: „Tops und Flops“ L is " + tile.width + " x " + tile.height + ", not " + TILE.width + " x " + TILE.height);
  add(await both(page, "1200 x 900", { movers: MOVERS, contribution: true }));

  for (const size of NARROWER) {
    await resize(page, size);
    await shoot(page, String(size.width));
    add(await both(page, size.width + " x " + size.height, { movers: MOVERS, contribution: true }));
  }

  await resize(page, DESK);
  await narrow(page, NARROW);
  await shoot(page, "body-" + NARROW);
  add(await both(page, "a body of " + NARROW + " px", { movers: MOVERS, contribution: true }));

  await open(page, "&period=1d");
  await shoot(page, "day");
  add(await both(page, "1200 x 900 on „Day“", { movers: DAY, contributionSide: MOVERS, contribution: false }));
  await resize(page, NARROWER[1]);
  add(await both(page, "760 x 580 on „Day“", { movers: DAY, contributionSide: MOVERS, contribution: false }));

  for (const size of [DESK, NARROWER[1]]) {
    await resize(page, size);
    await open(page);
    errors.push(...(await marks(page, "the marks at " + size.width + " x " + size.height)));
  }

  await leave(context);
  return { errors, measured };
}

async function attack(browser) {
  const context = await browser.newContext({ viewport: DESK });
  const page = await context.newPage();
  await open(page);
  await page.addStyleTag({ content: "#dashboard-movers [data-role='movers-row'] { padding-bottom: 12px !important; }" });
  const m = await measure(page);
  await leave(context);
  return broken(m, "attack at 1200 x 900", { movers: MOVERS, contribution: false }).filter((e) => e.includes("is not whole inside the body"));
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
