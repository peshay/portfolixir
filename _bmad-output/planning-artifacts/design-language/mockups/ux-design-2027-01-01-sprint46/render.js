// Renders the Sprint 46 boards to PNG at 1x, light and dark (`node render.js`),
// then reduces each to 256 colours where python3 has Pillow. First it names
// every drawn widget whose content leaves its box, and every row of figures
// whose right edges differ; a board that prints such a line is not finished.
'use strict';
const { chromium } = require('playwright');
const { execFileSync } = require('child_process');
const path = require('path');

const QUANTIZE = 'import sys\nfrom PIL import Image\nfor f in sys.argv[1:]:\n    Image.open(f).convert("RGB").quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(f, optimize=True)\n';
const BOARDS = process.argv.slice(2).length ? process.argv.slice(2) : ['01-widgets', '02-hinzufuegen', '03-zeilen'];

function report() {
  const out = [];
  document.querySelectorAll('.w').forEach((w) => {
    const name = (w.querySelector('.wh strong') || w).textContent.slice(0, 30);
    const box = w.getBoundingClientRect();
    w.querySelectorAll('*').forEach((el) => {
      const r = el.getBoundingClientRect();
      if (r.width && (r.right > box.right + 1 || r.left < box.left - 1)) out.push(`„${name}“ ${Math.round(box.width)}: <${el.tagName}> leaves its widget`);
    });
    w.querySelectorAll('table').forEach((t) => {
      const rows = [...t.rows].filter((r) => r.cells.length === t.rows[0].cells.length);
      for (let c = 1; c < t.rows[0].cells.length; c++) {
        const edges = new Set(rows.filter((r) => r.cells[c].offsetWidth).map((r) => Math.round(r.cells[c].getBoundingClientRect().right)));
        if (edges.size > 1) out.push(`„${name}“: column ${c} ends at ${[...edges].join(', ')}`);
      }
    });
  });
  return out;
}

(async () => {
  const browser = await chromium.launch(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {});
  const written = [];
  let findings = 0;
  for (const board of BOARDS) {
    for (const theme of ['light', 'dark']) {
      const page = await browser.newPage({ viewport: { width: { '01-widgets': 1140, '02-hinzufuegen': 1300 }[board] || 1160, height: 900 }, locale: 'de-DE' });
      page.on('pageerror', (e) => { findings++; console.log(`  ! ${board}: ${e.message}`); });
      await page.goto('file://' + path.join(__dirname, board + '.html'));
      await page.evaluate((t) => document.documentElement.setAttribute('data-theme', t), theme);
      await page.evaluate(() => document.fonts.ready);
      await page.waitForTimeout(300);
      for (const line of new Set(await page.evaluate(report))) { findings++; console.log(`  ! ${board} (${theme}): ${line}`); }
      const png = path.join(__dirname, `${board}--${theme}.png`);
      await page.screenshot({ path: png, fullPage: true });
      written.push(png);
      console.log('rendered ' + path.basename(png));
      await page.close();
    }
  }
  await browser.close();
  try { execFileSync('python3', ['-c', QUANTIZE, ...written]); } catch (_e) { console.log('not reduced: no Pillow'); }
  process.exit(findings ? 1 : 0);
})();
