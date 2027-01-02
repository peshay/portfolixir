// The widgets of the starters „Bestände“ and „Allokation & Ziele“, the section
// „Performance“ and the total of „Gesamtwert“, driven in a real Chromium by
// test/browser/section_widgets_test.exs, which boots the endpoint on the review
// seed, stores the dashboards and passes the base URL, the case to run, its
// dashboard's path and the signed locale cookies as JSON in the only argument
// (#1366; board ux-design-2026-11-15-sprint30/02-wealth-polish). LiveViewTest
// applies no CSS and runs no client script, so where a box lands and what a tap
// leaves on the screen is measured here.
//
// - `holdings`: „Positionen“ with every column: how wide each is, and that the
//   widest of them fit the tile from which as many are a table, so it scrolls
//   sideways at no width; its figures on one line, each with one edge, those
//   with their currency too. On the same page „Beitrag je Position“: its table where the
//   dashboard is 858 px wide and holds its columns, its rows below, whatever the
//   window; and the table's bars, band, sum row, marks and names. And the line of
//   „Performance“ in each accent, the badge's money figure of zero muted, the
//   distance between the notes of „Datenqualität“ and the line of its fold.
// - `contribution_rows`: the rows of „Beitrag je Position“ on a phone, the band
//   of what no position owns and the sum among them.
// - `allocation`: on a phone, a tapped sunburst slice leaves no floating
//   tooltip, „Daten als Tabelle“ stays open when its categories unfold (#1339),
//   and the switch „Baum | Positionen“ shows its focus whole (#875); in the
//   widget's flat list the sort controls read as heads.
// - `warm_switch` (I34 step 2, Sprint 31 P2): a switch to a period whose
//   stack the memo holds draws the chart without the "computing"
//   skeleton; a switch to one it does not hold still shows it.
// - `total` (#1169): no figure of „Gesamtwert“ is one the ledger did not
//   produce: on the first read and on a switch to another view the total is
//   drawn once, the figure received, its place waiting before it.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "..."}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { FONTS, eachFont } = require("./fonts");
const { walk, token, resize } = require("./walk");

const args = JSON.parse(process.argv[2]);
const { context: newContext, open } = walk(args);

// The tile on a folding phone opened beside the menu, where „Positionen“ before a
// pick is a table on this seed, whose quantities and missing figures are long.
const TABLET_TILE = 683;

// The columns with a figure of „Beitrag je Position“.
const CONTRIBUTION_FIGURES = 6;

// The width of the dashboard from which „Beitrag je Position“ draws its table.
const CONTRIBUTION_TABLE_FROM = 858;

// The bar under a contribution, and the least size of a target on touch.
const BAR = 110;
const TOUCH = 44;

const ACCENTS = ["violet", "teal", "coral"];

// Every column of „Positionen“, the depot under the name among them.
const COLUMNS = [
  "market_value",
  "weight",
  "quantity",
  "unrealized_pnl_abs",
  "unrealized_pnl_pct",
  "avg_cost",
  "latest_price",
  "currency",
  "depot",
  "isin",
  "wkn"
];

// What the measures below read on the page itself.
function pageHelpers() {
  // The distinct lines boxes stand on: their tops, those within 4 px of each
  // other one line (an element's own box and its text's differ by the font's
  // half-leading).
  const lines = (boxes) => {
    const tops = boxes.filter((box) => box.width > 0).map((box) => box.top);
    tops.sort((a, b) => a - b);
    return tops.filter((top, i) => i === 0 || top - tops[i - 1] > 4).length;
  };
  // Each text of `node` as `match` cuts it, its boxes beside it; `skip`
  // leaves out what it matches.
  const pieces = (node, match, skip) => {
    const found = [];
    const walker = document.createTreeWalker(node, NodeFilter.SHOW_TEXT);
    for (let text = walker.nextNode(); text; text = walker.nextNode()) {
      if (skip && text.parentElement.closest(skip)) continue;
      for (const piece of text.textContent.matchAll(match)) {
        const range = document.createRange();
        range.setStart(text, piece.index);
        range.setEnd(text, piece.index + piece[0].length);
        found.push({ text: piece[0], boxes: Array.from(range.getClientRects()) });
      }
    }
    return found;
  };
  window.walk = {
    // The lines a node's text takes.
    linesOf: (node, skip) => (node ? lines(pieces(node, /\S[^]*\S|\S/g, skip).flatMap((piece) => piece.boxes)) : 0),
    // The words of a node that stand on more than one line; a hyphen of the
    // text itself is a place to break.
    brokenWords: (node) => pieces(node, /[^\s-]+-?/g).filter((word) => lines(word.boxes) > 1).map((word) => word.text),
    // Where the ink of a node's text ends on the right, if it has any; what
    // `skip` matches is left out.
    edges: (node, skip) => {
      const boxes = [];
      const walker = document.createTreeWalker(node, NodeFilter.SHOW_TEXT, (text) => (/\S/.test(text.data) ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP));
      for (let text = walker.nextNode(); text; text = walker.nextNode()) {
        if (skip && text.parentElement.closest(skip)) continue;
        const range = document.createRange();
        range.setStart(text, text.data.search(/\S/));
        range.setEnd(text, text.data.trimEnd().length);
        boxes.push(...range.getClientRects());
      }
      return boxes.length > 0 ? [Math.max(...boxes.map((box) => box.right))] : [];
    },
    // What a declaration comes to on the page, such as a colour's token.
    computed: (property, value) => {
      const probe = document.body.appendChild(document.createElement("i"));
      probe.style.setProperty(property, value);
      const seen = getComputedStyle(probe).getPropertyValue(property);
      probe.remove();
      return seen;
    }
  };
}

