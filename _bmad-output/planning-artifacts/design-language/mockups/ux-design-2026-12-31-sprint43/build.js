// Builds 01-antworten-auf-einen-blick.html (`node build.js`). Every figure is synthetic.
'use strict';
const fs = require('fs');
const path = require('path');

const C = { etf: '#0891b2', stock: '#2563eb', gold: '#b45309', bond: '#16a34a', crypto: '#f59e0b', cash: '#0ea5e9', sec: '#7c3aed', rest: '#94a3b8' };
const bar = (parts) => `<div class="bar43">${parts.map(([, w, c]) => `<span style="width:${w}%;background:${c}"></span>`).join('')}</div>`;
const legend = (parts, two) => `<ul class="leg43${two ? ' leg43--two' : ''}">${parts.map(([n, w, c]) => `<li><i style="background:${c}"></i><span>${n}</span><b class="num">${String(w).replace('.', ',')} %</b></li>`).join('')}</ul>`;
const s = (title, body, foot) => `<div class="t43 t43--s"><div class="t">${title}</div>${body}<div class="ft">${foot}</div></div>`;
const col = (tag, cls, tile, cap) => `<div class="mock-col"><span class="mock-tag mock-tag--${cls}">${tag}</span>${tile}<p class="mock-cap" style="max-width:${cap.w || 288}px">${cap.t}</p></div>`;

const two = [['Wertpapiere', 88, C.sec], ['Cash', 12, C.cash]];
const three = [['Wertpapiere', 82, C.sec], ['Kryptowährung', 6, C.crypto], ['Cash', 12, C.cash]];
const classes = [['ETF', 46, C.etf], ['Aktie', 24, C.stock], ['Anleihe', 8, C.bond], ['Kryptowährung', 6, C.crypto], ['Rohstoff', 4, C.gold], ['Cash', 12, C.cash]];
const short = [...classes.slice(0, 3), ['2 weitere Klassen', 10, C.rest], classes[5]];

const one = `<div class="mock-board"><h2>① „Kennzahlen“ zeigt, woraus das Vermögen besteht <small>statt den Gesamtwert ein zweites Mal</small></h2>
<p class="mock-note">Der Gesamtwert steht in „Gesamtwert“. „Kennzahlen“ behält den Balken und füllt ihn mit den Anlageklassen, die der Katalog schon kennt. Balken und Legende rechnen auf derselben Basis: alles bewertete Vermögen samt Cash.</p>
<div class="mock-cols">
${col('Heute', 'before', s('Kennzahlen', `<div class="big">50.000,00 €</div>${bar(two)}${legend(two)}`, 'Alles · heute'), { t: 'Der Gesamtwert steht direkt daneben noch einmal.' })}
${col('A · empfohlen, Größe S', 'rec', s('Kennzahlen', `${bar(short)}${legend(short)}`, 'Alles · Anteil am Gesamtwert'), { t: 'Die drei größten Klassen, der Rest in einer Zeile, und Cash.' })}
${col('B, Größe S', 'alt', s('Kennzahlen', `${bar(three)}${legend(three)}`, 'Alles · Anteil am Gesamtwert'), { t: 'Ruhiger, sagt aber nicht, wie viel in einzelnen Aktien steckt.' })}
${col('A · empfohlen, Größe M', 'rec', `<div class="t43 t43--m"><div class="t">Kennzahlen</div>${bar(classes)}${legend(classes, true)}<div class="cmp43"><span>Ergebnis <b class="num up">+4.200,00 €</b></span><span>TTWROR <b class="num up">+9,1 %</b></span><span>IRR <b class="num up">+8,7 %</b></span></div><div class="ft">Alles · 1 Jahr</div></div>`, { w: 588, t: 'Alle Klassen, dazu wie heute Ergebnis, TTWROR und IRR. Eine Klasse ohne Bestand fehlt.' })}
</div></div>`;

