# Test Review: the pruning list - 2026-12-22

Part of `test-review-triage-2026-12-22.md`, at commit `b099553`. **A proposal: nothing
was removed.** Paths are under `test/`. The list is not a licence to delete: a
story that takes a case out breaks its rule once and shows the case in "Held by"
turning red (decision D-3). A line number that no longer fits means that the
file has moved on; find the case by its rule.

Cases that become rows of a table beside their siblings are not here; they stand
in the steps of `test-review-target-2026-12-22.md`.

## 1. Cases that go without replacement (346)

Each has a named test that holds its rule, a second reader who agreed after trying to refute it, and a run where the code can be broken. "Twin" is the case in the third column.

| Evidence | Cases |
|---|---|
| the twin alone notices every broken line the case notices | 145 |
| the twin alone misses some; the rest of the suite, without any case on this list, notices them | 80 |
| fewer than three broken lines to compare; the reading decides | 60 |
| the case executes no code of its own (it tests a test, a file or a script) | 42 |
| no run possible; the reading decides | 19 |


### Accounts valuation (17)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/fx/exchange_rate_test.exs:44` | A rate of zero is refused on the rate field. | `portfolixir/catalog/provider_data_bounds_test.exs:232` | read; only 0 broken lines to compare |
| `portfolixir/fx/rate_sync_test.exs:34` | An enabled scheduler syncs the rates shortly after startup instead of after its first interval. | `portfolixir/fx/history_backfill_test.exs:867` | read; only 1 broken line to compare |
| `portfolixir/fx_test.exs:108` | rate/3 takes the newest rate on or before the as-of date. | `portfolixir/fx_test.exs:68` | twin notices all 4 |
| `portfolixir/fx_test.exs:119` | rate/2 answers no_rate when the target currency has no stored rate. | `portfolixir/fx_test.exs:63` | twin notices all 6 |
| `portfolixir/fx_test.exs:143` | An empty rate batch succeeds with a count of zero. | `portfolixir/catalog/provider_data_bounds_test.exs:165` | no code of its own |
| `portfolixir/portfolios/category_result_test.exs:147` | A category's percentage is its result over its cost, never the mean of the members' percentages. | `portfolixir/portfolios/category_result_test.exs:87` | twin notices all 5 |
| `portfolixir/portfolios/category_result_test.exs:186` | A member without any price is left out of the sums and named with its reason. | `portfolixir/portfolios/category_result_test.exs:1195` | twin notices all 4 |
| `portfolixir/portfolios/category_result_test.exs:395` | The portfolio read states its scope, no view and its base currency. | `portfolixir/portfolios/category_result_test.exs:453` | twin notices all 3 |
| `portfolixir/portfolios/costs_test.exs:45` | Costs sum fee and tax legs plus standalone bookings, with tax refunds netted against taxes. | `portfolixir/portfolios/costs_test.exs:354` | twin notices all 5 |
| `portfolixir/portfolios/snapshot_transaction_costs_test.exs:249` | A cross-currency trade's fees and taxes count in its cash account's currency. | `portfolixir/portfolios/performance_fx_test.exs:207` | twin misses 1, the rest of the suite notices all |
| `portfolixir/portfolios/view_valuation_test.exs:305` | Valuing a deleted view answers view_not_found instead of crashing. | `portfolixir/portfolios/valuation_view_holdings_test.exs:34` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/portfolio_accounts_live_test.exs:674` | Tag separately turns the pair's one chip group into one per account. | `portfolixir_web/live/accounts_bucket_cell_test.exs:80` | twin notices all 3 |
| `portfolixir_web/live/portfolio_accounts_live_test.exs:775` | A depot and cash account whose buckets differ show separate chip groups without being asked. | `portfolixir_web/live/portfolio_accounts_live_test.exs:134` | twin notices all 4 |
| `portfolixir_web/live/portfolio_accounts_live_test.exs:853` | The liquidity-role select has a label attached to it. | `portfolixir_web/live/floor_second_pass_live_test.exs:338` | twin notices all 5 |
| `portfolixir_web/live/portfolio_accounts_live_test.exs:1427` | A cash account without bookings shows a dash as its balance. | `portfolixir_web/live/floor_second_pass_live_test.exs:303` | twin notices all 5 |
| `portfolixir_web/live/portfolio_accounts_live_test.exs:1435` | A refused balance keeps the dialog open with the reason shown. | `portfolixir_web/live/decimal_inputs_live_test.exs:440` | twin notices all 4 |
| `portfolixir_web/live/portfolio_accounts_live_test.exs:1456` | A forged overflow event for an unknown owner does not crash the page. | `portfolixir_web/live/live_event_payload_test.exs:55` | read; only 1 broken line to compare |

### Allocation targets (25)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/buckets/buckets_guard_test.exs:19` | The database refuses a bucket insert that carries no journal actor. | write_actor_test.exs:383 holds the buckets guard trigger, append_only_test.exs:39 its refusal; the classification guards were dropped on the same ground. | read only |
| `portfolixir/buckets_test.exs:187` | One depot assignment write leaves exactly one journal entry. | `portfolixir/buckets/assignment_journal_test.exs:57` | twin notices all 3 |
| `portfolixir/buckets_test.exs:210` | A mixed stored override is logged and read as explicit-empty. | `portfolixir/buckets/assignment_lock_test.exs:196` | read; only 2 broken lines to compare |
| `portfolixir/buckets_test.exs:234` | A cash account carries the bucket set assigned to it, journaled once. | `portfolixir/buckets/assignment_journal_test.exs:57` | twin misses 1, the rest of the suite notices all |
| `portfolixir/engines/bucket_resolution_test.exs:56` | An untagged holding is outside a view with an include set | `portfolixir/engines/bucket_resolution_test.exs:51` | twin notices all 3 |
| `portfolixir/journal/classifications_journal_test.exs:228` | Unassigning a security journals one delete | `portfolixir/classifications/row_gone_test.exs:59` | twin notices all 6 |
| `portfolixir/journal/classifications_journal_test.exs:267` | The database refuses an assignment written without a journal actor | `write_actor_test.exs:383` | twin misses 2, the rest of the suite notices all |
| `portfolixir/journal/classifications_journal_test.exs:306` | The database refuses a classification written without a journal actor | `write_actor_test.exs:383` | twin misses 2, the rest of the suite notices all |
| `portfolixir/journal/classifications_journal_test.exs:312` | The database refuses a category written without a journal actor | `write_actor_test.exs:383` | twin misses 4, the rest of the suite notices all |
| `portfolixir/portfolios/allocation_test.exs:475` | A row names its direct children's target sum, nil without one; the plan's sum counts roots' own weights. | `portfolixir/portfolios/plan_sum_test.exs:74` | twin misses 7, the rest of the suite notices all |
| `portfolixir/portfolios/allocation_test.exs:519` | A plan without any target sums to 0; a targeted child under a blank root counts into the sum. | `portfolixir/portfolios/plan_sum_test.exs:180` | twin misses 5, the rest of the suite notices all |
| `portfolixir/portfolios/allocation_test.exs:734` | On the currency tree USD cash counts into the USD category at its base-currency value. | `portfolixir/portfolios/allocation_test.exs:784` | twin notices all 5 |
| `portfolixir/portfolios/allocation_test.exs:2366` | A position sum is its category's target and counts into a blank parent. | `portfolixir/portfolios/plan_sum_test.exs:136` | twin misses 7, the rest of the suite notices all |
| `portfolixir/portfolios/position_target_unique_test.exs:152` | The database refuses a second position row for one security in a plan. | `portfolixir/portfolios/position_target_unique_test.exs:89` | twin notices all 4 |
| `portfolixir/portfolios/targets_test.exs:151` | Reading one category's target returns the stored row, or nil when none exists. | `portfolixir/portfolios/target_plans_test.exs:216` | twin notices all 5 |
| `portfolixir_web/controllers/api_v1_targets_test.exs:157` | An allocation row carries the sum of its direct children's targets, null without any. | `portfolixir/portfolios/allocation_test.exs:475` | twin misses 3, the rest of the suite notices all |
| `portfolixir_web/controllers/api_v1_targets_test.exs:212` | The cash target feeds the cash row, and counting cash joins the 100% basis. | `portfolixir/portfolios/allocation_test.exs:563` | twin misses 5, the rest of the suite notices all |
| `portfolixir_web/controllers/api_v1_targets_test.exs:365` | A target weight above 1 is refused, and deleting a target answers the count. | `portfolixir/portfolios/targets_test.exs:88` | twin misses 3, the rest of the suite notices all |
| `portfolixir_web/controllers/api_v1_targets_test.exs:1054` | A cash target above 1 answers 422 on cash_target_weight. | `portfolixir_web/controllers/api_v1_target_weight_scale_test.exs:146` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/live/allocation_zero_value_drift_live_test.exs:110` | A weight or cash target with too many decimals is refused naming the precision; nothing is stored. | `portfolixir_web/live/copy_dialog_states_live_test.exs:1026` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/buckets_live_test.exs:336` | Saving a view with a bucket deleted meanwhile is refused in words and leaves its filter unchanged. | `portfolixir_web/live/buckets_live_view_save_test.exs:58` | twin notices all 4 |
| `portfolixir_web/live/classifications_live_test.exs:46` | A tree with categories and unassigned securities shows a note asking to sort them. | `portfolixir_web/live/classifications_view_scope_test.exs:643` | read; only 1 broken line to compare |
| `portfolixir_web/live/classifications_live_test.exs:278` | Dragging a security onto a category stores the assignment; unassigning removes it. | `portfolixir_web/live/classifications_plan_follows_tree_test.exs:159` | twin notices all 6 |
| `portfolixir_web/live/classifications_result_reload_test.exs:197` | Creating a category computes the result again. | `portfolixir_web/live/classifications_result_reload_test.exs:212` | twin notices all 5 |
| `portfolixir_web/live/policy_rule_reference_live_test.exs:65` | Deleting a category, classification or view that a rule reads names the rule and offers no delete. | `portfolixir_web/live/delete_preview_dialog_live_test.exs:367` | twin misses 2, the rest of the suite notices all |

### Dashboard (24)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/dashboards/arrange_test.exs:242` | The dashboards context arranges a layout with the registry's sizes. | `portfolixir_web/live/dashboard_edit_arrange_test.exs:401` | twin notices all 5 |
| `portfolixir/dashboards/dashboard_test.exs:140` | Reading dashboards on a fresh instance stores nothing and offers the template Overview. | `portfolixir/dashboards/attack_test.exs:544` | twin misses 1, the rest of the suite notices all |
| `portfolixir/dashboards/layout_test.exs:113` | A column or row off the grid, missing or not a whole number is refused naming the field. | `portfolixir/dashboards/attack_test.exs:59` | twin notices all 8 |
| `portfolixir/dashboards/no_atom_test.exs:87` | The VM's atom count rises when atoms are made (a check of the test's own instrument). | `portfolixir/dashboards/no_atom_test.exs:77` | no code of its own |
| `portfolixir/dashboards/starters_test.exs:533` | A single starter missing on an existing instance is stored after the others, before the operator's own. | `portfolixir/dashboards/starters_test.exs:440` | twin notices all 5 |
| `portfolixir/dashboards/widgets_test.exs:255` | The movers widget names both movers routes, the movers read function and a view scope. | `portfolixir_web/controllers/api/v1/dashboard_controller_test.exs:61` | no code of its own |
| `portfolixir/dashboards/writes_test.exs:91` | A create with a too long name or an unknown widget kind writes and journals nothing. | `portfolixir_web/controllers/api/v1/dashboard_controller_test.exs:481` | twin notices all 4 |
| `portfolixir_web/live/allocation_positions_mode_test.exs:282` | A plan that steers only cash scales nothing, so no allocated portion is named. | `portfolixir/portfolios/allocation_test.exs:2590` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/live/allocation_positions_mode_test.exs:407` | The worklist's security names wrap in a 9rem column under 560 px. | `invariants/css_layout_sweep_test.exs:249` | no code of its own |
| `portfolixir_web/live/allocation_positions_mode_test.exs:524` | Without a plan no category carries a target, so no segment names one. | `portfolixir/portfolios/allocation_test.exs:3054` | twin misses 3, the rest of the suite notices all |
| `portfolixir_web/live/currency_mismatch_live_test.exs:227` | A provider stating the security's own currency, or none yet, is no finding. | `portfolixir/catalog/data_quality_currency_mismatch_test.exs:57` | twin misses 4, the rest of the suite notices all |
| `portfolixir_web/live/dashboard_dom_ids_test.exs:113` | Wealth's and Risk's „Kennzahlen“ can stand on one dashboard without sharing a DOM id. | `portfolixir_web/live/dashboard_dom_ids_test.exs:176` | read; only 1 broken line to compare |
| `portfolixir_web/live/dashboard_rebounders_widget_test.exs:225` | Two answered windows draw two columns of seven at L and XL, newest first. | `portfolixir_web/live/dashboard_rebounders_widget_test.exs:251` | twin notices all 5 |
| `portfolixir_web/live/dashboard_test.exs:498` | With no finding the data-quality widget says so quietly and draws no list. | `portfolixir_web/live/dashboard_dq_held_first_test.exs:236` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/dashboard_test.exs:594` | A stored logo whose file is gone counts as missing; a deliberate no-logo choice does not. | `portfolixir/catalog/data_quality_test.exs:139` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/dashboard_test.exs:812` | A bond quoted and booked on one scale is no finding. | `portfolixir/catalog/data_quality_test.exs:332` | twin misses 4, the rest of the suite notices all |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:686` | The next due date is written in the German house format. | `portfolixir_web/format_test.exs:157` | twin misses 4, the rest of the suite notices all |
| `portfolixir_web/live/dashboard_upcoming_test.exs:85` | A month-dated event is due once its month reaches into the horizon. | `portfolixir/knowledge/events_test.exs:226` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/live/dashboard_upcoming_test.exs:99` | With nothing due the widget says so and lists nothing. | `portfolixir_web/live/dashboard_d4_widgets_test.exs:713` | twin notices all 5 |
| `portfolixir_web/live/dashboard_widget_figures_test.exs:477` | Tops and flops draw the movers route's rows and figures in order. | `portfolixir_web/live/dashboard_movers_test.exs:247` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/performance_table_summary_test.exs:265` | A benchmark that is the only holding shows the row's own TTWROR in every row. | `portfolixir/portfolios/performance_table_slices_test.exs:99` | twin misses 7, the rest of the suite notices all |
| `portfolixir_web/live/risk_live_test.exs:282` | The metrics' tip says how many of the largest names the correlations cover. | `portfolixir_web/live/risk_explanations_live_test.exs:75` | twin notices all 4 |
| `portfolixir_web/plugs/host_guard_test.exs:35` | The Host is matched whatever its letter case. | `portfolixir_web/plugs/host_guard_test.exs:47` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/plugs/host_guard_test.exs:41` | A LiveView mounts on an allowed Host. | `portfolixir_web/components/version_foot_test.exs:136` | twin notices all 3 |

### Gates (20)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `invariants/cascade_removals_test.exs:34` | Every cascading foreign key into a journal-armed table is listed with the delete that removes its rows. | `invariants/cascade_removals_test.exs:51` | no code of its own |
| `invariants/css_layout_sweep_test.exs:527` | The Quotes tab states its price basis in one line for every layout. | `portfolixir_web/live/security_page_explanations_live_test.exs:477` | no code of its own |
| `invariants/css_spacing_scale_test.exs:35` | The heading ramp's size and weight tokens are defined. | `invariants/css_theme_token_parity_test.exs:74` | no code of its own |
| `invariants/css_tables_conformance_test.exs:219` | The stacked chart's legend shows each band's figures beside its name on a phone. | closing_act_layout_test.exs:176 already measures this in the browser; a merged stylesheet row would add nothing. | read only |
| `invariants/derived_never_a_write_source_test.exs:133` | The write seams reference only the derived layer's announcer. | `invariants/derived_never_a_write_source_test.exs:91` | no code of its own |
| `invariants/import_hash_writers_test.exs:182` | Booking a transaction with a retired hash through the ledger answers an error on import_hash. | `portfolixir/lifecycle/cash_merge_test.exs:784` | twin notices all 3 |
| `invariants/import_hash_writers_test.exs:203` | Re-importing an export whose row a merge retired books nothing and reports layer retired. | `portfolixir/lifecycle/cash_merge_reimport_test.exs:72` | twin notices all 6 |
| `invariants/import_hash_writers_test.exs:281` | The database refuses retiring a hash a live transaction still holds. | `invariants/import_hash_writers_test.exs:301` | twin notices all 4 |
| `invariants/import_hash_writers_test.exs:319` | A cash merge deletes an imported internal transfer, then retires its hash under the merge record. | cash_merge_test.exs:784 and cash_merge_reimport_test.exs:72 already pin retirement, reason, record and the imported hash. | read only |
| `invariants/import_hash_writers_test.exs:353` | A depot merge retires a collapsed row's hash, superseded by the row that stays. | `portfolixir/lifecycle/depot_merge_test.exs:1076` | twin notices all 7 |
| `invariants/import_hash_writers_test.exs:378` | A security merge retires a collapsed row's hash, superseded by the row that stays. | `portfolixir/lifecycle/security_merge_test.exs:771` | twin notices all 7 |
| `invariants/import_hash_writers_test.exs:492` | One transaction books 20,000 hashed rows without exhausting the lock table. | `invariants/import_hash_writers_test.exs:460` | read; only 2 broken lines to compare |
| `invariants/import_hash_writers_test.exs:579` | The database refuses a hashed balance anchor or split from a raw insert. | `invariants/import_hash_writers_test.exs:526` | twin notices all 3 |
| `invariants/lifecycle_foreign_key_dispositions_test.exs:83` | A reference declared to refuse a delete is refused by the database as well. | `invariants/lifecycle_foreign_key_dispositions_test.exs:112` | no code of its own |
| `invariants/lifecycle_foreign_key_dispositions_test.exs:127` | The foreign-key query sees keys onto all three tables, composite ones with both columns. | `invariants/lifecycle_foreign_key_dispositions_test.exs:30` | no code of its own |
| `invariants/native_dialog_test.exs:54` | An open dialog stays open when the server patches the page. | `browser/info_tips_placement_test.exs:65` | read only |
| `invariants/no_compact_form_test.exs:139` | The rendering check recognises a compact form in a sized tile and in a section. | `invariants/no_compact_form_test.exs:120` | no code of its own |
| `invariants/no_compact_form_test.exs:173` | The source check recognises a compact slot handed to the frame. | `invariants/no_compact_form_test.exs:166` | no code of its own |
| `invariants/projection_no_catch_all_test.exs:21` | A booking kind the ledger projection does not know raises instead of having no effect. | `portfolixir/ledger/projection_test.exs:253` | no code of its own |
| `invariants/scope_b2_outbound_chokepoint_test.exs:571` | The bounded client's one issuing call pins GET and clears the payload. | `invariants/scope_b2_outbound_chokepoint_test.exs:487` | no code of its own |

### Imports (46)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/catalog/security_asset_class_inference_test.exs:449` | A brand name without any class word has no class. | `portfolixir/catalog/security_asset_class_inference_test.exs:490` | read; only 2 broken lines to compare |
| `portfolixir/derived/refresher_test.exs:143` | A burst of bumps naming two bases costs two refreshes. | `portfolixir/derived/refresher_test.exs:65` | twin notices all 3 |
| `portfolixir/fx/history_backfill_test.exs:143` | With no currency due, the automatic backfill asks the provider nothing. | `portfolixir/fx/history_backfill_test.exs:154` | twin notices all 7 |
| `portfolixir/imports/applier_security_ladder_test.exs:488` | An approved match that still holds imports normally. | `portfolixir/imports/preview_simulates_creations_test.exs:108` | twin notices all 6 |
| `portfolixir/imports/applier_test.exs:341` | Applying the same file twice creates nothing the second time. | `portfolixir/imports/idempotency_property_test.exs:92` | twin misses 3, the rest of the suite notices all |
| `portfolixir/imports/coupon_reimport_test.exs:130` | Re-dropping a file whose coupons were stored without their bond is all hash hits and books nothing. | `portfolixir/imports/coupon_reimport_test.exs:166` | twin notices all 6 |
| `portfolixir/imports/csv_gesamtpreis_reimport_test.exs:97` | Two rows of one day giving only a Gesamtpreis hash apart, so both book. | `portfolixir/imports/import_hash_test.exs:114` | twin misses 4, the rest of the suite notices all |
| `portfolixir/imports/decimals_test.exs:13` | A grouped German amount with decimals reads exactly. | `portfolixir/imports/decimals_test.exs:152` | read; only 1 broken line to compare |
| `portfolixir/imports/decimals_test.exs:18` | An ungrouped German amount with decimals reads exactly. | `portfolixir/imports/decimals_test.exs:81` | read; only 1 broken line to compare |
| `portfolixir/imports/decimals_test.exs:23` | A German whole number without a comma reads exactly. | `portfolixir/imports/decimals_test.exs:81` | read; only 2 broken lines to compare |
| `portfolixir/imports/decimals_test.exs:28` | An empty or missing cell is no value. | `portfolixir/imports/decimals_test.exs:102` | no code of its own |
| `portfolixir/imports/decimals_test.exs:33` | A cell that is no number is refused with the cell as written. | `portfolixir/imports/decimals_test.exs:60` | no code of its own |
| `portfolixir/imports/decimals_test.exs:97` | A cell valid in both notations reads as German thousands. | `portfolixir/imports/decimals_test.exs:119` | read; only 2 broken lines to compare |
| `portfolixir/imports/portfolio_performance/csv_parser_test.exs:93` | Midnight reads as no time, and a real time of day is kept. | `portfolixir/imports/csv_hash_pin_test.exs:382` | twin notices all 9 |
| `portfolixir/imports/portfolio_performance/json_parser_test.exs:194` | A split-off refund's row label names the row it was split from. | `portfolixir/imports/csv_hash_pin_test.exs:167` | twin notices all 6 |
| `portfolixir/imports/portfolio_performance/json_parser_test.exs:1159` | The first transaction of the export becomes the first entry, numbered 1. | `portfolixir/imports/csv_hash_pin_test.exs:167` | twin notices all 7 |
| `portfolixir/imports/portfolio_performance_test.exs:88` | A JSON row in an unlisted currency becomes a numbered row error, not an entry. | `portfolixir_web/live/imports_live_test.exs:3384` | twin notices all 4 |
| `portfolixir/imports/preview_store_test.exs:26` | A parked preview comes back with its mapping. | `portfolixir/imports/preview_store_test.exs:51` | no code of its own |
| `portfolixir/imports/preview_store_test.exs:44` | An unknown key has no parked preview. | `portfolixir/imports/preview_store_test.exs:51` | no code of its own |
| `portfolixir/imports/preview_store_test.exs:60` | Deleting an unknown key succeeds and does nothing. | `portfolixir/imports/preview_store_test.exs:256` | no code of its own |
| `portfolixir/imports/preview_store_test.exs:135` | Past the entry budget the oldest-touched preview is dropped, the others stay. | `portfolixir/imports/preview_store_test.exs:160` | twin notices all 4 |
| `portfolixir/imports/preview_test.exs:25` | The entries of a preview are counted per kind. | `portfolixir/imports/preview_test.exs:45` | no code of its own |
| `portfolixir/imports/reimport_contract_test.exs:462` | One booking listed under old and new ISIN of one security books once and is reported. | `portfolixir/imports/applier_security_ladder_test.exs:388` | twin misses 4, the rest of the suite notices all |
| `portfolixir/imports/reimport_survival_test.exs:371` | The preview's security keys are the keys the apply derives from the file's rows. | `portfolixir/imports/preview_simulates_creations_test.exs:108` | twin misses 1, the rest of the suite notices all |
| `portfolixir/imports/security_resolver_test.exs:137` | A reference nothing matches is a new security. | `portfolixir/imports/security_resolver_test.exs:100` | read; only 1 broken line to compare |
| `portfolixir/imports/security_resolver_test.exs:273` | Ticker and name agreeing on one security match it without a decision. | `portfolixir/imports/security_resolver_test.exs:100` | read; only 2 broken lines to compare |
| `portfolixir/imports/security_resolver_test.exs:728` | A file covering most booked securities still lists the configured ones it leaves out. | `portfolixir/imports/security_resolver_test.exs:739` | twin notices all 6 |
| `portfolixir/input/default_ignorable_characters_test.exs:119` | Every default-ignorable character is refused, counted and spelled by the text rule. | `portfolixir/input/text_test.exs:300` | twin notices all 3 |
| `portfolixir/input/default_ignorable_characters_test.exs:146` | Single variation selectors after Latin letters are refused as invisible characters. | `portfolixir/input/text_test.exs:300` | twin notices all 3 |
| `portfolixir/input/default_ignorable_characters_test.exs:176` | A research note carrying U+034F is refused. | `portfolixir/input/text_test.exs:300` | twin misses 4, the rest of the suite notices all |
| `portfolixir/input/default_ignorable_characters_test.exs:232` | A security name is stored without its default-ignorable characters. | `portfolixir/input/default_ignorable_characters_test.exs:334` | twin misses 4, the rest of the suite notices all |
| `portfolixir_web/live/imports_correction_live_test.exs:602` | The done page names no uncorrected bookings when every stored booking agrees with the file. | `portfolixir_web/live/imports_correction_live_test.exs:466` | read; only 2 broken lines to compare |
| `portfolixir_web/live/imports_correction_live_test.exs:1038` | A JSON file's refused sale states its figures in the page language's notation. | `portfolixir/imports/portfolio_performance/json_parser_test.exs:437` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/imports_correction_live_test.exs:1801` | A refused transfer stored under the old reading states each account's stored figure and difference. | `portfolixir/imports/cash_correction_test.exs:1047` | twin misses 6, the rest of the suite notices all |
| `portfolixir_web/live/imports_live_test.exs:194` | A CSV row error names the row a spreadsheet shows. | `portfolixir_web/live/imports_live_test.exs:3325` | twin notices all 3 |
| `portfolixir_web/live/imports_live_test.exs:480` | The preview offers an empty bucket-tag field with a placeholder and no portfolio picker. | `portfolixir_web/live/imports_preview_surface_live_test.exs:240` | read; only 2 broken lines to compare |
| `portfolixir_web/live/imports_live_test.exs:497` | An import books into the default portfolio and tags every account it creates. | `portfolixir/imports/applier_test.exs:474` | twin misses 5, the rest of the suite notices all |
| `portfolixir_web/live/imports_live_test.exs:2205` | An account renamed in the app is prefilled by its former name and booked there. | `portfolixir_web/live/imports_done_page_live_test.exs:215` | twin notices all 3 |
| `portfolixir_web/live/imports_live_test.exs:3384` | A row in an unlisted currency is refused by name and creates no account. | `portfolixir/imports/portfolio_performance/json_parser_test.exs:633` | read; only 0 broken lines to compare |
| `portfolixir_web/live/imports_refund_row_errors_live_test.exs:58` | A delivery with a tax refund and a booking with a negative fee are refused with a remedy. | `portfolixir/imports/portfolio_performance/json_parser_test.exs:1033` | twin misses 5, the rest of the suite notices all |
| `portfolixir_web/live/imports_refund_row_errors_live_test.exs:101` | A CSV cash transfer with a tax refund is refused with its remedy. | `portfolixir/imports/portfolio_performance/csv_parser_test.exs:668` | twin misses 3, the rest of the suite notices all |
| `portfolixir_web/live/imports_unseen_name_live_test.exs:384` | A name whose rows are booked but for one new row stays withheld after the dry run answers. | `portfolixir/imports/unseen_name_probe_test.exs:276` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/live/imports_unseen_name_live_test.exs:679` | In a file where no name has a stored hit, no name is withheld and every row is prefilled. | `portfolixir/imports/unseen_name_probe_test.exs:103` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/imports_unseen_name_live_test.exs:707` | In a file where every name has a stored hit, no name is withheld, a former name included. | `portfolixir/imports/unseen_name_probe_test.exs:116` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/live/imports_upload_size_bounds_test.exs:116` | A CSV of one million empty lines is refused with the row cap and the page lives. | `portfolixir_web/live/imports_upload_size_bounds_test.exs:148` | twin notices all 5 |
| `portfolixir_web/live/imports_upload_size_bounds_test.exs:124` | A CSV row whose note passes the free-text cap is a row error; a short note previews. | `portfolixir/imports/portfolio_performance/csv_parser_test.exs:844` | twin misses 1, the rest of the suite notices all |

