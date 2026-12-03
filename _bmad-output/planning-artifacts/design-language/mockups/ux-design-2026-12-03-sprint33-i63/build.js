// Builds the planning boards of idea I63: content designed per size, aligned
// across the tiles. All figures are synthetic: the review seed's (priv/demo,
// invented) and invented series; no portfolio figure, name or machine detail.
// Usage: node build.js (then node render.js); prints the content table as
// Markdown for the README.
const fs = require('fs');
const path = require('path');
const KS = require('./kinds');
const { K, ROW_ONLY, course, stacked, cycleChart, comps, row, moverRows, MOVERS_UP, MOVERS_DN, bench, nf, sgnPct, REB } = KS;

const CSS = fs.readFileSync(path.join(__dirname, 'board.css'), 'utf8');
const DIM = { S: [3, 2], M: [6, 2], L: [6, 4], XL: [12, 4] };
const UNIT = 112; // 7rem
const SLOT_N = { h: '1', f: '2', l: '3', c: '4', b: '5', ft: '6' };
const kind = (key) => K.find((k) => k.key === key);

// ---------- one tile ----------
// spec: the slots of one size (kinds.js); place: { col, row, variant }
// where row is the first 7rem row, variant 'a' (subgrid), 'b' (fixed
// offsets) or 'free' (stacked, the compact class); width: the tile's
// pixel width, for a course drawn to it.
function tile(k, size, spec, place = {}, width = 440) {
  const [w, h] = DIM[size];
  let style = '';
  if (place.variant === 'a') style = `grid-column:${place.col} / span ${w};grid-row:${(place.row - 1) * 5 + 1} / span ${h * 5}`;
  if (place.variant === 'b') style = `grid-column:${place.col} / span ${w};grid-row:${place.row} / span ${h}`;
  const s = (name, html, cls = '') => `<div class="s-${name}${cls}" data-slot="${name}" data-n="${SLOT_N[name]}">${html}</div>`;
  // A pinned mark always stays; a following one is left out first where
  // the head's line is short (an S on the narrower grid).
  const period = spec.pin ? `<span class="p pinned">📌 ${spec.pin}</span>` : k.period && !(place.short && size === 'S') ? `<span class="p">${place.period || k.period}</span>` : '';
  const sw = spec.sw ? `<span class="sw">${spec.sw.map((x, i) => `<span${i ? '' : ' class="on"'}>${x}</span>`).join('')}</span>` : '';
  const title = spec.title || k.title;
  let html = s('h', `<span class="t">${title}</span><span class="i">i</span>${period}<span class="sp"></span>${sw}<span class="m">⋯</span>`);
  if (spec.f && !spec.fromF) {
    const sign = spec.sign ? ` ${spec.sign}` : '';
    html += s('f', `<span class="v${sign}">${spec.f[0]}</span>${spec.f[1] && !spec.dropUnit ? `<span class="u">${spec.f[1]}</span>` : ''}`, spec.sec ? ' sec' : '');
  }
  // The line's parts, split at „ · “: each part stands whole or not at all.
  const parts = (l) => l.split(' · ').map((p) => (p.includes('class="nm"') ? `<span class="lp nmp" title="${p.replace(/<[^>]+>/g, '')}">${p.replace(/<\/?span[^>]*class="nm"[^>]*>/g, '')}</span>` : `<span class="lp">${p}</span>`)).join('');
  if (spec.l && !spec.dropLine) html += s('l', parts(spec.l));
  if (spec.c && !spec.dropC) html += s('c', spec.c);
  if (spec.b) html += s('b', typeof spec.b === 'function' ? spec.b(width - 36) : spec.b);
  if (spec.ft) {
    const f = spec.ft;
    html += s('ft', `${f.w ? `<span class="w">${f.w}</span>` : ''}<div class="ftl"><a>${f.a} →</a>${f.sc ? `<span class="sc">${f.sc}</span>` : ''}</div>`);
  }
  return `<section class="tl tl--${size.toLowerCase()}${spec.fromF ? ' from-f' : ''}" style="${style}" data-kind="${k.key}" data-size="${size}">${html}</section>`;
}
// A spec with the slots of a kind's size, overridden.
const sp = (key, size, over = {}) => Object.assign({}, kind(key)[size], over);

// XL specs drawn on the template boards (the table describes them).
const XL = {
  performance: { f: ['+8,0 %'], sign: 'pos', l: 'TTWROR · Ebene Kategorien · Ansicht Alles', c: comps([['Tief', '79.890 €'], ['Hoch', '88.540 €'], ['IRR', '+9,4 %', 'pos']]), b: (w) => `<div style="display:grid;grid-template-columns:minmax(0,1.5fr) minmax(0,1fr);gap:22px">${stacked(560, 200)}<table class="tab"><tr><th>Kategorie</th><th class="r">Wert</th><th class="r">Anteil</th><th class="r">Veränd.</th></tr>${[['Crypto', '2.569,68', '2,9 %', '+12,3 %', 1], ['Stability', '7.011,60', '7,9 %', '+14,2 %', 2], ['Growth', '26.320,60', '29,8 %', '+11,0 %', 3], ['Nicht zugeordnet', '33.226,39', '37,6 %', '+3,8 %', 4], ['Cash', '19.178,75', '21,7 %', '+18,7 %', 5]].map(([n, v, a, d, k]) => `<tr><td><svg width="9" height="9" style="display:inline;width:9px;margin-right:6px"><rect class="band${k}" width="9" height="9" rx="2"/></svg>${n}</td><td class="r">${v}</td><td class="r">${a}</td><td class="r pos">${d}</td></tr>`).join('')}</table></div>`, ft: { sc: 'Ansicht Alles · Marktwert je Kategorie von „Strategies“', a: 'Ganze Ansicht' } },
  crash_chart: { f: ['112,40', 'USD'], l: 'Welt-ETF · Schlusskurs 02.12.2026', c: comps([['Erster', '104,80'], ['Tief', '98,30'], ['Hoch', '121,90'], ['Fenster', '2 im Zeitraum']]), b: (w) => course(bench, w, 200, ['Dez', 'Mär', 'Jun', 'Sep', 'Dez'], { fmt: (v) => nf(0).format(v), windows: [[118, 140, true], [60, 68]] }) + '<p class="mut" style="font-size:12px;margin:4px 0 0">dunkel: Sommer-Rücksetzer, läuft · hell: Synthetischer Dip</p>', ft: { sc: 'Benchmark Welt-ETF · Preise, ohne Urteil', a: 'Risiko' } },
  rebounders: { fromF: true, sw: ['Im Depot', 'Katalog'], b: () => `<div class="cols3">${REB.map(([w, l]) => `<div><p class="h4">${w}</p>${l.concat([['Rohstoff-ETC', 6.1], ['Pharma Nord', 4.4]]).map(([n, v]) => row(n, sgnPct(v), 'pos', { bar: v, max: 32 })).join('')}</div>`).join('')}</div>`, ft: { sc: '3 Monate ab dem eigenen Tief · Überlebende nur, siehe ⓘ · keine Prognose', a: 'Risiko' } },
};

