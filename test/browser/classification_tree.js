// A classification's page in a real Chromium, driven by
// test/browser/classification_tree_test.exs, which boots the endpoint, seeds a
// synthetic tree with a plan and passes the base URL, the signed language
// cookies and the ids it needs as JSON in the only argument. LiveViewTest
// applies no stylesheet and runs no client script, so where the tree's figures
// stand and where the focus lands is read here.
//
// One page, loaded once in German, whose words are the longer ones, and made
// narrower on the way. Prints one JSON object on stdout: per question what
// breaks it, [] each when all hold; the exit status is 0 either way unless the
// browser itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, leave } = require("./settle");
const { eachFont } = require("./fonts");
const { walk, token } = require("./walk");

const args = JSON.parse(process.argv[2]);
const found = { columns: [], names: [], notes: [], securities: [], checkbox: [], focus: [] };
const { context, open, step } = walk(args, found);
const RESULT = "#classifications-result";

// Gives the page what the questions share: a node's box, the box of its drawn
// text, and on how many lines that text stands.
function readers() {
  const all = (selector, root = document) => Array.from(root.querySelectorAll(selector));
  const shown = (el) => el.getClientRects().length > 0;
  const box = (el) => el.getBoundingClientRect();
  const rects = (el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return Array.from(range.getClientRects()).filter((r) => r.width > 0 && r.height > 0);
  };
  const text = (el) => {
    const drawn = rects(el);
    return {
      left: Math.min(...drawn.map((r) => r.left)),
      right: Math.max(...drawn.map((r) => r.right)),
      top: Math.min(...drawn.map((r) => r.top)),
      bottom: Math.max(...drawn.map((r) => r.bottom))
    };
  };
  const lines = (el) => new Set(rects(el).map((r) => Math.round(r.bottom))).size;
  const said = (el) => "„" + el.textContent.trim().replace(/\s+/g, " ") + "“";
  window.read = { all, shown, box, text, lines, said };
}

// The rows of the tree as they are drawn: a category's figures end where their
// column does, under the head that names it, whole and on one line, and its two
// buttons stand beside its name. A category in another one stands in a card of
// its own, whose edge takes 7 px a level.
function columns(page) {
  return page.evaluate(() => {
    const { all, shown, box, text, lines, said } = window.read;
    const findings = [];
    const heads = all(".tree-head__num");
    const rows = all(".cat-summary").filter(shown);
    if (rows.length < 4) return ["only " + rows.length + " rows are drawn"];
    for (const row of rows) {
      const name = said(row.querySelector(".cat-name__text")) + ": ";
      const card = row.closest(".cat-node");
      const inset = card.parentElement.closest(".cat-node") ? 7.4 : 0;
      ["cat-positions", "cat-value", "cat-invested", "cat-result"].forEach((kind, place) => {
        const [cell, head] = [row.querySelector("." + kind), heads[place]];
        if (shown(cell) !== shown(head)) findings.push(name + kind + " and its head are not drawn together");
        if (!shown(cell) || !shown(head)) return;
        const off = box(cell).right + inset - box(head).right;
        if (Math.abs(off) > 2) findings.push(name + kind + " ends " + off.toFixed(1) + " px from the column „" + head.textContent + "“");
        for (const part of cell.children.length > 0 ? cell.children : [cell]) {
          const short = box(cell).right - text(part).right;
          if (Math.abs(short) > 1) findings.push(name + said(part) + " ends " + short.toFixed(1) + " px before its column does");
          if (lines(part) !== 1) findings.push(name + said(part) + " stands on " + lines(part) + " lines");
        }
        if (cell.scrollWidth > cell.clientWidth + 1) findings.push(name + said(cell) + " is wider than its column");
      });
      const label = box(row.querySelector(".cat-name__text"));
      for (const button of row.querySelectorAll(".cat-actions button")) {
        const at = box(button);
        if (!shown(button) || at.right > Math.min(box(card).right, window.innerWidth)) findings.push(name + "its „" + button.title + "“ leaves the card");
        if (at.top > label.bottom || at.bottom < label.top || at.left < label.right) findings.push(name + "its „" + button.title + "“ is not beside the name");
      }
    }
    return findings;
  });
}

