// Builds 01-dips-im-vergleich.html (`node build.js`). Every figure is synthetic.
'use strict';
const fs = require('fs');
const path = require('path');

const pct = (v) => `${v > 0 ? '+' : '−'}${String(Math.abs(v)).replace('.', ',')} %`;
const heat = (v, full) => `--h:${Math.min(60, Math.round((Math.abs(v) / full) * 60))}%`;
const col = (tag, cls, tile, w, text) => `<div class="mock-col"><span class="mock-tag mock-tag--${cls}">${tag}</span>${tile}<p class="mock-cap" style="max-width:${w}px">${text}</p></div>`;
const seg = (on, ...names) => `<span class="seg43">${names.map((n) => `<span${n === on ? ' class="on"' : ''}>${n}</span>`).join('')}</span>`;

// Per window: name, dates. Per row: [fall, rise in 3 months, days back or null], or null when the security has no close.
const windows = [['Winter C', 'läuft'], ['Herbst B', '10.24'], ['Sommer B', '07.24'], ['Frühjahr B', '03.23'], ['Jahr A', '01.22'], ['Sommer A', '09.20']];
const market = ['Markt (Vergleich)', [[-8, null, null], [-12, 11, 88], [-6, 7, 31], [-7, 9, 44], [-21, 14, 175], [-6, 8, 29]]];
const rows = [
  ['Probe Medizin', [[-3, null, null], [-13, 12, 95], [-2, 4, 9], [-4, 7, 20], [-9, 11, 40], [-1, 3, 4]], '4 von 5', '4 von 5'],
  ['Muster Versorger', [[-4, null, null], [-8, 9, 52], [-5, 6, 30], [-5, 8, 38], [-14, 9, 210], [-7, 5, 60]], '4 von 5', '3 von 5'],
  ['Welt ETF', [[-9, null, null], [-13, 12, 90], [-6, 7, 31], [-8, 10, 45], [-20, 13, 170], [-7, 9, 30]], '1 von 5', '1 von 5'],
  ['Muster Robotik', [[-9, null, null], [-10, 15, 70], [-7, 9, 45], null, null, null], '1 von 2', '1 von 2'],
  ['Beispiel Netz AG', [[-14, null, null], [-19, 24, 60], [-11, 18, 20], [-13, 21, 25], [-30, 26, 120], [-12, 17, 22]], '0 von 5', '5 von 5'],
];
const n = (cell, mode) => {
  if (!cell) return '<td class="none">zu jung</td>';
  const [fall, rise, back] = cell;
  if (mode === 'f') return `<td class="f" style="${heat(fall, 30)}">${pct(fall)}</td>`;
  if (rise === null) return '<td class="none">läuft</td>';
  return `<td class="r" style="${heat(rise, 30)}">${pct(rise)}<small>${back} T</small></td>`;
};
const table = (mode, count) => `<table class="heat44"><colgroup><col style="width:${count > 3 ? 190 : 150}px">${windows.slice(0, count).map(() => '<col>').join('')}<col style="width:${count > 3 ? 130 : 92}px"></colgroup><thead><tr><th>Wertpapier</th>${windows.slice(0, count).map(([a, b]) => `<th>${a}<small>${b}</small></th>`).join('')}<th>${mode === 'f' ? 'Weniger gefallen' : 'Früher zurück'}</th></tr></thead><tbody>
<tr class="ref"><td>${market[0]}</td>${market[1].slice(0, count).map((c) => n(c, mode)).join('')}<td class="none">—</td></tr>
${rows.map(([name, cells, less, sooner]) => `<tr><td>${name}</td>${cells.slice(0, count).map((c) => n(c, mode)).join('')}<td><b>${mode === 'f' ? less : sooner}</b></td></tr>`).join('\n')}
</tbody></table>`;
const tile = (size, mode, count, foot) => `<div class="t43 t43--${size}"><div class="t"><span>Dips im Vergleich</span><span class="sw44">${seg(mode === 'f' ? 'Gefallen' : 'Erholt', 'Gefallen', 'Erholt')}${count > 3 ? seg('Ab 5 %', 'Ab 5 %', 'Ab 10 %') + seg('Im Depot', 'Im Depot', 'Katalog') : ''}</span></div>${table(mode, count)}<div class="ft">${foot}</div></div>`;
const phone = `<div class="t43 t43--phone"><div class="t"><span>Dips im Vergleich</span>${seg('Gefallen', 'Gefallen', 'Erholt')}</div>
<div class="ph44"><div class="r2 muted"><span>Winter C, läuft</span><span>Herbst B</span><span>Sommer B</span></div>
${[[market[0], market[1], ''], ...rows.slice(0, 3)].map(([name, cells, less]) => `<div class="r1"><span>${name}</span><span class="muted">${less}</span></div><div class="r2">${cells.slice(0, 3).map((c) => `<span class="f" style="${heat(c[0], 30)}">${pct(c[0])}</span>`).join('')}</div>`).join('')}</div>
<div class="ft">2 weitere · in voller Größe</div></div>`;

