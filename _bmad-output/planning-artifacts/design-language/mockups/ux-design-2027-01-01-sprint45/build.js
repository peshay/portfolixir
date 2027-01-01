// Builds 01-rendite-je-monat-und-handel.html (`node build.js`). Every figure
// is synthetic: a formula makes it, no portfolio.
'use strict';
const fs = require('fs');
const path = require('path');

const MONTHS = ['Jan', 'Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez'];
const de = (v, places) => v.toFixed(places).replace('.', ',').replace(/\B(?=(\d{3})+(?!\d))(?<!,\d*)/g, '.');
const signed = (v, places) => {
  const text = de(Math.abs(v), places);
  return Number(v.toFixed(places)) === 0 ? text : (v > 0 ? '+' : '−') + text;
};
const seg = (on, ...names) => `<span class="seg">${names.map((n) => `<span${n === on ? ' class="on"' : ''}>${n}</span>`).join('')}</span>`;
const head = (title, on, ...names) => `<div class="hd"><span>${title}</span>${seg(on, ...names)}<i>···</i></div>`;
const col = (tag, tile, cap, w) => `<div class="col"><span class="tag">${tag}</span>${tile}${cap ? `<p class="cap" style="max-width:${w}px">${cap}</p>` : ''}</div>`;

// -- ① the months ------------------------------------------------------------

// A month's return in %, null before the first booking, in the gap of 2023
// and after today.
const ret = (year, m) => {
  if (year === 2019 && m < 3) return undefined;
  if (year === 2023 && (m === 5 || m === 6)) return null;
  if (year === 2027 && m > 0) return undefined;
  const wave = Math.sin(year * 3.7 + m * 2.1) * 4.1 + Math.cos(year + m * 5.3) * 2.6 + 0.6;
  return Math.round(wave * 10) / 10;
};
const partial = (year, m) => (year === 2019 && m === 3) || (year === 2027 && m === 0);
const years = [2027, 2026, 2025, 2024, 2023, 2022, 2021, 2020, 2019].map((year) => {
  const returns = MONTHS.map((_, m) => ret(year, m));
  const known = returns.filter((r) => typeof r === 'number');
  const held = 30000 + (year - 2019) * 9000;
  return {
    year,
    returns,
    results: returns.map((r) => (typeof r === 'number' ? (held * r) / 100 : r)),
    product: (known.reduce((p, r) => p * (1 + r / 100), 1) - 1) * 100,
    sum: known.reduce((s, r) => s + (held * r) / 100, 0),
  };
});
const step = (r) => [1, 2, 4, 6, 10].filter((top) => Math.abs(r) > top).length + 1;
const sign = (v, places) => (Number(v.toFixed(places)) === 0 ? '' : v > 0 ? 'up' : 'down');
const cell = (y, m, unit, tag, label) => {
  const r = y.returns[m];
  const name = label ? `<small>${MONTHS[m]}${partial(y.year, m) ? '*' : ''}</small>` : '';
  if (r === undefined) return `<${tag} class="cell none">${name}${label ? '&nbsp;' : ''}</${tag}>`;
  if (r === null) return `<${tag} class="cell none">${name}–</${tag}>`;
  const v = unit === '%' ? r : y.results[m];
  const places = unit === '%' ? 1 : 0;
  const shade = sign(v, places) ? `${sign(v, places)} h${step(r)}` : '';
  return `<${tag} class="cell ${shade}">${name}${signed(v, places)}${!label && partial(y.year, m) ? '*' : ''}</${tag}>`;
};
const total = (y, unit) => {
  const v = unit === '%' ? y.product : y.sum;
  return `<span class="fig ${sign(v, unit === '%' ? 1 : 0)}">${signed(v, unit === '%' ? 1 : 0)} ${unit}</span>`;
};
// A half year with no month between the first booking and today is left out.
const halfHeld = (y, m) => y.returns.slice(m < 6 ? 0 : 6, m < 6 ? 6 : 12).some((r) => r !== undefined);
const blocks = (unit, count) => `<div class="years">${years.slice(0, count).map((y) => `<div class="block"><div class="year"><b>${y.year}</b>${total(y, unit)}</div><div class="months">${MONTHS.map((_, m) => (halfHeld(y, m) ? cell(y, m, unit, 'div', true) : '')).join('')}</div></div>`).join('')}</div>`;
const table = (unit, count) => `<table class="cal45"><thead><tr><th></th>${MONTHS.map((m) => `<th>${m}</th>`).join('')}<th>Jahr</th></tr></thead><tbody>${years.slice(0, count).map((y) => `<tr><td class="year"><b>${y.year}</b></td>${MONTHS.map((_, m) => cell(y, m, unit, 'td', false)).join('')}<td>${total(y, unit)}</td></tr>`).join('')}</tbody></table>`;
const monthly = (size, unit, body, foot) => `<div class="tile tile--${size}">${head('Rendite je Monat', `in ${unit}`, 'in %', 'in €')}${body}<div class="ft">${foot}</div></div>`;
const FOOT_L = 'Alles · ganze Jahre · 5 frühere in voller Größe · * angebrochener Monat';
const FOOT_ROW = 'Alles · ganze Jahre · * angebrochener Monat';