// What a category's name shares its cell with gives way to it: the count of its
// hidden positions drops under it before the name is cut, and the colour keeps
// its size. On a phone the name wraps and is never cut. Each width shows both.
function names(page, phone) {
  return page.evaluate((phone) => {
    const { all, shown, box, lines, said } = window.read;
    const findings = [];
    const seen = { dropped: 0, wrapped: 0 };
    for (const row of all(".cat-summary").filter(shown)) {
      const name = row.querySelector(".cat-name__text");
      const count = row.querySelector(".cat-without-holdings");
      const swatch = box(row.querySelector(".cat-swatch"));
      const under = count && box(count).top >= box(name).bottom - 1;
      if (under) seen.dropped += 1;
      if (lines(name) > 1) seen.wrapped += 1;
      if (name.scrollWidth > name.clientWidth && (phone || (count && !under))) findings.push(said(name) + " is cut");
      if (Math.abs(swatch.width - swatch.height) > 0.5) findings.push(said(name) + ": its colour is squeezed to " + swatch.width.toFixed(1) + " px");
      if (count && box(count).right > box(row).right) findings.push(said(name) + ": " + said(count) + " leaves the row");
    }
    if (seen.dropped === 0) findings.push("no count drops under its name, so nothing is shown to make room");
    if (phone && seen.wrapped === 0) findings.push("no name wraps, so nothing is shown to make room");
    return findings;
  }, phone);
}

// What stands beside the figures is quieter than they are: the count of the
// positions a value or a result leaves out, under its figure, the dash of a
// figure that cannot be computed, and the row of what the plan leaves
// unallocated. The note on the positions left out keeps its distance from the
// line above it.
function notes(page, muted) {
  return page.evaluate((muted) => {
    const { all, shown, box, text, said } = window.read;
    const findings = [];
    const look = (el, wanted) => {
      const style = getComputedStyle(el);
      for (const [name, value] of Object.entries(wanted))
        if (style[name] !== value) findings.push(said(el) + " has " + name + " " + style[name] + ", not " + value);
    };
    const drawn = (selector) => {
      const els = all(selector).filter(shown);
      if (els.length === 0) findings.push("no " + selector + " is drawn");
      return els;
    };
    for (const dash of drawn(".cat-summary .cat-na")) look(dash, { color: muted, fontWeight: "400" });
    for (const gap of drawn(".soll-row--remainder th")) look(gap, { color: muted });
    for (const count of drawn(".cat-result-partial")) {
      const percent = count.parentElement.querySelector("small");
      look(count, { color: muted, fontWeight: "500", fontSize: getComputedStyle(percent).fontSize });
      if (text(count).top < text(percent).bottom - 2) findings.push(said(count) + " does not stand under " + said(percent));
    }
    for (const note of drawn(".cat-value .cell-note")) {
      const figure = Array.from(note.parentElement.childNodes).find((node) => node !== note && node.textContent.trim() !== "");
      const range = document.createRange();
      range.selectNodeContents(figure);
      look(note, { color: muted });
      if (text(note).top < range.getBoundingClientRect().bottom - 2) findings.push(said(note) + " does not stand under its figure");
    }
    for (const note of drawn("[data-role='category-result-excluded']")) {
      const gap = box(note).top - box(document.querySelector(".tree-basis")).bottom;
      if (Math.abs(gap - 8) > 1) findings.push("the note on the positions left out stands " + gap.toFixed(1) + " px under the basis line");
    }
    return findings;
  }, muted);
}

// A security's row: one line on a desktop. On a phone two, the name, which
// wraps, over "TICKER · CCY", and the value over the quantity, which says its
// unit there alone; no row reaches past the list.
function securities(page, phone) {
  return page.evaluate((phone) => {
    const { all, shown, box, text, lines, said } = window.read;
    const findings = [];
    const rows = all(".cat-node:not(.unsorted-node) .dnd-row").filter(shown);
    if (rows.length < 3) return ["only " + rows.length + " securities are drawn"];
    let wrapped = 0;
    for (const row of rows) {
      const part = (name) => row.querySelector(".row-" + name);
      const [name, value, quantity, unit] = ["name", "value", "quantity", "quantity__unit"].map(part);
      const at = said(name) + ": ";
      const list = box(row.parentElement);
      if (box(row).right > list.right + 0.5 || list.right > window.innerWidth) findings.push(at + "its row reaches past the list");
      if (text(value).right > box(row).right + 0.5) findings.push(at + "its value leaves the row");
      if (shown(unit) !== phone) findings.push(at + "its unit is " + (phone ? "hidden" : "drawn"));
      const under = text(quantity).top >= text(value).bottom - 2;
      if (under !== phone) findings.push(at + "its quantity stands " + (under ? "under" : "beside") + " its value");
      if (!phone) continue;
      if (lines(name) > 1) wrapped += 1;
      if (name.scrollWidth > name.clientWidth) findings.push(at + "is cut");
      if (Math.abs(text(quantity).right - text(value).right) > 1) findings.push(at + "its quantity and its value do not end together");
      if (text(part("ticker")).top < text(name).bottom - 2 || text(part("ccy")).top < text(name).bottom - 2) findings.push(at + "its ticker and currency do not stand under the name");
      if (box(part("ccy")).left - text(part("ticker")).right > 8) findings.push(at + "its currency does not follow its ticker");
      if (text(value).left < text(name).right) findings.push(at + "runs into its value");
    }
    if (phone && wrapped === 0) findings.push("no name wraps, so nothing is shown to make room");
    return findings;
  }, phone);
}

