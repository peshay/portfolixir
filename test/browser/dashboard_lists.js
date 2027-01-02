// „Tops und Flops“ L and „Beitrag je Position“ L (Sprint 38 C3; board 03
// of `ux-design-2026-12-08-sprint38/`; board 01, findings 3 and 9),
// „Abstand zum Hoch“ L (Sprint 39 R1; the same board 03 and board 02 of
// `ux-design-2026-12-10-sprint39/`), driven in a real Chromium by
// test/browser/dashboard_lists_test.exs, which boots the endpoint, seeds a
// synthetic world of twenty ranked funds, a bond without a close and a
// dollar fund without a rate, stores a dashboard with the first two tiles
// at L side by side, „Abstand zum Hoch“ L, „Beitrag je Position“ XL,
// „Tops und Flops“ M and „Abstand zum Hoch“ XL under them, and passes the
// base URL and the dashboard's path as JSON in the only argument.
//
// It measures, on one load of the dashboard, one of its „Day“ and one in
// English, in Inter and in DejaVu Sans (fonts.js):
// - at 1200 x 900, where an L is 462 x 448 and the grid gives its body
//   its height: „Tops und Flops“ draws seven rows a half in each ranking
//   (the switch set to each in turn), „Beitrag je Position“ six, every
//   row whole inside its tile's body and its figure inside its row, and
//   the line under them whole; each ranking's halves side by side; the same
//   in English, there and at 393 px; each row's bar under its name, from the
//   row's one end to the other (board 01 ⑤ of ux-design-2027-01-01-sprint46);
// - on „Day“ (`?period=1d`), where each price row keeps its two dates on
//   a second line: four price rows a half, each whole, at 1200 x 900 and
//   at 760 x 580;
// - in every row, the name clear of its figure (the closing act; the C
//   lens saw it run over the figure at 760 px in DejaVu Sans);
// - the marks: two rows of the contribution's ranking given „verkauft“,
//   and „verkauft“ with its days at zero („12 Tage mit 0“, the row's
//   short form), as the server draws them, each
//   as tall as `MoversCard.drawn/3` counts it (half a row, 18 px, a line)
//   and its marks inside the row, at 1200 x 900 and 760 x 580;
// - at 834 x 1112 and 760 x 580 (the narrower grid, a body that grows
//   with its rows): the same rows, each whole, and under a tile width of
//   440 px the halves of „Tops und Flops“ L and M one under the other, as off
//   the grid (Sprint 46 W6); „Beitrag je Position“ L also in a body narrowed
//   to 288 px at 1200 x 900;
// - „Abstand zum Hoch“ L, at 1200 x 900, 834 x 1112, 760 x 580, 951 x
//   537 beside the sidebar, 690 and 393 px (two units, one column) and in
//   a body narrowed to 288 px at 393 px, where its tile grows with its
//   rows: nine rows, each whole inside the body, each name on one line
//   (the line boxes its text draws), every part of a row inside the row,
//   and the footer's line („… weitere in der Liste“) whole; off the grid,
//   where the body is under 404 px (a tile under 440 px), each row is two
//   lines, the 52-week high and the
//   largest drawdown under the name, and on the 12-column grid, at every
//   width (also at 834 x 1112, 760 x 580 and 951 x 537 beside the
//   sidebar, where an L is under 440 px), the table's four columns, without
//   the 52-week high under a dashboard of 760 px, where the footer's line says
//   that the full size has it (Sprint 46), and
//   the tile needing no more height than the grid's L (the closing act of
//   Sprint 39); at L and XL
//   (under the lists) each row read in the order it is drawn where it is
//   two lines, and each cell under its own column's head where the head
//   is drawn (the closing act's accessibility pass).
// - at every window, one ranking drawn, the one the switch chose;
// - off the grid (Sprint 39 W3; ADR-0062's amendment of 2026-12-10,
//   points 1 and 4; board 02 of ux-design-2026-12-10-sprint39, rules 1
//   and 4), at 393 x 852 (one column) and 690 x 900 (two units): the
//   switch drawn with targets of 44 px, its chosen option filled with the
//   accent, and for each of its positions one
//   ranking with seven rows a half, as on the grid; under a tile width
//   of 440 px the halves one under the other, from it side by side;
//   every name on one line in a cell 120 px wide or more; every row
//   inside its tile; „Tops und Flops“ M its three and three, arranged by
//   the same rule. „Beitrag je Position“ L its six rows, XL its eight,
//   each row's start and end on its second line, the end at the
//   contribution's edge; its foot counts the rest.
//
// The walk is its own check too (`attack`, `attackOffGrid`), each defect
// drawn on the page it walks and taken back: the rows of „Tops und Flops“
// made 12 px taller, so the last rows of a half no longer fit, the names
// of „Abstand zum Hoch“ let wrap, „Tops und Flops“' halves one under the
// other at 1200 px and side by side at 760 px, its bars half as long,
// „Abstand zum Hoch“ L given the phone's two-line rows on the grid
// at 834 x 1112, its L and XL rows read in the markup's order of before at
// 393 px and their head's columns in that order at 1200 px, each seen
// named; and at 393 x 852 each off-grid
// rule of Sprint 39 W3 broken on purpose (both rankings drawn, the halves
// side by side, a name wrapped onto a second line, a row left out, a
// small switch, a chosen option without its fill, „Beitrag je Position“
// XL's rows in two columns, M's halves side by side), each seen named.
//
// With DASHBOARD_LISTS_SHOTS naming a directory, the walk also saves the
// five tiles there at each window, in the page's own font.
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
const shots = process.env.DASHBOARD_LISTS_SHOTS;

