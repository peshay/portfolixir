// The first slice of Sprint 34, photographed for the owner (the plan's
// D-4: the first slice is shown running before the rest is built on it):
// a fresh copy of the template „Überblick“ and of the theme „Rücksetzer“
// on the synthetic review seed (priv/demo/finding_surfaces_seed.exs), at
// windows 1200 px and 390 px wide, in German, light and dark, at a device
// scale factor of 2, each the whole page with every widget drawn.
//
// Run from the repository root, with a server on the review seed and the
// two dashboards stored:
//
//     node <this file> '{"base_url": "http://localhost:4003",
//       "dashboards": {"ueberblick": <id>, "ruecksetzer": <id>},
//       "out": "<this folder>"}'
//
// It uses test/browser's Playwright and its Chromium (AGENTS.md, Required
// Local Checks). Writes `<name>-<width>-<theme>.png` into `out`.
"use strict";

const path = require("path");
const root = path.resolve(__dirname, "../../../..");
const { launchChromium } = require(path.join(root, "test/browser/launch"));
const { settle, visit, leave } = require(path.join(root, "test/browser/settle"));

const args = JSON.parse(process.argv[2]);
const WINDOWS = [
  { width: 1200, height: 900 },
  { width: 390, height: 844 }
];
const THEMES = ["light", "dark"];

// Every widget below the fold draws its body once it scrolls into view.
async function walkDown(page) {
  const height = await page.evaluate(() => document.documentElement.scrollHeight);
  const step = Math.round(page.viewportSize().height / 2);
  for (let y = 0; y < height; y += step) {
    await page.evaluate((top) => window.scrollTo(0, top), y);
    await page.waitForTimeout(150);
  }
  await page.evaluate(() => window.scrollTo(0, 0));
  await settle(page);
}

(async () => {
  const browser = await launchChromium();
  const files = [];
  try {
    for (const theme of THEMES) {
      for (const size of WINDOWS) {
        const context = await browser.newContext({ viewport: size, deviceScaleFactor: 2, locale: "de-DE" });
        await context.addInitScript((th) => {
          try {
            localStorage.setItem("portfolixir-theme", th);
          } catch (_) {}
        }, theme);
        const page = await context.newPage();
        for (const [name, id] of Object.entries(args.dashboards)) {
          await visit(page, args.base_url + "/dashboards/" + id + "?locale=de");
          await settle(page);
          await page.evaluate((th) => document.documentElement.setAttribute("data-theme", th), theme);
          await walkDown(page);
          const file = name + "-" + size.width + "-" + theme + ".png";
          await page.screenshot({ path: path.join(args.out, file), fullPage: true, animations: "disabled" });
          files.push(file);
        }
        await leave(context);
      }
    }
    process.stdout.write(JSON.stringify({ ok: true, files }) + "\n");
  } catch (error) {
    process.stdout.write(JSON.stringify({ ok: false, error: String(error && error.message) }) + "\n");
  } finally {
    await leave(browser);
  }
})().catch((error) => {
  process.stderr.write(String(error && error.stack) + "\n");
  process.exit(2);
});
