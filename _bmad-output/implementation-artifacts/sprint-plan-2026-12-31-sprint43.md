# Sprint 43 — the dashboard answers the question it raises: what the wealth consists of, a kept view, a drift down to the security, a cycle that counts the low so far

**Status: ADOPTED by the merge of the Sprint 43 planning PR.** The merge
signs (ADR-0026 step 1, as amended on 2026-10-08):

- the decisions below;
- ADR-0062's amendment of 2026-12-31: the key figures without the total,
  the composition by asset class, the kept view of „Wertentwicklung“, the
  drift widget that opens a category in place, real estate outside the
  composition;
- ADR-0060's amendment of 2026-12-31: the low so far anchors the next top
  provisionally once the next low's band is past, and the high so far is
  shown;
- board 01 of `design-language/mockups/ux-design-2026-12-31-sprint43/`.

A fresh implementation session builds the sprint as **one sprint PR** of
about 37 commits, on `agent/<provider>/sprint-43` or the branch its
environment assigns. **Lanes K and B are risk tier** (ADR-0036): K adds a
money figure to a read, and B changes what a projection starts from.

## What you need to do

1. **Merge this PR, to adopt it.** Every choice below is decided, with its
   reason and a phrase that flips it. *Silence adopts each.*
2. **Look at board 01**
   (`ux-design-2026-12-31-sprint43/01-antworten-auf-einen-blick--dark.png`).
   It carries the sprint's two choices:
   - **① „Kennzahlen“.** *Adopted:* A, one part per asset class and cash.
     „nur drei Teile“ flips to B: securities, crypto and cash.
   - **④ „Bitcoin-Zyklus“.** *Adopted:* A, the low so far starts a part of
     the next top's band once the low's own band is past, marked as not
     final. „Tief erst am Zyklusende“ keeps today's rule; the low so far is
     then shown and moves nothing.
3. **Know what moved back by two sprints:** „Cashflow“ as a dashboard, the
   pages and the heatmap (D-2). „erst Cashflow“ keeps the order of 2026-12-17
   and puts this sprint after it.

**Nothing is asked during the sprint.** The first slice is shown as a look
(D-4).

## Where this comes from

The operator put a dashboard together and named seven things about it
(2026-12-31). Three were corrections, and the fix lane takes them in
the PR „dashboard corrections“ of the same day: the place of a dashboard in
the menu, the blank column „≈ zum Soll“ and the unnamed low in
„Bitcoin-Zyklus“. Three more need a decision or a new surface and are this
sprint. The seventh, dips and what holds in them, is a sprint of its own
(D-2).

## The verification basis

