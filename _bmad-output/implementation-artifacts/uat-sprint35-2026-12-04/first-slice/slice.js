// Photographs the import preview of a synthetic CSV with a misread deposit,
// German, at 1200 and 390 px, light and dark, device scale 2.
const { chromium } = require("/home/user/portfolixir/test/browser/node_modules/playwright");
const base = process.argv[2];
const out = process.argv[3];
const csv = process.argv[4];
(async () => {
  const browser = await chromium.launch();
  for (const theme of ["light", "dark"]) {
    for (const [w, h] of [[1200, 900], [390, 844]]) {
      const ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: 2, locale: "de-DE", timezoneId: "UTC" });
      await ctx.addInitScript((t) => { try { window.localStorage.setItem("portfolixir-theme", t); } catch (_) {} }, theme);
      const page = await ctx.newPage();
      await page.goto(base + "/imports?locale=de", { waitUntil: "networkidle" });
      await page.setInputFiles("input[type=file]", csv);
      await page.waitForSelector("table", { timeout: 30000 }).catch(() => {});
      await page.waitForTimeout(2500);
      const heading = page.getByText("Was die Bestätigung bucht").first();
      if (await heading.count()) await heading.scrollIntoViewIfNeeded();
      await page.screenshot({ path: `${out}/first-slice-${w}-${theme}.png`, fullPage: true });
      await ctx.close();
    }
  }
  await browser.close();
})();