const DESK = { width: 1200, height: 900 };
const NARROWER = [
  { width: 834, height: 1112 },
  { width: 760, height: 580 }
];
// A window beside the sidebar whose dashboard is the 12-column grid with
// an L under 440 px (the closing act of Sprint 39: 329 to 440 px on a
// dashboard of 660 to about 880 px).
const BESIDE = { width: 951, height: 537 };
// An L at 1200 px (board 03).
const TILE = { width: 462, height: 448 };
// What an L whose rows fit it takes on the grid: four rows of 7rem, and at the
// two narrow windows, where they grow with the content, up to 24 px more.
const GRID_L = 472;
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
// The dashboard under which an L on the grid leaves the 52-week high out.
const DISTANCE_HIGH_FROM = 760;
// Its tiles, L and XL (the reading order, the closing act of Sprint 39).
const DISTANCE_TILES = ["dashboard-distance", "dashboard-distance-2"];
// One column and two units (dashboard_widths.js).
const PHONES = [
  { width: 393, height: 852 },
  { width: 690, height: 900 }
];
const CONTRIBUTION_XL = 8;
const MOVERS_M = 3;
// Off the grid (Sprint 39 W3): a phone's window, one column, and an
// unfolded phone held upright, two units.
const OFF_GRID = PHONES;
// Under this tile width what stands side by side stands one under the
// other (the amendment of 2026-12-10, point 4).
const STACK = 440;
// From this tile width a list of values against a line is a table of columns.
const TABLE = 600;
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
    "#dashboard-distance [data-role='distance-row']"
  ]) {
    try {
      await page.waitForSelector(selector, { timeout: 15000 });
    } catch (_timeout) {
      throw new Error(selector + " was not drawn");
    }
  }
}

// The ranking the switch shows.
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
          clear: !figure || !label || label.getBoundingClientRect().right <= f.left + 0.5,
          bar: (() => {
            const b = row.querySelector(".widget-bar").getBoundingClientRect();
            return Math.abs(b.left - r.left) <= 0.5 && Math.abs(b.right - r.right) <= 0.5 && b.top >= (label || name).getBoundingClientRect().bottom - 0.5;
          })()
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
    for (const r of h.rows) if (!r.bar) errors.push(at + ": „Tops und Flops“ " + m.side + " " + h.half + ", the bar of „" + r.name + "“ does not stand under it across the row");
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
    const away = tile.querySelector("[data-role='distance-foot-high']");
    // The 12-column grid: a dashboard (`container: dashboard`) 660 px wide
    // or more, where an L is as high as the grid's four rows make it (as
    // „Tops und Flops“ L above) and a tile whose content needs more makes
    // its row grow; it stands alone in its rows.
    const grid = tile.closest(".dashboard-grid").clientWidth >= 658;
    return {
      body: Math.round(body.getBoundingClientRect().width),
      grid,
      height: Math.round(tile.getBoundingClientRect().height),
      rows,
      head,
      board: tile.closest(".dashboard-grid").clientWidth,
      away: drawn(away) ? inside(away.getBoundingClientRect(), clipBox(away)) : null,
      foot: foot && drawn(foot) ? inside(foot.getBoundingClientRect(), clipBox(foot)) : null
    };
  });
}