### Lifecycle (18)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/crashes/crash_benchmark_test.exs:112` | Without a crash benchmark the read detects nothing and gives no_crash_benchmark as reason. | `portfolixir_web/controllers/api/v1/crash_controller_test.exs:147` | twin notices all 3 |
| `portfolixir/journal/journal_test.exs:154` | The market-data quote upsert leaves no journal entry. | `portfolixir/catalog/quotes_authored_test.exs:75` | twin notices all 5 |
| `portfolixir/journal/journal_test.exs:171` | The journal list leaves out scenario entries unless they are asked for. | `portfolixir_web/controllers/api_v1_journal_since_test.exs:151` | read; only 1 broken line to compare |
| `portfolixir/journal/portfolios_journal_test.exs:155` | Deleting an unreferenced depot leaves a journaled delete entry. | `portfolixir/lifecycle/delete_test.exs:644` | twin notices all 3 |
| `portfolixir/lifecycle/account_names_test.exs:736` | Two unused name-error helpers are no longer exported. | `portfolixir/lifecycle/account_names_test.exs:490` | read; only 1 broken line to compare |
| `portfolixir/lifecycle/cash_merge_test.exs:1179` | Two previews of an unchanged pair carry one digest, and a new booking changes it. | `portfolixir/lifecycle/cash_merge_test.exs:1016` | read; only 2 broken lines to compare |
| `portfolixir/lifecycle/delete_test.exs:400` | The database refuses to delete a row that still carries a membership. | `invariants/lifecycle_foreign_key_dispositions_test.exs:112` | twin misses 4, the rest of the suite notices all |
| `portfolixir/lifecycle/security_merge_test.exs:1139` | The plan digest is the same for an unchanged pair and changes when a booking does. | `portfolixir/lifecycle/security_merge_test.exs:1049` | twin notices all 4 |
| `portfolixir/lock_race/news_fetch_attack_test.exs:322` | A fetch waits for a delete holding its feed's security, which is refused, then stores its item. | `portfolixir/lock_race/news_fetch_attack_test.exs:305` | twin notices all 8 |
| `portfolixir/lock_race/news_n34_attack_test.exs:133` | An assignment of the source's item to the target waits for the merge; the item is the target's. | `portfolixir/lock_race/news_recluster_attack_test.exs:352` | twin misses 3, the rest of the suite notices all |
| `portfolixir/lock_race/news_recluster_attack_test.exs:323` | A merge waits for a delete that re-homed an item to its source; the item ends on the target. | `portfolixir/lock_race/security_delete_candidates_order_test.exs:146` | twin notices all 8 |
| `portfolixir/lock_race/security_merge_split_test.exs:262` | A split booked after a merge reaches every portfolio whose bookings the merge moved. | `portfolixir/lock_race/security_merge_split_test.exs:135` | twin notices all 8 |
| `portfolixir/news/retier_attack_test.exs:301` | A two-label row that looks like a public suffix covers every domain under it. | `portfolixir/news/retier_attack_test.exs:221` | twin notices all 6 |
| `portfolixir/portfolios/performance/movers_attack_test.exs:398` | Two securities equal on every key stand together in the highest half, in creation order. | `portfolixir/portfolios/performance/movers_test.exs:656` | twin notices all 7 |
| `portfolixir/portfolios/performance/movers_attack_test.exs:844` | After a merge only the surviving security is held, with the summed quantity. | `portfolixir/lifecycle/security_merge_test.exs:289` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/controllers/api/v1/merge_fifo_restatement_test.exs:283` | The realized gains move across the apply by exactly the change the preview states. | `portfolixir_web/controllers/api/v1/merge_fifo_restatement_test.exs:73` | twin notices all 7 |
| `portfolixir_web/controllers/api/v1/security_merge_identifier_messages_test.exs:67` | A security created over the API keeps a free-text ISIN as sent. | `portfolixir_web/controllers/api/v1/security_merge_identifier_messages_test.exs:72` | twin notices all 4 |
| `portfolixir_web/controllers/api_v1_named_principals_test.exs:85` | The journal's actor label never comes from a header the caller sends. | `portfolixir_web/controllers/api_v1_named_principals_test.exs:108` | twin notices all 4 |

### News (11)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/news/assignment_test.exs:140` | A held security is matched without a watch flag. | `portfolixir/news/universe_test.exs:65` | twin misses 6, the rest of the suite notices all |
| `portfolixir/news/matcher_lock_scope_test.exs:60` | A sandboxed transaction does not wait for another one's matcher lock. | `portfolixir/news/matcher_lock_scope_test.exs:53` | no code of its own |
| `portfolixir/news/matcher_test.exs:52` | A title naming one security is assigned to it. | `portfolixir/news/matcher_test.exs:140` | twin notices all 6 |
| `portfolixir/news/matcher_test.exs:57` | A title naming no security leaves the item unassigned. | `portfolixir/news/matcher_test.exs:185` | twin notices all 5 |
| `portfolixir/news/n34_attack_test.exs:163` | A cursor whose seconds are moved ahead under the old signature is refused. | `portfolixir/news/n34_attack_test.exs:81` | read; only 2 broken lines to compare |
| `portfolixir/news/promotion_test.exs:644` | The promotion refuses no stored link because of its length. | `portfolixir/news/promotion_test.exs:630` | no code of its own |
| `portfolixir/news/scheduler_test.exs:255` | A host that raises records fetch_failed and one that stalls records timeout, on their own feeds. | fetcher_test:240 has the stall at a 50 ms deadline, scheduler_test:183 the isolation, once its crash is raised in the plug. | read only |
| `portfolixir/news/stories_bounds_test.exs:75` | Items each within the window of the next form one story however long the chain. | `portfolixir/news/stories_test.exs:156` | twin notices all 4 |
| `portfolixir/news_docs_test.exs:145` | ADR-0056 §5 says a sec.gov feed without a user agent has every fetch refused. | `portfolixir/news/fetcher_test.exs:287` | no code of its own |
| `portfolixir_web/controllers/api_v1_news_digest_test.exs:536` | With no label stored, digest, list and get answer without label fields. | `portfolixir_web/controllers/api_v1_news_label_reads_test.exs:347` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/controllers/api_v1_news_n34_attack_test.exs:216` | Fresh consumer names fill the cap, and no API path removes a consumer. | `portfolixir_web/controllers/api_v1_news_digest_cursor_test.exs:183` | twin notices all 7 |

### Performance (41)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/catalog/security_search/portfolio_performance_test.exs:38` | A hit of type ETP is an ETF. | `portfolixir/catalog/security_search/portfolio_performance_test.exs:101` | twin notices all 4 |
| `portfolixir/catalog/security_search/portfolio_performance_test.exs:63` | A government bond type, or a bond with a state's description, is a government bond. | `portfolixir/catalog/security_search/portfolio_performance_test.exs:101` | twin notices all 5 |
| `portfolixir/catalog/security_search/portfolio_performance_test.exs:83` | A type the mapping does not know becomes 'other'. | `portfolixir/catalog/security_search/portfolio_performance_test.exs:101` | twin notices all 6 |
| `portfolixir/derived/derived_invariants_test.exs:306` | A journaled write announces itself to the derived layer. | `portfolixir/derived/derived_invariants_test.exs:279` | no code of its own |
| `portfolixir/derived/view_analysis_activation_test.exs:159` | The walk across portfolios equals the same walk computed without the layer. | `portfolixir/derived/view_analysis_activation_test.exs:138` | read; only 0 broken lines to compare |
| `portfolixir/ledger/split_transaction_test.exs:261` | A split multiplies quantity and lots, keeps total cost, and divides cost per share. | `portfolixir/ledger/split_transaction_test.exs:351` | twin notices all 7 |
| `portfolixir/periods_test.exs:155` | The keys older than the vocabulary resolve to the same ranges as before. | `portfolixir/periods_test.exs:35` | no code of its own |
| `portfolixir/portfolios/performance/contribution_coupon_test.exs:194` | A coupon stored without its bond counts in the interest line. | `portfolixir/portfolios/performance/contribution_test.exs:1025` | twin misses 8, the rest of the suite notices all |
| `portfolixir/portfolios/performance/irr_test.exs:40` | 1000 growing to 1100 in exactly 365 days is an annual rate of exactly 10%. | `portfolixir/portfolios/performance/irr_test.exs:160` | twin notices all 9 |
| `portfolixir/portfolios/performance/movers_money_lens_test.exs:168` | A stored close of 0 on the baseline day is no price; the close before it is the start. | `portfolixir/portfolios/performance/non_positive_close_attack_test.exs:138` | twin misses 3, the rest of the suite notices all |
| `portfolixir/portfolios/performance/movers_test.exs:551` | Six holdings split into three highest and three lowest. | `portfolixir/portfolios/performance/movers_test.exs:511` | twin notices all 6 |
| `portfolixir/portfolios/performance/movers_test.exs:564` | A single holding reads as one highest and no lowest. | `portfolixir/portfolios/performance/movers_test.exs:511` | twin notices all 5 |
| `portfolixir/portfolios/performance/movers_test.exs:709` | A fund first priced inside the window ranks with its whole value, marked by its unvalued days. | `portfolixir/portfolios/performance/movers_test.exs:784` | twin notices all 4 |
| `portfolixir/portfolios/performance/trade_price_basis_edges_test.exs:121` | One order booked as two same-day fills at slightly different prices is no return. | `portfolixir/portfolios/performance/trade_price_basis_edges_test.exs:105` | twin notices all 3 |
| `portfolixir/portfolios/performance/trade_price_basis_edges_test.exs:204` | Flipping from long to short in one day keeps the realised gain. | `portfolixir/portfolios/performance/trade_price_basis_edges_test.exs:153` | read; only 1 broken line to compare |
| `portfolixir/portfolios/performance/walk_payload_pin_test.exs:606` | Every performance and contribution read over the review ledger answers its pinned figures for each period and scope. | `portfolixir/portfolios/performance/walk_payload_pin_test.exs:624` | twin notices all 9 |
| `portfolixir/portfolios/performance/window_return_test.exs:90` | A USD close converts at the inverse of its stored hub rate, carried at 34 digits. | `portfolixir/portfolios/performance/window_return_test.exs:122` | twin notices all 7 |
| `portfolixir/portfolios/performance_memo_integration_test.exs:97` | A memoised walk equals the walk computed with the derived layer off, day by day. | `portfolixir/derived/derived_invariants_test.exs:182` | twin misses 1, the rest of the suite notices all |
| `portfolixir/portfolios/performance_memo_integration_test.exs:122` | A second read of an unchanged portfolio is served from the memo. | `portfolixir/portfolios/performance_warmup_test.exs:86` | read; only 0 broken lines to compare |
| `portfolixir/portfolios/performance_memo_integration_test.exs:158` | A quote for a security the portfolio sold out of still invalidates that portfolio. | `portfolixir/portfolios/performance_blast_radius_test.exs:110` | read; only 0 broken lines to compare |
| `portfolixir/portfolios/performance_memo_integration_test.exs:188` | A rate write invalidates a portfolio holding a foreign cash account, not a single-currency one. | `portfolixir/portfolios/performance_blast_radius_test.exs:146` | read; only 0 broken lines to compare |
| `portfolixir/portfolios/performance_test.exs:259` | One deposit that ends 10 % higher after a year has an IRR of 10 %. | `portfolixir/portfolios/performance_test.exs:291` | twin notices all 7 |
| `portfolixir/portfolios/performance_test.exs:467` | An unquoted security is priced at its own last trade; its first quote takes over without counting as return. | `portfolixir/portfolios/performance/trade_price_basis_edges_test.exs:344` | twin misses 2, the rest of the suite notices all |
| `portfolixir/portfolios/performance_warmup_test.exs:167` | An instance without portfolios warms without an error. | `portfolixir/release_test.exs:28` | read; only 0 broken lines to compare |
| `portfolixir_web/live/info_tips_test.exs:194` | Opening an info panel, or clicking elsewhere, closes every other open panel without stealing the click. | `browser/info_tips_click_away_test.exs:58` | read only |
| `portfolixir_web/live/performance_contribution_live_test.exs:537` | A stored close of zero on the start value's day is no price; the close before it counts. | `portfolixir/portfolios/performance/non_positive_close_attack_test.exs:138` | twin misses 3, the rest of the suite notices all |
| `portfolixir_web/live/portfolio_benchmark_live_test.exs:276` | The open benchmark picker stays open when the page's loads land. | `browser/benchmark_picker_layout_test.exs:56` | read only |
| `portfolixir_web/live/portfolio_data_quality_test.exs:269` | The no-price note links to the held securities without a quote. | `portfolixir_web/live/portfolio_data_quality_test.exs:114` | read; only 1 broken line to compare |
| `portfolixir_web/live/portfolio_live_test.exs:98` | Holdings shows total, securities value, cash quote and TTWROR once the valuation lands | `portfolixir_web/live/wealth_kpi_band_test.exs:60` | read; only 1 broken line to compare |
| `portfolixir_web/live/portfolio_live_test.exs:722` | Picking a period re-chains the loaded analysis and marks the token | `portfolixir_web/live/wealth_period_address_live_test.exs:124` | read; only 0 broken lines to compare |
| `portfolixir_web/live/portfolio_live_test.exs:1186` | A cash account without an exchange rate is named as left out of the totals | `portfolixir_web/live/portfolio_data_quality_test.exs:114` | read; only 2 broken lines to compare |
| `portfolixir_web/live/portfolio_live_test.exs:1846` | Wealth's cash section edits nothing and links to Accounts & depots | `portfolixir_web/live/portfolio_data_quality_test.exs:114` | read; only 0 broken lines to compare |
| `portfolixir_web/live/portfolio_live_test.exs:2563` | Without a plan the Everything scope never speaks of a view | `portfolixir_web/live/dashboard_allocation_widgets_test.exs:665` | read; only 2 broken lines to compare |
| `portfolixir_web/live/portfolio_live_test.exs:3630` | Malformed allocation events are ignored | `portfolixir_web/live/live_event_payload_test.exs:55` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/wealth_holdings_columns_test.exs:126` | Market value reads localized with its currency even without the Currency column. | `portfolixir_web/live/wealth_holdings_columns_test.exs:206` | read; only 1 broken line to compare |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:348` | This module's own fixture rate lies on a fixed day that no other test file names. | Pins this file's fixture day, no product rule; a support helper that hands each async file its rate day removes the collision. | read only |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:2009` | This module's settle helper waits until the page's reads have landed, however short a round is. | `portfolixir_web/live/wealth_stacked_chart_live_test.exs:1948` | twin notices all 3 |
| `portfolixir_web/plugs/plain_http_preference_origin_test.exs:167` | A foreign link without a login is redirected to the login without its preferences and writes no cookie. | `portfolixir_web/plugs/preference_persistence_test.exs:279` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/plugs/plain_http_preference_origin_test.exs:186` | A request labelled cross-site applies its choice to its page only. | `portfolixir_web/plugs/preference_persistence_test.exs:72` | twin notices all 6 |
| `portfolixir_web/plugs/plain_http_preference_origin_test.exs:214` | An unlabelled request on loopback is remembered. | `portfolixir_web/plugs/preference_persistence_test.exs:205` | twin notices all 5 |
| `portfolixir_web/plugs/server_written_preferences_test.exs:365` | Plug's cookie decoding keeps the first value of a repeated name. | `portfolixir_web/plugs/server_written_preferences_test.exs:144` | read; only 1 broken line to compare |

### Platform (47)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/application_boot_warnings_test.exs:61` | A named trusted proxy silences the missing-proxy warning. | `portfolixir/runtime_config_test.exs:377` | twin misses 1, the rest of the suite notices all |
| `portfolixir/auth/throttle_test.exs:41` | A lock never exceeds the longest lock, however many failures follow. | `portfolixir/auth/throttle_test.exs:109` | twin notices all 5 |
| `portfolixir/build_version_test.exs:120` | With no source at all the version reads unknown, with no link and no parts. | `portfolixir/build_version_test.exs:183` | no code of its own |
| `portfolixir/ci_gate_order_test.exs:43` | On a green run every live-feed audit and every deterministic gate runs. | `portfolixir/ci_test.exs:1265` | no code of its own |
| `portfolixir/ci_test.exs:119` | CI runs the Hex advisory scan as a gate. | `portfolixir/ci_test.exs:1265` | no code of its own |
| `portfolixir/clock_test.exs:23` | The local date never drifts more than a day from UTC. | `portfolixir/clock_test.exs:17` | no code of its own |
| `portfolixir/derived/derived_test.exs:73` | A request-lifetime value is computed on a miss and remembered on the next read. | `portfolixir/derived/derived_test.exs:86` | twin notices all 8 |
| `portfolixir/derived/derived_test.exs:133` | After a write to its basis a stored value is recomputed, from memo and row alike. | `portfolixir/derived/derived_test.exs:172` | twin notices all 4 |
| `portfolixir/derived/derived_test.exs:208` | A basis's data version only ever increases with its writes. | `portfolixir/derived/derived_invariants_test.exs:279` | read; only 1 broken line to compare |
| `portfolixir/input/text_test.exs:80` | Outside a changeset the text check answers ok or names control, too long or encoding. | `portfolixir/input/text_bound_first_test.exs:116` | twin notices all 6 |
| `portfolixir/input/text_test.exs:243` | A zero-width joiner passes only between two pictographs; elsewhere it is refused and counted. | `portfolixir/input/text_test.exs:300` | twin misses 1, the rest of the suite notices all |
| `portfolixir/invisible_unicode_gate_test.exs:113` | A tracked binary with a listed extension is skipped by the gate. | Twin stands already: scripts/test_check_invisible_unicode.py:369 skips a binary with a listed extension. | read only |
| `portfolixir/invisible_unicode_gate_test.exs:171` | A tracked file name carrying an invisible character is refused and spelled, not printed. | Twins stand already: scripts/test_check_invisible_unicode.py:413 and :434 refuse such file names. | read only |
| `portfolixir/invisible_unicode_gate_test.exs:184` | The gate fails when it cannot list the tracked files. | Twin stands already: scripts/test_check_invisible_unicode.py:469 fails when the listing fails. | read only |
| `portfolixir/invisible_unicode_gate_test.exs:211` | A stray non-UTF-8 byte does not carry a bidi-reordered source file past the gate. | Twin stands already: scripts/test_check_invisible_unicode.py:360, a stray byte beside a bidi control. | read only |
| `portfolixir/invisible_unicode_gate_test.exs:220` | A stray non-UTF-8 byte does not carry hidden tag characters past the gate in agent rules. | Same branch as line 211; scripts/test_check_invisible_unicode.py:360 holds it and only path and payload differ. | read only |
| `portfolixir/invisible_unicode_gate_test.exs:228` | A NUL byte does not carry hidden tag characters past the gate in a Markdown file. | Twin stands already: scripts/test_check_invisible_unicode.py:351, a NUL byte beside a tag character. | read only |
| `portfolixir/invisible_unicode_gate_test.exs:239` | A stray non-UTF-8 byte does not carry a bidi control past the gate in a shell script. | Same branch as line 211; scripts/test_check_invisible_unicode.py:360 holds it and only path and payload differ. | read only |
| `portfolixir/localization_test.exs:128` | Every gettext call in five view files is extracted into the template. | Five files read by regex; mix gettext.extract --check-up-to-date covers all, and ci_test.exs:1180 and 1265 pin that gate. | read only |
| `portfolixir/pre_commit_hooks_test.exs:58` | Every remote hook repository is frozen to a commit. | `portfolixir/pre_commit_hooks_test.exs:108` | no code of its own |
| `portfolixir/release_background_fetch_test.exs:51` | The release's background-fetch switch is off for the off words only, unset and blank included as on. | `portfolixir/release_background_fetch_test.exs:30` | read; only 2 broken lines to compare |
| `portfolixir/seeded_upgrade/harness_test.exs:65` | Over accepted rows the harness upgrades to head and hands back the seed's result and the migrated rows. | `portfolixir/seeded_upgrade/held_retired_hash_test.exs:40` | read; only 0 broken lines to compare |
| `portfolixir/seeded_upgrade/provider_currency_test.exs:34` | A security whose provider currency was never read is no currency mismatch, by list and by count. | `portfolixir/catalog/data_quality_currency_mismatch_test.exs:57` | twin misses 1, the rest of the suite notices all |
| `portfolixir/seeded_upgrade/rule_test.exs:38` | The rule reads the covered versions from the seeded cases' tags across the suite. | `portfolixir/seeded_upgrade/rule_test.exs:27` | no code of its own |
| `portfolixir/settings_test.exs:66` | Dismissing the migration notice is stored and read back as dismissed. | `portfolixir/buckets/portfolio_seed_test.exs:330` | twin notices all 5 |
| `portfolixir_web/controllers/api/v1/stored_name_messages_test.exs:68` | An ISIN collision is refused naming the other security by its id, never by its stored name. | `portfolixir_web/named_record_refusal_test.exs:46` | twin misses 4, the rest of the suite notices all |
| `portfolixir_web/controllers/api/v1/stored_name_messages_test.exs:122` | A former-name collision is refused naming the other account by kind and id, never by its stored name. | `portfolixir_web/named_record_refusal_test.exs:46` | twin misses 5, the rest of the suite notices all |
| `portfolixir_web/controllers/api_v1_decimal_strings_test.exs:219` | A security edit refuses a JSON number coupon rate, naming coupon_rate. | `portfolixir_web/controllers/api_v1_security_bond_test.exs:113` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/controllers/api_v1_identifier_shape_test.exs:97` | A security's name is stored without characters that render as nothing. | `portfolixir/input/default_ignorable_characters_test.exs:232` | twin notices all 4 |
| `portfolixir_web/controllers/api_v1_journal_test.exs:134` | The journal read applies the shared limit rule. | `portfolixir_web/controllers/api_v1_journal_test.exs:119` | no code of its own |
| `portfolixir_web/controllers/api_v1_ledger_data_quality_test.exs:92` | The incomplete-splits read answers an empty list when no such event exists. | `portfolixir_web/live/ledger_checks_live_test.exs:521` | twin notices all 6 |
| `portfolixir_web/controllers/api_v1_list_limits_test.exs:75` | Transactions, securities, exchange rates and quotes accept a limit. | `portfolixir_web/controllers/api_v1_list_truncation_test.exs:52` | twin notices all 7 |
| `portfolixir_web/controllers/api_v1_list_limits_test.exs:151` | The note reads, the snapshot list and the three roll-ups accept a limit. | `portfolixir_web/controllers/api_v1_list_truncation_test.exs:52` | twin notices all 7 |
| `portfolixir_web/controllers/api_v1_negative_holdings_test.exs:70` | The negative-holdings report is empty when no position is negative. | `portfolixir/ledger/negative_holdings_test.exs:99` | twin misses 4, the rest of the suite notices all |
| `portfolixir_web/controllers/api_v1_plans_and_snapshots_test.exs:214` | Activating an unknown plan answers 404. | `portfolixir_web/controllers/api_v1_plans_and_snapshots_test.exs:285` | twin notices all 6 |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:117` | The refusal of a rate-only trade does not depend on the rate's size. | `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:104` | twin notices all 6 |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:369` | A cross-currency buy without a rate answers 422 on settlement_fx_rate. | `portfolixir_web/controllers/api_v1_test.exs:370` | twin notices all 7 |
| `portfolixir_web/controllers/api_v1_test.exs:1355` | The holdings read narrows to one security with security_id. | `portfolixir_web/controllers/api_v1_malformed_filter_test.exs:41` | read; only 2 broken lines to compare |
| `portfolixir_web/decode_bounds_test.exs:213` | A multi-megabyte JSON body answers 413 and is never decoded before authentication. | `portfolixir_web/decode_bounds_test.exs:227` | read; only 2 broken lines to compare |
| `portfolixir_web/log_control_bytes_test.exs:202` | A line feed in an HTTP/2 path cannot forge a log line, since cleartext HTTP/2 is refused | `portfolixir_web/listener_bounds_test.exs:67` | no code of its own |
| `portfolixir_web/no_upload_before_auth_test.exs:72` | The endpoint does not parse multipart bodies | `portfolixir_web/no_upload_before_auth_test.exs:44` | no code of its own |
| `portfolixir_web/plugs/api_throttle_bounded_table_test.exs:82` | The same holds for requests a proxy forwards over one kept-alive connection | `portfolixir_web/plugs/api_throttle_bounded_table_test.exs:44` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/plugs/api_throttle_bounded_table_test.exs:131` | First failures from ever new sources do not grow the API's throttle table without bound | `portfolixir/auth/throttle_test.exs:180` | read; only 0 broken lines to compare |
| `portfolixir_web/plugs/trusted_proxy_catch_all_test.exs:121` | Under a catch-all entry a directly connecting client's X-Forwarded-For does not become its throttle source. | `portfolixir/runtime_config_test.exs:214` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/plugs/trusted_proxy_catch_all_test.exs:195` | With forced TLS a direct client's plain request claiming https is still redirected, under a catch-all entry too. | `portfolixir/runtime_config_test.exs:214` | twin misses 6, the rest of the suite notices all |
| `portfolixir_web/ui_auth_test.exs:83` | The right password redirects home and unlocks pages and the live socket. | `portfolixir_web/ui_auth_ceiling_sessions_test.exs:44` | read; only 2 broken lines to compare |
| `portfolixir_web/ui_auth_test.exs:334` | With a UI password set, the API still answers its bearer token. | `portfolixir_web/ui_auth_boundaries_test.exs:65` | twin notices all 4 |