// "Current positions only": the box and its words are one control on one line,
// the box small and in the app's colour.
function checkbox(page, accent) {
  return page.evaluate((accent) => {
    const { box, text } = window.read;
    const input = document.querySelector("[data-role='current-only-toggle']");
    const words = text(input.closest("label").querySelector("span"));
    const at = box(input);
    const findings = [];
    if (at.right > words.left || Math.abs((at.top + at.bottom - words.top - words.bottom) / 2) > 2) findings.push("the box does not stand before its words");
    if (Math.abs(at.width - 14) > 0.5 || Math.abs(at.height - 14) > 0.5) findings.push("the box is " + at.width + " x " + at.height + " px");
    if (getComputedStyle(input).accentColor !== accent) findings.push("the box is drawn in " + getComputedStyle(input).accentColor);
    return findings;
  }, accent);
}

// What has the focus: the element named `id`, below the top bar, in the window
// and, where the keyboard brought it there, inside the app's own ring.
async function focused(page, id, accent, report) {
  const seen = await page.evaluate(() => {
    const el = document.activeElement;
    const { top, bottom } = el.getBoundingClientRect();
    const { outlineStyle, outlineWidth, outlineColor } = getComputedStyle(el);
    return {
      id: el.id || el.tagName,
      top,
      bottom,
      bar: document.querySelector(".topbar").getBoundingClientRect().bottom,
      window: window.innerHeight,
      ring: [outlineStyle, outlineWidth, outlineColor].join(" ")
    };
  });
  if (seen.id !== id) return report("the focus is on " + seen.id + ", not on " + id);
  if (seen.top < seen.bar || seen.bottom > seen.window)
    report(id + " stands from " + seen.top.toFixed(0) + " to " + seen.bottom.toFixed(0) + " px, the top bar ends at " + seen.bar.toFixed(0));
  if (accent && seen.ring !== "solid 2px " + accent) report(id + " is drawn with the ring " + seen.ring);
}

// Presses a control with the keyboard, as an operator without a pointer does.
async function press(page, control) {
  await page.focus(control);
  await page.keyboard.press("Enter");
}

async function dismiss(page) {
  await press(page, RESULT + " .inline-result__dismiss");
  await page.waitForSelector(RESULT + " .data-note", { state: "detached" });
  await settle(page);
}

async function run(browser) {
  const page = await (await context(browser, 1200, "de")).newPage();
  await open(page, "/classifications/" + args.classification_id + "?form=plan");
  await page.evaluate(readers);
  const [muted, accent] = [await token(page, "--color-text-muted"), await token(page, "--color-accent")];

  await step("focus", "arriving at the plan", (report) => focused(page, "soll-editor-heading", accent, report));

  for (const summary of await page.$$(".cat-node:not(.unsorted-node) > .cat-summary .cat-name")) await summary.click();
  // At 620 px a security's row has the least room for one line, and nothing
  // else of the tree changes.
  for (const width of [1200, 1024, 620, 390]) {
    await page.setViewportSize({ width, height: width < 600 ? 844 : 900 });
    await settle(page);
    await eachFont(page, async (font) => {
      const at = width + " px in " + font.name;
      const ask = (name, question) => step(name, at, async (report) => (await question()).forEach(report));
      if (width !== 1024) await ask("securities", () => securities(page, width < 600));
      if (width === 620) return;
      await ask("columns", () => columns(page));
      if (width < 1200) await ask("names", () => names(page, width < 600));
      await ask("notes", () => notes(page, muted));
      await ask("checkbox", () => checkbox(page, accent));
    });
  }

  // A refused weight is said in the page's result, the focus with it; dismissed
  // it gives the focus back to the field. A deleted category takes its button
  // along, so the note on it gives the focus to the page's heading.
  await step("focus", "a refused plan at 390 px", async (report) => {
    await page.fill("#soll-weight-" + args.category_id, "150");
    await press(page, "#soll-plan-form button[type=submit]");
    await page.waitForSelector(RESULT + "-alert .data-note");
    await settle(page);
    await focused(page, "classifications-result", accent, report);
    await dismiss(page);
    await focused(page, "soll-weight-" + args.category_id, null, report);
  });
  await step("focus", "a deleted category at 390 px", async (report) => {
    await press(page, "button[phx-click='ask_delete_category'][phx-value-id='" + args.emptied_id + "']");
    await page.waitForSelector("#delete-preview-confirm");
    await press(page, "#delete-preview-confirm");
    await page.waitForSelector(RESULT + "-status .data-note");
    await settle(page);
    await dismiss(page);
    // Not where it stands: the page moves up under it as the note above goes.
    const id = await page.evaluate(() => document.activeElement.id);
    if (id !== "classification-heading") report("the focus is on " + (id || "nothing named") + ", not on the page's heading");
  });
  await leave(page);
}

(async () => {
  const browser = await launchChromium();
  try {
    await run(browser);
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(found) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
