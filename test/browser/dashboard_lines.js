// A row's tiles share their lines (ADR-0062's amendment of 2026-12-03,
// point 2; board 03 A of the I63 set,
// `design-language/mockups/ux-design-2026-12-03-sprint33-i63/`; Sprint 34
// G1), driven in a real Chromium by test/browser/dashboard_lines_test.exs,
// which boots the endpoint on the review seed, stores a fresh copy of the
// template „Überblick“ and of the theme „Rücksetzer“, and passes the base
// URL, the mode and the two dashboards' ids as JSON in the only argument.
//
// On the grid (a dashboard 720 px wide or more) each 7rem unit row carries
// the tracks title, figure, line, companions, rest and foot, and a tile is
// a subgrid over the tracks of the rows it spans. So, measured on each
// dashboard at windows of 1200 x 900, 834 x 1112 and 760 x 580, in the
// page's own Inter and in DejaVu Sans (fonts.js):
//
// - the tiles that START on a row share the top of their title (the
//   head's `h2`), of their figure (`[data-slot='figure']`) and of the
//   figure's line (`[data-slot='line']`), each within 1 px — a slot is
//   compared only between tiles that both draw it;
// - the tiles that END on a row share the top of their footer (the box of
//   `.widget__foot`, whose top border is the footer's hairline), within
//   1 px, a warning line in a footer included;
// - at 1200 px every S is its two units, 2 x 7rem (224 px), within 1 px;
// - every S draws its short form at every width (Sprint 34 C2; the
//   amendment's point 1): a figure, and no list (`ul`, `ol`,
//   `.widget-row`, `.attention-list`) outside its head and footer.
//
// „Zeile“ items (`data-size='row'`) are no subgrid and are left out.
// Widgets below the fold load their bodies when they scroll into view, so
// the page is walked down before it is measured.
//
// mode "walk" measures and fails naming every row that breaks a rule;
// mode "attack" is the walk's own check: it shifts one tile's footer down
// by 6 px and one tile's title by 6 px, puts a list into an S, and answers
// what the rules named.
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
const dashboards = args.dashboards;

// The wide grid's windows: the desk, and the narrower grid of an upright
// tablet and an unfolded phone (dashboard_widths.js's WIDE and UNFOLDED).
const SIZES = [
  { width: 1200, height: 900 },
  { width: 834, height: 1112 },
  { width: 760, height: 580 }
];
// What a shared line may be off by.
const SLACK = 1;
// One unit row: 7rem.
const UNIT = 112;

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
    await page.waitForTimeout(150);
  }
  await page.evaluate(() => window.scrollTo(0, 0));
  const state = await settle(page);
  check(state.connected && state.settled, "the page did not settle after the walk down: " + JSON.stringify(state));
}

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

// Each grid tile: its kind, size, first and last unit row, its height, and
// the tops of its title, figure, line and footer (null where it draws none).
function measure(page) {
  return page.evaluate(() => {
    const grid = document.querySelector("[data-role='dashboard-grid']");
    const top = (el) => (el && el.getClientRects().length > 0 && el.checkVisibility() ? el.getBoundingClientRect().top : null);
    const first = (tile, selector) => [...tile.querySelectorAll(selector)].find((el) => el.closest(".dashboard-widget") === tile && el.getClientRects().length > 0 && el.checkVisibility()) || null;
    const display = getComputedStyle(grid).display;
    const tiles = [...grid.children]
      .filter((el) => el.classList.contains("dashboard-widget") && el.dataset.size !== "row")
      .map((el) => {
        const style = getComputedStyle(el);
        const row = Number(el.dataset.row);
        const h = Number(style.getPropertyValue("--widget-h"));
        const r = el.getBoundingClientRect();
        return {
          id: el.id,
          kind: el.dataset.widgetKind,
          size: el.dataset.size,
          row,
          end: row + h - 1,
          height: r.height,
          title: top(el.querySelector(":scope > .widget__head h2")),
          figure: top(first(el, "[data-slot='figure']")),
          line: top(first(el, "[data-slot='line']")),
          footer: top(el.querySelector(":scope > .widget__foot")),
          // The lists its body draws (Sprint 34 C2: none in an S).
          lists: [...el.querySelectorAll("ul, ol, .widget-row, .attention-list")].filter(
            (n) => !n.closest(".widget__head, .widget__foot") && n.getClientRects().length > 0 && n.checkVisibility()
          ).length
        };
      });
    return { display, tiles };
  });
}

const name = (t) => t.kind + " (" + t.size + ", " + t.id + ")";