// A window of `walk`'s, its pages with the helpers above.
async function context(...args) {
  const ctx = await newContext(...args);
  await ctx.addInitScript(pageHelpers);
  return ctx;
}

// „Positionen“ with every column, on a dashboard wide enough for all: what it
// draws, and the figures whose edge is not their column's.
function measureHoldings(page) {
  return page.evaluate(() => {
    const dashboard = document.querySelector(".dashboard");
    const before = dashboard.getAttribute("style") || "";
    dashboard.style.cssText = before + ";box-sizing:content-box;width:1800px";
    const table = document.querySelector("#dashboard-positions-list table");
    const rows = [...table.tHead.rows, ...table.tBodies[0].rows];
    const seen = {
      drawn: getComputedStyle(table.tHead).display,
      rows: table.tBodies[0].rows.length,
      notes: table.querySelectorAll(".entries__line").length,
      reasons: table.querySelectorAll(".entries__why").length,
      subs: [...table.querySelectorAll(".entries__note")].filter((note) => note.textContent.trim()).length,
      columns: [...table.tHead.rows[0].cells].slice(1).map((head, n) => {
        const cells = rows.map((row) => row.cells[n + 1]);
        const edges = cells.slice(1).flatMap((cell) => window.walk.edges(cell, ".visually-hidden"));
        return { name: head.textContent.trim(), off: Math.max(...edges) - Math.min(...edges) };
      })
    };
    dashboard.style.cssText = before;
    return seen;
  });
}

function holdingsErrors(m) {
  const errors = [];
  if (m.drawn === "none") errors.push("is no table on a dashboard of 1800 px");
  if (m.columns.length !== COLUMNS.length - 1) errors.push(m.columns.length + " columns, not " + (COLUMNS.length - 1));
  if (m.notes === 0 || m.reasons === 0) errors.push("the seed shows no price of a trade or no missing figure");
  if (m.subs !== m.rows) errors.push(m.subs + " of " + m.rows + " entries say their depot and have it whole in a tooltip");
  for (const column of m.columns) if (column.off > 0.5) errors.push("the figures of „" + column.name + "“ end " + column.off.toFixed(1) + " px apart");
  return errors.map((error) => "„Positionen“: " + error);
}

// In the widths around the one from which the list says it is a table, by its
// columns and figures: what it draws and how far it runs over its place.
function listForm(page, id) {
  return page.evaluate((id) => {
    const list = document.getElementById(id);
    const tile = list.closest(".dashboard-widget");
    const before = tile.getAttribute("style") || "";
    const from = Number(list.style.getPropertyValue("--entries-table-from"));
    const seen = [from, from - 1].map((width) => {
      tile.style.cssText = before + ";box-sizing:border-box;width:" + width + "px;min-width:" + width + "px";
      const drawn = getComputedStyle(list.querySelector("thead")).display === "none" ? "entries" : "table";
      const columns = getComputedStyle(list.querySelector("table")).gridTemplateColumns;
      return { width, drawn, over: list.scrollWidth - list.clientWidth, columns };
    });
    tile.style.cssText = before;
    return { from, seen };
  }, id);
}

function listFormErrors({ from, seen: [table, entries] }, what) {
  const errors = [];
  if (table.drawn !== "table" || entries.drawn !== "entries") errors.push("is " + table.drawn + " from " + from + " px and " + entries.drawn + " under it");
  if (table.over > 0) errors.push("runs " + table.over + " px over a tile of " + from + " px, its columns " + table.columns);
  if (entries.over > 0) errors.push("runs " + entries.over + " px over a tile of " + (from - 1) + " px");
  return errors.map((error) => what + " " + error);
}

