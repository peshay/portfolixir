// The import preview's table „Was die Bestätigung bucht“ and each cash
// account's „Saldo bewegt sich um …“ at 1200 and 390 px (Sprint 35 P3; the
// security triage of 2026-11-11, N-03 and its D-3; board
// ux-design-2026-12-04-sprint35/01, variant A), driven in a real Chromium by
// test/browser/import_preview_amounts_test.exs, which boots the endpoint
// and passes one JSON argument: the page's URL, the export to drop (a
// 13-digit deposit, a kind in two currencies, a long account name) and that
// account's name.
//
// At each width the walk drops the export on the page as the operator
// does (the file input), waits until the dry run has answered and the page
// has settled, then measures in Inter and in DejaVu Sans (fonts.js): the
// page never scrolls sideways, no cell's content overflows its cell, every
// account line stays inside its mapping row's name cell; at 1200 px the
// table fits its frame, at 390 px it scrolls inside its own frame and,
// scrolled to its end, the kind column still stands at the frame's left
// edge and the last column ends inside it. Every cell of a kind's rows has
// one background and the next kind's another, and a figure that is counted
// again (.stale-value) changes its colour.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "...", "seen": {...}}; the exit status is 0 either way unless the browser
// itself fails.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");

const args = JSON.parse(process.argv[2]);

async function measure(page) {
  return page.evaluate((account) => {
    const round = (value) => Math.round(value * 10) / 10;
    const box = (node) => {
      const b = node.getBoundingClientRect();
      return { top: round(b.top), bottom: round(b.bottom), left: round(b.left), right: round(b.right) };
    };
    const wrapper = document.querySelector("[data-role=import-books]");
    const table = document.querySelector("#import-books");
    if (!wrapper || !table) return null;
    // The table in view, so the point the kind column is drawn at is on screen.
    wrapper.scrollIntoView({ block: "center" });

    const overflowing = Array.from(table.querySelectorAll("th, td"))
      .filter((cell) => cell.scrollWidth > cell.clientWidth + 1)
      .map((cell) => cell.textContent.trim());

    const section = wrapper.closest("section") || wrapper.parentElement;
    const seen = {
      viewport: window.innerWidth,
      scrollWidth: document.documentElement.scrollWidth,
      wrapper: box(wrapper),
      section: box(section),
      scroll: { width: wrapper.scrollWidth, client: wrapper.clientWidth },
      overflowing
    };

    // Scrolled to its end: where the kind column and the last column stand.
    wrapper.scrollLeft = wrapper.scrollWidth;
    const kind = table.querySelector("tbody tr th[scope=row]");
    const kindBox = box(kind);
    const x = (kindBox.left + kindBox.right) / 2;
    const y = (kindBox.top + kindBox.bottom) / 2;
    const drawn = document.elementFromPoint(x, y);
    const lastCell = table.querySelector("tbody tr td:last-child");
    seen.scrolled = {
      left: wrapper.scrollLeft,
      kind: kindBox,
      kindDrawn: !!drawn && kind.contains(drawn),
      drawn: drawn && drawn.tagName + "." + drawn.className + ":" + drawn.textContent.trim().slice(0, 30),
      last: box(lastCell)
    };
    wrapper.scrollLeft = 0;

    // Each row's kind (a second currency's row says it to a screen reader
    // only) and what its cells are painted on: a cell without a background
    // of its own shows the next one behind it.
    const painted = (node) => {
      const background = getComputedStyle(node).backgroundColor;
      return background === "rgba(0, 0, 0, 0)" && node.parentElement ? painted(node.parentElement) : background;
    };
    seen.bands = Array.from(table.querySelectorAll("tbody tr")).map((row) => ({
      kind: row.querySelector("th").textContent.trim(),
      backgrounds: Array.from(new Set(Array.from(row.children, painted)))
    }));

    // The figures that keep their colour while a recount dims them. The page
    // sets the class on the body and on the account line; no transition runs.
    const figures = Array.from(document.querySelectorAll("#import-books tbody th, #import-books tbody td, [data-role=mapping-cash] b"));
    const dims = [table.tBodies[0], ...document.querySelectorAll("[data-role=mapping-cash] > span:first-child")];
    const colours = () => figures.map((figure) => getComputedStyle(figure).color);
    const fresh = colours();
    dims.forEach((node) => node.classList.add("stale-value"));
    const stale = colours();
    dims.forEach((node) => node.classList.remove("stale-value"));
    seen.undimmed = figures.filter((_figure, i) => fresh[i] === stale[i]).map((figure) => figure.textContent.trim());

    seen.lines = Array.from(document.querySelectorAll("[data-role=mapping-cash]")).map((line) => {
      const source = line.closest(".source");
      const figure = line.querySelector("b");
      return {
        text: line.textContent.trim(),
        line: box(line),
        figure: figure && box(figure),
        source: box(source),
        sourceOverflow: source.scrollWidth - source.clientWidth,
        row: box(line.closest(".mapping-row"))
      };
    });
    seen.longAccount = seen.lines.some((l) => l.text && document.body.textContent.includes(account));
    return seen;
  }, args.account);
}

