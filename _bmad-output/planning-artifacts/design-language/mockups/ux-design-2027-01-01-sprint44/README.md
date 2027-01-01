# Planning board: Sprint 44 — dips compared

Drawn on 2027-01-01 for the Sprint 44 planning PR. It puts one choice before
the owner (①) and shows the form of two surfaces the plan decides (② and ③).

The board's prose is German and addressed to the owner, and the drawn tiles
carry the app's DE labels. Everything else is English.

| File | What it is |
|---|---|
| `01-dips-im-vergleich.html` → `--light.png`, `--dark.png` | **① „Dips im Vergleich“**: a row per security and a column per fall, at XL („Gefallen“), at L („Erholt“) and on a phone, with the count of the finished falls (A, recommended); B is the same table without the count. **② „Dips und Crashes“**: today's crash chart beside the one that also names falls from 5 %. **③** What becomes of the four crash widgets. |
| `board.css` | The board's stylesheet: Sprint 43's sheet, plus the heat table and the phone's tile. |
| `build.js` | Builds the page (`node build.js`). |
| `render.js` | Renders it light and dark at 1300 px and 1x (`node render.js`; Playwright's Chromium), reduced to 256 colours with Pillow. It first names every drawn tile whose content leaves its box, and exits non-zero on one. |

## The recommendation

### ① A: the table with its count

Flip phrase: „ohne Zählung“ (B).

*Why A:* the operator asked which securities hold in a fall and which come
back soon. Both are questions over several falls, and without a count every
reader does the counting by eye. A count that always names how many falls it
rests on („1 von 2“) shows how little that can be.

*Why no average and no grade:* the falls differ in length, depth and cause,
and there are few of them. One figure over them would read as an answer to
„what do I buy next time“, which ADR-0058 §8 keeps out.

## What is drawn and not decided

- The names of the falls are synthetic. A fall without a name shows its dates.
- The widths of the columns, and how many falls fit at L in the wider font, are
  the first slice's to settle.