// What „Beitrag je Position“ draws on a dashboard `width` px wide in the
// window as it is, its table or its rows, and whether its scroller holds it.
function measureContribution(page, width) {
  return page.evaluate((width) => {
    const dashboard = document.querySelector(".dashboard");
    const before = dashboard.getAttribute("style") || "";
    dashboard.style.cssText = before + ";box-sizing:content-box;width:" + width + "px";
    const wrapper = document.getElementById("dashboard-contribution-block-table-wrap");
    const drawn = getComputedStyle(wrapper.querySelector("table")).display === "table" ? "table" : "rows";
    const seen = { drawn, scroll: wrapper.scrollWidth, client: wrapper.clientWidth };
    dashboard.style.cssText = before;
    return seen;
  }, width);
}

// „Beitrag je Position“ as a table: its bars, where the columns have room to
// spare; in the widget as it is, its band, its sum row and its marks; and in a
// scroller too narrow for it, the marks out of the way, which figures and words
// break, and how wide the name column is under names of one letter.
function measureContributionTable(page) {
  return page.evaluate(() => {
    const { linesOf, brokenWords, computed } = window.walk;
    const block = document.getElementById("dashboard-contribution-block");
    const wrapper = document.getElementById("dashboard-contribution-block-table-wrap");
    const kept = { style: block.getAttribute("style") || "", table: wrapper.innerHTML };
    const widen = (px) => (block.style.cssText = kept.style + ";box-sizing:content-box;width:" + px + "px");
    const all = (selector) => Array.from(wrapper.querySelectorAll(selector));
    const look = (node, ...names) => names.map((name) => getComputedStyle(node).getPropertyValue(name)).join(" ");

    widen(3000);
    const bars = all("td.contribution-table__figure").map((cell) => {
      const figure = cell.querySelector("span").getBoundingClientRect();
      const bar = cell.querySelector(".drift-bar").getBoundingClientRect();
      return { text: cell.textContent.trim(), width: bar.width, under: bar.top >= figure.bottom - 1, off: figure.right - bar.right };
    });

    block.style.cssText = kept.style;
    const seen = {
      bars,
      band: all("tr:has(> [data-role='contribution-rest-head']) td, tr[data-role='contribution-remainder'] td").map((cell) =>
        look(cell, "background-color")
      ),
      sum: all("tr[data-role='contribution-sum'] td").map((cell) =>
        look(cell, "font-weight", "border-top-width", "border-top-style", "border-top-color")
      ),
      marks: all("[data-role='contribution-unvalued-mark']").map((mark) => ({
        row: mark.closest("tr").dataset.role,
        look: look(mark, "border-top-style", "border-top-color", "color")
      })),
      expected: {
        band: computed("background-color", "var(--color-bg-muted)"),
        strong: computed("color", "var(--color-border-strong)"),
        warning: computed("color", "var(--color-warning)")
      }
    };

    wrapper.style.width = "500px";
    const names = all("tbody td.contribution-table__name");
    seen.hyphens = look(names[0], "hyphens") + " in " + document.documentElement.lang;
    all("[data-role='contribution-unvalued-mark']").forEach((mark) => mark.remove());
    names.forEach((cell) => (cell.style.hyphens = "manual"));
    // Each position and each line of the remainder has a name; the sum is one
    // row more.
    seen.rows = names.length + 1;
    seen.figures = all("tbody .num").length;
    seen.brokenFigures = all(".num").filter((cell) => linesOf(cell) !== 1).map((cell) => cell.textContent.replace(/\s+/g, " ").trim());
    seen.brokenWords = names.flatMap(brokenWords);
    all("tr > :first-child").forEach((cell) => (cell.textContent = "a a a"));
    const floor = names[0].appendChild(document.createElement("i"));
    floor.style.cssText = "display:block;width:14ch;margin-right:-14ch";
    seen.floor = floor.getBoundingClientRect().width;
    seen.nameColumn = names[0].getBoundingClientRect().width;

    wrapper.style.width = "";
    wrapper.innerHTML = kept.table;
    return seen;
  });
}

function contributionTableErrors(m, locale) {
  const errors = [];
  if (m.bars.length === 0) errors.push("shows no bar");
  for (const bar of m.bars)
    if (Math.abs(bar.width - BAR) > 0.5 || !bar.under || Math.abs(bar.off) > 1)
      errors.push("the bar of " + bar.text + " is not " + BAR + " px under its figure's right edge: " + JSON.stringify(bar));
  if (m.band.length < 4 || m.band.some((color) => color !== m.expected.band))
    errors.push("the remainder stands on " + [...new Set(m.band)].join(" and ") + ", not on one band of " + m.expected.band);
  const strong = "700 2px solid " + m.expected.strong;
  if (m.sum.length !== 7 || m.sum.some((look) => look !== strong))
    errors.push("the sum row is " + [...new Set(m.sum)].join(" and ") + ", not " + strong);
  for (const row of ["contribution-row", "contribution-remainder"])
    if (!m.marks.some((mark) => mark.row === row)) errors.push("shows no mark on a " + row);
  const dashed = "dashed " + m.expected.warning + " " + m.expected.warning;
  for (const mark of m.marks) if (mark.look !== dashed) errors.push("a mark on a " + mark.row + " is " + mark.look + ", not " + dashed);
  if (m.hyphens !== "auto in " + locale) errors.push("hyphenates " + m.hyphens);
  if (m.nameColumn < m.floor - 0.5) errors.push("squeezed, the name column is " + m.nameColumn + " px, under " + m.floor);
  for (const word of m.brokenWords) errors.push("the word „" + word + "“ breaks");
  if (m.figures !== m.rows * CONTRIBUTION_FIGURES) errors.push("shows " + m.figures + " figures in " + m.rows + " rows, not " + CONTRIBUTION_FIGURES + " in each");
  for (const figure of m.brokenFigures) errors.push("„" + figure + "“ breaks");
  return errors.map((error) => "„Beitrag je Position“: " + error);
}

