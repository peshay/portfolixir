// The parts every table is made of, measured as they are drawn and driven by
// test/browser/table_anatomy_test.exs, which boots the endpoint on the review
// seed and passes the base URL, the signed locale cookie and the ids it needs
// as JSON in the only argument. LiveViewTest applies no CSS, so no other test
// sees a column that does not stick, a loss in the colour of body text or a
// tooltip that runs out of its box.
//
// One walk in German, whose words are the longest: each page is opened once
// and asked for its rows of every question (`measuring`, measure.js).
"use strict";

const { settle } = require("./settle");
const { PHONE, DESKTOP, measuring } = require("./measure");

const { ids, open, resize, row, style, survey } = measuring(["pinned", "cells", "voices", "boxes", "merges"]);

// The column a table is read for stands at its scroller's right edge while
// the other columns pass under it, and reads as a part of its row: on the
// row's ground, opaque, with the seam at its left edge.
async function pinned(page, label, table, { follows = true } = {}) {
  // Off the table: a row under the pointer has another ground.
  await page.mouse.move(0, 0);
  await row(page, "pinned", label, (selector) => {
    const table = layout.one(selector);
    const scroller = table.closest(".data-table-wrapper");
    const cells = layout.all(".col-subject", table);
    const findings = [];
    if (cells.length < 3) return ["it has " + cells.length + " cells in its column"];
    if (scroller.scrollWidth - scroller.clientWidth < 60) return ["its scroller has nothing to scroll"];
    const edge = layout.box(scroller).left + scroller.clientLeft + scroller.clientWidth;
    for (const left of [0, 20]) {
      scroller.scrollLeft = left;
      const off = Math.max(...cells.map((cell) => Math.abs(layout.box(cell).right - edge)));
      if (off > 1) findings.push("scrolled by " + left + " px, it stands " + off.toFixed(1) + " px off the scroller's edge");
      for (const cell of cells) {
        const box = layout.box(cell);
        const top = document.elementFromPoint(box.left + 3, box.top + box.height / 2);
        if (table.contains(top) && !cell.contains(top)) findings.push("„" + layout.words(top) + "“ passes over it");
      }
    }
    scroller.scrollLeft = 0;
    for (const cell of cells) {
      const s = getComputedStyle(cell);
      const name = cell.closest("thead") ? "its head" : "a cell of it";
      if (!layout.opaque(cell)) findings.push(name + " shows what passes under it");
      if (layout.ground(cell) !== layout.ground(cell.previousElementSibling)) findings.push(name + " stands on " + layout.ground(cell) + ", its row on " + layout.ground(cell.previousElementSibling));
      if (!/inset/.test(s.boxShadow) || s.borderLeftWidth !== "0px") findings.push(name + " draws no seam that moves with it");
    }
    return findings;
  }, table);
  if (!follows) return;
  // A striped row, whose own ground the pointer's must outrank.
  const striped = table + " tbody tr:nth-child(even):has(.col-subject)";
  const rest = await page.evaluate((selector) => {
    const line = layout.one(selector);
    line.scrollIntoView({ block: "center", behavior: "instant" });
    const box = layout.box(line);
    const left = Math.max(box.left, layout.box(line.closest(".data-table-wrapper")).left);
    return { x: left + 6, y: box.top + box.height / 2, ground: layout.ground(line.querySelector("td")) };
  }, striped);
  await page.mouse.move(rest.x, rest.y);
  await row(page, "pinned", label + " under the pointer", ({ selector, ground }) => {
    document.getAnimations().forEach((animation) => animation.finish());
    const line = layout.one(selector);
    const [cell, beside] = [line.querySelector(".col-subject"), line.querySelector("td")].map(layout.ground);
    if (!line.matches(":hover")) return ["the pointer is not on its row"];
    if (beside === ground) return ["its row does not answer the pointer"];
    return cell === beside ? [] : ["it stands on " + cell + ", its row on " + beside];
  }, { selector: striped, ground: rest.ground });
}

// Every figure of the page, in a table's head, a cell or a field: at the
// right edge, in digits of one width. A page that reads left to right ends
// there, so `end` is that edge too.
function figures(page, label, kinds = ["th.num", "td.num"]) {
  return row(page, "cells", label, (kinds) =>
    kinds.flatMap((kind) => {
      const cells = layout.all(kind);
      if (cells.length === 0) return ["no " + kind + " is shown"];
      const right = (cell) => (getComputedStyle(cell).direction === "ltr" && getComputedStyle(cell).textAlign === "end" ? "end" : "right");
      return cells.flatMap((cell) => layout.differs(cell, { textAlign: right(cell), fontVariantNumeric: "tabular-nums" }).map((finding) => kind + " „" + layout.words(cell) + "“: " + finding)).slice(0, 5);
    }), kinds);
}

