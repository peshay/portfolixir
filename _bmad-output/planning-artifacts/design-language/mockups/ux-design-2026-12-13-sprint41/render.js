// Renders the Sprint 41 planning boards to PNG at 1x, light and dark
// (`node render.js`, after `node build.js`), then reduces each to 256
// colours when python3 with Pillow is available. Before the photograph it
// names every drawn tile whose content is wider than its box and every
// photograph that did not load: a board that prints such a line is not
// finished. Option B on board 02 is drawn as today's short form; it stays
// inside its box and so raises no line.
'use strict';
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const path = require('path');

const QUANTIZE =
  'import sys\nfrom PIL import Image\nfor f in sys.argv[1:]:\n    Image.open(f).convert("RGB").quantize(colors=256, method=Image.Quantize.MAXCOVERAGE, dither=Image.Dither.NONE).save(f, optimize=True)\n';
const BOARDS = ['01-heute', '02-schmale-zeile', '03-steuern-und-prognosen', '04-widget-fuer-sich'];

function report() {
  const out = [];
  document.querySelectorAll('.tl').forEach((tile) => {
    const name = tile.querySelector('.t') ? tile.querySelector('.t').textContent : '?';
    const box = tile.getBoundingClientRect();
    if (tile.scrollWidth > tile.clientWidth + 1) out.push(`tile „${name}“: content ${tile.scrollWidth} px in ${tile.clientWidth} px`);
    tile.querySelectorAll('*').forEach((el) => {
      const r = el.getBoundingClientRect();
      if (r.width > 0 && (r.right > box.right + 1 || r.left < box.left - 1)) out.push(`tile „${name}“: <${el.tagName.toLowerCase()} class="${el.className}"> leaves its tile`);
    });
  });
  document.querySelectorAll('img').forEach((img) => {
    const shown = getComputedStyle(img).display !== 'none';
    if (shown && !(img.complete && img.naturalWidth > 0)) out.push(`photograph ${img.getAttribute('src')} did not load`);
  });
  return out;
}

(async () => {
  const browser = await chromium.launch(
    process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {}
  );
  const written = [];
  let findings = 0;
  for (const board of BOARDS) {
    for (const theme of ['light', 'dark']) {
      const page = await browser.newPage({ viewport: { width: 1300, height: 900 }, deviceScaleFactor: 1, locale: 'de-DE' });
      await page.goto('file://' + path.join(__dirname, board + '.html'), { waitUntil: 'load' });
      await page.evaluate((t) => document.documentElement.setAttribute('data-theme', t), theme);
      await page.evaluate(() => document.fonts.ready);
      await page.waitForTimeout(300);
      for (const line of await page.evaluate(report)) {
        findings++;
        console.log(`  ! ${board} (${theme}): ${line}`);
      }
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
  if (findings) {
    console.log(`${findings} finding(s)`);
    process.exitCode = 1;
  }
})();