// The rules: per row, the slots of the tiles that start on it and the
// footers of the tiles that end on it.
function rules(m, at, desk) {
  const errors = [];
  if (m.display !== "grid") return [at + ": the dashboard draws no grid (" + m.display + ")"];
  const groups = (key) => {
    const by = new Map();
    for (const t of m.tiles) by.set(t[key], [...(by.get(t[key]) || []), t]);
    return by;
  };
  const compare = (tiles, slot, row, what) => {
    const having = tiles.filter((t) => t[slot] !== null);
    if (having.length < 2) return;
    const tops = having.map((t) => t[slot]);
    const spread = Math.max(...tops) - Math.min(...tops);
    if (spread > SLACK) {
      errors.push(
        at + ": the " + slot + "s of the tiles that " + what + " row " + row + " stand " + Math.round(spread * 10) / 10 + " px apart: " +
          having.map((t) => name(t) + " at " + Math.round(t[slot] * 10) / 10).join(", ")
      );
    }
  };
  for (const [row, tiles] of groups("row")) {
    for (const slot of ["title", "figure", "line"]) compare(tiles, slot, row, "start on");
  }
  for (const [row, tiles] of groups("end")) compare(tiles, "footer", row, "end on");
  // Sprint 34 C2 (the amendment's point 1): an S draws its short form at
  // every width, the desk's included: a figure and no list.
  for (const t of m.tiles.filter((t) => t.size === "S")) {
    if (t.figure === null) errors.push(at + ": the S " + name(t) + " draws no figure");
    if (t.lists > 0) errors.push(at + ": the S " + name(t) + " draws a list");
  }
  if (desk) {
    for (const t of m.tiles.filter((t) => t.size === "S")) {
      const unit = 2 * UNIT;
      if (Math.abs(t.height - unit) > SLACK) errors.push(at + ": " + name(t) + " is " + Math.round(t.height * 10) / 10 + " px tall, not its two units' " + unit);
    }
  }
  return errors;
}

async function walk(browser) {
  const errors = [];
  const measured = {};
  const context = await browser.newContext({ viewport: SIZES[0] });
  const page = await context.newPage();
  for (const [key, id] of Object.entries(dashboards)) {
    await open(page, "/dashboards/" + id);
    await walkDown(page);
    measured[key] = [];
    for (const size of SIZES) {
      await resize(page, size);
      const results = await eachFont(page, async (font) => {
        const m = await measure(page);
        const at = key + " at " + size.width + " x " + size.height + " (" + font.name + ")";
        return { at, m, errors: rules(m, at, size.width === SIZES[0].width) };
      });
      for (const r of results) {
        errors.push(...r.errors);
        measured[key].push({
          at: r.at,
          tiles: r.m.tiles.length,
          figures: r.m.tiles.filter((t) => t.figure !== null).length,
          lines: r.m.tiles.filter((t) => t.line !== null).length,
          footers: r.m.tiles.filter((t) => t.footer !== null).length
        });
      }
    }
    await resize(page, SIZES[0]);
  }
  await leave(context);
  return { errors, measured };
}

// The walk's own check: one tile's footer and one tile's title shifted by
// 6 px, each seen named.
async function attack(browser) {
  const caught = {};
  const context = await browser.newContext({ viewport: SIZES[0] });
  const page = await context.newPage();
  await open(page, "/dashboards/" + dashboards.overview);
  await walkDown(page);
  const at = "attack at 1200 x 900";
  for (const [key, selector] of [
    ["footer", ":scope > .widget__foot"],
    ["title", ":scope > .widget__head h2"],
    ["list", null]
  ]) {
    if (selector === null) {
      // A list put into an S's body.
      const shifted = await page.evaluate(() => {
        const tile = document.querySelector("[data-role='dashboard-grid'] > .dashboard-widget[data-size='S']");
        const list = document.createElement("ul");
        list.id = "walk-attack-list";
        list.innerHTML = "<li>one</li><li>two</li>";
        tile.querySelector("[data-slot='figure']").after(list);
        return tile.id;
      });
      const m = await measure(page);
      caught[key] = { shifted, errors: rules(m, at, true).filter((e) => e.includes(shifted)) };
      await page.evaluate(() => document.getElementById("walk-attack-list").remove());
      continue;
    }
    const shifted = await page.evaluate((selector) => {
      const tiles = [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget:not([data-size='row'])")];
      // A tile that shares its row with another, so there is a line to
      // break.
      const tile = tiles.find((t) => tiles.some((o) => o !== t && o.dataset.row === t.dataset.row && o.dataset.size === t.dataset.size));
      const el = tile.querySelector(selector);
      el.setAttribute("data-walk-attack", "");
      const style = document.createElement("style");
      style.id = "walk-attack";
      style.textContent = "[data-walk-attack] { position: relative !important; top: 6px !important; }";
      document.head.appendChild(style);
      return tile.id;
    }, selector);
    const m = await measure(page);
    caught[key] = { shifted, errors: rules(m, at, true).filter((e) => e.includes(shifted)) };
    await page.evaluate(() => {
      document.querySelectorAll("[data-walk-attack]").forEach((e) => e.removeAttribute("data-walk-attack"));
      document.getElementById("walk-attack").remove();
    });
  }
  await leave(context);
  return caught;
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