### Risk policy (9)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/chains/chains_test.exs:221` | Of refreshes sent together one claims the try and asks the source; the others wait. | `portfolixir/lock_race/chain_read_test.exs:207` | twin notices all 9 |
| `portfolixir/chains/esplora_attack_open_test.exs:27` | A tip far below the floor fails its source and the fallback is read. | `portfolixir/chains/esplora_attack_open_test.exs:112` | twin notices all 9 |
| `portfolixir/chains/esplora_attack_open_test.exs:81` | A last_tip that is no integer is refused, never ignored. | `portfolixir/chains/esplora_attack_open_test.exs:154` | no code of its own |
| `portfolixir/chains/esplora_test.exs:164` | A source whose genesis hash is testnet's is wrong_chain and the fallback is read. | `portfolixir/chains/esplora_attack_test.exs:301` | twin notices all 7 |
| `portfolixir/chains/esplora_test.exs:305` | A timestamp one second before the genesis block is refused. | `portfolixir/chains/esplora_attack_test.exs:260` | twin notices all 9 |
| `portfolixir/chains/reader_process_test.exs:98` | With no security bound a tick asks no host. | `portfolixir/chains/reader_test.exs:308` | twin misses 1, the rest of the suite notices all |
| `portfolixir/crashes/peak_trough_test.exs:253` | A detected window's key is d:, the benchmark's id and the start date. | `portfolixir/crashes/detected_test.exs:54` | no code of its own |
| `portfolixir/crashes/peak_trough_test.exs:258` | The rule is named peak_trough_v1 and states a threshold of 0.10. | `portfolixir/crashes/detected_test.exs:54` | no code of its own |
| `portfolixir/portfolios/policy_rule_author_upgrade_test.exs:113` | The upgrade finishes over versions closed days earlier and stores each one's author, periods unchanged. | `portfolixir/seeded_upgrade/sprint16_test.exs:94` | twin misses 5, the rest of the suite notices all |

### Securities (43)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/catalog/logo_lookup_test.exs:670` | An imported security without a class gets a company logo by its name. | `portfolixir/catalog/logo_lookup_test.exs:87` | twin notices all 6 |
| `portfolixir/catalog/logo_store_policy_test.exs:74` | A manual logo URL to a public host is fetched and stored. | `portfolixir/catalog/logo_store_test.exs:240` | twin notices all 5 |
| `portfolixir/catalog/logo_store_test.exs:865` | Marking the logo of a deleted security answers not found. | `portfolixir/catalog/logo_store_test.exs:836` | twin notices all 8 |
| `portfolixir/catalog/quote_adjustment_test.exs:111` | A reverse split multiplies earlier raw closes up. | `portfolixir/catalog/quote_adjustment_test.exs:98` | no code of its own |
| `portfolixir/catalog/quote_sync/yahoo_test.exs:209` | Closes in the security's own currency are returned with that currency. | `portfolixir/catalog/quote_sync/yahoo_test.exs:22` | twin notices all 8 |
| `portfolixir/catalog/quote_sync_test.exs:74` | A full sync stores the closes a provider returns under that provider's source. | `portfolixir/catalog/quote_sync_test.exs:137` | twin notices all 4 |
| `portfolixir/catalog/quote_test.exs:22` | A complete quote with a decimal close is accepted. | `portfolixir/catalog/quote_test.exs:58` | twin notices all 6 |
| `portfolixir/catalog/quote_test.exs:72` | A close given as text is stored as a decimal. | `portfolixir/catalog/provider_data_bounds_test.exs:381` | twin notices all 5 |
| `portfolixir/catalog/quotes_split_adjustment_test.exs:286` | Deleting every row of a split makes the stored closes display unadjusted again. | `portfolixir/ledger/split_delete_test.exs:97` | twin misses 1, the rest of the suite notices all |
| `portfolixir/knowledge/events_test.exs:73` | An unknown event kind, timing or source quality is a field error and creates no atom. | `portfolixir/knowledge/security_event_test.exs:48` | twin notices all 3 |
| `portfolixir/knowledge/events_test.exs:270` | A security received by delivery counts as held; one delivered out in full does not. | `portfolixir/ledger/held_securities_test.exs:188` | twin notices all 7 |
| `portfolixir_web/components/security_chart_test.exs:34` | Quotes are drawn as a line. | `portfolixir_web/components/security_chart_crosshair_test.exs:128` | read; only 1 broken line to compare |
| `portfolixir_web/controllers/api/v1/manual_quotes_controller_test.exs:120` | The manual quotes read of an unknown security is 404. | `portfolixir_web/controllers/api/v1/merged_away_reads_test.exs:49` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/controllers/api_v1_logo_and_default_view_journal_test.exs:119` | A security created under a named token is journaled with that token's name. | `portfolixir_web/controllers/api_v1_named_principals_test.exs:60` | twin notices all 8 |
| `portfolixir_web/controllers/api_v1_securities_accounts_test.exs:131` | A depot a transaction references is not deleted; the API answers 409. | `portfolixir_web/controllers/api/v1/lifecycle_delete_controller_test.exs:68` | twin notices all 5 |
| `portfolixir_web/controllers/api_v1_valuation_cash_quote_test.exs:26` | The portfolio valuation carries the total with cash and the cash quote as strings. | `portfolixir_web/controllers/api_v1_cash_quote_flag_test.exs:29` | twin notices all 13 |
| `portfolixir_web/live/area_tabs_design_test.exs:143` | Every Wealth tab is a link to its page, Snapshots and Tax included. | `portfolixir_web/live/wealth_starters_menu_test.exs:103` | read; only 1 broken line to compare |
| `portfolixir_web/live/area_tabs_design_test.exs:241` | Each edge of the tab row fades only while tabs lie beyond it. | `invariants/css_layout_sweep_test.exs:79` | no code of its own |
| `portfolixir_web/live/custom_range_popover_test.exs:119` | The custom range's popover stays open when a page update lands as it is opened. | `browser/benchmark_picker_layout_test.exs:56` | read only |
| `portfolixir_web/live/merged_away_redirect_params_test.exs:34` | A merged-away link with only scalar parameters redirects to the survivor. | `portfolixir_web/live/merged_away_redirect_live_test.exs:35` | twin notices all 6 |
| `portfolixir_web/live/merged_away_redirect_params_test.exs:43` | The HTTP answer to a scalar-only merged-away link is a redirect to the survivor. | `portfolixir_web/live/merged_away_redirect_live_test.exs:35` | twin notices all 5 |
| `portfolixir_web/live/merged_away_redirect_params_test.exs:54` | Clicking a row merged away meanwhile opens the survivor when no filter is active. | `portfolixir_web/live/merged_away_redirect_params_test.exs:121` | twin notices all 5 |
| `portfolixir_web/live/merged_away_redirect_params_test.exs:87` | The HTTP answer to a merged-away link with chips is a redirect, not an error page. | `portfolixir_web/live/merged_away_redirect_params_test.exs:70` | twin notices all 5 |
| `portfolixir_web/live/securities_context_menu_test.exs:83` | A security's row carries a button that opens its menu. | `portfolixir_web/live/securities_context_menu_test.exs:92` | read; only 1 broken line to compare |
| `portfolixir_web/live/securities_context_menu_test.exs:114` | The menu event opens the row's menu whatever triggered it. | `portfolixir_web/live/securities_context_menu_test.exs:92` | read; only 2 broken lines to compare |
| `portfolixir_web/live/securities_context_menu_test.exs:313` | A menu action on a security deleted meanwhile opens no dialog and leaves the page up. | `portfolixir_web/live/securities_vanished_row_test.exs:92` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/securities_live_test.exs:123` | Identifier inputs render in the monospace font. | `portfolixir_web/forms_alignment_test.exs:17` | no code of its own |
| `portfolixir_web/live/securities_live_test.exs:540` | Picking an already stored security shows a conflict notice and creates no second one. | `portfolixir_web/live/securities_live_test.exs:440` | twin notices all 5 |
| `portfolixir_web/live/securities_live_test.exs:679` | The toolbar offers a Sync prices button. | `portfolixir_web/live/securities_live_test.exs:745` | read; only 0 broken lines to compare |
| `portfolixir_web/live/securities_live_test.exs:1046` | An address with an unknown security id shows the list without a detail pane. | `portfolixir_web/live/merged_away_redirect_live_test.exs:35` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/securities_live_test.exs:1081` | The detail pane's tab row lists its known tabs. | `portfolixir_web/live/securities_live_test.exs:1113` | read; only 1 broken line to compare |
| `portfolixir_web/live/securities_live_test.exs:1454` | Switching on Cost basis draws the cost line once the security has bookings. | `portfolixir_web/live/securities_cost_basis_overlay_test.exs:185` | twin notices all 3 |
| `portfolixir_web/live/securities_live_test.exs:1681` | Saving the note form on the Overview stores the note. | `portfolixir_web/live/security_detail_overview_test.exs:225` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/securities_live_test.exs:2071` | A security without any class shows a control to choose one in the list. | `portfolixir_web/live/securities_render_cell_test.exs:215` | read; only 2 broken lines to compare |
| `portfolixir_web/live/securities_live_test.exs:2844` | A derived class is marked as derived and still offers the control to state one. | `portfolixir_web/live/securities_render_cell_test.exs:215` | twin notices all 4 |
| `portfolixir_web/live/securities_live_test.exs:2864` | A security with neither a stated nor a derived class shows only the control. | `portfolixir_web/live/securities_render_cell_test.exs:215` | twin notices all 3 |
| `portfolixir_web/live/securities_live_test.exs:2887` | The unclassified filter goes by the stored class, so a derived one is still listed. | `portfolixir_web/live/securities_filter_chips_test.exs:67` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/securities_numeric_attribute_sort_test.exs:191` | The API's rank sort still answers after a hit with a text rank was added. | `portfolixir_web/live/securities_numeric_attribute_sort_test.exs:259` | twin misses 3, the rest of the suite notices all |
| `portfolixir_web/live/securities_trades_tab_test.exs:363` | A break-even trade's phone percentages carry no sign and no gain or loss colour. | `portfolixir_web/live/securities_trades_tab_test.exs:650` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/securities_trades_tab_test.exs:526` | A quantity of one reads "unit" in the phone row and the unmatched-sells list. | `portfolixir_web/live/securities_trades_tab_test.exs:721` | twin notices all 3 |
| `portfolixir_web/live/securities_url_filters_test.exs:113` | Pressing the Held chip puts the holding filter into the URL. | `portfolixir_web/live/securities_filter_chips_test.exs:35` | twin notices all 6 |
| `portfolixir_web/live/securities_url_filters_test.exs:175` | The missing-quote filter lists only securities that never had a quote. | `portfolixir_web/live/securities_filter_chips_test.exs:183` | read; only 2 broken lines to compare |
| `portfolixir_web/live/security_detail_overview_test.exs:201` | The header's Edit opens the master-data dialog; the Overview has no form of its own. | `portfolixir_web/live/securities_live_test.exs:1696` | read; only 0 broken lines to compare |

### Tax income (14)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/ledger/taxes_check_test.exs:27` | The database refuses negative taxes written past the changeset and accepts zero. | `portfolixir/ledger/taxes_check_test.exs:51` | read; only 2 broken lines to compare |
| `portfolixir/tax/budget_test.exs:50` | The trim budget is the equity loss pot plus the unused allowance. | `portfolixir/tax/budget_test.exs:71` | twin notices all 4 |
| `portfolixir/tax/budget_test.exs:133` | A mis-transcribed withholding is stored and comes back as one advisory finding with the expected figure. | `portfolixir_web/controllers/api/v1/tax_controller_test.exs:198` | twin notices all 5 |
| `portfolixir/tax/consistency_test.exs:211` | A statement whose institution has no configured order raises no instruction finding. | `portfolixir/tax/consistency_test.exs:76` | read; only 2 broken lines to compare |
| `portfolixir/tax/profiles_test.exs:136` | A later profile does not change which profile governed an earlier date. | `portfolixir/tax/profiles_test.exs:105` | twin notices all 5 |
| `portfolixir/tax/statement_snapshots_test.exs:97` | Church tax withheld at a church-tax rate of zero is refused. | `portfolixir/tax/statement_snapshots_test.exs:270` | read; only 0 broken lines to compare |
| `portfolixir_web/controllers/api/v1/income_without_rate_test.exs:66` | A payment without a stored rate is counted as unconverted and flagged in its own currency. | `portfolixir_web/controllers/api/v1/income_without_rate_test.exs:89` | twin notices all 4 |
| `portfolixir_web/live/cashflow_backfill_test.exs:168` | The Flows and Costs exclusion notes carry the backfill control. | `portfolixir_web/live/cashflow_explanations_live_test.exs:175` | twin notices all 5 |
| `portfolixir_web/live/income_live_test.exs:121` | The Income ⓘ's conversion note is German on a German page. | `portfolixir_web/live/cashflow_backfill_test.exs:312` | twin notices all 6 |
| `portfolixir_web/live/income_live_test.exs:386` | The old /income address redirects to /cashflow. | `portfolixir_web/live/menu_test.exs:159` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/income_live_test.exs:392` | The menu marks Wealth as current on /cashflow. | `portfolixir_web/live/menu_test.exs:126` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/income_live_test.exs:453` | The yearly bars keep dividends and interest apart. | `portfolixir_web/live/income_live_test.exs:796` | twin notices all 3 |
| `portfolixir_web/live/tax_live_test.exs:94` | Loss pots print negative as on the paper; taxable income does not. | `portfolixir_web/live/dashboard_tax_widgets_test.exs:544` | twin notices all 6 |
| `portfolixir_web/live/tax_live_test.exs:105` | The trim budget states its as-of date and is marked stale when old. | `portfolixir_web/live/tax_explanations_live_test.exs:64` | twin notices all 3 |

### Transactions ledger (31)

| Case | Its rule | Held by | Evidence |
|---|---|---|---|
| `portfolixir/ledger/cross_currency_settlement_test.exs:94` | A trade in another currency than its account's, with no rate and no amounts, is refused. | `portfolixir/ledger/transaction_kinds_test.exs:471` | twin notices all 7 |
| `portfolixir/ledger/cross_currency_transfer_test.exs:129` | Transfers within one currency and cross-currency trades are still booked. | Both halves stand as accepted rows in transaction_kinds_test, lines 272 and 492. | read only |
| `portfolixir/ledger/kind_prose_sync_test.exs:50` | The MCP reconcile tool's description names tax_refund among the repairs. | `tools.test.ts:2223` | read only |
| `portfolixir/ledger/ledger_property_test.exs:149` | The sum of a portfolio's cash balances does not depend on the order the bookings were entered. | `portfolixir/ledger/ledger_property_test.exs:114` | twin notices all 3 |
| `portfolixir/ledger/provenance_test.exs:62` | The importer's own changeset accepts and carries the import hash. | `portfolixir/ledger/transaction_kinds_test.exs:379` | twin notices all 3 |
| `portfolixir/ledger/sell_consumption_preview_test.exs:110` | Without an entered price the preview uses the latest quote and names it as the source. | `portfolixir/ledger/open_lots_trade_price_test.exs:84` | twin notices all 4 |
| `portfolixir/ledger/settlement_backfill_test.exs:103` | A row's legs are read off its cash net of fees, not off quantity × price. | `portfolixir/ledger/settlement_backfill_test.exs:327` | twin notices all 4 |
| `portfolixir/ledger/settlement_backfill_test.exs:595` | Cash edited after the candidate read derives no leg and does not stop the run. | `portfolixir/ledger/settlement_backfill_test.exs:622` | read; only 2 broken lines to compare |
| `portfolixir/ledger/splits_preview_basis_test.exs:83` | A continuous series classified as raw contradicts the split and warns. | `portfolixir_web/controllers/api_v1_quote_basis_test.exs:86` | twin notices all 4 |
| `portfolixir/ledger/splits_preview_basis_test.exs:115` | Without quotes around the date the preview reports the basis check as insufficient. | `portfolixir_web/controllers/api_v1_splits_test.exs:50` | twin notices all 3 |
| `portfolixir/ledger/splits_test.exs:192` | Re-booking a half-landed split adds only missing rows; a complete one names the existing event. | `portfolixir/ledger/splits_test.exs:364` | twin notices all 9 |
| `portfolixir/ledger/trade_matcher_test.exs:216` | A partly closed lot passes its share of the buy fees into the trade's basis. | `portfolixir/ledger/trade_matcher_test.exs:158` | twin notices all 8 |
| `portfolixir/ledger/transaction_kinds_test.exs:439` | A cash booking in its account's currency needs no settlement fields. | `portfolixir/ledger/transaction_kinds_test.exs:205` | read; only 2 broken lines to compare |
| `portfolixir/ledger/transaction_kinds_test.exs:539` | A cash transfer whose two accounts hold its currency is booked. | `portfolixir/ledger/transaction_kinds_test.exs:272` | read; only 2 broken lines to compare |
| `portfolixir/workflow_foundation_test.exs:172` | An unknown booking kind is refused. | `portfolixir/ledger/transaction_kinds_test.exs:621` | read; only 2 broken lines to compare |
| `portfolixir_web/controllers/api_v1_split_transaction_test.exs:169` | POST of an ordinary buy still books it. | `portfolixir_web/controllers/api_v1_provenance_test.exs:30` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/booking_drawer_cash_only_live_test.exs:122` | With neither cash account nor depot the page offers no booking, only the setup link. | `portfolixir_web/live/booking_drawer_live_test.exs:190` | twin misses 1, the rest of the suite notices all |
| `portfolixir_web/live/journal_privacy_live_test.exs:128` | The test's own figure search skips timestamps and finds figures. | `portfolixir_web/live/journal_privacy_live_test.exs:81` | twin notices all 6 |
| `portfolixir_web/live/transaction_filter_sheet_test.exs:92` | The dialog's own close event closes the filter sheet. | `portfolixir_web/live/transaction_filter_sheet_test.exs:37` | twin notices all 3 |
| `portfolixir_web/live/transaction_history_cash_moved_test.exs:194` | The phone row's amount is the same cash figure as the table's, a zero unsigned. | `portfolixir_web/live/transaction_history_sign_price_test.exs:189` | read; only 2 broken lines to compare |
| `portfolixir_web/live/transaction_management_live_test.exs:73` | A depot option reads the depot's name with its cash account in parentheses. | `portfolixir_web/live/account_portfolio_twins_test.exs:103` | twin notices all 4 |
| `portfolixir_web/live/transaction_management_live_test.exs:189` | The drawer holds the core trade fields, and the history stays on the page after booking. | `portfolixir_web/live/booking_drawer_live_test.exs:56` | twin notices all 4 |
| `portfolixir_web/live/transaction_management_live_test.exs:547` | With a security the drawer offers the security select. | `portfolixir_web/live/booking_drawer_live_test.exs:56` | twin notices all 4 |
| `portfolixir_web/live/transaction_management_live_test.exs:938` | The summary says what its figures aggregate. | `portfolixir_web/live/transaction_history_cash_moved_test.exs:153` | twin notices all 3 |
| `portfolixir_web/live/transaction_sell_preview_test.exs:98` | The German preview writes each lot's open date as DD.MM.YYYY. | `portfolixir_web/live/transaction_sell_preview_test.exs:135` | twin notices all 5 |
| `portfolixir_web/live/transaction_sell_preview_test.exs:227` | Without a typed price the preview uses the latest stored close; a comma quantity is read. | `portfolixir/ledger/sell_consumption_preview_test.exs:110` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/live/transaction_sell_preview_test.exs:251` | Selling more than the open lots hold names the uncovered shortfall. | `portfolixir_web/live/transaction_sell_preview_test.exs:135` | twin notices all 4 |
| `portfolixir_web/live/transaction_split_edit_live_test.exs:97` | A booking save pushed at an open split edit changes nothing. | `portfolixir_web/live/transaction_notes_drawer_live_test.exs:354` | twin misses 2, the rest of the suite notices all |
| `portfolixir_web/live/zero_figure_unsigned_test.exs:311` | The securities list prints a day change that rounds to zero as unsigned 0.0% in body ink. | `portfolixir_web/live/securities_render_cell_test.exs:81` | read; only 2 broken lines to compare |
| `write_actor_test.exs:363` | No entry of the grandfather list names a function that is no longer an actor-less writer. | `write_actor_test.exs:276` | no code of its own |
| `write_actor_test.exs:374` | A converted context has no grandfathered writer. | `write_actor_test.exs:276` | no code of its own |

## 2. Not before the named assertion stands elsewhere (19)