const wash = (x, w, strong, label) => `<rect x="${x}" y="22" width="${w}" height="150" fill="var(--color-danger)" fill-opacity="${strong ? 0.26 : 0.09}"/><line x1="${x}" x2="${x}" y1="22" y2="172" stroke="var(--color-danger)" stroke-opacity="${strong ? 0.8 : 0.35}"/><line x1="${x + w}" x2="${x + w}" y1="22" y2="172" stroke="var(--color-danger)" stroke-opacity="${strong ? 0.8 : 0.35}"/>${label ? `<text x="${x + 2}" y="15">${label}</text>` : ''}`;
const line = 'M0 120 30 112 60 104 74 122 96 106 130 88 170 78 200 66 232 92 262 112 292 138 330 122 360 104 400 86 432 74 470 62 486 78 512 64 548 52 566 64 584 53 620 44 646 70 680 52 716 38 748 60 772 50 800 46';
const chart = (dips) => `<svg viewBox="0 0 860 200" role="img" aria-label="Schlusskurse des Vergleichs mit markierten Rückgängen, synthetisch">
${[60, 110, 160].map((y) => `<line x1="0" x2="820" y1="${y}" y2="${y}" stroke="var(--color-border)"/>`).join('')}
${dips ? wash(60, 48, false, '') + wash(470, 44, false, '') + wash(548, 40, false, '') : ''}${wash(200, 236, true, 'Jahr A')}${wash(620, 62, true, 'Herbst B')}${dips ? wash(716, 84, false, 'Winter C') : ''}
<path d="${line}" fill="none" stroke="var(--color-accent)" stroke-width="2"/><text x="0" y="195">2020</text><text x="786" y="195">heute</text></svg>`;
const sw = (o) => `<i style="background:color-mix(in srgb, var(--color-danger) ${o}%, transparent);border:1px solid var(--color-danger)"></i>`;
const chartTile = (title, dips, legend) => `<div class="t43 t43--l" style="min-height:0"><div class="t"><span>${title}</span>${dips ? seg('Ab 5 %', 'Ab 5 %', 'Ab 10 %') : ''}</div>${chart(dips)}<ul class="leg43">${legend.map(([o, name, fall]) => `<li>${sw(o)}<span>${name}</span><b class="num">${fall}</b></li>`).join('')}</ul></div>`;

const one = `<div class="mock-board"><h2>① „Dips im Vergleich“ <small>wer hält sich, wer ist schnell zurück</small></h2>
<p class="mock-note">Eine Zeile je Wertpapier, eine Spalte je Rückgang, der neueste zuerst. „Gefallen“ zeigt die Kursrendite vom Hoch bis zum Tief des Markts, „Erholt“ den Anstieg vom eigenen Tief in drei Monaten und nach wie vielen Tagen der alte Kurs wieder da war. Die letzte Spalte zählt nur abgeschlossene Rückgänge und nennt immer, wie viele es waren.</p>
<div class="mock-cols">
${col('A · empfohlen, XL, „Gefallen“', 'rec', tile('xl', 'f', 6, 'Kursrendite in EUR · heute gehaltene Wertpapiere · kein Urteil'), 1200, 'Eine Spalte „Weniger gefallen: 4 von 5“ heißt: in vier von fünf abgeschlossenen Rückgängen fiel das Papier weniger als der Markt.')}
${col('A · L, „Erholt“', 'rec', tile('l44', 'r', 3, 'Anstieg in 3 Monaten · darunter Tage bis zurück'), 588, '„Früher zurück“ zählt, wie oft das Papier seinen alten Kurs vor dem Markt wieder hatte.')}
${col('A · am Telefon', 'rec', phone, 359, 'Der Name mit der Zählung, darunter die drei neuesten Rückgänge.')}
</div>
<p class="mock-note" style="margin-top:14px"><b>B, „ohne Zählung“:</b> dieselbe Tabelle ohne die letzte Spalte. Dann muss jeder die Zeilen selbst auszählen. <b>Verworfen:</b> eine Punktzahl oder ein Durchschnitt über alle Rückgänge. Fünf Fälle tragen keine Note.</p></div>`;

