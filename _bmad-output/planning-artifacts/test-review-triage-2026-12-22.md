# Test Review Triage — 2026-12-22

Source: lens 3 of the audit of 2026-11 (idea row I39), run after
`test-review-plan-2026-12-15.md`. Its stages 0 and 1 are
`test-review-pilot-2026-12-21.md`; the owner approved stage 2 on 2026-12-22, in
full breadth instead of the pilot's reduced form. Every stage read one commit,
`b099553`, which was still the head of `main` when this was written.
The review removed no test, changed nothing in `lib/` or `test/` and filed no
issue. **The evidence, with every run, is held privately by the owner and is
not committed.** Gaps in checks that guard a security boundary stand here by
class only, until their fix has merged.

**Status: BUILT**, 2026-12-22 to 2026-12-25; section 12 says what came of it.
Adopted by the merge of its planning PR, #1624 (ADR-0026 step 1).

Beside this file, all generated from the records:

- `test-review-target-2026-12-22.md`: the target per topic, with files, steps and
  what the second reader changed;
- `test-review-pruning-2026-12-22.md`: the 346 cases that can go and
  the 591 that move to a lower layer, each with its twin and its
  evidence;
- `test-review-findings-2026-12-22.md`: defects in today's code, rules no test
  holds, and gates that pass their own violation, in full.

## What you need to do

1. **Merge to adopt** the order of work in section 9 and decisions D-1 to D-7
   and D-10. The merge deletes nothing and changes no code.
2. **Answer two questions** in a comment; section 8 explains both.
   **D-8**: may a repeated import overwrite settlement figures that were
   corrected by hand? (Recommended: no.) **D-9**: should the tax-free budget count the
   general loss pot? (Recommended: yes.) Only the repairs of
   C-119, C-120 wait for the answers.

The grades used below: **S1** a figure, a booking, privacy, security or an order
can be wrong; **S2** a wrong answer or refusal that you or the agent can meet;
**S3** the rest. IDs: `C-` a defect in today's code, `M-` a rule no test holds,
`G-` a gate that lets its violation pass, `T-` a requirement with an open part.

## 1. Result

### The governing finding: a test file is named after the story that wrote it, not after the thing it tests

A story, a sprint, a review round or a board opens its own test file. Only 198
of 1,119 files carry the name of a module, and 475 hold one to three cases.
So the next story does not find the case it should extend; it builds the same
world again, mounts the same page again and states the same rule again, a layer
higher. The story workflow asks for this: step 2 writes the test "directly below
the User Story comment", and none of its rules names the file or the layer. The
pilot named this cause, and the readers who drew the target were given it, so
their agreement proves nothing; the counts do. The suite is not full of
pointless tests. It is full of good rows, each with a file and a world of its
own.

- **From 7,734 cases to about 4,449, from 1,119 files to 844**, meant to keep
  every rule. 2,992 cases stay as they are, 3,540 become rows of a
  table beside their siblings, 591 move to a lower layer,
  246 are rewritten because they read source text instead of an
  effect, and 365 go without replacement. Beside them stand 53 checks in
  14 browser files, 13 of them new. The browser walks and the companion's
  tests are not in these numbers (section 10).
- **Test time falls by about 462 seconds**: the `test` job loses about
  652 of 1,259 (one case at a time), and new checks add about
  190 to the `browser` job. The ten largest steps save 290 seconds, and
  4 of them keep the number of cases.
- **A part of it was built.** Eight builds in throwaway copies cover ten of the
  285 steps. 662 seconds became 171 on a loaded machine; the design counts
  on about 210 saved. In the seven builds where defects were compared, the old
  tests noticed 419 of 689 and the new ones 441; one was lost.
  One build kept six cases more than designed.
- **Fewer tests is only half the answer: some are missing.** 201 rules can
  be broken without a test noticing, as far as they were run (24 S1,
  102 S2, 75 S3; section 11), and 12 requirements and decisions
  have a part no test holds.
- **The gates are the weak spot.** 494 times a gate lets a violation of its
  own rule pass (32 S1, 267 S2, 195 S3). One of the S1 rules is already broken today: a dialog shows holdings while the privacy mode is on (C-06).
- **7 S1 defects are in today's code**, met while the gaps were judged,
  with 30 S2 and 81 S3 beside them. 10 of the S2 are as serious by
  the sprint workflow's ladder and are repaired with the S1 (section 6).

## 2. How this was done

- **The catalogue.** Every one of the 7,734 cases was read and given its rule in
  one sentence, its layer and a verdict. An eighth, 938 cases, was read a second
  time by a reader who did not see the first record. The two agree on the size
  (617 and 629 cases left) and on the layer (94 of 100), less on the single
  case: the same verdict in 84 of 100, and of about 62 removals each 48 are the
  same. That is outside the plan's limit of one in ten, so a second reader
  tried to refute every removal and every design, and D-3 asks for a run before
  a case goes.
- **The design.** One strong reader per topic drew the target: which files, what
  each holds, in which steps. A second strong reader tried to break each design
  and raised 131 objections; each stands under its step in the target file.
- **Claims of redundancy met a run where one was possible.** For "this case can
  go because that one holds its rule", the code was broken at places the case
  executes. Of the 365 cases the named twin alone noticed everything for
  148, and the twin with the rest of the suite for 89. For 128 no run
  could decide (63 had fewer than three defects to compare, 46 run no code of
  their own, 19 could not be run), and two readers did. The plan promised a
  run for each; it is owed for these before they go. 19 of the 365 wait until
  a named assertion stands elsewhere, so 346 can go.
- **Mutants.** 3,658 deliberate defects in the money modules, each run
  against the cases that execute the line: 2,814 noticed,
  831 not, 13 did not compile. Every one that was not was judged by a reader who had
  to prove a gap with a test that is green on the code and red on the defect:
  312 are gaps, 421
  make no difference anybody can meet, 98 are noticed by a test the
  tool had not run. A second reader graded the gaps again, struck
  7 and merged the rest into 201 rules. Each of the 190 changed lines behind an S1 or S2 was run against the tests that execute it, those slower than eight seconds left out; for 40 of them a seven-minute limit ended the run before the last test.
- **Gates.** Two readers of different tiers read each of the 187 gates the pilot
  had not read. They suspected 916 gaps and showed 909 with a violation that stays
  green, 907 of them beside a control that turns red. A third reader merged
  these, tried to refute each and graded them:
  494 stand, 83 are caught by another test and 47 fell. A gap was run
  against the gate and the tests nearest to it, not against the whole suite.
- **Trace.** The 41 requirements and 7 decision records that no test names were
  held against the suite: 11 describe something not built, 10 are pinned without
  being named, 2 no test can hold. Of the other 25 the 12 heaviest were broken
  on purpose at their open part, and all 12 times the likely tests stayed green.
  The remaining 13 were not tried: 11 look partly held, and NFR-8 (speed) and
  ADR-0043 have no test.