// The rows of „Beitrag je Position“ on a phone: each row's name and figure, and
// the control that shows all.
function measureContributionRows(page) {
  return page.evaluate(() => {
    const { computed } = window.walk;
    const list = document.getElementById("dashboard-contribution-block-table-wrap");
    // The first line of what `node` says.
    const line = (node) => {
      const text = document.createTreeWalker(node, NodeFilter.SHOW_TEXT, (t) => (t.data.trim() ? NodeFilter.FILTER_ACCEPT : NodeFilter.FILTER_SKIP)).nextNode();
      const range = document.createRange();
      range.setStart(text, text.data.search(/\S/));
      range.setEnd(text, text.data.trimEnd().length);
      const { left, right, top, bottom } = range.getClientRects()[0];
      return { left, right, top, bottom, text: text.data.trim() };
    };
    const more = list.querySelector("[data-role='contribution-show-all']");
    more.focus({ focusVisible: true });
    const ring = getComputedStyle(more);
    const plain = list.appendChild(document.createElement("button"));
    plain.className = "link-button";
    plain.textContent = more.textContent;
    const seen = {
      rows: Array.from(list.querySelectorAll("tr:is([data-role='contribution-row'], [data-role='contribution-remainder'], [data-role='contribution-sum'])")).map((row) => {
        const [name, figure] = [row.cells[0], row.querySelector("[data-lead]")];
        const { borderTopWidth, borderTopStyle, borderTopColor } = getComputedStyle(row);
        return {
          role: row.dataset.role,
          ground: getComputedStyle(row).backgroundColor,
          rule: [borderTopWidth, borderTopStyle, borderTopColor].join(" "),
          bold: Array.from(row.cells, (cell) => getComputedStyle(cell).fontWeight).every((weight) => weight === "700"),
          name: line(name),
          figure: { ...line(figure), right: figure.getBoundingClientRect().right - parseFloat(getComputedStyle(figure).paddingRight) }
        };
      }),
      more: { height: more.getBoundingClientRect().height, ring: [ring.outlineWidth, ring.outlineStyle, ring.outlineColor, ring.outlineOffset].join(" ") },
      plain: plain.getBoundingClientRect().height,
      head: getComputedStyle(list.querySelector("tr:has(> [data-role='contribution-rest-head'])")).backgroundColor,
      caption: ["color", "fontSize"].map((name) => getComputedStyle(list.querySelector("[data-role='contribution-rest-head']"))[name]).join(" "),
      quiet: computed("color", "var(--color-text-muted)") + " 12px",
      band: computed("background-color", "var(--color-bg-muted)"),
      strong: "2px solid " + computed("color", "var(--color-border-strong)"),
      ring: "2px solid " + computed("color", "var(--color-accent)") + " 2px"
    };
    plain.remove();
    more.blur();
    return seen;
  });
}

function contributionRowsErrors(m) {
  const errors = [];
  const [first] = m.rows;
  const sum = m.rows.find((row) => row.role === "contribution-sum");
  if (!first || first.role !== "contribution-row" || !sum || m.rows.every((row) => row.role !== "contribution-remainder")) return ["„Beitrag je Position“ has no phone row of a kind"];
  for (const { name, figure } of m.rows) {
    const off = [name.left - first.name.left, figure.right - first.figure.right];
    if (off.some((px) => Math.abs(px) > 0.5)) errors.push("„" + name.text + "“ stands " + off.join(" and ") + " px off the other rows' edges");
  }
  for (const { role, name, ground } of [...m.rows, { role: "contribution-remainder", name: { text: "the head" }, ground: m.head }])
    if ((ground === m.band) !== (role === "contribution-remainder")) errors.push("„" + name.text + "“ stands on " + ground + ", the remainder's band is " + m.band);
  if (m.caption !== m.quiet) errors.push("the remainder's head is " + m.caption + ", not " + m.quiet);
  if (!sum.bold) errors.push("the sum is not bold");
  if (sum.rule !== m.strong) errors.push("the sum stands under a rule of " + sum.rule + ", not " + m.strong);
  if (m.more.height < TOUCH) errors.push("„Alle anzeigen“ is " + m.more.height + " px high on touch");
  if (m.more.ring !== m.ring) errors.push("„Alle anzeigen“ draws the focus ring " + m.more.ring + ", not " + m.ring);
  if (m.plain >= TOUCH) errors.push("every link button is " + m.plain + " px high on touch, not only „Alle anzeigen“");
  return errors.map((error) => "„Beitrag je Position“ on a phone: " + error);
}

