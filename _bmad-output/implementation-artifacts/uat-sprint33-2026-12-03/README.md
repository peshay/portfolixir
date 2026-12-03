# Sprint 33 UAT persona on the review seed (2026-12-03)

The closing act's walk of the Sprint 33 plan
(`sprint-plan-2026-12-03-sprint33.md`, D-8: "the UAT persona walks the
review seed with a booking dated ahead, a buy after the last close and a
priced delivery, at 1200 px and 393 px, and reads the Wealth total, the
walk's end value, the API and MCP figures side by side"). Every figure is
from the synthetic review seed (`priv/demo/finding_surfaces_seed.exs`);
nothing describes a real person or portfolio.

## How the walk ran

- **One database, two builds.**
  - A fresh development database was migrated and seeded on `main` at `9d23fb9` with the review seed, as `priv/demo/README.md` says (`PORTFOLIXIR_BACKGROUND_FETCH=off`), plus four bookings of the walk's own.
  - "Before" was photographed on `main`.
  - The same database was then migrated on the sprint tip `5b5dfd4` (no migration was pending) and photographed again as "after". This is the upgrade path, with no reseed.
- **The browser:** Playwright's Chromium, German, light theme, device scale 2, full pages, at 1200 px and at 393 × 852. The images here are reduced to 256 colours to keep the repository small. The app's day was Thursday 03.12.2026, in UTC.
- **API and MCP:** the API reads used a throwaway bearer token from the server's environment; it is in no file here. MCP was the companion built from each checkout, called over stdio.
- **The walk's own bookings,** all in the portfolio "Demo Depot":
  - (103) a buy of 2 Microsoft dated 06.12.2026, three days ahead;
  - (104) a buy of 10 "Fernhollow Instruments AG" on 02.12.2026 at 60.00, after its last close of 50.00 on 01.12.2026;
  - (105) an inbound delivery of 5 "Glimmerdale Werke AG" at 42.00 on 28.11.2026, a security with no close;
  - (106) a cash transfer of 475.00 CHF from the EUR account "Demo Cash" to "Tagesgeld CHF" on 30.11.2026, with a settlement amount of 500.00 EUR. `main` accepted it; the sprint refuses a new one.

## The figures, side by side

| Figure | `main`: valuation (screen = API = MCP) | `main`: walk | tip: valuation (screen = API = MCP) | tip: walk |
|---|---|---|---|---|
| Demo Depot, total with cash | 74,960.12 | 75,270.12 | 75,270.12 | 75,270.12 |
| All portfolios ("Alles") | 88,232.02 | 88,542.02 | 88,542.02 | 88,542.02 |
| Microsoft | 12 shares, 2,814.24 | 10 shares, 2,345.20 | 10 shares, 2,345.20 | 2,345.20 |
| Fernhollow | 10 × 50.00 (close 01.12.) | 600.00 | 10 × 60.00 (booked price 02.12.) | 600.00 |
| Glimmerdale | unvalued, "kein Preis" | 210.00 | 5 × 42.00 (booked price 28.11.) | 210.00 |

On `main` the two engines were 310.00 apart: 100.00 for Fernhollow plus 210.00 for Glimmerdale. The Overview showed 88,232.02 as its total and 88,542.02 in its own category chart, on one page. On the tip, both read the same figure to the cent.

## The checks

| Check | Result |
|---|---|
| a) The Wealth total equals the walk's end value, for the Demo Depot and for all portfolios, on screen, over the API and over MCP | passed |
| b) The buy dated ahead counts from its date: Microsoft is 10 shares in both engines | passed |
| c) The buy after the last close and the priced delivery are valued at their booked prices, and both basis lines state the rule | passed |
| d) The Overview's data-quality line counts both new findings, and each finding's list holds exactly its booking (106, 103) over the screen, the API and MCP | passed, with one S3 (below) |
| e) A new cross-currency transfer over the API is refused with 422 and a readable error, and nothing is stored | passed |
| f) The Overview's total equals its category chart | passed |
| g) A buy of 1 Fernhollow at 0, booked and deleted again over the API, keeps Fernhollow at 60.00 (the owner's decision, #1576) | passed |

The cross-currency check's row for 106 also carries its stored `settlement_amount` ("500").

**Recorded, not fixed:** at the default size S, the Overview's data-quality tile folds everything after its three most severe findings into "+4 weitere", which is plain text. The dated-ahead finding is behind it, and opens only from a larger tile (`after-a2-…`). It is an S3 on the Overview's polish list (#1358).

## The images

| File | Shows |
|---|---|
| `before-a-overview-1200.png`, `after-a-overview-1200.png` | the Overview: the total and the category chart; the data-quality tile |
| `after-a2-data-quality-tile-L-1200.png` | the data-quality tile at size L, both new lines with their links |
| `before-b-dq-cross-currency-transfer-{1200,393}.png`, `after-b-…` | `/transactions?dq=cross_currency_transfer`: on `main` an unknown filter that lists every booking; after, the problem notice and booking 106 (the kind stays whole at 393 px) |
| `before-c-dq-dated-ahead-{1200,393}.png`, `after-c-…` | `/transactions?dq=dated_ahead`: likewise; after, the attention notice and booking 103 |
| `before-d-wealth-positions-1200.png`, `after-d-wealth-positions-1200.png` | Wealth: the positions with their price, its date and its source, and the basis line |
| `before-e2-classification-strategies-1200.png`, `after-e2-…` | the classification "Strategies": the result's basis line |
