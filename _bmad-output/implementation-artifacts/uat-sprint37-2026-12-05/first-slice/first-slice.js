// Photographs the plan section of Classifications in three states (with a
// plan, on an archived version, without a plan), German, at 1200 and
// 390 px, light and dark, device scale 2 (Sprint 37 L1, plan D-4).
//
//   node first-slice.js <base url> <out dir> '<json>'
//
// <json> names the seeded rows: {"view": id, "tree": id, "regions": id,
// "archived": plan id}. Run it from test/browser, or with NODE_PATH set to
// its node_modules, so that `playwright` resolves.
"use strict";

const path = require("path");
const { chromium } = require("playwright");

const base = process.argv[2];
const out = process.argv[3];
const ids = JSON.parse(process.argv[4]);

const states = [
  { name: "1-with-plan", url: `/classifications/${ids.tree}?view=${ids.view}` },
  { name: "2-archived", url: `/classifications/${ids.tree}?view=${ids.view}`, pick: String(ids.archived) },
  { name: "3-without-plan", url: `/classifications/${ids.regions}?view=${ids.view}` }
];

// Connected, and nothing on the page still loading.
async function settle(page) {
  await page.waitForFunction(() => document.querySelector("[data-phx-main].phx-connected") !== null);
  await page.waitForFunction(
    () => document.querySelector("[aria-busy='true'], .phx-loading, .value-slot-pending") === null
  );
  await page.waitForTimeout(400);
}

(async () => {
  const options = process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE
    ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE }
    : {};
  const browser = await chromium.launch(options);
  const seen = [];
  for (const theme of ["light", "dark"]) {
    for (const [width, height] of [[1200, 900], [390, 844]]) {
      for (const state of states) {
        const phone = width < 600;
        const context = await browser.newContext({
          viewport: { width, height },
          deviceScaleFactor: 2,
          hasTouch: phone,
          isMobile: phone,
          // The app answers in the browser's language (Accept-Language).
          locale: "de-DE",
          timezoneId: "UTC"
        });
        // The app reads its theme from this key before it paints.
        await context.addInitScript((mode) => {
          try { window.localStorage.setItem("portfolixir-theme", mode); } catch (_) {}
        }, theme);
        const page = await context.newPage();
        await page.goto(base + state.url);
        await page.waitForSelector("#soll-view-cash-form");
        await settle(page);
        if (state.pick) {
          await page.selectOption("#soll-plan-select", state.pick);
          await page.waitForSelector("[data-role=soll-archived-note]");
          await settle(page);
        }
        await page.evaluate(() => document.fonts.ready);
        // A viewport as tall as the page, so that the fixed bars of the
        // phone layout stand clear of the section; then the section with
        // 12 px of the page around it.
        const tall = await page.evaluate(() => document.documentElement.scrollHeight);
        await page.setViewportSize({ width, height: Math.max(height, tall + 200) });
        await settle(page);
        const box = await page.locator("#soll-editor").boundingBox();
        const pad = 12;
        const left = Math.max(0, box.x - pad);
        const file = `${state.name}-${width}-${theme}.png`;
        await page.screenshot({
          path: path.join(out, file),
          clip: {
            x: left,
            y: Math.max(0, box.y - pad),
            width: Math.min(width - left, box.width + 2 * pad),
            height: box.height + 2 * pad
          }
        });
        seen.push({
          file,
          lang: await page.evaluate(() => document.documentElement.lang),
          theme: await page.evaluate(() => document.documentElement.dataset.theme),
          sideways: await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth)
        });
        await context.close();
      }
    }
  }
  await browser.close();
  process.stdout.write(JSON.stringify(seen, null, 2) + "\n");
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(1);
});
