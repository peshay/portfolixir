// The widget „Bitcoin-Zyklus“ (Sprint 46 C3 and C4; board
// ux-design-2027-01-01-sprint46/01 ⑨), driven in a real Chromium by
// test/browser/dashboard_cycle_test.exs, which boots the endpoint, seeds a
// synthetic coin with its cycles and a dashboard with the widget, and passes the
// base URL and the dashboard's path as JSON in the only argument. It measures
// what the stylesheet decides:
//
// - „Zeile“: the chart as wide as the tile and at least as high as LEAST says for
//   the tile's width; the bands' table whole inside the tile, every figure at
//   its column's right edge, and where the seven columns have no room a band a
//   column, its figures at one edge and each on the line of its head;
// - L and XL: no part of them past their fixed tile and none over another, the
//   chart at least as high as FIT says, at XL as wide as the tile;
// - the security's name, where it has no room, ends in an ellipsis;
// - in every chart (Sprint 46 C5) the next halving, both bands and the last close
//   are named, each name whole inside the plot and CLEAR px beside every upright
//   rule, band, other name, the dot and the course, over no hairline, near what
//   it names, both bands' with both ends of the price on a tile of 680 px or more
//   and elsewhere both or neither; no two years under the plot nearer than 8 px.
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
// The least height of the chart at L and XL, whose tile's height is given.
const FIT = { L: 120, XL: 110 };
// The room beside a name in the plot, and how far it may stand from what it names.
const CLEAR = 5;
const NEAR = 24;
const TILE = "[data-widget-kind='bitcoin_cycle']";

