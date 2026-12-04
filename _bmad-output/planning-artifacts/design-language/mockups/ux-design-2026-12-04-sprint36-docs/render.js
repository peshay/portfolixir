// Renders the Sprint 36 documentation boards to PNG at 1x, with the
// system's light and dark scheme, which docs/styles.css follows.
// Usage: node render.js
const { chromium } = require('playwright');
const path = require('path');

const BOARDS = ['01-aufbau', '02-startseite', '03-seite'];

(async () => {
  const browser = await chromium.launch(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {});
  for (const board of BOARDS) {
    for (const scheme of ['light', 'dark']) {
      const page = await browser.newPage({ viewport: { width: 1300, height: 900 }, deviceScaleFactor: 1, locale: 'de-DE', colorScheme: scheme });
      await page.goto('file://' + path.join(__dirname, board + '.html'), { waitUntil: 'load' });
      await page.waitForTimeout(300);
      const png = path.join(__dirname, `${board}--${scheme}.png`);
      await page.screenshot({ path: png, fullPage: true });
      console.log('rendered ' + path.basename(png));
      await page.close();
    }
  }
  await browser.close();
})();