const one = `<h2>① „Rendite je Monat“ <small>L und Zeile</small></h2>
<p class="note">Jede Zelle ist ein Monat, die Zahl steht immer darin. Die Farbe folgt ihrem Vorzeichen, die Stärke in festen Stufen der Monatsrendite: bis 1, 2, 4, 6, 10 % und darüber. „in €“ tauscht die Zahl und lässt die Stufen stehen, denn feste Stufen in Euro hätten in jedem Depot eine andere Bedeutung. Das Jahr trägt keine Fläche: Es misst sich nicht an Monaten.</p>
<div class="cols">
${col('L bei 1200 px, „in %“', monthly('l', '%', blocks('%', 4), FOOT_L), 'Zwei Reihen mit je sechs Monaten, das Jahr davor; ein Halbjahr ganz ohne Monat bleibt weg. Dreizehn Spalten ließen in dieser Kachel 37 px je Monat, „−1.234“ braucht 45.', 588)}
${col('L bei 1200 px, „in €“', monthly('l', '€', blocks('€', 4), FOOT_L), 'Derselbe Aufbau in beiden Einheiten: Der Umschalter verschiebt nichts.', 588)}
${col('Zeile bei 1200 px', monthly('row', '%', table('%', 9), FOOT_ROW), 'Ab 720 px Kachelbreite eine Zeile je Jahr und jedes Jahr. So liest man auch einen Monat über die Jahre. „–“ heißt: nichts gehalten. Leer heißt: vor der ersten Buchung oder noch nicht da.', 1200)}
${col('L bei 393 px, „in %“', monthly('phone', '%', blocks('%', 4), FOOT_L), 'Das Jahr steht mit seiner Zahl über den Monaten, so bleiben 51 px je Zelle.', 359)}
${col('L bei 393 px, „in €“', monthly('phone', '€', blocks('€', 4), FOOT_L), 'Ab 10.000 € in einem Monat steht die ganze Tabelle „in Tsd. €“, die Fußzeile sagt es.', 359)}
${col('Zeile bei 393 px', monthly('phone', '%', blocks('%', 9), FOOT_ROW), 'Wie L, mit jedem Jahr. Nichts scrollt zur Seite.', 359)}
</div>
<p class="note" style="margin-top:16px"><b>Verworfen:</b> dreizehn Spalten in L mit kleinerer Schrift (unter 12 px), ein seitlicher Scroll am Telefon (das Jahr verschwände aus dem Blick) und vier Reihen mit je drei Monaten (ein Jahr wäre doppelt so hoch).</p>`;

// -- ② the trades --------------------------------------------------------------

const trades = Array.from({ length: 12 }, (_, m) => ({
  buys: Math.round(Math.abs(Math.sin(m * 1.9 + 0.4)) * 5200 + 300),
  sells: m % 3 === 1 ? Math.round(Math.abs(Math.cos(m * 1.3)) * 4300 + 500) : 0,
  buyCount: 1 + ((m * 5) % 4),
  sellCount: m % 3 === 1 ? 1 + (m % 2) : 0,
}));
const LABELS = ['Feb', 'Mär', 'Apr', 'Mai', 'Jun', 'Jul', 'Aug', 'Sep', 'Okt', 'Nov', 'Dez', '2027'];
const add = (key) => trades.reduce((s, t) => s + t[key], 0);
const plot = (unit, wide, height) => {
  const [up, down, ticks] = unit === 'Volumen' ? ['buys', 'sells', [6000, 3000, 0, 3000]] : ['buyCount', 'sellCount', [4, 2, 0, 2]];
  const top = ticks[0];
  const bottom = ticks[3] * (unit === 'Volumen' ? 1.7 : 1.1);
  const y = (v) => ((top - v) / (top + bottom)) * 100;
  const values = ticks.map((t, i) => (i === 3 ? -t : t));
  return `<div class="plot"${height ? ` style="flex:none;height:${height}px"` : ''}><div class="y">${values.map((v) => `<span style="top:${y(v)}%">${de(Math.abs(v), 0)}</span>`).join('')}</div>
<div class="area">${values.map((v) => `<i class="rule${v === 0 ? ' zero' : ''}" style="top:${y(v)}%"></i>`).join('')}${trades.map((t, m) => `<i class="bar buy" style="left:${(m + 0.16) * (100 / 12)}%;width:${0.68 * (100 / 12)}%;top:${y(t[up])}%;height:${y(0) - y(t[up])}%"></i>${t[down] ? `<i class="bar sell" style="left:${(m + 0.16) * (100 / 12)}%;width:${0.68 * (100 / 12)}%;top:${y(0)}%;height:${y(-t[down]) - y(0)}%"></i>` : ''}`).join('')}</div>
<div class="x">${LABELS.map((l, m) => (wide || m % 3 === 2 ? `<span style="left:${(m + 0.5) * (100 / 12)}%">${l}</span>` : '')).join('')}</div></div>`;
};
const sums = (unit) => unit === 'Volumen'
  ? `<div class="sums"><span><i class="buy"></i>Käufe <b>${de(add('buys'), 0)} €</b></span><span><i class="sell"></i>Verkäufe <b>${de(add('sells'), 0)} €</b></span></div>`
  : `<div class="sums"><span><i class="buy"></i>Käufe <b>${add('buyCount')}</b></span><span><i class="sell"></i>Verkäufe <b>${add('sellCount')}</b></span></div>`;