- **Hollow tests.** 196 cases, 76 suspects and 120 drawn at random, had
  their own rule broken on purpose: 146 noticed, 49
  notice less than their name says, 1 notices nothing.

## 3. The target

### The layers

| Layer | Pins | Does not pin |
|---|---|---|
| Domain | every rule with its edges, as a table where only input and result differ | the wording or place on a page |
| Component | what a widget, dialog or row shows for given data: wording, sign, state, both languages | where the data came from |
| API | per route: shape, one refusal per parser, who may call it | the edges of the rule behind it |
| Page | events, navigation, and one figure against its source | the variants of a figure or a sentence |
| Browser | what needs layout, focus, a pointer or a script | what the page's HTML already shows |
| Gate | one rule of the source, with a violation it must refuse in its own test | an effect that a walk or a domain test can measure |

### The four rules that stop the growth

Proposed for `docs/development/story-workflow.md`, each with its reason:

1. **A story names the test file it extends**: the file of the module, page or
   route it changes. A new file needs a new module, page or route; a file over
   about 800 lines or 60 cases may be cut by behaviour, never by date. *Why:* the
   governing finding, and a file nobody can read is found by nobody either.
2. **A rule is varied once, at the lowest layer that can show it; each layer
   above proves once that it is wired to it.** *Why:* 591 cases
   stand higher than their rule needs; the median one takes 85 ms, the median
   domain case 20.
3. **No test file is named after a story, a sprint, an issue or a review.** A
   finding of a review is a row in the file that owns the rule. *Why:* such a
   file is found by nobody who changes the rule. (`sprint16_test.exs` under
   `seeded_upgrade/` keeps its name: the database of that sprint is its subject.)
4. **A look is measured in the browser, never by matching text in the
   stylesheet or a script.** *Why:* 96 gate gaps are "text, not
   effect", most of them of this kind: the text was there and did nothing.

### Per topic

| Topic | Files | Cases | Test time |
|---|---|---|---|
| Allocation domain | 42 to 33 | 367 to 207 | -6 s |
| Performance domain | 54 to 46 | 426 to 235 | -48 s |
| Platform app | 105 to 96 | 601 to 406 | -38 s |
| Lifecycle | 63 to 54 | 501 to 331 | -44 s |
| Imports domain | 57 to 39 | 616 to 291 | -37 s |
| Dashboard widgets | 55 to 52 | 353 to 221 | -146 s |
| Securities domain | 89 to 60 | 531 to 323 | -11 s |
| Transactions ledger | 91 to 66 | 560 to 312 | -10 s |
| Tax income | 40 to 24 | 245 to 130 | -5 s |
| Risk policy | 65 to 55 | 461 to 322 | -28 s |
| News | 55 to 39 | 400 to 281 | -16 s |
| Accounts valuation | 41 to 25 | 284 to 163 | +12 s |
| Allocation pages | 32 to 24 | 286 to 146 | -20 s |
| Gates | 74 to 63 | 384 to 231 | +110 s |
| Performance pages | 33 to 32 | 317 to 154 | -42 s |
| Platform api | 73 to 45 | 396 to 191 | -29 s |
| Imports pages | 24 to 16 | 215 to 114 | -39 s |
| Dashboard rest | 55 to 43 | 281 to 178 | -41 s |
| Securities pages | 71 to 53 | 510 to 266 | -24 s |
| **Sum** | **1,119 to 865** | **7,734 to 4,502** | **-462 s** |

The rows count 7 files twice, because two topics fill them, and include the
14 browser files: 858 different files. The gates lose time in the unit job and gain more in the browser job: a rule
about layout moves from a text search to a measurement (D-4).

### Eight builds, measured

| Build | Files | Cases | Time | Defects noticed |
|---|---|---|---|---|
| CSV parsing: one table per rule | 5 to 3 | 88 to 30 | 16.1 to 16.7 s | 87 to 90 of 105 |
| Review seed run once per module | 1 to 1 | 14 to 14 | 67.6 to 7.8 s | 24 to 24 of 60 |
| Walk figures pinned by name, once | 4 to 4 | 53 to 46 | 114.6 to 47.1 s | 49 to 48 of 60 |
| Transaction rules at the changeset | 18 to 13 | 139 to 115 | 11.15 to 10.5 s | 130 to 131 of 195 |
| One board per size | 5 to 2 | 35 to 13 | 277.2 to 25.1 s | 16 to 18 of 60 |
| Valuation: one world, tables | 9 to 4 | 46 to 29 | 2.3 to 1.5 s | 71 to 72 of 103 |
| `lib/` parsed once for the gates | 16 to 17 | 157 to 159 | 105.45 to 28.4 s | 0 to 0 of 0 |
| The parked import preview in one file | 8 to 5 | 119 to 113 | 67.9 to 34.3 s | 42 to 58 of 106 |

The machine carried other work, so the ratio counts, not the second. Nothing was
broken for the `lib/` build, because its gates read source text. The one
defect the walk step no longer notices is noticed by
`portfolixir/portfolios/performance/irr_test.exs`. Part of the parked preview's
gain comes from a file that stood only on the new side of the comparison.

## 4. What no test holds

**201 rules, found by 305 changed lines** (24 S1, 102 S2, 75 S3). The code is right in all of them today; what is missing is the test that would notice a change. Each is proven by a scratch test. The S1:

