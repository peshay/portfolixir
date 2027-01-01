# Board: Sprint 45, „Rendite je Monat“ and „Handelsaktivität“

Drawn on 2027-01-01 for Lane H, before the widgets were built. ADR-0063 decides
what they compute; this board decides their form, in every size at 1200 and at
393 px. The board's prose and labels are German, every figure is synthetic.

| File | What it is |
|---|---|
| `01-rendite-je-monat-und-handel.html` → `--light.png`, `--dark.png` | **①** „Rendite je Monat“ (`monthly_returns`) at L and „Zeile“. **②** „Handelsaktivität“ (`trading_activity`) at M, L and „Zeile“. |
| `board.css` | The board's stylesheet, on the app's tokens. |
| `build.js` | Builds the page (`node build.js`). |
| `render.js` | Renders it light and dark at 1280 px and 1x (`node render.js`; Playwright's Chromium), reduced to 256 colours with Pillow. It first names every drawn tile whose content leaves its box, and exits non-zero on one. |

## What it decides

### ① A year is two rows of six months, wherever thirteen columns do not fit

- **Under a tile of 720 px**, so at L and on a phone, a year is a block: its name
  and figure, then its months in two rows of six, each cell with the month's name
  over the figure. At L the name stands before the rows, on a phone above them.
  *Why:* thirteen columns leave 37 px a month in an L, and „−1.234“ takes 45 at
  12 px, the smallest type a tile may have. Six columns leave 75 px there and 51
  on a phone. *Why two rows of six and not four of three:* a year would be twice
  as high, and four years would not fit an L.
- **From 720 px**, so in a „Zeile“ on a desk, a year is one row with the months as
  columns, where a month reads down the years.
- **One form for both units.** The switch changes figures and moves nothing.
- **A half year without a month between the first booking and today is left out.**
- **From 10,000 in a month the whole table is in thousands**, one decimal, and the
  foot says so: one unit per table, and the widest figure fits a phone's cell.
- **The shade follows the month's return in both units**, in six fixed steps (up to
  1, 2, 4, 6 and 10 %, and above); its colour follows the sign of the figure
  shown. *Why:* a fixed step in money would mean another thing in every depot.
- **The year has no shade**, its figure takes the gain or loss colour: a year is
  not measured in steps made for a month.

Not taken: smaller type, a sideways scroll on the phone (the year would leave the
sight), four rows of three.

### ② Buys up, sells down, violet and grey

- **The colours are fixed**, whatever the accent: two of the three accents are the
  gain's and the loss's colour, and a buy is no gain.
- **One scale for both directions**, so a sale of the same size is as high as a
  buy.
- **L adds what stands in no bar**: fees, taxes, deliveries, bookings without a
  rate. „Zeile“ adds the table under „Daten als Tabelle“.
- **The newest bookings are not listed under it.** No component draws a few
  bookings on a dashboard (the closed trades of „Verkaufsrückblick“ are sales with
  their gain), so the foot leads to the bookings.

## Built otherwise

- **①, „in Tsd. €“** stands on the switch, in either unit, and not in the foot: an
  L beside the sidebar is 460 px wide at 1200, where the longer foot took a second
  line and the last year's row with it.
- **①, the width of the forms**: the block's figure stands before its rows from a
  slot of 400 px and the table begins at 820 px, measured in both fonts.
- **②, the bars** have square ends, as the bars of „Jahre, aufklappbar“ (board
  02) have: both are SVG in the plot's one stretched box.
