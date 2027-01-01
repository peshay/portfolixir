// The accounts table in a real Chromium, driven by
// test/browser/accounts_table_test.exs, which boots the endpoint, seeds a
// small world and passes, as JSON in the only argument, {base_url, locales,
// wealth, long_term}: the language cookies and the colours of the scope and
// of one tag. LiveViewTest applies no CSS, so what a width, a pointer and a
// rule of the stylesheet make of the page is read here.
//
// The page is opened twice, in German, whose words are the longer ones: at a
// desktop's width, where the table is drawn at the widths that decide, and on
// a phone. Prints one JSON object on stdout: per case what breaks it, [] each
// when all hold; the exit status is 0 either way unless the browser itself
// fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { walk, token } = require("./walk");

const args = JSON.parse(process.argv[2]);
const found = { layout: [], picker: [], chips: [], rates: [] };
const { context, open, step } = walk(args, found);

// The last account's bucket cell: nothing of the table stands under its picker.
const LAST = "#accounts-table tbody:last-of-type .bucket-chip-group";

// What the readings below share, put into the page.
function reading() {
  const box = (el) => el.getBoundingClientRect();
  const all = (selector, root = document) => [...root.querySelectorAll(selector)];
  const text = (el) => el.textContent.replace(/\s+/g, " ").trim() || el.getAttribute("aria-label");
  // A part clipped to one pixel, as the hidden head is, is not in view.
  const shown = (el) => el.getClientRects().length > 0 && box(el).width > 1 && box(el).height > 1;
  const words = (el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return [...range.getClientRects()].filter((r) => r.width > 0 && r.height > 0);
  };
  // Boxes on one line share its middle.
  const lines = (el) => {
    let count = 0;
    let bottom = -Infinity;
    for (const r of words(el).sort((a, b) => a.top - b.top)) {
      if ((r.top + r.bottom) / 2 < bottom) continue;
      count += 1;
      bottom = r.bottom;
    }
    return count;
  };
  // [red, green, blue, alpha] of a computed colour, mixed ones included.
  const colour = (css) => {
    const [r, g, b, a = 1] = css.match(/[\d.]+/g).map(Number);
    return css.startsWith("color(") ? [r * 255, g * 255, b * 255, a] : [r, g, b, a];
  };
  const sameInk = (a, b) => colour(a).slice(0, 3).every((part, i) => Math.abs(part - colour(b)[i]) < 1.5);
  window.read = { box, all, text, shown, words, lines, colour, sameInk };
}

// Draws the table's wrapper `width` px wide inside, or as the page has it.
// It is a rule and no attribute, which the page's next patch would take back.
function drawAt(page, width) {
  return page.evaluate((width) => {
    const own = document.getElementById("walk-width");
    const style = own || document.head.appendChild(Object.assign(document.createElement("style"), { id: "walk-width" }));
    style.textContent =
      width === null ? "" : ".data-table-wrapper:has(> .accounts-table) { box-sizing: content-box; width: " + width + "px; }";
  }, width);
}

// Files, for each font, what `read` answers in the page; it is given `asked`
// and whether the font is the page's `own`.
async function inEachFont(page, report, label, read, asked = {}) {
  await eachFont(page, async (font) => {
    const findings = await page.evaluate(read, { ...asked, own: font.stack === null });
    for (const finding of findings) report(label + " in " + font.name + ", " + finding);
  });
}

// --- The exchange rates -----------------------------------------------------

// Every cell of the rates' table stands in its frame, no word past its cell.
function readRates() {
  const { box, all, text, shown, words } = window.read;
  const table = document.querySelector("#exchange-rates table");
  const frame = box(table.parentElement);
  const findings = all("[data-role='rates-gap']", table).some(shown) ? [] : ["no currency has a booking before its rates"];
  const under = frame.top - box(document.querySelector("#exchange-rates .section-head")).bottom;
  if (under > 28.5) findings.push("the table stands " + under.toFixed(0) + " px under the heading");
  for (const cell of all("th, td", table)) {
    const right = Math.max(...words(cell).map((r) => r.right));
    const past = right - Math.min(box(cell).right, frame.right);
    if (past > 0.5) findings.push("„" + text(cell) + "“ is cut by " + past.toFixed(1) + " px");
  }
  return findings;
}

