// Builds the Sprint 38 planning boards: what the tiles draw today, one chart
// language, the content of every L and XL, and a size in every width class.
// All drawn figures are synthetic: invented names, invented series from a
// seeded generator; the photographs under today/ are the running app on the
// synthetic review seed (priv/demo). No portfolio figure, no machine detail.
// Usage: node build.js (then node render.js).
const fs = require('fs');
const path = require('path');

const CSS = fs.readFileSync(path.join(__dirname, 'board.css'), 'utf8');
const CHARTS = fs.readFileSync(path.join(__dirname, 'charts.js'), 'utf8');

// ---------- synthetic series ----------
function rng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
// A walk from `from` to `to` over n points, its noise scaled by `rough`.
function walk(seed, n, from, to, rough) {
  const r = rng(seed);
  const raw = [0];
  for (let i = 1; i < n; i++) raw.push(raw[i - 1] + (r() - 0.5));
  const drift = raw[n - 1];
  return raw.map((x, i) => {
    const t = i / (n - 1);
    return +(from + (to - from) * t + (x - drift * t) * rough).toFixed(2);
  });
}
// A course through anchors [t, value], with a little noise between them.
function through(seed, n, anchors, rough) {
  const r = rng(seed);
  const out = [];
  for (let i = 0; i < n; i++) {
    const t = i / (n - 1);
    let k = 0;
    while (k < anchors.length - 2 && anchors[k + 1][0] < t) k++;
    const [t0, v0] = anchors[k];
    const [t1, v1] = anchors[k + 1];
    const u = Math.min(1, Math.max(0, (t - t0) / (t1 - t0)));
    const at = anchors.some(([ta]) => Math.abs(ta - t) < 0.5 / (n - 1));
    out.push(+(v0 + (v1 - v0) * u + (at ? 0 : (r() - 0.5) * rough)).toFixed(2));
  }
  return out;
}
const VALUE = walk(11, 120, 81770, 88307.02, 420);
const RETURN = walk(23, 120, 0, 8.0, 0.55);
const RETURN_NEG = walk(31, 120, 0, -3.2, 0.5);
const BENCH = through(7, 110, [[0, 87.95], [0.06, 89.6], [0.17, 84.22], [0.3, 89.9], [0.45, 92.8], [0.6, 95.35], [0.7, 90.4], [0.8, 86.7], [0.9, 84.9], [1, 87.21]], 0.9).map((v) => Math.min(95.35, Math.max(84.22, v)));
const CYCLE = through(5, 60, [[0, 450], [0.25, 720], [0.52, 1500], [0.75, 1180], [1, 1000]], 40);
const PARTS = [
  { n: 'Cash', c: '#0ea5e9', end: 19178.75, chg: 18.7, seed: 41 },
  { n: 'Nicht zugeordnet', c: '#9ca3af', end: 33226.39, chg: 3.8, seed: 42 },
  { n: 'Growth', c: '#2563eb', end: 26320.6, chg: 11.0, seed: 43 },
  { n: 'Stability', c: '#0d9488', end: 7011.6, chg: 14.2, seed: 44 },
  { n: 'Crypto', c: '#d97706', end: 2569.68, chg: 12.3, seed: 45 },
].map((p) => Object.assign(p, { v: walk(p.seed, 60, p.end / (1 + p.chg / 100), p.end, p.end * 0.012) }));
const SPANS = [{ a: 0.6, b: 1, run: true, label: 'läuft −11,5 %' }, { a: 0.885, b: 0.94, label: 'Synthetischer Dip' }];
const MONTHS = ['Dez', 'Mär', 'Jun', 'Sep', 'Dez'];
const CYC = {
  type: 'cycle', min: 60, max: 9000, ticks: [100, 1000], from: 0.0615, today: 0.404, v: CYCLE,
  bands: [{ a: 0.3, b: 0.549, lo: 300, hi: 382.93, label: 'Tief-Band 300 – 383 USD', lt: 0.578 }, { a: 0.59, b: 0.919, lo: 4500, hi: 5599.5, open: true, label: 'Top-Band 4.500 – 5.600 USD' }],
  halvings: [{ t: 0.0615, label: 'Halving 07/2025' }, { t: 0.56, label: 'Halving ≈ 07/2027', est: true }],
};

// ---------- drawing helpers ----------
const de = (min, max) => new Intl.NumberFormat('de-DE', { minimumFractionDigits: min, maximumFractionDigits: max });
const eur = (v) => de(2, 2).format(v);
const sgn = (v, d = 1) => (v > 0 ? '+' : v < 0 ? '−' : '') + de(d, d).format(Math.abs(v));
const plot = (spec, style = '') => `<div class="plot" style="${style}" data-chart='${JSON.stringify(spec).replace(/'/g, '&#39;')}'></div>`;
const cmp = (items) => `<div class="cmp">${items.map(([k, x, cls, small]) => `<div><span class="k">${k}</span><span class="x${cls ? ' ' + cls : ''}">${x}${small ? `<small>${small}</small>` : ''}</span></div>`).join('')}</div>`;
// A row: a name, its figure, and under them a signed bar on one track.
const bar = (v, max) => `<div class="sbar"><b class="${v >= 0 ? 'up' : 'dn'}" style="width:${((Math.abs(v) / max) * 50).toFixed(1)}%"></b></div>`;
const row = (name, fig, v, max, sub) => `<div class="row"><span class="n">${name}${sub ? `<small>${sub}</small>` : ''}</span><span class="fv ${v >= 0 ? 'pos' : 'neg'}">${fig}</span>${max ? bar(v, max) : ''}</div>`;
const SIZE = { S: [231, 224], M: [462, 224], L: [462, 448], XL: [924, 448] };

// One tile on the widget anatomy. t: { size, title, period, sw, f, l, c, b,
// ft: { w, sc, a }, cls, w, h, auto }; the slots a size leaves out are absent.
function tl(t) {
  const [w0, h0] = SIZE[t.size];
  const w = t.w || w0;
  const style = t.auto ? '' : `width:${w}px;height:${t.h || h0}px`;
  const head = `<div class="s-h"><span class="t">${t.title}</span><span class="i">i</span>${t.period ? `<span class="p">${t.period}</span>` : ''}<span class="sp"></span>${t.sw ? `<span class="sw">${t.sw.map((x, i) => `<span${i ? '' : ' class="on"'}>${x}</span>`).join('')}</span>` : ''}<span class="m">⋯</span></div>`;
  let html = head;
  if (t.f) html += `<div class="s-f${t.sec ? ' sec' : ''}"><span class="v${t.f[2] ? ' ' + t.f[2] : ''}">${t.f[0]}</span>${t.f[1] ? `<span class="u">${t.f[1]}</span>` : ''}</div>`;
  if (t.l) html += `<div class="s-l">${t.l}</div>`;
  if (t.c) html += `<div class="s-c">${t.c}</div>`;
  if (t.b) html += `<div class="s-b">${t.b}</div>`;
  if (t.ft) html += `<div class="s-ft${t.ft.wrap ? ' wrap' : ''}">${t.ft.w ? `<span class="w">⚠ ${t.ft.w}</span>` : ''}${t.ft.sc ? `<span class="sc">${t.ft.sc}</span>` : ''}<a>${t.ft.a} →</a></div>`;
  return `<section class="tl tl--${t.size.toLowerCase()}${t.auto ? ' auto' : ''}${t.cls ? ' ' + t.cls : ''}" style="${style}">${html}</section>`;
}
const surf = (t) => `<div class="surf">${tl(t)}</div>`;
const ph = (file, w, pins = [], crop, native) => `<div class="ph"${crop ? ` style="height:${crop}px"` : ''}><img class="only-light" src="today/${file}-light.png" width="${w}" alt=""><img class="only-dark" src="today/${file}-dark.png" width="${w}" alt="">${pins.map(([n, x, y]) => `<span class="num-dot phpin" style="left:${Math.round((x * w) / (native || w))}px;top:${Math.round((y * w) / (native || w))}px">${n}</span>`).join('')}</div>`;
const fig = (cap, inner) => `<figure><figcaption>${cap}</figcaption>${inner}</figure>`;
const n = (i, ok) => `<span class="num-dot${ok ? ' ok' : ''}">${i}</span>`;
const tag = (kind, text) => `<span class="mock-tag mock-tag--${kind}">${text}</span>`;

