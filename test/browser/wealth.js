// Wealth (/portfolio) driven in a real Chromium by
// test/browser/wealth_test.exs, which boots the endpoint on the review seed
// and passes the base URL, the case to run and the signed locale cookies as
// JSON in the only argument (#1366; board
// ux-design-2026-11-15-sprint30/02-wealth-polish). LiveViewTest applies no
// CSS and runs no client script, so where a box lands and what a tap leaves
// on the screen is measured here.
//
// - `holdings`: the positions table at 1200 px with the eight columns of
//   #1322 (board 02 ①, answer A): every note and every depot one line, a
//   noted row at most one note line taller than the plainest, no figure
//   broken, the table in its scroller in Inter, also with a longer name and
//   note, and the name column at its floor where the scroller is too narrow
//   for the columns. On the same page „Beitrag je Position“: its table from
//   820 px of its block, its rows below, whatever the window; and the
//   table's bars, band, sum row, marks and names. And the performance line
//   in each accent, the badge's money figure of zero muted, and the distance
//   between the data-quality notes.
// - `stack_gutter`: the stacked chart keeps its values outside the plot,
//   beside its legend at 1200 px (board 02 ②) and on a phone at 390 px
//   (since Sprint 38 K3: the chart language's gutter at every width). On
//   the phone's page also the rows of „Beitrag je Position“.
// - `allocation_tab`: on a phone, a tapped sunburst slice leaves no floating
//   tooltip, „Daten als Tabelle“ stays open when its categories unfold (#1339),
//   and the switch „Baum | Positionen“ shows its focus whole (#875); in the
//   flat list of the same section the sort controls read as heads.
// - `warm_switch` (I34 step 2, Sprint 31 P2): a switch to a period whose
//   stack the memo holds draws the chart without the "computing"
//   skeleton; a switch to one it does not hold still shows it.
// - `note_clamp` (I1, #1351): a data note is cut to two lines, three on a
//   phone, says "more" only where it is cut and stays as the operator left
//   it.
// - `count_up` (#1169): a figure counts from one received value to the next,
//   never up to its first one and never under reduced motion.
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

// A classic scrollbar's width, which a window with visible scrollbars takes
// from the page (#1366 line 1).
const SCROLLBAR = 16;

// The least width of the positions' name column, 8rem.
const NAME_FLOOR = 128;

// The columns with a figure: of the positions, and of „Beitrag je Position“.
const FIGURE_COLUMNS = 6;

// The width of its block from which „Beitrag je Position“ draws its table.
const CONTRIBUTION_TABLE_FROM = 820;

// The bar under a contribution, and the least size of a target on touch.
const BAR = 110;
const TOUCH = 44;

const ACCENTS = ["violet", "teal", "coral"];