const beside = `<div class="beside"><div><small>Gebühren</small><b>38,40 €</b></div><div><small>Steuern</small><b>112,07 €</b></div><div><small>Ein-/Auslieferungen</small><b>2 / 0</b></div><div><small>Ohne Wechselkurs</small><b>1</b></div></div>`;
const FOOT = 'Alles · je Monat <span class="more" style="float:right">Buchungen →</span>';
const activity = (size, unit, parts) => `<div class="tile tile--${size}">${head('Handelsaktivität', unit, 'Volumen', 'Anzahl')}${sums(unit)}${parts.join('')}<div class="ft">${FOOT}</div></div>`;
const two = `<h2>② „Handelsaktivität“ <small>M, L und Zeile</small></h2>
<p class="note">Käufe nach oben, Verkäufe nach unten, auf einer Skala. Violett und Grau, bei jeder Akzentfarbe: Grün und Rot gehören Gewinn und Verlust, und ein Kauf ist kein Gewinn. Die Balken folgen dem Zeitraum, immer je Monat; einen angeschnittenen Monat nennt der Tooltip mit seinen Tagen. Gebühren und Steuern stehen daneben und in keiner Summe. Ob das viel oder wenig ist, steht nirgends.</p>
<div class="cols">
${col('M bei 1200 px, „Volumen“', activity('m', 'Volumen', [plot('Volumen', true)]), '', 588)}
${col('M bei 1200 px, „Anzahl“', activity('m', 'Anzahl', [plot('Anzahl', true)]), '', 588)}
${col('L bei 1200 px', activity('l', 'Volumen', [plot('Volumen', true), beside]), 'L nennt dazu, was in keinem Balken steht. Die neuesten Buchungen stehen nicht darunter: Dafür gibt es kein Bauteil, die Fußzeile führt in die Buchungen.', 588)}
${col('M bei 393 px', activity('phone', 'Volumen', [plot('Volumen', false, 190)]), '', 359)}
${col('L bei 393 px', activity('phone', 'Volumen', [plot('Volumen', false, 190), beside]), '', 359)}
${col('Zeile bei 1200 px', activity('row', 'Volumen', [plot('Volumen', true, 260), beside, '<span class="more">▸ Daten als Tabelle</span>']), 'Die Tabelle hat je Monat Käufe, Verkäufe, ihre Anzahl, Gebühren und Steuern. Am Telefon steht sie als Zeilen.', 1200)}
${col('Zeile bei 393 px', activity('phone', 'Volumen', [plot('Volumen', false, 190), beside, '<span class="more">▸ Daten als Tabelle</span>']), '', 359)}
</div>`;

const html = `<!doctype html>
<html lang="de" data-theme="light" data-accent="violet"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sprint 45 · Board 01 · Rendite je Monat und Handelsaktivität</title>
<link rel="stylesheet" href="../../../../../priv/static/app.css"><link rel="stylesheet" href="board.css"></head><body>
<h1>Sprint 45 · Board 01 · Rendite je Monat und Handelsaktivität <span class="synth">SYNTHETISCH</span></h1>
<p class="note">Was die beiden Widgets rechnen, steht in ADR-0063. Dieses Board entscheidet die Form, in jeder Größe bei 1200 und bei 393 px.</p>
${one}
${two}
</body></html>`;
fs.writeFileSync(path.join(__dirname, '01-rendite-je-monat-und-handel.html'), html.replace(/[ \t]+$/gm, '') + '\n');
console.log('wrote 01-rendite-je-monat-und-handel.html');