// A gain, a loss and a figure there is none of, in every table of the page
// that has them.
function signs(page, label, kinds) {
  return row(page, "cells", label, (kinds) =>
    Object.entries({ "is-positive": "var(--color-positive)", "is-negative": "var(--color-danger)", "trade-pa--na": "var(--color-text-muted)" }).flatMap(([name, color]) => {
      const cells = layout.all("td." + name);
      if (kinds.includes(name) && cells.length === 0) return ["no cell is " + name];
      return cells.flatMap((cell) => layout.differs(cell, { color }).map((finding) => "„" + layout.words(cell) + "“ (" + name + "): " + finding)).slice(0, 5);
    }), kinds);
}

// Every line that says what a surface adds up, and the summary of every
// disclosure on the page, whose one marker is its chevron.
function voices(page, label, { lines = true, summaries = true } = {}) {
  return row(page, "voices", label, ({ lines, summaries }) => {
    const read = (what, selector, wanted) => {
      const found = layout.all(selector);
      if (found.length === 0) return ["no " + what + " is shown"];
      return found.flatMap((el) => layout.differs(el, wanted).map((finding) => what + " „" + layout.words(el) + "“: " + finding));
    };
    const marked = (el) => ["::before", "::after", "::marker"].filter((part) => !["none", "normal"].includes(getComputedStyle(el, part).content));
    return [
      ...(lines ? read("a basis line", ".summary-basis", { fontSize: "12px", color: "var(--color-text-muted)" }) : []),
      ...(summaries ? read("a summary", ".disclosure-summary", { fontSize: "12px", fontWeight: "500", letterSpacing: "0.48px", color: "var(--color-text-muted)", listStyleType: "none" }) : []),
      ...(summaries ? layout.all(".disclosure-summary").flatMap(marked).map((part) => "a summary draws a marker of its own (" + part + ")") : [])
    ];
  }, { lines, summaries });
}

// A table that starts at its frame's upper edge.
function flush(page, label, selector) {
  return row(page, "boxes", label, (selector) => {
    const table = layout.one(selector);
    if (!table) return ["it is not shown"];
    const frame = table.closest(".data-table-wrapper");
    const gap = layout.box(table).top - layout.box(frame).top - frame.clientTop;
    return Math.abs(gap) > 0.5 ? ["it starts " + gap.toFixed(1) + " px under its frame"] : [];
  }, selector);
}

async function cashflow(page) {
  await open(page, "/dashboards/" + ids.cashflow);
  await signs(page, "the closed trades", ["is-positive", "is-negative"]);
  await row(page, "cells", "a trade's missing return", () => {
    const dashes = layout.all("[data-widget-kind='realized_gains'] .entries .matrix-zero");
    if (dashes.length === 0) return ["every trade has one"];
    return dashes.flatMap((dash) => layout.differs(dash, { color: "var(--color-text-muted)" }));
  });
  await figures(page, "the cash flow's sections");
  await voices(page, "the cash flow's sections", { summaries: false });
}

async function allocation(page) {
  await open(page, ids.allocation);
  await page.click("details:has(.drift-table) > summary");
  const closed = page.locator("[data-role='toggle-positions'][aria-expanded='false']");
  while (await closed.count()) {
    await closed.first().click();
    await settle(page);
  }
  await settle(page);
  await voices(page, "the allocation");
  await figures(page, "the allocation");
  await row(page, "cells", "a position's drift", () => {
    const cells = layout.all(".drift-table tr.is-muted td.is-negative");
    if (cells.length === 0) return ["none is negative"];
    return cells.flatMap((cell) => layout.differs(cell, { color: "var(--color-danger)" }));
  });
  await flush(page, "the drift table", ".drift-table");
  // Under 440 px its rows are lines; over it the table scrolls.
  await resize(page, 500);
  await pinned(page, "the drift", ".drift-table", { follows: false });
  await resize(page, PHONE);
  await page.click(".drift-table th .metric-tooltip summary");
  await row(page, "boxes", "the drift's tip", () => {
    const el = layout.one(".drift-table th .metric-tooltip p");
    if (!el) return ["it is not shown"];
    const [box, words] = [layout.box(el), layout.text(el)];
    const findings = layout.differs(el, { textAlign: "start" });
    if (layout.lines(el) < 2) findings.push("its sentence stands on one line");
    if (words.left < box.left || words.right > box.right) findings.push("its sentence leaves its box");
    if (box.left < 0 || box.right > window.innerWidth) findings.push("its box leaves the window");
    return findings;
  });
}

async function history(page) {
  await open(page, "/transactions");
  await voices(page, "the history", { summaries: false });
  await figures(page, "the history");
  await page.click("[phx-click='open_booking']");
  await page.waitForSelector("dialog input.num");
  await settle(page);
  await figures(page, "a booking's fields", ["input.num"]);
  await page.keyboard.press("Escape");
  await settle(page);
  await page.click("[phx-value-family='account'][phx-value-option='" + ids.cash + "']:visible");
  await page.waitForSelector("#transaction-list .col-subject");
  await settle(page);
  await resize(page, 700);
  await pinned(page, "an account's balance", "#transaction-list");
}

