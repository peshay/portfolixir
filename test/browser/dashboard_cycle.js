// The widget „Bitcoin-Zyklus“ (Sprint 46 C3; board
// ux-design-2027-01-01-sprint46/01 ⑨), driven in a real Chromium by
// test/browser/dashboard_cycle_test.exs, which boots the endpoint, seeds a
// synthetic coin with its cycles and a dashboard with the widget, and passes the
// base URL and the dashboard's path as JSON in the only argument. It measures
// what the stylesheet decides:
//
// - „Zeile“: the chart as wide as the tile and at least as high as LEAST says for
//   the tile's width; the bands' table whole inside the tile, every figure at
//   its column's right edge, and where the seven columns have no room a band a
//   column, its figures at one edge and each on the line of its head.
//
// Each at every window of WINDOWS and in both fonts. Before the page is measured
// the walk breaks it in the ways above (`attacks`) and fails unless each is named.
//
// With DASHBOARD_CYCLE_SHOTS naming a directory, it also saves each window there.
//
// Prints one JSON object on stdout: {"ok": true} or {"ok": false, "error":
// "..."}; the exit status is 0 either way unless the browser itself fails.
"use strict";

const path = require("path");
const { eachFont } = require("./fonts");
const { launchChromium } = require("./launch");
const { settle, visit, leave } = require("./settle");

const args = JSON.parse(process.argv[2]);
const shots = process.env.DASHBOARD_CYCLE_SHOTS;
const WINDOWS = [
  { width: 390, height: 844 },
  { width: 951, height: 900 },
  { width: 1200, height: 900 },
  { width: 1468, height: 1000 }
];
// [the tile's width, the least height of „Zeile“'s chart with its dates], in CSS px.
const LEAST = [
  [1180, 400],
  [680, 230],
  [0, 200]
];
const TILE = "[data-widget-kind='bitcoin_cycle']";

// The rules of the tiles as they stand; answers the breaks in words.
function measure(page) {
  return page.evaluate(
    ({ TILE, LEAST }) => {
      const broken = [];
      const box = (e) => e.getBoundingClientRect();
      for (const tile of document.querySelectorAll(TILE)) {
        const size = tile.dataset.size;
        const width = Math.round(box(tile).width);
        const say = (words) => broken.push("#" + tile.id + " (" + size + ", " + width + " px): " + words);
        const body = box(tile.querySelector("[data-slot='body']"));
        const plot = tile.querySelector("[data-role='cycle-plot']");
        if (!plot) {
          say("draws no chart");
          continue;
        }
        if (size !== "row") continue;

        const p = box(plot);
        const least = LEAST.find(([from]) => width >= from)[1];
        if (Math.abs(p.width - body.width) > 1) say("its chart is " + Math.round(p.width) + " px wide, the tile's body " + Math.round(body.width));
        if (p.height < least - 0.5) say("its chart is " + Math.round(p.height) + " px high, not " + least);

        const table = tile.querySelector("[data-role='cycle-band-table']");
        const t = box(table);
        if (t.left < body.left - 0.5 || t.right > body.right + 0.5 || table.scrollWidth > table.clientWidth + 1) say("its table leaves the tile");
        const [head, ...bands] = [...table.rows].map((row) => [...row.cells].map(box));
        const turned = Math.abs(head[0].top - head[1].top) > 1;
        for (const band of bands)
          band.forEach((cell, i) => {
            const off = turned ? Math.max(Math.abs(cell.top - head[i].top), Math.abs(cell.right - band[0].right)) : Math.abs(cell.right - head[i].right);
            if (off > 1) say("a figure of its table stands " + Math.round(off) + " px beside its head");
          });
      }
      return [...new Set(broken)];
    },
    { TILE, LEAST }
  );
}

// The breaks the walk must name, each a stylesheet that makes one.
const ATTACKS = [
  ["wide, the tile's body", ".cycle-whole .widget-cycle__plot { margin-right: 40px; }"],
  ["px high, not", ".cycle-whole .widget-cycle__plot { height: 190px !important; }"],
  ["its table leaves the tile", ".band-table { margin-left: 30px; }"],
  ["beside its head", ".band-table tbody td:nth-child(3) { position: relative; left: 5px; }"]
];

async function attacks(page) {
  const missed = [];
  for (const [words, css] of ATTACKS) {
    const style = await page.addStyleTag({ content: css });
    const named = await measure(page);
    if (!named.some((one) => one.includes(words))) missed.push("„" + css + "“ is not named as „" + words + "“ (" + named.join("; ") + ")");
    await style.evaluate((node) => node.remove());
  }
  return missed;
}

(async () => {
  const browser = await launchChromium();
  const broken = [];
  try {
    for (const viewport of WINDOWS) {
      const ctx = await browser.newContext({ viewport, hasTouch: viewport.width < 600 });
      const page = await ctx.newPage();
      const errors = [];
      page.on("pageerror", (error) => errors.push(String(error && error.message)));
      await visit(page, args.base_url + args.path + "?locale=de");
      const state = await settle(page);
      if (!state.connected || !state.settled) throw new Error("the dashboard did not settle: " + JSON.stringify(state));
      await page.waitForSelector(TILE + " [data-role='cycle-plot']", { timeout: 20000 });

      const at = (words) => viewport.width + " px: " + words;
      broken.push(...(await attacks(page)).map(at));
      const found = await eachFont(page, async (font) => (await measure(page)).map((one) => font.name + ": " + one));
      broken.push(...found.flat().map(at));
      if (shots) await page.screenshot({ path: path.join(shots, "cycle-" + viewport.width + ".png"), fullPage: true });
      if (errors.length > 0) broken.push(at("a script error: " + errors.join(" | ")));
      await leave(ctx);
    }
    process.stdout.write(JSON.stringify(broken.length === 0 ? { ok: true } : { ok: false, error: broken.join("\n") }) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: [...broken, String(error && error.message)].join("\n") }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