| ID | Where | The rule nobody holds | What would go wrong unseen |
|---|---|---|---|
| M-001 | `imports/applier.ex:973` | The preview's largest amount per kind is the largest by absolute value, also for kinds that take cash out. | A file with a removal of 100.00 and then one of 500.00 shows Largest amount -100.00 instead of -500.00. Buys, removals, fees and taxes are all affected, so a misread 1,500,000.00 buy would not show there. |
| M-002 | `imports/applier.ex:2565` | Recording one security's ISIN change during an import leaves the other securities of the file on their own records. | A file buys Renamed AG for 500.00 (ISIN change ticked) and Other AG, known by WKN only, for 300.00: both purchases are stored on Renamed AG, although the preview showed Other AG matched. |
| M-003 | `imports/correction.ex:304` | A drifted CSV row whose cash alone reads otherwise is still found by its figures and offered for correction. | Dropping Portfolio Performance's CSV lists nothing: a purchase stored at 100.00 instead of 105.00 stays, Test-Cash keeps reading 900.00 instead of 895.00, and the page only says everything is already imported. |
| M-004 | `ledger.ex:102` | A booking dated on the `to` day belongs to the window; both ends are included. | A 5.00 fee booked on the window's last day reads 0.00 in the benchmark comparison's costs_paid, and GET /api/v1/transactions?to=2026-12-31 leaves out every booking of 31 December. |
| M-005 | `ledger.ex:582` | A position whose purchases were settled in two currencies gets no base-currency return. | 10 shares paid 800 EUR and 10 paid 1000 USD: the row states a total return of 180 EUR against a cost of 1800 in no currency, where the return must be unavailable. |
| M-006 | `ledger.ex:945` | The realized result of a position is the sum over all its sales. | Two sales that made 20 and 60 read as a realized result of -40 instead of 80 in the depot and security merge previews, on the page and in the API. |
| M-007 | `ledger.ex:1213` | A purchase that covers an oversold position costs only the shares that end up above zero. | Sell 10 with none held, then buy 15 at 90: the 5 held show cost 0 instead of 450, so their whole value reads as gain. Buy only 4, and the cost reads -540 instead of 0. |
| M-008 | `ledger.ex:1238` | A holding whose shares were paid in two currencies has no base cost, and no later buy restores one. | 800 EUR + 500 USD + 800 EUR reads base_cost 2100 EUR with currency return 150 and total 375 on the security page, not a dash; or 2100 in currency "mixed" over the API. |
| M-009 | `ledger.ex:1664` | An open lot's base cost is in the currency of the cash account that paid it, not the price's. | A drawer-booked buy of 10 at 100 USD paid with 800 EUR reads base_cost 800 USD, and its returns 90 + 100 = 190 EUR become dashes with a false reason. |
| M-010 | `ledger.ex:1720` | An open lot not paid in EUR has no price and currency return split. | 10 shares bought at 100 USD through a dollar account, now 110 USD at 0.90, read currency return -100 and total -10 USD beside a gain of +100 USD. |
| M-011 | `ledger/splits.ex:249` | The rows of a split event are split rows of that security on that day, nothing else. | Two 2:1 splits on 5 and 15 September: deleting the later one deletes the earlier. With 10 shares bought before each, the holding reads 40 instead of 30, reported as deleted. |
| M-012 | `lifecycle/merge_figures.ex:395` | A removed trade crosses a view's boundary only when exactly one of its cash account and depot is in it. | Every view holding both the depot and its cash account lists a false -440 EUR flow removed at the view boundary; a view of the cash account alone misses its +440. |
| M-013 | `portfolios/performance.ex:600` | In a view over several portfolios, the days' trade-price basis steps of all portfolios add up. | Two portfolios each hold 10 units bought at 100 and first quoted at 120: Wealth, dashboard and API show a TTWROR of 20 % instead of 0 %. |
| M-014 | `portfolios/performance.ex:1588` | A close from before a security's first booking counts as its measurement, also when that booking day has a close. | 10 units bought at 90 on a day that closes at 100, with an earlier close stored: TTWROR reads 0 % instead of 10 %. |
| M-015 | `portfolios/performance.ex:2214` | The benchmark's first table row opens at the close before the window, as the portfolio's row does. | The benchmark rises 10 % on the window's first day: the first row shows 0 % for the benchmark beside 10 % for a portfolio that holds only this benchmark. |
| M-016 | `portfolios/performance.ex:2612` | A band's flow of a day is the sum of all that day's bookings in the security. | 10 units at 100 held, then 2 and 3 more bought at 100 on one day with a flat price: the band's own return reads +60 % instead of 0 %, while its net flows still say 500. |
| M-017 | `portfolios/performance.ex:2808` | In the stacked chart across portfolios, the cash and a shared security add up per day. | Two portfolios hold 1200 and 600 EUR of one fund and 1000 and 200 EUR cash: the chart shows a fund band of 600 instead of 1800 and cash of 800 instead of 1200, below the total line. |
| M-018 | `portfolios/performance/bands.ex:960` | A band's first quote after trade prices restates its base and is no return. | A holding bought at 100 without a quote and first quoted at 110 inside the window reads +22.2 % in the TTWROR lines and the API instead of 0 %; every later point carries the error. |
| M-019 | `portfolios/performance/benchmark.ex:549` | A fixed-rate benchmark over a window that opens with money starts at the close of the day before it. | 10 % a year over 365 days reads 9.97 % and about 1,099.71 instead of 1,100; the covered window starts a day late, so the portfolio's own first-day return drops out of the comparison too. |
| M-020 | `portfolios/performance/sale_reinvestment.ex:391` | A tax refund joins only sales of its own security on its own date, not other sales of the account. | X and Y sold for 1000 each on one day, X again two days later, refund of 30 on X: X's first proceeds read 1010 instead of 1030, the others 1010 instead of 1000; taxes and difference shift. |
| M-021 | `portfolios/performance/sale_reinvestment.ex:864` | Of a bought security's splits, exactly those between the buy and the distribution scale the bought quantity in income_apart. | Ten bought shares split 2:1 before a dividend of 20: the line for the buys' income reads 10 EUR instead of 20; or a later split doubles an earlier dividend of 5 to 10. |
| M-022 | `portfolios/snapshot_comparison.ex:107` | A security held in several depots is frozen with the sum of its quantities. | 5 shares in one depot and 3 in another, close 110: the frozen value reads 220 EUR instead of 880 EUR, on the snapshots page, the dashboard and the API, without any gap note. |
| M-023 | `portfolios/snapshot_comparison.ex:200` | A split on or before the as-of day is already in the frozen holding and is not applied again. | 100 post-split shares at 11 are worth 1100. With the price split again the frozen value reads 110 and the return 1000 %; with the quantity split again it reads 11000. |
| M-024 | `portfolios/snapshot_comparison.ex:241` | An exchange rate dated the day after the as-of day already values the frozen side on that day. | 6 shares at 100 NZD, rate 2 on the as-of day and 1.5 the next: the frozen value stays 300 EUR instead of 400 EUR until a later rate is stored. |

The S2 stand in the findings file. S1 and S2 together by area: portfolios 43, ledger 26, imports 23, lifecycle 21, engines 8, tax 3, fx 1, periods 1.

**Requirements and decisions.** 12 were broken on purpose at the part no test names, and the likely tests stayed green: AR-1 (S1); FR-14 (S1); FR-3 (S1); FR-36 (S1); NFR-1 (S1); NFR-3 (S1); ADR-0006 (S2); ADR-0025 (S2); FR-16 (S2); FR-42 (S2); NFR-5 (S2); NFR-7 (S2). The findings file says how each was broken and which test is missing.

**Tests that notice less than their name says.** Of 120 cases drawn at random 29 are of this kind and none notices nothing at all; of 76 cases that had met many defects without noticing one, 20 are, and 1 notices nothing. So about a quarter of the suite is a little weaker than it reads. The common reason is a world in which right and wrong look alike: one security where the rule tells two apart, a history as short as the period, a list already in order. The findings file names the repair for each of the 50, and two import files whose sample rows are refused before the rule is reached (`imports_parked_preview_cost_test.exs`, `imports_parked_preview_remount_test.exs`).

## 5. The gates

A gate here is a test that guards a rule by reading source, routes, schemas,
stylesheets, workflows or documents. It is the cheapest test the project has and
the easiest to fool, because it checks how a thing is written. Only 42 of the
187 read here prove in a case of their own that they refuse a violation; in 132
neither reader found one.

