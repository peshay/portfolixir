# Demo data

`portfolio_performance_demo.json` is a **synthetic** Portfolio Performance
JSON v1 export used to seed a demo instance for screenshots and documentation.
It contains no personal data — only well-known public companies/ETFs with full
legal names (so asset-class inference reads them as it would real holdings, and
the screenshots look like a real instance) and round, made-up amounts.

Contents: one cash account ("Demo Cash"), one depot ("Demo Depot"), and ~12
transactions (deposit, purchases, dividends, a sale, interest) across 7
securities (equities, two ETFs, Bitcoin).

## Seeding a demo instance

Use a throwaway database/port so your real dev data is untouched (dev config
honors `DATABASE_NAME` and `PORT`, and `DATABASE_HOST` and `DATABASE_PORT` for
a PostgreSQL other than the one on `127.0.0.1:5432` — prefix every command of
a recipe with the same values):

```bash
DATABASE_NAME=portfolixir_demo PORT=4003 mix ecto.create
DATABASE_NAME=portfolixir_demo PORT=4003 mix ecto.migrate
```

Then import the file through the Imports view (drag & drop, map everything as
"create new", apply), or via the JSON API / a small `mix run` script that calls
`Portfolixir.Imports.parse_portfolio_performance/2` and `Imports.apply/2`.

### The seeds make no outbound calls