// ---------- the tiles of the proposal ----------
const courseSpec = (over = {}) => Object.assign({ type: 'course', v: VALUE, fmt: 'eur0', xl: MONTHS }, over);
const spanLegend = `<p class="legend"><span><i class="sw-span is-open"></i>ohne Namen · seit 10.07.2026, läuft · −11,5 %</span><span><i class="sw-span"></i>Synthetischer Dip · 25.10. – 14.11.2026 · −2,4 %</span></p>`;
const partsTable = (cols = 4) => `<table class="tab"><tr><th>Kategorie</th><th class="r">Wert</th><th class="r">Anteil</th>${cols > 3 ? '<th class="r">Veränd.</th>' : ''}</tr>${PARTS.slice().reverse().map((p) => `<tr><td><i class="sw-part" style="--pc:${p.c}"></i>${p.n}</td><td class="r">${eur(p.end)}</td><td class="r">${de(1, 1).format((p.end / 88307.02) * 100)} %</td>${cols > 3 ? `<td class="r pos">${sgn(p.chg)} %</td>` : ''}</tr>`).join('')}</table>`;
const bandsSpec = (over = {}) => Object.assign({ type: 'bands', series: PARTS.map((p) => ({ c: p.c, v: p.v })), xl: MONTHS }, over);
const UP = [['Maschinenbau Süd AG', 31.4], ['Solarpark Holding', 25.3], ['Chipwerk Corp.', 19.9], ['Software Nord SE', 17.1], ['Ferncoin', 12.3], ['Rohstoff-ETC', 9.8], ['Pharma Nord', 7.4]];
const DOWN = [['Larkspur Robotics Inc', -14.8], ['Tamarisk Mining Ltd', -9.6], ['Nordic Timber Holdings AB', -6.9], ['Harborline Freight Inc', -4.1], ['Kestrel Bay Resources Inc.', -2.2], ['Welt-ETF', -0.6], ['Industrie-ETF', 0.3]];
const CONTRIB = [['Maschinenbau Süd AG', 1916.5], ['Solarpark Holding', 1675.8], ['Larkspur Robotics Inc', -930], ['Larkspur Rail AG 4,00 % Anleihe 2031', 475], ['Wrenfield Gardens AG', 420], ['Tamarisk Mining Ltd', -400]];
const HIGH = [['Welt-ETF thesaurierend', '79,92', -9.9, -9.9], ['Maschinenbau Süd AG', '128,51', -9.1, -9.1], ['Industrie-ETF ausschüttend', '95,35', -8.5, -11.5], ['Nordic Timber Holdings AB', '45,81', -6.9, -16.9], ['Solarpark Holding', '191,90', -1.6, -4.5], ['Ferncoin', '51.778,12', -0.7, -7.0], ['Birkenhain Wasser Anleihe 2029 1,50 %', '0,99', 0, null], ['Kestrel Anleihe 2030 2,75 %', '97,25', 0, null], ['Wrenfield Gardens AG', '12,40', 0, -3.2]];
const cycleCards = (stack) => `<div class="${stack ? 'xl-stack' : 'cols2'}"><div><p class="h4">Nächstes Tief · läuft</p><div class="cmp" style="height:auto"><div><span class="x">300,00 – 382,93<small>USD</small></span><span class="k">03.07.2026 – 06.07.2027</span><span class="k" style="white-space:normal">Top → Tief n = 3 · Tief → Tief n = 2</span></div></div></div><div><p class="h4">Nächstes Top · offen</p><div class="cmp" style="height:auto"><div><span class="x">4.500,00 – 5.599,50<small>USD</small></span><span class="k">05.09.2027 – 03.01.2029</span><span class="k" style="white-space:normal">Halving → Top n = 4 · Top → Top n = 3</span></div></div></div></div>`;

