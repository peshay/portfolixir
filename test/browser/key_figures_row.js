// „Kennzahlen“ as „Zeile“ in a real browser, driven by
// test/browser/key_figures_row_test.exs, which boots the endpoint, stores a
// dashboard with the section over a result of seven digits, and passes the
// base URL and the dashboard's id.
//
// At each width, in the page's own Inter and in DejaVu Sans (fonts.js), the
// walk reads the box of every text of the total and of the three returns and
// names two that lie over each other, and one that leaves the tile. At the
// end it draws the TTWROR over the result itself, which must be named
// (`caught`).
//
// Prints one JSON object on stdout: {overlaps, measured, caught}.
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
    for (const figure of tile.querySelectorAll(".key-figures .widget-figure")) {
      const walker = document.createTreeWalker(figure, NodeFilter.SHOW_TEXT);
      while (walker.nextNode()) {
        if (!walker.currentNode.textContent.trim()) continue;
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

(async () => {
  const browser = await launchChromium();
  const result = { overlaps: [], measured: 0, caught: [] };
  try {
    for (const width of WIDTHS) {
      const context = await browser.newContext({ viewport: { width, height: 900 }, locale: "de-DE" });
      const page = await context.newPage();
      await visit(page, base + "/dashboards/" + id + "?period=1y");
      await settle(page);
      await eachFont(page, async (font) => {
        for (const found of await overlaps(page)) result.overlaps.push(width + " px, " + font.name + ": " + found);
        result.measured += 1;
      });
      if (width === WIDTHS[WIDTHS.length - 1]) {
        await page.evaluate(() => {
          const [first, second] = document.querySelectorAll(".key-figures__returns > .widget-figure");
          second.style.transform = "translateX(" + (first.getBoundingClientRect().left - second.getBoundingClientRect().left) + "px)";
        });
        result.caught = await overlaps(page);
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
