# Test support

What the tests share, in the order a test author looks for it. Where a test
goes is in the
[story workflow](../../docs/development/story-workflow.md#where-a-test-goes).

A test `use`s a case and imports the functions it needs with `only:`.

| Helper | Module | What it does |
| --- | --- | --- |
| **Cases** | | |
| `errors_on/1` | `Portfolixir.DataCase` | The case for contexts and schemas: a sandboxed database, `Repo` and the Ecto imports; `errors_on/1` reads a changeset's messages by field. |
| `conn` | `PortfolixirWeb.ConnCase` | The case for pages and the API: a sandboxed database and a `conn`. |
| **Page** | | |
| `open/2`, `settle/1` | `PortfolixirWeb.PageHelpers` | Open a page and wait for its reads; wait again after a click. |
| `text/1,2,3`, `texts/2,3`, `lines/2`, `squish/1` | `PortfolixirWeb.PageHelpers` | The words a page, an element or markup shows, on one line; of every match; per `<br>` line. |
| `document/1`, `node!/2`, `attribute/3`, `classes/2` | `PortfolixirWeb.PageHelpers` | The parsed nodes, the one node a selector matches, its attribute and its classes. |
| `pairs/1` | `PortfolixirWeb.PageHelpers` | The named cells of a table's row, as a narrow tile draws them. |
| `free_paragraphs/1` | `PortfolixirWeb.PageHelpers` | The paragraphs that stand on a page outside a form, a disclosure and a note, each by its role or its text. |
| `controls/1` | `PortfolixirWeb.PageHelpers` | What a reader can set off: every button, link, field and event of an element. |
| `chart_payload/1,2`, `path_points/1` | `PortfolixirWeb.PageHelpers` | What the pointer reads on a chart, and the vertices of a path it draws. |
| `money/1`, `signed_percent/1` | `PortfolixirWeb.PageHelpers` | A figure the API answers, as a page writes it. |
| `click/2,3` | `PortfolixirWeb.PageHelpers` | An element clicked, by its selector and, if given, its label. |
| `form_values/2` | `PortfolixirWeb.PageHelpers` | What the fields of a form hold as the page shows them. |
| `chart_lines/2` | `PortfolixirWeb.PageHelpers` | The points of the lines a chart draws. |
| `listed/1`, `show_columns/2`, `row_cells/2`, `open_row_menu/2`, `pick_row_action/3`, `row_action/3`, `result_note/1` | `PortfolixirWeb.SecuritiesPage` | The securities list: the names it shows, its columns, the cells of a row, a row's menu, an action picked in it, and the note it leaves. |
| `open_new/1`, `open_edit/2`, `choose/2`, `find_listing/2`, `pick_market/2`, `save/1,2`, `field_errors/2` | `PortfolixirWeb.SecurityDialog` | The dialog that creates and edits a security, used as the operator uses it, and the refusals it shows. |
| `in_german/1` | `PortfolixirWeb.PageHelpers` | A component drawn, or a text made, in German without a page. |
| `german/1` | `PortfolixirWeb.PreferenceCookieHelpers` | A `conn` that reads the pages in German. |
| `put_preference_cookie/3`, `cookie_pair/2`, `remembered/2` | `PortfolixirWeb.PreferenceCookieHelpers` | A remembered choice (view, period, language) sent, and the one a response stores. |
| `browser_request/1,2` | `PortfolixirWeb.PreferenceCookieHelpers` | A request as a plug of the browser pipeline gets it, with its cookies, headers and session. |
| `open_tree/2,3`, `press/2`, `answer/2` | `PortfolixirWeb.ClassificationPage` | A classification's page opened, one of its buttons pressed, and what the page answers. |
| `tree_row/2`, `tree_row_node/2`, `show_all/1`, `basis/1` | `PortfolixirWeb.ClassificationPage` | The figures of a category's row in the tree, the row itself; the members without holdings shown, too; the sentence on what the figures stand on. |
| `type_plan/2`, `save_plan/1,2`, `save_cash/2`, `stored_plan/2,3` | `PortfolixirWeb.ClassificationPage` | Target weights typed into the plan editor or saved with it, the view's cash target saved, the stored plan by the categories' names. |
| `plan_sum/1`, `marked/1` | `PortfolixirWeb.ClassificationPage` | The plan's sum as the editor shows it, and the fields it marks as refused. |
| `pick_period/2`, `pin_widget_period/3`, `active_period/1` | `PortfolixirWeb.PeriodMenuHelpers` | The period picked in the page's control bar or for one widget. |
| `open_period_menu/1`, `open_pin_menu/2`, `open_period_dialog/2`, `save_period/2` | `PortfolixirWeb.PeriodMenuHelpers` | The period menu opened from the bar or for one widget, and an own period made or changed in its dialog. |
| `open_editing/2`, `press/2`, `stored/1`, `journal_count/0` | `PortfolixirWeb.DashboardEditHelpers` | A stored dashboard in its edit mode, a control of it pressed, and what is stored and journaled after. |
| `record/1`, `edit/2`, `cancel/1`, `change/2,3`, `save/1,2` | `PortfolixirWeb.BookingDrawer` | The booking drawer used as the operator uses it: opened, filled in, saved. |
| `fields/1`, `input/2`, `choices/2`, `said/1` | `PortfolixirWeb.BookingDrawer` | The fields its form has, what one holds, what a select offers; what the page says after a save. |
| `item/4,5`, `stacked/1`, `every_kind_stacked/0`, `dashboard!/2,3`, `template_copy!/1` | `Portfolixir.DashboardFixtures` | A widget's place in a layout, a layout of widgets one under the other, every kind in every size on such layouts, a stored dashboard with or without a view of its own, a stored copy of a template. |
| `fill_menu!/1` | `Portfolixir.DashboardFixtures` | A number of dashboards without a widget, up to the most an instance keeps. |
| `overview_until_sprint33_layout/0` | `Portfolixir.DashboardFixtures` | The Overview's layout as releases up to Sprint 33 stored it. |
| `crash_kinds_until_sprint44_layout/1`, `crash_kinds_as_dips_layout/1` | `Portfolixir.DashboardFixtures` | A layout of the two crash kinds as releases up to Sprint 43 stored it, and as the migration leaves it. |
| `load_seed!/0,1`, `seed_output!/0,1`, `render_board/1` | `PortfolixirWeb.ReviewSeedBoard` | The review seed in the test's database, what it printed, also as a run on another day, and the wait for a dashboard drawn over it. |
| `assert_parity/3`, `assert_section/2`, `assert_empty/2` | `PortfolixirWeb.MergeFlowsCase` | The flow section of a merge preview against the API's `flow_changes`. |
| `answer/3` | `PortfolixirWeb.MergeFlowsCase` | A choice of a merge dialog, answered by the card that says it. |
| `events/1`, `param_keys/1`, `catch_all_event?/1`, `event_names/1` | `PortfolixirWeb.LiveSource` | The events a LiveView's source handles, and their names however its clauses spell them. |
| **API** | | |
| `api_conn/0,1,2`, `api_data/1,2`, `api_errors/1,2`, `api_request/2,3`, `api_refused!/3` | `PortfolixirWeb.ConnCase` | A `conn` as an API client sends it, the `data` of a read, the `errors` of a refused one, the answer to a write, the `errors` of a refused write. |
| `routes/0`, `route/1`, `asked/0`, `address/2`, `answer/1`, `every_read!/0`, `payloads/1`, `seed_series!/3` | `PortfolixirWeb.ApiReads` | Every read of the API as a walk asks it: the GET routes, the path of each, a world with a row for every one, the metric reads in every shape they answer. |
| `recorded/1`, `requests/0`, `send_json/2,3`, `send_as/3,4` | `Portfolixir.StubPlug` | An outside host's answers for an adapter's `req:` option, and the requests it got. |
| `all/0` | `Portfolixir.Net.AdapterCalls` | Every request an outbound adapter makes, as a call that takes request options. |
| `start!/1` | `PortfolixirWeb.TestListener` | A real HTTP listener that stops with the test. |
| `open!/2,3`, `frame/1,2,3`, `receive_frame/1` | `PortfolixirWeb.WebSocketClient` | A WebSocket opened on such a listener, a client's frame, the server's next one. |
| `resolve/1` | `Portfolixir.Net.FakeResolver` | The name resolver of the test configuration: a `.test` name says which address it has. |
| **World** | | |
| `base_world/0,1`, `add_depot/2`, `further_depot/2,3`, `cash!/2,3`, `depot!/3` | `Portfolixir.WorldFixtures` | A portfolio with a cash account and a depot, and further accounts. |
| `holding_world!/0` | `Portfolixir.WorldFixtures` | The same with ten shares bought at 100 and quoted at 120 today. |
| `day/1` | `Portfolixir.WorldFixtures` | Today and some days. |
| `create_security!/0,1`, `put_quote!/3,4`, `put_quotes!/2`, `put_rate!/3`, `rate_day/0` | `Portfolixir.WorldFixtures` | A security, its closes, an exchange rate and a day for it that no other test takes. |
| `portfolio!/1` | `Portfolixir.WorldFixtures` | A portfolio in EUR without an account. |
| `deposit!/3,4`, `buy!/2,3`, `sell!/2,3`, `delivery!/5,6`, `split!/3`, `cross_trade!/3` | `Portfolixir.WorldFixtures` | The common bookings, through the ledger. |
| `account_trade!/5` | `Portfolixir.WorldFixtures` | A trade in its cash account's currency, as an import books it. |
| `book!/3`, `book_cash!/4,5`, `cash_transfer!/5`, `security_transfer!/6`, `split_row!/4`, `deliver_untraded!/4` | `Portfolixir.WorldFixtures` | Any other booking, a booking on the cash account alone, transfers, a split in one portfolio. |
| `book_days!/3` | `Portfolixir.WorldFixtures` | A table's row of days: each day's deposits, trades, deliveries, splits and closes of one security. |
| `bucket!/1,2`, `printable_bucket!/1`, `view!/2`, `view_over!/2` | `Portfolixir.WorldFixtures` | Buckets, a view over buckets or everything, a view over given accounts. |
| `tree!/1`, `category!/2,3`, `assign!/2`, `put_targets!/2,3`, `stored_targets/1,2`, `policy_rule!/3,4` | `Portfolixir.WorldFixtures` | A classification tree, its members, a target plan, the targets a plan holds, a policy rule. |
| `hold!/3,4` | `Portfolixir.WorldFixtures` | Ten units of a new fund bought and filed under a category, worth a given value. |
| `cascade_world!/0` | `Portfolixir.CascadeWorld` | A tree, a category and a view whose deletes take plans, targets, assignments and a snapshot with them. |
| `research_note!/1,2` | `Portfolixir.WorldFixtures` | An entry of a security's research log. |
| `account!/2`, `rename_account!/2`, `merge_cash!/2` | `Portfolixir.WorldFixtures` | A cash account or a depot found by its name, renamed; a cash account merged away. |
| `merge_security!/2,3`, `unique/1` | `Portfolixir.WorldFixtures` | A security merged away, a name nothing else holds. |
| `import_row!/1,2`, `import_trade!/5,6`, `import_dividend!/4,5`, `stated_balance!/3` | `Portfolixir.MergeWorlds` | Bookings as an import writes them, with their hash; a stated balance. |
| `cash_example!/2,3`, `depot_example!/3,4` | `Portfolixir.MergeWorlds` | The worked example of a cash account's and of a depot's merge. |
| `note!/1,2`, `prediction!/1,2`, `weight_cap/1` | `Portfolixir.MergeWorlds` | The records that keep a security from being merged away: a research entry, a prediction, the version of a policy rule for `policy_rule!/3`. |
| `dec/1` | `Portfolixir.MergeWorlds` | A figure as the reads below answer it, without trailing zeros. |
| `balance/1`, `held/2`, `stored_figures/2`, `held_or_retired/0`, `failed/1`, `touch!/1` | `Portfolixir.MergeWorlds` | What the ledger reads of an account and of a position, the import hashes a merge must keep, a refusal's codes, an edit after the preview. |
| `two_depots!/0`, `fresh_pair!/1`, `worked_example!/1,2`, `buy!/6` | `Portfolixir.DepotMergeWorld` | Two depots of one portfolio, empty or as the worked example of their merge. |
| `preview/1`, `preview!/1`, `try_merge/2`, `merge!/2,3`, `position/2`, `figures/3`, `stated/1` | `Portfolixir.DepotMergeWorld` | The depot merge as the agent runs it, and what its preview states of a security. |
| `daily/1`, `flows/1`, `view_flow/2` | `Portfolixir.MergeWorlds` | What the performance walk reads before and after a merge: flow and value of each day, a view's flow of one day. |
| `merge_securities/2` | `Portfolixir.MergeWorlds` | One security merged into another under a preview of its own, for a race. |
| `legacy_guard/1` | `Portfolixir.MergeWorlds` | The refusal over a row from before the import-hash check, which only an upgraded database holds. |
| `statement!/4`, `allowance_order!/4` | `Portfolixir.TaxFixtures` | A tax statement and an allowance order. |
| `feed!/1`, `issuer_feed!/0,1,2`, `watched!/2`, `held!/2,3`, `aggregator_item!/1,2`, `stored_item!/2`, `story!/1,2`, `label!/1,2`, `thesis!/2`, `chart_note!/1`, `page_world!/1`, `security!/0,1`, `category!/0` | `Portfolixir.NewsFixtures` | News feeds, items, stories, labels and a thesis with its condition, and the news page's world. |
| `tokens/1,2`, `fixture!/2,3`, `long_host/2` | `PortfolixirWeb.CompanionBudget` | What a news read costs the agent on the companion's text, the file the companion's tests measure it by, a host as long as a name holds. |
| `rss/1`, `serve/1` | `Portfolixir.NewsFixtures` | A feed's body, and the answer to the fetcher. |
| `label_body/1,2`, `story_of!/1`, `hours_ago/2` | `Portfolixir.NewsFixtures` | A label as a labeller sends it, the story that holds a link, a time before another. |
| `serve/1`, `requested/0`, `block/1`, `hash/1`, `timestamp/1`, `suffix/1` | `Portfolixir.EsploraFixtures` | A synthetic chain behind the chain source's address, and the requests it got. |
| `reading/1,2` | `Portfolixir.EsploraFixtures` | What the chain source's adapter hands a run, without a request. |
| `crash_world!/0`, `bear_market_world!/0`, `manual_window!/3`, `choose_crash_benchmark!/1` | `Portfolixir.CrashFixtures` | A crash benchmark with three falls and the securities that fell with it; one with four falls since 2020, two holdings in a view and a security never held; a window stored by hand; a security, or none, as the crash benchmark. |
| `chain_coin!/0,1` | `Portfolixir.CycleFixtures` | A coin bound to a chain, or to none. |
| `synthetic_cycle_coin!/1`, `chain_state!/2`, `recent_shift/1` | `Portfolixir.CycleFixtures` | A coin with halving cycles. |
| `cycle_closes/0`, `cycle_halvings/0`, `series/1`, `confirmed/2` | `Portfolixir.CycleFixtures` | Four halving windows as the cycle engine takes them, without a database. |
| `png/0`, `jpeg/0`, `webp/0`, `logo_dir!/0`, `store_logo!/0`, `stub_logo_lookup!/1` | `Portfolixir.LogoFixtures` | An image, the first bytes of the two other types, a folder for logos, a logo the app serves, the logo lookup answered by a stub. |
| `put_response/1,2`, `clear_response/0` | `Portfolixir.Catalog.QuoteSync.Fake`, `Portfolixir.Fx.RateSync.Fake`, `Portfolixir.Catalog.SecuritySearch.Fake` | What the quote source, the rate source and the security search answer. |
| `scratch_dir!/1` | `Portfolixir.ScratchDir` | A folder of the test's own, outside the checkout, gone with the test. |
| `enable!/1`, `with_layer_off/1` | `Portfolixir.DerivedConfig` | The derived layer switched on for a test, or off around a call. |
| `mark!/0`, `marked?/1`, `unmarked/1`, `figures/1`, `entries/0` | `Portfolixir.MemoProbe` | Whether an answer came from the derived layer's memo, what two answers have in common, and what the memo holds. |
| **Assertions** | | |
| `assert_decimal/2,3`, `assert_decimal_text/2,3` | `Portfolixir.Assertions` | Two decimals are equal, whatever their scale; a decimal written as a text, scale included. |
| `digits/1,2` | `Portfolixir.Assertions` | A decimal as its digits without trailing zeros, rounded half up to some places if asked, for a row that compares several figures. |
| `bands!/2`, `band/2`, `worth_on/2`, `gaps/2` | `Portfolixir.BandReads` | The bands of the stacked value chart, one of them, what the bands are worth on a day, the days they do not add up. |
| `wait_until/1` | `Portfolixir.Assertions` | Waits for a state another process reaches without a message. |
| `atom?/1`, `atoms_made/1` | `Portfolixir.Assertions` | Whether an atom of a name exists, asked without making one; how many a call makes. |
| `reductions/1` | `Portfolixir.Assertions` | The work a call takes as the VM counts it, for a bound without a clock. |
| `calls_of/2` | `Portfolixir.CallTrace` | The calls a function makes to another, each with its arguments, beside its result. |
| `capture_queries/1` | `Portfolixir.DatabaseProbe` | What a call sent to the database. |
| `journal_mark/0`, `entries_since/1`, `written/1`, `deletes_since/1`, `fingerprint/0` | `Portfolixir.DatabaseProbe` | The journal entries a call wrote, whole or as type and operation, and the ids of the rows it deleted by them; the content of every table, to compare. |
| `capture_all_queries/1` | `Portfolixir.DatabaseProbe` | The same as `capture_queries/1`, with what the tasks and pages it starts sent. |
| **Stored past the rules** | | |
| `store_deposits!/3` | `Portfolixir.StoredRows` | A ledger of many bookings, one deposit a day, stored in one statement. |
| `store_booking!/3`, `store_close!/3,4`, `store_cash!/2`, `store_depot!/3` | `Portfolixir.StoredRows` | A row an earlier release stored and today's rules refuse. |
| `overwrite!/2`, `store_past_changeset!/1`, `under_actor!/1` | `Portfolixir.StoredRows` | Any row or field past its changeset, under the actor the journal's guard asks for. |
| `raw_write/1,2` | `Portfolixir.StoredRows` | What the database answers to a raw statement: written, or the refusal's code and message. |
| `legacy_anchor!/4`, `legacy_split!/4` | `Portfolixir.LegacyHashRows` | A stated balance and a split that still carry an import hash, as only an upgraded database holds them. |
| `upgrade!/1`, `insert!/3`, `journaled!/2`, `query!/2,3`, `down!/2`, `head/0` | `Portfolixir.SeededUpgrade` | The migrations run over rows an earlier release left. |
| `changes/1`, `uncovered/0,1`, `covered_versions/0,1`, `explain/1,2` | `Portfolixir.SeededUpgrade.Rule` | Which migrations owe a seeded case. |
| **Import** | | |
| `json/1`, `csv/1`, `parse!/1,2` | `Portfolixir.PPExport` | A Portfolio Performance export from its rows, and its preview. |
| `refused!/3`, `books!/2` | `Portfolixir.PPExport` | A table of export rows, each read against its row error or the entry it becomes; every row that does not hold named. |
| `preview!/1,2`, `outcome/1`, `facts/2` | `Portfolixir.PPExport` | The preview in a language, the entry or the error of a single row, the fields of an entry as a row writes them. |
| `fixture!/1`, `old_reading/1` | `Portfolixir.PPExport` | A stored export; a preview as the importer booked it before ADR-0053. |
| `apply!/2`, `apply_beside!/2`, `attempt/2`, `redrop!/2` | `Portfolixir.PPExport` | A preview applied; applied although another portfolio holds equal rows; its answer, a refusal too, beside what it wrote; applied again, which must book nothing, with the layer that recognised each row. |
| `prefilled/1` | `Portfolixir.PPExport` | The mapping the import page prefills for a preview. |
| `deposit/3,4`, `interest/3,4`, `purchase/4,5`, `num/1`, `isin/2` | `Portfolixir.PPExport` | The rows of an export, an exact number, a valid synthetic ISIN. |
| `session/1`, `upload/3`, `choose_file/3`, `mapping_params/1`, `choose/2`, `confirm/1,2` | `PortfolixirWeb.ImportsPage` | The import page used as the operator uses it, in a browser session of the test's own. |
| `mapping_row/2`, `chosen/3`, `counted/3`, `moves/1`, `waits?/1` | `PortfolixirWeb.ImportsPage` | An account's row in the mapping: its choice, its count, its balance's move; whether the confirm waits for a choice. |
| `hold_refine!/0`, `release_refine!/0,1` | `PortfolixirWeb.ImportsPage` | The preview's dry run held and let go. |
| `gross_csv/0`, `refund_csv/0`, `sales/1`, `trade/5`, `units/1`, `arbolia/0`, `drifted/1` | `PortfolixirWeb.ImportCorrection` | Files whose rows an earlier version of the import booked with another amount. |
| `import_earlier!/2`, `with_refused/1`, `booked/2,3`, `edit!/2,3`, `balance/1` | `PortfolixirWeb.ImportCorrection` | Such a file booked as that version did, its bookings, and what they leave on an account. |
| `drop!/3`, `open_dialog/1`, `correct/1`, `figures/2`, `state/2`, `subject/1`, `said/2` | `PortfolixirWeb.ImportCorrection` | The file dropped again, the correction confirmed, and what its section and its dialog say. |
| `csv/1` | `Portfolixir.ImportBenchFile` | An export of any size. |
| **Locks and races** | | |
| `database!/0`, `race!/3,4`, `lock?/1`, `locks?/1,2`, `updates?/1`, `query?/1` | `Portfolixir.LockRace` | Two writers on two real connections, the first held after a query. |
| `run/3` | `Portfolixir.Interleave` | Another writer run at an exact point of a call. |
| `install!/1,2` | `Portfolixir.LostLockCycle`, `Portfolixir.MisplannedWrite`, `Portfolixir.RefusedWrite` | A write the database aborts as a lost lock cycle; a write that lands other than planned; an insert the database refuses. |
| its documentation | `Portfolixir.LockTable` | The order in which the writers take their locks. |
| `held/0`, `refusal/2` | `Portfolixir.SharedRows` | What a test holds of the rows and locks below, and the words that refuse a test outside their group. |
| `start!/0,1`, `migrate!/2,3`, `rollback!/3`, `query!/2,3`, `run/2` | `Portfolixir.ScratchDatabase` | A database of its own, outside the sandbox. |
| **Gates** | | |
| `read!/1`, `parse!/1`, `parse/1` | `Portfolixir.LibSource` | The sources of `lib/`, each read and parsed once a run. |
| `defs/1`, `scopes/1`, `attributes/1`, `nodes/1`, `found?/2`, `names_field?/3`, `unpipe/1`, `reaches/1`, `repo_call?/2` | `Portfolixir.LibSource` | A syntax tree's functions, all of it by function with the rest as one, its attributes and nodes, whether it holds a node or names a field, a pipe as the call it stands for, the functions of its module each function runs, whether a node calls the repository. |
| `references/1`, `resolve/1` | `Portfolixir.SourceAliases` | The modules a source names, its aliases resolved; its syntax tree with every module name written out. |
| `templates/1`, `ancestors/2`, `descendants/2`, `classes/1`, `compiled/1` | `PortfolixirWeb.TemplateTree` | The `~H` templates of a source as trees of tags: what stands around a tag, what inside it, and its classes; a template as the code it compiles to. |
| `of/3` | `Portfolixir.SourceValues` | What an expression of a source can come to: its branches, variables, attributes and the module's own functions followed. |
| `entries/1`, `hits/2`, `gates/1`, `tokens/1` | `Portfolixir.ScopeVocabulary` | The words that name a permanent non-goal or a gated capability, and where a name uses one. |
| `tracked/0`, `known/0`, `texts/0` | `Portfolixir.RepositoryFiles` | The files git tracks; those and the new ones it does not ignore; the text files it tracks with what they hold, read in one go. |
| `credential?/1`, `secret_variable?/1` | `Portfolixir.CredentialName` | Whether a field, a column or a key is named as a password, a key, a token or a login, and whether an environment variable is. |
| `read!/1`, `parse!/1`, `paths/0`, `environment/1,2`, `variables/2`, `dotenv/1` | `Portfolixir.ComposeFile` | A Compose file parsed, the environment a service gets from the variables the operator sets, and the variables a `.env` file sets. |
| `source_run!/0,1,2`, `release!/0,1`, `release_env/0`, `with_env/2` | `Portfolixir.BootConfig` | The configuration a server run from source or a release boots with under given variables, `runtime.exs` merged over `dev.exs` or `prod.exs`; a call under given variables. |
| `rules/0,1`, `placed_rules/0,1`, `declarations/0,1`, `literal_colours/1`, `block!/1`, `tokens/1`, `token!/2,3`, `accents/0`, `css/0` | `Portfolixir.Stylesheet` | The rules of the stylesheet, the at-rules around each, their declarations and the colours these write out, and the design tokens of a theme and an accent; read once a run. |
| `states!/1` | `Portfolixir.DocsHandbook` | A table of page, section and sentences read against the documentation, every sentence that does not hold named. |
| `text!/1`, `section!/2,3`, `read!/1,2` | `Portfolixir.DocsHandbook` | A page of the documentation, or one section of it, on one line. |
| `all/0`, `jobs/1`, `step!/2`, `run/3` | `Portfolixir.Workflows` | The workflows as the runner reads them, one job, one step, and a step's script run. |
| `repository!/1`, `commit!/2,3`, `git!/2,3`, `env/0` | `Portfolixir.ScratchGit` | A git repository of the test's own, under a synthetic identity, and the environment a script reads it with. |
| `path!/2`, `answers/1`, `calls/1` | `Portfolixir.StubCommands` | A script's commands replaced by stand-ins, and the calls they got. |
| `run/2,3` | `Portfolixir.LoweredHeapCap` | A call under a lowered heap cap. |
| `assert_registry/3` | `Portfolixir.RegistryAssertions` | A gate's register against what its scan found: nothing unregistered, no entry gone, a reason for each. |
| `all/0`, `assert_declared/3` | `Portfolixir.ForeignKeyCatalog` | The foreign keys the database holds, and a declared list of them compared with it. |
| `refused/0`, `cases/0` | `Portfolixir.InvisibleText` | The characters the text rule refuses as invisible, and texts with their count and spelling, shared with the companion's tests. |
| `unload!/1` | `Portfolixir.LazyLoad` | A module unloaded, for a check that must load it. |
| `install/0` | `Portfolixir.LogNoise` | Fails a run whose log carries a warning no test captured. |
| **Browser** | | |
| `serve!/0`, `hold_sandbox!/2`, `keep_derived!/0`, `locales/0`, `run!/2`, `assert_answers/2` | `PortfolixirWeb.BrowserWalk` | The app served to a browser, its derived figures kept as a running instance keeps them, the language cookies it may be given, the Node script that drives it, and what a walk found for one of its questions. |
| `launch.js`, `settle.js`, `fonts.js`, `walk.js`, `measure.js` | [`test/browser`](../browser) | The browser started, a page waited for, the page's font checked; a window with its language and its width, a page opened, findings by case, the checkboxes a page draws, a page taken back as it was after an attempt, a finger in place of the mouse, a queue of pages in several windows; and for a walk that measures how the app is drawn, its pages opened and its rows filed by question. |

## Rows and locks that async tests share

A sandboxed test holds what it writes until it ends, and a test that writes the
same waits for it that long. Most rows are a test's own by a day, a name or an
ISIN that no other file uses: `rate_day/0`, `view!/2`, `bucket!/2` and `unique/1`
make one. Of these the database has one for all, so the async modules that write
one share a `group:`, whose modules run one after another. A module has one
group; an async test that writes one outside its group fails and names it.

| Row or lock | Group |
| --- | --- |
| The built-in classification trees, which `Classifications.ensure_builtins/0` seeds | `:builtin_classifications` |
| The crash benchmark, which the review seed chooses too | `:crash_benchmark` |
| The locks that count the dashboards and the stored periods, taken by a create through the context, the API or the page, not by `dashboard!/2`; the starters; the default view, the quick choice of periods, the dismissed migration notice | `:dashboards` |
| The lock that counts the news digest's consumers, taken by a consumer's first read | `:digest_consumers` |
| The state of Bitcoin's chain reads | `:chain_reads` |
