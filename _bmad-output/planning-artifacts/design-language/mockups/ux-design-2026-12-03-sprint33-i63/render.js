// Renders the I63 planning boards to PNG at 1x, in the light and the dark
// theme, then reduces each to a 256-colour palette when python3 with Pillow
// is available.
// Usage: node render.js (after node build.js)
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const path = require('path');

const QUANTIZE = 'import sys\nfrom PIL import Image\nfor f in sys.argv[1:]:\n    Image.open(f).convert("RGB").quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(f, optimize=True)\n';
const BOARDS = ['01-vorher-heute', '02-inhalt-je-groesse', '03-linien-ueber-die-reihe', '04-ueberblick-ruecksetzer', '05-weglassen'];
const only = process.argv.slice(2);

(async () => {
  const browser = await chromium.launch(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {});
  const written = [];
  for (const board of BOARDS.filter((b) => !only.length || only.some((o) => b.startsWith(o)))) {
    for (const theme of ['light', 'dark']) {
      const page = await browser.newPage({ viewport: { width: 1300, height: 900 }, deviceScaleFactor: 1, locale: 'de-DE' });
      // The boards run in the theme they are rendered in, from the first
      // paint, so the guides measure the theme's own layout.
      await page.addInitScript((t) => document.addEventListener('DOMContentLoaded', () => document.documentElement.setAttribute('data-theme', t)), theme);
      await page.goto('file://' + path.join(__dirname, board + '.html'), { waitUntil: 'load' });
      await page.waitForTimeout(400);
      const png = path.join(__dirname, `${board}--${theme}.png`);
      await page.screenshot({ path: png, fullPage: true });
      written.push(png);
      console.log('rendered ' + path.basename(png));
      await page.close();
    }
  }
  await browser.close();
  try {
    execFileSync('python3', ['-c', QUANTIZE, ...written]);
    console.log('reduced to 256 colours');
  } catch (e) {
    console.log('left at full colour (python3 with Pillow not found)');
  }
})();
