// Renders the Sprint 34 planning board to PNG at 1x, in the light and the
// dark theme. Usage: node render.js
const { chromium } = require('playwright');
const path = require('path');

const BOARDS = ['01-umbenennen-loeschen'];

(async () => {
  const browser = await chromium.launch(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {});
  for (const board of BOARDS) {
    for (const theme of ['light', 'dark']) {
      const page = await browser.newPage({ viewport: { width: 1300, height: 900 }, deviceScaleFactor: 1, locale: 'de-DE' });
      await page.addInitScript((t) => document.addEventListener('DOMContentLoaded', () => document.documentElement.setAttribute('data-theme', t)), theme);
      await page.goto('file://' + path.join(__dirname, board + '.html'), { waitUntil: 'load' });
      await page.waitForTimeout(300);
      const png = path.join(__dirname, `${board}--${theme}.png`);
      await page.screenshot({ path: png, fullPage: true });
      console.log('rendered ' + path.basename(png));
      await page.close();
    }
  }
  await browser.close();
})();