// --- A table or cards ------------------------------------------------------

function readCards({ muted }) {
  const { box, all, text, shown, words } = window.read;
  const findings = [];
  const say = (finding) => findings.push(finding);
  const table = document.querySelector("#accounts-table");
  const frame = box(table.parentElement);

  if (shown(table.tHead)) say("the head is in view");
  if (all(".metric-tooltip", table.tHead).some(shown)) say("a tip of the hidden head is still there");

  for (const row of all("tbody tr", table)) {
    const name = row.querySelector(".cell-name");
    const label = "„" + text(name) + "“: ";
    const [n, menu] = [box(name), box(row.querySelector(".row-actions button"))];
    const middle = (menu.top + menu.bottom) / 2;
    if (middle < n.top || middle > n.bottom) say(label + "its menu is not on the name's line");
    if (frame.right - menu.right > 12) say(label + "its menu is not at the row's end");
    if (words(name).some((r) => r.right > menu.left)) say(label + "the name runs under its menu");
    for (const cell of row.cells) {
      if (cell === name || cell.matches(".row-actions") || !shown(cell)) continue;
      if (box(cell).top < n.bottom - 0.5) say(label + "its " + cell.classList[0] + " does not stand under the name");
    }
  }

  const edge = Math.min(frame.right, document.documentElement.clientWidth) + 0.5;
  for (const part of all("button, select, summary, .bucket-chip, .cash-balance__amount", table).filter(shown)) {
    if (box(part).left < frame.left - 0.5 || box(part).right > edge) say("„" + text(part) + "“ is cut off");
  }

  for (const selector of [".liquidity-role-field__label", ".bucket-chip-group__label"]) {
    const labels = all(selector, table);
    if (labels.length < 3 || !labels.every(shown)) say(selector + " does not name its value on every card");
    for (const label of labels.filter(shown)) {
      const s = getComputedStyle(label);
      if (s.fontSize !== "11px" || s.fontWeight !== "600" || s.color !== muted) {
        say(selector + " is drawn at " + s.fontSize + ", " + s.fontWeight + ", " + s.color);
      }
      const tip = label.parentElement.querySelector(".accounts-term-info--phone summary");
      if (!shown(tip)) say(selector + " has no tip");
      else if (box(tip).top > box(label).bottom || box(tip).bottom < box(label).top) say(selector + "'s tip is not beside it");
    }
  }
  return findings;
}