// ---------- page shell ----------
function page(title, body, script = '') {
  return `<!doctype html>
<html lang="de" data-theme="light" data-accent="violet">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${title}</title>
<link rel="stylesheet" href="../../../../../priv/static/app.css">
<!-- Generated by build.js. Idea I63 planning board: static HTML and inline
     SVG from synthetic data; the colours, type and tokens come from app.css.
     The photographs are the running app on the synthetic review seed. -->
<style id="board">
${CSS}
</style>
</head>
<body>
${body}
${script}
</body>
</html>
`;
}
const SYN = '<span class="mock-synth">SYNTHETISCH</span>';
const tag = (k, t) => `<span class="mock-tag mock-tag--${k}">${t}</span>`;
const dot = (n, ok) => `<span class="num-dot${ok ? ' ok' : ''}">${n}</span>`;
const LEGEND = `<div class="legend"><span><span class="sk sk1">1</span> Titelzeile (Titel, ⓘ, Zeitraum, Schalter, ⋯)</span><span><span class="sk sk2">2</span> Kennzahl</span><span><span class="sk sk3">3</span> ihre eine Zeile</span><span><span class="sk sk4">4</span> Begleiter (bei S: der Verlauf im Kleinen)</span><span><span class="sk sk5">5</span> Verlauf oder Liste</span><span><span class="sk sk6">6</span> Fuß (Warnung, Umfang, ein Link)</span></div>`;

// A script that draws, in each `.guided` surface, a dashed line at the top
// of each slot of the first tile of the first row, across the row: the
// lines a row's tiles share (A) or should share (B). Runs at render.
const GUIDES = `<script>
document.querySelectorAll('.guided').forEach((box) => {
  const surf = box.querySelector('.surf');
  const first = surf.querySelector('.tl');
  const b = box.getBoundingClientRect();
  const lines = [['h', '--s1', '1'], ['f', '--s2', '2'], ['l', '--s3', '3'], ['ft', '--s6', '6']];
  lines.forEach(([slot, c, n]) => {
    const el = first.querySelector(slot === 'ft' ? '[data-slot="ft"] a' : '[data-slot="' + slot + '"]');
    if (!el) return;
    const r = el.getBoundingClientRect();
    const g = document.createElement('div');
    g.className = 'guide';
    g.style.top = (r.top - b.top) + 'px';
    g.style.setProperty('--gc', 'var(' + c + ')');
    g.innerHTML = '<span>' + n + '</span>';
    box.appendChild(g);
  });
});
</script>`;