const T = {
  totalS: { size: 'S', title: 'Gesamtwert', period: '1J', sec: true, f: ['88.307,02', 'EUR'], l: '<span class="pos">+8,0 %</span> TTWROR · 1J', b: plot(courseSpec({ mini: true })), ft: { w: 'Nicht alles enthalten', a: 'In Vermögen', wrap: true } },
  totalL: {
    size: 'L', title: 'Gesamtwert', period: '1J', f: ['88.307,02', 'EUR'], l: '<span class="pos">+8,0 %</span> TTWROR · 1J',
    c: cmp([['Ergebnis · 1J', '+6.412,02', 'pos', 'EUR'], ['IRR · 1J', '+9,4 %', 'pos'], ['Cashquote', '21,7 %']]),
    b: plot(courseSpec()), ft: { w: 'Nicht alles enthalten', sc: 'Ansicht Alles', a: 'In Vermögen' },
  },
  perfL: {
    size: 'L', title: 'Wertentwicklung', period: '1J', f: ['+8,0 %', '', 'pos'], l: 'TTWROR · 04.12.2025 – 04.12.2026',
    c: cmp([['IRR · 1J', '+9,4 %', 'pos'], ['Zuflüsse netto', '+125,00', '', 'EUR'], ['Endwert', '88.307,02', '', 'EUR']]),
    b: plot(courseSpec({ v: RETURN, fmt: 'pct1', zero: true })), ft: { sc: 'Ansicht Alles', a: 'Ganze Ansicht' },
  },
  perfXL: {
    size: 'XL', title: 'Wertentwicklung nach Kategorien', period: '1J', l: 'Wert · Ebene Kategorien · <span class="pos">+8,0 %</span> TTWROR in 1J',
    b: `<div class="xl-split">${plot(bandsSpec())}<div>${partsTable()}<p class="hint">Marktwert je Kategorie von „Strategien“ · 04.12.2025 – 04.12.2026</p></div></div>`,
    ft: { sc: 'Ansicht Alles', a: 'Ganze Ansicht' },
  },
  driftL: {
    size: 'L', title: 'Allokation und Drift',
    b: `<div class="share-row"><span>Ist</span><div class="share"><i style="--pc:#0d9488;width:9.3%"></i><i style="--pc:#2563eb;width:35.1%"></i><i style="--pc:#d97706;width:3.4%"></i><i style="--pc:#0ea5e9;width:21.6%"></i><i style="--pc:#9ca3af;width:30.6%"></i></div></div>
<div class="share-row"><span>Soll</span><div class="share"><i style="--pc:#0d9488;width:15%"></i><i style="--pc:#2563eb;width:60%"></i><i style="--pc:#d97706;width:5%"></i><i style="--pc:#0ea5e9;width:20%"></i></div></div>
<table class="tab"><tr><th>Kategorie</th><th class="r">Ist</th><th class="r">Soll</th><th class="r">Drift</th><th class="r">≈ zum Soll</th></tr>
${[['Stability', '#0d9488', '9,3 %', '15,0 %', -5.7, '+5.033,50'], ['Growth', '#2563eb', '35,1 %', '60,0 %', -24.9, '+21.988,45'], ['Crypto', '#d97706', '3,4 %', '5,0 %', -1.6, ''], ['Cash', '#0ea5e9', '21,6 %', '20,0 %', 1.6, '']].map(([nm, c, ist, soll, d, amt]) => `<tr><td><i class="sw-part" style="--pc:${c}"></i>${nm}</td><td class="r">${ist}</td><td class="r">${soll}</td><td class="r"><span class="sbar inl"><b class="${d >= 0 ? 'up' : 'dn'}" style="width:${(Math.abs(d) / 25) * 50}%"></b></span><span class="${Math.abs(d) >= 5 ? 'neg' : ''}">${sgn(d)} pp</span></td><td class="r">${amt}</td></tr>`).join('')}</table>
<p class="h4" style="margin-top:12px">Größte Abweichungen darunter</p>
${[['Global Core', -18.8, '≈ +16.601,72 EUR'], ['Platforms', -11.1, '≈ +9.802,08 EUR'], ['Quality', -5.7, '≈ +5.033,50 EUR']].map(([nm, d, amt]) => `<div class="row" style="grid-template-columns:minmax(0,1fr) auto auto"><span class="n">${nm}</span><span class="fv neg">${sgn(d)} pp</span><span class="fv mut" style="font-weight:500;min-width:118px;text-align:right">${amt}</span></div>`).join('')}
<p class="hint">≈ zum Soll: nur Anzeige, kein Auftrag</p>`,
    ft: { sc: 'Demo-Depot · Plan „Plan“ auf Strategien', a: 'Ziele bearbeiten' },
  },
  moversL: {
    size: 'L', title: 'Tops und Flops', period: '1J', sw: ['Kursrendite', 'Beitrag'],
    b: `<div class="cols2"><div><p class="h4">Höchste</p>${UP.map(([nm, v]) => row(nm, sgn(v) + ' %', v, 32)).join('')}</div><div><p class="h4">Niedrigste</p>${DOWN.map(([nm, v]) => row(nm, sgn(v) + ' %', v, 32)).join('')}</div></div><p class="hint">21 weitere mit Kursrendite · 3 ohne: 2 ohne Schlusskurs am Anfang, 1 ohne aktuellen Schlusskurs</p>`,
    ft: { sc: 'Ansicht Alles', a: 'In Vermögen' },
  },
  contribL: {
    size: 'L', title: 'Beitrag je Position', period: '1J', f: ['+6.412,02', 'EUR', 'pos'], l: 'Ergebnis der Periode · Summe aller Beiträge',
    b: `${CONTRIB.map(([nm, v]) => row(nm, sgn(v, 2), v, 1920)).join('')}<p class="hint">35 weitere in der Liste</p>`, ft: { sc: 'Ansicht Alles', a: 'Ganze Ansicht' },
  },
  crashesL: {
    size: 'L', title: 'Crashes im Vergleich', sw: ['Im Depot', 'Katalog'], f: ['−11,5 %', '', 'neg'], l: 'Welt-ETF · ohne Namen · seit 10.07.2026, läuft',
    c: cmp([['Fenster', '4'], ['Tiefstes im Depot', '−4,0 %', 'neg'], ['Erholt', '2 von 4']]),
    b: `<table class="tab"><tr><th>Fenster</th><th class="r">Benchmark</th><th>Tiefstes im Depot</th><th class="r">Erholt</th></tr>${[['ohne Namen', '10.07.2026 →, läuft', '−11,5 %', 'Welt-ETF thesaurierend', '−4,0 %', '—'], ['Synthetischer Dip', '25.10. – 14.11.2026', '−2,4 %', 'Maschinenbau Süd AG', '−3,1 %', '—'], ['Frühjahrs-Rücksetzer', '03.03. – 21.04.2026', '−8,2 %', 'Larkspur Robotics Inc', '−19,4 %', '41 Tage'], ['Zinsschock', '12.09. – 30.10.2025', '−6,7 %', 'Nordic Timber Holdings AB', '−12,0 %', '63 Tage']].map(([w, d, bm, nm, low, rec]) => `<tr><td>${w}<br><span class="mut" style="font-size:12px">${d}</span></td><td class="r neg">${bm}</td><td class="nm">${nm}<br><span class="neg" style="font-size:12px">${low}</span></td><td class="r">${rec}</td></tr>`).join('')}</table>`,
    ft: { sc: 'Benchmark Welt-ETF · Preise, ohne Urteil', a: 'Alle Fenster' },
  },
  crashChartL: {
    size: 'L', title: 'Crash-Chart', period: '1J', f: ['87,21', 'EUR'], l: 'Welt-ETF · Schlusskurs 04.12.2026',
    c: cmp([['Erster · 05.12.2025', '87,95'], ['Tief', '84,22'], ['Hoch', '95,35']]),
    b: plot({ type: 'course', v: BENCH, fmt: 'num2', spans: SPANS, xl: MONTHS, ticks: 3 }) + spanLegend, ft: { sc: 'Preise, ohne Urteil', a: 'Alle Fenster' },
  },
  crashChartXL: {
    size: 'XL', title: 'Crash-Chart', period: '1J', f: ['87,21', 'EUR'], l: 'Welt-ETF · Schlusskurs 04.12.2026',
    c: cmp([['Erster · 05.12.2025', '87,95'], ['Tief', '84,22'], ['Hoch', '95,35'], ['Fenster im Zeitraum', '2']]),
    b: plot({ type: 'course', v: BENCH, fmt: 'num2', spans: SPANS, xl: MONTHS, ticks: 3 }) + spanLegend, ft: { sc: 'Preise, ohne Urteil', a: 'Alle Fenster' },
  },
  cycleL: {
    size: 'L', title: 'Bitcoin-Zyklus', f: ['Tag 507'], l: 'Ferncoin · seit dem Halving vom 15.07.2025',
    c: cycleCards(false), b: plot(Object.assign({}, CYC, { labels: false, halvings: [{ t: 0.0615, label: '07/2025' }, { t: 0.56, label: '≈ 07/2027', est: true }], end: '05/2029' })) + `<p class="legend"><span><i class="sw-line"></i>Schlusskurs, log.</span><span><i class="sw-line" style="border-top:1px solid var(--color-warning)"></i>Halving</span><span><i class="sw-band"></i>Analog-Band</span><span><i class="sw-today"></i>heute</span></p>`,
    ft: { sc: 'Analog-Band, kein Kursziel', a: 'Ganze Ansicht' },
  },
  cycleXL: {
    size: 'XL', title: 'Bitcoin-Zyklus', f: ['Tag 507'], l: 'Ferncoin · seit dem Halving vom 15.07.2025 · Schlusskurs 1.000,00 USD am 04.12.2026',
    b: `<div class="xl-split" style="grid-template-columns:minmax(0,1fr) minmax(0,2.6fr)">${cycleCards(true)}${plot(Object.assign({}, CYC, { labels: true, end: '05/2029' }))}</div><p class="legend"><span><i class="sw-line"></i>Schlusskurs</span><span><i class="sw-line" style="border-top:1px solid var(--color-warning)"></i>Halving, gestrichelt: geschätzt</span><span><i class="sw-band"></i>Analog-Band: Zeitraum mal Preisspanne</span></p>`,
    ft: { sc: 'Analog-Band aus den gespeicherten Zyklen, kein Kursziel · Achse logarithmisch', a: 'Ganze Ansicht' },
  },
  highL: {
    size: 'L', title: 'Abstand zum Hoch',
    b: `<table class="tab"><tr><th>Wertpapier</th><th class="r">52W-Hoch</th><th class="r">Abstand</th><th class="r wr" style="width:62px">Größter Rückgang</th></tr>${HIGH.map(([nm, hi, d, dd]) => `<tr><td class="nm">${nm}</td><td class="r">${hi}</td><td class="r"><span class="sbar inl" style="width:36px;margin-right:6px"><b class="dn" style="width:${Math.abs(d) * 5}%"></b></span><span class="${d < 0 ? 'neg' : ''}">${sgn(d)} %</span></td><td class="r ${dd ? 'neg' : 'mut'}">${dd ? sgn(dd) + ' %' : '—'}</td></tr>`).join('')}</table><p class="hint">26 weitere in der Liste · Kurse in EUR</p>`,
    ft: { sc: 'Ansicht Alles', a: 'Wertpapiere' },
  },
  reboundL: {
    size: 'L', title: 'Erholer nach Crashes', sw: ['Im Depot', 'Katalog'],
    b: `<p class="h4">Nach „Synthetischer Dip“</p><p class="hint" style="margin:0 0 8px">gemessen bis heute, vollständig am 14.02.2027</p>${[['Software Nord SE', 6.7], ['Ferncoin', 3.8], ['Solarpark Holding', 0.8], ['Chipwerk Corp.', 0.6], ['Welt-ETF thesaurierend', -1.7], ['Maschinenbau Süd AG', -2.4], ['Industrie-ETF', -3.0]].map(([nm, v]) => row(nm, sgn(v) + ' %', v, 7)).join('')}`,
    ft: { sc: 'Ab dem eigenen Tief · keine Prognose', a: 'Alle Fenster' },
  },
  reboundXL: {
    size: 'XL', title: 'Erholer nach Crashes', sw: ['Im Depot', 'Katalog'],
    b: `<div class="cols3">${[['Nach „Synthetischer Dip“', 'gemessen bis heute, vollständig am 14.02.2027', [['Software Nord SE', 6.7], ['Ferncoin', 3.8], ['Solarpark Holding', 0.8], ['Chipwerk Corp.', 0.6], ['Welt-ETF thesaurierend', -1.7], ['Maschinenbau Süd AG', -2.4], ['Industrie-ETF', -3.0]]], ['Nach „Frühjahrs-Rücksetzer“', '3 Monate ab dem eigenen Tief', [['Larkspur Robotics Inc', 31.2], ['Chipwerk Corp.', 24.5], ['Ferncoin', 18.1], ['Maschinenbau Süd AG', 12.7], ['Rohstoff-ETC', 6.1], ['Software Nord SE', 5.2], ['Welt-ETF thesaurierend', 3.3]]], ['Nach „Zinsschock“', '3 Monate ab dem eigenen Tief', [['Nordic Timber Holdings AB', 22.4], ['Solarpark Holding', 15.9], ['Software Nord SE', 11.3], ['Pharma Nord', 4.4], ['Industrie-ETF', 3.9], ['Chipwerk Corp.', 2.8], ['Ferncoin', -1.2]]]].map(([h, sub, list]) => `<div><p class="h4">${h}</p><p class="hint" style="margin:0 0 8px">${sub}</p>${list.map(([nm, v]) => row(nm, sgn(v) + ' %', v, 32)).join('')}</div>`).join('')}</div>`,
    ft: { sc: 'Anstieg ab dem eigenen Tief bis drei Monate danach · nur was heute im Katalog ist · keine Prognose', a: 'Alle Fenster' },
  },
  keyM: { size: 'M', title: 'Kennzahlen des Portfolios', period: '1J', f: ['12,4 %'], l: 'Volatilität p. a. · tägliche Renditen · 1J', c: cmp([['Max. Drawdown', '−7,0 %', 'neg'], ['Risikoadj. Rendite', '0,65']]), ft: { sc: 'Ansicht Alles', a: 'Ganze Ansicht' } },
};