| Case | Its rule | What would be lost |
|---|---|---|
| `portfolixir_web/live/portfolio_live_test.exs:1070` | Trade-priced and unpriced positions are named as data-quality findings | The twin checks the trade-priced note by its data-role only and never the section's heading. With :1070 and :1186 dropped, :301 moved to the domain and :446 asserting only "not current", the words "valued at its last trade price" and the heading "Data quality" are pinned nowhere on Wealth. Two lines in the one-mount case of portfolio_data_quality_test.exs close it; no case of its own is needed. |
| `portfolixir_web/live/copy_dialog_states_live_test.exs:285` | The delete dialog says the journal records the deletion with every value and the booking cannot be restored. | The twin transaction_delete_live_test.exs:618 reads only the German sentence. The English 'records the deletion with every value' and the refuted 'keeps the booking' appear in no other test, so an English text reworded back to the wrong claim would pass. Add a plain-booking row, en and de, to the journal-sentence table that :317 becomes, then drop it. |
| `portfolixir_web/live/classifications_plan_versions_test.exs:149` | On a draft the view's cash target stays editable and counts in the sum. | The twin view_cash:393 reads the draft's sum only after a keystroke, and never the cash field's value or the table's cash row on a freshly picked draft. A draft that opens with an empty cash field, or with a sum that omits the cash target, would pass. The plan-sum property covers the active plan only. Add three lines right after the pick in view_cash:393, then drop it. |
| `portfolixir_web/live/snapshots_live_test.exs:271` | A select or delete event with a non-integer id changes nothing and does not crash. | The payload sweep asserts only that the process lives, over a seed that holds no snapshot. A malformed delete id that removed the selected snapshot would pass. Add a malformed delete_snapshot and the unchanged stored count as lines in snapshots_live:177, then drop it. |
| `portfolixir/portfolios/performance_memo_integration_test.exs:309` | Creating a cash account invalidates its portfolio's walk. | The named twin, performance_blast_radius_test 204, hands an account struct to BlastRadius.for_write/2 and writes nothing. If Portfolios.create_cash_account stopped announcing its write (a bare Repo.insert, or a path past the journal's invalidation), 204 stays green, 279 stays green (booking, quote, rate) and 306, the syntax check, leaves in the same step: a walk served without the new account's figures would go unseen. One line in derived_invariants 279 holds it: create a second cash account, the portfolio's version rises. No extra case. |
| `portfolixir_web/plugs/api_throttle_bounded_table_test.exs:158` | A full throttle table records no new source while a wrong token is still refused | Guards a security boundary: rate limits. Droppable after one more row in throttle_test.exs; the details are with the owner until the fix has merged. |
| `portfolixir_web/live/tax_live_test.exs:199` | An incomplete roll-up names the institution without a statement. | Neither :510 nor tax_explanations_live_test.exs:64 reads 'Incomplete', and a grep finds the word asserted only at tax_live_test.exs:212. A note that named Other Bank without saying that the roll-up is incomplete would pass. One assertion in the notes world settles it. |
| `portfolixir/tax/allowance_orders_test.exs:161` | The database refuses a write to allowance orders without a journal actor. | The twin journal/write_actor_test.exs:383 compares only the set of tables that have some trigger calling portfolixir_require_journal_actor. It reads neither the events nor whether the trigger is enabled, so a guard recreated without INSERT, or disabled on this table, passes it; append_only_test.exs fires the guard on other tables only. Agree once the twin also compares tgtype and tgenabled. |
| `portfolixir/tax/profiles_test.exs:207` | The database refuses a write to tax profiles without a journal actor. | Same gap as allowance_orders_test.exs:161: write_actor_test.exs:383 would pass with a tax_profiles guard that skips INSERT or is disabled. |
| `portfolixir/tax/parameters_test.exs:115` | The database refuses a write to tax parameters without a journal actor. | Same gap as allowance_orders_test.exs:161: write_actor_test.exs:383 sees that a guard trigger exists on tax_parameters, not that it fires on INSERT or is enabled. |
| `portfolixir/tax/statement_snapshots_test.exs:434` | The database refuses a write to tax statements without a journal actor. | Same gap as allowance_orders_test.exs:161: write_actor_test.exs:383 would pass with a tax_statement_snapshots guard that skips INSERT or is disabled. |
| `portfolixir_web/live/imports_correction_live_test.exs:1407` | Two equal drifted sales are both listed with their match count and get no confirm. | cash_correction_test.exs:1538 holds the two twins and that nothing is written, but not what the page tells the operator to do. The remedy 'Correct the right one by hand in the history.' is asserted nowhere else: the surviving page case 1514 (line 1537) stops at 'stays as it is.' A lost remedy or a broken link placeholder would go unseen. Extend line 1537 to the whole sentence, then the drop is right. |
| `portfolixir/portfolios/allocation_test.exs:1938` | A blank root takes its child's position sum; cash adds on top; a root's own weight replaces both. | plan_sum_test sees the arithmetic, not the read. This is the only short plan with a blank parent in the allocation: a :children row measured against the scaled target. A build that scaled only typed weights would pass every other case. One row in the short-plan table (blank parent over position targets, drift 0, allocated portion) is enough. |
| `portfolixir/portfolios/allocation_test.exs:2334` | A parent's own weight counts over its children's sum, and an explicit 0 is a target. | The only case where an UNHELD category with a stored 0 % must still be a row with has_target and source :own. :2989 and API :1843 hold the category, so its value keeps the row anyway; if kept_categories tested target > 0 instead of PlanSum.has_target?, both stay green. Also own 0.6 against children 0.5. One row in the "absent against stored 0" table is enough. |
| `portfolixir/portfolios/allocation_test.exs:2403` | A blank category below the root also takes its children's sum as target. | plan_sum_test pins compute/5, not that build/5 puts child_sums on the row. With :475, :2334, :2403 and API :157 all gone, child_target_sum could carry the row's own target and every domain and API case stays green (:2233 and API :1700 have both at 0.40); only the LiveView property test in another unit would see it. It is also the only blank parent below the root with a non-zero drift. Keep it as one row of the unscaled-plans table. |
| `portfolixir_web/live/predictions_live_test.exs:483` | The author and model chips stand in Wealth's control band. | The twin dashboard_prediction_widgets_test:749 has the exact selector today, but the dashboard-widgets unit merges that case back into predictions_live_test:321 and names only the three filters, the pressed chips and data-rows. After both units run, no test sees the author and model chips leave Wealth's control band and start at the screen's edge. Keep '.workspace-section--controls > #prediction-filters' as one line of the kept page mount. |
| `portfolixir_web/live/dashboard_anatomy_kinds_test.exs:379` | The Bitcoin cycle at L and XL draws its own log plot with both bands, not the page's chart. | The twin cycle_widget_test:111 renders the component with closes the test hands in. The page assigns cycle_closes itself (dashboard_live.ex:206) and passes them at :4119. If that broke, the tile would draw 'cycle-no-picture' and every other test would stay green: anatomy_kinds:145 reads only the absent basis and the info text of the L tile, and no browser script reads the cycle's plot. No case is needed: one line in 'L bodies' that the bitcoin tile holds [data-role='cycle-plot'] with two plot-box. |
| `portfolixir_web/plugs/trusted_proxy_catch_all_test.exs:143` | Under a catch-all list a directly connecting client's X-Forwarded-Proto leaves the scheme http. | Guards a security boundary: trust in proxy headers. Droppable once the scheme rows stand in trusted_proxy_test.exs; the details are with the owner until the fix has merged. |
| `portfolixir_web/live/imports_live_test.exs:684` | Importing the same file again books nothing and duplicates no bucket assignment. | applier_test.exs:557 holds only the domain half (nothing booked, 13 duplicates, one bucket). Line 729 is the only place in the test tree that clicks 'Import another file' on the done page and then imports again in the same view. A dead button, or a result, mapping or token left over after the reset, would go unseen. Move the click and a second preview into a done-page or page-flow case first. |

## 3. Cases that move to a lower layer (591)

The rule stays; it is asked of the domain or the component instead of a mounted page or a route.

Two of these moves must carry a row along, because nothing else notices the change: `portfolixir_web/controllers/api_v1_chains_test.exs:154` (`chains/registry.ex:91`, a value that is no text); `portfolixir_web/controllers/api_v1_future_dates_test.exs:32` (`knowledge/security_note.ex:307`, a value that is no text).


### Accounts valuation (3)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir_web/controllers/api/v1/former_names_controller_test.exs:176` | A former name holding invisible characters is removable by its [U+XXXX] spelling; an exact match wins. | domain | `portfolixir/lifecycle/account_names_test.exs` |
| `portfolixir_web/live/portfolio_accounts_live_test.exs:327` | New accounts bind to the earliest existing portfolio; no further default portfolio is created. | domain | `portfolixir/portfolios/default_portfolio_test.exs` |
| `portfolixir_web/live/refuse_before_binding_test.exs:217` | An inline tag with a NUL on the accounts page is refused as a bucket error; nothing is written. | domain | `portfolixir/buckets_test.exs` |

### Allocation targets (49)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/classifications_test.exs:340` | A category description is stored trimmed, and a blank one is stored as none | domain | `portfolixir/classifications/category_test.exs` |
| `portfolixir/classifications_test.exs:561` | Certificate, leverage and exchange-traded gold names are inferred to their class, and look-alike share names are not | domain | `portfolixir/catalog/security_asset_class_inference_test.exs` |
| `portfolixir/portfolios/position_target_unique_test.exs:117` | The API answers 422 when a target write loses the race to file a security. | domain | `portfolixir/portfolios/position_target_unique_test.exs` |
| `portfolixir/portfolios/pricing_context_test.exs:573` | Rates loaded in bulk equal the single lookups, with pence, the hub and missing currencies. | domain | `portfolixir/fx_test.exs` |
| `portfolixir/seeded_upgrade/app_code_migrations_test.exs:174` | The scope seed over no portfolio writes no bucket, view or journal entry. | domain | `portfolixir/buckets/portfolio_seed_test.exs` |
| `portfolixir_web/controllers/api_v1_category_parent_test.exs:84` | A parent that would put a category below level 32 is refused, naming the level. | domain | `portfolixir/classifications/category_parent_test.exs` |
| `portfolixir_web/controllers/api_v1_classification_position_bounds_test.exs:134` | A page event with an out-of-range position creates nothing and leaves the page alive. | domain | `portfolixir/classifications/category_test.exs` |
| `portfolixir_web/controllers/api_v1_classification_position_bounds_test.exs:166` | The smallest and largest int4 positions are accepted and stored. | domain | `portfolixir/classifications/category_test.exs` |
| `portfolixir_web/controllers/api_v1_target_batch_test.exs:70` | A target batch repeating a category or exceeding the classification's rows is refused whole. | domain | `portfolixir/portfolios/targets_test.exs` |
| `portfolixir_web/controllers/api_v1_target_weight_scale_test.exs:76` | A target or cash weight with more than six decimal places is refused; six are accepted. | domain | `portfolixir/portfolios/targets_test.exs` |
| `portfolixir_web/controllers/api_v1_target_weight_scale_test.exs:217` | A position valued at 0 carries no drift share and no rebalance quantity. | domain | `portfolixir/portfolios/allocation_test.exs` |
| `portfolixir_web/live/buckets_live_view_save_test.exs:93` | A refused save leaves a scoped view scoped, so a policy rule reading it keeps its finding. | domain | `portfolixir/buckets/view_definition_journal_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:880` | A parent with its own weight counts with it; its children's weights are not added. | domain | `portfolixir/portfolios/plan_sum_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:949` | A parent without a weight counts with the sum of its children's weights. | domain | `portfolixir/portfolios/plan_sum_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:1052` | An explicit top-level weight and a rolled-up blank parent add up in one sum. | domain | `portfolixir/portfolios/plan_sum_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:1957` | Several left-out members are counted and listed by name, category and cost or reason. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2009` | When every left-out member was paid elsewhere, the lead says so and that Value counts them. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2036` | One valued member among several left out is said in the singular, in both languages. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2069` | Under a lead without a reason, a cost line says it was not paid in EUR, or not alone. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2131` | A cost line keeps only its amounts unbroken, so its reason can wrap. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2170` | Under the currency's lead a single cost is one unbroken cell. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2191` | Under the currency's lead a cost in two currencies can wrap between its amounts. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2253` | Every reason for leaving a member out is said in words. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2329` | A left-out member whose category the tree does not know is named without one. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2349` | A left-out member without a value is not said to be in Value. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2376` | A native cost prints with two decimals. | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_live_test.exs:2397` | A member paid in EUR and USD names both costs and says "not in EUR alone". | component | `portfolixir_web/components/category_excluded_note_test.exs` |
| `portfolixir_web/live/classifications_plan_save_test.exs:314` | A copy also rewrites a category's weight beside unchanged position rows. | domain | `portfolixir/portfolios/targets_test.exs` |
| `portfolixir_web/live/classifications_plan_versions_test.exs:79` | Activating a draft archives the plan that was active before. | domain | `portfolixir/portfolios/plan_versions_test.exs` |
| `portfolixir_web/live/classifications_position_targets_test.exs:318` | Clearing the last position target clears the category's row unless a weight is typed. | domain | `portfolixir/portfolios/targets_test.exs` |
| `portfolixir_web/live/classifications_position_targets_test.exs:358` | A position above 100 % refuses the whole save, a clear in it included. | domain | `portfolixir/portfolios/targets_test.exs` |
| `portfolixir_web/live/copy_dialog_states_live_test.exs:128` | The total value card names the period its change covers, in the page's language. | component | `portfolixir_web/live/dashboard_anatomy_test.exs` |
| `portfolixir_web/live/copy_dialog_states_live_test.exs:239` | A contribution phone row says whether money flowed into or out of the position, in both languages. | component | `portfolixir_web/live/contribution_table_component_test.exs` |
| `portfolixir_web/live/copy_dialog_states_live_test.exs:317` | The split delete dialog's journal sentence counts the rows it records: one, both, or all of n. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/copy_dialog_states_live_test.exs:1400` | A menu item that opens a dialog keeps its ellipsis in German. | gate | `invariants/microcopy_voice_test.exs` |
| `portfolixir_web/live/delete_preview_dialog_live_test.exs:645` | The delete dialog's title, counted lines, what stays and journal sentence read in German. | component | a new test rendering PortfolixirWeb.DeletePreviewDialog.dialog/1 from a plain dialog map |
| `portfolixir_web/live/floor_second_pass_live_test.exs:373` | A merge record's ISIN line follows the ISINs both sides held, not the choice given. | component | a MergeRecords render test over manifest maps, beside test/portfolixir_web/live/merge_records_phrase_test.exs |
| `portfolixir_web/live/floor_second_pass_live_test.exs:449` | A merge record with a blank ISIN, no choice or an unreadable date still reads correctly or stays silent. | component | a MergeRecords render test over manifest maps, beside test/portfolixir_web/live/merge_records_phrase_test.exs |
| `portfolixir_web/live/floor_second_pass_live_test.exs:506` | An ISIN adopted from the source is named on its own line and not counted among adopted fields. | component | a MergeRecords render test over manifest maps, beside test/portfolixir_web/live/merge_records_phrase_test.exs |
| `portfolixir_web/live/policy_rule_reference_live_test.exs:290` | The refusal, the rule's status and its view read in German, with the name still the link. | component | a new test over PortfolixirWeb.PolicyRuleReferences.rule/1 and PortfolixirWeb.DeletePreviewDialog.dialog/1 in German |
| `portfolixir_web/live/snapshots_live_test.exs:83` | A frozen position without a usable quote is named in a gap notice. | component | SnapshotComparison.body/1 is public and draws the gap note from a plain map; no world and no page needed. |
| `portfolixir_web/live/snapshots_live_test.exs:143` | A snapshot frozen while all cash, then a buy with fees, shows its costs and names the missing comparable value. | component | `portfolixir_web/dashboard/widgets/snapshot_comparison_test.exs`(new, SnapshotComparison.body/1, a table of recovery states); domain: test/portfolixir/portfolios/snapshot_transaction_costs_test.exs |
| `portfolixir_web/live/snapshots_live_test.exs:331` | When every frozen position lacks a quote, the page says there is nothing to compare and lists the gaps. | page | The empty comparison is a branch of body/1; snapshot_comparison_test already holds the domain answer. |
| `portfolixir_web/live/snapshots_live_test.exs:407` | The notice of left-out positions carries the attention severity with its word and names the position. | component | The note's severity is the component's; same row as :83. |
| `portfolixir_web/live/snapshots_live_test.exs:424` | A frozen return that cannot be computed shows as a quiet dash, not as a figure. | component | The quiet dash for a figure that cannot be computed is markup of body/1. |
| `portfolixir_web/live/snapshots_live_test.exs:585` | When no transaction costs were paid, the costs group is absent and the comparison still renders. | component | `portfolixir_web/dashboard/widgets/snapshot_comparison_test.exs`(new, SnapshotComparison.body/1, a row with costs 0) |
| `portfolixir_web/live/snapshots_live_test.exs:605` | When before costs both sides are equal, the page says the costs are not yet earned back. | component | It is one more recovery state beside :617 and :642, which already move to the component table. |
| `portfolixir_web/live/snapshots_live_test.exs:617` | When the real return beats the frozen one after costs, the page answers Yes to earned back. | component | `portfolixir_web/dashboard/widgets/snapshot_comparison_test.exs`(new, SnapshotComparison.body/1, a table of recovery states) |
| `portfolixir_web/live/snapshots_live_test.exs:642` | When the real return lags the frozen one even before costs, the page says so. | component | `portfolixir_web/dashboard/widgets/snapshot_comparison_test.exs`(new, SnapshotComparison.body/1, a table of recovery states) |