const chart = `<svg viewBox="0 0 1160 210" role="img" aria-label="Gestapelter Wert je Kategorie, synthetisch">
${[40, 90, 140].map((y) => `<line x1="0" x2="1110" y1="${y}" y2="${y}" stroke="var(--color-border)"/>`).join('')}
<path d="M0 190V150C200 140 380 146 560 128S920 116 1110 104V190Z" fill="${C.bond}" fill-opacity=".45" stroke="${C.bond}"/>
<path d="M0 150C200 140 380 146 560 128S920 116 1110 104V52C920 66 740 84 560 82S200 104 0 112Z" fill="${C.etf}" fill-opacity=".45" stroke="${C.etf}"/>
<path d="M0 112C200 104 380 84 560 82S920 66 1110 52V26C920 44 740 60 560 62S200 88 0 98Z" fill="${C.sec}" fill-opacity=".45" stroke="${C.sec}"/>
<text x="1118" y="44">60k</text><text x="1118" y="94">40k</text><text x="1118" y="144">20k</text><text x="0" y="206">Jan</text><text x="1080" y="206">Dez</text></svg>`;
const head = (pin) => `<div class="t"><span>Wertentwicklung</span><span style="display:flex;gap:10px;align-items:center"><span class="seg43"><span>Rendite</span><span class="on">Wert</span></span><span class="seg43"><span>Gesamt</span><span class="on">Kategorien</span><span>Wertpapiere</span></span>${pin}</span></div>`;
const twoB = `<div class="mock-board"><h2>② „Wertentwicklung“ merkt sich die Ansicht <small>ein Klick, einmal</small></h2>
<p class="mock-note">Weichen die Schalter von der gemerkten Ansicht ab, erscheint daneben „Ansicht merken“. Ein Klick speichert sie mit dem Widget, wie die Stecknadel den Zeitraum. Sie gilt dann auf jedem Gerät. <b>Verworfen:</b> jeden Schalterdruck still zu speichern. Ein kurzer Blick auf die Rendite würde sonst die Ansicht ändern.</p>
<span class="mock-tag mock-tag--rec">A · empfohlen</span>
<div class="t43 t43--row">${head('<span class="pin43">Ansicht merken</span>')}${chart}<div class="ft">Alles · 1 Jahr</div></div></div>`;

const drift = (d) => `<span class="${d < 0 ? 'down' : 'up'}">${d < 0 ? '−' : '+'}${String(Math.abs(d).toFixed(1)).replace('.', ',')} pp</span>`;
const row = (n, i, t, d, m, more) => `<tr><td>${n}${more ? '<span class="chev">›</span>' : ''}</td><td class="num">${i}</td><td class="num">${t}</td><td class="num">${drift(d)}</td><td class="num">${m}</td></tr>`;
const l1 = `<div class="t43 t43--l"><div class="t">Allokation und Drift</div><table class="tb43"><thead><tr><th>Kategorie</th><th class="num">Ist</th><th class="num">Soll</th><th class="num">Drift</th><th class="num">≈ zum Soll</th></tr></thead><tbody>
${row('Welt', '63,0 %', '60,0 %', 3, '−1.500 €', 1)}${row('Themen', '13,0 %', '15,0 %', -2, '+1.000 €', 1)}${row('Anleihen', '12,0 %', '15,0 %', -3, '+1.500 €', 1)}${row('Cash', '12,0 %', '10,0 %', 2, '−1.000 €')}</tbody></table>
<p class="muted" style="margin:6px 0 0;font-size:12.5px">≈ zum Soll: nur Anzeige, kein Auftrag</p><div class="ft">Plan „Beispielplan“ · 0 ab ±5 pp</div></div>`;
const pos = (n, i, t, d, u, p) => `<tr><td>${n}</td><td class="num">${i}</td><td class="num">${t}</td><td class="num">${drift(d)}</td><td class="num">${u}<br><small>${p}</small></td></tr>`;
const l2 = `<div class="t43 t43--l"><div class="t">Allokation und Drift</div><div class="crumb">‹ Alle · <b>Themen</b> · Ist 13,0 % · Soll 15,0 %</div><table class="tb43"><thead><tr><th>Wertpapier</th><th class="num">Ist</th><th class="num">Soll</th><th class="num">Drift</th><th class="num">≈ zum Soll</th></tr></thead><tbody>
${pos('Beispiel Netz AG', '6,0 %', '7,0 %', -1, '+5 Stück', '≈ 500 € · Kurs 100,00 € vom 30.12.')}${pos('Muster Robotik', '4,0 %', '5,0 %', -1, '+20 Stück', '≈ 500 € · Kurs 25,00 € vom 30.12.')}${pos('Probe Medizin', '3,0 %', '3,0 %', 0, '0 Stück', 'Kurs 60,00 € vom 30.12.')}</tbody></table>
<p class="muted" style="margin:6px 0 0;font-size:12.5px">≈ zum Soll: nur Anzeige, kein Auftrag. Ohne eigenes Soll steht „anteilig“ an der Zeile.</p><div class="ft">Plan „Beispielplan“</div></div>`;
const three3 = `<div class="mock-board"><h2>③ „Allokation und Drift“ öffnet eine Kategorie <small>bis zum Wertpapier, mit Stückzahl und Kurs</small></h2>
<p class="mock-note">Ein Klick auf eine Zeile ersetzt die Tabelle durch die Ebene darunter, „‹ Alle“ führt zurück. Auf der letzten Ebene stehen Stückzahl, Betrag, Kurs und Kursdatum.</p>
<div class="mock-cols">${col('Ebene 1', 'rec', l1, { w: 588, t: 'Jede Zeile nennt ihren Betrag, auch unter ±5 pp. Das liefert schon die Korrektur vom 31.12.' })}${col('Nach dem Klick auf „Themen“', 'rec', l2, { w: 588, t: 'Die Stückzahl ist Rechnung aus Drift und letztem Kurs (ADR-0023), ohne Gebühren und Steuern.' })}</div></div>`;