// The ring of the section „Allokation“: two levels, today's opaque fills and
// the proposal's wash with the full colour as each part's outer edge.
function ring(wash) {
  const C = 100;
  const pt = (r, a) => [C + r * Math.sin(a * 2 * Math.PI), C - r * Math.cos(a * 2 * Math.PI)].map((v) => v.toFixed(1)).join(' ');
  const seg = (r0, r1, a0, a1) => `M${pt(r1, a0)}A${r1} ${r1} 0 ${a1 - a0 > 0.5 ? 1 : 0} 1 ${pt(r1, a1)}L${pt(r0, a1)}A${r0} ${r0} 0 ${a1 - a0 > 0.5 ? 1 : 0} 0 ${pt(r0, a0)}Z`;
  const arc = (r, a0, a1) => `M${pt(r, a0)}A${r} ${r} 0 ${a1 - a0 > 0.5 ? 1 : 0} 1 ${pt(r, a1)}`;
  const inner = [['#0d9488', 9.3], ['#2563eb', 35.1], ['#d97706', 3.4], ['#0ea5e9', 21.6], ['#9ca3af', 30.6]];
  const outer = [['#0d9488', 0, 9.3], ['#2563eb', 9.3, 22.0], ['#2563eb', 31.3, 13.1]];
  let a = 0;
  let out = '';
  for (const [c, share] of inner) {
    const b = a + share / 100;
    out += `<path d="${seg(44, 68, a, b)}" fill="${c}" ${wash ? 'class="ch-part ring-gap"' : 'class="ring-gap"'}/>`;
    if (wash) out += `<path d="${arc(67.25, a + 0.004, b - 0.004)}" stroke="${c}" class="ring-edge"/>`;
    a = b;
  }
  for (const [c, from, share] of outer) {
    out += `<path d="${seg(70, 92, from / 100, (from + share) / 100)}" fill="${c}" ${wash ? 'class="ch-part ring-gap"' : 'class="ring-gap"'}/>`;
    if (wash) out += `<path d="${arc(91.25, from / 100 + 0.004, (from + share) / 100 - 0.004)}" stroke="${c}" class="ring-edge"/>`;
  }
  return `<div class="surf"><div class="tl" style="width:236px;height:236px;grid-template-rows:minmax(0,1fr);place-items:center"><svg viewBox="0 0 200 200" width="200" height="200" aria-hidden="true">${out}</svg></div></div>`;
}

// ---------- page shell ----------
function page(title, body) {
  return `<!doctype html>
<html lang="de" data-theme="light" data-accent="violet">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title}</title>
<link rel="stylesheet" href="../../../../../priv/static/app.css">
<!-- Generated by build.js. Sprint 38 planning board: static HTML, its plots
     drawn in the page by charts.js from synthetic series; the colours, type
     and tokens come from app.css. The photographs are the running app on
     the synthetic review seed. -->
<style id="board">
${CSS}</style>
</head>
<body>
${body}
<script>
${CHARTS}</script>
</body>
</html>
`;
}
const head = (no, title, lead) => `<div class="mock-board mock-head"><h1>Sprint 38 · Board ${no} — ${title} <span class="mock-synth">SYNTHETISCHE DATEN</span></h1><p class="mock-note">${lead}</p></div>`;
const board = (h2, small, inner) => `<div class="mock-board"><h2>${h2}${small ? `<small>${small}</small>` : ''}</h2>${inner}</div>`;

// ---------- board 01: what the tiles draw today ----------
const b01 = page('Sprint 38 · Board 01 — Heute', `
${head('01', 'Was die großen Kacheln heute zeichnen', 'Jede Art in ihren großen Größen, fotografiert aus der laufenden App auf dem synthetischen Review-Seed (die Galerie der Doku, englische Oberfläche). Die Punkte zeigen, was auffällt; die Liste darunter sagt, was es ist und welches Board es beantwortet. <b>Hier ist nichts zu wählen</b> — das Board ist der Befund, auf dem die Boards 02 bis 04 stehen.')}
${board('L · 6 × 4', 'jede Kachel 462 × 448 px am 1200-px-Fenster, hier auf 400 px verkleinert', `<div class="sheet">
${fig('Gesamtwert', ph('total_value-l', 400, [[1, 6, 236], [2, 300, 150]], null, 461))}
${fig('Wertentwicklung', ph('performance-l', 400, [[3, 220, 330], [8, 60, 150]], null, 461))}
${fig('Allokation und Drift', ph('allocation_drift-l', 400, [[3, 220, 300]], null, 461))}
${fig('Bitcoin-Zyklus', ph('bitcoin_cycle-l', 400, [[3, 220, 300], [4, 425, 95]], null, 461))}
${fig('Crash-Chart', ph('crash_chart-l', 400, [[5, 350, 220], [6, 428, 72], [8, 30, 180]], null, 461))}
${fig('Crashes im Vergleich', ph('crashes-l', 400, [[7, 212, 128], [3, 220, 350]], null, 461))}
${fig('Abstand zum Hoch', ph('distance_to_high-l', 400, [[7, 192, 150]], null, 461))}
${fig('Erholer nach Crashes', ph('rebounders-l', 400, [[3, 220, 320]], null, 461))}
${fig('Tops und Flops', ph('movers-l', 400, [[3, 220, 350]], null, 461))}
${fig('Beitrag je Position', ph('contribution-l', 400, [[9, 250, 62]], null, 461))}
</div>`)}
${board('XL · 12 × 4', 'jede Kachel 924 × 448 px', `<div class="sheet">
${fig('Wertentwicklung nach Kategorien', ph('performance-xl', 922, [[5, 300, 185], [3, 430, 400], [8, 40, 200]]))}
${fig('Bitcoin-Zyklus', ph('bitcoin_cycle-xl', 922, [[6, 500, 82], [8, 60, 140], [3, 430, 385]]))}
${fig('Erholer nach Crashes', ph('rebounders-xl', 922, [[3, 640, 200]]))}
${fig('Crash-Chart', ph('crash_chart-xl', 922, [[5, 700, 240], [8, 60, 300]]))}
</div>`)}
${board('Was auffällt', '', `<ul class="mock-find">
<li>${n(1)}<b>Ein Hinweis frisst die Kachel.</b> „Gesamtwert“ L schreibt den ganzen Hinweis mit allen Namen aus: ein Drittel der Kachel, und der Verlauf wird auf einen Streifen gedrückt. → Board 03</li>
<li>${n(2)}<b>Zwei Kacheln, ein Bild.</b> „Gesamtwert“ L und „Wertentwicklung“ L zeichnen denselben Wertverlauf. → Board 03</li>
<li>${n(3)}<b>Halbe Kacheln bleiben leer.</b> Der Verlauf ist fest 180 px hoch, die Zyklus-Zeichnung fest 960 × 320: der Inhalt füllt seine Größe nicht. Bei „Allokation und Drift“, „Bitcoin-Zyklus“, „Erholer“ und „Tops und Flops“ steht unten nichts; „Erholer“ XL nutzt 40 % der Breite. → Board 03</li>
<li>${n(4)}<b>Nur Text, wo ein Bild erwartet wird.</b> „Bitcoin-Zyklus“ L ist eine Tabelle aus Wörtern; erst XL zeigt den Zyklus. → Board 03</li>
<li>${n(5)}<b>Jedes Diagramm spricht anders.</b> Der Wertverlauf: violette Linie ohne Fläche. Der Crash-Chart: weiße Linie auf deckend roten Blöcken. Die Kategorien: kräftige Flächen ohne Transparenz. Die Abschnitte der Seiten (Rendite-Diagramm, Snapshot-Vergleich) zeichnen schon Linie mit zarter Fläche. Gemessen: Flächen zwischen 4 % und 80 % deckend, Linien zwischen 1,2 und 2,2 px. → Board 02</li>
<li>${n(6)}<b>Beschriftung abgeschnitten oder über Linien.</b> „Synth…“ am Crash-Chart; am Zyklus XL laufen die Schriften durch die Halving-Linien und die Bänder. → Board 02, Regel 5</li>
<li>${n(7)}<b>Namen brechen in drei und vier Zeilen.</b> „Crashes im Vergleich“ und „Abstand zum Hoch“ geben dem Namen eine schmale Spalte; zwei Zeilen Tabelle füllen die halbe Kachel. → Board 03</li>
<li>${n(8)}<b>Achsen: mal zwei Werte, mal keine, mal Schreibmaschinenschrift.</b> „Wertentwicklung“ L nennt nur Tief und Hoch im Bild, der Crash-Chart hat keine Achse, XL und Zyklus setzen sie in 9 bis 10 px Mono. → Board 02, Regel 5</li>
<li>${n(9)}<b>Listen ohne Kopfzahl.</b> „Beitrag je Position“ L zeigt fünf Beiträge, aber nicht, was sie zusammen ergeben. → Board 03</li>
</ul>
<p class="mock-cap">Kein Darstellungsfehler, sondern Seed: der Ein-Tages-Einbruch im Wertverlauf. Der Review-Seed bucht am 24.10.2026 einen Abfluss und am 26.10.2026 denselben Zufluss; die TTWROR-Kurve bleibt davon unberührt.</p>`)}
${board('Bleibt, wie es ist', 'gefüllt, einzeilig, ohne Diagramm', `<div class="sheet">
${fig('Verkaufsrückblick L', ph('sale_review-l', 400))}
${fig('Datenqualität L', ph('data_quality-l', 400))}
${fig('Abseits des Ziels L', ph('off_target-l', 400))}
</div><div class="sheet" style="margin-top:14px">
${fig('Beitrag je Position XL', ph('contribution-xl', 607))}
${fig('Abstand zum Hoch XL', ph('distance_to_high-xl', 607))}
</div><p class="mock-cap">Diese fünf füllen ihre Größe und brechen keinen Namen. Sie bekommen nur die gemeinsame Balkenform aus Board 02 (Regel 6).</p>`)}
`);