function readTable({ own }) {
  const { box, all, text, shown, words, lines, colour } = window.read;
  const findings = [];
  const say = (finding) => findings.push(finding);
  const table = document.querySelector("#accounts-table");
  const frame = box(table.parentElement);

  if (!shown(table.tHead)) say("the head is not in view");
  if (all(".metric-tooltip", table.tHead).filter(shown).length !== 2) say("the head's two tips are not in view");
  if (all(".liquidity-role-field__label, .bucket-chip-group__label, .accounts-term-info--phone", table).some(shown)) {
    say("a row repeats what the head says");
  }

  // The width that decides was measured in the page's own font. In a wider one
  // the table may reach into the page's gutter, never past the page.
  const edge = own ? frame.right : box(document.querySelector(".workspace-page")).right;
  if (box(table).right > edge + 0.5) say("the table reaches " + (box(table).right - edge).toFixed(1) + " px too far");
  for (const part of all("button, select, .bucket-chip, .cash-balance__amount", table).filter(shown)) {
    if (box(part).right > edge + 0.5) say("„" + text(part) + "“ is cut off");
  }

  for (const part of all(".cash-balance__amount, .cash-balance__action", table)) {
    if (lines(part) !== 1) say("„" + text(part) + "“ stands on " + lines(part) + " lines");
  }
  const names = all("tbody .cell-name", table);
  if (box(names[0]).width < 215.5) say("the names' column is " + box(names[0]).width.toFixed(1) + " px wide");
  if (names.every((cell) => lines(cell) < 2)) say("no name is long enough to break");
  for (const cell of names) {
    if (words(cell).some((r) => r.right > box(cell).right)) say("„" + text(cell) + "“ leaves its column");
  }

  all("tbody", table).forEach((band, i) =>
    [...band.rows].forEach((row, j) => {
      for (const cell of row.cells) {
        const s = getComputedStyle(cell);
        const at = "band " + (i + 1) + ", row " + (j + 1) + ", " + (cell.classList[0] || "a cell") + ": ";
        if (colour(s.backgroundColor)[3] !== 0) say(at + "a ground of its own");
        const drawn = ["Top", "Right", "Bottom", "Left"].filter((side) => parseFloat(s["border" + side + "Width"]) > 0).join();
        const wanted = i > 0 && j === 0 ? "Top" : "";
        if (drawn !== wanted) say(at + "a line at „" + drawn + "“, not „" + wanted + "“");
      }
    })
  );

  for (const band of all("tbody:not(.account-pair--lone)", table)) {
    const [depot, cash] = [...band.rows].map((row) => row.querySelector(".cell-name"));
    const corner = getComputedStyle(cash, "::before");
    const sides = [corner.borderLeftWidth, corner.borderBottomWidth].map(parseFloat);
    if (corner.content === "none" || !(parseFloat(corner.width) > 0) || sides.some((side) => side === 0)) say("no corner joins „" + text(cash) + "“ to its depot");
    if (words(cash)[0].left < words(depot)[0].left + 8) say("„" + text(cash) + "“ is not indented under its depot");
  }
  return findings;
}

// Every part of the table with its box, told from the table's own corner.
function places() {
  const { box } = window.read;
  const frame = box(document.querySelector("#accounts-table").parentElement);
  return [...document.querySelectorAll("#accounts-table, #accounts-table *")].map((el) => {
    const { left, top, width, height } = box(el);
    // A part that is not drawn has no place.
    const place = el.getClientRects().length === 0 ? ["nowhere"] : [left - frame.left, top - frame.top, width, height].map((px) => px.toFixed(1));
    return [el.tagName.toLowerCase(), ...el.classList].join(".") + " " + place.join(" ");
  });
}

async function layout(page, report) {
  const muted = await token(page, "--color-text-muted");
  await inEachFont(page, report, "a window of 1200 px", readTable);

  // The window whose sidebar leaves the table about the width that decides.
  await page.setViewportSize({ width: 1116, height: 900 });
  await drawAt(page, 839);
  await inEachFont(page, report, "839 px", readCards, { muted });
  await drawAt(page, 840);
  await inEachFont(page, report, "840 px", readTable);

  // One width of the table is drawn one way in every window that has room for
  // it, the cards down to 320 px. The one rule that asks for the window's
  // width is the line under an amount, which breaks in a window under 1200 px,
  // so two windows on one side of it are held against each other.
  await page.click(LAST + " .bucket-chip-add");
  await page.waitForSelector(LAST + " > .bucket-picker");
  for (const [width, one, other] of [[839, 1116, 320], [840, 1116, 900], [839, 1200, 1920], [840, 1200, 1920]]) {
    await drawAt(page, width);
    const drawn = [];
    for (const window of [one, other]) {
      await page.setViewportSize({ width: window, height: 900 });
      drawn.push(await page.evaluate(places));
    }
    const moved = drawn[0].flatMap((part, i) => (part === drawn[1][i] ? [] : [part + " becomes " + drawn[1][i]]));
    if (moved.length > 0) report(width + " px, a window of " + other + " px after one of " + one + ": " + moved.length + " parts move, first " + moved[0]);
  }

  await page.setViewportSize({ width: 620, height: 900 });
  const table = await page.evaluate(() => window.read.shown(document.querySelector("#accounts-table thead")));
  if (!table) report("840 px of table are cards in a narrow window");
  await page.setViewportSize({ width: 1200, height: 900 });
  await drawAt(page, null);
  await page.click(LAST + " .bucket-chip-add");
  await page.waitForSelector(LAST + " > .bucket-picker", { state: "detached" });
}