const cyc = (after) => `<svg viewBox="0 0 556 250" role="img" aria-label="Zyklus, synthetisch">
${[50, 110, 170].map((y) => `<line x1="0" x2="520" y1="${y}" y2="${y}" stroke="var(--color-border)"/>`).join('')}
<rect x="196" y="120" width="20" height="66" fill="${C.crypto}" fill-opacity=".14" stroke="${C.crypto}"/><text x="150" y="112">Tief-Band, vorbei</text>
<rect x="440" y="${after ? 26 : 40}" width="26" height="${after ? 62 : 34}" fill="${C.etf}" fill-opacity=".14" stroke="${C.etf}"/><text x="392" y="18">nächstes Hoch</text>
<path d="M0 150C30 120 60 96 90 60C110 40 120 78 140 92S180 118 204 134S224 168 238 178S252 160 262 150" fill="none" stroke="var(--color-accent)" stroke-width="2"/>
<circle cx="238" cy="178" r="5" fill="${after ? 'var(--color-accent)' : 'var(--color-bg-elevated)'}" stroke="var(--color-accent)" stroke-width="2"/><text x="226" y="202">Tief bisher</text>${after ? `<path d="M238 178L440 26M238 178L466 88" stroke="${C.etf}" stroke-dasharray="4 4" fill="none"/>` : ''}
<line x1="262" x2="262" y1="30" y2="222" stroke="var(--color-text-muted)" stroke-dasharray="2 4"/><text x="250" y="240">heute</text></svg>`;
const four = `<div class="mock-board"><h2>④ „Bitcoin-Zyklus“ rechnet mit dem Tief bisher <small>vorläufig, sobald das Tief-Band vorbei ist</small></h2>
<p class="mock-note">Heute zählt ein Tief erst, wenn der Zyklus mit dem nächsten Halving endet. Künftig zählt das tiefste Tief ab dem Ende des Tief-Bands als vorläufiger Anker für das nächste Hoch. Ein noch tieferer Kurs verschiebt ihn. Das Tief-Band selbst bleibt stehen, sonst würde es an dem Kurs gemessen, der es verschoben hat.</p>
<div class="mock-cols">${col('Heute', 'before', `<div class="t43 t43--l"><div class="t">Bitcoin-Zyklus</div>${cyc(false)}<div class="ft">Nächstes Tief · erreicht · Zeitraum vorbei</div></div>`, { w: 588, t: 'Seit der Korrektur vom 31.12. ist das spätere, tiefere Tief beschriftet. Am Band des nächsten Hochs ändert es nichts.' })}
${col('A · empfohlen', 'rec', `<div class="t43 t43--l"><div class="t">Bitcoin-Zyklus</div>${cyc(true)}<div class="ft">Tief bisher · Tag 420 nach dem Hoch · 35 Tage nach dem Band · vorläufig</div></div>`, { w: 588, t: 'Das Preisband des nächsten Hochs wird breiter, weil eine dritte Beziehung (Tief → Hoch) dazukommt.' })}</div></div>`;