// ---------- board 01: before and today ----------
function board01() {
  // The old Overview (Sprint 30's UAT photo, 2026-11-19, review seed),
  // cropped and halved: where each slot stands, from the photo.
  const OLD_CELLS = [25, 257, 487, 718];
  const oldTicks = OLD_CELLS.map((x) => [[x, 297, 't1'], [x, 316, 't2'], [x, 346, 't3']].map(([xx, y, t]) => `<span class="tick ${t}" style="left:${xx - 14}px;top:${y}px;width:10px"></span>`).join('')).join('') + [[27, 30, 't1'], [27, 58, 't2'], [27, 97, 't3']].map(([x, y, t]) => `<span class="tick ${t}" style="left:${x - 16}px;top:${y}px;width:10px"></span>`).join('');
  const oldLines = [[295, 't1'], [313, 't2'], [342, 't3']].map(([y, t]) => `<span class="hline ${t}" style="top:${y}px"></span>`).join('');
  // Today, the first row of „Überblick“, measured in the running app
  // (real-app/today.json; the lines under a figure read off the photo).
  const ticks = (xs, rows) => rows.map(([i, y, t]) => (y == null ? '' : `<span class="tick ${t}" style="left:${xs[i] + 4}px;top:${y}px;width:12px"></span>`)).join('');
  const desk = ticks([0, 291, 582, 873], [[0, 21, 't1'], [1, 21, 't1'], [2, 21, 't1'], [3, 21, 't1'], [0, 52, 't2'], [3, 52, 't2'], [0, 84, 't3'], [3, 138, 't3'], [0, 161, 't6'], [1, 183, 't6'], [2, 183, 't6'], [3, 183, 't6']]);
  const narrow = ticks([0, 207, 414, 621], [[0, 21, 't1'], [1, 21, 't1'], [2, 21, 't1'], [3, 21, 't1'], [0, 76, 't2'], [1, 50, 't2'], [2, 50, 't2'], [3, 50, 't2'], [0, 146, 't3'], [1, 80, 't3'], [2, 76, 't3'], [3, 86, 't3'], [0, 171, 't6'], [1, 212, 't6'], [2, 194, 't6'], [3, 212, 't6']]);
  const pin = (n, x, y, ok) => `<span class="phpin" style="left:${x}px;top:${y}px">${dot(n, ok)}</span>`;
  const img = (base, h, top = 0, pins = '', extra = '') => `<div class="ph" style="height:${h}px">${['light', 'dark'].map((t) => `<img class="only-${t}" src="${base}-${t}.png" style="margin-top:${-top}px" alt="">`).join('')}${extra}${pins}</div>`;
  return page('I63 · Board 01 — vorher und heute', `
<header class="mock-board mock-head"><h1>I63 · Board 01 — vorher und heute: was auf den Karten auf einer Linie stand ${SYN}</h1>
<p class="mock-note">Dein Befund vom 03.12.: „der viel geilere look kam daher, dass der content einfach besser alligned war auf den cards. Jetzt auf den widgets ist alles zusammen gebröselt.“ Beide Bilder sind die laufende App auf demselben synthetischen Review-Datensatz (88.307,02 EUR): oben die Übersicht vor den Widgets, fotografiert im UAT von Sprint 30 am 19.11. (nur hell vorhanden), darunter das heutige „Überblick“ (Stand c9161b7), gemessen im Browser. Die farbigen Striche markieren je Kachel, wo <span class="sk sk1">1</span> Titel, <span class="sk sk2">2</span> Kennzahl, <span class="sk sk3">3</span> ihre Zeile und <span class="sk sk6">6</span> der Fuß beginnen.</p></header>
<section class="mock-board"><div class="mock-pickbar"><p><b>Was drawing it found:</b> die alten Karten hatten <b>in jeder Zelle dieselben drei Teile</b> — Beschriftung, Kennzahl, eine Zeile — und nichts sonst; deshalb standen sie auf drei gemeinsamen Linien. Heute teilen die Kacheln nur die Titelzeile: darunter zeichnet jede etwas anderes, und was sie zeichnet, hängt von der Breite ab, nicht von der Größe.</p></div></section>
<section class="mock-board"><h2>① Vorher: die Übersicht vor den Widgets ${tag('before', '19.11.2026 · Sprint 30')}</h2>
<div class="ph" style="height:414px"><img src="vorher-uebersicht-2026-11-19.png" alt="">${oldLines}${oldTicks}${pin(1, 905, 300, true)}</div>
<p class="mock-cap">Die Gesamtkarte und vier Zellen. Jede Zelle: GROSSBUCHSTABEN-Beschriftung, die Zahl, eine gedämpfte Zeile; die Linien laufen durch alle vier. Kein Fuß je Zelle: eine Zeile unter dem Streifen nennt Ansicht, Zeitraum und Kursstand für alle. Die Warnung ist ein eigener Kasten zwischen Karte und Streifen.</p></section>
<section class="mock-board"><h2>② Heute am Schreibtisch <small>„Überblick“, das Dashboard 1164 px breit (Fenster 1440 px), die erste Reihe</small></h2>
${img('heute-ueberblick-1440', 232, 0, pin(2, 556, 70) + pin(3, 760, 114) + pin(4, 1135, 128) + pin(5, 845, 172) + pin(6, 853, 100) + pin(6, 262, 148), desk)}
</section>
<section class="mock-board"><h2>③ Heute am schmaleren Raster <small>dasselbe Dashboard 827 px breit (Fenster 1100 px, die Seitenleiste daneben; ein aufgeklapptes Telefon liegt hier)</small></h2>
${img('heute-ueberblick-1100', 252, 0, pin(7, 176, 112) + pin(7, 584, 128) + pin(8, 380, 50) + pin(5, 590, 200), narrow)}
</section>
<section class="mock-board"><h2>④ Heute, weiter unten <small>dieselbe Seite am Schreibtisch: L neben L, L neben S</small></h2>
<div class="mock-cols"><div>${img('heute-ueberblick-1440', 452, 678, pin(9, 300, 300) + pin(9, 870, 340))}</div></div>
<div class="mock-cols" style="margin-top:10px"><div>${img('heute-ueberblick-1440', 452, 1582, pin(10, 880, 210))}</div></div>
</section>
<section class="mock-board"><h2>Befunde</h2>
<ol class="mock-find">
<li>${dot(1, true)}<b>Vorher: drei Teile, drei Linien.</b> Beschriftung, Kennzahl und Zeile jeder Zelle stehen auf derselben Höhe wie in den Nachbarzellen; die Gesamtkarte hat dieselben drei Teile, größer. Das ist, was „besser aligned“ war — nicht die Karte, sondern dass jede Zelle <b>dasselbe Gerüst</b> füllte.</li>
<li>${dot(2)}<b>Heute teilt nur der Titel seine Linie.</b> Darunter: Gesamtwert eine Zahl mit Sparkline, Datenqualität eine Liste von drei Befunden, Fällig eine Liste von zwei Terminen, Abseits eine Zahl. Zwei Kacheln haben eine Kennzahl, zwei nicht — die Zahlen bilden keine Reihe.</li>
<li>${dot(3)}<b>Listen in einer S.</b> „3 Anleihen auf zwei Preisskalen“, „1 Kursreihe gegen ihre Buchungen“, „19 Kurse älter als 7 Tage“, „+2 weitere“: vier Zeilen Fließtext in 291 px, wo die alte Zelle eine Zahl und eine Zeile hatte.</li>
<li>${dot(4)}<b>Die Zeile unter der Zahl sinkt zum Fuß.</b> Bei Abseits steht „außerhalb ±5 pp · Ansicht Alles · Plan „Plan“ auf Strategies“ als Zweizeiler 86 px unter der Zahl, direkt über dem Fuß; bei Gesamtwert direkt darunter (84 px gegen 138 px).</li>
<li>${dot(5)}<b>Die Füße stehen auf drei Höhen</b> (161, 183 und 183 px am Schreibtisch; 171, 194 und 212 px am schmaleren Raster): Gesamtwert hat eine Warnzeile mehr, Fällig keinen Link, Datenqualität keinen Umfang.</li>
<li>${dot(6)}<b>Abgeschnitten:</b> „Nicht in der Summe: 3 V…“, „Apple Inc. Registered Sha…“, der Fuß von Allokation und Drift „5 bei ±5 pp od…“ und die Warnzeile des Verkaufsrückblicks „Fehlt bei den Trades: 1 Verkauf ohne gespeicherten Wechselkurs; 1 Verkauf,…“ — ein Satz, der nur halb dasteht, sagt nichts.</li>
<li>${dot(7)}<b>Am schmaleren Raster bricht, was eine Linie halten sollte:</b> „EUR“ rutscht unter die Zahl, die Beschriftung „Alles“ schiebt die Zahl auf 76 px (die Nachbarn: 50 px), Fällig braucht vier Zeilen für einen Termin, „Ganzer Katalog · nächste 30 Tage“ zwei.</li>
<li>${dot(8)}<b>Die Breite entscheidet heute den Inhalt, nicht die Größe:</b> dieselbe S zeigt am Schreibtisch eine Liste und am schmaleren Raster ihre Kurzform mit Zahl (Nachtrag vom 02.12., Punkt 5). Eine S ist so zwei verschiedene Widgets — die Inhaltstabelle (Board 02) macht die Kurzform zur S überall und gibt der Liste die M.</li>
<li>${dot(9)}<b>L neben L:</b> Titel und Fußlinien stehen gleich, die Körper beginnen fast gleich (56 bis 68 px unter der Kachelkante), aber jeder endet, wo sein Inhalt endet: bis zum Fuß bleiben unter Allokation und Drift 176 px leer, unter Tops und Flops 113 px; in der Reihe dazwischen (nicht gezeigt) unter Crashes im Vergleich 148 px, unter dem Bitcoin-Zyklus 226 px. Keine Kennzahl, also keine Zahl auf einer Linie.</li>
<li>${dot(10)}<b>L neben S:</b> Snapshots (S) steht neben dem Verkaufsrückblick (L) und lässt die Zellen rechts und darunter leer; ihr Fuß steht 226 px über dem des Nachbarn.</li>
</ol></section>
`);
}

