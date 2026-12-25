// „Tops und Flops“ L and „Beitrag je Position“ L (Sprint 38 C3; board 03
// of `ux-design-2026-12-08-sprint38/`; board 01, findings 3 and 9),
// „Abstand zum Hoch“ L (Sprint 39 R1; the same board 03 and board 02 of
// `ux-design-2026-12-10-sprint39/`) and „Erholer nach Crashes“ L and XL
// (Sprint 39 R2), driven in a real Chromium by
// test/browser/dashboard_lists_test.exs, which boots the endpoint, seeds a
// synthetic world of twenty ranked funds, a bond without a close and a
// dollar fund without a rate, stores a dashboard with the first two tiles
// at L side by side, „Abstand zum Hoch“ L and „Erholer nach Crashes“ L
// under them, „Erholer nach Crashes“ XL, „Beitrag je Position“ XL,
// „Tops und Flops“ M and „Abstand zum Hoch“ XL under those, and passes
// the base URL, the dashboard's path and the mode as JSON in the only
// argument.
//
// mode "walk" measures, on one load of the dashboard, one of its „Day“ and one in
// English, in Inter and in DejaVu Sans (fonts.js):
// - at 1200 x 900, where an L is 462 x 448 and the grid gives its body
//   its height: „Tops und Flops“ draws seven rows a half in each ranking
//   (the switch set to each in turn), „Beitrag je Position“ six, every
//   row whole inside its tile's body and its figure inside its row, and
//   the line under them whole; each ranking's halves side by side; the same
//   in English, there and at 393 px;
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
//   same rows, each whole;
// - „Abstand zum Hoch“ L, at 1200 x 900, 834 x 1112, 760 x 580, 1024 x
//   768 beside the sidebar, 700 and 393 px (two units, one column) and in
//   a body narrowed to 288 px at 393 px, where its tile grows with its
//   rows: nine rows, each whole inside the body, each name on one line
//   (the line boxes its text draws), every part of a row inside the row,
//   and the footer's line („… weitere in der Liste“) whole; off the grid,
//   where the body is under 404 px (a tile under 440 px), each row is two
//   lines, the 52-week high and the
//   largest drawdown under the name, and on the 12-column grid, at every
//   width (also at 834 x 1112, 760 x 580 and 1024 x 768 beside the
//   sidebar, where an L is under 440 px), the table's four columns and
//   the tile needing no more height than the grid's L (read with its row
//   partner out of the layout; the closing act of Sprint 39); at L and XL
//   (under the lists) each row read in the order it is drawn where it is
//   two lines, and each cell under its own column's head where the head
//   is drawn (the closing act's accessibility pass).
// - „Erholer nach Crashes“ L and XL (Sprint 39 R2; board 03 and board
//   02, rule 4), at 1200 x 900 (462 and 924 x 448), 834 x 1112, 760 x 580,
//   700 and 393 px and in a body narrowed to 288 px at 700 px: of the
//   three newest windows the one no fund answers draws no column, so two
//   columns, seven rows each; every row whole inside the body, its name
//   on one line, its figure inside its column and on its name's line, the
//   name 2 em wide or more, „mehrfach“ (where drawn) inside the column
//   and clear of the name and the figure (the closing act of Sprint 39); where the body is 404 px or
//   wider (a tile of 440 px), and on the 12-column grid, whose fixed
//   height could not hold two windows of seven one under the other (an L
//   of 395 px at 834 px), the columns side by side on one top, of one
//   width, sharing the body's whole width; in a narrower body off the grid
//   one under the other, each the body's width, in their order.
// - at every window, one ranking drawn, the one the switch chose;
// - off the grid (Sprint 39 W3; ADR-0062's amendment of 2026-12-10,
//   points 1 and 4; board 02 of ux-design-2026-12-10-sprint39, rules 1
//   and 4), at 393 x 852 (one column) and 700 x 900 (two units): the
//   switch drawn with targets of 44 px, its chosen option filled with the
//   accent, and for each of its positions one
//   ranking with seven rows a half, as on the grid; under a tile width
//   of 440 px the halves one under the other, from it side by side;
//   every name on one line in a cell 120 px wide or more; every row
//   inside its tile; „Tops und Flops“ M its three and three, arranged by
//   the same rule. „Beitrag je Position“ L its six rows, XL its eight,
//   under a tile width of 440 px in one column, each row's value course
//   on its second line.
// mode "three", after the test removed the window no fund answers: the
// three newest windows all answer, so three columns, three rows each at L
// and seven at XL, measured as above.
//
// Mode "walk" is its own check too (`attack`, `attackOffGrid`), each defect
// drawn on the page it walks and taken back: the rows of „Tops und Flops“
// made 12 px taller, so the last rows of a half no longer fit, the names
// of „Abstand zum Hoch“ let wrap, „Erholer nach Crashes“ XL given the
// three fixed tracks of before Sprint 39 R2 (two windows fill two
// thirds), „Tops und Flops“' halves one under the other, „Abstand zum
// Hoch“ L given the phone's two-line rows on the grid at 834 x 1112, its L
// and XL rows read in the markup's order of before at 393 px and their
// head's columns in that order at 1200 px, „Erholer nach Crashes“ L given
// the row of before
// the closing act (every row
// marked „mehrfach“ inline, columns of 131 px: a name narrower than its
// floor, a figure off its name's line), and its L's columns kept side by
// side in a 288 px body, each seen named; and at 393 x 852 each off-grid
// rule of Sprint 39 W3 broken on purpose (both rankings drawn, the halves
// side by side, a name wrapped onto a second line, a row left out, a
// small switch, a chosen option without its fill, „Beitrag je Position“
// XL in two columns, M's halves side by side), each seen named.
//
// With DASHBOARD_LISTS_SHOTS naming a directory, the walk also saves the
// seven tiles there at each window, in the page's own font.
//
// Prints one JSON object on stdout: {"ok": true, ...} or {"ok": false,
// "error": "..."}; the exit status is 0 either way unless the browser
// itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const path = require("path");
const { eachFont } = require("./fonts");
const { resize, undone } = require("./walk");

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
// A window beside the sidebar whose dashboard is the 12-column grid with
// an L under 440 px (the closing act of Sprint 39: 359 to 440 px on a
// dashboard of 721 to about 880 px).
const BESIDE = { width: 1024, height: 768 };
// An L at 1200 px (board 03).
const TILE = { width: 462, height: 448 };
// The narrowest body a tile is laid out for (the Sprint 38 plan).
const NARROW = 288;
// The rows each list draws (board 03; the build's count in both fonts).
const MOVERS = 7;
const DAY = 4;
const CONTRIBUTION = 6;
const DISTANCE = 9;
// The body's width under which „Abstand zum Hoch“'s rows are two lines: a
// tile of 440 px less its 18 px a side (app.css, S39 R1).
const DISTANCE_ROWS_UNDER = 404;
// Its tiles, L and XL (the reading order, the closing act of Sprint 39).
const DISTANCE_TILES = ["dashboard-distance", "dashboard-distance-2"];
// „Erholer nach Crashes“ (S39 R2): its tiles, L first in the layout, the
// columns it draws in each mode and their rows, by size (board 03: up to
// seven a window, three where an L holds three), and the body's width
// under which its windows stand one under the other (app.css, S39 R2).
const REBOUNDERS = { L: "dashboard-rebounders", XL: "dashboard-rebounders-2" };
const REBOUND_WANT = {
  walk: { columns: 2, rows: { L: 7, XL: 7 } },
  three: { columns: 3, rows: { L: 3, XL: 7 } }
};
const REBOUND_STACK_UNDER = 404;
// The least width a row's name keeps beside its figure, in its own font's
// em (the closing act of Sprint 39: a name marked „mehrfach“ kept one
// letter, 0.1 em, in a column of 131 px, and the figure fell to the line
// under it). Two em is two letters and the ellipsis in DejaVu Sans: what
// the narrowest column of the grid leaves, an L of three windows at a
// 760 px window (97 px) beside a rise of three digits („+114,3 %“), where
// the name measures 2.2 em in DejaVu Sans and 2.6 em in Inter; from a
// column of 109 px (834 px) it keeps 3 em or more.
const REBOUND_NAME_EM = 2;
// One column and two units (dashboard_widths.js).
const PHONES = [
  { width: 393, height: 852 },
  { width: 700, height: 900 }
];
const CONTRIBUTION_XL = 8;
const MOVERS_M = 3;
// Off the grid (Sprint 39 W3): a phone's window, one column, and an
// unfolded phone held upright, two units.
const OFF_GRID = PHONES;
// Under this tile width what stands side by side stands one under the
// other (the amendment of 2026-12-10, point 4).
const STACK = 440;
// The narrowest name cell a row keeps (the Sprint 39 plan, W3).
const NAME = 120;
// A target a thumb presses off the grid (§6; the amendment's point 6).
const TAP = 44;

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function open(page, query = "", locale = "de") {
  await visit(page, base + board + "?locale=" + locale + query);
  const state = await settle(page);
  check(state.connected && state.settled, board + " did not settle: " + JSON.stringify(state));
  for (const selector of [
    "#dashboard-movers [data-role='movers-row']",
    "#dashboard-contribution [data-role='contribution-item']",
    "#dashboard-distance [data-role='distance-row']",
    "#" + REBOUNDERS.L + " [data-role='rebounder']",
    "#" + REBOUNDERS.XL + " [data-role='rebounder']"
  ]) {
    try {
      await page.waitForSelector(selector, { timeout: 15000 });
    } catch (_timeout) {
      throw new Error(selector + " was not drawn");
    }
  }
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
    const sides = [...movers.querySelectorAll("[data-form='wide'] :is([data-role='movers-return'], [data-role='movers-contribution'])")].filter(drawn);
    const side = sides[0];
    const box = movers.getBoundingClientRect();
    return {
      tile: { width: Math.round(box.width), height: Math.round(box.height) },
      side: side && side.dataset.role.replace("movers-", ""),
      // Every ranking drawn: one, the switch's (Sprint 39 W3).
      sides: sides.map((el) => el.dataset.role.replace("movers-", "")),
      halves: side
        ? [...side.querySelectorAll("[data-half]")].map((half) => {
            const { left, right, top } = half.getBoundingClientRect();
            return { half: half.dataset.half, left, right, top, rows: rows(half, "[data-role='movers-row']", movers) };
          })
        : [],
      moversLine: side ? line(side.querySelector("[data-role='movers-rest']"), movers) : null,
      contribution: rows(contribution.querySelector("[data-form='wide']"), "[data-role='contribution-item']", contribution),
      contributionLine: line(contribution.querySelector("[data-role='contribution-widget-more']"), contribution),
      figure: line(contribution.querySelector("[data-role='contribution-result']"), contribution)
    };
  });
}

