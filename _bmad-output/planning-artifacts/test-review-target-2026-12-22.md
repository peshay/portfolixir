# Test Review: the target per topic - 2026-12-22

Part of `test-review-triage-2026-12-22.md`, at commit `b099553`. One design per topic,
each drawn by one reader and attacked by a second; the second's objections stand
under the step they change as *Skeptic*. **A design, not a promise:** the case
counts are off by one or two where a step was built, and the seconds are one
machine's. A story that takes a step along reads the step, its objections and
the cases themselves.

Paths are under `test/`. "First" names what must be true before the step.


## Allocation domain

42 files, 367 cases today; 33 files, 204 cases in the target (207 after the skeptic's additions). Estimated change of test time: -6 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/buckets_test.exs` | a bucket: life, name, dimension, colour, deletion | 12 | Tables: tag-name pre-check (with 33 and 34 combining marks), colours, delete out of include or exclude set. Singles: journaled life, name, import tag, refused tag, lists, dimension, fixed dimension, override losing its last bucket, stored conflict. |
| `portfolixir/buckets/assignments_test.exs` (new) | bucket sets of depots, cash accounts and positions | 10 | Renamed from assignment_journal_test. Tables: stored override and default to effective buckets, unknown bucket per writer (view sets included), one scope bucket per writer. Singles: set journal, override journal, empty clear, deleted owner, deleted security, mixed marker, instance-wide maps. |
| `portfolixir/buckets/views_test.exs` (new) | views: definition, journal, membership | 9 | Renamed from view_definition_journal_test. Tables: view to positions and cash in scope, scope to matches-any-account. Singles: journal from edit to delete, include-all in one write, filter sets, name required and unique, deleted view, gone rows, bucket deleted meanwhile (Interleave). |
| `portfolixir/buckets/portfolio_seed_test.exs` | both portfolio scope seeds: today's and the migration's frozen one | 9 | Each seed run on one world: journal images, rollback and re-seed. One naming table (taken, doubled, cut, combining marks). Singles: foreign scope bucket, view totals, empty first run, no schema, unlabelled actor, refused statement. Keep scope_seed's header note. |
| `portfolixir/lock_race/portfolio_writes_test.exs` (new) | bucket and plan writers raced on two connections | 4 | One scratch database. Races: two bucket sets for one owner, override write against security delete, activation against plan-addressed delete, two first plan writers. Can also house sprint16_test.exs:126 (override clear) when imports-domain dissolves that file. |
| `portfolixir/engines/bucket_resolution_test.exs` | the pure bucket and view algebra | 4 | Table of override and default to effective buckets; table of views and holdings asked of both functions; subset property; grouping by bucket. |
| `portfolixir/classifications/category_test.exs` | category and classification changesets | 3 | Table of attributes to stored value or field error (trimmed description included); recolour with a refused non-hex row; int4 position table over both changesets, both edges and both sides past them. |
| `portfolixir/classifications_test.exs` | classification trees: seeding, assignments, moves, gone rows | 12 | One read of the seeded trees. Tables: locked writers, moves and resets under an agent actor with journal. Singles: assign, reassign and unassign with entries, mismatch, bulk with entries, colour backfill (Interleave), recolour, level columns, three gone rows. |
| `portfolixir/journal/classifications_journal_test.exs` | journal of classification, category and seed writes | 8 | One lifecycle; table of refused creates. Singles: category create and recolour (assert the actor), colour restored under system_job (assert it), seeding, empty unassign, refused bulk, boot switch. |
| `portfolixir/dry_run_delete_test.exs` | dry run, removal and journal of the three cascading deletes | 3 | One world, table of category, view, classification: dry-run ids equal removed ids equal journaled ids per kind; the unscoped plan stays. Singles: same refusal as the delete; every cascading table listed. Stays synchronous for its global names. |
| `portfolixir/held_delete_test.exs` | deletes held to the list shown | 3 | Held delete that matches; three outdated confirms in one world, none deleting, the view's row naming its new snapshot; built-in tree refusal. Stays apart from the dry run because it is async. |
| `portfolixir/journal/cascade_removals_test.exs` | journaled removals no dry run covers | 2 | Stored parent loop; plan version. Update the paths named in the moduledoc of lib/portfolixir/journal/cascades.ex. |
| `portfolixir/news/universe_test.exs` | securities news is matched against | 2 | Membership; ETF exclusion read as list and as compiled index in one world, with a row for an ETF inferred from its name. |
| `portfolixir/portfolios/allocation_test.exs` | allocation: basis, categories, plan arithmetic, cash row | 11 | Tables over shared worlds: view to plan figures, plans that scale nothing, short plans scaled (0.3/0.7 and smallest sum), cash row's three states, absent against stored 0. Singles: view basis, categories, subtree, unknown tree, zero basis, no plan. Ungrouped. |
| `portfolixir/portfolios/allocation_positions_test.exs` (new) | allocation: position rows, hints, unassigned pot | 9 | Drift shares in one category world (valued at 0, unassigned, untargeted). Tables: unheld hints by currency and rate, negative or zero pot. Singles: unheld target, hiding, conflict and stale, unassigned held, unpriceable held, scaled position targets. |
| `portfolixir/portfolios/allocation_currency_tree_test.exs` (new) | allocation on built-in trees: cash distributed by currency | 2 | Alone in the builtin_classifications group. One world with a EUR holding, EUR and USD cash, read on currency, asset-class and custom tree; one plan with a cash target on the currency tree. |
| `portfolixir/portfolios/drift_threshold_test.exs` | drift threshold and off-target predicates | 2 | Table of drift and threshold to kept or not; off target at 5 points. Stays apart as pure ExUnit without a database. |
| `portfolixir/portfolios/targets_test.exs` | target writes, reads and refusals | 18 | One tree world. Tables: refusals (range, scale, batch limits; no row, plan or journal entry left), delete addressing, roll-up and conflict, placement, scopes. Singles: list, upsert, string id, position write, deletes, security ids, second category, batch duplicates, stale, cash per view, CHECK. |
| `portfolixir/portfolios/targets_edit_plan_test.exs` (new) | one plan save from the editor | 9 | Cut by behaviour out of a 1,015-line file: the nine plan-save cases as they are, on the shared tree world. |
| `portfolixir/portfolios/plan_versions_test.exs` | plan versions: duplicate, activate, address, delete | 15 | One module instead of three. Table of delete with a stated status. Sequences: activation, ensure_plan per scope. Singles: addressing refusals, duplicate, default name bound, active-only reads, journal, status refused by changeset and CHECK, unknown ids, rename, lists, archived, planned views. |
| `portfolixir/portfolios/portfolio_cash_target_write_test.exs` | cash target within the portfolio write | 2 | Rename leaves the target alone; a carried target lands or rolls back with the rename, and an over-precise one is refused on create. Stays synchronous: it swaps a CHECK. |
| `portfolixir/portfolios/position_target_unique_test.exs` | one position row per security and plan | 2 | The lost race through Interleave; the index migration naming duplicates. DataCase instead of ConnCase. |
| `portfolixir/portfolios/pricing_context_test.exs` | preloaded market data equals per-row reads | 5 | One world, table of labelled readers with and without context plus absolute figures for trade-priced, unpriced and rate-less. Singles: fallback outside coverage, holdings row against valuation position, newer quote seen by the next read, coverage. |
| `portfolixir/portfolios/snapshots_test.exs` | depot snapshot markers | 3 | Life addressed by id and by struct in one world; refusals; journal and view deletion. |
| `portfolixir/seeded_upgrade/target_plans_test.exs` (new) | the target-plan migration over legacy rows | 1 | Seeds at 20260620120000 with plain SQL and stops at 20260620130000, so the real migration runs, not a copy of its SQL; same assertions. |
| `portfolixir/seeded_upgrade/app_code_migrations_test.exs` | upgrades over migrations that call application code | 6 | As today without the empty-install case; version 20260712130000 keeps two tagged cases for the seeded-upgrade rule. |
| `portfolixir_web/controllers/api_v1_classifications_test.exs` (new) | classification and category routes | 2 | Refused parent on one PATCH and one POST, plus one refusal with an interpolated number (name over 255); one position past int4 per route, nothing written, one extreme stored. platform-api can move api_v1_test.exs:1481 and :1546 here. |
| `portfolixir_web/controllers/api_v1_dry_run_delete_test.exs` | dry_run on the three cascading DELETE routes | 3 | Table of three routes in one world: kinds, ids, table counts unchanged, then the real status (200, 200, 204). Same refusal per route; dry_run values (other, misspelled, empty, false). |
| `portfolixir_web/controllers/api_v1_targets_test.exs` | targets, position_targets and cash_target routes | 13 | Tables: PUT refusals ending in untouched rows, 404s, view parameter over all routes. Singles: list scope, view writes, cash target, position life with stale, plan_id writes and reads, malformed classification_id, refused row named, min_drift, MCP maximum. Async. |
| `portfolixir_web/controllers/api_v1_allocation_test.exs` (new) | the allocation route | 5 | One shape case in one world (strings, target_source, child and deep sums, has_target, nulls, computation_basis with the valued-at-0 gap). Singles: compared targets on a short plan with cash, missing classification_id, view's plan, position rows. |

Unchanged (3): `mix/tasks/portfolixir.seed_scope_buckets_test.exs`, `portfolixir/derived/before_image_radius_test.exs`, `portfolixir/news/tables_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/buckets/assignment_journal_test.exs` | `portfolixir/buckets/assignments_test.exs` |
| `portfolixir/buckets/assignment_lock_test.exs` | `portfolixir/buckets/assignments_test.exs`, `portfolixir/lock_race/portfolio_writes_test.exs` |
| `portfolixir/buckets/bucket_color_test.exs` | `portfolixir/buckets_test.exs` |
| `portfolixir/buckets/buckets_guard_test.exs` | `portfolixir/journal/append_only_test.exs` |
| `portfolixir/buckets/scope_seed_test.exs` | `portfolixir/buckets/portfolio_seed_test.exs` |
| `portfolixir/buckets/view_definition_journal_test.exs` | `portfolixir/buckets/views_test.exs`, `portfolixir/buckets_test.exs` |
| `portfolixir/classifications/row_gone_test.exs` | `portfolixir/classifications_test.exs` |
| `portfolixir/classifications_reclassify_actor_test.exs` | `portfolixir/classifications_test.exs` |
| `portfolixir/input/derived_name_bounds_test.exs` | `portfolixir/input/text_test.exs`, `portfolixir/portfolios/plan_versions_test.exs`, `portfolixir/buckets/portfolio_seed_test.exs`, `portfolixir/buckets_test.exs` |
| `portfolixir/portfolios/allocation_negative_holdings_test.exs` | `portfolixir/portfolios/allocation_positions_test.exs` |
| `portfolixir/portfolios/target_plan_views_test.exs` | `portfolixir/portfolios/plan_versions_test.exs` |
| `portfolixir/portfolios/target_plans_migration_test.exs` | `portfolixir/seeded_upgrade/target_plans_test.exs` |
| `portfolixir/portfolios/target_plans_test.exs` | `portfolixir/portfolios/targets_test.exs`, `portfolixir/portfolios/plan_versions_test.exs`, `portfolixir/dry_run_delete_test.exs` |
| `portfolixir/portfolios/target_weight_scale_check_test.exs` | `portfolixir/portfolios/targets_test.exs` |
| `portfolixir_web/controllers/api_v1_category_parent_test.exs` | `portfolixir_web/controllers/api_v1_classifications_test.exs`, `portfolixir/classifications/category_parent_test.exs` |
| `portfolixir_web/controllers/api_v1_classification_position_bounds_test.exs` | `portfolixir_web/controllers/api_v1_classifications_test.exs`, `portfolixir/classifications/category_test.exs` |
| `portfolixir_web/controllers/api_v1_target_batch_test.exs` | `portfolixir/portfolios/targets_test.exs`, `portfolixir_web/controllers/api_v1_targets_test.exs` |
| `portfolixir_web/controllers/api_v1_target_weight_scale_test.exs` | `portfolixir/portfolios/targets_test.exs`, `portfolixir/portfolios/portfolio_cash_target_write_test.exs`, `portfolixir/portfolios/allocation_test.exs`, `portfolixir/portfolios/allocation_positions_test.exs`, `portfolixir_web/controllers/api_v1_targets_test.exs`, `portfolixir_web/controllers/api_v1_allocation_test.exs` |

### Steps

1. **Scope seeds: one file, one naming table, the empty install without a scratch database.** 5 files, 20 to 10 cases, 1 s saved, risk low. First: An empty first run of the frozen and today's seed in portfolio_seed_test: no bucket, view or journal entry.
2. **Allocation: drop the six cases that plan_sum_test already pins.** 1 files, 6 to 0 cases, 0.5 s saved, risk low. First: Two lines in surviving allocation cases: child_target_sum nil without targeted children, and sum 0 with remainder 1 without a target.
   - *Skeptic:* Put three rows into `first` besides the two lines: root own 1 over children 0.9 with a blank parent below it (from :2403), an unheld category with a stored 0 % (from :2334), a blank parent in a short plan (from :1938). Break the wiring once to see each go red before the six go.
3. **Allocation on built-in trees: own grouped file over one world, the rest leaves the serial group.** 1 files, 7 to 2 cases, 0.6 s saved, risk low.
4. **Cascading deletes: one table each in domain and API, journal ids compared there.** 6 files, 22 to 11 cases, 0.7 s saved, risk low. First: The shared delete world in test/support; the before-image assertion in journal_test.exs:88; the paths in lib/portfolixir/journal/cascades.ex updated.
   - *Skeptic:* Build the world per row (or generate one case per kind), assert non-empty expected ids for each kind, and read journal entries from a mark taken before the row's delete. The same holds for the three-route table of the API file.
5. **Allocation plan arithmetic: tables of plans over shared worlds.** 1 files, 26 to 6 cases, 1.1 s saved, risk medium. First: The shared tree and plan world in WorldFixtures; each row labelled and its plan written to an include-all view of its own.
   - *Skeptic:* Let a row carry its holdings and cash as well as its plan (a portfolio per row), and share a world only among rows whose holdings are the same. Label the row in every assertion message.
6. **Allocation position rows and the unassigned pot: own file.** 2 files, 20 to 14 cases, 0.3 s saved, risk low.
7. **Pricing context: one world, one reader table, rates to fx_test.** 2 files, 11 to 6 cases, 0.45 s saved, risk low. First: The hub_rates case in fx_test.exs; the two rewritten cases seen red against a stale and a wrong rate before the old ones go.
8. **Classifications: one seeding read, tables of locked writers and moves.** 6 files, 38 to 22 cases, 0.45 s saved, risk low. First: The certificate, leverage and gold name rows of classifications_test.exs:561 in security_asset_class_inference_test.exs.
9. **Buckets: three files by behaviour, tables for resolution, membership and refusals.** 8 files, 57 to 32 cases, 0.8 s saved, risk medium. First: A bucket row in append_only_test.exs:50. assignment_lock_test.exs:45 moves along unchanged until its race exists; the path comment at buckets_test.exs:209 updated.
   - *Skeptic:* Move the order lines of :142 along unchanged as well, and let the race step remove them (that step then starts from 4 cases, not 3).
10. **Targets: refusal, addressing, roll-up and scope tables; the plan save in its own file.** 4 files, 43 to 27 cases, 0.35 s saved, risk medium. First: New rows in the refusal table: negative weight, more than six decimals, repeated category, batch over the classification's rows and over the fixed maximum.
11. **Targets and allocation routes: a file each, async, refusals as one table.** 5 files, 37 to 18 cases, 0.7 s saved, risk medium. First: The targets step's domain rows; an over-precise cash target in portfolio_cash_target_write_test; the smallest sum 0.000001 in the short-plan table; unique view names before async.
12. **Small files: pure tables, ETF exclusion, snapshots, unique position, category bounds.** 8 files, 35 to 16 cases, 0.35 s saved, risk low. First: The int4 bounds table for both changesets in category_test before the three controller cases shrink to one.
13. **Plan versions: one module, delete and activation tables, planned views and default name.** 4 files, 20 to 16 cases, 0.1 s saved, risk low.
14. **Real races instead of captured SQL for bucket sets, plan activation and first plan writers.** 3 files, 3 to 4 cases, -1.3 s saved, risk medium. First: Each race seen red with its lock taken out, then the SQL-text case goes. One scratch database for all four; agree with imports-domain on sprint16_test.exs:126.
   - *Skeptic:* Race every writer that has its own lock call, as rows over (first writer, second writer) in the same scratch database: at least the cash account set, the position-target delete, and activation against a first writer. Or keep the SQL case for the writers that get no race.
15. **Target-plan migration: run the real migration through SeededUpgrade.** 2 files, 1 to 1 cases, -0.45 s saved, risk medium. First: The seeded case green at 20260620130000 before the copied SQL goes; the comment at import_hash_kind_check_test.exs:11 updated.

### Helpers that exist in copies

- Cascading-delete world (tree, plans, view, bucket, snapshot) with table_counts and journal_deletes: 4 copies, to `support/fixtures/cascade_delete_world.ex`.
- Strategy tree and plan world: tree!, hold!, assigned security, plan per view: 11 copies, to `support/fixtures/world_fixtures.ex`.
- Buckets and views under unique names: unique/1, bucket!, view!: 10 copies, to `support/fixtures/world_fixtures.ex`.
- Another writer at a point of the call: own telemetry handlers: 3 copies, to `support/interleave.ex (exists)`.
- Captured query lists to prove a lock order: 3 copies, to `support/lock_race.ex (exists): race the writers instead`.
- Raw write under a journal actor (set_config of portfolixir.journal_actor): 7 copies, to `support/data_case.ex`.

## Performance domain

54 files, 426 cases today; 46 files, 233 cases in the target (235 after the skeptic's additions). Estimated change of test time: -48 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/catalog/security_search/portfolio_performance_test.exs` | Portfolio Performance search mapping | 4 | One full hit; a type-to-class table (38, 63, 83, 101); a table of sparse and duplicate hits (158, 177, 191); a table of non-list and non-200 answers (208, 212). |
| `portfolixir/derived/derived_invariants_test.exs` | Invariants of stored derived values and what a write supersedes | 7 | Two properties (182, 253); correction and deletion table (208, 225); seams; rebuild; one booking over two portfolios and the view (own walk new, other current, superseded reads stale); a rate write in a delivery's currency, from memo and row. |
| `portfolixir/derived/measure_task_test.exs` | The derived-value measurement task | 4 | One run of the task read for its report and its figures (47, 69); three single cases (78, 83, 112). |
| `portfolixir/derived/performance_freshness_test.exs` | Freshness fields of performance summaries | 2 | A table of fresh, empty and view summaries (83, 102, 131); the superseded chain as its own case (112). World from base_world. |
| `portfolixir/derived/view_analysis_activation_test.exs` | Durable storage of the view walk | 2 | The view walk is stored and served from its row (116); a backdated booking answers what the layer switched off answers (138). 159 goes, derived_invariants holds it. |
| `portfolixir/fx/non_positive_rate_test.exs` | A stored exchange rate of zero or below | 5 | One planted zero, then a newer rate (123, 146); 177 rewritten: the row stays and Saturday converts at Friday's 1.1; 214, 255 and 307 stay single. |
| `portfolixir/ledger/dated_ahead_test.exs` | Bookings and rates dated after today | 7 | Singles 54, 94, 129, 204, 360; rows by close none, manual, provider (289, 330); a rate dated tomorrow with a position row and a cash row. The dividend case (165) goes to tax/staleness_test.exs. |
| `portfolixir/ledger/price_on_day_test.exs` | One price of a security per day | 4 | The everywhere case (80); a table of worlds read through both engines (120, 148, 180, 254, 271, 294); the price/3 table (313, 328, 345, 389); zero price and source/1 (351). |
| `portfolixir/ledger/split_transaction_test.exs` | A split as a ledger booking | 7 | Stored and journaled (80, 238); a refusal table by field (95, 111, 142, 188); the database CHECK (170); singles 211, 281, 304, 351. 261 goes; 392 becomes a row of split_basis_test.exs. |
| `portfolixir/periods_test.exs` | The period vocabulary | 5 | The present single cases without 155, whose rule case 35 already states. |
| `portfolixir/portfolios/performance/bands_memo_test.exs` | Bands under the derived-value memo | 3 | A table of requests, each proven a hit on its own entry by a marked value, not by key spelling (182, 244); 276; 361 with one level per scope. |
| `portfolixir/portfolios/performance/bands_test.exs` | Stacked chart bands: levels, sums and refusals | 8 | 379 with one performance walk per scope, summarised per period; 455+535; 491; 590+977; 666; 813; a refusal table (712, 1999); a view's trade costs in its bands (view_trade_costs 385). |
| `portfolixir/portfolios/performance/bands_filter_test.exs` (new) | Bands under a filter | 4 | Four cases over one classified world: 875+1500; 940; 1191+1320+1356; 1402. |
| `portfolixir/portfolios/performance/bands_returns_test.exs` (new) | Bands at the return scale | 4 | The hand-computed return worlds 1757, 1860, 1921 and 2028, one case each. The unmoved-walk half of 1822 stands in walk_payload_pin_test.exs. |
| `portfolixir/portfolios/performance/benchmark_test.exs` | Benchmark comparison engine | 13 | Tables: windows as range and year (263, 589), currencies (303, 540, 561), zero closes (422, 461), refusals (508, 620). Merged 65+379, 171+395. Singles 120, 235, 322, 347, 362. Costs beside the comparison: benchmark_costs 259, 329. |
| `portfolixir/portfolios/performance/contribution_identity_test.exs` (new) | Contribution identities: rows and remainder add up to the result | 3 | 1025 with one performance walk per scope, summarised per period; 1252's hand figures without its loop of 40 reads; the view's trade-cost identity (view_trade_costs 333). |
| `portfolixir/portfolios/performance/contribution_memo_test.exs` | The memoised contribution table | 1 | Case 64 with a marked entry proving the hit, a write superseding it and a custom range never kept; no version literals. 123 becomes a memo-tier row in derived_test.exs. |
| `portfolixir/portfolios/performance/contribution_test.exs` | Contribution per position and remainder | 11 | Merged 584+1342, 748+1431+1496, 820+896. Singles 474, 530, 619, 669, 1377. 1397 rewritten through Contribution without :today. Coupon rules 158 and 220 on a WorldFixtures ledger instead of the import. |
| `portfolixir/portfolios/performance/irr_test.exs` | IRR solver and period rate | 8 | Tables: rates (23, 59, 77, 93, 204's ordinary row), no rate and its reason (104, 109, 114, 125, 135, 204), period_rate (145, 333), 259+268. Singles 160, 185, 291, 321. 40 goes, 160 holds it. |
| `portfolixir/portfolios/performance/movers_test.exs` | Tops and flops per window | 11 | start_on table with 883's leap-day rows (116); 170 also pins the USD sale's booked price and currency; 784 with the money lens's 140; one currency world (lens 68, 221). Singles 234, 345, 511, 593, 656, 743, 949. |
| `portfolixir/portfolios/performance/non_positive_close_test.exs` | Closes of 0 or below in the walk | 4 | Table of where the placeholder stands (seed day, baseline day, inside, end, manual, auto), each unmoved; 195; table of counted days (224, 252, attack 202, 219); table of basis sentences (285, price_on_day 207). |
| `portfolixir/portfolios/performance/retired_securities_test.exs` | Priced deliveries and retired securities | 5 | Tables by delivery: a retired holding with its contribution (61, 83, 112, attack 245); outbound deliveries (143, 163, edges 232, 248, 422); 197+218+271+293+353; 319+338. Single 249. |
| `portfolixir/portfolios/performance/sale_hindsight_test.exs` | What a sale missed | 6 | One sold world read against three benchmarks (90, 141, 187); singles 235, 272, 413, 439; 385 also carries what 340 asserts. |
| `portfolixir/portfolios/performance/sale_reinvestment_test.exs` | What a switch cost | 14 | One switch world (65, 104, 318, 381); tables of candidate buys (182, 221, 242, 300), same-day ties (344, 859, 909), refunds (725, 970) and basis sentences (1095, 1120). Singles 134, 262, 456, 508, 544, 594, 638, 775, 1043. |
| `portfolixir/portfolios/performance/split_basis_test.exs` | Split basis in the walk | 2 | One split world, a table of quote sources: provider, mixed, carried raw, all manual (45, 78, 105, split_transaction 392); 130 single. |
| `portfolixir/portfolios/performance/trade_price_basis_test.exs` | Trade-price basis step | 8 | Tables by cause: unquoted trades (33, edges 87, 105, 407), 60+75+edges 451, shorts (edges 153, 168, 185), a rate move (280, 305), the first quote (344, 362, 378). Singles 101, 135, 175. |
| `portfolixir/portfolios/performance/walk_memory_bound_test.exs` | Memory bound of the walk | 2 | 153 with two securities, asserting the loaded closes only; 198 keeps its 300 securities under the heap cap and waits for kill reports only when the process died, not always 1.5 s. |
| `portfolixir/portfolios/performance/walk_payload_pin_test.exs` | The walk's figures, and every walk variant against the plain walk | 2 | (a) Named figures with zero closes planted, beside the computation versions they were taken under. (b) Contribution kept, baseline-day start and bands kept answer the plain walk, named by variant, scope and period. One bulk-inserted ledger with an unvalued CHF account. |
| `portfolixir/portfolios/performance/window_return_test.exs` | Window price return in EUR | 8 | Tables: 122+171+196, 220+243, no answer with its reason (269, 305, 421), 360+391. Singles 51, 327, 439, 465. 90 goes. |
| `portfolixir/portfolios/performance_blast_radius_test.exs` | Portfolios a write can affect | 4 | One world, four tables by write: bookings and accounts (71, 84, 204), quotes (110, 139), rates (146, 179), 213+219. Each row names the write and the portfolios. |
| `portfolixir/portfolios/performance_table_slices_test.exs` | Calendar slices of the performance table | 2 | Slices of a series: month, year, empty (30, 51); a table of benchmarks beside the rows: only holding, late first close, yearly, covering (99, 134, 162). |
| `portfolixir/portfolios/performance_test.exs` | Portfolio return, flows and periods | 11 | Tables: flows (338, 360, 396, 418), periods through both entry points (439, 460, 573, 622, 649, 690), currency conversion (performance_fx 60, 114, 159). Merged 126+166. 538's fee on the overdrawn account. Singles 73, 218, 291, 313, 384, 497. |
| `portfolixir/portfolios/performance_unvalued_cash_test.exs` | Cash accounts counted zero without a rate | 5 | 127 also asserts both basis sentences (435); singles 205, 261, 315, 390. |
| `portfolixir/portfolios/performance_view_test.exs` | Performance of a view across portfolios | 4 | One two-portfolio world: scope table (82, 109, 263, the API's 223 as the include-all row), 120+150, 192+227; 285 without that world. |
| `portfolixir/portfolios/performance_warmup_test.exs` | Warming the performance memo in the background | 11 | Three describes with their own setup. Warm-up: 86+171, 101+150, 129+142, 185 rewritten to assert filled entries after start and rollover. Default period: 138, 171, 211, 259, 298. Heap cap: 57, 91. 167 goes. |
| `portfolixir/portfolios/trade_costs_test.exs` | Trade costs per walk day | 2 | One ledger, a table of day to costs (47, 73, 86, 123, 156) with rows for a USD trade on a USD account, a cross-currency trade and a price currency without a rate (performance_fx 304, 207, 358); the USD base (262). |
| `portfolixir_web/controllers/api/v1/period_controller_test.exs` | Stored periods and quick choice API | 3 | The lifecycle (45); refusals with one changeset row plus the limit (117); the quick choice with one refusal row (218). 166 and 294 become rows of api_v1_period_keys_test.exs and dashboards/layout_test.exs. |
| `portfolixir_web/controllers/api_v1_performance_test.exs` | Portfolio performance read over the API | 3 | The answer against the domain read, with a from..to period echoed (30); an empty portfolio (135, 330); a refusal table with a backwards range and a malformed year (237, 292). |
| `portfolixir_web/controllers/api_v1_view_performance_test.exs` | View and view-less performance reads over the API | 4 | Singles 34, 177, 259 and 288; the include-all rule of 223 stands in performance_view_test.exs. |

Unchanged (7): `portfolixir/derived/memo_budget_test.exs`, `portfolixir/derived/rebuild_task_test.exs`, `portfolixir/lock_race/periods_race_test.exs`, `portfolixir/periods/quick_choice_test.exs`, `portfolixir/periods/saved_periods_test.exs`, `portfolixir/portfolios/performance/benchmark_memo_test.exs`, `portfolixir/portfolios/performance/sale_reinvestment/fraction_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/portfolios/performance/background_walks_capped_test.exs` | `portfolixir/portfolios/performance_warmup_test.exs` |
| `portfolixir/portfolios/performance/benchmark_costs_test.exs` | `portfolixir/portfolios/costs_test.exs`, `portfolixir/portfolios/performance/benchmark_test.exs` |
| `portfolixir/portfolios/performance/contribution_coupon_test.exs` | `portfolixir/portfolios/performance/contribution_test.exs`, `portfolixir/portfolios/income_test.exs` |
| `portfolixir/portfolios/performance/default_period_warmup_test.exs` | `portfolixir/portfolios/performance_warmup_test.exs` |
| `portfolixir/portfolios/performance/movers_money_lens_test.exs` | `portfolixir/portfolios/performance/movers_test.exs`, `portfolixir_web/controllers/api_v1_movers_test.exs` |
| `portfolixir/portfolios/performance/non_positive_close_attack_test.exs` | `portfolixir/portfolios/performance/non_positive_close_test.exs`, `portfolixir/portfolios/performance/retired_securities_test.exs`, `portfolixir/catalog/quotes_non_positive_close_test.exs` |
| `portfolixir/portfolios/performance/trade_price_basis_edges_test.exs` | `portfolixir/portfolios/performance/trade_price_basis_test.exs`, `portfolixir/portfolios/performance/retired_securities_test.exs` |
| `portfolixir/portfolios/performance_fx_test.exs` | `portfolixir/portfolios/performance_test.exs`, `portfolixir/portfolios/trade_costs_test.exs` |
| `portfolixir/portfolios/performance_memo_integration_test.exs` | `portfolixir/derived/derived_invariants_test.exs` |
| `portfolixir/portfolios/valuation_fx_dated_ahead_test.exs` | `portfolixir/ledger/dated_ahead_test.exs` |
| `portfolixir/portfolios/view_trade_costs_test.exs` | `portfolixir/portfolios/snapshot_transaction_costs_test.exs`, `portfolixir/portfolios/performance/contribution_identity_test.exs`, `portfolixir/portfolios/performance/bands_test.exs` |

### Steps

1. **Pin the walk's figures by name, once.** 2 files, 3 to 1 cases, 24.5 s saved, risk medium. First: Named figures taken from today's walk on the ledger with the zero closes planted, checked green beside the old digests before the digests go.
   - *Skeptic:* List the figures per scope and period in the step (TTWROR, start and end value, net flows, result, remainder lines, each position's contribution), at least one per planted row, and see each red once with the positive filter removed, before the digests go.
2. **One identity case for every walk variant.** 3 files, 6 to 1 cases, 7 s saved, risk medium. First: The identity case reads contribution kept, baseline-day start and bands kept, on a ledger with cross-currency trades that carry costs, including the two basis-step figures of bands_test 1822.
   - *Skeptic:* Keep the baseline-day start (walk_payload_pin 742) as a case of its own over the shared ledger, and in the identity case label each variant and keep the bands' own sums and the two basis-step figures of 1822. One case more.
3. **Bound the walk's memory on two securities, without an unconditional sleep.** 1 files, 2 to 2 cases, 5.9 s saved, risk medium. First: The loaded-closes assertion seen red with the loading rule taken back to the first booking of the ledger.
4. **Contribution identities in their own file, one walk per scope.** 2 files, 3 to 3 cases, 2.9 s saved, risk low.
5. **Cut bands_test by behaviour and merge its reads of one world.** 2 files, 22 to 16 cases, 2.7 s saved, risk low. First: The identity case of step 2, which takes 201, 284 and 1822.
6. **Memo tests: a proven hit per request, one level per scope.** 2 files, 6 to 4 cases, 1.1 s saved, risk low. First: A memo-tier row for an older computation version beside the durable one in test/portfolixir/derived/derived_test.exs.
7. **Memo, warm-up and blast-radius files.** 9 files, 53 to 30 cases, 0.65 s saved, risk medium. First: The two-portfolio booking case and the delivery-currency rate case in derived_invariants_test.exs, before performance_memo_integration_test.exs goes.
   - *Skeptic:* In derived_invariants 279 create a second cash account and assert that the portfolio's version rises. In the two-portfolio case assert previous_analysis and previous_view_analysis nil before the booking.
8. **Benchmark, IRR, sale and window-return tables.** 6 files, 92 to 49 cases, 0.6 s saved, risk low. First: Five rows through Costs.paid/4 in test/portfolixir/portfolios/costs_test.exs; movers_test 170 asserts the USD sale's booked price and currency.
9. **Tops and flops: one file with the money lens.** 2 files, 19 to 11 cases, 0.4 s saved, risk low. First: Leap-day rows in movers_test 116; api_v1_movers_test.exs:150 walks its answers for floats and exponents; the baseline-day row of step 10 before lens 168 goes.
   - *Skeptic:* Put the new shapes in a portfolio of their own that no pinned scope reads, or build the final ledger in step 1 and take the figures there. The scopes across portfolios see the new portfolio too, so their pins need a view that leaves it out.
10. **Closes of 0 or below: one file, tables by cause.** 4 files, 16 to 4 cases, 0.35 s saved, risk low. First: A row for attack 262 in test/portfolixir/catalog/quotes_non_positive_close_test.exs and attack 245 as a row in retired_securities_test.exs.
   - *Skeptic:* Give the table the columns contribution, start value, end value, unvalued days, reason and valued days beside the before/after comparison, and for the split rows the ratio and the provider's restated close.
11. **Contribution tables and coupons.** 2 files, 17 to 11 cases, 0.3 s saved, risk low. First: Coupon and bare-interest rows in test/portfolixir/portfolios/income_test.exs:83.
12. **Trade costs at the lowest layer.** 3 files, 12 to 2 cases, 0.25 s saved, risk low. First: Same-currency USD, cross-currency and no-rate rows in trade_costs_test.exs; three view rows in test/portfolixir/portfolios/snapshot_transaction_costs_test.exs. After steps 4, 5 and 13, which empty the two dissolved files.
   - *Skeptic:* Put step 13 first. Add value and flow columns to the cross-currency and no-rate rows.
13. **Portfolio and view performance: period, currency and scope tables.** 6 files, 44 to 22 cases, 0.7 s saved, risk medium. First: The include-all row in performance_view_test.exs before the API's 223 goes; performance_test 538's new fee booking seen red without the guard it names.
14. **Trade-price basis and retired securities: tables by cause.** 3 files, 36 to 13 cases, 0.6 s saved, risk medium. First: Each moved edge row seen red once against the rule it pins, since these rows were bug fixes of the return formula.
15. **Ledger tables, zero rates, search mapping, periods and their API.** 11 files, 75 to 44 cases, 0.5 s saved, risk low. First: A dated-ahead dividend row in tax/staleness_test.exs; a saved:<id> and a deleted key in api_v1_period_keys_test.exs; a saved pin and an unknown period in dashboards/layout_test.exs.
   - *Skeptic:* Two tables, one per cause, with columns total in both engines, price, source, price_date and, for the bookings at 0, the unvalued reason. One case more.
   - *Skeptic:* Write it into the step: layout_test.exs gets group: :periods in the same commit. It creates no dashboard, so it needs no other group. Otherwise leave period_controller 294 where it is.
   - *Skeptic:* Cut it in two: ledger, split and rate tables; then search mapping, periods and the API reads with their prerequisites.
- *Skeptic, on "Steps 9 and 10: order":* Swap the two steps, or name non_positive_close_attack 138 as the prerequisite, which stands until step 10.

### Helpers that exist in copies

- rate!/3 (store one EUR-hub rate for a day): 21 copies, to `support/fixtures/world_fixtures.ex`.
- view!/2 (bucket plus view over given depots and cash accounts): 12 copies, to `support/fixtures/world_fixtures.ex`.
- legacy_close!/3 (a non-positive close stored past the changeset): 11 copies, to `support/fixtures/world_fixtures.ex`.
- delivery! (a delivery in or out, priced or not): 8 copies, to `support/fixtures/world_fixtures.ex`.
- book! (a standalone booking on a world): 6 copies, to `support/fixtures/world_fixtures.ex`.
- Hand-built portfolio, cash account and depot, replaced by the existing base_world/1: 7 copies, to `support/fixtures/world_fixtures.ex`.
- Walk comparison and lookup (comparable, canonical, assert_unmoved!, day, point_on, costs_on): 10 copies, to `support/walk_helpers.ex`.
- assert_decimal/2: 14 copies, to `support/data_case.ex`.

## Platform app

105 files, 601 cases today; 96 files, 405 cases in the target (406 after the skeptic's additions). Estimated change of test time: -38 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/application_boot_warnings_test.exs` | What Portfolixir.Application logs at boot | 5 | Redirect-loop warning exactly once, by both callers; table of trusted-proxy values to warnings (loopback-only, unreadable, catch-all); table of unreadable variables named (switch, session days); web password; token randomness. One capture and environment-restore setup. |
| `portfolixir/api_token_refusal_redaction_test.exs` | RuntimeConfig's API token refusals never quote a token | 2 | One table: arguments, expected message parts, secret that must be absent, accepted control rows included; one case for the warning by position. The release-path case moves out, so the file runs async. |
| `portfolixir/release_config_test.exs` (new) | config/runtime.exs and config/prod.exs evaluated under :prod | 5 | Table variable to evaluated key (:test reads neither user agent nor Esplora URL); table of boot refusals, variable named and value absent; background-fetch words; info logging and force_ssl off; boot on Compose's environment. Sync, shared evaluated-config support. |
| `portfolixir/runtime_config_test.exs` | Portfolixir.RuntimeConfig's pure functions | 17 | One table per function: hosts, exposure warning, redirect loop, session days, database URL, TLS options, logo directory, user agent, Esplora URL; plus the two development-key cases. No source text of runtime.exs; stays async. |
| `portfolixir/dev_config_test.exs` | config/dev.exs evaluated, and what the from-source route's documents say of it | 10 | Repo port; one switch table (binding, fetching, debug pages); debugger route off and on; no key literal; key and salt; socket origins; key path ignored; guide names every variable; seed commands; table of document sentences. |
| `portfolixir/release_test.exs` | Portfolixir.Release | 2 | migrate/0 on a migrated database; one rebuild_derived/0 run with everything switched on, asserting its report and the configuration it left off. |
| `portfolixir/build_version_test.exs` | Portfolixir.BuildVersion | 6 | Three resolve/2 tables (release, build, unknown) of arguments and git facts to fields; json/1 per kind; the compiled read; the real git reader in a scratch repository. |
| `portfolixir/clock_test.exs` | Portfolixir.Clock | 2 | today/0 against the host's local time; local_date/1 of a stored UTC instant. |
| `portfolixir/settings_test.exs` | Portfolixir.Settings | 2 | Notice dismissed twice and reset, read through migration_notice_dismissed?/0; default view set, cleared, and gone with its view. |
| `portfolixir/data_case_test.exs` | DataCase.errors_on/1 | 1 | One table of changesets to rendered messages: enum cast, filled placeholder, value that cannot be a string. |
| `portfolixir/ci_test.exs` | The workflow files and the local gate lists, read as parsed YAML | 16 | The gate list; tokens and triggers; pinned actions; no interpolation; order of steps; waivers; migration, browser and docs jobs; repository rules. Workflows parsed once. No script is run and no script text is matched. |
| `portfolixir/workflow_scripts_test.exs` (new) | The scripts CI's workflows run, run here | 8 | Tag release, calendar tag and its counting, release wording in the guide, migration gate, smoke path filter, smoke steps, authorship with one pass and one refusal per event. Scratch repositories, stubbed gh, docker and curl. |
| `portfolixir/images_test.exs` (new) | The Dockerfiles, their build scripts and the build context | 11 | Build arguments, version report run with stubs, no distribution, read-only release tree, digests in one case, context, npm scripts, CA steps, trust-build-ca.sh run, apt steps, apt-install.sh run. Texts of scripts that are run go. |
| `portfolixir/toolchain_test.exs` (new) | One Elixir, OTP, Hex and Node version across CI, images and scripts | 5 | Hex equal in both Dockerfiles; one Node major; one Elixir and OTP; the Elixir floor in mix.exs and guide; the download helper refuses a wrong checksum. |
| `portfolixir/compose_test.exs` (new) | The two Compose files, .env.example and the deployment guide's statements about them | 8 | Loopback ports; log rotation; development project and volume; documented resets; table of variables passed and named; shipped password cannot start; descriptor limit above the cap; table of guide sentences. Files parsed once. |
| `portfolixir/ci_gate_order_test.exs` | Which CI steps and jobs run after a failure | 2 | Table: failing command to steps run, steps skipped and job results; table: each live-feed audit red, every gate and every other audit still runs. |
| `portfolixir/pre_commit_hooks_test.exs` | The pre-commit configuration and its pinned requirements | 4 | Every requirement hashed and the required distributions listed; no remote hook repository; the hygiene hooks; the documented installation outside the checkout. |
| `portfolixir/invisible_unicode_gate_test.exs` | The invisible-character gate against this repository | 3 | The gate run as its hook over tracked files; the scanner refuses all the stored-text rule refuses; the Python tests stand in a hook, read from parsed YAML. |
| `portfolixir/docs_api_and_mcp_test.exs` (new) | What the API and MCP reference pages state | 3 | Table of API sections (movers, cycles) to identifiers and sentences; table of MCP pages, topic and sentence; table of claims that must be absent. Each page read and normalised once per language; failures name page, topic and sentence. |
| `portfolixir/docs_handbook_test.exs` | The handbook: how it is read and what its passages name | 4 | Pages joined in stated order; a page without an order refused; the cycles controls by their labels; table of names the privacy-mode passage carries per language. |
| `portfolixir/docs_screenshots_test.exs` | The documentation's screenshots | 5 | Files in both languages and themes; one loop over the uses (both themes, stated size, page's language); no single-variant links; README pairs; nothing unused. The rendered figure moves to test/docs_site/walk.js. |
| `portfolixir/docs_site_test.exs` | The documentation site's navigation, labels and start page | 4 | Navigation in seven areas; German labels; key parity of ui.yml; jargon and deployment facts on the start page. What a built page shows is read by test/docs_site/walk.js. |
| `portfolixir/workflow_docs_test.exs` | The sprint and story workflow documents | 9 | One table of document, rule phrase and retrospective finding for Sprints 37 to 41, replacing five cases; a new retrospective adds rows. Eight single cases stay. |
| `portfolixir/localization_test.exs` | The gettext catalogues | 5 | Table of msgid to agreed German text, read as catalogue entries; every msgid has a non-empty German msgstr, plurals included; counts through ngettext; field labels in gettext; no ADR number. |
| `portfolixir/log_escape_test.exs` (new) | Portfolixir.LogEscape | 1 | One async table over filter/2: event (string, format with arguments, charlist, split chardata) to text; labelled rows for C0, C1, separators, stray bytes, and characters that stay. |
| `portfolixir/auth/throttle_test.exs` | Portfolixir.Auth.Throttle | 9 | Lock and doubling; success and scopes; sweep; escalation up to the cap; scope ceiling; first-failure ceiling; full table; concurrency; one source_key/1 table: IPv4, mapped IPv4, one /64, unknown. |
| `portfolixir/derived/derived_test.exs` | Portfolixir.Derived | 9 | Table of bumps (one portfolio, none, all) to superseded and fresh bases; durable value survives a restart with exact decimals; seven single cases for keys, races, stale generations, versions, off switch, registry. |
| `portfolixir/engines/bond_metrics_test.exs` | The bond metrics engine | 5 | One yield table (quote 97.25, trade 98.50) with price value, date and source per row; four single cases stay. |
| `portfolixir/engines/portfolio_metrics_test.exs` | The portfolio metrics engine | 9 | Drawdown table: factors to value, peak, trough, recovery; one empty series for refusals and window keys; seven single cases stay. |
| `portfolixir/engines/price_metrics_test.exs` | The price metrics engine | 13 | Drawdown table: closes to value string and three dates; refusal table over ten closes and none; flat series with values and window keys; ten single cases stay. |
| `portfolixir/input/bounded_date_test.exs` | Portfolixir.Input.BoundedDate | 2 | One changeset table: value to accepted, blank or refused, with the message on one refused row; the remaining single case stays. |
| `portfolixir/input/text_test.exs` | Portfolixir.Input.Text | 6 | Verdict table (value, options, answer) judged by check and by changeset, answers written as values; invisible characters by code point; shared fixture; two single cases; one small-heap run over eight million code points. |
| `portfolixir/input/text_sweep_test.exs` | Every cast text column meets the shared text rule | 2 | Text columns; free-form maps and lists. Reads the schemas' syntax tree. |
| `portfolixir/net/http_test.exs` | Portfolixir.Net.Http: body cap, deadline, failures | 4 | Body-cap table (streamed, declared, small, JSON); deadline table (one hung request, a slow chain); an answered 503 is requested once; adapter failures as values. |
| `portfolixir/net/http_redirect_test.exs` | Portfolixir.Net.Http: redirects | 3 | Table of targets followed or refused with reason, private address included; hop cap and first request; table of chain and credential form (headers, port change, auth option) to the hops that carry it. |
| `portfolixir/net/caller_request_options_test.exs` | No adapter takes request options from its caller | 2 | Both cases stay; the adapter list comes from the shared support module. |
| `portfolixir/net/provider_redirects_test.exs` | No adapter follows a refused redirect | 1 | One loop over the shared adapter list and three refused targets; a failure names adapter and target. |
| `portfolixir/seeded_upgrade/halving_test.exs` | Seeded upgrade: halving chain and events | 1 | One upgrade across both consecutive migrations, securities and events seeded together, tagged with both versions; then the constraints each migration adds. |
| `portfolixir/seeded_upgrade/harness_test.exs` | The seeded-upgrade harness | 2 | A migration that stops on a row is named; an unknown start version fails before a database is made. |
| `portfolixir/seeded_upgrade/held_retired_hash_test.exs` | Seeded upgrade: a hash both held and retired | 1 | The upgrade over the conflicting row. The silent half calls the migration's report function in lifecycle/import_hash_kind_check_test.exs. |
| `portfolixir/seeded_upgrade/rule_test.exs` | Which migrations need a seeded upgrade | 9 | No migration uncovered; shipped versions to what is read in each; failure messages; table of bodies that count, table of bodies that count as nothing, the body in the message; four single cases. |
| `portfolixir/seeded_upgrade/sprint16_test.exs` | Seeded upgrade: import-hash check and policy authors | 1 | One upgrade from the earlier head carries both independent seeds, tagged with both versions; labelled assertions per migration. |
| `portfolixir_web/decimal_input_test.exs` | PortfolixirWeb.DecimalInput | 11 | Tables: shown values, accepted figures, ambiguous figures, invalid texts, decimals handed in, percent-signed rates; each row names text and locale. Blank, round trip, cast and its messages stay single. |
| `portfolixir_web/format_test.exs` | PortfolixirWeb.Format | 10 | One table per formatter (value, locale, text) with the rounding-to-zero rows; the default locale once for all; signs; dates, months, instants; one privacy-mode case over every formatter. |
| `portfolixir_web/link_domain_test.exs` | PortfolixirWeb.LinkDomain | 2 | Backslash table; table of links with and without a host. The count of case branches in the module's source goes. |
| `portfolixir_web/named_record_refusal_test.exs` | Refusals that name another record, on the screen | 2 | One seeded world, a table of refused writes (ISIN change, creation, account, depot, move, merge) to the English sentence; one table of messages to German. |
| `portfolixir_web/listener_bounds_test.exs` | The release's HTTP listener | 4 | The configured figures; cleartext HTTP/2 closed; the cap held with 2 by 5 and 40 sockets, polled; a stalled header closed at 300 ms. Each listener is the release's options with those numbers cut. |
| `portfolixir_web/log_control_bytes_test.exs` | Request bytes in the console log | 2 | Both consoles run the filter; one listener, a table of raw requests (path and Origin, C0 and C1) to status and escaped text, a marker per row, one drain at the end. |
| `portfolixir_web/decode_bounds_test.exs` | Size and depth bounds before JSON is decoded | 6 | Socket: size table (one frame, two fragments) with no reply, no decode and a flat heap; depth wiring; heap cap; ordinary message. Body: exact bound and one byte more; depth wiring. |
| `portfolixir_web/json_depth_test.exs` (new) | PortfolixirWeb.JsonDepth | 1 | One async table over within_bound?/1 and decode!/1: 99, 100 and 101 levels, arrays and objects, brackets and escaped quotes inside strings. |
| `portfolixir_web/dev_socket_rebinding_test.exs` | A foreign page against the live socket of a from-source instance | 2 | The attack under the evaluated development configuration itself: 403, nothing read or written, refusal logged; the attack with the server's own key and a password set: refused at mount. One listener and world. |
| `portfolixir_web/no_upload_before_auth_test.exs` | No upload is stored before authentication | 1 | One kept-alive connection, a table of path and status (unknown path 404, API path 401): no file on disk after any answer. |
| `portfolixir_web/ui_auth_test.exs` | The UI login and its session | 17 | Three tables: sessions to authenticated?/1, paths to safe_return_path/1, configured days to the cookie's max_age. Fourteen route cases for login, logout, rotation, password change, log, API boundary, ceiling. One login helper. |
| `portfolixir_web/controllers/error_view_test.exs` | PortfolixirWeb.ErrorView | 6 | Browser table: request, status, line; API table: request or render, status, detail; one refused login whose password stays out of body, exception and log; language; document; theme script. |
| `portfolixir_web/plugs/api_auth_throttle_test.exs` | The API token check and its throttle | 4 | Lock with 429 and Retry-After; a sound token passes a locked source; table of configured and presented short tokens; a dozen requests from one /64 behind the proxy leave one row. |
| `portfolixir_web/plugs/static_headers_test.exs` | Security headers of static files and error answers | 2 | Both headers over the list of assets, a stored logo and a page; resource policy and content policy on unknown, foreign-host and unreadable requests. Runs async. |
| `portfolixir_web/plugs/trusted_proxy_test.exs` | PortfolixirWeb.TrustedProxy | 2 | One table: peer, named blocks, header lines, source, with rows for all hops trusted and unreadable hops; one login lockout of a direct client that rotates X-Forwarded-For. |
| `portfolixir_web/components/control_bar_test.exs` | PortfolixirWeb.ControlBar | 4 | Three markup cases stay; the stylesheet case keeps only that every width the component accepts has a rule, the layout being measured by test/browser/control_bar_test.exs. |
| `portfolixir_web/components/data_note_clamp_test.exs` | The clamped data note's markup | 2 | Markup of text, remedy and more-button; an id is required. Cut lines and toggle are measured in test/browser/wealth_test.exs. |
| `portfolixir_web/components/data_note_fold_test.exs` | The folded data notes' markup | 1 | Table of attention and note counts to summary line, severity and body, both toggle texts in both languages; one note stays unfolded. |
| `portfolixir_web/components/inline_result_test.exs` | The inline result slot's markup | 2 | Regions empty or with one child; focus targets and the named dismiss. Four cases over the hook's source become one browser walk. |
| `portfolixir_web/components/section_info_test.exs` | The section info tip | 1 | Accessible name, sentences and breaks; the panel's width is measured by test/browser/info_tips_placement_test.exs. |
| `portfolixir_web/design_conformance_css_test.exs` | Every disclosure summary carries the one chevron | 1 | The sweep over the templates' disclosure summaries; the computed styles move to browser walks. |
| `portfolixir_web/live/sale_hindsight_live_test.exs` | The after-the-sale section on Cash flow and on a security | 10 | One privacy table (world, address, section, hidden figures), the cost title kept; one select case with held and same-named funds; one percent-sign rate in the chooser case; bad addresses patched, not remounted. Async. |
| `browser/control_states_test.exs` (new) | Computed states of shared controls | 4 | Table of controls to focus ring and touch size; disabled and link looks; a form row's heights and gaps, with the error page's gutter; focus after a dismissed result in four steps. One boot, review seed. |
| `browser/tables_and_merge_preview_test.exs` (new) | Numeric cells, the accounts table and the merge preview, measured | 3 | Header, cell and input alignment with tabular digits; the accounts table inside its frame at 390 and 1200 px; the merge preview's colours, digits and operators at both widths. One boot. |

Unchanged (30): `mix/capture_test_run_test.exs`, `portfolixir/actor_test.exs`, `portfolixir/docs_guides_test.exs`, `portfolixir/docs_lookup_pages_test.exs`, `portfolixir/log_noise_test.exs`, `portfolixir/lowered_heap_cap_test.exs`, `portfolixir/repo_preload_test.exs`, `portfolixir/derived/commit_order_test.exs`, `portfolixir/derived/version_log_compaction_test.exs`, `portfolixir/engines/statistics_total_test.exs`, `portfolixir/input/bounded_date_sweep_test.exs`, `portfolixir/input/bounded_decimal_test.exs`, `portfolixir/net/http_pool_test.exs`, `portfolixir/seeded_upgrade/entry_markers_test.exs`, `portfolixir/seeded_upgrade/scratch_sweep_test.exs`, `portfolixir/seeded_upgrade/source_url_width_test.exs`, `portfolixir_web/account_names_test.exs`, `portfolixir_web/capped_async_test.exs`, `portfolixir_web/css_unused_bare_class_test.exs`, `portfolixir_web/event_type_label_test.exs`, `portfolixir_web/field_label_test.exs`, `portfolixir_web/live_param_test.exs`, `portfolixir_web/reference_counts_test.exs`, `portfolixir_web/stored_text_sentence_test.exs`, `portfolixir_web/test_listener_test.exs`, `portfolixir_web/log_hygiene_test.exs`, `portfolixir_web/plugs/apple_touch_icon_test.exs`, `portfolixir_web/components/chart_plot_test.exs`, `portfolixir_web/live/live_param_sweep_test.exs`, `portfolixir_web/live/widget_catalogue_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/compose_log_rotation_test.exs` | `portfolixir/compose_test.exs` |
| `portfolixir/cycles_docs_test.exs` | `portfolixir/docs_api_and_mcp_test.exs`, `portfolixir/docs_handbook_test.exs`, `portfolixir/dev_config_test.exs` |
| `portfolixir/mcp_agent_surface_docs_test.exs` | `portfolixir/docs_api_and_mcp_test.exs`, `portfolixir/compose_test.exs` |
| `portfolixir/movers_docs_test.exs` | `portfolixir/docs_api_and_mcp_test.exs` |
| `portfolixir/release_background_fetch_test.exs` | `portfolixir/release_config_test.exs`, `portfolixir/compose_test.exs` |
| `portfolixir/release_database_password_test.exs` | `portfolixir/release_config_test.exs`, `portfolixir/compose_test.exs`, `portfolixir/dev_config_test.exs` |
| `portfolixir/session_days_warning_test.exs` | `portfolixir/runtime_config_test.exs`, `portfolixir/application_boot_warnings_test.exs` |
| `portfolixir/token_randomness_warning_test.exs` | `portfolixir/application_boot_warnings_test.exs` |
| `portfolixir/input/text_bound_first_test.exs` | `portfolixir/input/text_test.exs` |
| `portfolixir/seeded_upgrade/provider_currency_test.exs` | `portfolixir/catalog/data_quality_currency_mismatch_test.exs` |
| `portfolixir_web/plugs/trusted_proxy_catch_all_test.exs` | `portfolixir/application_boot_warnings_test.exs`, `portfolixir_web/plugs/trusted_proxy_test.exs` |
| `portfolixir_web/plugs/api_throttle_bounded_table_test.exs` | `portfolixir/auth/throttle_test.exs`, `portfolixir_web/plugs/api_auth_throttle_test.exs` |
| `portfolixir_web/dev_endpoint_configuration_test.exs` | `portfolixir/dev_config_test.exs`, `portfolixir/runtime_config_test.exs` |
| `portfolixir_web/components/quiet_controls_style_test.exs` | `browser/control_states_test.exs` |
| `portfolixir_web/forms_alignment_test.exs` | `browser/control_states_test.exs` |
| `portfolixir_web/live/count_up_first_value_test.exs` | `browser/wealth_polish_test.exs` |
| `portfolixir_web/privacy_mode_format_test.exs` | `portfolixir_web/format_test.exs` |
| `portfolixir_web/ui_auth_boundaries_test.exs` | `portfolixir_web/ui_auth_test.exs` |
| `portfolixir_web/ui_auth_ceiling_sessions_test.exs` | `portfolixir_web/ui_auth_test.exs` |

### Steps

1. **Cut the listener's waits and move log escaping to its own table.** 2 files, 15 to 9 cases, 19.3 s saved, risk low. First: log_escape_test.exs with all rows of 87, 107 and 130. listener_bounds:67 keeps the real cap and 15 s, and :78 stays before log_control_bytes:202 goes.
2. **Run each seeded upgrade once and make the migration rule two tables.** 7 files, 37 to 15 cases, 8.2 s saved, risk low. First: Merged upgrades carry both versions as a tag list, so rule_test.exs:27 stays green. import_hash_kind_check_test.exs gets the silent report case (counted here) before held_retired_hash:87 goes.
3. **Read each API and MCP page once, one table of sentences.** 6 files, 31 to 14 cases, 4 s saved, risk low. First: compose_log_rotation_test.exs is renamed compose_test.exs in this commit and takes the Compose and .env.example rows; every refuted phrase becomes an absent-claim row.
4. **Pin the throttle's table bound in the domain, one request table at the API.** 3 files, 17 to 13 cases, 2.3 s saved, risk low. First: The source_key/1 table in throttle_test.exs, with one /64 and mapped IPv4, before the flood cases go.
   - *Skeptic:* Add one row to throttle_test.exs:216 before :158 goes; the details are with the owner until the fix has merged.
5. **Share worlds and mounts in the after-the-sale page test and run it async.** 2 files, 34 to 32 cases, 1.5 s saved, risk low. First: The section's percent-sign rate parser becomes callable and has its table; one percent-signed rate stays in the chooser case at :283.
6. **Drop gate cases that the Python tests and the gate list already hold.** 3 files, 20 to 8 cases, 0.9 s saved, risk low. First: Nothing new: the twins stand in scripts/test_check_invisible_unicode.py, and :247 keeps proving that hook runs them.
7. **Turn endpoint refusals into request tables and give JsonDepth its own.** 6 files, 32 to 20 cases, 0.6 s saved, risk low. First: json_depth_test.exs with 99, 100, 101 levels and brackets inside strings.
8. **Make the figure, version and settings tests tables per function.** 11 files, 98 to 61 cases, 0.05 s saved, risk low. First: Every row carries a label and its message names it; settings:18 reads migration_notice_dismissed?/0 before :66 goes.
9. **Make the text, date, HTTP and derived-store tests tables per rule.** 9 files, 49 to 29 cases, 0.15 s saved, risk low. First: The shared adapter list as the union of both present lists; the text answers written as values before the second implementation goes.
   - *Skeptic:* Add http_pool_test.exs to the step's files, and first assert `get_in(named, [:conn_opts, :transport_opts, :timeout]) == 5_000` beside the inet6 assertion for the named host.
10. **Evaluate the release configuration in one file and the boot warnings in another.** 12 files, 110 to 84 cases, 0.05 s saved, risk medium. First: test/support/evaluated_config.ex, and one evaluated :prod row per variable before a source-text line on runtime.exs goes. RuntimeConfig.database_ssl?/1 has no caller and is deleted.
   - *Skeptic:* This step writes the scheme rows into trusted_proxy_test.exs first: X-Forwarded-Proto https from loopback, from a named proxy that also sends X-Forwarded-For, from an unnamed peer with proxies named and with an empty list. The dashboard-rest step for session_hardening_test comes after it.
11. **Bring the development configuration into dev_config_test and halve the rebinding test.** 4 files, 34 to 29 cases, 0.2 s saved, risk medium. First: The evaluated-config support of the step before; the merged attack must turn red with check_origin false in config/dev.exs.
12. **Put the three UI login files together with three domain tables.** 3 files, 22 to 17 cases, 0.05 s saved, risk medium. First: The authenticated?/1 table (stale, fresh, unstamped, unbound, zero days) and the safe_return_path/1 table; :76 and :278 keep proving plug and mount.
13. **Cut ci_test.exs by what it reads: workflows, scripts, images, toolchain, Compose.** 4 files, 59 to 56 cases, 0.8 s saved, risk medium. First: Move the cases unchanged in the first commit; then runs with stubbed gh, docker and curl, each red on a broken script, before the text greps go.
14. **Make the workflow, catalogue and site checks tables and read built pages in the walk.** 4 files, 32 to 23 cases, 0.2 s saved, risk medium. First: test/docs_site/walk.js checks a figure's source per theme and language, alt and size, and the German page's labels, before screenshots:102 and site:169's Liquid half go.
15. **Measure control states and tables in the browser instead of reading app.css.** 11 files, 39 to 26 cases, 0.1 s saved, risk high. First: Both new walks and two wealth_polish cases (counted here), each red with its CSS rule or hook line removed. The browser job pays two more boots. Decide together with test/invariants/css_touch_and_focus_test.exs.
   - *Skeptic:* Measure these three in the existing walk test/browser/cycle_chart_test.exs, with a coin on a chain that has a source and was tried under ten minutes ago, and add that file and its script to the step. Remove :305 only after the walk was seen red without each CSS rule.

### Helpers that exist in copies

- Evaluated configuration: a sound release environment, with_env/2, and config/{dev,prod,runtime}.exs read under one environment: 9 copies, to `support/evaluated_config.ex`.
- Boot-warning capture: set and restore endpoint address, password, proxies and variables, return the log: 4 copies, to `portfolixir/application_boot_warnings_test.exs (setup of the one remaining file)`.
- Scratch git repository with an isolated identity and configuration: 3 copies, to `support/scratch_git.ex`.
- Parsed workflows, steps by job and name, and their run scripts: 3 copies, to `support/workflows.ex`.
- A docs page normalised once, its section by heading, its German twin, and sentences asserted by name: 7 copies, to `support/docs_handbook.ex (exists; holds read!/2 only)`.
- Raw rows for a seeded upgrade: insert!, seed_world, insert_transaction!: 9 copies, to `support/seeded_upgrade.ex`.
- The list of outbound adapters, each as a call taking request options: 2 copies, to `support/net/adapter_calls.ex`.
- A raw socket client: HTTP/1.1 request and status, WebSocket upgrade, masked client frame, frame reader: 4 copies, to `support/raw_socket.ex`.
- Log in with the UI password and carry the session on (login, recycle_session, throttle cleared): 3 copies, to `portfolixir_web/ui_auth_test.exs (one file afterwards)`.
- write_logo!: one stored PNG under a name of its own, removed at exit: 2 copies, to `support/conn_case.ex`.

## Lifecycle

63 files, 501 cases today; 54 files, 330 cases in the target (331 after the skeptic's additions). Estimated change of test time: -44 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/catalog/provider_currency_test.exs` (new) | the provider's stated currency on a security (Catalog.put_provider_currency and its readers) | 6 | The six writer and sync cases (67, 100, 148, 198, 238, 276) under the module's name; the merge rows and the data-quality rows leave. |
| `portfolixir/crashes/crash_benchmark_test.exs` | the crash benchmark setting | 3 | Three single cases: set and clear journaled; the refusals write nothing; a benchmark merged away since says why. The unset read is the controller's. |
| `portfolixir/journal/append_only_test.exs` | database refusals: append-only tables and the journal-actor guard | 6 | One table of armed tables, an unactored write per row, one row after a journaled write. One table of merge records and retired hashes in a sandboxed describe. Singles: journal rows, guard plus entry, research log, predictions. |
| `portfolixir/journal/journal_test.exs` | what a journaled write records | 6 | Table resource by operation (security, portfolio, cash account, depot): actor, before, after, exactly one entry. Table of refused writes. Bulk asset class with its before-image, invalid update, bulk no-ops, a delete's null after-image. |
| `portfolixir/lifecycle/account_names_test.exs` | live and former account names | 14 | The name guard is one table by account kind; merge_names/2 gains the equal-name row; the two lock cases leave for the scratch database; the other cases stand. |
| `portfolixir/lifecycle/cash_merge_reimport_test.exs` | re-importing an old export after a cash merge | 2 | One case per collapse value, every re-import variant a named row on one merge; the single case at 179 stands. |
| `portfolixir/lifecycle/cash_merge_test.exs` | Lifecycle.CashMerge | 17 | The shape all three merges share: keep-both, collapse, journal census, every-day fold, refusal table, edits table, stale digest, retry, no-pairs choice table. Cash only: anchors, flows, and a positions table with purchase, sale before a split, booking ahead. |
| `portfolixir/lifecycle/delete_test.exs` | deleting a security, a cash account or a depot | 13 | Table of refused references; memberships removed journaled with null after-images; one race table by record kind; the ambiguous news items case. The raw-delete case goes to the foreign-key gate. |
| `portfolixir/lifecycle/depot_merge_reimport_test.exs` | re-importing an old export after a depot merge | 1 | One case looping the collapse value, each re-import variant a named row, as in the cash file. |
| `portfolixir/lifecycle/depot_merge_test.exs` | Lifecycle.DepotMerge | 23 | The shared shape of the three merges. Keep-both also asserts walk, data version and realized gains. Depot only: table of third depots (chain, across a split), bucket guards, rounding; the edits table takes the split row. |
| `portfolixir/lifecycle/former_names_backfill_test.exs` | the former-names backfill | 6 | The replay against names live at the moment is one table by how the twin accounts were created (journaled, before the journal); five single cases stand. |
| `portfolixir/lifecycle/merge_flow_test.exs` | Lifecycle.MergeFlow, what the three merges share | 6 | Tables without a merge: consent, choose and recorded_choice with and without pairs (new); buckets_phrase for none, one, two. Singles: each, jsonable, the timeout, the deadlock answer. DataCase. |
| `portfolixir/lifecycle/merge_fifo_test.exs` (new) | Lifecycle.MergeFifo.restatement/4 | 2 | Table over built booking rows: pooled older lot, a lot in another currency, a sale dated ahead, nothing moves. One case for the count of unavailable trades. |
| `portfolixir/lifecycle/security_merge_test.exs` | Lifecycle.SecurityMerge: bookings, guards, digest | 18 | The shared shape of the three merges. Guard tables, one fingerprint per row: target, split events, split linearity, buckets, what pins the source. Edits table with the quote rows. A booking dated ahead. |
| `portfolixir/lifecycle/security_merge_carry_test.exs` | rows a security merge carries: quotes, assignments, targets, events, halvings, news | 9 | Nine single cases, one per carried kind (101, 201, 280, 354, 390, 954, two halving, one news), on one bare pair from the support module. |
| `portfolixir/lifecycle/security_merge_identity_test.exs` (new) | identifiers and master data a security merge decides | 12 | Tables: identity choice, storable range of the change date, provider currency over both sides, adopted identifiers, unresolvable identity with an imported WKN kept out of the sentence. The other carry cases on identifiers stand singly. |
| `portfolixir/lifecycle/security_merge_legacy_split_test.exs` | a security merge against a split that carries an import hash | 2 | Both cases stand; the line that reads the rendered guard facts goes to the controller test. |
| `portfolixir/lifecycle/security_merge_reimport_test.exs` | re-importing an old export after a security merge | 3 | One case over identity choice by collapse, each world merged once, every re-import assertion on it; the two chain cases in their own describe. |
| `portfolixir/lifecycle_test.exs` | merge records, retired hashes, merged_from, merged_into | 9 | Eight cases stand; a table for manifest_summary/1 over built manifests with the deleted reasons. Without the TRUNCATE cases it runs async. |
| `portfolixir/lock_race/account_identity_lock_test.exs` (new) | the portfolio's identity lock, held by name writes and merges | 3 | Three races on the scratch database through LockRace: two name writes, a rename and a move, a merge and an import; each asserts the second writer waited. |
| `portfolixir/lock_race/dry_run_delete_test.exs` | a dry-run delete beside another writer | 2 | Case 80 asserts the effect, one snapshot across both reads while another writer commits, instead of the isolation level's name; case 109 stands. |
| `portfolixir/lock_race/harness_test.exs` | LockRace's own failure answers | 5 | Table of races that must fail, named by cause with its message: no wait, raise, early end, step limit (250 ms instead of 1,000). Singles: deadlock, passes, no connection, predicates. |
| `portfolixir/lock_race/news_feed_rebind_order_test.exs` | re-binding a news feed beside a merge | 2 | Table over who holds first for the two races at 83 and 104; case 124 stands. |
| `portfolixir/lock_race/news_fetch_merge_order_test.exs` | a news fetch beside a merge, a delete, a re-bind or another fetch | 10 | Tables: fetch then merge and merge then fetch, by whose feed; category delete by own or parent category. Seven single races from the attack file. |
| `portfolixir/lock_race/news_agent_writes_test.exs` (new) | an agent's assignment and consumer writes beside another writer | 4 | Four single races: assignment then merge, merge then assignment of a moved item, the scope stamp after a wait, the last digest consumer slot. |
| `portfolixir/lock_race/news_recluster_merge_order_test.exs` | reclustering and retention beside a merge or a delete | 9 | Nine single races, each its own pair of writers. The re-bind case (287) is sharpened so that the old two-category lock order fails it. |
| `portfolixir/lock_race/security_merge_split_test.exs` | a split booked or deleted beside a security merge | 5 | The five races stand; the two sequential cases go, one repeated by the race at 135, one a row of the domain's split-event table. |
| `portfolixir/lock_race/settings_first_write_test.exs` | two first writes of one setting | 1 | One table named by stored key: default view, news window, news similarity, crash benchmark; each row races two setters and reads the chained before and after. |
| `portfolixir/review_seed_test.exs` | the shapes the review seed carries | 14 | The seed runs twice in setup_all under one module-long sandbox owner. One case compares quotes, counts, plans and benchmark after the second run. Twelve cases read. The negative-tax case rolls its own portfolio back. |
| `portfolixir_web/controllers/api/v1/cash_merge_controller_test.exs` | cash account merge routes | 5 | Preview, apply with retry, refusal codes, unstorable anchor, and one collapse whose third accounts, positions and view flows answer as strings. |
| `portfolixir_web/controllers/api/v1/depot_merge_controller_test.exs` | depot merge routes | 4 | Preview with every phrase of its bases, apply with retry, refusal codes, and one collapse with removed flow, third depots and rounding as strings. |
| `portfolixir_web/controllers/api/v1/merges_controller_test.exs` | GET /api/v1/merges | 2 | One list with a cash and a depot merge, newest first, summary present; one case for the limit. |
| `portfolixir_web/controllers/api/v1/security_merge_controller_test.exs` | security merge routes | 8 | Preview, apply, refusal codes, merged_into chain, splits as strings, invalid source ISIN with a planted text, both sentences that must not carry a stored ISIN, the realized gains before and after with their basis. |
| `portfolixir_web/controllers/api_v1_named_principals_test.exs` | the token's name on journal entries and merge records | 2 | One case for a plain write, one for a merge sent with a false label header, which also shows that the request cannot set the name. |
| `portfolixir_web/live/accounts_merge_live_test.exs` | merging accounts on the portfolios page | 12 | Step 1, preview with choice against the API (registered parity), confirm, changed plan, back, one German walk, depot preview and confirm, third depot, bucket refusal with recheck, flows with FIFO, same-named accounts. Async once the constraint swap is gone. |
| `portfolixir_web/live/accounts_merge_records_live_test.exs` | the merge records on the portfolios page | 4 | List with its links, survivor's date, deleted target, link that opens an entry with its focus attribute. Async. |
| `portfolixir_web/live/securities_merge_live_test.exs` | merging securities on the securities page | 12 | Search, preview with both choices against the API (registered parity), pair amounts, confirm with lineage, refusal and the other way, changed plan, delete dialog's offer, one German walk, FIFO section against the API. Async once the constraint swap is gone. |
| `portfolixir_web/live/portfolio_accounts/merge_preview_test.exs` (new) | PortfolioAccounts.MergePreview | 4 | step/1 over built previews and guards: refusal table named by code, English and German; what a collapse changes elsewhere; positions with rounding; flow rows. No merge and no legacy row stored. |
| `portfolixir_web/live/portfolio_accounts/merge_records_test.exs` (new) | PortfolioAccounts.MergeRecords | 4 | Tables over built summaries: lines/2, section/1 with a cut list and a missing focus, result_phrase/2. One case that every manifest path has a label. |
| `portfolixir_web/live/securities/merge_preview_test.exs` (new) | Securities.MergePreview | 5 | step/1 over built previews: refusal table named by code, English and German; settings and master-data rows; counts with halvings; FIFO unchanged or unavailable. result_message/2 as a table. |
| `browser/merge_dialogs_test.exs` (new) | layout and focus of the merge preview and the merge records | 2 | Two walks in place of reading the stylesheet and hook source: a linked entry stands below the top bar with focus; a long reason wraps inside its cell. |

Unchanged (13): `portfolixir/catalog/benchmark_security_test.exs`, `portfolixir/lifecycle/cash_merge_legacy_anchor_test.exs`, `portfolixir/lifecycle/delete_lock_cycle_test.exs`, `portfolixir/lifecycle/freeze_test.exs`, `portfolixir/lifecycle/merge_identity_check_test.exs`, `portfolixir/lifecycle/merge_race_test.exs`, `portfolixir/lock_race/dashboard_starters_race_test.exs`, `portfolixir/lock_race/news_matcher_order_test.exs`, `portfolixir/lock_race/news_merge_third_path_test.exs`, `portfolixir/lock_race/same_currency_test.exs`, `portfolixir/lock_race/security_delete_candidates_order_test.exs`, `portfolixir_web/controllers/api/v1/merge_identity_check_controller_test.exs`, `portfolixir_web/transactions/booking_delete_dialog_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/catalog/provider_currency_attack_test.exs` | `portfolixir/catalog/provider_currency_test.exs`, `portfolixir/catalog/data_quality_currency_mismatch_test.exs`, `portfolixir/lifecycle/security_merge_identity_test.exs` |
| `portfolixir/journal/delete_after_null_test.exs` | `portfolixir/journal/ledger_journal_test.exs`, `portfolixir/journal/journal_test.exs`, `portfolixir/lifecycle/delete_test.exs` |
| `portfolixir/journal/portfolios_journal_test.exs` | `portfolixir/journal/journal_test.exs`, `portfolixir/journal/append_only_test.exs` |
| `portfolixir/lifecycle/merge_flow_timeout_test.exs` | `portfolixir/lifecycle/merge_flow_test.exs` |
| `portfolixir/lifecycle/merge_locking_test.exs` | `portfolixir/lifecycle/merge_flow_test.exs`, `portfolixir/lock_race/account_identity_lock_test.exs` |
| `portfolixir/lifecycle/security_merge_chain_test.exs` | `portfolixir/lifecycle/security_merge_reimport_test.exs` |
| `portfolixir/lifecycle/security_merge_halving_test.exs` | `portfolixir/lifecycle/security_merge_carry_test.exs` |
| `portfolixir/lifecycle/security_merge_news_test.exs` | `portfolixir/lifecycle/security_merge_carry_test.exs` |
| `portfolixir/lock_race/crash_benchmark_test.exs` | `portfolixir/lock_race/settings_first_write_test.exs` |
| `portfolixir/lock_race/news_fetch_attack_test.exs` | `portfolixir/lock_race/news_fetch_merge_order_test.exs` |
| `portfolixir/lock_race/news_n34_attack_test.exs` | `portfolixir/lock_race/news_agent_writes_test.exs` |
| `portfolixir/lock_race/news_recluster_attack_test.exs` | `portfolixir/lock_race/news_recluster_merge_order_test.exs`, `portfolixir/lock_race/news_agent_writes_test.exs` |
| `portfolixir/news/delete_security_test.exs` | `portfolixir/lifecycle/delete_test.exs` |
| `portfolixir/news/retier_attack_test.exs` | `portfolixir/news/retier_test.exs`, `portfolixir/news/retention_test.exs`, `portfolixir/lock_race/news_retier_order_test.exs` |
| `portfolixir/portfolios/performance/movers_attack_test.exs` | `portfolixir/portfolios/performance/movers_test.exs`, `portfolixir/portfolios/performance/window_return_test.exs`, `portfolixir/portfolios/performance/contribution_test.exs`, `portfolixir/ledger/held_securities_test.exs` |
| `portfolixir_web/controllers/api/v1/merge_fifo_restatement_test.exs` | `portfolixir_web/controllers/api/v1/security_merge_controller_test.exs`, `portfolixir/lifecycle/merge_fifo_test.exs`, `portfolixir/lifecycle/depot_merge_test.exs`, `portfolixir_web/live/accounts_merge_live_test.exs`, `portfolixir_web/live/securities_merge_live_test.exs`, `portfolixir_web/live/securities/merge_preview_test.exs` |
| `portfolixir_web/controllers/api/v1/security_merge_identifier_messages_test.exs` | `portfolixir_web/controllers/api/v1/security_merge_controller_test.exs`, `portfolixir/lifecycle/security_merge_identity_test.exs` |
| `portfolixir_web/live/merge_records_phrase_test.exs` | `portfolixir_web/live/portfolio_accounts/merge_records_test.exs`, `portfolixir_web/live/securities/merge_preview_test.exs` |

### Steps

1. **Review seed: run the seed twice once per module and let the cases read it.** 1 files, 14 to 14 cases, 25 s saved, risk low. First: One module-long shared sandbox owner in setup_all, as the browser tests hold theirs; the second-run case compares every count and quote the cases compare today; the negative-tax case (318) rolls back its own writes.
   - *Skeptic:* Leave DataCase: ExUnit.Case with DataCase.setup_sandbox/1 called from setup_all. Seed once there and keep its output for the byte-order case (598); the second-run case runs the second seed itself, inside a transaction it rolls back. The saving is the same.
2. **Movers: dissolve the attack file; the timing case becomes a query count.** 5 files, 20 to 1 cases, 6.2 s saved, risk low. First: Rows in the present tables: reverse split and split on the start day and missing first rate (window_return); buy-back and baseline day (contribution); one security in two depots (held_securities); start days, limits, ties and stale closes (movers).
   - *Skeptic:* Add both split rows to contribution_test.exs and give the umlaut pair in movers_test.exs:593 its own quantity and price before the attack file goes.
3. **Support module for merge worlds, fingerprint and journal marks.** 6 files, 116 to 116 cases, 0 s saved, risk low.
4. **Component files for both merge previews and the merge records.** 4 files, 24 to 14 cases, 2.3 s saved, risk medium. First: Each refusal sentence as a named row over a built guard, English and German, seen to fail with a changed sentence; one page refusal per dialog stays; the two browser walks pass before the stylesheet reads go.
   - *Skeptic:* Render MergePreview.step/1 over the answer of the real Lifecycle.preview_* call in a small domain world, still without a page. Build by hand only the two legacy guards that need the constraint swap, and take their maps from one support function that the domain tests compare with the real guard.
5. **Merge pages: one case per walk, then async.** 3 files, 38 to 27 cases, 1.2 s saved, risk low. First: The rows of test/invariants/page_figures_have_a_twin_test.exs name the merged parity cases in the same commit; the constraint swaps left with the component step.
   - *Skeptic:* First give each bucket and view a name of its own (base name plus a unique integer, as bucket_name/1 in depot_merge_test.exs) and build the expected flow rows from the variable; only then set async.
6. **Cash and depot merge: one shape, edits and refusals as tables.** 6 files, 67 to 41 cases, 2.2 s saved, risk medium. First: In the domain: the collapsed sale before a split, the third depots of a chain and across a split; buckets_phrase/1 in merge_flow_test; the equal-name row in account_names. Cash keeps its own edits table, since its row fingerprint is separate code.
   - *Skeptic:* Correct the note: one boundary-flow table per kind, by the straddling booking (transfer, buy), with expected change, valuation and the view's flow before and after. Name it in the depot shape.
7. **Security merge: guards as tables with one fingerprint per row.** 4 files, 31 to 18 cases, 1.7 s saved, risk medium. First: Rows for the split the source lacks, the two quote edits and the booking dated ahead.
   - *Skeptic:* Add the line for an unknown source beside the unknown target.
8. **Scratch-database races: harness table with a shorter step limit, attack files dissolved.** 13 files, 54 to 41 cases, 1.8 s saved, risk low. First: The lock predicates and the news feed builders in the support module; the re-bind race (287) shown to fail on the old lock order.
   - *Skeptic:* Name the rows by the security the feed is re-bound to (the target, a third one). Shorten the limit only in the row that must run into it.
9. **Realized gains of a merge: domain table for MergeFifo, one case per route and page.** 5 files, 10 to 5 cases, 1.3 s saved, risk low. First: merge_fifo_test.exs with all four rows and the unavailable count; the component file of the security preview; the basis phrases asserted in the controller case.
10. **Re-import after a merge: one merge per choice.** 4 files, 10 to 6 cases, 1.1 s saved, risk medium. First: Every variant's failure names choice, collapse value and file; the import helpers in one support module.
11. **Security merge: carried rows and identity as two files, provider currency under its own name.** 8 files, 33 to 27 cases, 0.5 s saved, risk low. First: Rows for both unstorable dates and for the imported WKN that stays out of the sentence; the two data-quality rows in their file.
12. **Merge routes: refusals and strings only.** 7 files, 28 to 21 cases, 0.3 s saved, risk low. First: The manifest_summary/1 table with both deletion reasons in lifecycle_test; the planted ISIN text in the 409 case before the messages file goes.
13. **News re-rating: attack file into the domain and race files.** 4 files, 25 to 14 cases, 0.4 s saved, risk low. First: One table of domains a row covers, with look-alikes, case and dots, a www row and punycode; the retention row; agreement with the news unit, which owns the three receiving files.
   - *Skeptic:* Per row: rate, then block; compare items_rerated and items_removed with the number of covered names and each stored tier with Sources.lookup.
14. **Names, delete, backfill, merge flow, crash benchmark: small tables.** 8 files, 48 to 41 cases, 0.3 s saved, risk low. First: The choice table over MergeFlow's three functions before the merges rely on it.
15. **Journal: one table per question; lifecycle_test async.** 7 files, 44 to 20 cases, 0.15 s saved, risk low. First: Null after-image rows in ledger_journal and delete_test; the before-image of the bulk asset class in journal_test.
   - *Skeptic:* Match the message 'requires a journal actor' per row, run each row in its own transaction or savepoint, and wrap the journaled write and the bare write of the last row in one Repo.transaction.

### Helpers that exist in copies

- merge worlds: cash!, depot!, security!, buy!, transfer!, worked_example!, touch!, create!: 15 copies, to `support/fixtures/merge_worlds.ex (new), built on Portfolixir.WorldFixtures`.
- fingerprint/0 over every table a merge touches: 5 copies, to `support/fixtures/merge_worlds.ex (new)`.
- journal_mark/0 and entries_since/1: 10 copies, to `support/fixtures/merge_worlds.ex (new)`.
- failed/1 and held_or_retired/0: 4 copies, to `support/fixtures/merge_worlds.ex (new)`.
- re-import helpers: parse!, num, assert_created_nothing: 4 copies, to `support/merge_reimport.ex (new)`.
- legacy_anchor! and legacy_split!, a row stored past its constraint: 4 copies, to `support/legacy_hash_rows.ex (new); the two page copies go once their cases read a built guard`.
- lock predicates: securities_lock?, item_lock?, feed_lock?, items_write?: 11 copies, to `support/lock_race.ex`.
- feed! and watched! for news races: 12 copies, to `support/news (the news fixtures module)`.
- split!: 4 copies, to `support/fixtures`.
- capture_queries, the queries one call runs: 2 copies, to `support/data_case.ex; the movers query count uses it too`.
- bare! and merge!, two equal securities merged: 2 copies, to `support/fixtures/merge_worlds.ex (new)`.

## Imports domain

57 files, 616 cases today; 39 files, 289 cases in the target (291 after the skeptic's additions). Estimated change of test time: -37 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/catalog/security_asset_class_inference_test.exs` | asset class read from a security's name, ticker and logo | 4 | One table of name and ticker to class on the changeset, each row named; no name; class kept on rename; one table of stored fields to effective class. |
| `portfolixir/derived/refresher_test.exs` | Derived.Refresher | 10 | 143 dropped; 284 suspends the refresher, bumps through the queue, resumes; 65 waits a short drain; 181's write stream stops at the first refresh. |
| `portfolixir/docs_test.exs` | statements of the handbook, API contract and design records | 15 | Each page read and folded once in setup_all; one table per subject with rows page, section, sentence, each failure naming all three; one route and tool set comparison; 955, 2244 and 3693 stay single. |
| `portfolixir/deployment_docs_test.exs` (new) | deployment, backup, login and database-role documentation | 4 | Four tables of page, section, sentence: backup, restore and secrets; login, proxy and tokens; heap cap; the two database roles. |
| `portfolixir/fx/history_backfill_test.exs` | FX history backfill | 12 | 154 with 288, 201 with 230 as one setup each; 143 dropped; 800 leaves for ledger/settlement_backfill_test; the other ten stay. |
| `portfolixir/fx/history_gaps_test.exs` | gaps in the stored FX history | 4 | Two tables of stored days to named gaps (59, 95); 195 and 219 stay single. |
| `portfolixir/imports/applier_test.exs` | Applier: what an import books, creates and reports | 17 | One import of the sample asserts 119, 150, 356; 474+557, 662+730+774, 1083+1120 share one apply; 392 takes the spike's depot and mapping names; coupon table by format; linear result measured in reductions. |
| `portfolixir/imports/applier_mapping_test.exs` | refused import mappings | 4 | applier_test 423 becomes a row of 52's table and also asserts the created portfolio is gone; 91, 118, 146 stay. |
| `portfolixir/imports/applier_security_ladder_test.exs` | security identity and approval in an apply | 18 | Tables: undecided by cause (136), refused mappings (199), same-day twins by kind (418), alias rows (isin 153), hash 247; 456 first books a clean row, then aborts; approval cases stand together. |
| `portfolixir/imports/applier_settlement_test.exs` | settlement legs and currencies of an apply | 5 | Table of entry and stored rate to three legs (83); table of refused entries to field error, stored count and dry-run counts (285, 351, 883); 156, 391 and the transfer stay. |
| `portfolixir/imports/cash_correction_test.exs` | cash correction on re-import (ADR-0053) | 25 | Listing and confirming one import become one case per file (214+586, 244+645, 271+683, 311+740); nothing-listed table (546+784); refused-booking table by rule and stored reading (941, 1047, 1152). |
| `portfolixir/imports/companion_hash_test.exs` | import hash of a split-off tax refund | 8 | 143 and 272 as one table: sale kept or deleted, refund stored under either hash; rows named. |
| `portfolixir/imports/reimport_older_readings_test.exs` (new) | re-import of rows stored under an older reading | 6 | Table by file and stored reading: unchanged drop is all hash hits; the same table for a drifted drop is all economics; coupon table; two collapsed coupons; the two older hashes. |
| `portfolixir/imports/refused_row_booked_test.exs` | refused row whose booking is already stored | 3 | Table by file: stored here says already imported, elsewhere keeps its remedy (377, 520); retired by a merge (462); found by figures (116). |
| `portfolixir/imports/reimport_contract_test.exs` | what a re-import skips, counts and creates | 14 | 307 and 347 as one import with both transfers; 391 and 408 as one table by format; 462 dropped; 762 leaves for a real lock race; the mapped count case joins 493. |
| `portfolixir/imports/former_names_reimport_test.exs` | re-import through former account names | 8 | 486 goes to its twin in lifecycle/former_names_backfill_test; the other eight stay and share one stored history in setup. |
| `portfolixir/imports/held_back_reimport_test.exs` | rows held back because another portfolio has them | 5 | 136, 259 and 349 are one confirm with all its outcomes; 320 and 369 a two-row table by what the catalog no longer knows. |
| `portfolixir/imports/golden_master_test.exs` | exact figures of the sample exports | 3 | One import per sample file asserts cash, positions, names and valuation together: JSON, CSV, CSV transfers. |
| `portfolixir/imports/import_bench_file_test.exs` | the synthetic bench file helper | 1 | Same case with only as many generated rows as cover every row kind, instead of 240. |
| `portfolixir/imports/csv_hash_pin_test.exs` | content hashes that stored rows were booked under | 3 | One labelled table of file to digests (142, 149, 167, 183, 199), each also asserting no row error; 382 and 454 stay. |
| `portfolixir/imports/import_hash_test.exs` | ImportHash | 4 | 114 and 149 as one table of fallback inputs; 70, 75, 93 stay. |
| `portfolixir/imports/negative_tax_booking_test.exs` | booking of rows with a negative tax | 3 | 272 and 315 become one apply proving a refused row stays out while the rest books; 154 goes to csv_parser_test 240. |
| `portfolixir/imports/decimals_test.exs` | Decimals parsing | 5 | Table of German text to value or error (54), table for parse/1 (189); 152, 177, 224 stay; six single-value cases become covered rows. |
| `portfolixir/imports/portfolio_performance/csv_parser_test.exs` | CsvParser | 18 | One table per column or rule, rows naming cell and expected value or message, German messages included: kinds, amounts, Gesamtpreis, refunds, transfers, dates and times, number notation. |
| `portfolixir/imports/portfolio_performance/json_parser_test.exs` | JsonParser | 19 | Tables by field: types, amounts, units, times, missing security, negative cash, ticker, spaced names; one table holds every German message. |
| `portfolixir/imports/parser_robustness_test.exs` | hostile and oversized import files | 8 | Cap table (111, 248, 290) passes a small cap as a parse option and asserts the default separately; malformed-shape table (87, 136, 389); 177 with 367. |
| `portfolixir/imports/portfolio_performance_test.exs` | PortfolioPerformance format dispatch | 4 | Tables of body to chosen parser (20), refused body to error (67) and encoding (133, 178); 210 stays; 88 dropped. |
| `portfolixir/imports/preview_amounts_test.exs` | amounts the preview states | 6 | 148 and 188 as one table over set-balance anchor and row date, with the named cause. |
| `portfolixir/imports/preview_store_test.exs` | PreviewStore | 9 | 26, 44, 60, 135 dropped as steps of the remaining cases; 67 reads the store through its own functions instead of the clock. |
| `portfolixir/imports/preview_test.exs` | Preview counting functions | 3 | 61 and 87 merged; the three functions have no caller in lib/, so a later change may remove them with this file. |
| `portfolixir/imports/reimport_preservation_test.exs` | plan, targets and assignments survive a re-import | 3 | Identical re-import (70); mutated re-import with all snapshots (296 with survival 66); survival 291 beside them. One copy of the snapshot helpers. |
| `portfolixir/imports/security_resolver_test.exs` | SecurityResolver ladder and configuration at risk | 12 | In-memory tables per tier: catalog, row, expected resolution (81, 154, 210, 338, 801); scope table (739) gains six leftovers at half coverage and a targets-only row; invisible characters are resolver rows. |
| `portfolixir/imports/unseen_name_probe_test.exs` | unknown names in an import file | 8 | One stored history with a table of variant files to unknown names (65, 80, 116, 426); empty-history table (103, 138); dry run with and without a new row (233, 276). |
| `portfolixir/lock_race/default_portfolio_test.exs` | race on the default portfolio | 2 | Both cases share one migrated scratch database, emptied between them. |
| `portfolixir/lock_race/isin_write_lock_test.exs` | races on the ISIN write lock | 5 | Its four races stay; sprint16_test 96 joins them, because it races the same lock. |
| `portfolixir/lock_race/preview_dry_run_test.exs` | dry run beside concurrent writers | 6 | 102 and 182 merged; the merged case also asserts that the dry run counts the new rows. |
| `portfolixir/lock_race/account_identity_lock_test.exs` (new) | races on the account-identity lock | 2 | An import against a rename on real connections, once on the auto path (sprint16 55), once mapped (reimport_contract 762 rewritten). |

Unchanged (2): `portfolixir/imports/idempotency_property_test.exs`, `portfolixir/lock_race/import_hash_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/imports/applier_isin_ladder_test.exs` | `portfolixir/imports/applier_security_ladder_test.exs`, `portfolixir/imports/security_resolver_test.exs` |
| `portfolixir/imports/applier_result_order_test.exs` | `portfolixir/imports/applier_test.exs` |
| `portfolixir/imports/coupon_import_test.exs` | `portfolixir/imports/applier_test.exs` |
| `portfolixir/imports/coupon_reimport_test.exs` | `portfolixir/imports/reimport_older_readings_test.exs` |
| `portfolixir/imports/cross_currency_transfer_import_test.exs` | `portfolixir/imports/applier_settlement_test.exs` |
| `portfolixir/imports/csv_gesamtpreis_reimport_test.exs` | `portfolixir/imports/reimport_older_readings_test.exs` |
| `portfolixir/imports/csv_number_notation_test.exs` | `portfolixir/imports/portfolio_performance/csv_parser_test.exs` |
| `portfolixir/imports/csv_time_refusal_test.exs` | `portfolixir/imports/portfolio_performance/csv_parser_test.exs` |
| `portfolixir/imports/import_hash_reimport_test.exs` | `portfolixir/imports/reimport_older_readings_test.exs`, `portfolixir/imports/security_resolver_test.exs`, `portfolixir/imports/applier_security_ladder_test.exs` |
| `portfolixir/imports/json_row_refusals_test.exs` | `portfolixir/imports/portfolio_performance/json_parser_test.exs` |
| `portfolixir/imports/negative_tax_reimport_test.exs` | `portfolixir/imports/reimport_older_readings_test.exs`, `portfolixir/imports/refused_row_booked_test.exs` |
| `portfolixir/imports/preview_simulates_creations_test.exs` | `portfolixir/imports/applier_security_ladder_test.exs` |
| `portfolixir/imports/refused_ticker_test.exs` | `portfolixir/imports/portfolio_performance/json_parser_test.exs` |
| `portfolixir/imports/reimport_counts_mapping_test.exs` | `portfolixir/imports/reimport_contract_test.exs` |
| `portfolixir/imports/reimport_survival_test.exs` | `portfolixir/imports/reimport_preservation_test.exs`, `portfolixir/imports/security_resolver_test.exs`, `portfolixir/imports/applier_security_ladder_test.exs` |
| `portfolixir/imports/stated_cash_import_boundary_test.exs` | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir/input/default_ignorable_characters_test.exs` | `portfolixir/imports/security_resolver_test.exs`, `portfolixir/imports/applier_security_ladder_test.exs` |
| `portfolixir/lock_race/sprint16_test.exs` | `portfolixir/lock_race/account_identity_lock_test.exs`, `portfolixir/lock_race/isin_write_lock_test.exs`, `portfolixir/lock_race/security_delete_candidates_order_test.exs` |
| `portfolixir/portfolios/valuation_bond_characterization_test.exs` | `portfolixir/portfolios/bonds_test.exs` |
| `portfolixir/portfolios/view_additivity_spike_test.exs` | `portfolixir/portfolios/view_valuation_test.exs`, `portfolixir/buckets/portfolio_seed_test.exs`, `portfolixir/imports/applier_test.exs` |
| `portfolixir_web/controllers/api/v1/rename_reimport_test.exs` | `portfolixir/imports/reimport_contract_test.exs`, `portfolixir/imports/former_names_reimport_test.exs` |

### Steps

1. **Docs tests read and fold each page once.** 2 files, 93 to 93 cases, 22 s saved, risk low.
2. **Row cap passed as a parse option in the cap cases.** 4 files, 14 to 12 cases, 4.9 s saved, risk low. First: A max_rows parse option, its test failing first; one case still asserts that the configured default applies.
3. **Tests stop waiting: refresher, result order, scratch databases, bench file.** 5 files, 23 to 21 cases, 5.8 s saved, risk low. First: preview_dry_run_test:102 also asserts that the dry run counts the new rows, before 182 goes.
4. **Docs statements into tables by subject, deployment docs apart.** 5 files, 93 to 25 cases, 1 s saved, risk low. First: The table helper names page, section and sentence of every failing row and reports all of them.
   - *Skeptic:* Give the table helper a second kind of row, a sentence that must be gone, and carry every present refute over as one before its case goes. Add docs_site_test.exs to the targets with one case that compares the accent tokens of docs/styles.css with app.css and checks the dark theme and the layout link.
5. **CSV parser rules as tables in one file.** 5 files, 86 to 29 cases, 0.2 s saved, risk low. First: decimals_test:119 and csv_hash_pin_test:382 stand before csv_number_notation:89 and csv_parser:93 go.
6. **JSON parser rules and asset classes as tables.** 4 files, 74 to 23 cases, 0.5 s saved, risk low. First: The table of German messages, holding every German row the merged cases asserted.
7. **Resolver tables in memory, invisible characters as rows.** 5 files, 43 to 13 cases, 0.4 s saved, risk low. First: A scope row with six leftovers at half coverage and a targets-only row; identifier_shape_test:97 cites api_v1_invisible_text_test:109.
8. **Small tables: decimals, dispatch, preview, store, hashes.** 6 files, 60 to 28 cases, 0.1 s saved, risk low. First: json_parser_test:633 stands before portfolio_performance_test:88 goes.
   - *Skeptic:* Correct the shape: a currency table (entry or value to message or nil), a credit-refusal table with the columns fresh, stored and listed message and rule, and single lines for the delivery through refund_refusal/2 and for the debit. Give the dispatch table a filename column.
9. **Import support module and one file for older stored readings.** 7 files, 18 to 9 cases, 0.3 s saved, risk medium. First: The support module; each table row seen failing with its reading rule removed; test paths in ADR-0029 and ADR-0053 (K19, K23) updated.
10. **Cash correction: list and confirm of one import in one case.** 2 files, 41 to 33 cases, 0.3 s saved, risk medium.
11. **Security ladder gathers the apply's identity and approval cases.** 7 files, 29 to 18 cases, 0.2 s saved, risk medium. First: 456 books a clean row before the diverged one, so the abort is shown to roll it back.
12. **Applier, mapping and settlement share their imports.** 9 files, 44 to 27 cases, 0.4 s saved, risk medium. First: applier_test:392 asserts depot names and mapping names, before the spike's 282 goes.
13. **Re-import contract, preservation and former names, one file each.** 7 files, 33 to 26 cases, 0.3 s saved, risk medium. First: The comment at mcp-server/src/tools.ts:2864 names the file that stays.
14. **Races by lock; FX, bond and view spikes to their subjects.** 13 files, 36 to 26 cases, 0.4 s saved, risk medium. First: view_valuation_test:78 and portfolio_seed_test:354 gain the spike's equalities; the new race is seen failing with the lock order undone.
15. **Held-back, golden master, unseen names and amounts merged; import files async.** 4 files, 35 to 22 cases, 0.3 s saved, risk medium. First: Every file gets ISINs of its own, since equal ones wait on each other; then async: true, file by file.
   - *Skeptic:* Let the support module's fixture reader replace the ISINs per calling file, with csv_hash_pin_test reading the raw file, and land that before the first async: true. Otherwise leave the files that share a fixture sync. applier_test.exs stays async: false in any case: it puts the quote-sync and logo-discovery environment and a global test pid.

### Helpers that exist in copies

- Synthetic PP export builder: JSON rows, num/1, parse!/preview!, deposit/buy/interest/transfer, isin/2 with check digit: 12 copies, to `support/import_fixtures.ex`.
- Import target and mapping: portfolio!, counts/0, fixture/1, prefilled create-everything mapping, legacy_cash!/legacy_depot!, named!: 7 copies, to `support/import_fixtures.ex`.
- Old reading of a booked file: old_reading/1, drifted/1, retire_as_merge!: 4 copies, to `support/import_fixtures.ex`.
- Store a row below the ledger, with the journal actor set for the transaction: 6 copies, to `support/import_fixtures.ex`.
- CSV header constant and csv/1: 5 copies, to `support/import_fixtures.ex`.
- Strategy snapshots: plan, targets, assignments: 2 copies, to `portfolixir/imports/reimport_preservation_test.exs`.
- USD/EUR hub-rate upsert: 5 copies, to `support`.
- Docs statement table: folded page read once, row assertion naming page, section and sentence: 3 copies, to `support/docs_handbook.ex`.

## Dashboard widgets

55 files, 353 cases today; 52 files, 221 cases in the target (221 after the skeptic's additions). Estimated change of test time: -146 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir_web/live/dashboard_test.exs` | The Overview at / | 7 | Wizard; wizard gone after one booking; localised Everything; table of pending placeholders; default view across total, note and movers; table of quiet lines with nothing to show; privacy mode over all widgets. |
| `portfolixir_web/live/dashboard_page_test.exs` | The dashboard page: template, order, scope, frame | 8 | Template read-only: what it withholds and the refused events as rows; Anpassen; root and unknown id; reading order; item view; own view before the address; address scope; busy grid. |
| `portfolixir_web/live/dashboard_course_tiles_test.exs` | Total value and return tiles at every size | 6 | Total at S, M, L against routes for 1Y and 3M; return at S and L; deposit leaves the course; XL bands; table of one-day and no-day periods; both tiles in privacy mode. |
| `portfolixir_web/live/dashboard_total_excluded_test.exs` | The note on what the total leaves out | 5 | One note with cash, unpriced and a last name ending in a stop; none when all valued; size table S, M, L; Wealth's other view with and without a note; twins by ISIN. |
| `portfolixir_web/live/dashboard_data_quality_test.exs` (new) | The data-quality widget (renamed from dq_held_first) | 7 | Table finding by locale: held and catalogue counts equal lists and API; equal counts one link; no open points; effect lines; two scales before stale; retired and benchmark; S against L wording. |
| `portfolixir_web/live/dashboard_drift_widgets_test.exs` (new) | Allocation-and-drift and off-target widgets (renamed from allocation_drift_l) | 8 | Bars, rows and second level against the route; no tree or plan; basis table by plan; both widgets count alike, 5 pp boundary as row; two portfolios; no or several plans; off-target list; all clear. |
| `portfolixir_web/live/dashboard_allocation_widgets_test.exs` | Summary line and allocation section | 8 | One world. Summary line; table, ring and controls in one mount; toggles and sort; stale target; currency tree; deleted tree; view link; no tree. Registry and starter rows go down. |
| `portfolixir_web/live/dashboard_anatomy_kinds_test.exs` | Every widget kind at its sizes on the review seed | 7 | setup_all loads the seed and draws one board per size once; seven cases read it: S figures, S markings, M companions, M lists, L heads, L bodies, footers. Failures collected per kind. |
| `portfolixir_web/live/dashboard_anatomy_test.exs` | The widget frame: head, footer, figure, row, bar | 5 | Head order; warning line; figure sizes; table of rows and bars, zero largest included; table of a positive, negative and zero change. |
| `portfolixir_web/live/dashboard_crash_chart_widget_test.exs` | The crash chart widget | 7 | Figures and washes against routes; overlapping, running, manual and early windows in one world; legend's newest four; Max; too few closes; thinning; one page case for period, pin and missing benchmark. |
| `portfolixir_web/live/dashboard_crashes_widget_test.exs` | The crash comparison on the page | 2 | One world with a manual window: figure, companions, rows and the held/catalogue switch against the routes; no benchmark. |
| `portfolixir_web/live/dashboard_rebounders_widget_test.exs` | The rebounders on the page | 3 | One window against the ranking; unanswered window draws no column, switch rereads; no benchmark keeps the switch. Column counts stand in the component table. |
| `portfolixir_web/live/dashboard_distance_widget_test.exs` | Distance to high on the page | 2 | Thirteen securities: L nine, XL eight, bars, rest and basis against the metrics route; the dashboard's view with ties by name and refused securities last. |
| `portfolixir_web/live/dashboard_edit_test.exs` | The edit mode | 13 | What edit mode offers, incl. Zeile switch; one walk over keys, drop, delete, focus, nothing written; last removal; add; undo; Done; reset with typed name; catalogue; stale save; 41st widget; edits on /. |
| `portfolixir_web/live/dashboard_rename_test.exs` | The name in edit mode | 3 | Done or Enter stores name and layout; refused names (long, blank) as rows with alert, focus, German sentence; stale save with and without a rename elsewhere. |
| `portfolixir_web/live/dashboard_full_size_test.exs` | The enlarged widget | 7 | Seven cases as now; the unknown items patch one mounted page; the height goes to the widths walk, that all rows are drawn stays. |
| `portfolixir_web/live/dashboard_holdings_widgets_test.exs` | Wealth's sections as widgets | 10 | Per kind one case against API and Wealth: cash accounts, key figures with bridge, ended period, contribution, contribution on a view, positions, data notes with twins, performance, its bands, two performance rows' ids. |
| `portfolixir_web/live/dashboard_lists_l_test.exs` | Movers and contribution lists at L | 3 | Movers' rows, order and rest line against the route; three positions; contribution's result, six amounts and bars. The half-row cost goes to the movers card. |
| `portfolixir_web/live/dashboard_period_test.exs` | The dashboard period and pins | 6 | Address and invalid value; table of tags per kind; pin stored, journaled, undone, for two kinds; refused pins; remembered period; a pick rereads followers, not the pinned. |
| `portfolixir_web/live/dashboard_period_menu_test.exs` | The period menu | 6 | One small S board. Menu, groups, footnote and pick; star; own period's life with typed German dates; refusals; full quick choice; deleted period. |
| `portfolixir_web/live/dashboard_saved_period_test.exs` | Own periods on a dashboard | 9 | Address; pin by reference per kind; deleted pin; unbegun pin; table of change from bar and from pin, sections included; delete; deleted elsewhere; quick choice twice. |
| `portfolixir_web/live/dashboard_prediction_widgets_test.exs` | Calibration and prediction list widgets | 6 | Calibration against the route by filter; list by filter; two lists, crafted events; none recorded; busy while reading; one mount for lead, label and empty marks. |
| `portfolixir_web/live/dashboard_read_cap_test.exs` | The cap on concurrent reads | 1 | One case as now with a dozen items instead of forty. |
| `portfolixir_web/live/dashboard_delete_test.exs` | Deleting a dashboard | 3 | Confirmed delete: menu, journal, no reseed, sentence, focus; gone elsewhere; changed since the dialog opened, with Cancel first. |
| `portfolixir_web/live/dashboard_section_failure_test.exs` | Failed reads per widget | 1 | One table kind, role, sentence; movers and sale review join with their clamped problem note. One set of renamed columns. |
| `portfolixir_web/live/dashboard_section_one_form_test.exs` | Section tables as rows | 2 | One seed load, table of starter, section, lead and pair names; one small allocation world for heads with controls and marked dashes. |
| `portfolixir_web/live/dashboard_snapshot_widgets_test.exs` | Snapshot tile, comparison and list | 5 | Comparison, list, switch and table cells against the series, both pages; view named; none yet; tile's return since; snapshot without a return. |
| `portfolixir_web/live/dashboard_starter_name_test.exs` | A starter's translated name | 2 | Unrenamed name on menu, title, widgets page and gallery in two languages; typed name compared with the shown one. |
| `portfolixir_web/live/dashboard_tax_widgets_test.exs` | Tax budget and statements widgets | 4 | Budget against the route and page; one switch walk for figures and kept choices of both kinds; two items; statements with signs and links. |
| `portfolixir_web/live/dashboard_trades_card_test.exs` | The sale review widget | 4 | On a board of its own: rows and texts in both locales against the route; none; missing rate with twins; query count unchanged by more sales. |
| `portfolixir_web/live/dashboard_upcoming_test.exs` | The due widget | 2 | S and M against the events route, unheld marked; table of one, two and twenty due with the "+n more" count. |
| `portfolixir_web/dashboard/edit_test.exs` (new) | PortfolixirWeb.Dashboard.Edit | 5 | Tables layout, step, layout after, sentence: moves, sizes, removal; reorder and reading order without holes; refusals; stale, rebase, reset; changed? after rebase. No page. |
| `portfolixir_web/dashboard/movers_card_test.exs` (new) | PortfolixirWeb.Dashboard.MoversCard | 8 | Literal reads: windows with dates and counts, basis line, privacy, empty and loading, German with switch, two views, rows drawn by count and marks, days at zero. |
| `portfolixir_web/dashboard/data_quality_findings_test.exs` (new) | The data-quality findings' wording | 2 | Table count to clause: held with the catalogue in parentheses, plural; first finding with its noun, later ones short. |
| `portfolixir_web/dashboard/widgets/allocation_drift_test.exs` (new) | Widgets.AllocationDrift | 2 | shares/1 with sums below and above 100 %; the block of deeper drifts absent without a second level and with one inside the threshold. |
| `portfolixir_web/dashboard/widgets/allocation_test.exs` (new) | Widgets.Allocation, the no-plan hint | 1 | Table tree kind by locale: sentence and link. |
| `portfolixir_web/dashboard/widgets/cash_accounts_test.exs` (new) | Widgets.CashAccounts | 2 | S names what its sum holds and counts the accounts; an unvalued account is marked in its row. |
| `portfolixir_web/dashboard/widgets/crashes_test.exs` (new) | Widgets.Crashes | 2 | Order and recovery by window kind, manual after detected on one day; states: one recovered window, none. |
| `portfolixir_web/dashboard/widgets/distance_to_high_test.exs` (new) | Widgets.DistanceToHigh | 3 | Reading order of cells and heads by size; deleted against empty view; no high and two currencies. |
| `portfolixir_web/dashboard/widgets/key_figures_test.exs` (new) | Widgets.KeyFigures | 3 | Cash quote named apart; bridge gap; colour by displayed percent at M and row, zero included. |
| `portfolixir_web/dashboard/widgets/performance_test.exs` (new) | Widgets.Performance, period and link | 1 | Table period to route span and wealth_href. |
| `portfolixir_web/dashboard/widgets/positions_test.exs` (new) | Widgets.Positions | 3 | Cells for loss and flat, WKN, currency; no-break space in a name; rows_class/1 by column count. |
| `portfolixir_web/dashboard/widgets/rebounders_test.exs` (new) | Widgets.Rebounders | 3 | Table of answered windows to columns and rows by size; repeated names and signs; view universe, no ended window, failed read. |
| `portfolixir_web/valuation_notes_test.exs` (new) | PortfolixirWeb.ValuationNotes | 3 | Plain valuation maps: groups and order in both locales, price without a rate included; six, seven and nine names; one security in two depots against twins. |
| `portfolixir_web/date_input_test.exs` (new) | PortfolixirWeb.DateInput | 1 | Table typed text to day in German and ISO; impossible days refused. |
| `portfolixir_web/live/delete_preview_dialog_test.exs` (new) | The delete preview dialog | 1 | Table starter, own, theme copy: subject, widget count, what stays, focus and journal line. |

Unchanged (6): `portfolixir_web/live/dashboard_cycle_widget_test.exs`, `portfolixir_web/live/dashboard_line_test.exs`, `portfolixir_web/live/dashboard_narrow_units_test.exs`, `portfolixir_web/live/dashboard_scope_gone_test.exs`, `portfolixir_web/live/dashboard_scope_gone_in_flight_test.exs`, `portfolixir_web/live/new_dashboard_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir_web/live/dashboard_allocation_drift_l_test.exs` | `portfolixir_web/dashboard/widgets/allocation_drift_test.exs`, `portfolixir_web/live/dashboard_drift_widgets_test.exs` |
| `portfolixir_web/live/dashboard_d4_widgets_test.exs` | `portfolixir_web/dashboard/widgets/performance_test.exs`, `portfolixir_web/live/dashboard_course_tiles_test.exs`, `portfolixir_web/live/dashboard_data_quality_test.exs`, `portfolixir_web/live/dashboard_drift_widgets_test.exs`, `portfolixir_web/live/dashboard_period_test.exs`, `portfolixir_web/live/dashboard_snapshot_widgets_test.exs`, `portfolixir_web/live/dashboard_test.exs`, `portfolixir_web/live/dashboard_total_excluded_test.exs` |
| `portfolixir_web/live/dashboard_dom_ids_test.exs` | `invariants/no_compact_form_test.exs`, `portfolixir_web/live/dashboard_holdings_widgets_test.exs` |
| `portfolixir_web/live/dashboard_dq_held_first_test.exs` | `portfolixir_web/live/dashboard_data_quality_test.exs` |
| `portfolixir_web/live/dashboard_drift_basis_test.exs` | `portfolixir_web/live/dashboard_drift_widgets_test.exs` |
| `portfolixir_web/live/dashboard_edit_arrange_test.exs` | `portfolixir_web/dashboard/edit_test.exs`, `portfolixir_web/live/dashboard_edit_test.exs` |
| `portfolixir_web/live/dashboard_edit_rebase_test.exs` | `portfolixir_web/dashboard/edit_test.exs` |
| `portfolixir_web/live/dashboard_index_edit_test.exs` | `portfolixir_web/live/dashboard_edit_test.exs` |
| `portfolixir_web/live/dashboard_m_companions_test.exs` | `portfolixir_web/live/dashboard_anatomy_kinds_test.exs` |
| `portfolixir_web/live/dashboard_movers_test.exs` | `portfolixir_web/dashboard/movers_card_test.exs`, `portfolixir_web/live/dashboard_section_failure_test.exs`, `portfolixir_web/live/dashboard_test.exs` |
| `portfolixir_web/live/dashboard_new_m_sizes_test.exs` | `portfolixir_web/live/dashboard_anatomy_kinds_test.exs` |
| `portfolixir_web/live/dashboard_own_scope_test.exs` | `portfolixir_web/live/dashboard_page_test.exs` |
| `portfolixir_web/live/dashboard_period_change_test.exs` | `portfolixir_web/live/dashboard_saved_period_test.exs` |
| `portfolixir_web/live/dashboard_row_size_test.exs` | `portfolixir_web/live/dashboard_edit_test.exs` |
| `portfolixir_web/live/dashboard_s_slots_test.exs` | `portfolixir_web/live/dashboard_anatomy_kinds_test.exs` |
| `portfolixir_web/live/dashboard_theme_kinds_test.exs` | `portfolixir_web/live/dashboard_crash_chart_widget_test.exs`, `portfolixir_web/live/dashboard_rebounders_widget_test.exs` |
| `portfolixir_web/live/dashboard_trades_card_cost_test.exs` | `portfolixir/portfolios/realized_gains_newest_test.exs`, `portfolixir_web/live/dashboard_trades_card_test.exs` |
| `portfolixir_web/live/dashboard_trades_card_failure_test.exs` | `portfolixir_web/live/dashboard_section_failure_test.exs` |
| `portfolixir_web/live/dashboard_twin_notes_test.exs` | `portfolixir_web/live/dashboard_total_excluded_test.exs`, `portfolixir_web/live/dashboard_trades_card_test.exs` |
| `portfolixir_web/live/dashboard_widget_figures_test.exs` | `portfolixir_web/live/dashboard_course_tiles_test.exs`, `portfolixir_web/live/dashboard_data_quality_test.exs`, `portfolixir_web/live/dashboard_drift_widgets_test.exs`, `portfolixir_web/live/dashboard_trades_card_test.exs`, `portfolixir_web/live/dashboard_upcoming_test.exs` |

### Steps

1. **One board per size on the review seed.** 6 files, 31 to 7 cases, 86 s saved, risk medium. First: A setup_all form of DataCase.setup_sandbox/1, proven on one board; cycle_widget_test:111 gains "no svg.price-chart"; widget_anatomy.js measures the headline's size per kind and size.
   - *Skeptic:* Let the setup_all form replace the per-test owner for its module, and read the API answers in setup_all beside the boards, or through that owner. Prove it on the M board, the one that needs answers, not on an S board. Put the cycle-plot line into 'L bodies' in the same commit as the drop. The named prerequisite 'cycle_widget_test:111 gains no svg.price-chart' is already met at :227.
2. **Section tables: one seed load, rows to the widgets' own cases.** 4 files, 11 to 5 cases, 16.4 s saved, risk medium. First: holdings_widgets:666 and :1014 assert the labelled pairs, risk_widgets:229 and :586 class, measured and line; a rows_class/1 table stands; section_rows.js covers heads with controls.
3. **Movers card as a component, one table of failed reads.** 5 files, 18 to 12 cases, 7.9 s saved, risk medium. First: movers_card_test.exs with its tables over literal reads; the two failure rows in section_failure.
4. **Read cap with a dozen items, full size with fewer mounts.** 3 files, 8 to 8 cases, 3.5 s saved, risk low. First: dashboard_widths.js measures the full form's height; the cap's case still exceeds four waiting reads.
5. **The edit steps as a table, one page file for the edit mode.** 8 files, 30 to 21 cases, 5 s saved, risk medium. First: dashboard/edit_test.exs with steps, reorder, refusals, rebase; edit:368 takes keys, Backspace, focus push and nothing written; dashboard_row.js keeps the Zeile's height.
6. **Holdings, distance and DOM ids: branches to component files.** 4 files, 26 to 20 cases, 3.2 s saved, risk low. First: The component files for cash accounts, key figures, positions and distance; the id checks on the pages no_compact_form_test:120 draws.
7. **The note under the total: wording on plain maps.** 7 files, 18 to 9 cases, 4 s saved, risk low. First: valuation_notes_test.exs; in valuation_test a retired unpriced position, and reserve and credit-line roles in the case at 308.
8. **Crash widgets: Crashes and Rebounders in files of their own.** 4 files, 25 to 17 cases, 2.8 s saved, risk low. First: crashes_test.exs and rebounders_test.exs, both in group :crash_benchmark.
   - *Skeptic:* Put the crash chart's page case (period, pin, missing benchmark) into dashboard_rebounders_widget_test, which is synchronous because it needs both locks, or into a file of group :dashboards; it chooses no benchmark, so either works. crash_chart_widget_test then stays a component file.
9. **Registry and starter rows go down to the domain.** 13 files, 43 to 26 cases, 2.4 s saved, risk low. First: Scope, exact routes and function as columns in widgets_test; layouts, titles and a renamed starter in starters_test; many gaps in snapshot_comparison_test; three filters with pressed chips in predictions_live_test:321.
10. **Data quality in one file, wording as a component table.** 5 files, 17 to 9 cases, 2.9 s saved, risk medium. First: dq_findings/1 callable (private in dashboard_live.ex now) and its component table.
11. **Periods: one change table, one small board for the menu.** 7 files, 28 to 22 cases, 3.8 s saved, risk low. First: date_input_test.exs; the unbegun and calendar keys as rows in widgets_test:419.
   - *Skeptic:* Create the board after the period wherever the period is seeded, turn the order round in the case from holdings:297, and keep the template mount for the menu cases that create a period in the dialog.
12. **The two drift widgets in one file.** 6 files, 18 to 10 cases, 2.5 s saved, risk low. First: default_classification/1 rows in classifications_test; allocation_drift_test.exs for shares and deeper rows.
13. **Sale review and due on small boards.** 7 files, 15 to 6 cases, 2.2 s saved, risk low. First: A sale converted at a stored rate in realized_gains_newest_test:130, which holds none now; the query-count helper usable from a page.
14. **Value and return tiles as one table by size.** 3 files, 16 to 7 cases, 1.9 s saved, risk low. First: performance_test.exs with the wealth_href/2 rows.
15. **Overview, dashboard page, delete dialog and frame.** 9 files, 30 to 23 cases, 1.3 s saved, risk low. First: change_figure callable (private in dashboard_live.ex now); delete_preview_dialog_test.exs.

### Helpers that exist in copies

- api/1 (GET with the test bearer token, decoded data): 25 copies, to `support/conn_case.ex`.
- text/1, doc/1 and open/2 (live, render_async, parse): 39 copies, to `support/dashboard_page.ex (new)`.
- dashboard!/1 storing {kind, size} items one under the other: 16 copies, to `support/dashboard_page.ex (new)`.
- seed/0: ACME, one buy, one quote: 14 copies, to `support/fixtures/world_fixtures.ex`.
- Alpha and Beta over 420 days: 2 copies, to `support/fixtures/world_fixtures.ex`.
- Steering tree with categories, assignments and plan: 7 copies, to `support/fixtures/world_fixtures.ex`.
- crash_world!/0 (benchmark index, holding, outsider): 2 copies, to `support/fixtures/world_fixtures.ex`.
- Two depots, the view on one of them and the starter's copy: 2 copies, to `support/fixtures/world_fixtures.ex`.
- german/1 or de_live/2 (page with the locale cookie): 11 copies, to `support/preference_cookie_helpers.ex`.
- Edit mode: @layout, open_editing/2, item keys, place and note reads: 6 copies, to `support/dashboard_page.ex (new)`.
- Row form: pairs/1, lead/1, dashes_marked!/2, heads_marked!/1: 2 copies, to `support/dashboard_page.ex (new)`.

## Securities domain

89 files, 531 cases today; 60 files, 322 cases in the target (323 after the skeptic's additions). Estimated change of test time: -11 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/catalog/quotes_test.exs` | Stored quotes: reads, both writers, manual summary | 14 | Tables: at-or-before, range, overwrite, manual stretches. Single: latest with its nil line, latest_two (uncalled in lib), idempotent upsert, protected manual row, refused batch, three journaled authored writes, range count, 10,923 rows once. |
| `portfolixir/catalog/quote_test.exs` | Quote changeset | 2 | One table of accepted and refused sources, each row named; one case for the required fields. |
| `invariants/quote_writers_test.exs` (new) | Who may write the quote table | 2 | One call-graph run holds the callers of both unjournaled writers and the source scan; one case proves the scan catches a write. Keeps the sweep tag. |
| `portfolixir/catalog/quotes_metrics_test.exs` | Price metrics attached to the securities list | 2 | Table: stored closes to latest, day change, 1M, 1Y, with sparse, empty and non-positive rows; one case for order, ids passed out of order. |
| `portfolixir/catalog/quotes_split_adjustment_test.exs` | Stored closes read split-adjusted | 7 | The seven cases at 59, 105, 177, 200, 214, 227 and 263, on one split world built once per case; factor variants stay with the pure rule. |
| `portfolixir/catalog/quote_adjustment_test.exs` | Pure split-adjustment rule | 10 | Tables per cause: basis by source and flag, factors around splits, series flags, price on its day, trade price, continuity verdicts. Single: every source declared, an undeclared one raises, a carried price, series labels. |
| `portfolixir/catalog/quote_enrichment_test.exs` | Background quote enrichment queue | 2 | The two queue cases: jobs run in order with a waiting one queued once, and simultaneous creates backfill one after another. |
| `portfolixir/catalog/quote_sync_test.exs` | Quote sync over the catalog | 9 | Tables: skip reasons, stored rows replaced or kept, feeds and retired rows asked or not, adapter readiness. Single: a failed fetch, a failed write, a refused, a kept and an unstorable currency. One chart stub. |
| `portfolixir/catalog/quote_sync/yahoo_test.exs` | Yahoo quote adapter | 6 | Tables: refused before any request, request path per security (reserved characters included), stated currency. Single: a chart answer with its currency, an empty result, an HTTP status. |
| `portfolixir/catalog/data_quality_test.exs` | Data-quality predicates of the catalog | 18 | One world and one table for the simple predicates; a staleness threshold table with an explicit today; one case per remaining predicate; one case pages, offsets and sorts a set after its rule. |
| `portfolixir/catalog/feeds_test.exs` | Known quote feeds | 3 | Codes with their options in one case; supported values as a table; labels as a table that also refuses a code printed as its slug. |
| `portfolixir/catalog/security_test.exs` (new) | Security changeset: identifiers, lengths, chain binding | 3 | Table: ticker and online id judged by changeset and predicate alike; table: 255 and 256 characters for name and feed URLs; one journaled walk binds, rebinds, clears and refuses a chain. |
| `portfolixir/catalog/identifier_aliases_test.exs` | ISIN changes and identifier aliases | 13 | Refusals as one table; one chain A to B to C to A; matching, note edits and removals once each. ISINs of its own, so the file can run async. |
| `portfolixir/catalog/isin_test.exs` | ISIN shape and check digit | 1 | One table of values, each judged by the catalog predicate and by the reconcile's. |
| `portfolixir/catalog/isin_write_lock_scope_test.exs` | Which writes hold the ISIN lock | 2 | The lock's scope inside a transaction, with the line that a rename takes no lock; one key per ISIN, taken in ascending order. The order between writers stays with the two lock races. |
| `portfolixir/catalog/logo_discovery_test.exs` | Background logo discovery | 4 | One scan over all kinds of candidate, read once the queue is drained, journaled as the logo job; a create starts a lookup; the two remaining queue cases. |
| `portfolixir/catalog/logo_lookup/companies_logo_test.exs` | companieslogo page reader | 3 | One table of pages with and without an og:image, one table of slugs, one case that falls back to the first word's page. |
| `portfolixir/catalog/logo_lookup/crypto_map_test.exs` | Coin symbol map | 1 | One table: ticker, pair suffix, name fallback, unknown coin, nothing given. |
| `portfolixir/catalog/logo_lookup/wikipedia_test.exs` | Wikipedia and Wikidata logo source | 6 | Table: page to image or none; table: search candidates accepted or refused; the Wikidata logo first; three hostile-answer cases, the cap asserted as exactly five. |
| `portfolixir/catalog/logo_lookup_test.exs` | Logo source chosen per security | 14 | Tables: Wikipedia title order, issuer names, skipped without a request, companieslogo fallback, query noise, background candidates. Single: the rest, with every failure as a value and a local storage failure. |
| `portfolixir/catalog/logo_store_test.exs` | Storing, replacing and removing one logo | 17 | Tables: refused bytes and types, refused addresses, races on a locked row. Single cases per behaviour. Logo storage and stub come from the support module; stays sync. |
| `portfolixir/catalog/logo_store_reconcile_test.exs` (new) | Logo files gone from disk: mark, repair, report | 14 | The second half of the 975-line file: one marking table, then a case per behaviour of the reconcile. The log-origin assertion names this file instead. |
| `portfolixir/catalog/security_fields_test.exs` | Securities list fields | 4 | The default columns, a table of values, a table of filters by operator, and one rewritten case: one offered and one withheld field, each by name. |
| `portfolixir/catalog/security_metrics_test.exs` | Metrics of one security from its stored quotes | 4 | Wiring only: a figure against the engine, the split basis, an unknown security, the SMA series ending on the sma figure. |
| `portfolixir/catalog/security_search/coin_gecko_test.exs` | CoinGecko search adapter | 4 | The three present cases and the type-confused answer, all through one JSON stub. |
| `portfolixir/catalog_test.exs` | Catalog context: create, update, list, resolve | 15 | Tables: inferred class, search terms with ticker and WKN, filters, dropped filters, sorts, conflicts by one key each. One case: every sort breaks ties by ascending id. No global state left, so async. |
| `portfolixir/derived/security_basis_test.exs` | Basis version of one security | 8 | One table: a write's record to the securities it reaches, widening rows included; one case per kind of write that bumps the version. |
| `portfolixir/engines/quote_plausibility_test.exs` | Quote against booking prices | 5 | The band table takes the two bookings of 68 as rows; the other four cases stay. |
| `portfolixir/journal/before_image_lock_test.exs` | Before-image read under the lock | 4 | Three cases stay; the unloaded-schema case asserts the journaled before-image instead of a step name. |
| `portfolixir/knowledge/free_text_legacy_test.exs` | Free text stored before the caps | 1 | The real migration runs on the seeded-upgrade database, instead of a copy of its rule in the test. |
| `portfolixir/knowledge/events_test.exs` | Security events context | 9 | Lifecycle, upcoming, unconfirmed and stale reads once each, held_only as wiring; the checked_at case from the future-dates file. Changeset rules leave for the event's own file. |
| `portfolixir/knowledge/security_event_test.exs` | Security event changeset | 7 | One refusal table naming the field; one source-link table with 2,048 accepted and 2,049 refused; spans, windows and confirmed as they stand; kinds walked over all nine. |
| `portfolixir/knowledge/thesis_state_test.exs` | Thesis state derived from the log | 4 | The derivation case also checks, by query telemetry, that only the current thesis's body is loaded. |
| `portfolixir/knowledge_test.exs` | Research log | 17 | Refusal table, source-link table, hygiene reads on one log; five marker cases and two future-date cases join. The ordering case gets two entries of one as_of. |
| `portfolixir/net/path_segment_test.exs` | One value as one path segment | 3 | Its three segment cases; the identifier rule moves to the security changeset. |
| `portfolixir/net/provider_parse_bounds_test.exs` | Provider answers parsed within a budget | 7 | One case per parser. The backfill case waits for the first run to end within the budget, not for the budget itself; the two guarded-parse cases are one table. |
| `portfolixir/tax/staleness_test.exs` | Stale tax statement hint | 4 | No warning with its stated basis, later bookings counted, the 90 and 91 day edge without a world, and no statement. Async. |
| `portfolixir_web/controllers/api/v1/quote_controller_test.exs` (new) | Quote routes of one security | 7 | Upsert stored as manual, table of refused batches (repeated date, non-object, close out of range), release, manual summary, its range and limit, adjusted read, 409 while a sync runs. |
| `portfolixir_web/controllers/api/v1/security_controller_test.exs` (new) | Securities list and write flags | 3 | Table of filters (is_benchmark, is_retired, holding_status) with one refusal each; table of flags written and read back; one tied sort walked by limit and offset. Home for the platform unit's securities cases. |
| `portfolixir_web/controllers/api/v1/security_event_controller_test.exs` | Security event routes | 6 | Five route cases stay; every malformed shape and vanished event is one table naming the request. |
| `portfolixir_web/controllers/api/v1/security_metrics_controller_test.exs` | Security metrics route | 2 | One full answer with its basis, one thin series showing refused and computed metrics with their required count. |
| `portfolixir_web/controllers/api_v1_data_quality_test.exs` | Data-quality sets over the securities list | 5 | One seed: every predicate against the engine, one composed filter, one refusal. Then two scales, implausible quote with findings, the retire flow and currency mismatch with findings. |
| `portfolixir_web/controllers/api_v1_delta_cursor_test.exs` | Delta reads: as_of bound | 2 | The open-writer case keeps its real wait; the stamp case takes the stricter bound and the envelope of api_v1_delta_reads_test.exs:540. |
| `portfolixir_web/controllers/api_v1_holdings_by_security_test.exs` | Holdings by security read | 1 | One request over a quoted, an unpriced and a rateless holding, every row field asserted. |
| `portfolixir_web/controllers/api_v1_logo_test.exs` | Logo routes of one security | 6 | Empty status; PUT, DELETE and discover each with the journaled token; refusals as one table with their exact messages; the missing-file read. |
| `portfolixir_web/controllers/api_v1_securities_accounts_test.exs` | Securities account routes | 5 | Unknown and malformed ids as one table over GET, PATCH and DELETE; list and show, create, update, delete once each. |
| `portfolixir_web/controllers/api_v1_security_bond_test.exs` | Bond data and bond reading over the API | 2 | Set, read, clear and refuse, a JSON number among the refusals; one detail read with both price scales, the basis, and null for a non-bond. |
| `portfolixir_web/controllers/api_v1_security_dossier_test.exs` | Security dossier read | 2 | One full world, a second depot in it, every part and its note compared with its own read; one security with nothing recorded. |
| `portfolixir_web/controllers/api_v1_security_halving_chain_test.exs` | Halving chain over the API | 3 | Bind, read, refuse and clear; the halving codes per chain; the count a rebinding answers. |
| `portfolixir_web/plugs/rail_preference_test.exs` | Remembered sidebar rail | 2 | The cookie's round trip and the refused values stay; the return-path row joins the table in the preference file. |
| `portfolixir_web/security_names_test.exs` | Twin names told apart | 6 | Table: rows to tags; table: names that print alike, spaces included; the picker, the markup, the id map, and the one case that reads the catalog. |

Unchanged (9): `portfolixir/catalog/security_bond_fields_test.exs`, `portfolixir/catalog/security_news_identity_test.exs`, `portfolixir/catalog/security_search/properties_test.exs`, `portfolixir/catalog/security_search_test.exs`, `portfolixir/derived/security_basis_memo_test.exs`, `portfolixir/journal/no_op_update_test.exs`, `portfolixir/knowledge/halving_events_test.exs`, `portfolixir_web/controllers/api_v1_security_cycles_test.exs`, `portfolixir_web/controllers/logo_file_controller_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/catalog/benchmark_flag_test.exs` | `portfolixir/catalog_test.exs`, `portfolixir/catalog/data_quality_test.exs` |
| `portfolixir/catalog/bounded_upserts_test.exs` | `portfolixir/catalog/quotes_test.exs`, `portfolixir/fx_test.exs`, `portfolixir/catalog/quote_sync_test.exs`, `portfolixir_web/controllers/api_v1_fx_backfill_test.exs` |
| `portfolixir/catalog/data_quality_asset_class_outside_set_test.exs` | `portfolixir/catalog/data_quality_test.exs` |
| `portfolixir/catalog/data_quality_currency_mismatch_test.exs` | `portfolixir/catalog/data_quality_test.exs` |
| `portfolixir/catalog/halving_chain_test.exs` | `portfolixir/catalog/security_test.exs` |
| `portfolixir/catalog/isin_lock_order_test.exs` | `portfolixir/catalog/isin_write_lock_scope_test.exs` |
| `portfolixir/catalog/logo_lock_race_test.exs` | `portfolixir/catalog/logo_store_test.exs` |
| `portfolixir/catalog/logo_lookup/wikipedia_malformed_test.exs` | `portfolixir/catalog/logo_lookup/wikipedia_test.exs`, `portfolixir/catalog/logo_lookup_test.exs` |
| `portfolixir/catalog/logo_store_policy_test.exs` | `portfolixir/catalog/logo_store_test.exs` |
| `portfolixir/catalog/quote_sync/yahoo_encoding_test.exs` | `portfolixir/catalog/quote_sync/yahoo_test.exs` |
| `portfolixir/catalog/quotes_authored_test.exs` | `portfolixir/catalog/quotes_test.exs`, `invariants/quote_writers_test.exs` |
| `portfolixir/catalog/quotes_manual_summary_test.exs` | `portfolixir/catalog/quotes_test.exs`, `portfolixir/catalog/quote_sync_test.exs` |
| `portfolixir/catalog/quotes_non_positive_close_test.exs` | `portfolixir/catalog/quotes_metrics_test.exs` |
| `portfolixir/catalog/security_search/search_payload_bounds_test.exs` | `portfolixir/catalog/security_search/portfolio_performance_test.exs`, `portfolixir/catalog/security_search/coin_gecko_test.exs`, `portfolixir/catalog/security_test.exs` |
| `portfolixir/catalog/security_ticker_format_test.exs` | `portfolixir/catalog/security_test.exs` |
| `portfolixir/derived/knowledge_radius_test.exs` | `portfolixir/portfolios/performance_blast_radius_test.exs` |
| `portfolixir/knowledge/entry_marker_fields_test.exs` | `portfolixir/knowledge_test.exs` |
| `portfolixir/knowledge/future_dates_test.exs` | `portfolixir/knowledge_test.exs`, `portfolixir/knowledge/events_test.exs` |
| `portfolixir/knowledge/thesis_state_loading_test.exs` | `portfolixir/knowledge/thesis_state_test.exs` |
| `portfolixir_web/controllers/api/v1/manual_quotes_controller_test.exs` | `portfolixir_web/controllers/api/v1/quote_controller_test.exs` |
| `portfolixir_web/controllers/api/v1/provider_currency_attack_controller_test.exs` | `portfolixir/catalog/provider_currency_attack_test.exs` |
| `portfolixir_web/controllers/api_v1_benchmark_flag_test.exs` | `portfolixir_web/controllers/api/v1/security_controller_test.exs` |
| `portfolixir_web/controllers/api_v1_cash_quote_flag_test.exs` | `portfolixir_web/controllers/api_v1_cash_balance_test.exs` |
| `portfolixir_web/controllers/api_v1_held_predicate_test.exs` | `portfolixir_web/controllers/api/v1/security_controller_test.exs`, `portfolixir_web/controllers/api_v1_notes_test.exs` |
| `portfolixir_web/controllers/api_v1_logo_and_default_view_journal_test.exs` | `portfolixir_web/controllers/api_v1_logo_test.exs`, `portfolixir/catalog/logo_discovery_test.exs`, `portfolixir_web/controllers/api_v1_settings_test.exs`, `portfolixir_web/live/securities_logo_upload_test.exs` |
| `portfolixir_web/controllers/api_v1_logo_policy_test.exs` | `portfolixir_web/controllers/api_v1_logo_test.exs` |
| `portfolixir_web/controllers/api_v1_numeric_column_bounds_test.exs` | `portfolixir_web/controllers/api/v1/quote_controller_test.exs` |
| `portfolixir_web/controllers/api_v1_quote_basis_test.exs` | `portfolixir_web/controllers/api/v1/quote_controller_test.exs`, `portfolixir_web/controllers/api/v1/security_controller_test.exs`, `portfolixir_web/controllers/api_v1_splits_test.exs` |
| `portfolixir_web/controllers/api_v1_quote_provenance_test.exs` | `portfolixir_web/controllers/api/v1/quote_controller_test.exs`, `portfolixir/tax/statement_snapshots_test.exs` |
| `portfolixir_web/controllers/api_v1_quote_upsert_rows_test.exs` | `portfolixir_web/controllers/api/v1/quote_controller_test.exs` |
| `portfolixir_web/controllers/api_v1_securities_sort_paging_test.exs` | `portfolixir/catalog_test.exs`, `portfolixir_web/controllers/api/v1/security_controller_test.exs` |
| `portfolixir_web/controllers/api_v1_valuation_cash_quote_test.exs` |  |
| `portfolixir_web/controllers/api_v1_valuation_stale_quote_test.exs` | `portfolixir_web/controllers/api_v1_total_valuation_test.exs`, `portfolixir/portfolios/valuation_stale_quote_test.exs` |
| `portfolixir_web/security_names_catalog_test.exs` | `portfolixir_web/security_names_test.exs` |

### Steps

1. **Await the first backfill instead of sleeping the whole budget.** 1 files, 8 to 7 cases, 8 s saved, risk low.
2. **Store long histories one row above the bind limit.** 5 files, 3 to 4 cases, 0.65 s saved, risk low. First: quotes_test.exs with 10,923 rows and fx_test.exs with 9,363, each one more than a single INSERT can bind; check that unchunked writes fail both.
3. **Leave API reads one world each and move their rules down.** 15 files, 30 to 17 cases, 0.37 s saved, risk low. First: newest_quote_date cases, retired holding included, in valuation_stale_quote_test.exs; dossier and PATCH rows in merged_away_reads_test.exs; a row that clears a stored provider currency; the JSON-number line in the bond case.
   - *Skeptic:* Write the rows straight into the files that survive, or run this step after those units' steps, and name the rows in their shapes.
4. **Give the securities route one file and its tie-break a domain case.** 7 files, 5 to 4 cases, 0.25 s saved, risk low. First: The tie-break case over all ten sorts in catalog_test.exs, seen failing without the id key; the two basis-wording assertions in api_v1_notes_test.exs:214.
5. **Bring the data-quality sets into one domain file.** 5 files, 36 to 23 cases, 0.3 s saved, risk low. First: A domain case that pages and offsets sets after their rule, after a metric sort and in a since read, before api_v1_data_quality_test.exs:349 and :445 go.
   - *Skeptic:* Keep :393 at the route, for the plain list and for one set, and take two scales out of the API file's shape. The file stays at five cases.
   - *Skeptic:* Keep the function_exported? refutation as its own small case beside the table.
6. **Scan for logos once and wait for the drained queue.** 3 files, 7 to 4 cases, 0.35 s saved, risk medium. First: A helper that waits until the discovery queue is empty; without it the refuted candidates pass before they are looked at.
7. **Split the logo store by behaviour.** 3 files, 45 to 31 cases, 0.25 s saved, risk low. First: The logo support module; the log-origin assertion at logo_store_test.exs:724 names its own file and must follow the case.
8. **Gather the quote store, its changeset and its writer gate.** 7 files, 47 to 27 cases, 0.15 s saved, risk low. First: The gate runs green in test/invariants before quotes_authored_test.exs goes; quotes.ex and allowlist.ex name that file in their docs and must name the new one.
   - *Skeptic:* Point those moves at quotes_test.exs and data_quality_test.exs.
9. **Vary split adjustment in the pure rule only.** 4 files, 47 to 23 cases, 0.14 s saved, risk low.
10. **Give the quote routes one controller file.** 9 files, 15 to 11 cases, 0.1 s saved, risk low. First: An update row beside statement_snapshots_test.exs:125; an out-of-range close in the refused batches; one changeset error answered 422 on each tax route.
   - *Skeptic:* Add api/v1/tax_controller_test.exs to the step's files, write the three tax 422s there first, each with nothing stored, and tell tax-income that they are the pin.
11. **Bring the research log and event rules to one file each.** 11 files, 57 to 40 cases, 0.15 s saved, risk low. First: The assertion in api_v1_notes_test.exs that no notes route takes PATCH, PUT or DELETE.
12. **Table the identifier rules and free catalog_test for async.** 17 files, 84 to 52 cases, 0.14 s saved, risk medium. First: The rename line in isin_write_lock_scope_test.exs; an :all row at held_securities_test.exs:188; ISINs of its own for each file before it turns async.
   - *Skeptic:* Name it there as a whole fifth case, run through SecuritySearch.search.
13. **Give the logo routes one file with their journal.** 6 files, 17 to 6 cases, 0.12 s saved, risk low. First: Both journal entries of the default view at api_v1_settings_test.exs:30; the removal journaled as the operator in securities_logo_upload_test.exs; the exact plain 404 body in merged_away_reads_test.exs.
14. **Refuse a missing token once for every route.** 4 files, 18 to 10 cases, 0.07 s saved, risk low. First: A walk over the router's /api/v1 routes without a token, all 401, beside api_v1_test.exs:40; the 2,048 and 2,049 link rows in security_event_test.exs.
15. **Turn the pure lookup, basis and name rules into tables.** 13 files, 91 to 53 cases, 0.04 s saved, risk low. First: The two bookings of quote_plausibility_test.exs:68 as band rows; a rail row at preference_persistence_test.exs:287.

### Helpers that exist in copies

- Logo fixtures: 1x1 PNG, image stub, temporary storage and the logo_discovery_opts swap with its restore: 10 copies, to `support/fixtures/logo_fixtures.ex`.
- Req plug stubs that answer JSON, HTML or a status, with an optional request log: 11 copies, to `support/net/stub_plug.ex`.
- wait_until and a wait for the drained logo queue: 2 copies, to `support/wait.ex`.
- security! and world builders written per file: 15 copies, to `support/fixtures/world_fixtures.ex`.
- merge_away!: preview and apply a security merge, answer source and survivor: 4 copies, to `support/fixtures/world_fixtures.ex`.
- api_conn: JSON headers and the bearer token: 12 copies, to `support/conn_case.ex`.
- Captured SQL of one process by telemetry: 3 copies, to `support/query_capture.ex`.
- Rows written past the changeset, as an older version left them: 3 copies, to `support/fixtures/legacy_rows.ex`.

## Transactions ledger

91 files, 560 cases today; 66 files, 304 cases in the target (312 after the skeptic's additions). Estimated change of test time: -10 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/journal/allowlist_test.exs` | Tables outside the audit journal | 3 | One table of list name against its closed set, disjointness included; the non_journaled? answer; one exists-and-unarmed loop over the exempt, scope and derived tables, naming the table that fails. |
| `portfolixir/journal/ledger_journal_test.exs` | Journaling of transaction writes | 5 | Create, update, delete, refused write and missing actor as single cases. The delete case takes the whole before image and the null after from delete_after_null_test:42. |
| `portfolixir/journal/serializer_test.exs` | Encoding of journal snapshots | 4 | Table of value to encoded value (11, 19, 26, 35, 47); table of snapshot inputs without a schema (68, 73); persisted fields of a schema record; the raise for an unmapped type. |
| `portfolixir/ledger/cash_balances_test.exs` | Cash balances read from stored bookings | 3 | Wiring sum over every kind; as-of dates; one account walked through two stated balances via set_cash_balance, the later one negative, with a booking after each. |
| `portfolixir/ledger/closed_trade_currency_test.exs` | Currency of closed trades | 8 | Three tables: round trips that convert nothing, who booked each side, why a trade is unavailable. Single cases 356, 602, 872, 981, 1304. Each row has its own world and name. |
| `portfolixir/ledger/cross_currency_settlement_test.exs` | Trades settled in another currency | 6 | One USD buy through a EUR account read for legs, cost, cash, unvalued, then valued after a rate; table of security, account and trade currency to accepted or message; single cases 84, 173, 320, 339. |
| `portfolixir/ledger/cross_currency_transfer_test.exs` | Cash transfers across two currencies | 4 | New transfer refused with and without a rate; update into two currencies refused; note edit of a stored one; the report lists it and drops it after its delete, in one case. |
| `portfolixir/ledger/held_securities_test.exs` | Which securities are held | 4 | Per-kind quantity table; one ledger with deliveries, transfers and trades after a split compared with the positions fold (103, 129); 188 and 229 stay single. |
| `portfolixir/ledger/kind_prose_sync_test.exs` | Documents name every booking kind | 1 | One table of texts (MCP create tool, English API page, German API page) against Transaction.kinds, naming the text and the missing kind. |
| `portfolixir/ledger/ledger_data_quality_reads_test.exs` | Read-only checks of stored rows | 2 | Two cases, one per check: the finding with its figures, the remedy, then the empty second read. |
| `portfolixir/ledger/ledger_property_test.exs` | Money invariants of the ledger | 3 | The three real properties: balance is the signed sum in any entry order, guard cash is projection cash, sale preview is the booked sale. The sign rules leave; can run async. |
| `portfolixir/ledger/open_lots_trade_price_test.exs` | Price source and gain of open lots | 4 | Last trade price without a quote; quoted lots with gain and percentage, then no price and no gain; trade price converted; trade price without a rate. |
| `portfolixir/ledger/pnl_fx_decomposition_test.exs` | Price and currency return | 8 | One world with a USD and a EUR position, table over the current rate (0.90, 0.70, none) including the rows' sum; single cases 146, 306, 352, 397, 436, 460, 489. |
| `portfolixir/ledger/projection_test.exs` | Per-kind effects and their folds | 10 | Pure rows, no database. Tables: effects with a row required for each kind, stated-balance anchors, running balance series, split positions, cash figure. Single cases 253, 261, 343, 386, 506. |
| `portfolixir/ledger/security_holdings_total_test.exs` | A security's total over its depots | 1 | One table of named rows: bookings per depot to the expected total and the names of the depots left out, the unheld security as a row. |
| `portfolixir/ledger/sell_consumption_preview_test.exs` | Lots a planned sale consumes | 3 | Table of buys, split, quantity and price to tranches, total and shortfall; the foreign lot's price and currency return; the lot without a cost. |
| `portfolixir/ledger/settlement_backfill_test.exs` | Backfill of missing settlement legs | 5 | One run over an ordinary, a rateless and a free row; one run over the rows it leaves alone and those it derives off their cash; the concurrent edits 482, 622; the task's print. |
| `portfolixir/ledger/settlement_guard_test.exs` | Cash and settlement agreement guard | 9 | Tables: inserts (new row: zero-price cross-currency buy without cash accepted), edits of one stored row, one-field moves. One listing of two misfits, one row whose figures are its settlement; single cases 98, 129, 161, 407. |
| `portfolixir/ledger/splits_test.exs` | Split preview and booking | 11 | Fan-out with its journal rows; tables of ratio inputs, date boundary, position history to warnings, refusals; single cases 364, 408, 437, 497; the quote basis wired once and its override once. |
| `portfolixir/ledger/stated_cash_test.exs` | Trade edits state their cash | 8 | Tables: refused edits with the unreadable cash, tolerance with a legless USD-security row, edits that need no cash. Imported flag with a changed cash; single cases 82, 292, 325, 344. |
| `portfolixir/ledger/trade_matcher_test.exs` | FIFO matching of buys and sells | 4 | Named table of bookings to open lots, closed trades and orphan sells; table of split rows and later sales; the consumed lots' prorated cost; several rows of one split. |
| `portfolixir/ledger/trade_return_test.exs` | Annualized return per closed trade | 3 | Table of trade flows to rate or reason; threshold table (14, 364, 365 days, mixed lots); the stated computation basis. |
| `portfolixir/ledger/transaction_kinds_test.exs` | Per-kind validation of a booking | 8 | One world. Tables: accepted bookings per kind, refused fields, signs per kind and field, currency and rate refusals. Single: currency edit, import-hash uniqueness, public write refuses a hash, the depot's linked account. |
| `portfolixir/ledger/zero_cost_basis_test.exs` | Percentages on a zero cost basis | 4 | Pure cases 85 and 121; the reads' wiring 160; one held position on no cost read for the gain, the missing percentage and the base-currency split. |
| `portfolixir/ledger_holdings_for_portfolio_test.exs` | Portfolio holdings cost and result | 2 | Each depot's cost, value and result; one table of deliveries and transfers to quantity and running cost, the negative position included. |
| `portfolixir/ledger_holdings_for_security_test.exs` | One security's holdings per depot | 3 | Quantity and average cost after a sale and after deliveries; price source with and without a quote over two portfolios; no row once sold or delivered out. |
| `write_actor_test.exs` | Actor-first writers and armed tables | 11 | Writers parsed once and shared by every case; one table of exclusion list to fixed actor (300, 313); the empty grandfather list and its two cases are gone; the other ten cases stay. |
| `portfolixir_web/controllers/api_v1_running_balance_test.exs` | Running balance on the transactions read | 2 | One world, three queries: with the parameter, narrowed by date, without it; the 422 for a bad or unknown account id. |
| `portfolixir_web/live/booking_drawer_cash_kinds_live_test.exs` | Cash kinds in the booking drawer | 9 | Seven own cases stay; without a depot, one case opens on a deposit, offers the depot-free kinds and books it, one reads the setup line in both languages. |
| `portfolixir_web/live/booking_drawer_live_test.exs` | Trade form in the booking drawer | 13 | Open, book, close with field names; refusal with aria wiring; discarded drafts; setup note; German labels; kinds and forged saves; one edit visit; depot, currency, typed-figure table; German messages; missing security. |
| `portfolixir_web/live/booking_drawer_stated_cash_test.exs` | Stored cash in the booking drawer | 7 | Table of refused cash entries with their German message; table of typed changes to the suggested cash; single cases 127, 240, 302, 351, 461. |
| `portfolixir_web/live/changed_since_view_test.exs` | Changed-since cut on two lists | 4 | The cut and its chips on the history and on the securities list, plus one garbled address that shows every security; the parse variants leave for the component. |
| `portfolixir_web/live/column_picker_view_test.exs` | History column picker | 3 | Pick and hide; the balance column; the restored choice with its storage key, exact column heads and the unticked account box. |
| `portfolixir_web/live/cross_currency_labels_test.exs` | Currency names on cross-currency figures | 3 | One mounted security with cross-currency, same-currency, gross-less and price-less rows; the closed trade's result; the drawer's labels. |
| `portfolixir_web/live/decimal_inputs_live_test.exs` | Decimal figures in every form | 9 | One case per form: booking (100, 139, 180, 256, 295), costs section opened by its error, policy rule with aria wiring, tax forms, set-balance dialog with its refusals. |
| `portfolixir_web/live/journal/row_test.exs` | Audit journal entry in words | 4 | Table of entry and locale to name, label and link over every kind (dashboard, period, statement, merge, note included); delete without a before image; kind select order; masked nested field. |
| `portfolixir_web/live/journal_live_test.exs` | Audit journal page | 9 | List equals the API; empty filter; one combined filter; chips; one entry; one mount for change and deletion rows; paging without parsing 1,000 rows; phone rows' content; escaping with the note's security name. |
| `portfolixir_web/live/journal_privacy_live_test.exs` | Audit journal in the privacy mode | 2 | The page hides the figures that the same search finds with the mode off; the sweep that classifies every stored decimal field. |
| `portfolixir_web/live/journal_since_live_test.exs` | Journal page's since cut | 6 | Six own cases stay, 96 without its repeated unreadable mount; the field's width moves to the browser walk. Kept apart because the joined page file would pass 800 lines. |
| `portfolixir_web/live/menu_test.exs` | Menu, tab bar and dashboard switcher | 5 | Fresh menu with the journal's label and address; stored dashboards; one path table to the marked entry, old addresses and the /income redirect included; tab bar; switcher. |
| `portfolixir_web/live/row_kebab_names_test.exs` | Accessible names of row kebabs | 1 | One world and one table: list page, selector, English name, German name. |
| `portfolixir_web/live/security_twins_live_test.exs` | Twin securities told apart on pages | 3 | Picker, filter and rows, one case each; the tag rule itself moves to security_names_test. |
| `portfolixir_web/live/transaction_delete_live_test.exs` | Deleting a booking from the history | 11 | Dialog, confirm, cancel, gone booking, split delete and its change, twin's ISIN, events that cannot open it, German page, a transfer's two bounded accounts, privacy bars, focus attributes. |
| `portfolixir_web/live/transaction_filter_sheet_test.exs` | History filter sheet | 2 | Open, apply, count, reset and close in one visit; the German page. |
| `portfolixir_web/live/transaction_history_cash_moved_test.exs` | History amounts and sums are cash moved | 5 | Cash moved in row, balance and summary; the loss-making sell; the figures the API returns (case name is registered, keep it); the two-currency transfer left out of the sums; its link. |
| `portfolixir_web/live/transaction_history_sign_price_test.exs` | History amounts' sign, format and price currency | 3 | Sign per flow in table and phone row; the price's currency; one locale table of quantity, price and amount over the same row. |
| `portfolixir_web/live/transaction_management_live_test.exs` | Transactions page: history, filters, summary | 13 | One German mount with twelve month heads; one mount for summary, kind chip and sections; a filter table with boundary days; account view, chips, balances, currencies, split row, month counts, default columns, transfer rows. |
| `portfolixir_web/live/transaction_notes_drawer_live_test.exs` | Notes-only drawer | 7 | Table transfer and split: facts disabled, only the note saved; one mounted page walking the kinds, their facts and help lines; help per origin; forged save; late account; refused note; invisible characters. |
| `portfolixir_web/live/transaction_sell_preview_test.exs` | Sell drawer's lot preview | 4 | One typed sell changed to a zero gain, then to a buy; German rows with the shortfall; cross-currency columns; table of price source, trade price or stored quote. |
| `portfolixir_web/live/transaction_settlement_form_test.exs` | Settlement in the booking form | 8 | EUR security first, then the USD one; derived and prefilled figures equal the API's (both names are registered, keep them); no rate; stored booking edited, then moved; imported row; legless row and its forged save. |
| `portfolixir_web/components/changed_since_test.exs` (new) | Reading a since value | 1 | Table of raw since value to day or no cut through ChangedSince.parse/1, unreadable and garbled values as rows; no database. |
| `portfolixir_web/transactions/settlement_form_test.exs` (new) | SettlementForm hint, derivation and preparation | 3 | Three tables, one per public function: fieldset/1 hint by locale and date, derive/3 with the figure typed last, prepare/2 with the zero-price buy and the sale below zero. |
| `browser/transactions_page_test.exs` (new) | Transactions page in a real browser | 4 | One seeded page and one script: focus back on the visible kebab or heading at both widths; costs section stays open while typing; lot table fits the drawer; only names wrap, figures right-aligned. |

Unchanged (13): `portfolixir/crashes/detected_test.exs`, `portfolixir/ledger/average_cost_series_test.exs`, `portfolixir/ledger/holdings_split_basis_test.exs`, `portfolixir/ledger/negative_holdings_test.exs`, `portfolixir/ledger/position_costs_test.exs`, `portfolixir/ledger/settlement_backfill_lock_cycle_test.exs`, `portfolixir/ledger/split_delete_atomicity_test.exs`, `portfolixir/ledger/split_delete_test.exs`, `portfolixir/ledger/update_lock_cycle_test.exs`, `portfolixir/ledger_transactions_filter_test.exs`, `portfolixir/lifecycle/import_hash_kind_check_test.exs`, `portfolixir_web/controllers/api_v1_transaction_lock_cycle_test.exs`, `portfolixir_web/live/transaction_lock_cycle_live_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/journal/guard_coverage_test.exs` | `portfolixir/journal/allowlist_test.exs` |
| `portfolixir/ledger/cash_balance_series_test.exs` | `portfolixir/ledger/projection_test.exs` |
| `portfolixir/ledger/cash_balance_snapshot_test.exs` | `portfolixir/ledger/cash_balances_test.exs` |
| `portfolixir/ledger/positions_test.exs` | `portfolixir/ledger/projection_test.exs` |
| `portfolixir/ledger/provenance_test.exs` | `portfolixir/ledger/transaction_kinds_test.exs` |
| `portfolixir/ledger/split_create_path_test.exs` | `portfolixir/ledger/split_transaction_test.exs` |
| `portfolixir/ledger/split_row_update_test.exs` | `portfolixir/ledger/split_transaction_test.exs` |
| `portfolixir/ledger/splits_preview_basis_test.exs` | `portfolixir/ledger/splits_test.exs` |
| `portfolixir/ledger/transaction_delivery_price_test.exs` | `portfolixir/ledger/transaction_kinds_test.exs` |
| `portfolixir/ledger_trades_test.exs` | `portfolixir/ledger/open_lots_trade_price_test.exs` |
| `portfolixir/lock_race/sprint18_test.exs` | `portfolixir/lock_race/security_merge_split_test.exs` |
| `portfolixir/workflow_foundation_test.exs` | `portfolixir/ledger/transaction_kinds_test.exs` |
| `portfolixir_web/controllers/api_v1_split_transaction_test.exs` | `portfolixir_web/controllers/api_v1_splits_test.exs` |
| `portfolixir_web/live/booking_drawer_cash_only_live_test.exs` | `portfolixir_web/live/booking_drawer_cash_kinds_live_test.exs` |
| `portfolixir_web/live/booking_drawer_kinds_live_test.exs` | `portfolixir_web/live/booking_drawer_live_test.exs` |
| `portfolixir_web/live/booking_drawer_legless_row_test.exs` | `portfolixir_web/live/transaction_settlement_form_test.exs`, `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/live/journal/dashboard_kind_test.exs` | `portfolixir_web/live/journal_live_test.exs`, `portfolixir_web/live/journal/row_test.exs` |
| `portfolixir_web/live/journal/period_kind_test.exs` | `portfolixir_web/live/journal/row_test.exs` |
| `portfolixir_web/live/journal_row_names_test.exs` | `portfolixir_web/live/journal/row_test.exs`, `portfolixir_web/live/journal_live_test.exs` |
| `portfolixir_web/live/open_lots_trade_price_live_test.exs` | `portfolixir_web/live/transaction_sell_preview_test.exs`, `portfolixir_web/live/securities_trades_tab_test.exs` |
| `portfolixir_web/live/transaction_delete_consequence_live_test.exs` | `portfolixir_web/transactions/booking_delete_dialog_test.exs`, `portfolixir_web/live/transaction_delete_live_test.exs` |
| `portfolixir_web/live/transaction_edit_live_test.exs` | `portfolixir_web/live/booking_drawer_live_test.exs` |
| `portfolixir_web/live/transaction_focus_return_live_test.exs` | `portfolixir_web/live/transaction_delete_live_test.exs`, `browser/transactions_page_test.exs` |
| `portfolixir_web/live/transaction_history_format_live_test.exs` | `portfolixir_web/live/transaction_history_sign_price_test.exs` |
| `portfolixir_web/live/transaction_history_u1_live_test.exs` | `portfolixir_web/live/transaction_management_live_test.exs`, `portfolixir_web/live/column_picker_view_test.exs`, `portfolixir_web/format_test.exs`, `browser/transactions_page_test.exs` |
| `portfolixir_web/live/transaction_split_edit_live_test.exs` | `portfolixir_web/live/transaction_notes_drawer_live_test.exs` |
| `portfolixir_web/live/transaction_summary_two_currencies_test.exs` | `portfolixir_web/live/transaction_history_cash_moved_test.exs` |
| `portfolixir_web/live/zero_figure_unsigned_test.exs` | `portfolixir_web/live/contribution_table_component_test.exs`, `portfolixir_web/live/dashboard_anatomy_test.exs`, `portfolixir_web/live/security_detail_overview_test.exs`, `portfolixir_web/live/income_live_test.exs`, `portfolixir_web/live/dashboard_snapshot_widgets_test.exs`, `portfolixir_web/live/transaction_sell_preview_test.exs`, `portfolixir_web/dashboard/widgets/risk_lens_test.exs`, `portfolixir_web/components/allocation_section_test.exs` |

### Steps

1. **Write gate: parse the writers once, drop the empty grandfather list, one gate for unjournaled tables, one table per encoding and prose rule.** 5 files, 32 to 19 cases, 1.4 s saved, risk low.
2. **Journal page: entry names to the component table, one combined filter, one mount for change and deletion, cheaper paging, menu entry to the menu.** 8 files, 35 to 27 cases, 1.3 s saved, risk low. First: Rows for dashboard, period, statement, merge and note entries and the masked nested field in journal/row_test.exs.
3. **Kinds and signs once: every booking kind's accepted, refused, sign and currency rows in transaction_kinds_test.** 7 files, 63 to 29 cases, 1 s saved, risk low. First: The sign table per kind and field, and the USD-security row among the currency refusals, before cross_currency_settlement_test:94 and ledger_property_test:199, :284 go.
4. **History list: one German mount, one filter table with boundary days, stored-price digits to format_test.** 4 files, 51 to 34 cases, 1.05 s saved, risk low. First: A stored_figure/1 table in format_test.exs, which has none yet.
5. **Delete dialog: consequence sentences to the dialog's component file, one page file for the delete.** 4 files, 29 to 22 cases, 0.7 s saved, risk low. First: Tables over prepare/2 and dialog/1 in transactions/booking_delete_dialog_test.exs: split basis, set-balance bound per clause form, import note, singular, isolates.
   - *Skeptic:* Name the three rows in 'first', and mark booking_delete_dialog_test.exs as reshaped (about 6 cases) with these tables. Its race cases stay as they are.
6. **Sell preview in one file, price source as a table.** 4 files, 26 to 19 cases, 0.35 s saved, risk low.
   - *Skeptic:* Put the move of :75, whole rows included, into 'first', and count it in securities_trades_tab_test.exs.
7. **Dissolve zero_figure_unsigned_test: each figure that reads zero becomes a row where that figure is rendered.** 1 files, 8 to 7 cases, 0.75 s saved, risk medium. First: dashboard/widgets/risk_lens_test.exs and components/allocation_section_test.exs from their own units, and the zero rows in the five existing receiving files.
   - *Skeptic:* Send :371 to dashboard/widgets/allocation_test.exs as a row 'drift reads 0.00, not underweight' of its drift tone table, and wait for that file instead.
8. **Booking drawer: the trade form's cases of four files in booking_drawer_live_test, the depot-free ones with the cash kinds.** 6 files, 48 to 36 cases, 0.4 s saved, risk low. First: The shared drawer helpers in test/support/booking_drawer.ex; the forged transfer in the kinds case names two distinct accounts.
   - *Skeptic:* Give the rule a place that stays: a benchmark security in the world of booking_drawer_live_test:56, refuted in the security select, before :547 goes.
9. **Settlement form and stated cash: form rules to a component file, cash rules to the domain, legless rows with the settlement.** 4 files, 43 to 26 cases, 0.65 s saved, risk medium. First: transactions/settlement_form_test.exs; the legless and the changed-cash row in stated_cash_test; the zero-price cross-currency row in settlement_guard_test. The two names registered in page_figures_have_a_twin_test.exs stay as they are.
   - *Skeptic:* Keep the line in single case 82 or in the imported-flag case.
10. **History figures: sign, format and cash moved in two files, dash rows in one mount.** 5 files, 16 to 11 cases, 0.35 s saved, risk low.
11. **Notes drawer in one file, and the small list pages: kebab names, since values, decimal forms, twin tags, running balance.** 8 files, 45 to 37 cases, 0.55 s saved, risk low. First: components/changed_since_test.exs, and the "no. N" fallback row in security_names_test.exs.
12. **Trades and settlement in the domain: one table per rule, shared worlds for finding and remedy.** 12 files, 114 to 57 cases, 0.55 s saved, risk medium. First: irr_test.exs asserts solve/2's no_root reason, not only nil, before trade_return_test:203 goes.
   - *Skeptic:* Generate one named test per row for 'who booked each side' and 'why a trade is unavailable' (one sandbox per row), or read every row by its own security and keep totals and excluded reasons in single cases. The same holds for refusal rows that assert an empty table and journal: keep them apart from accepted rows or compare before and after.
13. **Splits: one domain file for preview and booking, the split row's rules and routes with their siblings, the race with the other split race.** 6 files, 31 to 19 cases, 0.25 s saved, risk low.
   - *Skeptic:* Write in 'first' that api_v1_splits_test's preview case has quotes around the ex-date and compares them with the basis check, or keep the closes of :83 as an assertion of the one wired quote-basis case in splits_test.
14. **Projection, balances and holdings: pure folds on plain rows, one wiring case per stored read.** 10 files, 62 to 27 cases, 0.25 s saved, risk low. First: The effects table fails when a kind of Transaction.kinds has no row. lib/portfolixir/lifecycle/foreign_keys.ex names positions_test in a comment; correct it.
15. **Browser walks for the transactions page and the journal replace the text matches on script and stylesheet.** 7 files, 45 to 47 cases, 0 s saved, risk medium. First: test/browser/transactions_page.js with its test, and two journal measures (rows below 560 px, the since field uncut) in the existing closing_act_layout walk, each seen failing with its rule removed.
   - *Skeptic:* Measure in the same walk that each figure cell is one line high and that a heading may take two, and see each measure fail with its own rule removed.

### Helpers that exist in copies

- store_unchecked!: insert or update a booking past the changeset, with the journal actor set: 11 copies, to `support/fixtures/world_fixtures.ex`.
- put_rate!: store an exchange rate for a day: 10 copies, to `support/fixtures/world_fixtures.ex`.
- delivery! and transfer!: book a delivery, a security transfer or a cash transfer: 13 copies, to `support/fixtures/world_fixtures.ex`.
- booking drawer: open_edit, form_params, change, submit: 9 copies, to `support/booking_drawer.ex`.
- text/1: an element's text with its whitespace collapsed: 13 copies, to `support/conn_case.ex`.
- german/1: a connection with the German locale cookie: 3 copies, to `support/preference_cookie_helpers.ex`.
- api_get/2: read the JSON API with the test bearer token: 9 copies, to `support/conn_case.ex`.
- table_exists? and guard_armed?: look a table and its journal trigger up in the database: 2 copies, to `portfolixir/journal/allowlist_test.exs`.

## Tax income

40 files, 245 cases today; 24 files, 130 cases in the target (130 after the skeptic's additions). Estimated change of test time: -5 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/portfolios/income_test.exs` | income report of dividends and interest | 5 | One EUR world (dividends, taxed and untaxed interest, coupon, two years) read as matrix, positions, payments; conversion at each booking's own rate; exclusion without a rate; one position row per payment currency; account-currency dividend with conversion_note. |
| `portfolixir/tax/allowance_orders_test.exs` | allowance orders recorded per institution | 3 | One lifecycle (put, list, replace, delete by struct and id, journal, not found); table of refused orders naming the field (negative amount, NUL institution, year past int4); filters by year and institution. |
| `portfolixir/tax/budget_test.exs` | tax-free trim budget and roll-up | 5 | Single cases: stale day, roll-up, missing institution, empty year; findings_for gathering stored parameters, the earlier statement, orders under another spelling and the profile (c5, c6, c7, c8). |
| `portfolixir/tax/consistency_test.exs` | consistency findings for a statement | 6 | Tables without a database: withheld figures to codes; monotonicity; orders; ceiling by assessment type. Singles: one finding's numbers and keys; no parameters stored for the year. |
| `portfolixir/tax/identity_backfill_test.exs` | stored tax identities normalised once | 4 | Normalised and journaled; table of column bounds (expanding holder and institution refused with describe/1's sentence, exactly 255 written); database refusal; collision logged by the migration. async: false, since one case alters tax_profiles. |
| `portfolixir/tax/identity_folding_test.exs` | one spelling per tax identity | 4 | Table of normalize inputs with blank refusals; table over profile, order, statement: stored spelling, second spelling is the same row, filters; roll-up by identity including an order's institution; holder_choices. |
| `portfolixir/tax/parameters_test.exs` | statutory tax parameters per year | 4 | Seeded years; unseeded year; replace and journal; table of refused parameters, each naming its field and storing nothing (rates, church rate element, year past int4, year 3000, NUL jurisdiction). |
| `portfolixir/tax/profiles_test.exs` | taxpayer profile in force | 4 | Table of accepted profiles; table of refused inputs naming the field; the profile in force on a day; list order with journaled update and delete. |
| `portfolixir/tax/seed_test.exs` | built-in German tax parameter seed | 5 | Re-run after an operator edit; rollback; seed into an empty table with 2022 and 2023 ceilings, rates and journal snapshot; frozen modules; actor without a label. |
| `portfolixir/tax/statement_snapshots_test.exs` | recorded tax statement snapshots | 10 | Seven singles (record, correct, latest, frozen church rate proved by editing the governing profile, delete). Tables: refused statements with field and message; sent rate to stored rate on create; the same on update. |
| `portfolixir_web/controllers/api_v1_income_test.exs` | income report route | 2 | One world with converted, taxed-interest, two-currency and unconverted payments: annual, positions, payments, excluded, basis, decimal strings, nulls. 404 for an unknown portfolio. Can run async. |
| `portfolixir_web/controllers/api/v1/tax_controller_test.exs` | tax configuration and statement routes | 13 | Ten present route cases, plus authorship over POST, PATCH, orders and trim budget with the token in the journal; staleness block; allocation tax_context with two holder spellings. Identities of its own, so async. |
| `portfolixir_web/live/income_live_test.exs` | the Cash-flow page and its Income, Flows and Costs facets | 15 | Facet table (title, subtitle, basis, tooltip, unknown facet); empty states; German months; matrix, positions, chart, year gap, drill; the API pin at :296 under its present name; payment currencies; three unconverted worlds; Flows; Costs with Total row. |
| `portfolixir_web/live/realized_trades_live_test.exs` | the Trades facet of Cash flow | 11 | Figures, list, disclosure; notes' order, clamp and remedy in both locales with the matrix figure; no trades; one reach world per language; title on switching; zero rounding; units; exclusion reasons: fixable, unfixable, alone (table). |
| `portfolixir_web/live/cashflow_backfill_test.exs` | exclusion notes and the rate backfill | 5 | Backfill succeeds, fails, misses the date; table of Income, Flows and Costs notes clamped with their button; German table over the four facets saying Wechselkurs, plus the German result. async: false. |
| `portfolixir_web/live/tax_live_test.exs` | the Tax page's budget and forms | 13 | Record with an empty field as zero; fresh or stale; one notes world; empty page; one refused submit per locale; label sweep; correct and delete via row menu; gone rows; orders; meter and switches; closed forms; kebabs; agent marks. |
| `portfolixir_web/live/tax_form_address_test.exs` | Tax forms opened by address | 5 | Table form=statement and form=order; order form names its scope; save from an address replaces it, a refused order stays; save by button pushes; unknown forms with one wait instead of five. |
| `portfolixir_web/live/dashboard/widgets/tax_statements_test.exs` (new) | wording of TaxStatements.list/1 | 2 | Async, no database. Table finding code c3 to c8 to its sentence with recorded, expected, gap and remedy; table of the five author and corrector pairs to the head's last words. |
| `browser/cashflow_tax_layout_test.exs` (new) | Cash flow and Tax at phone and laptop width | 2 | One walk on /cashflow at 375, 390 px and laptop (charts scroll to the last bar, table gives way to rows, dash muted, result colours); one on /tax (agent mark on its line, muted). |

Unchanged (5): `portfolixir/clock/clock_zone_test.exs`, `portfolixir/input/bounded_decimal_sweep_test.exs`, `portfolixir/seeded_upgrade/author_marks_test.exs`, `portfolixir/seeded_upgrade/taxes_check_test.exs`, `portfolixir/tax/authors_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/ledger/taxes_check_test.exs` | `portfolixir/ledger/transaction_kinds_test.exs` |
| `portfolixir/seeded_upgrade/tax_identity_column_bound_test.exs` | `portfolixir/tax/identity_backfill_test.exs` |
| `portfolixir/tax/identity_backfill_bounds_test.exs` | `portfolixir/tax/identity_backfill_test.exs` |
| `portfolixir_web/controllers/api/v1/income_interest_tax_test.exs` | `portfolixir/portfolios/income_test.exs`, `portfolixir_web/controllers/api_v1_income_test.exs`, `portfolixir_web/live/income_live_test.exs` |
| `portfolixir_web/controllers/api/v1/income_payment_currency_test.exs` | `portfolixir/portfolios/income_test.exs`, `portfolixir_web/controllers/api_v1_income_test.exs`, `portfolixir_web/live/income_live_test.exs` |
| `portfolixir_web/controllers/api/v1/income_without_rate_test.exs` | `portfolixir/portfolios/income_test.exs`, `portfolixir_web/controllers/api_v1_income_test.exs`, `portfolixir_web/live/income_live_test.exs` |
| `portfolixir_web/controllers/api_v1_coupon_income_test.exs` | `portfolixir/portfolios/performance/contribution_coupon_test.exs` |
| `portfolixir_web/controllers/api_v1_tax_identity_test.exs` | `portfolixir_web/controllers/api/v1/tax_controller_test.exs` |
| `portfolixir_web/controllers/api_v1_tax_refuse_before_lookup_test.exs` | `portfolixir/tax/parameters_test.exs`, `portfolixir/tax/statement_snapshots_test.exs`, `portfolixir/tax/allowance_orders_test.exs` |
| `portfolixir_web/controllers/api_v1_tax_staleness_test.exs` | `portfolixir_web/controllers/api/v1/tax_controller_test.exs` |
| `portfolixir_web/live/cashflow_explanations_live_test.exs` | `portfolixir_web/live/realized_trades_live_test.exs`, `portfolixir_web/live/cashflow_backfill_test.exs` |
| `portfolixir_web/live/cashflow_facets_live_test.exs` | `portfolixir_web/live/income_live_test.exs` |
| `portfolixir_web/live/cashflow_trades_exclusions_live_test.exs` | `portfolixir_web/live/realized_trades_live_test.exs` |
| `portfolixir_web/live/income_unconverted_only_test.exs` | `portfolixir_web/live/income_live_test.exs` |
| `portfolixir_web/live/tax_explanations_live_test.exs` | `portfolixir_web/live/tax_live_test.exs` |
| `portfolixir_web/live/tax_holder_picker_test.exs` | `portfolixir/tax/identity_folding_test.exs` |
| `portfolixir_web/live/tax_statement_author_live_test.exs` | `portfolixir_web/live/tax_live_test.exs`, `portfolixir_web/controllers/api/v1/tax_controller_test.exs`, `portfolixir_web/live/dashboard/widgets/tax_statements_test.exs` |
| `portfolixir_web/live/tax_statement_field_errors_test.exs` | `portfolixir_web/live/tax_live_test.exs` |

### Steps

1. **Column bounds of the identity backfill without two full migrations.** 3 files, 6 to 4 cases, 2.5 s saved, risk medium. First: Rows in identity_backfill_test for the expanding institution, the holder of exactly 255 characters and the too-long sentence of describe/1.
2. **Cash-flow page: one facet table, one chart, one drill, one Costs case.** 3 files, 20 to 6 cases, 1.2 s saved, risk low. First: The facet table asserts the unknown facet, the exclusions named per facet and the titles; the chart case asserts both series' bars. income_live :386 and :392 then go to their twins in menu_test.
   - *Skeptic:* Add the phrase to the Costs case in this step, and make it a prerequisite of the later step that removes :738.
3. **Trades facet: one world per language.** 1 files, 11 to 5 cases, 1 s saved, risk low. First: The English titles of the other facets stand in the facet table of the step before.
4. **Trades notes and exclusion reasons in the Trades file.** 4 files, 10 to 4 cases, 0.65 s saved, risk low. First: The merged notes case holds 190.10 in the matrix and asserts that the note carries no link.
5. **Tax forms by address.** 1 files, 7 to 5 cases, 0.55 s saved, risk low.
   - *Skeptic:* Open all five views, wait once after the last is open, then check each view for the event with a timeout of 0.
6. **Tax page: one notes world, one empty page.** 2 files, 12 to 4 cases, 0.3 s saved, risk low. First: tax_live_test:263 asserts the row menu's data-confirm.
   - *Skeptic:* Add all three assertions to the notes world in this commit, before :185 and :199 go.
7. **Tax authorship at the route, statement wording in a component table.** 4 files, 11 to 5 cases, 0.33 s saved, risk medium. First: budget_test:152 reads the earlier statement, the orders and the profile through findings_for before tax_live_test:392 goes.
8. **Refused tax writes as domain tables.** 7 files, 21 to 5 cases, 0.3 s saved, risk medium. First: Domain rows with both messages (without its sign; must not exceed the granted allowance), NUL, U+0007, a year past int4 and year 3000. Confirm that body_shape, error_renderer and numeric_column_bounds tests keep each route's 422.
9. **Exclusion notes and the German exchange rate in one place.** 4 files, 6 to 2 cases, 0.25 s saved, risk low. First: The step that moves the Trades notes, so that cashflow_explanations dissolves here.
10. **Income report: rules in the domain, one route case.** 5 files, 15 to 7 cases, 0.2 s saved, risk low. First: income_test:203 asserts the conversion_note phrase; the route case asserts the native_tax and converted keys.
11. **Income page cases out of the controllers' folder.** 5 files, 8 to 4 cases, 0.16 s saved, risk low.
12. **Tax domain rules as tables.** 7 files, 46 to 15 cases, 0.15 s saved, risk low. First: 2022's rates stand in seed_test:101 before parameters_test:22 goes.
   - *Skeptic:* First extend the twin's query to require an enabled BEFORE ROW trigger on INSERT, UPDATE and DELETE (tgtype, tgenabled) for every armed table, with news_feeds as a named exception because its UPDATE is limited to columns. Then drop the four cases, in a later commit.
13. **Small slices to their subject.** 5 files, 6 to 3 cases, 0.14 s saved, risk low. First: The coupon route case's two basis sentences stand in contribution_coupon_test:158.
   - *Skeptic:* Before switching to async, give the case a tax year no other test writes (not 2027, 2029 or 2031) and holder and institution names of its own. Add the GET /api/v1/tax/trim_budget read under a third spelling that answers both institutions.
14. **One identity table for profile, order and statement.** 4 files, 8 to 4 cases, 0.06 s saved, risk low. First: A holder_choices/1 case in identity_folding_test.
15. **Layout measured in a browser instead of matched in app.css.** 3 files, 2 to 2 cases, -3 s saved, risk medium. First: The new walk is green, and fails once with each stylesheet rule removed, before the stylesheet matches go.

### Helpers that exist in copies

- api_conn/1 (JSON and bearer headers): 11 copies, to `support/conn_case.ex`.
- dividend!, interest!, book! (income bookings): 6 copies, to `support/fixtures/world_fixtures.ex`.
- statement! and order! with an institution of its own per module: 11 copies, to `support/fixtures/tax_fixtures.ex (new)`.
- unconvertible GBP sale world: 4 copies, to `support/fixtures/world_fixtures.ex`.
- text, squish, lines, row_cells (HTML readers): 8 copies, to `support/html_text.ex (new)`.
- German locale conn (de_conn, german): 2 copies, to `support/preference_cookie_helpers.ex`.
- row/1 and insert!/3 over a seeded scratch database: 3 copies, to `support/seeded_upgrade.ex`.
- raw write under a journal actor (raw_insert!, journaled_insert!, raw!): 5 copies, to `support/data_case.ex`.

## Risk policy

65 files, 461 cases today; 55 files, 319 cases in the target (322 after the skeptic's additions). Estimated change of test time: -28 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/api_token_policy_test.exs` | API token policy at boot | 6 | The same six cases; the two refusal tables stay, and lines 53, 134 and 194 evaluate runtime.exs with Config.Reader under :prod and :dev instead of matching its source text. |
| `portfolixir/catalog/security_cycles_test.exs` | halving cycles read of one security | 6 | The served payload (137, 303) on one coin; the projection's exclusions (246, 414); one refusal table (384, 551); 466, 577 and 617 stay single. |
| `portfolixir/chains/chains_test.exs` | chains read and on-demand refresh | 3 | One case reads a refresh's result and the next stored read (57, 187); the ten-minute refusal (143) and the no-source refusal (200) stay single. |
| `portfolixir/chains/esplora_own_url_test.exs` | operator's own Esplora URL | 7 | One table: which hosts a good own URL asks and which source it names. Singles: redirect, no fallback, port count, fallback behaviour, and the two configuration cases of the open attack file. |
| `portfolixir/chains/esplora_test.exs` | Esplora adapter reads and checks | 21 | Tables with a named row and its exact code: tip body, tip bounds, hash body, block body, timestamp, transport failure, redirect, wrong options, check_own_url. Twelve single cases beside them; one serve/1 stub world. |
| `portfolixir/chains/reader_process_test.exs` | supervised chain reader ticks | 3 | The reader starts exactly where the quote sync is switched on (69, tested with it on); a tick runs the job (86); a disabled reader never ticks (110). |
| `portfolixir/chains/reader_test.exs` | run that stores halvings | 18 | Five merged runs (stored halvings, corrections, estimate, failures, stale table), ten single cases, two forged-tip cases with last_tip_at pinned, and one table of link hosts and journalled sources. |
| `portfolixir/crash_docs_test.exs` | crash section in the documents | 2 | Line 73 takes routes, payload keys and refusal texts from the router and a rendered answer, EN and DE; one table over the handbook's named passages (170, 234). |
| `portfolixir/crashes/manual_windows_test.exs` | manual crash windows | 6 | The six cases kept; line 357, what a crash record invalidates, becomes a row in derived/knowledge_radius_test.exs. |
| `portfolixir/crashes/names_test.exs` | names of detected crash windows | 6 | The six cases kept; line 293 joins the same row in derived/knowledge_radius_test.exs. |
| `portfolixir/crashes/peak_trough_test.exs` | peak-to-trough crash detection rule | 8 | The order property takes line 130's tied series as its named example; the rest stay single. Key, rule name and threshold are pinned by detected_test.exs:54. |
| `portfolixir/crashes/rankings_test.exs` | crash window ranking lists | 10 | The losers list and its computation basis read one world once (150, 266); nine single cases; the 3:1 split tie becomes a EUR row of window_return_test.exs:391. |
| `portfolixir/engines/cycles_test.exs` | halving windows, tops, lows, intervals | 5 | One series read once for windows, tops, lows and ties (102, 135); 213, 339 and 410 single; plus the aligned series case from the read's file. |
| `portfolixir/engines/policy_evaluation_test.exs` | evaluation of policy rules | 4 | One table of kind, value and line against state and distance (58, 174); 99, 128 and 156 stay single. |
| `portfolixir/net/url_policy_test.exs` | outbound URL policy | 5 | A URL table with its reason per row (userinfo, empty query, scheme case), an address table with passing neighbours of each range, then 99, 147 and 168 single. |
| `portfolixir/portfolios/policy_findings_cost_test.exs` | cost of policy rule reads | 1 | Only the valuation count under a call trace, which is global to the VM and keeps this file sync. |
| `portfolixir/portfolios/policy_findings_memo_test.exs` | freshness of memoised policy findings | 4 | The three cases kept, plus an edited rule evaluated on the next read with the derived layer on. |
| `portfolixir/portfolios/policy_findings_test.exs` | policy findings over served figures | 7 | One drift table, a row per plan shape (blank parent, partial plan, cash target, currency tree, position target), each against the allocation read; six single cases on the shared setup. |
| `portfolixir/portfolios/policy_rule_author_test.exs` | policy rule and name authorship | 5 | One backfill case over open, untraced and closed versions with unchanged periods (222, 266); author, database guard, name author and name backfill stay single. |
| `portfolixir/portfolios/policy_rule_database_guard_test.exs` | database guard on policy tables | 3 | A named table of refused raw updates of a version, now with a closed version's moved end and an open one backdated; rule identity; TRUNCATE. |
| `portfolixir/portfolios/policy_rules_test.exs` | policy rule writes and versions | 14 | Twelve cases kept, 262 as a table (same-day and later scheduled version replaced); one table of the five writers on a deleted rule; list_rules' limit in the query. |
| `portfolixir/portfolios/risk_metrics_test.exs` | portfolio risk metrics over the walk | 6 | The six cases; 138 also asserts the gaps sentence on a drawdown of exactly 0. |
| `portfolixir/portfolios/risk_test.exs` | risk concentration lens | 4 | One 1000 EUR world: weights, HHI and severities in one read (101, 128), a table of options (top-N, HHI bands, caps); view scope and empty portfolio single. |
| `portfolixir/predictions/calibration_report_test.exs` | calibration report over stored calls | 2 | One read shows counts, scores and stated formulas (81, 174); the filter table with its unknown filter (138). |
| `portfolixir/predictions/resolution_test.exs` | prediction resolution at read | 8 | Tables: start close (one USD stock against a USD index as currency row), direction by outcome, unresolved reasons, finality, filters. Singles: fixed rate, security benchmark, open until due. |
| `portfolixir/predictions_test.exs` | recording and listing predictions | 19 | Twelve cases kept; tables for date bounds and probability bounds; one derived-basis case; from the changeset file 52, 72, 118 as the MCP schema's bounds, and 145. |
| `portfolixir_web/controllers/api/v1/crash_controller_test.exs` | crash windows and rankings API | 8 | One world, one table of full answers against their captured files, universe=held included (252, 408, 435); one refusal case for writes (611, 688); six single cases. |
| `portfolixir_web/controllers/api/v1/policy_finding_controller_test.exs` | policy findings API read | 2 | The findings read (55) also asserts its findings_note; 123 stays. |
| `portfolixir_web/controllers/api/v1/policy_rule_controller_test.exs` | policy rules API | 10 | Create, list and show with the rules_note (51, 97); 674 sends every version field and an author; one new case reads name_author and rule_name_author after a token's and the operator's rename. |
| `portfolixir_web/controllers/api/v1/prediction_controller_test.exs` | predictions and calibration API | 9 | The nine cases kept; which security may be a benchmark stands in predictions_test.exs:353 and catalog/benchmark_security_test.exs:52. |
| `portfolixir_web/controllers/api_v1_chains_test.exs` | chains read and on-demand refresh | 3 | List, refresh with its 429 and retry_after, and the refusals; the remaining minutes are pinned in chains_test.exs:143. |
| `portfolixir_web/controllers/api_v1_risk_test.exs` | portfolio risk lens API | 6 | One read of the default lens; an override table on one world; one refusal table on a bare portfolio, NaN and Infinity rows included; a rate table; 142 and 217 single. Async. |
| `portfolixir_web/live/dashboard_risk_widgets_test.exs` | Risk tab's sections as dashboard widgets | 5 | The Risk tab's sections as widgets: 229, 534, 586, 636 and 763, each one figure or link against the page. |
| `portfolixir_web/live/risk_crashes_live_test.exs` | Crashes section on the Risk tab | 10 | The page's own part: address, window and list events, benchmark change, naming, manual window, reload, one figure against the API. crash_world! from support. |
| `portfolixir_web/live/risk_policy_rules_live_test.exs` | Own rules section and rule dialog | 12 | Save and validation of the dialog in one case (155, 432); nine kept; one case for version numbers and author marks; one for the name's author after each rename. |
| `portfolixir_web/live/security_cycle_chart_test.exs` | halving cycles on the security chart | 9 | Toggle, axis, payload against the API, explanation shown and hidden, range Cycle with its log scale, address across reload; one merged case (473, design 266). Async once line 185 has gone. |
| `portfolixir_web/live/security_halving_chain_form_test.exs` | halving chain choice and chain read | 5 | The five page cases 95, 172, 245, 373 and 442 kept; the one-day window's label (341) goes to the component. |
| `portfolixir_web/live_crash_report_test.exs` | Values withheld from crash logs | 5 | One table over SocketCrashReport.filter/2 (value, frame, bare reason); one page crash each in an event, a task and mount, awaiting the log line; the release switch. |
| `portfolixir_web/plugs/shipped_font_test.exs` | the shipped Inter font | 2 | The served files, headers and licence; the stylesheet's faces against files and version only. Display, weight and range per face move to test/browser/shipped_font.js. |
| `portfolixir_web/transaction_kind_label_test.exs` | localized labels for stored enums | 2 | One generated test per stored enum (kinds, event kinds and timings, eight policy sets): a label without a slug, a refused unknown, one German word; asset classes single. |
| `portfolixir/lock_race/policy_rule_test.exs` (new) | policy rule writers taking turns | 1 | One table of add, retire and delete against a concurrent add on two connections: the second waits, and no version survives a retirement. |
| `portfolixir_web/controllers/api/v1/drift_param_test.exs` (new) | the min_drift parameter | 1 | One table over DriftParam.parse/1: absent, valid, negative, text, NaN, Infinity, non-string. No database. |
| `portfolixir_web/dashboard/widgets/risk_lens_test.exs` (new) | the risk lens widgets' figures and states | 2 | Rendered with a risk map handed in: band and warning line; one table of the M widget's metric states. |
| `portfolixir_web/live/risk/crash_section_test.exs` (new) | the crash section as a component | 6 | CrashSection rendered with its params on one crash world: a table over list, span, universe and locale; privacy; empty and unanswered states; provisional window. Async group :crash_benchmark. |
| `portfolixir_web/components/cycle_chart_test.exs` (new) | the cycle chart drawing and its texts | 7 | Fixed payload and a fixed now: the health table, basis wording in both locales, partial interval marks, edge and Aligned labels, estimate label, one-day window, price axis never below 0. |

Unchanged (10): `portfolixir/chains/chain_read_test.exs`, `portfolixir/chains/registry_test.exs`, `portfolixir/engines/cycles_projection_test.exs`, `portfolixir/lock_race/chain_read_test.exs`, `portfolixir/net/url_policy_default_resolver_test.exs`, `portfolixir/portfolios/risk_metrics_memo_test.exs`, `portfolixir/predictions/calibration_test.exs`, `portfolixir/seeded_upgrade/predictions_test.exs`, `portfolixir_web/controllers/api/v1/crash_benchmark_controller_test.exs`, `portfolixir_web/live_socket_origin_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/chains/esplora_attack_forged_tip_test.exs` | `portfolixir/chains/esplora_test.exs`, `portfolixir/chains/reader_test.exs` |
| `portfolixir/chains/esplora_attack_open_test.exs` | `portfolixir/chains/esplora_test.exs`, `portfolixir/chains/esplora_own_url_test.exs` |
| `portfolixir/chains/esplora_attack_own_url_test.exs` | `portfolixir/net/url_policy_test.exs`, `portfolixir/chains/esplora_test.exs`, `portfolixir/chains/esplora_own_url_test.exs` |
| `portfolixir/chains/esplora_attack_test.exs` | `portfolixir/chains/esplora_test.exs` |
| `portfolixir/chains/reader_own_url_test.exs` | `portfolixir/chains/reader_test.exs` |
| `portfolixir/portfolios/policy_rule_author_upgrade_test.exs` | `portfolixir/seeded_upgrade/sprint16_test.exs` |
| `portfolixir/portfolios/policy_rule_lock_test.exs` | `portfolixir/portfolios/policy_rules_test.exs`, `portfolixir/lock_race/policy_rule_test.exs` |
| `portfolixir/predictions/prediction_changeset_test.exs` | `portfolixir/predictions_test.exs` |
| `portfolixir_web/controllers/api/v1/policy_rule_version_hints_test.exs` | `portfolixir/portfolios/policy_rules_test.exs` |
| `portfolixir_web/controllers/api_v1_finite_decimals_test.exs` | `portfolixir_web/controllers/api/v1/drift_param_test.exs`, `portfolixir_web/controllers/api_v1_risk_test.exs` |
| `portfolixir_web/live/policy_rule_versions_list_test.exs` | `portfolixir_web/live/risk_policy_rules_live_test.exs` |
| `portfolixir_web/live/risk_policy_rule_author_live_test.exs` | `portfolixir_web/live/risk_policy_rules_live_test.exs` |
| `portfolixir_web/live/risk_policy_rule_name_author_test.exs` | `portfolixir_web/controllers/api/v1/policy_rule_controller_test.exs`, `portfolixir_web/live/risk_policy_rules_live_test.exs` |
| `portfolixir_web/live/security_cycle_design_test.exs` | `portfolixir_web/live/security_cycle_chart_test.exs`, `portfolixir_web/components/cycle_chart_test.exs` |
| `portfolixir_web/live/security_cycle_range_test.exs` | `portfolixir_web/live/security_cycle_chart_test.exs`, `portfolixir_web/live/dashboard_cycle_widget_test.exs` |

### Steps

1. **Give the Esplora read a deadline option and stop sleeping through ten seconds.** 1 files, 23 to 23 cases, 10 s saved, risk low. First: A :deadline_ms read option in esplora.ex with 10 s as its default, and an assertion that pins that default.
   - *Skeptic:* Use a deadline of about 1 s with a stub that sleeps about 1.5 s; that still saves some 8.5 s. Pass :deadline_ms to both the deadline and the receive timeout, and add it to the closed option list that esplora_attack_test.exs:483 guards.
2. **Render the crash section as a component; the page keeps events and address.** 1 files, 17 to 16 cases, 9.3 s saved, risk medium. First: crash_section_test.exs with its six cases green, and crash_world! in test/support.
   - *Skeptic:* Add a phone-rows case and an unmatched-names case (both locales) to crash_section_test.exs. Move only risk_crashes_live_test.exs's world to test/support under a name of its own and leave the other three where they are.
3. **Put the risk API's overrides and refusals into tables; min_drift into its own parser table.** 3 files, 30 to 13 cases, 1.3 s saved, risk low. First: drift_param_test.exs, and the gaps sentence asserted in risk_metrics_test.exs:138.
4. **Merge the three cycle chart files and move wording, labels and health to the component.** 4 files, 22 to 22 cases, 2.5 s saved, risk medium. First: cycle_chart_test.exs, and one case for 220 and 242 in dashboard_cycle_widget_test.exs (counted here).
5. **Merge the policy rule page files; the name's author at the API in one case.** 6 files, 30 to 24 cases, 1.2 s saved, risk medium. First: The API case that reads name_author and rule_name_author after both renames.
6. **Test the crash report filter as a table and wait for the log line.** 1 files, 9 to 5 cases, 0.6 s saved, risk low. First: Rows for a handle_info/2 frame with arguments and for a MatchError in the filter table.
7. **Render the risk lens widgets with a handed-in risk map.** 1 files, 10 to 7 cases, 0.5 s saved, risk low. First: risk_lens_test.exs, and the rows for 163 and 839 in widgets_test.exs and holdings_starter_test.exs.
8. **One URL table and one address table for the outbound policy.** 2 files, 14 to 7 cases, 0 s saved, risk low. First: The userinfo, empty-query, scheme and embedded-loopback rows, before the own-URL attack loops go.
   - *Skeptic:* Two address tables gain rows before the loop at esplora_attack_own_url_test.exs:137 goes; the details are with the owner until the fix has merged.
9. **Fold the Esplora attack files into the adapter's tables.** 6 files, 72 to 31 cases, 0.1 s saved, risk medium. First: Step 8. Every row carries the exact error code of its present case, not only a refusal.
   - *Skeptic:* Give the table a heights column: period/1 on every refused row, [] only on the accepted rows at the two ceilings.
10. **One reader file: stored runs, forged tips and link hosts.** 6 files, 41 to 27 cases, 0.5 s saved, risk medium. First: The no-path-in-journal assertion in reader_test.exs's link table.
   - *Skeptic:* Correct the shape: 200 keeps 'a last try stamped after now is due'; no source and unknown chain stay in 143.
11. **Tables for prediction bounds, resolution reasons and finality.** 5 files, 58 to 38 cases, 0.35 s saved, risk low. First: The USD stock against USD index row in the start-close table.
   - *Skeptic:* Assert both returns (0.041592920353982300884955752212389) on that row, or keep 368 as a row: USD stock against rate:0 at a moving rate, -0.0625, a miss. Give the filter table a function column and keep 704's resolution and no-atom lines.
12. **Policy rules domain: drift table, one writers table, backfill once.** 10 files, 46 to 39 cases, 0.4 s saved, risk medium. First: lock_race/policy_rule_test.exs failing without the rule lock; the later-dated scheduled version in 262. The author upgrade already stands in seeded_upgrade/sprint16_test.exs:94.
   - *Skeptic:* Hold the concurrent add after its version INSERT, run each of add, retire and delete as the second writer, assert each result, and show each row red with lock_rule/1 removed from that writer alone, before policy_rule_lock_test.exs:59 goes.
13. **Crash windows: merge repeated reads and move two rules a layer down.** 6 files, 51 to 40 cases, 0.5 s saved, risk low. First: The crash rows in knowledge_radius_test.exs and the EUR split row in window_return_test.exs:391.
   - *Skeptic:* Add the second function as a column of the crash rows.
14. **Halving cycles and the risk lens: one read per world.** 3 files, 22 to 15 cases, 0.3 s saved, risk low. First: The aligned series case in cycles_test.exs.
15. **Rewrite source-text checks to evaluated configuration; one label test per enum.** 3 files, 13 to 10 cases, 0 s saved, risk low. First: The per-face assertions in test/browser/shipped_font.js and the two feed names in feeds_test.exs:48.
   - *Skeptic:* Put the three evaluations into api_token_refusal_redaction_test.exs, which already sets the environment and is sync, or make the file async: false. Restore every variable afterwards.

### Helpers that exist in copies

- requested/0 and flush/0 (hosts and paths asked of the Esplora stub): 8 copies, to `support/chains/esplora_fixtures.ex`.
- a security bound to a chain (bound!, bind!, bound_security!): 8 copies, to `support/fixtures/cycle_fixtures.ex`.
- a canned reading (canned, own_reading): 3 copies, to `support/chains/esplora_fixtures.ex`.
- crash_world!/0: 4 copies, to `support/fixtures/crash_fixtures.ex`.
- a policy rule with its first version (rule!, weight_cap): 11 copies, to `support/fixtures/policy_rule_fixtures.ex`.
- a bearer connection to the JSON API (authed, api_conn, api); about a hundred test files define it: 9 copies, to `support/conn_case.ex`.

## News

55 files, 400 cases today; 39 files, 281 cases in the target (281 after the skeptic's additions). Estimated change of test time: -16 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/news/assign_test.exs` | News.assign_item/4: hand assignment and giving an item back | 10 | Single cases: assignment with scope after a confirmed position and in the next digest; promoted item refused both ways; give back; no-op; labels kept; candidates changed; retired security; suggestion; two interleavings. |
| `portfolixir/news/assignment_test.exs` | Applying the matcher's answer to stored items, and the 7-day re-match | 8 | Tables: items never touched (bound classes, already assigned, empty list); identity changes that re-match. Single: none/one/several counted, ETF, window, unrelated change, vanished candidate, scope_at through list and digest. |
| `portfolixir/news/digest_cursor_test.exs` | DigestCursor: signature, consumer position and consumer names | 6 | Table of forged cursors by spelling; foreign cursors (other key, other consumer, recreated row); names table. Single: racing confirmations, start and read, two consumers with an older cursor moving nothing back. |
| `portfolixir/news/feed_write_order_test.exs` | News.put_feed/3: retry under a moving row, and what a fed feed may change | 3 | Two interleaving cases as they are; one table of changes (class, security, category, language, interval) against a feed with and without stored items. |
| `portfolixir/news/fetcher_test.exs` | Fetcher: requests, refusals, failure codes, backoff, pace and clocks | 17 | Tables: sec.gov host spellings against user agent and pace; failure codes; recorded times never move back. Exported functions compared as an exact list. Everything else single, on NewsFixtures.serve. |
| `portfolixir/news/health_test.exs` | Health.report/1: staleness, retry, yield, day counts, unfiled | 7 | Table for stale (last success, never fetched, disabled, one second either side). Single: retry_at, 24 h window, yield, promoted once, day counts, unfiled made by clearing cluster_id, so no trigger. |
| `portfolixir/news/ingest_test.exs` | Ingest.ingest/3: what is stored, dropped, counted and filed | 16 | Tables: class to binding and tier, incomplete titles and links, unusable links, blocked domains, re-registered feeds. One 200-item flood read for cap and once-a-day count. Rest single, async. |
| `portfolixir/news/ingest_bounds_test.exs` | Ingest, cut by behaviour: what one hostile answer may cost | 5 | Table for over-long hosts (link, source). One flood read for the row bound and the once-a-day count. Single: tier locks, tier reads, bound across reasons and days. Counted statements, no clock. |
| `portfolixir/news/labels_test.exs` | Labels: put_label ranges, types, references, and unlabeled/2 | 9 | Tables by field: unknown keys and wrong types; ranges, confidence spellings, hidden characters with their code point; missing or foreign references. Single: database refusals, replace, superseded or retracted thesis, names cut, retention, no invalidation. |
| `portfolixir/news/matcher_lock_test.exs` | The matcher's lock: scope and the race it closes | 2 | The alias race single; a two-row table for the lock's key with and without the sandbox's scope. |
| `portfolixir/news/matcher_test.exs` | Matcher: the pure title-to-security rule | 17 | Tables: multi-word runs and Unicode spaces, context words, letter case, joined letters, linearity (three text shapes, counted reductions at doubled small size). Three properties and the other rules single. |
| `portfolixir/news/parser_test.exs` | Parser: RSS and Atom, refusals, limits, encodings | 31 | Tables: dates, links and sources, encodings, document type declarations, malformed bodies, closed refusal reasons. Single: both formats, nesting, item and byte caps, timeout, no atom via String.to_existing_atom/1. All async. |
| `portfolixir/news/promotion_test.exs` | Promotion: note and event taken from a story | 16 | Tables: source quality by domains, tier rows and feeds; refused kinds and fields (a JSON object as kind included). One 2,048-character link through note and event. The first case also pins the headline against Reads.clip_spelled_words/2. |
| `portfolixir/news/reads_test.exs` (new) | Reads: order within a tick, cursor, note ids and widths | 4 | Pure cases: code-point cuts; word-boundary cut at 80 spelled characters. Stored cases: tier, publication, link order with its cursor; newest three note ids and the flag for story and item. |
| `portfolixir/news/refused_write_test.exs` (new) | One write the database refuses never stops the others | 3 | Sync, one refusing-trigger helper. Cases: one item of a batch; one scope of a retention run, then the next run without the trigger; one scope's stories in a fetch, the item kept. |
| `portfolixir/news/retention_test.exs` | Retention.run/1: what goes after its window and what stays | 7 | Table of items by age, first sight, promotion, note link and assignment; one case for day counters with drop records. Single: emptied story, lost representative with promoted member, split, consumers, tombstone. |
| `portfolixir/news/scheduler_process_test.exs` | The scheduler's own process: enabling, tick, daily retention, filing | 6 | Sync, one start and tick helper. Single: enabled as quotes are; one tick stores and prunes, the next does not prune; disabled; failed retention waits; heap cap; unfiled item filed after a confirmed position. |
| `portfolixir/news/scheduler_test.exs` | fetch_due and run_one: due feeds and isolation between feeds | 7 | As today without the two-second stall. The isolation case's crashing feed raises in its plug, through the real Fetcher; the stall's code stays in fetcher_test's failure table. |
| `portfolixir/news/sources_test.exs` | Sources: tier of an item, longest row, hand and seed writes | 7 | One class-by-rating table; the write table (hand, seed, repeat) gains the identical write that journals nothing. Single: blocked subdomains, longest row, long names, refusals, normalization. |
| `portfolixir/news/stories_test.exs` | Stories: the clustering rule and reclustering stored items | 13 | Pure tables: 72-hour window for claimed and first-seen time; representative order. Stored orders: ten seeded shuffles instead of 50, six chains instead of 30, seed in the message. Security merge and first sight join as single cases. |
| `portfolixir/news/stories_bounds_test.exs` | Stories, cut by behaviour: how much a recluster compares and reads | 4 | Single: compare_max, the connected-components property, rows read by a fetch's recluster, rows read by a retention run. Shares the statement log. |
| `portfolixir/news/text_test.exs` | Text: cleaning and capping a feed's text | 5 | Four tables, each row named by its input: markup, entities, characters and whitespace, caps. One linearity table over the pathological shapes, counted reductions at doubled small size. |
| `portfolixir/news_docs_test.exs` | Handbook and agent pages name what the news layer ships | 2 | Each page read and normalized once in setup_all; two tables of page and fragment, English and German, each row naming page and fragment. |
| `portfolixir/seeded_upgrade/news_test.exs` | Upgrading a stored instance across the news migrations | 2 | One upgrade from before the news tables, read for kept rows, feed bindings and empty news identity, both versions asserted as migrated; one upgrade for scope_at. |
| `portfolixir_web/controllers/api_v1_dossier_news_test.exs` | The news block of GET /securities/:id/dossier within its budget | 1 | The one case and its companion fixture as they are; async, and the shared budget helper. |
| `portfolixir_web/controllers/api_v1_news_budget_test.exs` | Token budgets of the digest, list, get and unlabeled reads | 3 | One hostile world for digest, list and get, with max_rows=40, a title cut at 45 and a story of two links added; nothing new within 100; unlabeled within 6,000. Async, one budget helper. |
| `portfolixir_web/controllers/api_v1_news_digest_cursor_test.exs` | GET /news/digest with consumer, ack_cursor and page | 8 | Single: repeat and confirm; pages and ack lose none; two consumers paging; token against cursor; overtaken page; label after confirmation; cap of 32; key never answered. Sync: consumer creation takes one database-wide lock. |
| `portfolixir_web/controllers/api_v1_news_digest_test.exs` | GET /news/digest without a consumer: rows, views, parameters | 3 | One world for rows and counts; one for views (held, empty, all, unknown 404); one parameter table with lists, maps, consumer shapes and combinations, no consumer stored. Async. |
| `portfolixir_web/controllers/api_v1_news_label_reads_test.exs` | Labels in the news reads: filter, order, version, fail-open | 5 | world!/1 stays the shared setup; include_unlabeled joins the filter case before its last label. Single: active label, whole proposal, tone table, fail-open. Async. |
| `portfolixir_web/controllers/api_v1_news_labels_test.exs` | PUT /news/labels and GET /news/unlabeled | 10 | One closed-schema table (inside, beside, query, look-alikes) with one out-of-range value. Single: write and journal, other encodings, duplicate keys and floats, other routes, nothing else changed, no atom, three for the labeller's read. Sync for token names. |
| `portfolixir_web/controllers/api_v1_news_promotion_test.exs` | cluster_id on a note and news_id on an event over the API | 2 | Both cases as they are; async. |
| `portfolixir_web/controllers/api_v1_news_reads_test.exs` | GET /news/stories, one story, one item and /news/health | 9 | One security list read with fields, since and tier_min; one health case with failures, retry_at and unfiled. Single: paging, remainder without label suggestion, selectors, refusal table, story, item, names told apart. Async. |
| `portfolixir_web/controllers/api_v1_news_registry_test.exs` | GET /news/registry | 3 | One world for shape and equality with News.registry/1; paging with its refusal table; the worst case's budget with the shared helper. Async. |
| `portfolixir_web/controllers/api_v1_news_writes_test.exs` | The news writes: feeds, sources, assignment, a security's news identity | 11 | One closed-body table for feeds and sources, wrapper in the query included. Single per route: success with journal and token name, its refusals, 404. Sync: the token's name is asserted. |
| `portfolixir_web/live/news_live_test.exs` | The page /news with its three tabs | 5 | Single: tabs over an empty instance with each empty state; Reports against the API with the column's wording; assign with the picker's same-named pair; Feeds and Sources against the API; invisible character spelled. Async. |

Unchanged (4): `portfolixir/lock_race/news_retier_order_test.exs`, `portfolixir/news/fetcher_no_network_test.exs`, `portfolixir/news/retier_test.exs`, `portfolixir/news/sources_race_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/lock_race/news_feed_category_subtree_order_test.exs` | `portfolixir/lock_race/news_feed_rebind_order_test.exs` |
| `portfolixir/news/ingest_savepoint_test.exs` | `portfolixir/news/ingest_test.exs`, `portfolixir/news/parser_test.exs`, `portfolixir/news/refused_write_test.exs` |
| `portfolixir/news/matcher_lock_scope_test.exs` | `portfolixir/news/matcher_lock_test.exs` |
| `portfolixir/news/merge_recluster_test.exs` | `portfolixir/news/stories_test.exs` |
| `portfolixir/news/n34_attack_test.exs` | `portfolixir/news/digest_cursor_test.exs`, `portfolixir/news/assign_test.exs` |
| `portfolixir/news/n_lens_test.exs` | `portfolixir/news/assign_test.exs`, `portfolixir/news/promotion_test.exs`, `portfolixir/knowledge/entry_marker_fields_test.exs` |
| `portfolixir/news/parser_attack_test.exs` | `portfolixir/news/parser_test.exs` |
| `portfolixir/news/reads_width_test.exs` | `portfolixir/news/reads_test.exs` |
| `portfolixir/news/representative_first_sight_test.exs` | `portfolixir/news/stories_test.exs` |
| `portfolixir/news/retention_isolation_test.exs` | `portfolixir/news/refused_write_test.exs`, `portfolixir/news/scheduler_process_test.exs` |
| `portfolixir/news/scope_at_test.exs` | `portfolixir/news/assignment_test.exs` |
| `portfolixir_web/controllers/api_v1_news_assign_test.exs` | `portfolixir_web/controllers/api_v1_news_writes_test.exs`, `portfolixir_web/controllers/api_v1_news_reads_test.exs`, `portfolixir/news/assign_test.exs` |
| `portfolixir_web/controllers/api_v1_news_digest_pages_test.exs` | `portfolixir_web/controllers/api_v1_news_digest_cursor_test.exs` |
| `portfolixir_web/controllers/api_v1_news_labels_attack_test.exs` | `portfolixir_web/controllers/api_v1_news_labels_test.exs`, `portfolixir/news/labels_test.exs` |
| `portfolixir_web/controllers/api_v1_news_n34_attack_test.exs` | `portfolixir_web/controllers/api_v1_news_digest_cursor_test.exs`, `portfolixir/news/assign_test.exs` |
| `portfolixir_web/controllers/api_v1_news_polish_test.exs` | `portfolixir_web/controllers/api_v1_news_reads_test.exs`, `portfolixir/news/reads_test.exs` |
| `portfolixir_web/controllers/api_v1_news_unfiled_test.exs` | `portfolixir/news/health_test.exs`, `portfolixir/news/scheduler_process_test.exs`, `portfolixir/news/ingest_test.exs`, `portfolixir/news/refused_write_test.exs` |
| `portfolixir_web/controllers/api_v1_news_unlabeled_budget_test.exs` | `portfolixir_web/controllers/api_v1_news_budget_test.exs` |

### Steps

1. **Stories: ten stored shuffles instead of 50, six chains instead of 30; the three lens files join stories_test.** 4 files, 21 to 17 cases, 3.7 s saved, risk low. First: The seed of a failing order must stand in the message; stories_test:169 needs the first-seen row of stories_bounds:64, :181 the rows of representative_first_sight:64 and :71.
   - *Skeptic:* Say in the step that the seeds derive from the run's ExUnit seed, so each run draws new orders, and print the seed in the failure message as planned.
2. **Scheduler without the two-second stall; fetcher's sec.gov hosts and clock guards as tables.** 3 files, 30 to 24 cases, 2 s saved, risk low. First: scheduler_test:183's crashing feed must raise in its plug and pass the real Fetcher before :255 goes. Counts here and below are this unit's files only.
   - *Skeptic:* Take over the turn-taking of :255 into :183: the healthy feed finishes, then the other raises. Keep the assertion that the log carries the raised message.
   - *Skeptic:* Name :scheme for the http row in url_policy_test before :147 goes.
3. **Handbook gate reads each page once.** 1 files, 3 to 2 cases, 1.3 s saved, risk low.
4. **Matcher and text: linearity counted on small texts, one table per rule.** 4 files, 47 to 24 cases, 3.6 s saved, risk medium. First: Each linearity row must be seen to fail once against a deliberately quadratic variant at the smaller size, since the old bound was a wall clock at 1 MB.
5. **One upgrade run for the two migrations that add the news tables and identity.** 1 files, 3 to 2 cases, 0.9 s saved, risk low. First: The merged case must assert that both versions are among the migrated ones, so neither passes by not having run.
6. **One budget file with one hostile world for the news reads.** 3 files, 10 to 8 cases, 1.6 s saved, risk medium. First: budget_test:270 needs max_rows=40 showing every active security, a title cut at 45 and a story of two links counted twice; label_reads:347 needs no prompt_version in any read. unlabeled-worst-case.json is regenerated if ids are widened.
   - *Skeptic:* Add to the step's first line: news.get of a plain 160-character title and 600-character excerpt answers both whole, and the quiet and more counts at max_rows on the large world.
7. **News reads and page on the configured test token, async: about 5.2 s leave the serial phase; page cases share their world.** 9 files, 43 to 39 cases, 0.3 s saved, risk medium. First: news_live_test must rate domains of its own: it rates ir.example.com and wire.example.com, and a rating's lock on them would block or deadlock with other async ingests.
   - *Skeptic:* Let the helper take a label per file, and state that a rated domain is never shared with another file.
8. **One async parser file: about 2.0 s leave the serial phase.** 3 files, 50 to 35 cases, 0.1 s saved, risk medium. First: The atom case must name every new tag and attribute and show with xmerl that a parser which makes atoms fails it.
   - *Skeptic:* Pass a generous timeout_ms in the at-the-cap and 5,000-item cases, and leave the bound itself to the timeout case with timeout_ms 1.
9. **Ingest: one flood for the cap, tables for bindings, links and re-registered feeds; refused_write_test begins.** 4 files, 43 to 33 cases, 0.6 s saved, risk medium. First: ingest_test:275 needs the sourceless item of :292, and assignment_test:111 the three stored items of ingest_test:345, before those go.
10. **Labels: field ranges tabled once in the context, the API keeps its closed body.** 3 files, 27 to 19 cases, 0.3 s saved, risk medium. First: labels_test:283, :340 and :402 take every row of the API tables, code points and confidence spellings included; api_v1_news_labels_test:181 takes one out-of-range value to prove the 422.
11. **Digest consumer: one API file, the cursor's rules in the context.** 6 files, 31 to 22 cases, 0.4 s saved, risk medium. First: digest_cursor_test:71 needs the older cursor that moves nothing back; n34_attack_test:265 needs a digest from the confirmed position; the cap case at :183 needs the two DELETE paths answering 404.
12. **Assignment: two context files instead of four, one API case beside the other writes.** 10 files, 77 to 67 cases, 0.3 s saved, risk low. First: entry_marker_fields_test:97 needs rows for U+2028 and U+2029; promotion_test:235 a JSON object as kind; api_v1_news_reads_test:312 the absent label suggestion.
13. **Promotion and reads: quality and long-link tables, reads_test for order, note ids and widths.** 5 files, 38 to 29 cases, 0.3 s saved, risk low. First: tables_test:615 needs a raw row with a link over 2,048 characters before promotion_test:620 goes; promotion_test:122 a long title compared with Reads.clip_spelled_words/2 before :166 moves.
14. **Retention, the scheduler's process and unfiled items: one sync file for refused writes, the rest where its module is.** 7 files, 54 to 44 cases, 0.2 s saved, risk medium. First: api_v1_news_reads_test:576 needs the unfiled key; text_test's caps need retention_test:400's long description; the refused scope must be pruned by the next run once the trigger is dropped. Needs steps 4 and 9.
   - *Skeptic:* Make the state with the public Stories.detach/1, which deletes the emptied story, or delete the story row in the same helper.
   - *Skeptic:* Keep the row at exactly 24 hours, with the row just before it.
15. **Feeds, sources and registry: bindings in the context, closed bodies as one table.** 8 files, 31 to 24 cases, 0.1 s saved, risk low. First: tables_test:256 needs an ETF bound to an issuer feed; the new feed_write_order case the class of a fed feed; security_news_identity_test:103 a null context, blank words and tokens without letter or digit. Needs step 12.

### Helpers that exist in copies

- API connection with the configured test token (accept, content type, bearer) instead of a setup that swaps the global :api_tokens: 17 copies, to `support/conn_case.ex`.
- watched!/2: a watched security with one alias: 14 copies, to `support/news/fixtures.ex`.
- aggregator_item!/2: one aggregator item ingested and read back: 8 copies, to `support/news/fixtures.ex`.
- stored_item!/2: an item written through Item.changeset/2 with its title keys, bypassing the ingest: 10 copies, to `support/news/fixtures.ex`.
- feed!/1: local copies of a helper the fixtures already have: 3 copies, to `support/news/fixtures.ex`.
- hours_ago/2 and held!/3: a time before now, a held security with aliases: 8 copies, to `support/news/fixtures.ex`.
- thesis!/2: an intact thesis with an invalidation condition: 5 copies, to `support/news/fixtures.ex`.
- Companion budget: tokens/1, widening and normalizing an answer, writing or comparing its fixture, a host of 253 characters: 5 copies, to `support/news/companion_budget.ex`.
- Statement log: the queries this process sent while a function ran, with parameters and row counts: 2 copies, to `support/query_log.ex`.
- Scheduler tick and wait_until/2: 3 copies, to `portfolixir/news/scheduler_process_test.exs`.

## Accounts valuation

41 files, 284 cases today; 25 files, 158 cases in the target (163 after the skeptic's additions). Estimated change of test time: +12 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/catalog/provider_data_bounds_test.exs` | Bounds on provider quotes and rates | 6 | Bounds table over both changesets (:232, :381 values); Yahoo batch and ECB feeds each with the sub-scale and overflowing points; both sync writers; one world for latest reads and day change (:276, :344). Stays synchronous. |
| `portfolixir/fx/exchange_rate_test.exs` | Fx.ExchangeRate changeset | 3 | The changeset accepts each of auto, manual and ecb; codes trimmed and upper-cased; one refusal table by field (:51, :61). :44 goes, provider_data_bounds:232 pins the zero rate. |
| `portfolixir/fx/rate_sync_test.exs` | Fx.RateSync and the ECB provider | 9 | Fetch table: daily and history by 200, 503, transport error. One sync of a batch with a repeat (:58, :79). :134 takes the malformed-date and nil-body lines. :34 goes, history_backfill:867 pins it. |
| `portfolixir/fx_test.exs` | Fx conversions and rate writes | 4 | Tables: undated conversions with rate/2 and convert/3 per row, exact-date conversions, refused batches. Single: dated uses the newest earlier rate. :108, :119, :143 go. hub_rates arrives from pricing_context_test:573, not counted. |
| `portfolixir/portfolios/bonds_test.exs` | Portfolios.Bonds | 4 | Yields with basis; bond priced by own trade; two-scales table (booking kind, price, quote, direction) over one world; what-is-a-bond table (class, master data, guarded or not). |
| `portfolixir/portfolios/category_result_test.exs` | Portfolios.CategoryResult | 14 | Refusals table (read, unknown id, error); one world with every excluded member; native-cost slices table; empty category in :87's world; all-portfolios read once; nine single cases. :147, :186, :395 go to twins in this file. |
| `portfolixir/portfolios/costs_test.exs` | Portfolios.Costs report | 4 | Whole report with literals (:354, twin of dropped :45); own-day conversion; cross-currency trade equal to the walk's costs with month totals (:170, :221); naming by cash account currency. Async with its own rate days. |
| `portfolixir/portfolios/default_portfolio_test.exs` | Default portfolio and the admin list | 3 | Created once when none exists; earliest wins; one admin list read with a portfolio per origin (ui, api, system job) and its counts. |
| `portfolixir/portfolios/external_flows_test.exs` | Portfolios.ExternalFlows | 3 | Same three cases; :98 also stores the day before's GBP rate, so a fallback shows. Async with its own rate days. |
| `portfolixir/portfolios/plan_sum_test.exs` | Portfolios.PlanSum | 2 | Two named tables of pure plans: targets with their source and child sums; plan sum with cash target and remainder. Rows arrive here from classifications_live and allocation tests. |
| `portfolixir/portfolios/quote_plausibility_test.exs` | Portfolios.QuotePlausibility | 5 | Overlap table with the two-scales guard (bond price, quote, named by which); contradicted series, recorded split, foreign booking and the basis stay single. |
| `portfolixir/portfolios/realized_gains_test.exs` | Portfolios.RealizedGains | 10 | Annual figures; no-rate table (only stored rate after or before the close); missing settlement leg; closed-trades statistics (three); newest trades (four, query count included). Describe blocks by read. Async with its own rate days. |
| `portfolixir/portfolios/reconcile_test.exs` | Portfolios.Reconcile | 7 | Matched table (identifier, tier, weak flag, caveat, delta; a wrong-check-digit ISIN matched by name); unmatched table by reason; ambiguity, summing, missing holding, pinned id and scope stay single. |
| `portfolixir/portfolios/snapshot_comparison_test.exs` | Portfolios.SnapshotComparison | 8 | Frozen against real with the whole basis (:78); tables: gaps by reason, empty comparisons, currency paths, trade costs by fee 10 and 0; single: carried close, split, trade before the as-of date. |
| `portfolixir/portfolios/valuation_test.exs` | Portfolios.Valuation for one portfolio and per security | 10 | Tables: positions by price source and reason, cash quote by role, splits, non-positive closes. One world each: per-security map with report, stale prices. Single: view scope, unvalued cash, security_status, split deleted. |
| `portfolixir/portfolios/view_valuation_test.exs` | Portfolios.Valuation across portfolios and views | 5 | Scoped view with overlap; one two-portfolio world for parity, trade price from the other portfolio and the global map (:207, :253, unvalued:130); position override; view holdings twice, the unknown view included. Unique bucket names. |
| `portfolixir/portfolios/cash_account_test.exs` (new) | Portfolios.CashAccount changeset | 1 | The liquidity role: default, closed set, refusal of an unknown and of a missing role (valuation_cash_quote:108). |
| `portfolixir_web/controllers/api/v1/former_names_controller_test.exs` | Former names on the account routes | 3 | Payloads, name guard 422, removal with 404 and 422. :176 moves to lifecycle/account_names_test.exs beside :523. |
| `portfolixir_web/live/portfolio_accounts_live_test.exs` | Accounts & depots: table, rows, bucket cells, compatibility records | 20 | One world helper. Merged walks: fresh pair, split pair, overflow, shared cash account, records panel; scope refusal table by owner. Role and bucket labels read by element, joining copy_dialog_states:160. Async, unique bucket names. |
| `portfolixir_web/live/portfolio_accounts/account_form_dialog_test.exs` (new) | The account creation dialog (AccountFormDialog) | 10 | Shared open-and-submit helper. Tables: refused depot names with nothing written and a good retry, refused tags, NUL name and NUL tag by locale. Single: pair creation, existing cash account, cash only, Back, currency, marks. |
| `portfolixir_web/live/accounts_lifecycle_live_test.exs` | Accounts & depots: row menu, rename, delete, merge record | 16 | Tables by kind for rename consequence and delete question with refusal; former-name refusal by locale (dialog_field_errors_de:233 joins :187). Rename dialog's invisible-character notes and the vanished-bookings delete as single cases. Async. |
| `browser/accounts_table_test.exs` (new) | Accounts table layout, measured | 3 | One small world, accounts_table.js. Card or table at 839 and 840 px wrapper with names, amounts, labels, dividers; picker inside the page without moving rows; chip heights, touch target, scope and tag look. Each check labelled. |

Unchanged (3): `portfolixir/classifications/category_parent_test.exs`, `portfolixir/launch_test_fixture_test.exs`, `portfolixir_web/controllers/api_v1_fx_backfill_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/portfolios/pricing_context_edge_cases_test.exs` | `portfolixir/portfolios/pricing_context_test.exs`, `portfolixir/catalog/quotes_split_adjustment_test.exs` |
| `portfolixir/portfolios/realized_gains_newest_test.exs` | `portfolixir/portfolios/realized_gains_test.exs` |
| `portfolixir/portfolios/realized_trades_test.exs` | `portfolixir/portfolios/realized_gains_test.exs` |
| `portfolixir/portfolios/snapshot_comparison_non_positive_close_test.exs` | `portfolixir/portfolios/snapshot_comparison_test.exs` |
| `portfolixir/portfolios/snapshot_comparison_split_test.exs` | `portfolixir/portfolios/snapshot_comparison_test.exs` |
| `portfolixir/portfolios/snapshot_transaction_costs_test.exs` | `portfolixir/portfolios/snapshot_comparison_test.exs` |
| `portfolixir/portfolios/valuation_cash_quote_test.exs` | `portfolixir/portfolios/valuation_test.exs`, `portfolixir/portfolios/cash_account_test.exs` |
| `portfolixir/portfolios/valuation_fx_test.exs` | `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir/portfolios/valuation_non_positive_close_test.exs` | `portfolixir/portfolios/valuation_test.exs`, `portfolixir/catalog/quotes_test.exs` |
| `portfolixir/portfolios/valuation_split_basis_test.exs` | `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir/portfolios/valuation_stale_quote_test.exs` | `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir/portfolios/valuation_unvalued_reason_test.exs` | `portfolixir/portfolios/valuation_test.exs`, `portfolixir/portfolios/view_valuation_test.exs` |
| `portfolixir/portfolios/valuation_view_holdings_test.exs` | `portfolixir/portfolios/view_valuation_test.exs` |
| `portfolixir_web/live/accounts_bucket_cell_test.exs` | `portfolixir_web/live/portfolio_accounts_live_test.exs` |
| `portfolixir_web/live/accounts_card_band_test.exs` | `browser/accounts_table_test.exs`, `portfolixir_web/live/portfolio_accounts_live_test.exs` |
| `portfolixir_web/live/accounts_delete_confirm_test.exs` | `portfolixir_web/live/accounts_lifecycle_live_test.exs` |
| `portfolixir_web/live/accounts_rename_invisible_note_test.exs` | `portfolixir_web/live/accounts_lifecycle_live_test.exs` |
| `portfolixir_web/live/portfolio_accounts/account_dialog_all_or_nothing_test.exs` | `portfolixir_web/live/portfolio_accounts/account_form_dialog_test.exs` |
| `portfolixir_web/live/refuse_before_binding_test.exs` | `portfolixir_web/live/portfolio_accounts/account_form_dialog_test.exs`, `portfolixir/buckets_test.exs`, `portfolixir/lifecycle/account_names_test.exs` |

### Steps

1. **Run the accounts page tests async (wall clock, 5.4 s leave the serial part).** 5 files, 66 to 66 cases, 4 s saved, risk low. First: Bucket names unique per test, typed inline tags included, as buckets_test.exs does; a fixed name waits on another test's uncommitted row.
2. **Drop the seven accounts page cases pinned elsewhere (:327, :674, :775, :853, :1427, :1435, :1456).** 1 files, 43 to 36 cases, 0.44 s saved, risk low. First: Nothing new; floor_second_pass:303 and :338, decimal_inputs:440 and live_event_payload:55 must keep their assertions when their own units reshape them.
   - *Skeptic:* Add the line that refutes #pair-buckets-<depot> to :134 in this commit, and keep the same line of accounts_bucket_cell_test.exs:93 when the split-pair walks merge.
3. **Category results: one world per question, refusals and native costs as tables.** 1 files, 24 to 14 cases, 0.45 s saved, risk low. First: The for_all_portfolios row in the refusals table, the unscoped read's scope line in :453, and :147's comment moved to :87.
4. **Snapshot comparison: four files become one.** 4 files, 17 to 8 cases, 0.35 s saved, risk low. First: The basis lines of transaction_costs:222 and non_positive_close:119 in :78; contribution_test:1252 stays before :249 goes.
5. **Accounts lifecycle page takes the delete question and the rename note.** 3 files, 20 to 17 cases, 0.23 s saved, risk low.
6. **Bonds and quote plausibility: two-scales, bond and overlap tables.** 2 files, 14 to 9 cases, 0.22 s saved, risk low.
7. **Accounts page: merge the walks over one mount, take the bucket cell file.** 3 files, 57 to 49 cases, 0.53 s saved, risk medium.
8. **Account creation dialog gets its own file; NUL rules go to the domain.** 3 files, 44 to 34 cases, 0.43 s saved, risk medium. First: In buckets_test.exs the NUL row at :362 and case :252; in account_names_test.exs a NUL row for conflict/4 at :490.
9. **Valuation: seven files become one, with its tables.** 7 files, 29 to 13 cases, 0.45 s saved, risk medium. First: Case :70 in catalog/quotes_test.exs, :108 in cash_account_test.exs, unvalued_reason:130 in view_valuation_test.exs.
   - *Skeptic:* Assert price, value, currency, source and reason per labelled row first, and the total and weights in a separate last assertion. Name the row 'price passed in' and the second read after the rate as parts of the shape.
10. **Report tests on their own rate days, async; realized gains in one file.** 5 files, 20 to 17 cases, 0.3 s saved, risk low. First: Rate days no other async test writes (#1018).
11. **Pricing context edge cases become rows of the context table.** 1 files, 6 to 2 cases, 0.15 s saved, risk low. First: The labelled table of readers and contexts at pricing_context_test:296 (allocation-domain), and the split securities in quotes_split_adjustment_test:200.
   - *Skeptic:* Write the rows into pricing_context_test.exs in the same commit, before the edge file goes: a security with its latest close from before a 2:1 split, a USD one split twice, the pence base, the narrow contexts, the empty portfolio, and case :188. Tell the allocation-domain unit. No receiving unit counts the five cases that leave this unit (this file's two, valuation_non_positive_close:70, former_names_controller:176, refuse_before_binding:252), so cases_after_you counts them here: 158 in the unit's own files plus 5.
12. **View valuation takes view holdings and the two-portfolio world.** 2 files, 8 to 5 cases, 0.11 s saved, risk low. First: unvalued_reason:130 arrived with the valuation step; view holdings' unknown-view line stands before :305 goes.
13. **Reconcile, plan sum, default portfolio and former names as tables.** 4 files, 35 to 16 cases, 0.15 s saved, risk low. First: The wrong-check-digit row before reconcile:370 goes; the escaped-spelling removal in account_names_test.exs beside :523.
14. **FX and provider bounds: conversion, refusal and fetch tables.** 4 files, 41 to 22 cases, 0.05 s saved, risk low. First: The identity row uses a currency without a stored rate; the bounds table holds rate 0 before exchange_rate:44 goes.
   - *Skeptic:* Keep the daily feed free of any plausible point and keep its upserted 0 assertion; put plausible points only into the history feed. Say so in a comment at the row.
15. **Measure the accounts table in a browser walk instead of reading app.css (costs time in the browser job).** 2 files, 28 to 23 cases, -20 s saved, risk medium. First: The walk, seen to fail on a broken rule for each check; the label, help name and scope sentence as page lines.
   - *Skeptic:* Add a page line for button.bucket-chip__remove with aria-label 'Remove bucket <name>'. Add computed-style lines for box-shadow none and the corner to the chip case. Give the browser world one scope bucket and one over-long bucket name, and see each check fail once.

### Helpers that exist in copies

- rate!/3: one stored hub rate for a day: 17 copies, to `support/fixtures/world_fixtures.ex`.
- legacy_close!/3: a stored close the changeset now refuses: 6 copies, to `support/fixtures/world_fixtures.ex`.
- book_split!: a split group booked across portfolios: 6 copies, to `support/fixtures/world_fixtures.ex`.
- put_quote! with a source (insert_quote!): 9 copies, to `support/fixtures/world_fixtures.ex`.
- deliver_untraded!/4 exists; these write the inbound delivery by hand: 6 copies, to `support/fixtures/world_fixtures.ex`.
- bucket! and view_including! with unique names: 7 copies, to `support/fixtures/world_fixtures.ex`.
- cash!, depot! and the account written past the name guard (legacy_cash!, legacy!, put_former_names!): 9 copies, to `support/fixtures/world_fixtures.ex`.
- german/1: the page in German (42 files define it): 6 copies, to `support/preference_cookie_helpers.ex`.
- the browser walk's boot: long sandbox owner, listener, base URL (41 files); the accounts walk would be one more: 5 copies, to `support/browser_walk_case.ex (new)`.

## Allocation pages

32 files, 286 cases today; 24 files, 144 cases in the target (146 after the skeptic's additions). Estimated change of test time: -20 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir_web/live/allocation_drift_edit_link_test.exs` | The drift widget's link to the plan editor | 3 | One table with rows plan present and plan absent; the built-in tree arrives at its note; unknown form values as patches on one mount, without waiting. The CSS regexes go to the arrival walk. |
| `portfolixir_web/live/buckets_live_test.exs` | The Views and buckets page | 12 | Tables: records gone meanwhile (event, sentence); refused names (form, name, locale). Single cases: create bucket, create view, view rows, bucket rows, bucket life, view life, cancel, refused picker save, info texts, row menu. |
| `portfolixir_web/live/classification_tree_rows_test.exs` | Rows and figures of the classification tree | 10 | One shared bought-and-filed world. Figures with pending dash and toggle; German head and cost info; trade-priced, negative, partial, rounded-to-zero, losing and foreign-paid members; two clamped notes; the note's region before the result. |
| `portfolixir_web/live/classifications_index_rows_test.exs` | The list of classifications | 3 | Rows with their counts; one row-menu table over own and built-in tree with the links each offers; the parent cycle. |
| `portfolixir_web/live/classifications_live_test.exs` | The classification page: create, edit, move, search | 11 | Depth refusal as a table (create, move; German, English) on one 32-level tree. Single cases: create and assign, built-in read-only, refused name, search, new-category form, edit form, forged events. No plan editor, no figures. |
| `portfolixir_web/live/classifications_local_links_test.exs` | Links inside the classification page that keep view and address | 5 | The two link cases become one table naming the link; the other four stay as they are. |
| `portfolixir_web/live/classifications_plan_follows_tree_test.exs` | The plan editor follows edits of the tree | 8 | Unchanged eight cases; the assign and unassign case also reads the unsorted flag and nudge that classifications_live:74 and :278 looked at. |
| `portfolixir_web/live/classifications_plan_remainder_test.exs` | The plan editor's sum row and remainder | 2 | One table of the sum under, at and over 100 % with mark and remainder; one German case for the comma in sum, child hint and remainder. |
| `portfolixir_web/live/classifications_plan_save_test.exs` | What saving the plan writes, refuses and answers | 9 | Save table (blank, moved to children, absent field). Refusal table: field, typed value, sentence, marked input, focus, nothing stored; rows -5, 120, NaN, Infinity, too fine. Single cases for copy, empty plan, stale plan, mark cleared, dismissal focus. |
| `portfolixir_web/live/classifications_plan_versions_test.exs` | Plan versions in the editor | 14 | Tables: duplicate name; version gone or changed before the delete (reason, language); confirm question; answer. Single cases for rename with blank name, archived read-only, switch, activate and second click. |
| `portfolixir_web/live/classifications_position_targets_test.exs` | Position targets in the plan editor | 8 | Shared setup of one tree with two securities. Refusal by name as two rows (stale, second category); one copy case for category and position targets; six single cases, the registered position-sum pin among them. |
| `portfolixir_web/live/classifications_result_reload_test.exs` | Figures reload after an edit of the tree | 3 | One page, one table of edits (delete, drag, bulk move, unassign, new parent) each naming its row and seeing busy, then the figure; two single cases for overlapping reloads and restart. |
| `portfolixir_web/live/classifications_view_cash_test.exs` | The view's cash target row | 6 | Deleting a plan beside and without a cash target as one table, with the prefilled weight before and Create plan after; five single cases for save, clear, refusal, version and address. |
| `portfolixir_web/live/classifications_view_scope_test.exs` | The classification page under a view | 13 | One shared two-view world. One case reads scoped figures, rows, toggle and empty category; one the Unsorted row; one the built-in tree without editor and cash form; ten single cases for switching, degraded view, German. |
| `portfolixir_web/live/delete_preview_dialog_live_test.exs` | Deleting through the delete dialog on its pages | 8 | The two list cases and the two refusal cases each become one; the held-rule case also refutes the confirm button on the classification step; the rest stay single. |
| `portfolixir_web/live/policy_rule_reference_live_test.exs` | A delete refused because a rule names the record | 1 | One world with a rule per kind; a table over security, view and category names the refused record, its rule links and what stays stored. |
| `portfolixir_web/live/snapshots_live_test.exs` | The Snapshots page | 12 | One costly world with two unquoted positions drawn once per language for the whole comparison; row-menu delete; refused save; the form's address as open, unknown by patches, closed after save; six single cases. |
| `portfolixir_web/components/category_excluded_note_test.exs` (new) | The note of members left out of cost and result | 4 | Rendered from plain member maps. Tables: lead sentence (count, paid elsewhere, in Value, language); single member; disclosure line (cost or reason, language); amounts as own cells while the line wraps. |
| `portfolixir_web/dashboard/widgets/snapshot_comparison_test.exs` (new) | SnapshotComparison.body/1 | 4 | Rendered from one plain comparison map with overrides. Recovery table (state, sentence, tone); cost group absent at zero; gap note as attention; nothing to compare with quiet dashes. |
| `portfolixir_web/live/delete_preview_dialog_test.exs` (new) | DeletePreviewDialog.dialog/1 | 2 | Rendered in German from plain preview maps: one case for the list of what goes and stays, one for the refusal that names its rules. |
| `browser/classification_tree_test.exs` (new) | Layout of the classification tree and the plan editor | 2 | One walk at phone and desktop width over one tree: columns aligned under the head, notes wrap, amounts unbroken, row handles visible; one case that refused result and focused heading stand clear of the top bar. |

Unchanged (3): `portfolixir_web/live/classifications_plan_sum_property_test.exs`, `portfolixir_web/live/target_weight_legacy_test.exs`, `portfolixir_web/live_session_expiry_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir_web/live/allocation_zero_value_drift_live_test.exs` | `portfolixir_web/live/allocation_positions_mode_test.exs`, `portfolixir_web/live/classifications_plan_save_test.exs` |
| `portfolixir_web/live/buckets_live_view_save_test.exs` | `portfolixir_web/live/buckets_live_test.exs`, `portfolixir/buckets/views_test.exs` |
| `portfolixir_web/live/classification_cost_tooltip_test.exs` | `portfolixir_web/live/classification_tree_rows_test.exs` |
| `portfolixir_web/live/classifications_explanations_live_test.exs` | `portfolixir_web/live/classification_tree_rows_test.exs` |
| `portfolixir_web/live/classifications_negative_holdings_test.exs` | `portfolixir_web/live/classification_tree_rows_test.exs` |
| `portfolixir_web/live/classifications_partial_value_test.exs` | `portfolixir_web/live/classification_tree_rows_test.exs`, `browser/classification_tree_test.exs` |
| `portfolixir_web/live/classifications_polish_live_test.exs` | `portfolixir_web/live/classifications_plan_versions_test.exs`, `portfolixir_web/live/classifications_plan_save_test.exs`, `portfolixir_web/live/classifications_live_test.exs` |
| `portfolixir_web/live/copy_dialog_states_live_test.exs` | `portfolixir_web/live/classifications_plan_save_test.exs`, `portfolixir_web/live/wealth_positions_trade_price_test.exs`, `portfolixir_web/live/navigation_test.exs`, `portfolixir_web/live/dashboard_anatomy_test.exs`, `portfolixir_web/live/portfolio_accounts_live_test.exs`, `browser/info_tips_placement_test.exs`, `portfolixir_web/live/contribution_table_component_test.exs`, `portfolixir_web/transactions/booking_delete_dialog_test.exs`, `portfolixir_web/live/transaction_edit_live_test.exs`, `portfolixir_web/live/performance_stale_serve_test.exs`, `portfolixir_web/live/securities_split_wizard_test.exs`, `portfolixir_web/live/securities_vanished_row_test.exs`, `portfolixir_web/live/risk_policy_rules_live_test.exs`, `invariants/microcopy_voice_test.exs`, `browser/classification_tree_test.exs` |
| `portfolixir_web/live/floor_second_pass_live_test.exs` | `portfolixir_web/live/transaction_delete_live_test.exs`, `portfolixir_web/live/transaction_notes_drawer_live_test.exs`, `portfolixir_web/live/portfolio_accounts_live_test.exs`, `portfolixir_web/live/buckets_live_test.exs`, `portfolixir_web/live/classifications_live_test.exs`, `portfolixir_web/live/risk_policy_rules_live_test.exs`, `portfolixir_web/live/accounts_merge_records_live_test.exs` |
| `portfolixir_web/live/snapshots_explanations_live_test.exs` | `portfolixir_web/live/snapshots_live_test.exs` |
| `portfolixir_web/live/snapshots_form_address_test.exs` | `portfolixir_web/live/snapshots_live_test.exs` |
| `portfolixir_web/live/views_explanations_live_test.exs` | `portfolixir_web/live/buckets_live_test.exs` |

### Steps

1. **Drop the nine cases that a twin holds.** 9 files, 9 to 0 cases, 1 s saved, risk low. First: delete_preview_dialog_live:367 refutes the confirm button on its classification step, the one assertion policy_rule_reference:65 has alone. The nine: allocation_zero:110, buckets:336, classifications_live:46 and :278, plan_versions:149, result_reload:197, snapshots:271, copy_dialog:285, policy_rule_reference:65.
   - *Skeptic:* Before the drop, add the three lines to view_cash:393, the plain-booking row en and de to the booking delete dialog's journal table, the malformed delete with the unchanged count to snapshots_live:177, and the kept classification to delete_preview:367.
2. **Unknown form addresses by patch, without waiting.** 3 files, 5 to 4 cases, 1.3 s saved, risk low. First: widget_links_arrive_test already measures the arrival at the plan editor; it needs a row for the built-in tree's note before the CSS regexes of :169 go.
3. **Render the note of excluded members as a component.** 1 files, 12 to 4 cases, 2.2 s saved, risk medium. First: excluded_note/1 and its private helpers move unchanged from classifications_live.ex into a public component module. classifications_live:1681 and :1914 stay as the page's wiring, and category_result_test holds the reasons.
4. **Snapshot comparison states as a component table.** 2 files, 9 to 4 cases, 1.9 s saved, risk low. First: snapshot_transaction_costs_test holds only partly recovered today: add rows for recovered, behind before costs, and an all-cash snapshot with a later costed trade (snapshots_live:143).
5. **One file for the Snapshots page.** 3 files, 22 to 11 cases, 2.4 s saved, risk low.
6. **Plan-editor cases leave classifications_live.** 6 files, 14 to 0 cases, 2.4 s saved, risk low. First: view_cash:143 asserts the prefilled weight and the returning Create plan; plan_sum_test gets a row mixing an explicit root with a blank parent (:1052); :44, :61 and :74 there, with the property, hold :880 and :949.
7. **Plan versions as tables.** 2 files, 24 to 14 cases, 0.9 s saved, risk low. First: The domain's plan_versions_test:145 already archives the previously active plan; check it also covers a named view before page case :79 goes.
   - *Skeptic:* Use two tables: version gone, and version changed meanwhile. That is one case more than the design counts.
8. **One snapshot-free delete dialog: component in German, pages once.** 2 files, 14 to 11 cases, 0.6 s saved, risk low. First: The two component cases of delete_preview_dialog_test, before :645 and policy_rule_reference:290 go.
9. **Buckets and views in one page file.** 4 files, 26 to 12 cases, 0.8 s saved, risk low. First: buckets/views_test holds that a refused definition changes neither name nor sets, before view_save:93 goes.
   - *Skeptic:* Name test/portfolixir/buckets/view_definition_journal_test.exs:90 as the holder: it reads that a refused save leaves the include-all flag, both sets and the journal unchanged. Keep one page line that the refused save shows its sentence. The rule finding in view_save:93 follows from the unchanged view.
10. **The page under a view, and its cash row.** 2 files, 25 to 19 cases, 1.1 s saved, risk low. First: view_scope:1093 refutes the cash form on the built-in tree, before view_cash:502 goes.
11. **Tree rows and their figures in one file.** 8 files, 15 to 10 cases, 0.7 s saved, risk low. First: The register in page_figures_have_a_twin_test names classifications_partial_value_test and its case title as a pin: keep the title and change the path in the same commit.
12. **Plan saves and refusals as two tables.** 5 files, 27 to 17 cases, 1.4 s saved, risk medium. First: targets_edit_plan_test holds the copy over a category row beside unchanged positions (plan_save:314) and a position above 100 % refused whole. targets_test:792 already holds the cleared last position.
   - *Skeptic:* Point at today's holders in test/portfolixir/portfolios/targets_test.exs (the edit_plan cases around :792, :863, :908 and :959), or state the split of that file as a prerequisite.
   - *Skeptic:* Keep the built-in heading's half as its own case in a file that is sync or in the group, for example classifications_live_test.exs, or give classifications_plan_save_test.exs the group.
13. **The classification page, its list, links and reload.** 6 files, 37 to 22 cases, 1.7 s saved, risk medium.
   - *Skeptic:* Name :158 and :212 as the two single cases beside the table, give each row a fresh mount or put the delete last, and keep the 'busy on load' line.
14. **Dissolve the two review-named files into the surfaces they correct.** 3 files, 30 to 15 cases, 2.1 s saved, risk medium. First: Component rows for the contribution line, split delete sentence, total card's period and merge records stand before their page cases go; steps for plan saves and buckets are done. portfolio_accounts_live drops :853 and :1427 only after floor:338 and :303 arrive there.
   - *Skeptic:* Make it a prerequisite of the step: each moved case uses ISINs no other async test writes. The search fake's Arbolia listing needs its own entry, as the fake already has for two others, or the case stays in a sync file.
   - *Skeptic:* Add those lines to wealth_positions_trade_price_test.exs:119 before copy_dialog:72 goes.
15. **A browser walk replaces the stylesheet regexes of tree and editor.** 3 files, 3 to 2 cases, 0 s saved, risk medium. First: The walk measures each layout and is seen to fail once with its rule removed. Earlier steps carry the regexes inside merged cases along until this one.
   - *Skeptic:* List each as a named measurement of the walk and remove its regex only in the commit in which that measurement has been seen to fail.

### Helpers that exist in copies

- open/2: live, then render_async (also live_drained): 11 copies, to `support/live_helpers.ex (new)`.
- text/1 or squish/1: an element's text with whitespace folded: 15 copies, to `support/live_helpers.ex (new)`.
- menu_click/3: open a row menu and press an entry: 4 copies, to `support/live_helpers.ex (new)`.
- plan_world and stored_rows: a tree with categories, a stored plan, and its rows read back: 8 copies, to `support/fixtures/plan_fixtures.ex (new, shared with the domain's targets tests)`.
- category!, assign!: a category in a tree and a security filed in it: 8 copies, to `support/fixtures/world_fixtures.ex`.
- rule!: a policy rule on a subject: 3 copies, to `support/fixtures/world_fixtures.ex`.
- german/1: a connection with the German locale cookie: 10 copies, to `support/preference_cookie_helpers.ex`.
- api_conn: a connection with bearer token and JSON headers: 5 copies, to `support/conn_case.ex`.
- The snapshot world with a costed trade after the as-of date: 3 copies, to `portfolixir_web/live/snapshots_live_test.exs`.

## Gates

74 files, 384 cases today; 63 files, 228 cases in the target (231 after the skeptic's additions). Estimated change of test time: +110 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `invariants/blast_radius_widening_test.exs` | radius resolvers widen by default | 1 | One case over the resolver list: last clause is a catch-all, answers :all, and no catch-all answers []. The three currency sets (81) stay pinned by behaviour in performance_blast_radius_test.exs:146 and :179. |
| `invariants/cascade_removals_test.exs` | cascading foreign keys are journaled per row | 2 | One case comparing pg_constraint with the registry (missing, twice, stale, reshaped, two known keys); one case for the removals' functions and the portfolio that no path deletes. 34 is a subset of 51. |
| `invariants/chart_language_css_test.exs` | chart colour and line language in the stylesheet | 7 | 47 and 59 become one token case; the single cases stay and read through the shared stylesheet helper; 117 becomes a measured row in test/browser/cycle_chart_test.exs. |
| `invariants/clock_today_test.exs` | the day comes from Portfolixir.Clock | 2 | Same two cases, the scan and its attack, on the shared parse of lib/. |
| `invariants/web_tasks_capped_test.exs` | web tasks run through the capped helper | 2 | Same two cases, the scan and its attack, on the shared parse of lib/. |
| `invariants/phx_value_value_test.exs` | no phx-value-value attribute | 2 | Same two cases, the scan and its attack, on the shared parse of lib/. |
| `invariants/context_web_boundary_test.exs` | contexts do not depend on the web layer | 1 | One case: unregistered and stale references of one scan against the registry, each list with its own message. |
| `invariants/csp_inline_script_test.exs` | inline script sources the policy cannot see | 2 | No inline handler or javascript: URL; no innerHTML assignment. 35 and 55 become lines in content_security_policy_test.exs, which reads the header and every inline script of the answered page. |
| `invariants/css_accent_contrast_test.exs` | contrast of ink on its ground | 3 | One table ink x ground x theme block with its minimum ratio (29, 58, 164, 202, 265); 86 alone; 106 with two cue rows. Each failure names the pair, the theme and the ratio. |
| `invariants/css_theme_token_parity_test.exs` | design tokens in every theme block | 8 | 53, 74, 157, 177 stay; one token table value per theme block (108, 149, number colours 38, spacing 24); number colours 77; spacing 48 and 53 rewritten to read every rule. |
| `invariants/derived_never_a_write_source_test.exs` | derived rows never feed a write | 2 | One case for the scan (offenders, stale entries); one attack table with one more hit row. 133 goes; the alias case 222 moves to source_aliases_test.exs. |
| `invariants/destructive_confirmations_test.exs` | destructive controls ask unconditionally | 1 | The site table stays. The layout's listener (67) is measured in test/browser/shared_components_test.exs: a dismissed question deletes nothing. |
| `invariants/displayed_dates_test.exs` | dates shown and dates entered | 3 | The scan of shown dates and its attack on the shared parse, plus the ban on native date inputs. |
| `invariants/float_island_test.exs` | the registered float operations | 2 | The registry scan; one attack table source, expected operations (78 split into rows, 103). |
| `invariants/has_target_decided_once_test.exs` | has a target is decided by the domain | 2 | The scan, with the four screens it must see; one attack table line, expected hit or pass, with the line number checked in the two-line row. |
| `invariants/identity_freeze_writers_test.exs` | writers of frozen identities | 9 | 194 and 347 become one case; the other cases stay, all on the shared parse; attack sources stay inline. |
| `invariants/import_hash_writers_test.exs` | writers of the import hash | 5 | Source scan only and async, on the shared parse: 74, 89, 98, 408, 420. The message of 408 names the merge tests that hold the behaviour. |
| `invariants/lifecycle_foreign_key_dispositions_test.exs` | merge and delete disposition per foreign key | 3 | 30, 68 and 112. 83 is a subset of 112, which refuses every cascading action; an empty enumeration already fails 30 through its stale list. |
| `invariants/mcp_dependency_allowlist_test.exs` | dependencies of the MCP companion | 1 | One table: runtime list, dev list, no database driver, each with its own message. |
| `invariants/metrics_carry_no_verdict_test.exs` | no verdict word in a metric payload or widget | 2 | Two tables, one generated test per row: routes (seed, paths, keys the walk must reach) and widgets (read, words drawn in both languages, starter, attack). The #1055 assertions of 293 stand in api_v1_contribution_test.exs:620. |
| `invariants/microcopy_voice_test.exs` | voice of the interface texts | 3 | One table catalogue file, msgid or msgstr, forbidden pattern (21, 32, 58, 80); the running-action labels (111); the ellipsis rule arriving from copy_dialog_states_live_test.exs:1400. |
| `invariants/native_dialog_test.exs` | dialogs are native and opened by the hook | 2 | 21 and 41. The re-open after a patch (54) is walked in info_tips_placement_test.exs:65, whose merge dialog is patched by its form and then clicked again. |
| `invariants/page_figures_have_a_twin_test.exs` | every page figure has an API twin | 5 | One scan case (612, 637, 713); 646 on the registry alone; one attack table (671, 719, 792); 736; 803. |
| `invariants/row_menu_keyboard_test.exs` | one row menu hook, one kebab | 2 | 20, and 80 reduced to its scan (no kebab outside AppShell, no generic name). The key pattern (38) becomes key rows in test/browser/securities_polish_test.exs. |
| `invariants/scope_b1_no_stored_credentials_test.exs` | no stored credentials | 7 | 109 and 220 read the settings scan once; 169 and 192 become one attack table; the five others stay. |
| `invariants/scope_b2_outbound_chokepoint_test.exs` | outbound requests of the app | 20 | One scan case for modules, hosts and stale entries (487, 504, 522); tables 581+622 and 765+780; 984 through outbound_violations; the hosts_for lines of 1096 join 1074; companion cases stand in their own file. |
| `invariants/scope_b2_companion_egress_test.exs` (new) | outbound requests of the MCP companion | 9 | The TypeScript scan and its attack tables as they stand: 794, 822, 837, 1383, 1419, 1439, 1488, 1509, 1527. Registered in scope_b7 beside the Elixir half. |
| `invariants/scope_b3_dependency_classes_test.exs` | dependency classes | 8 | 148 and 161 one case, 250 and 276 one table; 373 rewritten; the rest stays. |
| `invariants/scope_b4_non_goal_names_test.exs` | no name for a non-goal, a gate or XML | 4 | One pass over the live names (293, 424, b6:206); one matcher table caught or passed (348, 377, b6:335); 354 gates against vocabulary; 408 event extraction. |
| `invariants/scope_b5_system_writers_and_schedulers_test.exs` | system writers and schedulers | 9 | 276 and 307 become one table of self-scheduling forms; the rest stays on the shared parse. |
| `invariants/scope_b6_intake_formats_test.exs` | intake formats | 9 | One parser table body, filename, refused or parsed (113, 132); the page, upload, decoder and matcher cases stay; the name scan goes to scope_b4. Can run async. |
| `invariants/scope_b7_gate_registry_test.exs` | registry of the gates' backstops | 9 | 136, 144, 152 one registry case; 234, 247, 266 one attack table; the rest stays; the companion half of scope_b2 is one more entry. |
| `invariants/sweep_tag_test.exs` | sweeping tests carry the sweep tag | 5 | 59, 89 and 116 become one attack table source, tagged or not; 68 keeps only its field label rows; 31, 79, 108 stay. |
| `invariants/web_repo_boundary_test.exs` | the web layer does not use the repo | 2 | The scan, and the attack table with one more row for Reporting.Repo. The alias case 88 moves to source_aliases_test.exs. |
| `invariants/widget_foot_links_test.exs` | links in a widget's foot and body | 3 | One registry case, unregistered and stale (96, 106); one attack case for frame and slots (115, 142); 192 for the body. |
| `invariants/css_unused_rules_test.exs` (new) | stylesheet rules nothing draws | 2 | One table of retired selectors (kpi-strip, key-figures--s, widget__compact, data-form compact) plus every compact class drawn; the attack case 209. |
| `portfolixir/source_aliases_test.exs` (new) | Portfolixir.SourceAliases (test support) | 1 | One table of alias forms (plain, as:, braces, nested) with the module each resolves to. |
| `portfolixir/lifecycle/retired_import_hash_test.exs` (new) | retired import hashes | 7 | The behaviour cases as they stand on one shared world: 148, 301, 460, 479, 526, 557, 615. Apart from import_hash_kind_check_test.exs, whose setup drops the constraint. |
| `browser/touch_and_focus_test.exs` (new) | touch targets and focus rings | 4 | One server and browser. 44 px table page, control, drawn size, hit area; a row menu never covers its kebab; ring table with offset and corner; a focused result or heading stops below the top bar. |
| `browser/page_layout_test.exs` (new) | page layout at 390 and 1200 px | 12 | One seeded world and browser, one table per question: gutters, page width, shown or hidden, phone rows, unbroken names, one-line texts, tab rows, category row, booking drawer, placed boxes, small type, top bar title. |
| `browser/shared_components_test.exs` (new) | shared components as drawn | 4 | Dialog footers stand inside the padding; empty result slots and status regions take no room and stay in the accessibility tree; link voices; a dismissed confirmation deletes nothing. One server and browser. |
| `browser/table_anatomy_test.exs` (new) | table anatomy as drawn | 4 | Pinned subject column with hover and stripe (26, 161); signed and muted cells (75); basis lines and disclosure summaries (111, 182); tooltip sentence in a phone table (201). One server and browser. |
| `browser/chart_axis_test.exs` (new) | chart axis texts as drawn | 4 | Drawn text sizes after resize and patch (29, 141, 239, 293); values inside the plot (68, 239); halo equals its ground in both themes (111, 239); the exported file (185, 293). One server and browser. |

Unchanged (20): `invariants/advisory_fixed_releases_test.exs`, `invariants/browser_walks_settle_test.exs`, `invariants/busy_placeholders_test.exs`, `invariants/control_bar_labelled_controls_test.exs`, `invariants/cost_fold_kind_coverage_test.exs`, `invariants/css_motion_gate_test.exs`, `invariants/css_text_size_adjust_test.exs`, `invariants/css_token_discipline_test.exs`, `invariants/decimal_input_test.exs`, `invariants/decimal_persistence_test.exs`, `invariants/findings_carry_no_action_test.exs`, `invariants/inline_result_dismiss_test.exs`, `invariants/merge_refusal_identifiers_test.exs`, `invariants/no_external_font_host_test.exs`, `invariants/no_pictograph_emoji_test.exs`, `invariants/no_user_agent_read_test.exs`, `invariants/raw_journal_writers_test.exs`, `invariants/review_seed_render_async_test.exs`, `invariants/test_database_collation_test.exs`, `invariants/worktree_deps_guard_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `invariants/css_booking_delete_test.exs` | `browser/page_layout_test.exs` |
| `invariants/css_chart_axis_test.exs` | `browser/chart_axis_test.exs` |
| `invariants/css_closing_act_repairs_test.exs` | `browser/touch_and_focus_test.exs`, `browser/shared_components_test.exs` |
| `invariants/css_dashboard_surface_test.exs` | `browser/widget_anatomy_test.exs`, `invariants/css_unused_rules_test.exs` |
| `invariants/css_floor_second_pass_test.exs` | `browser/touch_and_focus_test.exs`, `browser/page_layout_test.exs`, `browser/shared_components_test.exs`, `browser/table_anatomy_test.exs`, `invariants/css_accent_contrast_test.exs` |
| `invariants/css_history_phone_row_test.exs` | `browser/page_layout_test.exs` |
| `invariants/css_layout_sweep_test.exs` | `browser/page_layout_test.exs`, `browser/benchmark_picker_layout_test.exs` |
| `invariants/css_number_colours_test.exs` | `invariants/css_theme_token_parity_test.exs` |
| `invariants/css_shared_components_test.exs` | `browser/shared_components_test.exs`, `browser/touch_and_focus_test.exs` |
| `invariants/css_spacing_scale_test.exs` | `invariants/css_theme_token_parity_test.exs`, `browser/page_layout_test.exs` |
| `invariants/css_status_region_test.exs` | `browser/shared_components_test.exs` |
| `invariants/css_tables_conformance_test.exs` | `browser/table_anatomy_test.exs` |
| `invariants/css_topbar_title_test.exs` | `browser/page_layout_test.exs` |
| `invariants/css_touch_and_focus_test.exs` | `browser/touch_and_focus_test.exs` |
| `invariants/css_translucent_bands_test.exs` | `browser/stacked_parts_test.exs` |
| `invariants/iso_date_input_test.exs` | `invariants/displayed_dates_test.exs` |
| `invariants/no_compact_form_test.exs` | `portfolixir_web/live/dashboard_dom_ids_test.exs`, `invariants/css_unused_rules_test.exs` |
| `invariants/projection_no_catch_all_test.exs` | `portfolixir/ledger/projection_test.exs` |
| `invariants/soft_hyphen_scope_test.exs` | `portfolixir/localization_test.exs` |
| `invariants/tooltip_dom_construction_test.exs` | `invariants/csp_inline_script_test.exs` |

### Steps

1. **Parse lib/ once per run in a support module held in persistent_term; every AST gate reads it.** 16 files, 134 to 134 cases, 40 s saved, risk low. First: The support module with one case that it holds every lib file and an attack source parses the same way. Hold it in persistent_term: a setup_all context would copy the trees into every case. The sweep tags stay.
   - *Skeptic:* In the same commit teach walks_application? the reader's call, with an attack row, and fill the cache once under a lock.
2. **Merge the cases that repeat one scan of one gate.** 8 files, 78 to 57 cases, 5 s saved, risk low. First: Each merged case keeps one message per list (unregistered, stale, not seen), so the failing one is named.
   - *Skeptic:* Keep the method option check for http.ex in the scan case, or say in the commit that it goes because 581 observes GET. Keep 125 as a line of the scan case with its own message.
3. **Cut import_hash_writers into an async source gate and a domain file.** 1 files, 20 to 12 cases, 7 s saved, risk medium. First: For 182, 203, 281, 319, 353, 378, 492 and 579: the pin in cash_merge, cash_merge_reimport, depot_merge or security_merge tests seen red once with the rule broken. Mostly time leaving the synchronous phase.
   - *Skeptic:* The shared setup builds the base world per case; the held booking stays inside 301.
4. **Move the compact-form rules to the page test and one unused-rules gate.** 2 files, 9 to 2 cases, 0.9 s saved, risk low. First: dashboard_dom_ids_test.exs:176 asserts no compact form over all tiles, with the tile count, and that Widget.frame/1 declares no compact slot.
   - *Skeptic:* Choose one survivor before either step, best the page file, and correct the dashboard-widgets design's target and step to match.
   - *Skeptic:* Change the DESIGN.md line, the docs test's expected string and the moduledoc in the same commit.
5. **Turn the no-verdict walks into a route table and a widget table.** 1 files, 13 to 2 cases, 1 s saved, risk medium. First: One generated test per row, and each row keeps the keys its walk must reach, so a renamed block cannot pass empty. The crash benchmark group stays.
6. **Turn gate self-tests and same-list checks into tables; names for XML join scope_b4.** 10 files, 77 to 59 cases, 0.4 s saved, risk low. First: scope_b4 catches the XML samples of scope_b6:335 before scope_b6:206 and :335 go. The count after includes the ellipsis rule from copy_dialog_states_live_test.exs:1400.
   - *Skeptic:* In one commit: the gate line, the vocabulary entry with a matcher that catches xml inside a token, and scope_b4 as a second backstop of that registry entry. All five samples of scope_b6:335 are seen caught before scope_b6:206 and :335 go.
7. **Drop cases a stricter case or a behaviour test already covers.** 5 files, 16 to 8 cases, 0.1 s saved, risk low. First: Break each rule once and see its twin red: a catch-all clause for projection_test.exs:253, each currency set for performance_blast_radius_test.exs:146 and :179, the hook's updated callback for info_tips_placement_test.exs:65.
8. **Join small gates of one subject; alias forms get their own table.** 7 files, 14 to 11 cases, 0.1 s saved, risk low. First: content_security_policy_test.exs checks every inline script of the answered page for the nonce.
   - *Skeptic:* Add the row to the platform-app target, and update the comment in .unicode-allowlist.txt in the same commit.
9. **Cut scope_b2 into app and companion, move the request rules to their domain tests.** 2 files, 32 to 29 cases, 0.2 s saved, risk medium. First: scope_b7 lists the companion file; http_redirect_test.exs:108 gains the KeyError line of 745; fetcher_test, esplora_test:391 and :455 and esplora_own_url_test:113 seen red for 1096 and 1198.
   - *Skeptic:* Point AGENTS.md to scope_b2_companion_egress_test.exs in the same commit.
10. **Put design tokens and contrast into tables on one stylesheet reader.** 5 files, 28 to 19 cases, 0 s saved, risk low. First: The stylesheet reader in test/support answers tokens per theme block and rules per selector, with one attack source.
11. **Measure touch targets and focus rings in the browser.** 4 files, 26 to 4 cases, -45 s saved, risk medium. First: The browser case module with one server per file. Each row seen red with its CSS rule removed before the stylesheet pin goes, the two rows of quiet_controls_style_test.exs included. Cost lands in the browser job.
   - *Skeptic:* List the file in the tokens, shared components and table steps too. Each step deletes only the cases it has replaced, and the file goes with the last one. Add a case or rows for 344 to table_anatomy_test.exs.
   - *Skeptic:* Settle one owner per control table before these steps. Move the performance-pages addition to touch_and_focus_test.exs, and delete a stylesheet pin only in the commit that shows its row red.
12. **Measure page layout at 390 and 1200 px in the browser.** 6 files, 43 to 12 cases, -60 s saved, risk high. First: Each row seen red with its rule removed. Rows also for area_tabs_design_test.exs:241, allocation_positions_mode_test.exs:407 and forms_alignment_test.exs, whose units rely on these pins. Comments in page tests citing css_layout_sweep follow.
13. **Measure shared components in the browser.** 4 files, 6 to 4 cases, -20 s saved, risk medium. First: Each row seen red with its rule removed; the confirmation walk seen red with the layout's click listener removed.
14. **Measure table anatomy and chart axis texts in the browser.** 2 files, 14 to 8 cases, -35 s saved, risk medium. First: Each row seen red with its rule removed; rows for the thirteen cases of design_conformance_css_test.exs that point at css_tables_conformance; closing_act_layout_test.exs:176 seen red for 219.
15. **Add the last stylesheet pins as rows to walks that already open the page.** 5 files, 6 to 0 cases, -5 s saved, risk medium. First: Rows in widget_anatomy, stacked_parts, cycle_chart, securities_polish (arrows, Home, End, Tab, Escape) and benchmark_picker_layout, each seen red with its rule removed.

### Helpers that exist in copies

- lib source reader: one parse of lib/ per run, with defs, module_attributes, def_name and found?: 12 copies, to `support/lib_source.ex`.
- stylesheet reader: tokens per theme block, rules per selector, block/1: 16 copies, to `support/stylesheet.ex`.
- assert_registry: found against registered, unregistered and stale entries, each with a reason: 7 copies, to `support/registry_assertions.ex`.
- foreign keys from pg_constraint and their comparison with a declared list: 2 copies, to `support/foreign_key_catalog.ex`.
- browser case: start the server on a free port, run the node script, decode its last line: 2 copies, to `support/browser_case.ex`.
- dashboard tiles: seed, sized_items, layouts, page: 2 copies, to `portfolixir_web/live/dashboard_dom_ids_test.exs`.

## Performance pages

33 files, 317 cases today; 32 files, 154 cases in the target (154 after the skeptic's additions). Estimated change of test time: -42 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir_web/components/stacked_chart_parts_test.exs` | PortfolixirWeb.Portfolio.StackedChart: bar, figure, lines, legend, axis | 14 | Tables: round ticks with a shallow dip, legend heads, privacy on and off, index day, German words. Singles: band edges, sign change, Other on top, bar groups, basis lines, TTWROR lines. Shared: one synthetic result builder. |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs` | Wealth's stacked chart wired to the bands read, the address and the clicks | 11 | One EUR and one USD page against the API, one address reload, one click walk with focus events, one table of address to fills, opening series and level, Total, no classification, stale filter, TTWROR lines. |
| `portfolixir_web/live/wealth_axis_start_live_test.exs` | The value axis's start on Wealth and on a security | 4 | Where the switch stands, the choice on the address, a table of worlds (plain, overdrawn) where the Total line meets the stack's top, the security's chart without a switch. |
| `portfolixir_web/live/wealth_period_address_live_test.exs` | The period on Wealth's address | 3 | One walk that checks each link's address and reopens one; a table of arrivals (named period, none, outside the analysis) that store nothing; the browser hand-over. |
| `portfolixir_web/live/performance_period_control_test.exs` | The period control: tokens and custom range | 2 | Labelled groups with exactly one pressed option. One range story on one mount: ISO fields, year chip +10.0, range +21.0, close event, chip, backwards and unreadable dates refused on their field. |
| `portfolixir_web/live/contribution_table_component_test.exs` | PortfolixirWeb.Portfolio.ContributionTable | 12 | Tables: accounts to note sentence per language, row marks and reasons, phone clauses. Singles: failed, empty, busy, tie order, interest note, info tip, German table with phone rows, twins tagged before the ten-row cut. |
| `portfolixir_web/live/performance_contribution_live_test.exs` | Contribution on Wealth agrees with the period badge | 6 | Rows, remainder and sum row against the read and the badge; ten largest and show all; period switch; rapid switches; a booking behind the page; the page's view. |
| `portfolixir_web/dashboard/widgets/performance_section_test.exs` (new) | PerformanceSection: badge, benchmark resolution, overlay, benchmark card | 5 | Badge tone by the money figure's own sign; selectors resolved, unquoted fund included; overlay from its anchor; coverage notes; costs line by count, scope and locale, once the card has left the LiveView. |
| `portfolixir_web/plugs/benchmark_scope_test.exs` (new) | PortfolixirWeb.BenchmarkScope | 3 | Table of query to stored selectors (limit of two, bounds, scale, bare parameter, equal spellings); table of cookie memory, empty choice and unreadable cookie included; order of kept and new choices. |
| `portfolixir_web/live/portfolio_benchmark_live_test.exs` | The benchmark comparison on Wealth | 7 | Two benchmarks drawn and compared; value chart without a line; German page with a late benchmark; covered window; period costs equal the API; a held fund as benchmark; the picker's groups, twins and hidden order field. |
| `portfolixir_web/live/portfolio_data_quality_test.exs` | Data-quality findings on Wealth | 3 | One world with every finding on one mount, a row per finding: order, severity, text, remedy link, fold. German native balances. The no-price link opens the held securities only. |
| `portfolixir_web/dashboard/widgets/data_notes_test.exs` (new) | DataNotes.findings/1 | 1 | Table over the stale, no-price and trade-priced finding, each before and after the holding retires. securities-pages plans the same file under live/dashboard/widgets/; use one path, this directory exists. |
| `portfolixir_web/live/wealth_rate_sync_test.exs` (new) | The exchange-rate sync button on Wealth | 3 | Synchronous, because it swaps the provider in the application environment: busy then confirmed then re-armed, failed inline, a second push asks the provider once. Shared setup: one missing USD rate and a fake provider. |
| `portfolixir_web/live/wealth_kpi_band_test.exs` | Wealth's key figures | 6 | One mount for figures, labels, tips, count-up value and band; the Allocation tab's summary line; tone and sign; multiple n/a; IRR from one year; a page that survives an unsolvable IRR. |
| `portfolixir_web/live/portfolio_live_test.exs` | Wealth's Holdings tab | 6 | TTWROR over two portfolios; reserve, credit and overdrawn accounts; no accounts; the chart's basis line, axes, table and tooltip on one mount; skeletons and the computing cue on both tabs; badge equal to the API. |
| `portfolixir_web/live/wealth_allocation_live_test.exs` (new) | Wealth's Allocation & targets tab: events, address, late answers | 13 | Tables: garbled address values, late answers handed to handle_async. Singles: drift chip, rows and opened category, subtree, slice and centre, a view's plan or none, address round trips, deleted tree, no-op picks. Shared: Strategy world. |
| `portfolixir_web/dashboard/widgets/allocation_test.exs` (new) | PortfolixirWeb.Dashboard.Widgets.Allocation | 7 | body/1 on maps from prepare/1. Tables: target sums, drift tone, position row states, cash row states, flat order. Singles: sunburst with legend and data table, Unassigned with its link and positions. |
| `portfolixir_web/portfolio/category_colors_test.exs` (new) | PortfolixirWeb.Portfolio.CategoryColors | 1 | Table over resolve/1: a stored colour stays, categories without one get distinct palette colours. |
| `portfolixir_web/live/navigation_test.exs` | App shell and navigation | 6 | First-run Overview on one mount; sidebar entries; area tabs; shell and top-bar controls by id, role and name on one mount; table of route to title; browser language against the address. |
| `portfolixir_web/plugs/locale_test.exs` (new) | PortfolixirWeb.Locale | 1 | Table over call/2: query, cookie, session and Accept-Language in, page and session language out; a stale session value loses, an unsupported language falls through. |
| `portfolixir_web/live/view_scope_test.exs` | The active view on Wealth | 9 | Table: default view and choice to active chip. One Everything and one view mount for rows, badge and label. Deleted view by period, by sync, on Allocation, against the API. Set default, two migration notices, view without accounts. |
| `portfolixir_web/plugs/view_scope_test.exs` (new) | PortfolixirWeb.ViewScope | 1 | Table over call/2 with the literal cookie and session names: id, total, malformed, none with a valid, junk or Everything cookie, each to session and cookie. |
| `portfolixir_web/components/view_switcher_test.exs` (new) | PortfolixirWeb.ViewSwitcher | 2 | Names and states: chips, planned mark, manage link, empty prompt, group name in both languages. Table of current path to chip address: the tab and other parameters kept, view replaced. |
| `portfolixir_web/live/wealth_positions_live_test.exs` (new) | Wealth's positions table and phone rows | 5 | Column pick on one mount; table of row to formatted cells per language; table of price source, no price and no rate, summing to the total; phone rows with twins per language, contribution twins included; empty state. |
| `portfolixir_web/live/account_portfolio_twins_test.exs` | Same-named accounts carry their portfolio | 3 | One case per page in one world: Accounts; Transactions, chips first and then the opened drawer on the same mount; Wealth's cash table. |
| `portfolixir_web/live/column_picker_convergence_test.exs` | Every list's column picker | 1 | Table of three routes: toggle, dialog that is no details element, grouped columns and the exact columns offered, close button and Escape with the focus back on the toggle. |
| `portfolixir_web/live/table_scrollers_live_test.exs` | Wide tables own their scroller | 1 | One world and a table of route to table selectors: history, cash, performance, drift; the failing row names its route and table. |
| `portfolixir_web/fetch_site_test.exs` (new) | PortfolixirWeb.FetchSite | 1 | Table over remember?/1: scheme, host, port, Sec-Fetch-Site and Referer to yes or no; lookalike, missing and own Referer, loopback names and addresses, unlabelled HTTPS. |
| `portfolixir_web/preference_cookie_test.exs` (new) | PortfolixirWeb.PreferenceCookie | 2 | A name sent twice reads as no choice, in both orders; over HTTPS only the __Host- name is written and read, Secure, host-only and Path=/. |
| `portfolixir_web/plugs/preference_persistence_test.exs` | Remembered view, benchmark and language across requests and the login | 11 | Tables: foreign queries, return paths, planted cookie by login, choice by login. Singles: foreign link page, LAN link, hooks, one remembered request, login redirect, unsigned cookies, round trip. Synchronous for host and password settings. |

Unchanged (2): `portfolixir_web/live/wealth_stack_memo_hit_live_test.exs`, `portfolixir_web/live/wealth_starters_menu_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir_web/components/stacked_chart_bar_test.exs` | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/info_tips_test.exs` | `browser/info_tips_placement_test.exs`, `browser/info_tips_click_away_test.exs` |
| `portfolixir_web/live/performance_out_of_range_test.exs` | `portfolixir_web/live/wealth_kpi_band_test.exs` |
| `portfolixir_web/live/period_result_one_owner_test.exs` | `portfolixir_web/controllers/api_v1_performance_test.exs`, `portfolixir_web/live/dashboard_widget_figures_test.exs`, `portfolixir_web/live/portfolio_live_test.exs`, `invariants/page_figures_have_a_twin_test.exs` |
| `portfolixir_web/live/privacy_value_base_live_test.exs` | `portfolixir_web/live/privacy_charts_live_test.exs`, `portfolixir_web/components/security_chart_test.exs` |
| `portfolixir_web/live/wealth_explanations_live_test.exs` | `portfolixir_web/live/portfolio_data_quality_test.exs` |
| `portfolixir_web/live/wealth_holdings_columns_test.exs` | `portfolixir_web/live/wealth_positions_live_test.exs` |
| `portfolixir_web/live/wealth_phone_twins_test.exs` | `portfolixir_web/live/wealth_positions_live_test.exs`, `portfolixir_web/live/contribution_table_component_test.exs`, `portfolixir_web/live/wealth_kpi_band_test.exs`, `portfolixir_web/security_names_test.exs`, `portfolixir_web/controllers/api_v1_performance_test.exs` |
| `portfolixir_web/live/wealth_polish_live_test.exs` | `portfolixir_web/live/wealth_allocation_live_test.exs`, `portfolixir_web/live/wealth_positions_live_test.exs`, `browser/wealth_polish_test.exs` |
| `portfolixir_web/live/wealth_polish_pass_test.exs` | `portfolixir_web/live/wealth_rate_sync_test.exs`, `portfolixir_web/live/portfolio_data_quality_test.exs`, `portfolixir_web/components/stacked_chart_parts_test.exs`, `portfolixir_web/live/performance_stale_serve_test.exs` |
| `portfolixir_web/live/wealth_positions_scope_test.exs` | `portfolixir_web/live/view_scope_test.exs`, `portfolixir_web/live/wealth_allocation_live_test.exs` |
| `portfolixir_web/live/wealth_positions_trade_price_test.exs` | `portfolixir_web/live/wealth_positions_live_test.exs` |
| `portfolixir_web/plugs/plain_http_preference_origin_test.exs` | `portfolixir_web/fetch_site_test.exs`, `portfolixir_web/plugs/preference_persistence_test.exs` |
| `portfolixir_web/plugs/server_written_preferences_test.exs` | `portfolixir_web/plugs/preference_persistence_test.exs`, `portfolixir_web/preference_cookie_test.exs`, `portfolixir_web/plugs/session_hardening_test.exs` |

### Steps

1. **Move the stacked chart's drawing rules from Wealth to the component.** 4 files, 18 to 14 cases, 15.4 s saved, risk medium. First: A synthetic result builder in stacked_chart_parts_test.exs with a sign-changing band, sub-categories, a direct band, Other and TTWROR lines; :223 and :1740 keep the absent section basis line.
   - *Skeptic:* Add the breadcrumb lines to "bar groups" in stacked_chart_parts_test.exs, and update the comment in control_bar_test.exs:8 that names the dissolved file.
2. **Merge the stack's page walks.** 1 files, 16 to 11 cases, 3.4 s saved, risk low. First: The focus events and the sort's absence as lines in :1155; the extra direct holding in :515's world; the rate-day helper before :348 goes.
   - *Skeptic:* Let the helper draw from a reserved range that no literal date in test/ uses, and move the merged worlds of steps 3, 7 and 9 onto it before :348 is removed and before portfolio_live_test.exs goes async.
3. **One file for Wealth's positions table.** 6 files, 21 to 6 cases, 3.3 s saved, risk low. First: The browser walk measures the contribution table and its rows on both sides of 820 px before wealth_polish_live_test.exs:170 goes.
4. **Move the contribution table's words and states to its component test.** 6 files, 30 to 18 cases, 2.6 s saved, risk low. First: Component rows: no price stored, one day, German mark, phone remainder, empty state, German table, twins. Browser: bar, band, word breaks, phone alignment. The gate's registry names the merged case.
   - *Skeptic:* Add these four measurements to test/browser/wealth_polish_test.exs before :1107 goes.
5. **Shorten the period, axis-start and masked value-line walks.** 9 files, 18 to 9 cases, 2.5 s saved, risk low. First: The area closing at 0 in security_chart_axis_break_test.exs; focus ring, 44 px and fixed width of the options in the control-bar walk; the two basis sentences in privacy_charts_live_test.exs.
   - *Skeptic:* Two rows in security_chart_axis_break_test.exs: a zero axis reaching below 0 closes at the 0 tick, a cut axis closes at the lowest tick.
6. **Give the allocation widget a component test.** 1 files, 20 to 8 cases, 2.5 s saved, risk medium. First: dashboard/widgets/allocation_test.exs with allocation maps in the engine's shape through prepare/1, and category_colors_test.exs; each table goes red once on a broken row.
7. **One file for the active view, with the plug and the switcher below it.** 5 files, 28 to 12 cases, 2.2 s saved, risk low. First: plugs/view_scope_test.exs and components/view_switcher_test.exs; an Allocation-tab row in locale_switch_address_test.exs; contribution sum and badge in the deleted-view case.
8. **Cut the Allocation tab out of the Wealth page file and merge its cases.** 4 files, 30 to 13 cases, 2.2 s saved, risk medium. First: The allocation component test. The severities of overshoot and stale target in wealth_allocation_explanations_live_test.exs:108; the late-answer table before :280 goes.
9. **Merge the Holdings tab's cases and give the rate sync its own synchronous file, so portfolio_live_test.exs can run async.** 10 files, 30 to 10 cases, 1.6 s saved, risk low. First: A converted account in valuation_test.exs:308; browser reads of the sort heads and the accent stroke; unique view and tree names and the builtin_classifications group before the async switch.
   - *Skeptic:* Add "(1Y)" to the badge case in portfolio_live_test.exs, and name dashboard_m_companions_test.exs:120 and :213 as the standing twins of the widget results.
10. **Move the benchmark plug and section cases to their own files and merge the page's.** 2 files, 21 to 13 cases, 1.5 s saved, risk low. First: plugs/benchmark_scope_test.exs and dashboard/widgets/performance_section_test.exs; one page line for the form's hidden order field.
11. **Read every data-quality finding on one mount.** 6 files, 14 to 4 cases, 1.5 s saved, risk low. First: data_notes_test.exs with the retired rows; the stale-quote link in dashboard_widget_figures_test.exs:232; the negative-quantity chip in allocation_positions_mode_test.exs; the note's gap measured in the browser.
   - *Skeptic:* Put the section heading and the trade-priced note's sentence as lines into the one-mount case before :301, :1070 and :1186 go.
12. **Read the key figures' labels, tips and band on one mount.** 4 files, 12 to 6 cases, 1 s saved, risk low. First: In :60 the MWR label and its tip's name, the raw count-up value, the no-break space and the band's id.
13. **Split the preference rules from their wiring.** 4 files, 31 to 14 cases, 1.1 s saved, risk medium. First: fetch_site_test.exs and preference_cookie_test.exs, each row seen failing against a weakened guard; the socket-session rows in session_hardening_test.exs. A security rule, so its own review.
14. **Merge the shell's cases and drive the info tips in the browser.** 7 files, 22 to 10 cases, 0.5 s saved, risk low. First: Browser: KPI cards keep their place, a Cash flow facet at 390 px, Escape inside a dialog, a patch with the rail collapsed. plugs/locale_test.exs; the depot caption in booking_drawer_live_test.exs:56.
15. **Extract the benchmark card into PerformanceSection and pin its lines there.** 1 files, 2 to 2 cases, 0.6 s saved, risk medium. First: The card's private functions move from portfolio_live.ex to PerformanceSection with the page cases still green; then its rows by count, scope and locale.

### Helpers that exist in copies

- settle/1 (rounds of render_async with one timeout) and the text, attribute and link readers over a rendered view: 9 copies, to `support/live_page_helpers.ex (new)`.
- api/1: a bearer GET that answers the payload's data: 8 copies, to `support/conn_case.ex`.
- strategy_world!: one quoted holding, cash and a Strategy tree with assigned categories, with category! and assign!: 8 copies, to `support/fixtures/world_fixtures.ex`.
- depot_view!: a view that holds one depot through its default bucket: 3 copies, to `support/fixtures/world_fixtures.ex`.
- Portfolio, cash account and depot built by hand instead of base_world/1: 6 copies, to `support/fixtures/world_fixtures.ex (base_world/1 exists)`.
- Chart geometry: path vertices, polygons and axis ticks as numbers: 4 copies, to `support/chart_geometry.ex (new)`.
- with_ui_password and masked: a password for one test, a connection with the privacy cookie: 5 copies, to `support/preference_cookie_helpers.ex`.

## Platform api

73 files, 396 cases today; 45 files, 190 cases in the target (191 after the skeptic's additions). Estimated change of test time: -29 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir_web/controllers/api/v1/lifecycle_delete_controller_test.exs` | DELETE of accounts, depots and securities | 3 | Table of 409s for cash account and depot by what references them; table of 409s for a security including the quotes-only row whose quote survives; one unreferenced delete, journaled, the repeat 404. |
| `portfolixir_web/controllers/api/v1/lifecycle_freeze_controller_test.exs` | PATCH of a frozen identity field | 2 | Table of the routes that expose a currency, each refused once referenced, one row showing the rename still lands; the remaining field's case single. |
| `portfolixir_web/controllers/api/v1/merged_away_reads_test.exs` | Reads naming a merged-away id | 3 | Three single cases as they stand (reads by id, filters, benchmark id). Which survivor a benchmark id accepts is the catalog's table. |
| `portfolixir_web/controllers/api/v1/sale_hindsight_controller_test.exs` | GET /api/v1/sales/hindsight | 4 | Figures against the engine once; benchmark table (security, rate, echo); filter and refusal table; include= table in one world. No 401 case of its own. |
| `portfolixir_web/controllers/api_v1_bands_test.exs` | The performance bands routes | 4 | One world: three scopes against the engine, one category_id=unclassified read with its echo; the year or period case; the refusal table; the closing single case. The filter's arithmetic is the engine's. |
| `portfolixir_web/controllers/api_v1_benchmark_test.exs` | The benchmark comparison routes | 8 | Merged pairs: figures over three scopes; security benchmark with instruction-like name and standing sentence; refusals; stated figures; the two-rate pair. Three single cases stay, one with a view that leaves an account out. |
| `portfolixir_web/controllers/api_v1_body_shape_test.exs` | The wrapper object of a write body | 2 | Table of every wrapped write by route and key, a non-object refused; one case for a field sent beside the wrapper of PATCH securities, nothing stored. |
| `portfolixir_web/controllers/api_v1_bounded_dates_test.exs` | Dates in write bodies | 2 | One table of dated writers, one out-of-range value each, 422 naming its field, nothing stored, and the in-range control; one edge date stored, answered and journaled alike. Forms of a bad date stay in bounded_date_test. |
| `portfolixir_web/controllers/api_v1_buckets_test.exs` | Buckets and views over the API | 10 | CRUD with the dimension field; refusal table; bucket list; account assignment pair; position overrides pair; view= table over allocation, performance and risk; the remaining cases single. |
| `portfolixir_web/controllers/api_v1_cashflow_facets_test.exs` | The external-flows, costs and realized-gains reads | 4 | One figure per read against its source, plus the basis: currency, a month's total and basis.totals, which the two moved cases asserted. |
| `portfolixir_web/controllers/api_v1_category_results_test.exs` | The category result reads | 5 | Figures with price_source and price_date; view form; excluded members and their reasons in one world; one single case; one refusal table. The dollar world is built by one helper. |
| `portfolixir_web/controllers/api_v1_contract_meta_test.exs` | The contract manifest against router, tools and prompts | 4 | Endpoints, tools and prompts each equal in both directions; entries well-formed. The frozen list of entry 9 goes: git holds it. |
| `portfolixir_web/controllers/api_v1_contract_test.exs` | GET /api/v1/contract | 2 | The served entries, totals and version equal Contract's own, whole; since= table: the last day, the day before, blank, unreadable, non-string. No past entry's wording. |
| `portfolixir_web/controllers/api_v1_contribution_test.exs` | The contribution routes | 8 | Three scopes against the engine in one world; period refusals in one table; the two basis cases joined; single cases for one empty window, currencies and the merged-away name. Shared franc world. |
| `portfolixir_web/controllers/api_v1_decimal_strings_test.exs` | JSON numbers in decimal fields | 3 | Table by route, method, field and number (trade, edit, cash balance, quote row, tax rate, rate list), nothing stored; an 18-digit string stored exactly; integers and nulls outside the families pass. |
| `portfolixir_web/controllers/api_v1_delete_params_test.exs` | Parameters of the DELETE routes | 5 | One router sweep for an unknown key and dry_run, in query and body; the four other cases as they stand. |
| `portfolixir_web/controllers/api_v1_delta_paging_test.exs` | Paging a delta read | 3 | Table of the five delta reads, three rows of one stamp paged by two, each once; a row without limit echoes 10,000 on a small world; the held page; offset beside a cursor refused. |
| `portfolixir_web/controllers/api_v1_delta_reads_test.exs` | since= on the row collections | 6 | One case per read (transactions with fields= and a plain date, securities, notes, events, targets), each with one unreadable since; the time-derived queues ignore it. |
| `portfolixir_web/controllers/api_v1_error_renderer_test.exs` | JSON.errors/1 | 2 | Table of changeset errors rendered as text (array cast, enum, atom list, missing placeholder); table of church_tax_rates values on the insert and update path, each 422 naming the field. |
| `portfolixir_web/controllers/api_v1_holdings_reconcile_test.exs` | POST /api/v1/holdings/reconcile | 4 | One statement holding a match by ISIN, name, pin, an ambiguous, an unmatched and a missing row, in input order; refusal table including the row cap; scope table; nothing persisted. |
| `portfolixir_web/controllers/api_v1_holdings_test.exs` | GET /api/v1/portfolios/:id/holdings | 3 | One world for quantity, cost, price source and gain fields per position; the single case of :453; 404 for an unknown portfolio. |
| `portfolixir_web/controllers/api_v1_id_range_test.exs` | Ids no record can have | 6 | Parser table; list parser; router sweep of path ids; router sweep of one key in query and body, 422 naming it; table of all 18 keys on one route at three depths; attributes left alone. |
| `portfolixir_web/controllers/api_v1_isin_change_test.exs` | ISIN change and identifier aliases | 5 | The change with its alias and journal entry; the collision named by id; 404 unknown security; alias listed and deleted; alias 404 table (another security's, malformed). |
| `portfolixir_web/controllers/api_v1_journal_test.exs` | GET /api/v1/journal | 6 | An API write read back with its envelope; filter table with echoes; unknown filter values refused; the cursor walk; since with each filter; the plain read's order and unreadable since. One backdated fixture. |
| `portfolixir_web/controllers/api_v1_ledger_data_quality_test.exs` | The ledger checks' reads | 6 | One case per check (incomplete split, rate only, cash mismatch, negative holdings, dated ahead, cross-currency transfer): the whole row, note, remedy, nothing written. One stored-row helper. |
| `portfolixir_web/controllers/api_v1_list_limits_test.exs` | limit and truncated on the capped lists | 9 | Parser table; malformed limit over thirteen routes; truncation sweep in one world (1, 1000, none); which rows a cut keeps for quotes, notes, expiring and snapshots, roll-ups; upsert cap; trades without limit. |
| `portfolixir_web/controllers/api_v1_movers_test.exs` | The movers reads | 3 | Both routes against Movers.read/3 per window; defaults and cap; refusal table with the 404s. The basis wording is the engine's. |
| `portfolixir_web/controllers/api_v1_notes_test.exs` | The research log over the API | 7 | Append and list; refusals; thesis state in the detail; the three queues; their parameter table; markers on an entry; author and machine_generated set by the server. |
| `portfolixir_web/controllers/api_v1_period_keys_test.exs` | period= on the twelve performance routes | 1 | Table of twelve routes: one calendar key equals its span spelled out, from and to come first, one unknown key is refused. The vocabulary itself is periods_test's. |
| `portfolixir_web/controllers/api_v1_plans_and_snapshots_test.exs` | Plan versions and depot snapshots | 6 | Plan life cycle from list to delete; the cash target absent from versions and cleared by its route; 404 table including the cash-target row; 422 name table; snapshot life cycle; a gap named. |
| `portfolixir_web/controllers/api_v1_portfolio_deprecation_test.exs` | Portfolio and account master data writes | 3 | Both cases as they stand and the portfolio case of api_v1_test:2005. |
| `portfolixir_web/controllers/api_v1_read_ergonomics_test.exs` | fields, projection, include_positions and min_drift | 8 | fields accepted over three reads; fields refused over three reads; projection; include_positions over valuation and allocation; min_drift on categories; min_drift on position targets; the 70 % measure; whitelists equal the serializers. |
| `portfolixir_web/controllers/api_v1_read_param_bounds_test.exs` | Malformed query parameters of the reads | 6 | Tables for date, text, id, tax_year and integer filters by route and key; one walk over every GET route that sends all malformed filters and peels off each refused key. |
| `portfolixir_web/controllers/api_v1_settings_test.exs` | The default view setting | 2 | Read and set, clear; unknown and malformed ids. No 401 case of its own. |
| `portfolixir_web/controllers/api_v1_splits_test.exs` | The split endpoints | 6 | Preview; booking; one refusal table in one split world, the conflict naming ids and no stored name; delete of the whole event and rebook; delete refusals; PATCH of a split row names the delete. |
| `portfolixir_web/controllers/api_v1_text_bounds_test.exs` | Text in write bodies | 1 | One table of every writer of a name or a free text, one refused value each, 422 naming the field, nothing stored; a control row keeps its line breaks and tabs. |
| `portfolixir_web/controllers/api_v1_trade_returns_test.exs` | The closed trades, open lots and realized gains reads | 8 | Single cases: returns; annualized; currencies and basis by code; a missing leg's reason; the trades read; open lots with their price source; the zero-cost world over every read; fees in and out of each figure. |
| `portfolixir_web/controllers/api_v1_version_test.exs` | GET /api/v1/version | 1 | The answer equals BuildVersion.json/1 and carries every key. |
| `portfolixir_web/controllers/api_v1_test.exs` | Authentication and the first workflow | 3 | Router sweep: every route without a token is 401, one wrong token echoes nothing and the answer names the expected token; portfolio to holding workflow; security create, read, update, delete. |
| `portfolixir_web/controllers/api_v1_quotes_test.exs` (new) | Quote upsert and the quote and rate sync | 3 | Upsert and range; table of sync outcomes by adapter answer; the exchange-rate sync. Not async: the adapter is swapped in the application env, in one setup. |
| `portfolixir_web/controllers/api_v1_transactions_test.exs` (new) | POST, PATCH and GET /api/v1/transactions | 4 | Filters and round trip, one cross-currency 201 with its legs; refusal table with one row per ledger rule (rate only, import hash), nothing stored; the stated-cash identity on every reading; an over-scale amount stored, answered and journaled alike. |
| `portfolixir_web/controllers/api_v1_classifications_test.exs` (new) | Classifications, categories and assignments | 2 | The two cases of api_v1_test:1481 and :1546, unchanged. |
| `portfolixir_web/controllers/api_v1_valuation_test.exs` (new) | The valuation routes of a portfolio, a view and everything | 4 | Portfolio form with prices, cash and an unvalued position; view form with include_positions and its 404; the form without a view; the unvalued cash count over all three. |

Unchanged (2): `portfolixir_web/controllers/api/v1/json_freshness_meta_test.exs`, `portfolixir_web/controllers/api_v1_cash_balance_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir_web/controllers/api/v1/period_result_unpriced_position_test.exs` | `portfolixir/portfolios/performance_test.exs` |
| `portfolixir_web/controllers/api/v1/stored_name_messages_test.exs` | `portfolixir/portfolios/performance/bands_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_trades_test.exs` | `portfolixir/ledger/closed_trade_currency_test.exs`, `portfolixir/portfolios/costs_test.exs`, `portfolixir_web/controllers/api_v1_trade_returns_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_transfer_test.exs` | `portfolixir/ledger/cross_currency_transfer_test.exs`, `portfolixir_web/controllers/api_v1_ledger_data_quality_test.exs` |
| `portfolixir_web/controllers/api_v1_dated_ahead_test.exs` | `portfolixir/ledger/dated_ahead_test.exs`, `portfolixir_web/controllers/api_v1_ledger_data_quality_test.exs` |
| `portfolixir_web/controllers/api_v1_entry_markers_test.exs` | `portfolixir_web/controllers/api_v1_notes_test.exs` |
| `portfolixir_web/controllers/api_v1_fees_in_figures_test.exs` | `portfolixir_web/controllers/api_v1_trade_returns_test.exs` |
| `portfolixir_web/controllers/api_v1_free_text_caps_test.exs` | `portfolixir/input/text_sweep_test.exs`, `portfolixir/knowledge/free_text_legacy_test.exs`, `portfolixir/catalog_test.exs`, `portfolixir_web/controllers/api_v1_text_bounds_test.exs` |
| `portfolixir_web/controllers/api_v1_future_dates_test.exs` | `portfolixir/knowledge/future_dates_test.exs` |
| `portfolixir_web/controllers/api_v1_identifier_shape_test.exs` | `portfolixir/catalog/identifier_aliases_test.exs`, `portfolixir/catalog_test.exs` |
| `portfolixir_web/controllers/api_v1_integer_bounds_test.exs` | `portfolixir_web/controllers/api_v1_read_param_bounds_test.exs` |
| `portfolixir_web/controllers/api_v1_invisible_text_test.exs` | `portfolixir/input/text_sweep_test.exs`, `portfolixir_web/controllers/api_v1_text_bounds_test.exs` |
| `portfolixir_web/controllers/api_v1_journal_since_test.exs` | `portfolixir_web/controllers/api_v1_journal_test.exs` |
| `portfolixir_web/controllers/api_v1_ledger_amount_bounds_test.exs` | `portfolixir/input/bounded_decimal_sweep_test.exs`, `portfolixir_web/controllers/api_v1_transactions_test.exs` |
| `portfolixir_web/controllers/api_v1_list_truncation_test.exs` | `portfolixir_web/controllers/api_v1_list_limits_test.exs` |
| `portfolixir_web/controllers/api_v1_malformed_filter_test.exs` | `portfolixir_web/controllers/api_v1_read_param_bounds_test.exs` |
| `portfolixir_web/controllers/api_v1_negative_holdings_test.exs` | `portfolixir_web/controllers/api_v1_ledger_data_quality_test.exs` |
| `portfolixir_web/controllers/api_v1_open_lots_trade_price_test.exs` | `portfolixir_web/controllers/api_v1_trade_returns_test.exs` |
| `portfolixir_web/controllers/api_v1_polish_pass_test.exs` | `portfolixir/knowledge_test.exs`, `portfolixir/catalog/quotes_manual_summary_test.exs`, `portfolixir/portfolios/performance/benchmark_test.exs`, `portfolixir_web/controllers/api_v1_test.exs`, `portfolixir_web/controllers/api_v1_body_shape_test.exs`, `portfolixir/docs_api_and_mcp_test.exs` |
| `portfolixir_web/controllers/api_v1_price_on_day_test.exs` | `portfolixir/ledger/price_on_day_test.exs` |
| `portfolixir_web/controllers/api_v1_provenance_test.exs` | `portfolixir_web/controllers/api_v1_transactions_test.exs`, `portfolixir_web/controllers/api_v1_notes_test.exs`, `portfolixir/catalog_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs` | `portfolixir/ledger/settlement_guard_test.exs`, `portfolixir/ledger/ledger_data_quality_reads_test.exs`, `portfolixir_web/controllers/api_v1_transactions_test.exs` |
| `portfolixir_web/controllers/api_v1_risk_top_n_test.exs` | `portfolixir/portfolios/risk_test.exs` |
| `portfolixir_web/controllers/api_v1_split_delete_test.exs` | `portfolixir_web/controllers/api_v1_splits_test.exs` |
| `portfolixir_web/controllers/api_v1_split_pooled_lots_test.exs` | `portfolixir/ledger/trade_matcher_test.exs`, `portfolixir/ledger_trades_test.exs`, `portfolixir/portfolios/realized_gains_test.exs`, `portfolixir/ledger/sell_consumption_preview_test.exs` |
| `portfolixir_web/controllers/api_v1_split_row_test.exs` | `portfolixir/ledger/split_row_update_test.exs` |
| `portfolixir_web/controllers/api_v1_stated_cash_test.exs` | `portfolixir/ledger/stated_cash_test.exs`, `portfolixir_web/controllers/api_v1_transactions_test.exs` |
| `portfolixir_web/controllers/api_v1_total_valuation_test.exs` | `portfolixir_web/controllers/api_v1_valuation_test.exs`, `portfolixir/portfolios/view_valuation_test.exs` |
| `portfolixir_web/controllers/api_v1_unvalued_cash_count_test.exs` | `portfolixir_web/controllers/api_v1_valuation_test.exs`, `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir_web/controllers/api_v1_view_scope_ergonomics_test.exs` | `portfolixir_web/controllers/api_v1_valuation_test.exs`, `portfolixir_web/controllers/api_v1_read_ergonomics_test.exs` |
| `portfolixir_web/controllers/api_v1_view_valuation_test.exs` | `portfolixir_web/controllers/api_v1_valuation_test.exs` |
| `portfolixir_web/controllers/api_v1_zero_cost_basis_test.exs` | `portfolixir_web/controllers/api_v1_trade_returns_test.exs` |

### Steps

1. **Vary bands wording and period keys in the engine, not over HTTP.** 3 files, 4 to 1 cases, 9.4 s saved, risk low. First: bands_test:1356 gives its tree and categories instruction-like names and refutes them in every basis string over level, scale, parent, leaf, unclassified and requested classification. periods_test already holds all nine keys.
   - *Skeptic:* Give the tree, category and view of the kept api_v1_bands world instruction-like names, and refute them in the encoded computation_basis of all three forms. It is one line in a case that stays.
2. **Prove the id guard with one key per route and one table of keys.** 1 files, 10 to 6 cases, 7.1 s saved, risk low. First: The table of all 18 keys on one route (query, body, inside a wrapper, list form), and the route sweep asserting 422 naming the key instead of only below 500.
3. **Walk every read with all malformed filters at once and peel off the refused ones.** 4 files, 8 to 6 cases, 5.3 s saved, risk medium. First: Show the walk failing once on a read made to skip DateParam, so that peeling is known to reach a key behind another refusal; the second far date is a row of bounded_date_test.
   - *Skeptic:* The walk fails unless it ends in a 2xx or in a 404 listed by route, with every sent key accounted for as refused by name or as not read by that route. It collects failures per route and key and reports them together. It sends both far dates. Add one separate case for the valid, empty and unknown filter values of the holdings and tax reads; it is another cause and does not belong in the refusal table (one case more than the design counts).
4. **One paging table for the five delta reads, without the 10,000-row insert.** 4 files, 21 to 9 cases, 0.9 s saved, risk low. First: SinceParam table with the malformed cursors and the year before 1; targets_test row for a plan activation seen by the cut; docs_api_and_mcp_test line for pull-only and B3.7; delta_paging:301 needs no new row, list_truncation:52 has it.
   - *Skeptic:* In this step, before :301 goes, add to the truncation sweep: limit equal to the row count answers truncated false; the row count equals the limit; no has_more on a plain read; each swept read's stated default instead of is_integer. A plain unit table for ListLimit.page/2 at count below, equal to and above the limit is cheaper still for the first one.
5. **One 401 sweep, and api_v1_test cut by route with the adapter swap on its own.** 8 files, 30 to 17 cases, 0.1 s saved, risk medium. First: The shared API case module. The sweep gives each request its own remote_ip: a missing token counts as a failure and would lock 127.0.0.1. Later steps drop their 401s against this sweep. Then api_v1_test can run async.
   - *Skeptic:* Add the 200 row with the exact empty envelope. Use one IPv4 address, or one /64, per request. Remove the sweep's rows and its new-sources bucket on exit, as test/portfolixir_web/plugs/api_throttle_bounded_table_test.exs does.
6. **Bands, benchmark, contribution and risk: each scope once, arithmetic below.** 6 files, 35 to 20 cases, 2 s saved, risk medium. First: Rows below: risk_test for the top_n cap and fixed correlation set, performance_test for an unpriced holding's first price, benchmark_test for an unflagged held fund and the rate's scale and short echo.
   - *Skeptic:* Name both cases in the shape in place of the year or period case. Add the category_id=<id> read with its numeric echo and the direct:<id> band to the one-world case.
7. **Contract test compares the served manifest with the manifest.** 2 files, 6 to 2 cases, 0.05 s saved, risk low. First: The case asserting that the served entries equal Contract.entries(), field by field, before the 3,100 lines on past entries' wording go. contract_meta keeps its four cases (6 in all).
8. **List limits, truncation and the journal in two files.** 4 files, 25 to 15 cases, 0.3 s saved, risk low. First: The truncation sweep reads each route with limit 1, 1000 and none in one world; the journal joins the malformed-limit table before its source grep goes.
   - *Skeptic:* Write the over-cap row into the journal's filter table before :119 and :134 go.
9. **One valuation file, and one table per slimming parameter.** 6 files, 24 to 12 cases, 0.6 s saved, risk low. First: view_valuation_test: an include-all view equals no view; valuation_test: the unvalued cash count inside a view's scope.
10. **Holdings and trades reads: figures in the matcher, one read each here.** 8 files, 28 to 11 cases, 0.8 s saved, risk medium. First: Compare each moving money case figure by figure with closed_trade_currency_test:496, :791, :872, :1304 and costs_test:170; add the row annualizing a foreign trade over its own currency.
   - *Skeptic:* Assert the two terms on both reads in the rewritten basis case, or by equality with Ledger.trade_fees_basis/0 plus one wording test on that function. Add one line to the portfolio form in api_v1_valuation_test.exs: total_with_cash equals the performance read's end_value.
11. **Reconcile, plans, hindsight, notes and movers: one world per route.** 8 files, 47 to 24 cases, 0.8 s saved, risk low. First: plan_versions_test: the cash-target row refused by delete, duplicate, activate and rename; knowledge_test: source link counted in code points, unreviewed ties by id; movers_test: the contribution basis claims.
12. **Buckets, category results and cash-flow facets: refusals as tables.** 3 files, 32 to 19 cases, 0.3 s saved, risk low. First: view_definition_journal_test: deleting a bucket with a stored set that breaks the exclusive rule; the facets' basis currency, a month's total and basis.totals asserted in the cases that stay.
13. **Lifecycle deletes, freezes and splits: one file per route.** 8 files, 32 to 14 cases, 0.4 s saved, risk medium. First: benchmark_security_test: a merge chain whose survivor was deleted; ledger_trades_test, realized_gains_test and sell_consumption_preview_test: one pooled split world each with the exact sums 200 and 100.
14. **Booking rules in the ledger, one transactions file and one file of checks here.** 9 files, 40 to 10 cases, 0.3 s saved, risk high. First: settlement_guard_test: security amount beside the rate, both amounts cleared by null and by blank. stated_cash_test: settlement amount no exemption, legs kept, legless row at a moving rate, move into one currency. decimal sweep: a positive amount rounding to zero. Checks: the one-currency row past the rule.
15. **Text, date, decimal and identifier rules at the changeset, one writer table each here.** 13 files, 54 to 20 cases, 0.4 s saved, risk medium. First: text_sweep_test runs each changeset with an over-cap, NUL and hidden character, and checks the database caps by column. identifier_aliases_test and catalog_test: lookalike and wrong-digit shapes, attributes merge, size bound and logo keys.
- *Skeptic, on "Helper: the world with a second currency and its stored rates, moved to WorldFixtures":* The helper takes the rate date or the currency as a required argument, and its doc names the rule. The files stay serial until each has a key of its own.

### Helpers that exist in copies

- Authenticated JSON connection with get, post, patch, put and delete (71 of the unit's 73 files write the token header themselves): 21 copies, to `support/api_case.ex`.
- The router's /api/v1 routes by method, with path parameters filled from a world or an unknown id: 4 copies, to `support/api_case.ex`.
- A view holding one world's depot and cash through one bucket: 8 copies, to `Portfolixir.WorldFixtures`.
- A row stored past the changeset or backdated, with the journal actor set in its transaction: 11 copies, to `Portfolixir.WorldFixtures`.
- The world with a second currency and its stored rates (franc and dollar): 3 copies, to `Portfolixir.WorldFixtures`.

## Imports pages

24 files, 215 cases today; 16 files, 113 cases in the target (114 after the skeptic's additions). Estimated change of test time: -39 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir_web/live/imports_live_test.exs` | The Imports page's own flow: idle, preview opens, bucket tag, confirm, busy state, refused apply, new portfolio record | 7 | Singles: idle, sample preview with selects and plain creations, confirm busy with discard ignored and focus, portfolio record. Tables: refused tags (scope, length, control character), tag outcomes (empty, blank, stale skip, typed), refused apply in both languages. |
| `portfolixir_web/live/imports_account_mapping_live_test.exs` (new) | The account and depot step of the preview: prefill, counts, remember, ambiguous names, nothing to create | 13 | Table: ambiguous names (cash, depot). One case each for missing hint, remember on and off, unchanged prefill with counts and former-name line, merged account, drifted re-export, rows with nothing new, bracketed names. Shared renamed-account world. |
| `portfolixir_web/live/imports_security_mapping_live_test.exs` (new) | The security step of the preview: matched, new, ambiguous and at-risk securities, the picker, ISIN change, leftover configuration | 12 | Table: rows needing no decision because everything is imported, with one new booking as contrast. Two picker cases on one three-security upload. Singles: summaries, acknowledgment, stale decision, ISIN change, leftover configuration, incremental file, failed creation, picks. |
| `portfolixir_web/live/imports_unseen_name_live_test.exs` | Names the stored history does not know: note, wait, release after the dry run | 10 | One renamed-history world. First case covers cash and depot rows; table of names released by the dry run in three worlds; singles for choices kept, stopped run, remembered names and the notes. The probe's counting stays in the domain test. |
| `portfolixir_web/live/imports_recount_live_test.exs` | Counts and amounts between the first pass and the dry run's answer | 4 | One held dry run looked at before and after release: provisional cue, pending amounts, final counts; one stopped run in both languages; singles for the changed target and the late answer. Gate helper from the support module. |
| `portfolixir_web/live/imports_preview_amounts_live_test.exs` | The table of what the confirm books and each account's balance line | 5 | One upload for table and account lines in both languages; one table of balance-line outcomes with the row named; singles for no amount, nothing new and privacy. Sums stay in the domain test, sticky column and widths in the walk. |
| `portfolixir_web/live/imports_file_errors_test.exs` | Files and rows the import refuses, as the page names them | 6 | Table of file errors (encoding, truncated, version shapes, row cap; nothing parked, page alive, German row). Singles: sound file after an error, partial references, warnings region with copy and clamp, refused row with the rest imported, refused but booked. |
| `portfolixir_web/live/imports_correction_live_test.exs` | Booked cash that differs from the file: the section and its lines | 10 | Section in both languages; new settlement and price for sale, purchase and JSON entry; refund, raise and zero lines; the lines the confirm leaves, each with its reason. Matching rules stay in the domain test. |
| `portfolixir_web/live/imports_correction_confirm_live_test.exs` (cut from it by behaviour) | The correction's dialog, confirm and result | 11 | One case per dialog or confirm outcome: confirm with API balances; absorbing balances; price-only result; a confirm before the dry run has compared, one that writes nothing, and the import confirmed without it. |
| `portfolixir_web/live/imports_done_page_live_test.exs` | The done page: what was booked, skipped, unresolved and remembered | 8 | One case per list: refused rows (row and entry wording), former-name counts, skipped records with split-off refunds, one unresolved security, already booked by layer, internal transfers, merged-away rows, remembered names. German as a second assertion, not a second case. |
| `portfolixir_web/live/imports_upload_size_bounds_test.exs` | What the page survives: large files, many notes, name and security caps | 4 | Singles: 6 MB of empty lines refused; 2,000 noted rows preview; account names over and at the cap; 300 securities uploaded and remounted on one parse and one catalog. Each waits for the page's answer, never for a fixed time. |
| `portfolixir_web/live/imports_parked_preview_remount_test.exs` | A parked preview: cost of a later visit, remount, dry run not repeated, removal | 6 | Table: GET under a lowered heap cap with 20,000 short rows or long notes, parked directly. Singles: remount cost, summary restored, rendered page equal, mapping kept until the import, dry run takes no write lock and never runs twice. |
| `portfolixir_web/live/privacy_open_states_test.exs` | Privacy mode in opened states: warnings, drawers and dialogs draw figures as bars | 7 | As today without the booking delete dialog, whose subject is read by the masked case of transaction_delete_consequence_live_test.exs. The refused-purchase world comes from the support module. |
| `portfolixir_web/import_reasons_test.exs` (new) | The sentence for a record no security resolves for | 1 | Table over causes: identifier veto, crossed identifiers, configuration at risk, shared WKN, ticker, name. Each row names its cause and gives the English and German sentence; no internal id. No database. |
| `browser/imports_page_test.exs` | Layout and keyboard on the Imports page at 1200 and 390 px | 3 | Existing amounts walk also measures warnings note, summary cards and mapping rows. New: correction section and its bottom sheet; security picker focus and arrow keys, then the done page's button. One upload per walk, both fonts. |

Unchanged (2): `portfolixir_web/live/imports_held_back_live_test.exs`, `portfolixir_web/live/imports_malformed_mapping_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir_web/live/imports_converter_example_test.exs` | `portfolixir/imports/golden_master_test.exs` |
| `portfolixir_web/live/imports_detached_text_cells_test.exs` | `portfolixir/imports/parser_robustness_test.exs`, `portfolixir_web/live/imports_upload_size_bounds_test.exs`, `portfolixir_web/live/imports_parked_preview_remount_test.exs` |
| `portfolixir_web/live/imports_entry_label_live_test.exs` | `portfolixir_web/live/imports_correction_live_test.exs`, `portfolixir_web/live/imports_done_page_live_test.exs` |
| `portfolixir_web/live/imports_explanations_live_test.exs` | `portfolixir_web/live/imports_account_mapping_live_test.exs`, `portfolixir_web/live/imports_security_mapping_live_test.exs`, `portfolixir_web/live/imports_file_errors_test.exs` |
| `portfolixir_web/live/imports_parked_preview_cost_test.exs` | `portfolixir_web/live/imports_parked_preview_remount_test.exs`, `portfolixir/imports/preview_store_test.exs` |
| `portfolixir_web/live/imports_polish_live_test.exs` | `portfolixir_web/live/imports_security_mapping_live_test.exs`, `portfolixir_web/live/imports_file_errors_test.exs`, `portfolixir/imports/portfolio_performance/json_parser_test.exs`, `portfolixir/imports/portfolio_performance/csv_parser_test.exs` |
| `portfolixir_web/live/imports_preview_dry_run_test.exs` | `portfolixir_web/live/imports_parked_preview_remount_test.exs` |
| `portfolixir_web/live/imports_preview_surface_live_test.exs` | `portfolixir_web/live/imports_live_test.exs`, `portfolixir_web/live/imports_account_mapping_live_test.exs`, `portfolixir_web/live/imports_done_page_live_test.exs`, `portfolixir_web/import_reasons_test.exs`, `portfolixir/imports/preview_amounts_test.exs`, `browser/imports_page_test.exs` |
| `portfolixir_web/live/imports_refund_row_errors_live_test.exs` | `portfolixir/imports/portfolio_performance/json_parser_test.exs`, `portfolixir/imports/portfolio_performance/csv_parser_test.exs` |
| `portfolixir_web/live/imports_refused_booked_live_test.exs` | `portfolixir_web/live/imports_file_errors_test.exs` |
| `portfolixir_web/live/imports_security_mapping_bound_test.exs` | `portfolixir_web/live/imports_upload_size_bounds_test.exs` |
| `portfolixir_web/live/imports_security_picker_live_test.exs` | `portfolixir_web/live/imports_security_mapping_live_test.exs`, `browser/imports_page_test.exs` |

### Steps

1. **Large exports: test the off-heap bytes at the parser and stop the fixed waits.** 3 files, 5 to 2 cases, 18.2 s saved, risk low. First: Parser table on the off-heap bytes a parsed preview holds: CSV notes of 64, 65 and 100 bytes, JSON security name of 67 bytes; seen failing with the copying of cells removed.
2. **One file for the parked preview: later visits, remount, dry run.** 6 files, 9 to 6 cases, 8.9 s saved, risk medium. First: preview_store_test:201 asserts the default budget of 256 MiB before it lowers it; the GET table must fail for the long-notes row when a parked preview is copied.
3. **Per-value size bounds go to the parser; one oversized upload stays on the page.** 2 files, 8 to 3 cases, 3.3 s saved, risk low. First: Two tables in parser_robustness_test in a capped process: CSV line bound (note, amount); JSON pre-scan (units, nesting, empty transactions).
4. **Rules a layer below already holds leave the page files.** 14 files, 22 to 2 cases, 2.4 s saved, risk low. First: Missing rows: 13 German kind labels; tagged existing depot beside a new one; unreadable-date sentence in both parsers and languages; split-off refund as its own kind; masked subject at transaction_delete_consequence:304; hidden create value at preview_surface:173.
   - *Skeptic:* Extend the step's first act by three lines: the click with a second preview in the same view in a done-page or page-flow case; the whole sentence at correction:1537; the missing-date sentence as a literal in English and German beside the unreadable-date rows.
5. **Security and account-name caps in one file on one catalog.** 3 files, 3 to 2 cases, 1.9 s saved, risk low.
6. **The page's own flow: preview opens, bucket tag, confirm, portfolio record.** 3 files, 16 to 7 cases, 1.1 s saved, risk low. First: The support module test/support/imports_page.ex with upload, confirm, row, text and JSON row helpers; the following steps use it.
7. **Recount and amounts share one held dry run.** 2 files, 15 to 9 cases, 0.8 s saved, risk low. First: hold_refine! and release_refine! in the support module.
8. **Reasons for unresolved securities become a formatter table.** 2 files, 1 to 2 cases, 0.9 s saved, risk medium. First: unresolved_reason/1 with its identifier labels moved out of ImportsLive into a module of its own; the table green for every cause in both languages.
9. **Correction: one case per outcome.** 3 files, 31 to 22 cases, 1 s saved, risk medium.
   - *Skeptic:* Add the invariant to the step's files and either keep 522's name for the merged case or change the registry row in the same commit.
10. **Security step in a file of its own.** 4 files, 25 to 12 cases, 1 s saved, risk medium. First: security_picker:224 also asserts that Confirm is disabled before a card is chosen.
11. **Done page: one case per list.** 4 files, 12 to 7 cases, 0.5 s saved, risk low.
   - *Skeptic:* Add a ninth done-page case from 3069 with the German dates of 3131 as its second assertion, and correct the step's count.
12. **Unseen names: the probe counts, the page waits and releases.** 1 files, 17 to 10 cases, 0.6 s saved, risk medium. First: unseen_name_probe_test:103, 116 and 276 still stand after the domain half is reshaped, and imports_live:2554 still asserts the former-name line.
13. **Account and depot step in a file of its own.** 4 files, 18 to 13 cases, 0.4 s saved, risk medium.
14. **Refused files as one table, refused rows beside it.** 4 files, 11 to 6 cases, 0.2 s saved, risk low.
   - *Skeptic:* Set and delete the key around that one row, or keep the row cap as a single case. Name the row in every assertion's message.
15. **Measure the layout in the walk instead of matching the stylesheet (adds time to the browser job).** 7 files, 11 to 3 cases, -2.5 s saved, risk medium. First: For each stylesheet rule matched today, a measurement in the walk that was seen failing with that rule removed; the same for the picker's focus and arrow keys.
   - *Skeptic:* Keep those two stylesheet lines in test/invariants/css_floor_second_pass_test.exs, which already holds the same family's focus ring, and move only fill, border and height to the walk. Keep the link's text and target in a done-page case.

### Helpers that exist in copies

- Upload an export and wait for the dry run, upload without waiting, confirm the import: 23 copies, to `support/imports_page.ex`.
- hold_refine! and release_refine! (the dry-run gate): 5 copies, to `support/imports_page.ex`.
- Mapping row addressing: row_key, row, keyed, key_rows, count_text: 7 copies, to `support/imports_page.ex`.
- Reading the page: german(conn), text(view, selector), texts(view, selector): 14 copies, to `support/imports_page.ex`.
- Portfolio Performance JSON rows: deposit, interest, purchase, num, json body: 14 copies, to `support/pp_export.ex, shared with the domain half`.
- Synthetic large CSV (rows, note length) and a parked preview from it: 3 copies, to `support/pp_export.ex`.
- Run a GET or a parse in a process under the page's heap cap and report how it ended: 3 copies, to `support/lowered_heap_cap.ex`.
- Bookings stored under the old cash reading: 7 copies, to `support/old_import_reading.ex`.
- Accounts and depots of one name from before the name guard: 11 copies, to `support/legacy_accounts.ex`.
- Refused purchase that was booked by hand (by_hand!): 2 copies, to `support/imports_page.ex`.

## Dashboard rest

55 files, 281 cases today; 43 files, 176 cases in the target (178 after the skeptic's additions). Estimated change of test time: -41 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir/agent_entry_docs_test.exs` | The agent-facing install and connect documents | 8 | Compose and from-source phrase tables, each row naming document and phrase. One case for documents against dev.exs and migrations. Single cases: llms.txt entry, converter, quick start, Connect pages, no PORT. |
| `portfolixir/dashboards/arrange_test.exs` | Dashboards.Arrange: moving, resizing and adding on the grid | 3 | Table layout, action, places, moved items (moves, resizes, right edge, add, two full-row lines). Refusal table including the 41st widget. The property stays, generating registered kinds. |
| `portfolixir/dashboards/dashboard_test.exs` | The Dashboard schema and the context's reads | 6 | Name table (blank, length in letters, invisible characters, trim). Single cases: layout on the changeset, database bounds naming the constraint, context answers, reads send only SELECTs, suggested free name. |
| `portfolixir/dashboards/grid_test.exs` (new) | Reading a dashboard stored on the older grid | 2 | Two single cases: the old grid's places translate to today's, and a stored old-grid dashboard reads and saves in the new one. |
| `portfolixir/dashboards/layout_test.exs` | Dashboards.Layout: what a layout may hold | 12 | Named-row tables: valid layouts, kinds, sizes with message, grid edges, overlap, unknown keys, view, period. Single cases: 41 items or no list, first bad item and message, first free place, no free place. |
| `portfolixir/dashboards/no_atom_test.exs` | Dashboard writes create no atom from input | 1 | One atom count around the union of both files' writes, a few fresh keys per map; a grown count names the write that grew it. |
| `portfolixir/dashboards/starters_test.exs` | Storing and upgrading the starters at boot | 8 | The eight boot cases stay single (stored once, order, edits and deletes kept, positions). The per-record case calls Application.after_start/0 instead of copying its steps. Template contents move to templates_test. |
| `portfolixir/dashboards/templates_test.exs` (new) | The dashboard templates' contents | 2 | Table per template: places, starter or not, scope, German title and subtitle, valid layout, order in the gallery; fetch refusals. One case: a template is offered only when all its kinds exist. |
| `portfolixir/dashboards/widgets_test.exs` | The widget registry | 11 | Registry table kind to sizes, default, group, scope, period, routes (also takes the rows other units send down). Size table to dimensions, family, height. Nine single cases on functions and period translation stay. |
| `portfolixir/dashboards/writes_test.exs` | The context's dashboard writes and their journal | 14 | Table over update_dashboard/3 (name, layout, position, nothing changed). One journal entry per write as a table. Arrange option refusals as a table. The create, copy, delete, order and limit cases stay single. |
| `portfolixir/dashboards_docs_test.exs` | The dashboard documents against the code | 8 | Each document read and normalised once. Phrase tables: API reference, reader pages, amendments. Compared with code: example accepted, widget catalogue, DESIGN.md contents and sizes, chart tokens. README pointer read as a link. |
| `portfolixir/lock_race/dashboards_race_test.exs` | Concurrent dashboard writes under the advisory lock | 5 | One scratch database for the module. Two creates at the limit, 50 positions with a copy as second writer, delete against update, reorder against create, and the lock's own row. |
| `portfolixir_web/components/version_foot_test.exs` | The version at the sidebar's foot | 2 | Table release, build, unknown by locale: text, address, title, rel, no loading element. One mounted shell: the compiled version is the sidebar's last child, and the shell opens no outbound call. |
| `portfolixir_web/controllers/api/v1/dashboard_controller_test.exs` | /api/v1/dashboards | 13 | Its eleven cases plus the arrange action with one refusal and the widget scope round trip. The refusal case keeps one row per error shape (item, overlap's other, not a list); the rules stand in layout_test. |
| `portfolixir_web/controllers/api/v1/dashboard_no_atom_test.exs` (new) | The dashboard endpoints create no atom from input | 1 | One atom count around each dashboard endpoint, a handful of fresh keys instead of hundreds; not async, since the count is the node's. |
| `portfolixir_web/live/allocation_has_target_test.exs` | The allocation tab with and without targets | 4 | The two tree states, a tree without targets and one with, each mounted once and read whole, positions-mode details included. The API answer and the switch between trees stay single. |
| `portfolixir_web/live/allocation_positions_mode_test.exs` | The allocation tab's flat positions list | 1 | One world and one mount: switch to positions, order, figures against the domain read, link to the plan, back to categories. Receives allocation-pages' zero-value rows too. |
| `portfolixir_web/live/implausible_quote_live_test.exs` | Implausible quotes outside the Overview | 2 | Two single cases: the securities list's chip, and the note on Wealth. The Overview finding, its wording and the note's plural forms stand in their own files. |
| `portfolixir_web/live/import_then_sell_round_trip_test.exs` | Import a foreign purchase, sell it in the drawer | 1 | One case with two named rows, rate unchanged and rate moved: file, drawer, then the trade in its own currency and the cash moved, on the security's tab, the Trades facet and the Overview. |
| `portfolixir_web/live/ledger_checks_live_test.exs` | Ledger checks on the Overview and in the history | 10 | One Overview mount holding a row of each of five checks. One generated history case per check: the read's ids, note, figure. Single: unknown filter, cleared filter, all five empty, corrected totals. |
| `portfolixir_web/transactions/ledger_checks_test.exs` (new) | Transactions.LedgerChecks: the notes and figures of the checks | 4 | Table filter_note/1 by check and language, count zero included. Table figure_text/1 by figure. Single cases: a split ahead of its date names its correction; a split over two securities. |
| `portfolixir_web/live/live_url_params_test.exs` | Every page survives malformed parameters | 2 | Per page five addresses, each with every key carrying one bad value; only a crash repeats key by key to name it. The fallback case asserts the chosen snapshot and year. |
| `portfolixir_web/live/performance_stale_serve_test.exs` | The last known series while a new one computes | 4 | Wealth: superseded then fresh, read in English and German; no superseded series, with the basis line. Dashboard: a table over total value at S, M and L; no superseded figure shows the skeleton. |
| `portfolixir_web/live/performance_table_summary_test.exs` | The chart's table on Wealth and dashboard | 3 | One world for summary rows, wording and first row against the opening value card, over two ranges. The dashboard's own first row. The late benchmark on both surfaces with its German line and unmarked pair. |
| `portfolixir_web/live/predictions_live_test.exs` | /predictions | 4 | One mount for the page's calibration, list and address filters, with one raw %00 address. Single cases: the phone form's markup, the empty page, the write that refreshes it. |
| `portfolixir_web/dashboard/widgets/prediction_calibration_test.exs` (new) | Widgets.PredictionCalibration | 3 | Table over model/1. Rendered body/1 at 1 and at 20 predictions for the bands. The hit rate's error in percentage points, in German. |
| `portfolixir_web/dashboard/widgets/prediction_list_test.exs` (new) | Widgets.PredictionList | 1 | One rendered table with a row per status, in both languages; the excess carries its sign and no colour. |
| `portfolixir_web/live/risk_live_test.exs` | The Risk tab | 3 | One world for the tab's sections against the domain read. The method sentences in both languages on one world. The empty state. |
| `portfolixir_web/dashboard/widgets/risk_lens_test.exs` (new) | Widgets.RiskLens | 2 | Table of metric card states over metrics/1: figure, tone, note, missing value, drawdown rounding to zero. One case over caps/1 for a pair without a value. |
| `portfolixir_web/dashboard/widgets/data_notes_test.exs` (new) | Widgets.DataNotes | 1 | Table over notes/1: the implausible quote note, singular and plural, in both languages. |
| `portfolixir_web/live/unconvertible_trade_live_test.exs` | Trades without a figure in the sale's currency | 8 | One world with a security per reason: note, title and remedy as a named table. Two legless buys share one world. Facet and card: one reason, two reasons with counts, third currency, bridgeless and zero, pointer last. |
| `portfolixir_web/live/wealth_allocation_explanations_live_test.exs` | The allocation tab's notes | 2 | One mount for stale targets and plans over 100 % as attention notes. The read count measured by query telemetry on the page's own process, so the file can be async. |
| `portfolixir_web/plugs/content_security_policy_test.exs` | The Content-Security-Policy header | 6 | One request for the page's policy, nonces and img-src sources. The open pages, the JSON API, the static policy, the nonce and connect-src stay single. |
| `portfolixir_web/plugs/host_guard_test.exs` | The allowed Host list ahead of the router | 3 | A foreign Host answers 421, an allowed one is served, and a table over allowed?/2 with the letter-case row and the empty list. |
| `portfolixir_web/plugs/privacy_mode_test.exs` | The top bar's privacy and language switches | 4 | The mask before and after connect. A foreign site's choice. Table of addresses for redirect and toggle_href/2. One mount per page reading both switches' links, a patched tab and a doubled slash. |
| `portfolixir_web/plugs/session_hardening_test.exs` | The session cookie and TLS at the endpoint | 4 | Cookie attributes on plain HTTP, and forwarded https. The endpoint's derived salt. Named table for force_ssl: off, public, loopback names, excluded host, forwarded https, untrusted peer. |

Unchanged (7): `portfolixir/dashboards/own_scope_test.exs`, `portfolixir/seeded_upgrade/dashboards_grid_test.exs`, `portfolixir/seeded_upgrade/dashboards_scope_test.exs`, `portfolixir_web/dashboard/widgets/contribution_largest_test.exs`, `portfolixir_web/heap_cap_test.exs`, `portfolixir_web/live/twin_names_sweep_test.exs`, `portfolixir_web/live/wealth_capped_load_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir/dashboards/attack_no_atom_test.exs` | `portfolixir/dashboards/no_atom_test.exs` |
| `portfolixir/dashboards/attack_test.exs` | `portfolixir/dashboards/layout_test.exs`, `portfolixir/dashboards/writes_test.exs`, `portfolixir/dashboards/dashboard_test.exs` |
| `portfolixir/dashboards/families_test.exs` | `portfolixir/dashboards/widgets_test.exs`, `portfolixir/dashboards/grid_test.exs`, `portfolixir/dashboards/layout_test.exs`, `portfolixir/dashboards_docs_test.exs` |
| `portfolixir/dashboards/first_free_test.exs` | `portfolixir/dashboards/layout_test.exs` |
| `portfolixir/dashboards/gallery_test.exs` | `portfolixir/dashboards/templates_test.exs`, `portfolixir/dashboards/dashboard_test.exs` |
| `portfolixir/dashboards/holdings_starter_test.exs` | `portfolixir/dashboards/templates_test.exs` |
| `portfolixir/dashboards/row_size_test.exs` | `portfolixir/dashboards/widgets_test.exs`, `portfolixir/dashboards/layout_test.exs`, `portfolixir/dashboards/arrange_test.exs` |
| `portfolixir/dashboards/themes_test.exs` | `portfolixir/dashboards/templates_test.exs` |
| `portfolixir/dashboards/update_test.exs` | `portfolixir/dashboards/writes_test.exs` |
| `portfolixir/lock_race/dashboards_attack_race_test.exs` | `portfolixir/lock_race/dashboards_race_test.exs` |
| `portfolixir_web/controllers/api/v1/dashboard_arrange_test.exs` | `portfolixir_web/controllers/api/v1/dashboard_controller_test.exs`, `portfolixir/dashboards/writes_test.exs` |
| `portfolixir_web/controllers/api/v1/dashboard_attack_test.exs` | `portfolixir_web/controllers/api/v1/dashboard_no_atom_test.exs`, `portfolixir/dashboards/layout_test.exs` |
| `portfolixir_web/controllers/api/v1/dashboard_scope_test.exs` | `portfolixir_web/controllers/api/v1/dashboard_controller_test.exs` |
| `portfolixir_web/live/asset_class_outside_set_live_test.exs` | `portfolixir_web/live/dashboard_data_quality_test.exs` |
| `portfolixir_web/live/cross_currency_transfer_check_live_test.exs` | `portfolixir_web/live/ledger_checks_live_test.exs`, `portfolixir_web/transactions/ledger_checks_test.exs`, `browser/closing_act_layout_test.exs` |
| `portfolixir_web/live/currency_mismatch_live_test.exs` | `portfolixir_web/live/dashboard_data_quality_test.exs`, `portfolixir_web/dashboard/data_quality_findings_test.exs`, `portfolixir_web/live/securities_filter_chips_test.exs` |
| `portfolixir_web/live/dated_ahead_check_live_test.exs` | `portfolixir_web/live/ledger_checks_live_test.exs`, `portfolixir_web/transactions/ledger_checks_test.exs` |
| `portfolixir_web/live/locale_switch_address_test.exs` | `portfolixir_web/plugs/privacy_mode_test.exs` |
| `portfolixir_web/live/overview_explanations_live_test.exs` | `portfolixir_web/live/dashboard_upcoming_test.exs` |
| `portfolixir_web/live/risk_explanations_live_test.exs` | `portfolixir_web/live/risk_live_test.exs` |

### Steps

1. **Malformed parameters: every key at once per page and bad value.** 1 files, 2 to 2 cases, 23 s saved, risk medium. First: The key-by-key repeat after a crash, proved by planting one crashing key; pages whose combined address redirects keep the single-key addresses.
2. **Risk tab: card states as a component table, method sentences once.** 2 files, 11 to 5 cases, 2.8 s saved, risk low. First: risk_lens_test.exs with a row for each of :127, :156, :169, :192, :221 and :335.
3. **Documents: read once, compare with phrase tables.** 3 files, 33 to 20 cases, 2.8 s saved, risk low. First: A helper that keeps each document's normalised text for the module, and a failure message naming document and phrase.
4. **Dashboard lock races in one scratch database.** 2 files, 7 to 5 cases, 1.2 s saved, risk low. First: The attack file's stronger interleavings (positions 1 to 50, copy as second writer) stand in the kept cases, each still failing without the lock.
5. **Performance table and superseded series: one world per behaviour.** 2 files, 13 to 7 cases, 1.2 s saved, risk low.
6. **Overview findings and tips: one mount, wording at the component.** 4 files, 13 to 7 cases, 2.8 s saved, risk medium. First: dq_findings/1 callable and data_quality_findings_test, data_notes_test, a chip row in securities_filter_chips_test, the Due widget's tip lines in dashboard_upcoming_test.
   - *Skeptic:* Add to 'first': dashboard_data_quality_test.exs stands with an implausible-quote row (see the record for :159) and an asset-class row. Assert each finding's severity as a column of data_quality_findings_test.
7. **Unconvertible trades: one world, a table of reasons.** 2 files, 18 to 9 cases, 1.6 s saved, risk medium. First: A world with one security per reason; each row names its reason and keeps title, remedy and the refused word backfill. securities-pages and tax-income rows land after this step.
   - *Skeptic:* Generate one test per row, each in its own sandbox (2 cases). The name then says which rate state failed.
8. **Ledger checks: one Overview mount, one generated history case per check.** 3 files, 12 to 14 cases, 1.6 s saved, risk medium. First: transactions/ledger_checks_test.exs, and the phone line of cross_currency:227 in closing_act_layout's walk of /transactions. transactions-ledger's transaction_summary_two_currencies must not be sent to the dissolved file.
   - *Skeptic:* Name the singles as :345 (drawer against PATCH), :410 (filter count), :521 (all five empty, unknown filter, clean check) and :563 (privacy bar, with 1,860.00 refuted). The count stays 10.
9. **Shell and plugs: both switches per mount, endpoint tables.** 6 files, 35 to 19 cases, 0.9 s saved, risk low. First: preference_persistence_test:315 reads both switches' links; proxy rows in trusted_proxy_test; salt and force_ssl rows in runtime_config_test; the version foot's look in the rail_persists walk.
10. **No atom from input: one count per layer, few keys.** 3 files, 5 to 2 cases, 0.75 s saved, risk low. First: Rows route, source and url in layout_test's unknown keys; the count proved to fail with a planted String.to_atom.
11. **Predictions: calibration and list as components.** 1 files, 10 to 8 cases, 0.7 s saved, risk low. First: prediction_calibration_test.exs and prediction_list_test.exs; for :483 the twin dashboard_prediction_widgets:749 still standing.
   - *Skeptic:* Name :430 in the shape instead of the refresh. Keep '.workspace-section--controls > #prediction-filters' as a line of the merged page mount, whichever unit lands first.
12. **Allocation tab: two worlds, sentences at the component.** 3 files, 17 to 8 cases, 1 s saved, risk medium. First: The drift-basis sentence table in dashboard/widgets/allocation_test.exs; the looks of positions_mode:373 and wealth_allocation_explanations:181 measured in the wealth_polish walk of the allocation tab.
   - *Skeptic:* has_target: stored 0 % (with positions_mode:513), category outside the plan (with :494), and :229 and :273 as singles. positions_mode: list the assertions of :107 and :204, and make the plan above 100 % a second case. One case more.
13. **Registry, templates, starters and arrangement as tables.** 10 files, 59 to 43 cases, 0.1 s saved, risk low. First: arrange:242's twin in dashboard_edit_test. Starter rows other units send to holdings_starter_test go to templates_test.
   - *Skeptic:* Put dashboard_test.exs and grid_test.exs in group: :dashboards in the same commit that moves the creating cases.
14. **Layout and dashboard rules: attack rows into the module's tables.** 4 files, 31 to 23 cases, 0.05 s saved, risk medium. First: Every edge of attack:59, :115, :155 and :197 present as a named row with its message before layout:113 and dashboard_test:140 go.
   - *Skeptic:* Keep one create with 60 code points of combining marks and one with emoji beside 'database bounds naming the constraint', in the grouped file.
15. **Dashboard writes over update_dashboard/3, API cut to its own shape.** 6 files, 34 to 27 cases, 0.05 s saved, risk medium. First: The update table covers what rename_dashboard/3 and reposition_dashboard/3 were tested for; lib calls neither, so their removal is a change of its own.
   - *Skeptic:* Keep in :481 one name row, one item row and the check that nothing was written, and name attack_test:379 as the domain twin that must already stand in writes_test.

### Helpers that exist in copies

- german/1 (language cookie) and text/1,2 (view text with whitespace collapsed): 11 copies, to `support/live_text_helpers.ex; german/1 beside test/support/preference_cookie_helpers.ex`.
- tip_lines/2 (the sentences behind an info tip): 2 copies, to `support/live_text_helpers.ex`.
- authed/1, api/2, read_rows/2 (a request with the test's bearer token): 11 copies, to `support/conn_case.ex`.
- A stored booking the ledger would refuse (insert_below_ledger!, stored_trade!): 5 copies, to `support/fixtures/world_fixtures.ex`.
- overview/1 and history_ids/1 (the finding and the rows its link opens): 3 copies, to `portfolixir_web/live/ledger_checks_live_test.exs, once the three files are one`.
- item, due, create!, entries, force_layout! (a layout item, a stored dashboard, its journal entries): 12 copies, to `support/fixtures/dashboard_fixtures.ex`.
- fresh and many (keys no atom exists for): 3 copies, to `support/fixtures/dashboard_fixtures.ex`.
- section and normalized readers of a document: 2 copies, to `support/docs_handbook.ex`.

## Securities pages

71 files, 510 cases today; 53 files, 265 cases in the target (266 after the skeptic's additions). Estimated change of test time: -24 s.

### Target files

| File under `test/` | Holds | Cases | Shape |
|---|---|---|---|
| `portfolixir_web/components/security_chart_test.exs` | Price chart component | 20 | Tables: x-scale of line, payload and marker; markers; axis labels; point text; titles per language; privacy base. Single cases: empty state, log steps, plain numbers, dividend, frame and payload, hidden trades, paint order, axis break (3), gutter (3), widening overlay. |
| `portfolixir_web/components/app_shell_test.exs` (new) | App shell parts: area tabs, stale-quote mark, icons | 3 | Renders AppShell directly. area_tabs/1 for both areas (icon, label, level, hook); quote_stale/1 with German word and date; every icon name the app uses differs from the fallback glyph. |
| `portfolixir_web/components/changed_since_test.exs` (new) | Changed-since note | 1 | One table over ChangedSince.cut_label/1: stored cut and locale to the label, day and full instant. |
| `portfolixir_web/live/dashboard/widgets/data_notes_test.exs` (new) | Data notes widget | 2 | two_scales_entries/1 over two findings (spacing, link ends); both two-scales notes rendered from findings in English, the reverse one with its no-class badge. |
| `portfolixir_web/live/bond_master_data_live_test.exs` | Bond data on the Overview, in Wealth and in the dialog | 11 | Table of incomplete bond states over BondStrip, naming state and sentence; ten page cases: block with yields, remedy click, privacy, two scales twice, dialog section, save and refusals, denomination currency, update, merge. |
| `portfolixir_web/live/displayed_dates_live_test.exs` | German dates on the pages | 8 | Eight cases, one per page or tab; Wealth's notes, basis line, months, range chip and contribution scope read from one mount; the sweep over all main pages stays. |
| `portfolixir_web/live/live_id_range_test.exs` | Out-of-range ids in addresses | 2 | Same two cases; the first takes its routes from the router instead of the hand-kept list. |
| `portfolixir_web/live/merged_away_redirect_live_test.exs` | Redirect from a merged-away security | 5 | Five cases: chain to the live survivor with note, benchmark address, one Wealth link with every parameter and the fixed rate, chips as repeated keys, click on a row merged meanwhile. |
| `portfolixir_web/live/privacy_mode_routes_test.exs` | No amount on any route in privacy mode | 1 | One walk over one world; after the walk, chart and Overview with the note pins toggled off are read in the same world. |
| `portfolixir_web/live/quote_freshness_live_test.exs` | Stale quotes marked on list, header and Wealth | 3 | One list mount with a fresh, a stale and a retired row; the detail header; Wealth's position. |
| `portfolixir_web/live/securities/security_form_dialog_test.exs` (new) | Security form dialog | 14 | Creation: manual by both doors, search to save, crafted keys, market step. Conflict: update, merge, other currency. Edit: prefill, inferred class, table of saved fields, former ISIN, frozen currency, deleted meanwhile. Table of German field errors. |
| `portfolixir_web/live/securities_classification_columns_test.exs` | Classification columns of the list | 3 | One mount reads the offered columns, then chooses one; sort order; restored and dropped stored keys, with the pushed preference asserted. |
| `portfolixir_web/live/securities_context_menu_test.exs` | Row menu of the list | 6 | Open with all entries, right-click attribute and close; Edit; table of toggles (retire, benchmark) with both labels; table of copies; Delete with its journal actor; unflagging a benchmark with predictions. |
| `portfolixir_web/live/securities_delete_refusal_test.exs` | Refused delete of a security | 3 | One page case with counts and the retire action; RowContextMenu's German confirmation; table of reference counts to paragraphs and merge offer, both languages. |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs` | Cost-basis line on the Chart tab | 3 | Three cases: line on the split-adjusted basis, line equal to Holdings tab and API, no line when the held cost is not derivable. |
| `portfolixir_web/live/securities/cost_basis_line_test.exs` (new) | Stretches of the cost-basis line | 1 | One named-row table over the extracted function: gap, step, buy before the range, stretch closed inside or before it, booking on the first day, dividend while unheld, no quote. |
| `portfolixir_web/live/securities_detail_pane_test.exs` (new) | Detail pane: open, close, tabs, category | 10 | Open and close by row and address, splitter, maximise; tab row attributes; tables of tab parameter, empty states and valuation status line; tab click in both languages; assign, clear and create a category. |
| `portfolixir_web/live/securities_chart_tab_test.exs` (new) | Chart tab of a security | 7 | One 400-quote world for controls, export, metric grid, legend and windows; custom range as one walk; average and percent switch; short history; price basis with and without split; range labels per language. |
| `portfolixir_web/live/securities_moving_averages_test.exs` | Moving averages on the Chart tab | 2 | Line ends at the grid's and the API's figure on 6M and MAX; one 120-quote world for both reasons why an average is not drawn. |
| `portfolixir_web/live/security_note_markers_test.exs` | Note pins on the chart | 3 | Pins per day; the toggle on Chart and Overview; a kept story read as pin and as research entry. |
| `portfolixir_web/live/securities_transactions_tab_test.exs` (new) | Transactions tab of a security | 3 | Buy, sell and dividend listed newest first, each figure in its cell; table of gross figures for dividend, coupon, imported and entered buy against the API; split row. |
| `portfolixir_web/live/securities_trades_tab_test.exs` | Trades tab of a security | 8 | One Nordwind mount for closed trades, phone rows and unmatched note; one German mount; open lot; trade no rate solves; delivered-only; rounding to zero; unit plural; heading's info tip. |
| `portfolixir_web/live/securities_quotes_tab_test.exs` (new) | Quotes tab of a security | 2 | Newest first in table and phone rows; table of price basis: after a split adjusted close, stored value in both forms and basis line, without a split as recorded. |
| `portfolixir_web/live/securities_holdings_tab_test.exs` (new) | Holdings tab of a security | 7 | Priced row with value, result and both returns; last trade price; no price; negative quantity; percent form; table of bucket overrides; bucket deleted meanwhile. |
| `portfolixir_web/live/securities_dates_tab_test.exs` (new) | Dates tab of a security | 4 | Events in words, exact against took place in both languages, empty state, meta line. |
| `portfolixir_web/live/securities_research_tab_test.exs` | Research tab of a security | 11 | Timeline and thesis state twice; one world for all entry lines; table of refused fields with their German sentences; append, marker fields, crafted keys, kind changes, privacy. |
| `portfolixir_web/live/security_predictions_tab_test.exs` | Predictions tab of a security | 3 | One mount lists every status and compares the resolved figures with the API; the empty tab carries basis line and info tip; privacy mode. |
| `portfolixir_web/prediction_label_test.exs` (new) | Prediction figures as text | 1 | One table over PredictionLabel.return/1 and excess/1: two decimals, sign, parts that add up. |
| `portfolixir_web/live/security_stories_tab_test.exs` | News tab of a security | 6 | List against the API with empty state; the form from pre-fill to journaled note; invisible headline refused in both languages, then stored; cleared fields; refused save; story changed meanwhile. |
| `portfolixir_web/live/security_detail_overview_test.exs` | Overview tab of a security | 8 | One held world for figures, thesis, note, feeds; table of positions to tile texts; facts and Retired; German form; stale trailing return; note form twice; thesis link. |
| `portfolixir_web/live/securities_filter_chips_test.exs` | Filters of the securities list | 17 | Chips by family; phone sheet (3); builder conditions (3); table of links to listed rows; table of bad query strings; retired and benchmark left out; one walk for the bulk logo retry. |
| `portfolixir_web/live/securities_live_test.exs` | Securities list | 10 | Shell and empty state; search as one walk; NUL search; column picker; default columns; class choice and its ignored inputs; German headers; menu states; rank sort click. Can run async. |
| `portfolixir_web/live/securities_logo_render_test.exs` | Logos in list and pane | 7 | One list with a table of avatars; background store and missing mark; locked logo; retry lookup answers through a stubbed lookup, with busy, killed and queued cases. Not async. |
| `portfolixir_web/live/securities_logo_upload_test.exs` | Logo dialog | 5 | One upload walk with a table of refused files, save, row image and removal; no address accepted; states; German words; source names. Not async. |
| `portfolixir_web/live/securities_quote_release_live_test.exs` | Release of manual quotes | 7 | Note and prefilled dialog from one mount; no provider from dialog to result; refused ranges; confirm; merged meanwhile with and without chip; count changed; sync offered. Not async. |
| `portfolixir_web/live/securities/manual_quotes_test.exs` (new) | Manual-quotes note and result | 2 | Table over ManualQuotes.note/1 (none, some, only manual); release_message/2 for one and several days. |
| `portfolixir_web/live/securities/quote_release_dialog_test.exs` (new) | Release dialog's stretches | 1 | The dialog rendered per security: the five newest stretches, the sentence on the cut, one day named once, All alone. |
| `portfolixir_web/live/securities_quote_sync_test.exs` (new) | Quote sync from the list | 5 | Table of provider outcomes to answers; table of skip reasons; one held sweep pushed from the same and another page; foreign currency; kept manual quotes. Not async. |
| `portfolixir_web/live/securities_render_cell_test.exs` | Cells of the securities list | 4 | Table of securities to cell text, sign state and escaped markup, phone row included; class cell by attributes, not bytes; stored attribute values; no unescaped markup in the source. |
| `portfolixir_web/live/securities_split_wizard_test.exs` | Split wizard and split delete | 10 | Tables: refused ratios; blocked states with row flag and title; a booked day with same or other ratio. Single cases: open, German, preview, contradicting quotes, book, correct, extended meanwhile. |
| `portfolixir_web/live/securities_vanished_row_test.exs` | Row action on a vanished security | 3 | Merged, deleted and unlisted survivor in one case with the pushed focus event; detail pane closing in German; the merge button of the refusal. |
| `portfolixir_web/live/securities_dq_notes_test.exs` | Data-quality notes on list and Overview | 4 | Four cases: two directions listed, reversed bond, implausible quote with clamp and action links, sold and retired. |
| `portfolixir_web/live/security_page_explanations_live_test.exs` | Basis lines and info tips of the tabs | 1 | One table over Chart, Quotes, Research and Dates: tab, line and tip sentences, Quotes in German too. |
| `portfolixir_web/live/security_total_from_ledger_test.exs` | Security total equals the Ledger's | 2 | Table of worlds to tile, tab figures and note, compared with Ledger and API, German and more than three depots included; three depots without a price apart. |
| `portfolixir_web/live/shared_components_live_test.exs` | Result slots of all pages | 1 | One table of pages: slot empty at rest, focus fallback present and focusable. |
| `portfolixir_web/live/stored_names_isolated_test.exs` | Stored names inside sentences and headings | 2 | Two cases: action results on the securities page, dialog headings. |
| `portfolixir_web/live/zero_cost_basis_screens_test.exs` | No cost basis on four screens | 4 | Four cases over one shared world: Cash flow, Trades tab, Holdings tab with Wealth, Overview card. |
| `browser/security_page_test.exs` (new) | Security page in a browser | 2 | One walk for area and detail tab rows (touch height, scroll, boundary, current tab in view, keys, loading cue); one for the chart's tooltip against its payload. |

Unchanged (5): `portfolixir_web/live/invisible_text_notes_live_test.exs`, `portfolixir_web/live/live_component_payload_test.exs`, `portfolixir_web/live/live_event_payload_test.exs`, `portfolixir_web/live/phone_rows_live_test.exs`, `portfolixir_web/live/privacy_charts_live_test.exs`.

### Files that go

| File | Its cases go to |
|---|---|
| `portfolixir_web/components/security_chart_axis_break_test.exs` | `portfolixir_web/components/security_chart_test.exs` |
| `portfolixir_web/components/security_chart_crosshair_test.exs` | `portfolixir_web/components/security_chart_test.exs`, `browser/security_page_test.exs` |
| `portfolixir_web/components/security_chart_gutter_test.exs` | `portfolixir_web/components/security_chart_test.exs` |
| `portfolixir_web/live/area_tabs_design_test.exs` | `portfolixir_web/components/app_shell_test.exs`, `portfolixir_web/live/securities_detail_pane_test.exs`, `browser/security_page_test.exs` |
| `portfolixir_web/live/benchmark_flag_live_test.exs` | `portfolixir_web/live/securities_context_menu_test.exs`, `portfolixir_web/live/transaction_management_live_test.exs` |
| `portfolixir_web/live/cross_currency_round_trip_live_test.exs` | `portfolixir/ledger/closed_trade_currency_test.exs` |
| `portfolixir_web/live/custom_range_popover_test.exs` | `portfolixir_web/live/performance_period_control_test.exs`, `portfolixir_web/live/securities_chart_tab_test.exs` |
| `portfolixir_web/live/dialog_field_errors_de_test.exs` | `portfolixir_web/live/portfolio_accounts_live_test.exs`, `portfolixir_web/live/securities/security_form_dialog_test.exs`, `portfolixir_web/reference_counts_test.exs`, `portfolixir_web/live/accounts_lifecycle_live_test.exs`, `invariants/microcopy_voice_test.exs` |
| `portfolixir_web/live/layout_sweep_live_test.exs` | `browser/control_bar_test.exs`, `portfolixir_web/live/changed_since_view_test.exs`, `browser/securities_polish_test.exs` |
| `portfolixir_web/live/lifecycle_freeze_live_test.exs` | `portfolixir_web/live/securities/security_form_dialog_test.exs` |
| `portfolixir_web/live/merged_away_redirect_params_test.exs` | `portfolixir_web/live/merged_away_redirect_live_test.exs`, `portfolixir_web/live_param_test.exs`, `portfolixir_web/live/securities_quote_release_live_test.exs` |
| `portfolixir_web/live/raw_slug_labels_live_test.exs` | `portfolixir_web/live/security_detail_overview_test.exs` |
| `portfolixir_web/live/securities/master_data_creation_test.exs` | `portfolixir_web/live/securities/security_form_dialog_test.exs`, `portfolixir_web/live/portfolio_accounts_live_test.exs` |
| `portfolixir_web/live/securities/security_form_dialog_edit_test.exs` | `portfolixir_web/live/securities/security_form_dialog_test.exs` |
| `portfolixir_web/live/securities_attribute_display_test.exs` | `portfolixir_web/live/securities_render_cell_test.exs` |
| `portfolixir_web/live/securities_detail_status_test.exs` | `portfolixir_web/live/securities_detail_pane_test.exs`, `portfolixir_web/live/securities_holdings_tab_test.exs` |
| `portfolixir_web/live/securities_detail_tabs_arrival_test.exs` | `browser/security_page_test.exs` |
| `portfolixir_web/live/securities_filter_sheet_test.exs` | `portfolixir_web/live/securities_filter_chips_test.exs` |
| `portfolixir_web/live/securities_holdings_trade_price_test.exs` | `portfolixir_web/live/securities_holdings_tab_test.exs` |
| `portfolixir_web/live/securities_logo_locked_test.exs` | `portfolixir_web/live/securities_logo_render_test.exs` |
| `portfolixir_web/live/securities_numeric_attribute_sort_test.exs` | `portfolixir/catalog/security_fields_test.exs`, `portfolixir_web/controllers/api/v1/security_controller_test.exs`, `portfolixir_web/live/securities_live_test.exs` |
| `portfolixir_web/live/securities_pnl_decomposition_test.exs` | `portfolixir_web/live/securities_holdings_tab_test.exs`, `portfolixir_web/live/security_total_from_ledger_test.exs`, `portfolixir_web/live/securities_trades_tab_test.exs`, `portfolixir_web/live/securities_cost_basis_overlay_test.exs`, `portfolixir/ledger/average_cost_series_test.exs` |
| `portfolixir_web/live/securities_quote_phone_rows_test.exs` | `portfolixir_web/live/securities_quotes_tab_test.exs` |
| `portfolixir_web/live/securities_range_labels_test.exs` | `portfolixir_web/live/securities_chart_tab_test.exs` |
| `portfolixir_web/live/securities_research_entry_lines_test.exs` | `portfolixir_web/live/securities_research_tab_test.exs`, `portfolixir_web/link_domain_test.exs`, `portfolixir_web/live/security_note_markers_test.exs` |
| `portfolixir_web/live/securities_research_form_markers_test.exs` | `portfolixir_web/live/securities_research_tab_test.exs`, `browser/securities_polish_test.exs`, `portfolixir_web/live/security_stories_tab_test.exs` |
| `portfolixir_web/live/securities_split_basis_test.exs` | `portfolixir_web/live/securities_chart_tab_test.exs`, `portfolixir_web/live/securities_quotes_tab_test.exs`, `portfolixir_web/live/securities/security_form_dialog_test.exs` |
| `portfolixir_web/live/securities_split_delete_live_test.exs` | `portfolixir_web/live/securities_split_wizard_test.exs` |
| `portfolixir_web/live/securities_sync_rearm_test.exs` | `portfolixir_web/live/securities_quote_sync_test.exs`, `portfolixir_web/live/securities_logo_render_test.exs`, `portfolixir/catalog/quote_sync_test.exs`, `portfolixir/catalog/logo_discovery_test.exs` |
| `portfolixir_web/live/securities_trailing_return_test.exs` | `portfolixir/catalog/quotes_metrics_test.exs`, `portfolixir_web/live/security_detail_overview_test.exs` |
| `portfolixir_web/live/securities_transactions_gross_test.exs` | `portfolixir_web/live/securities_transactions_tab_test.exs` |
| `portfolixir_web/live/securities_url_filters_test.exs` | `portfolixir_web/live/securities_filter_chips_test.exs`, `portfolixir_web/live/securities_live_test.exs` |
| `portfolixir_web/live/security_metrics_events_panel_test.exs` | `portfolixir_web/live/securities_chart_tab_test.exs`, `portfolixir_web/live/securities_dates_tab_test.exs` |
| `portfolixir_web/live/security_stories_n_lens_test.exs` | `portfolixir_web/live/security_stories_tab_test.exs`, `portfolixir/news/promotion_test.exs` |

### Steps

1. **Drop the 46 cases whose twin asserts the same.** 20 files, 46 to 0 cases, 4.7 s saved, risk low. First: Three twins gain a line first: one stored security in securities_live_test:440, the row's phx-contextmenu in securities_context_menu_test:92, the operator as journal actor in :203.
   - *Skeptic:* Keep 354 until step 5's refused-fields table has the over-long body row. Add the English word to transaction_kind_label_test:23 in the same commit, before 20 goes.
2. **One file for the Chart tab, moving averages on two ranges.** 7 files, 20 to 9 cases, 2 s saved, risk low.
3. **Overview, security total and predictions: one mount per world, positions and worlds as tables.** 7 files, 32 to 14 cases, 2.1 s saved, risk low. First: Two trailing-return cases in test/portfolixir/catalog/quotes_metrics_test.exs; the PredictionLabel table.
4. **Cross-page rules: dates, freshness, redirects, slots, bonds, privacy walk.** 13 files, 55 to 39 cases, 2.1 s saved, risk low. First: ChangedSince, AppShell.quote_stale/1 and data-notes component cases; a LiveParam.carried/1 table; the benchmark row in transaction_management_live_test:547; popover hook and close event in performance_period_control_test:126.
   - *Skeptic:* Add to 'first': a StoredText.isolate/2 table with these three rows in test/portfolixir_web/stored_text_sentence_test.exs, and list that file as a reshaped target.
5. **Research, News and Dates tabs, with one table of refused fields.** 8 files, 36 to 25 cases, 1.8 s saved, risk low. First: A `shown:` table (newer label, rewritten label) in test/portfolixir/news/promotion_test.exs; upper-case and hostless rows in link_domain_test.exs.
6. **Trades tab: one mount per world and language.** 4 files, 18 to 8 cases, 1.3 s saved, risk low. First: Rows for a zero-amount buy and a buy in the other account currency at unconvertible_trade_live_test:688.
7. **Detail pane out of securities_live_test, states as tables.** 3 files, 26 to 10 cases, 1.3 s saved, risk low.
8. **Split wizard with split delete, and quote release with its component tables.** 4 files, 27 to 20 cases, 1.8 s saved, risk low. First: ManualQuotes.note/1, release_message/2 and QuoteReleaseDialog cases, each seen failing once.
9. **Quote sync and logo lookups out of securities_live_test, which then runs async.** 7 files, 35 to 17 cases, 1.6 s saved, risk medium. First: A stubbed logo lookup in test/support; single flight in catalog/quote_sync_test.exs and the retry in catalog/logo_discovery_test.exs.
   - *Skeptic:* Turn the file async only after steps 11 and 13 have moved those cases, and give every remaining security an ISIN of its own (or none). Otherwise leave it sync.
   - *Skeptic:* Read the fetch count and the refusal after each push, each with its own message.
10. **Cost-basis line as a table below the page.** 2 files, 13 to 4 cases, 1.5 s saved, risk medium. First: cost_basis_stretches/3 extracted from securities_live.ex into a module; two rows in ledger/average_cost_series_test.exs: a split in two portfolios, a foreign-settled buy at 100.00.
   - *Skeptic:* Add a third row to 'first': in average_cost_series_test.exs, a dividend while nothing is held answers no average. Then drop securities_cost_basis_overlay_test:481.
   - *Skeptic:* Add to 'first': move the registry key of display_basis_point/2 to the new file and module in the same commit.
11. **One file for the security form dialog; row menu and refused delete tidied.** 11 files, 44 to 26 cases, 1.1 s saved, risk medium. First: The frozen/1 counts in reference_counts_test.exs; German refusals in portfolio_accounts_live_test and accounts_lifecycle_live_test; the "Sie" scan in microcopy_voice_test.exs.
   - *Skeptic:* State the mode in the target. Either async: false, or async with the Quillmoor listing (USEXMPL40060) in every case that stores a search result.
12. **List: filters, columns, cells and rank sort.** 11 files, 66 to 38 cases, 1 s saved, risk low. First: The rank table and legacy sort in catalog/security_fields_test.exs, the API order in security_controller_test.exs, the toast gate in test/invariants/inline_result_dismiss_test.exs.
   - *Skeptic:* Put the API order into test/portfolixir_web/controllers/api_v1_securities_sort_paging_test.exs, which already walks sort=attr_market_cap_rank; the rank table and legacy sort into a DataCase file under test/portfolixir/catalog; and one refused-rank row into api_v1_text_bounds_test.exs:201.
   - *Skeptic:* Fix the rewrite's lines in the plan: the stated row has no assign form, the blank row has the form and no badge, the derived row has the hidden word 'Derived' and the form.
13. **Holdings, Transactions and Quotes tabs, a file each.** 9 files, 18 to 12 cases, 0.5 s saved, risk low. First: The gross pin in test/invariants/page_figures_have_a_twin_test.exs:188 names file and case; change it in the same commit.
   - *Skeptic:* Add both sentences as lines of the priced-row case in securities_holdings_tab_test.exs.
14. **One component file for the security chart.** 5 files, 34 to 20 cases, 0.1 s saved, risk low.
15. **Browser checks in place of stylesheet and hook text.** 14 files, 23 to 6 cases, 1.2 s saved, risk medium. First: The new walk security_page_test.exs, and the added checks in securities_polish, control_bar, research_entry_phone and closing_act_layout, each seen failing once. The browser job gets longer (not measured).

### Helpers that exist in copies

- german/1 (also de/1, de_conn/1): a conn whose locale cookie is German: 11 copies, to `support/preference_cookie_helpers.ex`.
- text/1,2, squish/1, document/1, class_of/1: the visible text and class of a node: 18 copies, to `support/page_text.ex (new)`.
- api_data/1: GET a path with the test token and return its data: 10 copies, to `support/conn_case.ex`.
- open_row_menu/2 and row_action/3 on the securities list: 7 copies, to `support/securities_page.ex (new)`.
- with_sync_adapter/2 and await_sync/1: QuoteSync config swapped and restored: 3 copies, to `support/quote_sync/page_sync.ex (new)`.
- Logo discovery env, stubbed lookup, image bytes and await_logo_result/1: 5 copies, to `support/logo_stub.ex (new)`.
- chart_payload/1 and polyline_points/2: 8 copies, to `support/chart_reading.ex (new)`.
- merge!/2: preview and apply a security merge: 4 copies, to `support/fixtures/world_fixtures.ex`.
- A booked position with a split and quotes around it: 5 copies, to `support/fixtures/world_fixtures.ex`.
- store_raw!/2: a value stored before today's rules, written past the changeset: 8 copies, to `support/fixtures/world_fixtures.ex`.
- Portfolio, cash account and depot built by hand; base_world/1 exists: 4 copies, to `support/fixtures/world_fixtures.ex`.

## Browser walks and companion tests

82 files, not counted in the tables above. "Needs its layer" counts the checks that only a browser, or the companion's own process, can make. 25 files stay as they are and are not listed.

| File | Checks | Needs its layer | Proposal | How |
|---|---|---|---|---|
| `test/browser/allocation_snapshots_starters_test.exs` | 5 | 0 | move down | Run the same @starters table in one LiveViewTest: load the seed once with test/support/review_seed_board.ex, render each dashboard and its tab in German, and compare each part's text and the root order with Floki. That also keeps the parts pinned nowhere else as widget = tab: segmented control, donut legend, comparison legend, rule counts and basis, risk basis, crash select, lists and window line, the caps' empty state, and the section order on /risk and /portfolio?tab=allocation. |
| `test/browser/chart_language_test.exs` | 22 | 22 | cheaper | Open only the gallery and 'Überblick', 3 loads instead of 9: the other six starters hold only 'row' items (templates.ex:55-187), each in the gallery at the same size and settings. Measure the dark theme in one font for the opacity and course-weight rules only, since the script says a theme never changes layout (js:475). Drop the 100 ms walk down: I found no IntersectionObserver in lib or priv/static and no content-visibility in app.css. |
| `test/browser/closing_act_layout_test.exs` | 20 | 19 | cheaper | 33 loads to about 7. Drop stack_bar_edge. Move stack_bar_switch into control_bar_test.exs by also asserting the level label's left edge at 0 in layoutOf's 'line' branch (control_bar.js:81-84), which its Total and Categories cases then hold at 1200 and 900 px (1100 px is measured only here: give it up or add it there). In stack_phone, drill by keyboard from the first load and measure the drilled legend there, one load instead of three. |
| `test/browser/control_bar_test.exs` | 89 | 63 | cheaper | Drop the seven migrated_bar cases (28 loads, 7 seeds) after adding page scroll and 'shown at 390 and 1200' per named bar to every_bar's 1200/390 pass (:839), let dashboard_lists.js hold the movers card, and resize one page per locale in the stack and axis cases as walkBars does (20 loads to 4). |
| `test/browser/cycle_card_test.exs` | 16 | 9 | cheaper | Walk the light theme only (no check reads a colour or depends on the theme), which halves the 8 loads, and measure estimateClash in one font, since chart text is drawn in --font-mono (app.css:4453-4455) and fonts.js swaps only --font-sans. |
| `test/browser/cycle_chart_test.exs` | 13 | 8 | cheaper | Drop the two dark runs, since no check reads a colour (6 to 4 loads), and leave the text-only checks (cycle_chart.js:104, :144, :146, :181) to the LiveView tests. |
| `test/browser/dashboard_a11y_test.exs` | 15 | 15 | cheaper | Measure Y5's targets on compactEdit's 393 px page, resize one page for Y4, and wait for the focused chip to stand in the strip instead of 400 ms (9 to about 5 loads). |
| `test/browser/dashboard_crashes_test.exs` | 6 | 6 | cheaper | Undo the two inline styles of `narrow` instead of reloading (:174) and run the attack last on the same page (3 loads to 1, two boots to one). |
| `test/browser/dashboard_edit_test.exs` | 108 | 68 | cheaper | Resize one page for the refused names, limit the bar's attack to the 393 and 1200 px cases it asserts, and fold the walk's 393 and 640 px parts (:980-1042) into „classes“ (35 to about 17 loads). |
| `test/browser/dashboard_lines_test.exs` | 22 | 20 | cheaper | Run walk and attack in one test on one seed, attacking each dashboard on the load the walk has just measured (every break can be undone, as :518, :536 and :561 already do), so 5 loads instead of 13, and drop walkDown: nothing in lib or priv/static loads a widget on scroll (no IntersectionObserver, no phx-viewport), and dashboard_widths.js reads the same page without it. |
| `test/browser/dashboard_lists_test.exs` | 85 | 73 | cheaper | Add and remove each of the attack's eight CSS breaks (dashboard_lists.js:1107-1127) as a style tag on one 393 px load, measure offGrid while the walk already stands at 700 and 393 px (:927-932), and undo narrow() instead of reloading, so about 8 loads instead of 21; run all three modes in one test on one seed, „three“ last because it deletes a window. |
| `test/browser/dashboard_period_test.exs` | 19 | 11 | cheaper | Go from 7 loads to 3: drop the blocked-storage context (period_memory.js walks the same hook) and the ?period=ytd load (the server test pins it), move the strip's one remaining check, overflow-x auto, into dashboard_a11y.js's periodStrip load, remove the unread crashes tile, and delete the 750 ms waits, since settle already waits 250 ms after the connect and period_memory.js:147-149 says a restore answers within milliseconds. |
| `test/browser/dashboard_row_test.exs` | 10 | 8 | merge | Merge into widget_anatomy_test.exs: widget_anatomy.js already loads every kind in every size, sale_review as a row included, at 1200 and 393 px in both fonts with an attack mode, so the blank-band, starts-below and S-tile checks and their two breaks need no page load of their own. If kept apart, run the attack on the page just walked: 2 loads and 1 launch instead of 4 and 2. |
| `test/browser/dashboard_widths_test.exs` | 199 | 189 | cheaper | Reuse one load where only the clicks or the attack differ, which I estimate saves about 40 of the 105 loads with every check kept: the meta case opens the same „Bestände“ with the same storage twice for each of 11 entries (js:2602, 2605) though `unattack` restores the page; the four „Wertentwicklung“ levels and the flat worklist are clicks on pages already open; `sections` opens „/“, which holds no section, and `full` opens the six section starters, which offer no full size (js:2992); the walk opens „/“ nine times (js:1220, 1249, 1348, 1372, 1382, 1386, 1430, 1440, 1539), and forced colours can be emulated on the narrow walk's open pages. |
| `test/browser/holdings_starter_test.exs` | 7 | 0 | move down | One LiveViewTest case that loads the review seed through ReviewSeedBoard (test/support/review_seed_board.ex), renders the starter and /portfolio and compares the section order and the figures in the markup; if the walk stays, drop the 1600 ms wait. |
| `test/browser/new_dashboard_gallery_test.exs` | 6 | 4 | cheaper | One page load: measure the headings and the open dialog's footer at 1200, resize to 393 and measure both again; the contexts differ only in viewport, with no touch or mobile flag (js:32). |
| `test/browser/period_memory_test.exs` | 9 | 6 | cheaper | Drop the blocked-storage half (js:133-157: 3 page openings and the 750 ms wait); dashboard_period.js:169-182 drives the same hook code with its key blocked. |
| `test/browser/plan_cash_row_test.exs` | 48 | 25 | cheaper | 4 loads instead of 10: one desktop and one phone page each for the tree with and without a plan, 1200 to 901 by resize, the archived version picked on the same page, and the Enter save last on the desktop page. |
| `test/browser/prediction_filters_test.exs` | 9 | 3 | cheaper | Seed two open predictions and a dashboard of the two widgets, as world() and dashboard!/1 do in dashboard_prediction_widgets_test.exs:67-147, instead of the review seed and every starter. |
| `test/browser/privacy_leak_test.exs` | 34 | 10 | cheaper | Read both widths on one settled load, resizing to 390 px as the themes have been switched since Sprint 39 M2 and clicking a link in whichever width shows it (privacy_leak.js:434-435), which saves about half the settles (an estimate, not measured); the dark scan could go too, since app.css:425-431 and :748-750 switch only logo marks and theme icons by theme. |
| `test/browser/section_rows_test.exs` | 52 | 51 | merge | Merge into test/browser/dashboard_widths_test.exs, whose sections walk already opens the four starters, both levels and the flat worklist at 393, 700, 834 and 1200 px in both fonts (dashboard_widths.js:2591-2620) and whose full walk opens every full size by its address (:3056-3072), so these rules become extra reads and the attacks injected styles; if it stays, run one pass over the entries and attack the focus on one full size. |
| `test/browser/securities_polish_test.exs` | 11 | 5 | cheaper | Load /securities, /portfolios and /buckets once per width and run their dialogs and closers one after the other on that page (8 loads instead of 24), and drop the meta line's text check (securities_polish.js:175), which LiveViewTest pins word for word. |
| `test/browser/settle_check_test.exs` | 13 | 9 | cheaper | Run the script once and let both tests read its one result (setup_all, or one test), which halves the unit; the gain is seconds and falls in the async part of the job. |
| `test/browser/stacked_parts_test.exs` | 8 | 6 | cheaper | Drop the `dashboard` case, since chart_language measures the same XL tile on the same seed at the same three widths and fonts, and resize one page through 1200, 834 and 760 in the `wealth` case: 7 loads and 2 seeds become 2 loads and 1 seed. |
| `test/browser/wealth_test.exs` (was `wealth_polish_test.exs`) | 19 | 9 | cheaper | First move the two measures no other walk makes into `holdings`, on a phone page: the contributions' phone rows (in `stack_gutter`) and the flat list's sort heads (in `touch_tooltip`). Then keep only `holdings`: drop `stack_gutter` (stacked_parts measures it at four widths), move the two tooltip reads into sunburst_centre_return, and leave `warm_switch` to wealth_stack_memo_hit_live_test: 4 seeds and 6 loads become 1 seed and 2 loads. |
| `test/browser/widget_anatomy_test.exs` | 47 | 46 | cheaper | Skip 834 px in attack mode, whose result nobody reads (widget_anatomy_test.exs:154-155 reads 1200 and 393 only), and resize one page per dashboard through the widths as chart_language.js does: 9 loads become 3. |
| `test/browser/widget_links_arrive_test.exs` | 48 | 31 | cheaper | Load each dashboard once per width and font and read all its links there (five loads instead of ten in the first run: „taxes“ holds four, „overview“ three), trial-click each and really click one, hold the link by element handle instead of an attribute, replace the 150 ms at js:509 by a wait for the expected focus, run the style-only attacks on one arrived page with an undo and a closing baseline instead of a reload each, and move the register tests at exs:400 and :428 to the test job beside test/invariants/widget_foot_links_test.exs; keep the found-on-dashboard check, because no lower test pins the address of „Wechselkurse auf Vermögen abrufen →“. |
| `mcp-server/test/closed-arguments.test.ts` | 21 | 16 | cheaper | Connect once per profile (full and label) and send all calls over those two connections, clearing the recorder between calls; drop the schema walk at 100-126, which published.test.ts:372 and :400 hold. |
| `mcp-server/test/crashes.test.ts` | 24 | 3 | cheaper | Cut the second test to the description rules and the one placement nobody else holds (crashes.benchmark_put kept in book, 205); drop 145-149, 174-184, 186-198, 203-204 and the six stray-field rows. This saves reading, not CI time. |
| `mcp-server/test/cycles.test.ts` | 30 | 6 | cheaper | Drop 102-106 and 123-142, and measure the cycles line in news-dossier.test.ts beside the news block with one dossier call, or leave the 40 tokens to api_v1_security_cycles_test.exs:323. This saves reading, not CI time. |
| `mcp-server/test/dashboards.test.ts` | 51 | 12 | cheaper | Drop 253-261, 263-273, 303-305, 311, the 409 case at 337-353 and the size check at 331, which 308 already holds in this file; keep 262, dashboards.put kept in book. This saves reading, not CI time. |
| `mcp-server/test/default-ignorable.test.ts` | 5 | 4 | drop | Drop the file: invisible-text.test.ts reads the shared fixture that carries every code point listed at 18-21; line 70 checks only the test's own arithmetic. |
| `mcp-server/test/fees-in-figures.test.ts` | 5 | 0 | merge | Merge into mcp-server/test/open-lot-price.test.ts, which matches trades.list's description with the same helper, so one process start serves both. |
| `mcp-server/test/gate.test.ts` | 21 | 21 | cheaper | Give gateFindings the step to check, so an attack sends only that step's rows (two to six requests instead of 26) and only the body attack sends the 2 MiB body. |
| `mcp-server/test/http.test.ts` | 124 | 119 | cheaper | Drop :889-912, whose ::1 case :924-961 asserts with the same line and an exact cause, and flood throttle.maxRecords (10,000, src/http.ts:234) plus a few sources instead of 50,000 (:359). |
| `mcp-server/test/movers.test.ts` | 13 | 4 | cheaper | Keep :29-63 and the description words, drop :73-86, which surface-wide tests hold for every tool. |
| `mcp-server/test/news-assign.test.ts` | 13 | 9 | cheaper | Drop :61-66 and :70-76, held for every tool, and take in the refusal by name from news-n34-attack.test.ts:32-39. |
| `mcp-server/test/news-budget.test.ts` | 32 | 14 | cheaper | Keep the ten token bounds and the four spelled-character checks, drop the 18 facts about the fixture that the Elixir test writing it asserts, and run the other budget fixtures (dossier, registry, unlabeled) here as rows of one table. |
| `mcp-server/test/news-dossier.test.ts` | 7 | 6 | merge | Merge into mcp-server/test/news-budget.test.ts as one more fixture row; the description lines go with it. |
| `mcp-server/test/news-label-reads.test.ts` | 18 | 14 | merge | Merge into mcp-server/test/news-reads.test.ts, which holds the same four tools on the same client, and drop :109-129, which tests the fixture files and not the companion. |
| `mcp-server/test/news-labels-attack.test.ts` | 11 | 8 | merge | Merge into mcp-server/test/news-labels.test.ts: keep the name spellings, prompt refusals, unsafe ids, lenient decimals and disguised profile values; drop :174-206. |
| `mcp-server/test/news-labels.test.ts` | 38 | 27 | cheaper | Drop :58, :65-70, :79-85 and :217-230, which surface-wide tests hold for the labeller's tools too, and take in news-labels-attack.test.ts. |
| `mcp-server/test/news-n34-attack.test.ts` | 7 | 3 | merge | Merge: the consumer name with + @ : / becomes a row of mcp-server/test/news-reads.test.ts:243-252, the refusal by name in read and label two lines of mcp-server/test/news-assign.test.ts. |
| `mcp-server/test/news-reads.test.ts` | 53 | 42 | cheaper | One description test per tool in place of six, without the patterns said twice, and drop :98-109's profile, hint and closure lines and :268. |
| `mcp-server/test/news-registry.test.ts` | 14 | 10 | merge | Merge: the route test (:40-58, :68-72) into mcp-server/test/news-reads.test.ts, the budget (:86-99) as two rows of mcp-server/test/news-budget.test.ts; drop :60-66. |
| `mcp-server/test/news-writes.test.ts` | 38 | 29 | cheaper | Drop :76-91 (hints, closure, profile lists), held for every tool; keep :92, which says on which side the two puts stand. |
| `mcp-server/test/open-lot-price.test.ts` | 1 | 1 | merge | Merge the line into mcp-server/test/fees-in-figures.test.ts:37-44, which reads the same description of trades.list. |
| `mcp-server/test/periods.test.ts` | 16 | 9 | cheaper | Drop the two dashboards.list reads (:38, :47, :98, :101) and :132-142, held by dashboards.test.ts and the surface-wide tests. |
| `mcp-server/test/policy-rule-version-hints.test.ts` | 8 | 2 | merge | Merge into mcp-server/test/profiles.test.ts: add policy_rules.add_version to the named admin tools at :134-143 and to the refused calls at :255-260, and drop the file. |
| `mcp-server/test/prompts.test.ts` | 126 | 11 | cheaper | Fetch each prompt once per profile into a shared map, and drop the 13 negative matches on retired wording (137, 138, 153, 251, 252, 314, 326, 334, 362, 440, 475, 499, 511), keeping one positive match per rule as the guard when the golden file is rewritten. |
| `mcp-server/test/published.test.ts` | 116 | 77 | cheaper | Read the full tool list once in a before hook for its 11 readers, and drop the cases that follow from another: 787 (from 552 and 948), 1015 (profiles.test.ts:42), the hint in 683 (590), the list half of 948 (profiles.test.ts:207), and 701, whose rule 747 checks through the real client. |
| `mcp-server/test/revisions.test.ts` | 24 | 24 | cheaper | Run the stdio case under one refusing profile such as book (2 process starts instead of 8) and leave the four-profile matrix to the HTTP case, since both transports pass only the profile to the same factory (src/index.ts:104, src/http.ts:693). |
| `mcp-server/test/schema-budget.test.ts` | 47 | 11 | cheaper | Drop the 17 of 19 debut-date checks (1137-1227) whose tools are all in raisedBy rows, since 989 already refuses a row whose date is not the tool's debut (support/schema-budget.ts:1026); drop 937 (implied by 929), 1271 (arithmetic once 1254 holds) and 1250; pin the history as one short digest per row instead of 883 copied lines. |
| `mcp-server/test/scope-twins.test.ts` | 18 | 18 | merge | Merge the single case into mcp-server/test/published.test.ts, beside its other cross-tool description rules (865-934), reading listTools() instead of opening a connection; drop the refusals of retired wording (71, 72, 101, 102), whose phrases no longer occur in src/tools.ts descriptions of these pairs. |
| `mcp-server/test/securities-logo.test.ts` | 39 | 35 | cheaper | Keep the routes and refusals (50-84), the book placement of put and discover (131-132) and the descriptions (195-215); drop 112-129, 133-149 and the connection block (151-174), which the general hint, profile and refusal tests already hold for every tool. |
| `mcp-server/test/tools.test.ts` | 1146 | 428 | cheaper | Drop the name list (14-224), the 55 per-tool hint, profile, closed-object and decimal-type statements that published and profiles tests sweep over every tool, and the cases at 1942-1952, 2149-2156 (repeated at 1926-1927), 4371-4378 and 5996-6002; then put the route cases in one table of tool, arguments, method, path and body, with room for the 20 tools whose request no companion test sends (e.g. plans.rename, plans.delete, snapshots.delete, securities.search_online, classifications.unassign, tax_snapshots.delete). |
| `mcp-server/test/transport.test.ts` | 65 | 56 | cheaper | Drop the K16 case (891-925), fold the stdio case (541-571) into 'switch absent' (997-1028) by moving its checks 557-558 there, start one companion for the blank host and one for the bad port with the other values as unit cases beside http.test.ts:410 (requireMcpPort has no unit test today), and run the independent proxy spellings concurrently: 33 instead of 38 processes, no check lost. |

## Code that only tests call, or nobody

89 functions; the 147 generated route helpers beside them go with one option of the router. A case listed here moves to the function the product uses, or goes by decision D-3 like any other. The list names at most five cases per function; 21 more call one of them and turn red when it goes.

| Function | What the reader found | Cases that call it |
|---|---|---|
| `Portfolixir.Auth.Throttle.base_lock_seconds/0` | lib/portfolixir/auth/throttle.ex:62. Used only by tests; guards a security boundary: rate limits. The details are with the owner until the fix has merged. | `portfolixir/auth/throttle_test.exs:32`, `portfolixir_web/plugs/api_auth_throttle_test.exs:69` |
| `Portfolixir.Buckets.get_bucket!/1` | lib/portfolixir/buckets.ex:79; no caller; the product reads get_bucket/1 (line 77) and answers 404 itself. | `portfolixir/buckets_test.exs:388` |
| `Portfolixir.Buckets.get_view!/1` | lib/portfolixir/buckets.ex:639; no caller; every lib reader uses get_view/1 (line 637), e.g. settings.ex:108. | `portfolixir/buckets_test.exs:391` |
| `Portfolixir.Catalog.Feeds.codes/0` | lib/portfolixir/catalog/feeds.ex:14; lib uses options/0, supported?/1 and label/1 only; tests can take the codes from options/0 (line 17). | `portfolixir/catalog/feeds_test.exs:22`, `portfolixir/catalog/feeds_test.exs:28`, `portfolixir/catalog/feeds_test.exs:40`, `portfolixir/catalog/feeds_test.exs:49`, `portfolixir_web/transaction_kind_label_test.exs:77` |
| `Portfolixir.Catalog.LogoDiscovery.enqueue_security/1` | logo_discovery.ex:47, default head of /2; both arities uncalled. catalog.ex:369 calls enqueue_security_ids/1, so /2 goes too. | none |
| `Portfolixir.Catalog.QuoteSync.sync_now/0` | lib/portfolixir/catalog/quote_sync.ex:59; no caller, not even a test (quote_sync_test.exs:47 is a comment); the page runs sync_all/0 (securities_live.ex:5856). | none |
| `Portfolixir.Catalog.Quotes.latest_two/1` | lib/portfolixir/catalog/quotes.ex:98; no caller; the product reads latest/2, latest_by_security_ids/2 and attach_metrics/1. Its own describe block goes with it. | `portfolixir/catalog/provider_data_bounds_test.exs:299` |
| `Portfolixir.Catalog.Security.asset_classes/0` | catalog/security.ex:355 only wraps AssetClasses.codes/0; every caller (catalog.ex:108, security_fields.ex:76, security.ex:249) uses codes/0 directly. | none |
| `Portfolixir.Catalog.Security.coupon_frequencies/0` | catalog/security.ex:359; no caller. The changeset reads @coupon_frequencies itself (security.ex:417). | none |
| `Portfolixir.Catalog.SecurityFields.supports_range?/1` | catalog/security_fields.ex:268; no caller. valid_filter?/3 decides ranges through the private jsonb_range_block?/2 instead. | none |
| `Portfolixir.Catalog.SecurityFields.valid_sort?/1` | catalog/security_fields.ex:330; no caller. The API builds its sort set from sortable/0 (security_controller.ex:23). | none |
| `Portfolixir.Catalog.update_identifier_alias/3` | Unused delegate, lib/portfolixir/catalog.ex:616; only the security merge updates aliases, through IdentifierAliases.update_alias/3 (security_merge.ex:2582); no API route updates one. | `portfolixir/catalog/identifier_aliases_test.exs:231`, `portfolixir/catalog/identifier_aliases_test.exs:254`, `portfolixir/catalog/identifier_aliases_test.exs:277`, `portfolixir/catalog/identifier_aliases_test.exs:407`, `portfolixir/journal/before_image_lock_test.exs:166` |
| `Portfolixir.Chains.refresh_seconds/0` | chains.ex:63; no caller. The value reaches callers as interval_seconds (chains.ex:244) and in {:too_soon, _} (chains.ex:170). | none |
| `Portfolixir.Classifications.builtin_key?/1` | classifications.ex:270; no caller. @builtin_keys (line 32) is read only here, so the attribute goes with it. | none |
| `Portfolixir.Classifications.get_classification_by_key/1` | lib/portfolixir/classifications.ex:266; lib reads by id, and its seeding uses Repo.get_by directly (1120); ten test files use it; list_classifications/0 carries the key. | `portfolixir/classifications_test.exs:71`, `portfolixir/portfolios/allocation_test.exs:713`, `portfolixir/dry_run_delete_test.exs:325`, `portfolixir/lifecycle/security_merge_carry_test.exs:356`, `portfolixir_web/live/classifications_live_test.exs:137` |
| `Portfolixir.Dashboards.rename_dashboard/3` | lib/portfolixir/dashboards.ex:364; API calls update_dashboard/3 (dashboard_controller.ex:155), pages replace_dashboard/3; tests prove an unused write path. Private update/3 (667) goes too. | `portfolixir/dashboards/writes_test.exs:283`, `portfolixir/dashboards/attack_test.exs:258`, `portfolixir/lock_race/dashboards_race_test.exs:131`, `portfolixir/lock_race/dashboards_attack_race_test.exs:200`, `portfolixir_web/live/dashboard_rename_test.exs:324` |
| `Portfolixir.Dashboards.reposition_dashboard/3` | lib/portfolixir/dashboards.ex:376; the only product move is update_dashboard/3 with position (dashboard_controller.ex:155); shares private update/3 (667) with rename_dashboard/3. | `portfolixir/dashboards/writes_test.exs:290`, `portfolixir/dashboards/attack_test.exs:261`, `portfolixir_web/controllers/api/v1/dashboard_controller_test.exs:263`, `portfolixir_web/live/dashboard_page_test.exs:124`, `portfolixir_web/live/menu_test.exs:100` |
| `Portfolixir.Derived.Registry.registered?/1` | lib/portfolixir/derived/registry.ex:241; no caller; lifetime/1 and computation_version!/1 raise for an unknown id, and the test's next two lines call both. | `portfolixir/catalog/security_cycles_test.exs:415` |
| `Portfolixir.Engines.BucketResolution.group_by_bucket/1` | lib/portfolixir/engines/bucket_resolution.ex:89; no caller; no product path groups by bucket here, so its describe block (bucket_resolution_test.exs:130) and moduledoc line 33 go too. | none |
| `Portfolixir.Engines.Cycles.relations/0` | engines/cycles.ex:134; no caller. The engine iterates @relations itself (cycles.ex:332). | none |
| `Portfolixir.Engines.PortfolioMetrics.day_windows/0` | lib/portfolixir/engines/portfolio_metrics.ex:143; test compares compute/3's keys with the attribute that builds them (line 104), which cannot fail; assert the literal labels. | `portfolixir/engines/portfolio_metrics_test.exs:284` |
| `Portfolixir.Engines.PriceMetrics.day_windows/0` | lib/portfolixir/engines/price_metrics.ex:193; same attribute builds compute/2's keys (line 200); the test already holds the literals to compare with. | `portfolixir/engines/price_metrics_test.exs:418` |
| `Portfolixir.Engines.PriceMetrics.month_windows/0` | lib/portfolixir/engines/price_metrics.ex:197; same attribute builds the momentum keys (line 206); the test already holds the literals to compare with. | `portfolixir/engines/price_metrics_test.exs:419` |
| `Portfolixir.Fx.RateSync.sync_now/0` | fx/rate_sync.ex:71; no caller, UI and API call sync/0 (portfolio_live.ex:3024, exchange_rate_controller.ex:39). Documented for REPL at rate_sync.ex:16; ADR-0007:67 names it. | none |
| `Portfolixir.Imports.Mapping.default_cash_for_depot/2` | lib/portfolixir/imports/mapping.ex:64; the import page uses default_cash_by_depot/1 (imports_live.ex:4488); the tests' helpers should read that map. | `portfolixir/imports/reimport_contract_test.exs:995`, `portfolixir/imports/former_names_reimport_test.exs:587`, `portfolixir/lifecycle/depot_merge_reimport_test.exs:249`, `portfolixir_web/controllers/api/v1/rename_reimport_test.exs:208`, `portfolixir_web/live/imports_unseen_name_live_test.exs:1154` |
| `Portfolixir.Journal.Allowlist.non_journaled?/1` | lib/portfolixir/journal/allowlist.ex:67; nothing asks it; its one test only re-reads the list allowlist_test.exs:24 already pins, so that test goes too. | none |
| `Portfolixir.Journal.row_gone?/1` | journal.ex:160; no caller. Contexts match the {:journal_lock, _} tuple inline (catalog.ex:456, portfolios.ex:231, tax.ex:736). | none |
| `Portfolixir.Knowledge.Events.count_events/0` | lib/portfolixir/knowledge/events.ex:444; no caller, no word that it is for tests; list_for_security/2 (line 457) shows the same rows. | `portfolixir/imports/reimport_preservation_test.exs:270`, `portfolixir/imports/reimport_preservation_test.exs:386`, `portfolixir/knowledge/events_test.exs:178`, `portfolixir/knowledge/events_test.exs:191`, `portfolixir_web/controllers/api/v1/security_event_controller_test.exs:99` |
| `Portfolixir.Knowledge.Events.count_halvings/1` | lib/portfolixir/knowledge/events.ex:260; its doc names a screen, but the dialog counts list_for_security/2's halvings (security_form_dialog.ex:762). | `portfolixir/knowledge/halving_events_test.exs:275`, `portfolixir/chains/reader_process_test.exs:95`, `portfolixir/lock_race/chain_read_test.exs:142`, `portfolixir/lifecycle/security_merge_halving_test.exs:147`, `portfolixir_web/live/security_halving_chain_form_test.exs:175` |
| `Portfolixir.Knowledge.SecurityEvent.source_qualities/0` | lib/portfolixir/knowledge/security_event.ex:89; test comment says API and MCP enumerate it, but tools.ts:2660 hardcodes its own; Ecto.Enum.dump_values/2 gives the set. | `portfolixir/knowledge/security_event_test.exs:157`, `portfolixir/knowledge/security_event_test.exs:159` |
| `Portfolixir.Knowledge.SecurityNote.authors/0` | lib/portfolixir/knowledge/security_note.ex:99; no caller; one test repeats the literal; Ecto.Enum.dump_values/2 gives the same set from the schema. | `portfolixir/knowledge_test.exs:377` |
| `Portfolixir.Knowledge.count_notes/0` | lib/portfolixir/knowledge.ex:272; no caller, no word that it is for tests; reimport_preservation_test.exs already compares the whole log; Repo.aggregate/3 serves the count. | `portfolixir/imports/reimport_preservation_test.exs:264`, `portfolixir/imports/reimport_preservation_test.exs:390` |
| `Portfolixir.Knowledge.get_note/1` | lib/portfolixir/knowledge.ex:133; no caller; lib reads one note with Repo.get (news/labels.ex:458, predictions.ex:171); the product's read is list_notes/2. | `portfolixir/knowledge_test.exs:360` |
| `Portfolixir.Ledger.Splits.max_cumulative_factor/0` | ledger/splits.ex:561; no caller. Code reads @max_cumulative_factor (splits.ex:575); the doc at splits.ex:98 names the function and needs rewording. | none |
| `Portfolixir.Lifecycle.Freeze.frozen_fields/0` | lifecycle/freeze.ex:62; no caller. validate/1 reads @frozen_fields itself (freeze.ex:71-73). | none |
| `Portfolixir.Lifecycle.MergeFlow.transaction_timeout/0` | lib/portfolixir/lifecycle/merge_flow.ex:134; the test's RecordingRepo already receives the timeout, so it can assert ten minutes on that; Applier's namesake is used. | `portfolixir/lifecycle/merge_flow_timeout_test.exs:33`, `portfolixir/lifecycle/merge_flow_timeout_test.exs:34` |
| `Portfolixir.Lifecycle.RetiredImportHash.reasons/0` | lifecycle/retired_import_hash.ex:39; no caller. lifecycle.ex:310 uses only changeset/1; the Ecto.Enum reads @reasons (line 31). | none |
| `Portfolixir.News.Feed.default_intervals/0` | news/feed.ex:58; no caller. The changeset reads @default_intervals itself (feed.ex:115). | none |
| `Portfolixir.News.Ingest.drop_rows_max/0` | lib/portfolixir/news/ingest.ex:161; the test drives the bound with its own 1,000 and only then compares the accessor (ingest_bounds_test.exs:227); drop that line. | `portfolixir/news/ingest_bounds_test.exs:227` |
| `Portfolixir.News.Ingest.tier_keys_max/0` | news/ingest.ex:154; no caller; code reads @tier_keys_max (line 277). Moduledoc line 40 names it; ingest_bounds_test.exs:134 pins 512 literally. | none |
| `Portfolixir.News.Item.excerpt_max/0` | news/item.ex:102; no caller. The changeset reads @excerpt_max (item.ex:129); the tested twin is Text.excerpt_max/0 (news/text.ex:112). | none |
| `Portfolixir.News.Pace.spacing_ms/0` | news/pace.ex:17; no caller. handle_call reads @spacing_ms (pace.ex:45); fetcher_test.exs:403 tests spacing through reserve/3. | none |
| `Portfolixir.News.Parser.guid_max/0` | lib/portfolixir/news/parser.ex:133. Used only by the test. | `portfolixir/news/parser_test.exs:202` |
| `Portfolixir.News.Parser.refusal_reasons/0` | lib/portfolixir/news/parser.ex:137; no refusal reads this list, so the test at 405 compares a copy with a copy; type reason (95) states the set. | `portfolixir/news/parser_attack_test.exs:91`, `portfolixir/news/parser_attack_test.exs:405` |
| `Portfolixir.News.Retention.feed_days_kept/0` | news/retention.ex:96; no caller. The run reads @feed_days_kept itself (retention.ex:224). | none |
| `Portfolixir.News.Sources.blocked?/1` | No caller (news/sources.ex:111); ingest and promotion use lookup/1, tier/2 and tier_for/2 (news/ingest.ex:251, news/promotion.ex:439). Tests can assert tier_for/2 or lookup/1. | `portfolixir/news/sources_test.exs:64`, `portfolixir/news/sources_test.exs:67`, `portfolixir/news/sources_test.exs:105`, `portfolixir/news/sources_test.exs:107`, `portfolixir/news/sources_test.exs:108` |
| `Portfolixir.News.Text.excerpt_max/0` | No caller (news/text.ex:112); excerpt/1 reads @excerpt_max. text_test.exs:146 already proves 600 through excerpt/1, so drop line 148. | `portfolixir/news/text_test.exs:148` |
| `Portfolixir.News.fetch_now/1` | lib/portfolixir/news.ex:475; no route, tool or page calls it or Scheduler.run_one/2 behind it; ADR-0056 §5 promises an on-demand run: wire or amend. | none |
| `Portfolixir.Periods.default_quick_choice/0` | No caller (periods.ex:197); quick_choice/0 reads @default_quick itself. quick_choice_test.exs:40 already asserts the same keys, so line 41 can go. | `portfolixir/periods/quick_choice_test.exs:41` |
| `Portfolixir.Portfolios.Performance.Bands.levels/0` | performance/bands.ex:138; no caller. The API keeps its own map (bands_param.ex:15); Bands validates against @levels (bands.ex:329). | none |
| `Portfolixir.Portfolios.Performance.Bands.max_bands/0` | performance/bands.ex:144; no caller. The module reads @max_bands itself (bands.ex:804, 895, 1126). | none |
| `Portfolixir.Portfolios.Performance.Bands.scales/0` | performance/bands.ex:147; no caller. The API keeps its own map (bands_param.ex:19); Bands validates against @scales (bands.ex:335). | none |
| `Portfolixir.Portfolios.Performance.Bands.sorts/0` | performance/bands.ex:141; no caller. The API keeps its own map (bands_param.ex:17); Bands validates against @sorts (bands.ex:332). | none |
| `Portfolixir.Portfolios.Performance.previous_analysis/1` | Defined as /2 (performance.ex:185); product uses previous_view_analysis/2 (portfolio_live.ex:1275, dashboard_live.ex:1558). Triage R-138 says removal needs the owner's word on per-portfolio pages. | `portfolixir/portfolios/performance_memo_integration_test.exs:334`, `portfolixir/portfolios/performance_memo_integration_test.exs:339`, `portfolixir/derived/performance_freshness_test.exs:123` |
| `Portfolixir.Portfolios.PolicyRuleVersion.authors/0` | portfolios/policy_rule_version.ex:144; no caller. Only Prediction.authors/0 and SecurityNote.authors/0 are used; the Ecto.Enum reads @authors (line 107). | none |
| `Portfolixir.Portfolios.PolicyRules.version_on/2` | No caller (policy_rules.ex:342); product reads get_rule/2 with as_of and version_in_force (:332, :816). Helper where_in_force_on (:764) and moduledoc line 11 go too. | `portfolixir/portfolios/policy_rules_test.exs:198`, `portfolixir/portfolios/policy_rules_test.exs:200` |
| `Portfolixir.Portfolios.Reconcile.guidance/0` | No caller (reconcile.ex:67); the result embeds @guidance (:156), already asserted through run at reconcile_test.exs:93. The helper test duplicates it. | `portfolixir/portfolios/reconcile_test.exs:356` |
| `Portfolixir.Portfolios.Reconcile.weak_match_caveat/0` | No caller (reconcile.ex:71); rows carry @weak_match_caveat (:281), already asserted through run at reconcile_test.exs:159 and :173. The helper test duplicates it. | `portfolixir/portfolios/reconcile_test.exs:357` |
| `Portfolixir.Portfolios.Risk.max_top_n/0` | No caller (portfolios/risk.ex:73); the cap uses @max_top_n (:232). The API test can state the published 1000 (mcp-server/src/tools.ts:1360). Fix doc mention at :95. | `portfolixir_web/controllers/api_v1_risk_top_n_test.exs:64` |
| `Portfolixir.Portfolios.RiskMetrics.max_correlated_names/0` | No caller (risk_metrics.ex:62); the code uses @max_correlated_names (:88, :313). The API test can state 20 against leading_names. Fix doc mention at :66. | `portfolixir_web/controllers/api_v1_risk_top_n_test.exs:65` |
| `Portfolixir.Portfolios.TargetPlan.statuses/0` | No caller (target_plan.ex:55); the changeset validates @statuses (:69). Its one test only repeats the literal list; assert refusals through changeset/2 instead. | `portfolixir/portfolios/plan_versions_test.exs:330` |
| `Portfolixir.Portfolios.Targets.get_position_target/3` | Defined as /4 (targets.ex:141), no caller; product reads list_position_targets/2, which the same test already asserts at targets_test.exs:262. Fix doc mention at targets.ex:82. | `portfolixir/portfolios/targets_test.exs:253` |
| `Portfolixir.Portfolios.get_portfolio!/1` | portfolios.ex:33; no caller in lib, test, scripts or priv. Every caller uses get_portfolio/1 (valuation.ex:814, target_controller.ex:37). | none |
| `Portfolixir.Portfolios.list_securities_accounts_for_portfolio/1` | No caller (portfolios.ex:383); every page and the API read list_securities_accounts/0 (securities_account_controller.ex:16, portfolio_accounts_live.ex:1517). Eight test files use it only as lookup. | `portfolixir/portfolios/performance/contribution_coupon_test.exs:71`, `portfolixir/portfolios/view_additivity_spike_test.exs:312`, `portfolixir/imports/refused_row_booked_test.exs:58`, `portfolixir/imports/applier_test.exs:863`, `portfolixir/imports/golden_master_test.exs:50` |
| `Portfolixir.Predictions.Calibration.minimum_band_count/0` | predictions/calibration.ex:128; no caller. The widget reads computation_basis.minimum_band_count (prediction_calibration.ex:322), filled from the attribute (calibration.ex:197). | none |
| `Portfolixir.Predictions.Prediction.max_days/0` | No caller (prediction.ex:131); validation uses @max_days (:413). predictions_test.exs:180 and :305 already prove 1830 through create; the accessor test repeats a literal. | `portfolixir/predictions/prediction_changeset_test.exs:122` |
| `Portfolixir.Predictions.Prediction.max_probability/0` | No caller (prediction.ex:116); validation uses @max_probability (:299). predictions_test.exs:183 already accepts 0.99 through create; the accessor test repeats a literal. | `portfolixir/predictions/prediction_changeset_test.exs:120` |
| `Portfolixir.Predictions.Prediction.max_rate/0` | No caller (prediction.ex:123); validation uses @max_rate (:386). prediction_changeset_test.exs:145-151 already proves the bound of 1 through create. | `portfolixir/predictions/prediction_changeset_test.exs:123` |
| `Portfolixir.Predictions.Prediction.min_days/0` | No caller (prediction.ex:127); validation uses @min_days (:412). predictions_test.exs:180 and :292 already prove 7 days through create. | `portfolixir/predictions/prediction_changeset_test.exs:121` |
| `Portfolixir.Predictions.Prediction.min_probability/0` | No caller (prediction.ex:112); validation uses @min_probability (:296). predictions_test.exs:183 and :231 already prove 0.50 through create. | `portfolixir/predictions/prediction_changeset_test.exs:119` |
| `Portfolixir.Predictions.Prediction.rationale_max/0` | No caller (prediction.ex:139); validation uses @rationale_max (:201). predictions_test.exs:431 already refuses 4001 characters through create. | `portfolixir/predictions/prediction_changeset_test.exs:125` |
| `Portfolixir.RuntimeConfig.database_ssl?/0` | No caller (runtime_config.ex:82); config/runtime.exs:132 uses database_options!/3, which parses DATABASE_SSL separately (:985). The tests at 16-27 check an unused parser. | `portfolixir/runtime_config_test.exs:16`, `portfolixir/runtime_config_test.exs:21`, `portfolixir/runtime_config_test.exs:23`, `portfolixir/runtime_config_test.exs:27`, `portfolixir/runtime_config_test.exs:143` |
| `Portfolixir.RuntimeConfig.min_ui_password_length/0` | No caller (runtime_config.ex:140); password_warning/2 uses the attribute (:154). Tests can use lengths 11 and 12, the documented floor (docs/home-deployment.md:234). Fix doc at :144. | `portfolixir/runtime_config_test.exs:348`, `portfolixir/application_boot_warnings_test.exs:221` |
| `Portfolixir.Settings.reset_migration_notice/0` | No caller (settings.ex:421); its doc is wrong, the seed rollback deletes the key by SQL (buckets/scope_seed.ex:379). Remove its write_actor_test.exs:115 entry too. | `portfolixir/settings_test.exs:29` |
| `Portfolixir.Tax.latest_snapshot/3` | No caller (tax.ex:406); page and API use list_snapshots/1 with the same filters and order (tax_live.ex:359, tax_snapshot_controller.ex:37). Tests can take its first row. | `portfolixir/tax/statement_snapshots_test.exs:165`, `portfolixir/tax/identity_folding_test.exs:118` |
| `Portfolixir.Tax.tax_relevant_kinds/0` | tax.ex:612; no caller. The assessment reads @tax_relevant_kinds and answers it as activity_kinds (tax.ex:637, 648). | none |
| `Portfolixir.repo/0` | lib/portfolixir.ex:4; no Portfolixir.repo call in lib, test, config, scripts or priv; ecto_repos names Portfolixir.Repo directly (config/config.exs:4). | none |
| `PortfolixirWeb.Api.V1.SecurityEventController.max_days/0` | No caller (security_event_controller.ex:321); days_param uses @max_days (:329). The API test can state 3650, the documented ten years (docs/integration/api-and-mcp.md:1166). | `portfolixir_web/controllers/api/v1/security_event_controller_test.exs:237` |
| `PortfolixirWeb.BenchmarkScope.cookie_name/0` | No caller (benchmark_scope.ex:85); the module uses @cookie. Other tests already write the literal portfolixir_benchmarks (preference_persistence_test.exs:24). | `portfolixir_web/live/portfolio_benchmark_live_test.exs:1051`, `portfolixir_web/live/portfolio_benchmark_live_test.exs:1061`, `portfolixir_web/live/portfolio_benchmark_live_test.exs:1067`, `portfolixir_web/live/portfolio_benchmark_live_test.exs:1128`, `portfolixir_web/live/portfolio_benchmark_live_test.exs:1135` |
| `PortfolixirWeb.Dashboard.Widgets.PredictionCalibration.no_filters/0` | widgets/prediction_calibration.ex:56; no caller. The dashboard uses PredictionListWidget.no_filters/0 for both widgets (dashboard_live.ex:1251). | none |
| `PortfolixirWeb.HeapCap.max_heap_words/0` | This web delegate (portfolixir_web/heap_cap.ex:49) has no caller; cap!/0 uses Portfolixir.HeapCap.max_heap_words/0 (portfolixir/heap_cap.ex:45), which stays. Point tests there. | `portfolixir/portfolios/performance/walk_memory_bound_test.exs:227`, `portfolixir_web/capped_async_test.exs:129`, `portfolixir_web/decode_bounds_test.exs:119`, `portfolixir_web/heap_cap_test.exs:16` |
| `PortfolixirWeb.Locale.supported_locales/0` | locale.ex:41; no caller. The module reads @supported_locales (locale.ex:57, 99); others call normalize/1 or locale_of/1. | none |
| `PortfolixirWeb.Portfolio.CategoryColors.palette/0` | live/portfolio/category_colors.ex:34; no caller. Pages use at/1, resolve/1 and by_category/1; wealth_stacked_chart_live_test.exs:27 pins its own literal list. | none |
| `PortfolixirWeb.PrivacyMode.cookie_name/0` | privacy_mode.ex:84; no caller. The plug uses @cookie; tests pin the literal "portfolixir_privacy" (privacy_mode_test.exs:16). | none |
| `PortfolixirWeb.RailScope.cookie_name/0` | rail_scope.ex:48; no caller. The plug uses @cookie; the test pins the literal "portfolixir_rail" (rail_preference_test.exs:15). | none |
| `PortfolixirWeb.Risk.PolicyRuleFormat.words/2` | live/risk/policy_rule_format.ex:76; no caller, replaced by word_parts/2 (own_rules.ex:232). word_parts/2's doc refers to words/2 and needs rewording. | none |
| `PortfolixirWeb.UiAuth.session_key/0` | No caller (ui_auth.ex:32); login uses put_authenticated/1 (session_controller.ex:88). Tests can call it, then adjust stamp or fingerprint, as server_written_preferences_test.exs:91 does. | `portfolixir_web/ui_auth_test.exs:309`, `portfolixir_web/ui_auth_test.exs:385`, `portfolixir_web/ui_auth_test.exs:421`, `portfolixir_web/live_session_expiry_test.exs:32` |
| `PortfolixirWeb.ViewScope.cookie_name/0` | No caller (view_scope.ex:60); the module uses @cookie. Other tests already write the literal portfolixir_view. PrivacyMode and RailScope hold callerless twins (privacy_mode.ex:84, rail_scope.ex:48). | `portfolixir_web/live/view_scope_test.exs:190`, `portfolixir_web/live/view_scope_test.exs:203`, `portfolixir_web/live/view_scope_test.exs:219`, `portfolixir_web/live/view_scope_test.exs:231`, `portfolixir_web/live/view_scope_test.exs:240` |
| `PortfolixirWeb.WidgetsLive.later_kinds/0` | No caller (widgets_live.ex:58); the page draws @later (:390). Tests can read the rendered data-later-kind cards on /widgets. Fix doc mention at :11. | `portfolixir_web/live/widget_catalogue_test.exs:113`, `portfolixir_web/live/dashboard_risk_widgets_test.exs:201` |