### Dashboard (90)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir_web/controllers/api/v1/dashboard_arrange_test.exs:123` | An arrange option that is unknown, incomplete, out of range or without room is refused by field. | domain | `portfolixir/dashboards/writes_test.exs` |
| `portfolixir_web/live/allocation_positions_mode_test.exs:243` | The drift's basis clause and its info sentence read German on a German page. | component | table over Allocation.body/1's drift-basis sentences in en and de, new file under test/portfolixir_web/dashboard/widgets/ |
| `portfolixir_web/live/allocation_positions_mode_test.exs:325` | For a short plan with a cash target the info says the categories fill what cash leaves. | component | table over Allocation.body/1's drift-basis sentences in en and de, new file under test/portfolixir_web/dashboard/widgets/ |
| `portfolixir_web/live/currency_mismatch_live_test.exs:195` | One such security reads in the singular in both locales, without a second count for the catalogue. | page | Only the German singular is its own; that is a wording row in data_quality_findings_test, not a page mount. |
| `portfolixir_web/live/dashboard_allocation_drift_l_test.exs:264` | When targets sum above 100 %, both bars are scaled to the larger sum. | component | `portfolixir_web/dashboard/widgets/allocation_drift_test.exs`(new), AllocationDrift.shares/1 |
| `portfolixir_web/live/dashboard_allocation_drift_l_test.exs:376` | A tree without a second level draws no block of deeper drifts. | component | Not the state of 410: here no second level exists at all. One more row of the same component table. |
| `portfolixir_web/live/dashboard_allocation_drift_l_test.exs:410` | A second level wholly within the threshold draws no block of deeper drifts. | component | `portfolixir_web/dashboard/widgets/allocation_drift_test.exs`(new), deeper/1 and widget/1 |
| `portfolixir_web/live/dashboard_allocation_widgets_test.exs:137` | The widget registry offers the summary line and the allocation with size, group, scope, period rule and routes. | domain | `portfolixir/dashboards/widgets_test.exs` |
| `portfolixir_web/live/dashboard_allocation_widgets_test.exs:665` | The no-plan hint names the API and agent on a built-in tree and links the editor on a custom one. | component | table over Allocation.body/1's no-plan hint by tree kind and locale, new file under test/portfolixir_web/dashboard/widgets/ |
| `portfolixir_web/live/dashboard_allocation_widgets_test.exs:736` | The starter Allocation & targets holds the summary line and the allocation in order and is stored once. | domain | `portfolixir/dashboards/holdings_starter_test.exs` |
| `portfolixir_web/live/dashboard_crash_chart_widget_test.exs:640` | The running fall stands first; recovered counts the days from low to recovery, with a dash otherwise. | component | Renders Crashes, not the crash chart; with 691 in the component file of Widgets.Crashes. |
| `portfolixir_web/live/dashboard_crash_chart_widget_test.exs:691` | Crash windows stand newest first, a detected one before a manual one of its day, four at most. | component | Same as 640. |
| `portfolixir_web/live/dashboard_crash_chart_widget_test.exs:760` | The last ended windows' rebounders equal the rankings; a name in several lists is marked as repeated. | component | Renders Rebounders; with 844 in the component file of Widgets.Rebounders. |
| `portfolixir_web/live/dashboard_crash_chart_widget_test.exs:844` | A further fall among the rebounders draws negative and no move draws flat, each with the ranking's figure. | component | Same as 760. |
| `portfolixir_web/live/dashboard_crash_chart_widget_test.exs:896` | Rebounders read the view's holdings; no ended window and a failed read each say so. | component | Renders Rebounders from three reads; same file as 760. |
| `portfolixir_web/live/dashboard_crashes_widget_test.exs:348` | A single recovered window is figure, dated line, one row and counted as one of one. | component | `portfolixir_web/dashboard/widgets/crashes_test.exs`(new), Crashes.widget/1 |
| `portfolixir_web/live/dashboard_crashes_widget_test.exs:396` | A benchmark without a window draws one quiet line, no figure or table, and names the benchmark. | component | `portfolixir_web/dashboard/widgets/crashes_test.exs`(new), Crashes.widget/1 |
| `portfolixir_web/live/dashboard_d4_widgets_test.exs:233` | Each dashboard period reads the same span as the performance route and links Wealth on that span. | domain | `portfolixir_web/dashboard/widgets/performance_test.exs`(new) |
| `portfolixir_web/live/dashboard_delete_test.exs:196` | The delete dialog names the dashboard, its widget count and template, what stays, and a starter's non-return. | component | `portfolixir_web/live/delete_preview_dialog_test.exs`(new) |
| `portfolixir_web/live/dashboard_distance_widget_test.exs:87` | Each „Abstand zum Hoch“ row reads name, distance, then high, under matching column heads at L and XL. | component | `portfolixir_web/dashboard/widgets/distance_to_high_test.exs`(new) |
| `portfolixir_web/live/dashboard_distance_widget_test.exs:344` | The widget says a deleted view is gone and an empty view holds nothing, in different sentences. | component | Renders the component without a page; stands with 87 and 519 in the module's file. |
| `portfolixir_web/live/dashboard_distance_widget_test.exs:519` | A security without a 52-week high shows dashes; highs in two currencies each name their own. | component | `portfolixir_web/dashboard/widgets/distance_to_high_test.exs`(new) |
| `portfolixir_web/live/dashboard_edit_arrange_test.exs:311` | A resize or reorder made off the grid leaves no hole in the stored grid. | domain | `portfolixir_web/dashboard/edit_test.exs`(new) |
| `portfolixir_web/live/dashboard_edit_arrange_test.exs:362` | A reorder that lays the grid out again leaves only holes its reading order needs. | domain | `portfolixir_web/dashboard/edit_test.exs`(new) |
| `portfolixir_web/live/dashboard_edit_rebase_test.exs:93` | After continuing a stale edit, reset returns to the version stored meanwhile, not the one first opened. | domain | `portfolixir_web/dashboard/edit_test.exs`(new) |
| `portfolixir_web/live/dashboard_edit_rebase_test.exs:110` | After continuing a stale edit, a layout differing from the stored version counts as changed and is saved. | domain | `portfolixir_web/dashboard/edit_test.exs`(new) |
| `portfolixir_web/live/dashboard_edit_test.exs:248` | Every arrow, size and delete step changes the layout and is said with its new place | component | `portfolixir_web/live/dashboard/edit_test.exs`(new, on PortfolixirWeb.Dashboard.Edit) |
| `portfolixir_web/live/dashboard_edit_test.exs:447` | A drop leaving no free place up to row 200 is refused and said; nothing moves | component | `portfolixir_web/live/dashboard/edit_test.exs`(new, on PortfolixirWeb.Dashboard.Edit) |
| `portfolixir_web/live/dashboard_edit_test.exs:824` | Reorder swaps neighbours in reading order or lays the grid out again, and says the position | component | `portfolixir_web/live/dashboard/edit_test.exs`(new, on PortfolixirWeb.Dashboard.Edit) |
| `portfolixir_web/live/dashboard_holdings_widgets_test.exs:160` | Cash at S counts only the accounts it sums and its info names reserves as included | component | `portfolixir_web/components/dashboard_widgets_test.exs`(new, render_component as holdings 546 does) |
| `portfolixir_web/live/dashboard_holdings_widgets_test.exs:192` | An account without an exchange rate is marked beside its balance, valued accounts are not | component | `portfolixir_web/components/dashboard_widgets_test.exs`(new, render_component as holdings 546 does) |
| `portfolixir_web/live/dashboard_holdings_widgets_test.exs:365` | The split names its percentage as cash quote, apart from the cash amount it follows | component | `portfolixir_web/components/dashboard_widgets_test.exs`(new, render_component as holdings 546 does) |
| `portfolixir_web/live/dashboard_holdings_widgets_test.exs:499` | Rounded bridge figures that do not add up show the gap and stay unadjusted | component | Never mounts a page; KeyFigures.bridge/1 belongs in the module's own component file. |
| `portfolixir_web/live/dashboard_holdings_widgets_test.exs:546` | Return percentages are coloured by the value as displayed, so a displayed zero stays uncoloured | component | Renders KeyFigures.widget/1 from literals; belongs in the module's own component file. |
| `portfolixir_web/live/dashboard_holdings_widgets_test.exs:812` | Position cells show WKN and currency, and colour a loss, leaving a flat result neutral | component | `portfolixir_web/components/dashboard_widgets_test.exs`(new, render_component as holdings 546 does) |
| `portfolixir_web/live/dashboard_holdings_widgets_test.exs:1182` | A percent in a security's name is bound to its figure with a no-break space | component | `portfolixir_web/components/dashboard_widgets_test.exs`(new, render_component as holdings 546 does) |
| `portfolixir_web/live/dashboard_lists_l_test.exs:195` | A price row with its two dates takes one and a half rows, so four fit | component | `portfolixir_web/live/dashboard_lists_l_test.exs`(230's table, side :price) |
| `portfolixir_web/live/dashboard_lists_l_test.exs:230` | Each mark line under a contribution row costs half a row of the tile's room | component | Pure call of MoversCard.drawn/3; joins movers:712 and lists_l:195 in the card's table of rows drawn. |
| `portfolixir_web/live/dashboard_movers_test.exs:247` | For each window the card shows the read's rows, sold badge, close dates and counts by reason. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new), MoversCard.card/1 as a table over the windows |
| `portfolixir_web/live/dashboard_movers_test.exs:373` | The basis line names the view, the window and its dates; Day names the contribution's day. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new), the basis line per window |
| `portfolixir_web/live/dashboard_movers_test.exs:411` | With privacy mode on, contributions are masked while percentages, order, sign colours, bar widths and counts stay. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new), the card with the mode on |
| `portfolixir_web/live/dashboard_movers_test.exs:482` | A view without holdings shows one sentence and no list; while the read runs the skeleton is busy. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new), card nil and an empty result as rows |
| `portfolixir_web/live/dashboard_movers_test.exs:527` | At L a two-way switch offers price return and contribution, price return checked, named per widget. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new) |
| `portfolixir_web/live/dashboard_movers_test.exs:559` | The card's title, rankings, halves and sold badge read in German. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new), locale de |
| `portfolixir_web/live/dashboard_movers_test.exs:639` | Where Wealth remembers another view than the card's, one sentence names both, in English and German. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new), rows over active_view, card view and locale |
| `portfolixir_web/live/dashboard_movers_test.exs:712` | A half draws every row the read lists, and no line for a rest there is not. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new), a row-count table of 3, 10 and 20 |
| `portfolixir_web/live/dashboard_movers_test.exs:752` | A contribution counted at zero on some days carries its number of days as a mark. | component | `portfolixir_web/live/dashboard/movers_card_test.exs`(new), a row beside the sold badge |
| `portfolixir_web/live/dashboard_period_menu_test.exs:419` | Typed German and ISO dates are read as the same day; a day that does not exist is refused. | component | `portfolixir_web/date_input_test.exs`(new), DateInput.to_iso/1, value/2 and placeholder/1 |
| `portfolixir_web/live/dashboard_period_test.exs:176` | Calendar keys translate to movers windows, performance reads the key itself, an unbegun key opens the default. | domain | `portfolixir/dashboards/widgets_test.exs` |
| `portfolixir_web/live/dashboard_prediction_widgets_test.exs:253` | Both prediction kinds are registered with size, group, German title, no period, no view and their source routes. | domain | `portfolixir/dashboards/widgets_test.exs` |
| `portfolixir_web/live/dashboard_rebounders_widget_test.exs:231` | Three answered windows draw three columns, three rows each at L and seven at XL. | component | `portfolixir_web/dashboard/widgets/rebounders_test.exs`(new), Rebounders.widget/1 over one, two and three lists |
| `portfolixir_web/live/dashboard_rebounders_widget_test.exs:263` | With no window answered, the tile says so in one sentence and draws no column. | component | `portfolixir_web/dashboard/widgets/rebounders_test.exs`(new), lists without entries |
| `portfolixir_web/live/dashboard_section_one_form_test.exs:445` | Positionen turns to rows on a wider tile from four and again from seven picked columns. | component | `portfolixir_web/dashboard/widgets/positions_test.exs`(new) |
| `portfolixir_web/live/dashboard_snapshot_widgets_test.exs:107` | The registry holds the comparison and the list with size, group, routes, no period and no view. | domain | `portfolixir/dashboards/widgets_test.exs` |
| `portfolixir_web/live/dashboard_snapshot_widgets_test.exs:378` | The comparison lists the positions it leaves out by security id, in one order every time. | domain | `portfolixir/portfolios/snapshot_comparison_test.exs` |
| `portfolixir_web/live/dashboard_snapshot_widgets_test.exs:419` | The starter Snapshots holds the comparison and the list in order and is stored once. | domain | `portfolixir/dashboards/starters_test.exs` |
| `portfolixir_web/live/dashboard_starter_name_test.exs:106` | A renamed starter shows its given name in every language. | domain | `portfolixir/dashboards/starters_test.exs` |
| `portfolixir_web/live/dashboard_tax_widgets_test.exs:203` | The registry holds the tax budget with size, group, route and function, no period and no view. | domain | `portfolixir/dashboards/widgets_test.exs` |
| `portfolixir_web/live/dashboard_tax_widgets_test.exs:528` | The registry holds the tax statements with size, group, route and function, no period and no view. | domain | `portfolixir/dashboards/widgets_test.exs` |
| `portfolixir_web/live/dashboard_test.exs:182` | The total's period change is coloured by its sign. | component | `portfolixir_web/live/dashboard_anatomy_test.exs` |
| `portfolixir_web/live/dashboard_test.exs:406` | Drift steers by the first custom tree although built-in trees were seeded first. | domain | `portfolixir/classifications_test.exs` |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:149` | The left-out note reads the same groups and balances in English. | component | `portfolixir_web/valuation_notes_test.exs`(new, over plain valuation maps) |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:218` | A group of nine names six, then +3, its count staying nine. | component | `portfolixir_web/valuation_notes_test.exs`(new, over plain valuation maps) |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:249` | A priced position without a rate is the third group, its bracket labelled as a price. | component | `portfolixir_web/valuation_notes_test.exs`(new, over plain valuation maps) |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:312` | The stale finding names held securities, the catalogue's count in parentheses. | component | `portfolixir_web/dashboard/data_quality_findings_test.exs`(new, dq_findings/1 made callable) |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:347` | The first data-quality finding carries its noun; later ones use the short form. | component | `portfolixir_web/dashboard/data_quality_findings_test.exs`(new, dq_findings/1 made callable) |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:440` | A left-out security counts once whatever its depots; two of one name count twice. | component | `portfolixir_web/valuation_notes_test.exs`(new, over plain valuation maps) |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:476` | A retired held position without a price is still named under the total. | domain | `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:638` | Reserve and credit-line accounts without a rate are named like any other account. | domain | `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir_web/live/dashboard_total_excluded_test.exs:653` | Six left-out names show whole; a seventh becomes +1. | component | `portfolixir_web/valuation_notes_test.exs`(new, over plain valuation maps) |
| `portfolixir_web/live/dashboard_trades_card_cost_test.exs:155` | The newest five trades keep the full report's order, ties, conversions and exclusions. | domain | `portfolixir/portfolios/realized_gains_newest_test.exs` |
| `portfolixir_web/live/dated_ahead_check_live_test.exs:204` | A split among the bookings dated ahead adds how a split is corrected. | component | `portfolixir_web/transactions/ledger_checks_note_test.exs`(new, renders LedgerChecks.filter_note/1) |
| `portfolixir_web/live/implausible_quote_live_test.exs:210` | One held security with contradicting quotes reads in the singular in both languages. | component | `portfolixir_web/dashboard/data_quality_findings_test.exs`(new, dq_findings/1 made callable) |
| `portfolixir_web/live/implausible_quote_live_test.exs:312` | Wealth's note for one implausible position reads in the English singular. | component | `portfolixir_web/dashboard/widgets/data_notes_test.exs`(new, renders DataNotes.notes/1) |
| `portfolixir_web/live/implausible_quote_live_test.exs:389` | The effect clauses agree in number with their count in both languages. | component | `portfolixir_web/dashboard/data_quality_findings_test.exs`(new, dq_findings/1 made callable) |
| `portfolixir_web/live/ledger_checks_live_test.exs:494` | A split note over events of two securities offers only Show all bookings, no single Record split. | component | Asserts filter_note/1's text only; stands as a component case in transactions/ledger_checks_test.exs. |
| `portfolixir_web/live/predictions_live_test.exs:222` | Confidence bands give a reason below 20 resolved predictions and a hit-rate table from 20 on. | component | `portfolixir_web/dashboard/widgets/prediction_calibration_test.exs`(new), PredictionCalibration.body/1 |
| `portfolixir_web/live/predictions_live_test.exs:454` | A model filter that no stored model can match, such as a null byte, filters nothing. | component | `portfolixir_web/dashboard/widgets/prediction_calibration_test.exs`(new), table over PredictionCalibration.model/1 |
| `portfolixir_web/live/predictions_live_test.exs:502` | A listed prediction's excess carries no gain or loss colour, in table and phone rows. | component | The excess without a sign colour is PredictionList.table/1's markup; no page needed. |
| `portfolixir_web/live/predictions_live_test.exs:531` | The hit rate's error reads in percentage points everywhere, and the German statuses read getroffen and verfehlt. | component | `portfolixir_web/dashboard/widgets/prediction_calibration_test.exs`(new), body/1 and PredictionList.table/1 rendered in German |
| `portfolixir_web/live/risk_live_test.exs:127` | A refused volatility reads not computable and says how many of the needed observations exist. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), RiskLens.metrics/1 |
| `portfolixir_web/live/risk_live_test.exs:156` | A drawdown of exactly zero names no peak, trough or recovery day. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), RiskLens.metrics/1 |
| `portfolixir_web/live/risk_live_test.exs:169` | A real drawdown that rounds to 0.0 % still names its dates. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), RiskLens.metrics/1 |
| `portfolixir_web/live/risk_live_test.exs:192` | A recovered drawdown names the day it recovered. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), RiskLens.metrics/1 |
| `portfolixir_web/live/risk_live_test.exs:221` | A correlation pair without a value reads not computable with its observations, and the card is refused. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), RiskLens.caps/1 and metrics/1 |
| `portfolixir_web/live/risk_live_test.exs:335` | A risk-adjusted return over zero volatility reads undefined; one name alone gives no correlation. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), RiskLens.metrics/1 |
| `portfolixir_web/plugs/session_hardening_test.exs:47` | x-forwarded-proto sets the scheme only from loopback or a named proxy, judged by the connecting address. | domain | `portfolixir_web/plugs/trusted_proxy_test.exs` |
| `portfolixir_web/plugs/session_hardening_test.exs:95` | A cookie salt is deterministic, and differs per secret and per purpose. | domain | `portfolixir/runtime_config_test.exs` |
| `portfolixir_web/plugs/session_hardening_test.exs:131` | PHX_FORCE_SSL unset or false gives no redirect; true excludes localhost and 127.0.0.1. | domain | `portfolixir/runtime_config_test.exs` |
| `portfolixir_web/plugs/session_hardening_test.exs:153` | Named internal hosts join the exclusion list trimmed, lower-cased, without port or duplicates. | domain | `portfolixir/runtime_config_test.exs` |

### Gates (12)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `invariants/blast_radius_widening_test.exs:81` | An exchange-rate write reaches portfolios with a foreign account, security or booking currency | domain | `portfolixir/portfolios/performance_blast_radius_test.exs` |
| `invariants/derived_never_a_write_source_test.exs:222` | The scan resolves a module reference in every form an alias directive takes. | domain | `portfolixir/source_aliases_test.exs`(new), one table over SourceAliases.references/1 |
| `invariants/import_hash_writers_test.exs:148` | The database refuses a raw insert or update that puts a retired hash on a transaction. | domain | Domain behaviour on the database; it keeps the source gate out of the async phase. |
| `invariants/import_hash_writers_test.exs:301` | Retiring a held hash answers a changeset error, writes no row and journals nothing. | domain | Domain behaviour on the database, kept, but beside the lifecycle module rather than in a source scan. |
| `invariants/import_hash_writers_test.exs:460` | A transaction booking many hashed rows holds exactly one import-hash lock, in share mode. | domain | A rule about retired hashes, not about who writes them in the source. |
| `invariants/import_hash_writers_test.exs:479` | A retirement holds the same import-hash lock in exclusive mode. | domain | A rule about retired hashes, not about who writes them in the source. |
| `invariants/import_hash_writers_test.exs:526` | The ledger refuses an import hash on a balance anchor or a split with a changeset error. | domain | A rule about retired hashes, not about who writes them in the source. |
| `invariants/import_hash_writers_test.exs:557` | An imported row cannot be re-typed into a balance anchor or a split; the error names type. | domain | Domain behaviour; api_v1_split_transaction_test.exs:135 of another unit names it as its twin, so it must survive the move. |
| `invariants/import_hash_writers_test.exs:615` | An import entry of kind balance adjustment or split is skipped and counted unimportable, never booked. | domain | A rule about retired hashes, not about who writes them in the source. |
| `invariants/scope_b2_outbound_chokepoint_test.exs:1096` | A stored feed reaches only its own public host; private names, redirects and unstored feeds are refused. | domain | `portfolixir/news/fetcher_test.exs` |
| `invariants/scope_b2_outbound_chokepoint_test.exs:1198` | The chain source refuses unregistered hosts, redirects and plain-http or private own URLs. | domain | `portfolixir/chains/esplora_test.exs` |
| `invariants/web_repo_boundary_test.exs:88` | The source scan finds a module however a file names it: alias, as, braces, require, value, quoted atom. | domain | `portfolixir/source_aliases_test.exs`(new), one table of alias forms for both gates |

### Imports (38)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/fx/history_backfill_test.exs:800` | A booking deleted after the candidate read is skipped and counted; the rest gain their legs. | domain | `portfolixir/ledger/settlement_backfill_test.exs` |
| `portfolixir/imports/applier_isin_ladder_test.exs:98` | A lowercase ISIN in the file matches the stored current ISIN. | domain | `portfolixir/imports/security_resolver_test.exs` |
| `portfolixir/imports/applier_isin_ladder_test.exs:110` | A padded lowercase ISIN in the file matches a recorded former ISIN. | domain | `portfolixir/imports/security_resolver_test.exs` |
| `portfolixir/imports/applier_security_ladder_test.exs:108` | A row without ISIN and WKN matches by ticker and currency. | domain | `portfolixir/imports/security_resolver_test.exs` |
| `portfolixir/imports/applier_test.exs:505` | A tag naming an existing bucket reuses that bucket. | domain | `portfolixir/buckets_test.exs` |
| `portfolixir/imports/csv_number_notation_test.exs:89` | 0.125 is refused as English notation, never read as 125. | domain | `portfolixir/imports/decimals_test.exs` |
| `portfolixir/imports/csv_time_refusal_test.exs:69` | A CSV row whose time cannot be read is a row error naming the time, never an entry. | domain | `portfolixir/imports/portfolio_performance/csv_parser_test.exs` |
| `portfolixir/imports/former_names_reimport_test.exs:486` | A rename from before former names existed routes a drifted export once the backfill ran. | domain | `portfolixir/lifecycle/former_names_backfill_test.exs` |
| `portfolixir/imports/import_hash_reimport_test.exs:166` | Two securities whose fields join to one string get distinct keys, so a remap touches only one. | domain | `portfolixir/imports/security_resolver_test.exs` |
| `portfolixir/imports/json_row_refusals_test.exs:65` | A JSON row whose time cannot be read is a row error; HH:MM, HH:MM:SS and blank are read. | domain | `portfolixir/imports/portfolio_performance/json_parser_test.exs` |
| `portfolixir/imports/json_row_refusals_test.exs:121` | A trade, dividend, delivery or security transfer without a security is a row error; interest, fee, tax preview. | domain | `portfolixir/imports/portfolio_performance/json_parser_test.exs` |
| `portfolixir/imports/json_row_refusals_test.exs:179` | A cash row with a negative amount is a row error asking for the magnitude, in both languages. | domain | `portfolixir/imports/portfolio_performance/json_parser_test.exs` |
| `portfolixir/imports/negative_tax_booking_test.exs:154` | A converter row's sale and split-off refund together book its Betrag. | domain | `portfolixir/imports/portfolio_performance/csv_parser_test.exs` |
| `portfolixir/imports/reimport_survival_test.exs:249` | Two securities sharing the file's WKN make the row a decision, never a pick. | domain | domain test/portfolixir/imports/security_resolver_test.exs |
| `portfolixir/imports/reimport_survival_test.exs:265` | Two securities sharing name and currency make the row a decision, never a pick. | domain | domain test/portfolixir/imports/security_resolver_test.exs |
| `portfolixir/input/default_ignorable_characters_test.exs:201` | A research note hiding bytes in variation selectors is refused. | domain | domain test/portfolixir/input/text_test.exs |
| `portfolixir/input/default_ignorable_characters_test.exs:276` | Stored text with any default-ignorable character gets the invisible-text note. | domain | domain test/portfolixir/input/text_test.exs |
| `portfolixir_web/controllers/api/v1/rename_reimport_test.exs:56` | Re-importing the identical export after both accounts were renamed resolves to the renamed accounts and creates nothing. | domain | `portfolixir/imports/reimport_contract_test.exs` |
| `portfolixir_web/controllers/api/v1/rename_reimport_test.exs:96` | A drifted export after both accounts were renamed resolves by former name and creates nothing. | domain | `portfolixir/imports/former_names_reimport_test.exs` |
| `portfolixir_web/live/imports_converter_example_test.exs:77` | The prompt's CSV example parses without error, books its stated balances and positions, and re-imports as nothing. | domain | `portfolixir/imports/portfolio_performance_test.exs` |
| `portfolixir_web/live/imports_converter_example_test.exs:135` | The prompt's JSON example parses, keeps its USD currency and ISIN, and books its stated balance. | domain | `portfolixir/imports/portfolio_performance_test.exs` |
| `portfolixir_web/live/imports_detached_text_cells_test.exs:159` | A parsed export with long notes, handed to a capped task, does not count the upload once per cell. | domain | Drives no page. It becomes the parser table on off-heap bytes a preview holds, with 225 as its JSON row. |
| `portfolixir_web/live/imports_detached_text_cells_test.exs:225` | A JSON export of many buys of a long-named fund does not count the upload once per name. | domain | `portfolixir/imports/parser_robustness_test.exs`, a JSON row beside the case of line 159 |
| `portfolixir_web/live/imports_detached_text_cells_test.exs:245` | The page survives an export whose notes are just over the 64-byte reference limit. | page | Twin 206 uses 100-byte notes and never touches the 64-byte limit; the 65-byte note becomes a parser row. |
| `portfolixir_web/live/imports_detached_text_cells_test.exs:254` | The page survives an export whose notes sit at the 64-byte limit. | page | The lower side of the same limit: a 64-byte row in the parser table instead of a page upload. |
| `portfolixir_web/live/imports_live_test.exs:94` | Each of the 13 transaction kinds reads its Portfolio Performance label in German. | component | `portfolixir_web/transaction_kind_label_test.exs` |
| `portfolixir_web/live/imports_live_test.exs:432` | A zero-amount tax is skipped and reported while the other rows import. | domain | `portfolixir/imports/applier_test.exs` |
| `portfolixir_web/live/imports_live_test.exs:750` | Existing accounts keep their tags; only new accounts get the tag, reusing a bucket of that name. | domain | `portfolixir/imports/reimport_contract_test.exs` |
| `portfolixir_web/live/imports_live_test.exs:2287` | A remap is remembered as a former name unless switched off. | domain | `portfolixir/imports/former_names_reimport_test.exs` |
| `portfolixir_web/live/imports_parked_preview_cost_test.exs:87` | Parked previews stay within a fixed byte budget. | domain | `portfolixir/imports/preview_store_test.exs` |
| `portfolixir_web/live/imports_polish_live_test.exs:159` | A row's unreadable or missing date is refused with a sentence naming the value and the format. | domain | `portfolixir/imports/portfolio_performance/json_parser_test.exs`and csv_parser_test.exs |
| `portfolixir_web/live/imports_preview_surface_live_test.exs:346` | A refund split off a row counts under its own kind, so the kinds add up to the entries. | domain | `portfolixir/imports/preview_amounts_test.exs` |
| `portfolixir_web/live/imports_preview_surface_live_test.exs:476` | The done page says why no security resolved for a row, naming the securities and the shared identifier. | component | a new formatter test for the done page's reasons, once unresolved_reason/1 leaves ImportsLive |
| `portfolixir_web/live/imports_upload_size_bounds_test.exs:167` | A JSON export far past the row cap is refused before its transactions are decoded. | domain | `portfolixir/imports/parser_robustness_test.exs` |
| `portfolixir_web/live/imports_upload_size_bounds_test.exs:187` | A CSV line with a 10 MB note is refused before it is split, within the heap cap. | domain | Calls the parser, no page. It joins the CSV line bound at parser_robustness_test:421, run in a capped process. |
| `portfolixir_web/live/imports_upload_size_bounds_test.exs:197` | A CSV line with a 19 MB amount is refused before it is split, within the heap cap. | domain | Second row of the same CSV line bound under the heap cap; no page involved. |
| `portfolixir_web/live/imports_upload_size_bounds_test.exs:215` | A JSON transaction with millions of units is a file error before decoding, within the heap cap. | domain | JSON pre-scan bound beside parser_robustness_test:462. Its cause differs from the CSV rows, so it takes a separate table. |
| `portfolixir_web/live/imports_upload_size_bounds_test.exs:237` | A JSON file nested millions of levels deep is a file error before decoding, within the heap cap. | domain | Same JSON pre-scan table, run in a capped process. |

