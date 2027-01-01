// Builds 02-cashflow.html (`node 02-cashflow.build.js`). Every figure is synthetic.
'use strict';
const fs = require('fs');
const path = require('path');

const num = (v, sign) => {
  const text = Math.abs(v).toLocaleString('de-DE', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  return `${v < 0 ? '−' : sign ? '+' : ''}${text}`;
};
const dash = '<span class="muted">–</span>';
const MONTHS = ['Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez'];

// A section's years: [year, ...one amount per series]; the open year's months by number.
const SETS = {
  income: {
    heads: ['Dividenden', 'Zinsen', 'Gesamt'],
    parts: [['p1', 'Dividenden', 0, 1], ['p2', 'Zinsen', 1, 1]],
    years: [[2026, 2410.4, 318.2, 2728.6], [2025, 2184.15, 402.75, 2586.9], [2024, 1730.0, 455.1, 2185.1], [2023, 1188.3, 210.0, 1398.3], [2022, 640.55, 0, 640.55]],
    open: 2025,
    months: { 1: [0, 33.5, 33.5], 2: [84.2, 0, 84.2], 3: [212.6, 33.5, 246.1], 4: [128.0, 0, 128.0], 5: [612.45, 33.5, 645.95], 6: [240.3, 67.0, 307.3], 7: [96.1, 33.5, 129.6], 8: [88.0, 0, 88.0], 9: [224.9, 67.0, 291.9], 11: [142.6, 33.5, 176.1], 12: [355.0, 101.25, 456.25] },
  },
  flows: {
    heads: ['Einzahlungen', 'Auszahlungen', 'Netto'],
    parts: [['p1', 'Einzahlungen', 0, 1], ['p2', 'Auszahlungen', 1, -1], ['pn', 'Netto', 2, 1]],
    years: [[2026, 9600, 2000, 7600], [2025, 14400, 18250, -3850], [2024, 12000, 0, 12000], [2023, 8400, 1500, 6900], [2022, 21500, 0, 21500]],
    open: 2025,
    months: { 1: [1200, 0, 1200], 2: [1200, 0, 1200], 3: [1200, 0, 1200], 4: [1200, 6000, -4800], 5: [1200, 0, 1200], 6: [1200, 0, 1200], 7: [1200, 0, 1200], 8: [1200, 12250, -11050], 9: [1200, 0, 1200], 10: [1200, 0, 1200], 11: [1200, 0, 1200], 12: [1200, 0, 1200] },
  },
  costs: {
    heads: ['Gebühren', 'Steuern', 'Gesamt'],
    parts: [['p1', 'Gebühren', 0, 1], ['p2', 'Steuern', 1, 1]],
    years: [[2026, 64.9, 402.3, 467.2], [2025, 118.4, 655.05, 773.45], [2024, 96.0, 288.4, 384.4], [2023, 71.2, 104.75, 175.95], [2022, 148.5, 0, 148.5]],
    open: null,
  },
  realized: {
    heads: ['Realisiert'],
    parts: [['pg', 'Gewinn', 0, 1], ['pl', 'Verlust', 0, 1]],
    signed: true,
    years: [[2026, 842.1], [2025, -1264.35], [2024, 2210.0], [2023, 318.4]],
    open: null,
  },
};

const cell = (v, set, last) => {
  const signed = set.signed;
  const cls = signed ? (v < 0 ? ' class="down"' : ' class="up"') : '';
  return `<td${cls}>${last ? '<b>' : ''}${num(v, signed)}${last ? '</b>' : ''}</td>`;
};
const table = (set, open) => `<table><thead><tr><th>Jahr</th>${set.heads.map((h) => `<th>${h}</th>`).join('')}</tr></thead><tbody>${set.years
  .map(([year, ...v]) => {
    const row = `<tr${year === open ? ' class="open"' : ''}><td><span class="ch"></span>${year}</td>${v.map((x, i) => (x === 0 && i < v.length - 1 ? `<td>${dash}</td>` : cell(x, set, i === v.length - 1))).join('')}</tr>`;
    if (year !== open) return row;
    return row + MONTHS.map((m, i) => `<tr class="m"><td>${m}</td>${(set.months[i + 1] || v.map(() => 0)).map((x) => (x === 0 ? `<td>${dash}</td>` : cell(x, set))).join('')}</tr>`).join('');
  })
  .join('')}</tbody></table>`;

// On a phone a year is a row as every section's table there: its name and its sum, the parts under it.
const pairs = (v, set) => v.slice(0, -1).map((x, i) => (x === 0 ? '' : `<i style="font-style:normal"><span>${set.heads[i]}</span>${num(x)}</i>`)).join('');
const line = (name, v, set, kind) => {
  const sum = v[v.length - 1];
  const empty = v.every((x) => x === 0);
  const lead = empty ? dash : `<b class="${set.signed ? (sum < 0 ? 'down' : 'up') : ''}">${set.signed ? '' : kind === 'm' ? '' : `<em>${set.heads[v.length - 1]}</em>`}${num(sum, set.signed)}</b>`;
  return `<div class="rw ${kind}"><div><span>${kind === 'm' ? '' : '<span class="ch"></span>'}${name}</span>${lead}</div>${empty || v.length === 1 ? '' : `<p>${pairs(v, set)}</p>`}</div>`;
};
const rows = (set, open) => `<div>${set.years
  .map(([year, ...v]) => line(year, v, set, year === open ? 'open' : '') + (year === open ? MONTHS.map((m, i) => line(m, set.months[i + 1] || v.map(() => 0), set, 'm')).join('') : ''))
  .join('')}</div>`;

const step = (max) => {
  const p = 10 ** Math.floor(Math.log10(max / 3));
  return [1, 2, 5, 10].map((f) => f * p).find((s) => max / s <= 4);
};
const plot = (set, open, width) => {
  const rows = open ? MONTHS.map((m, i) => [width > 400 ? m : m[0], ...(set.months[i + 1] || set.heads.map(() => 0))]) : set.years.slice().reverse();
  const bars = rows.map(([, ...v]) => {
    let up = 0;
    let dn = 0;
    return set.parts.map(([cls, , i, dir]) => {
      const x = v[i] * dir;
      if (set.signed && (cls === 'pg') !== x >= 0) return null;
      if (cls === 'pn') return [cls, x, x];
      const from = x >= 0 ? up : dn;
      if (x >= 0) up += x; else dn += x;
      return [cls, from, from + x];
    }).filter((b) => b && (b[0] === 'pn' || b[1] !== b[2]));
  });
  const all = bars.flat().flatMap(([, a, b]) => [a, b]).concat(0);
  const s = step(Math.max(...all) - Math.min(...all));
  const hi = Math.ceil(Math.max(...all) / s) * s;
  const lo = Math.floor(Math.min(...all) / s) * s;
  const y = (v) => ((hi - v) / (hi - lo)) * 100;
  const ticks = [];
  for (let t = lo; t <= hi + s / 2; t += s) ticks.push(t);
  const w = 100 / rows.length;
  return `<div class="plot"><p class="cap"><b>${open ? `${open} nach Monaten` : 'Nach Jahren'}</b>${set.parts.map(([c, n]) => `<span><i class="${c}${c === 'pn' ? ' net' : ''}"></i>${n}</span>`).join('')}</p>
<div class="box"><div class="ys">${ticks.map((t) => `<span style="top:${y(t)}%">${t < 0 ? '−' : ''}${Math.abs(t).toLocaleString('de-DE')}</span>`).join('')}</div>
<div class="ar">${ticks.map((t) => `<u${t === 0 ? ' class="z"' : ''} style="top:${y(t)}%"></u>`).join('')}${bars.map((b, i) => b.map(([c, a, z]) => (c === 'pn' ? `<s class="pn" style="left:${i * w + w * 0.1}%;width:${w * 0.8}%;top:calc(${y(a)}% - 1px);height:3px"></s>` : `<s class="${c}" style="left:${i * w + w * 0.2}%;width:${w * 0.6}%;top:${y(Math.max(a, z))}%;height:${Math.abs(y(a) - y(z))}%"></s>`)).join('')).join('')}</div>
<div class="xs">${rows.map(([n]) => `<span>${n}</span>`).join('')}</div></div></div>`;
};
const years = (key, width) => `<div class="yr">${(width > 400 ? table : rows)(SETS[key], SETS[key].open)}${plot(SETS[key], SETS[key].open, width)}</div>`;
const warn = (text) => `<div class="wa">⚠ ${text} · <a>Wechselkurse →</a></div>`;
const section = (size, title, body, foot) => `<div class="sec sec--${size}"><div class="hd"><span>${title}<i>ⓘ</i></span><span class="dots">⤢ ···</span></div>${body}<div class="ft">${foot}</div></div>`;
const pair = (title, note, body, foot) => `<div class="mock-board"><h2>${title} <small>${note}</small></h2><div class="mock-cols">${['desk', 'phone'].map((size) => `<div><span class="mock-tag">${size === 'desk' ? '1200 px' : '393 px'}</span>${section(size, title.replace(/^. /, ''), body(size), foot)}</div>`).join('')}</div></div>`;
const wide = (size) => (size === 'desk' ? 440 : 327);

const top = [['Welt ETF', 1204.1, 100], ['Muster Versorger', 388.9, 32], ['Zinsen', 318.2, 26], ['Probe Medizin', 265.2, 22], ['Beispiel Netz AG', 120.0, 10]];
const bars = `<div><h3>Top-Beiträge, brutto</h3>${top.map(([n, v, w]) => `<div class="br"><span>${n}</span><b>${num(v)}</b><em><i style="width:${w}%"></i></em></div>`).join('')}</div>`;
const pos = [['Beispiel Netz AG', '4', '12.11.2026', 120.0, 18.0, 102.0, '118,32 USD'], ['Muster Versorger', '4', '03.12.2026', 388.9, 102.56, 286.34], ['Probe Medizin', '2', '28.07.2026', 265.2, 69.95, 195.25], ['Welt ETF', '8', '15.12.2026', 1204.1, 222.3, 981.8], ['Zinsen', '12', '31.12.2026', 318.2, 83.92, 234.28]];
const posDesk = `<div><h3>Je Position</h3><table class="tb"><thead><tr><th>Wertpapier</th><th>Zahlungen</th><th>Letzte</th><th>Brutto</th><th>Steuer</th><th>Netto</th></tr></thead><tbody>${pos.map(([n, c, d, g, t, e, f]) => `<tr><td>${n}</td><td>${c}</td><td>${d}</td><td>${num(g)}</td><td>${num(t)}</td><td><b>${num(e)}</b>${f ? `<small>${f}</small>` : ''}</td></tr>`).join('')}</tbody></table></div>`;
const posPhone = `<div><h3>Je Position, netto</h3>${pos.slice(0, 3).map(([n, c, d, g, t, e]) => `<div class="rw"><div>${n}<b>${num(e)}</b></div><p><i style="font-style:normal"><span>Brutto</span>${num(g)}</i><i style="font-style:normal"><span>Steuer</span>${num(t)}</i><i style="font-style:normal"><span>Zahlungen</span>${c}</i><i style="font-style:normal"><span>Letzte</span>${d}</i></p></div>`).join('')}<p style="margin:10px 0 0;font-size:14px"><span class="more">Alle 5 anzeigen</span></p></div>`;

const trades = [['Probe Medizin', '12.02.2024 → 04.11.2026', 996, 12, 1840.0, 2612.4, '+13,8 %', 772.4, '+42,0 %'], ['Muster Robotik', '03.03.2026 → 21.08.2026', 171, 40, 980.0, 1049.7, '–', 69.7, '+7,1 %'], ['Beispiel Netz AG', '10.01.2023 → 14.05.2025', 855, 100, 3120.0, 1855.65, '−19,9 %', -1264.35, '−40,5 %']];
const cls = (v) => (String(v).startsWith('−') || v < 0 ? 'down' : v === '–' ? 'muted' : 'up');
const kpis = `<div class="kp"><div><span>Realisiert</span><b class="up">+2.106,15 EUR</b></div><div><span>Trefferquote, 14 Trades</span><b>64,3 %</b></div><div><span>Haltedauer, Ø</span><b>512 Tage</b></div></div>`;
const tradesDesk = `<div><h3>Abgeschlossene Trades</h3><table class="tb"><thead><tr><th>Wertpapier</th><th style="text-align:left">Gekauft → verkauft</th><th>Tage</th><th>Stück</th><th>Einstand</th><th>Erlös</th><th>p. a.</th><th>Ergebnis</th></tr></thead><tbody>${trades.map(([n, d, h, q, b, p, pa, r, pc]) => `<tr><td>${n}</td><td style="text-align:left">${d}</td><td>${h}</td><td>${q}</td><td>${num(b)}</td><td>${num(p)}</td><td class="${cls(pa)}">${pa}</td><td class="${cls(r)}"><b>${num(r, true)}</b><small class="${cls(pc)}">${pc}</small></td></tr>`).join('')}</tbody></table><p style="margin:10px 0 0;font-size:14px"><span class="more">Alle 14 anzeigen</span></p></div>`;
const tradesPhone = `<div><h3>Abgeschlossene Trades</h3>${trades.slice(0, 2).map(([n, d, h, q, b, p, pa, r, pc]) => `<div class="rw"><div>${n}<b class="${cls(r)}">${num(r, true)}</b></div><p><i style="font-style:normal">${d}</i><i style="font-style:normal"><span>Rendite</span>${pc}</i>${pa === '–' ? '' : `<i style="font-style:normal"><span>p. a.</span>${pa}</i>`}<i style="font-style:normal"><span>Einstand</span>${num(b)}</i><i style="font-style:normal"><span>Erlös</span>${num(p)}</i></p></div>`).join('')}<p style="margin:10px 0 0;font-size:14px"><span class="more">Alle 14 anzeigen</span></p></div>`;

const after = [['Probe Medizin', '04.11.2026', '12 × 217,70', 217.7, '+3,1 %', 'läuft', 'läuft', '+4,0 %'], ['Muster Robotik', '21.08.2026', '40 × 26,24', 26.31, '−1,2 %', '+4,4 %', 'läuft', '+6,9 %'], ['Beispiel Netz AG', '14.05.2025', '100 × 18,56', 18.6, '−6,0 %', '−11,3 %', '−14,8 %', '+2,5 %']];
const chooser = '<span class="sg"><span class="on">Ohne</span><span>Fester Zins</span><span>Wertpapier</span><span>Anschlusskauf</span></span>';
const pcls = (v) => (v === 'läuft' ? 'muted' : cls(v));
const afterDesk = `<table class="tb"><thead><tr><th>Wertpapier</th><th style="text-align:left">Verkauf</th><th>Startkurs</th><th>1M</th><th>3M</th><th>12M</th><th>Bis heute</th></tr></thead><tbody>${after.map(([n, d, q, c, ...s]) => `<tr><td>${n}</td><td style="text-align:left">${d}<small>${q}</small></td><td>${num(c)}</td>${s.map((v) => `<td class="${pcls(v)}">${v}</td>`).join('')}</tr>`).join('')}</tbody></table>`;
const afterPhone = after.map(([n, d, q, c, ...s]) => `<div class="rw"><div>${n}</div><p><i style="font-style:normal">${d} · ${q}</i></p><p class="four">${['1M', '3M', '12M', 'Bis heute'].map((h, i) => `<i><span>${h}</span><b class="${pcls(s[i])}">${s[i]}</b></i>`).join('')}</p></div>`).join('');

const html = `<!doctype html>
<html lang="de" data-theme="light" data-accent="violet"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sprint 45 · Board 02: Cashflow als Dashboard</title>
<link rel="stylesheet" href="../../../../../priv/static/app.css"><link rel="stylesheet" href="02-cashflow.css"></head><body>
<div class="mock-board"><h1>Sprint 45 · Board 02: „Cashflow“ als Dashboard <span class="mock-synth">SYNTHETISCH</span></h1>
<p class="mock-note">Fünf Abschnitte in „Zeile“, in der Reihenfolge des Start-Dashboards. Die Tabelle hat eine Zeile je Jahr, das neueste zuerst, und eine Spalte je Reihe. Ein Jahr klappt seine zwölf Monate auf, und das Bild daneben (auf dem Telefon darüber) zeigt dann dieselben Monate. Ein Monat ohne Buchung zeigt „–“.</p></div>
${pair('① Erträge', '2025 aufgeklappt', (s) => `${warn('1 Zahlung ohne Wechselkurs, in keiner Summe: CHF')}${years('income', wide(s))}<div class="two">${bars}${s === 'desk' ? posDesk : posPhone}</div>`, 'EUR · alle Jahre · alle Portfolios')}
${pair('② Ein- & Auszahlungen', 'Auszahlungen unter der Nulllinie, der Strich ist das Netto', (s) => years('flows', wide(s)), 'EUR · alle Jahre · alle Portfolios')}
${pair('③ Kosten', 'zugeklappt', (s) => years('costs', wide(s)), 'EUR · alle Jahre · alle Portfolios')}
${pair('④ Trades', 'drei Zahlen, das Ergebnis je Jahr, dann die Liste', (s) => `${kpis}${years('realized', wide(s))}${s === 'desk' ? tradesDesk : tradesPhone}`, 'EUR · alle Jahre · alle Portfolios')}
${pair('⑤ Nach dem Verkauf', 'der Vergleich wird im Widget gewählt', (s) => `${chooser}${s === 'desk' ? afterDesk : afterPhone}`, 'alle Jahre · alle Portfolios')}
</body></html>`;
fs.writeFileSync(path.join(__dirname, '02-cashflow.html'), html.replace(/[ \t]+$/gm, '') + '\n');
console.log('wrote 02-cashflow.html');