// --- The bucket picker -----------------------------------------------------

function rowTops(page) {
  return page.$$eval("#accounts-table tr", (rows) => rows.map((row) => row.getBoundingClientRect().top));
}

function readPicker({ last }) {
  const { box } = window.read;
  const findings = [];
  const say = (finding) => findings.push(finding);
  const group = document.querySelector(last);
  const el = group.querySelector(":scope > .bucket-picker");
  const picker = box(el);
  const past = picker.right - box(document.querySelector(".workspace-page")).right;
  if (past > 0) say("it ends " + past.toFixed(1) + " px past the page");
  if (picker.width < 260) say("it is " + picker.width.toFixed(1) + " px wide");
  const below = picker.top - box(group.querySelector(".bucket-chip-add")).bottom;
  if (below < 0 || picker.top - box(group).bottom > 8) say("it does not open under its +");
  if (picker.bottom <= box(document.querySelector("#accounts-table").parentElement).bottom) say("it does not reach past the table's end");
  for (const [x, y] of [
    [picker.left + 4, picker.top + 4],
    [picker.right - 4, picker.top + 4],
    [picker.left + 4, picker.bottom - 4],
    [picker.right - 4, picker.bottom - 4]
  ]) {
    if (!el.contains(document.elementFromPoint(x, y))) say("it is cut or covered at " + x.toFixed() + ", " + y.toFixed());
  }
  return findings;
}

function readCardPicker({ last }) {
  const { box } = window.read;
  const group = document.querySelector(last);
  const picker = box(group.querySelector(":scope > .bucket-picker"));
  const findings = [];
  if (Math.abs(picker.width - box(group).width) > 1) findings.push("it is " + picker.width.toFixed() + " of its cell's " + box(group).width.toFixed() + " px wide");
  if (picker.bottom > box(group).bottom + 0.5) findings.push("it does not stand in its row");
  return findings;
}

async function picker(page, report) {
  for (const width of [1116, 1200]) {
    await page.setViewportSize({ width, height: 900 });
    const before = await rowTops(page);
    await page.click(LAST + " .bucket-chip-add");
    await page.waitForSelector(LAST + " > .bucket-picker");
    await settle(page);
    if (!(await page.isVisible("#accounts-table thead th"))) report(width + " px of window: the accounts are cards");
    if (String(await rowTops(page)) !== String(before)) report(width + " px of window: a row moved");
    await inEachFont(page, report, width + " px of window", readPicker, { last: LAST });
    if (width === 1200) {
      await drawAt(page, 839);
      await inEachFont(page, report, "in a card", readCardPicker, { last: LAST });
      await drawAt(page, null);
    }
    await page.click(LAST + " .bucket-chip-add");
    await page.waitForSelector(LAST + " > .bucket-picker", { state: "detached" });
  }
}

// --- The chips -------------------------------------------------------------

function readCrosses({ size }) {
  const { box, all, text } = window.read;
  const findings = [];
  const chips = all("#accounts-table .bucket-chip:has(> .bucket-chip__remove)");
  if (chips.length !== 4) findings.push(chips.length + " chips");
  for (const chip of chips) {
    const say = (finding) => findings.push("„" + text(chip.querySelector(".bucket-chip__name")) + "“: " + finding);
    const el = chip.querySelector(".bucket-chip__remove");
    const [c, cross, s] = [box(chip), box(el), getComputedStyle(el)];
    if (Math.abs(cross.width - size) > 0.5 || Math.abs(cross.height - size) > 0.5) say("its × is " + cross.width + " × " + cross.height + " px");
    const gaps = [cross.top - c.top, c.right - cross.right, c.bottom - cross.bottom];
    if (gaps.some((gap) => gap < 0 || gap > 1.5)) say("its × stands " + gaps.map((g) => g.toFixed(1)).join(", ") + " px inside the pill");
    if (s.boxShadow !== "none") say("its × casts a shadow");
    const corners = [s.borderTopLeftRadius, s.borderBottomLeftRadius, s.borderTopRightRadius, s.borderBottomRightRadius].map(parseFloat);
    if (corners[0] !== 0 || corners[1] !== 0 || corners[2] < size / 2 || corners[3] < size / 2) say("the corners of its × are " + corners.join(", "));
    if (size > 22) continue;
    const plain = chip.cloneNode(true);
    plain.querySelector(".bucket-chip__remove").remove();
    chip.after(plain);
    const height = box(plain).height;
    plain.remove();
    if (Math.abs(c.height - height) > 0.5) say("it is " + c.height.toFixed(1) + " px high, " + height.toFixed(1) + " without its ×");
  }
  return findings;
}