### Lifecycle (49)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/lifecycle/cash_merge_test.exs:752` | Merging two accounts of one name records no former name on the survivor. | domain | `portfolixir/lifecycle/account_names_test.exs`, a row of the merge_names/2 case at :610 |
| `portfolixir/lifecycle/cash_merge_test.exs:881` | The bucket refusal lists buckets by id in ascending order, never by name or as a charlist. | domain | `portfolixir/lifecycle/merge_flow_test.exs`, buckets_phrase/1 with none, one and two printable ids |
| `portfolixir/lock_race/security_merge_split_test.exs:271` | The merge preview refuses when the target carries a split the source with earlier bookings lacks. | domain | `portfolixir/lifecycle/security_merge_test.exs` |
| `portfolixir/news/retier_attack_test.exs:456` | A story held together by a removed item splits into whole stories; the label stays with the kept id. | domain | Stories.remove/5, test/portfolixir/news/retention_test.exs |
| `portfolixir/portfolios/performance/movers_attack_test.exs:156` | Forward, reverse and start-day splits read in one display basis at both ends of a window. | domain | `portfolixir/portfolios/performance/window_return_test.exs` |
| `portfolixir/portfolios/performance/movers_attack_test.exs:204` | A split effective on the start day leaves that day's own close unadjusted and divides the close before it. | domain | `portfolixir/portfolios/performance/window_return_test.exs` |
| `portfolixir/portfolios/performance/movers_attack_test.exs:235` | Windows around a leap day start on the right day, 29 February included. | domain | the start_on/2 table in test/portfolixir/portfolios/performance/movers_test.exs |
| `portfolixir/portfolios/performance/movers_attack_test.exs:296` | A security sold and bought back inside the window is one row with its net trade result. | domain | `portfolixir/portfolios/performance/contribution_test.exs` |
| `portfolixir/portfolios/performance/movers_attack_test.exs:330` | A security sold out in the view but held in another depot is no holding of the view. | domain | `portfolixir/ledger/held_securities_test.exs` |
| `portfolixir/portfolios/performance/movers_attack_test.exs:509` | A close older than the first stored rate has no EUR return; closes after it each use their own rate. | domain | `portfolixir/portfolios/performance/window_return_test.exs` |
| `portfolixir/portfolios/performance/movers_attack_test.exs:600` | Windows read on a weekend or on 1 January start on the right day. | domain | the start_on/2 table in test/portfolixir/portfolios/performance/movers_test.exs |
| `portfolixir/portfolios/performance/movers_attack_test.exs:782` | A position without a value only on the baseline day keeps its figure and is marked with that day. | domain | `portfolixir/portfolios/performance/contribution_test.exs` |
| `portfolixir_web/controllers/api/v1/cash_merge_controller_test.exs:442` | A collapsed sale before a split changes the stated position through the split, as the holdings read moves. | domain | `portfolixir/lifecycle/cash_merge_test.exs` |
| `portfolixir_web/controllers/api/v1/cash_merge_controller_test.exs:487` | A collapsed trade dated after today lists no position change, because the holdings read does not move. | domain | `portfolixir/lifecycle/cash_merge_test.exs` |
| `portfolixir_web/controllers/api/v1/depot_merge_controller_test.exs:288` | Shares received from a third depot carry their cost into the preview's figures before and after. | domain | `portfolixir/lifecycle/depot_merge_test.exs` |
| `portfolixir_web/controllers/api/v1/depot_merge_controller_test.exs:324` | A booking dated after today is in no figure of the depot merge preview, as in the holdings read. | domain | `portfolixir/ledger/position_costs_test.exs` |
| `portfolixir_web/controllers/api/v1/depot_merge_controller_test.exs:361` | The preview lists exactly the other depots whose cost the merge restates, equal to holdings before and after. | domain | `portfolixir/lifecycle/depot_merge_test.exs` |
| `portfolixir_web/controllers/api/v1/depot_merge_controller_test.exs:396` | Another depot's restated cost is stated on the split basis, before and after the merge. | domain | `portfolixir/lifecycle/depot_merge_test.exs` |
| `portfolixir_web/controllers/api/v1/merge_fifo_restatement_test.exs:148` | A lot booked in another currency restates in the security's currency; the basis names both conversion paths. | domain | `portfolixir/lifecycle/merge_fifo_test.exs`(new) |
| `portfolixir_web/controllers/api/v1/merge_fifo_restatement_test.exs:250` | A sale dated after today is in no FIFO figure of the restatement, which then reads unchanged. | domain | `portfolixir/lifecycle/merge_fifo_test.exs`(new) |
| `portfolixir_web/controllers/api/v1/merge_fifo_restatement_test.exs:320` | A depot merge leaves the FIFO realized gains unchanged, and its basis says so. | domain | `portfolixir/lifecycle/depot_merge_test.exs` |
| `portfolixir_web/controllers/api/v1/merge_fifo_restatement_test.exs:506` | When no FIFO amount moves, the restatement reads unchanged and the dialog shows one line, no table. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new); domain: test/portfolixir/lifecycle/merge_fifo_test.exs (new) |
| `portfolixir_web/controllers/api/v1/merge_fifo_restatement_test.exs:553` | A pooled trade closing a lot without its currency leg is counted unavailable, never summed, and named on screen. | component | `portfolixir/lifecycle/merge_fifo_test.exs`(new); component: test/portfolixir_web/live/securities/merge_preview_test.exs (new) |
| `portfolixir_web/controllers/api/v1/merges_controller_test.exs:175` | A manifest summary counts removed bookings per reason beside the total and keeps the recorded choice. | domain | `portfolixir/lifecycle_test.exs` |
| `portfolixir_web/controllers/api/v1/security_merge_controller_test.exs:420` | An ISIN change date outside the storable range is refused with the range named, writing nothing. | domain | `portfolixir/lifecycle/security_merge_carry_test.exs` |
| `portfolixir_web/controllers/api/v1/security_merge_controller_test.exs:642` | A booking dated after today is in no figure of the security merge preview, as in the holdings read. | domain | `portfolixir/lifecycle/security_merge_test.exs` |
| `portfolixir_web/controllers/api/v1/security_merge_identifier_messages_test.exs:159` | An imported free-text WKN stands in the unresolvable identity's data and in no refusal sentence. | domain | `portfolixir/lifecycle/security_merge_carry_test.exs` |
| `portfolixir_web/live/accounts_merge_live_test.exs:532` | An unstorable set balance refusal names the set balance, the buy without amount and the remedy. | component | `portfolixir_web/live/portfolio_accounts/merge_preview_test.exs`(new), refusal table over MergePreview.step/1 |
| `portfolixir_web/live/accounts_merge_live_test.exs:582` | The German refusal names the set balance and each buy and sell without amount with German days. | component | `portfolixir_web/live/portfolio_accounts/merge_preview_test.exs`(new), German row of the refusal table |
| `portfolixir_web/live/accounts_merge_live_test.exs:622` | A refusal for a set balance with an import hash names it by account, day and number with its remedy. | component | `portfolixir_web/live/portfolio_accounts/merge_preview_test.exs`(new), refusal table |
| `portfolixir_web/live/accounts_merge_live_test.exs:647` | The remove-as-duplicates option names the third account whose set balance absorbs a collapsed transfer. | component | `portfolixir_web/live/portfolio_accounts/merge_preview_test.exs`(new), collapse effects |
| `portfolixir_web/live/accounts_merge_live_test.exs:906` | The depot preview lists a third depot's position whose cost the merge restates, with the basis naming it. | component | `portfolixir_web/live/portfolio_accounts/merge_preview_test.exs`(new), positions table |
| `portfolixir_web/live/accounts_merge_live_test.exs:1208` | The flow section names an absorbed flow's account and values a removed flow without a price at the day's price. | component | Already renders a component; it belongs in the component file with the other flow rows. |
| `portfolixir_web/live/accounts_merge_records_live_test.exs:206` | A record without a collapse choice shows no choice line; one holding a choice shows it. | component | `portfolixir_web/live/accounts_merge_records_live_test.exs`, a MergeRecords.lines/2 table beside :454 |
| `portfolixir_web/live/accounts_merge_records_live_test.exs:335` | With no merges the section says in one sentence where a merge starts and offers no control. | component | `portfolixir_web/live/accounts_merge_records_live_test.exs`, MergeRecords.section/1 rows at :454 |
| `portfolixir_web/live/accounts_merge_records_live_test.exs:393` | Every manifest key and removal reason the three merge writers emit has a fixed label. | gate | Label coverage reads MergeRecords' functions, no page; it goes to the component file. |
| `portfolixir_web/live/accounts_merge_records_live_test.exs:454` | A cut list says it shows the newest only and says when a linked merge is not among them. | component | Already renders section/1 alone; it heads the component file's section table. |
| `portfolixir_web/live/merge_records_phrase_test.exs:51` | A security merge's result phrase counts the split it collapsed, after the merge and in its record. | component | `portfolixir_web/live/accounts_merge_records_live_test.exs`, table over MergeRecords.result_phrase/2 and Securities.MergePreview.result_message/2 |
| `portfolixir_web/live/merge_records_phrase_test.exs:117` | A merge that moved nothing reads nothing to check whatever its kind; one that moved bookings names the days. | component | `portfolixir_web/live/accounts_merge_records_live_test.exs`, MergeRecords.lines/2 table with :206 |
| `portfolixir_web/live/securities_merge_live_test.exs:666` | The preview names by name the buckets of a refused position and of a carried position. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), refusal table and settings rows |
| `portfolixir_web/live/securities_merge_live_test.exs:749` | A source named by a prediction is refused in words with the merge the other way as remedy. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), refusal table |
| `portfolixir_web/live/securities_merge_live_test.exs:807` | Two split ratios on one day are refused naming both ratios and the portfolio; the remedy is deleting one. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), refusal table |
| `portfolixir_web/live/securities_merge_live_test.exs:844` | The German two-ratios refusal says the conflict once, with a German day and never Soll. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), German row of the refusal table |
| `portfolixir_web/live/securities_merge_live_test.exs:866` | Two portfolios' differing ratios on one day are named by the merge's sides, Quelle and Ziel. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), refusal table |
| `portfolixir_web/live/securities_merge_live_test.exs:917` | A split still carrying an import hash is refused naming its day, number and remedy, with Check again. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), refusal table |
| `portfolixir_web/live/securities_merge_live_test.exs:1005` | A source's differing provider currency is listed in the master data as carried to a target without one. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), master data rows |
| `portfolixir_web/live/securities_merge_live_test.exs:1032` | A split one side lacks is refused once with day, ratio and side; the remedy names the security to book. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), refusal table |
| `portfolixir_web/live/securities_merge_live_test.exs:1067` | An identity that would stop resolving is refused, its value on a data line labelled by side, without invented remedy. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), refusal table with the reverse guards passed, English and German |
| `portfolixir_web/live/securities_merge_live_test.exs:1337` | The preview's counts say how many of the source's halvings the merge drops and why. | component | `portfolixir_web/live/securities/merge_preview_test.exs`(new), counts rows |

### News (26)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/news/fetcher_test.exs:147` | The registration's URL check refuses a private address, http and userinfo. | domain | `portfolixir/net/url_policy_test.exs` |
| `portfolixir/news/ingest_savepoint_test.exs:67` | A fetch whose answer holds a malformed link stores the rest and records a success. | domain | `portfolixir/news/parser_test.exs` |
| `portfolixir/news/ingest_test.exs:345` | An aggregator item naming one, none or several securities is stored assigned, unassigned or ambiguous. | domain | `portfolixir/news/assignment_test.exs` |
| `portfolixir/news/promotion_test.exs:166` | A title over 80 spelled characters is cut at the last word boundary that fits. | domain | `portfolixir/news/reads_width_test.exs` |
| `portfolixir/news/retention_test.exs:400` | A feed's long description is stored as an excerpt of at most 600 characters. | domain | `portfolixir/news/text_test.exs` |
| `portfolixir/news/retention_test.exs:421` | The database refuses a stored excerpt over 600 characters written past the changeset. | domain | `portfolixir/news/tables_test.exs` |
| `portfolixir_web/controllers/api_v1_news_assign_test.exs:186` | An item promoted to a research note cannot be reassigned or returned to the matcher. | domain | `portfolixir/news/assign_test.exs` |
| `portfolixir_web/controllers/api_v1_news_digest_cursor_test.exs:123` | An older cursor moves nothing back; a cursor not issued to the consumer is refused. | domain | `portfolixir/news/digest_cursor_test.exs` |
| `portfolixir_web/controllers/api_v1_news_labels_attack_test.exs:287` | Confidence takes plain ASCII decimal strings of at most 32 bytes and stores their value. | domain | `portfolixir/news/labels_test.exs`(confidence rows beside :340) |
| `portfolixir_web/controllers/api_v1_news_labels_attack_test.exs:383` | A label names only the security's current intact thesis, never a superseded or retracted one. | domain | `portfolixir/news/labels_test.exs`(beside :402) |
| `portfolixir_web/controllers/api_v1_news_labels_attack_test.exs:445` | Every name the labeller's read answers is cut at 20 characters as the companion spells it. | domain | `portfolixir/news/labels_test.exs`(Labels.unlabeled/2, a category named by combining marks) |
| `portfolixir_web/controllers/api_v1_news_labels_test.exs:233` | Every label field refuses a nested value and a wrong JSON type, naming the field. | domain | `portfolixir/news/labels_test.exs`(table at :283) |
| `portfolixir_web/controllers/api_v1_news_labels_test.exs:279` | Confidence is a decimal string from 0 to 1 with at most four places. | domain | `portfolixir/news/labels_test.exs`(confidence rows beside :340) |
| `portfolixir_web/controllers/api_v1_news_labels_test.exs:312` | Materiality, tone, event type and machine_generated outside their closed ranges are refused by field. | domain | `portfolixir/news/labels_test.exs` |
| `portfolixir_web/controllers/api_v1_news_labels_test.exs:349` | An over-long, spaced or invisible model or prompt version is refused, naming the hidden code point. | api | labels_test:340 already tables model and prompt_version; it lacks the exact code point, a tag character and a soft hyphen. |
| `portfolixir_web/controllers/api_v1_news_labels_test.exs:391` | A label naming an absent story, security, foreign note or missing clause is refused by field. | domain | `portfolixir/news/labels_test.exs`(beside :402) |
| `portfolixir_web/controllers/api_v1_news_n34_attack_test.exs:182` | An item assigned after a consumer's confirmation makes its older story new to that consumer. | api | n34_attack_test:265 pins the scope after a confirmed position; Reads.digest from that position added there completes it. The route is proven at api_v1_news_assign_test:77. |
| `portfolixir_web/controllers/api_v1_news_polish_test.exs:95` | news.get answers the newest three note ids and flags the ones left out. | domain | `portfolixir/news/reads_test.exs`(new; Reads.story/2 and Reads.item/1) |
| `portfolixir_web/controllers/api_v1_news_reads_test.exs:249` | Stories of one tick are ordered by tier, then publication, then link, and the cursor follows that order. | domain | `portfolixir/news/reads_test.exs`(new, over Reads.list/2) |
| `portfolixir_web/controllers/api_v1_news_unfiled_test.exs:118` | The scheduler's next tick files an item left without a story, entering its scope after positions already confirmed. | domain | `portfolixir/news/unfiled_test.exs`(new, not async) |
| `portfolixir_web/controllers/api_v1_news_unfiled_test.exs:168` | A later fetch of the feed files the earlier item without a story and stamps its scope entry then. | domain | `portfolixir/news/unfiled_test.exs`(new, not async) |
| `portfolixir_web/controllers/api_v1_news_unfiled_test.exs:224` | Health counts the assigned items in no story as unfiled, and none once they are filed. | domain | `portfolixir/news/unfiled_test.exs`(new, not async) |
| `portfolixir_web/controllers/api_v1_news_unfiled_test.exs:245` | A scope whose stories cannot be written is counted and logged, and every other scope is still filed. | domain | `portfolixir/news/unfiled_test.exs`(new, not async) |
| `portfolixir_web/controllers/api_v1_news_writes_test.exs:202` | A feed's class decides whether it names a security, a category or neither, and stays while it has items. | domain | `portfolixir/news/tables_test.exs`(add the ETF row); the fed feed's class goes with :694 |
| `portfolixir_web/controllers/api_v1_news_writes_test.exs:694` | A feed with stored items keeps its binding and language; without items both change, and the interval always does. | domain | `portfolixir/news/feed_write_order_test.exs`(over News.put_feed/3) |
| `portfolixir_web/controllers/api_v1_news_writes_test.exs:756` | An alias takes a null context as none and refuses blank context words and tokens without letter or digit. | domain | `portfolixir/catalog/security_news_identity_test.exs` |

### Performance (76)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/fx/non_positive_rate_test.exs:177` | A backfill leaves a zero row on a day the provider does not publish. | domain | `portfolixir/fx/non_positive_rate_test.exs` |
| `portfolixir/portfolios/performance/contribution_memo_test.exs:123` | A value stored under an earlier computation version is never served. | domain | `portfolixir/derived/derived_test.exs` |
| `portfolixir/portfolios/performance/movers_money_lens_test.exs:124` | A round figure such as 1000 is sent as 1000, not in scientific notation. | component | JSON.decimal/1, seen in test/portfolixir_web/controllers/api_v1_movers_test.exs |
| `portfolixir/portfolios/performance/movers_test.exs:883` | On 29 February the year starts from 28 February, the shorter windows from their last days. | domain | `portfolixir/portfolios/performance/movers_test.exs`, the start_on table |
| `portfolixir/portfolios/performance/sale_hindsight_test.exs:340` | A USD security's span is measured in EUR, each close at its own date's rate. | domain | `portfolixir/portfolios/performance/window_return_test.exs` |
| `portfolixir_web/controllers/api/v1/period_controller_test.exs:294` | A dashboard layout may pin a stored period by its key; a key naming no period is refused as unknown_period. | domain | `portfolixir/dashboards/layout_test.exs` |
| `portfolixir_web/controllers/api_v1_performance_test.exs:237` | A year or a from/to range chains only its own days, clamped to the history; malformed ones are refused. | domain | `portfolixir/portfolios/performance_test.exs` |
| `portfolixir_web/controllers/api_v1_view_performance_test.exs:223` | A view that includes everything and excludes nothing has the same performance as no view. | domain | `portfolixir/portfolios/performance_view_test.exs` |
| `portfolixir_web/live/navigation_test.exs:274` | Changing the view or the language on the Allocation tab stays on that tab. | page | portfolio_live_test.exs:3368 has the chips on the tab; plain Holdings is a view_switcher row, the locale half a locale_switch_address row. |
| `portfolixir_web/live/navigation_test.exs:573` | A stored session locale loses to the browser's language, while an explicit locale cookie wins over it. | domain | `portfolixir_web/plugs/locale_test.exs`(new), a table over PortfolixirWeb.Locale.call/2 |
| `portfolixir_web/live/performance_contribution_live_test.exs:433` | A position without a price is marked on its row and named with its days and reason. | component | `portfolixir_web/live/contribution_table_component_test.exs` |
| `portfolixir_web/live/performance_contribution_live_test.exs:497` | A position unpriced only at the start value's close counts one day at zero and is marked. | component | `portfolixir_web/live/contribution_table_component_test.exs` |
| `portfolixir_web/live/performance_contribution_live_test.exs:640` | A cash balance held before its first exchange rate is named in German and marked on the currency-effect line. | component | `portfolixir_web/live/contribution_table_component_test.exs` |
| `portfolixir_web/live/performance_contribution_live_test.exs:700` | A period with nothing in it shows a sentence, no table, and a scope line without a sort order. | component | `portfolixir_web/live/contribution_table_component_test.exs` |
| `portfolixir_web/live/performance_contribution_live_test.exs:987` | The badge colours its money figure by that figure's own sign, not by the return's. | component | `portfolixir_web/dashboard/widgets/performance_section_test.exs`(new), PerformanceSection.badge/1 |
| `portfolixir_web/live/performance_contribution_live_test.exs:1038` | The contribution table and its phone rows read in German, with German number formats and signs. | component | `portfolixir_web/live/contribution_table_component_test.exs` |
| `portfolixir_web/live/period_result_one_owner_test.exs:81` | The performance read answers the period's result, equal to the contribution read's total, zero for an empty scope. | api | A pure API case; it belongs in controllers/api_v1_performance_test.exs. |
| `portfolixir_web/live/portfolio_benchmark_live_test.exs:212` | At most two benchmarks are compared, and a security without a stored quote is none. | component | `portfolixir_web/dashboard/widgets/performance_section_test.exs`(new), PerformanceSection.resolve_benchmarks/1 |
| `portfolixir_web/live/portfolio_benchmark_live_test.exs:301` | A benchmark quoted only after every flow says that it covers nothing, without a blank date. | component | `portfolixir_web/dashboard/widgets/performance_section_test.exs`(new), the benchmark card |
| `portfolixir_web/live/portfolio_benchmark_live_test.exs:756` | The costs line names costs without a stored rate, and its explanation names the scope it summed. | component | `portfolixir_web/dashboard/widgets/performance_section_test.exs`(new), the benchmark card |
| `portfolixir_web/live/portfolio_benchmark_live_test.exs:966` | Applying the picker keeps the order of benchmarks already chosen and appends a new one. | domain | `portfolixir_web/plugs/benchmark_scope_test.exs`(new), the plug's selector table |
| `portfolixir_web/live/portfolio_data_quality_test.exs:301` | A holding priced only by a trade in another portfolio is valued, not reported as unpriced. | domain | `portfolixir/portfolios/valuation_unvalued_reason_test.exs` |
| `portfolixir_web/live/portfolio_data_quality_test.exs:538` | A retired holding with an old quote is not named in the stale-quote note. | component | `portfolixir_web/live/data_notes_component_test.exs`(new), a table over DataNotes.findings/1 |
| `portfolixir_web/live/portfolio_data_quality_test.exs:565` | Retired holdings leave the no-price and trade-priced notes, as they leave the securities lists those notes link to. | component | `portfolixir_web/live/data_notes_component_test.exs`(new), a table over DataNotes.findings/1 |
| `portfolixir_web/live/portfolio_live_test.exs:420` | Without counting cash the cash row reads zero, with dashes for target and drift | page | Drawing a cash row at zero with dashes needs only an allocation map; Allocation.body/1 is public. |
| `portfolixir_web/live/portfolio_live_test.exs:591` | Each slice carries name, share and value for the tooltip hook, and a native title | page | Slice name, share, value and title come from the allocation map alone; body/1 draws them without a page. |
| `portfolixir_web/live/portfolio_live_test.exs:622` | Children summing to less than their parent's target are flagged; a short plan is not | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:677` | Children that sum to their parent's target carry no warning | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:1140` | An underweight's drift carries its minus sign and the negative tone | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:1222` | A foreign cash account with a rate raises no left-out warning | domain | `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir_web/live/portfolio_live_test.exs:1443` | The sunburst carries its plan line, centre total, legend values and data table | page | Plan line, centre total, legend and data table are body/1's drawing; same component case as :591. |
| `portfolixir_web/live/portfolio_live_test.exs:1488` | Each slice carries its reveal delay | page | The reveal delay is one attribute of the slices the component case already reads. |
| `portfolixir_web/live/portfolio_live_test.exs:1876` | On the currency tree cash has no row of its own; elsewhere it has | page | allocation_test.exs:710 pins the attribution; the absent cash row is a row of the component's cash table, and :3236 keeps the tree switch. |
| `portfolixir_web/live/portfolio_live_test.exs:2060` | A planned position not yet held shows with zero actual, full drift and a buy hint | page | The engine test pins zero actual, full drift and hint; the component's row-state table draws the marker, tree and flat. |
| `portfolixir_web/live/portfolio_live_test.exs:2156` | The drift column stays pinned at the table's edge | page | The tree table's column mark is one line of the component's data-table case; the stylesheet rule stands in the gate. |
| `portfolixir_web/live/portfolio_live_test.exs:2237` | A position with a zero target and no holding is hidden | domain | `portfolixir/portfolios/allocation_test.exs` |
| `portfolixir_web/live/portfolio_live_test.exs:2278` | A position whose target went stale says so on its row | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:2330` | A planned position without a quote says why; with one, the hint names its date | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:2384` | The hint's quote date reads German on a German page | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:2433` | A plan set deeper in the tree sums into the header; its parent names no own weight | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:2509` | Not held reads as not held in this view only inside a view | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:2818` | Unassigned holdings are pointed to the page where they are assigned | page | The link beside unassigned holdings is drawn from the allocation map; no page state takes part. |
| `portfolixir_web/live/portfolio_live_test.exs:2860` | Holdings without a category are called Unassigned in chart and table | page | The word Unassigned in chart and table is the component's; same case as :2818. |
| `portfolixir_web/live/portfolio_live_test.exs:2896` | Categories without a colour get distinct palette colours | component | `portfolixir_web/portfolio/category_colors_test.exs`(new) |
| `portfolixir_web/live/portfolio_live_test.exs:3039` | The Unassigned row opens onto its positions | page | toggle_category/2 is public and pure; the opened Unassigned row is one render more, the click is wired in :2002. |
| `portfolixir_web/live/portfolio_live_test.exs:3110` | The positions list ranks by signed drift, value or category, cash last | component | `portfolixir_web/components/allocation_section_test.exs`(new) |
| `portfolixir_web/live/privacy_value_base_live_test.exs:142` | A value line opening below zero keeps its axis upright | component | `portfolixir_web/components/security_chart_test.exs` |
| `portfolixir_web/live/view_scope_test.exs:89` | Without any view the switcher says so and links to the views page. | component | `portfolixir_web/components/view_switcher_test.exs`(new) |
| `portfolixir_web/live/view_scope_test.exs:110` | The switcher's manage link reads Views without ellipsis; the group is named Active view. | component | `portfolixir_web/components/view_switcher_test.exs`(new) |
| `portfolixir_web/live/view_scope_test.exs:129` | A view excluding a holding's bucket leaves it out of the portfolio's value. | domain | `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir_web/live/view_scope_test.exs:352` | Under Everything the securities total sums the holdings of every portfolio. | domain | `portfolixir/portfolios/view_valuation_test.exs` |
| `portfolixir_web/live/view_scope_test.exs:614` | Each view chip's accessible name is the view's name. | component | `portfolixir_web/components/view_switcher_test.exs`(new) |
| `portfolixir_web/live/wealth_axis_start_live_test.exs:495` | At From 0 the area under the line closes at 0, not at the floor. | component | `portfolixir_web/components/security_chart_axis_break_test.exs` |
| `portfolixir_web/live/wealth_phone_twins_test.exs:302` | Securities of one name are told apart even where their depots read the same. | domain | `portfolixir_web/security_names_test.exs` |
| `portfolixir_web/live/wealth_phone_twins_test.exs:354` | A no-break space in a name still makes it the twin of the plain name. | domain | `portfolixir_web/security_names_test.exs` |
| `portfolixir_web/live/wealth_phone_twins_test.exs:460` | Same-named positions carry their identifier in the contribution table and its phone rows. | page | The table computes twin tags itself; :172's mount keeps one page line for the engine's WKN, the API's absent key goes to the API test. |
| `portfolixir_web/live/wealth_phone_twins_test.exs:507` | A shown contribution keeps its identifier when its namesake is among the hidden rows. | component | Tags are set before the ten-row cut inside ContributionTable; eleven synthetic rows show it without a page. |
| `portfolixir_web/live/wealth_polish_pass_test.exs:148` | A cash dip shallower than one step still gets a labelled tick below zero. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:691` | In the privacy mode the stack keeps its shape and its ticks read in percent of the first day's total. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:762` | In the privacy mode the legend's share stays the net share, above 100 % and negative included. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:795` | In the privacy mode a band that changes sign is drawn exactly as without the mode. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:828` | Where the first day's total is not positive, the masked axis indexes to the first positive day and says so. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:869` | Where no day's total is positive, the masked axis draws no labels and the info tip says why. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:902` | The sort control and the legend's change column say Change in English, Veränderung and Veränd. in German. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:928` | Other is drawn last and listed first whatever the sort, and the method says it sits on top. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:1355` | The legend's head reads Subcategory only under a category filter that has sub-categories, in both series and languages. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:1467` | A band that changes sign lies next to the zero line, its negative part separate, and no two bands cross. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:1520` | The stack's axis reads equal round steps with 0 on the zero line, in money and in percent. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:1561` | One basis line names content, window and computation time, the filter if any; the method sits behind the info tip. | component | `portfolixir_web/components/stacked_chart_parts_test.exs` |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:1948` | The TTWROR lines carry one basis line, the method behind the info tip, and German names for the bold line. | component | `portfolixir_web/components/stacked_chart_lines_test.exs`(new) |
| `portfolixir_web/live/wealth_stacked_chart_live_test.exs:2030` | The privacy mode leaves the TTWROR lines, dots, axis and percentages exactly as they are. | component | `portfolixir_web/components/stacked_chart_lines_test.exs`(new) |
| `portfolixir_web/plugs/plain_http_preference_origin_test.exs:104` | On plain HTTP off loopback, an unlabelled request without a Referer is not remembered. | domain | `portfolixir_web/fetch_site_test.exs`(new) |
| `portfolixir_web/plugs/plain_http_preference_origin_test.exs:113` | A Referer that only resembles the instance's scheme, host and port counts as foreign. | domain | `portfolixir_web/fetch_site_test.exs`(new) |
| `portfolixir_web/plugs/plain_http_preference_origin_test.exs:200` | An unlabelled request on plain HTTP is remembered when its Referer is the instance's own origin. | domain | `portfolixir_web/fetch_site_test.exs`(new) |
| `portfolixir_web/plugs/server_written_preferences_test.exs:144` | A preference cookie name sent twice is read as no choice rather than resolved to the first. | domain | `portfolixir_web/preference_cookie_test.exs`(new) |
| `portfolixir_web/plugs/server_written_preferences_test.exs:165` | Over HTTPS a preference is written and read only under the __Host- name, Secure, host-only and Path=/. | domain | `portfolixir_web/preference_cookie_test.exs`(new) |