async function pages(page) {
  await open(page, "/securities/" + ids.security + "?tab=trades");
  await signs(page, "a security's trades", ["is-positive", "is-negative", "trade-pa--na"]);
  await figures(page, "a security's trades");
  await open(page, "/snapshots");
  await voices(page, "the snapshots", { lines: false });
  await open(page, "/news");
  await style(page, "voices", "a basis line of its own", "p.summary-basis", { marginTop: "0px", marginBottom: "0px" });
  await open(page, "/dashboards/" + ids.board);
  await flush(page, "the cash accounts' table", ".cash-table");
}

async function accounts(page) {
  await open(page, "/portfolios");
  for (const width of [DESKTOP, PHONE]) {
    await resize(page, width);
    await row(page, "boxes", "the accounts", () => {
      const table = layout.one(".accounts-table");
      const frame = layout.box(table.closest(".data-table-wrapper"));
      const findings = layout.box(table).right > frame.right + 0.5 ? ["the table is wider than its frame"] : [];
      const chips = layout.all(".bucket-chip--overflow", table);
      const lines = layout.all(".account-sub--merged, .account-sub--former", table);
      if (chips.length === 0) findings.push("no account hides a bucket");
      if (lines.length < 2) findings.push("no account names what it was");
      for (const el of [...chips, ...lines]) {
        const [box, cell] = [layout.text(el), layout.box(el.closest("td"))];
        if (box.right > Math.min(cell.right, frame.right) + 0.5) findings.push("„" + layout.words(el) + "“ leaves its cell");
      }
      return findings;
    });
  }
}

// Where a merge's history goes, and what comes of it.
async function merges(page) {
  await open(page, "/portfolios");
  await page.click("#cash-kebab-" + ids.cash);
  await page.click("[role='menu'] [data-role='menu-merge']");
  await page.waitForSelector(".merge-dialog[open] .merge-target.is-off");
  await settle(page);
  await row(page, "merges", "the accounts to choose from", () => {
    const [can, cannot] = [layout.one(".merge-target:not(.is-off)"), layout.one(".merge-target.is-off")];
    const [text, muted] = ["var(--color-text)", "var(--color-text-muted)"];
    const wanted = [
      [can, ".merge-target__name b", { color: text }],
      [can, ".merge-target__name small", { color: muted, fontSize: "12px", fontWeight: "400" }],
      [can, ".merge-target__balance", { color: text, fontWeight: "400", fontVariantNumeric: "tabular-nums" }],
      [cannot, ".merge-target__name b", { color: muted }],
      [cannot, ".merge-target__balance", { color: muted, fontVariantNumeric: "tabular-nums" }],
      [cannot, ".merge-target__why", { fontWeight: "400" }]
    ];
    return wanted.flatMap(([target, part, values]) => {
      const el = target && layout.one(part, target);
      const name = (target === can ? "one it can take: " : "one it cannot: ") + part;
      return el ? layout.differs(el, values).map((finding) => name + " " + finding) : [name + " is not shown"];
    });
  });
  await page.locator(".merge-target:not(.is-off) input").first().focus();
  await page.keyboard.press("ArrowDown");
  await settle(page);
  await row(page, "merges", "the account the keys are on", () => {
    const el = layout.all(".merge-target").find((target) => target.contains(document.activeElement));
    return el ? layout.differs(el, { outline: "2px solid var(--color-accent)", outlineOffset: "2px" }) : ["no account has the focus"];
  });
  await page.click(".merge-target[data-id='" + ids.other + "']");
  await page.click(".merge-dialog [data-role='merge-continue']:enabled");
  await page.waitForSelector(".merge-dialog [data-role='merge-identity']");
  await settle(page);
  for (const [width, selector] of [[DESKTOP, ".merge-identity__op"], [PHONE, ".merge-identity__sign"]]) {
    await resize(page, width);
    await row(page, "merges", "the sum", (selector) => {
      const signs = layout.all(".merge-identity__op, .merge-identity__sign");
      const read = signs.map((el) => el.textContent.trim()).join(" ");
      const findings = read === "+ =" && signs.every((el) => el.matches(selector)) ? [] : ["its signs are „" + read + "“, not + and ="];
      const figures = layout.all(".merge-identity__term b, .merge-identity__alt, .merge-lines__figure");
      if (layout.all(".merge-identity__alt").length === 0) findings.push("it does not say what the other answer gives");
      return [...findings, ...figures.flatMap((el) => layout.differs(el, { fontVariantNumeric: "tabular-nums" }).map((finding) => "." + el.className + ": " + finding))];
    }, selector);
  }
}

survey([cashflow, allocation, history, pages, accounts, merges]);