// The performance line's colour under each accent, beside the accent's own.
function measureLine(page) {
  return page.evaluate((accents) => {
    const root = document.documentElement;
    const chosen = root.dataset.accent;
    const line = document.querySelector("#dashboard-performance-figure .quote-line");
    const seen = accents.map((accent) => {
      root.dataset.accent = accent;
      return { accent, line: getComputedStyle(line).stroke, own: window.walk.computed("color", "var(--color-accent)") };
    });
    root.dataset.accent = chosen;
    return seen;
  }, ACCENTS);
}

function lineErrors(seen) {
  const errors = seen.filter((m) => m.line !== m.own).map((m) => "in " + m.accent + " the performance line is " + m.line + ", not " + m.own);
  if (new Set(seen.map((m) => m.own)).size !== ACCENTS.length) errors.push("the accents are not told apart: " + JSON.stringify(seen));
  return errors;
}

// The badge's money figure when it reads zero, in a badge of either tone.
function measureFlatMoney(page) {
  return page.evaluate(() => {
    const badge = document.querySelector("[data-role='period-badge']");
    const money = badge.querySelector("[data-role='period-badge-money']");
    const before = [badge.className, money.className];
    money.className = "is-flat";
    const seen = ["is-positive", "is-negative"].map((tone) => {
      badge.className = "perf-badge " + tone;
      return { tone, badge: getComputedStyle(badge).color, money: getComputedStyle(money).color };
    });
    [badge.className, money.className] = before;
    return { seen, muted: window.walk.computed("color", "var(--color-text-muted)") };
  });
}

function flatMoneyErrors({ seen, muted }) {
  return seen
    .filter((m) => m.money !== muted || m.badge === muted)
    .map((m) => "a money figure of zero is " + m.money + " in a badge that " + m.tone + " draws " + m.badge + ", not " + muted);
}

// The data-quality notes: the distances from each to the one under it.
function measureNoteGaps(page) {
  return page.evaluate(() => {
    const boxes = Array.from(document.querySelector("[data-role='dq-notes']").children).map((note) => note.getBoundingClientRect());
    return {
      gaps: boxes.slice(1).map((box, i) => Math.round((box.top - boxes[i].bottom) * 10) / 10 + "px"),
      own: window.walk.computed("padding-left", "var(--space-2)")
    };
  });
}

function noteGapErrors({ gaps, own }) {
  if (gaps.length === 0) return ["fewer than two data-quality notes, so their distance is not measured"];
  return gaps.filter((gap) => gap !== own).map((gap) => "two data-quality notes stand " + gap + " apart, not " + own);
}

const FOLD = "#dashboard-data-notes-folded-notes";