### Platform (94)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/seeded_upgrade/held_retired_hash_test.exs:87` | The upgrade logs no held-and-retired warning when no hash is both. | domain | `portfolixir/lifecycle/import_hash_kind_check_test.exs` |
| `portfolixir_web/controllers/api/v1/merged_away_reads_test.exs:166` | A merged-away id whose survivor has no quote, and an unknown id, are refused without a survivor named. | domain | `portfolixir/catalog/benchmark_security_test.exs` |
| `portfolixir_web/controllers/api/v1/merged_away_reads_test.exs:186` | A merged-away benchmark id whose survivor was deleted is refused without a survivor named. | domain | `portfolixir/catalog/benchmark_security_test.exs` |
| `portfolixir_web/controllers/api/v1/period_result_unpriced_position_test.exs:24` | An unpriced holding's first price enters the period's result, and the performance basis says so. | domain | `portfolixir/portfolios/performance_test.exs` |
| `portfolixir_web/controllers/api/v1/stored_name_messages_test.exs:221` | No sentence of the bands basis carries a stored category or classification name; each is named by id. | domain | `portfolixir/portfolios/performance/bands_test.exs` |
| `portfolixir_web/controllers/api_v1_bands_test.exs:312` | category_id filters every level to one category or the unclassified remainder, summing to its band. | domain | `portfolixir/portfolios/performance/bands_test.exs` |
| `portfolixir_web/controllers/api_v1_benchmark_test.exs:239` | An unflagged held fund is a benchmark, and the basis names its standing: flagged, held, unheld or none. | domain | `portfolixir/portfolios/performance/benchmark_test.exs` |
| `portfolixir_web/controllers/api_v1_buckets_test.exs:33` | A stored view set that breaks the exclusive rule does not block deleting a tag bucket. | domain | `portfolixir/buckets/view_definition_journal_test.exs` |
| `portfolixir_web/controllers/api_v1_buckets_test.exs:125` | A bucket's dimension is tag or scope, set at creation and never changed afterwards. | domain | `portfolixir/buckets_test.exs` |
| `portfolixir_web/controllers/api_v1_cashflow_facets_test.exs:195` | A deposit booked in another currency than its account's is read in the account's currency. | domain | `portfolixir/portfolios/external_flows_test.exs` |
| `portfolixir_web/controllers/api_v1_cashflow_facets_test.exs:283` | A month's cost total is fees plus taxes, converted, refunds negative, unconvertible costs left out. | domain | `portfolixir/portfolios/costs_test.exs` |
| `portfolixir_web/controllers/api_v1_category_results_test.exs:440` | A security held in EUR and USD portfolios is excluded whole, with both native costs. | domain | `portfolixir/portfolios/category_result_test.exs` |
| `portfolixir_web/controllers/api_v1_category_results_test.exs:614` | A member without a quote is valued at its last trade price, equal to valuation and holdings. | domain | `portfolixir/portfolios/category_result_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_trades_test.exs:110` | A cross-currency closed trade reads in its price currency, fees converted at the trade's own rate. | domain | `portfolixir/ledger/closed_trade_currency_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_trades_test.exs:154` | A cross-currency trade's realized base result equals the cash the round trip moved. | domain | `portfolixir/ledger/closed_trade_currency_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_trades_test.exs:241` | A form-booked lot closed by an imported sale enters at its settlement leg. | domain | `portfolixir/ledger/closed_trade_currency_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_trades_test.exs:311` | When the rate moved between buy and sale, the realized base result is the cash moved. | domain | `portfolixir/ledger/closed_trade_currency_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_trades_test.exs:506` | A lot or sale priced in a third currency makes the closed trade unavailable and named. | domain | `portfolixir/ledger/closed_trade_currency_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_trades_test.exs:597` | A cross-currency trade's fees and taxes are read in its cash account's currency. | domain | `portfolixir/portfolios/costs_test.exs` |
| `portfolixir_web/controllers/api_v1_cross_currency_transfer_test.exs:46` | A cash transfer between accounts of two currencies is refused on the sending account and not stored. | domain | `portfolixir/ledger/cross_currency_transfer_test.exs` |
| `portfolixir_web/controllers/api_v1_dated_ahead_test.exs:32` | A deposit dated ahead counts in neither the valuation total nor the performance end value. | domain | `portfolixir/ledger/dated_ahead_test.exs` |
| `portfolixir_web/controllers/api_v1_delta_paging_test.exs:376` | A malformed page cursor is a 422 on since. | api | Malformed cursors are values of SinceParam's parser, as delta_reads:569's year is; one parser table beside api_v1_delta_cursor_test.exs:91. |
| `portfolixir_web/controllers/api_v1_delta_reads_test.exs:432` | A target row counts as changed when its plan changed, so activating a plan delivers its rows. | domain | `portfolixir/portfolios/targets_test.exs` |
| `portfolixir_web/controllers/api_v1_delta_reads_test.exs:559` | The documentation says change reads are pull only and that push delivery stays gated. | gate | `portfolixir/docs_test.exs` |
| `portfolixir_web/controllers/api_v1_delta_reads_test.exs:569` | A malformed since value is refused by the parser in every malformed form. | domain | SinceParam cases beside test/portfolixir_web/controllers/api_v1_delta_cursor_test.exs:91 |
| `portfolixir_web/controllers/api_v1_free_text_caps_test.exs:100` | A free-text value one character past its cap is refused on every append-only record; one at the cap passes. | domain | `portfolixir/input/text_sweep_test.exs` |
| `portfolixir_web/controllers/api_v1_free_text_caps_test.exs:129` | The database refuses an over-cap free text that bypasses the changeset. | gate | `portfolixir/knowledge/free_text_legacy_test.exs` |
| `portfolixir_web/controllers/api_v1_free_text_caps_test.exs:186` | Every other free-text column has a cap, and a security's merged attributes have a size bound. | domain | `portfolixir/input/text_sweep_test.exs`; attributes size in test/portfolixir/catalog_test.exs |
| `portfolixir_web/controllers/api_v1_future_dates_test.exs:32` | A research-log entry dated after today is refused on as_of. | domain | `portfolixir/knowledge/future_dates_test.exs` |
| `portfolixir_web/controllers/api_v1_future_dates_test.exs:61` | An event's checked_at past tomorrow is refused on create and on update. | domain | `portfolixir/knowledge/future_dates_test.exs` |
| `portfolixir_web/controllers/api_v1_identifier_shape_test.exs:40` | An ISIN change to a wrong check digit or a lookalike letter is refused and writes nothing. | domain | `portfolixir/catalog/identifier_aliases_test.exs` |
| `portfolixir_web/controllers/api_v1_identifier_shape_test.exs:59` | A changed ISIN, WKN or ticker of the wrong shape is refused; the stored value resent is not. | domain | `portfolixir/catalog_test.exs` |
| `portfolixir_web/controllers/api_v1_invisible_text_test.exs:109` | A text field carrying an invisible character is refused naming the field and the character. | domain | `portfolixir/input/text_sweep_test.exs` |
| `portfolixir_web/controllers/api_v1_isin_change_test.exs:72` | An ISIN change to the same ISIN is refused. | domain | `portfolixir/catalog/identifier_aliases_test.exs` |
| `portfolixir_web/controllers/api_v1_ledger_amount_bounds_test.exs:93` | A positive booking amount or quantity that rounds to zero is refused on its field. | domain | `portfolixir/input/bounded_decimal_sweep_test.exs` |
| `portfolixir_web/controllers/api_v1_ledger_amount_bounds_test.exs:123` | A booking amount past its column's precision is refused naming its field, on create and update. | domain | `portfolixir/input/bounded_decimal_sweep_test.exs` |
| `portfolixir_web/controllers/api_v1_ledger_data_quality_test.exs:258` | A one-currency trade whose stored cash misses its figures is listed even when it carries a settlement amount. | domain | `portfolixir/ledger/ledger_data_quality_reads_test.exs` |
| `portfolixir_web/controllers/api_v1_movers_test.exs:273` | The contribution ranking's basis states its own figure and gaps, claiming nothing its shape contradicts. | domain | `portfolixir/portfolios/performance/movers_test.exs` |
| `portfolixir_web/controllers/api_v1_notes_test.exs:319` | A source link longer than 2048 characters is refused by field; a shorter one is stored. | domain | `portfolixir/knowledge_test.exs` |
| `portfolixir_web/controllers/api_v1_notes_test.exs:367` | A source link's length is counted in code points, not graphemes. | domain | `portfolixir/knowledge_test.exs` |
| `portfolixir_web/controllers/api_v1_plans_and_snapshots_test.exs:169` | Deleting the row that stores a view's cash target is refused as not found. | domain | `portfolixir/portfolios/plan_versions_test.exs` |
| `portfolixir_web/controllers/api_v1_plans_and_snapshots_test.exs:177` | Duplicating the cash-target row is refused and stores no copy. | domain | `portfolixir/portfolios/plan_versions_test.exs` |
| `portfolixir_web/controllers/api_v1_plans_and_snapshots_test.exs:187` | Activating or renaming the cash-target row is refused and leaves the row unchanged. | domain | `portfolixir/portfolios/plan_versions_test.exs` |
| `portfolixir_web/controllers/api_v1_polish_pass_test.exs:42` | Unreviewed positions tied on last entry and name come in id order, under any limit. | domain | `portfolixir/knowledge_test.exs` |
| `portfolixir_web/controllers/api_v1_polish_pass_test.exs:83` | A security stores one quote per date, and manual stretches come ascending by first date. | domain | `portfolixir/catalog/quotes_manual_summary_test.exs` |
| `portfolixir_web/controllers/api_v1_polish_pass_test.exs:127` | A benchmark rate finer than the engine's scale is refused; others are echoed in one short spelling. | domain | `portfolixir/portfolios/performance/benchmark_test.exs` |
| `portfolixir_web/controllers/api_v1_polish_pass_test.exs:230` | Both API references state the row cap the reconcile endpoint enforces. | gate | It states what the reference pages say about the row cap; that is docs_api_and_mcp_test's subject, compared with the cap itself, not with source text. |
| `portfolixir_web/controllers/api_v1_price_on_day_test.exs:35` | Valuation and performance state one value today for a position traded after its last close. | domain | `portfolixir/ledger/price_on_day_test.exs` |
| `portfolixir_web/controllers/api_v1_provenance_test.exs:109` | An attributes update merges, null removes a key, and logo bookkeeping cannot be written. | domain | `portfolixir/catalog_test.exs` |
| `portfolixir_web/controllers/api_v1_provenance_test.exs:146` | Attributes set to null keep the logo bookkeeping. | domain | `portfolixir/catalog_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:129` | A cross-currency sell with only a rate is refused naming the cash it would book. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:145` | A security amount beside the rate does not replace the missing settled cash. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:159` | Clearing both amounts of a stored cross-currency trade with null is refused. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:174` | Clearing both amounts of a stored cross-currency trade with empty strings is refused. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:187` | The read-only check lists a stored rate-only trade with booked cash, implied cash and difference. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:299` | Changing a rate-only trade's currency away from its account's is refused. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:311` | Moving a rate-only trade to an account of another currency is refused. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:321` | Changing the depot of a stored rate-only cross-currency trade is refused. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:331` | A trade that carries its amounts passes depot, account and currency changes. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_rate_only_trade_refusal_test.exs:353` | A buy with a settlement that misses its figures and no cash is refused naming both amounts. | domain | `portfolixir/ledger/settlement_guard_test.exs` |
| `portfolixir_web/controllers/api_v1_risk_top_n_test.exs:62` | Top-N is capped and echoed, and the correlation matrix covers a fixed number of leading names. | domain | `portfolixir/portfolios/risk_test.exs` |
| `portfolixir_web/controllers/api_v1_split_pooled_lots_test.exs:94` | One split event's rows scale each open lot once. | domain | `portfolixir/ledger/trade_matcher_test.exs` |
| `portfolixir_web/controllers/api_v1_split_pooled_lots_test.exs:111` | After a cross-portfolio sale and a split, the open lot equals the shares held at their cost. | domain | `portfolixir/ledger_trades_test.exs` |
| `portfolixir_web/controllers/api_v1_split_pooled_lots_test.exs:128` | A sale after the split closes the other portfolio's scaled lot for the booked gain. | domain | `portfolixir/ledger/trade_matcher_test.exs` |
| `portfolixir_web/controllers/api_v1_split_pooled_lots_test.exs:151` | Realized gains over a split pooled queue equal the cash the bookings moved. | domain | `portfolixir/portfolios/realized_gains_test.exs` |
| `portfolixir_web/controllers/api_v1_split_pooled_lots_test.exs:167` | The sell preview covers the split shares held across portfolios without a shortfall. | domain | `portfolixir/ledger/sell_consumption_preview_test.exs` |
| `portfolixir_web/controllers/api_v1_split_row_test.exs:49` | A stored split's date and ratio cannot change; its note can. | domain | `portfolixir/ledger/split_row_update_test.exs` |
| `portfolixir_web/controllers/api_v1_splits_test.exs:302` | Split ratio parts beyond the integer column are refused as an invalid ratio. | domain | `portfolixir/ledger/splits_test.exs` |
| `portfolixir_web/controllers/api_v1_splits_test.exs:361` | A preview marks rows nobody held at the date unbookable and warns. | domain | `portfolixir/ledger/splits_test.exs` |
| `portfolixir_web/controllers/api_v1_stated_cash_test.exs:175` | A cash stated alone is checked against the stored figures. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/controllers/api_v1_stated_cash_test.exs:204` | A stored cash cannot be cleared with null or blank. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/controllers/api_v1_stated_cash_test.exs:222` | A sell's edit states its cash net of fees and taxes. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/controllers/api_v1_stated_cash_test.exs:277` | A settlement amount does not exempt a one-currency trade from stating matching cash. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/controllers/api_v1_stated_cash_test.exs:323` | A cross-currency trade with its legs takes a price edit without stating cash. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/controllers/api_v1_stated_cash_test.exs:358` | A legless cross-currency trade is checked in its stored currency, whatever the exchange rate. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/controllers/api_v1_stated_cash_test.exs:455` | An update that makes a cross-currency trade one-currency must carry cash matching its figures. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/controllers/api_v1_test.exs:479` | A new trade priced in a third currency is refused; a stored one still takes a note. | domain | `portfolixir/ledger/cross_currency_settlement_test.exs` |
| `portfolixir_web/controllers/api_v1_text_bounds_test.exs:201` | A security's attributes refuse unstorable keys or values at any depth and keep tabs and line breaks. | domain | `portfolixir/input/text_test.exs` |
| `portfolixir_web/controllers/api_v1_text_bounds_test.exs:254` | An ISIN change refuses a new ISIN of wrong length or shape and an over-long note. | domain | Its host identifier_shape:40 itself moves to identifier_aliases_test; the shapes and the over-long note go there with it. |
| `portfolixir_web/controllers/api_v1_total_valuation_test.exs:120` | A view that narrows nothing totals the same as the read without a view. | domain | `portfolixir/portfolios/view_valuation_test.exs` |
| `portfolixir_web/controllers/api_v1_trade_returns_test.exs:215` | A foreign-currency trade is annualized over its own currency, never the converted amounts, on both reads. | domain | `portfolixir/ledger/closed_trade_currency_test.exs` |
| `portfolixir_web/controllers/api_v1_unvalued_cash_count_test.exs:127` | The unvalued cash count covers only the accounts in the view's scope. | domain | `portfolixir/portfolios/valuation_test.exs` |
| `portfolixir_web/controllers/api_v1_version_test.exs:65` | The version read calls no HTTP client or socket and starts no process but the registered git read | gate | `invariants/scope_b2_outbound_chokepoint_test.exs` |
| `portfolixir_web/dev_endpoint_configuration_test.exs:106` | Without SECRET_KEY_BASE a key is generated once per checkout, stable, private to its owner | domain | `portfolixir/runtime_config_test.exs` |
| `portfolixir_web/dev_endpoint_configuration_test.exs:130` | A stored development key that is too short is refused, naming the file and the variable | domain | `portfolixir/runtime_config_test.exs` |
| `portfolixir_web/live/sale_hindsight_live_test.exs:809` | A fixed rate with one trailing percent sign is read as its number; other text stays refused | domain | `portfolixir_web/decimal_input_test.exs` |
| `portfolixir_web/log_control_bytes_test.exs:87` | Control characters in a log entry are written as visible escapes; line feeds and tabs stay | domain | `portfolixir/log_escape_test.exs`(new) |
| `portfolixir_web/log_control_bytes_test.exs:107` | C1 controls and Unicode line separators are escaped; other text above ASCII stays | domain | `portfolixir/log_escape_test.exs`(new) |
| `portfolixir_web/log_control_bytes_test.exs:130` | Bytes that are no UTF-8 are escaped singly, so an entry is always printable text | domain | `portfolixir/log_escape_test.exs`(new) |
| `portfolixir_web/plugs/trusted_proxy_catch_all_test.exs:226` | When every forwarded hop is itself trusted, or none can be read, the source stays the connecting peer. | domain | `portfolixir_web/plugs/trusted_proxy_test.exs` |
| `portfolixir_web/ui_auth_test.exs:94` | After login only a relative path on this instance is returned to; anything else becomes the home page. | domain | table over UiAuth.safe_return_path/1 in test/portfolixir_web/ui_auth_test.exs |
| `portfolixir_web/ui_auth_test.exs:306` | A session flagged and stamped but without a password binding counts as logged out. | domain | table over UiAuth.authenticated?/1 in test/portfolixir_web/ui_auth_test.exs |
| `portfolixir_web/ui_auth_test.exs:370` | The server refuses a session older than the lifetime and accepts a fresh one. | domain | table over UiAuth.authenticated?/1 in test/portfolixir_web/ui_auth_test.exs |
| `portfolixir_web/ui_auth_test.exs:381` | A session without a timestamp is refused. | domain | table over UiAuth.authenticated?/1 in test/portfolixir_web/ui_auth_test.exs |

### Risk policy (29)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/catalog/security_cycles_test.exs:516` | A window with no close within 7 days up to its halving is left out with its reason. | domain | `portfolixir/engines/cycles_test.exs` |
| `portfolixir/chains/esplora_attack_forged_tip_test.exs:291` | An honest first run confirms the four halvings the registry knows. | domain | `portfolixir/chains/reader_test.exs` |
| `portfolixir/chains/esplora_attack_own_url_test.exs:84` | Every spelling of a private, loopback or unspecified address is refused as the own URL. | domain | `portfolixir/net/url_policy_test.exs` |
| `portfolixir/chains/esplora_attack_own_url_test.exs:95` | A name resolving to loopback is refused, whatever its spelling. | domain | `portfolixir/net/url_policy_test.exs` |
| `portfolixir/chains/esplora_attack_own_url_test.exs:137` | An own URL with userinfo, another scheme, or a query or fragment, even empty, is refused. | domain | `portfolixir/chains/esplora_test.exs` |
| `portfolixir/chains/reader_own_url_test.exs:99` | Halvings from a public source link to its base and block hash. | domain | `portfolixir/chains/reader_test.exs` |
| `portfolixir/crashes/rankings_test.exs:749` | A 3:1 split inside the window leaves an exact -10 % return exact, so it ties. | domain | `portfolixir/portfolios/performance/window_return_test.exs` |
| `portfolixir_web/controllers/api/v1/policy_rule_version_hints_test.exs:107` | A new rule version closes the one in force and deletes later scheduled ones; the MCP tool is hinted destructive. | domain | `portfolixir/portfolios/policy_rules_test.exs` |
| `portfolixir_web/controllers/api/v1/prediction_controller_test.exs:232` | Any security with a stored quote, flagged or not, is a prediction's benchmark; one without is refused. | domain | `portfolixir/predictions_test.exs` |
| `portfolixir_web/controllers/api_v1_chains_test.exs:154` | The refresh wait counts from the stored last try, so three minutes later about seven minutes remain. | domain | `portfolixir/chains/chains_test.exs` |
| `portfolixir_web/controllers/api_v1_finite_decimals_test.exs:39` | A min_drift that is not a finite number is refused, on the allocation and the position-target read. | domain | a table for DriftParam.parse/1 (new test/portfolixir_web/controllers/api/v1/drift_param_test.exs) |
| `portfolixir_web/controllers/api_v1_risk_test.exs:454` | A maximum drawdown of exactly 0 carries no peak, trough or recovery date, and the basis says so. | domain | `portfolixir/portfolios/risk_metrics_test.exs` |
| `portfolixir_web/live/dashboard_risk_widgets_test.exs:163` | The six risk sections are registered with their sizes, titles, scope and source routes, and the catalogue lists them. | domain | `portfolixir/dashboards/widgets_test.exs` |
| `portfolixir_web/live/dashboard_risk_widgets_test.exs:360` | The lens widgets name the moderate band, the warn line, and refused metrics with observations had and needed. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), rendering the RiskLens widgets with a risk map handed in |
| `portfolixir_web/live/dashboard_risk_widgets_test.exs:451` | Key figures at M says the risk-adjusted return is undefined when volatility is 0, not that data is missing. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), a row of the M's metric states |
| `portfolixir_web/live/dashboard_risk_widgets_test.exs:490` | Key figures at M names the observations a refused drawdown had and needed beside the volatility's. | component | `portfolixir_web/dashboard/widgets/risk_lens_test.exs`(new), a row of the M's metric states |
| `portfolixir_web/live/dashboard_risk_widgets_test.exs:839` | The starter Risiko lists the six risk sections in the tab's order, each a row, and is stored once. | domain | `portfolixir/dashboards/holdings_starter_test.exs`, as a row of a table over the section starters |
| `portfolixir_web/live/risk_crashes_live_test.exs:326` | Rebounders show days back or not yet, and whether the recovery span is complete or provisional. | component | `portfolixir_web/live/risk/crash_section_test.exs`(new), rendering CrashSection with its params |
| `portfolixir_web/live/risk_crashes_live_test.exs:407` | The basis line says what was measured, against what and over which securities, in at most 25 words. | component | `portfolixir_web/live/risk/crash_section_test.exs`(new), a table over list, span, universe and locale |
| `portfolixir_web/live/risk_crashes_live_test.exs:772` | The privacy mode changes nothing in the Crashes section, since it shows no amount. | component | `portfolixir_web/live/risk/crash_section_test.exs`(new), rendered with the privacy mode off and on |
| `portfolixir_web/live/risk_crashes_live_test.exs:794` | The section's controls, lists and basis read in German on a German page. | component | `portfolixir_web/live/risk/crash_section_test.exs`(new) |
| `portfolixir_web/live/risk_crashes_live_test.exs:1053` | Every crash window is also a phone row with its name, dates, decline, recovery and actions. | component | `portfolixir_web/live/risk/crash_section_test.exs`(new) |
| `portfolixir_web/live/risk_crashes_live_test.exs:1100` | Names without a window stand under their reason: closes changed, or another crash benchmark chosen. | component | `portfolixir_web/live/risk/crash_section_test.exs`(new), both locales as rows |
| `portfolixir_web/live/security_cycle_chart_test.exs:185` | The chain health line names by hand, never read, current, fallback, stale and refused sources in words. | component | `portfolixir_web/components/cycle_chart_test.exs`(new), a table over CycleChart.health/1 with a fixed now |
| `portfolixir_web/live/security_cycle_design_test.exs:147` | Cycle labels anchor inward at the plot's edges, clear their markers and never cover each other when aligned. | component | `portfolixir_web/components/cycle_chart_test.exs`(new), rendering SecurityChart and CycleChart.aligned/1 with the cycles payload |
| `portfolixir_web/live/security_cycle_design_test.exs:224` | The estimated halving's label stays inside the plot and covers no other cycle label. | component | `portfolixir_web/components/cycle_chart_test.exs`(new), rendering SecurityChart with axis dates handed in |
| `portfolixir_web/live/security_halving_chain_form_test.exs:341` | A next-halving window whose two ends are one day reads as that day, in the form and chart. | component | `portfolixir_web/live/securities/security_form_dialog_edit_test.exs`(form count) and test/portfolixir_web/components/cycle_chart_test.exs (new, chart label) |
| `portfolixir_web/live_crash_report_test.exs:154` | Handler arguments are withheld from the stack also when the last message was no page event. | domain | the filter table at test/portfolixir_web/live_crash_report_test.exs:208 |
| `portfolixir_web/live_crash_report_test.exs:173` | A failed match in an event handler is logged as MatchError without the value it failed on. | domain | the filter table at test/portfolixir_web/live_crash_report_test.exs:208 |