function distanceBroken(m, at) {
  const errors = [];
  // Two lines a row off the grid only (the closing act of Sprint 39: on
  // a dashboard of 660 to about 880 px an L is 329 to 440 px wide, and its
  // rows took the phone's two lines there, the tile 737 to 773 px high).
  const two = m.body < DISTANCE_ROWS_UNDER && !m.grid;
  if (m.grid && m.height > GRID_L) errors.push(at + ": „Abstand zum Hoch“ L needs " + m.height + " px on the grid, more than the grid's L of " + GRID_L + " px");
  if (m.rows.length !== DISTANCE) errors.push(at + ": „Abstand zum Hoch“ draws " + m.rows.length + " rows, not " + DISTANCE);
  for (const r of m.rows) {
    if (!r.whole) errors.push(at + ": „Abstand zum Hoch“, the row „" + r.name + "“ is not whole inside the body");
    if (!r.parts) errors.push(at + ": „Abstand zum Hoch“, a part of the row „" + r.name + "“ stands outside it");
    if (r.lines !== 1) errors.push(at + ": „Abstand zum Hoch“, the name „" + r.name + "“ is taller than one line (" + r.lines + " lines)");
    if (two && !r.second) errors.push(at + ": „Abstand zum Hoch“, the row „" + r.name + "“ has no second line under its name in a body of " + m.body + " px");
  }
  if (two && m.head !== 0) errors.push(at + ": „Abstand zum Hoch“ draws its table's head in a body of " + m.body + " px");
  const highless = m.grid && m.board < DISTANCE_HIGH_FROM;
  const heads = highless ? 3 : 4;
  if (!two && m.head !== heads) errors.push(at + ": „Abstand zum Hoch“ draws " + m.head + " head columns in a body of " + m.body + " px, not " + heads);
  if (m.away !== (highless ? true : null)) errors.push(at + ": „Abstand zum Hoch“'s footer " + (highless ? "does not say whole where the 52-week high is" : "says that the 52-week high it draws is elsewhere"));
  if (m.foot !== true) errors.push(at + ": „Abstand zum Hoch“'s footer line is not whole");
  return errors;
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
    const results = await eachFont(page, async (font) => ({ at: at + " " + side + " (" + font.name + ")", m: await measure(page), o: want.arranged && (await measureOffGrid(page)) }));
    for (const r of results) {
      if (want.arranged) errors.push(...arranged(r.o, r.at));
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
    const marked = (lines) => plain.height * (1 + lines / 2);
    if (Math.abs(one.height - marked(1)) > 0.5) errors.push(where + ": a row with „verkauft“ is " + one.height + " px, not " + marked(1));
    if (Math.abs(two.height - marked(two.lines)) > 0.5 || two.lines > 2)
      errors.push(where + ": a row with both marks is " + two.height + " px on " + two.lines + " lines, not " + marked(two.lines));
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
      const label = row.querySelector("th [data-name-slot]");
      const l = label.getBoundingClientRect();
      const r = row.getBoundingClientRect();
      const [start, end, gain] = [...row.querySelectorAll("td.num")].filter(drawn).map(box);
      return {
        name: words(label),
        left: Math.round(r.left),
        cell: Math.round(l.width),
        lines: lines(label),
        course: Boolean(gain) && end.left >= start.right + 4 && (start.left >= l.right - 0.5 || start.top >= l.bottom - 0.5),
        second: Boolean(gain) && start.top >= gain.bottom - 0.5 && Math.abs(start.top - end.top) < 1 && Math.abs(end.right - gain.right) < 1,
        inside: within(box(row), xlTile)
      };
    });
    const m = document.getElementById("dashboard-movers-2");
    const mTile = box(m);
    const mLists = [...m.querySelectorAll("[data-half] > .widget-mlist")].filter(drawn).map((list) => ({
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
      xl: { tile: Math.round(xlTile.width), rows: xlRows, rest: [...xl.querySelectorAll("[data-role='contribution-widget-more']")].filter(drawn).length },
      m: { tile: Math.round(mTile.width), lists: mLists }
    };
  });
}