function broken(m, at, want) {
  const errors = [];
  if (m.sides.length !== 1 || (want.side && m.side !== want.side)) {
    errors.push(at + ": „Tops und Flops“ draws " + m.sides.length + " ranking(s) [" + m.sides.join(", ") + "], not the switch's one" + (want.side ? " (" + want.side + ")" : ""));
  }
  for (const h of m.halves) {
    if (want.movers !== null && h.rows.length !== want.movers) errors.push(at + ": „Tops und Flops“ " + m.side + " " + h.half + " draws " + h.rows.length + " rows, not " + want.movers);
    for (const r of h.rows) if (!r.whole) errors.push(at + ": „Tops und Flops“ " + m.side + " " + h.half + ", the row „" + r.name + "“ is not whole inside the body");
    for (const r of h.rows) if (!r.clear) errors.push(at + ": „Tops und Flops“ " + m.side + " " + h.half + ", the name „" + r.name + "“ runs over its figure");
  }
  if (m.halves.length !== 2) errors.push(at + ": „Tops und Flops“ draws " + m.halves.length + " halves");
  const [first, second] = m.halves;
  if (want.beside && second && (Math.abs(second.top - first.top) > 1 || second.left < first.right)) errors.push(at + ": „Tops und Flops“ " + m.side + " does not stand its halves side by side");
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

// „Abstand zum Hoch“: its body's width, the rows drawn, and per row
// whether it stands whole inside the box its tile's clipping parents
// leave, every part of it inside it, how many line boxes its name draws,
// and whether its second line (the high and the drawdown) stands under
// the name; the table's head columns drawn; the footer's line whole.
function measureDistance(page) {
  return page.evaluate(() => {
    const tile = document.getElementById("dashboard-distance");
    const body = tile.querySelector("[data-form='wide']");
    const clipBox = (el) => {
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
    // The line boxes a cell's text draws: its text nodes' rects, by their
    // tops (an element's own box stands apart from its text's by the
    // half-leading, so only text is read).
    const lines = (el) => {
      const tops = [];
      const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        if (!node.textContent.trim()) continue;
        const range = document.createRange();
        range.selectNodeContents(node);
        for (const r of range.getClientRects()) if (r.width > 0 && r.height > 0) tops.push(Math.round(r.top));
      }
      return new Set(tops).size;
    };
    const rows = [...body.querySelectorAll("[data-role='distance-row']")].filter(drawn).map((row) => {
      const r = row.getBoundingClientRect();
      const name = row.querySelector("th");
      const n = name.getBoundingClientRect();
      const parts = [...row.querySelectorAll("th, td")].filter(drawn);
      const high = row.querySelector("[data-role='distance-high']");
      const drawdown = row.querySelector("[data-role='distance-drawdown']");
      const under = (el) => el && drawn(el) && el.getBoundingClientRect().top >= n.bottom - 0.5;
      return {
        name: name.textContent.replace(/\s+/g, " ").trim().slice(0, 40),
        whole: inside(r, clipBox(row)),
        parts: parts.every((p) => {
          const q = p.getBoundingClientRect();
          return q.left >= r.left - 0.5 && q.right <= r.right + 0.5 && q.top >= r.top - 0.5 && q.bottom <= r.bottom + 0.5;
        }),
        lines: lines(name),
        second: under(high) && under(drawdown)
      };
    });
    const foot = tile.querySelector("[data-role='distance-foot']");
    const head = [...body.querySelectorAll("thead th")].filter(drawn).length;
    // The 12-column grid: a dashboard (`container: dashboard`) 720 px wide
    // or more, where an L is as high as the grid's four rows make it (as
    // „Tops und Flops“ L above) and a tile whose content needs more makes
    // its row grow. The tile's own height is read with its row partner
    // („Erholer nach Crashes“ L) taken out of the layout for the read, so
    // a partner that grows does not count.
    const grid = tile.closest(".dashboard").getBoundingClientRect().width >= 720;
    const partner = document.getElementById("dashboard-rebounders");
    const shown = partner.style.display;
    partner.style.display = "none";
    const own = Math.round(tile.getBoundingClientRect().height);
    partner.style.display = shown;
    return {
      body: Math.round(body.getBoundingClientRect().width),
      grid,
      height: own,
      l: Math.round(document.getElementById("dashboard-movers").getBoundingClientRect().height),
      rows,
      head,
      foot: foot && drawn(foot) ? inside(foot.getBoundingClientRect(), clipBox(foot)) : null
    };
  });
}

function distanceBroken(m, at) {
  const errors = [];
  // Two lines a row off the grid only (the closing act of Sprint 39: on
  // a dashboard of 721 to about 880 px an L is 359 to 440 px wide, and its
  // rows took the phone's two lines there, the tile 737 to 773 px high).
  const two = m.body < DISTANCE_ROWS_UNDER && !m.grid;
  if (m.grid && m.height > m.l + 1) errors.push(at + ": „Abstand zum Hoch“ L needs " + m.height + " px on the grid, more than the grid's L of " + m.l + " px");
  if (m.rows.length !== DISTANCE) errors.push(at + ": „Abstand zum Hoch“ draws " + m.rows.length + " rows, not " + DISTANCE);
  for (const r of m.rows) {
    if (!r.whole) errors.push(at + ": „Abstand zum Hoch“, the row „" + r.name + "“ is not whole inside the body");
    if (!r.parts) errors.push(at + ": „Abstand zum Hoch“, a part of the row „" + r.name + "“ stands outside it");
    if (r.lines !== 1) errors.push(at + ": „Abstand zum Hoch“, the name „" + r.name + "“ is taller than one line (" + r.lines + " lines)");
    if (two && !r.second) errors.push(at + ": „Abstand zum Hoch“, the row „" + r.name + "“ has no second line under its name in a body of " + m.body + " px");
  }
  if (two && m.head !== 0) errors.push(at + ": „Abstand zum Hoch“ draws its table's head in a body of " + m.body + " px");
  if (!two && m.head !== 4) errors.push(at + ": „Abstand zum Hoch“ draws " + m.head + " head columns in a body of " + m.body + " px, not 4");
  if (m.foot !== true) errors.push(at + ": „Abstand zum Hoch“'s footer line is not whole");
  return errors;
}

// „Erholer nach Crashes“, per size: its body's box, and per column its
// box and per row whether it stands whole inside the box its tile's
// clipping parents leave, how many line boxes its name draws and whether
// its figure stands inside its column.
function measureRebounders(page) {
  return page.evaluate((ids) => {
    const out = {};
    for (const [size, id] of Object.entries(ids)) {
      const tile = document.getElementById(id);
      const body = tile.querySelector("[data-form='wide']");
      const clipBox = (el) => {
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
      const lines = (el) => {
        const tops = [];
        const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
        for (let node = walker.nextNode(); node; node = walker.nextNode()) {
          if (!node.textContent.trim()) continue;
          const range = document.createRange();
          range.selectNodeContents(node);
          for (const r of range.getClientRects()) if (r.width > 0 && r.height > 0) tops.push(Math.round(r.top));
        }
        return new Set(tops).size;
      };
      const box = (r) => ({ l: r.left, t: r.top, r: r.right, b: r.bottom });
      const b = body.getBoundingClientRect();
      const columns = [...body.querySelectorAll("[data-role='rebounders-list']")].filter(drawn).map((column) => {
        const c = column.getBoundingClientRect();
        const rows = [...column.querySelectorAll("[data-role='rebounder']")].filter(drawn).map((row) => {
          const r = row.getBoundingClientRect();
          const name = row.querySelector("[data-name-slot]");
          const n = name.getBoundingClientRect();
          const figure = row.querySelector("[data-role='rebounder-return']").getBoundingClientRect();
          const mark = row.querySelector("[data-role='rebounder-repeated']");
          const k = mark && drawn(mark) ? mark.getBoundingClientRect() : null;
          // Two boxes cross where they share both a stretch across and one
          // down.
          const cross = (a, b) => a.left < b.right - 0.5 && b.left < a.right - 0.5 && a.top < b.bottom - 0.5 && b.top < a.bottom - 0.5;
          return {
            name: name.textContent.replace(/\s+/g, " ").trim().slice(0, 40),
            whole: inside(r, clipBox(row)),
            lines: lines(name),
            figure: figure.left >= c.left - 0.5 && figure.right <= c.right + 0.5,
            // The name's width in its own font's em (the closing act: a
            // name marked „mehrfach“ kept one letter in a column of 131 px).
            em: Math.round((10 * n.width) / parseFloat(getComputedStyle(name).fontSize)) / 10,
            // The figure on the name's line: their boxes share a stretch
            // down.
            beside: figure.top < n.bottom - 0.5 && figure.bottom > n.top + 0.5,
            // „mehrfach“, where drawn: inside the column, crossing neither
            // the name nor the figure.
            mark: k ? k.left >= c.left - 0.5 && k.right <= c.right + 0.5 && !cross(k, n) && !cross(k, figure) : null
          };
        });
        return { key: column.dataset.key, box: box(c), rows };
      });
      // The 12-column grid: a dashboard (`container: dashboard`) 720 px
      // wide or more, where the tile's height is fixed.
      const dashboard = tile.closest(".dashboard");
      out[size] = { body: Math.round(b.width), box: box(b), columns, grid: dashboard.getBoundingClientRect().width >= 720 };
    }
    return out;
  }, REBOUNDERS);
}

function reboundersBroken(m, at, want) {
  const errors = [];
  for (const [size, t] of Object.entries(m)) {
    const name = "„Erholer nach Crashes“ " + size;
    const cols = t.columns;
    if (cols.length !== want.columns) errors.push(at + ": " + name + " draws " + cols.length + " columns, not " + want.columns);
    for (const c of cols) {
      if (c.rows.length !== want.rows[size]) errors.push(at + ": " + name + ", the column " + c.key + " draws " + c.rows.length + " rows, not " + want.rows[size]);
      for (const r of c.rows) {
        if (!r.whole) errors.push(at + ": " + name + ", the row „" + r.name + "“ is not whole inside the body");
        if (r.lines !== 1) errors.push(at + ": " + name + ", the name „" + r.name + "“ is taller than one line (" + r.lines + " lines)");
        if (!r.figure) errors.push(at + ": " + name + ", the figure of „" + r.name + "“ leaves its column");
        if (r.em < REBOUND_NAME_EM) errors.push(at + ": " + name + ", the name „" + r.name + "“ is " + r.em + " em wide in a column of " + Math.round(c.box.r - c.box.l) + " px, under " + REBOUND_NAME_EM);
        if (!r.beside) errors.push(at + ": " + name + ", the figure of „" + r.name + "“ is not on its name's line in a column of " + Math.round(c.box.r - c.box.l) + " px");
        if (r.mark === false) errors.push(at + ": " + name + ", „mehrfach“ of „" + r.name + "“ crosses its name or figure or leaves its column");
      }
    }
    if (cols.length === 0) continue;
    const near = (a, b) => Math.abs(a - b) <= 1;
    const width = t.box.r - t.box.l;
    if (t.grid || t.body >= REBOUND_STACK_UNDER) {
      // Side by side: one top, one width, from the body's left edge to its
      // right one.
      const tops = cols.every((c) => near(c.box.t, cols[0].box.t));
      const order = cols.every((c, i) => i === 0 || c.box.l >= cols[i - 1].box.r - 0.5);
      const widths = cols.every((c) => near(c.box.r - c.box.l, cols[0].box.r - cols[0].box.l));
      if (!tops || !order) errors.push(at + ": " + name + "'s columns do not stand side by side in a body of " + t.body + " px");
      if (!widths) errors.push(at + ": " + name + "'s columns are not of one width in a body of " + t.body + " px");
      const span = cols[cols.length - 1].box.r - cols[0].box.l;
      if (!near(cols[0].box.l, t.box.l) || !near(cols[cols.length - 1].box.r, t.box.r))
        errors.push(at + ": " + name + "'s " + cols.length + " columns fill " + Math.round((100 * span) / width) + " % of the body (" + Math.round(span) + " of " + t.body + " px)");
    } else {
      // One under the other: each the body's width, each under the one
      // before it.
      const full = cols.every((c) => near(c.box.l, t.box.l) && near(c.box.r, t.box.r));
      const under = cols.every((c, i) => i === 0 || c.box.t >= cols[i - 1].box.b - 0.5);
      if (!full || !under) errors.push(at + ": " + name + "'s columns stand side by side in a body of " + t.body + " px");
    }
  }
  return errors;
}

// „Erholer nach Crashes“ in both fonts.
async function rebounders(page, at, want) {
  const results = await eachFont(page, async (font) => ({ at: at + " (" + font.name + ")", m: await measureRebounders(page) }));
  const errors = [];
  const measured = [];
  for (const r of results) {
    errors.push(...reboundersBroken(r.m, r.at, want));
    const counts = {};
    for (const [size, t] of Object.entries(r.m))
      counts[size] = {
        body: t.body,
        grid: t.grid,
        columns: t.columns.length,
        rows: t.columns.map((c) => c.rows.length),
        width: t.columns.map((c) => Math.round(c.box.r - c.box.l)),
        least_em: Math.min(...t.columns.flatMap((c) => c.rows.map((x) => x.em))),
        marks: t.columns.reduce((sum, c) => sum + c.rows.filter((x) => x.mark !== null).length, 0)
      };
    measured.push({ at: r.at, rebounders: counts });
  }
  return { errors, measured };
}

// „Abstand zum Hoch“ L and XL, the order its cells are read in (the
// closing act of Sprint 39, the accessibility pass): per tile whether its
// head is drawn, and per row its drawn cells in the markup's order, how
// many pairs of them the screen draws the other way round (one before the
// other: above it, or on its line and to its left), and per cell whether
// the head's column its place in the markup gives it (a head over two
// columns counts two) stands over it.
function measureDistanceOrder(page) {
  return page.evaluate((ids) => {
    const drawn = (el) => el.getClientRects().length > 0 && el.checkVisibility();
    const part = (el) => (el.className.match(/widget-distance-table__(\w+)/) || [null, el.tagName])[1];
    const out = {};
    for (const id of ids) {
      const body = document.querySelector("#" + id + " [data-form='wide']");
      const heads = [...body.querySelectorAll("thead th")].filter(drawn);
      const columns = heads.flatMap((th) => Array(Number(th.getAttribute("colspan") || 1)).fill(th.getBoundingClientRect()));
      const rows = [...body.querySelectorAll("[data-role='distance-row']")].filter(drawn).map((row) => {
        const cells = [...row.children].filter(drawn);
        const boxes = cells.map((c) => c.getBoundingClientRect());
        const before = (a, b) => (a.bottom <= b.top + 1 ? true : b.bottom <= a.top + 1 ? false : a.left < b.left);
        let inversions = 0;
        for (let i = 0; i < boxes.length; i++) for (let j = i + 1; j < boxes.length; j++) if (before(boxes[j], boxes[i])) inversions++;
        const headed = heads.length === 0 ? null : boxes.every((b, i) => {
          const h = columns[i];
          const middle = (b.left + b.right) / 2;
          return h && middle >= h.left - 0.5 && middle <= h.right + 0.5;
        });
        return { name: row.querySelector("th").textContent.replace(/\s+/g, " ").trim().slice(0, 40), cells: cells.map(part), inversions, headed };
      });
      out[id] = { body: Math.round(body.getBoundingClientRect().width), head: heads.length, rows };
    }
    return out;
  }, DISTANCE_TILES);
}

// The reading order (see above): where a row is two lines (no head
// drawn), no pair of its cells drawn the other way round; where the table
// has its head, every cell under its own column's head.
function distanceOrderBroken(m, at) {
  const errors = [];
  for (const [id, t] of Object.entries(m)) {
    const name = "„Abstand zum Hoch“ " + (id === DISTANCE_TILES[0] ? "L" : "XL");
    if (t.rows.length === 0) errors.push(at + ": " + name + " draws no row to read");
    for (const r of t.rows) {
      if (t.head === 0 && r.inversions > 0)
        errors.push(at + ": " + name + ", the row „" + r.name + "“ is read in another order than drawn (" + r.inversions + " pairs; read " + r.cells.join(", ") + ") in a body of " + t.body + " px");
      if (t.head > 0 && !r.headed) errors.push(at + ": " + name + ", a cell of the row „" + r.name + "“ stands under another column's head than its own (" + r.cells.join(", ") + ")");
    }
  }
  return errors;
}

// „Abstand zum Hoch“ in both fonts.
async function distance(page, at) {
  const results = await eachFont(page, async (font) => ({ at: at + " (" + font.name + ")", m: await measureDistance(page), o: await measureDistanceOrder(page) }));
  const errors = [];
  const measured = [];
  for (const r of results) {
    errors.push(...distanceBroken(r.m, r.at));
    errors.push(...distanceOrderBroken(r.o, r.at));
    measured.push({
      at: r.at,
      distance: { body: r.m.body, grid: r.m.grid, height: r.m.height, rows: r.m.rows.length, head: r.m.head },
      order: Object.fromEntries(Object.entries(r.o).map(([id, t]) => [id, { head: t.head, rows: t.rows.length, inversions: t.rows.reduce((n, x) => n + x.inversions, 0) }]))
    });
  }
  return { errors, measured };
}

// Both rankings, each in both fonts.
async function both(page, at, want) {
  const errors = [];
  const measured = [];
  for (const side of ["return", "contribution"]) {
    await rank(page, side);
    const results = await eachFont(page, async (font) => ({ at: at + " " + side + " (" + font.name + ")", m: await measure(page) }));
    for (const r of results) {
      const sideWant = { ...want, side, ...(side === "contribution" && want.contributionSide !== undefined ? { movers: want.contributionSide } : {}) };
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

// Off the grid (Sprint 39 W3): what the tile's own width arranges. The
// switch's options; the shown ranking's halves; per row its name cell's
// width, the lines its name stands on, and whether it is inside its tile;
// „Beitrag je Position“ XL's rows, each with its value course.
function measureOffGrid(page) {
  return page.evaluate(() => {
    const drawn = (el) => el.getClientRects().length > 0 && el.checkVisibility();
    const box = (el) => {
      const r = el.getBoundingClientRect();
      return { left: r.left, top: r.top, right: r.right, bottom: r.bottom, width: r.width, height: r.height };
    };
    const within = (r, t) => r.left >= t.left - 0.5 && r.right <= t.right + 0.5 && r.top >= t.top - 0.5 && r.bottom <= t.bottom + 0.5;
    // The lines a name's text stands on: the distinct tops of its text
    // nodes' boxes (an element's own box would count as a line of its own).
    const lines = (el) => {
      const tops = new Set();
      const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
      for (let node = walker.nextNode(); node; node = walker.nextNode()) {
        if (node.textContent.trim() === "") continue;
        const range = document.createRange();
        range.selectNodeContents(node);
        for (const q of range.getClientRects()) if (q.width > 0.5) tops.add(Math.round(q.top));
      }
      return tops.size;
    };
    const words = (el) => el.textContent.replace(/\s+/g, " ").trim().slice(0, 40);
    const movers = document.getElementById("dashboard-movers");
    const tile = box(movers);
    const side = [...movers.querySelectorAll("[data-form='wide'] :is([data-role='movers-return'], [data-role='movers-contribution'])")].find(drawn);
    const halves = side ? [...side.querySelectorAll("[data-half]")].filter(drawn).map((h) => ({ half: h.dataset.half, ...box(h) })) : [];
    const rows = side
      ? [...side.querySelectorAll("[data-role='movers-row']")].filter(drawn).map((row) => {
          const label = row.querySelector(".widget-row__label");
          return { name: words(label), cell: Math.round(label.getBoundingClientRect().width), lines: lines(label), inside: within(box(row), tile) };
        })
      : [];
    // Each option's height, and how far its text's middle stands from the
    // option's middle (the S39 closing act, finding 3 of Lane W: the
    // label's text stood at the top of its 44 px option).
    const options = [...movers.querySelectorAll("[data-role='movers-switch'] .segmented-control__option")].filter(drawn).map((o) => {
      const r = o.getBoundingClientRect();
      const text = [...o.childNodes].find((n) => n.nodeType === Node.TEXT_NODE && n.textContent.trim() !== "");
      const range = document.createRange();
      if (text) range.selectNodeContents(text);
      const t = text ? range.getBoundingClientRect() : null;
      return { height: Math.round(r.height), offset: t ? Math.round(((t.top + t.bottom) / 2 - (r.top + r.bottom) / 2) * 10) / 10 : null, text: text ? text.textContent.trim() : "" };
    });
    // The chosen option's fill against the accent (a probe drawn with it).
    const chosen = movers.querySelector("[data-role='movers-switch'] .segmented-control__option:has(input:checked)");
    const probe = document.createElement("span");
    probe.style.background = "var(--color-accent)";
    movers.appendChild(probe);
    const accent = getComputedStyle(probe).backgroundColor;
    probe.remove();
    const fill = chosen ? getComputedStyle(chosen).backgroundColor : null;
    const xl = document.getElementById("dashboard-contribution-2");
    const xlTile = box(xl);
    const xlRows = [...xl.querySelectorAll("[data-form='wide'] [data-role='contribution-item']")].filter(drawn).map((row) => {
      const label = row.querySelector(".widget-row__label");
      const sub = row.querySelector(".widget-row__sub");
      const l = label.getBoundingClientRect();
      const r = row.getBoundingClientRect();
      const q = sub && drawn(sub) ? sub.getBoundingClientRect() : null;
      return {
        name: words(label),
        left: Math.round(r.left),
        cell: Math.round(l.width),
        lines: lines(label),
        course: q ? words(sub) : null,
        second: q ? q.top >= l.bottom - 0.5 && q.left >= r.left - 0.5 && q.right <= r.right + 0.5 : false,
        inside: within(box(row), xlTile)
      };
    });
    // „Tops und Flops“ M: its halves are `display: contents`, so each is
    // measured by its list.
    const m = document.getElementById("dashboard-movers-2");
    const mTile = box(m);
    const mLists = [...m.querySelectorAll(".movers-m__half > .widget-mlist")].filter(drawn).map((list) => ({
      ...box(list),
      rows: [...list.querySelectorAll("[data-role='movers-row']")].filter(drawn).map((row) => {
        const label = row.querySelector("[data-name-slot]");
        return { name: words(label), cell: Math.round(label.getBoundingClientRect().width), lines: lines(label), inside: within(box(row), mTile) };
      })
    }));
    return {
      tile: Math.round(tile.width),
      options,
      fill,
      accent,
      halves,
      rows,
      xl: { tile: Math.round(xlTile.width), rows: xlRows },
      m: { tile: Math.round(mTile.width), lists: mLists }
    };
  });
}

// The rules off the grid (see the header). Answers the breaks.
function offGridBroken(m, at) {
  const errors = [];
  const stacked = m.tile < STACK;
  if (m.options.length !== 2) errors.push(at + ": „Tops und Flops“ draws " + m.options.length + " options of its switch, not 2");
  for (const o of m.options) {
    if (o.height < TAP - 0.5) errors.push(at + ": „Tops und Flops“'s switch has an option " + o.height + " px high, under " + TAP);
    if (o.offset === null) errors.push(at + ": „Tops und Flops“'s switch has an option with no text to measure");
    else if (Math.abs(o.offset) > 2) errors.push(at + ": „Tops und Flops“'s option „" + o.text + "“ stands its text " + o.offset + " px from its middle");
  }
  if (m.fill !== m.accent) errors.push(at + ": „Tops und Flops“'s chosen option is filled " + m.fill + ", not the accent " + m.accent);
  const [high, low] = m.halves;
  if (high && low) {
    if (stacked && low.top < high.bottom - 0.5) errors.push(at + ": „Tops und Flops“ in a tile of " + m.tile + " px stands its halves side by side, not one under the other");
    if (!stacked && (Math.abs(low.top - high.top) > 0.5 || low.left < high.right - 0.5)) errors.push(at + ": „Tops und Flops“ in a tile of " + m.tile + " px stands its halves one under the other, not side by side");
  }
  for (const r of m.rows) {
    if (r.cell < NAME) errors.push(at + ": „Tops und Flops“, the name „" + r.name + "“ has a cell " + r.cell + " px wide, under " + NAME);
    if (r.lines !== 1) errors.push(at + ": „Tops und Flops“, the name „" + r.name + "“ stands on " + r.lines + " lines");
    if (!r.inside) errors.push(at + ": „Tops und Flops“, the row „" + r.name + "“ leaves its tile");
  }
  const mm = m.m;
  if (mm.lists.length !== 2) errors.push(at + ": „Tops und Flops“ M draws " + mm.lists.length + " halves, not 2");
  const [first, second] = mm.lists;
  if (first && second) {
    if (mm.tile < STACK && second.top < first.bottom - 0.5) errors.push(at + ": „Tops und Flops“ M in a tile of " + mm.tile + " px stands its halves side by side, not one under the other");
    if (mm.tile >= STACK && (Math.abs(second.top - first.top) > 0.5 || second.left < first.right - 0.5)) errors.push(at + ": „Tops und Flops“ M in a tile of " + mm.tile + " px stands its halves one under the other, not side by side");
  }
  for (const list of mm.lists) {
    if (list.rows.length !== MOVERS_M) errors.push(at + ": „Tops und Flops“ M draws " + list.rows.length + " rows a half, not " + MOVERS_M);
    for (const r of list.rows) {
      if (r.cell < NAME) errors.push(at + ": „Tops und Flops“ M, the name „" + r.name + "“ has a cell " + r.cell + " px wide, under " + NAME);
      if (r.lines !== 1) errors.push(at + ": „Tops und Flops“ M, the name „" + r.name + "“ stands on " + r.lines + " lines");
      if (!r.inside) errors.push(at + ": „Tops und Flops“ M, the row „" + r.name + "“ leaves its tile");
    }
  }
  const xl = m.xl;
  if (xl.rows.length !== CONTRIBUTION_XL) errors.push(at + ": „Beitrag je Position“ XL draws " + xl.rows.length + " rows, not " + CONTRIBUTION_XL);
  const lefts = new Set(xl.rows.map((r) => r.left));
  if (xl.tile < STACK && lefts.size > 1) errors.push(at + ": „Beitrag je Position“ XL in a tile of " + xl.tile + " px draws its rows in " + lefts.size + " columns, not one");
  for (const r of xl.rows) {
    if (r.cell < NAME) errors.push(at + ": „Beitrag je Position“ XL, the name „" + r.name + "“ has a cell " + r.cell + " px wide, under " + NAME);
    if (r.lines !== 1) errors.push(at + ": „Beitrag je Position“ XL, the name „" + r.name + "“ stands on " + r.lines + " lines");
    if (!r.course || !r.second) errors.push(at + ": „Beitrag je Position“ XL, the row „" + r.name + "“ has no value course on its second line");
    if (!r.inside) errors.push(at + ": „Beitrag je Position“ XL, the row „" + r.name + "“ leaves its tile");
  }
  return errors;
}

// Both rankings off the grid at one window, each in both fonts: the
// grid's rules (`broken`) and the off-grid rules. Names how many rows and
// names it measured.
async function offGrid(page, size, note = "") {
  const errors = [];
  const measured = [];
  await resize(page, size);
  for (const side of ["return", "contribution"]) {
    await rank(page, side);
    const results = await eachFont(page, async (font) => ({
      at: size.width + " x " + size.height + note + " " + side + " (" + font.name + ")",
      m: await measure(page),
      o: await measureOffGrid(page)
    }));
    for (const r of results) {
      errors.push(...broken(r.m, r.at, { movers: MOVERS, contribution: true, side }));
      errors.push(...offGridBroken(r.o, r.at));
      measured.push({
        at: r.at,
        tile: r.o.tile,
        halves: r.m.halves.map((h) => h.rows.length),
        names: r.o.rows.length,
        options: r.o.options.filter((o) => o.offset !== null).length,
        contribution: r.m.contribution.length,
        m: r.o.m.lists.map((list) => list.rows.length),
        xl: r.o.xl.rows.length,
        xl_columns: new Set(r.o.xl.rows.map((x) => x.left)).size
      });
    }
  }
  await rank(page, "return");
  return { errors, measured };
}

async function narrow(page, width, ids = ["dashboard-movers", "dashboard-contribution", "dashboard-distance"]) {
  await page.evaluate(
    ([width, ids]) => {
      for (const id of ids) {
        const body = document.querySelector("#" + id + " [data-form='wide']");
        body.style.width = width + "px";
        body.style.justifySelf = "start";
      }
    },
    [width, ids]
  );
}

async function shoot(page, name) {
  if (!shots) return;
  for (const id of ["dashboard-movers", "dashboard-contribution", "dashboard-distance", REBOUNDERS.L, REBOUNDERS.XL, "dashboard-contribution-2", "dashboard-movers-2"]) {
    await page.locator("#" + id).screenshot({ path: path.join(shots, id.replace("dashboard-", "") + "-" + name + ".png") });
  }
}

async function walk(browser) {
  const errors = [];
  const measured = [];
  const caught = [];
  const context = await browser.newContext({ viewport: DESK });
  const page = await context.newPage();
  const add = (r) => {
    errors.push(...r.errors);
    measured.push(...r.measured);
  };
  const name = (size) => size.width + " x " + size.height;
  const whole = { movers: MOVERS, contribution: true };
  const markedAt = async (size) => errors.push(...(await undone(page, () => marks(page, "the marks at " + name(size)))));

  await open(page);
  await shoot(page, "1200");
  const tile = (await measure(page)).tile;
  if (Math.abs(tile.width - TILE.width) > 1 || Math.abs(tile.height - TILE.height) > 1)
    errors.push("1200 x 900: „Tops und Flops“ L is " + tile.width + " x " + tile.height + ", not " + TILE.width + " x " + TILE.height);
  add(await both(page, "1200 x 900", { ...whole, beside: true }));
  add(await distance(page, "1200 x 900"));
  add(await rebounders(page, "1200 x 900", REBOUND_WANT.walk));
  await markedAt(DESK);
  await undone(page, async () => {
    await narrow(page, NARROW);
    await shoot(page, "body-" + NARROW);
    add(await both(page, "a body of " + NARROW + " px", whole));
  });
  caught.push(...(await attack(page, DESK)));

  for (const size of NARROWER) {
    await resize(page, size);
    await shoot(page, String(size.width));
    add(await both(page, name(size), whole));
    add(await distance(page, name(size)));
    add(await rebounders(page, name(size), REBOUND_WANT.walk));
    caught.push(...(await attack(page, size)));
  }
  await markedAt(NARROWER[1]);

  await resize(page, BESIDE);
  await shoot(page, String(BESIDE.width));
  add(await distance(page, name(BESIDE) + " beside the sidebar"));

  for (const size of [...PHONES].reverse()) {
    await resize(page, size);
    await shoot(page, String(size.width));
    add(await distance(page, name(size)));
    add(await rebounders(page, name(size), REBOUND_WANT.walk));
    add(await offGrid(page, size));
    // In a body of 288 px, where the tile grows with its rows: „Erholer nach
    // Crashes“ at 700 px (two units), whose windows stand one under the
    // other; „Abstand zum Hoch“ at 393 px (one column), as on the grid, where
    // the tile's height is fixed, an L is never under 440 px wide (a
    // dashboard of 900 px gives it 449 px), so its rows are one line there.
    const at = "a body of " + NARROW + " px at " + size.width + " px";
    await undone(page, async () => {
      if (size === PHONES[1]) {
        await narrow(page, NARROW, [REBOUNDERS.L, REBOUNDERS.XL]);
        await shoot(page, "rebounders-body-" + NARROW);
        add(await rebounders(page, at, REBOUND_WANT.walk));
      } else {
        await narrow(page, NARROW);
        await shoot(page, "body-" + NARROW + "-393");
        add(await distance(page, at));
      }
    });
    caught.push(...(await attack(page, size)));
  }
  const off = await attackOffGrid(page, PHONES[0]);

  await resize(page, DESK);
  await open(page, "&period=1d");
  await shoot(page, "day");
  const day = { movers: DAY, contributionSide: MOVERS, contribution: false };
  add(await both(page, "1200 x 900 on „Day“", day));
  await resize(page, NARROWER[1]);
  add(await both(page, "760 x 580 on „Day“", day));

  await resize(page, DESK);
  await open(page, "", "en");
  add(await both(page, "1200 x 900 in English", { ...whole, beside: true }));
  await resize(page, PHONES[0]);
  add(await offGrid(page, PHONES[0], " in English"));

  await leave(context);
  return { errors, measured, caught, off };
}

// Mode "three": „Erholer nach Crashes“ alone, its three newest windows
// all answering, at every width the walk measures it.
async function three(browser) {
  const errors = [];
  const measured = [];
  const add = (r) => {
    errors.push(...r.errors);
    measured.push(...r.measured);
  };
  const context = await browser.newContext({ viewport: DESK });
  const page = await context.newPage();
  await open(page);
  await shoot(page, "three-1200");
  add(await rebounders(page, "1200 x 900", REBOUND_WANT.three));
  for (const size of [...NARROWER, ...[...PHONES].reverse()]) {
    await resize(page, size);
    await shoot(page, "three-" + size.width);
    add(await rebounders(page, size.width + " x " + size.height, REBOUND_WANT.three));
  }
  await resize(page, PHONES[1]);
  await narrow(page, NARROW, [REBOUNDERS.L, REBOUNDERS.XL]);
  add(await rebounders(page, "a body of " + NARROW + " px at " + PHONES[1].width + " px", REBOUND_WANT.three));
  await leave(context);
  return { errors, measured };
}

// The defects drawn on the grid and in the two units, by the window each is
// drawn at: `draw` breaks the page, `read` answers the breaks named, of which
// only those that name this defect count.
const ATTACKS = [
  {
    // The rows of „Tops und Flops“ 12 px taller.
    size: DESK,
    css: "#dashboard-movers [data-role='movers-row'] { padding-bottom: 12px !important; }",
    read: async (page, at) => broken(await measure(page), at, { movers: MOVERS, contribution: false }),
    names: ["is not whole inside the body"]
  },
  {
    // Its halves one under the other.
    size: DESK,
    css: "#dashboard-movers .movers-l__halves { grid-template-columns: minmax(0, 1fr) !important; }",
    read: async (page, at) => broken(await measure(page), at, { movers: MOVERS, contribution: false, beside: true }),
    names: ["does not stand its halves side by side"]
  },
  {
    // The names of „Abstand zum Hoch“ let wrap as they did before Sprint 39
    // R1 (three lines at 462 px, board 01 of ux-design-2026-12-08-sprint38).
    size: DESK,
    css: "#dashboard-distance .widget-distance-table__label-one-line { width: auto !important; white-space: normal !important; }",
    read: async (page, at) => distanceBroken(await measureDistance(page), at),
    names: ["taller than one line"]
  },
  {
    // „Erholer nach Crashes“ XL with the three fixed tracks of before
    // Sprint 39 R2, where two windows filled two thirds of the tile.
    size: DESK,
    css: "#" + REBOUNDERS.XL + " .widget-rebounders { grid-auto-flow: row !important; grid-template-columns: repeat(3, minmax(0, 1fr)) !important; }",
    read: async (page, at) => reboundersBroken(await measureRebounders(page), at, REBOUND_WANT.walk),
    names: ["„Erholer nach Crashes“ XL's 2 columns fill"]
  },
  {
    // Its L given the row of before the closing act of Sprint 39 (a flex
    // row, the name `flex: 1 1 0`, „mehrfach“ inline between the name and
    // the figure), every row marked, in a body of 278 px: columns of 131 px,
    // as an L of three windows has at 1200 px.
    size: DESK,
    css: ((L) =>
      L + " { display: flex !important; flex-wrap: wrap; align-items: baseline; gap: 3px 8px; } " +
      L + " > .widget-rebounders__name { flex: 1 1 0; } " +
      L + " > .num { flex: none; margin: 0 !important; } " +
      L + " > .widget-rebounders__bar { flex: 1 0 100%; margin: 0 !important; } " +
      L + " > .widget-rebounders__repeated { flex: none; width: auto !important; height: auto !important; margin: 0 !important; " +
      "padding: 0 4px !important; overflow: visible !important; color: inherit !important; text-indent: 0 !important; }")(
      "#" + REBOUNDERS.L + " .widget-rebounders__rows > li"
    ),
    draw: async (page) => {
      await page.evaluate((id) => {
        for (const row of document.querySelectorAll("#" + id + " [data-role='rebounder']")) {
          const mark = document.createElement("span");
          mark.className = "widget-rebounders__repeated";
          mark.dataset.role = "rebounder-repeated";
          mark.textContent = "mehrfach";
          row.insertBefore(mark, row.querySelector("[data-role='rebounder-return']"));
        }
      }, REBOUNDERS.L);
      await narrow(page, 278, [REBOUNDERS.L]);
    },
    read: async (page, at) => reboundersBroken(await measureRebounders(page), at, REBOUND_WANT.walk).filter((e) => e.includes("„Erholer nach Crashes“ L, ")),
    names: [" em wide in a column of ", "is not on its name's line"]
  },
  {
    // On the grid the head's columns of „Abstand zum Hoch“ in the markup's
    // order of before the closing act of Sprint 39 (the high before the
    // distance), while the cells follow the new one.
    size: DESK,
    draw: (page) =>
      page.evaluate((ids) => {
        for (const id of ids) {
          const head = document.querySelector("#" + id + " thead tr");
          head.insertBefore(head.querySelector(".widget-distance-table__high"), head.querySelector(".widget-distance-table__value"));
        }
      }, DISTANCE_TILES),
    read: async (page, at) => distanceOrderBroken(await measureDistanceOrder(page), at),
    names: ["stands under another column's head"]
  },
  {
    // Its L at 834 x 1112, on the 12-column grid, given the phone's two-line
    // rows, as its rule did before the closing act of Sprint 39 when it asked
    // the tile's width alone.
    size: NARROWER[0],
    css:
      "#dashboard-distance .widget-distance-table, #dashboard-distance .widget-distance-table > tbody { display: block !important; } " +
      "#dashboard-distance .widget-distance-table > thead { display: none !important; } " +
      "#dashboard-distance .widget-distance-table tbody > tr { display: flex !important; flex-wrap: wrap; } " +
      "#dashboard-distance .widget-distance-table tbody > tr > th { flex: 1 0 100%; }",
    read: async (page, at) => distanceBroken(await measureDistance(page), at),
    names: ["px on the grid, more than the grid's L", "head columns in a body of"]
  },
  {
    // The columns of „Erholer nach Crashes“ L kept side by side in a 288 px
    // body (700 px, where the tile grows with its rows), as no rule under
    // 440 px would.
    size: PHONES[1],
    css: "#" + REBOUNDERS.L + " .widget-rebounders { display: grid !important; } #" + REBOUNDERS.L + " .widget-rebounders__list { display: grid !important; }",
    draw: (page) => narrow(page, NARROW, [REBOUNDERS.L]),
    read: async (page, at) => reboundersBroken(await measureRebounders(page), at, REBOUND_WANT.walk),
    names: ["„Erholer nach Crashes“ L's columns stand side by side"]
  },
  {
    // The rows of „Abstand zum Hoch“ read in the markup's order of before at
    // 393 x 852, where a row is two lines.
    size: PHONES[0],
    draw: (page) =>
      page.evaluate((ids) => {
        for (const id of ids)
          for (const row of document.querySelectorAll("#" + id + " [data-role='distance-row']"))
            row.insertBefore(row.querySelector(".widget-distance-table__high"), row.querySelector(".widget-distance-table__value"));
      }, DISTANCE_TILES),
    read: async (page, at) => distanceOrderBroken(await measureDistanceOrder(page), at),
    names: ["is read in another order than drawn"]
  }
];

// The defects of the page's window, each drawn, read and taken back.
async function attack(page, size) {
  const at = "attack at " + size.width + " x " + size.height;
  const caught = [];
  for (const { css, draw, read, names } of ATTACKS.filter((one) => one.size === size)) {
    const errors = await undone(page, async () => {
      if (draw) await draw(page);
      if (css) await page.addStyleTag({ content: css });
      return read(page, at);
    });
    caught.push(...errors.filter((e) => names.some((words) => e.includes(words))));
  }
  return caught;
}

// Off the grid (Sprint 39 W3): each rule of `offGrid` broken on purpose, all
// that is then named by the break.
async function attackOffGrid(page, size) {
  const at = "attack at " + size.width + " x " + size.height;
  const breaks = {
    both: "#dashboard-movers [data-role='movers-contribution'] { display: grid !important; }",
    beside: "#dashboard-movers .movers-l__halves { grid-template-columns: repeat(2, minmax(0, 1fr)) !important; }",
    switch: "#dashboard-movers [data-role='movers-switch'] .segmented-control__option { min-height: 24px !important; height: 24px !important; }",
    fill: "#dashboard-movers [data-role='movers-switch'] .segmented-control__option { background: transparent !important; }",
    centre: "#dashboard-movers [data-role='movers-switch'] .segmented-control__option { align-content: start !important; }",
    wrap: "#dashboard-movers .widget-row__label, #dashboard-movers .widget-row__label > bdi { white-space: normal !important; overflow: visible !important; }",
    xl: "#dashboard-contribution-2 .contribution-widget-rows--xl { grid-template-columns: repeat(2, minmax(0, 1fr)) !important; }",
    m:
      "#dashboard-movers-2 .movers-m__half > * { grid-column: 1 !important; } " +
      "#dashboard-movers-2 .movers-m__half + .movers-m__half > * { grid-column: 2 !important; } " +
      "#dashboard-movers-2 .movers-m__head { grid-row: 1 !important; } #dashboard-movers-2 .movers-m__half > .widget-mlist { grid-row: 2 !important; }",
    // A row left out: the last of the highest half.
    fewer: "#dashboard-movers [data-role='movers-return'] [data-half='highest'] li:last-child { display: none !important; }"
  };
  const off = {};
  for (const [name, css] of Object.entries(breaks)) {
    off[name] = await undone(page, async () => {
      await page.addStyleTag({ content: css });
      const named = broken(await measure(page), at, { movers: MOVERS, contribution: true, side: "return" });
      return named.concat(offGridBroken(await measureOffGrid(page), at));
    });
  }
  return off;
}

(async () => {
  const browser = await launchChromium();
  try {
    const { errors, ...rest } = mode === "three" ? await three(browser) : await walk(browser);
    const result = errors.length > 0 ? { ok: false, error: errors.join("\n"), ...rest } : { ok: true, ...rest };
    process.stdout.write(JSON.stringify(result) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