`mix run` boots the application, and the dev configuration starts logo
discovery, the quote and FX sync, the news feeds' fetch and the chain read:
on its own, a seed run would send a logo lookup and a quote backfill for
every demo security to the public providers. Every seed command below
therefore sets `PORTFOLIXIR_BACKGROUND_FETCH=off`, which leaves all of them
off from boot, so a seed run makes **no outbound
calls** and the seeded data does not depend on any provider being reachable
(#963). Every seed refuses to run without it. A server
started on the seeded database (`mix phx.server`) fetches as usual; give it the
same switch to keep a walkthrough instance offline too.

## Quote history (offline)

The demo export carries transactions only. To render charts and valuations
without any market-data sync, seed deterministic synthetic weekly closes
(seeded RNG, anchored at each security's last trade price):

```bash
DATABASE_NAME=portfolixir_demo PORT=4003 PORTFOLIXIR_BACKGROUND_FETCH=off mix run priv/demo/quotes_seed.exs
```

## Strategies + target weights (optional)

To reproduce the target-vs-actual rebalancing view shown in the README, seed a
small "Strategies" classification with target weights after importing:

```bash
DATABASE_NAME=portfolixir_demo PORT=4003 PORTFOLIXIR_BACKGROUND_FETCH=off mix run priv/demo/strategies_seed.exs
```

It builds a Stability / Growth / Crypto tree fitted to the demo securities,
assigns each holding to a category, and sets target weights plus a cash target,
so the portfolio allocation view (classification "Strategies") shows
per-category drift.

## Review walkthrough surfaces (agentic review, UAT)

The closing act of an epic batch walks the app on data that fires every alarm
surface. `finding_surfaces_seed.exs` builds exactly that instance: it imports
the demo dataset, seeds the quote history and the Strategies tree, and adds a
held position whose quote went stale, a delivered position with no price
("Placeholder Anleihe 2031 3,25%", stored as a bond since #1127 reads its
bond word; the held security with no asset class is "Ostsee Logistik 4,10%
2028/2033", below), a watch-list security with no classification, a USD cash
account with a balance and no exchange rate, recent bookings, buckets and a
view, a depot snapshot, a tax profile with a recorded statement, a
research log whose risk entry is superseded by a retraction, and a
security-event calendar on both a held and a watch-list security (all four
timing qualifiers, one unconfirmed past date, one nobody has re-read).

The Sprint 19 PR α stories added their surfaces (step 16 of the seed):

- **Foreign cash before its first rate (#1055):** "Tagesgeld CHF" receives
  2,000.00 CHF four weeks before CHF's first stored rate, so the
  contribution table of Holdings (default period, one year) names it as counting zero on
  some days and says that its whole balance entered "Currency effect on cash"
  with the first rate.
- **Cross-currency fees and taxes (#1051):** "Larkspur Robotics Inc", priced
  in USD, bought through the EUR Demo Cash with fees and taxes in EUR; the
  contribution table shows them as the position's costs. The seed stores no
  USD rate, so this is the no-rate case; step 12's CHF buy is the converted
  one.
- **Category result across base currencies (#1048):** a second portfolio,
  "Dollar Depot", with base currency USD, holds Harborline Freight Inc and
  Larkspur, both filed in the Strategies tree; the classification screen's
  EUR result leaves both out and names them, Harborline with its native cost
  ("Einstand … USD") and Larkspur, held in a EUR and the USD portfolio, with
  its reason.
- **Bonds on two scales (#1068):** "Kestrel Anleihe 2030 2,75%" (quotes near
  100, booked near 1: the nominal booked as the quantity, 50 pieces at
  0.985, so the bond page shows a 5,000.00 EUR nominal and the value counts
  a hundredfold too high), "Birkenhain Wasser Anleihe 2029 1,50%" (the
  reverse) and "Ostsee Logistik 4,10% 2028/2033" (no asset class, a coupon
  and a maturity date, booked as Kestrel is), all held: the data notes of Holdings name them,
  the unclassed one with its "ohne Anlageklasse" badge, and the Overview's
  data-quality line counts them. The list it opens (`?dq=two_scales`)
  carries a note per direction (#1121), and Birkenhain's own Overview the
  reverse note (#1112).
- **A booking that does not match its quote (#1112):** "Tamarisk Systems
  Inc.", held in the Demo Depot, quoted around 41.20 and bought at 4.12, a
  tenth of the day's close: its Overview carries the implausible-quote
  note, and the list's `?dq=implausible_quote` names it. The quotes are
  right, so no stored close moves the depot's value history.
- **What the total leaves out (#1081):** the USD cash with no rate and the
  delivered position with no price are named under the Overview's "Alles"
  card.
- **Gesamtpreis row error (#1076):** `pp_csv_gesamtpreis_demo.csv` is a small
  Portfolio Performance CSV whose sell row's Gesamtpreis contradicts Betrag −
  (Gebühren + Steuern). The seed does not import it: drop it into Imports by
  hand and the preview names the row as not imported. Discard the preview
  afterwards.
- **A delivery with a negative tax (#1188):**
  `pp_json_delivery_negative_tax_demo.json` is a small Portfolio
  Performance JSON export: a deposit on "Girokonto Lieferung", an inbound
  delivery of 10 "Quillmere Optics AG" into "Depot Lieferung" carrying a tax
  unit of -0.40, and a purchase of 5 shares for 501.00. The seed does not import
  it: drop it into Imports by hand (the Sprint 21 plan's round trip 4) and
  the preview names the delivery as not imported, with its remedy, while
  the rest previews; confirmed, Girokonto Lieferung reads 499.00 and the
  depot holds 5 shares.

The Sprint 21 security fixes added theirs (step 17 of the seed, amendment
D-12); the agent is an API token, as the app reads its writes:

- **A name the agent gave (H14):** "Barreserve höchstens 30 %", created by
  the operator as "Barobergrenze" and renamed by the agent: the own rules on
  Risk and the rule dialog mark the name as the agent's, while the version stays
  the operator's.
- **A statement the agent recorded (K12):** "Beispiel Direktbank", for the
  prior tax year beside "Example Bank": the Tax page reads "recorded ·
  Agent", and the trim budget's basis line marks the institution.
- **A merge that restates realized gains (K11):** two copies of "Thornbury
  Water Fund", left un-merged, each bought 10 and sold 5. Merged, one FIFO
  queue lets the later sale close the older lot: the preview states 2025's
  realized result for both sides, the merged one and a change of +50.00
  EUR, and the open lots' cost likewise.
- **Income without a rate (K07):** a USD dividend on Harborline Freight Inc
  in the US Depot of the EUR Demo Depot. The seed stores no USD rate, so the
  income report leaves it out of every total and names it, with its
  currency and security.
- **A split across two portfolios (K09):** "Wexmoor Instruments AG", held
  in the Demo Depot and in a second EUR portfolio, "Family Depot", split
  2:1: one split row in each, and both holdings doubled (20 and 12 shares).

The Sprint 21 money fixes add theirs (step 18 of the seed, plan D-14):

- **A bond's coupon is its income (#928, round trip 2):** a portfolio of
  its own, "Anleihen", imported from `pp_json_bond_coupon_demo.json`: the
  bond "Larkspur Rail AG 4,00 % Anleihe 2031" and its coupon of 400,00 EUR,
  which keeps its bond, beside 1,10 EUR of account interest. Holdings shows
  every portfolio at once, so read the contribution figures in a view of
  "Anleihen" alone: on Accounts & depots, tag the "Coupon-Depot" row of
  "Anleihen" (depot and cash account together) with a new bucket, say
  "Anleihen"; on Views, create a view that includes that bucket only; pick
  it in the view menu of the dashboard Holdings. Over 01.01.2026 – 30.06.2026 the
  contribution table then reads the bond 525,00 EUR (Erträge 400,00) and
  "Zinsen" 1,10 EUR, the result 526,10 EUR.
- **The coupon file's second drop (round trip 2):** the Imports page books
  into the default portfolio, "Demo Depot" (ADR-0024), not into
  "Anleihen", so the check is made there: drop
  `pp_json_bond_coupon_demo.json` into Imports once (it books into Demo
  Depot, its accounts created there), then drop it again (it books
  nothing), then `pp_json_bond_coupon_reexport_demo.json` (the coupon at
  09:31 instead of 09:30; it books nothing, and the coupon is named as
  already booked by its figures). Income reads Demo Depot too: after the
  first drop its "Je Position" lists the bond and "Zinsen" apart.

Sprint 21's money batch adds round trip 1 (step 18 of the seed, the plan's
D-14), in a portfolio of its own, "Round Trip Depot":

- **Imported, then sold by hand (#1198):** a Portfolio Performance file buys
  10 "Kestrel Bay Resources Inc." (CAD, because the seed stores no USD rate)
  from the EUR account for 806.00 EUR, the legs derived from the stored 1
  EUR = 1.25 CAD; a hand-booked sale at 120 CAD settles 960.00 EUR, 957.00
  EUR after the fee. The
  closed trade reads 188.75 CAD, and Cash flow → Trades 151.00 EUR, the cash
  the two bookings moved.
- **A trade not convertible (#1198, board 09):** the same file buys 10
  "Arbolia Inc." (USD) with no USD rate stored, so no legs; sold by hand in
  USD, its closed trade has no cost in dollars. The security's Trades tab
  keeps the row with the reason dash and names the remedy; the section
  Trades of Cash flow and the Overview card leave it out of every total and name it.

Sprint 26's "After the sale" (I18 modes 1 and 2, FR-50; step 21 of the
seed) reads each sale against the closes around it:

- **Three sales with closes around them:** "Wrenfield Gardens AG",
  "Brightwater Utilities plc" and "Saltmarsh Logistics SE", and the flagged
  benchmark "Kestrel Industrial Group NV Index", carry a weekday close from
  a few days before the sale up to the day of the first run, synthetic
  closes on a straight path. Cash flow → „Nach dem Verkauf“ reads
  their spans with figures and the spans that have not ended as „läuft“;
  the other sales keep their reasons („kein Startkurs“, „kein
  Wechselkurs“). The sold securities are no longer held, so no value
  history moves.

Sprint 29's shared bar of labelled controls (issue 1435, L2; step 22 of the
seed) needs a state for each bar it moved:

- **Two open predictions:** on "Nordic Timber Holdings AB", one the
  operator's and one an agent's with the model "model-synthetic-1", both
  synthetic and resolving in 60 and 90 days, so Vermögen → Prognosen shows
  its author and model chips. They are written only while no prediction
  exists. The allocation's drift filter needs no step: it shows on the
  Strategies plan once „Daten als Tabelle“ is open.
- **One crash window** (step 23, with the Crashes section of Sprint 29
  C6): a manual window „Synthetic dip“ from 40 days ago to its low 20 days
  ago, so Vermögen → Risiko's Crashes section shows its bar of labelled
  controls. It is written only while no manual window exists.

Sprint 30's polish pass (#1366, W2; step 25 of the seed) needs two
cases its board drew by hand:

- **A day of negative cash:** "Demo Cash" is overdrawn 45 days back, by
  the day's cash in the Everything view plus 11.865,00 EUR, and paid back
  two days later, both bookings noted "review seed: overdraft", so the
  stacked chart's cash band dips to −11.865 on two days, less than one axis
  step, and the axis reaches one round step below zero.
- **A crash benchmark:** "Vanguard FTSE All-World UCITS ETF USD Acc",
  whose seeded weekly closes fall more than 10 % once in the last year, so
  the Crashes section of Risk shows a detected window beside the
  manual one. It is chosen only while no crash benchmark is.

```bash
DATABASE_NAME=portfolixir_review PORT=4003 mix ecto.create
DATABASE_NAME=portfolixir_review PORT=4003 mix ecto.migrate
DATABASE_NAME=portfolixir_review PORT=4003 PORTFOLIXIR_BACKGROUND_FETCH=off mix run priv/demo/finding_surfaces_seed.exs
```

It is **idempotent**: every step asks whether its rows are already there, so a
second run adds nothing. The quote history is written with the import, on the
first run only, and a later step's quotes only while their security has none:
a second run, on a later day too, leaves every row count and value as the
first left it, so a re-seeded database shows the figures the first run showed
(#1126).
It makes **no outbound calls** (see "The seeds make no outbound calls" above) and refuses to run without the switch. Synthetic all
the way down — no real holdings, no real institution, no real person.

The screenshots and the tour GIF under `docs/screenshots/` were produced from
this dataset.

## Regenerating the screenshots

`screenshots.mjs` rewrites every PNG under `docs/screenshots/` from an
instance seeded as above — **never from a live instance**: the images are
committed to a public repository, and the script photographs whatever the
instance shows. It needs Node 22 or newer and Playwright with its Chromium,
and Python 3 with Pillow (`pip install Pillow`) or `pngquant` for its last
step. The tour GIF (`tour.gif`) is not produced by the script: it is seven
windows of 860 × 554 px in English, the dashboard "Holdings" in the three
accents and in the dark theme, then the section Allocation of "Allocation &
targets" in both themes and with its table open.

Seed a throwaway database as in "Review walkthrough surfaces", then start the
server on it, offline and with a throwaway UI password:

```bash
DATABASE_NAME=portfolixir_review PORT=4003 PORTFOLIXIR_BACKGROUND_FETCH=off PORTFOLIXIR_UI_PASSWORD=demo-only-password mix phx.server
```

The guides' first steps — the first screen after the login, the import's
drop zone and the demo export's preview — show a new instance, so start a
second server on an empty database, migrated and nothing else, with the same
password:

```bash
DATABASE_NAME=portfolixir_fresh PORT=4004 mix ecto.create
DATABASE_NAME=portfolixir_fresh PORT=4004 mix ecto.migrate
DATABASE_NAME=portfolixir_fresh PORT=4004 PORTFOLIXIR_BACKGROUND_FETCH=off PORTFOLIXIR_UI_PASSWORD=demo-only-password mix phx.server
```

and, in a third shell from the repository root:

```bash
PORT=4003 FRESH_PORT=4004 PORTFOLIXIR_UI_PASSWORD=demo-only-password node priv/demo/screenshots.mjs
```

`PLAYWRIGHT_MODULE` names Playwright's entry point when the package is not
resolvable from the repository (a global install, for example
`PLAYWRIGHT_MODULE=/usr/lib/node_modules/playwright/index.mjs`, or the
browser tests' own, `test/browser/node_modules/playwright/index.mjs`), and
`SCREENSHOTS_DIR` writes somewhere other than `docs/screenshots/`.

The script talks to `http://127.0.0.1:$PORT` and `:$FRESH_PORT` only — the
browser aborts every request to another host or port — and changes nothing
on either instance: the dialogs it photographs are opened, never confirmed,
and the import preview it photographs is discarded.

**Every picture comes in four variants**, `<name>.<lang>.<theme>.png`: the
German and the English UI (`de`, `en`, picked by the browser's language, as
for a reader with no stored choice), each in the light and the dark theme,
with the violet accent (Sprint 36 F1, I37). A docs page shows them through
`docs/_includes/screenshot.html`, which picks the page's language and lets
the reader's system pick the theme; the README shows the English pair in a
`<picture>`. The script then reduces every PNG to a palette of 256 colours
(`quantize_screenshots.py`), which keeps the set at about 6.7 MB.

Every image is 1440 px wide (the contribution table, the merge list and a
classification's tree are cropped to their section of the page, 1220 px; the
menu's phone shots `phone-*` are a 393 × 852 window and, turned sideways,
844 × 390). The pictures named `lookup-<page>` are the first picture of each
handbook look-up page (the interface page uses `phone-tabbar`), and
`guide-<step>` the guides' steps. A picture whose page height changes with a
new capture changes the size its page states: the docs test
`docs_screenshots_test.exs` names the page and the size to write.