// ---------- board 02: the content table ----------
function board02() {
  const W = { S: 234, M: 469, L: 469 };
  const H = { S: 225, M: 225, L: 451 };
  const old = `<div class="ph" style="height:126px;width:939px"><img src="vorher-uebersicht-2026-11-19.png" style="margin-top:-282px" alt="">
${[25, 257, 487, 718].map((x) => [[x, 14, '1'], [x, 33, '2'], [x, 61, '3']].map(([xx, y, n]) => `<span class="phpin" style="left:${xx - 22}px;top:${y}px"><span class="sk sk${n}">${n}</span></span>`).join('')).join('')}</div>`;
  const blocks = K.map((k) => {
    const sizes = ['S', 'M', 'L'].filter((s) => k[s]);
    const tiles = sizes.map((s) => {
      const isNew = (k.add || []).includes(s);
      return `<figure><figcaption>${s}${isNew ? tag('new', 'neu') : ''}</figcaption><div class="solo marked" style="width:${W[s]}px;height:${H[s]}px">${tile(k, s, k[s], {}, W[s])}</div></figure>`;
    }).join('');
    const xl = k.d.XL ? `<p class="note"><b>XL</b> (nicht gezeichnet): ${k.d.XL}.</p>` : '';
    return `<div class="kind"><header><b>${k.title}</b><code>${k.key}</code><span class="sz">heute ${k.today} → <b>${k.rec}</b></span>${(k.add || []).length ? tag('new', '+ ' + k.add.join(', ')) : ''}</header><div class="tiles">${tiles}</div>${xl}</div>`;
  }).join('');
  return page('I63 · Board 02 — Inhalt je Größe', `
<header class="mock-board mock-head"><h1>I63 · Board 02 — welcher Inhalt bei S, M und L: die Inhaltstabelle je Art ${SYN}</h1>
<p class="mock-note">Dein Wunsch vom 03.12.: „Das sollte mit im design bedacht werden welcher content bei einem widget in size S oder size M oder size L drauf kommt.“ Jede Art mit einer Rastergröße, in jeder Größe, wie die Empfehlung sie zeichnet; jeder Platz benannt und markiert. Die Größen bleiben Apples Familien (S 3×2, M 6×2, L 6×4, XL 12×4); „Zeile“ (volle Breite, so hoch wie ihr Inhalt) ist keine Rastergröße und nicht Teil der Tabelle. Die Kacheln sind 1 : 1 in der Größe am Schreibtisch (1200 px, Seitenleiste offen).</p>
${LEGEND}</header>
<section class="mock-board"><div class="mock-pickbar">
<p><b>Die Regel, je Art ausgefüllt:</b> <b>S</b> = Titel, Kennzahl, ihre eine Zeile, Fuß mit einem Link (bei einer Art mit Verlauf darf <span class="sk sk4">4</span> ihn im Kleinen zeigen). <b>M</b> = S und <span class="sk sk4">4</span> zwei oder drei Begleiter — oder, bei einer Rangliste ohne Kennzahl, ihre ersten drei. <b>L</b> = M und <span class="sk sk5">5</span> der Verlauf oder die ganze Liste. <b>XL</b> = L und eine Aufschlüsselung. Eine Art ohne Kennzahl beginnt ihre Liste auf der Linie der Kennzahl. Was nicht passt, fällt ganz weg (Board 05).</p>
<p><b>Registry:</b> <b>+ M</b> für Datenqualität, Fällig, Abseits des Ziels und Tops und Flops — dorthin wandert, was die S heute am Schreibtisch hineinquetscht (die gezählten Zeilen, die nächsten Termine, die größten Abweichungen, je drei Höchste und Niedrigste). Keine Größe fällt weg; Snapshots M bekommt Begleiter, weil sie heute nur den Namen hinzufügt.</p></div></section>
<section class="mock-board"><h2>Gegen die alten Karten <small>der Kennzahlen-Streifen vom 19.11.: Beschriftung = <span class="sk sk1">1</span>, Zahl = <span class="sk sk2">2</span>, Zeile = <span class="sk sk3">3</span></small></h2>${old}
<p class="mock-cap">Eine S der Tabelle ist genau eine solche Zelle, mit dem Titel des Widgets statt der Beschriftung und einem Fuß mit Link, weil ein Widget allein steht. Eine M ist eine Zelle mit ihren Nachbarn als Begleitern — so wie „TTWROR“ und „Cashquote“ im Streifen die Gesamtkarte begleiteten.</p></section>
<section class="mock-board"><h2>Jede Art in S, M und L <small>neu empfohlene Größen grün markiert; XL beschrieben</small></h2><div class="kinds">${blocks}</div>
<p class="mock-cap" style="margin-top:14px">Nur in „Zeile“ (nicht in der Tabelle): ${ROW_ONLY.join(', ')}. Die Zeilen von Wertentwicklung, Verkaufsrückblick, Kennzahlen des Portfolios, Klumpenrisiko, Kennzahlen, Beitrag je Position und Verrechnungskonten bleiben, wie sie sind.</p></section>
`);
}

