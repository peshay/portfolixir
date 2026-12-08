// Renders the Sprint 38 planning boards to PNG at 1x, in the light and the
// dark theme, then reduces each to a 256-colour palette (maximum coverage:
// a median cut turned the small blue swatches teal) when python3 with
// Pillow is available. Before each photograph it names every drawn tile
// whose content is taller or wider than its box, and every plot label that
// leaves its plot: a board that prints such a line is not finished.
// Usage: node render.js [board prefix …] (after node build.js)
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const path = require('path');

const QUANTIZE = 'import sys\nfrom PIL import Image\nfor f in sys.argv[1:]:\n    Image.open(f).convert("RGB").quantize(colors=256, method=Image.Quantize.MAXCOVERAGE, dither=Image.Dither.NONE).save(f, optimize=True)\n';
const BOARDS = ['01-heute', '02-chart-sprache', '03-inhalt-l-xl', '04-bildschirmformate'];
const only = process.argv.slice(2);

// Runs in the page: the overflow report.
function overflows() {
  const out = [];
  const name = (el) => (el.closest('.tl') && el.closest('.tl').querySelector('.t') ? el.closest('.tl').querySelector('.t').textContent : '?');
  document.querySelectorAll('.tl').forEach((tile) => {
    if (tile.scrollHeight > tile.clientHeight + 1 || tile.scrollWidth > tile.clientWidth + 1) out.push(`tile „${name(tile)}“ ${tile.clientWidth}×${tile.clientHeight}: content ${tile.scrollWidth}×${tile.scrollHeight}`);
    tile.querySelectorAll('.s-b, .s-l, .s-c, .s-ft, .cmp').forEach((slot) => {
      if (slot.scrollHeight > slot.clientHeight + 1 || slot.scrollWidth > slot.clientWidth + 1) out.push(`„${name(tile)}“ ${slot.className}: ${slot.scrollWidth}×${slot.scrollHeight} in ${slot.clientWidth}×${slot.clientHeight}`);
    });
  });
  document.querySelectorAll('.plot svg').forEach((svg) => {
    const box = svg.getBoundingClientRect();
    svg.querySelectorAll('text').forEach((t) => {
      const r = t.getBoundingClientRect();
      if (r.left < box.left - 1 || r.right > box.right + 1 || r.top < box.top - 1 || r.bottom > box.bottom + 1) out.push(`„${name(svg)}“ plot label „${t.textContent}“ leaves its plot`);
    });
  });
  return out;
}

(async () => {
  const browser = await chromium.launch(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {});
  const written = [];
  let findings = 0;
  for (const board of BOARDS.filter((b) => !only.length || only.some((o) => b.startsWith(o)))) {
    for (const theme of ['light', 'dark']) {
      const page = await browser.newPage({ viewport: { width: 1300, height: 900 }, deviceScaleFactor: 1, locale: 'de-DE' });
      await page.addInitScript((t) => document.addEventListener('DOMContentLoaded', () => document.documentElement.setAttribute('data-theme', t)), theme);
      await page.goto('file://' + path.join(__dirname, board + '.html'), { waitUntil: 'load' });
      await page.waitForSelector('html[data-charts="drawn"]');
      await page.waitForTimeout(200);
      if (theme === 'light') {
        for (const line of await page.evaluate(overflows)) {
          findings++;
          console.log(`  ! ${board}: ${line}`);
        }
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
    console.log(`${findings} overflow finding(s)`);
    process.exitCode = 1;
  }
})();