| Shape | What it means | Gaps | S1 and S2 |
|---|---|---|---|
| One spelling | reads one way of writing the forbidden thing; another spelling passes | 137 | 77 |
| Text, not effect | sees that a text is there, not that it takes effect | 96 | 53 |
| No case for the claim | the module text claims a rule no case checks | 74 | 47 |
| List kept by hand | a new item does not join the list and is never checked | 71 | 49 |
| Loose comparison | compares too loosely, or a thing with itself | 66 | 41 |
| Too few files | does not read the file where the violation can stand | 41 | 27 |
| Passes on nothing | finds nothing and is green | 7 | 4 |
| Other |  | 2 | 1 |

**32 are S1**: a plausible change breaks a rule about money, the ledger, privacy, security or orders, and the gate and the tests nearest to it stay green.

| ID | Gate | What passes |
|---|---|---|
| G-001 | `invariants/blast_radius_widening_test.exs` | The foreign-security set of the exchange-rate radius gains a filter on buys and sells. A euro portfolio holding a dollar security delivered at a euro price drops out, and after a rate change its stored value is served as fresh: 800 instead of 500. |
| G-002 | `invariants/decimal_input_test.exs` | A web module reads a typed amount with String.replace(String.trim(amount), ",", "."), or with a comma regex. On an English page the balance dialog then books "1,250" as 1.25 instead of refusing it as ambiguous. |
| G-003 | `invariants/derived_never_a_write_source_test.exs` | A write in the ledger, or a lifecycle merge module, takes its figure from Portfolixir.Portfolios.Performance (analysis or for_portfolio), which is served from the derived memo, and books it: a write path reads the materialized layer after all. |
| G-004 | `invariants/float_island_test.exs` | The valuation's market value is computed as quantity times price in floats: both are turned into floats, multiplied and turned back into a Decimal. A new domain function can do the same. |
| G-005 | `invariants/identity_freeze_writers_test.exs` | A new journaled writer changes the currency of a booked account or security without the freeze: the changes come in a variable map handed to Ecto.Changeset.change, or stand in the query's own update clause. |
| G-006 | `invariants/import_hash_writers_test.exs` | The ledger context gains journaled, actor-first bulk writers of the transactions table in the usual form: a Multi pipe with update_all or insert_all, or a query piped into Repo.update_all. Whatever columns the caller sends, import_hash included, are stored past the changeset. |
| G-007 | `portfolixir/catalog/quotes_authored_test.exs` | A new catalog module stores a pasted price list with the two-argument call Quotes.upsert_many(security_id, rows). It replaces manual and provider closes without a journal entry. The test fixtures already call it this way, so an author would copy that form. |
| G-008 | `portfolixir/catalog/quotes_authored_test.exs` | A new catalog module deletes quotes with a piped query into Repo.delete_all, corrects a loaded row with Ecto.Changeset.change and Repo.update, or stores rows with insert_all on the table name. Price history changes without a journal entry. |
| G-009 | `portfolixir/derived/derived_invariants_test.exs` | In the blast-radius resolver, let one booking kind affect no portfolio: a split answers an empty list ("a split moves no value"), or a dividend does. The next read then serves the old portfolio value: -500 instead of 0 after a split. |
| G-010 | `portfolixir_web/live/decimal_inputs_live_test.exs` | A decimal field of the booking drawer is missing from the list its form reads through DecimalInput.cast (`taxes` on a trade, `gross_amount` on a deposit or dividend). On a German page a typed "1.250" is then booked as 1.25, silently, a thousand times too small. |
| G-011 | `portfolixir_web/live/imports_unseen_name_live_test.exs` | The dry run's release looks only at each new row's own account and forgets the counter account. A renamed savings account that only receives transfers is then released, prefilled as a new account, and one confirm books its transfers a second time. |
| G-012 | `portfolixir_web/live/performance_contribution_live_test.exs` | The contribution table's sum row adds start value, flows, income, costs and end value over the ten shown rows instead of all positions. With more than ten positions the money totals are wrong, while the line above says the sum includes the hidden ones. |
| G-013 | `portfolixir_web/live/portfolio_benchmark_live_test.exs` | On Wealth's benchmark card, the pair "portfolio vs benchmark" is built with its two legs swapped, or its portfolio leg reads another field (the period MWR for the TTWROR). The card then prints the benchmark's return as the portfolio's. |
| G-014 | `portfolixir_web/live/portfolio_benchmark_live_test.exs` | The period switch on Wealth no longer recomputes the benchmark comparisons. The card's heading names the new period while its savings-plan delta, return pairs, fees and taxes are still those of the old one. |
| G-015 | `portfolixir_web/live/privacy_open_states_test.exs` | A dialog the test does not open shows a holding with the privacy mode on: the security merge preview prints the source's share count through the unmasked formatter, or a wizard prints it with its own quantity helper. |
| G-016 | `portfolixir_web/live/privacy_open_states_test.exs` | An opened dialog prints a figure in a form the patterns do not know: a whole quantity before a multiplication sign or alone in a cell ('12 × …'), or a raw stored amount of 1000 or more ('4094.00'). |
| G-017 | `portfolixir_web/live/securities_merge_live_test.exs` | An operator picks 'keep both' in the security merge dialog, but the page sends 'remove as duplicates': the choice is mapped to true, or the card carries the wrong radio value. The source's equal booking is deleted, irreversibly. The ISIN cards can be swapped the same way. |
| G-018 | `write_actor_test.exs` | A new public Imports function without an actor corrects stored bookings' cash by calling Correction.apply with a hard-coded owner actor; likewise a Portfolios function renaming a target plan through Targets. The journal names the owner, whoever asked. |

The other 14 S1 and 66 more gaps guard a security boundary: stored credentials, outbound connections, the refusal of hidden characters, text that becomes markup, the login of a page, keys and ports in the Compose files, dependency manifests, the registry of forbidden capabilities, the scan of public pages for machine details, and the promise that a hint never books. Their full text is with the owner until the fix has merged.

## 6. Wrong in today's code

120 defects were met on the way, each rebuilt by a second reader who tried to refute it. Most show or answer something wrong; C-01, C-14, C-17, C-20, C-28, C-33 also store it: a booking on another account than the one meant, a mangled name, a rate nobody stated or a target that is gone. The full entries, with reach, rule, smallest change and the test to write first, are in the findings file.

The seven S1 in plain words:

- **C-01**: a booked purchase moved to another depot leaves its cash on the old account.
- **C-02**: the split preview counts purchases dated in the future.
- **C-03**: a sale only partly covered by recorded shares charges its whole fee and tax to the covered part.
- **C-04**: the return line of a holding written off to nothing stops instead of showing the total loss.
- **C-05**: the review of a sale counts dividends several times.
- **C-06**: the split dialog shows the number of shares while privacy mode hides them.
- **C-07**: editing a stored sale previews it against the wrong purchase and can show a loss where a gain is booked.