function readKinds({ wealth, longTerm, accent, ink }) {
  const { box, all, colour, sameInk, lines } = window.read;
  const findings = [];
  const chip = (name) => all("#accounts-table .bucket-chip").find((el) => el.title.startsWith(name));
  const rgb = (hex) => "rgb(" + [1, 3, 5].map((at) => parseInt(hex.slice(at, at + 2), 16)).join(", ") + ")";

  const scope = getComputedStyle(chip("Wealth"));
  if (!sameInk(scope.backgroundColor, rgb(wealth)) || colour(scope.backgroundColor)[3] !== 1) findings.push("the scope is not filled in its colour: " + scope.backgroundColor);
  if (!sameInk(scope.color, "rgb(255, 255, 255)")) findings.push("the scope's words are " + scope.color);

  for (const [name, own] of [["Langfristig", rgb(longTerm)], ["Sparplan", accent]]) {
    const tag = getComputedStyle(chip(name));
    if (!sameInk(tag.borderTopColor, own) || !(parseFloat(tag.borderTopWidth) > 0)) findings.push("„" + name + "“ is not outlined in " + own + ": " + tag.borderTopColor);
    if (!sameInk(tag.backgroundColor, own) || colour(tag.backgroundColor)[3] > 0.3) findings.push("„" + name + "“ has the ground " + tag.backgroundColor);
    if (tag.color !== ink) findings.push("„" + name + "“ has the words " + tag.color);
  }

  const cut = (name) => {
    const el = chip(name).querySelector(".bucket-chip__name");
    return { cut: el.scrollWidth > el.clientWidth, dots: getComputedStyle(el).textOverflow, lines: lines(el), width: box(el).width };
  };
  const long = cut("PP Import");
  if (!long.cut || long.dots !== "ellipsis" || long.lines !== 1) findings.push("a long name is not cut with an ellipsis: " + JSON.stringify(long));
  if (cut("Langfristig").cut) findings.push("a name of eleven characters is cut");
  return findings;
}

async function kinds(page, report) {
  const colours = {
    wealth: args.wealth,
    longTerm: args.long_term,
    accent: await token(page, "--color-accent"),
    ink: await token(page, "--color-text")
  };
  await inEachFont(page, report, "the desktop", readKinds, colours);
}

(async () => {
  const browser = await launchChromium();
  try {
    for (const width of [1200, 390]) {
      const ctx = await context(browser, width, "de");
      await ctx.addInitScript(reading);
      const page = await ctx.newPage();
      await open(page, "/portfolios");
      if (width === 1200) {
        await step("layout", "desktop", (report) => layout(page, report));
        await step("picker", "desktop", (report) => picker(page, report));
        await step("chips", "desktop", (report) => kinds(page, report));
        await step("chips", "mouse", (report) => inEachFont(page, report, "the ×", readCrosses, { size: 22 }));
      } else {
        const muted = await token(page, "--color-text-muted");
        await step("rates", "phone", (report) => inEachFont(page, report, "390 px", readRates));
        await step("layout", "phone", (report) => inEachFont(page, report, "390 px", readCards, { muted }));
        await step("chips", "finger", (report) => inEachFont(page, report, "the ×", readCrosses, { size: 44 }));
      }
      await leave(ctx);
    }
    process.stdout.write(JSON.stringify(found) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