// ---------- board 02: one chart language ----------
const strength = (s, edge, cap, rec) => `<div class="mock-col">${rec ? tag('rec', cap) : tag(s >= 0.8 ? 'before' : 'alt', cap)}<br><div class="surf"><div class="tl" style="width:300px;height:190px;grid-template-rows:minmax(0,1fr)">${plot(bandsSpec({ strength: s, edge, xl: ['Dez', 'Jun', 'Dez'] }), 'height:162px')}</div></div></div>`;
const b02 = page('Sprint 38 · Board 02 — Chart-Sprache', `
${head('02', 'Eine Chart-Sprache für jede Kachel', 'Heute hat jedes Diagramm seine eigene Zeichnung (Board 01, ⑤ bis ⑧). Dieses Board legt acht Regeln fest, nach denen jedes Diagramm einer Kachel gezeichnet wird, und zeigt sie an den Kacheln selbst. Links jeweils die App heute, rechts die Zeichnung nach den Regeln.')}
<div class="mock-board mock-pickbar"><p><b>Empfehlung: A, und die Flächen der Kategorien mit 45 %.</b> Ohne Antwort gilt das. Anders mit einem Satz am PR:</p><p>„<b>Verlauf nach Vorzeichen färben</b>“ (Variante B) · „<b>Kategorien kräftig wie heute</b>“ · „<b>Kategorien zarter, 25 %</b>“</p></div>
${board('Die acht Regeln', 'Variante A', `<ol class="rules">
<li><b>Ein Verlauf ist eine Linie in der Akzentfarbe, 2 px, mit einer Fläche darunter</b>, die von 24 % an der Linie auf 0 am unteren Rand des Bildes ausläuft; ein Punkt markiert den letzten Wert. Die Miniatur einer S-Kachel ist dieselbe Zeichnung mit 1,5 px, ohne Achse und ohne Punkt.</li>
<li><b>Teile eines Ganzen</b> (Kategorien über die Zeit, der Ring): die große Fläche ist eine Tönung der Kategoriefarbe mit <b>einer</b> Stärke, ihre Oberkante die volle Farbe. Kleine Marken — Anteilsbalken, Legendenpunkt — tragen die volle Farbe. Eine Farbe steht nie allein für einen Namen: jede Fläche hat ihre Zeile in der Legende.</li>
<li><b>Ein markierter Zeitraum</b> (Crash-Fenster, Analog-Band) ist eine Tönung, nie ein deckender Block: 12 %, ein laufender 20 %, mit einer Kante am Anfang und am Ende. Sein Name steht im Bild nur, wo er ganz hineinpasst und keine Linie kreuzt; die Zeile unter dem Bild nennt jeden. <b>Was geschätzt ist, ist gestrichelt</b> — und nur das.</li>
<li><b>Waagerechte Haarlinien bei runden Werten</b>, durchgezogen. Die Werte stehen außerhalb des Bildes, nie auf der Linie oder der Fläche.</li>
<li><b>Schrift im Diagramm: die Schrift der Oberfläche, 12 px, Tabellenziffern, in Textfarbe.</b> Nichts unter 12 px, keine Schreibmaschinenschrift, kein Text in der Farbe einer Linie.</li>
<li><b>Balken mit Vorzeichen</b>: 6 px hoch auf einer Spur, eine Nullmarke, vom Nullpunkt aus, das freie Ende rund. Grün und Rot gehören den Zahlen und diesen Balken — nie einem Verlauf.</li>
<li><b>Eine Rolle, ein Token.</b> Verlauf, Fläche, Teil, Zeitraum und Spur haben je eine benannte Farbe (<code>--chart-series</code> …). Das Farbsystem (Idee I48) ändert später Werte, keine Zeichnung. Solange die Akzentfarbe wählbar bleibt, nimmt der Verlauf sie mit, auch Türkis oder Koralle; diesen Konflikt mit Grün und Rot löst I48.</li>
<li><b>Ein Diagramm füllt seinen Platz; seine Schrift wächst nie mit.</b> Es wird in der Größe seiner Kachel gezeichnet, nicht mehr in einer festen und dann gestreckt.</li>
</ol>`)}
${board('① Der Verlauf', 'heute · A (empfohlen) · B', `<div class="mock-cols">
<div class="mock-col">${tag('before', 'Heute')}<br>${ph('performance-l', 461)}</div>
<div class="mock-col">${tag('rec', 'A · Akzentfarbe')}<br>${surf(T.totalL)}</div>
</div>
<p class="mock-cap">A: die Linie ist immer die Akzentfarbe; ob die Periode im Plus oder im Minus ist, sagt die Zahl darüber in Grün oder Rot. Die Achse nennt drei runde Werte statt Tief und Hoch im Bild; der Punkt am Ende ist der Wert der Kopfzahl.</p>
<h3>A gegen B an derselben Kachel <small>eine gute und eine schlechte Periode</small></h3>
<div class="mock-cols">
<div class="mock-col">${tag('rec', 'A · gute Periode')}<br>${surf(Object.assign({}, T.perfL, { h: 320, c: null }))}</div>
<div class="mock-col">${tag('rec', 'A · schlechte Periode')}<br>${surf(Object.assign({}, T.perfL, { h: 320, c: null, f: ['−3,2 %', '', 'neg'], b: plot(courseSpec({ v: RETURN_NEG, fmt: 'pct1', zero: true })) }))}</div>
</div>
<div class="mock-cols" style="margin-top:14px">
<div class="mock-col">${tag('alt', 'B · gute Periode')}<br>${surf(Object.assign({}, T.perfL, { h: 320, c: null, cls: 'sign-pos' }))}</div>
<div class="mock-col">${tag('alt', 'B · schlechte Periode')}<br>${surf(Object.assign({}, T.perfL, { h: 320, c: null, cls: 'sign-neg', f: ['−3,2 %', '', 'neg'], b: plot(courseSpec({ v: RETURN_NEG, fmt: 'pct1', zero: true })) }))}</div>
</div>
<p class="mock-cap"><b>Warum A:</b> In B wechselt ein ganzes Dashboard die Farbe, sobald eine Periode unter null fällt, und dieselbe Kachel sieht mit „1M“ rot und mit „1J“ grün aus, obwohl sich nur der Zeitraum geändert hat. Rot ist außerdem schon die Farbe der Crash-Fenster: ein roter Verlauf auf einem roten Fenster ist nicht mehr zu lesen. In A bleibt die Farbe ruhig und das Vorzeichen steht einmal, an der Zahl.</p>`)}
${board('② Teile eines Ganzen', 'Wertentwicklung nach Kategorien, XL', `<div class="mock-col">${tag('before', 'Heute')}<br>${ph('performance-xl', 922)}</div>
<div class="mock-col" style="margin-top:14px">${tag('rec', 'A · 45 % mit voller Oberkante')}<br>${surf(T.perfXL)}</div>
<p class="mock-cap">Die Zeichnung füllt die Höhe der Kachel, die Werte stehen links außerhalb, die Legende trägt die volle Farbe als Punkt. Die Farben der Kategorien bleiben die der App (oder die selbst gewählten).</p>
<h3>Die Stärke der Fläche <small>eine für alle: Bänder und Ring</small></h3>
<div class="mock-cols">${strength(0.8, false, 'Heute · 80 %, ohne Kante')}${strength(0.45, true, 'Empfohlen · 45 %', true)}${strength(0.25, true, 'Zarter · 25 %')}</div>
<div class="mock-cols" style="margin-top:14px"><div class="mock-col">${tag('before', 'Der Ring heute · deckend')}<br>${ring(false)}</div><div class="mock-col">${tag('rec', 'Der Ring · 45 % mit Kante')}<br>${ring(true)}</div><div class="mock-col" style="max-width:520px"><p class="mock-cap" style="margin-top:26px">Der Ring des Abschnitts „Allokation“ folgt derselben Regel: jedes Stück eine Tönung, außen die volle Farbe, die Stücke durch eine schmale Fuge getrennt. Anteilsbalken und Legendenpunkte sind kleine Marken und behalten die volle Farbe.</p></div></div>
<p class="mock-cap"><b>Warum 45 % mit Kante:</b> Geprüft mit einem Farbabstands-Test (hell und dunkel): die acht Kategoriefarben der App sind in voller Stärke gut zu unterscheiden, als bloße Tönung aber nicht mehr — bei jeder Stärke unter 80 % rücken Blau und Türkis zu nah zusammen. Deshalb trägt die <b>Oberkante in voller Farbe</b> den Unterschied und die Fläche ist nur noch Tönung. 45 % hält die Fläche als Fläche lesbar; bei 25 % tragen fast nur noch die Linien.</p>`)}
${board('③ Markierte Zeiträume', 'Crash-Chart', `<div class="mock-cols">
<div class="mock-col">${tag('before', 'Heute')}<br>${ph('crash_chart-l', 461)}</div>
<div class="mock-col">${tag('rec', 'A')}<br>${surf(T.crashChartL)}</div>
</div>
<p class="mock-cap">Dieselbe Linie wie jeder andere Verlauf. Das laufende Fenster ist stärker getönt als das beendete; wo sich zwei überlagern, addiert sich die Tönung. „Synthetischer Dip“ passt nicht in seinen schmalen Zeitraum und steht deshalb nur in der Zeile darunter, ganz — nie als „Synth…“.</p>`)}
${board('⑥ Balken und kleine Marken', '', `<div class="mock-cols">
<div class="mock-col">${tag('rec', 'A · Balken mit Vorzeichen')}<br>${surf(T.moversL)}</div>
<div class="mock-col">${tag('rec', 'A · Miniatur an S')}<br>${surf(T.totalS)}<p class="mock-cap" style="max-width:231px">Die Miniatur bekommt dieselbe Fläche wie der große Verlauf.</p></div>
</div>`)}
`);

