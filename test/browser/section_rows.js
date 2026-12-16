// The design critic's findings of Sprint 41's closing act on a section's
// row form (board ux-design-2026-12-13-sprint41/02 A, rule 1: a table in
// a section tile under 440 px is rows) and on the full size (board 04),
// driven in a real Chromium by test/browser/section_rows_test.exs, which
// boots the endpoint, seeds the review seed
// (priv/demo/finding_surfaces_seed.exs), stores the five starters as the
// boot stores them and passes the base URL, the mode and the addresses
// to read as JSON in the only argument. LiveViewTest applies no CSS, so
// what a row draws is measured here.
//
// Each entry is an address, or {path, label, clicks}: an address with
// the clicks after it opened (a level of „Wertentwicklung“, the flat
// worklist of „Allokation & Ziele“).
//
// Mode "colours" (finding 1): every cell of a row-form table that
// carries a sign class (`.is-positive`, `.is-negative`,
// `.decimal-positive`, `.decimal-negative`) is drawn in the colour it has
// at 1200 px at 393 px too (DESIGN.md → Colors: semantic colour wherever
// a sign exists). Mode "colours_attack" draws every cell of a row in the
// text colour at 393 px; it must be named.
//
// Mode "words" (finding 2): at 393 px, in the page's Inter and in DejaVu
// Sans, no word of a row's name (its first cell, or the cell marked
// `data-name`) breaks across two lines (DESIGN.md's amendment of
// 2026-12-16: the name wraps between its words); a break after a hyphen
// or a slash is a break between parts. Mode "words_attack" squeezes every
// name to 48 px and lets it break anywhere; it must be named.
//
// Mode "seams" (finding 3): at 393 px no cell of a row-form table, and no
// cell of its strip of controls, draws a shadow or sticks (the desk's
// pinned column, `.col-subject`, draws its seam as an inset shadow and
// pins to the scroller's right edge; a row has no scroller and no seam).
// Mode "seams_attack" draws an inset line left of every lead; it must be
// named.
//
// Prints one JSON object on stdout: {"ok": true, ...} or {"ok": false,
// "error": "..."}; the exit status is 0 either way unless the browser
// itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");

const { base_url: base, mode, entries } = JSON.parse(process.argv[2]);

const DESK = { width: 1200, height: 900 };
const PHONE = { width: 393, height: 852 };
const SIGNS = [".is-positive", ".is-negative", ".decimal-positive", ".decimal-negative"];

function check(condition, message) {
  if (!condition) throw new Error(message);
}

function entryOf(entry) {
  return typeof entry === "string" ? { path: entry, label: entry, clicks: [] } : { label: entry.path, clicks: [], ...entry };
}

async function open(page, entry) {
  const { path, label, clicks } = entryOf(entry);
  await visit(page, base + path + (path.includes("?") ? "&" : "?") + "locale=de");
  let state = await settle(page);
  check(state.connected && state.settled, label + " did not settle: " + JSON.stringify(state));
  for (const selector of clicks) {
    await page.click(selector);
    state = await settle(page);
    check(state.connected && state.settled, label + " did not settle after " + selector);
  }
}

// A resize starts the shell's transitions: measure once they ran.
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

// Opens every disclosure in a tile's body (not the head's ⓘ and ⋯, and
// not a column's ⓘ).
function openDetails(page) {
  return page.evaluate(() => {
    for (const d of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget details")) {
      if (d.closest(".widget__head, [data-role='section-info'], [data-role='widget-menu'], .metric-tooltip")) continue;
      d.open = true;
    }
  });
}

// Every signed cell of a `data-rows` table on the page, by its place
// (tile, table, row, cell), with its colour and whether its table is
// drawn as rows.
function signedCells(page) {
  return page.evaluate((signs) => {
    const out = {};
    for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
      [...tile.querySelectorAll("table[data-rows]")].forEach((table, t) => {
        if (table.getClientRects().length === 0) return;
        const rows = getComputedStyle(table).display === "block";
        [...table.querySelectorAll(":scope > tbody > tr")].forEach((tr, r) => {
          [...tr.children].forEach((cell, c) => {
            if (!cell.matches(signs.join(", ")) || cell.getClientRects().length === 0) return;
            out[tile.id + " table " + t + " row " + r + " cell " + c] = {
              colour: getComputedStyle(cell).color,
              text: cell.innerText.trim().split("\n")[0],
              rows
            };
          });
        });
      });
    }
    return out;
  }, SIGNS);
}

async function colours(browser, { attack = false } = {}) {
  const errors = [];
  const measured = { cells: 0, entries: 0 };
  const ctx = await browser.newContext({ viewport: DESK, locale: "de-DE" });
  const page = await ctx.newPage();
  for (const entry of entries) {
    const { label } = entryOf(entry);
    await resize(page, DESK);
    await open(page, entry);
    await openDetails(page);
    const desk = await signedCells(page);
    await resize(page, PHONE);
    await openDetails(page);
    if (attack) {
      await page.addStyleTag({
        content: "[data-role='dashboard-grid'] table[data-rows] > tbody > tr > * { color: var(--color-text) !important; }"
      });
    }
    const phone = await signedCells(page);
    let compared = 0;
    for (const [where, cell] of Object.entries(phone)) {
      if (!cell.rows || !desk[where]) continue;
      compared += 1;
      if (cell.colour !== desk[where].colour) {
        errors.push(label + " 393 px: #" + where + " („" + cell.text + "“) is drawn in " + cell.colour + ", at 1200 px in " + desk[where].colour);
      }
    }
    measured.cells += compared;
    if (compared > 0) measured.entries += 1;
  }
  await leave(ctx);
  if (measured.cells === 0) errors.push("colours: the walk compared no signed cell in a row");
  return { errors, measured };
}