// The switch's words stand in the middle of their options, at every width.
function uncentred(options, at) {
  const errors = [];
  for (const o of options) {
    if (o.offset === null) errors.push(at + ": „Tops und Flops“'s switch has an option with no text to measure");
    else if (Math.abs(o.offset) > 2) errors.push(at + ": „Tops und Flops“'s option „" + o.text + "“ stands its text " + o.offset + " px from its middle");
  }
  return errors;
}

// The switch on the 12-column grid, in both fonts.
async function switchOnGrid(page, at) {
  const errors = [];
  const results = await eachFont(page, async (font) => ({ at: at + " (" + font.name + ")", o: await measureOffGrid(page) }));
  for (const r of results) {
    if (r.o.options.length !== 2) errors.push(r.at + ": „Tops und Flops“ draws " + r.o.options.length + " options of its switch, not 2");
    errors.push(...uncentred(r.o.options, r.at));
  }
  return { errors, measured: [] };
}

// The rules off the grid (see the header). Answers the breaks.
function offGridBroken(m, at) {
  const errors = [];
  if (m.options.length !== 2) errors.push(at + ": „Tops und Flops“ draws " + m.options.length + " options of its switch, not 2");
  for (const o of m.options) {
    if (o.height < TAP - 0.5) errors.push(at + ": „Tops und Flops“'s switch has an option " + o.height + " px high, under " + TAP);
  }
  errors.push(...uncentred(m.options, at));
  if (m.fill !== m.accent) errors.push(at + ": „Tops und Flops“'s chosen option is filled " + m.fill + ", not the accent " + m.accent);
  errors.push(...arranged(m, at));
  return errors.concat(lists(m, at));
}

// Side by side or one under the other, by the tile's width alone: the rule of
// every width class (Sprint 46 W6), at L and at M.
function arranged(m, at) {
  const errors = [];
  const stacked = m.tile < STACK;
  const [high, low] = m.halves;
  if (high && low) {
    if (stacked && low.top < high.bottom - 0.5) errors.push(at + ": „Tops und Flops“ in a tile of " + m.tile + " px stands its halves side by side, not one under the other");
    if (!stacked && (Math.abs(low.top - high.top) > 0.5 || low.left < high.right - 0.5)) errors.push(at + ": „Tops und Flops“ in a tile of " + m.tile + " px stands its halves one under the other, not side by side");
  }
  const mm = m.m;
  if (mm.lists.length !== 2) errors.push(at + ": „Tops und Flops“ M draws " + mm.lists.length + " halves, not 2");
  const [first, second] = mm.lists;
  if (first && second) {
    if (mm.tile < STACK && second.top < first.bottom - 0.5) errors.push(at + ": „Tops und Flops“ M in a tile of " + mm.tile + " px stands its halves side by side, not one under the other");
    if (mm.tile >= STACK && (Math.abs(second.top - first.top) > 0.5 || second.left < first.right - 0.5)) errors.push(at + ": „Tops und Flops“ M in a tile of " + mm.tile + " px stands its halves one under the other, not side by side");
  }
  return errors;
}

