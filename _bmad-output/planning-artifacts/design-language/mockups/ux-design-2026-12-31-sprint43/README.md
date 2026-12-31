# Planning board: Sprint 43 — answers at a glance

Drawn on 2026-12-31 for the Sprint 43 planning PR. It puts two choices
before the owner (① and ④), shows the form of two surfaces the plan decides
(② and ③) and gives an outlook on Sprint 44 (⑤).

The board's prose is German and addressed to the owner, and the drawn tiles
carry the app's DE labels. Everything else is English.

| File | What it is |
|---|---|
| `01-antworten-auf-einen-blick.html` → `--light.png`, `--dark.png` | **① „Kennzahlen“**: today's tile beside A (one part per asset class and cash, at S and M; recommended) and B (securities, crypto and cash). **② „Wertentwicklung“**: the button „Ansicht merken“ beside the switches. **③ „Allokation und Drift“**: the first level and the level below after a click, with quantity, amount, price and date. **④ „Bitcoin-Zyklus“**: today beside A (the low so far starts a part of the next top's band; recommended). **⑤ Outlook, Sprint 44**: „Dips im Vergleich“, not decided here. |
| `board.css` | The board's stylesheet: Sprint 42's sheet, plus tiles at the grid's own sizes. |
| `build.js` | Builds the page (`node build.js`). |
| `render.js` | Renders it light and dark at 1300 px and 1x (`node render.js`; Playwright's Chromium), reduced to 256 colours with Pillow. It first names every drawn tile whose content leaves its box, and exits non-zero on one. |

## The recommendation

### ① A: one part per asset class

Flip phrase: „nur drei Teile“ (B).

*Why A:* the question a bar raises beside a total is what the total is made
of, and a single company beside a fund is the difference that matters most
in it. B hides that difference in one part. The catalog already holds the
class of every security, so A needs no upkeep. At S the three largest
classes stand by name and the rest in one line, so the tile does not grow.

### ④ A: the low so far counts, provisionally

Flip phrase: „Tief erst am Zyklusende“.

*Why A:* after the low's band has ended, a deeper low is a fact the forecast
of the next top can use, and until the next halving the view would ignore
it. It is marked as not final and moves with every lower close. The low's
own band stays where it was, or it would be measured against the price that
moved it.

## How it was drawn

Every tile is drawn by hand with the board's own classes on the app's tokens
(`priv/static/app.css`). The board shows shape and content, not the final
spacing. No tile is a photograph.

## Synthetic data only

Every name, weight, price and date is invented (`build.js`). The curve in ④
is a drawn line and follows no instrument. No portfolio data, no machine
detail.

## Rebuilding

```bash
node build.js && node render.js
```

Run from this directory. `render.js` needs Playwright's Chromium (set
`PLAYWRIGHT_CHROMIUM_EXECUTABLE` for another browser).