- **`main` on 2026-12-31** is at `a0802eece`, the end of the test review.
  Contract version 47. No planning PR is open; five Dependabot PRs are
  (#1617, #1618, #1684, #1685, #1686).
- **The order of the sprints** stood in the Sprint 42 plan, D-2: „Cashflow“,
  the pages, the heatmap, the seams, a third widget pass. Nothing of it has
  begun.
- **Read in the code:**
  - „Kennzahlen“ at S and M draws the valuation's total
    (`widgets/key_figures.ex`), and so does „Gesamtwert“. Its bar is cut at
    the cash quote, which counts deployable cash alone (ADR-0024), while
    its legend prints all cash: two bases in one picture.
  - The valuation it loads already carries each position's asset class and
    value. No read sums them.
  - The switches of „Wertentwicklung“ live in the page's state
    (`performance_sections` in `dashboard_live.ex`) and are gone with the
    page. A layout's item takes `view_id` and `period`
    (`dashboards/layout.ex`), and anything else is refused as unknown.
  - The allocation read answers `rebalance_quantity` per position, and the
    date of the price behind it: `price_date` for a held security,
    `quote_date` for one that is only a target. The unit price itself is in
    no field, and whether a hint rests on the security's own target or on
    its share of a category's drift has to be inferred from `target_weight`.
  - `Engines.Cycles.final_low/1` answers a low only for a closed window, so
    the part low to top is absent with `low_not_final` until the next
    halving.
- **Recomputed on the public BTC-EUR closes** (2026-12-31), the rule of
  ADR-0060 §4 with the low so far as anchor: the next top's window does not
  move, because the third part lies inside the hull of the other two. Its
  price range widens at both ends. The next low's band is unchanged.

## The cut

- **One theme: a widget answers the question it raises**, without a second
  number, a second click at every visit or a look at another page.
- **Left out, and why** (each flips by naming it):
  - **Dips and recoveries** (I55): Sprint 44. They need an amendment of
    ADR-0058, a read over many securities and windows whose cost has to be
    measured, and a board of their own. Section ⑤ of board 01 is an
    outlook, not a commitment.
  - **Real estate in the wealth**: not built (ADR-0062's amendment, point
    5). The idea I69 keeps the question.
  - **The overlap of the four crash widgets**: with Sprint 44, which works
    on the same surface and can drop or merge kinds in one migration.
  - **A security per „Bitcoin-Zyklus“ tile** (I66): the third widget pass.
  - **A finer rule for new highs than 20 %**: not built; ADR-0060's
    amendment, point 5, says why.

## Lanes (one PR: M, K, V, A, B, D)

**Lane M, maintenance (first; risk tier for its bumps, ADR-0036).**

| Story | What it does | Commits |
|---|---|---|
| M1 | **The version check** over Hex, npm, GitHub Actions, Elixir/OTP, the PostgreSQL image, BMAD and the protocol's revision. Each bump is its own commit; what is declined goes into the retrospective with its reason. It weighs #1684 (node), #1685 (Playwright) and #1686 (sobelow 0.20, which Sprint 42 declined until its two engines are compared side by side); #1617 waits for #1583 and #1618 for an audit | 2–3 |

**Lane K, what the wealth consists of** (ADR-0062's amendment, points 1, 2
and 5; board 01 ①). Risk tier: its own commit group and the figure pass of
D-5.

| Story | What it does | Commits |
|---|---|---|
| K1 | **The composition on the valuation read.** `Valuation.for_view/2` answers `by_asset_class`: per class its code, value, share of the total and number of positions, largest first; then cash as its own part; and the number of positions without a value. The class is `Security.effective_asset_class/1`, as the built-in tree reads it. Served by `GET /api/v1/valuation` and `GET /api/v1/views/:view_id/valuation`, in the MCP tools' answers, with its basis and a contract entry (additive). **Red first:** the parts add up to the total to the cent, on a seed with every class; a security in two depots is one position; a negative cash balance is a negative part and the others keep their shares of the same total; an unvalued position is counted and in no part; the payload names its basis | 1–2 |
| K2 | **„Kennzahlen“ at S and M draws it.** S: the bar, the three largest classes, the rest in one line that says how many classes it holds, and cash. M: every class, and the period's result, TTWROR and IRR as today. The total and the cash quote leave both sizes; the „Zeile“ keeps the total and takes the new bar. The privacy mode hides no share, as today. **Red first:** S and M print no total; the bar's segments and the legend's figures are the read's; with four classes S shows them all and no line for the rest; a class below zero has a line and no segment; „Überblick“ and a stored dashboard render without a change to their layouts | 2 |

**Lane V, „Wertentwicklung“ keeps its view** (point 3; board 01 ②).

| Story | What it does | Commits |
|---|---|---|
| V1 | **Two settings of the item `performance`:** `mode` and `level`, each from the closed list the switches offer, valid at „Zeile“ alone, refused for every other kind as „is not a setting a widget takes“. Over the API, the MCP schemas and the contract (additive). **Red first:** a layout with `mode: value` and `level: category` is stored and read back; an unknown value, another kind and another size are refused with the item's index; an agent that sends neither gets today's behaviour | 1–2 |
| V2 | **„Ansicht merken“.** Where the switches differ from the kept view, the button stands beside them; it stores both settings through the write path the period's pin uses, journaled, and leaves. The section opens with its kept view, on every device and in its full size. „Ansicht merken“ on the default view removes the settings. A dashboard that cannot be edited shows no button. **Red first:** after a click a new page load opens on value by category; a switch without the click stores nothing; two items of the kind keep a view each; the button is reachable by keyboard and announces what it did; pressed once in a browser walk (Sprint 42's process finding 2) | 1–2 |