// The rows of the three lists off the grid.
function lists(m, at) {
  const errors = [];
  const mm = m.m;
  for (const r of m.rows) {
    if (r.cell < NAME) errors.push(at + ": „Tops und Flops“, the name „" + r.name + "“ has a cell " + r.cell + " px wide, under " + NAME);
    if (r.lines !== 1) errors.push(at + ": „Tops und Flops“, the name „" + r.name + "“ stands on " + r.lines + " lines");
    if (!r.inside) errors.push(at + ": „Tops und Flops“, the row „" + r.name + "“ leaves its tile");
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
  if (xl.rest !== 1) errors.push(at + ": „Beitrag je Position“ XL does not say how many it leaves out");
  const lefts = new Set(xl.rows.map((r) => r.left));
  if (lefts.size > 1) errors.push(at + ": „Beitrag je Position“ XL in a tile of " + xl.tile + " px draws its rows in " + lefts.size + " columns, not one");
  for (const r of xl.rows) {
    if (r.cell < NAME) errors.push(at + ": „Beitrag je Position“ XL, the name „" + r.name + "“ has a cell " + r.cell + " px wide, under " + NAME);
    if (r.lines !== 1) errors.push(at + ": „Beitrag je Position“ XL, the name „" + r.name + "“ stands on " + r.lines + " lines");
    if (!r.course) errors.push(at + ": „Beitrag je Position“ XL, the row „" + r.name + "“ does not set its start and its end clear of the name and of each other");
    if (xl.tile < TABLE && !r.second) errors.push(at + ": „Beitrag je Position“ XL, the row „" + r.name + "“ has no value course on its second line, its end at the contribution's edge");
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

async function narrow(page, width, tiles) {
  await page.evaluate(({ width, tiles }) => {
    for (const id of tiles) {
      const body = document.querySelector("#" + id + " [data-form='wide']");
      body.style.width = width + "px";
      body.style.justifySelf = "start";
    }
  }, { width, tiles });
}

async function shoot(page, name) {
  if (!shots) return;
  for (const id of ["dashboard-movers", "dashboard-contribution", "dashboard-distance", "dashboard-contribution-2", "dashboard-movers-2"]) {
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
  add(await both(page, "1200 x 900", { ...whole, beside: true, arranged: true }));
  add(await switchOnGrid(page, "1200 x 900"));
  add(await distance(page, "1200 x 900"));
  await markedAt(DESK);
  await undone(page, async () => {
    // Not „Tops und Flops“, whose halves stack in so narrow a body: an L as
    // narrow stands in a dashboard whose rows grow with it.
    await narrow(page, NARROW, ["dashboard-contribution", "dashboard-distance"]);
    await shoot(page, "body-" + NARROW);
    add(await both(page, "a body of " + NARROW + " px", whole));
  });
  caught.push(...(await attack(page, DESK)));

  for (const size of NARROWER) {
    await resize(page, size);
    await shoot(page, String(size.width));
    add(await both(page, name(size), { ...whole, arranged: true }));
    add(await switchOnGrid(page, name(size)));
    add(await distance(page, name(size)));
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
    add(await offGrid(page, size));
    // In a body of 288 px at 393 px (one column), where the tile grows with
    // its rows: on the grid, where the tile's height is fixed, an L is never
    // under 440 px wide (a dashboard of 900 px gives it 449 px), so its rows
    // are one line there.
    if (size === PHONES[0])
      await undone(page, async () => {
        await narrow(page, NARROW, ["dashboard-movers", "dashboard-contribution", "dashboard-distance"]);
        await shoot(page, "body-" + NARROW + "-393");
        add(await distance(page, "a body of " + NARROW + " px at " + size.width + " px"));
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
    css: "#dashboard-movers .movers-halves { flex-direction: column !important; flex-wrap: nowrap !important; }",
    read: async (page, at) => broken(await measure(page), at, { movers: MOVERS, contribution: false, beside: true }),
    names: ["does not stand its halves side by side"]
  },
  {
    // Its halves side by side in a tile under 440 px on the grid, at L and M.
    size: NARROWER[1],
    css: ".movers-halves { flex-wrap: nowrap !important; }",
    read: async (page, at) => arranged(await measureOffGrid(page), at),
    names: ["stands its halves side by side, not one under the other"]
  },
  {
    // Its bars half as long, as a signed bar from the row's middle was.
    size: DESK,
    css: "#dashboard-movers .widget-bar { margin-inline-start: 50% !important; width: 50% !important; }",
    read: async (page, at) => broken(await measure(page), at, { movers: MOVERS, contribution: false }),
    names: ["does not stand under it across the row"]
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
    beside: "#dashboard-movers .movers-halves { flex-wrap: nowrap !important; }",
    switch: "#dashboard-movers [data-role='movers-switch'] .segmented-control__option { min-height: 24px !important; height: 24px !important; }",
    fill: "#dashboard-movers [data-role='movers-switch'] .segmented-control__option { background: transparent !important; }",
    centre: "#dashboard-movers [data-role='movers-switch'] .segmented-control__option { align-content: start !important; }",
    wrap: "#dashboard-movers .widget-row__label, #dashboard-movers .widget-row__label > bdi { white-space: normal !important; overflow: visible !important; }",
    xl: "#dashboard-contribution-2 .measured tbody tr:nth-child(even) { transform: translateX(20px); }",
    pair: "#dashboard-contribution-2 .measured tr > :nth-child(3) { justify-self: start !important; }",
    m: "#dashboard-movers-2 .movers-halves { flex-wrap: nowrap !important; }",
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
    const { errors, ...rest } = await walk(browser);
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