// ---------- board 03: the content of every L and XL ----------
const pair = (a, capA, b, capB) => `<div class="mock-cols"><div class="mock-col">${a}<p class="mock-cap" style="max-width:462px">${capA}</p></div>${b ? `<div class="mock-col">${b}<p class="mock-cap" style="max-width:462px">${capB}</p></div>` : ''}</div>`;
const one = (a, cap) => `<div class="mock-col">${a}<p class="mock-cap">${cap}</p></div>`;
const b03 = page('Sprint 38 · Board 03 — Inhalt je Größe, L und XL', `
${head('03', 'Was in L und XL gehört', 'Für jede Art, die groß gezeichnet wird: welche Information in welcher Größe steht und wo sie im Raster der Kachel sitzt (Titelzeile, Zahl, ihre Zeile, Begleiter, Körper, Fuß — die sechs Plätze von Sprint 34). Jede Kachel ist in ihrer echten Größe am 1200-px-Fenster gezeichnet: L 462 × 448, XL 924 × 448. Jede Zahl kommt aus dem Lesezugriff, den die Art heute schon hat; keine Kachel rechnet etwas Neues.')}
<div class="mock-board mock-pickbar"><p><b>Empfehlung: alles wie gezeichnet.</b> Ohne Antwort gilt das. Anders mit einem Satz am PR, zum Beispiel:</p><p>„<b>Wertentwicklung L als Wertverlauf</b>“ (wie heute, dann ohne Unterschied zu Gesamtwert L) · „<b>Gesamtwert L mit ganzem Hinweis</b>“ · „<b>Bitcoin-Zyklus L ohne Bild</b>“ · oder zu jeder Kachel, was fehlt oder zu viel ist.</p></div>
${board('Verlauf und Wert', '', `${pair(surf(T.totalL), '<b>Gesamtwert L.</b> Die Zahl, ihre Zeile und die drei Begleiter der M-Kachel; darunter der <b>Wertverlauf</b> mit Achse, der den Körper füllt. Der Hinweis steht kurz im Fuß („Nicht alles enthalten“), ganz im Tooltip und in „Vermögen“ — heute nimmt er ein Drittel der Kachel.', surf(T.perfL), '<b>Wertentwicklung L.</b> Zeichnet den <b>Verlauf der Rendite in Prozent</b> ab null, nicht mehr den Wert: so sagen die beiden Kacheln Verschiedenes. Begleiter: IRR, Zuflüsse netto, Endwert.')}
<div style="margin-top:16px">${one(surf(T.perfXL), '<b>Wertentwicklung nach Kategorien XL.</b> Die Bänder füllen die Höhe; die Legende rechts ist die Tabelle (Wert, Anteil, Veränderung). Basis und Zeitraum stehen unter der Tabelle statt als eigene Zeile quer über die Kachel.')}</div>`)}
${board('Allokation und Bewegung', '', `${pair(surf(T.driftL), '<b>Allokation und Drift L.</b> Oben Ist und Soll als zwei Anteilsbalken: das Bild der Abweichung auf einen Blick. Darunter die Tabelle der obersten Ebene, dann die größten Abweichungen eine Ebene tiefer als Zeilen — heute stehen sie als Fließtext in der Notiz.', surf(T.moversL), '<b>Tops und Flops L.</b> Sieben und sieben mit Balken — so viele, wie ganz hineinpassen (heute vier und vier); darunter eine Zeile, die sagt, wie viele weitere es gibt und wie viele keine Kursrendite haben.')}
<div style="margin-top:16px">${pair(surf(T.contribL), '<b>Beitrag je Position L.</b> Über der Liste das Ergebnis der Periode als Zahl: die Summe, zu der die Zeilen beitragen. Darunter sechs Beiträge statt fünf. XL bleibt, wie es ist.', surf(T.keyM), '<b>Kennzahlen des Portfolios M.</b> Die Volatilität als Zahl mit ihrer Basis, die zwei anderen als Begleiter — statt drei gleich großer Zahlen im Körper. Damit sitzt sie auf denselben Linien wie ihre Nachbarn.')}</div>`)}
${board('Crashes', '', `${pair(surf(T.crashesL), '<b>Crashes im Vergleich L.</b> Zahl: der Fall des Benchmarks im neuesten Fenster; Begleiter: Zahl der Fenster, tiefster Wert im Depot, wie viele erholt. Die Tabelle gibt dem Namen eine Zeile und dem Datum eine zweite, statt beides in eine schmale Spalte zu brechen. Gezeichnet mit vier Fenstern; der Seed hat zwei.', surf(T.crashChartL), '<b>Crash-Chart L.</b> Zahl: der letzte Schlusskurs; Begleiter: erster, tiefster, höchster — heute stehen sie als Zeile unter dem Bild. Der Verlauf mit Achse und getönten Fenstern.')}
<div style="margin-top:16px">${one(surf(T.crashChartXL), '<b>Crash-Chart XL.</b> Dasselbe in voller Breite, ein vierter Begleiter. Hier passt „läuft −11,5 %“ ins Bild.')}</div>
<div style="margin-top:16px">${pair(surf(T.reboundL), '<b>Erholer nach Crashes L.</b> Nur Fenster mit Antwort bekommen eine Spalte; eines allein nimmt die ganze Breite und zeigt bis zu sieben Erholer (heute drei).', '', '')}</div>
<div style="margin-top:16px">${one(surf(T.reboundXL), '<b>Erholer nach Crashes XL.</b> Die Spalten sind die Fenster, die eine Antwort haben, und teilen sich die ganze Breite — heute steht ein Fenster in 40 % der Kachel. Sieben je Fenster statt fünf. Gezeichnet mit drei Fenstern; der Seed hat eines.')}</div>`)}
${board('Zyklus und Abstand', '', `${pair(surf(T.cycleL), '<b>Bitcoin-Zyklus L.</b> Zahl: der Tag im Zyklus. Die zwei Bänder als Begleiter, jedes mit seinen beiden Enden, seinem Zeitraum und seinem n. Darunter der Zyklus als kleines Bild: Schlusskurs seit dem Halving, die Halvings als Linien, die Bänder als Zeitraum mal Preisspanne. Heute ist L nur Text.', surf(T.highL), '<b>Abstand zum Hoch L.</b> Jeder Name auf einer Zeile (gekürzt mit „…“, ganz im Tooltip), der Abstand mit einem Balken; so viele Zeilen, wie ganz hineinpassen — neun statt fünf. XL bleibt.')}
<div style="margin-top:16px">${one(surf(T.cycleXL), '<b>Bitcoin-Zyklus XL.</b> Links die zwei Bänder, rechts das Bild in der Größe der Kachel; die Namen der Bänder stehen im freien Raum neben ihrem Band, die der Halvings unter der Achse; keine Schrift kreuzt eine Linie. Die große Überarbeitung der Zyklus-Seite bleibt Idee I51.')}</div>`)}
${board('Die Tabelle', 'was sich gegenüber heute ändert', `<table class="kv">
<tr><th>Art</th><th>Größe</th><th>Zahl · Zeile</th><th>Begleiter</th><th>Körper</th><th>Fuß</th></tr>
<tr><td>Gesamtwert</td><td>L</td><td>der Gesamtwert · TTWROR der Periode</td><td>Ergebnis, IRR, Cashquote (wie M)</td><td>Wertverlauf mit Achse, füllt den Körper</td><td>Hinweis in Kurzform, Ansicht, „In Vermögen →“</td></tr>
<tr><td>Wertentwicklung</td><td>L</td><td>TTWROR · ihr Zeitraum</td><td>IRR, Zuflüsse netto, Endwert</td><td>Verlauf der Rendite in % ab null</td><td>Ansicht, „Ganze Ansicht →“</td></tr>
<tr><td>Wertentwicklung</td><td>XL</td><td>— · Ebene und TTWROR</td><td>—</td><td>Bänder in voller Höhe · Legende als Tabelle, Basis darunter</td><td>wie heute</td></tr>
<tr><td>Allokation und Drift</td><td>L</td><td>—</td><td>—</td><td>Ist und Soll als Anteilsbalken · Tabelle · größte Abweichungen darunter · Notiz einzeilig</td><td>wie heute</td></tr>
<tr><td>Tops und Flops</td><td>L</td><td>—</td><td>—</td><td>sieben und sieben · eine Zeile für das Weggelassene</td><td>wie heute</td></tr>
<tr><td>Beitrag je Position</td><td>L</td><td>Ergebnis der Periode · seine Basis</td><td>—</td><td>die sechs größten Beiträge</td><td>wie heute</td></tr>
<tr><td>Crashes im Vergleich</td><td>L</td><td>Fall des Benchmarks im neuesten Fenster · Benchmark, Fenster</td><td>Fenster, Tiefstes im Depot, Erholt</td><td>Tabelle, Name und Datum je eine Zeile</td><td>wie heute</td></tr>
<tr><td>Crash-Chart</td><td>L · XL</td><td>letzter Schlusskurs · Benchmark, Datum</td><td>Erster, Tief, Hoch (XL: und Fenster im Zeitraum)</td><td>Verlauf mit Achse und getönten Fenstern · Legende der Fenster</td><td>wie heute</td></tr>
<tr><td>Bitcoin-Zyklus</td><td>L</td><td>Tag im Zyklus · Wertpapier, Halving</td><td>die zwei Bänder mit Enden, Zeitraum, n</td><td>der Zyklus als kleines Bild</td><td>wie heute</td></tr>
<tr><td>Bitcoin-Zyklus</td><td>XL</td><td>wie L, dazu der Schlusskurs</td><td>—</td><td>Bänder links · Bild in Kachelgröße, Schrift außerhalb der Linien</td><td>wie heute</td></tr>
<tr><td>Abstand zum Hoch</td><td>L</td><td>—</td><td>—</td><td>Namen einzeilig, Abstand mit Balken, neun Zeilen</td><td>wie heute</td></tr>
<tr><td>Erholer nach Crashes</td><td>L · XL</td><td>—</td><td>—</td><td>nur Fenster mit Antwort; sie teilen sich die Breite · bis zu sieben je Fenster (L mit drei Fenstern: drei)</td><td>wie heute</td></tr>
<tr><td>Kennzahlen des Portfolios</td><td>M</td><td>Volatilität · ihre Basis</td><td>Max. Drawdown, risikoadj. Rendite</td><td>—</td><td>wie heute</td></tr>
<tr><td colspan="6" class="mut">Unverändert: Verkaufsrückblick L, Datenqualität L, Abseits des Ziels L, Beitrag je Position XL, Abstand zum Hoch XL, jede S- und M-Kachel bis auf die Miniatur (Board 02) und „Kennzahlen des Portfolios“ M.</td></tr>
</table>`)}
`);