**The grades follow reach.** The sprint workflow calls every wrong figure, booking or stored record an S1. By that ladder C-10, C-14, C-17, C-19, C-20, C-22, C-24, C-25, C-28, C-33 are S1 too; they were graded lower because they need the API, an unusual file or a rare position. They are repaired with the S1 (section 9).

| ID | | Where | What |
|---|---|---|---|
| C-01 | S1 | `ledger.ex:2083-2098` | A buy of 4 at 25 on depot 1, edited in the drawer to depot 2 of the same portfolio, which has its own cash account. Saved with depot 2 but cash account 1: balances 400 and 500 instead of 500 and 400. A PATCH does the same. Another portfolio's depot is refused with "Cash account does not exist". |
| C-02 | S1 | `ledger/splits.ex:605` | 8 held, a buy of 3 dated seven days ahead, 3:1 split: the split preview states a resulting current position of 27 (21 with a sale of 3 ahead). After booking, the holding is 24. Right: 24. The wizard shows the figure under "Resulting position (today)"; quantity_before, quantity_after and the booked split are right. |
| C-03 | S1 | `ledger/trade_matcher.ex:468-476` | 15 shares delivered in, 5 bought at 100, 20 sold at 110 with fees 8 and taxes 32. GET /api/v1/realized_gains today reads realized_pnl_abs 10 for the 5 matched shares, because the whole 40 is charged to them. Right: 40, with a quarter of the fees and taxes (10). The realized total and the percent take the same error. |
| C-04 | S1 | `portfolios/performance/bands.ex:939` | Quarry, 20 units worth 1000, closes 20 % lower and is written off whole the next day by a sell or outbound delivery at price 0. Its TTWROR line reads 0, -0.2, null, null, null with ttwror -0.2. Right: -1 on the write-off day. The value scale's change is -1 and the view's line includes the loss. |
| C-05 | S1 | `portfolios/performance/sale_reinvestment.ex:823-840` | A sale's 1000 EUR buys 20 shares, 15 are sold, then 10 EUR of dividend is booked on the 5 left. GET /sales/hindsight?include=reinvestment answers income_apart 40, four times the booked payment. Right: 10. With all 20 sold it answers 0; with none sold it answers the booked amount. |
| C-06 | S1 | `web/live/securities/split_wizard_dialog.ex:542` | Privacy mode on, German page, 1234.5 shares held. "Record split" with 2:1 prints "1234.5", "2469" and "2469" in the preview, while the page behind it hides the same holding. Right: three bars. With the mode off, the German page also reads "1234.5" instead of "1.234,5". |
| C-07 | S1 | `web/live/transaction_management_live.ex:766` | Buys 5 at 40 and 5 at 60, a stored sell of 5 at 50, edited to 55. Today the preview shows the second lot and -25.00; the closed trade after saving uses the first lot, +75.00. With one buy of 10 and a stored sell of 6 it warns "2 … not covered"; with everything sold it vanishes. |
| C-08 | S2 | `docs/guides/buckets-and-views.md:49` | The buckets guide says to click "Edit view buckets" on the new row. The row has only a kebab menu, whose entry reads "Edit buckets". The guide's "2. Views" heading does not exist, and the "New view" field appears only after "+ View". "Rename bucket" and "Rename view" are both "Rename" in the menu. The German guide has the same errors. |
| C-09 | S2 | `engines/cycles.ex:208` | Coin with its last halving on 2019-01-10, closes stored only from 2019-10-01 (1500) to 2020-05-01 (1000), a 33 % fall. The open window answers top null and no_top_yet, and the page says it waits for a fall of 20 %. Right: top 1500 of 2019-10-01, an anchor, not final. |
| C-10 | S2 | `imports/applier.ex:3122` | An old import stored a taxed coupon with its Betrag (400.00, not 300.00) and without its bond. The CSV comes again with the coupon's time moved by a minute. Today the row is skipped as already booked and the correction lists nothing, so the account stays 100.00 too high. Right: the coupon is listed with its correction of -100.00. |
| C-11 | S2 | `imports/portfolio_performance/csv_parser.ex:517` | A CSV holds one good deposit and one row with a blank Konto. The preview shows no row error; the confirm then refuses the whole file with "Row 3: Cash account can't be blank", and nothing books. This holds for all eleven non-transfer kinds and for JSON rows without their account or depot. Right: that row is a parser error and the rest books. |
| C-12 | S2 | `imports/portfolio_performance/json_parser.ex:365` | A JSON trade, delivery or security transfer with zero, negative or absent shares, or a purchase whose amount is below its fees, previews without a warning; the confirm then refuses the whole file. Right: that row is a warning, the rest books. Also, a EUR purchase without `currency` and FEE -3.00 is told the settlement amount 50.00, not the price 12.50. |
| C-13 | S2 | `imports/portfolio_performance/json_parser.ex:854-860` | A JSON file with one good deposit and a DEPOSIT, CASH_TRANSFER or PURCHASE without account, or a PURCHASE or SECURITY_TRANSFER without portfolio, previews with no error; the confirm then refuses the whole file and books nothing. Right: that row is named and left out, the rest imports. A CSV deposit without Konto fails the same way. |
| C-14 | S2 | `imports/portfolio_performance/json_parser.ex:977` | The JSON import stores "H & M Hennes & Mauritz AB" as "H&MHennes&MauritzAB" and "K + S AG" as "K+SAG", which then has no asset class instead of equity. A purchase imported as CSV and again as JSON books twice, on a second security. Right: the name stays as written, and the second import books nothing. |
| C-15 | S2 | `ledger.ex:1135-1140` | 8 USD shares at 50 (cost 400), quote 60, then 2 more delivered in without a price. Booked in USD: cost basis 400, gain 200. Booked in EUR: cost basis, average cost and gain are null, reason missing_native_cost. Right: 400 and 200 both times, because an unpriced delivery adds shares at zero cost. |
| C-16 | S2 | `ledger.ex:1993-2003` | POST /cash_accounts/:id/balance without amount, or with "abc" or 15 digits, answers 422 under errors.gross_amount, a field this call does not take. A caller who then sends gross_amount gets the same answer again, because it is silently dropped. Right: errors.amount, as the same call already answers for a JSON number. |
| C-17 | S2 | `ledger.ex:2599` | POST /api/v1/transactions, a buy or sell with a valid depot and a cash_account_id that is no id ("Tagesgeld", "12abc", 1.5, true, ["1"]) answers 201 and books on the depot's own cash account. Right: 422 naming cash_account_id and nothing booked, as for another account's real id, a deposit with "Giro", or the same value in a PATCH. |
| C-18 | S2 | `ledger.ex:2604-2609` | POST a buy or sell with another portfolio's depot and no cash_account_id. Today's 422 names the depot error and also cash_account_id "can't be blank", although that field is to be omitted. Right: the depot error alone. A depot id that does not exist is worse: the only error is cash_account_id "can't be blank", and the depot is never named. |
| C-19 | S2 | `ledger.ex:916` | Buy 4 at 50, sell 10 at 70: the merge preview states realized_result 500. FIFO states 80 for the 4 and names 6 as unmatched. Sell 10 at 70 from a depot whose shares lie in another (move not booked): 700 for the source, although the merged result is 100. Right: null, because the uncovered shares have no cost. |
| C-20 | S2 | `ledger/stated_cash.ex:244` | PATCH a EUR dividend (cash 100.00) to type buy, quantity 10, price 81.00: today 200, with or without stating 100.00; the cash balance reads -100 and the open lot costs 810. An inbound_delivery of 10 at 80.00 with gross_amount 500.00 retyped to a buy does the same (-500 against 800). Right: 422 on gross_amount naming 810.00 or 800.00, nothing stored. |
| C-21 | S2 | `lifecycle/cash_merge.ex:437-446` | Fractional buys: one on S before T's anchor, one on S after it, one on T. The unstorable_anchor refusal says the balance "comes from" all three; only the first causes it, and recording its amount alone lets the merge through. A sum beyond 14 digits is also blamed on decimal places and a trade that does not exist. |
| C-22 | S2 | `portfolios/allocation.ex:922` | Asset-class tree without a plan: Equity holds 10 at 50 and an oversold -30 at 40 (net -700), ETF holds 400. The breakdown lists only ETF 400, unassigned nil and total -300, so both equity holdings vanish. A class netting to exactly 0 vanishes too. Right: Equity stays at -700 with both positions. |
| C-23 | S2 | `portfolios/bonds.ex:236` | Bond bought at 0.985, quoted 97.25 on 2026-05-29, bought again at 0.991 on 2026-07-01. The two_scales list still names it, but the security's own read answers bond.two_scales null and its page drops the note. Right: both name it, with 2 unit-scale bookings, as before the second purchase. |
| C-24 | S2 | `portfolios/performance/irr.ex:285-286` | No flows, value 1000 at year's end, read YTD. +2.5 % on 2 January, +13 % by 7 January or -30 % by 8 January: the MWR is blank; right are 0.025, 0.13 and -0.30. -10 % by 4 January reads -0.099245, right is -0.10. The TTWROR beside it is right. The payload then gives the reason "no rate solves the window's cashflows", which is untrue here. |
| C-25 | S2 | `portfolios/performance/sale_reinvestment.ex:328` | Sale of 1000 EUR three days ago, buy dated four days ahead, sold close now 1200: the reinvestment block says matched, share 1, unallocated 0, latest difference -200. By the counts-from-its-date rule it is no_match, no_buy_within_30_days, until the buy's day. A sale dated ahead is also listed as a sale; the trades read leaves it out. |
| C-26 | S2 | `portfolios/targets.ex:1662` | PUT targets with an entry holding security_id and target_weight but no category_id (left out, misspelt or 'abc') answers 422 'security N is not under category in this classification, assign it there first', although the security is assigned correctly. Right: 422 on category_id, 'can't be blank', which a category row without the id already gets. Nothing is written either way. |
| C-27 | S2 | `tax/profile.ex:64` | POST or PATCH /api/v1/tax/profiles with "jurisdiction": null answers a bare 500 (Postgrex not_null_violation on tax_profiles.jurisdiction). Right: 422 naming jurisdiction, as "FR" already answers there and as null already answers on PUT /tax/parameters. Nothing is stored. "church_tax_liable": null also answers 500, by an ArgumentError in line 92 (separate id church-liable-null). |
| C-28 | S2 | `tax/profile.ex:83-95` | church_tax_liable true without a rate answers 201 (PATCH: 200) and stores liable with rate 0. Right: 422 on church_tax_rate. A later correct statement (4090 taxed, 1000 withheld, 90 church tax) is then refused; without the church tax it shows expected tax 1022.50 and a false advisory, where 9 % gives 1000. |
| C-29 | S2 | `tax/profile.ex:90` | POST or PATCH /api/v1/tax/profiles with "church_tax_liable": null raises ArgumentError (`not nil`), so the client gets a bare 500. Right: 422 with errors.church_tax_liable, as a wrong type ("maybe") already answers. On PATCH it also happens for a stored liable profile with rate 0.08. |
| C-30 | S2 | `tax/statement_snapshot.ex:154` | A JSON null in any of the eleven statement amounts answers 500 on POST and on PATCH /api/v1/tax/statement_snapshots (22 of 22 probes): allowance_granted and allowance_used raise a FunctionClauseError, the others a Postgrex not-null error. Right: 422 naming the field, as the allowance order's amount_granted null already answers. |
| C-31 | S2 | `web/controllers/api/v1/json.ex:1904-1908` | The risk read's risk_note says "Weights, caps and HHI are on a 0-100 percentage scale", while hhi.value answers 10000 for one holding and 5200 for 60/40. Right: the note puts the HHI on 0-10000. The second half, no computation_basis with include_positions=false, is true but as decided. |
| C-32 | S2 | `web/controllers/api/v1/plan_controller.ex:28` | GET /api/v1/portfolios/:id/plans?classification_id=abc (also 0, -1, 1.5, 7x) answers 200 with every plan of the portfolio. The targets read answers 422 classification_id ["is invalid"] for the same values, and the plans read itself refuses an id past the bigint range. Right by the general filter rule: 422. |
| C-33 | S2 | `web/controllers/api/v1/target_controller.ex:262` | Stored cash target 0.15; PUT cash_target with a misspelt key (cash_target_weigth 0.25) or {} answers 200 with null and the target is gone. Right: 422, target kept; only null clears. A blank text also clears and is echoed as "" though null is stored. Correction: the MCP tool refuses a misspelt key; only an omitted weight clears there. |
| C-34 | S2 | `web/live/classifications_live.ex:3057-3061` | Two unsorted held securities, one worth 120.00 and one without any price. The Unsorted row shows a dash for its value; a category holding the same kind of pair shows "120.00 without 1 position". Right: Unsorted shows the priced sum and the left-out note too, because on this page a dash means that nothing is priced. |
| C-35 | S2 | `web/live/imports_live.ex:2442` | Import preview, "Map elsewhere…", a search that 40 securities match: the page draws 25 cards and announces "25 securities match." Nothing says the list is cut. Right: say that only the first 25 are shown and more match. The claim's other half (a decision row counts its own candidates) is not true of today's code. |
| C-36 | S2 | `web/live/securities_live.ex:6143` | Securities list open, a security without an asset class is deleted elsewhere; the operator picks "Equity" in its row. Today nothing is saved, the row stays and no message appears. Right: the list reloads without the row and says "“…” was deleted meanwhile; the list is reloaded." |
| C-37 | S2 | `priv/static/app.css:16089` | Dashboard period menu: while empty, its status region is display: none and missing from the accessibility tree (Chromium: ignored, notRendered). The first sentence after a star, also the refusal "holds at most 6 periods", enters the tree with its region, so a screen reader may not say it. Right: an empty region stays in the tree. The tax budget half is refuted. |

