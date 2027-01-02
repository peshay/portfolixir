// What a dashboard costs to lay out in a window of another width, in a real
// browser, driven by test/browser/dashboard_layout_cost_test.exs, which boots
// the endpoint and passes its base URL and `pages`, each a dashboard's `path`.
//
// Each page loads at 1200 px and is then drawn at the widths of STEPS. Counted
// is what Chromium's `Performance.getMetrics` calls LayoutDuration, in the time
// domain `threadTicks`: the processor time the page's own thread spent in
// layout, not the time that went by. A machine that is busy with other work
// makes the page wait, and waiting is not counted.
//
// The first page over `bound` is asked which of its widgets cost it: each is
// hidden in turn, for a minute at most, and the three that spare most are named.
// None shows it alone: the passes multiply over the rows that tiles share.
//
// The walk attacks itself: a page with „Tops und Flops“ is measured again with
// that widget laid out as it was before Sprint 46, and has to cost more.
//
// Prints one JSON object on stdout: {"ok": true, "pages": [{path, cost, steps,
// widgets, dearest}], "attacks": [{path, was, cost, steps}]} or {"ok": false, "error": "..."}.
"use strict";

const { launchChromium } = require("./launch");
const { leave } = require("./settle");
const { resize, walk } = require("./walk");

const args = JSON.parse(process.argv[2]);
const { bound, pages } = args;
const { context, open } = walk(args, {});

const START = 1200;
// The unfolded phone held upright beside the menu and across it, each from and
// back to the desk.
const STEPS = [951, 1200, 834, 1200];

// Milliseconds the page's thread has spent in layout since it loaded.
async function spent(session) {
  const { metrics } = await session.send("Performance.getMetrics");
  return 1000 * metrics.find(({ name }) => name === "LayoutDuration").value;
}

// The layout time of every step, of the cheapest of `rounds`: the first may still
// load what the page had not drawn yet.
async function measure(page, session, rounds = 2) {
  const found = [];
  for (let round = 0; round < rounds; round += 1) {
    const steps = [];
    for (const width of STEPS) {
      const before = await spent(session);
      await resize(page, width);
      steps.push(Math.round((await spent(session)) - before));
    }
    found.push({ cost: steps.reduce((sum, ms) => sum + ms, 0), steps });
  }
  return found.sort((a, b) => a.cost - b.cost)[0];
}

// The widgets without which the page costs least.
async function dearest(page, session, cost) {
  const end = Date.now() + 60000;
  const ids = await page.$$eval(".dashboard-grid > .dashboard-widget", (all) => all.map(({ id }) => id));
  const spared = [];
  for (const id of ids) {
    if (Date.now() > end) break;
    const style = await page.addStyleTag({ content: `#${id} { display: none !important; }` });
    spared.push({ id, spares: cost - (await measure(page, session, 1)).cost });
    await style.evaluate((node) => node.remove());
  }
  return spared.sort((a, b) => b.spares - a.spares).slice(0, 3);
}

// Both halves in one grid, each list a column that wraps, in the grid's row of
// what is left: the browser asks the list's height anew for every height it
// tries for the tile's rows.
const AS_IT_WAS = `
  .movers-halves { display: grid !important; grid-template: auto minmax(0, 1fr) / repeat(2, minmax(0, 1fr)); min-height: 0; }
  .movers-half { display: contents !important; }
  .movers-half > * { grid-area: 1 / 1; }
  .movers-half + .movers-half > * { grid-column: 2; }
  .movers-half > ul { grid-row: 2 !important; display: flex !important; flex-flow: column wrap; min-height: 0; overflow: hidden; }
`;

(async () => {
  const browser = await launchChromium();
  const answer = { ok: true, pages: [], attacks: [] };
  try {
    for (const { path } of pages) {
      const ctx = await context(browser, START);
      const page = await ctx.newPage();
      const session = await ctx.newCDPSession(page);
      await session.send("Performance.enable", { timeDomain: "threadTicks" });
      await open(page, path);
      const found = await measure(page, session);
      const widgets = await page.$$eval(".dashboard-grid > .dashboard-widget", (all) => all.length);
      const ask = found.cost > bound && answer.pages.every(({ cost }) => cost <= bound);
      answer.pages.push({ path, ...found, widgets, dearest: ask ? await dearest(page, session, found.cost) : [] });
      if (await page.$(".movers-halves")) {
        await page.addStyleTag({ content: AS_IT_WAS });
        answer.attacks.push({ path, was: found.cost, ...(await measure(page, session)) });
      }
      await leave(ctx);
    }
  } catch (error) {
    answer.ok = false;
    answer.error = String((error && error.stack) || error);
  } finally {
    await leave(browser).catch((error) => {
      answer.ok = false;
      answer.error = answer.error || String(error);
    });
  }
  console.log(JSON.stringify(answer));
})();