const two = `<div class="mock-board"><h2>② Das Crash-Chart zeigt auch die Dips <small>zwei Stärken, eine Regel</small></h2>
<p class="mock-note">Ein Rückgang beginnt am letzten Hoch und endet, wenn der alte Kurs wieder erreicht ist. Ab 10 % ist er wie bisher ein Crash, ab 5 % künftig ein Dip. Alle bisherigen Fenster behalten Anfang, Ende und Namen.</p>
<div class="mock-cols">
${col('Heute', 'before', chartTile('Crash-Chart', false, [[26, 'Herbst B · Okt 2024 bis Jan 2025', '−12 %'], [26, 'Jahr A · Jan 2022 bis Dez 2022', '−21 %']]), 588, 'Vier kleinere Rückgänge sind im Kurs zu sehen und nirgends benannt.')}
${col('Neu', 'rec', chartTile('Dips und Crashes', true, [[9, 'Winter C · Dip · seit Nov 2026, läuft', '−8 %'], [26, 'Herbst B · Crash · Okt 2024 bis Jan 2025', '−12 %'], [9, 'Sommer B · Dip · Jul bis Aug 2024', '−6 %'], [9, 'Frühjahr B · Dip · Mär bis Apr 2023', '−7 %']]), 588, 'Crash kräftig, Dip blass. Die Liste nennt die Art auch als Wort.')}
</div></div>`;

const kinds = [
  ['Crash-Chart', 'bleibt', 'Zeigt zusätzlich die Dips und heißt „Dips und Crashes“.'],
  ['Crashes im Vergleich', 'geht auf in „Dips im Vergleich“', 'Fenster, Fall des Markts und der größte Verlierer stehen dort als Spalte, erste Zeile und Zelle.'],
  ['Erholer nach Crashes', 'geht auf in „Dips im Vergleich“', 'Drei Listen nebeneinander werden die Ansicht „Erholt“.'],
  ['Crashes (Abschnitt)', 'bleibt', 'Ein Fenster im Detail, mit allen drei Listen.'],
];
const three = `<div class="mock-board"><h2>③ Aus vier Crash-Widgets werden drei <small>was schon auf einem Dashboard steht, wird umgezogen</small></h2>
<p class="mock-note">Ein gespeichertes „Crashes im Vergleich“ oder „Erholer nach Crashes“ wird beim Update an derselben Stelle und in derselben Größe zu „Dips im Vergleich“, der Erholer gleich in der Ansicht „Erholt“.</p>
<table class="facts" style="width:1200px;border-collapse:collapse"><tbody>${kinds.map(([a, b, c]) => `<tr><td style="padding:7px 10px;border-bottom:1px solid var(--color-border)"><b>${a}</b></td><td style="padding:7px 10px;border-bottom:1px solid var(--color-border)">${b}</td><td style="padding:7px 10px;border-bottom:1px solid var(--color-border)" class="muted">${c}</td></tr>`).join('')}</tbody></table></div>`;

const html = `<!doctype html>
<html lang="de" data-theme="light" data-accent="violet"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sprint 44 · Board 01 — Dips im Vergleich</title>
<link rel="stylesheet" href="../../../../../priv/static/app.css"><link rel="stylesheet" href="board.css"></head><body>
<div class="mock-board"><h1>Sprint 44 · Board 01 — Dips im Vergleich <span class="mock-synth">SYNTHETISCH</span></h1>
<div class="mock-pickbar"><p><b>Zu entscheiden ist ①.</b> Schweigen übernimmt A. „ohne Zählung“ lässt die letzte Spalte weg. ② und ③ zeigen die Form.</p></div></div>
${one}${two}${three}
</body></html>`;
fs.writeFileSync(path.join(__dirname, '01-dips-im-vergleich.html'), html.replace(/[ \t]+$/gm, '') + '\n');
console.log('wrote 01-dips-im-vergleich.html');