// The rules of the tiles as they stand; answers the breaks in words.
function measure(page) {
  return page.evaluate(
    ({ TILE, LEAST, FIT, CLEAR, NEAR }) => {
      const broken = [];
      const box = (e) => e.getBoundingClientRect();
      for (const name of document.querySelectorAll(TILE + " [data-name-slot]")) {
        if (name.scrollWidth > name.clientWidth + 1 && (getComputedStyle(name).display.includes("flex") || getComputedStyle(name).textOverflow !== "ellipsis")) broken.push("„" + name.textContent + "“ is cut without an ellipsis");
      }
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
        const p = box(plot);
        const least = size === "row" ? LEAST.find(([from]) => width >= from)[1] : FIT[size];
        if (size !== "L" && Math.abs(p.width - body.width) > 1) say("its chart is " + Math.round(p.width) + " px wide, the tile's body " + Math.round(body.width));
        if (p.height < least - 0.5) say("its chart is " + Math.round(p.height) + " px high, not " + least);

        const area = box(plot.querySelector(".chart-plot__area"));
        const all = (selector) => [...plot.querySelectorAll(selector)];
        const gap = (a, b) => [Math.max(b.left - a.right, a.left - b.right), Math.max(b.top - a.bottom, a.top - b.bottom)];
        const path = all("[data-role='plot-course']")[0];
        const matrix = path.getScreenCTM();
        const length = path.getTotalLength();
        const course = Array.from({ length: 1201 }, (_none, i) => path.getPointAtLength((length * i) / 1200).matrixTransform(matrix));
        const named = { "next-halving": all(".chart-plot__mark"), last: all(".chart-plot__dot") };
        for (const band of all(".chart-plot__box")) named[band.dataset.key] = [band];
        const names = all("[data-role='plot-name']").filter((name) => getComputedStyle(name).visibility === "visible");
        for (const of of Object.keys(named)) if (!names.some((name) => name.dataset.of === of)) say("its chart does not name „" + of + "“");
        for (const name of names) {
          const words = "„" + name.innerText.trim() + "“";
          const n = box(name);
          const [dx, dy] = gap(n, box(named[name.dataset.of][0]));
          if (Math.max(dx, dy) > NEAR) say("the name " + words + " stands " + Math.round(Math.max(dx, dy)) + " px from what it names");
          if (width >= 680 && /^next_/.test(name.dataset.of) && !/\d/.test(words)) say("the name " + words + " leaves its price out");
          if (n.left < area.left - 1 || n.right > area.right + 1 || n.top < area.top - 1 || n.bottom > area.bottom + 1) say("the name " + words + " leaves the plot");
          const others = [...all(".chart-plot__mark"), ...all(".chart-plot__box"), ...all(".chart-plot__dot"), ...names.filter((other) => other !== name)];
          for (const other of others) {
            const [x, y] = gap(n, box(other));
            if (x < CLEAR - 0.5 && y < 1.5) say("the name " + words + " touches " + (other.dataset.key || other.dataset.of || "the dot"));
          }
          if (all(".chart-plot__rule").some((rule) => box(rule).top > n.top && box(rule).top < n.bottom)) say("the name " + words + " stands over a hairline");
          if (course.some((at) => at.x > n.left - CLEAR && at.x < n.right + CLEAR && at.y > n.top - 1 && at.y < n.bottom + 1)) say("the name " + words + " touches the course");
        }
        const priced = names.filter((name) => /^next_/.test(name.dataset.of)).map((name) => /\d/.test(name.innerText));
        if (new Set(priced).size > 1) say("one band's name has its price and the other's has not");
        const years = all(".chart-plot__date").filter((date) => date.getClientRects().length > 0).map((date) => [date.textContent, box(date)]);
        if (years.length < 2) say("names " + years.length + " years under its chart");
        years.slice(1).forEach(([year, at], i) => {
          if (at.left - years[i][1].right < 8) say("its years " + years[i][0] + " and " + year + " touch");
        });

        const parts = [...tile.querySelectorAll(".figure-grid, .widget-cycle__picture, .cycle-bands > div, .cycle-parts__note")].map((part) => [part.dataset.event || part.className, box(part), part.scrollHeight - part.clientHeight]);
        parts.forEach(([name, one, past], i) => {
          if (one.bottom > body.bottom + 1 || one.right > body.right + 1) say("its part „" + name + "“ leaves the tile's body");
          if (past > 1) say("its part „" + name + "“ is " + past + " px higher than its place");
          for (const [other, two] of parts.slice(i + 1))
            if (Math.min(one.right, two.right) - Math.max(one.left, two.left) > 1 && Math.min(one.bottom, two.bottom) - Math.max(one.top, two.top) > 1) say("its part „" + name + "“ stands over „" + other + "“");
        });
        if (size !== "row") continue;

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
    { TILE, LEAST, FIT, CLEAR, NEAR }
  );
}

// The breaks the walk must name, each a stylesheet that makes one.
const ATTACKS = [
  ["wide, the tile's body", ".cycle-parts .widget-cycle__plot { margin-right: 40px; }"],
  ["px high, not", ".widget--row .widget-cycle__plot { height: 190px !important; }"],
  ["(L, ", ".cycle-parts--l .widget-cycle__plot { flex: 0 0 90px !important; } .cycle-parts--l .chart-plot { height: 90px !important; }"],
  ["leaves the tile's body", ".cycle-parts--xl > .cycle-bands { margin-right: -30px; }"],
  ["cut without an ellipsis", "[data-role='cycle-security'] { display: inline-flex !important; max-width: 60px; }"],
  ["higher than its place", ".cycle-parts--l > .cycle-bands > div { height: 30px; }"],
  ["stands over „", ".cycle-parts > .figure-grid { margin-bottom: -40px; }"],
  ["does not name „next_top“", "[data-of='next_top'] { visibility: hidden !important; }"],
  ["touches the course", "[data-of='next_low'] { left: 20% !important; top: 40% !important; transform: scale(3, 14); }"],
  ["touches next-halving", "[data-of='next-halving'] { margin-left: 4px; }"],
  ["over a hairline", "[data-role='plot-name'] { transform: scaleY(12); }"],
  ["from what it names", "[data-of='last'] { margin-top: 60px; }"],
  ["leaves the plot", "[data-of='next_top'] { margin-left: 50%; }"],
  ["its years ", ".chart-plot__date { font-size: 200px !important; display: block !important; }"],
  ["its table leaves the tile", ".band-table { margin-left: 30px; }"],
  ["beside its head", ".band-table tbody td:nth-child(3) { position: relative; left: 5px; }"]
];

// Two frames, in which the page sets the names again after one changed its size.
const refit = (page) => page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));

async function attacks(page) {
  const missed = [];
  for (const [words, css] of ATTACKS) {
    const style = await page.addStyleTag({ content: css });
    const named = await measure(page);
    if (!named.some((one) => one.includes(words))) missed.push("„" + css + "“ is not named as „" + words + "“ (" + named.join("; ") + ")");
    await style.evaluate((node) => node.remove());
  }
  // One band's name with its price and the other's without. No stylesheet says
  // that, so the words of every form are changed: whichever the page takes.
  await page.evaluate(() => {
    for (const form of document.querySelectorAll(":is([data-of='next_low'], [data-of='next_top']) > [data-form]"))
      [form.dataset.was, form.textContent] = [form.textContent, form.parentElement.dataset.of === "next_low" ? "Tief 32" : "Top"];
  });
  await refit(page);
  const named = await measure(page);
  for (const words of ["the other's has not", ...(page.viewportSize().width >= 951 ? ["leaves its price out"] : [])])
    if (!named.some((one) => one.includes(words))) missed.push("a name's changed price is not named as „" + words + "“ (" + named.join("; ") + ")");
  await page.evaluate(() => {
    for (const form of document.querySelectorAll("[data-was]")) {
      form.textContent = form.dataset.was;
      delete form.dataset.was;
    }
  });
  await refit(page);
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
