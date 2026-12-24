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
// On the same pages every head cell of a row-form table is still in the
// page's accessibility tree (no `display: none`, no `visibility: hidden`),
// and one that holds a control is seen; each of the three values of
// `data-rows` has a rule of its own, and the walk says which it read. Mode
// "seams_attack" draws an inset line left of every lead, drops the plain
// heads and hides the strips from sight; each must be named.
//
// Mode "category" (finding 4): the flat worklist of „Allokation & Ziele“
// where its table is a table, at 700 and 834 px, in the page's Inter and
// in DejaVu Sans: a category's swatch stands on its name's first line;
// on the grid (834 px) a name of one or two words up to 16 characters
// („Global Core“, „Nicht zugeordnet“) lies on one line (at 700 px the
// table's words fill the tile and a name wraps between its words).
// Mode "category_attack" sets the swatch on a line of its own and
// squeezes the column; both must be named.
//
// Mode "focus" (finding 5): every full size the entries offer (the
// addresses their „Vergrößern“ links to), opened from its address at
// 1200 and at 393 px: once the page has settled, its reads landed, the
// focus is on the item's „Verkleinern“ (EXPERIENCE.md's amendment of
// 2026-12-16: the focus moves to „Verkleinern“ when the full size
// opens). Mode "focus_attack" takes the focus away once the page has
// settled; it must be named.
//
// Mode "agent_mark" (the critic's smaller finding a): at 390 and 393 px,
// in the page's Inter and in DejaVu Sans, the agent's mark after a rule's
// name or words („· Agent“) never starts a line of its own: its „·“
// stands on the line of the word before it. Mode "agent_mark_attack"
// sets every mark on a line of its own; it must be named.
//
// Mode "lines" (the critic's smaller findings c and d): at 1200 and
// 393 px, „Bitcoin-Zyklus“' link to its security („Ferncoin“) is drawn as
// the app's inline links are (`.link-button`: the accent, underlined),
// and at 393 px „Allokation“'s switch starts under its title, as
// „Wertentwicklung“'s does (board 02, rule 4). Mode "lines_attack" takes
// the link's underline and sets the switch at the right; both must be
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

// Every head cell of a row-form table: whether assistive technology still
// reads it, whether it holds a control, and whether that is seen.
function headCells(page) {
  return page.evaluate(() => {
    const heads = [];
    for (const table of document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget table[data-rows]")) {
      if (table.getClientRects().length === 0 || getComputedStyle(table).display !== "block") continue;
      for (const th of table.querySelectorAll(":scope > thead > tr > th")) {
        const control = th.querySelector("button, a[href], summary, input, select");
        const box = control ? control.getBoundingClientRect() : null;
        const clipped = [th, th.closest("thead")].some((el) => getComputedStyle(el).clip !== "auto");
        heads.push({
          tile: table.closest(".dashboard-widget").id,
          rows: table.dataset.rows,
          text: th.textContent.trim().split("\n")[0],
          read: th.checkVisibility({ visibilityProperty: true }),
          control: control !== null,
          seen: control !== null && !clipped && box.width > 1 && box.height > 1
        });
      }
    }
    return heads;
  });
}