// The folded notes' line: what its toggle reads, and whether the browser draws
// its own marker beside it.
function measureFold(page) {
  return page.$eval(FOLD, (group) => {
    const summary = group.querySelector("summary");
    const toggle = summary.querySelector(".data-note-group__toggle");
    const show = toggle.querySelector(".data-note-group__show");
    const after = getComputedStyle(toggle, "::after").content;
    return {
      reads: (show.getClientRects().length > 0 ? show.textContent.trim() : "") + (after === "none" ? "" : after.replace(/"/g, "")),
      marker: getComputedStyle(summary).listStyleType
    };
  });
}

function foldErrors(m, reads) {
  const errors = [];
  if (m.reads !== reads) errors.push("the fold of the notes reads „" + m.reads + "“, not „" + reads + "“");
  if (m.marker !== "none") errors.push("the fold of the notes draws the marker " + m.marker);
  return errors;
}

async function holdings(browser) {
  const errors = [];
  for (const locale of ["de", "en"]) {
    const ctx = await context(browser, 1200, locale);
    await ctx.addInitScript((columns) => {
      try {
        window.localStorage.setItem("wealth.holdings.columns", JSON.stringify(columns));
      } catch (_) {}
    }, COLUMNS);
    const page = await ctx.newPage();
    await open(page, args.path);
    await page.waitForFunction((count) => document.querySelectorAll("#dashboard-positions-list thead th").length === count, COLUMNS.length);
    await page.waitForSelector("#dashboard-contribution-block-table-wrap", { state: "attached" });
    await settle(page);
    await eachFont(page, async (font) => {
      const label = locale + " in " + font.name + ": ";
      const m = await measureHoldings(page);
      console.error(label + JSON.stringify(m));
      errors.push(...holdingsErrors(m).map((error) => label + error));
      const all = await listForm(page, "dashboard-positions-list");
      console.error(label + JSON.stringify(all));
      errors.push(...listFormErrors(all, "„Positionen“ with every column").map((error) => label + error));
      const table = await measureContributionTable(page);
      errors.push(...contributionTableErrors(table, locale).map((error) => label + error));
      console.error(label + JSON.stringify(table));
      for (const [width, drawn] of [
        [CONTRIBUTION_TABLE_FROM, "table"],
        [CONTRIBUTION_TABLE_FROM - 1, "rows"]
      ]) {
        const seen = await measureContribution(page, width);
        console.error(label + width + " px " + JSON.stringify(seen));
        const at = label + "„Beitrag je Position“ on a dashboard of " + width + " px ";
        if (seen.drawn !== drawn) errors.push(at + "draws its " + seen.drawn + ", not its " + drawn);
        if (font === FONTS[0] && seen.scroll > seen.client) errors.push(at + "needs " + seen.scroll + " px and has " + seen.client);
      }
    });
    const unpicked = await ctx.newPage();
    await unpicked.addInitScript(() => window.localStorage.setItem("wealth.holdings.columns", "[]"));
    await open(unpicked, args.path);
    await unpicked.waitForSelector("#dashboard-positions-list thead th:nth-child(6)", { state: "attached" });
    await settle(unpicked);
    await eachFont(unpicked, async (font) => {
      const label = locale + " in " + font.name + ": ";
      const first = await listForm(unpicked, "dashboard-positions-list");
      console.error(label + JSON.stringify(first));
      if (first.from > TABLET_TILE) errors.push(label + "„Positionen“ before a pick is a table from " + first.from + " px only");
      errors.push(...listFormErrors(first, "„Positionen“ before a pick").map((error) => label + error));
    });
    await leave(unpicked);
    if (locale === "de") {
      errors.push(...lineErrors(await measureLine(page)), ...flatMoneyErrors(await measureFlatMoney(page)), ...noteGapErrors(await measureNoteGaps(page)));
      errors.push(...foldErrors(await measureFold(page), "Details anzeigen"));
      await page.click(FOLD + " > summary");
      await settle(page);
      errors.push(...foldErrors(await measureFold(page), "Details ausblenden"));
    }
    await leave(ctx);
  }
  if (errors.length > 0) throw new Error(errors.slice(0, 12).join("; "));
}

async function contributionRows(browser) {
  const errors = [];
  const ctx = await context(browser, 390, "de");
  const page = await ctx.newPage();
  await open(page, args.path);
  await page.waitForSelector("#dashboard-contribution-block-table-wrap");
  await eachFont(page, async (font) => {
    const rows = await measureContributionRows(page);
    errors.push(...contributionRowsErrors(rows).map((error) => "in " + font.name + ": " + error));
    console.error(font.name + " " + JSON.stringify(rows));
  });
  await leave(ctx);
  if (errors.length > 0) throw new Error(errors.slice(0, 12).join("; "));
}

// A point inside the named slice, as sunburst_centre_return.js finds it.
async function slicePoint(page) {
  return page.evaluate(() => {
    const seg = Array.from(document.querySelectorAll("path.sunburst-seg")).find((p) => p.getBoundingClientRect().width > 20);
    if (!seg) return null;
    const box = seg.getBoundingClientRect();
    const hits = [];
    for (let y = box.top + 1; y < box.bottom; y += 3) {
      for (let x = box.left + 1; x < box.right; x += 3) {
        if (document.elementFromPoint(x, y) === seg) hits.push([x, y]);
      }
    }
    return hits.length ? { label: seg.getAttribute("data-label"), point: hits[Math.floor(hits.length / 2)] } : null;
  });
}

const tooltipShown = (page) =>
  page.evaluate(() => Array.from(document.querySelectorAll(".sunburst-tooltip")).some((t) => !t.hidden));

// The sort controls in the heads of the widget's flat list: each one's own
// box, and its type beside that of the head it stands in.
function measureSortHeads(page) {
  return page.evaluate(() => {
    const type = (node) => {
      const { fontFamily, fontSize, fontWeight, color, textTransform, letterSpacing } = getComputedStyle(node);
      return [fontFamily, fontSize, fontWeight, color, textTransform, letterSpacing].join(" ");
    };
    return Array.from(document.querySelectorAll("[data-role='flat-positions'] th button")).map((control) => {
      const { backgroundColor, borderStyle, boxShadow } = getComputedStyle(control);
      return { text: control.textContent.trim(), box: [backgroundColor, borderStyle, boxShadow].join(" "), type: type(control), head: type(control.closest("th")) };
    });
  });
}

function sortHeadErrors(heads) {
  const none = "rgba(0, 0, 0, 0) none none";
  const errors = heads.filter((m) => m.box !== none).map((m) => "the head „" + m.text + "“ is a box: " + m.box);
  for (const m of heads) if (m.type !== m.head) errors.push("the head „" + m.text + "“ reads " + m.type + ", not " + m.head);
  if (heads.length < 3) errors.push("the flat list has " + heads.length + " heads to sort by");
  return errors;
}

// Opens the table and unfolds its categories: the patch that brings their rows
// leaves the table open.
async function tableStaysOpen(page) {
  await page.click("#dashboard-allocation-allocation-disclosure > summary");
  await page.click("[data-role='toggle-all-categories']");
  await page.waitForSelector("tr[data-role='allocation-position']", { state: "attached" });
  await settle(page);
  const open = await page.$eval("#dashboard-allocation-allocation-disclosure", (details) => details.open);
  return open ? [] : ["the table folds shut when its categories unfold"];
}

// The switch by keyboard: the option in focus wears the accent ring whole, above
// its neighbour, with no box around it that cuts the ring off. The outer options
// round their own corners, since the track does not clip them.
async function switchFocus(page) {
  await page.focus("[data-role='allocation-mode-tree']");
  await page.keyboard.press("Tab");
  const accent = await token(page, "--color-accent");
  const seen = await page.evaluate(() => {
    const option = document.activeElement;
    const s = getComputedStyle(option);
    const reach = parseFloat(s.outlineWidth) + parseFloat(s.outlineOffset);
    const r = option.getBoundingClientRect();
    const cuts = (box) => {
      const b = box.getBoundingClientRect();
      return (
        getComputedStyle(box).overflow !== "visible" &&
        (r.left - reach < b.left || r.right + reach > b.right || r.top - reach < b.top || r.bottom + reach > b.bottom)
      );
    };
    const around = [];
    for (let box = option.parentElement; box !== document.body; box = box.parentElement) around.push(box);
    const track = getComputedStyle(option.parentElement);
    const [first, last] = [option.parentElement.firstElementChild, option.parentElement.lastElementChild].map((o) => getComputedStyle(o));
    return {
      role: option.dataset.role,
      ring: [s.outlineWidth, s.outlineStyle, s.outlineColor, s.outlineOffset].join(" "),
      above: s.position !== "static" && Number(s.zIndex) > 0,
      cutBy: around.filter(cuts).map((box) => box.className),
      inner: parseFloat(track.borderTopLeftRadius) - parseFloat(track.borderTopWidth),
      corners: [first.borderTopLeftRadius, first.borderBottomLeftRadius, last.borderTopRightRadius, last.borderBottomRightRadius].map(parseFloat)
    };
  });
  const errors = [];
  if (seen.role !== "allocation-mode-flat") errors.push("Tab goes from „Baum“ to " + seen.role);
  if (seen.ring !== "2px solid " + accent + " 2px") errors.push("the option in focus draws " + seen.ring);
  if (!seen.above) errors.push("the option in focus stands under its neighbours");
  if (seen.cutBy.length > 0) errors.push("the focus ring is cut off by " + seen.cutBy.join(", "));
  if (!(seen.inner > 0) || seen.corners.some((c) => c !== seen.inner))
    errors.push("the switch's corners are " + seen.corners.join(", ") + " px in a track of " + seen.inner + " px");
  return errors;
}

async function allocation(browser) {
  const ctx = await context(browser, 390, "de");
  const page = await ctx.newPage();
  await open(page, args.path);
  await page.waitForSelector("path.sunburst-seg");
  await page.locator(".sunburst-figure").scrollIntoViewIfNeeded();
  const slice = await slicePoint(page);
  if (!slice) throw new Error("no slice to tap");

  await page.touchscreen.tap(slice.point[0], slice.point[1]);
  await page.waitForFunction(
    (label) => document.querySelector("[data-role='sunburst-centre']").getAttribute("data-label") === label,
    slice.label,
    { timeout: 5000 }
  );
  await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
  const errors = [];
  if (await tooltipShown(page)) errors.push("a tap on „" + slice.label + "“ leaves a floating tooltip");

  await page.keyboard.press("Escape");
  await page.waitForFunction(
    (label) => document.querySelector("[data-role='sunburst-centre']").getAttribute("data-label") !== label,
    slice.label,
    { timeout: 5000 }
  );
  await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
  if (await tooltipShown(page)) errors.push("the tooltip stays once the selection is cleared");
  errors.push(...(await tableStaysOpen(page)), ...(await switchFocus(page)));
  // The same page on a desk, where another block of the stylesheet applies
  // and the flat list is a table.
  await resize(page, 1200);
  errors.push(...(await switchFocus(page)).map((finding) => "at 1200 px " + finding));
  await page.click("[data-role='allocation-mode-flat']");
  await page.waitForSelector("[data-role='flat-positions']");
  await settle(page);
  errors.push(...sortHeadErrors(await measureSortHeads(page)));
  await leave(ctx);
  if (errors.length > 0) throw new Error(errors.join("; "));
}

// Clicks a period token and waits until the stack shows that period's
// chart: the token pressed, the chart drawn and no skeleton left. Answers
// whether the section's skeleton appeared at any moment in between, as a
// MutationObserver installed before the click saw it.
async function switchTo(page, period) {
  await page.evaluate(() => {
    window.__skeletonSeen = false;
    if (window.__skeletonWatch) window.__skeletonWatch.disconnect();
    window.__skeletonWatch = new MutationObserver(() => {
      if (document.querySelector("[data-role='performance-section-skeleton']")) window.__skeletonSeen = true;
    });
    window.__skeletonWatch.observe(document.body, { childList: true, subtree: true });
  });
  await page.click("[data-role='dashboard-period'] button[data-period='" + period + "']");
  await page.waitForFunction(
    (p) =>
      document.querySelector("[data-role='dashboard-period'] button[aria-pressed='true']")?.dataset.period === p &&
      document.querySelector("#performance-figure-stack-section svg") !== null &&
      document.querySelector("[data-role='performance-section-skeleton']") === null,
    period,
    { timeout: 30000 }
  );
  await settle(page);
  return page.evaluate(() => window.__skeletonSeen);
}

async function warmSwitch(browser) {
  const ctx = await context(browser, 1200, "de");
  const page = await ctx.newPage();
  await open(page, args.path);
  await page.waitForSelector("#performance-figure-stack-section svg");
  const errors = [];
  // „Max“ is not remembered yet: the skeleton shows while it walks.
  if (!(await switchTo(page, "max"))) errors.push("a cold switch to Max showed no skeleton (the walk was not watched)");
  // Both periods are remembered now.
  if (await switchTo(page, "1y")) errors.push("a warm switch to 1y showed the skeleton");
  if (await switchTo(page, "max")) errors.push("a warm switch to Max showed the skeleton");
  await leave(ctx);
  if (errors.length > 0) throw new Error(errors.join("; "));
}

const TOTAL = "#dashboard-wealth-card .widget-total__figure";
const SCOPE = "[data-role='dashboard-scope']";

async function totalDrawnOnce(browser) {
  const ctx = await context(browser, 1200, "en");
  const page = await ctx.newPage();
  // Every text the total's place ever shows, from its first frame on: the
  // figure and its ink, or null while it has none.
  await page.addInitScript((total) => {
    window.__shown = [];
    const note = () => {
      const figure = document.querySelector(total);
      const text = figure && figure.textContent.replace(/\s+/g, " ").trim();
      const last = window.__shown[window.__shown.length - 1];
      if (last && last.text === text) return;
      window.__shown.push({ text, ink: figure && getComputedStyle(figure).color });
    };
    new MutationObserver(note).observe(document, { subtree: true, childList: true, characterData: true });
  }, TOTAL);
  await open(page, args.path);
  await page.waitForSelector(TOTAL);
  const figures = async () => (await page.evaluate(() => window.__shown)).map((at) => at.text);
  const errors = [];
  const first = await figures();
  if (first.length !== 2 || first[0] !== null) errors.push("the first total was drawn as " + JSON.stringify(first));

  await page.click(SCOPE + " > summary");
  await page.click(SCOPE + " nav a:not([aria-current])");
  await page.waitForFunction(
    ([total, old]) => {
      const figure = document.querySelector(total);
      return figure && figure.textContent.replace(/\s+/g, " ").trim() !== old;
    },
    [TOTAL, first[1]]
  );
  // Longer than a count would run.
  await page.waitForTimeout(1000);
  const shown = await page.evaluate(() => window.__shown);
  console.error(JSON.stringify(shown));
  const second = shown.slice(first.length);
  if (second.length !== 2 || second[0].text !== null) errors.push("another view's total was drawn as " + JSON.stringify(second.map((at) => at.text)));
  const inks = new Set(shown.filter((at) => at.ink).map((at) => at.ink));
  if (inks.size !== 1) errors.push("the total stands in " + [...inks].join(" and "));
  await leave(ctx);
  if (errors.length > 0) throw new Error(errors.join("; "));
}

const CASES = {
  holdings,
  contribution_rows: contributionRows,
  allocation,
  warm_switch: warmSwitch,
  total: totalDrawnOnce
};

(async () => {
  const browser = await launchChromium();
  try {
    await CASES[args.case](browser);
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