const COLUMNS = [
  "depot",
  "security",
  "quantity",
  "avg_cost",
  "latest_price",
  "market_value",
  "unrealized_pnl_abs",
  "unrealized_pnl_pct"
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

// ① Each note and each depot: the lines its text takes (the distinct tops
// of its text's boxes), and each row's height.
function measureHoldings(page) {
  return page.evaluate((scrollbar) => {
    const lines = window.walk.linesOf;
    const wrapper = document.getElementById("holdings-positions-wrapper");
    const rows = Array.from(document.querySelectorAll("#holdings-positions-table tbody tr"));
    return {
      scroll: wrapper.scrollWidth,
      client: wrapper.clientWidth,
      // The scroller a scrollbar's width narrower, as on a window with
      // visible scrollbars: what the table then needs, and the room.
      narrowed: (() => {
        const before = wrapper.style.width;
        wrapper.style.width = wrapper.clientWidth - scrollbar + "px";
        const seen = { scroll: wrapper.scrollWidth, client: wrapper.clientWidth };
        wrapper.style.width = before;
        return seen;
      })(),
      // The table with one name a single long word and one note a sentence:
      // both break inside their cells, so neither widens it.
      stretched: (() => {
        const cells = ["td.cell-name", ".cell-note"].map((s) => document.querySelector("#holdings-positions-table " + s));
        const before = cells.map((cell) => cell.innerHTML);
        cells[0].textContent = "W".repeat(60);
        cells[1].append(" and more words".repeat(10));
        const seen = { scroll: wrapper.scrollWidth, client: wrapper.clientWidth };
        cells.forEach((cell, i) => (cell.innerHTML = before[i]));
        return seen;
      })(),
      // The name column where the columns no longer fit: it would break its
      // names letter by letter without its floor.
      nameColumn: (() => {
        const before = wrapper.style.width;
        wrapper.style.width = "600px";
        const seen = document.querySelector("#holdings-positions-table th.cell-name").getBoundingClientRect().width;
        wrapper.style.width = before;
        return seen;
      })(),
      figures: document.querySelectorAll("#holdings-positions-table tbody .num").length,
      brokenFigures: Array.from(document.querySelectorAll("#holdings-positions-table .num"))
        .filter((cell) => lines(cell, ".cell-note") !== 1)
        .map((cell) => cell.textContent.replace(/\s+/g, " ").trim()),
      columns: Array.from(document.querySelectorAll("#holdings-positions-table thead th")).length,
      rows: rows.map((row) => {
        const depot = row.querySelector("td[data-column='depot']");
        const titled = depot && depot.querySelector("[title]");
        // The height the name alone asks of the row: its text's box and
        // its cell's padding (a long name wraps in its column, #1322).
        const nameCell = row.querySelector("td[data-column='security']");
        let nameNeeds = 0;
        if (nameCell) {
          const range = document.createRange();
          range.selectNodeContents(nameCell);
          const style = getComputedStyle(nameCell);
          nameNeeds = range.getBoundingClientRect().height + parseFloat(style.paddingTop) + parseFloat(style.paddingBottom);
        }
        return {
          name: (nameCell || row).textContent.trim().slice(0, 40),
          height: Math.round(row.getBoundingClientRect().height),
          nameNeeds: Math.round(nameNeeds),
          notes: Array.from(row.querySelectorAll(".cell-note")).map((note) => ({
            text: note.textContent.replace(/\s+/g, " ").trim(),
            lines: lines(note),
            lead: note.querySelector(".cell-note__lead") !== null
          })),
          depot: depot && {
            text: depot.textContent.trim(),
            lines: lines(depot),
            title: titled ? titled.getAttribute("title") : null
          }
        };
      })
    };
  }, SCROLLBAR);
}

// What „Beitrag je Position“ draws with its block `width` px wide in the
// window as it is: its table, its rows, or both.
function measureContribution(page, width) {
  return page.evaluate((width) => {
    const block = document.getElementById("performance-contribution");
    const before = block.getAttribute("style") || "";
    block.style.cssText = before + ";box-sizing:content-box;width:" + width + "px";
    const drawn = Object.entries({ table: "contribution-table-wrap", rows: "contribution-phone-rows" })
      .filter(([, id]) => document.getElementById(id).getClientRects().length > 0)
      .map(([name]) => name);
    block.style.cssText = before;
    return drawn.join(" and ");
  }, width);
}

// „Beitrag je Position“ as a table: its bars, where the columns have room to
// spare; with its block `width` px wide, the narrowest that draws a table,
// whether it fits, its band, its sum row and its marks; and in a scroller too
// narrow for it, the marks out of the way, which figures and words break, and
// how wide the name column is under names of one letter.
function measureContributionTable(page, width) {
  return page.evaluate((width) => {
    const { linesOf, brokenWords, computed } = window.walk;
    const block = document.getElementById("performance-contribution");
    const wrapper = document.getElementById("contribution-table-wrap");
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

    widen(width);
    const seen = {
      bars,
      scroll: wrapper.scrollWidth,
      client: wrapper.clientWidth,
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
    block.style.cssText = kept.style;
    return seen;
  }, width);
}

function contributionTableErrors(m, locale, fits) {
  const errors = [];
  if (fits && m.scroll > m.client) errors.push("does not fit: " + m.scroll + " in " + m.client);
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
  if (m.figures !== m.rows * FIGURE_COLUMNS) errors.push("shows " + m.figures + " figures in " + m.rows + " rows, not " + FIGURE_COLUMNS + " in each");
  for (const figure of m.brokenFigures) errors.push("„" + figure + "“ breaks");
  return errors.map((error) => "„Beitrag je Position“: " + error);
}

// The rows of „Beitrag je Position“ on a phone: each row's name and figure,
// the remainder's band, the sum's look and the control that shows all.
function measureContributionRows(page) {
  return page.evaluate(() => {
    const { computed } = window.walk;
    const list = document.getElementById("contribution-phone-rows");
    const box = (node) => {
      const { left, right, top, bottom, height } = node.getBoundingClientRect();
      return { left, right, top, bottom, height };
    };
    const more = list.querySelector("[data-role='contribution-show-all']");
    more.focus({ focusVisible: true });
    const ring = getComputedStyle(more);
    const plain = list.appendChild(document.createElement("button"));
    plain.className = "link-button";
    plain.textContent = more.textContent;
    const seen = {
      rows: Array.from(list.querySelectorAll("li[data-role]")).map((row) => ({
        role: row.dataset.role,
        text: row.querySelector(".phone-row__name").textContent.trim(),
        box: box(row),
        name: box(row.querySelector(".phone-row__name")),
        figure: box(row.querySelector(".phone-row__figure")),
        background: getComputedStyle(row).backgroundColor,
        look: [
          getComputedStyle(row.querySelector(".phone-row__name")).fontWeight,
          getComputedStyle(row.querySelector(".phone-row__figure")).fontWeight,
          getComputedStyle(row).borderTopWidth,
          getComputedStyle(row).borderTopColor
        ].join(" ")
      })),
      more: { height: more.getBoundingClientRect().height, ring: [ring.outlineWidth, ring.outlineStyle, ring.outlineColor, ring.outlineOffset].join(" ") },
      plain: plain.getBoundingClientRect().height,
      expected: {
        band: computed("background-color", "var(--color-bg-muted)"),
        strong: computed("color", "var(--color-border-strong)"),
        ring: "2px solid " + computed("color", "var(--color-accent)") + " 2px"
      }
    };
    plain.remove();
    more.blur();
    return seen;
  });
}

function contributionRowsErrors(m) {
  const errors = [];
  const positions = m.rows.filter((row) => row.role === "contribution-row");
  const rest = m.rows.find((row) => row.role === "contribution-phone-rest");
  const sum = m.rows.find((row) => row.role === "contribution-phone-sum");
  if (positions.length === 0 || !rest || !sum) return ["„Beitrag je Position“ has no phone row of a kind"];
  for (const row of m.rows) {
    const off = [row.name.left - positions[0].name.left, row.figure.right - positions[0].figure.right];
    if (off.some((px) => Math.abs(px) > 0.5)) errors.push("„" + row.text + "“ stands " + off.join(" and ") + " px off the other rows' edges");
    if (row.figure.left < row.name.left || row.figure.top > row.name.bottom) errors.push("„" + row.text + "“ has its figure under its name");
  }
  if (rest.background !== m.expected.band) errors.push("the remainder's row stands on " + rest.background + ", not on " + m.expected.band);
  if (rest.box.left >= positions[0].box.left || rest.box.right <= positions[0].box.right)
    errors.push("the remainder's band ends at the other rows' edges");
  const strong = "700 700 2px " + m.expected.strong;
  if (sum.look !== strong) errors.push("the sum's row is " + sum.look + ", not " + strong);
  if (m.more.height < TOUCH) errors.push("„Alle anzeigen“ is " + m.more.height + " px high on touch");
  if (m.more.ring !== m.expected.ring) errors.push("„Alle anzeigen“ draws the focus ring " + m.more.ring + ", not " + m.expected.ring);
  if (m.plain >= TOUCH) errors.push("every link button is " + m.plain + " px high on touch, not only „Alle anzeigen“");
  return errors.map((error) => "„Beitrag je Position“ on a phone: " + error);
}

// The performance line's colour under each accent, beside the accent's own.
function measureLine(page) {
  return page.evaluate((accents) => {
    const root = document.documentElement;
    const chosen = root.dataset.accent;
    const line = document.querySelector("#performance-figure .quote-line");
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
    await open(page, "/portfolio");
    await page.waitForSelector("#holdings-positions-table td[data-column='unrealized_pnl_pct']");
    await page.waitForSelector("#contribution-table-wrap", { state: "attached" });
    await settle(page);
    await eachFont(page, async (font) => {
      const m = await measureHoldings(page);
      const label = locale + " in " + font.name + ": ";
      if (m.columns !== COLUMNS.length) errors.push(label + m.columns + " columns, not " + COLUMNS.length);
      const plain = m.rows.filter((r) => r.notes.length === 0).map((r) => r.height);
      const noted = m.rows.filter((r) => r.notes.length > 0);
      if (plain.length === 0 || noted.length === 0) errors.push(label + "the seed shows no plain or no noted row");
      const floor = Math.min(...plain);
      for (const row of noted) {
        for (const note of row.notes) {
          if (note.lines !== 1) errors.push(label + "„" + note.text + "“ on " + row.name + " takes " + note.lines + " lines");
          if (!note.lead) errors.push(label + "„" + note.text + "“ has no first phrase that never breaks");
        }
        // One note line (17 px at its 12 px) over the plainest row, unless
        // the row's name alone asks for more.
        if (row.height > Math.max(floor + 18, row.nameNeeds + 3))
          errors.push(
            label + row.name + " is " + row.height + " px, the plainest row " + floor + " px, its name needs " + row.nameNeeds
          );
      }
      for (const row of m.rows) {
        if (!row.depot) {
          errors.push(label + row.name + " shows no depot");
          continue;
        }
        if (row.depot.lines !== 1) errors.push(label + "the depot „" + row.depot.text + "“ takes " + row.depot.lines + " lines");
        if (row.depot.title !== row.depot.text) errors.push(label + "the depot „" + row.depot.text + "“ has no whole title");
      }
      // #1366 line 1 (Sprint 32 W5): the table keeps a scrollbar's width
      // of headroom in its scroller, so a window with visible scrollbars
      // (about 15 px narrower) or a six-figure value does not make it scroll
      // sideways; measured as it is drawn, fraction included, no rounding
      // excused.
      if (font === FONTS[0] && m.client - m.narrowed.client < SCROLLBAR)
        errors.push(label + "the scroller was not narrowed by a scrollbar's width");
      if (font === FONTS[0] && m.narrowed.scroll > m.narrowed.client)
        errors.push(
          label + "the table leaves no scrollbar's headroom: " + m.narrowed.scroll + " in " + m.narrowed.client
        );
      if (font === FONTS[0] && m.stretched.scroll > m.stretched.client)
        errors.push(label + "a longer name or note widens the table: " + m.stretched.scroll + " in " + m.stretched.client);
      if (m.nameColumn < NAME_FLOOR) errors.push(label + "squeezed, the name column is " + m.nameColumn + " px, under " + NAME_FLOOR);
      if (m.figures !== m.rows.length * FIGURE_COLUMNS)
        errors.push(label + m.figures + " figures in " + m.rows.length + " rows, not " + FIGURE_COLUMNS + " in each");
      for (const figure of m.brokenFigures) errors.push(label + "„" + figure + "“ breaks");
      console.error(
        label +
          JSON.stringify({
            scroll: m.scroll,
            client: m.client,
            name: m.nameColumn,
            floor,
            noted: noted.map((r) => r.height),
            rows: m.rows.length,
            figures: m.figures
          })
      );
      const table = await measureContributionTable(page, CONTRIBUTION_TABLE_FROM);
      errors.push(...contributionTableErrors(table, locale, font === FONTS[0]).map((error) => label + error));
      console.error(label + JSON.stringify(table));
    });
    for (const [width, drawn] of [
      [CONTRIBUTION_TABLE_FROM, "table"],
      [CONTRIBUTION_TABLE_FROM - 1, "rows"]
    ]) {
      const seen = await measureContribution(page, width);
      if (seen !== drawn) errors.push(locale + ": „Beitrag je Position“ draws its " + (seen || "nothing") + " at " + width + " px of its block, not its " + drawn);
    }
    if (locale === "de") errors.push(...lineErrors(await measureLine(page)), ...flatMoneyErrors(await measureFlatMoney(page)), ...noteGapErrors(await measureNoteGaps(page)));
    await leave(ctx);
  }
  if (errors.length > 0) throw new Error(errors.slice(0, 12).join("; "));
}

// ② Where the stack's values stand: each value's box, the plot's area
// (its left edge, where the bands begin) and the chart's box. Since
// Sprint 38 K3 the values are text in the chart language's gutter
// (`.chart-plot__value`) beside the plot's area at every width (board
// ux-design-2026-12-08-sprint38/02 ②, rule 4; #1358), where they stood
// inside the plot on a phone before.
function measureStack(page) {
  return page.evaluate(() => {
    const frame = document.getElementById("stack-figure-chart");
    const area = frame.querySelector(".chart-plot__area").getBoundingClientRect();
    const box = frame.getBoundingClientRect();
    return {
      plotLeft: area.left,
      chartLeft: box.left,
      chartWidth: box.width,
      labels: Array.from(frame.querySelectorAll(".chart-plot__value")).map((t) => {
        const r = t.getBoundingClientRect();
        return { text: t.textContent.trim(), left: r.left, right: r.right };
      })
    };
  });
}

async function stackGutter(browser) {
  const errors = [];
  for (const width of [1200, 390]) {
    const ctx = await context(browser, width, "de");
    const page = await ctx.newPage();
    await open(page, "/portfolio?level=category");
    await page.waitForSelector("#stack-figure-chart .chart-plot__value");
    await eachFont(page, async (font) => {
      await page.evaluate(() => new Promise((resolve) => requestAnimationFrame(() => resolve())));
      const m = await measureStack(page);
      const label = width + " px in " + font.name + ": ";
      console.error(label + JSON.stringify(m));
      if (m.labels.length < 2) errors.push(label + "fewer than two axis values");
      for (const l of m.labels) {
        if (l.right > m.plotLeft + 0.5) errors.push(label + "„" + l.text + "“ reaches into the plot");
        if (l.left < m.chartLeft - 0.5) errors.push(label + "„" + l.text + "“ leaves the chart");
      }
      if (width === 390) {
        const rows = await measureContributionRows(page);
        errors.push(...contributionRowsErrors(rows).map((error) => label + error));
        console.error(label + JSON.stringify(rows));
      }
    });
    await leave(ctx);
  }
  if (errors.length > 0) throw new Error(errors.join("; "));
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

// The sort controls in the heads of the section's flat list: each one's own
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
  await page.click("#allocation-disclosure > summary");
  await page.click("[data-role='toggle-all-categories']");
  await page.waitForSelector("tr[data-role='allocation-position']", { state: "attached" });
  await settle(page);
  const open = await page.$eval("#allocation-disclosure", (details) => details.open);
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

async function allocationTab(browser) {
  const ctx = await context(browser, 390, "de");
  const page = await ctx.newPage();
  await open(page, "/portfolio?tab=allocation");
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
  // The same page on a desk, where another block of the stylesheet applies.
  await resize(page, 1200);
  errors.push(...(await switchFocus(page)).map((finding) => "at 1200 px " + finding));

  await resize(page, 390);
  await open(page, "/portfolio?tab=allocation&alloc=positions");
  await page.waitForSelector("[data-role='flat-positions']", { state: "attached" });
  errors.push(...sortHeadErrors(await measureSortHeads(page)));
  await leave(ctx);
  if (errors.length > 0) throw new Error(errors.join("; "));
}

// Clicks a period token and waits until the stack shows that period's
// chart: the token pressed, the chart drawn and no skeleton left. Answers
// whether a stack skeleton appeared at any moment in between, as a
// MutationObserver installed before the click saw it.
async function switchTo(page, period) {
  await page.evaluate(() => {
    window.__stackSkeletonSeen = false;
    if (window.__stackSkeletonWatch) window.__stackSkeletonWatch.disconnect();
    window.__stackSkeletonWatch = new MutationObserver(() => {
      if (document.querySelector("[data-role='stack-skeleton']")) window.__stackSkeletonSeen = true;
    });
    window.__stackSkeletonWatch.observe(document.body, { childList: true, subtree: true });
  });
  await page.click("[data-role='period-tokens'] button[phx-value-period='" + period + "']");
  await page.waitForFunction(
    (p) =>
      document.querySelector("[data-role='period-tokens'] button[aria-pressed='true']")?.getAttribute("phx-value-period") === p &&
      document.querySelector("#performance-figure-stack svg") !== null &&
      document.querySelector("[data-role='stack-skeleton']") === null,
    period,
    { timeout: 30000 }
  );
  await settle(page);
  return page.evaluate(() => window.__stackSkeletonSeen);
}

async function warmSwitch(browser) {
  const ctx = await context(browser, 1200, "de");
  const page = await ctx.newPage();
  await open(page, "/portfolio?level=category&period=1y");
  await page.waitForSelector("#performance-figure-stack svg");
  const errors = [];
  // 3 years is not remembered yet: the skeleton shows while it walks.
  if (!(await switchTo(page, "3y"))) errors.push("a cold switch to 3y showed no skeleton (the walk was not watched)");
  // Both periods are remembered now.
  if (await switchTo(page, "1y")) errors.push("a warm switch to 1y showed the skeleton");
  if (await switchTo(page, "3y")) errors.push("a warm switch to 3y showed the skeleton");
  await leave(ctx);
  if (errors.length > 0) throw new Error(errors.join("; "));
}

const QUALITY = "#portfolio-data-quality";
const SYNC = QUALITY + " button[phx-click='sync_rates']";

// The clamped notes in view: the lines each shows and holds, whether what it
// holds beyond them is drawn below its box, its "more" button, and whether
// what fixes it stands in view under the text.
function measureNotes(page) {
  return page.evaluate(() =>
    Array.from(document.querySelectorAll(".data-note--clamped"))
      .filter((note) => note.getClientRects().length > 0)
      .map((note) => {
        const text = note.querySelector(".data-note__text");
        const more = note.querySelector(".data-note__more");
        const actions = note.querySelector(".data-note__actions");
        const line = parseFloat(getComputedStyle(text).lineHeight);
        const shown = more.getClientRects().length > 0;
        return {
          id: note.id,
          lines: Math.round(text.clientHeight / line),
          whole: Math.round(text.scrollHeight / line),
          spills: text.scrollHeight > text.clientHeight && getComputedStyle(text).overflowY === "visible",
          more: shown && more.textContent.trim(),
          expanded: more.getAttribute("aria-expanded"),
          inks: [getComputedStyle(note).color, getComputedStyle(more).color],
          remedy:
            !actions ||
            (actions.getBoundingClientRect().top >= text.getBoundingClientRect().bottom &&
              actions.getBoundingClientRect().bottom <= note.getBoundingClientRect().bottom)
        };
      })
  );
}

// The folded notes' line: what its toggle reads, and whether it stands on its
// severity's ground without the browser's own marker.
function measureFold(page) {
  return page.$eval(QUALITY + " .data-note-group", (group) => {
    const summary = group.querySelector("summary");
    const toggle = summary.querySelector(".data-note-group__toggle");
    const show = toggle.querySelector(".data-note-group__show");
    const after = getComputedStyle(toggle, "::after").content;
    const probe = document.createElement("span");
    const attention = group.classList.contains("data-note-group--attention");
    probe.style.backgroundColor = attention ? "var(--color-warning-soft)" : "var(--color-bg-muted)";
    document.body.appendChild(probe);
    const ground = getComputedStyle(probe).backgroundColor;
    probe.remove();
    return {
      reads: (show.getClientRects().length > 0 ? show.textContent.trim() : "") + (after === "none" ? "" : after.replace(/"/g, "")),
      ground: getComputedStyle(group).backgroundColor === ground,
      marker: getComputedStyle(summary).listStyleType
    };
  });
}

// Each note against its limit: what is longer is cut there and says "more",
// what is not is whole and says nothing.
function expectNotes(errors, label, notes, limit) {
  if (notes.length === 0) errors.push(label + "no clamped note in view");
  for (const note of notes) {
    const at = label + note.id + " ";
    const cut = note.whole > limit;
    if (note.lines !== Math.min(note.whole, limit)) errors.push(at + "shows " + note.lines + " of " + note.whole + " lines");
    if (note.spills) errors.push(at + "draws its other lines over what stands below");
    if (note.more !== (cut && "more")) errors.push(at + (cut ? "is cut and says " + note.more : "is whole and says " + note.more));
    if (cut && note.inks[0] !== note.inks[1]) errors.push(at + "says more in " + note.inks[1] + ", not in its ink " + note.inks[0]);
    if (!note.remedy) errors.push(at + "hides what fixes it");
  }
}

// The page asks the test's provider, which moves the rate it stores.
async function syncRates(page) {
  await page.click(SYNC);
  await page.waitForSelector("[data-role='fx-sync-result']");
  await settle(page);
}

async function noteClamp(browser) {
  const errors = [];
  for (const [width, limit] of [
    [1200, 2],
    [390, 3]
  ]) {
    const ctx = await context(browser, width, "en");
    const page = await ctx.newPage();
    await open(page, "/portfolio");
    const label = width + " px: ";
    // A folded note has no box until its fold opens; it is measured then.
    const closed = await measureFold(page);
    await page.click(QUALITY + " .data-note-group > summary");
    await settle(page);
    const fold = await measureFold(page);
    if (closed.reads !== "Show details" || fold.reads !== "Hide details") errors.push(label + "the fold reads " + closed.reads + ", open " + fold.reads);
    if (!fold.ground || fold.marker !== "none") errors.push(label + "the fold is drawn as " + JSON.stringify(fold));
    const notes = await measureNotes(page);
    console.error(label + JSON.stringify(notes));
    expectNotes(errors, label, notes, limit);
    if (width === 1200 && notes.every((note) => note.whole > limit)) errors.push(label + "every note is cut");

    // A note that is wrong at rest has no button to try, or the wrong one.
    if (errors.length > 0) break;

    const cut = notes.find((note) => note.whole > limit);
    if (!cut) {
      errors.push(label + "no note is cut");
    } else {
      const toggle = async () => {
        await page.click("#" + cut.id + " .data-note__more");
        await settle(page);
        return (await measureNotes(page)).find((note) => note.id === cut.id);
      };
      const open = await toggle();
      if (open.lines <= limit || open.lines !== open.whole || open.more !== "less" || open.expanded !== "true") errors.push(label + "more shows " + JSON.stringify(open));
      const shut = await toggle();
      if (shut.lines !== limit || shut.more !== "more" || shut.expanded !== "false") errors.push(label + "less shows " + JSON.stringify(shut));
    }

    if (width === 1200) {
      // The box narrows without a reload: what no longer fits says so.
      await resize(page, 700);
      await settle(page);
      const narrow = await measureNotes(page);
      expectNotes(errors, "narrowed to 700 px: ", narrow, limit);
      if (narrow.filter((note) => note.more).length <= notes.filter((note) => note.more).length) errors.push("no further note is cut at 700 px");

      // The server redraws an open note (its button says how the sync went):
      // it stays open.
      const holder = await page.$eval(SYNC, (el) => el.closest(".data-note").id);
      await resize(page, 420);
      await settle(page);
      await page.click("#" + holder + " .data-note__more");
      await syncRates(page);
      const after = (await measureNotes(page)).find((note) => note.id === holder);
      if (!after || after.more !== "less" || after.lines !== after.whole) errors.push("the open note is redrawn as " + JSON.stringify(after));
    }
    await leave(ctx);
  }
  if (errors.length > 0) throw new Error(errors.slice(0, 12).join("; "));
}

const TOTAL = "#count-kpi-total";

function amount(text) {
  return parseFloat(text.replace(/[^0-9.-]/g, ""));
}

async function countUp(browser) {
  const errors = [];
  for (const motion of ["no-preference", "reduce"]) {
    const ctx = await context(browser, 1200, "en", { reducedMotion: motion });
    const page = await ctx.newPage();
    // Every figure the total ever shows, from its first frame on: whether the
    // slot then says it is counting, the ink the figure stands in, and the
    // width of the bar beneath it, null without one.
    await page.addInitScript((total) => {
      window.__shown = [];
      window.__counted = 0;
      const note = () => {
        const digits = document.querySelector(total + " [data-count-digits]");
        const text = digits && digits.textContent;
        const last = window.__shown[window.__shown.length - 1];
        if (!text || (last && last.text === text)) return;
        const bar = document.querySelector(total + " .count-up__bar:not(.is-done)");
        window.__shown.push({
          text,
          busy: digits.parentElement.getAttribute("aria-busy") === "true",
          ink: getComputedStyle(digits).color,
          bar: bar && bar.getBoundingClientRect().width
        });
        window.__counted = performance.now();
      };
      new MutationObserver(note).observe(document, { subtree: true, childList: true, characterData: true });
    }, TOTAL);
    await open(page, "/portfolio");
    await page.waitForSelector(TOTAL);
    const shown = () => page.evaluate(() => window.__shown);
    const received = () => page.$eval(TOTAL, (el) => parseFloat(el.getAttribute("data-count-to")));

    const label = "motion " + motion + ": ";
    const first = await shown();
    const from = await received();
    if (first.length !== 1 || Math.abs(amount(first[0].text) - from) > 0.005) errors.push(label + "the first total was drawn as " + first.slice(0, 4).map((at) => at.text).join(", "));

    await syncRates(page);
    // The count is over once the digits have stood still for a second.
    await page.waitForFunction(
      ([total, old]) => parseFloat(document.querySelector(total).getAttribute("data-count-to")) !== old && performance.now() - window.__counted > 1000,
      [TOTAL, from]
    );
    const to = await received();
    const counted = (await shown()).slice(1).map((at) => ({ ...at, value: amount(at.text) }));
    console.error(label + JSON.stringify({ from, to, frames: counted.length }));
    const end = counted[counted.length - 1];
    if (Math.abs(end.value - to) > 0.005) errors.push(label + "the count ended at " + end.value + ", not at " + to);
    // The server's digits stand for the frame before the first counted one.
    const between = counted.filter(({ value }) => Math.abs(value - to) > 0.005);
    if (motion === "reduce" && between.length > 0) errors.push(label + "the total counted through " + between.length + " figures");
    if (motion !== "reduce" && between.length < 3) errors.push(label + "the total did not count");
    const [low, high] = [Math.min(from, to) - 0.005, Math.max(from, to) + 0.005];
    for (const { value } of between) if (value < low || value > high) errors.push(label + value + " is no figure between " + from + " and " + to);

    // A passing figure looks it: muted, over a bar that grows. A page drawn
    // anew while it counts takes the hook's marks off the slot, `aria-busy`
    // among them, so the figures judged are those of the slot's own count.
    const [full, muted] = [first[0].ink, await token(page, "--color-text-muted")];
    if (full === muted) errors.push(label + "the first total is muted");
    const settling = between.filter(({ busy }) => busy);
    if (motion !== "reduce" && settling.length === 0) errors.push(label + "no passing figure says that it is one");
    settling.forEach(({ text, ink, bar }, i) => {
      if (ink !== muted) errors.push(label + text + " stands in " + ink + " while it counts, not muted");
      if (!(bar >= 8) || (i > 0 && bar < settling[i - 1].bar)) errors.push(label + text + " stands over a bar of " + bar + " px");
    });
    const left = await page.$eval(TOTAL, (el) => ({ ink: getComputedStyle(el.querySelector("[data-count-digits]")).color, bars: el.querySelectorAll(".count-up__bar").length }));
    if (left.ink !== full || left.bars !== 0) errors.push(label + "the final figure is left as " + JSON.stringify(left));
    await leave(ctx);
  }
  if (errors.length > 0) throw new Error(errors.slice(0, 12).join("; "));
}

const CASES = {
  holdings,
  stack_gutter: stackGutter,
  allocation_tab: allocationTab,
  warm_switch: warmSwitch,
  note_clamp: noteClamp,
  count_up: countUp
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