// ---------- board 03: alignment, A against B ----------
function rowSSM(variant, width, opts = {}) {
  const narrow = width < 900;
  const v = variant;
  const s1 = sp('total_value', 'S');
  const s2 = sp('off_target', 'S');
  const m = sp('data_quality', 'M', narrow ? { l: '2 Probleme · 3 Hinweise' } : {});
  const short = narrow;
  return `<div class="surf surf--${v}" style="--units:2;--unit:${narrow ? UNIT + 12 : UNIT}px;width:${width}px">${tile(kind('total_value'), 'S', s1, { col: 1, row: 1, variant: v, short })}${tile(kind('off_target'), 'S', s2, { col: 4, row: 1, variant: v, short })}${tile(kind('data_quality'), 'M', m, { col: 7, row: 1, variant: v, short }, width / 2)}</div>`;
}
function rowML(variant, width) {
  const v = variant;
  const narrow = width < 900;
  return `<div class="surf surf--${v}" style="--units:4;--unit:${narrow ? UNIT + 12 : UNIT}px;width:${width}px">${tile(kind('snapshots'), 'M', sp('snapshots', 'M'), { col: 1, row: 1, variant: v, short: narrow }, width / 2)}${tile(kind('due'), 'S', sp('due', 'S'), { col: 1, row: 3, variant: v, short: narrow })}${tile(kind('cash_accounts'), 'S', sp('cash_accounts', 'S'), { col: 4, row: 3, variant: v, short: narrow })}${tile(kind('crash_chart'), 'L', sp('crash_chart', 'L', { pin: '1M' }), { col: 7, row: 1, variant: v, short: narrow }, width / 2)}</div>`;
}
function phoneCol(keys) {
  return `<div class="surf surf--free phone" style="grid-template-columns:minmax(0,1fr)">${keys.map(([k, s, over]) => tile(kind(k), s, sp(k, s, over || {}), {}, 358)).join('')}</div>`;
}
function board03() {
  const both = (fn, width) => `<div class="mock-cols">${['a', 'b'].map((v) => `<div class="mock-col">${tag(v === 'a' ? 'rec' : 'alt', v === 'a' ? 'A · gemeinsame Linien (Subgrid) · empfohlen' : 'B · feste Abstände je Kachel')}<div class="guided">${fn(v, width)}</div></div>`).join('')}</div>`;
  return page('I63 · Board 03 — eine Linie über die Reihe', `
<header class="mock-board mock-head"><h1>I63 · Board 03 — Titel, Zahlen, Zeilen und Füße auf einer Höhe: zwei Wege ${SYN}</h1>
<p class="mock-note">Dieselben Reihen gemischter Arten, zweimal gebaut und im Browser gerendert (Chromium, die echten Schriften und Tokens aus <code>app.css</code>). <b>A</b>: jede 7rem-Rasterzeile hat fünf Spuren (Titel, Kennzahl, Zeile, Begleiter, Rest); eine Kachel ist ein <code>subgrid</code> über die Spuren ihrer Zeilen, so teilen Kacheln, die in derselben Zeile beginnen, ihre Linien. <b>B</b>: jede Kachel setzt ihre Plätze selbst auf feste Abstände (Titel ab 26 px, Kennzahl 42 px, Zeile 22 px, Begleiter 50 px), ohne Subgrid. Die gestrichelten Linien folgen der ersten Kachel jeder Reihe.</p>${LEGEND}</header>
<section class="mock-board"><div class="mock-pickbar">
<p><b>Empfehlung A</b>, weil sie hält, was B nur verspricht: am Schreibtisch sehen A und B gleich aus, solange jeder Platz seine vorgesehene Höhe hat. Sobald ein Titel umbricht (das schmalere Raster, eine breitere Schrift wie DejaVu Sans, eine Warnzeile im Fuß), rückt bei B nur diese Kachel nach unten und die Reihe zerbröselt wieder; bei A rücken alle Kacheln der Reihe gemeinsam, die Kennzahlen bleiben auf einer Linie. Subgrid kann jeder aktuelle Browser (Chromium ab 117, Safari ab 16, Firefox ab 71).</p>
<p><b>Grenzen von A:</b> (1) Die 7rem-Zeile ab 900 px Dashboard bleibt fest, weil die Inhaltstabelle jeden Kopf auf eine Zeile auslegt; die Breitenprüfung misst das. Am schmaleren Raster (720–900 px) wächst eine Reihe mit ihrem Kopf, wie Zeilen dort schon heute wachsen (Nachtrag vom 02.12., Punkt 1). (2) <b>„Zeile“</b> ist kein Subgrid: sie bleibt so hoch wie ihr Inhalt und belegt ihre fünf Spuren als eine. (3) Ein Körper, der über mehrere Spuren reicht (der Verlauf einer L), darf ihre Höhe nicht bestimmen (<code>contain: size</code>), sonst schiebt ein Diagramm die Linien der Nachbarn. (4) Unter 720 px gibt es kein Raster: jede Kachel richtet ihre Plätze für sich aus, mit denselben Spuren-Namen (③). Umschalten: „feste Abstände“ (B).</p></div></section>
<section class="mock-board"><h2>① Am Schreibtisch <small>Dashboard 940 px: die Reihe S S M</small></h2>${both(rowSSM, 940)}</section>
<section class="mock-board"><h2>② Am Schreibtisch <small>M über S S neben L: wer gemeinsam anfängt, teilt die Linien, wer gemeinsam endet, den Fuß</small></h2>${both(rowML, 940)}</section>
<section class="mock-board"><h2>③ Am schmaleren Raster <small>Dashboard 760 px (ein aufgeklapptes Telefon, ein Fenster von 1000 px neben der Seitenleiste): „Abseits des Ziels“ bricht um</small></h2>${both(rowSSM, 760)}
<p class="mock-cap">A: der zweizeilige Titel macht die Titelspur der ganzen Reihe höher — alle Kennzahlen rücken gemeinsam. B: nur „Abseits des Ziels“ rückt; Kennzahl, Zeile und Begleiter stehen in drei Kacheln auf zwei Höhen. Am schmaleren Raster fällt der Umfang im Fuß der S weg (Board 05), „EUR“ hinter der Zahl ebenso.</p>${both(rowML, 760)}</section>
<section class="mock-board"><h2>④ Am Telefon, 390 px <small>eine Spalte: jede Kachel für sich, mit denselben Plätzen in derselben Reihenfolge — A und B sehen hier gleich aus</small></h2>
<div class="mock-cols">${phoneCol([['total_value', 'S'], ['off_target', 'S'], ['data_quality', 'M']])}${phoneCol([['snapshots', 'M'], ['due', 'S'], ['crash_chart', 'L', { pin: '1M' }]])}</div>
<p class="mock-cap">Am Telefon zeichnet jede Kachel die Plätze ihrer Größe untereinander, in voller Breite (Nachtrag vom 02.12., Punkt 2). Die Kurzform einer Art ist damit ihre S, keine eigene Fassung mehr.</p></section>
`, GUIDES);
}