The 81 S3 are listed there as well.

## 7. What holds

- **The figures.** Of the 3,224 defects in the money modules that make a difference anybody can meet, the suite notices 90 %. Of the files with twenty or more, none of the generated defects got past the tests of `valuation.ex`, `category_result.ex`, `projection.ex`, `rate_sync.ex`, `statistics.ex`. The thinnest cover is on `depot_merge.ex` (75 %), `decimals.ex` (75 %), `tax.ex` (77 %), `settlement_guard.ex` (79 %), `cash_merge.ex` (79 %). One defect made by hand did get past the tests of `valuation.ex` (T-03 in the findings file).
- **The suite is stable.** Three seeds, no failure; since 2026-11-04 the `test` job on `main` failed once.
- **The browser walks earn their place.** 16 of 43 files need every check they make in a browser, and only 2 repeat another.
- **The companion's tests** hardly repeat a rule: one of 39 files says nothing the others do not. 29 more can become cheaper or merge.
- **The size of the target repeats.** Two independent readings of 938 cases ended at 617 and 629 cases. The single verdict repeats less well (section 2).
- **The gates refuse what they were written for.** For 907 of 909 gaps the reader also ran the violation in the form the gate knows, and it turned red. The gaps are the other forms.

## 8. Decisions

Each stands unless flipped by a comment on this PR.