// ---------- board 04: a size in every width class ----------
const phoneCol = `<div class="stackcol" style="width:361px">
${tl(Object.assign({}, T.totalL, { auto: true, ft: { w: 'Nicht alles enthalten', sc: 'Ansicht Alles', a: 'In Vermögen', wrap: true }, b: plot(courseSpec({ xl: ['Dez', 'Jun', 'Dez'] }), 'height:150px') }))}
${tl(Object.assign({}, T.perfXL, { auto: true, b: `<div class="xl-stack">${plot(bandsSpec({ xl: ['Dez', 'Jun', 'Dez'] }), 'height:170px')}${partsTable(3)}</div>` }))}
${tl(Object.assign({}, T.moversL, { auto: true, sw: null, b: `<p class="h4">Höchste</p>${UP.slice(0, 3).map(([nm, v]) => row(nm, sgn(v) + ' %', v, 32)).join('')}<p class="h4" style="margin-top:8px">Niedrigste</p>${DOWN.slice(0, 3).map(([nm, v]) => row(nm, sgn(v) + ' %', v, 32)).join('')}` }))}
</div>`;
const twoUnit = `<div class="unit2" style="width:666px">
${tl(Object.assign({}, T.totalS, { auto: true, cls: 'tl--s', b: plot(courseSpec({ mini: true }), 'height:44px') }))}
${tl({ size: 'S', auto: true, title: 'Datenqualität', sec: true, f: ['5', 'offene Punkte'], l: '<i class="dot" style="background:var(--color-danger)"></i>3 Anleihen auf zwei Preisskalen', ft: { a: 'Wertpapiere prüfen' } })}
${tl(Object.assign({}, T.perfXL, { auto: true, cls: 'full', b: `<div class="xl-split" style="grid-template-columns:minmax(0,1.25fr) minmax(0,1fr)">${plot(bandsSpec({ xl: ['Dez', 'Jun', 'Dez'] }), 'height:210px')}<div>${partsTable(3)}</div></div>` }))}
${tl(Object.assign({}, T.moversL, { auto: true, cls: 'full', b: `<div class="cols2"><div><p class="h4">Höchste</p>${UP.slice(0, 5).map(([nm, v]) => row(nm, sgn(v) + ' %', v, 32)).join('')}</div><div><p class="h4">Niedrigste</p>${DOWN.slice(0, 5).map(([nm, v]) => row(nm, sgn(v) + ' %', v, 32)).join('')}</div></div>` }))}
</div>`;
const b04 = page('Sprint 38 · Board 04 — Bildschirmformate', `
${head('04', 'Eine Größe ist ein Inhalt — auf jedem Bildschirm', 'Die Frage: Wie verhalten sich die Kacheln auf verschiedenen Bildschirmen, lässt sich das im Browser sauber lösen, oder gehört es in eine native App? Dieses Board zeigt, was heute passiert, warum ein Falt-Telefon drei verschiedene Dashboards zeigt, und die Regel, die das ändert. <b>Gebaut wird sie in Sprint 39</b>; entschieden wird sie jetzt, weil Sprint 38 die Inhalte von L und XL schon so baut, dass sie sich nach der Breite der Kachel richten.')}
<div class="mock-board mock-pickbar"><p><b>Empfehlung: A — eine Größe behält ihren Inhalt in jeder Breite; im Browser, keine native App.</b> Ohne Antwort gilt das. Anders mit einem Satz am PR:</p><p>„<b>Kompaktformen behalten</b>“ (Variante B) · „<b>Native App zuerst</b>“ (Variante C)</p></div>
${board('Heute: drei Klassen, zwei davon ohne Größen', 'gemessen in der laufenden App', `<table class="kv">
<tr><th>Fenster</th><th>Dashboard</th><th>Was gezeichnet wird</th><th>Die gespeicherte Größe</th></tr>
<tr><td class="r">ab etwa 755 px</td><td class="r">ab 720 px</td><td>das 12-Spalten-Raster (bis 900 px Dashboard wachsen die Reihen, darüber sind sie fest)</td><td>gilt</td></tr>
<tr><td class="r">600 bis etwa 755 px</td><td class="r">588 bis 720 px</td><td>zwei Spalten „Kompaktformen“</td><td><b>wird ignoriert</b></td></tr>
<tr><td class="r">unter 600 px</td><td class="r">unter 588 px</td><td>eine Spalte „Kompaktformen“</td><td><b>wird ignoriert</b></td></tr>
</table>
<p class="mock-cap">Gemessen: Fenster 1440 → Dashboard 1164 px, 1024 → 755, 820 → 781, 760 → 724 (Raster); 700 → 666, 620 → 588 (zwei Spalten); 430 → 398, 393 → 361, 360 → 328 (eine Spalte).</p>
<div class="mock-cols" style="margin-top:14px">
<div class="mock-col">${tag('before', 'Heute · 393 px')}<br>${ph('ueberblick-393', 393, [[1, 296, 716], [2, 318, 962]], 1180)}</div>
<div class="mock-col">${tag('before', 'Heute · 700 px')}<br>${ph('ueberblick-700', 700, [[1, 250, 640], [3, 590, 28], [2, 236, 865]], 1180)}</div>
</div>
<ul class="mock-find" style="margin-top:10px">
<li>${n(1)}<b>Eine XL-Kachel wird zur kleinsten.</b> „Wertentwicklung nach Kategorien“ ist als XL gespeichert und zeigt am Telefon eine Miniaturlinie — die Kategorien, um die es geht, fehlen ganz.</li>
<li>${n(2)}<b>Eine zweite Zeichnung je Art.</b> „Allokation und Drift“ ist am Telefon eine andere Kachel als auf dem Raster: andere Zeilen, andere Notiz. Jede Art hat so zwei Entwürfe, und nur einer wird gepflegt.</li>
<li>${n(3)}<b>Zwei Spalten ohne Ordnung.</b> Zwischen 600 und 755 px laufen die Kompaktformen in zwei Spalten, wie sie fallen; die Reihenfolge des Dashboards ist nicht mehr zu erkennen.</li>
</ul>
<h3>Was das am Falt-Telefon heißt</h3>
<table class="kv">
<tr><th>Haltung</th><th>Klasse</th><th>Heute</th><th>Mit A</th></tr>
<tr><td>zugeklappt, Frontdisplay</td><td>eine Spalte</td><td>jede große Kachel in ihrer Kompaktform: „sieht klein aus“</td><td>jede Kachel mit dem Inhalt ihrer Größe, untereinander</td></tr>
<tr><td>aufgeklappt, quer</td><td>Raster</td><td>das ganze Dashboard</td><td>unverändert</td></tr>
<tr><td>aufgeklappt, hochkant</td><td>zwei Spalten (oder eine, je nach Breite)</td><td>wieder Kompaktformen, in zwei Spalten</td><td>S halb breit, M, L und XL in voller Breite mit ihrem Inhalt</td></tr>
</table>
<p class="mock-cap">Dasselbe Dashboard zeigt heute beim Drehen und Klappen drei verschiedene Inhalte. Das ist kein Grenzfall des Geräts, sondern die Folge zweier eigener Regeln: „außerhalb des Rasters gilt die Größe nicht“ und die Zwischenklasse mit zwei freien Spalten.</p>`)}
${board('A · Eine Größe ist ein Inhalt, in jeder Breite', 'empfohlen', `<div class="mock-cols">
<div class="mock-col">${tag('rec', 'A · eine Spalte, 393 px')}<br>${phoneCol}</div>
<div class="mock-col">${tag('rec', 'A · zwei Einheiten, 700 px')}<br>${twoUnit}</div>
</div>
<ul class="mock-find" style="margin-top:12px">
<li>${n(1, true)}<b>Die Größe bestimmt den Inhalt, die Breite nur die Anordnung.</b> Eine XL-Kachel zeigt überall ihr Diagramm und ihre Legende: nebeneinander, wo Platz ist, sonst untereinander. Die eigene „Kompaktform“ je Art entfällt.</li>
<li>${n(2, true)}<b>Unter 600 px Fenster: eine Spalte</b>, jede Kachel so hoch wie ihr Inhalt. Eine L-Kachel, die zwei Listen nebeneinander hat, setzt sie untereinander und kürzt sie (drei statt fünf Zeilen), der Rest hinter dem Link.</li>
<li>${n(3, true)}<b>Von 600 px Fenster bis 720 px Dashboard: ein Raster aus zwei Einheiten.</b> S ist eine Einheit breit, M, L und XL zwei. Die Reihenfolge des Dashboards bleibt.</li>
<li>${n(4, true)}<b>Ab 720 px Dashboard: das 12-Spalten-Raster, unverändert.</b></li>
<li>${n(5, true)}<b>Die Größe lässt sich in jeder Klasse umstellen</b> (sie wirkt jetzt überall); verschoben wird weiter nur auf dem 12-Spalten-Raster.</li>
</ul>
<p class="mock-cap">Damit das hält, wird jede Kachel für einen Bereich von Breiten entworfen: S 180 bis 360 px, M und L 288 bis 720 px, XL von 288 px bis zur vollen Breite. Sprint 38 baut die L- und XL-Inhalte bereits so (die Anordnung folgt der Breite der Kachel, nicht der des Fensters); Sprint 39 stellt die Klassen um und nimmt die Kompaktformen heraus.</p>`)}
${board('B · Kompaktformen behalten', 'nicht empfohlen', `<p class="mock-note">Die Klassen bleiben, die Kompaktformen werden einzeln nachgebessert (etwa: XL zeigt am Telefon ihr Diagramm). <b>Warum nicht:</b> es bleiben zwei Entwürfe je Art, also die doppelte Pflege, und jede neue Art braucht wieder beide. Der Größenschalter bleibt am Telefon wirkungslos, und beim Drehen des Geräts wechselt weiter der Inhalt statt nur die Anordnung.</p>`)}
${board('C · Native iOS-App zuerst', 'nicht jetzt', `<p class="mock-note">Die Kacheln als native Widgets und ein natives Dashboard. <b>Warum nicht jetzt:</b></p>
<ul class="mock-find">
<li>${n(1)}<b>Das Problem liegt nicht am Browser.</b> Es entsteht aus den zwei eigenen Regeln oben; A behebt es mit CSS, ohne neue Technik.</li>
<li>${n(2)}<b>Eine native App braucht dieselbe Vorarbeit.</b> Auch dort muss für jede Art feststehen, was S, M, L und XL zeigen. Die Tabelle von Board 03 und die Regel A sind genau diese Vorarbeit; ADR-0062 hält schon fest, dass eine native App dieselben Größen übernimmt.</li>
<li>${n(3)}<b>Sie wäre eine zweite Codebasis</b> mit eigenem Repository, eigener Veröffentlichung und eigener Anmeldung am Server — neben der Web-Oberfläche, die bleibt, weil der Agent und der Desktop sie brauchen.</li>
<li>${n(4)}<b>XL am Frontdisplay</b> zeigt auch nativ nicht mehr als die Breite hergibt: Apple selbst bietet die größte Widget-Größe nur auf dem Tablet an. Mit A steht XL dort als Diagramm über seiner Legende — vollständig, nur gestapelt.</li>
</ul>
<p class="mock-cap">Was die Frage wieder öffnet (steht in Idee I53): wenn nach Sprint 39 am Telefon etwas fehlt, das der Browser nicht kann — Widgets auf dem Home-Bildschirm, Mitteilungen, Arbeiten ohne Verbindung.</p>`)}
`);

const OUT = { '01-heute': b01, '02-chart-sprache': b02, '03-inhalt-l-xl': b03, '04-bildschirmformate': b04 };
for (const [name, html] of Object.entries(OUT)) {
  fs.writeFileSync(path.join(__dirname, name + '.html'), html);
  console.log('built ' + name + '.html');
}
