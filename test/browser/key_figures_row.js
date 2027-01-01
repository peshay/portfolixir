// „Kennzahlen“ as „Zeile“ in a real browser, driven by
// test/browser/key_figures_row_test.exs, which boots the endpoint, stores a
// dashboard with the section over a result of seven digits, and passes the
// base URL and the dashboard's id.
//
// At each width, in the page's own Inter and in DejaVu Sans (fonts.js), the
// walk reads the box of every text of the total, the three returns, the
// bridge's steps and the table of the classes and names two that lie over each
// other, and one that leaves the tile. It asks the board's two forms (Sprint
// 46 W1): from 600 px of tile the classes beside the course, under it below
// it; the three returns in columns of one width; every bar of the bridge in
// its track, the steps one after the other. At the end it draws the TTWROR
// over the result and a step beside its track itself, which must be named
// (`caught`).
//
// Prints one JSON object on stdout: {overlaps, form, measured, caught}.
"use strict";

const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");
const { eachFont } = require("./fonts");

const { base_url: base, id } = JSON.parse(process.argv[2]);
const WIDTHS = [393, 640, 760, 834, 1000, 1200, 1440];

function overlaps(page) {
  return page.evaluate(() => {
    const tile = document.querySelector("[data-widget-kind='wealth_key_figures']");
    const inside = tile.getBoundingClientRect();
    const boxes = [];
    const seen = (node) => !node.parentElement.closest(".visually-hidden");
    for (const figure of tile.querySelectorAll(".key-figures :is(.widget-figure, .figure-grid__cell, .waterfall__step, .entries th, .entries td)")) {
      const walker = document.createTreeWalker(figure, NodeFilter.SHOW_TEXT);
      while (walker.nextNode()) {
        if (!walker.currentNode.textContent.trim() || !seen(walker.currentNode)) continue;
        const range = document.createRange();
        range.selectNodeContents(walker.currentNode);
        for (const box of range.getClientRects()) {
          boxes.push({ figure, text: walker.currentNode.textContent.trim(), box });
        }
      }
    }
    if (boxes.length === 0) return ["no figure drawn"];
    const found = boxes
      .filter(({ box }) => box.left < inside.left || box.right > inside.right)
      .map(({ text }) => "„" + text + "“ leaves the tile");
    boxes.forEach((a, i) =>
      boxes.slice(i + 1).forEach((b) => {
        if (a.figure === b.figure) return;
        const across = Math.min(a.box.right, b.box.right) - Math.max(a.box.left, b.box.left);
        const down = Math.min(a.box.bottom, b.box.bottom) - Math.max(a.box.top, b.box.top);
        if (across > 1 && down > 1) found.push("„" + a.text + "“ lies over „" + b.text + "“");
      })
    );
    return found;
  });
}

function form(page) {
  return page.evaluate(() => {
    const tile = document.querySelector("[data-widget-kind='wealth_key_figures']");
    const box = (el) => el.getBoundingClientRect();
    const found = [];
    const [course, classes] = [...tile.querySelectorAll(".key-figures__columns > div")].map(box);
    const beside = Math.abs(course.top - classes.top) < 1;
    const wide = box(tile).width >= 600;
    if (beside !== wide) found.push("the classes stand " + (beside ? "beside" : "under") + " the course in a tile of " + box(tile).width + " px");
    if (beside && course.width > 280.5 && Math.abs(course.width - classes.width) > 0.5) found.push("the two columns are not equally wide");
    const grid = [...tile.querySelectorAll(".figure-grid__cell")];
    const cells = grid.map(box);
    // A column grows with its figure: one that is as wide as its figure may
    // be wider than the others.
    const figure = (cell) => {
      const range = document.createRange();
      range.selectNodeContents(cell.querySelector("[data-figure] .whole-amount__brief") || cell.querySelector("[data-figure]"));
      return range.getBoundingClientRect().width;
    };
    const free = grid.filter((cell) => box(cell).width > figure(cell) + 1).map(box);
    if (new Set(cells.map((cell) => Math.round(cell.top))).size !== 1) found.push("the returns are not in one line");
    if (Math.max(...free.map((cell) => cell.width)) - Math.min(...cells.map((cell) => cell.width)) > 0.5) found.push("the returns' columns differ: " + cells.map((cell) => cell.width.toFixed(1)).join(", "));
    const steps = [...tile.querySelectorAll("[data-step]")].map((step) => {
      const [track, bar] = [step.querySelector(".waterfall__track"), step.querySelector(".waterfall__bar")].map((el) => el && box(el));
      if (bar && (bar.left < track.left - 0.5 || bar.right > track.right + 2.5)) found.push(step.dataset.role + "'s bar leaves its track");
      return { role: step.dataset.role, track, bar };
    });
    if (steps.length !== 4 || steps.some(({ track }) => Math.abs(track.left - steps[0].track.left) > 0.5 || Math.abs(track.width - steps[0].track.width) > 0.5)) found.push("the steps do not share one scale");
    const end = (step) => steps.find(({ role }) => role === step).bar;
    const [flows, result, last] = ["bridge-flows", "bridge-result", "bridge-end"].map(end);
    if (result && last && Math.abs(result.right - last.right) > 3) found.push("a gain does not end where today ends");
    if (flows && result && Math.abs(flows.right - result.left) > 3) found.push("the result does not start where the flows end");
    return found;
  });
}

(async () => {
  const browser = await launchChromium();
  const result = { overlaps: [], form: [], measured: 0, caught: [] };
  try {
    for (const width of WIDTHS) {
      const context = await browser.newContext({ viewport: { width, height: 900 }, locale: "de-DE" });
      const page = await context.newPage();
      await visit(page, base + "/dashboards/" + id + "?period=1y");
      await settle(page);
      await eachFont(page, async (font) => {
        for (const found of await overlaps(page)) result.overlaps.push(width + " px, " + font.name + ": " + found);
        for (const found of await form(page)) result.form.push(width + " px, " + font.name + ": " + found);
        result.measured += 1;
      });
      if (width === WIDTHS[WIDTHS.length - 1]) {
        await page.evaluate(() => {
          const [first, second] = document.querySelectorAll(".key-figures .figure-grid__cell");
          second.style.transform = "translateX(" + (first.getBoundingClientRect().left - second.getBoundingClientRect().left) + "px)";
          document.querySelector("[data-role='bridge-result'] .waterfall__bar").style.left = "110%";
        });
        result.caught = [await overlaps(page), await form(page)];
      }
      await leave(context);
    }
  } finally {
    await leave(browser);
  }
  process.stdout.write(JSON.stringify(result) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