- **D-1. The four rules of section 3 go into the story workflow first**, as one
  small PR. *Why:* they cost nothing and stop the growth; every story written
  before them adds to the work below.
- **D-2. The reshaping has no sprint of its own beyond the first one.** Section
  9's step 4 is one sprint: the steps that save the most time. After it, a
  sprint's plan may take up to five steps of the topic it works in and counts
  them in its commits. *Why:* 285 steps are about seven sprints without a
  visible result; a topic pays at once when the next story works in it; and all
  of a topic's steps would fill half of a sprint's 40 commits. **To flip:** "in
  one go".
- **D-3. A removal shows its twin turning red.** A story that drops or merges
  cases breaks the rule once and names the case that notices, as the builds of
  section 3 did. A case that runs no code of its own names the reading instead.
  *Why:* a test that failed first stands in for the owner's read
  (ADR-0036), and that must hold for the test that is left.
- **D-4. Rules about layout move to the browser walks last**, one page group at a
  time, starting with touch targets and focus. *Why:* the text searches are the
  weakest gates, but the new walks would cost about
  190 seconds in the `browser` job, CI's slowest. Its limit of 40 minutes is
  not raised for this: each new walk records its time, and one that does not fit
  waits until another has become cheaper. **To flip:** "leave the stylesheet
  searches".
- **D-5. A table carries one user-story comment, and each row a name.** The
  workflow's step 2 puts a comment above every test. *Why:* in the CSV files
  alone that is about 320 lines that repeat each other; the row's name says what
  the case is for.
- **D-6. Probing with deliberate defects does not become a CI gate**, but the
  small script comes into `scripts/` with the first reshaping story. *Why:* the
  full run took a night on four cores; for one module it takes minutes, and D-3
  needs it. No new dependency.
- **D-7. Where a decision record names a test, it is amended when that test
  moves.** Known today: ADR-0029, ADR-0045 and ADR-0053 name a file that goes,
  and ADR-0053 quotes a case's title. ADR-0051 changes in substance, because
  named figures replace its digests of whole answers; that amendment goes to
  the owner with the step's plan. *Why:* a record that points at nothing cannot
  be checked.
- **D-8, owner (C-120).** Example: a sale in a foreign currency is imported, and
  later its exchange rate or its converted amounts are corrected by hand. Then
  the same file is imported again. May the import offer to replace those figures
  with its own? Today it offers, shows both and waits for a confirmation.
  *Recommended:* no; it says "edited since its import" and keeps the hand-made ones. *Why:*
  ADR-0053 says a correction never rewrites a figure the operator made, but its
  list of what counts as an edit (A11) names cash, price, quantity, fees and
  taxes and leaves these out. A "no" amends that list before the code changes.
- **D-9, owner (C-119).** The Tax page says how much gain on shares can still be
  taken this year free of tax (the "trim budget"). It adds the loss pot for
  shares and the allowance that is left. It leaves out the other loss pot, the
  one for funds, bonds and the rest. Example: 1,000 of allowance left, 300 in
  the other pot; the page says 1,000, by our reading it is 1,300. Today's figure
  errs on the safe side. *Recommended:* yes, count it. *Why:* only losses from
  shares are restricted (section 20(6) EStG), and ADR-0031 defines the budget as
  the gain still free of tax, which its own formula understates. The rule was
  read in commentaries, not confirmed by a tax adviser. A "yes" amends ADR-0031
  before the code changes; a "no" adds a sentence to the page.
- **D-10. Filing.** On the merge the planning session files one issue per S1 and
  S2 defect and one line per S3 on its screen's polish list, one issue per area
  for the S1 rules, requirements and gates, and none for what stands here by
  class only: that is filed with the merge that fixes it. *Why:* severity
  decides where a finding is recorded, never whether (ADR-0026, amendment of
  2026-11-01), and an issue is public.

## 9. Proposed order of work

1. **Repair the defects**, each with its failing test first; the findings file
   names it.
   - *On the fix lane, one PR per theme:*
     C-06, C-08, C-16, C-26, C-27, C-29 to C-32, C-35 to C-37.
     They change a page, a text, a refusal or a filter; no figure and no booking
     changes.
   - *In the next sprint, as commit groups of their own:*
     C-01 to C-05, C-07, C-09 to C-15, C-17 to C-25, C-28, C-33, C-34.
     They touch ledger and money math or the import, which the fix lane may not
     carry. First the S1 and the 10 of section 6. A repair stops new wrong
     records and does not correct stored ones, so the stories of
     C-01, C-14, C-17, C-20, C-28, C-33 also list what is already affected.
   - C-119, C-120 follow once D-9 and D-8 are answered and their
     decision records are amended.
2. **The four rules** (D-1).
3. **The missing tests of S1 weight.** First what stands here by class only, from
   the owner's private text, each gap with its fix in one merge. Then 24 rules of
   section 4, the S1 of the trace, and the S1 gates that need no shared reader.
   A row goes into the file the findings name, or, where the target dissolves
   that file, into the one that takes its cases. Apart from the first group
   none changes `lib/`; each is seen red against the change it is for.