// ---------- board 04: „Überblick“ and „Rücksetzer“ as recommended ----------
function ueberblick(variant, width) {
  const t = (key, size, col, rowU, over, w) => tile(kind(key), size, Object.assign({}, kind(key)[size] || XL[key], over || {}), { col, row: rowU, variant }, w);
  const half = width / 2;
  return `<div class="surf surf--${variant}" style="--units:18;--unit:${UNIT}px;width:${width}px">
${t('total_value', 'M', 1, 1, {}, half)}${t('data_quality', 'S', 7, 1)}${t('off_target', 'S', 10, 1)}
${tile(kind('performance'), 'XL', XL.performance, { col: 1, row: 3, variant }, width)}
${t('allocation_drift', 'L', 1, 7, {}, half)}${t('movers', 'L', 7, 7, {}, half)}
${t('crashes', 'L', 1, 11, {}, half)}${tile(kind('bitcoin_cycle'), 'L', kind('bitcoin_cycle').L, { col: 7, row: 11, variant }, half)}
${t('sale_review', 'L', 1, 15, {}, half)}${t('due', 'M', 7, 15, {}, half)}${t('snapshots', 'M', 7, 17, {}, half)}
</div>`;
}
function ruecksetzer(variant, width) {
  const half = width / 2;
  return `<div class="surf surf--${variant}" style="--units:16;--unit:${UNIT}px;width:${width}px">
${tile(kind('crash_chart'), 'XL', XL.crash_chart, { col: 1, row: 1, variant }, width)}
${tile(kind('crash_chart'), 'L', sp('crash_chart', 'L', { pin: '1M', l: 'Welt-ETF · seit 02.11.2026', c: comps([['Erster', '118,60'], ['Tief', '104,10'], ['Hoch', '119,30']]), b: (w) => course(bench.slice(-24), w, 190, ['02.11.', '16.11.', '02.12.'], { fmt: (v) => nf(0).format(v), windows: [[0, 23, true]] }) }), { col: 1, row: 5, variant }, half)}
${tile(kind('crashes'), 'L', sp('crashes', 'L'), { col: 7, row: 5, variant }, half)}
${tile(kind('movers'), 'L', sp('movers', 'L', { pin: '1W', b: () => `<div class="cols2"><div><p class="h4">Höchste</p>${moverRows([['Bitcoin', 6.8], ['NVIDIA Corporation Registered Shares DL-,001', 3.9], ['Apple Inc. Registered Shares o.N.', 2.1], ['Allianz SE vinkulierte Namens-Aktien o.N.', 1.7], ['Larkspur Rail AG 4,00 % Anleihe 2031', 0.4]], 5)}</div><div><p class="h4">Niedrigste</p>${moverRows([['iShares Core MSCI World UCITS ETF USD (Acc)', -5.2], ['Vanguard FTSE All-World UCITS ETF USD Acc', -3.4], ['Microsoft Corporation Registered Shares', -1.9]], 3)}</div></div>` }), { col: 1, row: 9, variant }, half)}
${tile(kind('movers'), 'L', sp('movers', 'L', { pin: '1M' }), { col: 7, row: 9, variant }, half)}
${tile(kind('rebounders'), 'XL', XL.rebounders, { col: 1, row: 13, variant }, width)}
</div>`;
}
function phoneOf(list) {
  return `<div class="surf surf--free phone" style="grid-template-columns:minmax(0,1fr)">${list.map(([key, size, spec]) => tile(kind(key), size, spec || kind(key)[size] || XL[key], {}, 358)).join('')}</div>`;
}
function board04() {
  const photo = (base, w, scale, h) => `<div class="ph" style="width:${Math.round(w * scale)}px${h ? `;height:${h}px` : ''}">${['light', 'dark'].map((t) => `<img class="only-${t}" src="${base}-${t}.png" width="${Math.round(w * scale)}" alt="">`).join('')}</div>`;
  const zoom = (html, z) => `<div style="zoom:${z}">${html}</div>`;
  const ubPhone = phoneOf([['total_value', 'M'], ['data_quality', 'S'], ['off_target', 'S'], ['performance', 'XL', Object.assign({}, XL.performance, { b: (w) => stacked(w, 180) + '<p class="mut" style="font-size:12px;margin:6px 0 0">Legende und Tabelle: „Ganze Ansicht“</p>' })], ['allocation_drift', 'L']]);
  const rsPhone = phoneOf([['crash_chart', 'XL', Object.assign({}, XL.crash_chart, { c: comps([['Erster', '104,80'], ['Tief', '98,30'], ['Hoch', '121,90']]), b: (w) => course(bench, w, 170, ['Dez', 'Jun', 'Dez'], { fmt: (v) => nf(0).format(v), windows: [[118, 140, true], [60, 68]] }) })], ['crash_chart', 'L', sp('crash_chart', 'L', { pin: '1M', l: 'Welt-ETF · seit 02.11.2026', c: comps([['Erster', '118,60'], ['Tief', '104,10'], ['Hoch', '119,30']]), b: (w) => course(bench.slice(-24), w, 160, ['02.11.', '02.12.'], { fmt: (v) => nf(0).format(v), windows: [[0, 23, true]] }) })], ['crashes', 'L', sp('crashes', 'L', { c: comps([['Niedrigste im Depot', '−4,0 %', 'neg']]), b: () => '<table class="tab"><tr><th>Fenster</th><th class="r">Benchmark</th><th class="r">Niedrigste</th></tr><tr><td>Sommer-Rücksetzer</td><td class="r neg">−11,5 %</td><td class="r neg">−4,0 %</td></tr><tr><td>Synthetischer Dip</td><td class="r neg">−2,4 %</td><td class="r neg">−3,1 %</td></tr></table>' })]]);
  return page('I63 · Board 04 — Überblick und Rücksetzer', `
<header class="mock-board mock-head"><h1>I63 · Board 04 — „Überblick“ und „Rücksetzer“, wie die Empfehlung sie zeichnet ${SYN}</h1>
<p class="mock-note">Links das heutige Dashboard (laufende App, synthetischer Review-Datensatz, Stand c9161b7), rechts dieselben Widgets nach der Inhaltstabelle (Board 02) und mit gemeinsamen Linien (Board 03, A). Am Schreibtisch auf die Hälfte verkleinert, am Telefon 1 : 1 (die ersten Widgets).</p>${LEGEND}</header>
<section class="mock-board"><div class="mock-pickbar">
<p><b>„Überblick“:</b> dieselben elf Widgets. Drei Größen ändern sich, damit keine Zelle leer bleibt und die erste Reihe dem alten Streifen gleicht: <b>Gesamtwert S → M</b> (die Summe mit Ergebnis, IRR und Cashquote als Begleitern, wie die alte Gesamtkarte mit ihrem Streifen), <b>Fällig S → M</b> und <b>Snapshots S → M</b>, beide rechts neben den Verkaufsrückblick. Die erste Reihe: Gesamtwert M, Datenqualität S, Abseits des Ziels S. Umschalten: „Überblick-Raster wie bisher“.</p>
<p><b>„Rücksetzer“:</b> keine Änderung der Anordnung; die Reihen L L teilen ihre Linien (Crash-Chart 1M neben Crashes im Vergleich; Tops und Flops 1W neben 1M), und jede Kachel zeigt, was ihre Größe vorsieht.</p></div></section>
<section class="mock-board"><h2>① „Überblick“ am Schreibtisch <small>Dashboard 1164 px, auf 50 %</small></h2>
<div class="mock-cols"><div>${tag('before', 'heute')}<br>${photo('heute-ueberblick-1440', 1164, 0.5)}</div><div>${tag('rec', 'empfohlen')}<br>${zoom(ueberblick('a', 1164), 0.5)}</div></div></section>
<section class="mock-board"><h2>② „Überblick“ am Telefon <small>390 px, 1 : 1, der Anfang</small></h2>
<div class="mock-cols"><div>${tag('before', 'heute')}<br>${photo('heute-ueberblick-390', 358, 1, 1560)}</div><div>${tag('rec', 'empfohlen')}<br><div style="height:1560px;overflow:hidden">${ubPhone}</div></div></div></section>
<section class="mock-board"><h2>③ „Rücksetzer“ am Schreibtisch <small>Dashboard 1164 px, auf 50 %</small></h2>
<div class="mock-cols"><div>${tag('before', 'heute')}<br>${photo('heute-ruecksetzer-1440', 1164, 0.5)}</div><div>${tag('rec', 'empfohlen')}<br>${zoom(ruecksetzer('a', 1164), 0.5)}</div></div></section>
<section class="mock-board"><h2>④ „Rücksetzer“ am Telefon <small>390 px, 1 : 1, der Anfang</small></h2>
<div class="mock-cols"><div>${tag('before', 'heute')}<br>${photo('heute-ruecksetzer-390', 358, 1, 1400)}</div><div>${tag('rec', 'empfohlen')}<br><div style="height:1400px;overflow:hidden">${rsPhone}</div></div></div></section>
`);
}