**Lane A, the drift down to the security** (point 4; board 01 ③).

| Story | What it does | Commits |
|---|---|---|
| A1 | **The hint says what it was computed with.** Each position's row in the allocation read gains `unit_price` in the view's base currency, the price its `rebalance_quantity` was divided by, and `hint_basis`: `own_target` or `category_share`. The date stays where it is (`price_date` held, `quote_date` not held). API, MCP schemas, contract (additive), the computation basis. **Red first:** quantity times `unit_price` is the hint's amount within ADR-0016's rounding; a security with a target of its own answers `own_target`, one without `category_share`; a position valued at 0 has neither price nor hint; an unheld target answers its stored quote and date | 1–2 |
| A2 | **A row opens its category in place.** The name is a button; the table is replaced by the level below (subcategories, then securities), a line above it leads back and names the category with its actual and target weight. On a security's row stand the quantity, and under it the amount, the unit price and its date; „anteilig“ where the basis is the category's share. Below 440 px the same figures stand in the row's form. The note „nur Anzeige, kein Auftrag“ stays on every level. Which level is open is in the page's state and not stored. The block „one level down“ of L goes: opening replaces it. **Red first:** a click on a category shows its members with the read's figures; back returns to the same scroll and focus; a category without children and without holdings is no button; two items of the kind open each for itself; keyboard and screen reader reach every level; pressed once in a browser walk | 2 |

**Lane B, the cycle counts the low so far** (ADR-0060's amendment; board 01
④). Risk tier: its own commit group and the verification pass of D-5.

| Story | What it does | Commits |
|---|---|---|
| B1 | **The engine.** Once the stored closes reach past the next low band's end, the open window's low so far anchors `low_to_top`; the part, the event and the anchor carry the mark for „not final“. `high_so_far` is answered for the open window (amendment, point 5). No observation changes. **Red first**, on synthetic closes: on the band's last day the part is absent with `low_not_final`, a day later it is present; a lower close moves the anchor and the part; the next low's band, its state and every interval's n, minimum and maximum are equal before and after; without a next-low band the part stays absent; a high above the top is named and moves nothing until a fall of 20 % that is also the deeper one | 2 |
| B2 | **The surfaces.** The tile, the security's chart (the line's cone starts at the low so far, dashed as the estimates are), the dossier's line and the API's and the companion's payload with its basis and a contract entry. The tile's label from the fix-lane PR stays and gains the word „vorläufig“ at the band it moves. **Red first:** the widget, the chart and the route name one anchor; the mark stands wherever the band stands; the payload carries no word for a verdict | 1–2 |

**Lane D, the documentation of what changed.**

| Story | What it does | Commits |
|---|---|---|
| D1 | `DESIGN.md` and `EXPERIENCE.md`; the widgets guide in both languages with the pictures of the changed sizes; the handbook's pages on dashboards, allocation and the cycle; the API and MCP page; the release notes, which name every figure that moves | 2 |

## Decisions

### D-1: what this sprint is for, and its exit criteria (recommended)

1. **No dashboard tells one number twice through „Kennzahlen“**: at S and M
   it prints no total, and its parts add up to „Gesamtwert“ to the cent.
2. **„Wertentwicklung“ opens as it was kept**, on a second device too, and a
   switch alone stores nothing.
3. **From „Allokation und Drift“ to a security's quantity in at most two
   clicks** in a tree of two levels, each hint with its price and its date.
4. **The next top is read from the low so far** once the low's band is past,
   marked as not final on every surface, and the next low's band is the same
   as before.
5. **Every new figure is one the API and the companion answer too**, with
   its basis.
6. **Every gate passes by registration**, and no regression of S1 stands at
   promotion.

### D-2: the order of the sprints (recommended)

- **Sprint 43, this one.**
- **Sprint 44: dips compared** (I55). Its planning PR carries ADR-0058's
  amendment: a second, lower threshold beside 10 %, under the same rule, so
  that every stored window keeps its key and its name; a read of falls and
  recoveries per security and window, whose cost is measured first; how a
  count over several windows is shown with its n and without a verdict; and
  the four crash widgets merged or thinned.