4. **One sprint for time**: the steps below, which together save about
   352 seconds and need 81 cases fewer.
   - One board per size on the review seed (dashboard widgets, step 1): 86 s, 31 to 7 cases, risk medium
   - Parse lib/ once per run in a support module held in persistent_term; every AST gate reads it (gates, step 1): 40 s, 134 to 134 cases, risk low
   - Review seed: run the seed twice once per module and let the cases read it (lifecycle, step 1): 25 s, 14 to 14 cases, risk low
   - Pin the walk's figures by name, once (performance domain, step 1): 24.5 s, 3 to 1 cases, risk medium
   - Malformed parameters: every key at once per page and bad value (dashboard rest, step 1): 23 s, 2 to 2 cases, risk medium
   - Docs tests read and fold each page once (imports domain, step 1): 22 s, 93 to 93 cases, risk low
   - Cut the listener's waits and move log escaping to its own table (platform app, step 1): 19.3 s, 15 to 9 cases, risk low
   - Large exports: test the off-heap bytes at the parser and stop the fixed waits (imports pages, step 1): 18.2 s, 5 to 2 cases, risk low
   - Section tables: one seed load, rows to the widgets' own cases (dashboard widgets, step 2): 16.4 s, 11 to 5 cases, risk medium
   - Move the stacked chart's drawing rules from Wealth to the component (performance pages, step 1): 15.4 s, 18 to 14 cases, risk medium
   - Give the Esplora read a deadline option and stop sleeping through ten seconds (risk policy, step 1): 10 s, 23 to 23 cases, risk low
   - Vary bands wording and period keys in the engine, not over HTTP (platform api, step 1): 9.4 s, 4 to 1 cases, risk low
   - Render the crash section as a component; the page keeps events and address (risk policy, step 2): 9.3 s, 17 to 16 cases, risk medium
   - One file for the parked preview: later visits, remount, dry run (imports pages, step 2): 8.9 s, 9 to 6 cases, risk medium
   - Run each seeded upgrade once and make the migration rule two tables (platform app, step 2): 8.2 s, 37 to 15 cases, risk low
   - Await the first backfill instead of sleeping the whole budget (securities domain, step 1): 8 s, 8 to 7 cases, risk low
   - Movers card as a component, one table of failed reads (dashboard widgets, step 3): 7.9 s, 18 to 12 cases, risk medium
5. **The gates by shape** (section 5): the shared reading of `lib/` from step 4
   comes first, because 114 of the 137 "one spelling" gaps are in gates that
   read text or one form of the syntax tree there.
   `#1540` builds eight pins and a gate for the context seams; it should use that
   reader and carry its own violation, as section 3's table asks.
6. **The topics**, each when a sprint works in it (D-2). Three steps are rated a
   high risk; they come last in their topic.
7. **Dead code**: 89 functions that only tests or nobody calls, and the
   generated route helpers. All were taken out in a throwaway copy: nothing in
   `lib/` needs one, and the 74 test files the list names were adapted and pass.
   The whole suite then has 23 failures in 8,163 tests (ExUnit counts
   each generated one), all because they call or list a function that is gone: 21 cases the list does not name, and
   two checks of `write_actor_test.exs`, whose floor of counted writers falls
   with the dead ones and is changed on purpose, with its reason. Two need a
   decision first: `News.fetch_now` (ADR-0056 promises a read on demand) and
   `Performance.previous_analysis` (row R-138 of an earlier triage).
   The cases stand in the target file and go only by D-3.
8. **The browser walks and the companion's tests**, one file at a time as the
   target file's table says, before D-4 adds new walks.

## 10. What the pilot got wrong

- **"The figures are well pinned" was too kind.** The pilot's 91 defects left 7
  gaps and none in a money figure. The full run left 201, 24 of
  them S1.
- **"Cut lane C" was wrong.** Of 43 browser files 16 need every check they make in
  a browser; 23 become cheaper, because the page or route test already holds half
  of what they check. Of 39 companion files 20 become cheaper, 9 merge and one
  goes.
- **"About a fifth fewer cases" was too low.** The target holds
  42 % fewer, because the designers could merge across files,
  which a reader of one file cannot.
- **A time limit had been counted as a noticed defect.** Under load some slow
  cases ran into it. The 103 doubtful results were run again without it:
  51 of them had noticed nothing and are counted as gaps or
  judged harmless here. A control of 150 fast results held in full.

## 11. Limits

- **The target is a design, not a promise.** Ten of 285 steps were built. Most
  case counts were off by one or two, one by six, and one saving could not be
  measured. Read the target as "about four and a half thousand cases".
- **No gap was run against the whole suite.** The S1 and S2 rules were run
  against the tests that execute their line (section 2), the gates and the
  requirements against the tests nearest to them. A test elsewhere may notice
  one of them; the story that adds the missing test finds out first.
- **Mutants were made in the money modules only** (plan D-3): the ledger, the
  figures, the engines, imports, tax and the merges. Pages, news and the
  companion were judged by reading and by the hollow-test runs.
- **A noticed defect is not a pinned rule.** A case can turn red because it
  crashes. The missing tests are proven; the present ones are not all good.
- **Times are one machine's**, with other work beside them. They rank; they are
  not CI's figures.
- **The gates' own fixes are not built.** Each names what to read instead.
- **Dead code was taken out once, not repaired to green.** 23 cases still call or
  list a function that went; they pass on today's code and were not adapted.
  The linters and the browser walks were not run on that copy.
- **S3 were not read a third time.** They are listed so that the story that works
  there finds them.

## 12. What came of it

The owner asked for all of it in one go, which flips D-2. Counted the same way
on the commit the review read and after its last step:

| | Before | After |
|---|---|---|
| Cases written in `test/` | 7,818 | 5,044 |
| Test files | 1,162 | 933 |
| Lines in `test/` | 406,605 | 313,218 |
| Lines of the companion's tests | 19,155 | 12,260 |
| Lines of the decision records | 20,485 | 10,053 |
| Line coverage in CI | 95.21 % | 96.05 % |
| The `browser` job's walks in CI | 2,741 s | 642 s, in three parts |

- **More cases than the 4,449 of section 1**, because the tests of section 4's
  rules and section 5's gates came in on the way, and those of the defects
  repaired.
- **Defects:** every S1 and S2 of section 6 is repaired, and so are six money
  defects that turned up while the tests were rebuilt. The S3 are lines on their
  screens' polish lists; one S2 that turned up is open, #1694.
- **D-8 and D-9** were answered as recommended, and both repairs are built.
- **Decision records** keep the decision, its reason and what follows from it.
  Of the rules they named that no test held, the 82 that matter for money,
  stored data, access and wrong answers got one.
- **Not done:** the probing script of D-6 is not in `scripts/`. Each step's
  defects were placed by hand, and nobody has needed the script since.
- **What keeps it so:** `docs/development/story-workflow.md` says where a test
  belongs, and `test/support/README.md` lists the shared helpers, the worlds and
  the rows that tests share.
