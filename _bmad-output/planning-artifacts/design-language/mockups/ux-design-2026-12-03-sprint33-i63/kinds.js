// The content table of idea I63: for every widget kind with a grid size,
// what each size shows, slot by slot, and the drawing of each slot.
// Synthetic data only: the figures are the review seed's (priv/demo,
// invented) or invented here; no portfolio figure, name or machine detail.
//
// Slots: h the title line (title, ⓘ, period mark, switch, ⋯), f the
// headline figure, l its one line, c the companions (or, at S, the course
// in miniature), b the course or the list, ft the footer (a warning line,
// the scope, one link).
const nf = (d) => new Intl.NumberFormat('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d });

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
function walk(n, start, drift, vol, seed) {
  const r = rng(seed);
  const out = [start];
  for (let i = 1; i < n; i++) out.push(out[i - 1] * (1 + drift + (r() - 0.5) * vol));
  return out;
}
const yScale = (vals, h, pad, lo, hi) => {
  const min = lo ?? Math.min(...vals);
  const max = hi ?? Math.max(...vals);
  return (v) => pad + (h - 2 * pad) * (1 - (v - min) / (max - min || 1));
};
const pathOf = (vals, w, y, x0 = 0) => vals.map((v, i) => `${i ? 'L' : 'M'}${(x0 + (i * (w - x0)) / (vals.length - 1)).toFixed(1)},${y(v).toFixed(1)}`).join('');

const total = walk(120, 81000, 0.0007, 0.012, 7);
total[total.length - 1] = 88307;
const bench = walk(160, 104, 0.0004, 0.02, 31).map((v, i) => (i > 118 && i < 140 ? v * (1 - 0.006 * Math.min(i - 118, 140 - i)) : v));

function spark(vals, w = 200, h = 26) {
  const y = yScale(vals, h, 3);
  const p = pathOf(vals, w, y);
  return `<svg viewBox="0 0 ${w} ${h}" height="${h}" preserveAspectRatio="none"><path class="ar" d="${p}L${w},${h}L0,${h}Z"/><path class="ln" d="${p}"/></svg>`;
}
function course(vals, w, h, ticks, opts = {}) {
  const y = yScale(vals, h - 14, 6);
  const x0 = 38;
  const p = pathOf(vals, w, y, x0);
  const min = Math.min(...vals), max = Math.max(...vals);
  let g = '';
  for (let i = 0; i <= 3; i++) {
    const v = min + ((max - min) * i) / 3;
    const yy = y(v).toFixed(1);
    g += `<line class="gl" x1="${x0}" x2="${w}" y1="${yy}" y2="${yy}"/><text class="ax" x="0" y="${(+yy + 3).toFixed(1)}">${opts.fmt ? opts.fmt(v) : nf(0).format(v / 1000) + 'k'}</text>`;
  }
  let shades = '';
  (opts.windows || []).forEach(([a, b, run]) => {
    const xa = x0 + (a * (w - x0)) / (vals.length - 1);
    const xb = x0 + (b * (w - x0)) / (vals.length - 1);
    shades += `<rect class="shade${run ? ' run' : ''}" x="${xa.toFixed(1)}" y="0" width="${(xb - xa).toFixed(1)}" height="${h - 14}"/>`;
  });
  const xs = (ticks || []).map((t, i) => `<text class="ax" x="${(x0 + (i * (w - x0 - 34)) / (ticks.length - 1)).toFixed(0)}" y="${h - 1}">${t}</text>`).join('');
  return `<svg viewBox="0 0 ${w} ${h}" height="${h}">${shades}${g}<path class="ar" d="${p}L${w},${h - 14}L${x0},${h - 14}Z"/><path class="ln" d="${p}"/>${xs}</svg>`;
}
function stacked(w, h) {
  const bands = [0.03, 0.08, 0.3, 0.38, 0.21].map((s, k) => walk(120, 81000 * s, 0.0006, 0.02 + k * 0.003, 40 + k));
  const n = bands[0].length;
  const tot = Array.from({ length: n }, (_, i) => bands.reduce((s, b) => s + b[i], 0));
  const top = Math.max(...tot) * 1.05;
  const y = yScale([0, top], h - 14, 4, 0, top);
  const x0 = 38;
  const xi = (i) => (x0 + (i * (w - x0)) / (n - 1)).toFixed(1);
  let base = Array(n).fill(0);
  let out = '';
  for (let k = 0; k <= 3; k++) {
    const v = (top * k) / 3;
    out += `<line class="gl" x1="${x0}" x2="${w}" y1="${y(v).toFixed(1)}" y2="${y(v).toFixed(1)}"/><text class="ax" x="0" y="${(y(v) + 3).toFixed(1)}">${nf(0).format(v / 1000)}k</text>`;
  }
  bands.forEach((b, k) => {
    const t = base.map((v, i) => v + b[i]);
    let d = t.map((v, i) => `${i ? 'L' : 'M'}${xi(i)},${y(v).toFixed(1)}`).join('');
    for (let i = n - 1; i >= 0; i--) d += `L${xi(i)},${y(base[i]).toFixed(1)}`;
    out += `<path class="band${k + 1}" d="${d}Z"/>`;
    base = t;
  });
  out += ['Dez', 'Mär', 'Jun', 'Sep', 'Dez'].map((t, i) => `<text class="ax" x="${(x0 + (i * (w - x0 - 30)) / 4).toFixed(0)}" y="${h - 1}">${t}</text>`).join('');
  return `<svg viewBox="0 0 ${w} ${h}" height="${h}">${out}</svg>`;
}
function cycleChart(w, h) {
  const n = 160;
  const r = rng(56);
  const v = [];
  for (let i = 0; i < n; i++) {
    const c = (i % 48) / 48;
    const cyc = Math.floor(i / 48);
    const top = 1.5 * (1 - cyc * 0.2);
    v.push(1 + cyc * 0.85 + top * Math.exp(-((c - 0.38) ** 2) / 0.018) - 0.35 * Math.exp(-((c - 0.62) ** 2) / 0.01) + (r() - 0.5) * 0.1);
  }
  const y = yScale(v, h - 12, 6, 0.4, 4.4);
  const xs = (i) => (i * (w - 80)) / (n - 1);
  const d = v.map((p, i) => `${i ? 'L' : 'M'}${xs(i).toFixed(1)},${y(p).toFixed(1)}`).join('');
  let out = '';
  [0, 48, 96, 144].forEach((i) => { out += `<line x1="${xs(i).toFixed(1)}" x2="${xs(i).toFixed(1)}" y1="4" y2="${h - 12}" style="stroke:var(--color-warning);stroke-width:1"/>`; });
  const xe = xs(n - 1);
  out += `<rect class="hatch" x="${(xe + 6).toFixed(1)}" y="${y(4.2).toFixed(1)}" width="30" height="${(y(3.3) - y(4.2)).toFixed(1)}" rx="3"/>`;
  out += `<rect class="hatch" x="${(xe + 46).toFixed(1)}" y="${y(2.9).toFixed(1)}" width="26" height="${(y(2.0) - y(2.9)).toFixed(1)}" rx="3"/>`;
  out += ['2016', '2020', '2024', '2028'].map((t, i) => `<text class="ax" x="${(i === 3 ? xe + 34 : xs(i * 48) + 2).toFixed(0)}" y="${h - 1}">${t}</text>`).join('');
  return `<svg viewBox="0 0 ${w} ${h}" height="${h}">${out}<path class="ln" d="${d}"/></svg>`;
}
const track = (pct) => `<svg viewBox="0 0 200 14" height="14"><rect x="0" y="4" width="200" height="6" rx="3" style="fill:var(--color-bg-muted)"/><rect x="0" y="4" width="${pct * 2}" height="6" rx="3" style="fill:var(--color-warning);opacity:.8"/><line x1="30" x2="30" y1="1" y2="13" class="gl"/><line x1="50" x2="50" y1="1" y2="13" class="gl"/></svg>`;

// ---------- the parts a slot holds ----------
const comps = (list) => `<div class="cmp">${list.map(([k, x, s]) => `<div><span class="k">${k}</span><span class="x ${s || ''}">${x}</span></div>`).join('')}</div>`;
const bar = (v, max) => `<span class="bar"><b class="${v >= 0 ? 'up' : 'dn'}" style="width:${((Math.abs(v) / max) * 50).toFixed(1)}%"></b></span>`;
const row = (n, fv, cls = '', opts = {}) => `<div class="row"><span class="n"${opts.title ? ` title="${opts.title}"` : ''}>${opts.dot ? `<i class="dot" style="background:${opts.dot}"></i>` : ''}${n}</span><span class="fv ${cls}">${fv}</span>${opts.bar !== undefined ? bar(opts.bar, opts.max) : ''}</div>`;
const sgnPct = (v) => (v > 0 ? '+' : v < 0 ? '−' : '') + nf(1).format(Math.abs(v)) + ' %';
const sgnEur = (v) => (v > 0 ? '+' : v < 0 ? '−' : '') + nf(2).format(Math.abs(v)) + ' €';
const cl = (v) => (v > 0 ? 'pos' : v < 0 ? 'neg' : '');
const RED = '#dc2626', AMBER = '#d97706';

const MOVERS_UP = [['Allianz SE vinkulierte Namens-Aktien o.N.', 31.4], ['Apple Inc. Registered Shares o.N.', 25.3], ['NVIDIA Corporation Registered Shares DL-,001', 19.9], ['Microsoft Corporation Registered Shares DL-,00000625', 17.1], ['Bitcoin', 12.3]];
const MOVERS_DN = [['iShares Core MSCI World UCITS ETF USD (Acc)', -0.6], ['Vanguard FTSE All-World UCITS ETF USD Acc', 0.3], ['Larkspur Rail AG 4,00 % Anleihe 2031', 1.2]];
const moverRows = (list, n) => list.slice(0, n).map(([nm, v]) => row(nm, sgnPct(v), cl(v), { title: nm, bar: v, max: 32 })).join('');
const OFF = [['Growth', -29.9, -22452.23], ['Global Core', -18.8, -14131.49], ['Platforms', -11.1, -8320.73], ['Stability', -5.7, -4243.67], ['Quality', -5.7, -4243.67]];
const DQ = [['3 Anleihen auf zwei Preisskalen', RED, 'zählen in der Summe hundertfach zu hoch oder zu niedrig'], ['1 Kursreihe gegen ihre Buchungen', RED, 'ein Kurs passt nicht zu seinen Käufen'], ['19 Kurse älter als 7 Tage', AMBER, 'der Wert nutzt den letzten bekannten Kurs'], ['2 ohne Anlageklasse', AMBER, 'fehlen in der Aufteilung nach Klassen'], ['1 Buchung ohne passenden Betrag', AMBER, 'Kontostand und Einstand lesen verschiedene Beträge']];
const DUE = [['08.12.2026', 'Helios Solar Systems SE', 'Ende der Haltefrist'], ['12.12.2026', 'Apple Inc. Registered Shares o.N.', 'Geschäftszahlen'], ['19.12.2026', 'Apple Inc. Registered Shares o.N.', 'Ex-Dividenden-Tag'], ['30.12.2026', 'Helios Solar Systems SE', 'Indexüberprüfung']];
const SALES = [['Brightwater Utilities plc', 'verkauft 24.10.2026 · 460 Tage', 30, '+7,9 % p. a.'], ['Tamarisk Mining Ltd', 'verkauft 25.08.2026 · 600 Tage', -400, '−100,0 % gesamt'], ['Kestrel Bay Resources Inc.', 'verkauft 05.08.2026 · 80 Tage', 151, '+18,7 % gesamt'], ['Wrenfield Gardens AG', 'verkauft 05.08.2026 · 780 Tage', 420, '+17,8 % p. a.'], ['Thornbury Water Fund', 'verkauft 05.05.2025 · 91 Tage', -25, '−4,5 % gesamt']];
const CONTRIB = [['Apple Inc. Registered Shares o.N.', 1916.5], ['Allianz SE vinkulierte Namens-Aktien o.N.', 1675.8], ['Larkspur Rail AG 4,00 % Anleihe 2031', 475], ['Wrenfield Gardens AG', 420], ['Tamarisk Mining Ltd', -400]];
const DIST = [['Bitcoin', -3.2, -24.1], ['Apple Inc. Registered Shares o.N.', -4.8, -12.6], ['Allianz SE vinkulierte Namens-Aktien o.N.', -6.1, -9.8], ['NVIDIA Corporation Registered Shares', -11.4, -27.5], ['iShares Core MSCI World UCITS ETF', -7.9, -14.3], ['Vanguard FTSE All-World UCITS ETF', -8.2, -14.9]];
const REB = [['Sommer-Rücksetzer', [['Halbleiter AG', 18.4], ['Bitcoin', 15.1], ['Netz Versorger', 9.2]]], ['Zollschock', [['Bitcoin', 22.7], ['Apple Inc.', 14.0], ['Welt-ETF', 8.8]]], ['Zinsschock', [['NVIDIA Corp.', 31.5], ['Allianz SE', 12.2], ['Welt-ETF', 9.4]]]];

const dqRows = (n, full) => DQ.slice(0, n).map(([t, c, eff]) => (full ? `<div class="row" style="grid-template-columns:minmax(0,1fr)"><span><i class="dot" style="background:${c}"></i>${t}<br><span class="mut" style="font-size:12px;padding-left:13px">${eff}</span></span></div>` : row(t, '', '', { dot: c }))).join('');
const dueRows = (from, n, what) => DUE.slice(from, from + n).map(([d, nm, w]) => `<div class="row" style="grid-template-columns:auto minmax(0,1fr)"><span class="d">${d}</span><span class="n" title="${nm}">${nm}${what ? ` · <span class="mut">${w}</span>` : ''}</span></div>`).join('');
const offRows = (n, money) => OFF.slice(0, n).map(([nm, d, e]) => (money ? row(nm, `${sgnPct(d).replace(' %', ' pp')} · <span class="mut">${sgnEur(e)}</span>`, 'neg', { bar: d, max: 30 }) : row(nm, sgnPct(d).replace(' %', ' pp'), 'neg'))).join('');

// ---------- the kinds ----------
// Each kind: its key, its German title, its grid sizes today and as
// recommended, its period mark, the slots of each recommended size (as
// drawn) and a short description per size for the table.
const K = [
  {
    key: 'total_value', title: 'Gesamtwert', group: 'Überblick', today: 'S M L', rec: 'S M L', period: '1J',
    S: { f: ['88.307,02', 'EUR'], l: '<span class="pos">+8,0 %</span> TTWROR · 1J', c: spark(total.slice(-60), 200, 24), ft: { w: '⚠ Nicht alles in der Summe', a: 'In Vermögen' } },
    M: { f: ['88.307,02', 'EUR'], l: '<span class="pos">+8,0 %</span> TTWROR · 1J', c: comps([['Ergebnis', '+6.538,40 €', 'pos'], ['IRR', '+9,4 %', 'pos'], ['Cashquote', '21,7 %']]), ft: { w: '⚠ Nicht alles in der Summe', sc: 'Ansicht Alles', a: 'In Vermögen' } },
    L: { f: ['88.307,02', 'EUR'], l: '<span class="pos">+8,0 %</span> TTWROR · 1J', c: comps([['Ergebnis', '+6.538,40 €', 'pos'], ['IRR', '+9,4 %', 'pos'], ['Cashquote', '21,7 %']]), b: (w) => course(total, w, 200, ['Dez', 'Mär', 'Jun', 'Sep', 'Dez']), ft: { w: '⚠ Nicht alles in der Summe', sc: 'Ansicht Alles', a: 'In Vermögen' } },
    d: {
      S: 'f the total and its currency · l the period\'s TTWROR · c the value\'s course in miniature (no axis) · ft the warning line, „In Vermögen“',
      M: 'S, and c three companions: the period\'s result, IRR, cash quote (the old strip\'s cells)',
      L: 'M, and b the value\'s course over the period with its axis',
    },
  },
  {
    key: 'data_quality', title: 'Datenqualität', group: 'Überblick', today: 'S L', rec: 'S M L', add: ['M'],
    S: { f: ['5', 'offene Punkte'], l: '<i class="dot" style="background:#dc2626"></i>3 Anleihen auf zwei Preisskalen', ft: { a: 'Prüfen' } },
    M: { f: ['5', 'offene Punkte'], l: '2 Probleme · 3 Hinweise', c: `<div class="rows">${dqRows(3)}</div>`, ft: { sc: 'gehaltene Wertpapiere', a: 'Wertpapiere prüfen' } },
    L: { f: ['5', 'offene Punkte'], l: '2 Probleme · 3 Hinweise', b: () => `<div class="rows">${dqRows(5, true)}</div>`, ft: { sc: 'gehaltene Wertpapiere und Buchungen', a: 'Wertpapiere prüfen' } },
    d: {
      S: 'f the count of findings · l the most severe finding, short · ft „Prüfen“',
      M: 'S with l the counts by severity, and c the three most severe as counted lines (today\'s desk S)',
      L: 'M, and b every finding with its sentence, what it does to the total under it',
    },
  },
  {
    key: 'due', title: 'Fällig', group: 'Überblick', today: 'S', rec: 'S M', add: ['M'],
    S: { f: ['08.12.2026'], sec: true, l: '<span class="nm" title="Helios Solar Systems SE">Helios Solar Systems SE</span>', ft: { a: '+3 weitere' } },
    M: { f: ['08.12.2026'], sec: true, l: 'Helios Solar Systems SE · Ende der Haltefrist', c: `<div class="rows">${dueRows(1, 3, true)}</div>`, ft: { sc: 'ganzer Katalog · 30 Tage', a: 'Alle Termine' } },
    d: {
      S: 'f the next date · l its security (a name, the one text that may end in „…“) · ft „+n weitere“',
      M: 'S with l its kind of event, and c the next three dates, each with its security',
    },
  },
  {
    key: 'off_target', title: 'Abseits des Ziels', group: 'Überblick', today: 'S L', rec: 'S M L', add: ['M'],
    S: { f: ['5', 'Kategorien'], l: 'außerhalb ±5 pp', ft: { a: 'In Vermögen' } },
    M: { f: ['5', 'Kategorien'], l: 'außerhalb ±5 pp · Plan „Plan“', c: `<div class="rows">${offRows(3)}</div>`, ft: { sc: 'Ansicht Alles', a: 'In Vermögen' } },
    L: { f: ['5', 'Kategorien'], l: 'außerhalb ±5 pp · Plan „Plan“', b: () => `<div class="rows">${offRows(5, true)}</div>`, ft: { sc: 'Ansicht Alles', a: 'In Vermögen' } },
    d: {
      S: 'f the count of categories · l the threshold · ft „In Vermögen“',
      M: 'S with the plan in l, and c the three largest drifts in pp',
      L: 'M, and b every category with its drift as a bar and in money',
    },
  },
  {
    key: 'performance', title: 'Wertentwicklung', group: 'Performance', today: 'S L XL (+ Zeile)', rec: 'S L XL (+ Zeile)', period: '1J',
    S: { f: ['+8,0 %'], sign: 'pos', l: 'TTWROR · Ansicht Alles', c: spark(total.slice(-80), 200, 24), ft: { a: 'Ganze Ansicht' } },
    L: { f: ['+8,0 %'], sign: 'pos', l: 'TTWROR · Ansicht Alles', c: comps([['Tief', '79.890 €'], ['Hoch', '88.540 €'], ['IRR', '+9,4 %', 'pos']]), b: (w) => course(total, w, 200, ['Dez', 'Mär', 'Jun', 'Sep', 'Dez']), ft: { sc: 'Ansicht Alles', a: 'Ganze Ansicht' } },
    d: {
      S: 'f the period\'s TTWROR · l its basis (TTWROR, the view) · c the course in miniature · ft „Ganze Ansicht“',
      L: 'S, and c lowest value, highest value, IRR · b the value\'s course with its axis',
      XL: 'L, and b the course stacked by category with its legend table (Wert, Anteil, Veränd.)',
    },
  },
  {
    key: 'movers', title: 'Tops und Flops', group: 'Performance', today: 'S L', rec: 'S M L', add: ['M'], period: '1J',
    S: { f: ['+31,4 %'], sign: 'pos', l: 'Höchste · <span class="nm" title="Allianz SE vinkulierte Namens-Aktien o.N." style="max-width:70%">Allianz SE vinkulierte Namens-Aktien o.N.</span>', c: `<div class="rows">${row('Niedrigste · iShares Core MSCI World UCITS ETF', '−0,6 %', 'neg')}</div>`, ft: { a: 'In Vermögen' } },
    M: { fromF: true, b: () => `<div class="cols2"><div><p class="h4">Höchste</p>${moverRows(MOVERS_UP, 3)}</div><div><p class="h4">Niedrigste</p>${moverRows(MOVERS_DN, 3)}</div></div>`, ft: { a: 'In Vermögen' } },
    L: { fromF: true, sw: ['Kursrendite', 'Beitrag'], b: () => `<div class="cols2"><div><p class="h4">Höchste</p>${moverRows(MOVERS_UP, 5)}</div><div><p class="h4">Niedrigste</p>${moverRows(MOVERS_DN, 3)}</div></div><p class="mut" style="font-size:12px;margin:8px 0 0">28 ohne Kursrendite</p>`, ft: { sc: 'Ansicht Alles', a: 'In Vermögen' } },
    d: {
      S: 'f the highest price return · l its name · c the lowest as one row · ft „In Vermögen“',
      M: 'no figure: b from the figure\'s line, the three highest and the three lowest price returns with their bars',
      L: 'M with the switch Kursrendite / Beitrag in h, five and five, and what is left out as a line',
    },
  },
  {
    key: 'snapshots', title: 'Snapshots', group: 'Performance', today: 'S M', rec: 'S M',
    S: { f: ['+0,7 %'], sign: 'pos', l: 'seit 04.09.2026 · der einzige', c: spark(total.slice(-50, -10), 200, 24), ft: { a: 'Vergleichen' } },
    M: { f: ['+0,7 %'], sign: 'pos', l: 'real seit 04.09.2026 · „Herbst-Stand“', c: comps([['Eingefroren', '+0,4 %', 'pos'], ['Kosten seitdem', '4,90 €'], ['Ausgelassen', '1 Position']]), ft: { sc: '1 Snapshot', a: 'Vergleichen' } },
    d: {
      S: 'f the real TTWROR since the latest snapshot · l its date and how many · c the course in miniature · ft „Vergleichen“',
      M: 'S with the snapshot\'s name in l, and c the frozen holdings\' return, the costs since, what is left out (today M only adds the name: a size that adds nothing)',
    },
  },
  {
    key: 'allocation_drift', title: 'Allokation und Drift', group: 'Allokation', today: 'L', rec: 'L',
    L: { fromF: true, b: () => `<table class="tab"><tr><th>Kategorie</th><th class="r">Ist</th><th class="r">Soll</th><th class="r">Drift</th><th class="r">≈ zum Soll</th></tr>${[['Stability', 9.3, 15, -5.7, '+4.243,67'], ['Growth', 35.1, 65, -29.9, '+22.452,23'], ['Crypto', 3.4, 5, -1.6, ''], ['Cash', 21.6, 20, 1.6, '']].map(([n, i, s, d, z]) => `<tr><td>${n}</td><td class="r">${nf(1).format(i)} %</td><td class="r">${nf(1).format(s)} %</td><td class="r ${Math.abs(d) >= 5 ? 'neg' : 'mut'}">${sgnPct(d).replace(' %', ' pp')}</td><td class="r">${z ? z + ' €' : ''}</td></tr>`).join('')}</table><p class="mut" style="font-size:12px;margin:8px 0 0">≈ zum Soll: nur Anzeige, kein Auftrag</p>`, ft: { sc: 'Plan „Plan“ auf Strategies', a: 'Ziele bearbeiten' } },
    d: { L: 'no figure: b from the figure\'s line, the top level\'s table (Ist, Soll, Drift, ≈ zum Soll) · ft the plan, „Ziele bearbeiten“' },
  },
  {
    key: 'crashes', title: 'Crashes im Vergleich', group: 'Risiko', today: 'L', rec: 'L',
    L: { f: ['−11,5 %'], sign: 'neg', sw: ['Im Depot', 'Katalog'], l: 'Sommer-Rücksetzer · seit 09.07.2026 · läuft', c: comps([['Niedrigste im Depot', '−4,0 %', 'neg'], ['Erholt', '—']]), b: () => `<table class="tab"><tr><th>Fenster</th><th class="r">Benchmark</th><th class="r">Niedrigste</th><th class="r">Erholt</th></tr><tr><td>Sommer-Rücksetzer</td><td class="r neg">−11,5 %</td><td class="r neg">−4,0 %</td><td class="r">—</td></tr><tr><td>Synthetischer Dip</td><td class="r neg">−2,4 %</td><td class="r neg">−3,1 %</td><td class="r">13.11.</td></tr></table>`, ft: { sc: 'Benchmark Welt-ETF · Preise', a: 'Alle Fenster' } },
    d: { L: 'f the newest window\'s fall · l its name, start and state · c the lowest held return over it, recovered · b the windows\' table · ft the benchmark, „Alle Fenster“' },
  },
  {
    key: 'bitcoin_cycle', title: 'Bitcoin-Zyklus', group: 'Analysen', today: 'L XL', rec: 'L XL',
    L: { f: ['02.07.2026 – 05.07.2027'], sec: true, l: 'Nächstes Tief · 300,00 – 382,93 USD · n = 3 · läuft', c: '<div class="cmp" style="height:auto"><div><span class="k">Nächstes Top · n = 4 · offen</span><span class="x">04.09.2027 – 02.01.2029</span><span class="k">4.500,00 – 5.599,50 USD</span></div></div>', ft: { sc: 'Ferncoin · Analog-Band, keine Prognose', a: 'Ganze Ansicht' } },
    d: {
      L: 'f the next low\'s window, both ends · l its price range, n and state · c the next top\'s window and range · ft „Ganze Ansicht“',
      XL: 'L, and b the cycle chart with the halvings and both bands',
    },
  },
  {
    key: 'sale_review', title: 'Verkaufsrückblick', group: 'Analysen', today: 'L (+ Zeile)', rec: 'L (+ Zeile)',
    L: { fromF: true, b: () => `<div class="rows">${SALES.map(([n, s, e, p]) => `<div class="row"><span class="n" title="${n}">${n}<br><span class="mut" style="font-size:12px">${s}</span></span><span class="fv ${cl(e)}" style="text-align:right">${sgnEur(e)}<br><span style="font-size:12px">${p}</span></span></div>`).join('')}</div>`, ft: { w: '⚠ 1 Verkauf ohne Wechselkurs', sc: 'alle Depots', a: 'Alle Trades' } },
    d: { L: 'no figure: b from the figure\'s line, the five newest closed trades · ft the warning line, „Alle Trades“' },
  },
  {
    key: 'distance_to_high', title: 'Abstand zum Hoch', group: 'Analysen', today: 'L XL', rec: 'L XL',
    L: { fromF: true, b: () => `<table class="tab"><tr><th>Wertpapier</th><th class="r">Zum Hoch</th><th class="r">Rückgang 1J</th></tr>${DIST.map(([n, a, b]) => `<tr><td style="max-width:200px;overflow:hidden;text-overflow:ellipsis">${n}</td><td class="r neg">${sgnPct(a)}</td><td class="r neg">${sgnPct(b)}</td></tr>`).join('')}</table>`, ft: { sc: 'Ansicht Alles · 52 Wochen', a: 'Wertpapiere' } },
    d: { L: 'no figure: b the held securities by their distance to the 52-week high, with the largest drawdown', XL: 'L with more rows and the names whole' },
  },
  {
    key: 'crash_chart', title: 'Crash-Chart', group: 'Risiko', today: 'L XL', rec: 'L XL', period: '1J',
    L: { f: ['112,40', 'USD'], l: 'Welt-ETF · Schlusskurs 02.12.2026', c: comps([['Erster', '117,20'], ['Tief', '104,10'], ['Hoch', '121,90']]), b: (w) => course(bench.slice(-120), w, 190, ['Dez', 'Mär', 'Jun', 'Sep', 'Dez'], { fmt: (v) => nf(0).format(v), windows: [[78, 100, true], [20, 28]] }), ft: { sc: 'Benchmark Welt-ETF', a: 'Risiko' } },
    d: { L: 'f the last close · l the benchmark and its date · c the first, lowest and highest close · b the closes with the windows shaded', XL: 'L, and b each window named on the chart' },
  },
  {
    key: 'rebounders', title: 'Erholer nach Crashes', group: 'Risiko', today: 'L XL', rec: 'L XL',
    L: { fromF: true, sw: ['Im Depot', 'Katalog'], b: () => `<div class="cols3">${REB.map(([w, l]) => `<div><p class="h4">${w}</p>${l.map(([n, v]) => row(n, sgnPct(v), 'pos', { bar: v, max: 32 })).join('')}</div>`).join('')}</div>`, ft: { sc: '3 Monate ab dem eigenen Tief · keine Prognose', a: 'Risiko' } },
    d: { L: 'no figure: b the last three ended windows side by side, three rebounders each with their bars', XL: 'L with five each' },
  },
  {
    key: 'key_figures', title: 'Kennzahlen des Portfolios', group: 'Risiko', today: 'M (+ Zeile)', rec: 'M (+ Zeile)',
    M: { f: ['14,2 %'], l: 'Volatilität · annualisiert · 1 Jahr', c: comps([['Max. Drawdown', '−18,3 %', 'neg'], ['Risikobereinigt', '0,62']]), ft: { a: 'Risiko' } },
    d: { M: 'f the volatility · l its basis · c the maximum drawdown and the risk-adjusted return · ft „Risiko“' },
  },
  {
    key: 'concentration', title: 'Klumpenrisiko', group: 'Risiko', today: 'S (+ Zeile)', rec: 'S (+ Zeile)',
    S: { f: ['820', 'HHI'], l: 'mäßig · von 0 bis 10.000', c: track(41), ft: { a: 'Risiko' } },
    d: { S: 'f the HHI · l its band · c the band\'s track · ft „Risiko“' },
  },
  {
    key: 'wealth_key_figures', title: 'Kennzahlen', group: 'Vermögen', today: 'S M (+ Zeile)', rec: 'S M (+ Zeile)', period: '1J',
    S: { f: ['88.307,02', 'EUR'], l: 'Wertpapiere 69.128 € · Cash 19.179 €', ft: { a: 'Vermögen' } },
    M: { f: ['88.307,02', 'EUR'], l: 'Wertpapiere 69.128 € · Cash 19.179 €', c: comps([['Ergebnis', '+6.538,40 €', 'pos'], ['TTWROR', '+8,0 %', 'pos'], ['IRR', '+9,4 %', 'pos']]), ft: { sc: 'Ansicht Alles', a: 'Vermögen' } },
    d: { S: 'f the total incl. cash · l its split into securities and cash · ft „Vermögen“', M: 'S, and c the period\'s result, TTWROR and IRR' },
  },
  {
    key: 'contribution', title: 'Beitrag je Position', group: 'Vermögen', today: 'L XL (+ Zeile)', rec: 'L XL (+ Zeile)', period: '1J',
    L: { f: ['+6.538,40', 'EUR'], sign: 'pos', l: 'Ergebnis im Zeitraum · Summe der Beiträge', b: () => `<div class="rows">${CONTRIB.map(([n, v]) => row(n, sgnEur(v), cl(v), { title: n, bar: v, max: 2000 })).join('')}</div>`, ft: { sc: 'Ansicht Alles', a: 'In Vermögen' } },
    d: { L: 'f the period\'s result (the table\'s sum row) · l its basis · b the five largest contributions with their bars', XL: 'L with eight in two columns, each with its start and end value' },
  },
  {
    key: 'cash_accounts', title: 'Verrechnungskonten', group: 'Vermögen', today: 'S (+ Zeile)', rec: 'S (+ Zeile)',
    S: { title: 'Cash', f: ['19.178,75', 'EUR'], l: '4 Konten · Cashquote 21,7 %', ft: { a: 'Konten' } },
    d: { S: 'h headed „Cash“ (as today) · f the view\'s cash · l how many accounts and the cash quote · ft „Konten“' },
  },
];

// Kinds drawn only at „Zeile“ (full width, content height): not in the
// content table, which concerns the grid sizes.
const ROW_ONLY = ['summary_line (Kennzahlen-Zeile)', 'allocation (Allokation)', 'snapshot_comparison (Vergleich gegen einen Snapshot)', 'snapshot_list (Snapshot-Liste)', 'own_rules (Eigene Regeln)', 'crash_section (Crashes)', 'top_holdings (Größte Einzelpositionen)', 'asset_class_limits (Anlageklassen-Obergrenzen)', 'data_notes (Datenhinweise)', 'positions (Positionen)'];

module.exports = { K, ROW_ONLY, spark, course, stacked, cycleChart, comps, row, moverRows, MOVERS_UP, MOVERS_DN, total, bench, nf, sgnPct, sgnEur, cl, dueRows, dqRows, offRows, REB };