- **Sprint 45: „Cashflow“ becomes a dashboard, and „Vermögen“ leaves the
  menu** (#1611), from the appendix of the Sprint 42 plan.
- **Sprint 46: the pages** (I67's second half).
- **Sprint 47: the heatmap and the trading activity** (I60, #1563, ADR-0063)
  with the two themes; then the seams (#1540) and the third widget pass.

*Why these two go first:* they are what the operator misses while using the
product daily. „Cashflow“, the pages and the heatmap work today and are
moved, thinned or added.

**To flip:** „erst Cashflow“ keeps the order of 2026-12-17. „Dips zuerst“
swaps 43 and 44.

### D-3: one PR, about 37 commits (recommended)

- **Build commits:** M 2–3, K 3–4, V 2–4, A 3–4, B 3–4 and D 2, so about 17.
- **The closing act**, one commit per expected finding: the correctness
  hunter with the figure pass 5, the edge-case hunter 4, the design critic
  4, the UAT persona 3, so about 16. No gate lens: the sprint writes no gate.
- **The records:** the gettext merges, the pictures, the close-out and the
  retrospective, about 4.

**Shrink order** if the count passes 42 at the closing act (cut from the top,
and name the cut in the briefing): B2's chart cone, while tile, dossier and
payload stay; then Lane V. **Never cut** K1's test that the parts add up,
or B1's test that the next low's band does not move.

### D-4: the order of the work, and the first slice (recommended)

M, then K1 and B1 side by side (they share no file), then K2, V1 and V2, A1
and A2, B2, then D1. **The first slice is „Kennzahlen“ at S and M** beside
„Gesamtwert“, at 393 and 1200 px, light and dark, on the review seed. It is
posted as a look that asks nothing, and the work goes on.

**What the session decides without asking**, each with its reason in the PR
body: the wording the board does not carry; the colour of each class, from
the palette `CategoryColors` holds, the same in every widget; where the
switches and „Ansicht merken“ wrap at 393 px; how deep a tree the drift
widget opens before it links to the page; the names of the new fields where
one collides.

### D-5: the closing act and the UAT (recommended)

1. **A correctness hunter, with the figure pass.** The composition against
   the positions and the cash accounts, by hand, on a seed with a foreign
   currency, a security in two depots, a position without a quote and an
   account below zero. Each hint's quantity times its price against its
   amount. The cycle's payload before and after on one series: nothing
   differs but the part low to top, the next top's hull, the marks and
   `high_so_far`.
2. **An edge-case hunter.** One class alone; no cash; only cash; a total of
   zero or below; a class without a name; sixteen classes; a kept view on a
   dashboard whose tree was deleted; a category whose securities have no
   quote; a tree of four levels; the day the low's band ends; a low so far
   on the newest close; two securities with a cycle.
3. **A design critic** against board 01 and `DESIGN.md`, at 390, 700, 834
   and 1200 px, in both fonts and both themes.
4. **The UAT persona** builds a dashboard with „Gesamtwert“, „Kennzahlen“,
   „Wertentwicklung“, „Allokation und Drift“ and „Bitcoin-Zyklus“, keeps a
   view, reloads, walks from a drift to a security's quantity and says in
   its own words what the next top rests on.

### D-6: the money semantics, and what moves for a reader (recommended)

**No booking, quote, plan or derived value is written differently, and there
is no migration.** What a reader sees move, each named in the release notes:

- „Kennzahlen“ at S and M shows shares by asset class where it showed the
  total and the cash quote. „Gesamtwert“ and the cash target's widgets still
  show those;
- „Bitcoin-Zyklus“, the cycle chart and the dossier show a wider price range
  for the next top, marked as not final;
- for an agent: three additive contract entries, and no field lost.

**No surface says what to do.** A quantity beside a drift is ADR-0023's
display, and the band is not a forecast (ADR-0060 §8).
`metrics_carry_no_verdict_test.exs` walks the payloads.

### D-7: bookkeeping after the merge (the planning session)

- **#1611**, **#1563** and the issue for the pages get a comment with their
  new sprint (D-2).
- **I55** is worked out by Sprint 44's planning PR; its row names it.
- **I69** is recorded as `captured`.