const cell = (f, b) => `<td class="num"><span class="${f < 0 ? 'down' : 'up'}">${f < 0 ? '−' : '+'}${Math.abs(f)} %</span><br><small>${b}</small></td>`;
const dips = `<div class="t43 t43--row heat"><div class="t"><span>Dips im Vergleich</span><span style="display:flex;gap:10px"><span class="seg43"><span class="on">Ab 5 %</span><span>Ab 10 %</span></span><span class="seg43"><span class="on">Im Depot</span><span>Katalog</span></span></span></div>
<table class="tb43"><thead><tr><th>Wertpapier</th><th class="num">Frühjahr A</th><th class="num">Sommer A</th><th class="num">Herbst B</th><th class="num">Winter C, läuft</th><th class="num">Weniger gefallen als der Markt</th></tr></thead><tbody>
<tr><td><b>Markt (Benchmark)</b></td>${cell(-21, 'zurück nach 175 T')}${cell(-6, 'zurück nach 31 T')}${cell(-12, 'zurück nach 88 T')}${cell(-8, 'noch nicht')}<td class="num muted">—</td></tr>
<tr><td>Probe Medizin</td>${cell(-9, 'zurück nach 40 T')}${cell(-2, 'zurück nach 9 T')}${cell(-13, 'zurück nach 95 T')}${cell(-3, 'zurück nach 12 T')}<td class="num">3 von 4</td></tr>
<tr><td>Beispiel Netz AG</td>${cell(-30, 'zurück nach 120 T')}${cell(-11, 'zurück nach 20 T')}${cell(-19, 'zurück nach 60 T')}${cell(-14, 'noch nicht')}<td class="num">0 von 4</td></tr>
<tr><td>Muster Robotik</td><td class="num muted">zu jung</td>${cell(-7, 'zurück nach 45 T')}${cell(-10, 'zurück nach 70 T')}${cell(-9, 'noch nicht')}<td class="num">1 von 3</td></tr></tbody></table><div class="ft">Kursrendite in EUR vom Hoch zum Tief · heute gehaltene Wertpapiere · kein Urteil</div></div>`;
const five = `<div class="mock-board"><h2>⑤ Ausblick Sprint 44: „Dips im Vergleich“ <small>wer hält sich, wer ist schnell zurück</small></h2>
<p class="mock-note">Dieselbe Regel wie bei den Crashes, mit einer zweiten Schwelle bei 5 %. Je Wertpapier und Dip: der Fall und die Tage bis zurück. Die letzte Spalte zählt nur, mit ihrem n. Sie bewertet nicht und sagt nicht, was zu kaufen ist. Die Zählung braucht eine Änderung an ADR-0058 §8, die der Planungs-PR von Sprint 44 trägt.</p>${dips}</div>`;

const html = `<!doctype html>
<html lang="de" data-theme="light" data-accent="violet"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Sprint 43 · Board 01 — Antworten auf einen Blick</title>
<link rel="stylesheet" href="../../../../../priv/static/app.css"><link rel="stylesheet" href="board.css"></head>
<body><div class="mock-board mock-head"><h1>Sprint 43 · Board 01 — Antworten auf einen Blick <span class="mock-synth">SYNTHETISCH</span></h1>
<div class="mock-pickbar"><p><b>Zu entscheiden sind ① und ④.</b> Schweigen übernimmt jeweils A. „nur drei Teile“ wechselt ① auf B, „Tief erst am Zyklusende“ lässt ④ wie heute.</p></div></div>
${one}${twoB}${three3}${four}${five}</body></html>`;
fs.writeFileSync(path.join(__dirname, '01-antworten-auf-einen-blick.html'), html.replace(/[ \t]+$/gm, '') + '\n');