async function seams(browser, { attack = false } = {}) {
  const errors = [];
  const measured = { cells: 0, heads: 0, controls: 0, rows: [] };
  const ctx = await browser.newContext({ viewport: PHONE, locale: "de-DE", hasTouch: true, isMobile: true });
  const page = await ctx.newPage();
  for (const entry of entries) {
    const { label } = entryOf(entry);
    await open(page, entry);
    await openDetails(page);
    if (attack) {
      await page.addStyleTag({
        content:
          "[data-role='dashboard-grid'] table[data-rows] > tbody > tr > [data-lead] { box-shadow: inset 1px 0 0 red !important; } " +
          "[data-role='dashboard-grid'] table[data-rows] > thead > tr > th:first-child { display: none !important; } " +
          "[data-role='dashboard-grid'] table[data-rows] > thead[data-controls] { position: absolute !important; clip: rect(0, 0, 0, 0) !important; }"
      });
    }
    for (const h of await headCells(page)) {
      measured.heads += 1;
      if (h.control) measured.controls += 1;
      if (!measured.rows.includes(h.rows)) measured.rows.push(h.rows);
      if (!h.read) errors.push(label + " 393 px: #" + h.tile + "'s head „" + h.text + "“ (data-rows=\"" + h.rows + "\") is gone for a screen reader");
      else if (h.control && !h.seen) errors.push(label + " 393 px: #" + h.tile + "'s head „" + h.text + "“ holds a control nobody sees");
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

// The two units, and the grid at its narrowest, where a short name is whole.
const TABLE_WIDTHS = [
  { width: 700, height: 900 },
  { width: 834, height: 1112, whole: true }
];

// The flat worklist's category cells (its second column), each with its
// name's lines and where its swatch stands against the first of them.
function categoryCells(page) {
  return page.evaluate(() => {
    const table = document.querySelector("[data-role='dashboard-grid'] table[data-role='flat-positions']");
    if (!table || table.getClientRects().length === 0) return { table: false, cells: [] };
    const cells = [];
    for (const tr of table.querySelectorAll(":scope > tbody > tr")) {
      const td = tr.children[1];
      if (!td || td.getClientRects().length === 0) continue;
      const texts = [];
      const walker = document.createTreeWalker(td, NodeFilter.SHOW_TEXT);
      let node;
      while ((node = walker.nextNode())) if (node.data.trim() !== "") texts.push(node);
      const rects = texts.flatMap((n) => {
        const range = document.createRange();
        range.selectNodeContents(n);
        return [...range.getClientRects()].filter((r) => r.width > 0.5);
      });
      if (rects.length === 0) continue;
      const lines = new Set(rects.map((r) => Math.round(r.top))).size;
      const swatch = td.querySelector(".cat-swatch");
      const s = swatch && swatch.getBoundingClientRect();
      cells.push({
        name: td.innerText.trim(),
        lines,
        width: Math.round(td.getBoundingClientRect().width),
        table: getComputedStyle(table).display === "table",
        swatch: Boolean(s),
        swatchOff: s ? !((s.top + s.bottom) / 2 >= rects[0].top && (s.top + s.bottom) / 2 <= rects[0].bottom && s.right <= rects[0].left + 0.5) : false
      });
    }
    return { table: true, cells };
  });
}

async function category(browser, { attack = false } = {}) {
  const errors = [];
  const measured = { cells: 0, swatches: 0 };
  const ctx = await browser.newContext({ viewport: TABLE_WIDTHS[0], locale: "de-DE" });
  const page = await ctx.newPage();
  for (const entry of entries) {
    const { label } = entryOf(entry);
    await resize(page, TABLE_WIDTHS[0]);
    await open(page, entry);
    for (const size of TABLE_WIDTHS) {
      await resize(page, size);
      if (attack) {
        await page.addStyleTag({
          content:
            "table[data-role='flat-positions'] :is(.cat-label, .cat-swatch) { display: block !important; } " +
            "table[data-role='flat-positions'] > tbody > tr > td:nth-child(2) { min-width: 0 !important; width: 1px !important; }"
        });
      }
      await eachFont(page, async (font) => {
        const { table, cells } = await categoryCells(page);
        const at = label + " " + size.width + " px (" + font.name + ")";
        if (!table) return errors.push(at + ": the flat worklist is not drawn");
        for (const c of cells) {
          if (!c.table) return errors.push(at + ": the flat worklist is not a table");
          measured.cells += 1;
          if (c.swatch) measured.swatches += 1;
          if (c.swatchOff) errors.push(at + ": the swatch of „" + c.name + "“ stands off its name's first line (" + c.width + " px)");
          const short = c.name.length <= 16 && c.name.split(/\s+/).length <= 2;
          if (size.whole && short && c.lines > 1) errors.push(at + ": „" + c.name + "“ wraps to " + c.lines + " lines in its " + c.width + " px");
        }
      });
    }
  }
  await leave(ctx);
  if (measured.cells === 0) errors.push("category: the walk read no category cell");
  return { errors, measured };
}

// The full sizes the entries offer, as their „Vergrößern“ (the icon, or
// ⋯'s first entry where the icon yields) links to them.
async function fullKeys(page) {
  const found = [];
  for (const entry of entries) {
    const { path } = entryOf(entry);
    await open(page, entry);
    const hrefs = await page.evaluate(() =>
      [...document.querySelectorAll("[data-role='dashboard-grid'] > .dashboard-widget :is([data-role='widget-full'][data-full-action='open'], [data-role='menu-full'])")].map((a) => a.getAttribute("href"))
    );
    for (const href of hrefs) {
      const key = new URL(href, base).searchParams.get("full");
      if (key && !found.some((f) => f.path === path && f.key === key)) found.push({ path, key });
    }
  }
  return found;
}

async function focus(browser, { attack = false } = {}) {
  const errors = [];
  const measured = { opened: 0 };
  for (const size of [DESK, PHONE]) {
    const ctx = await browser.newContext({ viewport: size, locale: "de-DE", ...(size === PHONE ? { hasTouch: true, isMobile: true } : {}) });
    const page = await ctx.newPage();
    const keys = await fullKeys(page);
    measured.offered = keys.length;
    for (const { path, key } of keys) {
      const address = path + (path.includes("?") ? "&" : "?") + "full=" + encodeURIComponent(key);
      await open(page, address);
      if (attack) await page.evaluate(() => document.activeElement && document.activeElement.blur());
      const active = await page.evaluate(() => {
        const a = document.activeElement;
        return a ? a.tagName.toLowerCase() + (a.id ? "#" + a.id : "") : "none";
      });
      measured.opened += 1;
      if (active !== "a#widget-full-close-" + key) {
        errors.push(address + " " + size.width + " px: the focus is on " + active + ", not on „Verkleinern“ (#widget-full-close-" + key + ")");
      }
    }
    await leave(ctx);
  }
  if (measured.opened === 0) errors.push("focus: the walk opened no full size");
  return { errors, measured };
}

// Every agent mark whose „·“ starts a line: the „·“ and the visible
// character before the mark on different lines.
function loneMarks(page) {
  return page.evaluate(() => {
    const lone = [];
    let marks = 0;
    const visible = (n) => n.parentElement && n.parentElement.getClientRects().length > 0 && !n.parentElement.closest(".visually-hidden, .sr-only");
    const rectOf = (node, at) => {
      const range = document.createRange();
      range.setStart(node, at);
      range.setEnd(node, at + 1);
      return [...range.getClientRects()].find((r) => r.width > 0.5);
    };
    for (const mark of document.querySelectorAll("[data-role='dashboard-grid'] [data-role='policy-rule-author'], [data-role='dashboard-grid'] [data-role='policy-rule-name-author']")) {
      if (mark.getClientRects().length === 0) continue;
      const walker = document.createTreeWalker(mark, NodeFilter.SHOW_TEXT);
      let dot = null;
      let node;
      while ((node = walker.nextNode())) {
        const at = node.data.indexOf("·");
        if (at >= 0) {
          dot = rectOf(node, at);
          break;
        }
      }
      // The last visible character before the mark.
      const all = document.createTreeWalker(mark.closest("td, th, li, p") || mark.parentElement, NodeFilter.SHOW_TEXT);
      let before = null;
      while ((node = all.nextNode())) {
        if (mark.contains(node)) break;
        if (!visible(node)) continue;
        const text = node.data.replace(/\s+$/, "");
        if (text.length > 0) before = rectOf(node, text.length - 1);
      }
      if (!dot || !before) continue;
      marks += 1;
      // On the same line: the „·“'s middle within the character's box
      // (the mark is smaller type, on the same baseline).
      const middle = (dot.top + dot.bottom) / 2;
      if (middle < before.top || middle > before.bottom) lone.push({ tile: mark.closest(".dashboard-widget").id, text: mark.textContent.replace(/\s+/g, " ").trim() });
    }
    return { lone, marks };
  });
}

async function agentMark(browser, { attack = false } = {}) {
  const errors = [];
  const measured = { marks: 0 };
  const ctx = await browser.newContext({ viewport: PHONE, locale: "de-DE", hasTouch: true, isMobile: true });
  const page = await ctx.newPage();
  for (const entry of entries) {
    const { label } = entryOf(entry);
    await resize(page, PHONE);
    await open(page, entry);
    for (const size of [{ width: 390, height: 844 }, PHONE]) {
      await resize(page, size);
      if (attack) {
        await page.addStyleTag({ content: "[data-role='policy-rule-author'], [data-role='policy-rule-name-author'] { display: block !important; }" });
      }
      await eachFont(page, async (font) => {
        const { lone, marks } = await loneMarks(page);
        measured.marks += marks;
        for (const m of lone) errors.push(label + " " + size.width + " px (" + font.name + "): #" + m.tile + "'s mark „" + m.text + "“ starts a line of its own");
      });
    }
  }
  await leave(ctx);
  if (measured.marks === 0) errors.push("agent_mark: the walk read no agent mark");
  return { errors, measured };
}

// „Bitcoin-Zyklus“' security links and „Allokation“'s switch, against
// the app's inline link and the title the switch stands under; and the
// lone taxpayer of „Steuern“'s sections, against the pressed year.
function lineParts(page) {
  return page.evaluate(() => {
    const probe = document.createElement("span");
    probe.style.color = "var(--color-accent)";
    document.body.appendChild(probe);
    const accent = getComputedStyle(probe).color;
    probe.remove();
    const links = [...document.querySelectorAll("[data-role='dashboard-grid'] a[data-role='cycle-security']")]
      .filter((a) => a.getClientRects().length > 0)
      .map((a) => {
        const style = getComputedStyle(a);
        return { text: a.innerText.trim(), underline: style.textDecorationLine.includes("underline"), accent: style.color === accent, colour: style.color };
      });
    const switches = [...document.querySelectorAll("[data-role='dashboard-grid'] .widget-allocation-switch")]
      .filter((s) => s.getClientRects().length > 0)
      .map((s) => {
        const first = [...s.children].find((c) => c.getClientRects().length > 0);
        const title = s.closest(".widget__head").querySelector("h2");
        return { tile: s.closest(".dashboard-widget").id, off: Math.round(first.getBoundingClientRect().left - title.getBoundingClientRect().left) };
      });
    const pressed = (group) => getComputedStyle(group.querySelector(".is-active")).backgroundColor;
    const lone = [...document.querySelectorAll("[data-role='dashboard-grid'] .segmented-control--single")]
      .filter((group) => group.getClientRects().length > 0)
      .map((group) => ({
        tile: group.closest(".dashboard-widget").id,
        muted: pressed(group) !== pressed(group.parentElement.querySelector("[data-role='tax-years']"))
      }));
    return { links, switches, lone };
  });
}

async function lines(browser, { attack = false } = {}) {
  const errors = [];
  const measured = { links: 0, switches: 0, lone: 0 };
  const ctx = await browser.newContext({ viewport: DESK, locale: "de-DE" });
  const page = await ctx.newPage();
  for (const entry of entries) {
    const { label } = entryOf(entry);
    await resize(page, DESK);
    await open(page, entry);
    for (const size of [DESK, PHONE]) {
      await resize(page, size);
      if (attack) {
        await page.addStyleTag({
          content:
            "a[data-role='cycle-security'] { text-decoration: none !important; } " +
            ".widget-allocation-switch { justify-content: flex-end !important; } " +
            ".tax-scope-switch .segmented-control .is-active { background: var(--color-accent) !important; }"
        });
      }
      const { links, switches, lone } = await lineParts(page);
      const at = label + " " + size.width + " px";
      for (const l of links) {
        measured.links += 1;
        if (!l.underline || !l.accent) errors.push(at + ": „" + l.text + "“ (the cycle's security) is not drawn as an inline link (" + l.colour + ", underline " + l.underline + ")");
      }
      for (const l of lone) {
        measured.lone += 1;
        if (!l.muted) errors.push(at + ": #" + l.tile + "'s lone taxpayer is drawn as the pressed year is");
      }
      if (size === PHONE) {
        for (const sw of switches) {
          measured.switches += 1;
          if (Math.abs(sw.off) > 1) errors.push(at + ": #" + sw.tile + "'s switch starts " + sw.off + " px right of its title");
        }
      }
    }
  }
  await leave(ctx);
  if (measured.links === 0) errors.push("lines: the walk read no cycle link");
  if (measured.switches === 0) errors.push("lines: the walk read no allocation switch");
  if (measured.lone === 0) errors.push("lines: the walk read no lone taxpayer");
  return { errors, measured };
}

function report({ errors: all, measured }) {
  const errors = [...new Set(all)];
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
    else if (mode === "category") result = report(await category(browser));
    else if (mode === "category_attack") result = report(await category(browser, { attack: true }));
    else if (mode === "focus") result = report(await focus(browser));
    else if (mode === "focus_attack") result = report(await focus(browser, { attack: true }));
    else if (mode === "agent_mark") result = report(await agentMark(browser));
    else if (mode === "agent_mark_attack") result = report(await agentMark(browser, { attack: true }));
    else if (mode === "lines") result = report(await lines(browser));
    else if (mode === "lines_attack") result = report(await lines(browser, { attack: true }));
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