// Every word of a row's name that its lines break, in the row-form tables
// on the page: [{tile, word}], and how many names were read.
function brokenWords(page) {
  return page.evaluate(() => {
    const broken = [];
    let names = 0;
    for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
      for (const table of tile.querySelectorAll("table[data-rows]")) {
        if (table.getClientRects().length === 0 || getComputedStyle(table).display !== "block") continue;
        for (const tr of table.querySelectorAll(":scope > tbody > tr")) {
          const name = tr.querySelector(":scope > [data-name]") || tr.firstElementChild;
          if (!name || name.getClientRects().length === 0) continue;
          names += 1;
          const walker = document.createTreeWalker(name, NodeFilter.SHOW_TEXT);
          let node;
          while ((node = walker.nextNode())) {
            const el = node.parentElement;
            if (!el || el.getClientRects().length === 0 || el.closest(".sr-only, .visually-hidden")) continue;
            const re = /\S+/g;
            let m;
            while ((m = re.exec(node.data))) {
              // A hyphen or a slash ends a part: a line may break after it.
              let at = m.index;
              for (const part of m[0].split(/(?<=[-‐–—/])/)) {
                const range = document.createRange();
                range.setStart(node, at);
                range.setEnd(node, at + part.length);
                at += part.length;
                const tops = new Set([...range.getClientRects()].filter((r) => r.width > 0.5).map((r) => Math.round(r.top)));
                if (tops.size > 1) broken.push({ tile: tile.id, word: m[0], name: name.innerText.trim().split("\n")[0] });
              }
            }
          }
        }
      }
    }
    return { broken, names };
  });
}

async function words(browser, { attack = false } = {}) {
  const errors = [];
  const measured = { names: 0, entries: 0 };
  const ctx = await browser.newContext({ viewport: PHONE, locale: "de-DE", hasTouch: true, isMobile: true });
  const page = await ctx.newPage();
  for (const entry of entries) {
    const { label } = entryOf(entry);
    await open(page, entry);
    await openDetails(page);
    if (attack) {
      await page.addStyleTag({
        content:
          "[data-role='dashboard-grid'] table[data-rows] > tbody > tr > :is([data-name], :first-child) " +
          "{ flex: 0 0 48px !important; min-width: 0 !important; max-width: 48px !important; overflow-wrap: anywhere !important; }"
      });
    }
    await eachFont(page, async (font) => {
      const { broken, names } = await brokenWords(page);
      measured.names += names;
      if (names > 0 && font.stack === null) measured.entries += 1;
      for (const b of broken) {
        errors.push(label + " 393 px (" + font.name + "): #" + b.tile + " breaks the word „" + b.word + "“ in the row named „" + b.name + "“");
      }
    });
  }
  await leave(ctx);
  if (measured.names === 0) errors.push("words: the walk read no row's name");
  return { errors, measured };
}

// Every cell of a row-form table, and of its strip of controls, that
// draws a shadow or sticks: [{tile, cell, shadow, position}], and how
// many cells were read.
function seamCells(page) {
  return page.evaluate(() => {
    const found = [];
    let cells = 0;
    for (const tile of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget")) {
      for (const table of tile.querySelectorAll("table[data-rows]")) {
        if (table.getClientRects().length === 0 || getComputedStyle(table).display !== "block") continue;
        const own = [...table.querySelectorAll(":scope > tbody > tr > *, :scope > thead[data-controls] > tr > th")];
        for (const cell of own) {
          if (cell.getClientRects().length === 0) continue;
          const style = getComputedStyle(cell);
          if (style.position === "absolute" && style.clip !== "auto") continue;
          cells += 1;
          if (style.boxShadow !== "none" || style.position === "sticky") {
            found.push({ tile: tile.id, cell: cell.innerText.trim().split("\n")[0], shadow: style.boxShadow, position: style.position });
          }
        }
      }
    }
    return { found, cells };
  });
}

async function seams(browser, { attack = false } = {}) {
  const errors = [];
  const measured = { cells: 0 };
  const ctx = await browser.newContext({ viewport: PHONE, locale: "de-DE", hasTouch: true, isMobile: true });
  const page = await ctx.newPage();
  for (const entry of entries) {
    const { label } = entryOf(entry);
    await open(page, entry);
    await openDetails(page);
    if (attack) {
      await page.addStyleTag({
        content: "[data-role='dashboard-grid'] table[data-rows] > tbody > tr > [data-lead] { box-shadow: inset 1px 0 0 red !important; }"
      });
    }
    const { found, cells } = await seamCells(page);
    measured.cells += cells;
    for (const f of found) {
      errors.push(label + " 393 px: #" + f.tile + "'s cell „" + f.cell + "“ draws a seam (box-shadow " + f.shadow + ", position " + f.position + ")");
    }
  }
  await leave(ctx);
  if (measured.cells === 0) errors.push("seams: the walk read no cell of a row");
  return { errors, measured };
}

function report({ errors, measured }) {
  return errors.length > 0 ? { ok: false, error: errors.join("\n"), errors, measured } : { ok: true, measured };
}

(async () => {
  const browser = await launchChromium();
  try {
    let result;
    if (mode === "colours") result = report(await colours(browser));
    else if (mode === "colours_attack") result = report(await colours(browser, { attack: true }));
    else if (mode === "words") result = report(await words(browser));
    else if (mode === "words_attack") result = report(await words(browser, { attack: true }));
    else if (mode === "seams") result = report(await seams(browser));
    else if (mode === "seams_attack") result = report(await seams(browser, { attack: true }));
    else throw new Error("unknown mode " + mode);
    process.stdout.write(JSON.stringify(result) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.stack) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