### Securities (65)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/catalog/logo_lookup_test.exs:483` | A search result whose description is no company's is not used. | domain | `portfolixir/catalog/logo_lookup/wikipedia_test.exs` |
| `portfolixir/catalog/logo_lookup_test.exs:791` | A search result titled with the initials of the company's name is accepted. | domain | `portfolixir/catalog/logo_lookup/wikipedia_test.exs` |
| `portfolixir/catalog/quotes_split_adjustment_test.exs:126` | Provider-synced closes get no split factor because the provider already adjusted them. | domain | `portfolixir/catalog/quote_adjustment_test.exs` |
| `portfolixir/catalog/quotes_split_adjustment_test.exs:138` | In a mixed series each close is adjusted by its own source's basis. | domain | `portfolixir/catalog/quote_adjustment_test.exs` |
| `portfolixir/catalog/quotes_split_adjustment_test.exs:156` | Several later splits compound exactly, and a reverse split multiplies earlier closes up. | domain | `portfolixir/catalog/quote_adjustment_test.exs` |
| `portfolixir/catalog/security_metrics_test.exs:109` | A security without quotes answers every metric as insufficient data instead of failing. | domain | `portfolixir/engines/price_metrics_test.exs` |
| `portfolixir/catalog/security_metrics_test.exs:129` | Closes dated after the asked day are not read. | domain | `portfolixir/engines/price_metrics_test.exs` |
| `portfolixir/catalog_test.exs:305` | holding_status lists held securities, those not held, or all. | domain | `portfolixir/ledger/held_securities_test.exs` |
| `portfolixir_web/controllers/api/v1/provider_currency_attack_controller_test.exs:34` | A create or update never sets or clears the provider currency from the caller's attributes. | domain | domain test/portfolixir/catalog/provider_currency_attack_test.exs |
| `portfolixir_web/controllers/api/v1/security_event_controller_test.exs:204` | A security carrying events cannot be deleted until its events are gone. | domain | domain test/portfolixir/lifecycle/delete_test.exs |
| `portfolixir_web/controllers/api/v1/security_event_controller_test.exs:262` | An event's source link may be 2,048 characters long and no longer. | domain | domain test/portfolixir/knowledge/security_event_test.exs |
| `portfolixir_web/controllers/api_v1_data_quality_test.exs:107` | two_scales holds the bonds the scale guard flags, in either direction. | domain | domain test/portfolixir/catalog/data_quality_test.exs |
| `portfolixir_web/controllers/api_v1_data_quality_test.exs:349` | A paged missing_logo set leaves retired securities out before it cuts the page. | domain | domain test/portfolixir/catalog/data_quality_test.exs |
| `portfolixir_web/controllers/api_v1_data_quality_test.exs:445` | A paged data-quality set applies its rule before it cuts the page. | domain | domain test/portfolixir/catalog/data_quality_test.exs |
| `portfolixir_web/controllers/api_v1_numeric_column_bounds_test.exs:42` | A close that rounds to zero at its column's scale is refused; a finer one is rounded half up. | domain | domain test/portfolixir/catalog/provider_data_bounds_test.exs |
| `portfolixir_web/controllers/api_v1_numeric_column_bounds_test.exs:66` | An amount past its column's precision is a field error on every numeric writer. | domain | domain test/portfolixir/input/bounded_decimal_sweep_test.exs |
| `portfolixir_web/controllers/api_v1_quote_provenance_test.exs:165` | A tax statement snapshot's source is never taken from the caller's attributes. | domain | domain test/portfolixir/tax/statement_snapshots_test.exs |
| `portfolixir_web/controllers/api_v1_securities_sort_paging_test.exs:38` | Every securities sort breaks ties by ascending id, so an offset walk neither skips nor repeats. | domain | domain test/portfolixir/catalog_test.exs |
| `portfolixir_web/controllers/api_v1_security_bond_test.exs:313` | A bond quoted near 1 beside bookings near 100 is named as two scales, classed or not. | domain | domain test/portfolixir/portfolios/bonds_test.exs |
| `portfolixir_web/controllers/api_v1_valuation_stale_quote_test.exs:66` | A retired holding's stale quote is neither counted nor taken as the newest quote date. | domain | domain test/portfolixir/portfolios/valuation_stale_quote_test.exs |
| `portfolixir_web/controllers/api_v1_valuation_stale_quote_test.exs:97` | The newest quote date is the latest price date among the valued holdings. | domain | domain test/portfolixir/portfolios/valuation_stale_quote_test.exs |
| `portfolixir_web/live/bond_master_data_live_test.exs:568` | The bonds a two-scales note names are separated by one space, each link ending at the name. | component | Renders the component already; belongs beside :603 in the data notes component file. |
| `portfolixir_web/live/bond_master_data_live_test.exs:603` | Both two-scales notes read in English, and the reverse note badges a bond without a class. | component | component test/portfolixir_web/live/dashboard/widgets/data_notes_test.exs (new) |
| `portfolixir_web/live/cross_currency_round_trip_live_test.exs:73` | A dollar trade settled in euros reads 188.75 USD realised, and 151.00 EUR, the cash it moved. | domain | domain test/portfolixir/ledger/closed_trade_currency_test.exs |
| `portfolixir_web/live/dialog_field_errors_de_test.exs:202` | The currency freeze names what references the security, in singular and plural. | component | component test/portfolixir_web/reference_counts_test.exs |
| `portfolixir_web/live/displayed_dates_live_test.exs:355` | The changed-since note names a day in the page's form and a full instant as given. | component | component test/portfolixir_web/components/changed_since_test.exs (new) |
| `portfolixir_web/live/lifecycle_freeze_live_test.exs:181` | A booked account's liquidity role stays editable. | domain | domain test/portfolixir/lifecycle/freeze_test.exs |
| `portfolixir_web/live/merged_away_redirect_live_test.exs:74` | A merge chain that ends at a deleted survivor names no survivor. | domain | `portfolixir/lifecycle/security_merge_chain_test.exs` |
| `portfolixir_web/live/merged_away_redirect_params_test.exs:109` | A map-shaped parameter is dropped from the parameters a redirect carries. | domain | `portfolixir_web/live_param_test.exs` |
| `portfolixir_web/live/quote_freshness_live_test.exs:124` | The stale marker reads German with a German date under the German locale. | component | new case for AppShell.quote_stale/1 in test/portfolixir_web/components/quote_stale_test.exs |
| `portfolixir_web/live/raw_slug_labels_live_test.exs:20` | A balance snapshot reads as a word, never as its stored kind. | component | `portfolixir_web/transaction_kind_label_test.exs` |
| `portfolixir_web/live/securities_classification_columns_test.exs:140` | A built-in tree derives a security's category on each level from its master data. | domain | `portfolixir/classifications_test.exs` |
| `portfolixir_web/live/securities_context_menu_test.exs:257` | Deleting a security removes its category assignment with a journal entry of its own. | domain | `portfolixir/lifecycle/delete_test.exs` |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:94` | A split booked in several portfolios divides the average cost once per event. | domain | `portfolixir/ledger/average_cost_series_test.exs` |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:215` | The average-cost series over two depots ends at the holdings' average cost. | domain | `portfolixir/ledger/average_cost_series_test.exs` |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:240` | The cost-basis line has a gap while nothing is held. | domain | new table over an extracted cost_basis_stretches/3, test/portfolixir_web/live/securities/cost_basis_line_test.exs |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:300` | The cost-basis line steps on the day a booking changes the average cost. | domain | new table over an extracted cost_basis_stretches/3, test/portfolixir_web/live/securities/cost_basis_line_test.exs |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:360` | The cost-basis line spans the whole range when the buy lies before it. | domain | new table over an extracted cost_basis_stretches/3, test/portfolixir_web/live/securities/cost_basis_line_test.exs |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:381` | A holding period that closed inside the range keeps its in-range part of the line. | domain | new table over an extracted cost_basis_stretches/3, test/portfolixir_web/live/securities/cost_basis_line_test.exs |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:413` | A holding period that closed before the range draws no line. | domain | new table over an extracted cost_basis_stretches/3, test/portfolixir_web/live/securities/cost_basis_line_test.exs |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:448` | A booking on the range's first quote day starts the line on that day. | domain | new table over an extracted cost_basis_stretches/3, test/portfolixir_web/live/securities/cost_basis_line_test.exs |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:481` | A dividend paid while nothing is held does not join two holding periods. | domain | new table over an extracted cost_basis_stretches/3, test/portfolixir_web/live/securities/cost_basis_line_test.exs |
| `portfolixir_web/live/securities_cost_basis_overlay_test.exs:525` | Without a quote no cost-basis line is drawn. | domain | new table over an extracted cost_basis_stretches/3, test/portfolixir_web/live/securities/cost_basis_line_test.exs |
| `portfolixir_web/live/securities_delete_refusal_test.exs:168` | The delete confirmation and Cannot delete read in German. | component | `portfolixir_web/live/securities_delete_refusal_test.exs`, the render_component table at line 205 |
| `portfolixir_web/live/securities_live_test.exs:2277` | A booking's price on the Transactions tab takes the page locale's separators. | component | `portfolixir_web/format_test.exs` |
| `portfolixir_web/live/securities_live_test.exs:2307` | A holding's value on the Holdings tab takes the page locale's separators. | component | `portfolixir_web/format_test.exs` |
| `portfolixir_web/live/securities_live_test.exs:2342` | The latest price in the detail header takes the page locale's separators. | component | `portfolixir_web/format_test.exs` |
| `portfolixir_web/live/securities_live_test.exs:2439` | The list's status and alert regions exist, empty, before any action runs. | component | `portfolixir_web/components/inline_result_test.exs` |
| `portfolixir_web/live/securities_numeric_attribute_sort_test.exs:208` | A written rank that is a word, a boolean, a fraction or a map is refused with a field error. | domain | `portfolixir/catalog/security_fields_test.exs` |
| `portfolixir_web/live/securities_numeric_attribute_sort_test.exs:294` | The securities page survives a click on the rank sort when a stored rank is no number. | domain | `portfolixir_web/live/securities_numeric_attribute_sort_test.exs:275` |
| `portfolixir_web/live/securities_pnl_decomposition_test.exs:182` | A buy settled in another currency enters the cost-basis line at its price in the security's currency. | domain | `portfolixir/ledger/average_cost_series_test.exs` |
| `portfolixir_web/live/securities_quote_release_live_test.exs:201` | No manual quote shows no note; a history of only manual quotes says so. | component | `portfolixir_web/live/securities/manual_quotes_test.exs`(new) |
| `portfolixir_web/live/securities_quote_release_live_test.exs:567` | The dialog offers the five newest stretches, says what it cuts, and names one day once. | component | `portfolixir_web/live/securities/quote_release_dialog_test.exs`(new) |
| `portfolixir_web/live/securities_research_entry_lines_test.exs:315` | A stored link with a backslash in its authority shows no domain. | component | `portfolixir_web/link_domain_test.exs` |
| `portfolixir_web/live/securities_research_tab_test.exs:354` | An entry body one character over its limit is refused and not stored. | domain | `portfolixir_web/controllers/api_v1_free_text_caps_test.exs` |
| `portfolixir_web/live/securities_split_wizard_test.exs:167` | A split dated before the earliest transaction warns that imported history may already be split. | domain | domain, test/portfolixir/ledger/splits_test.exs |
| `portfolixir_web/live/securities_sync_rearm_test.exs:385` | One catalog sync runs at a time; a second answers sync_in_progress and a later one runs. | domain | domain, test/portfolixir/catalog/quote_sync_test.exs |
| `portfolixir_web/live/securities_sync_rearm_test.exs:412` | The logo retry does nothing while a drain is pending and queues missing logos otherwise. | domain | domain, test/portfolixir/catalog/logo_discovery_test.exs |
| `portfolixir_web/live/securities_trailing_return_test.exs:81` | A security has no trailing return when its newest close lies before the window's start. | domain | domain, test/portfolixir/catalog/quotes_metrics_test.exs |
| `portfolixir_web/live/securities_trailing_return_test.exs:143` | Sorting by a trailing return puts securities without the figure last in both directions. | domain | domain, test/portfolixir/catalog/quotes_metrics_test.exs |
| `portfolixir_web/live/securities_url_filters_test.exs:151` | The stale-quote filter lists securities without a recent quote, unpriced ones included. | domain | domain, test/portfolixir/catalog/data_quality_test.exs |
| `portfolixir_web/live/securities_url_filters_test.exs:190` | The missing-logo filter lists only securities without a stored logo. | domain | domain, test/portfolixir/catalog/data_quality_test.exs |
| `portfolixir_web/live/security_predictions_tab_test.exs:514` | A call's return and excess show two decimals, so the rounded parts add up. | component | `portfolixir_web/prediction_label_test.exs`(new) |
| `portfolixir_web/live/security_stories_n_lens_test.exs:108` | An entry stores the shown label's values, and names that label only while it still says the same. | domain | `portfolixir/news/promotion_test.exs` |
| `portfolixir_web/live/security_stories_tab_test.exs:355` | The news digest names a label's event type in words, never its code. | component | `portfolixir_web/event_type_label_test.exs` |

### Tax income (20)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/seeded_upgrade/tax_identity_column_bound_test.exs:40` | A stored spelling whose normalised form outgrows its column is reported and kept as it is. | domain | `portfolixir/tax/identity_backfill_bounds_test.exs` |
| `portfolixir/seeded_upgrade/tax_identity_column_bound_test.exs:100` | A spelling that normalises to exactly the column's 255 characters is written. | domain | `portfolixir/tax/identity_backfill_bounds_test.exs` |
| `portfolixir_web/controllers/api/v1/income_interest_tax_test.exs:108` | Taxed interest and coupons read gross as net plus withheld tax, per payment, year and position. | domain | `portfolixir/portfolios/income_test.exs` |
| `portfolixir_web/controllers/api/v1/income_interest_tax_test.exs:235` | Taxed foreign-currency interest converts gross, tax and net at its own booking date's rate. | domain | `portfolixir/portfolios/income_test.exs` |
| `portfolixir_web/controllers/api/v1/income_payment_currency_test.exs:155` | Income keeps one position row per payment currency and a zero year row counting its unconverted payments. | domain | `portfolixir/portfolios/income_test.exs` |
| `portfolixir_web/controllers/api/v1/tax_controller_test.exs:80` | A tax rate given as a percentage instead of a fraction is refused naming the field. | domain | `portfolixir/tax/parameters_test.exs` |
| `portfolixir_web/controllers/api/v1/tax_controller_test.exs:221` | A negative statement amount is refused with a message naming the positive-magnitude convention. | domain | `portfolixir/tax/statement_snapshots_test.exs` |
| `portfolixir_web/controllers/api/v1/tax_controller_test.exs:241` | A sent church-tax rate of 0 is stored despite a liable profile, and church tax beside it is refused. | domain | `portfolixir/tax/statement_snapshots_test.exs` |
| `portfolixir_web/controllers/api/v1/tax_controller_test.exs:286` | Correcting a statement with an empty or blank church-tax rate keeps the frozen rate; 0 replaces it. | domain | `portfolixir/tax/statement_snapshots_test.exs` |
| `portfolixir_web/controllers/api_v1_coupon_income_test.exs:99` | An interest booking naming a bond is that bond's income in every contribution and income read. | domain | `portfolixir/portfolios/performance/contribution_coupon_test.exs` |
| `portfolixir_web/controllers/api_v1_income_test.exs:127` | A dividend credited in another currency than its security's is read in the cash account's currency. | domain | `portfolixir/portfolios/income_test.exs` |
| `portfolixir_web/controllers/api_v1_tax_refuse_before_lookup_test.exs:91` | Tax parameters with a year past int4 are refused naming tax_year, before any lookup, storing nothing. | domain | `portfolixir/tax/parameters_test.exs` |
| `portfolixir_web/controllers/api_v1_tax_refuse_before_lookup_test.exs:102` | Tax parameters with a NUL in the jurisdiction are refused naming it, before any lookup, storing nothing. | domain | `portfolixir/tax/parameters_test.exs` |
| `portfolixir_web/controllers/api_v1_tax_refuse_before_lookup_test.exs:116` | A statement with a NUL in the holder is refused naming holder, before the profile lookup, storing nothing. | domain | `portfolixir/tax/statement_snapshots_test.exs` |
| `portfolixir_web/controllers/api_v1_tax_refuse_before_lookup_test.exs:125` | Allowance orders, statements and parameters with other unstorable or out-of-range keys are refused; a plain statement is recorded. | domain | `portfolixir/tax/allowance_orders_test.exs` |
| `portfolixir_web/live/tax_holder_picker_test.exs:42` | Case spellings of one taxpayer give one picker entry, spelled as the scope spells it. | domain | `portfolixir/tax/identity_folding_test.exs` |
| `portfolixir_web/live/tax_live_test.exs:227` | A statement using more allowance than granted is refused with a message naming both. | domain | `portfolixir/tax/statement_snapshots_test.exs` |
| `portfolixir_web/live/tax_live_test.exs:246` | A negative amount is refused with the rule that amounts go in without their sign. | domain | `portfolixir/tax/statement_snapshots_test.exs` |
| `portfolixir_web/live/tax_live_test.exs:392` | Each kind of finding is worded with its own fact and remedy. | component | `portfolixir_web/live/dashboard_tax_widgets_test.exs`(TaxStatements.list/1) |
| `portfolixir_web/live/tax_statement_author_live_test.exs:132` | A token's PATCH stores the agent as last corrector, journals the token, and moves the trim budget. | api | `portfolixir_web/controllers/api/v1/tax_controller_test.exs` |

### Transactions ledger (40)

| Case | Its rule | Layer it belongs to | Goes to |
|---|---|---|---|
| `portfolixir/ledger/cash_balances_test.exs:99` | Without a gross amount a trade moves quantity times price with fees and taxes. | domain | `portfolixir/ledger/projection_test.exs` |
| `portfolixir/ledger/positions_test.exs:55` | Inbound deliveries add to a depot's quantity, outbound ones remove from it. | domain | `portfolixir/ledger/projection_test.exs` |
| `portfolixir/ledger/positions_test.exs:66` | A security transfer moves quantity between two own depots. | domain | `portfolixir/ledger/projection_test.exs` |
| `portfolixir/ledger/splits_preview_basis_test.exs:71` | A continuous provider-mirrored quote series is consistent with a split. | domain | `portfolixir/catalog/quote_adjustment_test.exs` |
| `portfolixir/ledger/trade_return_test.exs:187` | A very large trade still gets its rate. | domain | `portfolixir/portfolios/performance/irr_test.exs` |
| `portfolixir/ledger/trade_return_test.exs:203` | When the solver does not converge the rate is absent with the reason no_root. | domain | `portfolixir/portfolios/performance/irr_test.exs` |
| `portfolixir/ledger_trades_test.exs:71` | A closed round trip leaves no lot and carries quantity, realized gain, open and close dates. | domain | `portfolixir/ledger/trade_matcher_test.exs` |
| `portfolixir_web/controllers/api_v1_split_transaction_test.exs:135` | An imported booking cannot be re-typed into a balance anchor; the error stands on type. | domain | `invariants/import_hash_writers_test.exs` |
| `portfolixir_web/live/booking_drawer_legless_row_test.exs:271` | A PATCH of a legless row's price must state its cash and keeps the stored currency. | api | Its twin api_v1_stated_cash_test:358 leaves for the domain too; needs a legless USD-security row in stated_cash_test. |
| `portfolixir_web/live/booking_drawer_stated_cash_test.exs:185` | A stored cash counts as imported until an update changes it. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/live/booking_drawer_stated_cash_test.exs:210` | A cash stated alone is checked against the booking's stored figures. | domain | `portfolixir/ledger/stated_cash_test.exs` |
| `portfolixir_web/live/changed_since_view_test.exs:97` | An unreadable since value applies no cut. | component | `portfolixir_web/components/changed_since_test.exs`(new) |
| `portfolixir_web/live/journal/period_kind_test.exs:27` | A stored period's entry is labelled in words and offered in the kind select after dashboards. | component | `portfolixir_web/live/journal/row_test.exs` |
| `portfolixir_web/live/journal_privacy_live_test.exs:141` | A hidden field inside a stored list or map is masked, the rest of the value stays readable. | component | `portfolixir_web/live/journal/row_test.exs` |
| `portfolixir_web/live/journal_row_names_test.exs:74` | Statement, merge and research-note entries are named by institution, merged kind and the security, linked for the note. | component | `portfolixir_web/live/journal/row_test.exs` |
| `portfolixir_web/live/security_twins_live_test.exs:50` | Securities of one name are told apart by ISIN, else ticker, else number. | component | `portfolixir_web/security_names_test.exs` |
| `portfolixir_web/live/transaction_delete_consequence_live_test.exs:60` | Deleting a buy from before a split states the quantity at today's share count. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_consequence_live_test.exs:82` | Deleting a security transfer states what both depots hold afterwards, at today's share count. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_consequence_live_test.exs:121` | A later set balance bounds the cash clause; one set the same day leaves the balance as set. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_consequence_live_test.exs:169` | Deleting a booking from before a reverse split states the quantity after the consolidation. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_consequence_live_test.exs:236` | Every form of the cash clause, leading or following, carries the set balance's bound. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_consequence_live_test.exs:268` | Deleting a set balance says the account follows its bookings again. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_live_test.exs:177` | Deleting an imported booking says that importing the file again books it again. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_live_test.exs:336` | One unit reads singular, a one-portfolio split names no row count, and the import note reads plain German. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_live_test.exs:412` | Deleting a booking without a security names its cash account. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_delete_live_test.exs:562` | Each stored name in the consequence sentence stands in its own direction isolate. | component | `portfolixir_web/transactions/booking_delete_dialog_test.exs` |
| `portfolixir_web/live/transaction_history_sign_price_test.exs:241` | A signed amount uses the English separators on an English page. | component | `portfolixir_web/format_test.exs` |
| `portfolixir_web/live/transaction_history_u1_live_test.exs:395` | A price keeps its stored digits up to four places, at least two, in either locale. | component | `portfolixir_web/format_test.exs`, a new stored_figure/1 table |
| `portfolixir_web/live/transaction_history_u1_live_test.exs:543` | A price under 1 keeps three significant digits and never prints as zero. | component | `portfolixir_web/format_test.exs`, a new stored_figure/1 table |
| `portfolixir_web/live/transaction_management_live_test.exs:319` | An unreadable figure is refused in the page's language. | component | `portfolixir_web/decimal_input_test.exs` |
| `portfolixir_web/live/transaction_management_live_test.exs:502` | A booking other than buy or sell shows its kind's name in the history. | component | `portfolixir_web/transaction_kind_label_test.exs` |
| `portfolixir_web/live/transaction_management_live_test.exs:1045` | The summary shows kind names and formatted amounts, and quantities print without trailing zeros. | component | `portfolixir_web/format_test.exs` |
| `portfolixir_web/live/transaction_settlement_form_test.exs:349` | The settlement hint writes the booking day in the page's language and an unfinished date as typed. | component | `portfolixir_web/live/transactions/settlement_form_test.exs`(new), rendering SettlementForm.fieldset/1 |
| `portfolixir_web/live/transaction_settlement_form_test.exs:507` | The settlement figure typed last stays; only the other one follows a changed quantity or price. | component | `portfolixir_web/live/transactions/settlement_form_test.exs`(new), a derive/3 table |
| `portfolixir_web/live/transaction_settlement_form_test.exs:631` | A zero-price cross-currency buy records no cash; a sale netting below zero is refused on its settlement. | component | `portfolixir_web/live/transactions/settlement_form_test.exs`(new), a prepare/2 table |
| `portfolixir_web/live/zero_figure_unsigned_test.exs:52` | A TTWROR and a contribution that round to zero print unsigned, uncoloured, and draw no bar in Wealth. | component | `portfolixir_web/live/contribution_table_component_test.exs` |
| `portfolixir_web/live/zero_figure_unsigned_test.exs:107` | The Overview's total prints a period TTWROR that rounds to zero as unsigned 0.0% in body ink. | page | The page's figure comes from the Overview component; a row of dashboard_anatomy_test needs no mounted dashboard. |
| `portfolixir_web/live/zero_figure_unsigned_test.exs:234` | The snapshot comparison prints frozen and real returns that round to zero as unsigned 0.0% in body ink. | component | `portfolixir_web/live/dashboard_snapshot_widgets_test.exs` |
| `portfolixir_web/live/zero_figure_unsigned_test.exs:337` | The Risk tab prints a drawdown that rounds to zero as 0.0 in body ink, not as loss. | page | Its anchor risk_live_test:169 is itself moved to risk_lens_test by its unit; a row of the metric table there. |
| `portfolixir_web/live/zero_figure_unsigned_test.exs:371` | A category's drift that reads 0.00 in the allocation table is not coloured as an underweight. | page | Its anchor in portfolio_live_test moves to the allocation section's component file; a zero drift row there. |