function check(seen, width, font) {
  const at = width + " px in " + font + ": ";
  if (!seen) return [at + "no table „Was die Bestätigung bucht“"];
  const errors = [];
  if (seen.scrollWidth > seen.viewport) errors.push(at + "the page scrolls sideways: " + seen.scrollWidth);
  if (seen.overflowing.length > 0) errors.push(at + "cells overflow: " + seen.overflowing.join(" | "));
  if (seen.wrapper.right > seen.section.right + 0.5)
    errors.push(at + "the table's frame leaves its section: " + seen.wrapper.right + " > " + seen.section.right);
  const kinds = Map.groupBy(seen.bands, (row) => row.kind);
  if (!Array.from(kinds.values()).some((rows) => rows.length > 1))
    errors.push(at + "no kind has two rows, so the band is not measured");
  let above = null;
  for (const [kind, rows] of kinds) {
    const drawn = Array.from(new Set(rows.flatMap((row) => row.backgrounds)));
    if (drawn.length !== 1) errors.push(at + "the rows of " + kind + " are not one band: " + drawn.join(" | "));
    if (drawn[0] === above) errors.push(at + kind + " has the band of the kind above it: " + above);
    above = drawn[0];
  }
  if (seen.undimmed.length > 0)
    errors.push(at + "figures that do not dim while they are counted again: " + seen.undimmed.join(" | "));
  if (seen.lines.length < 2) errors.push(at + "fewer than two account lines, so the case is not measured");
  if (!seen.longAccount) errors.push(at + "the long account name is not on the page");

  for (const l of seen.lines) {
    if (l.line.right > l.source.right + 0.5 || (l.figure && l.figure.right > l.source.right + 0.5))
      errors.push(at + "the line „" + l.text + "“ leaves its name cell: " + JSON.stringify(l));
    if (l.sourceOverflow > 1) errors.push(at + "the name cell of „" + l.text + "“ overflows by " + l.sourceOverflow);
    if (l.row.right > seen.viewport) errors.push(at + "the mapping row of „" + l.text + "“ leaves the page");
  }

  if (width >= 1000) {
    if (seen.scroll.width > seen.scroll.client + 1)
      errors.push(at + "the table scrolls at the desk: " + seen.scroll.width + " > " + seen.scroll.client);
  } else {
    if (seen.scroll.width <= seen.scroll.client)
      errors.push(at + "the table does not scroll inside its frame, so the case is not measured");
    if (seen.scrolled.left <= 0) errors.push(at + "the frame did not scroll");
    if (Math.abs(seen.scrolled.kind.left - seen.wrapper.left) > 2)
      errors.push(at + "scrolled, the kind column left the frame's edge: " + JSON.stringify(seen.scrolled.kind));
    if (!seen.scrolled.kindDrawn) errors.push(at + "scrolled, the kind column is drawn under the figures: " + seen.scrolled.drawn + " at " + JSON.stringify(seen.scrolled.kind) + " in " + JSON.stringify(seen.wrapper));
    if (seen.scrolled.last.right > seen.wrapper.right + 1)
      errors.push(at + "scrolled to its end, the last column ends outside the frame");
  }
  return errors;
}

async function run(browser) {
  const errors = [];
  const seenAll = {};
  for (const width of [1200, 390]) {
    const phone = width < 600;
    const context = await browser.newContext({
      viewport: { width, height: phone ? 844 : 900 },
      hasTouch: phone,
      isMobile: phone,
      locale: "de-DE"
    });
    const page = await context.newPage();
    await visit(page, args.url);
    await page.waitForSelector("[data-phx-main].phx-connected");
    await page.setInputFiles("#pp-import-form input[type=file]", {
      name: args.file.name,
      mimeType: args.file.type,
      buffer: Buffer.from(args.file.content, "utf8")
    });
    await page.waitForSelector("#import-books tbody tr", { timeout: 30000 });
    const settled = await settle(page);
    if (!settled.settled) errors.push(width + " px: the page did not settle (" + settled.pending.join(", ") + ")");

    const results = await eachFont(page, async (font) => {
      const seen = await measure(page);
      errors.push(...check(seen, width, font.name));
      return seen;
    });
    seenAll[width] = results;
    await leave(context);
  }
  return { errors, seen: seenAll };
}

(async () => {
  const browser = await launchChromium();
  try {
    const { errors, seen } = await run(browser);
    process.stdout.write(
      JSON.stringify(errors.length === 0 ? { ok: true } : { ok: false, error: errors.join("; "), seen }) + "\n"
    );
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