// ---------- board 05: left out, never cut ----------
function board05() {
  const box = (html, w, h) => `<div class="solo nob" style="width:${w}px;height:${h}px">${html}</div>`;
  const k = kind;
  const ex = (title, cap, wrong, right) => `<section class="mock-board"><h2>${title}</h2><div class="cmpw">${wrong}${right}</div><p class="mock-cap">${cap}</p></section>`;
  const fig = (t, label, html) => `<figure style="margin:0">${t}<div class="mock-cap" style="margin:0 0 6px">${label}</div>${html}</figure>`;
  // S: the before is the photograph of today's narrower grid (827 px), cut
  // to its first two tiles; the recommendation draws S at 189 px (760 px).
  const crop = (base, x, y, w, h, full) => `<div class="ph" style="width:${w}px;height:${h}px">${['light', 'dark'].map((t) => `<img class="only-${t}" src="${base}-${t}.png" width="${full}" style="position:absolute;left:${-x}px;top:${-y}px;max-width:none" alt="">`).join('')}</div>`;
  const sLeftT = tile(k('total_value'), 'S', sp('total_value', 'S', { dropUnit: true, c: '<span class="gone">Verlauf im Kleinen: weggelassen</span>' }), { short: true }, 189);
  const sLeftD = tile(k('data_quality'), 'S', sp('data_quality', 'S', { dropLine: true, c: '<span class="gone">③ weggelassen: „3 Anleihen …“ passt nicht in eine Zeile</span>' }), { short: true }, 189);
  const sWrongHtml = crop('heute-ueberblick-1100', 0, 0, 414, 255, 827);
  const sRightHtml = `<div class="mock-cols">${box(sLeftT, 189, 225)}${box(sLeftD, 189, 225)}</div>`;
  // M: Fällig at an M of 380 px: the line of the figure.
  const dueL = '<span class="nm">Helios Solar Systems SE</span> · Ende der Haltefrist · ohne Bestand';
  const mCut = tile(k('due'), 'M', sp('due', 'M', { l: dueL }), {}, 380).replace('<div class="s-l"', '<div class="s-l" style="display:block;height:auto;white-space:normal;overflow:visible"');
  const mLeft = tile(k('due'), 'M', sp('due', 'M', { l: dueL }), {}, 380);
  // L: Crashes im Vergleich at an L of 380 px: a column.
  const tbl = (cut) => `<table class="tab"><tr><th>Fenster</th><th class="r">Benchmark</th><th class="r">Niedrigste</th>${cut ? '<th class="r cut-x" style="max-width:34px;overflow:hidden;text-overflow:ellipsis">Erholt</th>' : ''}</tr><tr><td>Sommer-Rücksetzer</td><td class="r neg">−11,5 %</td><td class="r neg">−4,0 %</td>${cut ? '<td class="r">—</td>' : ''}</tr><tr><td>Synthetischer Dip</td><td class="r neg">−2,4 %</td><td class="r neg">−3,1 %</td>${cut ? '<td class="r">13.…</td>' : ''}</tr></table>`;
  const lCut = tile(k('crashes'), 'L', sp('crashes', 'L', { b: () => `<div style="overflow:hidden">${tbl(true).replace('Benchmark', 'Bench…')}</div>` }), {}, 380);
  const lLeft = tile(k('crashes'), 'L', sp('crashes', 'L', { c: comps([['Niedrigste im Depot', '−4,0 %', 'neg']]), b: () => tbl(false) + '<p style="margin:8px 0 0"><span class="gone">Spalte „Erholt“ weggelassen, in „Alle Fenster“</span></p>' }), { short: true }, 380);
  // XL: Wertentwicklung at an XL of 760 px: the legend table's last column.
  const xlB = (drop) => `<div style="display:grid;grid-template-columns:minmax(0,1.3fr) minmax(0,1fr);gap:18px">${stacked(400, 190)}<table class="tab"><tr><th>Kategorie</th><th class="r">Wert</th><th class="r">Anteil</th>${drop ? '' : '<th class="r">Veränd.</th>'}</tr>${[['Crypto', '2.569,68', '2,9 %', '+12,3 %', 1], ['Stability', '7.011,60', '7,9 %', '+14,2 %', 2], ['Growth', '26.320,60', '29,8 %', '+11,0 %', 3], ['Nicht zugeordnet', '33.226,39', '37,6 %', '+3,8 %', 4], ['Cash', '19.178,75', '21,7 %', '+18,7 %', 5]].map(([n, v, a, d, kk]) => `<tr><td style="white-space:${drop ? 'nowrap' : 'normal'}"><svg width="9" height="9" style="display:inline;width:9px;margin-right:6px"><rect class="band${kk}" width="9" height="9" rx="2"/></svg>${n}</td><td class="r">${v}</td><td class="r">${a}</td>${drop ? '' : `<td class="r pos">${d}</td>`}</tr>`).join('')}</table></div>${drop ? '<p style="margin:6px 0 0"><span class="gone">Spalte „Veränd.“ weggelassen, in „Ganze Ansicht“</span></p>' : ''}`;
  const xlCut = tile(k('performance'), 'XL', Object.assign({}, XL.performance, { b: () => xlB(false) }), {}, 760);
  const xlLeft = tile(k('performance'), 'XL', Object.assign({}, XL.performance, { b: () => xlB(true) }), { short: true }, 760);
  return page('I63 · Board 05 — weglassen, nie abschneiden', `
<header class="mock-board mock-head"><h1>I63 · Board 05 — was nicht passt, fällt ganz weg: nie abgeschnitten ${SYN}</h1>
<p class="mock-note">Regel (3) der Idee: ein Platz, der bei schmalerer Breite nicht passt, wird ganz weggelassen — keine Zahl mit „…“, kein halber Satz, keine Einheit unter der Zahl. Je Größe ein Beispiel am schmaleren Raster (Dashboard 760 px), links wie es heute bricht oder abschneidet (rot umrandet), rechts die Empfehlung (gestrichelt: was weggelassen ist, nur hier zur Erklärung beschriftet). Ein Name in einer Liste bleibt die eine Ausnahme: er darf mit „…“ enden und steht ganz im Tooltip (Anatomie, Punkt 4).</p>${LEGEND}</header>
<section class="mock-board"><div class="mock-pickbar">
<p><b>Wie:</b> (a) Begleiter und die Teile einer Zeile stehen in einer Zeile, die umbrechen darf, aber nur eine Zeile hoch ist: was nicht mehr hineinpasst, bricht in die unsichtbare zweite Zeile und ist ganz weg, nie halb — ohne Schwellen, in jeder Schrift. (b) Ganze Plätze und Tabellenspalten fallen per Container-Abfrage an der Kachel bei der Breite, die die Inhaltstabelle je Art nennt, in der Reihenfolge, die sie nennt (zuerst der Umfang im Fuß, dann der Verlauf im Kleinen, die Einheit, die letzte Spalte, zuletzt die Zeile unter der Zahl). (c) Die Kennzahl, der Titel und der Link fallen nie weg und werden nie gekürzt; der Titel bricht zwischen Wörtern um (Nachtrag vom 02.12., Punkt 4).</p>
<p><b>Gemessen</b> (Breitenprüfung, <code>test/browser</code>): an 1200, 834, 760 und 393 px, in Inter und DejaVu Sans, für jede Art in jeder Größe: jeder markierte Platz liegt ganz in seiner Kachel oder ist nicht sichtbar; kein Element außer einem Namen hat ein abgeschnittenes Ende (<code>scrollWidth &gt; clientWidth</code>); jeder Begleiter ist ganz sichtbar oder ganz außerhalb; Kennzahl, Titel und Link sind immer da.</p></div></section>
${ex('① S <small>„Gesamtwert“ und „Datenqualität“: heute 207 px (Foto, Dashboard 827 px), empfohlen S 189 px (Dashboard 760 px)</small>', 'Gesamtwert: „EUR“ fällt weg statt unter die Zahl zu rutschen (die Währung steht im ⓘ und in der M), der Verlauf im Kleinen ebenso, der Umfang im Fuß auch; die Warnzeile bleibt. Heute rutscht „EUR“ unter die Zahl und schiebt die Zeile darunter nach unten. Datenqualität: die Zeile „3 Anleihen auf zwei Preisskalen“ bricht heute auf zwei Zeilen um (am Schreibtisch endet sie mit „…“); empfohlen passt sie nicht in eine Zeile und fällt ganz weg; die Zahl „5 offene Punkte“ und „Prüfen →“ bleiben.', fig(tag('before', 'bricht um'), 'heute: Einheit unter der Zahl, Zeile auf zwei Zeilen', sWrongHtml), fig(tag('rec', 'weggelassen'), 'empfohlen', sRightHtml))}
${ex('② M <small>„Fällig“, M 380 px breit</small>', 'Die Zeile unter dem Datum hat drei Teile. Heute bricht sie um (das Foto zeigt es an der S mit drei Zeilen) und schiebt die Liste nach unten; die Kachel verliert ihre Linien zur Nachbarin. Empfohlen steht sie in einer Zeile: „ohne Bestand“ fällt als ganzer Teil weg; der Name bleibt ganz und endet nur dann mit „…“, wenn er allein breiter als die Zeile ist.', fig(tag('before', 'bricht um'), 'die Zeile so umbrechend wie heute', box(mCut, 380, 225)), fig(tag('rec', 'weggelassen'), 'empfohlen', box(mLeft, 380, 225)))}
${ex('③ L <small>„Crashes im Vergleich“, L 380 px breit</small>', 'Die Tabelle verliert ihre letzte Spalte „Erholt“ ganz, statt „Bench…“ und „13.…“ zu zeigen (das schnitt schon am Fenster von 1000 px, Nachtrag vom 02.12., Punkt 4); „Alle Fenster →“ führt zu allen Spalten.', fig(tag('before', 'schneidet'), 'abgeschnitten', box(lCut, 380, 451)), fig(tag('rec', 'weggelassen'), 'empfohlen', box(lLeft, 380, 451)))}
${ex('④ XL <small>„Wertentwicklung“, XL 760 px breit</small>', 'Heute (Foto, 827 px) bricht „Nicht zugeordnet“ schon auf zwei Zeilen um; bei 760 px wird die Tabelle enger und ihre Zeilen ungleich hoch. Empfohlen verliert sie ihre letzte Spalte „Veränd.“ ganz (sie steht in „Ganze Ansicht“), die Namen bleiben einzeilig; die drei Begleiter passen und bleiben.', fig(tag('before', 'bricht um'), 'so umbrechend wie heute', box(xlCut, 760, 451)), fig(tag('rec', 'weggelassen'), 'empfohlen', box(xlLeft, 760, 451)))}
`);
}

// ---------- write ----------
const boards = { '01-vorher-heute': board01, '02-inhalt-je-groesse': board02, '03-linien-ueber-die-reihe': board03, '04-ueberblick-ruecksetzer': board04, '05-weglassen': board05 };
for (const [name, fn] of Object.entries(boards)) {
  fs.writeFileSync(path.join(__dirname, name + '.html'), fn());
  console.log('wrote ' + name + '.html');
}

// The content table as Markdown, for the README and the plan.
if (process.argv.includes('--table')) {
  const cell = (k, s) => (k.d[s] ? k.d[s] + ((k.add || []).includes(s) ? ' **(new)**' : '') : '—');
  let md = '| Kind (`key`) | Today | Recommended | S | M | L | XL |\n|---|---|---|---|---|---|---|\n';
  for (const k of K) md += `| ${k.title} (\`${k.key}\`) | ${k.today} | ${k.rec} | ${cell(k, 'S')} | ${cell(k, 'M')} | ${cell(k, 'L')} | ${cell(k, 'XL')} |\n`;
  console.log(md);
}
