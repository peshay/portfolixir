// Photographs today's dashboards on the review seed (priv/demo/README.md,
// port 4003): „Überblick“ and the theme „Rücksetzer“, light and dark, at a
// desk width, the narrower grid and a phone; and measures, in the first
// row of tiles, where each widget's title, headline figure, first line
// under it and footer stand (today.json), for board 01's guides.
// Nothing is stored: the pages are only read.
// Usage: node today.js [ueberblick-id] [ruecksetzer-id]
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const OUT = path.join(__dirname, '..');
const [ueb = '1', rueck = '6'] = process.argv.slice(2);
const SHOTS = [
  ['ueberblick', ueb, 1440, 1100],
  ['ueberblick', ueb, 1100, 900],
  ['ueberblick', ueb, 390, 844],
  ['ruecksetzer', rueck, 1440, 1100],
  ['ruecksetzer', rueck, 390, 844],
];
(async () => {
  const b = await chromium.launch(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {});
  const measured = {};
  for (const [slug, id, w, h] of SHOTS) {
    for (const theme of ['light', 'dark']) {
      const p = await b.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: 1, locale: 'de-DE', colorScheme: theme });
      await p.route('**/*', (r) => (new URL(r.request().url()).port === '4003' ? r.continue() : r.abort()));
      await p.goto(`http://127.0.0.1:4003/dashboards/${id}?locale=de`, { waitUntil: 'networkidle' });
      await p.waitForTimeout(1500);
      // Widgets below the fold load their bodies when they scroll into view:
      // walk the page down once so every body is drawn, then go back up.
      const pageH = await p.evaluate(() => document.documentElement.scrollHeight);
      for (let y = 0; y < pageH; y += Math.round(h / 2)) { await p.evaluate((yy) => window.scrollTo(0, yy), y); await p.waitForTimeout(400); }
      await p.evaluate(() => window.scrollTo(0, 0));
      await p.waitForTimeout(1500);
      await p.evaluate((t) => document.documentElement.setAttribute('data-theme', t), theme);
      await p.waitForTimeout(300);
      // The fixed tab bar would stand in the middle of a full-page shot.
      await p.addStyleTag({ content: '.app-tabbar{display:none!important}' });
      // The whole page, cut to the grid: an element shot scrolls the grid
      // under the sticky top bar.
      const clip = await p.evaluate(() => { const r = document.querySelector('.dashboard-grid').getBoundingClientRect(); return { x: r.left + scrollX, y: r.top + scrollY, width: r.width, height: r.height }; });
      const file = `heute-${slug}-${w}-${theme}.png`;
      await p.screenshot({ path: path.join(OUT, file), fullPage: true, clip });
      console.log('photographed ' + file);
      if (theme === 'light') {
        measured[`${slug}-${w}`] = await p.evaluate(() => {
          const g = document.querySelector('.dashboard-grid').getBoundingClientRect();
          const rel = (el) => { if (!el) return null; const r = el.getBoundingClientRect(); return { x: Math.round(r.left - g.left), y: Math.round(r.top - g.top), w: Math.round(r.width), h: Math.round(r.height) }; };
          return [...document.querySelectorAll('.dashboard-widget')].slice(0, 6).map((wd) => {
            const wide = getComputedStyle(wd.querySelector('.widget__wide') || wd).display !== 'none' ? wd.querySelector('.widget__wide') : wd.querySelector('.widget__compact');
            const fig = wide && (wide.querySelector('.widget-figure__value') || wide.querySelector('.num'));
            const sub = wide && wide.querySelector('.widget-figure__sub, .widget-figure + *, p, li');
            return { kind: wd.dataset.widgetKind, size: wd.dataset.size, box: rel(wd), title: rel(wd.querySelector('h2')), figure: rel(fig), sub: rel(sub), foot: rel(wd.querySelector('.widget__foot')) };
          });
        });
      }
      await p.close();
    }
  }
  fs.writeFileSync(path.join(__dirname, 'today.json'), JSON.stringify(measured, null, 1));
  await b.close();
})();
