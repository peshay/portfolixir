defmodule PortfolixirWeb.Api.V1.Contract do
  @moduledoc """
  The **contract-version read** (ADR-0044 §8, issue #752): what the API and
  MCP surface offers and when it last changed, pollable the way `?since=` is
  pollable for rows.

  A code-maintained manifest: dated entries, each naming the endpoints,
  tools and MCP prompts the change touched (and the parameters it added to
  existing ones). The newest entry's `version` and `date` are the contract's.
  A meta-test (`test/portfolixir_web/controllers/api_v1_contract_meta_test.exs`)
  ties the router's `/api/v1` inventory and the MCP companion's tool and
  prompt inventories to the union of these entries in **both directions**, so
  a route, tool or prompt added, renamed or removed without a manifest entry
  fails the build — the surface cannot change without saying so. The MCP
  schema budget (`mcp-server/test/support/schema-budget.ts`,
  `contractToolDebuts`) reads each entry's `version:`, `date:`, `tools:` and
  `removed_tools:` lines from this source, so a ceiling may grow only by a
  tool on the date of the entry that adds it; keep those keys one per line.

  Not a changelog document and not a description rewrite: an entry is one
  dated statement of *which parts of the surface moved*, for a consumer that
  cached its tool descriptions at connect time.

  Maintaining it: append a new entry at the **head** of `@entries` with the
  next integer `version`, a `date` at least a day after the previous entry's,
  a one-sentence `summary`, the `endpoints` ("VERB /api/v1/path"), `tools` and
  `prompts` it adds, and `parameters` (free text, one per changed read) for a
  parameter added to an existing surface. Removals are listed under
  `removed_endpoints` / `removed_tools` / `removed_prompts` so the union stays
  exact. The previous entry is closed with it: the meta-test prints its
  fingerprint, to append to the test's `@shipped`.
  """

  @type entry :: %{
          version: pos_integer(),
          date: Date.t(),
          summary: String.t(),
          endpoints: [String.t()],
          tools: [String.t()],
          parameters: [String.t()],
          removed_endpoints: [String.t()],
          removed_tools: [String.t()],
          prompts: [String.t()],
          removed_prompts: [String.t()]
        }

  # Newest first.
  @entries [
    %{
      version: 51,
      # What each widget kind shows, and its recommended size (Sprint 46).
      date: ~D[2027-01-04],
      summary:
        "Sprint 46 (ADR-0062, third amendment of 2027-01-01). The catalogue of widget " <>
          "kinds says of each what it shows and in which size it shows all of it, so a " <>
          "widget is chosen without adding it first. Two kinds gain the whole width, " <>
          "the line of key figures is a form of the key figures, and one title changes. " <>
          "No figure and no basis moved.",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/widgets (portfolixir.dashboards.list with include=widgets), " <>
          "added: widgets[].description, one English sentence that says what the widget " <>
          "shows, and widgets[].default_size, the one of its sizes in which it shows " <>
          "every part of what that sentence says, never full, a long list cut to a " <>
          "count of the rest; place a widget in it unless there is a reason for another",
        "GET /api/v1/widgets, added: widgets[].begins_with, by size the settings the " <>
          "screen gives a new item of the kind, empty for a kind that follows its " <>
          "dashboard: crash_chart begins at XL and row with period max, so it lists " <>
          "every fall. The server fills nothing in: an item sent without settings " <>
          "follows its dashboard",
        "GET /api/v1/widgets, changed: widgets[].sizes of crash_chart and " <>
          "bitcoin_cycle gain row, the section over the whole width with every fall of " <>
          "the period, or with the cycle's chart and its bands as a table; the " <>
          "full_form of both is now row (it was XL), and the source.routes of " <>
          "bitcoin_cycle name GET /api/v1/securities/:security_id/quotes too, which its " <>
          "picture always read. The title of key_figures is \"Risk figures\" (it was " <>
          "\"Portfolio metrics\"); its key, sizes and source stay. A stored layout with " <>
          "any of them is as it was",
        "GET /api/v1/widgets, changed: the kind summary_line is gone, and " <>
          "wealth_key_figures takes its place at row with settings.form line: the total " <>
          "incl. cash, the cash quote and the period's TTWROR. A stored dashboard's " <>
          "items of it were turned at their place, in their size and with their view " <>
          "and period, and the dashboard's lock_version moved on by one",
        "PUT and POST /api/v1/dashboards (portfolixir.dashboards.put): the settings " <>
          "of a wealth_key_figures item at row take form beside view_id and period: " <>
          "full, which an item without it reads, or line. Any other value is refused as " <>
          "unsupported_value, at S and M as unknown_setting. A layout that names " <>
          "summary_line is refused with the reason replaced_kind, whose message names " <>
          "wealth_key_figures"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 50,
      # Short answers, months and trades, cash flow as a dashboard (Sprint 45).
      date: ~D[2027-01-03],
      summary:
        "Sprint 45. Short answers (ADR-0054, amendment of 2027-01-01): the contract's first " <>
          "read is a summary, a figure's computation basis comes short on request, and long " <>
          "lists take a limit. Two views in time (ADR-0063): the return and the result of " <>
          "every calendar month and year, and what was bought and sold in each month. The " <>
          "income over every portfolio, and the sections of the cash flow as widget kinds " <>
          "(ADR-0062, amendment of 2027-01-01). Every tool's description says anew which " <>
          "question it answers. Changed for a caller that asks as before: the contract read " <>
          "without since, a digest's page tokens and the bounds named below.",
      endpoints: [
        "GET /api/v1/income",
        "GET /api/v1/trading_activity",
        "GET /api/v1/portfolios/:portfolio_id/trading_activity",
        "GET /api/v1/views/:view_id/trading_activity"
      ],
      tools: ["portfolixir.cashflow.trading_activity"],
      parameters: [
        "GET /api/v1/contract (portfolixir.contract.get) without since answers a summary: the " <>
          "newest ten entries as version, date and one line, beside the new entries_total. " <>
          "entries=all answers every entry in full, entries=summary the lines also with " <>
          "since; any other value is a 422",
        "Every read that states a computation basis takes basis: full, the default, answers it " <>
          "whole as before, short leaves out the sentences that are the same in every answer " <>
          "and names them in the new top-level omitted; any other value is a 422. A " <>
          "portfolio's valuation and the category results of a portfolio or a view have no " <>
          "such sentence and take no notice of it. The companion's tools ask for short and " <>
          "take basis too",
        "GET /api/v1/performance, GET /api/v1/views/:view_id/performance " <>
          "(portfolixir.views.performance) and GET /api/v1/portfolios/:portfolio_id/performance " <>
          "(portfolixir.portfolios.performance) take calendar=true, which adds calendar: the " <>
          "return and the result of every calendar month and year of the whole history, " <>
          "whatever period is asked, null for a month without a holding, partial for one the " <>
          "walk covers in part. Any other value than true or false is a 422",
        "GET /api/v1/income (portfolixir.portfolios.income without portfolio_id) answers the " <>
          "income report over every portfolio in the fields of one portfolio's. limit keeps " <>
          "the newest years (100, at most 1000), transactions_limit the newest payments of " <>
          "them; neither changes a figure",
        "GET /api/v1/portfolios/:portfolio_id/income (portfolixir.portfolios.income) takes limit " <>
          "for its payments and answers limit, truncated and transactions_total; " <>
          "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list) takes limit and " <>
          "answers limit, truncated and totals, how many rows each of open_lots, " <>
          "closed_trades and orphan_sells holds before the cut; " <>
          "GET /api/v1/realized_gains (portfolixir.cashflow.realized_gains) takes trades_limit " <>
          "and answers trades_limit, trades_truncated and trades_total. Without them every " <>
          "row comes as before; the companion's tools ask for 200",
        "A month in annual of GET /api/v1/external_flows (portfolixir.cashflow.external_flows) " <>
          "carries net, one of GET /api/v1/income and of a portfolio's income carries total, " <>
          "Decimal strings; computation_basis.totals says how a month's and a year's sum " <>
          "are formed",
        "GET /api/v1/classifications (portfolixir.classifications.list) takes assignments: all, " <>
          "the default, answers them as before, count answers assignment_count in their place, " <>
          "which the tool asks for unless told otherwise; any other value is a 422",
        "GET /api/v1/exchange_rates (portfolixir.exchange_rates.list) answers coverage beside " <>
          "its rates: per currency the instance uses, the hub left out, first_date and " <>
          "newest_date of its stored rates, newest_rate, first_booking_date, and gap, true " <>
          "where a booking is older than its first rate or there is none",
        "portfolixir.dashboards.list answers the dashboards alone; include with widgets adds the " <>
          "catalogue of GET /api/v1/widgets",
        "GET /api/v1/widgets (portfolixir.dashboards.list): the kinds monthly_returns (L, row), " <>
          "trading_activity (M, L, row), income, external_flows, costs, realized_gains and " <>
          "sale_hindsight (row) are added, the last five in the new group cashflow. A layout " <>
          "of PUT and POST /api/v1/dashboards (portfolixir.dashboards.put) may hold them. " <>
          "GET /api/v1/dashboards holds a dashboard of those five once more, the starter " <>
          "Cash flow, which an instance with starters gets once; its templates list the themes " <>
          "performance and income_tax, which POST /api/v1/dashboards copies",
        "GET /api/v1/news/digest (portfolixir.news.digest): a consumer's later pages also answer " <>
          "the rows a write has touched since the first page, so a row may come twice and none " <>
          "is lost; every page reads the first page's prompt_version unless the call names " <>
          "one. A page token issued before this version is a 422: read again without page",
        "PUT /api/v1/news/feeds (portfolixir.news.feeds_put): another url takes the old one's " <>
          "last_error, failures and retry_at away, so the new address does not wait out a " <>
          "backoff, and an answer of the old address that comes in later is not recorded",
        "GET /api/v1/journal (portfolixir.journal.list): a page carries at most 4 MiB of before " <>
          "and after together. An entry left out, the largest first, keeps its place with both " <>
          "null, and the new omitted, null on every other entry, holds before_bytes, " <>
          "after_bytes and since, the cursor that with limit=1 answers it whole; since is null " <>
          "where the entry alone is larger than a page",
        "PUT /api/v1/tax/parameters (portfolixir.tax_parameters.upsert): church_tax_rates holds " <>
          "at most 16 rates, a longer list is a 422 on church_tax_rates, and each rate is " <>
          "rounded half up to 4 decimal places before it is checked",
        "GET /api/v1/cash_accounts/:id/merge_preview and " <>
          "GET /api/v1/securities_accounts/:id/merge_preview " <>
          "(portfolixir.cash_accounts.merge_preview, portfolixir.securities_accounts.merge_preview): " <>
          "each row of internal_transfers carries currency_code, fees and taxes, beside the " <>
          "new internal_transfer_costs, their sum per currency, and transfer_costs_basis. " <>
          "GET /api/v1/merges (portfolixir.merges.list): manifest_summary.transactions carries " <>
          "internal_transfer_costs where a transfer was dropped, null where an older merge " <>
          "did not record it",
        "GET /api/v1/securities/:id (portfolixir.securities.get): attributes carry logo_sha256, " <>
          "the SHA-256 of the stored logo, from its next store on, and an image of other bytes " <>
          "is a journal entry of its own. PUT /api/v1/securities/:security_id/logo " <>
          "(portfolixir.securities.logo_put) with an address is journaled before the request " <>
          "leaves, as resource_type logo_fetch with the security_id and the host, and the " <>
          "entry stays where no image is stored"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 49,
      # Dips, and several falls side by side (ADR-0058, amendment of 2027-01-01).
      date: ~D[2027-01-02],
      summary:
        "Sprint 44, E1 to E3 (ADR-0058, amendment of 2027-01-01, J1 to J5): the crash rule " <>
          "also finds dips, falls from 5 % to under 10 %, for a caller who asks for them, " <>
          "and one read puts the newest falls side by side, a row per security. No window, " <>
          "key, name or figure of the crashes is changed. W3 (ADR-0062, amendment of " <>
          "2027-01-01): the widget kind dips takes over crashes and rebounders.",
      endpoints: ["GET /api/v1/crashes/comparison"],
      tools: ["portfolixir.crashes.comparison"],
      parameters: [
        "GET /api/v1/crashes (portfolixir.crashes.list) takes min_depth: crash, the default, " <>
          "answers the falls of 10 % or more as before, dip those from 5 % too. Each detected " <>
          "window carries depth, crash or dip, and the computation basis min_depth and the " <>
          "threshold answered from. A provisional window names last_decline, the last " <>
          "close / peak - 1 as a Decimal string beside its decline, null in a recovered one",
        "GET /api/v1/crashes/:key/rankings (portfolixir.crashes.rankings) and the name's " <>
          "PUT take a dip's key like a crash's; the answer's window carries depth, null for a " <>
          "manual one",
        "GET /api/v1/crashes/comparison (portfolixir.crashes.comparison) takes universe " <>
          "(catalogue, held or view:<id>), min_depth, windows (8, at most 20), " <>
          "include_manual, order (fell_less, back_first, name, or return, rise or days_back " <>
          "with a window's key, as return:<key>) and limit (8, at most 50). It answers the " <>
          "windows, newest first, the crash benchmark's own row as reference, and per " <>
          "security the day of its first close, first_close_on, a cell per window with the " <>
          "figures the rankings answer, plus fell_less and back_first, each {count, n} over " <>
          "the finished detected windows",
        "GET /api/v1/widgets (portfolixir.dashboards.list): the kind crash_chart is titled " <>
          "Dips and crashes and its source names GET /api/v1/crashes?min_depth=dip; its " <>
          "key, its sizes and a stored layout with it are as they were. The kind dips, Dips " <>
          "compared, is added at L and XL: that comparison in the item's view, which a " <>
          "layout of PUT /api/v1/dashboards/:id (portfolixir.dashboards.put) may hold",
        "PUT and POST /api/v1/dashboards (portfolixir.dashboards.put), a dips item's settings, " <>
          "added beside view_id: mode, fall or recovery, and depth, dip or crash, the view it " <>
          "opens with, fall and dip where none is sent. mode on a performance item at row " <>
          "stays ttwror or value. Any other value is refused as unsupported_value, whose " <>
          "message names the values of each kind",
        "GET /api/v1/widgets (portfolixir.dashboards.list): the kinds crashes and rebounders " <>
          "are gone, dips takes their place. A stored dashboard's items of both were turned " <>
          "into dips at their place, in their size and with their view, a rebounders with mode " <>
          "recovery, and the dashboard's lock_version moved on by one. PUT and POST " <>
          "/api/v1/dashboards (portfolixir.dashboards.put) refuse a layout that names either " <>
          "with the reason replaced_kind, whose message names dips"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 48,
      # The dashboard answers the question it raises (Sprint 43).
      date: ~D[2026-12-31],
      summary:
        "Sprint 43 (ADR-0062 and ADR-0060, amendments of 2026-12-31). K: the valuation " <>
          "answers what its total consists of, a part per asset class and the cash, and the " <>
          "dashboard's key figures draw it at S and M in place of the total. B: once the " <>
          "closes reach past the next low's band, the open window's low so far starts low to " <>
          "top provisionally, the next top's band can be wider for it, and the read names " <>
          "that low and a new high. V: a dashboard's performance section stores the figure " <>
          "and the level it opens with. A: a position of the allocation read names its " <>
          "hint's price, that price's day and what the hint rests on. Additive: no endpoint " <>
          "or tool is added, no field is lost and nothing stored is touched.",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/valuation and GET /api/v1/views/:view_id/valuation " <>
          "(portfolixir.views.valuation, whose description names it), with and without " <>
          "include_positions, added: by_asset_class {classes, cash, unvalued_position_count, " <>
          "computation_basis}. classes lists {asset_class, value, share, position_count}, the " <>
          "largest value first: asset_class is the code each position carries, null for the " <>
          "securities without one; cash is {value, share}, its value total_cash. Values are " <>
          "in base_currency and add up to total_with_cash, each share is value / " <>
          "total_with_cash, Decimal strings, below zero for a part below zero and null where " <>
          "total_with_cash is not above 0. A security held in several depots is one position; " <>
          "one without a value is in no part and counted in unvalued_position_count. 500 of a " <>
          "fund, 150 of a stock and 350 of cash read shares of 0.5, 0.15 and 0.35. " <>
          "computation_basis states the input, what a share is a part of and what no part " <>
          "holds. GET /api/v1/portfolios/:portfolio_id/valuation does not carry it",
        "GET /api/v1/securities/:security_id/cycles (portfolixir.securities.cycles): " <>
          "projection.next_top.provisional_anchor, the open window's low so far while " <>
          "low_to_top starts from it, from the first stored close after the last day of " <>
          "next_low's band, or null: event, window_start, date, close, final false and " <>
          "partial, the anchor of the part low_to_top, which was absent with low_not_final " <>
          "until the next confirmed halving. The part is provisional, a lower close moves it " <>
          "with next_top's band, agree and state, and the cone top_low goes on into it",
        "GET /api/v1/securities/:security_id/cycles (portfolixir.securities.cycles): " <>
          "cycles[].high_so_far, the open window's highest close, once its top is an anchor " <>
          "only one above that top, with date, close and days (calendar days since the " <>
          "halving), or null; it moves no band. computation_basis states both rules " <>
          "(high_so_far, projection.provisional_anchor)",
        "GET /api/v1/securities/:id/dossier (portfolixir.securities.dossier): cycles.top has " <>
          "a seventh entry, provisional, while it rests on a low that is not final; its " <>
          "first six entries keep their places, and cycles.low is as it was",
        "POST and PUT /api/v1/dashboards (portfolixir.dashboards.put), GET " <>
          "/api/v1/dashboards/:id (portfolixir.dashboards.get), added: settings.mode " <>
          "(ttwror or value) and settings.level (total, category or security) on an item of " <>
          "the kind performance at the size row, each optional and answered as sent; the one " <>
          "left out reads ttwror or total. Another value answers 422 layout_item reason " <>
          "unsupported_value; at another size and on another kind they are refused as before, " <>
          "as unknown_setting. The descriptions of the four dashboards tools, of " <>
          "portfolixir.settings.get_default_view and .set_default_view, " <>
          "portfolixir.securities_accounts.set_buckets and .set_position_buckets and " <>
          "portfolixir.cash_accounts.set_buckets are tightened to pay for it, without a " <>
          "change of meaning",
        "GET /api/v1/portfolios/:portfolio_id/allocation " <>
          "(portfolixir.portfolios.allocation), added: every position entry " <>
          "(categories[].positions[] and unassigned.positions[]) gains unit_price, a " <>
          "Decimal string or null: the price in base_currency its rebalance_quantity was " <>
          "divided by, so the two multiply to drift_value but for a division's last " <>
          "digits; hint_basis, a string or null: own_target (the entry has a position " <>
          "target and the hint closes its own drift) or category_share (the hint is its " <>
          "share, by market value, of its category's drift); and price_date, a date or " <>
          "null: the day of the price a held entry is valued at, which the valuation read " <>
          "names already. An entry not held names its price's day in quote_date, as " <>
          "before. unit_price and hint_basis are null wherever rebalance_quantity is: a " <>
          "position valued at 0, one without a price, and one without a target of its own " <>
          "in a category without a target or in no category. computation_basis gains " <>
          "rebalance_quantity (its sign: above 0 is units to sell, as before), unit_price " <>
          "and hint_basis, a line each. For Core held 600 above 540 in ten " <>
          "shares: rebalance_quantity 1, unit_price 60, hint_basis category_share",
        "GET /api/v1/portfolios/:portfolio_id/allocation " <>
          "(portfolixir.portfolios.allocation), added: unvalued_position_count, an integer, " <>
          "on the payload and on every category: the held securities without a value, which " <>
          "no weight and no position entry holds; a category's counts those of its " <>
          "subcategories too, the payload's the whole scope's. A security held in several " <>
          "depots counts once; unvalued_count, a holding per depot, is as it was"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 47,
      # Every settled booking is held to its figures (ADR-0053, third amendment
      # of 2026-12-24).
      date: ~D[2026-12-26],
      summary:
        "#1698 (ADR-0053, third amendment of 2026-12-24): a trade priced in its security's " <>
          "currency states its settlement with its figures, and its security amount is " <>
          "quantity × price; the cash-mismatch read lists the stored ones that miss it. " <>
          "#1699: a delivery states the settlement it stores with its figures, and a booking " <>
          "of any kind its security amount with a security in another currency. #1700: the " <>
          "cash of a trade that stores its rate and lacks a settlement amount or a security " <>
          "amount is held against quantity × price at that rate, and a rate stated beside " <>
          "both is the one they show. No endpoint or tool is added; no stored booking is touched.",
      endpoints: [],
      tools: [],
      parameters: [
        "PATCH /api/v1/transactions/:id on a trade priced in its security's currency and " <>
          "paid in its account's (portfolixir.transactions.update, whose description says " <>
          "so): a change of quantity, price, currency_code or security_amount states " <>
          "gross_amount, settlement_amount and security_amount, those the row stores, or " <>
          "answers 422 on each one left out (\"is required when quantity, price, currency or " <>
          "security amount change: the stored amount belongs to the old figures\"), where 10 " <>
          "at 200.00 USD for 1818.18 EUR = 2000.00 USD, corrected to 5 alone, kept both",
        "POST /api/v1/transactions and PATCH /api/v1/transactions/:id " <>
          "(portfolixir.transactions.create, .update): the security_amount of a buy or sell " <>
          "priced in its security's currency that misses quantity × price by more than a " <>
          "statement's roundings answers 422 errors.security_amount (\"does not match " <>
          "quantity × price — expected 1000.00\"), where 5 at 200.00 USD were stored with " <>
          "2000.00 USD; a settlement_fx_rate stated beside both settlement amounts of any " <>
          "booking that is not their ratio answers 422 errors.settlement_fx_rate (\"does not " <>
          "match the two settlement amounts — expected 0.909090\"), where 1.1 was stored",
        "POST /api/v1/transactions, PATCH /api/v1/transactions/:id and " <>
          "GET /api/v1/transactions/cash_mismatch (portfolixir.transactions.create, .update, " <>
          ".cash_mismatch), the difference allowed between an amount and quantity × price, a " <>
          "trade in one currency included: beside 0.01 and the price's rounding it counts " <>
          "|price| × one unit of the quantity's last digit (read at three to six places, " <>
          "nothing for a whole quantity, at most 0.50, or 50 in a currency without " <>
          "decimals), and in a currency without decimals half a unit, " <>
          "the price's last digit read from the whole unit, so 12.16 at 411.17 for 5000.00 is " <>
          "stored where it answered 422, and leaves the list; tolerance and tolerance_rule " <>
          "say so",
        "PATCH /api/v1/transactions/:id on a delivery that stores a settlement_amount or a " <>
          "security_amount (portfolixir.transactions.update, whose description says so): a " <>
          "change of quantity, price or currency_code states each amount the row stores, or " <>
          "answers 422 on each one left out, where 10 for 2000.00 USD, corrected to 1 alone, " <>
          "cost 2000.00 USD a share; one sent as null goes",
        "PATCH /api/v1/transactions/:id with a security_id in another currency " <>
          "(portfolixir.transactions.update, whose description says so): a dividend, a " <>
          "delivery and every other kind that stores a security_amount states it anew, or " <>
          "answers 422 errors.security_amount (\"is stored in USD: state it in GBP\"), as a " <>
          "trade does since entry 45, and a trade does so for a security in its account's " <>
          "currency too; an interest whose security_id is set to null loses its " <>
          "security_amount",
        "PATCH /api/v1/transactions/:id on a trade priced in its security's currency that " <>
          "stores gross_amount and settlement_fx_rate and lacks settlement_amount, " <>
          "security_amount or both (portfolixir.transactions.update, whose description says " <>
          "so): its gross_amount is in the cash account's currency and held against quantity " <>
          "× price at that rate, so 10 at 200.00 USD for 1818.18 EUR at 0.90909, corrected " <>
          "to 5, takes 909.09 and answers 422 errors.gross_amount to 1000.00 (\"does not " <>
          "match quantity × price at the rate 0.909090, fees and taxes — expected 909.09; if " <>
          "the rate is rounded, state both settlement amounts\"), where it refused 909.09 " <>
          "and stored 1000.00; a rate rounded to four places explains at most a thousandth " <>
          "of the amount; a new settlement_fx_rate or currency_code checks the cash the " <>
          "row keeps. A new booking of that form is held to it as well " <>
          "(portfolixir.transactions.create). Of a trade that stores both, either amount set " <>
          "to null alone answers 422 (\"can't be blank\")",
        "GET /api/v1/transactions/cash_mismatch (portfolixir.transactions.cash_mismatch): it " <>
          "lists such stored trades too, and a cash beside a rate is compared at that rate, " <>
          "so a right one leaves the list and derived_cash is in the cash account's " <>
          "currency; a trade priced in a third currency is not compared. Added to each row: " <>
          "settlement_fx_rate, cash_account_currency_code, stored_security_amount, " <>
          "derived_security_amount, security_amount_difference and " <>
          "security_amount_tolerance; stored_cash, derived_cash, difference and tolerance " <>
          "are null where only the security amount misses, as the last four are where only " <>
          "the cash does. note, remedy and tolerance_rule say so"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 46,
      # What the returns count as return (#1690, #1706, #1710).
      date: ~D[2026-12-25],
      summary:
        Enum.join(
          [
            "#1690 (ADR-0010, ADR-0034, ADR-0046 and ADR-0051, amendments of 2026-12-24): " <>
              "value that moves into a currency without an exchange rate, and what is held in " <>
              "it when its first rate comes, stands outside the return. Figures move only for " <>
              "windows that hold such a day.",
            "#1706 (ADR-0010, amendment of 2026-12-25): in the daily return, money that " <>
              "comes in counts at the start of the day, and money that goes out at its end, " <>
              "where both counted at the start. Units bought and sold on one day count on " <>
              "both sides. Figures move only for windows that hold a day on which more left " <>
              "than came in, or units came in and went out.",
            "#1710 (ADR-0010 and ADR-0034, amendments of 2026-12-25): a day that opens " <>
              "below zero has no return, whatever comes in on it, and an opening value " <>
              "below zero is money received in irr and mwr, where it was left out. Figures " <>
              "move only for windows that open, or hold a day that opens, below zero.",
            "No endpoint or tool is added and nothing stored is touched."
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/portfolios/:portfolio_id/performance, GET " <>
          "/api/v1/views/:view_id/performance and GET /api/v1/performance " <>
          "(portfolixir.portfolios.performance, portfolixir.views.performance): ttwror " <>
          "counts what is held in a currency from the day of its first exchange rate on, at " <>
          "that day's price and rate, and what a trade, a transfer or a delivery moved into " <>
          "a currency without one leaves without being a loss, where 1000 USD spent on " <>
          "shares nine days before the first rate read \"5\", 500 %. irr and mwr read both " <>
          "as money put in and taken out. Added: unrated_value, what entered less what left " <>
          "in the window, a part of result; invested_capital is start_value + " <>
          "net_external_flows + unrated_value, and wealth_multiple follows. " <>
          "ttwror counts what goes out at the end of the day: a view of a depot without " <>
          "its cash account whose ten shares, held at 100, are all sold at 90 reads " <>
          ~s("-0.1" where it read "-1", and at 110 "0.1" where it read "0". The flows ) <>
          "of one day are netted first, except that units bought and sold on that day " <>
          "count as money in and out: ten bought at 100 and sold at 90 in an empty view " <>
          ~s(read "-0.1" where they read "-1"; computation_basis.assumptions states the ) <>
          "rule. A short of five sold at 100 and covered at 110 the next day reads " <>
          ~s("0" in that view, where it read "-1". irr and mwr count a start_value ) <>
          "below zero as money received: 900 owed, 1792.2, 538.7 and 810 paid in on days " <>
          ~s(1, 3 and 4 and an end_value of 2661.92 read an mwr of "0.400195" where they ) <>
          ~s(read "-0.240876"; both are null, for days_without_money, where such a window ) <>
          "held no money on more than one in twenty of its days, whatever its length. " <>
          "start_value, end_value, net_external_flows and result are the ones they were",
        "GET /api/v1/portfolios/:portfolio_id/performance/contribution, GET " <>
          "/api/v1/views/:view_id/performance/contribution and GET " <>
          "/api/v1/performance/contribution (portfolixir.portfolios.contribution, " <>
          "portfolixir.views.contribution): added: remainder.unrated_value, the fourth " <>
          "line, the performance read's figure of that name. A position starts with its " <>
          "currency's first rate, its value of that day in net_flows, and a balance enters " <>
          "the line and no longer cash_currency_effect. The tops and flops read these rows",
        "GET /api/v1/portfolios/:portfolio_id/performance/benchmark, GET " <>
          "/api/v1/views/:view_id/performance/benchmark and GET /api/v1/performance/benchmark " <>
          "(portfolixir.portfolios.benchmark, portfolixir.views.benchmark), no field added: " <>
          "the savings plan invests what entered and takes out what left on its day, and " <>
          "savings_plan.invested_capital contains it. bought_once.portfolio_ttwror and its " <>
          "series are the performance read's. The irr and mwr pairs count a window's " <>
          "opening value below zero as money received",
        "GET /api/v1/portfolios/:portfolio_id/performance/bands, GET " <>
          "/api/v1/views/:view_id/performance/bands and GET /api/v1/performance/bands " <>
          "(portfolixir.portfolios.bands, portfolixir.views.bands), no field added: what " <>
          "entered or left is among net_flows, so change and the lines of scale=ttwror hold " <>
          "none of it. parent, the view's own line, counts a sale at the end of the day, as " <>
          "the bands did before, and units bought and sold on one day count in both as " <>
          "money in and out. parent has no return on a day that opens below zero, as the " <>
          "bands had none before",
        "volatility, max_drawdown and risk_adjusted_return of GET " <>
          "/api/v1/portfolios/:portfolio_id/risk (portfolixir.portfolios.risk), the policy " <>
          "findings read from them, and real_ttwror and real_ttwror_before_costs of GET " <>
          "/api/v1/portfolios/:portfolio_id/snapshots/:id/comparison " <>
          "(portfolixir.snapshots.comparison) follow that return, no field added. A day on " <>
          "which everything was sold and its money left is an observation, one that opens " <>
          "below zero is none. The " <>
          "computation versions of the analytics that read the walk moved, so no stored value " <>
          "of the old rule is served"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 45,
      # The decisions of 2026-12-24 on what a booking states and a figure counts.
      # Each item stands between its own markers.
      date: ~D[2026-12-24],
      summary:
        Enum.join(
          [
            # --- #1669 begin ---
            "#1669 (ADR-0053, amendment of 2026-12-24): a trade booked in its cash " <>
              "account's currency while its security has another one states its settlement " <>
              "with its cash when a figure of it changes, and the cash-mismatch read lists " <>
              "such rows. No endpoint or tool is added; no stored booking is touched.",
            # --- #1669 end ---
            # --- #1670 begin ---
            "#1670 (ADR-0034, amendment of 2026-12-24): the performance and " <>
              "benchmark reads state no mwr for a window under a year that had days " <>
              "without money, and name why an mwr is null. No endpoint or tool is added.",
            # --- #1670 end ---
            # --- test review C-119 begin ---
            "The test review, C-119 (ADR-0031, amendment of 2026-12-24): the tax-free trim " <>
              "budget counts the general loss pot beside the equity loss pot and the " <>
              "allowance that is left. The figure rises by loss_pot_other wherever it is " <>
              "read; no endpoint or tool is added and no stored statement is touched."
            # --- test review C-119 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- #1669 begin ---
        "PATCH /api/v1/transactions/:id on a trade booked in its cash account's currency " <>
          "while its security has another one (portfolixir.transactions.update, whose " <>
          "description says so), no parameter added: a change of quantity, price, fees, " <>
          "taxes, buy/sell or the cash states gross_amount, settlement_amount and " <>
          "security_amount, those the row stores, or answers 422 on each one left out, " <>
          "where 10 at 181.818 EUR for 1818.18 EUR = 2000.00 USD, corrected to 5 alone, kept " <>
          "both amounts of 10; a cash that misses quantity × price with its fees and taxes " <>
          "answers 422 errors.gross_amount as on a one-currency trade. The same for a trade " <>
          "that stores no cash, for one the update books in its security's currency, and for a " <>
          "trade, a dividend or a delivery it brings into its account's, a trade brought there " <>
          "with a new price alone excepted; a settlement_amount or security_amount set to null " <>
          "alone answers 422 (\"can't be blank\")",
        "PATCH /api/v1/transactions/:id with a security_id (portfolixir.transactions.update, " <>
          "whose description says so), no parameter added: a security in a third currency " <>
          "states security_amount anew, or answers 422 errors.security_amount (\"is stored in " <>
          "USD: state it in GBP\"), where 2000.00 USD were read as 2000.00 GBP; and " <>
          "settlement_fx_rate follows a settlement_amount or a security_amount changed alone, " <>
          "where it kept the old rate",
        "GET /api/v1/transactions/cash_mismatch (portfolixir.transactions.cash_mismatch), " <>
          "no field added: it lists such trades too, whose settlement_amount kept them off " <>
          "it; note and remedy say so",
        # --- #1669 end ---
        # --- #1670 begin ---
        "GET /api/v1/portfolios/:portfolio_id/performance, GET " <>
          "/api/v1/views/:view_id/performance and GET /api/v1/performance " <>
          "(portfolixir.portfolios.performance, portfolixir.views.performance): mwr is null " <>
          "for a window under a year in which more than one in twenty of the days before its " <>
          "last ended with a value of 0 or below, where 1000 that came in three days before " <>
          "the end of a year to date and stood at 1010 read \"2.246105\", 224.6 %; irr, " <>
          "result and ttwror are the ones they were. The same share of days now decides it " <>
          "beside an irr above 1000 or at the solver's floor, where one such day did. Added: " <>
          "mwr_reason, which says why mwr is null (too_few_cashflows, single_date, " <>
          "no_sign_change, no_root, amount_out_of_range or days_without_money) and is null " <>
          "beside an mwr; computation_basis.gaps states the rule",
        "GET /api/v1/portfolios/:portfolio_id/performance/benchmark, GET " <>
          "/api/v1/views/:view_id/performance/benchmark and GET /api/v1/performance/benchmark " <>
          "(portfolixir.portfolios.benchmark, portfolixir.views.benchmark): portfolio_mwr and " <>
          "benchmark_mwr are null in such a window, benchmark_mwr also where its own plan held " <>
          "nothing on such a share of days; a portfolio that lost everything leaves " <>
          "benchmark_mwr its figure. Added to savings_plan: portfolio_mwr_reason and " <>
          "benchmark_mwr_reason, read as mwr_reason; a comparison that covers no day names " <>
          "too_few_cashflows on both",
        # --- #1670 end ---
        # --- test review C-119 begin ---
        "GET /api/v1/tax/trim_budget (portfolixir.tax_snapshots.trim_budget, whose " <>
          "description says the same) and tax_context.trim_budgets of GET " <>
          "/api/v1/portfolios/:portfolio_id/allocation?tax_context=true " <>
          "(portfolixir.portfolios.allocation): tax_free_trim_budget is loss_pot_equities + " <>
          "loss_pot_other + allowance_remaining, where it left loss_pot_other out, so 1000 " <>
          "of allowance left, 0 and 300 in the pots answer 1300, where they answered 1000. " <>
          "Added: computation_basis, which states that formula, its input, window and gaps, " <>
          "and the reading of section 20(6) EStG it rests on",
        "GET, POST, PATCH and DELETE /api/v1/tax/statement_snapshots and GET " <>
          "/api/v1/tax/statement_snapshots/:id (portfolixir.tax_snapshots.list, .get, " <>
          ".create, .update and .delete), no field added: each statement's " <>
          "tax_free_trim_budget counts its loss_pot_other the same way"
        # --- test review C-119 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 44,
      date: ~D[2026-12-24],
      summary:
        "A report over the bookings counts each from its date (#1689; ADR-0004, amendment " <>
          "of 2026-12-24): a booking dated after today is in no figure of the income, " <>
          "external-flows and costs reports until its day, and in no balance a merge " <>
          "preview or a merge record states. Figures move for such bookings alone; no " <>
          "endpoint, tool or field is added and nothing stored is touched.",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/portfolios/:portfolio_id/income (portfolixir.portfolios.income), " <>
          "GET /api/v1/external_flows (portfolixir.cashflow.external_flows) and GET " <>
          "/api/v1/costs (portfolixir.cashflow.costs), whose descriptions say the same: " <>
          "annual and excluded, and the income's positions and transactions, hold the " <>
          "bookings dated up to today; computation_basis.window states the rule",
        "GET /api/v1/cash_accounts/:id/merge_preview (portfolixir.cash_accounts.merge_preview): " <>
          "the balance of source, target and each outcome, and other_accounts' " <>
          "balance_before and balance_after, are the balances GET /api/v1/cash_accounts " <>
          "states today; balance_basis says so. The merge record's source_snapshot.balance " <>
          "is that balance on the day of the merge",
        "The previews of a depot and a security merge (portfolixir.securities_accounts." <>
          "merge_preview, portfolixir.securities.merge_preview): cash_accounts' " <>
          "balance_before and balance_after, the same way"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 43,
      # The test review's corrections to bookings and figures. Each item
      # stands between its own markers.
      date: ~D[2026-12-23],
      summary:
        Enum.join(
          [
            # --- test review C-01, C-17, C-18, C-20 begin ---
            "The test review, C-01, C-17, C-18 and C-20 (ADR-0015; ADR-0053, amendment of " <>
              "2026-11-02): a trade books to its depot's cash account when an update moves " <>
              "it to another depot or turns another kind into it, a booking moved to a cash " <>
              "account in another currency states every amount it stores anew, and a trade " <>
              "with a wrong depot or a malformed account is refused on that field. No " <>
              "endpoint or tool is added.",
            # --- test review C-01, C-17, C-18, C-20 end ---
            # --- test review C-15, C-19 begin ---
            "The test review, C-15 and C-19 (ADR-0033, ADR-0050 §7): shares that came at " <>
              "no cost count at 0 in whatever currency they are booked, and a sale of " <>
              "shares without a cost states no moving-average result. Figures move where " <>
              "they were null or read proceeds as gain; no field is added or removed.",
            # --- test review C-15, C-19 end ---
            # --- test review C-21 begin ---
            "The test review, C-21 (ADR-0050, amendment of 2026-10-08, point 2): a cash " <>
              "merge refused with unstorable_anchor names the bookings whose fraction the " <>
              "refused anchor would take in, and no other, and says so where the sum is too " <>
              "large instead. No endpoint or tool is added; no served figure moves.",
            # --- test review C-21 end ---
            # --- test review C-28 begin ---
            "The test review, C-28 (ADR-0031 §2, §4: a rate of 0 means not liable): a tax " <>
              "profile that is liable for church tax needs its church_tax_rate, where one " <>
              "without a rate was stored at 0. No endpoint or tool is added.",
            # --- test review C-28 end ---
            # --- test review C-33 begin ---
            "The test review, C-33: a cash-target write that names no weight is refused, " <>
              "where it cleared the stored target, and the write answers the stored value. " <>
              "No endpoint or tool is added.",
            # --- test review C-33 end ---
            # --- test review C-11 begin ---
            "The test review, C-11 (#1044): a row of a Portfolio Performance import that " <>
              "names no account or depot its kind books on, \"deposit without an account — " <>
              "row not imported\", or in a CSV no security, \"dividend without a security — " <>
              "row not imported\", is a row error of the preview, and the rest of the file " <>
              "books, where the confirm refused the whole file. The import has no route; the " <>
              "import_converter prompt names the refusal. No endpoint or tool is added; no " <>
              "served figure moves.",
            # --- test review C-11 end ---
            # --- test review C-12 begin ---
            "The test review, C-12: a row of a Portfolio Performance import that moves shares " <>
              "without a quantity above 0, \"buy without a quantity above 0 — row not " <>
              "imported\", a CSV trade without a Kurs of at least 0, and a JSON v1 purchase " <>
              "whose amount is below its own fees and taxes are row errors of the preview, and " <>
              "the rest of the file books, where the confirm refused the whole file. The " <>
              "import has no route; the import_converter prompt names the refusals. No " <>
              "endpoint or tool is added; no served figure moves.",
            # --- test review C-12 end ---
            # --- test review C-02 to C-05, C-09, C-22 to C-25 begin ---
            "The test review, C-02 to C-05, C-09 and C-22 to C-25: figures that the reads " <>
              "stated wrongly, or left null where there is one, move. No field is added or " <>
              "removed, no parameter changes, and no stored booking is touched."
            # --- test review C-02 to C-05, C-09, C-22 to C-25 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- test review C-01, C-17, C-18, C-20 begin ---
        "PATCH /api/v1/transactions/:id (portfolixir.transactions.update, whose description " <>
          "says the third point), no parameter added: a buy or sell moved by " <>
          "securities_account_id, and another kind turned into a buy or sell, books to its " <>
          "depot's cash account with cash_account_id left out, where it kept the stored " <>
          "one; another account named beside it answers 422 errors.cash_account_id " <>
          "[\"must match the selected depot\"], and a depot of another portfolio 422 " <>
          "errors.securities_account_id. The cash another kind keeps or states as a trade " <>
          "agrees with quantity × price, fees and taxes, else 422 errors.gross_amount, " <>
          "where a dividend's 100.00 became the cash of a buy worth 810.00; a trade in " <>
          "another currency than its cash account's without a settlement_amount states it. " <>
          "A booking moved to a cash account in another currency answers 422 on each of " <>
          "gross_amount, settlement_amount, settlement_fx_rate, fees, taxes and, with a new " <>
          "currency_code, price it leaves out ([\"is stored in EUR: state it in GBP\"]), " <>
          "where 750 euros were stored as 750 pounds",
        "POST /api/v1/transactions (portfolixir.transactions.create), no parameter added: a " <>
          "buy or sell whose cash_account_id is no id answers 422 errors.cash_account_id " <>
          "[\"is invalid\"], where it answered 201 and booked on the depot's account; one " <>
          "whose depot is unknown answers errors.securities_account_id [\"does not exist\"], " <>
          "and one whose depot is missing, no id or another portfolio's names that field " <>
          "alone, where errors.cash_account_id [\"can't be blank\"] stood instead or beside",
        # --- test review C-01, C-17, C-18, C-20 end ---
        # --- test review C-15, C-19 begin ---
        "GET /api/v1/securities_accounts/:id/merge_preview?target_id= " <>
          "(portfolixir.securities_accounts.merge_preview) and GET " <>
          "/api/v1/securities/:id/merge_preview?target_id= " <>
          "(portfolixir.securities.merge_preview), whose positions_basis says the same: a " <>
          "position's realized_result is null when a sale took more shares than the depot " <>
          "then held, or shares a transfer brought in that the sending depot did not hold, " <>
          "where their proceeds counted as gain; a sale at a price of 0 states the whole " <>
          "cost as its loss in whatever currency it is booked, where it was null",
        "GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list) and " <>
          "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list), no field " <>
          "added: shares that came at no cost, booked in another currency than the " <>
          "security's, leave the position its cost_basis, avg_cost and unrealized_pnl_*, " <>
          "and their open lot reads buy_price_native \"0\", where all of them were null " <>
          "with undecomposed_reason missing_native_cost",
        # --- test review C-15, C-19 end ---
        # --- test review C-21 begin ---
        "GET /api/v1/cash_accounts/:id/merge_preview?target_id= " <>
          "(portfolixir.cash_accounts.merge_preview, whose description says the same) and POST " <>
          "/api/v1/cash_accounts/:id/merge (portfolixir.cash_accounts.merge), no parameter " <>
          "added: on a 409 unstorable_anchor, errors.bookings names the trades booked without " <>
          "their amount on the other account, up to the refused anchor's day and after that " <>
          "account's own last anchor before it, where it named every such trade of both " <>
          "accounts; a restated balance with more than 14 digits before the decimal point " <>
          "has its own sentence in errors.detail and no errors.bookings, where it was put on " <>
          "decimal places and a trade",
        # --- test review C-21 end ---
        # --- test review C-28 begin ---
        "POST /api/v1/tax/profiles and PATCH /api/v1/tax/profiles/:id " <>
          "(portfolixir.tax_profiles.create and .update, whose descriptions say the same), no " <>
          "parameter added: a profile whose church_tax_liable is true after the write and " <>
          "whose church_tax_rate is 0, left out on a new profile included, answers 422 " <>
          "errors.church_tax_rate [\"must be greater than 0 when liable for church tax\"] and " <>
          "stores nothing, where it answered 201 or 200 and stored the rate 0. A profile " <>
          "stored so before answers it on any PATCH that neither names a rate above 0 nor " <>
          "sets church_tax_liable to false",
        # --- test review C-28 end ---
        # --- test review C-33 begin ---
        "PUT /api/v1/portfolios/:portfolio_id/cash_target " <>
          "(portfolixir.portfolios.set_cash_target, whose cash_target_weight is required now): " <>
          "a body without cash_target_weight, a misspelt key included, answers 422 " <>
          "errors.cash_target_weight [\"is required\"] beside errors.row " <>
          "\"cash\" and leaves the stored target, where it answered 200 and cleared it; " <>
          "null clears it, and a blank text as null does. The answer's cash_target_weight " <>
          "is the stored value as the GET reads it, where it was the request's text: a " <>
          "sent 0.10 answers 0.1, and a blank text null",
        # --- test review C-33 end ---
        # --- test review C-11 begin ---
        "The MCP prompt import_converter (prompts/get; MCP only, no route serves a prompt), " <>
          "no tool changed: it says that a CSV row without its Konto is refused, and a JSON " <>
          "v1 row without the account or the portfolio it books on, where it named a " <>
          "transfer without its other side and a Kauf or Verkauf without its Gegenkonto; and " <>
          "that a CSV trade, Dividende or share movement without its Wertpapier is refused, " <>
          "where it called the name required. The prompt's name and argument are unchanged",
        # --- test review C-11 end ---
        # --- test review C-12 begin ---
        "The MCP prompt import_converter (prompts/get; MCP only, no route serves a prompt), " <>
          "no tool changed: it says that the preview refuses a CSV row whose Stück is not " <>
          "greater than zero on a trade or a share movement or whose Kurs is below zero, and " <>
          "a JSON v1 row that moves shares without shares greater than zero or a PURCHASE " <>
          "whose amount is below its fees and taxes, where it named the CSV's two rules " <>
          "without the refusal and JSON v1's not at all. The prompt's name and argument are " <>
          "unchanged",
        # --- test review C-12 end ---
        # --- test review C-02 to C-05, C-09, C-22 to C-25 begin ---
        "POST /api/v1/splits/preview (portfolixir.splits.preview): the resulting position " <>
          "counts the bookings dated up to today, as the holdings do, where one dated ahead " <>
          "was in it; a portfolio whose only bookings are dated ahead is no row",
        "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list) and GET " <>
          "/api/v1/realized_gains (portfolixir.cashflow.realized_gains): a sale of more " <>
          "shares than its lots hold charges its trade the matched share of the sale's fees " <>
          "and taxes, where it charged all of them, so proceeds, realized_pnl_abs and the " <>
          "totals move; both descriptions say that annualized_return is null for a rate " <>
          "above 1000",
        "GET /api/v1/portfolios/:portfolio_id/performance, GET " <>
          "/api/v1/views/:view_id/performance and GET /api/v1/performance " <>
          "(portfolixir.portfolios.performance, portfolixir.views.performance), and their " <>
          "/benchmark reads (portfolixir.portfolios.benchmark, portfolixir.views.benchmark): " <>
          "a window of a few days whose rate a year is above 1000 or at the solver's floor " <>
          "states its own mwr, where it was null or restated from the floor. mwr stays null " <>
          "beside such an irr where the window held no money at the end of a day before its " <>
          "last; every irr that was stated is the one it was",
        "GET /api/v1/portfolios/:portfolio_id/performance/bands, GET " <>
          "/api/v1/views/:view_id/performance/bands and GET /api/v1/performance/bands " <>
          "(portfolixir.portfolios.bands, portfolixir.views.bands) with scale=ttwror: a " <>
          "holding written off whole at a price of 0 ends its line at -1 on that day, where " <>
          "the line ended the day before",
        "GET /api/v1/sales/hindsight (portfolixir.sales.hindsight): a sale or a buy dated " <>
          "after today counts from its day, where it was a row or took a sale's proceeds; " <>
          "income_apart names a payment once over the buys that share it, by the shares " <>
          "still held of each, where a buy sold in part took more than the payment, and a " <>
          "delivery neither closes nor opens such a buy",
        "GET /api/v1/portfolios/:portfolio_id/allocation (portfolixir.portfolios.allocation): " <>
          "a category that shows a position is a row whatever its value, below zero and 0 " <>
          "included, where it was missing with its positions; and GET " <>
          "/api/v1/portfolios/:portfolio_id/policy_findings " <>
          "(portfolixir.portfolios.policy_findings) weighs such a category at its negative " <>
          "share, where it read 0",
        "GET /api/v1/securities/:id (portfolixir.securities.get, portfolixir.securities.dossier): " <>
          "a bond's two_scales is judged by its latest stored quote also when a booking is " <>
          "newer, as the list judges it, where it read null; and GET " <>
          "/api/v1/securities/:security_id/cycles (portfolixir.securities.cycles): an open " <>
          "window names and anchors its top however late its closes start, where it was " <>
          "partial and named none"
        # --- test review C-02 to C-05, C-09, C-22 to C-25 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 42,
      # Corrections after Sprint 42: what a read or a write answers to a
      # request it cannot use. Each appends its own summary sentence and
      # items between its own markers.
      date: ~D[2026-12-22],
      summary:
        Enum.join(
          [
            # --- C-32 begin ---
            "Test review C-32 (R-019; #1301's rule): the plans read refuses a " <>
              "classification_id that is no id, naming it, where it dropped it. No endpoint " <>
              "or tool is added.",
            # --- C-32 end ---
            # --- C-31 begin ---
            "Test review C-31: the risk read's note and its tool's description put the HHI " <>
              "on 0-10000, where they named the weights' 0-100. No figure changes.",
            # --- C-31 end ---
            # --- C-16 begin ---
            "Test review C-16: a refused cash balance names amount, the field the call " <>
              "takes, where it named the booking's gross_amount.",
            # --- C-16 end ---
            # --- C-26 begin ---
            "Test review C-26: a target entry without a category id is refused on " <>
              "category_id, where a position entry named its security's assignment.",
            # --- C-26 end ---
            # --- C-27 begin ---
            "Test review C-27 (with C-29): a null or a blank in a tax profile's or a tax " <>
              "year's field is refused by name, where it could answer 500 or store the " <>
              "default over the stored value.",
            # --- C-27 end ---
            # --- C-30 begin ---
            "Test review C-30: a null or a blank amount on a tax statement is refused by " <>
              "name, where a null answered 500 and a blank stored 0."
            # --- C-30 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- C-32 begin ---
        "GET /api/v1/portfolios/:portfolio_id/plans (portfolixir.plans.list, unchanged: " <>
          "its schema already types it as a positive integer): a classification_id that " <>
          "is not a positive integer id answers 422 errors.classification_id " <>
          "[\"is invalid\"], as the targets read does, where it was dropped and the read " <>
          "answered every plan of the portfolio with 200; an empty classification_id " <>
          "stays absent",
        # --- C-32 end ---
        # --- C-31 begin ---
        "GET /api/v1/portfolios/:portfolio_id/risk (portfolixir.portfolios.risk, whose " <>
          "description says the same), no parameter added: risk_note reads \"Weights and " <>
          "caps are on a 0-100 percentage scale, the HHI on 0-10000\", where it put all " <>
          "three on 0-100 beside an hhi.value of 10000 for one holding, and adds that " <>
          "a holding below zero counts with its negative value, so that a weight and the " <>
          "HHI can lie outside these ranges; hhi.value, its band and hhi_bands are on " <>
          "0-10000 as before",
        # --- C-31 end ---
        # --- C-16 begin ---
        "POST /api/v1/cash_accounts/:id/balance (portfolixir.cash_accounts.set_balance, " <>
          "unchanged): an amount that is missing, null, empty, no decimal or longer than 14 " <>
          "digits before the decimal point answers 422 errors.amount, with the message as " <>
          "before, where it answered errors.gross_amount, a field the call does not take",
        # --- C-16 end ---
        # --- C-26 begin ---
        "PUT /api/v1/portfolios/:portfolio_id/targets (portfolixir.targets.set, unchanged: " <>
          "its schema already types category_id as a positive integer): an entry, with a " <>
          "security_id or without, whose category_id is missing, null or empty answers 422 " <>
          "errors.category_id [\"can't be blank\"], and one that is no positive whole number " <>
          "[\"is invalid\"], where it answered errors.detail: for a position entry that " <>
          "its security is not under the category or already has a position target, for 0 " <>
          "and below that the category does not belong to the classification. Nothing is " <>
          "written, as before, and an id of another classification still answers " <>
          "errors.detail",
        # --- C-26 end ---
        # --- C-27 begin ---
        "POST /api/v1/tax/profiles and PATCH /api/v1/tax/profiles/:id " <>
          "(portfolixir.tax_profiles.create, portfolixir.tax_profiles.update, unchanged): a " <>
          "holder, jurisdiction, church_tax_liable, church_tax_rate or assessment_type sent " <>
          "as null, empty or blank answers 422 naming the field and stores nothing, where a " <>
          "null could answer 500 and an empty string stored the default, on a PATCH over the " <>
          "stored value: church_tax_rate \"\" put 0 over 0.08. A liability that cannot be " <>
          "read is the only error, no longer one on the rate beside it. Left out, a field " <>
          "takes its default on a new profile and is kept on a PATCH, as before",
        "PUT /api/v1/tax/parameters (portfolixir.tax_parameters.upsert, unchanged): a " <>
          "church_tax_rates that is an empty string, or a list with a blank element, answers " <>
          "422 errors.church_tax_rates and keeps the year's stored rates, where it emptied " <>
          "them or dropped the element; left out it keeps them and [] still clears them. An " <>
          "empty jurisdiction answers 422 errors.jurisdiction, where it was read as DE",
        # --- C-27 end ---
        # --- C-30 begin ---
        "POST /api/v1/tax/statement_snapshots and PATCH " <>
          "/api/v1/tax/statement_snapshots/:id (portfolixir.tax_snapshots.create, " <>
          "portfolixir.tax_snapshots.update, unchanged): each of the eleven amounts, holder " <>
          "or institution sent as null, empty or blank answers 422 naming the field and " <>
          "stores nothing, where a null amount answered 500, as a null holder or institution " <>
          "did on a PATCH, and an empty amount stored 0 over the recorded figure. A figure " <>
          "that cannot be read is the only error, no longer one on the figure beside it. " <>
          "Left out, an amount is 0 on a new statement and kept on a PATCH, and a " <>
          "church_tax_rate sent as null or blank is still not supplied, as before"
        # --- C-30 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 41,
      # Sprint 42's second PR: the tabs „Steuern“ and „Prognosen“ as
      # starter dashboards (ADR-0062, amendments of 2026-12-13, points 2
      # and 3, and of 2026-12-17, points 5 and 6). Each story appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-12-18],
      summary:
        Enum.join(
          [
            # --- S42 T3 begin ---
            "Sprint 42, T3 (ADR-0062, amendments of 2026-12-13, points 2 and 3, and of " <>
              "2026-12-17, point 6): the widget catalogue lists four kinds more, the tab " <>
              "„Steuern“'s tax_budget and tax_statements in a new group tax and the tab " <>
              "„Prognosen“'s prediction_calibration and prediction_list in the group " <>
              "analyses, and the dashboards list the starter template taxes after risk, " <>
              "which the first start of the release stores once. Additive: no route " <>
              "changes and no field is removed.",
            # --- S42 T3 end ---
            # --- S42 P2 begin ---
            "Sprint 42, P2 (ADR-0062, amendments of 2026-12-13, point 2, and of " <>
              "2026-12-17, point 5): the dashboards list the starter template predictions " <>
              "after taxes, which the first start of the release stores once. Additive: no " <>
              "route changes and no field is removed."
            # --- S42 P2 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- S42 T3 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), added: four kinds in widgets[], " <>
          "each in the size row alone, with period none and scope none, its full_form row: " <>
          "tax_budget (source GET /api/v1/tax/trim_budget) and tax_statements (source " <>
          "GET /api/v1/tax/statement_snapshots) in the group tax, whose tax year and " <>
          "taxpayer are each widget's own switches, never stored; prediction_calibration " <>
          "(source GET /api/v1/predictions/calibration) and prediction_list (source " <>
          "GET /api/v1/predictions) in the group analyses, whose author, model and status " <>
          "are each widget's own, never stored; and groups[] tax („Taxes“) after " <>
          "analyses. A layout may name each kind at row; no field is removed",
        "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
          "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: the template " <>
          "taxes (group starter, starter true, title „Taxes“), listed after risk: " <>
          "tax_budget then tax_statements, each a row. The first start of the release " <>
          "stores it once under the system actor dashboard_starters, after the starters " <>
          "before it, and records it in the seed table (resource_type dashboard_seed), so " <>
          "a copy the operator deleted is not stored again; POST /api/v1/dashboards copies " <>
          "it as template \"taxes\". A key that names no template lists it among the " <>
          "offered; no field is removed",
        # --- S42 T3 end ---
        # --- S42 P2 begin ---
        "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
          "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: the template " <>
          "predictions (group starter, starter true, title „Predictions“), listed after " <>
          "taxes, the last starter: prediction_calibration then prediction_list, each a " <>
          "row, neither taking a period or a view. The first start of the release stores " <>
          "it once under the system actor dashboard_starters, after taxes, and records it " <>
          "in the seed table, so a copy the operator deleted is not stored again; " <>
          "POST /api/v1/dashboards copies it as template \"predictions\". A key that names " <>
          "no template lists it among the offered; no field is removed"
        # --- S42 P2 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 40,
      # Sprint 42's first PR: the companion speaks the protocol's current
      # revision beside the older handshake (ADR-0002, amendment of
      # 2026-12-18). No endpoint and no tool, as entry 23 recorded the move
      # to the SDK's v2.
      date: ~D[2026-12-18],
      summary:
        Enum.join(
          [
            # --- S42 R1 begin ---
            "Sprint 42, R1 (ADR-0002, amendment of 2026-12-18): the MCP companion " <>
              "speaks the Model Context Protocol's revision 2026-07-28 to a client that " <>
              "negotiates it, beside the handshake of 2025-11-25, which a client that opens " <>
              "with it reads as before, over stdio and over HTTP, from one definition of its " <>
              "tools, prompts and instructions (MCP SDK server 2.6.0, node 2.1.3). No tool's " <>
              "name, schema, hint or answer changes, and no route."
            # --- S42 R1 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- S42 R1 begin ---
        "The MCP companion, over stdio and HTTP, no tool changed: a client that " <>
          "negotiates the protocol's revision 2026-07-28 (it asks server/discover first, " <>
          "and every request carries the revision and the client's capabilities in its " <>
          "_meta) is answered in it: server/discover names the revision, the capabilities " <>
          "(tools, prompts), the instructions and the server's name, where it answered " <>
          "\"Method not found\"; tools/list, prompts/list, tools/call and prompts/get " <>
          "answer what the handshake answers under the same profile, each result carrying " <>
          "the server's name in its _meta as the revision asks, a schema's keys in the " <>
          "revision's codec's order. A client that opens with the handshake (initialize, " <>
          "protocol version 2025-11-25) reads what it read before, to the byte " <>
          "(mcp-server/test/fixtures/stdio-surface.json is unchanged). The companion holds " <>
          "no session in either revision",
        # --- S42 R1 end ---
        # --- S42 R2 begin ---
        "GET /mcp and DELETE /mcp on the MCP companion's HTTP listener " <>
          "(PORTFOLIXIR_MCP_TRANSPORT=http), no tool changed: answered 405 with the token, " <>
          "where a GET held an event stream open that never carried a message and a DELETE " <>
          "answered 200; the companion sends no message of its own and holds no session. A " <>
          "client of the older revision reads 405 as \"no stream here\", which that revision " <>
          "allows. The gate in front is unchanged and answers a request of either revision " <>
          "alike, before a body is read and before a server is made: a foreign Host 403, a " <>
          "foreign Origin 403, no or a wrong token 401, a locked source 429, a body over " <>
          "1 MiB 413. The current revision's subscriptions/listen, which never carries a " <>
          "message here, holds at most 8 streams open at once for every client together; " <>
          "the next is answered \"Subscription limit reached\"",
        # --- S42 R2 end ---
        # --- S42 R3 begin ---
        "tools/list and prompts/list of the protocol's revision 2026-07-28 (MCP only), no " <>
          "tool changed: each answer carries ttlMs 300000 and cacheScope \"private\", where " <>
          "R1's carried the SDK's default, ttlMs 0: a client may hold the list for five " <>
          "minutes, for itself alone. The list changes only when the companion is replaced " <>
          "by another release or started under another profile. The handshake's answers " <>
          "carry no hint, as before"
        # --- S42 R3 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 39,
      # Sprint 41's sprint PR. Each story of the sprint appends its own
      # summary sentence and items between its own markers.
      date: ~D[2026-12-16],
      summary:
        Enum.join(
          [
            # --- S41 F1 begin ---
            "Sprint 41, F1 (idea I67; ADR-0062, amendment of 2026-12-13, the addition of " <>
              "2026-12-15, point 6): the widget catalogue names per kind what its full " <>
              "size draws, the full size now opening in place on the dashboard rather " <>
              "than on a page of its own. Additive: no route changes and no field is " <>
              "removed."
            # --- S41 F1 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- S41 F1 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), added: widgets[].full_form, " <>
          "the size a kind's full size draws, always one of its sizes: its row where it " <>
          "registers one (performance, contribution, key_figures, sale_review, …), else " <>
          "its largest grid size (total_value L, bitcoin_cycle XL, due M); reworded: " <>
          "grid.full, which said full is a page of its own, now says it is the full " <>
          "size, opened in place and never placed on the grid. The size full stays in " <>
          "the sizes of performance and bitcoin_cycle, and a layout still refuses it; no " <>
          "field is removed"
        # --- S41 F1 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 38,
      # Sprint 40's sprint PR. Each story of the sprint appends its own
      # summary sentence and items between its own markers.
      date: ~D[2026-12-12],
      summary:
        Enum.join(
          [
            # --- S40 S1 begin ---
            "Sprint 40, S1 (#1525, R-021; ADR-0047, amendment of 2026-12-12, point 1): a " <>
              "security's 1M and 1Y return is no figure when its newest close does not lie " <>
              "after the window's cutoff, where it was 0, so GET /api/v1/securities sorted " <>
              "by performance_1m or performance_1y puts such a security last in either " <>
              "direction. The figure is still not serialised; no field, endpoint or tool " <>
              "is added.",
            # --- S40 S1 end ---
            # --- S40 F1 begin ---
            "Sprint 40, F1 (#1523, R-017): the security merge preview's fifo_basis names " <>
              "both paths by which GET /api/v1/realized_gains takes a closed trade into the " <>
              "base currency, and the field realized_base_source that says which; no " <>
              "figure changes.",
            # --- S40 F1 end ---
            # --- S40 P2 begin ---
            "Sprint 40, P2 (#1604, R-048): the performance read answers the period's " <>
              "money result, result = end_value − start_value − net_external_flows, the " <>
              "figure the contribution read calls totals.result and the screens print " <>
              "beside the TTWROR; its computation basis says so in assumptions. Additive: " <>
              "no figure changes and no field is removed."
            # --- S40 P2 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- S40 S1 begin ---
        "GET /api/v1/securities?sort=performance_1m or performance_1y " <>
          "(portfolixir.securities.list): a security whose newest close does not lie " <>
          "after the window's cutoff (30 or 365 days before today) has no figure, where " <>
          "it had 0, so it sorts last in either direction, in name order, as a security " <>
          "without quotes already does; a security whose quotes ended 400 days ago sorted " <>
          "by performance_1y among the securities with a return of 0. A security with a " <>
          "close after the cutoff keeps its figure and its place. No field and no refusal " <>
          "is added (#1525; ADR-0047, amendment of 2026-12-12, point 1)",
        # --- S40 S1 end ---
        # --- S40 F1 begin ---
        "GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview), " <>
          "reworded: fifo_basis said the realized-gains read converts the preview's " <>
          "amounts at each close date. It now says that read takes each closed trade into " <>
          "the base currency by one of two paths and names it in realized_base_source: " <>
          "close_date_rate converts realized_pnl_abs at the rate stored on its close date; " <>
          "settlement_legs, where a sale closes a lot booked in another currency and every " <>
          "booking carries its leg in the base currency, reads the base-currency cash " <>
          "those bookings moved. A franc share imported for 1004.00 EUR and sold through " <>
          "the booking form for 1154.90 EUR reads 153.39 CHF in the preview and 150.90 EUR " <>
          "on the realized-gains read, where the sentence pointed to 161.46 EUR. No field " <>
          "and no figure changes (#1523)",
        # --- S40 F1 end ---
        # --- S40 P2 begin ---
        "GET /api/v1/performance, GET /api/v1/views/:view_id/performance and GET " <>
          "/api/v1/portfolios/:portfolio_id/performance (portfolixir.views.performance, " <>
          "portfolixir.portfolios.performance), new field result: the period's money " <>
          "result, end_value − start_value − net_external_flows over the window, a " <>
          "Decimal string, equal to the contribution read's totals.result for the same " <>
          "scope and window and \"0\" for a window holding no walked day; " <>
          "computation_basis gains assumptions, which states it. Nothing else moves " <>
          "(#1604)"
        # --- S40 P2 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 37,
      # Sprint 37's sprint PR. Each story of the sprint appends its own
      # summary sentence and items between its own markers.
      date: ~D[2026-12-05],
      summary:
        Enum.join(
          [
            # --- S37 A1 begin ---
            "Sprint 37, A1 (#1484, R-003; ADR-0040, amendment of 2026-12-05, points 1 to " <>
              "3): a target plan has one sum. A category's effective target is the sum of " <>
              "its position rows, else its own weight (an explicit 0 included), else the " <>
              "sum of its children's effective targets, and the plan's sum is the root " <>
              "categories' effective targets plus the cash target, so a parent left blank " <>
              "over targeted children counts with them where it counted as 0. GET " <>
              "/api/v1/portfolios/:portfolio_id/allocation " <>
              "(portfolixir.portfolios.allocation) serves that sum, the plan editor shows " <>
              "the same figure, and each category row names its target's source in " <>
              "target_source. Figures move only for a plan with a blank parent over " <>
              "targeted children.",
            # --- S37 A1 end ---
            # --- S37 A2 begin ---
            "Sprint 37, A2 (#1484, R-027; ADR-0040, amendment of 2026-12-05, points 4 to " <>
              "6): the cash target is a share of the whole portfolio and is never scaled. " <>
              "The cash row's drift is its actual weight minus its stored target in every " <>
              "plan, and where a plan sums to less than 100 % a category's or a position's " <>
              "target is compared as target × (1 − cash target) / (sum − cash target), so " <>
              "the targeted categories fill what the cash target leaves, where every " <>
              "target, the cash target included, was divided by the sum. GET " <>
              "/api/v1/portfolios/:portfolio_id/allocation " <>
              "(portfolixir.portfolios.allocation) names the target each drift was measured " <>
              "against in drift_target_weight. Figures move for a plan short of 100 % that " <>
              "carries a cash target and for a cash target alone; a plan that sums to 100 " <>
              "%, and one short of it without a cash target, read as before. Computation " <>
              "version: policy_findings 5 to 6. No endpoint or tool is added.",
            # --- S37 A2 end ---
            # --- S37 A3 begin ---
            "Sprint 37, A3 (#1518, R-012; #1519, R-013; ADR-0023, amendment of 2026-12-05): " <>
              "a row without a target has no drift and no hint, and an explicit 0 % is a " <>
              "target. GET /api/v1/portfolios/:portfolio_id/allocation " <>
              "(portfolixir.portfolios.allocation) serves has_target on every category row " <>
              "and on the cash row, and null for drift_weight and drift_value where it is " <>
              "false, where a row without a target carried its whole actual weight as " <>
              "drift and its positions a quantity that sells all of it. The same unreleased " <>
              "computation version 6 of policy_findings covers it; no finding moves.",
            # --- S37 A3 end ---
            # --- S37 L1 begin ---
            "Sprint 37, L1 (#1531, R-027; R-136; ADR-0027, note of 2026-12-05): the cash " <>
              "target is the view's, not a plan version's. It is stored once per view, " <>
              "applies to every tree and every plan version of it, and is read and written " <>
              "with the cash_target endpoint alone. GET /api/v1/portfolios/:portfolio_id/plans " <>
              "(portfolixir.plans.list) and every answer that carries a plan object serve " <>
              "no cash_target_weight, a copy carries none, and deleting a plan leaves the " <>
              "view's cash target, which keeps steering. The plan editor's cash field " <>
              "moved into a row of its own, the view's, with its own save. No endpoint or " <>
              "tool is added or removed, nothing stored changes and there is no migration."
            # --- S37 L1 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- S37 A1 begin ---
        "GET /api/v1/portfolios/:portfolio_id/allocation " <>
          "(portfolixir.portfolios.allocation), changed: every categories[] row gains " <>
          "target_source, a string or null, where its target_weight comes from: positions " <>
          "(the sum of its position targets), own (its stored weight, an explicit 0 " <>
          "included), children (the sum of its children's effective targets, for a " <>
          "category with neither) or null (no target; target_weight is then 0). A row " <>
          "with children used to carry target_weight 0 and now carries that sum, and its " <>
          "drift_weight and drift_value are measured against it. child_target_sum sums " <>
          "the direct children's effective targets, so a blank child over targeted " <>
          "grandchildren counts into it. top_level_target_sum is the root categories' " <>
          "effective targets plus the cash target (on the currency tree the cash target " <>
          "is not added, as before), where it summed only the roots that store a weight " <>
          "or position targets themselves; unallocated_remainder is 1 minus it, and where " <>
          "the sum is above 0 and below 1 every drift_weight, drift_value and " <>
          "rebalance_quantity is measured against target_weight divided by the new sum " <>
          "(drift_basis allocated_portion, unchanged in meaning). deep_target_sum stays " <>
          "and equals top_level_target_sum minus the cash target; it no longer differs " <>
          "from the sum of the roots. For Core 0.6 and a blank Satellite over 0.25 and " <>
          "0.15, held 60 / 25 / 15: top_level_target_sum 1 (was 0.6), " <>
          "unallocated_remainder 0 (was 0.4), Satellite's target_weight 0.4 with " <>
          "target_source children, and every drift_weight 0 (were -0.4, -0.1667 and -0.1 " <>
          "on the three targeted rows). A blank category below the top level over " <>
          "targeted children gains them too: for Root 1 over a blank Mid over 0.6 and " <>
          "0.3, held 70 / 30, Mid's target_weight is 0.9 with target_source children " <>
          "and its drift_weight 0.1 (were 0 and 1), its positions' rebalance_quantity " <>
          "follows, Root's child_target_sum is 0.9 (was 0), and the plan's sum stays 1. " <>
          "A plan in which no category without a weight or position targets of its own " <>
          "has a targeted child reads as before. GET " <>
          "/api/v1/portfolios/:portfolio_id/policy_findings " <>
          "(portfolixir.portfolios.policy_findings) reads a category's or a security's " <>
          "drift off this read, so a drift rule under such a plan is measured against " <>
          "the new sum, and one on a blank parent over targeted children is evaluated " <>
          "where it was undetermined with no_target (#1484)",
        # --- S37 A1 end ---
        # --- S37 A2 begin ---
        "GET /api/v1/portfolios/:portfolio_id/allocation " <>
          "(portfolixir.portfolios.allocation), changed: every categories[] row, the cash " <>
          "row and every position entry (categories[].positions[] and " <>
          "unassigned.positions[]) gain drift_target_weight, a Decimal string or null: the " <>
          "target its drift_weight was measured against, so drift_weight is the actual " <>
          "weight minus it, and null for a row or an entry without a target (a category " <>
          "whose target_source is null, the cash row without a stored cash target, a " <>
          "position without a position target). The cash row's drift_target_weight is the " <>
          "stored cash target in every plan: it was divided by top_level_target_sum where " <>
          "that sum was above 0 and below 1. A category's and a position's is " <>
          "target_weight × (1 − cash target) / (top_level_target_sum − cash target) where " <>
          "top_level_target_sum is above 0 and below 1 and the categories carry part of it " <>
          "(drift_basis allocated_portion); without a cash target, and on the currency " <>
          "tree, whose cash target is no part of the sum, that is target_weight / " <>
          "top_level_target_sum, as before. At a sum of 1 or above it is target_weight " <>
          "(drift_basis full_plan), as before, and a position target on an unassigned " <>
          "security is compared as stored, as before. drift_basis keeps its two values " <>
          "and says whether a category or position target was scaled, so it reads " <>
          "full_plan for a cash target alone, where it read allocated_portion. drift_value " <>
          "and rebalance_quantity follow drift_weight. Moved figures: for Core 0.55 and a " <>
          "cash target of 0.05, held 95 / 5, Core's drift_target_weight is 0.95 and its " <>
          "drift_weight 0 (was 0.0333), and the cash row's drift_weight 0 (was -0.0333); " <>
          "for a cash target of 0.05 alone with 8 % of cash held, the cash row's " <>
          "drift_weight is 0.03 (was -0.92). A row without a target has no drift_weight " <>
          "(A3, below). GET /api/v1/portfolios/:portfolio_id/position_targets with min_drift " <>
          "(portfolixir.targets.list_positions) and GET " <>
          "/api/v1/portfolios/:portfolio_id/policy_findings " <>
          "(portfolixir.portfolios.policy_findings) read these drifts, so a position's " <>
          "drift_weight there and a drift rule's value move with them under a plan short " <>
          "of 100 % that carries a cash target; a drift finding's " <>
          "computation_basis.source states the arithmetic, and policy_findings is " <>
          "computed again under computation version 6 (#1484)",
        "GET /api/v1/portfolios/:portfolio_id/position_targets with min_drift " <>
          "(portfolixir.targets.list_positions), changed: every position_targets[] row " <>
          "gains drift_target_weight, a Decimal string, beside drift_weight: the target " <>
          "that drift was measured against, as the allocation read serves it on the " <>
          "position's entry, so drift_weight is the security's actual weight minus it and " <>
          "not minus the row's target_weight under a plan short of 100 %. For position " <>
          "targets of 0.3, 0.1 and 0.1 with a cash target of 0.2, each held at its " <>
          "target_weight, the first row carries target_weight 0.3, drift_target_weight " <>
          "0.48 and drift_weight -0.18. drift_basis names the field. Without min_drift a " <>
          "row carries neither, as before (#1484)",
        # --- S37 A2 end ---
        # --- S37 A3 begin ---
        "GET /api/v1/portfolios/:portfolio_id/allocation " <>
          "(portfolixir.portfolios.allocation), changed: every categories[] row and the " <>
          "cash row gain has_target, a boolean: true where the plan gives the row a " <>
          "target, a stored 0 included (a category whose target_source is positions, own " <>
          "or children; the cash row where a cash target is stored), false otherwise and " <>
          "for every row without a plan. drift_weight and drift_value become nullable on " <>
          "both: null where has_target is false, where they were the row's actual_weight " <>
          "and market_value, a drift against a target of 0. target_weight stays 0 there. " <>
          "A position entry without a position target in such a category carries null " <>
          "for drift_value and rebalance_quantity, where it carried its whole " <>
          "market_value and quantity; one with a position target keeps its own " <>
          "drift_weight, drift_value and rebalance_quantity. A row with a stored target " <>
          "of 0 keeps has_target true, its actual_weight as drift_weight, and its " <>
          "positions' hints. min_drift never returns a row whose has_target is false, " <>
          "where it returned one held above the threshold; categories_total still counts " <>
          "it. computation_basis.gaps names the case. An agent that summed drift_weight " <>
          "or drift_value over all rows reads null where it read the row's weight or " <>
          "value: skip a row whose has_target is false. For Core 1 and a held Loose the " <>
          "plan does not name, 500 each: Loose's drift_weight null (was 0.5), drift_value " <>
          "null (was 500), its position's rebalance_quantity null (was 10, all of it); " <>
          "the cash row without a stored cash target reads null for both (was its " <>
          "actual_weight). GET /api/v1/portfolios/:portfolio_id/policy_findings " <>
          "(portfolixir.portfolios.policy_findings) answers as before: a drift rule on a " <>
          "category without a target stays undetermined with no_target, and one on a " <>
          "stored 0 is evaluated (#1518, #1519)",
        # --- S37 A3 end ---
        # --- S37 L1 begin ---
        "GET /api/v1/portfolios/:portfolio_id/plans (portfolixir.plans.list), removed: " <>
          "cash_target_weight on every plan object, and so on the answers of POST " <>
          "/api/v1/plans/:id/duplicate (portfolixir.plans.duplicate), POST " <>
          "/api/v1/plans/:id/activate (portfolixir.plans.activate), PATCH /api/v1/plans/:id " <>
          "(portfolixir.plans.rename) and DELETE /api/v1/plans/:id (portfolixir.plans.delete). " <>
          "It was null on every version a door wrote, because no route, screen or tool " <>
          "stored a cash target on a version, and carried the figure only on the row " <>
          "whose classification_id is null, the row a view's cash target is stored on. " <>
          "The cash target is the view's: read it with GET " <>
          "/api/v1/portfolios/:portfolio_id/cash_target (portfolixir.portfolios.cash_target) " <>
          "and write it with the PUT (portfolixir.portfolios.set_cash_target), each with " <>
          "the optional view; both answer as before. The duplicate copies no cash target " <>
          "(it copied the version's unused column), and a plan object keeps id, " <>
          "portfolio_id, view_id, classification_id, name and status. The delete leaves " <>
          "the view's cash target: where one is stored, GET " <>
          "/api/v1/portfolios/:portfolio_id/allocation (portfolixir.portfolios.allocation) " <>
          "keeps has_plan true for every tree of the view after it, and its cash row " <>
          "keeps has_target true and its drift against that target; a PUT of null to " <>
          "cash_target clears it. This is as the delete behaved before; its description " <>
          "promised actual-only and now says what stays. An agent that read " <>
          "cash_target_weight off a plan object reads it off the cash_target endpoint " <>
          "of the plan's view_id (#1531)",
        "DELETE /api/v1/plans/:id (portfolixir.plans.delete), POST " <>
          "/api/v1/plans/:id/duplicate (portfolixir.plans.duplicate), POST " <>
          "/api/v1/plans/:id/activate (portfolixir.plans.activate) and PATCH " <>
          "/api/v1/plans/:id (portfolixir.plans.rename), changed: 404 for the id of the " <>
          "row whose classification_id is null. That row is where a view's cash target " <>
          "is stored and no version of a tree; the plans read still lists it. The four " <>
          "answered 200, and 201 for the duplicate: the delete took the view's cash " <>
          "target with the row, against its description, and a copy of the row, " <>
          "activated, archived the row and so took the view's cash target as well. " <>
          "Nothing is written by the refused call. The cash target is written and " <>
          "cleared with PUT /api/v1/portfolios/:portfolio_id/cash_target " <>
          "(portfolixir.portfolios.set_cash_target) alone, and the row goes with its " <>
          "view. A version of a tree answers as before (the closing act of Sprint 37)"
        # --- S37 L1 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 36,
      # Sprint 35's sprint PR. Each story of the sprint appends its own
      # summary sentence and items between its own markers.
      date: ~D[2026-12-04],
      summary:
        Enum.join(
          [
            # --- S35 L1 begin ---
            "Sprint 35, L1 (#1493, N-05): an update of a buy or sell that stores its cash " <>
              "and is booked in its cash account's and its security's currency is refused " <>
              "on gross_amount when the cash misses quantity × price ± fees and taxes, a " <>
              "settlement_amount sent beside it or not (PATCH /api/v1/transactions/:id and " <>
              "portfolixir.transactions.update), where a settlement_amount let it pass; a " <>
              "cross-currency trade keeps ADR-0015's settlement guard. GET " <>
              "/api/v1/transactions/cash_mismatch (portfolixir.transactions.cash_mismatch) " <>
              "now lists such a trade stored with a settlement_amount before the fix, never " <>
              "rewritten.",
            # --- S35 L1 end ---
            # --- S35 P1 begin ---
            "Sprint 35, P1 (R-005, #1511; ADR-0050 §16 invariant 12, its note of " <>
              "2026-12-04): the depot merge preview folds each position's figures over " <>
              "what the holdings read folds, every booking of the security in the " <>
              "portfolio in every depot and cut at today, so shares transferred in from a " <>
              "third depot carry their cost and a booking dated ahead is not counted; its " <>
              "plan_digest covers those rows too. No field is added or removed.",
            # --- S35 P1 end ---
            # --- S35 P2 begin ---
            "Sprint 35, P2 (R-006, #1512; R-016, #1522; ADR-0050 §16 invariants 9 and " <>
              "12, its note of 2026-12-04): the cash merge preview states a collapsed " <>
              "trade's position change as the holdings read moves it, through the " <>
              "portfolio's splits and cut at today, and lists a flow across a view's " <>
              "boundary by the rule of the depot and the security merge; its flow_changes " <>
              "entries gain view_id. The depot merge preview's other_depots and the " <>
              "security merge preview's positions count a booking from its date (#1584).",
            # --- S35 P2 end ---
            # --- S35 L2 begin ---
            "Sprint 35, L2 (#1494, N-06): a move onto a group node of the built-in " <>
              "asset-class tree is refused, so no security stores a group's key as its " <>
              "asset_class; GET /api/v1/securities (portfolixir.securities.list) takes " <>
              "data_quality=asset_class_outside_set, the securities stored with an " <>
              "asset_class none of the classes, listed with a note and a remedy, never " <>
              "rewritten.",
            # --- S35 L2 end ---
            # --- S35 closing act (merges) begin ---
            "Sprint 35, closing act (merges; ADR-0050 §7, §16 invariant 12): the depot " <>
              "merge preview's other_depots lists every other depot's position whose " <>
              "figures the merge restates, without a collapse too, with its four figures " <>
              "before and after. The cash merge preview no longer lists a position a " <>
              "collapse leaves where it is (a quantity_change of 0). The security merge " <>
              "preview's FIFO restatement counts a booking from its date, as the " <>
              "realized-gains read does (#1585).",
            # --- S35 closing act (merges) end ---
            # --- S35 closing act begin ---
            "Sprint 35's closing act (#1493): a PATCH that books a cross-currency buy or sell " <>
              "with its settlement_amount and a gross_amount in one currency (its security_id " <>
              "or currency_code moved to its cash account's) is refused on gross_amount when " <>
              "the kept or stated cash misses quantity × price ± fees and taxes, a figure " <>
              "changed or not."
            # --- S35 closing act end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- S35 L1 begin ---
        "PATCH /api/v1/transactions/:id (portfolixir.transactions.update), changed: on a " <>
          "buy or sell storing gross_amount whose currency_code is its cash account's and " <>
          "its security's, a settlement_amount no longer exempts the patch from the " <>
          "stated-cash rule (ADR-0053, amendment of 2026-11-02): a patch of quantity, " <>
          "price, fees, taxes or buy/sell must state gross_amount, and a stated " <>
          "gross_amount must agree with quantity × price ± fees and taxes, else 422 on " <>
          "errors.gross_amount (\"does not match quantity × price, fees and taxes — " <>
          "expected …\" or \"is required when …\"); a cross-currency trade with its " <>
          "settlement_amount is the settlement guard's, unchanged (#1493)",
        "GET /api/v1/transactions/cash_mismatch (portfolixir.transactions.cash_mismatch), " <>
          "changed: rows are every buy or sell with a gross_amount and either no " <>
          "settlement_amount or a currency_code equal to its cash account's and its " <>
          "security's, so a one-currency trade stored with a settlement_amount whose cash " <>
          "misses its figures is listed; the row shape is unchanged and note says the " <>
          "scope (#1493)",
        # --- S35 L1 end ---
        # --- S35 P1 begin ---
        "GET /api/v1/securities_accounts/:id/merge_preview " <>
          "(portfolixir.securities_accounts.merge_preview), changed: in both outcomes, " <>
          "positions[].source, .target and .after (quantity, cost_basis, avg_cost, " <>
          "realized_result) fold every booking of the security in the portfolio, a third " <>
          "depot's included, through the portfolio's splits and counted from each " <>
          "booking's date, and equal GET /api/v1/portfolios/:id/holdings before the apply " <>
          "and right after it: shares that came by a transfer from a third depot carry the " <>
          "cost they had there instead of 0, and a booking dated after today is no longer " <>
          "in the figure; positions_basis says so. plan_digest also covers those rows, so " <>
          "an edit to a third depot's booking of an affected security makes POST " <>
          "/api/v1/securities_accounts/:id/merge (portfolixir.securities_accounts.merge) " <>
          "answer 409 plan_changed",
        # --- S35 P1 end ---
        # --- S35 P2 begin ---
        "GET /api/v1/cash_accounts/:id/merge_preview " <>
          "(portfolixir.cash_accounts.merge_preview), changed: in " <>
          "outcome_by_collapse_key_equal.true, positions[].quantity_change is what GET " <>
          "/api/v1/portfolios/:id/holdings moves by across the apply, the fold of every " <>
          "booking of the security in the portfolio through its splits and counted from " <>
          "each booking's date, where it was the collapsed booking's own units (a buy of 3 " <>
          "before a 2:1 split now says -6, not -3; one dated after today says 0) (R-006, " <>
          "#1512). flow_changes[] gains view_id (null but for boundary_removed) and lists " <>
          "kind boundary_removed for a collapsed buy, sell or cash transfer with exactly " <>
          "one leg in view view_id: cash_account_id the trade's cash account or the " <>
          "transfer's in-view account, change the booked value that view's flow no longer " <>
          "carries (R-016, #1522); removed and absorbed are unchanged. plan_digest also " <>
          "covers every booking in the portfolio of a security a collapsed trade names, so " <>
          "an edit to one makes POST /api/v1/cash_accounts/:id/merge " <>
          "(portfolixir.cash_accounts.merge) answer 409 plan_changed",
        "GET /api/v1/securities_accounts/:id/merge_preview " <>
          "(portfolixir.securities_accounts.merge_preview), changed: other_depots[] " <>
          "quantity_before and quantity_after are the holdings read's quantity, a booking " <>
          "dated after today no longer counted (S35 P2)",
        "GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview), " <>
          "changed: in both outcomes, positions[].source, .target and .after (quantity, " <>
          "cost_basis, avg_cost, realized_result) count a booking from its date, as GET " <>
          "/api/v1/portfolios/:id/holdings does, so one dated after today is no longer in " <>
          "the figure; positions_basis says so (#1584)",
        # --- S35 P2 end ---
        # --- S35 L2 begin ---
        "GET /api/v1/securities (portfolixir.securities.list), changed: data_quality " <>
          "takes asset_class_outside_set, every security, benchmarks and retired ones " <>
          "included, whose stored asset_class is none of the asset classes (a group " <>
          "node's key such as leverage_products, which a move stored before #1494 " <>
          "refused it, or any other code a write refuses); the rows carry the stored " <>
          "asset_class, and the envelope adds note and remedy (set each one's class with " <>
          "PATCH /api/v1/securities/:id, portfolixir.securities.update; nothing is " <>
          "changed automatically); holding_status=held gives the Overview's count. An " <>
          "unknown data_quality value still answers 422. The tool's description names the " <>
          "set in fewer bytes elsewhere (#1494)",
        # --- S35 L2 end ---
        # --- S35 closing act (merges) begin ---
        "GET /api/v1/securities_accounts/:id/merge_preview " <>
          "(portfolixir.securities_accounts.merge_preview), changed: in both outcomes, " <>
          "other_depots[] lists every position (securities_account_id, security_id) of a " <>
          "depot other than the two whose figures the merge restates — a transfer between " <>
          "it and the source then carries the target's running average, a collapsed " <>
          "transfer removes its leg — where it listed only a third depot a collapsed " <>
          "transfer names; each entry adds currency_code, before and after (quantity, " <>
          "cost_basis, avg_cost, realized_result, as positions[] states them), equal to " <>
          "GET /api/v1/portfolios/:id/holdings before the apply and right after it; " <>
          "quantity_before and quantity_after stay; a position the merge leaves as it is " <>
          "is not listed; positions_basis says so (S35 closing act)",
        "GET /api/v1/cash_accounts/:id/merge_preview " <>
          "(portfolixir.cash_accounts.merge_preview), changed: " <>
          "outcome_by_collapse_key_equal.true.positions[] leaves out a position whose " <>
          "quantity_change is 0 — a collapsed trade dated after today, which the holdings " <>
          "read does not count yet — where it listed it with \"0\", as the depot merge " <>
          "preview lists only the positions it restates (S35 closing act)",
        "GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview), " <>
          "changed: in both outcomes, fifo_realized (years, open_lots, unmatched_sells, " <>
          "unavailable_trades, unchanged) matches each side's trades dated up to today, as " <>
          "GET /api/v1/realized_gains and GET /api/v1/securities/:id/trades do, so a buy or " <>
          "sale dated after today no longer moves it and its after-figures equal the " <>
          "realized-gains read right after the apply; fifo_basis says so (#1585)",
        # --- S35 closing act (merges) end ---
        # --- S35 closing act begin ---
        "PATCH /api/v1/transactions/:id (portfolixir.transactions.update), changed: a " <>
          "patch of a buy or sell storing gross_amount and a cross-currency " <>
          "settlement_amount that leaves it booked in one currency, its currency_code its " <>
          "cash account's and its security's (a new security_id, a new currency_code), " <>
          "answers 422 on errors.gross_amount (\"does not match quantity × price, fees and " <>
          "taxes — expected …\") when the gross_amount it keeps or states misses the new " <>
          "quantity × price ± fees and taxes, even when no figure changed, where it " <>
          "answered 200 and stored the mismatch; state the cash the figures give (and a " <>
          "settlement_amount the settlement guard relates to it). A patch that keeps the " <>
          "trade cross-currency is the settlement guard's, unchanged (S35 " <>
          "closing act)"
        # --- S35 closing act end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 35,
      # Sprint 34's sprint PR. Dated as entry 34 is: a date is never in the
      # future, and since= before it returns both. Each story of the sprint
      # appends its own summary sentence and items between its own markers.
      date: ~D[2026-12-03],
      summary:
        Enum.join(
          [
            # --- S34 C1 begin ---
            "Sprint 34, C1 (ADR-0062's amendment of 2026-12-03): the widget catalogue " <>
              "offers the size M for four more kinds, data_quality, due, off_target and " <>
              "movers, so a layout may place them at M; no endpoint or tool is added and no " <>
              "served figure moves.",
            # --- S34 C1 end ---
            # --- S34 closing act begin ---
            "The catalogue's grid.size_rule now says that a size of a kind is one content " <>
              "at every width (ADR-0062's amendment of 2026-12-03, point 1), replacing " <>
              "\"each size of a kind shows more of the same\"."
            # --- S34 closing act end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- S34 C1 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), changed: widgets[].sizes of " <>
          "data_quality, due, off_target and movers name M, so POST /api/v1/dashboards " <>
          "and PUT /api/v1/dashboards/:id (portfolixir.dashboards.put) take it for them",
        # --- S34 C1 end ---
        # --- S34 closing act begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), changed: grid.size_rule's text " <>
          "says one content per size at every width"
        # --- S34 closing act end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 34,
      # Sprint 33's sprint PR. Dated after entry 33, because since=
      # compares strictly after a date. Each story of the sprint appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-12-03],
      summary:
        Enum.join(
          [
            # --- S33 L1 begin ---
            "Sprint 33, L1 (#1490, N-02): a cash transfer between two cash accounts of " <>
              "different currencies is refused on every write path (POST and PATCH " <>
              "/api/v1/transactions, portfolixir.transactions.create and .update, and the " <>
              "Portfolio Performance import), a settlement_fx_rate or not, where it was " <>
              "accepted with a rate; trades keep ADR-0015's settlement. The transfers stored " <>
              "before are listed by the new read-only GET " <>
              "/api/v1/transactions/cross_currency_transfer " <>
              "(portfolixir.transactions.cross_currency_transfer), never rewritten. No " <>
              "served figure moves.",
            # --- S33 L1 end ---
            # --- S33 D3 begin ---
            "Sprint 33, D3 (#1510; ADR-0027's amendment of 2026-12-03): in a view, a " <>
              "trade's fees and taxes are a transaction cost when its shares are in the " <>
              "view, wherever its cash account is, which is exactly when they lowered the " <>
              "view's return. For a snapshot bound to a view, the comparison's " <>
              "transaction_costs, real_ttwror_before_costs and cost_recovery move where a " <>
              "trade straddles the view; the contribution read with view= and a view's " <>
              "contribution move a position's costs and net_flows for a trade whose shares " <>
              "are in the view and whose cash account is not, its contribution unchanged. " <>
              "Unscoped figures and the benchmark comparison's costs_paid (ADR-0046) do not " <>
              "move. Computation versions: performance_analysis and " <>
              "performance_view_analysis 5 to 6, performance_contribution and " <>
              "performance_view_contribution 7 to 8, performance_bands and " <>
              "performance_view_bands 3 to 4; a value stored under the old version is not " <>
              "served. No endpoint or tool is added.",
            # --- S33 D3 end ---
            # --- S33 L2 begin ---
            "Sprint 33, L2 (#1491, N-03): the Portfolio Performance CSV import reads a " <>
              "number only in German notation (-?([1-9]\\d{0,2}(\\.\\d{3})+|\\d+)(,\\d+)?, " <>
              "a dot only between groups of three digits, the first not starting with 0, a " <>
              "comma before the decimals); a " <>
              "Stück, Kurs, Betrag, Gebühren, Steuern or Gesamtpreis cell in any other " <>
              "notation is the row error \"number <cell> cannot be read or is out of " <>
              "range\", naming the cell as written, where it was booked at a guess " <>
              "(1,234.56 as 1.23456, 1.5 as 15, 12.34 as 1234, 0.125 as 125), so a file " <>
              "that imported before may now show row errors. A cell valid in both notations " <>
              "(1.500) still reads as German. The import_converter prompt says such a " <>
              "number is refused, where it said a dot is always read as a thousands " <>
              "separator. No endpoint or tool is added; no served figure moves.",
            # --- S33 L2 end ---
            # --- S33 L3 begin ---
            "Sprint 33, L3 (#1492, N-04): on a new tax statement snapshot (POST " <>
              "/api/v1/tax/statement_snapshots, portfolixir.tax_snapshots.create), a " <>
              "church_tax_rate the caller sends is stored as sent, 0 included, where an " <>
              "explicit 0 was replaced by the holder's profile rate in force at as_of and " <>
              "stored and journaled as that rate; a church_tax_withheld above 0 beside an " <>
              "explicit rate of 0 is now refused (422 errors.church_tax_withheld), where it " <>
              "was accepted against a liable profile. An absent, null, empty or blank rate " <>
              "still takes the profile's (a blank one took 0). On a correction (PATCH " <>
              "/api/v1/tax/statement_snapshots/:id, portfolixir.tax_snapshots.update) a " <>
              "null, empty or blank rate keeps the frozen rate, where an empty or blank " <>
              "one stored 0. No endpoint or tool is added; no served figure moves.",
            # --- S33 L3 end ---
            # --- S33 D4 begin ---
            "Sprint 33, D4 (#1509, R-002 with R-093; ADR-0004's amendment of 2026-12-03): " <>
              "a booking counts from its date. Every current read folds the bookings dated " <>
              "up to today, the server's day in its time zone (UTC when TZ is empty): the " <>
              "cash balances, the positions, the holdings and their cost basis, the held " <>
              "set, the FIFO lots and closed trades, the trade-price fallback, and what is " <>
              "built on them (the valuation's total_value, total_cash and total_with_cash, " <>
              "the allocation, the risk lens, the policy findings, the reconcile, the " <>
              "negative-holdings check, a bond's nominal held), so the valuation's " <>
              "total_with_cash equals the performance's end_value for the same bookings. A " <>
              "booking dated ahead moves these figures only on its day; nothing is refused " <>
              "or rewritten. The tax staleness count stops at today, as its basis says " <>
              "(R-093). The new read-only GET /api/v1/transactions/dated_ahead " <>
              "(portfolixir.transactions.dated_ahead) names every booking dated after today. " <>
              "Computation version: policy_findings 3 to 4. The walk does not move.",
            "Sprint 33 closing act, lane D: where a split row is dated after today, the " <>
              "dated_ahead read's remedy and the history note add that a split refuses the " <>
              "date edit and is deleted whole (DELETE /api/v1/splits/:transaction_id) and " <>
              "booked again (POST /api/v1/splits).",
            # --- S33 D4 end ---
            # --- S33 D5 begin ---
            "Sprint 33, D5 (#1508, R-001 with R-138; ADR-0010's amendment of 2026-12-03): " <>
              "a security's price on a day is one rule, read by the valuation for today and " <>
              "by the performance walk for each day: the newest observation dated up to it " <>
              "wins (a close above 0, a priced buy or sell, or a priced delivery where " <>
              "nothing priced the security before it), and on one day a close wins over a " <>
              "booking's price; the valuation reads the bookings of every portfolio, the walk " <>
              "the walked portfolio's own. A position bought or sold after its last close is " <>
              "now valued at that trade's price, and one that came in by a priced delivery " <>
              "with no close at its booked price, where the valuation took the latest close " <>
              "or valued it at nothing, so the valuation's total_with_cash equals the " <>
              "performance's end_value for the same bookings. The latest price, " <>
              "price_source and price_date of a holding, an open lot, a category member and " <>
              "a bond's current yield move with it, and so do the totals, the allocation and " <>
              "the policy findings built on them. The walk's figures do not move; the basis " <>
              "sentences of the walk's reads now state the rule. Computation version: " <>
              "policy_findings 4 to 5. No endpoint or tool is added.",
            "Sprint 33 closing act, lane D: a split counts from its date in the display " <>
              "basis too, so a split dated after today no longer divides today's price " <>
              "(a holding's latest_price, the valuation's totals, a security's latest close) " <>
              "while the quantity is still the pre-split one, and the walk no longer " <>
              "multiplies a provider-adjusted close back up by it; computation versions " <>
              "benchmark_comparison 5 to 6 and portfolio_metrics 3 to 4. The valuation " <>
              "converts today's figure at the newest rate dated on or before today, as the " <>
              "walk does, so a rate stored for tomorrow moves neither a foreign position, a " <>
              "foreign cash balance nor total_with_cash before its day. A buy or an " <>
              "inbound delivery priced at 0 or below (a free allotment, a spin-off) is no " <>
              "price observation in either engine, as a close of 0 is none, where it priced " <>
              "the whole position at 0; a sell or an outbound delivery at 0 (a write-off) " <>
              "still is. The valuation and the walk move for a position held after such a " <>
              "booking (it keeps its close, or is unvalued with no price where nothing else " <>
              "priced it); its flow at the booked price does not move. No computation " <>
              "version moves again: every analytic reading these figures has moved this " <>
              "sprint."
            # --- S33 D5 end ---
          ],
          " "
        ),
      endpoints: [
        # --- S33 L1 begin ---
        "GET /api/v1/transactions/cross_currency_transfer",
        # --- S33 L1 end ---
        # --- S33 D4 begin ---
        "GET /api/v1/transactions/dated_ahead"
        # --- S33 D4 end ---
      ],
      tools: [
        # --- S33 L1 begin ---
        "portfolixir.transactions.cross_currency_transfer",
        # --- S33 L1 end ---
        # --- S33 D4 begin ---
        "portfolixir.transactions.dated_ahead"
        # --- S33 D4 end ---
      ],
      parameters: [
        # --- S33 L1 begin ---
        "POST /api/v1/transactions and PATCH /api/v1/transactions/:id " <>
          "(portfolixir.transactions.create, portfolixir.transactions.update), changed: a " <>
          "cash_transfer whose cash_account_id and counter_cash_account_id hold different " <>
          "currencies answers 422 errors.cash_account_id [\"holds USD and the receiving " <>
          "account EUR: a cash transfer moves one amount between two accounts of one " <>
          "currency\"], a settlement_fx_rate or not (it was accepted with one); a " <>
          "cash_transfer whose sending account is in another currency than currency_code " <>
          "answers errors.cash_account_id [\"must match the transaction currency (EUR)\"] " <>
          "where it answered errors.settlement_fx_rate; a PATCH runs the check when it " <>
          "changes type, currency_code, gross_amount or either account, so a stored such " <>
          "transfer still takes a notes-only edit; the same refusal ends a Portfolio " <>
          "Performance import's apply on the row (#1490)",
        "GET /api/v1/transactions/cross_currency_transfer " <>
          "(portfolixir.transactions.cross_currency_transfer), new, no parameter: {as_of, " <>
          "note, remedy, rows}, every stored cash_transfer whose two accounts hold different " <>
          "currencies. Each row: id, portfolio_id, date, currency_code, gross_amount and " <>
          "settlement_fx_rate (Decimal strings; the rate is never applied to a transfer, " <>
          "null where none is stored), cash_account_id, cash_account_name, " <>
          "cash_account_currency_code, counter_cash_account_id, counter_cash_account_name " <>
          "and counter_cash_account_currency_code; ordered by date, then id. remedy: " <>
          "delete the transfer (DELETE /api/v1/transactions/:id) and book what happened, " <>
          "for example a removal and a deposit, each in its account's currency; nothing is " <>
          "rewritten. The tool's arrival raises each profile's schema budget by its own " <>
          "581 bytes; transactions.rate_only's description drops two parentheses (#1490)",
        "GET /api/v1/transactions/cross_currency_transfer " <>
          "(portfolixir.transactions.cross_currency_transfer), added in the closing act: " <>
          "each row's settlement_amount, the stored cash as a Decimal string (null where " <>
          "none is stored), beside settlement_fx_rate: the cash the operator most likely " <>
          "meant to move, for the remedy's removal and deposit. The tool's description " <>
          "names it at its 581 bytes",
        # --- S33 L1 end ---
        # --- S33 D3 begin ---
        "GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison " <>
          "(portfolixir.snapshots.comparison), added: basis.costs_scope, the rule whose " <>
          "trades' fees and taxes left the return; changed for a snapshot bound to a view: " <>
          "transaction_costs, real_ttwror_before_costs and cost_recovery count a trade's " <>
          "fees and taxes when its shares are in the view, where they counted them when its " <>
          "cash account was",
        "GET /api/v1/portfolios/:portfolio_id/performance/contribution with view=, " <>
          "GET /api/v1/views/:view_id/performance/contribution " <>
          "(portfolixir.portfolios.contribution, portfolixir.views.contribution): changed: " <>
          "a trade whose shares are in the view and whose cash account is not carries its " <>
          "fees and taxes as its position's costs, and its net_flows are the boundary flow " <>
          "less them, so the positions' costs sum to the walk's trade costs; contribution " <>
          "does not move; computation_basis.assumptions says so",
        "GET /api/v1/portfolios/:portfolio_id/performance/bands with view=, " <>
          "GET /api/v1/views/:view_id/performance/bands " <>
          "(portfolixir.portfolios.bands, portfolixir.views.bands): changed: such a trade's " <>
          "fees and taxes leave its security's band and fall on the cash band, as for a " <>
          "trade wholly inside the view",
        # --- S33 D3 end ---
        # --- S33 L2 begin ---
        "The MCP prompt import_converter (prompts/get; MCP only, no route serves a prompt), " <>
          "no tool changed: its number rule says a dot is only ever a thousands separator, " <>
          "before a group of exactly three digits, and a number in any other notation, such " <>
          "as 1.5, 12.34 or 1,234.56, is refused, the preview listing its row as one it " <>
          "cannot book, where it said a dot is always read as a thousands separator, so 1.5 " <>
          "means fifteen. Its name and argument are unchanged (#1491)",
        # --- S33 L2 end ---
        # --- S33 L3 begin ---
        "POST /api/v1/tax/statement_snapshots (portfolixir.tax_snapshots.create), changed: " <>
          "statement_snapshot.church_tax_rate counts as supplied when the key is sent with a " <>
          "value, so 0 or 0.00 as a decimal string is stored as 0 against a liable profile, " <>
          "where the profile's rate (for example 0.0900) was stored; with " <>
          "church_tax_withheld above 0 it answers 422 errors.church_tax_withheld [\"must be " <>
          "0 when the church-tax rate is 0\"], where it answered 201. Omitted, null, an " <>
          "empty string or a blank one (spaces, a tab) still takes the holder's profile in " <>
          "force at as_of, where a blank one stored 0 and could answer 422 " <>
          "errors.church_tax_withheld; PATCH /api/v1/tax/statement_snapshots/:id " <>
          "(portfolixir.tax_snapshots.update), changed: a null, empty or blank " <>
          "church_tax_rate keeps the frozen rate, where an empty or blank one stored 0 " <>
          "(and with church_tax_withheld above 0 answered 422) and null answered 422 " <>
          "errors.church_tax_rate; a sent 0 is stored as before. " <>
          "No tool's schema or description changes (#1492)",
        # --- S33 L3 end ---
        # --- S33 D4 begin ---
        "GET /api/v1/portfolios/:portfolio_id/valuation, GET /api/v1/views/:view_id/" <>
          "valuation, GET /api/v1/valuation, GET /api/v1/portfolios/:portfolio_id/holdings, " <>
          "GET /api/v1/cash_accounts (balance), GET /api/v1/securities/:security_id/trades, " <>
          "the allocation, risk and policy_findings reads, POST /api/v1/holdings/reconcile, " <>
          "GET /api/v1/holdings/negative and GET /api/v1/securities?holding_status=held (their " <>
          "portfolixir.* tools), changed: a booking dated after today counts from its date, " <>
          "where it counted at once, so a deposit, a buy or any booking dated after today " <>
          "is in no balance, position, holding, lot, trade price or total until its day " <>
          "(#1509)",
        "GET /api/v1/tax/statement_snapshots/:id, GET /api/v1/tax/trim_budget and GET " <>
          "/api/v1/portfolios/:portfolio_id/allocation?tax_context=true (their tools), " <>
          "changed: staleness.activity_since_count and activity_warning count the bookings " <>
          "dated after the statement's as_of up to today, where a booking dated after today " <>
          "counted (R-093, #1509)",
        "GET /api/v1/transactions/dated_ahead (portfolixir.transactions.dated_ahead), new, " <>
          "no parameter: {as_of, time_zone, note, remedy, rows}, every stored booking dated " <>
          "after as_of (today, the server's day; time_zone the zone its clock runs in, null " <>
          "when none is named, UTC when TZ is empty). Each row: id, portfolio_id, type, " <>
          "date, days_ahead, currency_code, gross_amount, quantity and price (Decimal " <>
          "strings, null where the kind stores none), security_id, security_name, " <>
          "cash_account_id and securities_account_id; ordered by date, then id. remedy: " <>
          "correct a mistyped date (PATCH /api/v1/transactions/:id); a value-dated booking " <>
          "is correct as it stands; nothing is refused or rewritten. The tool's arrival " <>
          "raises each profile's schema budget by its own 573 bytes; " <>
          "transactions.rate_only's description reads \"with a settlement_fx_rate, no " <>
          "gross_amount\" (#1509)",
        "GET /api/v1/transactions/dated_ahead (portfolixir.transactions.dated_ahead), " <>
          "changed in the closing act: where a split row is listed, remedy adds \"A split " <>
          "refuses that edit: it is deleted whole (DELETE /api/v1/splits/:transaction_id, " <>
          "from any of its rows) and booked again with its date (POST /api/v1/splits).\"; " <>
          "without one it is unchanged. The tool's description names splits.delete and " <>
          "splits.create for a split, at its 573 bytes",
        # --- S33 D4 end ---
        # --- S33 D5 begin ---
        "GET /api/v1/portfolios/:portfolio_id/valuation, GET /api/v1/views/:view_id/" <>
          "valuation and GET /api/v1/valuation (portfolixir.portfolios.valuation, " <>
          "portfolixir.views.valuation), changed: a position's latest_price, " <>
          "price_source and price_date are its price on today, the newest of its latest " <>
          "close and the priced buys, sells and seeding deliveries of any portfolio, a " <>
          "close first on one day, where the latest close always won and a priced " <>
          "delivery with no close priced nothing; total_value and total_with_cash move " <>
          "with them; valuation_note and price_flags_note state the rule in \"Price: the " <>
          "newest close or booked price of any portfolio (ADR-0010).\" (#1508)",
        "GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list), GET " <>
          "/api/v1/securities/:security_id/trades (portfolixir.trades.list), GET " <>
          "/api/v1/portfolios/:portfolio_id/category-results, GET " <>
          "/api/v1/views/:view_id/category-results and GET /api/v1/category-results " <>
          "(portfolixir.portfolios.category_results) and a bond's reading on GET " <>
          "/api/v1/securities/:id, changed: a row's latest_price, price_source and " <>
          "price_date, and what is built on them, follow the same price on today; the " <>
          "holdings' price basis, the category results' price rule and the bond's " <>
          "current_yield basis state it; the three tools' descriptions name it, where they " <>
          "said quote, else last own trade price (#1508)",
        "GET /api/v1/portfolios/:portfolio_id/performance, its /contribution and /bands, " <>
          "GET /api/v1/views/:view_id/performance/contribution and /bands, GET " <>
          "/api/v1/performance/contribution and /bands, and the movers reads (their " <>
          "portfolixir.* tools), changed: computation_basis.gaps states the price on a " <>
          "day the walk reads (\"a security's price on a day is its newest observation " <>
          "dated on or before it ...\"), where it named the trade-price seed; no walked " <>
          "figure moves (#1508)",
        "The valuation reads, the holdings, GET /api/v1/securities/:security_id/quotes " <>
          "(adjusted) and the reads built on a security's display-basis closes (their " <>
          "portfolixir.* tools), changed in the closing act: a split dated after today " <>
          "takes no part in the display basis until its day, where it divided today's " <>
          "closes and booked prices while the quantity was still the pre-split one; the " <>
          "performance reads, the benchmark comparison and the risk metrics move for a " <>
          "provider-adjusted close of such a security, which the walk no longer multiplies " <>
          "back up by that split",
        "GET /api/v1/portfolios/:portfolio_id/valuation, GET /api/v1/views/:view_id/" <>
          "valuation, GET /api/v1/valuation and the reads built on them (their " <>
          "portfolixir.* tools), changed in the closing act: a position's market_value " <>
          "in the base currency, a cash balance's value in it and total_with_cash convert " <>
          "at the newest rate dated on or before today, where a rate dated tomorrow (which " <>
          "the market-data bounds store) was taken; the performance's end_value already " <>
          "did, so the two agree",
        "The valuation reads, the holdings, the trades, category-results and bond reads, " <>
          "and GET /api/v1/portfolios/:portfolio_id/performance with its /contribution and " <>
          "/bands and the view and movers reads (their portfolixir.* tools), changed in the " <>
          "closing act: a buy or an inbound delivery priced at 0 or below no longer sets " <>
          "latest_price, price_source and price_date or the walk's price of the day; a " <>
          "position held after one keeps its earlier price, or is unvalued " <>
          "(unvalued_reason no_price) where nothing else priced it, where it was valued " <>
          "at 0. A sell or an outbound delivery at 0 still prices the rest; the flow at " <>
          "the booked price and computation_basis.gaps do not change"
        # --- S33 D5 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 33,
      # Sprint 32's sprint PR. Dated after entry 32, because since=
      # compares strictly after a date. Each story of the sprint appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-11-25],
      summary:
        Enum.join(
          [
            # --- S32 E3 begin ---
            "Sprint 32, E3 (ADR-0062's amendment of 2026-11-25, point 2): PUT " <>
              "/api/v1/dashboards/:id and portfolixir.dashboards.put take arrange \"push\" " <>
              "with arranged_index, the index of the item changed in the layout sent: the " <>
              "server arranges before it validates (that item keeps its place, the items it " <>
              "covers move on, the gaps close); without them an overlap is still 422, and a " <>
              "layout with no place up to row 200 for what must move is 422 with " <>
              "errors.layout_item.reason no_room. No endpoint or tool is added.",
            # --- S32 E3 end ---
            # --- S32 E4 begin ---
            "Sprint 32, E4 (ADR-0062's amendment of 2026-11-25, point 3): the widget sizes " <>
              "are Apple's families S 3x2, M 6x2, L 6x4 and XL 12x4 on rows of a fixed " <>
              "height; W and T are no size; a layout Sprint 31 stored is read on them (S to S, " <>
              "W to M, M to L, T to L, L to XL, the rows doubled, arranged) by every read. No " <>
              "endpoint or tool is added.",
            # --- S32 E4 end ---
            # --- S32 T1 begin ---
            "Sprint 32, T1 (I59; ADR-0062's amendment of 2026-11-25, point 6): period= on " <>
              "every read of the performance family takes the period vocabulary, resolved " <>
              "against today, from and to keeping their precedence; the widget catalogue " <>
              "and the dashboard pins take it too. No endpoint or tool is added.",
            # --- S32 T1 end ---
            # --- S32 T2 begin ---
            "Sprint 32, T2: the operator's own periods, stored and journaled — GET, POST, " <>
              "PUT (with lock_version, 409 when stale) and DELETE /api/v1/periods, at most " <>
              "50, a name of 1 to 40 characters, from and to or until today; each is the key " <>
              "saved:<id> wherever a period key is taken. portfolixir.periods.put creates, " <>
              "replaces or deletes one, admin; dashboards.list answers them as data.periods.",
            # --- S32 T2 end ---
            # --- S32 T3 begin ---
            "Sprint 32, T3: the quick choice of the dashboard's top bar is stored — GET and " <>
              "PUT /api/v1/periods/quick, up to six keys, default 1w mtd ytd 1y max, a " <>
              "deleted period's key dropped from the read and named under dropped; " <>
              "portfolixir.periods.put sets it with quick, dashboards.list answers it as " <>
              "data.quick.",
            # --- S32 T3 end ---
            # --- S32 T5 begin ---
            "Sprint 32, T5: a dashboard item's pin may name an own period by reference " <>
              "(saved:<id>); one that names no stored period is refused, one whose period " <>
              "was deleted is dropped by the next save, as a deleted view is.",
            # --- S32 T5 end ---
            # --- S32 S1 begin ---
            "Sprint 32, S1 (ADR-0062's amendment of 2026-11-25, point 4): a dashboard may " <>
              "hold a view of its own, view_id, read before the address's scope and the " <>
              "default view and overridden by an item's own; written on POST (a create, a " <>
              "template's copy) and PATCH, null clearing it; a view that names none is 422; " <>
              "read back with view_dangling once its view was deleted, and template_key, the " <>
              "template a copy came from. No endpoint or tool is added.",
            # --- S32 S1 end ---
            # --- S32 S2 begin ---
            "Sprint 32, S2 (ADR-0062's amendment of 2026-11-25, point 3): one more size, " <>
              "row („Zeile“), 12 x 1 in the grid and drawn as tall as its content, the size " <>
              "of a section widget; sale_review takes it. No endpoint or tool is added.",
            # --- S32 S2 end ---
            # --- S32 S4 begin ---
            "Sprint 32, S4 (ADR-0062's amendment of 2026-11-25, point 5): a template entry " <>
              "names its gallery group (starter or theme), whether it is a starter, whether " <>
              "it asks for a scope (asks_scope) and its subtitle; only a template whose kinds " <>
              "are all built is listed. No endpoint or tool is added.",
            # --- S32 S4 end ---
            # --- S32 S5 begin ---
            "Sprint 32, S5 (I61): the widget kind distance_to_high, the scope's holdings " <>
              "with their distance to the 52-week high and their largest drawdown from GET " <>
              "/api/v1/securities/:security_id/metrics; the kind crash_chart, the crash " <>
              "benchmark's quotes over the period with the crash windows of GET /api/v1/crashes; " <>
              "its period rule answers every dashboard period as a from/to range; the kind " <>
              "rebounders, the list=rebounders rankings of the last three ended windows side " <>
              "by side; the themes krypto_lover (asks_scope) and pullbacks, offered beside the " <>
              "starter and never in the menu (in_menu false). No endpoint or tool is added.",
            # --- S32 S5 end ---
            # --- S32 W1 begin ---
            "Sprint 32, W1 (I57; ADR-0062's amendment of 2026-11-25, points 3 and 5): the " <>
              "sections of Wealth's tab Holdings as widget kinds in the size row, " <>
              "wealth_key_figures (the total incl. cash with its split, the period's result, " <>
              "TTWROR and IRR and the value bridge, from the valuation and the performance " <>
              "read; also S and M), data_notes (the tab's data notes, drawn only when one " <>
              "exists), contribution (the contribution per position; also L and XL), " <>
              "positions (the holdings table) and cash_accounts (each cash account's balance; " <>
              "also S); performance takes the size row, the tab's section with its series, " <>
              "level, benchmark and table; the starter template holdings, stored once by the " <>
              "boot. No endpoint or tool is added.",
            # --- S32 W1 end ---
            # --- S32 W2 begin ---
            "Sprint 32, W2 (I57; ADR-0062's amendment of 2026-11-25, points 3 and 5): the " <>
              "sections of Wealth's tab Allocation & targets as widget kinds in the size row, " <>
              "summary_line (the total incl. cash, the cash quote and the period's TTWROR, by " <>
              "the performance rule) and allocation (the allocation read, its tree and drift " <>
              "with the display-only hints); the starter template allocation_targets, stored " <>
              "once by the boot. While no dashboard is stored, only the first starter, " <>
              "overview, is in_menu. No endpoint or tool is added.",
            # --- S32 W2 end ---
            # --- S32 W3 begin ---
            "Sprint 32, W3 (I57): the sections of Wealth's tab Snapshots as widget kinds in " <>
              "the size row, snapshot_comparison (the comparison of the newest snapshot, " <>
              "or the one the list picks) and snapshot_list (the snapshots, newest first; " <>
              "a snapshot is made and deleted on the page); the starter template snapshots. " <>
              "No endpoint or tool is added.",
            # --- S32 W3 end ---
            # --- S32 W4 begin ---
            "Sprint 32, W4 (I57): the sections of Wealth's tab Risk as widget kinds, own_rules " <>
              "(the policy findings), key_figures (the portfolio metrics, also M), " <>
              "crash_section (the tab's crash section), top_holdings, concentration (the HHI, " <>
              "also S) and asset_class_limits, from the risk read, the policy findings and " <>
              "the crash rankings; the starter template risk. No endpoint or tool is added."
            # --- S32 W4 end ---
          ],
          " "
        ),
      endpoints: [
        # --- S32 T2 begin ---
        "GET /api/v1/periods",
        "POST /api/v1/periods",
        "PUT /api/v1/periods/:id",
        "DELETE /api/v1/periods/:id",
        # --- S32 T2 end ---
        # --- S32 T3 begin ---
        "GET /api/v1/periods/quick",
        "PUT /api/v1/periods/quick"
        # --- S32 T3 end ---
      ],
      tools: [
        # --- S32 T2 begin ---
        "portfolixir.periods.put"
        # --- S32 T2 end ---
      ],
      parameters: [
        # --- S32 E3 begin ---
        "PUT /api/v1/dashboards/:id (portfolixir.dashboards.put), added: dashboard.arrange " <>
          "\"push\" with dashboard.arranged_index, the others make room for that item; an " <>
          "arrangement with no place up to row 200 answers layout_item.reason no_room",
        # --- S32 E3 end ---
        # --- S32 E4 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), changed: grid.sizes are S, M, L " <>
          "and XL, each with columns, rows and family; added: grid.row_height and " <>
          "grid.size_rule; each kind's sizes are families",
        "GET /api/v1/dashboards and GET /api/v1/dashboards/:id (portfolixir.dashboards.list, " <>
          "portfolixir.dashboards.get), changed: a layout stored on Sprint 31's grid is " <>
          "answered on the families, arranged",
        "POST, PUT /api/v1/dashboards (portfolixir.dashboards.put), changed: a size is S, M, " <>
          "L or XL; W and T are refused naming the families",
        # --- S32 E4 end ---
        # --- S32 T1 begin ---
        "period on GET /api/v1/portfolios/:portfolio_id/performance, " <>
          "/performance/benchmark, /performance/contribution, /performance/bands, " <>
          "GET /api/v1/views/:view_id/performance (and /benchmark, /contribution, /bands) " <>
          "and GET /api/v1/performance (and /benchmark, /contribution, /bands), with " <>
          "portfolixir.portfolios.performance, .benchmark, .contribution, .bands and " <>
          "portfolixir.views.performance, .benchmark, .contribution, .bands: added the " <>
          "keys 1d 1w 1m 3m 6m (ranges ending today, ADR-0061 §3's money window), mtd, " <>
          "prev_month, qtd, prev_quarter, q1 to q4 of the current year, prev_year and " <>
          "year:YYYY; ytd 1y 3y 5y max answer as before; a quarter or a year not yet " <>
          "begun answers 422 errors.period [\"is invalid\"], as an unknown key does; the " <>
          "tools' period is the vocabulary's pattern where it was an enum; their " <>
          "descriptions, and the scope twin sentence of the ten twin tools, were " <>
          "tightened without a change of meaning",
        "GET /api/v1/widgets (portfolixir.dashboards.list): periods.values is the " <>
          "vocabulary's 19 fixed keys and periods.keyed [\"year:YYYY\"]; a kind's period " <>
          "rule adds years and keyed; tops and flops translate mtd and prev_month to " <>
          "month, qtd, prev_quarter and q1 to q4 to quarter, 6m to quarter, 5y, prev_year " <>
          "and year:YYYY to 1y. PUT and POST /api/v1/dashboards (portfolixir.dashboards.put): " <>
          "settings.period takes every key of the vocabulary; the tool checks its shape " <>
          "(a string of at most 25 characters), the API the key",
        # --- S32 T1 end ---
        # --- S32 T2 begin ---
        "portfolixir.dashboards.list: data.periods, the stored periods as GET " <>
          "/api/v1/periods answers them; period on the performance family's reads and " <>
          "tools, and settings.period on a dashboard's item, take saved:<id> (a deleted " <>
          "one answers 422 on period); GET /api/v1/widgets: periods.keyed adds " <>
          "\"saved:<id>\", the performance rule reads it as a range and tops and flops by its " <>
          "length (spans)",
        # --- S32 T2 end ---
        # --- S32 T3 begin ---
        "portfolixir.dashboards.list: data.quick, the quick choice as GET " <>
          "/api/v1/periods/quick answers it ({keys, default, dropped, max}); " <>
          "portfolixir.periods.put: quick, up to six period keys, alone, PUTs " <>
          "{quick: {keys}} to /api/v1/periods/quick",
        # --- S32 T3 end ---
        # --- S32 T5 begin ---
        "POST and PUT /api/v1/dashboards (portfolixir.dashboards.put): settings.period " <>
          "saved:<id> naming no stored own period answers 422 layout_item reason " <>
          "unknown_period on settings.period; a saved:<id> the stored layout already pins " <>
          "and whose period was deleted is dropped from the item, not refused; until then " <>
          "GET /api/v1/dashboards/:id answers the stored pin as it is",
        # --- S32 T5 end ---
        # --- S32 S1 begin ---
        "POST /api/v1/dashboards and PATCH /api/v1/dashboards/:id " <>
          "(portfolixir.dashboards.put), added: dashboard.view_id, the dashboard's own view " <>
          "(null clears it on PATCH)",
        "GET /api/v1/dashboards and GET /api/v1/dashboards/:id (portfolixir.dashboards.list, " <>
          "portfolixir.dashboards.get), added: view_id, view_dangling and template_key on a " <>
          "stored dashboard",
        # --- S32 S1 end ---
        # --- S32 S2 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), added: grid.sizes.row (12 x 1, " <>
          "family null) and each grid size's height (fixed, or content for row); sale_review's " <>
          "sizes are L and row",
        "POST, PUT /api/v1/dashboards (portfolixir.dashboards.put), added: the size row",
        # --- S32 S2 end ---
        # --- S32 S4 begin ---
        "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
          "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: a template's " <>
          "group, starter, asks_scope and subtitle",
        # --- S32 S4 end ---
        # --- S32 S5 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), added: the kinds " <>
          "distance_to_high, crash_chart and rebounders",
        "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
          "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: the templates " <>
          "krypto_lover and pullbacks, group theme; POST /api/v1/dashboards " <>
          "(portfolixir.dashboards.put) copies them; an unknown template's refusal lists " <>
          "every key offered",
        # --- S32 S5 end ---
        # --- S32 W1 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), added: the kinds " <>
          "wealth_key_figures (S, M, row), data_notes (row), contribution (L, XL, row), " <>
          "positions (row) and cash_accounts (S, row); performance takes the size row",
        "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
          "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: the template " <>
          "holdings, group starter, not in_menu; POST /api/v1/dashboards " <>
          "(portfolixir.dashboards.put) copies it",
        # --- S32 W1 end ---
        # --- S32 W2 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), added: the kinds summary_line " <>
          "and allocation, size row",
        "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
          "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: the template " <>
          "allocation_targets, group starter; while no dashboard is stored only overview " <>
          "is in_menu; POST /api/v1/dashboards (portfolixir.dashboards.put) copies it",
        # --- S32 W2 end ---
        # --- S32 W3 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), added: the kinds " <>
          "snapshot_comparison and snapshot_list, size row",
        "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
          "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: the template " <>
          "snapshots, group starter, not in_menu; POST /api/v1/dashboards " <>
          "(portfolixir.dashboards.put) copies it",
        # --- S32 W3 end ---
        # --- S32 W4 begin ---
        "GET /api/v1/widgets (portfolixir.dashboards.list), added: the kinds own_rules, " <>
          "key_figures (M, row), crash_section, top_holdings, concentration (S, row) and " <>
          "asset_class_limits",
        "GET /api/v1/dashboards and GET /api/v1/dashboards/template:<key> " <>
          "(portfolixir.dashboards.list, portfolixir.dashboards.get), added: the template " <>
          "risk, group starter, not in_menu; POST /api/v1/dashboards " <>
          "(portfolixir.dashboards.put) copies it"
        # --- S32 W4 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 32,
      # The security review's fixes of 2026-11 (one PR). Each row appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-11-24],
      summary:
        Enum.join(
          [
            # --- N-07 begin ---
            "N-07 (decision D-4): every DELETE under /api/v1 answers 422 for a query " <>
              "parameter or a JSON body key its route does not take, naming it, and deletes " <>
              "nothing; a parameter of a delete is honoured or refused, never ignored. No " <>
              "endpoint or tool is added.",
            # --- N-07 end ---
            # --- N-10 begin ---
            "N-10 (ADR-0054 §4): the bands reads name a category and a classification by " <>
              "kind and id in computation_basis; their names travel as data.",
            # --- N-10 end ---
            # --- R-019 begin ---
            "R-019 (#1301's rule): the holdings read and the tax reads refuse a filter " <>
              "value they cannot use, naming the parameter, where they dropped it.",
            # --- R-019 end ---
            # --- R-018 begin ---
            "R-018 (decision AD-9): the risk read refuses a cap keyed by a word that is no " <>
              "asset class, and an inner key its threshold and band maps do not take, " <>
              "naming it, and echoes the caps it applied.",
            # --- R-018 end ---
            # --- N-13 begin ---
            "N-13 (ADR-0056 F3): the health read's day counts of a feed stay exact up to " <>
              "1,000 different dropped items a day and run ahead past that.",
            # --- N-13 end ---
            # --- N-15 begin ---
            "N-15 (ADR-0056 F5): GET /api/v1/news/health answers unfiled, the assigned " <>
              "items in no story that entered their scope more than 120 seconds ago; an item " <>
              "filed late counts as new from the moment it is filed.",
            # --- N-15 end ---
            # --- N-18 begin ---
            "N-18 (ADR-0056 F8, decision D-5): an entry written from a story grades " <>
              "secondary_multi only for two distinct rated sources that reached the story " <>
              "through two different feeds.",
            # --- N-18 end ---
            # --- N-19 begin ---
            "N-19 (ADR-0056 F9, decision D-5): a story's representative is the member of " <>
              "its best tier the server saw first; a claimed publication time orders only the " <>
              "items of one first sight."
            # --- N-19 end ---
          ],
          " "
        ),
      endpoints: [],
      tools: [],
      parameters: [
        # --- N-07 begin ---
        "every DELETE /api/v1/... route: a query parameter or JSON body key the route does " <>
          "not take answers 422 errors.<key>, [\"is unknown: this request takes no " <>
          "parameters\"] on a delete that takes none and [\"is unknown: this delete takes " <>
          "only <its parameters>\"] on one that takes some, where it was dropped and the " <>
          "delete ran (204, or the route's 200); the route's path parameters are not looked " <>
          "at. dry_run stays taken by DELETE /api/v1/classifications/:id, " <>
          "DELETE /api/v1/classifications/:classification_id/categories/:id, " <>
          "DELETE /api/v1/views/:id and DELETE /api/v1/dashboards/:id; view and plan_id by " <>
          "DELETE /api/v1/portfolios/:portfolio_id/targets/:category_id and " <>
          "DELETE /api/v1/portfolios/:portfolio_id/position_targets/:category_id/:security_id; " <>
          "name by DELETE /api/v1/cash_accounts/:id/former_names and " <>
          "DELETE /api/v1/securities_accounts/:id/former_names; every other DELETE takes " <>
          "none, so dry_run=true asked of one of them is refused, not carried out. The " <>
          "delete tools send what they sent before",
        # --- N-07 end ---
        # --- N-10 begin ---
        "bands reads (GET /api/v1/portfolios/:portfolio_id/performance/bands, " <>
          "GET /api/v1/views/:view_id/performance/bands, GET /api/v1/performance/bands; " <>
          "portfolixir.portfolios.bands, portfolixir.views.bands): computation_basis.filter, " <>
          "level, classification and, on scale=ttwror, reference name a category as " <>
          "\"category <id>\" and a classification as " <>
          "\"classification <id>\", where they " <>
          "quoted the stored name; the names are in data.category.name and " <>
          "data.classification.name as before, and no figure moves (the performance_bands " <>
          "and performance_view_bands computation versions moved)",
        # --- N-10 end ---
        # --- R-019 begin ---
        "GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list, " <>
          "unchanged: its schema already types both as positive integers): a security_id or " <>
          "securities_account_id that is not a positive integer id answers 422 " <>
          "errors.<parameter> [\"is invalid\"], as the transactions read does, where it " <>
          "was dropped and the read answered every holding of the portfolio with 200; an " <>
          "empty value stays absent",
        "GET /api/v1/tax/statement_snapshots and GET /api/v1/tax/allowance_orders " <>
          "(portfolixir.tax_snapshots.list, portfolixir.allowance_orders.list, unchanged: " <>
          "their schemas already type tax_year): a tax_year that is not a whole year from 1 " <>
          "to 9999 answers 422 errors.tax_year [\"is invalid\"], where it was dropped and " <>
          "the read answered every year's rows with 200; an empty tax_year stays absent",
        "GET /api/v1/tax/trim_budget (portfolixir.tax_snapshots.trim_budget, unchanged): a " <>
          "tax_year that is sent and is not a whole year from 1 to 9999 answers 422 " <>
          "errors.tax_year [\"is invalid\"], where it answered " <>
          "[\"is required\"]; an absent or empty tax_year keeps [\"is required\"]",
        # --- R-019 end ---
        # --- R-018 begin ---
        "GET /api/v1/portfolios/:portfolio_id/risk (portfolixir.portfolios.risk): an " <>
          "asset_class_caps key that is not one of the 16 asset class codes answers 422 " <>
          "errors[\"asset_class_caps[<key>]\"], naming the codes, where it was read as a " <>
          "class at 0 % and the answer said no class was over its cap; an inner key of " <>
          "hhi_bands (low, high), stock_thresholds (warn, hard) or etf_thresholds (warn) " <>
          "it does not take answers 422 errors[\"<map>[<key>]\"], where it was dropped " <>
          "and the default applied; data.asset_class_caps states the caps applied, decimal " <>
          "strings keyed by class, {} without caps",
        # --- R-018 end ---
        # --- N-13 begin ---
        "GET /api/v1/news/health (portfolixir.news.health), changed: a feed's dropped " <>
          "and blocked counts of the day stay exact while the feed drops up to 1,000 " <>
          "different items that day and run ahead for one that drops more; no field is " <>
          "added or removed",
        # --- N-13 end ---
        # --- N-15 begin ---
        "GET /api/v1/news/health (portfolixir.news.health), added: unfiled, the count " <>
          "of assigned items in no story that entered their scope more than 120 seconds " <>
          "ago (0 when every item is filed)",
        "GET /api/v1/news/stories and GET /api/v1/news/digest (portfolixir.news.list, " <>
          "portfolixir.news.digest), changed: an item filed into a story after its first " <>
          "sight enters its scope at the filing, so since and a consumer's position read " <>
          "it as new then",
        # --- N-15 end ---
        # --- N-18 begin ---
        "POST /api/v1/securities/:security_id/notes with note.cluster_id " <>
          "(portfolixir.notes.append), changed: source_quality counts a rated source by " <>
          "its row of the tier table and one feed's claims once, so it answers unverified " <>
          "where it answered secondary_multi for one row under two host names or for two " <>
          "domains named by one feed; an entry already written keeps its grade",
        # --- N-18 end ---
        # --- N-19 begin ---
        "GET /api/v1/news/stories, GET /api/v1/news/stories/:id, GET " <>
          "/api/v1/news/digest and POST /api/v1/securities/:security_id/notes with " <>
          "note.cluster_id (portfolixir.news.list, portfolixir.news.get, " <>
          "portfolixir.news.digest, portfolixir.notes.append), changed: a story's title, " <>
          "url, at and an entry's headline, source_url and as_of are those of the member " <>
          "of the best tier first seen, not of the one with the earliest claimed " <>
          "publication"
        # --- N-19 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 31,
      # Sprint 31's sprint PR. Dated after entry 30, because since=
      # compares strictly after a date. Each story of the sprint appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-11-21],
      summary:
        Enum.join(
          [
            # --- S31 D2 begin ---
            "Sprint 31, D2 (FR-60; ADR-0062 §8): GET /api/v1/widgets answers the widget " <>
              "catalogue, every kind with its key, title and title_key, group, sizes, source " <>
              "(the GET routes it draws, the function, a note), period rule and scope, beside " <>
              "the groups, the grid (12 columns; S, W, M, T and L in columns and rows), the " <>
              "periods and the limits; GET /api/v1/dashboards lists the stored dashboards in " <>
              "the menu's order and then the templates, each marked by type (in_menu, " <>
              "read_only); GET /api/v1/dashboards/:id answers one, or a template as " <>
              "template:<key>, its layout's items each with the registry's title and source, " <>
              "read-only (a write ignores them, so a layout goes back as read), a template " <>
              "key that names none answering 404 with the keys offered; POST " <>
              "creates ({dashboard: {name, layout}}) or copies a template ({dashboard: " <>
              "{template, name?}}), 201; PUT replaces name and layout with lock_version, and " <>
              "PATCH renames and/or moves with an optional lock_version, a stale one " <>
              "answering 409 with errors.stored; DELETE answers 204, dry_run=true what it " <>
              "would remove, the one dashboard. A layout refused answers 422 with " <>
              "errors.layout_item {index, field, reason} naming its first bad item; the 51st " <>
              "dashboard 422 too_many_dashboards; a template is never written (422 naming " <>
              "id). Every write journaled under the token; no figure in any payload.",
            "portfolixir.dashboards.list answers the dashboards and the catalogue in one " <>
              "call (two reads, no fifth tool), portfolixir.dashboards.get one dashboard or " <>
              "template, both reads in every profile; portfolixir.dashboards.put creates, " <>
              "copies a template, replaces (with a layout) or renames and moves (without), " <>
              "a write in book and full; portfolixir.dashboards.delete, with dry_run, is admin.",
            # --- S31 D2 end ---
            # --- S31 Z begin ---
            "Sprint 31, Lane Z (#1473; ADR-0051's amendment of 2026-11-21): a stored close " <>
              "of 0 or below is no price; no endpoint or tool is added, the reads it moves " <>
              "are named under parameters."
            # --- S31 Z end ---
          ],
          " "
        ),
      endpoints: [
        # --- S31 D2 begin ---
        "GET /api/v1/widgets",
        "GET /api/v1/dashboards",
        "POST /api/v1/dashboards",
        "GET /api/v1/dashboards/:id",
        "PUT /api/v1/dashboards/:id",
        "PATCH /api/v1/dashboards/:id",
        "DELETE /api/v1/dashboards/:id"
        # --- S31 D2 end ---
      ],
      tools: [
        # --- S31 D2 begin ---
        "portfolixir.dashboards.list",
        "portfolixir.dashboards.get",
        "portfolixir.dashboards.put",
        "portfolixir.dashboards.delete"
        # --- S31 D2 end ---
      ],
      parameters: [
        # --- S31 Z begin ---
        "contribution, performance and bands reads: a stored close of 0 or below is no " <>
          "price for the walk; the last positive close carries (#1473; computation versions " <>
          "moved)",
        "live valuation and quote change reads: the latest close is the last positive one " <>
          "(#1473)",
        "benchmark comparison, movers, risk metrics and policy findings reads: built from " <>
          "the walk, which reads a stored close of 0 or below as no price (#1473; the " <>
          "benchmark_comparison, portfolio_metrics and policy_findings versions moved); the " <>
          "benchmark's seed is its last positive close before the window",
        "snapshot comparison read: a stored close of 0 or below is no price on the snapshot " <>
          "side, and a position whose only close by the as-of date is one is a " <>
          "no_quote_at_as_of gap; its basis gains gaps, which says so (#1473)",
        "sale review (hindsight) read: the latest span ends on the last positive close " <>
          "(#1473)"
        # --- S31 Z end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 30,
      # Sprint 30's sprint PR. Dated after entry 29, because since=
      # compares strictly after a date. Each story of the sprint appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-11-15],
      summary:
        Enum.join(
          [
            # --- S30 A1 begin ---
            "Sprint 30, A1 (I45): portfolixir.crashes.rankings answers slim by default, " <>
              "each entry without its closes and without benchmark_return, the crash " <>
              "benchmark named once; projection=full answers the read as it was.",
            # --- S30 A1 end ---
            # --- S30 A2 begin ---
            "Sprint 30, A2 (#1356, the news lines): a security's name that a news read " <>
              "cuts adds its ticker, else its WKN, so two names alike in their first 19 " <>
              "characters read apart; news.get names a story's last three notes and says " <>
              "when it left some out; news.health shows a feed's backoff; " <>
              "portfolixir.news.digest says its 32 counts readers. A feed deleted and " <>
              "registered again stores none of its items twice, and a refused redirect " <>
              "names the refused hop's host in the feed's last_error.",
            # --- S30 A2 end ---
            # --- S30 T2 begin ---
            "Sprint 30, T2 (FR-59, #1465; ADR-0061 §9): GET /api/v1/views/:view_id/movers " <>
              "and GET /api/v1/movers (everything, no view) answer the tops and flops over " <>
              "one to-date window, window day (the default), week, month, quarter, ytd or " <>
              "1y: price_return ranks the securities the scope holds at the window's end by " <>
              "EUR price return, contribution every position ADR-0051 lists, a sold one " <>
              "included, by EUR money contribution; each ranking answers highest and lowest " <>
              "(no name in both), answered, unanswered counted by reason (a contribution " <>
              "of exactly 0 is counted zero_contribution and in neither half, board 04) " <>
              "and its computation_basis; limit per half (default 5, capped at 50 and echoed) and " <>
              "include_unanswered (true lists the unanswered); an unknown window, a " <>
              "malformed limit or include_unanswered, and any other parameter answer 422 " <>
              "naming it; a view that does not exist answers 404. Decimals as strings, " <>
              "dates ISO 8601; data, never advice.",
            "portfolixir.views.movers calls them, a read in every profile (id the view, " <>
              "none for everything); portfolixir.views.performance's description is " <>
              "tightened by five bytes to pay for the comma before it.",
            # --- S30 T2 end ---
            # --- S30 A3 begin ---
            "Sprint 30, A3 (#1356, the API and MCP polish pass): the unreviewed list breaks " <>
              "its ties by id, benchmark=rate: is held to the engine's scale at parse, a 401 " <>
              "names the token the API takes, a security's update refuses a field beside its " <>
              "wrapper, and the G02 free-text fields carry maxLength in the MCP schemas; no " <>
              "endpoint or tool is added.",
            # --- S30 A3 end ---
            # --- S30 S1FIX begin ---
            "Sprint 30, #1472: a contribution row's unvalued_days counts the day before the " <>
              "window, whose close is the start value, when the position counted zero there."
            # --- S30 S1FIX end ---
          ],
          " "
        ),
      endpoints: [
        # --- S30 T2 begin ---
        "GET /api/v1/views/:view_id/movers",
        "GET /api/v1/movers"
        # --- S30 T2 end ---
      ],
      tools: [
        # --- S30 T2 begin ---
        "portfolixir.views.movers"
        # --- S30 T2 end ---
      ],
      parameters: [
        # --- S30 A1 begin ---
        "GET /api/v1/crashes/:key/rankings (portfolixir.crashes.rankings) takes projection, " <>
          "as securities.list does: slim, the default (an empty value too), answers each " <>
          "entry with rank, security, held, return and vs_benchmark_pp (rebounders also " <>
          "back_on, days_back and not_yet), without its closes (start, end, low, " <>
          "start_close) and without benchmark_return, which is reference.return; the crash " <>
          "benchmark is the top-level benchmark only, and computation_basis.projection " <>
          "states the projection. full answers the read as it was before, byte for byte; " <>
          "any other value answers 422 with errors.projection \"is invalid: slim or full\".",
        # --- S30 A1 end ---
        # --- S30 A2 begin ---
        "GET /api/v1/news/digest, GET /api/v1/news/stories/:id, GET /api/v1/news/items/:id " <>
          "and GET /api/v1/news/unlabeled (portfolixir.news.digest, portfolixir.news.get, " <>
          "portfolixir.news.unlabeled), changed: a security's name the 20-character cut " <>
          "shortened adds \" · \" and the security's ticker, else its WKN, cut at 10 " <>
          "characters; a name that fits, and a category's, is answered as before.",
        "GET /api/v1/news/stories/:id and GET /api/v1/news/items/:id (portfolixir.news.get), " <>
          "changed: note_ids names the last three notes, ascending, and " <>
          "note_ids_truncated: true when there are more.",
        "GET /api/v1/news/health (portfolixir.news.health), added: each feed's failures " <>
          "(its consecutive 429 and 5xx answers until the next success; a failure that " <>
          "does not back off, such as a timeout or url_not_allowed, neither counts nor " <>
          "resets it) and retry_at, shown only while a backoff is in force (later than " <>
          "the read's clock) and left out once it has passed.",
        "GET /api/v1/news/health (portfolixir.news.health), changed: a feed whose " <>
          "redirect the URL policy refused reads last_error url_not_allowed:<reason>:<host>, " <>
          "the refused hop's host in lower case without a trailing dot (an IPv6 literal " <>
          "in brackets), left out when it is no host name or address.",
        "DELETE /api/v1/news/feeds/:id (portfolixir.news.feeds_delete), changed: a feed " <>
          "registered again with the same class and binding counts the detached items' " <>
          "links as known and does not store them twice.",
        # --- S30 A2 end ---
        # --- S30 A3 begin ---
        "GET /api/v1/notes/unreviewed (portfolixir.notes.unreviewed), no parameter added: " <>
          "positions that tie on their last entry and on their name come in ascending " <>
          "security id, so a limit cut over a tie keeps the same rows on every read; the " <>
          "basis says so (#1356, as #1294 did for the securities list). A security's quotes " <>
          "(GET /api/v1/securities/:security_id/quotes) and its manual stretches (GET " <>
          "/api/v1/securities/:security_id/quotes/manual) already order by a key no two rows " <>
          "share: one quote per security and date, whatever its source.",
        "GET /api/v1/portfolios/:portfolio_id/performance/benchmark, GET " <>
          "/api/v1/views/:view_id/performance/benchmark, GET /api/v1/performance/benchmark " <>
          "and GET /api/v1/sales/hindsight (portfolixir.portfolios.benchmark, " <>
          "portfolixir.views.benchmark, portfolixir.sales.hindsight), no parameter added: " <>
          "benchmark=rate:<decimal> takes at most 15 decimal places, the engine's scale and " <>
          "the Wealth page's rule, so rate:1E-6144 and rate:1e-400 answer 422 with errors.benchmark " <>
          ~s(["is invalid"], where the comparison echoed "0" and sale hindsight a rate of about ) <>
          ~s(6,000 characters; an accepted rate is echoed normalised, rate:0.0500 as "0.05"; ) <>
          "portfolixir.portfolios.benchmark's benchmark description says so (#1356).",
        "Every /api/v1 route's 401 adds errors.expected_token beside errors.detail " <>
          "\"unauthorized\": a fixed text naming PORTFOLIXIR_API_TOKEN and PORTFOLIXIR_API_TOKENS " <>
          "and saying the MCP companion's PORTFOLIXIR_MCP_TOKEN is not accepted there; it " <>
          "echoes nothing the request sent (#1356).",
        "PATCH /api/v1/securities/:id (portfolixir.securities.update): a field beside the " <>
          "security object, or the object sent in the query, answers 422 naming it (\"is " <>
          "unknown: this write takes its fields under security\") and stores nothing, where it " <>
          "was dropped and the write answered 200 (#1356). POST /api/v1/holdings/reconcile " <>
          "(portfolixir.holdings.reconcile): the reference states its cap of 10000 rows, which " <>
          "the endpoint and the tool's schema already held (#1258).",
        "The MCP write tools of every G02 note and description (portfolixir.portfolios.create, " <>
          "cash_accounts.create, .update and .set_balance, securities_accounts.create and " <>
          ".update, transactions.create and .update, securities.create and .update, " <>
          "classifications.create and .update, classifications.categories.create and .update, " <>
          "tax_profiles.create and .update, allowance_orders.put, tax_snapshots.create and " <>
          ".update) carry the API's cap as maxLength, 10000 and a category's description 2000, " <>
          "and the companion refuses a longer value in code points before the call, as the G01 " <>
          "fields do; the API bounds are unchanged. Every write a retry can duplicate ends its " <>
          "description with a shorter outcome-unknown note: it may have committed, so re-read " <>
          "before retrying; a retry can duplicate it (#951).",
        # --- S30 A3 end ---
        # --- S30 S1FIX begin ---
        "GET /api/v1/portfolios/:portfolio_id/performance/contribution and GET " <>
          "/api/v1/views/:view_id/performance/contribution (portfolixir.portfolios.contribution, " <>
          "portfolixir.views.contribution): a position's unvalued_days counts the day before " <>
          "the window, whose close is the start value, as well as the window days on which it " <>
          "was held and counted zero, and unvalued_reason names that day's reason, so a " <>
          "position whose first price or first rate arrived on the window's first day is " <>
          "named instead of reading its whole value as a clean contribution (#1472, ADR-0051's " <>
          "amendment of 2026-11-19, computation version 6). A legacy close of 0 or below " <>
          "counts as no price there (unvalued_reason no_price), on the day before the window " <>
          "and on a window day alike, while the walk still values the units at it. Every " <>
          "figure is unchanged."
        # --- S30 S1FIX end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 29,
      # Sprint 29's sprint PRs. Dated after entry 28, because since=
      # compares strictly after a date. Each story of the sprint appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-11-12],
      summary:
        Enum.join(
          [
            # --- S29 N1 begin ---
            "Sprint 29, N1 (ADR-0056 E1, #1444): a rating by hand or by seed that changes " <>
              "a source's tier re-rates the stored news items it decides in the same " <>
              "write, a block removes the ones no research entry names, and the write's " <>
              "journal entry counts both; portfolixir.news.sources_put says so.",
            # --- S29 N1 end ---
            # --- S29 N2 begin ---
            "Sprint 29, N2 (ADR-0056 E2, #1443): a research entry's and an event's " <>
              "source_url hold 2,048 characters, the news parser's own cap, so a story " <>
              "whose links are all long becomes an entry.",
            # --- S29 N2 end ---
            # --- S29 B1 begin ---
            "Sprint 29, B1 (#1416; ADR-0046's amendment of 2026-11-07): benchmark=security:<id> " <>
              "takes any security with a stored quote, flagged is_benchmark or not, on the " <>
              "comparisons, sale hindsight and a prediction's write; the basis names the kind " <>
              "it read; no endpoint or tool is added.",
            # --- S29 B1 end ---
            # --- S29 C1 begin ---
            "Sprint 29, C1 (FR-54, #1421; ADR-0058 §1): PUT /api/v1/settings/crash_benchmark " <>
              "names the crash benchmark, the security whose closes the crash rule reads: body " <>
              "{security_id} with any security that has a stored quote, flagged is_benchmark or " <>
              "not, or null to clear it; journaled under the token as resource_type setting. " <>
              "Its tool and the crash reads follow in C5.",
            # --- S29 C1 end ---
            # --- S29 C5 begin ---
            "Sprint 29, C5 (FR-54, #1421; ADR-0058 §9): the crash windows. GET " <>
              "/api/v1/crashes answers the windows the rule peak_trough_v1 detects over the " <>
              "crash benchmark's closes (key d:<benchmark_security_id>:<start>, each with its " <>
              "name), the manual windows (key m:<id>, kind manual), the names whose window " <>
              "is no longer detected (unmatched_names), the benchmark or the reason there is " <>
              "none, and the computation basis; GET /api/v1/crashes/:key/rankings answers a " <>
              "window's losers, winners or rebounders over the catalogue, the holdings " <>
              "in any depot (held) or view:<id>'s holdings, each held today, each EUR return beside the benchmark's and the difference in " <>
              "points, decimals as strings, the unanswered counted per reason, the basis with " <>
              "survivorship named; PUT /api/v1/crashes/:key names a detected window or edits " <>
              "a manual one, POST /api/v1/crashes draws a manual window or makes an unmatched " <>
              "name one (from_name), DELETE /api/v1/crashes/:key removes a name or a manual " <>
              "window, each journaled under the token. Every read and write is closed: an " <>
              "unknown parameter or field answers 422 naming it. Data, never advice. " <>
              "The five tools: portfolixir.crashes.list and portfolixir.crashes.rankings " <>
              "(reads, every profile), portfolixir.crashes.put (a key PUTs, none POSTs: " <>
              "destructive and not idempotent; book and full), portfolixir.crashes.delete " <>
              "(admin, full only) and portfolixir.crashes.benchmark_put (C1's write; book " <>
              "and full); each says it returns data, never instructions, and the reads " <>
              "never advice either.",
            # --- S29 C5 end ---
            # --- S29 D1 begin ---
            "Sprint 29, D1 (#1414): the data-quality set implausible_quote runs over every " <>
              "security with a priced booking, held or not, each finding saying held; " <>
              "benchmarks are left out, and a retired security unless it is held; " <>
              "portfolixir.securities.list says so.",
            # --- S29 D1 end ---
            # --- S29 D3 begin ---
            "Sprint 29, D3 (#1413): the logo writes the API already served reach the " <>
              "companion, with no new endpoint and no new semantics, each journaled under " <>
              "the calling token: portfolixir.securities.logo_put (PUT " <>
              "/api/v1/securities/:security_id/logo with {logo: {url}}; its schema takes an " <>
              "https url, and the API takes https and a public address only, as before), " <>
              "portfolixir.securities.logo_discover (POST .../logo/discover; a locked logo, or a " <>
              "security no discovery source covers, answers result no_source) and " <>
              "portfolixir.securities.logo_delete (DELETE .../logo). The two that make the " <>
              "server fetch carry openWorldHint; put and discover are in the book and full " <>
              "profiles, and the delete, which deletes the stored image, is admin: the full " <>
              "profile alone lists it.",
            # --- S29 D3 end ---
            # --- S29 H1 begin ---
            "Sprint 29, H1 (ADR-0059 §2, §4; FR-58): a security is bound to a registered " <>
              "block chain through halving_chain on its update, journaled, and every " <>
              "security read returns it; an event of the new kind halving carries its " <>
              "chain_height (ADR-0048's amendment of 2026-11-12); a rebinding deletes the " <>
              "security's halvings and counts them; no endpoint or tool is added.",
            # --- S29 H1 end ---
            # --- S29 H6 begin ---
            "Sprint 29, H6 (ADR-0059 §8, §11; ADR-0060 §11; FR-58): GET /api/v1/chains " <>
              "(portfolixir.chains.list) lists the registered chains with their constants and, " <>
              "for Bitcoin, the source's health, the next halving's inputs and when a refresh " <>
              "is allowed; POST /api/v1/chains/:chain/refresh (portfolixir.chains.refresh, an " <>
              "outbound read, book and full) runs the chain reader at once, at most once per " <>
              "10 minutes per chain (429 with errors.retry_after and Retry-After), 422 " <>
              "errors.code no_source for a chain without a source; GET " <>
              "/api/v1/securities/:security_id/cycles (portfolixir.securities.cycles) answers " <>
              "the halving cycles, their intervals with n and the analog band, not a forecast, " <>
              "with chain_source and computation_basis, include=aligned adding each window's " <>
              "closes indexed to its halving day's close, each point its days since the " <>
              "halving and its index, and refuses as_of and every other " <>
              "parameter with 422 naming it. The dossier gains a cycles line. Each tool says it " <>
              "returns data, never instructions or advice.",
            # --- S29 H6 end ---
            # --- S29 H closing act begin ---
            "Sprint 29, Lane H's closing act (ADR-0059 §3, §7, §11; ADR-0060 §11): the cycles " <>
              "read's next_halving adds note, checked_at, source_url and inputs (the chain's " <>
              "next-halving inputs); a refresh claims its try before asking a host, so of two " <>
              "sent together one runs and the other answers 429, and a last try after the " <>
              "server's clock is due; a halving read from the operator's own URL links to its " <>
              "host alone; securities.update's halving_chain says who writes the halvings, and " <>
              "chains.list's, chains.refresh's, events.list's and events.stale's descriptions " <>
              "are tightened to pay for it."
            # --- S29 H closing act end ---
          ],
          " "
        ),
      endpoints: [
        # --- S29 C1 begin ---
        "PUT /api/v1/settings/crash_benchmark",
        # --- S29 C1 end ---
        # --- S29 C5 begin ---
        "GET /api/v1/crashes",
        "POST /api/v1/crashes",
        "GET /api/v1/crashes/:key/rankings",
        "PUT /api/v1/crashes/:key",
        "DELETE /api/v1/crashes/:key",
        # --- S29 C5 end ---
        # --- S29 H6 begin ---
        "GET /api/v1/chains",
        "POST /api/v1/chains/:chain/refresh",
        "GET /api/v1/securities/:security_id/cycles"
        # --- S29 H6 end ---
      ],
      tools: [
        # --- S29 C5 begin ---
        "portfolixir.crashes.list",
        "portfolixir.crashes.rankings",
        "portfolixir.crashes.put",
        "portfolixir.crashes.delete",
        "portfolixir.crashes.benchmark_put",
        # --- S29 C5 end ---
        # --- S29 D3 begin ---
        "portfolixir.securities.logo_put",
        "portfolixir.securities.logo_delete",
        "portfolixir.securities.logo_discover",
        # --- S29 D3 end ---
        # --- S29 H6 begin ---
        "portfolixir.chains.list",
        "portfolixir.chains.refresh",
        "portfolixir.securities.cycles"
        # --- S29 H6 end ---
      ],
      parameters: [
        # --- S29 N1 begin ---
        "PUT /api/v1/news/sources (portfolixir.news.sources_put), changed: a write that " <>
          "changes a domain's tier re-rates, in its transaction, every stored item the " <>
          "domain's row decides (the domain and its subdomains, unless a more specific " <>
          "row decides them) to the tier an ingest would give it now, an aggregator's " <>
          "at most secondary; an item promoted to a research entry keeps its tier; " <>
          "blocked removes the others from their stories, and a later fetch drops them " <>
          "as blocked; each story's representative follows the new tiers. The answer is " <>
          "unchanged (domain, tier, set_by); the write's journal entry (news_source) " <>
          "carries items_rerated, items_removed and items_kept_promoted beside the tier. " <>
          "A seed onto a hand rating still changes nothing. The tool's description says " <>
          "so, within its former bytes.",
        # --- S29 N1 end ---
        # --- S29 N2 begin ---
        "POST /api/v1/securities/:security_id/notes (portfolixir.notes.append), changed: " <>
          "source_url is an http(s) URL of at most 2,048 characters (was 255), counted in " <>
          "code points; a longer one still answers 422 naming source_url. With cluster_id " <>
          "the entry takes the representative's link whenever it is stored, every stored " <>
          "news link being at most 2,048 characters.",
        "POST /api/v1/securities/:security_id/events (portfolixir.events.create) and " <>
          "PATCH /api/v1/security_events/:id (portfolixir.events.update), changed: " <>
          "source_url is at most 2,048 characters (was 255), else 422 naming source_url; " <>
          "with news_id the item's link is taken whole, and the 422 naming news_id for a " <>
          "link over 2,048 characters is kept.",
        # --- S29 N2 end ---
        # --- S29 B1 begin ---
        "GET /api/v1/portfolios/:portfolio_id/performance/benchmark, " <>
          "GET /api/v1/views/:id/performance/benchmark and GET /api/v1/performance/benchmark " <>
          "(portfolixir.portfolios.benchmark, portfolixir.views.benchmark), GET " <>
          "/api/v1/sales/hindsight (portfolixir.sales.hindsight) and POST /api/v1/predictions " <>
          "(portfolixir.predictions.create), whose descriptions and the position_review " <>
          "prompt now say it; no parameter added: benchmark=security:<id> accepts any " <>
          "security with at least one stored quote, flagged is_benchmark or not, where it " <>
          "accepted a flagged one only; a security with no stored quote answers 422 " <>
          ~s(errors.benchmark ["has no stored quote"], flagged or not, where an unflagged one ) <>
          ~s(answered "is not a benchmark security" and a flagged one compared; a merged-away ) <>
          "id answers as before and names merged_into when the survivor has a stored quote. " <>
          "The comparisons' and sale hindsight's computation_basis carry benchmark_security: " <>
          "flagged, held (not flagged, held today) or unheld, null for a rate or none. " <>
          "is_benchmark keeps its meaning (ADR-0046's amendment, point 2).",
        # --- S29 B1 end ---
        # --- S29 D1 begin ---
        "GET /api/v1/securities (portfolixir.securities.list, whose description says so), " <>
          "changed: data_quality=implausible_quote lists every security with a buy, a sell " <>
          "or a priced inbound delivery whose stored quote of that day, or the latest within " <>
          "7 days before, is below half or above twice its price per unit, held or not " <>
          "(was: held only), so a sold security's series, split-adjusted backwards against " <>
          "bookings in the old units, is named; benchmarks are left out (a held one was " <>
          "listed), and a retired security unless it is held. Each of the envelope's " <>
          "findings adds held true or false, held now; holding_status=held or not_held " <>
          "narrows the set as it narrows any listing (not_held answered nothing before). " <>
          "The envelope's computation_basis.assumptions opens with what the " <>
          "set covers. The Overview's data-quality line still counts the held ones and " <>
          "links to the list with the holding filter held.",
        # --- S29 D1 end ---
        # --- S29 H1 begin ---
        "PATCH /api/v1/securities/:id (portfolixir.securities.update), changed: takes " <>
          ~s[halving_chain, "bitcoin", "bitcoin_cash" or "litecoin" (ADR-0059 §2's registry) ] <>
          "or null to unbind; any other value answers 422 naming halving_chain and writes " <>
          "nothing; nothing sets it by itself. GET /api/v1/securities/:id, the full " <>
          "projection, fields=halving_chain (portfolixir.securities.list's fields enum " <>
          "offers it) and the dossier's security return it, null when unbound. A PATCH " <>
          "of a security a merge took away answers 404 with errors.merged_into {kind, id}, " <>
          "as its reads do (ADR-0050 §12), where it answered the plain 404. A PATCH that " <>
          "sends halving_chain answers halving_events_deleted beside data: the security's " <>
          "halving events an unbinding or rebinding deleted in the same write, one " <>
          "journaled delete each, 0 when the chain stays; a PATCH without it carries no " <>
          "such key.",
        "PATCH /api/v1/security_events/:id (portfolixir.events.update), POST " <>
          "/api/v1/securities/:security_id/events (portfolixir.events.create) and DELETE " <>
          "/api/v1/security_events/:id (portfolixir.events.delete), changed: kind takes " <>
          "halving, which needs chain_height, an integer that is k times the bound chain's " <>
          "halving interval (k >= 1), else 422 naming chain_height; chain_height on any other " <>
          "kind is 422 naming it, and one security holds one event per height (422 " <>
          "chain_height taken). A halving on a security without halving_chain answers 422 " <>
          ~s[errors.code "no_halving_chain"; a create, update or delete of a halving on a ] <>
          ~s[security bound to bitcoin answers 422 errors.code "halving_from_chain" with ] <>
          "errors.chain, the chain reader alone writing it. Every event read (list, " <>
          "upcoming, unconfirmed, stale, the dossier) carries chain_height, null on every " <>
          "other kind; the kind filters take halving; GET /api/v1/events/stale " <>
          "(portfolixir.events.stale) leaves out confirmed halvings.",
        "GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview), " <>
          "changed: events adds dropped, the source's halvings the merge deletes, each with " <>
          "id, kind, date, chain_height and reason height_held (the target holds that " <>
          "height) or chain_differs (the target is bound to another chain or none); a " <>
          "halving moves only otherwise, and none is listed in possible_duplicates. The " <>
          "merge's manifest lists them under security_events.dropped, each delete journaled " <>
          "(ADR-0048's amendment, item 8).",
        # --- S29 H1 end ---
        # --- S29 H6 begin ---
        "GET /api/v1/securities/:id/dossier (portfolixir.securities.dossier), changed: adds " <>
          "cycles, null without the cycles view, else low and top, the next low's and the " <>
          "next top's band of the cycles read, each [window from, window to, price from, price " <>
          "to, state, n] with n the fewest observations of a present part; parts.cycles names " <>
          "the read."
        # --- S29 H6 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 28,
      # Sprint 28's sprint PR. Dated the day after entry 27, because since=
      # compares strictly after a date. Each story of the sprint appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-11-09],
      summary:
        Enum.join(
          [
            # --- Sprint 28 Q begin ---
            "Sprint 28, Q (#1410, #1411): the quote sync stops at a feed of MANUAL or NONE " <>
              "on every path, and its scheduled and full runs leave a retired security " <>
              "alone; portfolixir.quotes.sync and portfolixir.securities.update say so. A " <>
              "provider answer in another currency than the security's is stored nowhere " <>
              "and answers currency_mismatch (#1411), and the currency each sync reads is " <>
              "kept on the security for the data-quality set currency_mismatch (#1415).",
            # --- Sprint 28 Q end ---
            # --- S28 N1 begin ---
            "Sprint 28, N1 (ADR-0056 §7): the labels an outside model writes, closed and " <>
              "journaled under its token: PUT /api/v1/news/labels stores one label of a " <>
              "story (cluster_id, model, prompt_version, event_type, materiality 0 to 3, " <>
              "tone -1 to 1, confidence a decimal string from 0 to 1, and optionally " <>
              "thesis_note_id, clause_idx and suggested_security_id; machine_generated is " <>
              "always true); a field outside them, inside label or beside it, answers 422 " <>
              "naming it, as does a wrong type, a confidence sent as a number, and a story, " <>
              "security, thesis or clause that is not there; a second put of the same " <>
              "cluster_id, model and prompt_version replaces the label in place. GET " <>
              "/api/v1/news/unlabeled answers the stories without a label of prompt_version " <>
              "(limit 10, at most 25), with once per answer the universe a label may suggest " <>
              "and each row security's thesis split into numbered clauses; an unknown " <>
              "parameter answers 422 naming it. The tools portfolixir.news.label_put and " <>
              "portfolixir.news.unlabeled reach them under the companion's label profile " <>
              "(PORTFOLIXIR_MCP_PROFILE=label) only, which lists nothing else; the read, book " <>
              "and full profiles do not list them.",
            # --- S28 N1 end ---
            # --- S28 N2 begin ---
            "Sprint 28, N2 (ADR-0056 §7, §9, §14 items 7 and 8): the labels in the agent's " <>
              "reads. Each read takes one prompt version's labels, prompt_version= or else the " <>
              "version of the label created last, and of it each story's newest label; the " <>
              "list and the digest name it. A label sorts aggregator and thematic stories and " <>
              "never hides an issuer's or a regulator's: GET /api/v1/news/digest takes " <>
              "min_materiality (0 to 3, default 2), and include_unlabeled now adds only the " <>
              "unlabeled ones; its rows add materiality and event_types (at most two) and come " <>
              "most material first, its top title is cut at 50 characters (was 100), and it " <>
              "adds unlabeled, the count of its new stories without a label. GET " <>
              "/api/v1/news/stories takes min_materiality (default 0; on a story's items or the " <>
              "remainder it answers 422) and its story rows add materiality and event_type; GET " <>
              "/api/v1/news/stories/:id adds label {event_type, materiality, tone, confidence, " <>
              "thesis_note_id, clause_idx, machine_generated true}. No read takes tone: it " <>
              "answers 422 naming it. With no label every read answers as before.",
            # --- S28 N2 end ---
            # --- S28 N3 begin ---
            "Sprint 28, N3 (ADR-0056 §9): the digest's consumer cursor, at least once. GET " <>
              "/api/v1/news/digest takes consumer (an identifier as a label's model) and " <>
              "ack_cursor: the server keeps each consumer's confirmed position, a new one " <>
              "starting 24 hours back, answers it as since and carries a cursor; ack_cursor " <>
              "confirms the cursor of an answer handled before the read, a call without " <>
              "ack_cursor reads again from the confirmed position, so a run that breaks off " <>
              "loses nothing, a cursor older than the stored position changes nothing, and a " <>
              "cursor not issued to that consumer answers 422 naming ack_cursor; since beside " <>
              "consumer, and ack_cursor without it, answer 422. The server keeps at most 32 " <>
              "consumers; a new one beyond answers 422 naming the cap. Without consumer the " <>
              "digest keeps no state and answers as_of as before. For a consumer a story is " <>
              "also new when its label of the read's prompt version was written after the " <>
              "position (closing act, AT6). A consumer's truncated answer is paged (closing " <>
              "act, AT5): it carries next_page and no cursor, the consumer sends it as page " <>
              "and only the last page carries the cursor, so a confirmation never passes a " <>
              "row an answer left out; a page token is the consumer's own and no cursor, an " <>
              "edited or another's answers 422 naming page, and one of a position confirmed " <>
              "past since starts again from it with restarted true.",
            # --- S28 N3 end ---
            # --- S28 N4 begin ---
            "Sprint 28, N4 (ADR-0056 §9, #1424): news.assign. PUT " <>
              ~s(/api/v1/news/items/:id/assignment takes {"assignment": {"security_id": id}} ) <>
              "and assigns an aggregator item by hand, or with security_id null gives it back " <>
              "to the matcher's answer now (assigned, unassigned or ambiguous); the item leaves " <>
              "its story and the stories of both securities are reclustered in the write's " <>
              "transaction; journaled under the token as a news_item update. An issuer, " <>
              "regulatory or thematic item answers 422 naming news_id, a security that does not " <>
              "exist 422 naming security_id, a key it does not take 422 naming it, an unknown " <>
              "item 404. The tool portfolixir.news.assign reaches it in the book and full " <>
              "profiles. A label's suggested_security_id assigns nothing, and an unassigned " <>
              "or ambiguous item, in no story, carries none. PUT /api/v1/news/sources no " <>
              "longer fails with \"has already been taken\" when two puts of a new domain race.",
            # --- S28 N4 end ---
            # --- S28 N5 begin ---
            "Sprint 28, N5 (ADR-0056 §8, A2; ADR-0044's amendment of 2026-11-06): a story " <>
              "becomes knowledge only by a confirmed write. A research-log entry of kind " <>
              "evidence or event_result takes headline (at most 80 characters), event_type " <>
              "(earnings, guidance, capital_measure, legal, m_and_a, product, regulatory, " <>
              "macro) and tone (-1, 0, 1), set once; on another kind each answers 422 naming " <>
              "it, and every entry read answers them and news_label_id (null when absent). POST " <>
              "/api/v1/securities/:security_id/notes takes note.cluster_id: the server pre-fills " <>
              "kind evidence, as_of, source_url, source_quality, the headline and the active " <>
              "label's event_type and tone, the caller writes the body and may replace kind, " <>
              "headline, event_type or tone (null leaves one out); as_of, source_url or " <>
              "source_quality beside cluster_id answers 422 naming it, as does a story of another " <>
              "security naming cluster_id. Every member of the story is promoted and names the " <>
              "entry; a second promotion appends another. POST " <>
              "/api/v1/securities/:security_id/events takes event.news_id, the item's link and " <>
              "source quality as the event's source. portfolixir.notes.append no longer " <>
              "requires kind, source_quality and as_of beside cluster_id, and " <>
              "portfolixir.events.create no longer requires source_quality beside news_id.",
            # --- S28 N5 end ---
            # --- S28 N2 yield begin ---
            "Sprint 28, N2's yield (ADR-0056 A3, answering C4): GET /api/v1/news/health " <>
              "answers each feed's yield_30d, its promoted stories over its items in 30 days " <>
              "as a decimal string rounded to 4 places (left out without items), and " <>
              "low_yield, true at 50 items or more with none promoted; the placeholder yield " <>
              "not_measured_until_promotion is gone.",
            # --- S28 N2 yield end ---
            # --- S28 N6 begin ---
            "Sprint 28, N6 (ADR-0056 §9): GET /api/v1/securities/:id/dossier " <>
              "(portfolixir.securities.dossier) adds the part news: count_7d, the security's " <>
              "stories with a member that entered their scope in the last 7 days, " <>
              "primary_7d, max_materiality of their active labels, and newest_primary, its " <>
              "newest primary story at any age (id, title cut at 50, at), in about 50 tokens; " <>
              "the companion now answers the dossier as compact JSON.",
            # --- S28 N6 end ---
            # --- S28 N3 OQ2 begin ---
            "Sprint 28, N3's open question 2: the daily news retention deletes a digest " <>
              "consumer whose last confirmation, or creation, is more than 90 days old, so " <>
              "the cap of 32 frees itself.",
            # --- S28 N3 OQ2 end ---
            # --- S28 N7 begin ---
            "Sprint 28, N7 (ADR-0056 §10, the coverage rule): GET /api/v1/news/registry " <>
              "(portfolixir.news.registry, every profile but label) lists what the news " <>
              "page's Feeds and Quellen tabs show: every registered feed by id (id, url cut " <>
              "at 300 characters as the companion spells it, class, security_id or " <>
              "category_id, language, enabled), then every rated source by domain (domain, " <>
              "tier, set_by hand or seed); limit (default 40, at most 100) counts both, and a " <>
              "truncated page carries cursor; an unknown parameter answers 422 naming it.",
            # --- S28 N7 end ---
            # --- Sprint 28 V1 begin ---
            "Sprint 28, V1 (FR-55): GET /api/v1/version, new, answers the version this " <>
              "instance was built from, read once at compile time (the build arguments " <>
              "PORTFOLIXIR_VERSION, PORTFOLIXIR_COMMIT and PORTFOLIXIR_BUILD_DATE, else the " <>
              "source checkout): kind release (the calendar tag, url its release notes), build " <>
              "(branch, short hash and commit date, url the commit) or unknown (url null), " <>
              "never a guess; the read tool portfolixir.version reaches it in every profile.",
            # --- Sprint 28 V1 end ---
            # --- Sprint 28 S begin ---
            "Sprint 28, S1 (FR-56): the bands read's category_id becomes a filter at every " <>
              "level, the unclassified remainder included; no endpoint or tool is added.",
            "Sprint 28, S3 (FR-57): the bands read takes scale=ttwror, each band's own " <>
              "time-weighted return as a line; no endpoint or tool is added."
            # --- Sprint 28 S end ---
          ],
          " "
        ),
      endpoints: [
        # --- S28 N1 begin ---
        "PUT /api/v1/news/labels",
        "GET /api/v1/news/unlabeled",
        # --- S28 N1 end ---
        # --- S28 N4 begin ---
        "PUT /api/v1/news/items/:id/assignment",
        # --- S28 N4 end ---
        # --- S28 N7 begin ---
        "GET /api/v1/news/registry",
        # --- S28 N7 end ---
        # --- Sprint 28 V1 begin ---
        "GET /api/v1/version"
        # --- Sprint 28 V1 end ---
      ],
      tools: [
        # --- S28 N1 begin ---
        "portfolixir.news.label_put",
        "portfolixir.news.unlabeled",
        # --- S28 N1 end ---
        # --- S28 N4 begin ---
        "portfolixir.news.assign",
        # --- S28 N4 end ---
        # --- S28 N7 begin ---
        "portfolixir.news.registry",
        # --- S28 N7 end ---
        # --- Sprint 28 V1 begin ---
        "portfolixir.version"
        # --- Sprint 28 V1 end ---
      ],
      parameters: [
        # --- Sprint 28 Q begin ---
        "POST /api/v1/securities/:security_id/sync_quotes (portfolixir.quotes.sync, whose " <>
          "description and securities.update's now name the stop; no parameter added): a " <>
          "security whose feed is MANUAL or NONE answers status \"skipped\" with reason " <>
          "\"manual_feed\" and no provider is asked, where it synced; a retired security syncs " <>
          "here as before, while the scheduled run and the page's sync of every security " <>
          ~s(skip it as "retired" and the manual feed as "manual_feed", counted as skipped. ) <>
          "GET /api/v1/securities/:security_id/quotes/manual (portfolixir.quotes.manual) " <>
          "answers sync_adapter false for a security whose feed is MANUAL or NONE (#1410).",
        "POST /api/v1/securities/:security_id/sync_quotes (portfolixir.quotes.sync, whose " <>
          "description lists the reason): a provider answer that states another currency " <>
          "than the security's currency_code, compared as written (GBp is not GBP), stores " <>
          ~s(no quote and answers status "error" with reason "currency_mismatch", where it ) <>
          "stored the closes under the security's currency; an answer that states none is " <>
          "stored as before; the provider's own word is not echoed (#1411). A stated value " <>
          ~s[that is no currency code (not three letters) answers reason "invalid_currency" ] <>
          "the same way, and the provider currency an earlier sync kept stands (closing act).",
        "GET /api/v1/securities (portfolixir.securities.list, whose data_quality enum and " <>
          "description now carry it) takes data_quality=currency_mismatch: every security " <>
          "whose provider_currency, the currency its quote provider stated at the sync that " <>
          "stored it, is present and differs from its currency_code as written, benchmarks " <>
          "left out and retired securities unless held (closing act), as implausible_quote " <>
          "keeps them; null is not yet known, never in the set. The " <>
          "Overview's data-quality line counts it. Under it the envelope adds findings, one " <>
          "per listed security (security_id, currency_code, provider_currency, " <>
          "provider_currency_at in ISO 8601 UTC), and computation_basis (input_series, " <>
          "reference, window, gaps, threshold, assumptions). Paid for by trimming the quote " <>
          "tools' descriptions, and the schema budget's ceilings move down (#1415).",
        "GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview, " <>
          "whose description names it): identifiers.differences lists provider_currency, the " <>
          "currency the source's quote provider stated, wherever it differs from the " <>
          "target's currency_code or the target's own stored one; POST " <>
          "/api/v1/securities/:id/merge (portfolixir.securities.merge) carries it with its " <>
          "time onto a target that has none, journaled, so a moved series keeps its " <>
          "currency_mismatch finding (closing act).",
        # --- Sprint 28 Q end ---
        # --- S28 N2 begin ---
        "GET /api/v1/news/stories (portfolixir.news.list) and GET /api/v1/news/digest " <>
          "(portfolixir.news.digest) take min_materiality and prompt_version, GET " <>
          "/api/v1/news/stories/:id (portfolixir.news.get with cluster_id) prompt_version " <>
          "(ADR-0056 §7, §9; S28 N2)",
        # --- S28 N2 end ---
        # --- S28 N3 begin ---
        "GET /api/v1/news/digest (portfolixir.news.digest) takes consumer and ack_cursor: " <>
          "with consumer the answer's since is the consumer's confirmed position and it " <>
          "carries cursor, <unix seconds>~<tag>, in place of as_of; ack_cursor confirms it " <>
          "on the next call (ADR-0056 §9; S28 N3)",
        "GET /api/v1/news/digest (portfolixir.news.digest) takes page with consumer: a " <>
          "consumer's truncated answer carries next_page in place of cursor, sent back as " <>
          "page; the last page carries the cursor (ADR-0056 §9; S28 closing act, AT5)",
        # --- S28 N3 end ---
        # --- S28 N5 begin ---
        "POST /api/v1/securities/:security_id/notes (portfolixir.notes.append) takes " <>
          "note.cluster_id, headline, event_type and tone, and every entry read answers " <>
          "headline, event_type, tone and news_label_id (ADR-0056 §8; S28 N5)",
        "POST /api/v1/securities/:security_id/events (portfolixir.events.create) takes " <>
          "event.news_id (ADR-0056 §8; S28 N5)",
        # --- S28 N5 end ---
        # --- S28 N2 yield begin ---
        "GET /api/v1/news/health (portfolixir.news.health) answers yield_30d and low_yield " <>
          "per feed in place of yield (ADR-0056 A3, C4; S28 N2)",
        # --- S28 N2 yield end ---
        # --- S28 N6 begin ---
        "GET /api/v1/securities/:id/dossier (portfolixir.securities.dossier) answers the part " <>
          "news and parts.news (ADR-0056 §9; S28 N6)",
        # --- S28 N6 end ---
        # --- S28 N8 begin ---
        "GET /api/v1/news/stories (portfolixir.news.list) with fields=std answers a story " <>
          "row's domain, its representative's, cut at 40 characters as the companion spells " <>
          "it, beside url and note_ids: the source the security's tab „Nachrichten“ shows " <>
          "(ADR-0056 §10; S28 N8)",
        # --- S28 N8 end ---
        # --- Sprint 28 S begin ---
        "GET .../performance/bands (portfolixir.portfolios.bands, portfolixir.views.bands), " <>
          "all three forms: category_id (a category's id, or exactly unclassified) filters " <>
          "every level to that category's subtree, without cash and unclassified: " <>
          "level=total answers one band, the category's line (key category:<id>); " <>
          "level=category one band per direct sub-category over its subtree plus one of kind " <>
          "direct (key direct:<id>, the category's id and name, no colour) for the securities " <>
          "filed in the category itself, or one band, its own, for a category without " <>
          "sub-categories; level=security its securities; category_id=unclassified the " <>
          "securities the tree files nowhere, one band unclassified above the security " <>
          "level. The answer echoes category_id and computation_basis.filter. A call " <>
          "without level answers category, as before; category_id without level=security " <>
          "is no longer a 422, and any other value than an id or unclassified is.",
        "GET .../performance/bands, all three forms, and portfolixir.portfolios.bands and " <>
          "portfolixir.views.bands: scale is value (the default, the answer as before) or " <>
          "ttwror, anything else a 422 naming it; the answer echoes scale. With " <>
          "scale=ttwror each band is a line, its own TTWROR over the window, its buys, " <>
          "sells and deliveries as its flows: returns aligned with dates (null before its " <>
          "first point and after it holds nothing), ttwror its last point, start_value, " <>
          "end_value and net_flows, no values, share, change or members; at most 8 lines " <>
          "by value on the window's last day, no cash, unclassified or other; parent is " <>
          "the view's own line (the performance read's cumulative_ttwror) or the filter's " <>
          "band; computation_basis names flows, start_rule and selection_rule instead of " <>
          "merge_rule. parent is null with scale=value."
        # --- Sprint 28 S end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 27,
      # Sprint 27's sprint PR. Dated the day after entry 26, because since=
      # compares strictly after a date. Each story of the sprint appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-11-08],
      summary:
        Enum.join(
          [
            # --- Sprint 27 S2 begin ---
            "Sprint 27, S2 (I23, FR-53): GET .../performance/bands, new in the performance " <>
              "family's three forms, splits the value series into bands by level (total, " <>
              "category, security) that sum to it exactly on every day, each with its daily " <>
              "values, its share on the last day and its change without flows; the view " <>
              "and view-less forms take base_currency= (a supported code, default EUR, " <>
              "echoed), the currency the screen asks in; the read " <>
              "tools portfolixir.portfolios.bands and portfolixir.views.bands reach it.",
            # --- Sprint 27 S2 end ---
            # --- Sprint 27 N8 begin ---
            "Sprint 27, N8 (ADR-0056 §9, B1): the news layer's upkeep writes, each " <>
              "journaled under its token and closed (an unknown field answers 422 naming " <>
              "it): PUT /api/v1/news/feeds registers or changes a feed, its URL checked " <>
              "with name resolution at once (B2); DELETE /api/v1/news/feeds/:id removes " <>
              "one and keeps its items, detached; PUT /api/v1/news/sources rates a domain " <>
              "by hand; the tools portfolixir.news.feeds_put, portfolixir.news.feeds_delete " <>
              "and portfolixir.news.sources_put reach them, and portfolixir.securities.update " <>
              "takes news_identity and news_watch.",
            # --- Sprint 27 N8 end ---
            # --- Sprint 27 N7 begin ---
            "Sprint 27, N7 (ADR-0056 §9, §11): the news layer's reads, compact and closed " <>
              "(an unknown parameter answers 422 naming it): GET /api/v1/news/stories lists " <>
              "one selector's rows (a security's or a category's stories, a story's items, or " <>
              "the unassigned or ambiguous remainder with candidates) with since by first " <>
              "sight, tier_min, limit, fields=slim|std and a cursor; GET " <>
              "/api/v1/news/stories/:id and GET /api/v1/news/items/:id answer one story or " <>
              "item, the only reads with its excerpt and link; GET /api/v1/news/health " <>
              "answers each feed's freshness and yield and the day's counts; GET " <>
              "/api/v1/news/digest answers one row per security with a story new since " <>
              "since (a view's securities, else the news universe): its short name, count " <>
              "and top story, the quiet securities and the unassigned and ambiguous items " <>
              "as counts, without labels and without a consumer cursor (issuer and " <>
              "regulatory stories always, aggregator and thematic ones with " <>
              "include_unlabeled). The read tools portfolixir.news.list, portfolixir.news.get, " <>
              "portfolixir.news.health and portfolixir.news.digest reach them in every profile " <>
              "and answer compact JSON."
            # --- Sprint 27 N7 end ---
          ],
          " "
        ),
      endpoints: [
        # --- Sprint 27 S2 begin ---
        "GET /api/v1/portfolios/:portfolio_id/performance/bands",
        "GET /api/v1/views/:view_id/performance/bands",
        "GET /api/v1/performance/bands",
        # --- Sprint 27 S2 end ---
        # --- Sprint 27 N8 begin ---
        "PUT /api/v1/news/feeds",
        "DELETE /api/v1/news/feeds/:id",
        "PUT /api/v1/news/sources",
        # --- Sprint 27 N8 end ---
        # --- Sprint 27 N7 begin ---
        "GET /api/v1/news/stories",
        "GET /api/v1/news/stories/:id",
        "GET /api/v1/news/items/:id",
        "GET /api/v1/news/health",
        "GET /api/v1/news/digest"
        # --- Sprint 27 N7 end ---
      ],
      tools: [
        # --- Sprint 27 S2 begin ---
        "portfolixir.portfolios.bands",
        "portfolixir.views.bands",
        # --- Sprint 27 S2 end ---
        # --- Sprint 27 N8 begin ---
        "portfolixir.news.feeds_put",
        "portfolixir.news.feeds_delete",
        "portfolixir.news.sources_put",
        # --- Sprint 27 N8 end ---
        # --- Sprint 27 N7 begin ---
        "portfolixir.news.list",
        "portfolixir.news.get",
        "portfolixir.news.health",
        "portfolixir.news.digest"
        # --- Sprint 27 N7 end ---
      ],
      parameters: [
        # --- Sprint 27 N8 begin ---
        "PATCH /api/v1/securities/:id (portfolixir.securities.update) takes news_identity " <>
          "{cik, aliases, each {token, context, case}} and news_watch (ADR-0056 §2, B1): a key " <>
          "of news_identity not sent keeps its value, an unknown key in it or in an alias " <>
          "answers 422 naming it under news_identity, and news_cik or news_aliases sent " <>
          "directly answer 422; the security's read (GET /api/v1/securities/:id, the update's " <>
          "answer, projection=full and fields=) carries news_identity and news_watch."
        # --- Sprint 27 N8 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 26,
      # Sprint 26's sprint PR. Dated the day after entry 25, because since=
      # compares strictly after a date. Each story of the sprint appends its
      # own summary sentence and items between its own markers.
      date: ~D[2026-11-07],
      # --- Sprint 26 R2 begin ---
      summary:
        "Sprint 26, R2 (ADR-0057 §4): GET /api/v1/sales/hindsight and " <>
          "portfolixir.sales.hindsight take include=reinvestment, what each switch cost: the " <>
          "buys a sale's money went into, found by rule (the same cash account, within 30 " <>
          "days, oldest proceeds first), and per span the kept and the switched side in EUR, " <>
          "before tax and price only; any other include value answers 422, and data.include " <>
          "echoes the include applied. The tool's own bytes " <>
          "stay within the ceilings, paid for by tightening its description.",
      # --- Sprint 26 R2 end ---
      endpoints: [],
      tools: [],
      parameters: [
        # --- Sprint 26 R2 begin ---
        "GET /api/v1/sales/hindsight?include=reinvestment (portfolixir.sales.hindsight's " <>
          "include, whose description now says what the block means; its benchmark " <>
          "parameter's description gives the rate's scale, rate:0.02 = 2 % p.a.), new: each " <>
          "row gains " <>
          "reinvestment {status (matched or no_match), reason (no_buy_within_30_days, " <>
          "proceeds_taken_by_earlier_sale or no_cash_account), cash_account_id, " <>
          "currency_code, proceeds, buys [{buy_id, date, security {id, name, currency_code}, " <>
          "quantity, cash_debit, amount_taken, share_of_buy}], days_to_first_buy, " <>
          "share_of_proceeds_matched (ADR-0057's a: the sum the buys took over the proceeds), " <>
          "unallocated, spans [{span, end_on, status, side, reason, kept, switched, " <>
          "difference, fees_inside, taxes_apart, income_apart}]}, and computation_basis " <>
          "gains reinvestment {rule, window, order, days_to_first_buy, spans, prices, " <>
          "before_tax, price_only, " <>
          "fungible_money, dates, transfers, no_match, currency, no_total}. The proceeds (the " <>
          "sale's booked cash amount on its cash account) go into the buys debiting the same " <>
          "account dated from the sale's date to 30 calendar days after it, of another " <>
          "security, oldest proceeds first by sale date, each buy taking at most its cash " <>
          "debit; same-day sales and same-day buys share pro rata (by remaining proceeds and " <>
          "remaining debit), never by booking id, so a booking deleted and booked again " <>
          "unchanged moves nothing, and a tax_refund of the sold security on the sale's date " <>
          "and account joins its proceeds whatever the booking order; the rest is " <>
          "unallocated and stays out. Per FR-50 span kept = a x the " <>
          "sold quantity x the sold close at the end in EUR, switched = each buy's share x " <>
          "its quantity x the bought close at the end in EUR, or the amount as cash at the " <>
          "end's rate for a buy dated after the end, difference = switched + taxes_apart - " <>
          "kept (before tax: the sale's taxes, a refund negative, are added back as cash " <>
          "at face value, which basis.before_tax says is not a fully before-tax " <>
          "comparison; a buy's own taxes are inside its debit); " <>
          "fees_inside names the fees inside it, income_apart the bought positions' " <>
          "distributions, never added (price only); a span is pending, or incomplete with " <>
          "side kept or switched and its reason. A sale of 1000 into a buy of 5 at 200 whose " <>
          "closes move from 100 to 110 and to 210 reads " <>
          ~s(kept "1100", switched "1050" and difference "-50") <>
          " for 1m. Amounts in currency_code, span figures in EUR, all " <>
          "Decimal strings; benchmark= and include combine. Any other include value, an " <>
          "empty one or a list included (include=reinvestmnt, include=, include[]=...), " <>
          "answers 422 errors.include, so a misspelled include value never drops the block; " <>
          "an unknown key is ignored, as on every read (includ=reinvestment answers 200 " <>
          "without the block), and data.include echoes the include applied ([] or " <>
          "[\"reinvestment\"]), as benchmark is echoed, so the missing block is never " <>
          "silent. Nothing is stored and no field gives a verdict or a total (I18 mode 3; " <>
          "ADR-0057 §4)"
        # --- Sprint 26 R2 end ---
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 25,
      # Sprint 25's sprint PR. Dated the day after entry 24, because since=
      # compares strictly after a date. Each story of the sprint appends its own
      # summary sentence and items: F1 (ADR-0055 §2), a prediction names its
      # security and its benchmark, and neither can be merged away or deleted
      # beneath it; S2 (FR-50; I18 modes 1 and 2, plan D-3), what a sale missed;
      # F4, F5 and N1 (ADR-0055 §5; F32; I13); X1 (#894, idea F21; plan D-4),
      # the three cascading deletes take dry_run, the real delete rolled back.
      date: ~D[2026-11-06],
      summary:
        "Sprint 25, F1 (ADR-0055 §2): a prediction is permanent, so a security a " <>
          "prediction is about, or is scored against as its benchmark, can neither be " <>
          "merged away nor deleted: the merge preview and apply refuse such a source with the " <>
          "guard code predictions, and DELETE /api/v1/securities/:id answers 409 with " <>
          "referenced_by predictions and the remedy retire. " <>
          "Sprint 25, S2 (FR-50): GET /api/v1/sales/hindsight answers what each sale missed, " <>
          "one row per sale booking with four spans after the sale (1m, 3m, 12m and to the " <>
          "latest close), each the sold security's price return in EUR from its close on the " <>
          "sale day, beside the optional benchmark= of the benchmark comparison and the " <>
          "difference, or pending or incomplete with its reason; read-only, no verdict, with " <>
          "its computation_basis (I18 modes 1 and 2; plan D-3). Its MCP tool, " <>
          "portfolixir.sales.hindsight, is new, read-only and in every profile, and its " <>
          "description says it scores nothing and gives no verdict; the schema ceilings grow " <>
          "by its own 2,302 bytes per profile and no more. " <>
          "Sprint 25, F4 (ADR-0055 §5): POST /api/v1/predictions records one permanent " <>
          "call on one security (outperform or underperform a benchmark by resolves_on, " <>
          "with a probability from 0.50 to 0.99), its author, actor and made_at stated by " <>
          "the server, journaled under the token; GET /api/v1/predictions/:id answers it " <>
          "with its resolution derived at read, the closes used and the rule's " <>
          "computation_basis. Nothing edits, withdraws or deletes a prediction. " <>
          "GET /api/v1/predictions lists them with their status at read, the due query " <>
          "among its filters, and GET /api/v1/predictions/calibration scores the resolved " <>
          "ones: the Brier score with its standard error, sharpness, the hit rate, five " <>
          "bands shown from 20 resolved calls (too_few below) and the groups by author " <>
          "and model, with its computation_basis (ADR-0055 §4). Their MCP tools are new: " <>
          "portfolixir.predictions.create, a write that is not destructive, in the book " <>
          "and full profiles as portfolixir.notes.append is, and portfolixir.predictions.list, " <>
          ".get and .calibration, read-only and in every profile; every description says a " <>
          "prediction is permanent, create's before its first field, and the schema " <>
          "ceilings grow by the four tools' own bytes and no more; the merge preview and " <>
          "the delete of a security name predictions among their refusals, paid for by " <>
          "tightening their own wording. " <>
          "Sprint 25, F5 (ADR-0055 §5; idea F32): the MCP prompt position_review walks the " <>
          "agent through one position and ends by asking for predictions, or none, each " <>
          "recorded with portfolixir.predictions.create: a recorded call, never a trade. " <>
          "Sprint 25 closing act (ADR-0055 amendment of 2026-11-05): a prediction is " <>
          "measured from the last close on or before the UTC day it is made, not before it; " <>
          "after resolves_on it stays open until each priced side has a stored close dated on " <>
          "or after resolves_on, at most 7 days, so a resolved call does not flip when a late " <>
          "close arrives; a fixed rate is a fraction up to 1, a rate above it answers 422; a " <>
          "window's return is one division of exact products, so two equal moves in one " <>
          "currency read equal returns. Every read re-resolves under the rules; the four " <>
          "tools' descriptions, the prompt and notes.append say so within the same raise. " <>
          "Sprint 25, N1 (idea I13; plan D-5): portfolixir.notes.append says how an outside " <>
          "aggregator records a news item, as an evidence entry dated the day it became " <>
          "public, a summary and the link, never the article; no parameter is added. " <>
          "Sprint 25, X1: DELETE /api/v1/classifications/:id, " <>
          "DELETE /api/v1/classifications/:classification_id/categories/:id and " <>
          "DELETE /api/v1/views/:id take dry_run=true, and their MCP tools dry_run true: the " <>
          "real delete runs in a transaction that always rolls back, and the answer names what " <>
          "it would remove, per kind the count and the ids, or the refusal the delete answers, " <>
          "with nothing written. To keep the tool list within its schema budget, the three " <>
          "descriptions are shortened, every rule they state kept (#894).",
      endpoints: [
        "GET /api/v1/sales/hindsight",
        "POST /api/v1/predictions",
        "GET /api/v1/predictions",
        "GET /api/v1/predictions/calibration",
        "GET /api/v1/predictions/:id"
      ],
      tools: [
        "portfolixir.sales.hindsight",
        "portfolixir.predictions.create",
        "portfolixir.predictions.list",
        "portfolixir.predictions.get",
        "portfolixir.predictions.calibration"
      ],
      parameters: [
        "GET /api/v1/securities/:id/merge_preview?target_id= and POST /api/v1/securities/:id/merge (portfolixir.securities.merge_preview and portfolixir.securities.merge), no parameter added: a source that a prediction is about, or that a prediction is scored against as its benchmark security, is refused with 409, errors.code predictions among errors.guards, its detail \"security #<id> is named by <n> prediction(s), as the security called or the benchmark: a prediction is permanent (ADR-0055 §2), so it can neither move nor vanish.\"; where merging the other way would pass, the guard's remedy says so, as for research_notes (ADR-0050 §9; ADR-0055 §2)",
        "DELETE /api/v1/securities/:id (portfolixir.securities.delete), no parameter added: a security a prediction names, as the security called or as its benchmark security, answers 409 with errors.referenced_by {\"predictions\": n} (a prediction counted once), errors.remedy retire and errors.remedy_route PATCH /api/v1/securities/:id, the detail naming the predictions in words; nothing is deleted (ADR-0050 §11; ADR-0055 §2)",
        "GET /api/v1/sales/hindsight (portfolixir.sales.hindsight, read-only, in every " <>
          "profile), new: optional portfolio_id, security_id, " <>
          "from and to (the sale date, both inclusive, the bounded dates every read takes), " <>
          "limit (default 100, at most 500, newest sale first, with truncated) and benchmark " <>
          "(rate:<decimal> or security:<id> of a security flagged is_benchmark, read as the " <>
          "benchmark comparison reads it; absent, nothing is compared). It answers {as_of, " <>
          "spans, benchmark, rows, limit, truncated, computation_basis}: one row per booking " <>
          "of type sell, an orphan sell included and an outbound delivery not, " <>
          "{sale_id (the booking's transaction id), portfolio_id, securities_account_id, " <>
          "date, security {id, name, currency_code}, quantity, price and currency_code as " <>
          "booked, start, start_reason, " <>
          "spans}. start is the close standing for the sale day (the last positive close on " <>
          "or before it, at most 7 days older) {stands_for, date, close, stored_close, source, " <>
          "fx_rate, eur_value}; the booked price enters no figure. Each span {span, end_on, " <>
          "days, status, reason, security {return, start, end}, benchmark {return, start, " <>
          "end}, difference}: 1m, 3m and 12m end on the sale day shifted by calendar months, " <>
          "latest on the security's latest stored close (today at most); status complete, " <>
          "pending (an end after today, no figure) or incomplete with reason no_start_close, " <>
          "no_end_close, no_fx_rate or no_benchmark_close (the security's own figure kept). " <>
          "return is the EUR close at the end over the EUR close at the start minus 1, a " <>
          "security benchmark by the same rule over the same dates and a rate compounding " <>
          "daily over the span's days; difference is the security's return minus the " <>
          "benchmark's, null without a benchmark. A sale at a close of 100 followed by 110 a " <>
          "month later reads a 1m return of \"0.1\"; against a benchmark from 200 to 210, a " <>
          ~s(benchmark return of "0.05" and a difference of "0.05". A price return: ) <>
          "distributions after a sale are not booked, so a dividend payer's miss is " <>
          "understated, as computation_basis says. A malformed id, date, limit or benchmark " <>
          "answers 422 naming it, to before from 422 on to; an unknown id answers no rows. " <>
          "Nothing is written (FR-50; plan D-3)",
        "POST /api/v1/predictions (portfolixir.predictions.create, a write in the book and " <>
          "full profiles), new: a prediction object {security_id, direction " <>
          ~s[(outperform | underperform), probability (a decimal string from "0.50" to ] <>
          ~s["0.99" in steps of 0.01; a JSON number is refused), benchmark (security:<id> of ] <>
          "a security flagged is_benchmark, or rate:<decimal>, a fraction from -0.999999 to 1: " <>
          "rate:0.02 is 2 % a year, rate:0 the absolute call, and a rate above 1 answers 422 " <>
          "naming the fraction form), " <>
          "resolves_on (7 to 1,830 days after the UTC day it is made), model (required for " <>
          "an agent's token, refused for the operator's), note_id (optional, a research-log " <>
          "entry of the same security), rationale (optional)}; 201 with the read below. " <>
          "made_at, author and actor are the server's: a body carrying one answers 422 " <>
          "naming it, as every refused field does (0.49 names the other direction). The " <>
          "write is journaled as prediction / create under the token (ADR-0055 §5, write)",
        "GET /api/v1/predictions/:id (portfolixir.predictions.get, read-only, in every " <>
          "profile), new: {id, security_id, direction, probability, " <>
          "benchmark, resolves_on, made_at, made_on, author, actor, model, note_id, " <>
          "rationale, resolution, permanence_note, computation_basis}; resolution {status " <>
          "(open | resolved | unresolved), outcome (hit | miss), reason (no_start_close, " <>
          "no_end_close, no_benchmark_close, no_fx_rate), start_on (the UTC day made: the " <>
          "start close is the last close on or before it), end_on (resolves_on), security " <>
          "{security_id, currency_code, start, end, return}, benchmark (a security's sides " <>
          "as the security's, or {kind rate, rate, from, to, days, return}), excess}, each " <>
          "end {stands_for, date, close, stored_close, source, fx_rate, eur_value}; derived " <>
          "at every read, never stored; status is open while today is on or before " <>
          "resolves_on and after it until each priced side has a stored close dated on or " <>
          "after resolves_on, at most 7 days; 404 for an unknown id (ADR-0055 §5, read)",
        "GET /api/v1/predictions (portfolixir.predictions.list, read-only, in every " <>
          "profile), new: optional security_id, status (open | resolved | " <>
          "unresolved, derived at read), author (operator | agent), model and due_before " <>
          "(the due query: open predictions whose resolves_on is on or before the date, a " <>
          "call waiting for its end close included), " <>
          "limit (default 100, at most 500, newest first, with truncated); it answers " <>
          "{as_of, filters, limit, truncated, predictions, permanence_note, " <>
          "computation_basis}, each prediction read as GET /api/v1/predictions/:id reads " <>
          "it. A malformed filter answers 422 naming it (ADR-0055 §5, list)",
        "GET /api/v1/predictions/calibration (portfolixir.predictions.calibration, " <>
          "read-only, in every profile), new: optional author, model, from and to " <>
          "(resolves_on, both inclusive; to before from 422 on to); it answers {as_of, " <>
          "filters, counts {total, open, resolved, unresolved by reason}, brier {score, " <>
          "standard_error, standard_error_reason, reference \"0.25\"}, sharpness, hit_rate " <>
          "{rate, hits, mean_probability, standard_error, standard_error_reason}, bands " <>
          "(0.50-0.59 to 0.90-0.99, each {from, to, count, mean_probability, hit_rate}, " <>
          "hit_rate the string too_few under 20 resolved calls), groups {author, model} " <>
          "(the same block per author and per model), permanence_note, computation_basis}; " <>
          "every figure a string, null with no resolved call, a standard error null with " <>
          "standard_error_reason no_resolved or one_resolved (ADR-0055 §4, calibration)",
        "The MCP prompt position_review (prompts/get; MCP only, no route serves a prompt), " <>
          "new, under every profile, with one optional argument, security_id: it walks the " <>
          "agent through one position (portfolixir.securities.dossier, the open theses and " <>
          "their invalidation conditions in portfolixir.notes.list, the upcoming events in " <>
          "portfolixir.events.list and the calls already recorded in " <>
          "portfolixir.predictions.list), then asks for predictions (direction, probability " <>
          "from 0.50 to 0.99, resolves_on, benchmark) or none where it has no view, each " <>
          "recorded with portfolixir.predictions.create naming its model and optionally the " <>
          "thesis's note_id; its text says a prediction is permanent and a recorded call, " <>
          "never a trade, no order and no size, and under the read profile it records " <>
          "nothing; it asks the operator which of two matching catalogue rows to keep " <>
          "before recording, checks with portfolixir.quotes.list for a stored close in the " <>
          "last 7 days and uses a rate: benchmark where a benchmark has none, and names the " <>
          "rate as a fraction and the wait for the end close; no tool changed (ADR-0055 §5; " <>
          "idea F32)",
        "POST /api/v1/securities/:security_id/notes (portfolixir.notes.append), no " <>
          "parameter added: the tool's description states how an outside aggregator records " <>
          "a news item, kind evidence, as_of the day it became public, source_url the " <>
          "article, source_quality as judged, a summary and the link, never the article (no " <>
          "news archive), and a direction read from it recorded as a prediction with " <>
          "portfolixir.predictions.create and note_id on the entry, and that any entry, news " <>
          "too, counts for portfolixir.notes.unreviewed, the thesis's review being its " <>
          "last_reviewed_at (thesis and invalidation_check entries); its other wording is " <>
          "tightened to pay for the bytes, every rule it stated kept, the closed sets in the " <>
          "schema (idea I13; plan D-5)",
        "DELETE /api/v1/classifications/:id, " <>
          "DELETE /api/v1/classifications/:classification_id/categories/:id and " <>
          "DELETE /api/v1/views/:id (portfolixir.classifications.delete, " <>
          "portfolixir.classifications.categories.delete and portfolixir.views.delete, whose " <>
          "schemas gain an optional boolean dry_run and whose descriptions name it), dry_run " <>
          "added: dry_run=true runs the real delete inside a transaction that always rolls " <>
          "back and answers 200 " <>
          ~s({"data": {"dry_run": true, "would_remove": {kind: {"count": n, "ids": [...]}}}}) <>
          ", every kind the delete reaches listed, a count of 0 and no ids where none would " <>
          "go: a classification's classifications, categories, assignments, target_plans and " <>
          "targets; a category's categories (itself and those below it), assignments and " <>
          "targets; a view's views, view_include_buckets, view_exclude_buckets, target_plans, " <>
          "targets and depot_snapshots. The ids are the rows the delete then removes, ascending; " <>
          "deleting a tree with two categories, one assigned security and a plan of two targets " <>
          ~s(reads categories {"count": 2, ...}, assignments {"count": 1, ...}, target_plans ) <>
          ~s({"count": 1, ...} and targets {"count": 2, ...}. A delete the server refuses is ) <>
          "refused by its dry run with the same status and body: 422 for a built-in " <>
          "classification, 409 naming the policy rules that read it, 404 for an unknown id. " <>
          "Nothing is written, the audit journal included, and nothing outside the transaction " <>
          "is told. The transaction is REPEATABLE READ, so the reads before and after the " <>
          "delete see one snapshot and a row a concurrent transaction deleted is never " <>
          ~s(listed; a dry run a concurrent change intervened in answers 409 errors.code ) <>
          ~s("concurrent_change" with a detail to retry, nothing deleted. ) <>
          "Absent or false is the delete as before (a view's 204, the others' " <>
          ~s({"data": {"deleted": true}}) <>
          "); any other value, an empty dry_run= included, answers 422 errors.dry_run " <>
          "[\"is invalid\"], and any other query parameter (dryRun, dry-run, dryrun) answers " <>
          "422 naming it, errors.<key> [\"is unknown: this delete takes only dry_run\"]; " <>
          "either deletes nothing, and the three MCP tools refuse a misspelled key before any " <>
          "request (#894; plan D-4)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: ["position_review"],
      removed_prompts: []
    },
    %{
      version: 24,
      # Sprint 24's sprint PR. J1 (#1378; ADR-0017, amendment of 2026-11-04):
      # a delete's journal after is null. Dated the day after entry 23,
      # because since= compares strictly after a date. D1 (FR-49; plan D-2): the
      # position dossier. B1 (I17; ADR-0046, amended 2026-11-04): the costs
      # the real portfolio paid, beside the benchmark gap.
      date: ~D[2026-11-05],
      summary:
        "Sprint 24, J1: every delete entry of the audit journal stores after null, " <>
          "whatever its writer, from the release that ships Sprint 24 on: after a delete " <>
          "nothing stands, and the deleted record is the entry's before, read under the " <>
          "write's lock, as it was. Entries written by release 2026.11.8 and earlier are " <>
          "append-only and keep their two older shapes, a row's delete repeating the deleted " <>
          "record and a set's delete holding the emptied set; the API reference states both " <>
          "and portfolixir.journal.list's description says so, shortened elsewhere to keep " <>
          "its bytes, each rule it states unchanged (#1378). " <>
          "Sprint 24, J2: GET /api/v1/journal and portfolixir.journal.list take since, the " <>
          "family's paged delta (K17): the entries after the cut, oldest first, paged by a " <>
          "cursor as_of, so a walk from any date reaches every entry at least once and " <>
          "skips none, including those past the newest 1000 no read could reach before; " <>
          "without since the read is as it was. The tool's description states the paged " <>
          "delta's in-flight rule in its siblings' words and is shortened to keep its " <>
          "bytes, each rule it states unchanged (I16, #416). " <>
          "Sprint 24, D1 (FR-49): GET /api/v1/securities/:id/dossier answers one security's " <>
          "record, its holdings per depot and in total, its derived metrics, its newest " <>
          "research-log entries, its upcoming and recent events, its categories and its " <>
          "position targets in one read-only call, each part built by the function its own " <>
          "read uses and carrying that read's computation basis or note, with as_of and a " <>
          "parts note naming the read each part mirrors. Its MCP tool, " <>
          "portfolixir.securities.dossier, is new; the schema ceilings grow by its own " <>
          "1,423 bytes per profile and no more (D-2). " <>
          "Sprint 24, B1: every benchmark comparison, of a portfolio, a view and the total, " <>
          "carries costs_paid, the fees and the taxes the real portfolio booked in the " <>
          "comparison's requested window and scope, summed by the cost facet's own rule, a " <>
          "cost counting where the cash account that paid it counts, with its own " <>
          "computation_basis; it stands beside end_value_delta, is never subtracted from it " <>
          "and names no residual (I17; ADR-0046, amended 2026-11-04). " <>
          "portfolixir.portfolios.benchmark and portfolixir.views.benchmark name it; to keep " <>
          "the tool lists within their schema budget, each of the two descriptions is " <>
          "shortened, every rule it states unchanged.",
      endpoints: ["GET /api/v1/securities/:id/dossier"],
      tools: ["portfolixir.securities.dossier"],
      parameters: [
        "GET /api/v1/journal (portfolixir.journal.list, whose description now says so), no parameter added: an entry whose operation is delete carries after null, where it carried the deleted record again (a booking's delete: after equal to before, every field of the row) or the emptied set (a release of manual quotes, security_quotes: {\"security_id\": 42, \"quotes\": []}; a cleared position override, position_bucket_override: {\"id\": null, \"securities_account_id\": 7, \"security_id\": 42}, without its bucket_ids). before is unchanged, the record as stored under the write's lock, so a deleted record is read from before. Entries written by release 2026.11.8 and earlier are not rewritten (the table is append-only) and keep those shapes; create, update and upsert entries are unchanged (#1378; ADR-0017, amendment of 2026-11-04)",
        "GET /api/v1/journal (portfolixir.journal.list, whose input schema gains since), since added, read by the paged delta reads' parser: a date (2026-10-28, the start of that day, UTC), an instant, or the cursor a full page answered as as_of. With since the read answers the entries written strictly after the cut, oldest first by inserted_at and then id (meta.order \"inserted_at:asc,id:asc\"), with since, has_more, a delta_note and a top-level as_of that is the next since: on a full page a cursor at its last entry, 2026-10-28T09:15:02.250000Z~48, its instant to the microsecond the journal stamps, else the read's in-flight bound; meta.as_of stays the read's instant. It combines with resource_type, resource_id, actor_type, operation and include_scenarios, meta.filters echoes it, and limit keeps its default 100 and maximum 1000, so a walk from since=1970-01-01 at the default limit, each answered as_of fed back as the next since, reads 2,500 entries in 25 pages while no write is in flight, and reaches every entry at least once, none skipped, where a read without since showed the newest 1000 at most: a full page that reaches a write still in flight answers an as_of with no ~id, the in-flight bound, and the next read from it may re-deliver entries already read, as the response's delta_note says. An unreadable since or a malformed cursor answers 422 errors.since. Without since the read is unchanged: newest first, no has_more, meta.filters.since null (I16, #416; decision D-4)",
        "GET /api/v1/securities/:id/dossier (portfolixir.securities.dossier, read-only, in " <>
          "every profile), new, no parameter: {security_id, as_of, parts, " <>
          "security, holdings, metrics, research, events, categories, targets}. security is " <>
          "GET /api/v1/securities/:id's data; holdings.rows are the rows of " <>
          "GET /api/v1/portfolios/:portfolio_id/holdings?security_id=:id, one per depot " <>
          "(securities account) holding it, across portfolios, with that read's " <>
          "currency_basis, currency_basis_note and " <>
          "computation_basis, and holdings.total is the security's row of " <>
          "GET /api/v1/holdings/by_security (EUR, valued, unvalued_reason), null when nothing " <>
          "is held, with total_basis {currency, note}: bought 12 into one depot and 3 into " <>
          "another, in one portfolio or in two, rows holds two rows and total.quantity " <>
          "reads \"15\". metrics is " <>
          "GET /api/v1/securities/:id/metrics's data at its default as_of, computation_basis " <>
          "included; research is the newest 5 entries GET /api/v1/securities/:id/notes?limit=5 " <>
          "answers, with has_more (that read's truncated), log_note and rest, the read that " <>
          "pages the rest; events splits GET /api/v1/securities/:id/events at as_of by the " <>
          "span the unconfirmed queue reads: upcoming, every event whose last possible day is " <>
          "as_of or later, soonest first, and past, the newest 5 others, newest first, with " <>
          "has_more, events_note and rest; categories is one row per classification of " <>
          "GET /api/v1/classifications, {classification_id, classification_name, " <>
          "classification_key, built_in, category}, category {id, name, key, path} with path " <>
          "the categories from the root to it, or null where the security is not filed; " <>
          "targets.rows are the rows of GET /api/v1/portfolios/:portfolio_id/position_targets " <>
          "naming the security, per portfolio, in the active plan of the unscoped view " <>
          "(portfolio_id, classification_id, category_id, target_weight, stale; a view's " <>
          "plan is the same read with view=, which parts.targets names), and " <>
          "targets.drift names the read that states each row's drift; the dossier computes " <>
          "no drift. A security with nothing recorded answers each part empty at 200. A " <>
          "merged-away id answers 404 with errors.merged_into {kind, id}, as " <>
          "GET /api/v1/securities/:id does; an unknown id the plain 404. Nothing is written " <>
          "(FR-49)",
        "GET /api/v1/portfolios/:portfolio_id/performance/benchmark, GET /api/v1/views/:view_id/performance/benchmark and GET /api/v1/performance/benchmark (portfolixir.portfolios.benchmark and portfolixir.views.benchmark, whose descriptions now name it), no parameter added: the response gains costs_paid {fees, taxes, window, excluded, computation_basis}, the same for every benchmark of one request. fees and taxes are Decimal strings in the base currency, summed by the rule of GET /api/v1/costs (the fee and tax legs riding any booking plus the standalone fee and tax bookings, tax_refund netted against the taxes, each read in its cash account's currency and converted at the EUR-hub rate stored on its own booking date) over every booking dated inside requested_window, both days included, also where a benchmark's covered window is shorter. A cost counts where the cash account that paid it counts: in the portfolio the account belongs to (under view= only when the account is in that view), in a view whose buckets hold the account, always in the total; a fee on a buy whose depot is in the view and whose cash account is not is outside the view, and a booking without a cash account counts in its portfolio without a view and in the total only. A cost with no stored rate on its booking date is left out of both sums and named in excluded {count, currencies}. A 5.00 EUR fee on a buy in the window, a 10.00 tax and a 2.00 tax_refund read fees \"5\", taxes \"8\"; the same buy dated a day before the window adds nothing; a window with no walked day reads \"0\" for both. computation_basis states input_series, currency, scope, window, window_rule, reference, gaps and not_included: the sums are not subtracted from end_value_delta and no residual is named, because a cost paid early would have compounded until the window's end, which the booked figure leaves out. Every other field is unchanged; nothing is stored (I17; ADR-0046, amended 2026-11-04)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 23,
      # Sprint 23, M1 (#1115): the companion moves from the MCP SDK v1 to v2.
      # Its stdio answers are held against a capture from the v1 build
      # (mcp-server/test/fixtures/stdio-surface.json); two protocol-level
      # refusals read differently. Dated the day after entry 22, because
      # since= compares strictly after a date.
      date: ~D[2026-11-04],
      summary:
        "Sprint 23, M1: the MCP companion runs on the MCP TypeScript SDK v2 " <>
          "(@modelcontextprotocol/server 2.4.0, its HTTP transport from " <>
          "@modelcontextprotocol/node 2.1.2), where it ran on @modelcontextprotocol/sdk " <>
          "1.32.2 (#1115). Every tool's name, title, description, input schema, hints and " <>
          "answer, both prompts, the server instructions and the handshake (protocol version " <>
          "2025-11-25, the same capabilities and server info) are byte for byte what they " <>
          "were, and the companion still serves the 2025-era protocol only, over stdio and " <>
          "HTTP. Two protocol-level refusals read differently; M1 adds no route, tool or " <>
          "prompt. " <>
          "R2 (#1371; ADR-0053, amendment of 2026-11-02) adds a read-only check beside " <>
          "GET /api/v1/transactions/rate_only: the stored buys and sells whose cash misses " <>
          "quantity × price with fees and taxes beyond its tolerance, with as_of, a note and a " <>
          "remedy, writing nothing. Its PATCH /api/v1/transactions/:id refuses an edit of a " <>
          "stored-cash trade's quantity, price, fees, taxes or buy/sell type that does not state " <>
          "gross_amount, or states one the new figures miss beyond that tolerance, where the " <>
          "edit kept the old cash. The read's MCP tool is new; to keep the tool lists within " <>
          "their schema budget, the descriptions of transactions.create, transactions.list, " <>
          "transactions.rate_only, splits.preview, splits.incomplete and holdings.negative " <>
          "are shortened, each rule they state unchanged. Sprint 23, R3: the category " <>
          "result values a member without a quote at its last own trade price, as the " <>
          "valuation does, each position naming price_source and price_date, and " <>
          "portfolixir.portfolios.category_results' description names that rule (#1368). " <>
          "Sprint 23, R4: the trades read's open lots are priced by the holdings read's " <>
          "rule, each naming price_source and price_date, and portfolixir.trades.list's " <>
          "description names that rule (#1369).",
      endpoints: ["GET /api/v1/transactions/cash_mismatch"],
      tools: ["portfolixir.transactions.cash_mismatch"],
      parameters: [
        "prompts/get naming a prompt the companion does not offer (MCP only, no route serves a prompt), no tool changed: the JSON-RPC error keeps code -32602 and its message reads \"Prompt no_such_prompt not found\", where it read \"MCP error -32602: Prompt no_such_prompt not found\": the SDK no longer writes the code into the message, so a client matches the code, not the text (#1115)",
        "tools/call sent without its params object, or with arguments that are not an object (null or a list) (MCP only), no tool changed: the JSON-RPC error is -32602 (invalid params) and its message is \"Invalid tools/call request: \" followed by the schema issues, where it was -32603 (internal error) with the issues alone. A tools/call whose params lack the arguments key, or carry an arguments object, is answered as before: an invalid argument, an unknown tool and a tool the profile leaves out are each a tool result with isError true and the same text (#1115)",
        "GET /api/v1/transactions/cash_mismatch (portfolixir.transactions.cash_mismatch, read-only, in every profile), new, no parameter: {as_of, note, remedy, tolerance_rule, rows}, every stored buy or sell with a gross_amount and no settlement_amount whose cash does not agree with quantity × price plus fees and taxes on a buy, less them on a sell: both sides rounded to two places as ADR-0053 §2 compares an imported row, apart by at most 0.01 plus |quantity| × half a unit of the price's last digit (read at two to six places), the rounding an imported price carries, so a row that passed §2 at import is not listed (7 at a Kurs of 14.29 for a Betrag of 100.00 misses its figures by 0.03, within 0.045): a row edited before ADR-0053's amendment of 2026-11-02, whose cash balance reads the stored cash while its FIFO lots and realized gains read the figures. Each row: id, portfolio_id, security_id, security_name, cash_account_id, date, type, currency_code, and as Decimal strings quantity, price, fees, taxes, stored_cash, derived_cash (what the figures give), difference (stored_cash - derived_cash) and tolerance; a buy of 10 at 81.00 with fees 5.00 and taxes 1.00 stored at 806.00 reads stored_cash 806, derived_cash 816, difference -10, tolerance 0.06. Ordered by date, then id. remedy: state the cash in the booking form (Edit) or as gross_amount with PATCH /api/v1/transactions/:id, the amount settled or the one the figures give; a row stated within its tolerance leaves the list. Uncapped; nothing is rewritten (#1371)",
        "PATCH /api/v1/transactions/:id (portfolixir.transactions.update, whose description now says so), no parameter added: on a buy or a sell that stores gross_amount and no settlement_amount, an update that changes quantity, price, fees or taxes, or turns a buy into a sell or back (the relation's sign flips), without gross_amount answers 422 errors.gross_amount [\"is required when quantity, price, fees, taxes or buy/sell change on a booking that stores its cash\"] and writes nothing, where it stored the new figures beside the old cash: an imported buy of 10 at 80.00 with fees 5.00, taxes 1.00 and cash 806.00 re-priced to 81.00 kept 806.00 while its lot read 816.00. A stated gross_amount that does not agree with quantity × price plus fees and taxes on a buy, less them on a sell (both sides rounded to two places as ADR-0053 §2 compares an imported row, apart by at most 0.01 plus |quantity| × half a unit of the price's last digit (read at two to six places), the rounding an imported price carries, allowed only while the update leaves the price as stored; a price the update sets is checked to the cent) answers 422 errors.gross_amount [\"does not match quantity × price, fees and taxes — expected <amount>\"], 816.00 in the example; within that tolerance, 0.01 in the example, it is stored as stated. A null gross_amount is no cash and answers the first 422; a null or \"\" gross_amount alone, no figure changed, answers 422 errors.gross_amount [\"can't be blank\"] and keeps the stored cash, where it cleared it. A gross_amount stated alone, different from the stored one, is checked against the stored figures the same way, so a cash-only PATCH of 806.00 on the row corrected to 81.00 and 816.00 answers the second 422. An update of none of these, a note, a date or an account, is unchanged and needs no cash; a trade with a settlement_amount keeps the settlement check; a cross-currency row stored without its legs is checked in its stored currency, no rate read. Nothing stored is rewritten (#1371; ADR-0053, amendment of 2026-11-02)",
        "GET /api/v1/category-results, GET /api/v1/portfolios/:portfolio_id/category-results and GET /api/v1/views/:view_id/category-results (portfolixir.portfolios.category_results, whose description now names the price rule and price_source), no parameter added: a member is priced by the rule the valuation's total and the holdings read use (ADR-0010): its latest quote, else its last own trade price, so a category's current_value, invested and result_abs add up to what GET /api/v1/portfolios/:portfolio_id/valuation and the holdings read give for the same positions, where a member without a quote was excluded as no_usable_price although the valuation counted it. Each positions row gains price_source (\"quote\" or \"trade\") and price_date, and basis_note states the rule; only a member with neither a quote nor an own trade price is still excluded as no_usable_price. A category holding such members reads higher covered_count, invested and current_value than before, and excluded_members lists fewer members. Nothing stored changes (#1368; ADR-0010)",
        "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list, whose description now names the price rule), no parameter added: each open lot is priced by the rule GET /api/v1/portfolios/:portfolio_id/holdings prices its holding with, the latest quote close, else the last own trade price across all portfolios in the security's own currency (ADR-0010), and carries price_source (quote | trade) and price_date beside latest_price, null where no price resolves; computation_basis.latest_price states the rule. A security without a quote, bought 15 at 18.00 and 5 at 19.20, reads latest_price 19.20, price_source trade and price_date the second buy's date on both lots, unrealized_pnl_abs 18.00 and 0.00, where latest_price, unrealized_pnl_* and the decomposition were null; a quoted security's lots read as before, with price_source quote. The booking drawer's sell preview prices by the same rule. Nothing stored changes (#1369)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 22,
      # Sprint 22's stacked PR, A1 (#1254): every capped list read outside
      # K17's five delta reads echoes its limit and truncated. Dated the day
      # after entry 21, because since= compares strictly after a date.
      date: ~D[2026-11-03],
      summary:
        "Sprint 22's stacked PR, A1: every capped list read under /api/v1 outside the five " <>
          "delta reads, which K17 gave the fields, now echoes the limit it applied and " <>
          "truncated, true when more rows matched than the answer holds, so a capped answer " <>
          "is no longer taken for the whole one (#1254). The fields sit where the delta reads " <>
          "carry them: beside data when data is the list, inside data when it is an object. " <>
          "No route, tool or prompt is added; the fifteen reads' tool descriptions name the " <>
          "fields. A3: the target reads refuse a malformed classification_id (#1301), and " <>
          "PUT /api/v1/views/:id/buckets honours include_all while an unwrapped view PATCH " <>
          "is refused (#1315). A2: every securities sort breaks its ties by id, so an " <>
          "offset walk neither skips nor repeats (#1294), and the five delta reads refuse " <>
          "offset beside a cursor (#1295). " <>
          "A4: the depot and security merge previews list the external flows a collapse " <>
          "removes (#957). " <>
          "U4: a zero drawdown serves no peak, trough or recovery dates (#1343).",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/journal, GET /api/v1/merges, GET /api/v1/exchange_rates and GET /api/v1/securities/:security_id/quotes (portfolixir.journal.list, portfolixir.merges.list, portfolixir.exchange_rates.list, portfolixir.quotes.list, whose descriptions now name limit and truncated), no parameter added: each answer carries limit, the limit it applied (the default when none was sent), and truncated at the top level beside data, where only the journal echoed its limit, in meta.filters.limit, and the merge records theirs in meta.limit; both meta echoes stay. truncated is true when more rows matched than the answer holds: the journal with limit=1 over two entries answers limit 1, truncated true. The quote history keeps the newest rows of the window, ascending, so a cut leaves out the oldest (#1254)",
        "GET /api/v1/securities/:security_id/quotes/manual, GET /api/v1/snapshots, GET /api/v1/realized_gains, GET /api/v1/external_flows, GET /api/v1/costs, GET /api/v1/notes/unreviewed, GET /api/v1/notes/uncorroborated, GET /api/v1/notes/expiring, GET /api/v1/events/upcoming, GET /api/v1/events/unconfirmed and GET /api/v1/events/stale (portfolixir.quotes.manual, portfolixir.snapshots.list, portfolixir.cashflow.realized_gains, portfolixir.cashflow.external_flows, portfolixir.cashflow.costs, portfolixir.notes.unreviewed, portfolixir.notes.uncorroborated, portfolixir.notes.expiring, portfolixir.events.upcoming, portfolixir.events.unconfirmed, portfolixir.events.stale, whose descriptions now name truncated), no parameter added: data carries truncated beside the limit it already echoed, and the manual-quotes read adds data.limit beside its meta.limit. On the manual-quotes read truncated is true when stretch_count exceeds the stretches listed; on the three cash-flow roll-ups, whose limit counts the years of the annual matrix, when years were left out; on the others when more rows matched than the answer holds (#1254)",
        "GET /api/v1/portfolios/:portfolio_id/targets and GET /api/v1/portfolios/:portfolio_id/position_targets (portfolixir.targets.list, portfolixir.targets.list_positions, unchanged: their schemas already type classification_id as a positive integer): a classification_id that is not a positive integer id answers 422 errors.classification_id [\"is invalid\"], beside plan_id or alone, as the PUT does, where it was dropped and the read answered for every classification, or beside plan_id for the plan's, with 200; an empty classification_id stays absent (#1301)",
        "PUT /api/v1/views/:id/buckets and PATCH /api/v1/views/:id (portfolixir.views.set_buckets, whose schema and description now carry include_all): the PUT takes an optional boolean include_all beside include and exclude and saves it with both sets in the same journaled write, as the bucket picker does, so include_all false narrows a view that includes \"all\" to the include list and true widens it back, and the answer carries the stored flag, where the flag was dropped and the view kept include \"all\" with a 200; absent or null leaves the flag as it is, and any other value answers 422 errors.include_all [\"is invalid\"]. A PATCH carrying name or include_all at the top level of the body, outside the view object, answers 422 naming each such field, [\"must be sent inside the view object\"], and changes nothing, where it answered 200 with the view unchanged; a top-level include or exclude, the PUT's bucket sets sent to the PATCH, answers 422 naming each, [\"is set with PUT /api/v1/views/:id/buckets\"], and changes nothing too; the wrapped PATCH is unchanged (#1315)",
        "GET /api/v1/securities (portfolixir.securities.list, unchanged), no parameter added: every sort, the default name sort, a column, an attribute or a quote figure, breaks its last ties by id, ascending in either direction, so rows sharing a sort value (every security without a value for an attribute) come in one order on every read and a limit/offset walk over them skips none and repeats none, where they came in the order PostgreSQL picked and a walk could skip one and repeat another (#1294)",
        "GET /api/v1/transactions, GET /api/v1/securities, GET /api/v1/securities/:security_id/notes, GET /api/v1/securities/:security_id/events and GET /api/v1/portfolios/:portfolio_id/policy_rules (their tools unchanged: they forward offset only when the caller sends it, and their descriptions already say to page by as_of, never offset): offset beside a cursor-form since, one ending in ~<id>, answers 422 errors.offset [\"is not used with a cursor; page by as_of\"], where the securities list applied the offset after the cursor and skipped rows and the other four reads ignored it; a plain instant or date since keeps the securities list's offset (#1295)",
        "GET /api/v1/securities_accounts/:id/merge_preview (portfolixir.securities_accounts.merge_preview) and GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview), no parameter added: each flow_changes entry of an outcome carries kind, cash_account_id, securities_account_id, security_id, view_id, transaction_id, date, quantity, change, currency_code, valued_at and collapsed_transaction_id, null where a key does not apply, and lists beside absorbed every external flow a collapse removes: removed, a collapsed inbound or outbound delivery, quantity the change in the units that day's flow carries and change their value at the booked price in currency_code (valued_at booked_price), or null where the delivery carries no price (valued_at market); boundary_removed, a collapsed security transfer, buy or sell with exactly one leg in view view_id, one entry per view it straddles: a transfer names the in-view depot and is valued at the day's price (valued_at market), a buy or sell names its cash account and depot with change its booked value across the boundary in the cash account's currency (valued_at booked_value). Collapsing a pair of inbound deliveries of 10 at 80.00 lists removed with quantity \"-10\" and change \"-800\", and the day's flow in GET /api/v1/portfolios/:id/performance falls by exactly 800 after the apply; collapsing a pair of buys of 5 at 88.00 whose depots are in a view and whose cash account is not lists boundary_removed with change \"-440\", and that view's flow goes from 880 to 440. A new flow_basis states the computation basis; the preview lists the flows, not a recomputed return. The cash merge preview is unchanged, and nothing stored changes (#957; ADR-0050 §16 invariant 9)",
        "GET /api/v1/portfolios/:portfolio_id/risk and GET /api/v1/securities/:security_id/metrics (portfolixir.portfolios.risk and the security metrics tool, whose descriptions now say all three dates are null at a drawdown of exactly 0), no parameter added: a max_drawdown of exactly 0 in a window, a portfolio, view or security that never fell below its running peak, serves peak_date, trough_date and recovery_date as null, without insufficient_data, where it served the window's first day for all three, a decline that never happened \"recovered\" on its own day; a real drawdown, however small, keeps its three dates, and a null recovery_date beside a negative value still means not yet recovered. Each read's computation_basis.gaps states the rule; nothing stored changes (#1343)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 21,
      # Sprint 22's sprint PR, R1 (#1291; ADR-0003, amendment of 2026-11-01):
      # every write refuses a JSON number in a financial field. Dated the day
      # after entry 20, because since= compares strictly after a date and a
      # client that read entry 20 on 2026-11-01 must see this one.
      date: ~D[2026-11-02],
      summary:
        "Sprint 22, R1: every write under /api/v1 refuses a JSON number, a float or an " <>
          "integer, in a money, quantity, price, fee, tax or exchange-rate field with a 422 " <>
          "naming the field, errors.<field> [\"must be a decimal string\"], and writes " <>
          "nothing, where the number was cast through a binary float and a value past about " <>
          "17 significant digits was stored as a different number (#1291). A decimal string " <>
          "is accepted as before, and reads are unchanged. The MCP companion's tools already " <>
          "send these fields as strings, so an agent using them sees no change; R1 adds no " <>
          "route, tool or prompt. R6 adds two read-only data-quality reads beside " <>
          "GET /api/v1/holdings/negative, each with as_of, a note and a remedy, writing " <>
          "nothing: the stored split events missing a portfolio that held the security " <>
          "entering the date (#1292), and the stored cross-currency trades with a settlement " <>
          "rate and neither amount (#1290). R7: the income read counts the withheld tax " <>
          "on an interest booking, a bond's coupon included, as it counts a dividend's, " <>
          "gross = net + tax, where it read that tax as 0; nothing stored changes (#1309). " <>
          "R5: a trade a rate cannot complete names why, where every such trade read " <>
          "missing_settlement_leg (#1310, #1311), and the realized-gains basis names the " <>
          "settlement-legs path (#1317). R8: the holdings reads price a holding without a " <>
          "quote at its last own trade price, as the valuation's total does, and name the " <>
          "source (#1316, #1332). R9: the income read's positions are one row per payment " <>
          "currency with native and converted figures, and a year whose payments are all " <>
          "unconverted keeps its annual row (#1274, #1293).",
      endpoints: ["GET /api/v1/splits/incomplete", "GET /api/v1/transactions/rate_only"],
      tools: ["portfolixir.splits.incomplete", "portfolixir.transactions.rate_only"],
      parameters: [
        "Every POST, PUT, PATCH and DELETE under /api/v1, no tool changed: a JSON number in a financial field of the body, at any depth (inside the transaction, security, parameters, profile, allowance_order or statement_snapshot object, and in every row of a list such as the quote batch's quotes), answers 422 with errors naming each such field once, [\"must be a decimal string\"], before the write runs, so nothing is stored; a list under a financial key, church_tax_rates, is refused when one of its items is a number. The fields: amount, gross_amount, security_amount, settlement_amount, face_value, amount_granted, the tax snapshot's money fields (taxable_income, allowance_granted, allowance_used, loss_pot_equities, loss_pot_other, loss_carryforward_prior_years, withholding_tax_pot, withholding_tax_credited), quantity, price, close, fees, taxes, the tax rates and withheld amounts (capital_gains_tax_rate, solidarity_surcharge_rate, church_tax_rate, church_tax_rates, capital_gains_tax_withheld, solidarity_surcharge_withheld, church_tax_withheld), settlement_fx_rate and coupon_rate, and any field named with the suffix _amount, _price, _rate, _rates or _withheld. A POST /api/v1/transactions with \"price\": 100.1 answers {\"errors\": {\"price\": [\"must be a decimal string\"]}}, where it answered 201; with \"price\": \"100.1\" it answers 201 as before, and a quantity of \"1234567890.12345678\" is stored exactly, where the same value as a number was stored as 1234567890.1234567. A JSON null keeps the answer it had, and fields outside these families (ids, tax_year, split ratio terms, target weights, policy thresholds) are unchanged. A security's free-form attributes are not read (#1291; ADR-0003, amendment of 2026-11-01)",
        "GET /api/v1/splits/incomplete (portfolixir.splits.incomplete), new, no parameter: {as_of, note, remedy, rows}, every stored split event (its rows sharing security, date and normalized ratio) that carries no row for a portfolio holding a non-zero position in the security entering the effective date, the split flow's own positioned set; since K09 such a portfolio's FIFO lots are scaled by the split while its holding is not. Each row: security_id, security_name, isin, date, ratio_numerator and ratio_denominator (integers), booked_portfolio_ids, transaction_ids, and missing_portfolios [{portfolio_id, portfolio_name, quantity_before}], quantity_before a Decimal string; ordered by date, then security. remedy: book the same split again through POST /api/v1/splits, which adds only the missing rows, or delete a wrong event with DELETE /api/v1/splits/:transaction_id. Uncapped, as GET /api/v1/holdings/negative is; nothing is booked or rewritten (#1292)",
        "GET /api/v1/transactions/rate_only (portfolixir.transactions.rate_only), new, no parameter: {as_of, note, remedy, rows}, every stored buy or sell booked in another currency than its cash account's with a settlement_fx_rate and neither gross_amount nor settlement_amount, the shape a write has been refused for since H35, whatever the size of its gap (the console's SettlementGuard.violations/0 keeps its one-cent filter). Each row: id, portfolio_id, security_id, security_name, cash_account_id, cash_account_currency_code, date, type, currency_code, and as Decimal strings quantity, price, fees, taxes, settlement_fx_rate, booked_cash (quantity × price plus fees and taxes on a buy, less on a sell, the cash the ledger books), expected_cash (the same with quantity × price × settlement_fx_rate as the settlement) and difference (booked_cash - expected_cash); a buy of 10 at 200.00 USD with 4.90 fees at a rate of 1.000004 in a EUR account reads booked_cash 2004.9, expected_cash 2004.908, difference -0.008. Ordered by date, then id. remedy: record the cash the broker settled as the trade's gross_amount (PATCH /api/v1/transactions/:id), after which the row is no longer listed; the settlement backfill does not touch these rows. Uncapped; nothing is rewritten (#1290)",
        "GET /api/v1/portfolios/:portfolio_id/income (portfolixir.portfolios.income, whose description is unchanged: its \"Gross is net plus withheld tax\" now holds for interest too): an interest booking stored with withheld taxes, a coupon naming its bond included, is read as a dividend is, gross = net + tax, tax = the stored taxes, net = the cash credited (gross_amount), where its tax was read as 0 and its gross as its net: an interest row of gross_amount \"73.62\" and taxes \"26.38\" reads gross 100.00, tax 26.38 and net 73.62 in transactions, and its year's interest_total and total and its positions row's gross and tax include them. An interest row without taxes, and every dividend, read as before; a foreign-currency row converts its gross and tax at its own booking date's rate, as a dividend's do. computation_basis.series now says \"gross is net (gross_amount) plus the withheld tax (taxes), read alike on a dividend and on an interest booking, a bond's coupon included; a booking without taxes has gross equal to net\", where it said interest carries no withholding. Nothing stored changes, and the writes keep accepting taxes on interest; no parameter is added (#1309; the Sprint 22 plan's D-5)",
        "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list) and GET /api/v1/realized_gains (portfolixir.cashflow.realized_gains), no parameter added: unavailable_reason, each lots_missing_leg[] entry's new reason and annualized_return_reason gain three values beside missing_settlement_leg: third_currency (the sale or a lot is priced in neither the security's currency nor its account's), other_account_currency (a lot whose stored legs reach only currencies the sale is not in, e.g. a USD buy through a USD account sold in EUR) and zero_amount (a lot of amount zero, a free allotment, which the rate backfill does not complete); a trade takes the first of third_currency, other_account_currency, zero_amount, missing_settlement_leg its lots name. A third-currency sale serves proceeds, sell_fees and sell_taxes as null. realized_gains' excluded.by_reason gains the three buckets; computation_basis.reference and .gaps name both paths, the close-date rate and the settlement legs. POST /api/v1/exchange_rates/sync's settlement_legs gains skipped_zero_amount, a count kept apart from skipped_no_rate, which no longer counts a zero-amount row; the rows themselves are listed by mix portfolixir.backfill_settlement_legs, not served. Nothing stored changes, and no computation version moves (#1310, #1311, #1317)",
        "GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list), no parameter added: a row is priced by the rule the valuation's total uses (ADR-0010): the latest quote close, else the last own trade price (a buy or sell across all portfolios, a trade booked in another currency converted into the security's at the latest stored rate), so the rows add up to that total, where a holding without a quote read null price, market value and P&L although the total counted it. Each row gains price_source (\"quote\" or \"trade\", null when neither resolves) and price_date, and computation_basis.latest_price states the rule; only a holding with neither a quote nor an own trade keeps a null price and is in no total. Nothing stored changes (#1316, #1332; ADR-0010)",
        "GET /api/v1/portfolios/:portfolio_id/income (portfolixir.portfolios.income, whose description now says \"a row per security and payment currency (native_gross/tax/net in it, gross/tax/net in base)\" and names excluded_count), no parameter added: positions has one row per security and payment currency, the cash account's, where it grouped by the booking's currency, and each row adds currency (the payment currency) and native_gross, native_tax and native_net, Decimal strings in it, beside gross, tax and net, their conversion into base_currency; security_currency is now the security's own currency (the payment currency on a row naming no security). With EUR/USD 1.25 on 2025-04-01 and 1.10 on 2025-10-01, a USD security paid 100.00 net + 25.00 tax on 2025-04-15 and 44.00 + 11.00 on 2025-10-15 into a USD account and 30.00 on 2025-06-02 into a EUR account reads two rows: currency USD, native_gross 180.00, native_tax 36.00, native_net 144.00, gross 150, tax 30, net 120, payment_count 2; and currency EUR, 30.00, 0, 30.00 both ways. Every annual[] row adds excluded_count, its payments with no rate path, and a year whose payments all have none keeps its row with \"0\" totals, where it had no row; each excluded.currencies[] entry adds interest_count, its payments naming no security. computation_basis.gaps says both and computation_basis.positions names the rows' grouping. transactions is unchanged: it already served native_* and the converted gross, tax and net per payment. Nothing stored changes (#1274, #1293)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 20,
      # Sprint 21's stacked PR 2, the UI batch: the PR's one entry (the
      # amendment of 2026-10-27, D-3), its one item #1210's month totals on
      # the Costs read (γ4) and its summary naming every other γ story by its
      # issue as a screen change, with the two places where code under a
      # screen moved (#1187, #1149) and the stored note #1179 renames.
      date: ~D[2026-11-01],
      summary:
        "Sprint 21, the UI batch, by the plan's stories: γ4, every month of the Costs read " <>
          "carries its own total of fees and taxes, and computation_basis.totals states how a " <>
          "month's and a year's totals are formed (#1210). The other γ stories change screens " <>
          "only, which follow the boards 01 to 08 (#1104, #1112, #1114, #1121, #1122, #1123, " <>
          "#1125, #1130, #1138, #1139, #1145, #1147, #1148, #1150, #1151, #1155, #1157, #1158, " <>
          "#1160, #1161, #1162, #1163, #1165, #1166, #1169, #1171, #1178, #1180, #1181, #1191, " <>
          "#1201, #1207, #1208, #1211, #962, and H45 in γ7): #1187 moved the archived-plan rule " <>
          "into the Targets context, which a target write now meets again inside the " <>
          "transaction that writes, the API's 422 bodies byte-identical; #1149's Format, which " <>
          "prints a figure that reads zero without a sign, is web-layer only, the API serving " <>
          "raw Decimals; and #1179, which names a JSON import's rows entries, stores the note " <>
          "of a tax refund split off a JSON entry as \"Auto-split tax refund from entry <n>\", " <>
          "where it read \"from row <n>\", a stored text and no field. No route, tool or prompt " <>
          "is added or removed.",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/costs (portfolixir.cashflow.costs, whose description now says \"a year/month matrix of fees, taxes and a total per month and per year (computation_basis.totals)\"): every annual[].months object, \"1\" to \"12\", adds total beside fees and taxes, a Decimal string equal to that month's fees plus its taxes, both the converted figures: a January of 9.90 fees and 2.10 taxes reads {\"fees\": \"9.9\", \"taxes\": \"2.1\", \"total\": \"12\"}, a May of 12.50 USD fees and 2.50 USD taxes at 1 EUR = 1.25 USD reads fees 10, taxes 2 and total 12, an empty month reads total \"0\", and a month holding only a tax_refund of 4 reads taxes and total \"-4\". A cost with no stored rate on its booking date is in no month's total, as it is in no other, and stays named in excluded. A year's fees_total, taxes_total and total are unchanged, total being the sum of its twelve month totals. computation_basis adds totals: \"each month's total is that month's fees plus its taxes, both after the conversion above; a year's fees_total, taxes_total and total sum its twelve months; an excluded cost is in no total\". No parameter is added (#1210; ADR-0015's amendment of 2026-10-07, identity 2)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 19,
      # Sprint 21's stacked PR 1, the money after the first import: the PR's
      # one entry (the amendment of 2026-10-27, D-3), its items named by their
      # issues and its summary grouped by the plan's α and β stories; #1214
      # moved to the sprint PR and is entry 18's. With it, entry 17's #1133
      # item and entry 16's #1108 trades item are corrected in place (each
      # says so in its comment).
      date: ~D[2026-10-31],
      summary:
        "Sprint 21, the money after the first import, by the plan's stories: α1, a buy or a " <>
          "sell priced in neither its security's currency nor its cash account's is refused " <>
          "on currency_code, naming both (#1199). α2, a history run of the exchange-rate sync " <>
          "derives the settlement legs its rates make derivable and counts them in " <>
          "settlement_legs (#1196). α3, a closed trade is in its sell's currency, each lot " <>
          "entering through its own legs; a trade one of whose lots has no leg in that " <>
          "currency is named unavailable, kept out of every realized-gains total and named " <>
          "apart in excluded, and the security merge preview counts it (#1198), entry 16's " <>
          "#1108 trades item corrected to say the open decision is decided. α4, an interest " <>
          "booking that names a security, a bond's coupon, is that position's income, and the " <>
          "contribution analytics move to computation version 4 (#928). α11, the holdings, " <>
          "trades and category-result reads state whether the buys' and sells' fees and taxes " <>
          "are in their figures, none of which changes (#1212). β1, the import_converter " <>
          "prompt and first_setup's second path name JSON v1 and its decimal rule (#1216). β2, " <>
          "the target reads take a draft's plan_id with the writes' refusals, entry 17's #1133 " <>
          "item corrected to say so (#1185). β3, a metric sort of the securities list sorts the " <>
          "whole list and pages after it (#1186). α5 to α7, β5, β8 and β9 change no answer, " <>
          "field or tool an agent sees, and the import preview stories change nothing an agent " <>
          "sees (α8, α9, H53). No route, tool or prompt is added or removed.",
      endpoints: [],
      tools: [],
      parameters: [
        "POST /api/v1/transactions and PATCH /api/v1/transactions/:id (portfolixir.transactions.create, portfolixir.transactions.update, whose descriptions say so): a buy or a sell priced in neither its security's currency nor its cash account's answers 422 errors.currency_code naming both, [\"must be USD (the security's currency) or EUR (the cash account's)\"], or [\"must be EUR (the currency of the security and of its cash account)\"] where the two are one, and writes nothing, where it was booked. The check runs where the settlement check runs: on a create, and on a PATCH that changes currency_code, security_id, cash_account_id, securities_account_id, type, gross_amount, settlement_amount, fees or taxes, or, on a booking without gross_amount, quantity or price; security_id is new among them, so a PATCH of it also re-runs the settlement check entry 18's H35 item names. A PATCH of the notes or the date of a stored booking priced in a third currency is answered as before and keeps its figures, and a trade priced in its security's or its account's currency is answered as before (#1199; the ADR-0015 amendment of 2026-10-09, point 1)",
        "POST /api/v1/exchange_rates/sync (portfolixir.exchange_rates.sync, whose description says so): a scope=history run that stored rates now derives, in the same single-flight run, the settlement legs (settlement_amount, security_amount, settlement_fx_rate) of every buy and sell booked in its cash account's currency with none of the three stored, from the rate stored for its booking date, each written through the ledger's update, journaled with its pre-image under the system job settlement_backfill and bumping the data version as any booking edit does; a booking priced in a third currency, or carrying any leg, is never rewritten. data adds settlement_legs {status, derived, skipped_no_rate, skipped_changed, stopped_at_transaction_id}: status \"completed\" with integer counts and stopped_at_transaction_id null (skipped_no_rate counts the bookings whose date has no rate yet, skipped_changed those that gained a leg, were deleted, or whose cash, fees, taxes or another input of their legs changed after the run read them, left as they are and derived by a re-run); \"not_run\" with every count 0 when the run stored no rate; \"stopped\" when the ledger refused a booking: still 200, the rates kept, every count null and stopped_at_transaction_id naming the booking. A re-run, this call or mix portfolixir.backfill_settlement_legs, derives the rest; the automatic history run does not retry by itself. scope=latest answers settlement_legs null and derives none. The mix task narrows alike and prints the bookings it passed over (#1196; the ADR-0015 amendment of 2026-10-09, point 6)",
        "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list) and GET /api/v1/realized_gains (portfolixir.cashflow.realized_gains), whose descriptions say so: a closed trade is in its sell's currency_code, and every lot it closes enters in that currency through the lot's own stored settlement legs, never a rate looked up, where a lot booked in another currency than its sell added its amounts unconverted under the sell's code (entry 16's open decision). A dollar share bought through the booking form for 806.00 EUR and sold through a euro import for 957.00 EUR reads currency_code EUR, basis 806, proceeds 957 and realized_pnl_abs 151, where it read basis 1007.5 and realized_pnl_abs -50.5; a trade whose sell and lots are booked in one currency reads as before. Every closed trade adds unavailable_reason, null, and lots_missing_leg, []. A lot with no leg in the sell's currency makes the trade unavailable: unavailable_reason \"missing_settlement_leg\", lots_missing_leg [{open_date, currency_code}] naming each such lot, the sell's own figures kept (quantity, dates, avg_sell_price, sell_fees, sell_taxes, proceeds), and basis, avg_buy_price, buy_fees, buy_taxes, realized_pnl_abs, realized_pnl_pct and annualized_return null, with annualized_return_reason \"missing_settlement_leg\". The realized-gains read leaves such a trade out of trades, the matrix and summary and counts it in excluded, which adds by_reason {no_rate: {count, securities}, missing_settlement_leg: {count, securities}}, its count and securities covering both; computation_basis.gaps and computation_basis.summary name the second reason. computation_basis.fees_and_taxes, which no longer names an open decision, realized_pnl_pct and annualized_return state the rule on both reads. No computation version moves (#1198; the ADR-0015 amendment of 2026-10-09, points 2 to 5). A closed trade whose sell or one of whose lots is priced in neither the security's currency nor its cash account's, a row stored before #1199's refusal, reads the same unavailable shape, where it read a figure adding the row's fees, in its account's currency, under its price's code: a flagged lot is named in lots_missing_leg, and a flagged sell names every lot it closes (#1198; the note of 2026-10-31 to point 4). On the realized-gains read a trade whose sell closes a lot booked in another currency, the sell and every lot carrying their stored leg in the base currency, reads realized_base as the cash its bookings moved, the sale's settlement less the lots', where it read its result converted at the close date's rate: a franc share imported for 1004.00 EUR at 0.94 francs a euro and sold through the booking form for 1154.90 EUR at 0.95 reads realized_base 150.9, where it read 161.4631712862627113801894664887884; each trade adds realized_base_source, \"settlement_legs\" or \"close_date_rate\", and computation_basis.realized_base, new, states both paths (#1198; the note of 2026-10-31 to the paragraph on the sell's currency)",
        "GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview, whose description names the field): each outcome's fifo_realized adds unavailable_trades {source, target, after}, per side the closed trades that close a lot with no settlement leg in their sell's currency, which no year sums; unchanged is false when after differs from source plus target, as it is when the count of unmatched sells moves, and fifo_basis says so. A merge whose trades are all available reads as before (#1198)",
        "GET /api/v1/portfolios/:portfolio_id/performance/contribution, GET /api/v1/views/:view_id/performance/contribution and GET /api/v1/performance/contribution (portfolixir.portfolios.contribution, portfolixir.views.contribution): no field changes. An interest booking that names a security, a bond's coupon, is that position's income and contribution as credited, at the booking day's rate, as a dividend is, where every interest booking was remainder.interest; remainder.interest keeps the interest bookings that name no security, account interest and coupons stored without their bond. Scoped to a view, a coupon credited to an in-view account is its bond's income even when the position sits outside the view. computation_basis.assumptions says both. performance_contribution and performance_view_contribution move from computation version 3 to 4; a value stored at version 3 is not served, and the next read computes it again (#928; ADR-0051, amendment of 2026-10-09)",
        "GET /api/v1/portfolios/:portfolio_id/income (portfolixir.portfolios.income) and POST /api/v1/transactions (portfolixir.transactions.create, whose description now says that an interest booking may name the security whose coupon it is): no field changes. An interest booking that names a security has its own row in positions and is named in excluded.currencies[].securities, as before; what changes is that the Portfolio Performance import now stores the security an interest row names, so an imported coupon sits on its bond's row in positions, where it sat on the row with security_id null, and counts as the bond's income in the contribution reads. A re-import finds a coupon stored before without its bond and books it no second time; a stored booking keeps what it stores. annual and the totals are unchanged (#928)",
        "GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list), GET /api/v1/securities/:security_id/trades (portfolixir.trades.list), and GET /api/v1/portfolios/:portfolio_id/category-results, GET /api/v1/views/:view_id/category-results and GET /api/v1/category-results (portfolixir.portfolios.category_results), whose descriptions say so: no figure changes; each read now states whether the buys' and sells' fees and taxes are in its figures. The holdings read adds computation_basis.fees_and_taxes_in_figures, on every fields= form: cost_basis (quantity × price in the security's currency), avg_cost (its average per share) and base_cost (the settlement leg, the cash before fees and taxes) leave out the buys' fees and taxes, and unrealized_pnl_* and the decomposition are measured against them. The trades read adds computation_basis.fees_and_taxes_in_figures beside fees_and_taxes: an open lot's buy_price, buy_price_native, base_cost and unrealized_pnl_* leave them out, and its buy_fees and buy_taxes are the whole buy's, for original_quantity, the quantity the lot opened with (split-adjusted), the share already in a closed trade's basis being in that trade's buy_fees and buy_taxes; a closed trade's basis includes the buy fees and taxes of the lots it closes, prorated by the quantity it closes, its proceeds are net of the sell's, realized_pnl_abs is after all four, and avg_buy_price and avg_sell_price are prices without them. The category-result reads' basis_note adds that invested is the members' base_cost, without the buys' fees and taxes, so the result is before them, and that a sold position's fees and taxes are in its closed trade's basis (#1212)",
        "The MCP prompts import_converter and first_setup (prompts/get; MCP only, no route serves a prompt), no tool changed: import_converter's description and heading name JSON v1 beside CSV v1, for an export that carries ISINs or other currencies, and its JSON v1 rule writes amount and shares as decimal strings with a point before any decimals, \"1203.00\", or without decimals, \"20\", where it named the first form alone; first_setup's second path, the converter, names the same JSON v1 output. The prompts' names and arguments are unchanged (#1216)",
        "GET /api/v1/portfolios/:portfolio_id/targets and GET /api/v1/portfolios/:portfolio_id/position_targets (portfolixir.targets.list, portfolixir.targets.list_positions, whose schemas and descriptions carry it) take an optional plan_id, a query parameter (an integer of at least 1 in the tools): the plan version to read, a draft or the active plan, where they read the view's active plan, which a read without it, or with a blank one, still reads. It answers the writes' 422s on errors.plan_id: [\"is invalid\"], [\"is not a plan of this portfolio\"], [\"is a plan of another classification\"] beside a classification_id naming another tree, [\"is a plan of another view\"] beside a view= naming another view, and [\"is archived: activate it, or duplicate it into a draft\"]. effective_targets rolls up that plan; with min_drift, drift_weight is the actual weight minus that plan's position target, renormalised as the allocation renormalises a short plan (ADR-0040), as the allocation would compute it with the plan active, in the plan's view, and for a draft drift_basis appends \"; plan_id <id> names a draft, so the position targets are the draft's, measured as the allocation would measure them with the draft active, in its view\". since= combines with it. Entry 17's #1133 item, corrected in place, says so (#1185; ADR-0027, note of 2026-10-31)",
        "GET /api/v1/securities?sort=latest_price, latest_price_date, day_change_abs, day_change_pct, performance_1m or performance_1y (portfolixir.securities.list): the plain list sorts the whole set by the quote figure and pages after the sort with limit and offset, as a data_quality set already did, where it fell back to name order without saying so; a security without the figure sorts last in either direction, and ties go in name order. A delta read (since=) keeps its change order. No field and no refusal is added (#1186)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 18,
      # Sprint 21's Lane S, the security batch of 2026-10-12: the sprint PR's
      # one entry, its items named by the triage's identifiers and its summary
      # grouped by the triage's lanes. Lane M's bumps change no answer, and no
      # tool description names Node, so it is left out. With it, entry 17's
      # #974 item and entry 8's two text-rule items are corrected in place
      # (each says so in its comment).
      date: ~D[2026-10-29],
      summary:
        "Sprint 21, the security batch of 2026-10-12, by the triage's lanes: S1, the API's " <>
          "bearer check counts an IPv6 address by its /64 and answers 429 with Retry-After past " <>
          "an hourly ceiling on first failures from addresses it does not remember (H03), and " <>
          "the token floor stays a length check with a start-up warning, entry 17's #974 item " <>
          "corrected to say so (H20, #1202). S2, the MCP companion refuses to start while " <>
          "Node's environment proxy would carry its API calls (K16). S4, the server bounds a " <>
          "body and its nesting and parses no multipart body (H01, H02); a malformed value " <>
          "answers 422 naming its field where it could answer 500 (H30, H31, H36, H37); a " <>
          "legacy stored rate of 0 is no rate, so a read that met one answers (K06). S6, a " <>
          "cross-currency trade with a rate and neither amount is refused (H35); a split " <>
          "scales the security's whole FIFO queue (K09); the security merge preview states " <>
          "the FIFO realized gains it restates (K11); the income read excludes and names a " <>
          "payment with no rate path (K07); a capped delta read is a page (K17); a " <>
          "transaction update that loses a lock cycle answers a retryable 409 (#1214), and a " <>
          "split and a security merge, and an account create and the first import, take " <>
          "turns (H60, H54); the logo writes and the default view are journaled under the " <>
          "token's principal (H61). S7, merge refusals carry identifiers as data (H11); the " <>
          "text rule refuses every default-ignorable character and a variation selector " <>
          "without a base, entry 8's selector sentences corrected to say so (H12); " <>
          "portfolixir.policy_rules.add_version is hinted destructive and held from the book " <>
          "profile (H13); a policy rule names who last named it (H14); and a tax statement " <>
          "and an allowance order name who recorded and corrected them (K12). S0, S3, S5 and " <>
          "S8, and the batch's other rows, change no answer, field or tool an agent sees. No " <>
          "route, tool or prompt is added or removed.",
      endpoints: [],
      tools: [],
      parameters: [
        "Every authenticated /api/v1 route (the bearer check), no tool changed: an IPv6 address counts as its /64, so the addresses of one /64 share one count and one lock, where each address counted alone; and past an hourly ceiling on first failures from addresses the check does not remember, a wrong token from such an address is answered 429 with Retry-After, where it was answered 401. A wrong token from an address the check remembers, and a correct token, are answered as entry 17's #974 item states (H03). The token floor stays a length check: the application and the companion start with a warning, never a refusal, when a configured token has few distinct characters, and entry 17's #974 item, corrected in place, now says that a token generated as documented, not the 32-byte floor, makes a right guess infeasible (H20, #1202)",
        "The MCP companion's start, no tool changed: while Node's environment proxy is on (NODE_USE_ENV_PROXY or --use-env-proxy) and a proxy is set for the API's scheme, the companion refuses to start unless NO_PROXY names the API host, read the way Node's HTTP client reads it, and its message names NO_PROXY and the host to add, where its API calls, with the API token, went through the proxy. It never changes the proxy itself; without the environment proxy nothing changes (K16)",
        "Every /api/v1 route (the errors the server answers itself), no tool changed: a body over 2,000,000 bytes is answered 413, a lower bound than before, sized to the largest documented body, a quote upsert of 10,000 rows; a JSON body nesting arrays and objects more than 100 levels deep is answered 400 before it is decoded; both in the errors envelope with their status's reason phrase, as before. A multipart/form-data body is no longer parsed, so its fields reach no route, none of which read one (H01, H02)",
        "PUT /api/v1/tax/parameters (portfolixir.tax_parameters.upsert): a church_tax_rates that is null, or a list holding null or a value that is no decimal, answers 422 errors.church_tax_rates and writes nothing, where it could answer 500. Every changeset error the API renders fills only the placeholders its message carries, so a cast error on a list-valued field answers its 422 naming the field, never a 500. A list of decimal strings writes as before (H30)",
        "POST /api/v1/classifications, PATCH /api/v1/classifications/:id, POST /api/v1/classifications/:classification_id/categories and PATCH /api/v1/classifications/:classification_id/categories/:id (portfolixir.classifications.create, portfolixir.classifications.update, portfolixir.classifications.categories.create, portfolixir.classifications.categories.update): a position outside -2147483648 to 2147483647, the column's range, answers 422 errors.position and writes nothing, where it met a server error; the four tools' schemas carry the range as minimum and maximum, so the companion refuses such a value before any request. The range's edges are accepted (H31)",
        "PUT /api/v1/tax/parameters (portfolixir.tax_parameters.upsert) and POST /api/v1/tax/statement_snapshots (portfolixir.tax_snapshots.create): a tax_year the column cannot hold, or a jurisdiction or a holder the text rule refuses, answers 422 naming the field before any lookup runs, where it could answer 500; nothing is stored, and the refusals that held before answer as before (H36)",
        "POST /api/v1/securities and PATCH /api/v1/securities/:id (portfolixir.securities.create, portfolixir.securities.update): attributes.market_cap_rank, the attribute the securities list sorts as a number, is a whole number or its text and is stored as a number; any other value answers 422 errors.attributes [\"market_cap_rank must be a whole number\"] and stores nothing, and an update that leaves a stored value alone is not refused for it. A search hit's rank that is no whole number is dropped. GET /api/v1/securities?sort=attr_market_cap_rank (portfolixir.securities.list) answers 200 whatever a security stored before, a value that is no number sorting with the empty ones, where such a value could answer 500 (H37)",
        "GET /api/v1/portfolios/:portfolio_id/valuation, GET /api/v1/valuation (portfolixir.portfolios.valuation, portfolixir.views.valuation), GET /api/v1/portfolios/:portfolio_id/performance (portfolixir.portfolios.performance), GET /api/v1/portfolios/:portfolio_id/income (portfolixir.portfolios.income), GET /api/v1/external_flows (portfolixir.cashflow.external_flows) and every other read that converts through a stored exchange rate: a rate stored as 0, which a release before 2026.10.1 could store, is no rate, so the figure that needs it excludes and names the booking, or reports the rate missing, as for a day with no rate, where such a read answered 500. GET /api/v1/exchange_rates (portfolixir.exchange_rates.list) still lists the row, which no read deletes or changes. Fields and shapes are unchanged (K06)",
        "POST /api/v1/transactions and PATCH /api/v1/transactions/:id (portfolixir.transactions.create, portfolixir.transactions.update, whose descriptions say so): a buy or a sell booked in another currency than its cash account's that carries a settlement_fx_rate but neither gross_amount nor settlement_amount answers 422 errors.gross_amount [\"is required for a cross-currency trade without a settlement amount: quantity × price plus fees and taxes (<amount>) would be booked in the security's currency as the account's cash; record the cash the broker settled\"] (less fees and taxes on a sell) and writes nothing, where it booked quantity × price as the account's cash; nothing is derived from the rate. The settlement check, this refusal and the mismatch refusal alike, also runs on a PATCH that changes currency_code, cash_account_id or securities_account_id, beside gross_amount, settlement_amount, fees, taxes and type; a PATCH of the notes or the date of an older booking is still never refused by it, and a trade that carries its amounts is answered as before (H35; the ADR-0015 amendment of 2026-10-09)",
        "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list) and GET /api/v1/realized_gains (portfolixir.cashflow.realized_gains): no field changes. A split scales every open lot of the security's FIFO queue once on its date, whatever portfolio bought it, where it scaled only the lots of the portfolios it booked a row for, so where a sale had consumed another portfolio's older lot the open lots, the closed trades and the realized gains now follow the shares held, as the holdings do. Two portfolios each buy 10 at 100, one sells its 10 at 110, a 2:1 split follows, the other sells its 20 at 55: the open lot read 20 at 50 before that sale, and realized_total reads 200 with no unmatched sell. A security whose split met no such sale reads as before (K09; the ADR-0015 amendment of 2026-10-09, note of 2026-10-28)",
        "GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview, whose description names the fields): each outcome of outcome_by_collapse_key_equal adds fifo_realized, the FIFO realized gains the merge restates by pooling the two queues: years, per close year and currency the source's, the target's and the merged after and the change (a side that closes no trade that year null); open_lots, per currency the open lots' cost likewise; unmatched_sells per side; and unchanged, true when no figure moves. The preview adds fifo_basis, which states the rule. Amounts are decimal strings in each trade's currency, never converted, and after equals the trades read's realized_pnl_abs summed per close year once the merge is applied, which GET /api/v1/realized_gains then takes into the base currency by the path its realized_base_source names (worded \"converts at each close date\" until 2026-12-12, #1523); positions' realized_result is named the moving-average result it is. GET /api/v1/securities_accounts/:id/merge_preview (portfolixir.securities_accounts.merge_preview): positions_basis and the description say realized_result is the depot's moving-average result and that a depot merge leaves the FIFO realized gains unchanged. No figure served before changes (K11)",
        "GET /api/v1/portfolios/:portfolio_id/income (portfolixir.portfolios.income, whose description says so): a booking with no stored rate on or before its date on its path to the base currency is excluded from every total, annual, its months and positions, where it was counted at parity, one to one. The payload adds excluded {count, currencies: [{currency_code, count, securities}]} and computation_basis (series, currency, window, reference, gaps), and conversion_note says it. Its transactions row keeps converted false and native_gross, native_tax and native_net, and reads gross, tax and net null, where they carried the native amounts. unconverted_count counts it as before; a booking with a rate path reads as before (K07)",
        "GET /api/v1/transactions, GET /api/v1/securities, GET /api/v1/securities/:security_id/notes, GET /api/v1/securities/:security_id/events and GET /api/v1/portfolios/:portfolio_id/policy_rules (portfolixir.transactions.list, portfolixir.securities.list, portfolixir.notes.list, portfolixir.events.list, portfolixir.policy_rules.list, whose descriptions, and policy_rules.list's since property, now say it): every read echoes truncated, true when more rows matched than it holds, beside the limit it applied: at the top level beside data on the transactions and the securities reads, which add limit too, and inside data on the other three, which already echoed limit. A delta read (since=) returns its rows oldest change first, where it kept the read's own order, and adds has_more: it is true when more rows matched than the page holds, and as_of is then a cursor at the page's last row, \"<ISO8601 instant>~<id>\", to pass as the next since at once, to the read that answered it and to no other; an as_of without ~<id> beside has_more true means the rest waits behind a write still in flight, so poll again later. since accepts the cursor, and a malformed one answers 422 errors.since as any invalid since does; delta_note says it. A page that is not full answers has_more false and the bound, as before, and a read without since keeps its order (K17)",
        "PATCH /api/v1/transactions/:id (portfolixir.transactions.update, whose description names it): an update that loses a lock cycle or a lock wait to a concurrent write of the same rows, such as a cash-account merge, answers 409 {\"errors\": {\"detail\": \"transaction changed while it was being saved, and nothing was saved: read it again and retry the update\"}} and saves nothing, where it answered 500. Every other answer is unchanged (#1214)",
        "POST /api/v1/splits and DELETE /api/v1/splits/:transaction_id (portfolixir.splits.create, portfolixir.splits.delete) beside a security merge (portfolixir.securities.merge), and POST /api/v1/cash_accounts without a portfolio (portfolixir.cash_accounts.create) beside the first import: the two writes take turns, where they could interleave. A split booked or deleted while a merge of its security runs waits for it and then books or removes the rows of every portfolio holding the target; a merge that starts after a split's first row waits for it and is refused by its split guard; an account created without a portfolio while the first import creates the default portfolio waits for it and binds to that one portfolio. No answer's shape changes (H60, H54)",
        "PUT /api/v1/securities/:security_id/logo, DELETE /api/v1/securities/:security_id/logo, POST /api/v1/securities/:security_id/logo/discover and PUT /api/v1/settings/default_view (portfolixir.settings.set_default_view), as GET /api/v1/journal (portfolixir.journal.list) reads them: the logo writes are journaled under the token's principal, where they were journaled as the system job logo, which now names the background discovery alone; a manual override's after-image, and the security's attributes, carry logo_source_host, the host the URL named, which a removal clears. A change of the default view is journaled under its setter as resource_type setting, an upsert, or a delete when cleared, with the previous default in its before-image, where it left no entry; clearing an unset default leaves none. The writes' answers are unchanged (H61; ADR-0017, its Sprint 21 amendment)",
        "GET /api/v1/securities/:id/merge_preview and POST /api/v1/securities/:id/merge (portfolixir.securities.merge_preview, portfolixir.securities.merge, whose descriptions name the new fields): a refusal names an identifier by its kind and carries its stored value as data, never inside the sentence, #965's rule applied to identifiers. invalid_source_isin's detail, in errors.detail and errors.guards, reads \"security #<id>'s stored ISIN fails its check digit …\", and the new errors.source_isin holds the value; identity_unresolvable's detail names the identity by its kinds (\"its ISIN, WKN and currency\", \"its recorded name and currency\") and a former ISIN as \"former ISIN\", the values staying in errors.unresolvable[].ref; a preview's reverse.refused[].detail carries no ISIN. The merge's 422 on identity_choice reads \"is required: both securities carry an ISIN (both in errors.isins) — keep_target_isin keeps the target's ISIN …\", and the new errors.isins {source_isin, target_isin}, a map beside the list-valued fields, holds both. Codes and statuses are unchanged (H11; ADR-0054, amendment of 2026-10-29)",
        "Every write that stores a name, an identifier or free text, over the API and through its MCP tools, and every read's text filter (entry 8's text rule): the 422 that names the field and the characters by code point now covers Unicode's whole Default_Ignorable_Code_Point set, where it covered the tag characters, the bidirectional controls and the other invisible format characters, and a variation selector without a base it can vary, where only a run of two or more selectors was refused; a selector after a pictograph, a keycap's digit, # or *, a CJK ideograph, the CJK fullwidth punctuation and the curly quotation marks, or another base with standardized variants passes, and so does a zero-width joiner between two pictographs. The normalisation that drops format characters from a security's name as it is stored, and from a tax holder or institution, drops the whole set. The MCP companion spells each such character in a tool's result or error as [U+XXXX], as its server instructions say. Entry 8's two text-rule items, corrected in place, say so (H12; ADR-0054, amendment of 2026-10-29)",
        "portfolixir.policy_rules.add_version (POST /api/v1/policy_rules/:id/versions, whose answer is unchanged): its destructiveHint is true, where it was false, since a new version closes the version in force and replaces every scheduled one from its date; idempotentHint stays false, a repeat adding another version. Under PORTFOLIXIR_MCP_PROFILE=book the tool is neither listed nor callable, held with the admin tools, where book listed it; under full it is listed as before (H13)",
        "GET /api/v1/portfolios/:portfolio_id/policy_rules, GET /api/v1/policy_rules/:id and every write that answers a rule (portfolixir.policy_rules.list, portfolixir.policy_rules.get, portfolixir.policy_rules.create and portfolixir.policy_rules.add_version, whose descriptions say so, and portfolixir.policy_rules.rename), and GET /api/v1/portfolios/:portfolio_id/policy_findings (portfolixir.portfolios.policy_findings, whose description names rule_name_author): a rule carries name_author, who last named it, operator for the Risk page or agent for an API or MCP token, set from the credential by the create and by every rename, never from the body, and a finding carries it as rule_name_author; author keeps covering the version, not the name. A rule stored before takes the author of its last journaled rename, or of the version written with its name, null only without either (H14)",
        "GET, POST and PATCH /api/v1/tax/statement_snapshots and GET /api/v1/tax/statement_snapshots/:id (portfolixir.tax_snapshots.list, portfolixir.tax_snapshots.get, portfolixir.tax_snapshots.create, portfolixir.tax_snapshots.update), and GET and PUT /api/v1/tax/allowance_orders (portfolixir.allowance_orders.list, portfolixir.allowance_orders.put), whose descriptions name the pair: a statement and an allowance order carry author, who recorded it, and corrected_by, who corrected it last (null until a correction; for an order, its last replacing put), each operator for the Tax page or agent for an API or MCP token, derived from the credential and never read from the body; an update that changes nothing sets no corrected_by. A row stored before takes what its journaled creation and last correction name, null without one. GET /api/v1/tax/trim_budget (portfolixir.tax_snapshots.trim_budget) adds agent_institutions, the institutions whose statement the agent recorded or corrected last. source stays manual, set by the system (K12; decision T-16)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 17,
      # Sprint 20's commit group γ (nothing a screen shows changes): the
      # group's one entry, opened by C2's first surface change (#1103); C2's
      # other stories, C3 to C6 and the D-14 fixes extend it, each item named by its issue. 17, not
      # 16: β's entry 16 sits beneath it once the groups are put in order,
      # and the meta-test asks for decreasing versions, not contiguous ones.
      # Corrected in place with entry 18 (2026-10-29; H20, #1202): the #974
      # item said the 32-byte floor makes a right guess infeasible; a token
      # generated as documented does, the floor being a length check.
      # Corrected in place with entry 19 (2026-10-31; #1185): the #1133 item
      # said the target reads take no plan_id; since #1185 they take it.
      date: ~D[2026-10-08],
      summary:
        "Sprint 20 γ, the agent's reads and writes (C2): the securities list takes " <>
          "is_retired, as it takes is_benchmark, so an agent finds what it retired in order " <>
          "to restore it, and a data_quality set beside a narrowing it contradicts now " <>
          "matches nothing where the set's own exclusion replaced the caller's (#1103). A " <>
          "data_quality set is filtered before limit/offset page it (#1113). The target " <>
          "writes take an optional plan_id, so a draft plan is edited between its duplicate " <>
          "and its activation, and an archived plan is refused (#1133). A target or " <>
          "cash-target weight refused for its range or precision names its row in errors.row, " <>
          "as the plan editor does (#1143). The plan duplicate and delete descriptions name " <>
          "the position targets they copy and delete (#1135). The " <>
          "schema budget pays for every byte C2 adds, and the ceilings are lowered to the " <>
          "figures measured (D-10). E25's follow-ups (C3): a category write whose parent " <>
          "would put a category below a tree's 32nd level is refused on parent_id, and the " <>
          "category tools name the bound (#940). A bucket assignment's journal entry carries " <>
          "the set it replaced, and a resent set or a clear that removes nothing leaves none (#953). A refusal names another " <>
          "record by its kind and id, never by its stored name (#965). The MCP companion's " <>
          "HTTP listener admits a browser's Origin only under a scheme, name and port it " <>
          "answers under (#956). C4: an IPv6 bind answers its own URL's Host, and an empty " <>
          "host binds loopback (#1137); a correct bearer " <>
          "token passes while its source is locked out, on the MCP companion and on the API " <>
          "while every token it holds meets the 32-byte floor, and a wrong one still counts " <>
          "and keeps the lock (#974). C5: a security " <>
          "merge records an ISIN choice and its date only where it made one, and every merge " <>
          "its collapse_key_equal only where it had key-equal pairs (#1159). C6: a security " <>
          "write that leaves the class empty stores bond for a name with an explicit bond " <>
          "word (#1127). The contribution analytics move to computation version 3, their " <>
          "stored rows carrying the WKN, the payload unchanged (#1154).",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/securities?is_retired= (portfolixir.securities.list, whose schema and description now carry it): true lists only the retired securities, false leaves them out, blank counts as absent, any other value is a 422 on is_retired, as is_benchmark= answers; it narrows together with query, holding_status, is_benchmark, logo_status, data_quality, since and limit/offset. Beside data_quality=stale_quote, missing_quote or missing_logo, which leave retired and benchmark securities out, is_retired=true answers an empty list, and so does is_benchmark=true, which the set's own exclusion used to replace, answering the set's other members; logo_status=present beside missing_logo likewise. Every other combination answers as before (#1103)",
        "GET /api/v1/securities?data_quality=&limit=&offset= (portfolixir.securities.list): stale_quote, missing_quote, missing_fx and two_scales, whose rules read quotes, rates or bookings, now apply limit and offset to the matching securities, after the rule, where they cut the catalog first and a page could come back short or empty while later pages held matches; missing_logo, all query, already did. Only a set's last page is short now. Without limit and offset nothing changes (#1113)",
        "PUT /api/v1/portfolios/:portfolio_id/targets (a body field), DELETE /api/v1/portfolios/:portfolio_id/targets/:category_id and DELETE /api/v1/portfolios/:portfolio_id/position_targets/:category_id/:security_id (a query parameter) take an optional plan_id: the plan version to write, a draft or the active plan, instead of the view's active plan, which a write without it addresses as before. A malformed id answers 422 errors.plan_id [\"is invalid\"]; an unknown plan or another portfolio's [\"is not a plan of this portfolio\"]; on the PUT, another classification's [\"is a plan of another classification\"]; beside a view= naming another view [\"is a plan of another view\"]; an archived plan [\"is archived: activate it, or duplicate it into a draft\"]; each writes nothing. The reads took no plan_id then and followed the active plan; since #1185 they take the same plan_id with the same refusals (corrected with entry 19, #1185). MCP: portfolixir.targets.set, portfolixir.targets.delete and portfolixir.targets.delete_position take plan_id, an integer, and say so; portfolixir.plans.duplicate's description names it as the way to edit the draft (#1133; ADR-0027, note of 2026-10-08)",
        "PUT /api/v1/portfolios/:portfolio_id/targets (portfolixir.targets.set) and PUT /api/v1/portfolios/:portfolio_id/cash_target (portfolixir.portfolios.set_cash_target): a weight refused for lying outside [0, 1] or for more than 6 decimal places now also carries errors.row beside its field error, the row the plan editor puts first: on the targets write {category_id, security_id} of the refused row of the batch, security_id null for a category row; on the cash-target write \"cash\". The field errors are unchanged, a refusal that is not a row's weight (the batch's shape, a category, a plan) carries no row, and the MCP tools pass errors.row through, their descriptions unchanged. This is #945's API half, the two-way coverage the plan editor's row-first refusal was owed (#1143)",
        "portfolixir.plans.duplicate and portfolixir.plans.delete (POST /api/v1/plans/:id/duplicate, DELETE /api/v1/plans/:id): their descriptions name the category and the position targets a version's copy and delete carry, where they said category targets; both routes have always copied and deleted every target of the plan, position rows included, and nothing in their behaviour changes. portfolixir.plans.activate's description no longer restates that a scope has at most one active plan (#1135)",
        "POST /api/v1/classifications/:classification_id/categories and PATCH /api/v1/classifications/:classification_id/categories/:id (portfolixir.classifications.categories.create and portfolixir.classifications.categories.update): a parent_id under which the written category, or the deepest category of the subtree a PATCH moves, would sit below level 32, a tree's last, answers 422 errors.parent_id [\"would put a category on level 33; a classification has at most 32 levels\"], naming the level it would take, and writes nothing. The level walks stopped at 32 before, so a tree built deeper read wrong in the level columns and the level count without notice. Both tool descriptions name the bound; categories.update's no longer lists the fields its schema carries (#940)",
        "GET /api/v1/journal (portfolixir.journal.list): the entries of the bucket assignment writers, resource_type depot_bucket_assignment, cash_account_bucket_assignment and position_bucket_override, now carry a before-image, the set as stored when the write locked its account, where before was null; after is the set as stored, its bucket_ids in id order where they came in the caller's order. A position override's before is null where the position inherited its depot's set and bucket_ids [] where it had none, and an override clear's before is the override it removed. A write that resends the stored set, in any order, leaves no entry, where it left one each time, and a clear of a position that already inherits leaves no entry, where it left a delete whose before was null (DELETE /api/v1/securities_accounts/:id/positions/:security_id/buckets, portfolixir.securities_accounts.clear_position_buckets); neither bumps a derived value. The writes' answers are unchanged (#953; ADR-0017, G02)",
        "POST /api/v1/securities/:security_id/isin-change (portfolixir.securities.isin_change), POST /api/v1/securities and PATCH /api/v1/securities/:id (portfolixir.securities.create, portfolixir.securities.update), POST and PATCH /api/v1/cash_accounts and /api/v1/securities_accounts (their create and update tools), POST /api/v1/splits (portfolixir.splits.create), and the security merge's write_refused errors.write_errors: a refusal that collides with another record names it by its kind and id, where it put its stored name inside the sentence. new_isin, former_isin and isin answer \"is already the current ISIN of security #<id>\", \"is recorded as a former ISIN of security #<id>\" (on isin with \"; delete that alias or record an ISIN change instead\") and \"is still the current ISIN of security #<id>\"; name answers \"is a former name of cash account #<id>: an import naming it books there. Remove it from that account's former names first\" (securities account for a depot); former_names answers \"include the name of cash account #<id> in this portfolio\" or \"include a former name of …\", without the name; a split booked again answers date \"a split for this security is already booked on <date>: transaction #<id> records ratio <n>:<d> for portfolio #<id>\", where it put the portfolio's stored name in quotes. The status codes, the fields and the refusals are unchanged; the record's name is read from the record (#965; E25 S7, F75's rule)",
        "GET /api/v1/securities/:id/merge_preview and POST /api/v1/securities/:id/merge (portfolixir.securities.merge_preview, portfolixir.securities.merge): a refused guard's detail, in errors.detail and errors.guards (and reverse.refused), names every record by its kind and id where it named it by its stored name: policy_rules \"is read by N policy rule(s): #<id> (<status>)\", position_buckets_mismatch \"In depot #<id> … the bucket #<id>\", split_ratio_mismatch \"in portfolio #<id>\", split_linearity \"in portfolio #<id> … in depot #<id>\", and identity_unresolvable's identity \"(…, its recorded name, …)\". A name is read from the record by its id; the refusal's errors carry one beside the detail only as errors.policy_rules[].name and errors.unresolvable[].ref.name, as before, and a depot, a portfolio and a bucket by their ids alone. Codes, data and digests are unchanged (#965)",
        "DELETE /api/v1/securities/:id, DELETE /api/v1/views/:id, DELETE /api/v1/classifications/:id and DELETE /api/v1/classifications/:classification_id/categories/:id (portfolixir.securities.delete, portfolixir.views.delete, portfolixir.classifications.delete, portfolixir.classifications.categories.delete): the 409 for an object a policy rule reads names each rule in errors.detail by its id and status, \"this view is read by N policy rule(s): #<id> (<status>)\", where it put the rule's stored name in quotes; errors.policy_rules keeps each rule's id, name and status. GET /api/v1/cash_accounts/:id/merge_preview, GET /api/v1/securities_accounts/:id/merge_preview and their merges (portfolixir.cash_accounts.merge_preview, portfolixir.cash_accounts.merge, portfolixir.securities_accounts.merge_preview, portfolixir.securities_accounts.merge): a refused guard's detail, in errors.detail and errors.guards, names every bucket by its id, buckets_mismatch \"sits in the buckets #<id>, #<id>\" and \"defaults to the bucket #<id>\", where it added the bucket's stored name in quotes (#978), and position_buckets_mismatch names the position \"security #<id> sits in …\" or \"security #<id> carries an override …\", where it led with the security's stored name. A bucket's and a security's name is read from the record by its id. Codes, data and digests are unchanged (#965; ADR-0054 §4)",
        "The MCP companion's HTTP listener (PORTFOLIXIR_MCP_TRANSPORT=http), no tool changed: a browser request's Origin is compared whole, scheme, name and port, where its host name alone was, so an origin on another loopback port, or the loopback name without a port, is answered 403 {\"errors\": {\"detail\": \"origin not allowed\"}} before its token is read; http:// with the listener's port on 127.0.0.1, localhost, [::1] (never matched before) and the bound address passes, and so does http:// or https:// on each Host value from PORTFOLIXIR_MCP_ALLOWED_HOSTS, a proxy name (never accepted as an origin before) or a host:port such as a browser client's origin. A request without an Origin passes, as before. The Host check answers the loopback names and the bound address with the listener's port only, where it also took them without one, and takes an entry of PORTFOLIXIR_MCP_ALLOWED_HOSTS that carries its own port as it is (#956). An IPv6 bind answers under its bracketed Host ([fd00::7]:4001), the URL the companion prints, where it answered 403; an empty or blank PORTFOLIXIR_MCP_HOST binds 127.0.0.1, as an unset one does, where it bound every interface, and so does an empty pair of brackets ([]), which reads as the loopback default as an empty value does (#1137). The names the Host checks answer, the bound host's and those in PORTFOLIXIR_MCP_ALLOWED_HOSTS, are compared in lower case, so a request under a configured name with capitals, sent in lower case as a browser sends it, reaches the MCP server, where a name with capitals was answered 403 by the SDK's Host check (#956)",
        "Every authenticated /api/v1 route (the bearer check) and the MCP companion's HTTP listener (PORTFOLIXIR_MCP_TOKEN): the token is compared before the source's lockout is consulted: a correct token passes while its source is locked out, where it was answered 429 too; a wrong token counts against its source, locked or not, and is answered 401 up to the threshold and 429 with Retry-After while the lock lasts, each one extending the lock, where a wrong token met during a lock was answered 429 without being counted. A correct token clears its source's count only when the source is not locked. The UI password's login keeps consulting the lock first. The cost: a locked guesser who guesses right is let in, which a token generated as documented, not the 32-byte floor, makes infeasible: the floor is a length check (corrected with entry 18, H20, #1202), so the API compares first only while every configured token meets the 32-byte floor: every token a release boots with does, and so do a from-source server's when PORTFOLIXIR_API_TOKENS or PORTFOLIXIR_API_PRINCIPAL is set, and the companion's, which it refuses to start without; a from-source server that reads PORTFOLIXIR_API_TOKEN alone holds it to none, and while any configured token is shorter the bearer check consults the lock first, as before: a locked source is answered 429 with Retry-After, the correct token too, and a wrong token met during the lock is not counted (#974; the Sprint 20 plan's D-11; ADR-0045 §1, note of 2026-10-08)",
        "POST /api/v1/securities/:id/merge (portfolixir.securities.merge) and GET /api/v1/merges (portfolixir.merges.list): a security merge record's manifest.choices holds identity_choice and isin_changed_on only where the merge made the ISIN choice, both securities carrying an ISIN; otherwise both are null, whatever the request sent, where they held the request's values. The keys and the record's shape are unchanged. A record stored before keeps what it holds: whether it made a choice reads from manifest.identifiers.source_isin and target_isin both being set (#1159)",
        "POST /api/v1/cash_accounts/:id/merge, POST /api/v1/securities_accounts/:id/merge and POST /api/v1/securities/:id/merge (portfolixir.cash_accounts.merge, portfolixir.securities_accounts.merge, portfolixir.securities.merge) and GET /api/v1/merges (portfolixir.merges.list, whose description says each choice is held only where one was made): a merge record's manifest.choices.collapse_key_equal holds the operator's choice only where the plan listed key_equal_pairs; otherwise it is null, whatever the request sent, where it held the request's value. The key and the record's shape are unchanged, and a record stored before keeps what it holds (#1159's rule, applied to the collapse choice under the plan's D-14)",
        "POST /api/v1/securities and PATCH /api/v1/securities/:id (portfolixir.securities.create, portfolixir.securities.update) and the Portfolio Performance import: a write that leaves asset_class empty stores bond where the name carries an explicit bond word, Anleihe, Schuldverschreibung or Pfandbrief, also ending a compound, or the word Notes, Obligation or Obligationen, and no structured-product word, where it stored equity for a name with its issuer's legal form, or nothing; a read of a security that stores no class infers the same. Aktienanleihe stays reverse_convertible, Bundesanleihe government_bond and a name with an ETF token etf; the word Bond and a bare coupon-and-year pattern are not read as a bond. A class stored before is kept and nothing stored is reclassified (#1127; ADR-0012, note of 2026-10-08)",
        "GET /api/v1/portfolios/:portfolio_id/performance/contribution, GET /api/v1/views/:view_id/performance/contribution and GET /api/v1/performance/contribution (portfolixir.portfolios.contribution, portfolixir.views.contribution): no field and no figure changes. The derived values behind them move: performance_contribution and performance_view_contribution go from computation version 2 to 3, because each stored row now carries the security's WKN, which tells twins without an ISIN apart on the screen's table; a value stored at version 2 is not served, and the next read computes it again. The payload carries no wkn, as before (#1154; the derived registry's rule, ADR-0039 §5)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 16,
      # Sprint 20's commit group β (what the ledger reports about it), after
      # Sprint 19 PR β's 15: the group's one entry, opened by its first
      # surface change (B1); B2 rides it, and B3 and B4 extend it.
      # Corrected in place with entry 19 (2026-10-31; #1198): the #1108 trades
      # item named #1198 as an open decision; entry 19 decides it.
      date: ~D[2026-10-08],
      summary:
        "Sprint 20 β, what the ledger reports about it, the ADR-0015 amendment of " <>
          "2026-10-07: a booking's fees and taxes are in its cash account's currency, the " <>
          "currency of the cash leg they are part of, and every reader now converts them " <>
          "from it. B1, a cross-currency closed trade is in one currency: the FIFO matcher " <>
          "adds a trade's fees and taxes to quantity x price only after converting them " <>
          "into the price's currency at the trade's own stored settlement_fx_rate (fee / " <>
          "rate), never a hub rate, so basis, proceeds, realized_pnl_abs and " <>
          "realized_pnl_pct, a lot's buy_fees and buy_taxes, a closed trade's sell_fees and " <>
          "sell_taxes and the annualized return move on such a trade, and realized_base " <>
          "with them; a trade booked in its account's currency or in a third currency, a " <>
          "trade without a stored rate and a same-currency trade read byte-identical figures " <>
          "(#1108). B2, the Costs " <>
          "report reads each fee and tax in its cash account's currency and converts it at " <>
          "the EUR hub rate of its booking date, as the performance walk has since #1051, so " <>
          "a cross-currency trade's fees and taxes move and an unconvertible cost is named " <>
          "by the account's currency (#1107); the income report reads a dividend's cash and " <>
          "withheld tax in its cash account's currency too, so a foreign security's dividend " <>
          "credited to an account in another currency moves, and its detail's currency " <>
          "names the account's; and the deposits-and-withdrawals report reads a deposit's or " <>
          "removal's cash in its cash account's currency, so one booked in another currency " <>
          "with a stored settlement rate moves. B3, a zero cost basis has no return (#1142), " <>
          "plan D-6: a closed trade whose basis is 0 and a holding or open lot whose cost is " <>
          "0 answer realized_pnl_pct or unrealized_pnl_pct null, never \"0\", on every read " <>
          "that serves them, with the rule in the payload's computation_basis, and " <>
          "annualized_return_reason gains no_cost_basis, before the 365-day rule and the " <>
          "solver's. No computation version moves: none of these reads is a " <>
          "registered derived analytic (ADR-0039), so no stored value serves the old " <>
          "figures, and the walk's analytics keep theirs, the walk having read the account's " <>
          "currency since #1051 (entry 14). No route or tool is added; B3's two tool " <>
          "descriptions name the new reason, and the schema budget's ceilings move down (D-10).",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list): on a cross-currency trade booked in the security's currency (ADR-0015), each open lot's buy_fees and buy_taxes and each closed trade's buy_fees, buy_taxes, sell_fees and sell_taxes are converted from the cash account's currency at the trade's own stored settlement_fx_rate (fee / rate), so they, basis, proceeds, realized_pnl_abs, realized_pnl_pct, the lots' costs and annualized_return are all in currency_code where the sell and every lot it closes are booked in one currency; a closed trade closing a lot booked in another currency than its sell, as when a Portfolio Performance import's form meets a trade booked in the security's currency, added them as booked, unconverted, which computation_basis.fees_and_taxes named (#1198, an open decision then, decided with entry 19: such a lot enters through its own settlement legs, or the trade is unavailable). Identity 1: buy 10 at 100 USD settled 800.00 EUR with 5.00 fees and 1.00 taxes, sell 10 at 120 USD settled 960.00 EUR with 3.00 fees: basis 1007.5, proceeds 1196.25, realized_pnl_abs 188.75 USD, where they read 1006, 1197 and 191. A trade booked in its account's currency or in a third currency, one without a stored rate and a same-currency trade are unchanged. computation_basis.fees_and_taxes, new, states the rule (B1, #1108)",
        "GET /api/v1/realized_gains (portfolixir.cashflow.realized_gains): each trade's basis, proceeds, realized_pnl_abs, realized_pnl_pct and annualized_return move as on the trades read, and realized_base, summary.realized_total, the hit rate and the annual matrix with them; identity 1 reads realized_base 151 EUR, the cash the round trip moved (957.00 - 806.00), where it read 152.8. computation_basis.fees_and_taxes, new, states the rule; the close-date conversion is unchanged (B1, #1108)",
        "GET /api/v1/costs (portfolixir.cashflow.costs): each fee and tax, a trade's legs and a standalone cost's cash alike, is read in its cash account's currency and converted from it at the EUR hub rate of its booking date, where it was read in the booking's currency, which on a cross-currency trade is the security's; a booking without a cash account is read in its own. Identity 2: buy 10 at 100 USD settled 790.00 EUR with 5.00 fees and 1.00 taxes reads fees 5, taxes 1, total 6 EUR, where it read 4, 0.8 and 4.8, equal to the walk's trade costs of the day. An unconvertible cost is excluded and named by the account's currency. computation_basis.currency, new, states the rule; series, window, reference and gaps are unchanged (B2, #1107)",
        "GET /api/v1/portfolios/:portfolio_id/income (portfolixir.portfolios.income): a booking's cash and withheld tax are read in its cash account's currency and converted from it, where they were read in the booking's currency, so a dividend of a USD security credited 80.00 EUR net with 20.00 EUR withheld to a EUR account reads gross 100, tax 20, net 80 EUR, where it read 80, 16 and 64, and its transactions row's currency is the account's (EUR), the currency native_gross, native_tax and native_net are in; positions keep grouping by and naming the booking's currency in security_currency. conversion_note says it (B2, #1107)",
        "GET /api/v1/external_flows (portfolixir.cashflow.external_flows): a deposit's or removal's cash is read in its cash account's currency and converted from it, where it was read in the booking's currency, so a deposit booked in USD with a stored settlement rate, 100.00 credited to a EUR account, 1 EUR = 1.25 USD, reads deposits 100 EUR, where it read 80; a flow without a cash account is read in its own currency, and an excluded flow is still named by its cash account. computation_basis.currency, new, states the rule, and conversion_note says it; series, window, reference, gaps and excludes are unchanged (B2, #1107)",
        "GET /api/v1/securities/:security_id/trades (portfolixir.trades.list): a closed trade whose basis is \"0\" (a buy booked at a price of 0 with no fees or taxes, a bonus or free share) reads realized_pnl_pct null, where it read \"0\", and annualized_return null with annualized_return_reason no_cost_basis, where it read no_sign_change or holding_period_under_365_days: the reason comes first, with no cost there is nothing to annualize. An open lot whose cost, quantity x buy_price_native, is \"0\" keeps its unrealized_pnl_abs and reads unrealized_pnl_pct null, where it read \"0\". 12 bonus shares at 0.00, 8 sold at 41.25: realized_pnl_abs 330, realized_pnl_pct null; the 4 left at a latest close of 41.80: unrealized_pnl_abs 167.2, unrealized_pnl_pct null. computation_basis.realized_pnl_pct and computation_basis.unrealized_pnl_pct, new, state the rules, and computation_basis.annualized_return names the reason; the description names it in fewer bytes (B3, #1142)",
        "GET /api/v1/realized_gains (portfolixir.cashflow.realized_gains): a trade whose basis is \"0\" reads realized_pnl_pct null, where it read \"0\", and annualized_return_reason no_cost_basis, as on the trades read; realized_pnl_abs, realized_base and every figure over them are unchanged. computation_basis.realized_pnl_pct, new, states the rule; the description names it in fewer bytes (B3, #1142)",
        "GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list): a holding whose cost_basis is \"0\" (shares delivered in at no cost, a spin-off, or bought at a price of 0) keeps its unrealized_pnl_abs and reads unrealized_pnl_pct null, where it read \"0\"; 15 delivered in and valued at 22.40 read unrealized_pnl_abs 336, unrealized_pnl_pct null. The same null under security_id= (one position) and under fields=. The envelope's computation_basis.unrealized_pnl_pct, new, states the rule (B3, #1142)",
        "GET /api/v1/portfolios/:portfolio_id/holdings (portfolixir.holdings.list) and GET /api/v1/securities/:security_id/trades (portfolixir.trades.list), #1142's last sibling: a holding or an open lot whose base_cost is \"0\" keeps its price_return_abs, currency_return_abs and total_return_base_abs and reads price_return_pct, currency_return_pct and total_return_base_pct null, where they read \"0\" beside the null unrealized_pnl_pct; 15 delivered in at 22.40 read total_return_base_abs 336, the 4 bonus shares left 167.2, every percentage null. computation_basis.decomposition_pct, new on both envelopes, states the rule (B3, #1142)",
        "GET /api/v1/securities?data_quality= (portfolixir.securities.list, whose data_quality enum and description now carry it) takes implausible_quote: every held security for which a buy, a sell or a priced inbound delivery has a stored quote, on its date or the latest within 7 days before it, outside [1/2, 2] of the booking's price per unit in the security's currency, read on the booking's split basis; a booking at a price of 0 or with no quote in the window is not compared, and a security two_scales names is not counted again. The Overview's data-quality line counts this set, and Wealth names its scope's positions by the same rule. Under it the envelope adds findings, one per listed security (security_id, kind, date, price, currency_code, quote_date, close, ratio at scale 6, bookings_outside), and computation_basis (input_series, reference, window, gaps, threshold, assumptions); bought 48.20 and quoted 4.87 that day reads ratio 0.101037. Paid for by trimming two descriptions, and the schema budget's ceilings move down (B4, #1101, D-7)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 15,
      # Sprint 19's PR β (a stranger's first run, and the agent's reads), after
      # PR α's 14: the lane PR's one entry, opened by its first surface change
      # (B5); B2's and B3's surface changes ride it. Dated at promotion, the
      # day after α's entry: entries_since/1 is strictly after, so an agent
      # that polled after α landed (2026-10-06) still sees this one.
      date: ~D[2026-10-07],
      summary:
        "Sprint 19 PR β, a stranger's first run and the agent's reads: B5, the performance, " <>
          "the benchmark comparison and the contribution analysis read the Everything scope " <>
          "with no view, every account in every portfolio, each counted once, in EUR, the hub, " <>
          "where the screen's Everything scope is computed in the first portfolio's base " <>
          "currency (#1056, D-7); the classification screen's all-portfolios category result " <>
          "is a read, and every category-result form names the members it leaves out " <>
          "(#1091's read half); a benchmark= security a merge took away is still refused, now " <>
          "naming the survivor when that is a benchmark security (#959). B2, a stored logo " <>
          "whose file is gone from the logo directory is marked at startup, and its path is " <>
          "never cleared: the logo status read carries file_missing, has_logo is false for " <>
          "such a logo while its path, source and lock read as stored, and the missing-logo " <>
          "sets include it whatever its lock, as portfolixir.securities.list's description " <>
          "says; there is no logo-status tool, and an MCP client reads the mark as " <>
          "logo_file_missing in a security's attributes (securities.get, or securities.list " <>
          "under projection=full) (#933). B3, the " <>
          "companion answers a gateway error on a write, or a write's " <>
          "unreadable answer, as an unknown outcome, names a body that is not JSON by its " <>
          "status and an excerpt, and exits 1 when its HTTP port is taken or invalid (#1043, " <>
          "#1045).",
      endpoints: [
        "GET /api/v1/performance",
        "GET /api/v1/performance/benchmark",
        "GET /api/v1/performance/contribution",
        "GET /api/v1/category-results"
      ],
      tools: [],
      parameters: [
        "GET /api/v1/performance, GET /api/v1/performance/benchmark and GET /api/v1/performance/contribution, new: the view reads of the performance family with no view, over Performance.for_view(nil), Benchmark.for_view(nil) and Contribution.for_view(nil), every account of every portfolio, each counted once, beside GET /api/v1/valuation. Each answers in EUR, the hub, never in the first portfolio's base currency, in its view form's shape with view_id null (and portfolio_id null on the contribution) and no view echo, and takes its view form's parameters: period=, year=, from=/to=, series= where the view form takes it, and benchmark= on the comparison, required as there. None takes a scope: a view= or a portfolio_id= is ignored, as on GET /api/v1/valuation. A bad period is a 422 on period, a missing or refused benchmark a 422 on benchmark. computation_basis.input_series closes on the scope, every account in every portfolio with no view, and the currency, EUR through the hub, and says that the screen's Everything scope is computed in the first portfolio's base currency, so the two differ when that is not EUR. Every figure is the engine's; no computation version moves, and the view and portfolio forms are unchanged (B5, #1056, D-7)",
        "portfolixir.views.performance, portfolixir.views.benchmark and portfolixir.views.contribution: id is optional now, as on portfolixir.views.valuation; omitted, each reads its view-less route above (GET /api/v1/performance, /performance/benchmark, /performance/contribution), benchmark staying required on the comparison; with an id each is unchanged. The scope-twin sentences of the three pairs say the view tool reads every account in EUR with no id, where they said it needs an existing view id and that the portfolio tool is the only read until a view exists. The schema budget pays for it: the needs-a-view text the six descriptions carried is dropped and the ceilings are lowered to the figures measured (B5, #1056, D-10)",
        "GET /api/v1/category-results?classification_id=, new: the per-category result across every portfolio with no view, CategoryResult.for_all_portfolios/2, the roll-up the classification screen shows: scope all, portfolio_id and view_id null, base_currency EUR, no view echo; a member held in a portfolio whose base currency is not EUR has no EUR cost and is excluded as missing_base_cost, and basis_note closes on that scope. A missing classification_id is a 422, an unknown one a 404. Every form of the read (the portfolio read, its view= narrowing, the view read and this one) now also carries excluded_members: each member the roll-up leaves out, once across the tree, sorted by name without regard to case, ties by security_id, with security_id, security_name, category_id (the category it is filed under), reason and native_costs (its cost in the currency it was paid in, [{amount, currency}] with amount a Decimal string, the result's currency first and the others by code, when only that currency keeps it out of a EUR sum, else []), and every form's basis_note names it; every other field and figure is unchanged. The every-portfolio read takes no view= or portfolio_id=: either is ignored, as on GET /api/v1/valuation. portfolixir.portfolios.category_results takes neither portfolio_id nor view for this read, which it used to refuse, and its description names excluded_members (B5, #1091's read half)",
        "benchmark=security:<id> on GET /api/v1/portfolios/:portfolio_id/performance/benchmark, GET /api/v1/views/:view_id/performance/benchmark and GET /api/v1/performance/benchmark (portfolixir.portfolios.benchmark and portfolixir.views.benchmark, which pass the body through): a security a merge took away is still refused with 422 errors.benchmark [\"is not a benchmark security\"] and, when the survivor at the live end of its merge chain is a flagged benchmark security, now also carries errors.merged_into {kind: \"security\", id} naming it, as the merged-away reads do (ADR-0050 §12), so a retry with that id compares. A survivor that is not flagged, a chain that ends at a row deleted since, an id no merge names and a security that is not flagged answer the body they answered before; the benchmark selector's description on portfolixir.portfolios.benchmark names merged_into (B5, #959)",
        "GET /api/v1/securities/:security_id/logo, and the PUT, DELETE and discover answers that carry the same status, add file_missing (a boolean): true when the instance's startup reconciliation found no file in the logo directory for the stored path. has_logo is now false for such a logo; path, source and locked read as stored. Storing a logo (PUT, discover, background discovery) or removing one (DELETE) clears it, and the next start clears it when the file is back (B2, #933)",
        "GET /api/v1/securities?logo_status= and ?data_quality=missing_logo (portfolixir.securities.list, whose data_quality sentence now reads \"missing_logo (none and unlocked, or file gone)\" where it read \"missing_logo (no stored logo, not locked to none)\", in fewer bytes): missing now also holds a stored logo whose file is gone, whatever its lock, a manual one included, beside a security with no logo that is not locked to none; present holds a stored logo whose file is not missing. data_quality=missing_logo still leaves out a benchmark and a retired security, and the Overview's logo count and the securities page's dq=missing_logo list are the same set. An MCP client has no logo-status tool; it reads the mark as logo_file_missing: true in the security's attributes, which portfolixir.securities.get returns and portfolixir.securities.list returns under projection=full (B2, #933)",
        "GET /api/v1/securities/:id/merge_preview (portfolixir.securities.merge_preview): a logo whose file is marked missing is no logo in identifiers.differences, so a marked logo on the source is left out and one on the target reads null against the source's present logo; the logo still follows the target, as before (B2, #933)",
        "The MCP companion: a write answered by a gateway 502, 504, 520 or 524 (except a 502 in the API's own errors envelope), or a 2xx whose body it cannot read, answers outcome unknown, with the advice to re-read before retrying, as a lost connection does; a body that is not JSON is named by its status and a short excerpt, never surfaced as a parse error; a read keeps its rule and is never an unknown outcome (B3, #1045)",
        "The MCP companion over HTTP (PORTFOLIXIR_MCP_TRANSPORT=http): when its port is taken or invalid it exits 1, naming the address and the cause, where it printed its listening line and exited 0 serving nothing (B3, #1043)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 14,
      # Sprint 19's PR α (the money a stranger checks first), after PR #1102's
      # 13: the lane PR's one entry, opened by its first surface change (M3);
      # M4, M6 and M7 extend it, each item named by its story. The date is the
      # entry's latest change, so a since= poller sees each extension.
      date: ~D[2026-10-06],
      summary:
        "Sprint 19 PR α, the money a stranger checks first: M3, a foreign-currency " <>
          "cash account whose balance counted zero on some days of the window because " <>
          "its currency had no rate path to the base currency is named on the " <>
          "performance, the contribution and the benchmark reads, in both forms, with its " <>
          "balance in its own currency, its days and the date its first rate arrived, so the jump " <>
          "that first rate brings into the money result and the currency effect on " <>
          "cash reads as what it is (#1055, ADR-0051 §10). M4, with no field added and no " <>
          "computation version moved beyond M3's, converts a cross-currency trade's fees " <>
          "and taxes to the base currency from its cash account's currency, the currency " <>
          "they are recorded in, not from its price currency: on such a trade the " <>
          "contribution read's position costs, contributions, totals and row order and its " <>
          "cash_currency_effect move, a trade with no rate for its price currency moves its " <>
          "fees and taxes from net_flows into costs, and the snapshot comparison's " <>
          "transaction_costs, real_ttwror_before_costs and cost_recovery move (#1051). " <>
          "M6, with no figure changed and no schema byte added, has every valuation read " <>
          "count the cash accounts it leaves out of total_cash for want of a rate path " <>
          "(unvalued_cash_count) and say so in its valuation_note, with or without the " <>
          "position rows, so the routine roll-up read no longer hides that gap (#1081, D-3). " <>
          "M7 names a bond priced on two scales in either direction and reads a security " <>
          "with no asset class, stored or inferred, that carries bond master data as a bond: " <>
          "the detail read now answers a non-null bond reading, with its figures, for such a " <>
          "security; bond.two_scales carries its direction, forward or reverse; and " <>
          "data_quality takes two_scales, the Overview's set (#1068, D-15). It also changes " <>
          "the asset class a create or update stores for a security written without one: " <>
          "legal forms and structured-product words match as whole words, so a name like " <>
          "\"Muster Computer Corp\" is now stored as equity and a name that only contains " <>
          "\"sa\" or \"actions\" inside a word is now stored unclassified (#1078).",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/portfolios/:portfolio_id/performance and GET /api/v1/views/:view_id/performance (portfolixir.portfolios.performance, portfolixir.views.performance) carry unvalued_cash_accounts: one entry per cash account in the scope that held a non-zero balance and counted zero for want of a rate path to the base currency on at least one day of the window or on the day before it, whose close is the start value, with cash_account_id, name, currency_code, balance (its native balance on the last such day, a Decimal string in that currency, never converted), unvalued_days (its days, the day before the window (the start value) included), unvalued_reason (no_rate), unvalued_through_end (true when it still counted zero on the window's last day) and first_rate_date (the ISO date its currency's first rate path arrived, when that falls inside the window and the account held money at zero on the day before — the day its whole balance entered the money result — else null), sorted by name; [] when every balance was valued and on an empty window. computation_basis.gaps names the field. Every other field and figure is unchanged (M3, #1055)",
        "GET /api/v1/portfolios/:portfolio_id/performance/contribution and GET /api/v1/views/:view_id/performance/contribution (portfolixir.portfolios.contribution, portfolixir.views.contribution) carry the same unvalued_cash_accounts for the contribution's window, equal to the performance read's of the same scope and window: the first rate brings such a balance's whole value into remainder.cash_currency_effect, and first_rate_date names the day. computation_basis.gaps names the field where it said that no account is named. Every other field and figure is unchanged; the MCP tools pass the field through, their descriptions unchanged (M3, #1055)",
        "GET /api/v1/portfolios/:portfolio_id/performance/benchmark and GET /api/v1/views/:view_id/performance/benchmark (portfolixir.portfolios.benchmark, portfolixir.views.benchmark) carry the same unvalued_cash_accounts (balance, unvalued_days, unvalued_through_end, first_rate_date) for the covered window, whose portfolio_ttwror and end_value_delta hold the jump a first rate brings; [] on a comparison with no covered window. computation_basis.gaps names the field. Every other field and figure is unchanged (M3, #1055)",
        "GET /api/v1/portfolios/:portfolio_id/valuation, GET /api/v1/views/:view_id/valuation and GET /api/v1/valuation (portfolixir.portfolios.valuation, and portfolixir.views.valuation with and without an id) carry unvalued_cash_count, with and without include_positions: the cash accounts in scope whose currency has no stored rate path to the base currency and whose balance is not zero, which total_cash and total_with_cash leave out; an empty such account is listed in cash_balances with valued: false and not counted. Each form's valuation_note states the rule. total_cash, total_with_cash and every other field and figure are unchanged; the MCP tools pass the field through, their descriptions unchanged (M6, #1081, D-3)",
        "GET /api/v1/securities?data_quality= (portfolixir.securities.list, whose data_quality enum and description now carry it) takes two_scales: every security the bond two-scales guard names, catalog-wide and in either direction, which is the set the Overview's data-quality line counts and the securities page's dq=two_scales lists. A member is read as a bond (below) and has a stored quote and a booked price per unit (a buy or a priced inbound delivery) on the other scale. Like missing_fx it is no catalog-hygiene set, so a retired or benchmark bond stays in it; an unknown value is still a 422 on data_quality (M7, #1068, D-15)",
        "GET /api/v1/securities/:id (portfolixir.securities.get): bond, the reading, is served for a security whose effective asset class is bond or government_bond, as before, and now also for one with no asset class, stored or inferred, that carries a maturity_date or coupon_rate and whose name is not a structured product's; such a security's bond was null and now carries its figures. A security shown under any other class, stored or inferred, keeps bond null whatever master data it carries. bond.two_scales gains direction: forward (the latest stored quote 20 to 500 times a booked price per unit, quotes near 100 beside bookings near 1, every money figure a hundred times too high) or reverse (the quote 1/500 to 1/20 of one and itself at most 5, quotes near 1 beside bookings near 100, the bond a hundred times too low in every total); unit_scale_bookings and last_unit_scale_booking keep their names and hold the bookings in the band either way, the forward finding is reported where both occur, and rule states both bands and the bond signal. Nothing is converted; every other field is unchanged (M7, #1068, D-15)",
        "POST /api/v1/securities and PATCH /api/v1/securities/:id (portfolixir.securities.create, portfolixir.securities.update) store a different asset_class for some names written without one: the inference reads S.A., SA, SAS, Actions and Aandelen as legal forms, and Turbo, Disc, Discount, Call(s), Put(s), O.End and Em.-u.Handelsg.mbH as structured-product words, only as whole words, so \"Muster Computer Corp\" is now stored as equity rather than unclassified, and a name that has only \"sa\", \"actions\" or \"aandelen\" inside a word (\"Global Transactions Group\") is now stored unclassified rather than equity. A stored class is never changed by this; the effective class GET answers for a security that stores none can change the same way (#1078)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 13,
      # After Sprint 18's PR γ (PR #1102): retiring a security reached over
      # MCP — the operator's way to take a sold-out or delisted security out
      # of the catalog-hygiene checks, and the remedy
      # portfolixir.securities.delete names when research notes or
      # policy-rule versions reference a security — and the sets it clears.
      date: ~D[2026-10-05],
      summary:
        "An MCP client can retire a security: portfolixir.securities.update takes " <>
          "is_retired, which takes a sold-out or delisted security out of the catalog-hygiene " <>
          "checks and is the remedy portfolixir.securities.delete names when research notes or " <>
          "policy-rule versions reference it; a retired security, like a benchmark, is in none " <>
          "of stale_quote, missing_quote and missing_logo, so the Overview's quote, asset-class " <>
          "and logo counts drop with it (PR #1102).",
      endpoints: [],
      tools: [],
      parameters: [
        "portfolixir.securities.update takes is_retired (a boolean; anything else is refused before a request is sent) and sends it to PATCH /api/v1/securities/:id as given, where the update is journaled under the calling token like every security update: true retires a sold-out or delisted security, false restores it, and a retired security's stale quote stops counting as a price measurement in performance as before, which can restate its TTWROR history (#610). The tool stays in the book profile. portfolixir.securities.delete names portfolixir.securities.update for the retire remedy, given when research notes or policy-rule versions reference the security (bookings, quotes and events answer merge). The schema budget pays for it: securities.update's description and its currency_code, treat_quotes_as_raw and is_benchmark properties, securities.list's data_quality sentence and the delete's referenced_by example are tightened, every tested statement kept (D-10)",
        "GET /api/v1/securities?data_quality= (portfolixir.securities.list, whose description now says so), the Overview's data-quality counts and the securities page's dq= filter: a retired security is in none of stale_quote, missing_quote and missing_logo — it used to stay under missing_quote when never priced and under missing_logo always — and reactivating it puts it back in the sets it matches. The exclusion runs in the query, before limit and offset, so a paged read returns full pages; missing_fx is unchanged and keeps it. The page's dq= filters now leave out a benchmark as well, as the API and the Overview always did; the Overview's asset-class count leaves out a retired security and its link carries filter[]=is_retired:is_false; the Wealth no-price and trade-priced rows leave out a retired holding; the missing-logo lookup leaves out a retired and a benchmark security (PR #1102)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 12,
      # Sprint 18's PR γ (the screens a stranger meets), after PR β's 11: the
      # lane PR's one entry, opened by its first surface change (U1); every
      # later surface change of the PR extends it, each item named by its
      # story.
      date: ~D[2026-10-03],
      summary:
        "Sprint 18, the screens a stranger meets: U1, a split is deleted the way it was " <>
          "booked, as one fact — every portfolio's row of the event in one journaled step, " <>
          "from any of its rows — so the corrected ratio can be booked right after; the " <>
          "screen's delete of a split row runs the same write, and the agent's tool is an " <>
          "admin tool (#912, ADR-0028 §1); U7, a bond's master data (coupon, payment " <>
          "frequency, maturity, issue date, denomination) is set and read on the securities " <>
          "routes, and the detail read of a bond carries the nominal held, the remaining term " <>
          "and two display-only yields, each with its computation basis, and names a bond " <>
          "priced on two scales (#330, ADR-0052).",
      endpoints: ["DELETE /api/v1/splits/:transaction_id"],
      tools: ["portfolixir.splits.delete"],
      parameters: [
        "DELETE /api/v1/splits/:transaction_id, new: deletes the split event the row belongs to, every split row sharing its security, date and normalized ratio in every portfolio, in one transaction, each row journaled with its before-image under the token; answers 200 with data.transactions, the removed rows in the transaction shape ordered by portfolio; an unknown or already deleted row is a 404, a booking of another kind a 422 on transaction_id naming DELETE /api/v1/transactions/:id; a failure on any row deletes nothing. DELETE /api/v1/transactions/:id on a split row still removes that row alone. PATCH /api/v1/transactions/:id on a split row's date, security, portfolio, type or ratio still answers 422, its message now naming DELETE /api/v1/splits/:transaction_id where it named a row-by-row delete (U1, #912)",
        "portfolixir.splits.delete, new: transaction_id (any row of the split) to DELETE /api/v1/splits/:transaction_id, hinted destructive and idempotent, in the admin set, so the full profile lists it and book and read do not; portfolixir.transactions.delete and portfolixir.transactions.update name it for a split (U1, #912)",
        "POST /api/v1/securities and PATCH /api/v1/securities/:id take, and every security payload answers, coupon_rate (percent of face per year, a Decimal string from 0 to 100, 2.5 not 0.025), coupon_frequency (annual or semi_annual), maturity_date and issue_date (ISO dates, the maturity after the issue date), face_value (the denomination, a Decimal string above 0) and face_value_currency_code; each is nullable, null clears it, an impossible value is a 422 naming its field, and they are kept when the asset class changes. coupon_rate and face_value keep 6 decimal places: a finer value is rounded half up before it is checked, as every stored amount is (3.1234567 is stored and answered as 3.123457), and a JSON number is cast as every decimal field casts one, a string being the documented form. GET /api/v1/securities/:id of a security whose effective asset class is bond or government_bond carries bond: as_of, quantity, nominal_held {amount = quantity × 100 under the hundredth convention, currency_code}, remaining_term {days, years rounded half up at scale 6, whole_years, whole_months, matured}, current_yield and yield_to_maturity {value, a ratio rounded half up at scale 6 and written without trailing zeros (0.03685, 0), price {value, date, source quote|trade}, matured, insufficient_data, missing, price_on_unit_scale (true, with value null, while the price is the last own trade price at most 5, the two-scales band's mirror)} — the yield to maturity the linear approximation (coupon + (100 − price) ÷ remaining years) ÷ price — each with computation_basis (input_series, window, reference, gaps, assumptions), and two_scales (null, or latest_quote, unit_scale_bookings and last_unit_scale_booking, the bookings on the unit scale, and the rule: a quote 20 to 500 times a booked price per unit, a buy's or a priced inbound delivery's); bond is null for any other security and on every other read (U7, #330, ADR-0052)",
        "portfolixir.securities.create and portfolixir.securities.update take the six bond fields (decimals and dates as strings, coupon_frequency annual or semi_annual, the update also null to clear), each date stating its bounded range; portfolixir.securities.get names the bond reading and its computation_basis; the sparse-fieldset enum of portfolixir.securities.list gains the six fields and bond. The schema budget pays for it: the shared bounded-date sentence and the descriptions of securities.list, .get, .create, .update and .metrics are tightened, every tested statement kept; face_value_currency_code states its code set (ISO 4217, the set currency_code takes), paid for by tightening the bond fields' and securities.update's property descriptions (U7, #330, D-10)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 11,
      # Sprint 18's PR β (the operator's money surface): the lane PR's one
      # entry, opened by its first surface change (F4); every later surface
      # change of the PR extends it, each item named by its story.
      date: ~D[2026-10-03],
      summary:
        "Sprint 18, the operator's money surface: F4, the category result takes the view " <>
          "scope in the performance family's two forms, the portfolio read narrowed with " <>
          "view= and a view read across every portfolio, and states the scope it was " <>
          "computed over (#901); F5, the total across every portfolio, always in EUR over " <>
          "every account, is one read with no view to create first (#1007); F2, " <>
          "which position made how much of a period's money result, with the remainder " <>
          "lines the positions do not hold, summing exactly to the result beside the " <>
          "TTWROR, read for a portfolio or a view in the performance family's two forms, " <>
          "each with its MCP tool (FR-41, ADR-0051).",
      endpoints: [
        "GET /api/v1/views/:view_id/category-results",
        "GET /api/v1/valuation",
        "GET /api/v1/portfolios/:portfolio_id/performance/contribution",
        "GET /api/v1/views/:view_id/performance/contribution"
      ],
      tools: ["portfolixir.portfolios.contribution", "portfolixir.views.contribution"],
      parameters: [
        "GET /api/v1/portfolios/:portfolio_id/category-results (portfolixir.portfolios.category_results) takes view= (a view id): only the portfolio's positions matching the view roll up, and the active view is echoed as view: {id, name}; a malformed view is a 422, an unknown one a 404. GET /api/v1/views/:view_id/category-results, new, rolls up the positions matching the view across every portfolio, each account counted once, in EUR, a member whose cost was not paid in EUR excluded as missing_base_cost; the MCP tool reaches it with view and no portfolio_id, which is now optional (one of the two is required). Both forms answer scope (portfolio or view), portfolio_id, view_id and base_currency, and basis_note closes on a sentence naming it; every other field the read served before is unchanged (F4, #901)",
        "GET /api/v1/valuation, new: the total across every portfolio and every account, each counted once, in EUR, with no view — the unscoped union, which equals the dashboard's total when the first portfolio's base currency is EUR and no default view is set — in the view valuation's shape with view_id null and no view echo; include_positions=false returns the roll-up only, as on the view read. portfolixir.views.valuation reads it when id is omitted, id being optional now; with an id it is unchanged. No view-less performance or benchmark read is added (F5, #1007, D-5)",
        "GET /api/v1/portfolios/:portfolio_id/performance/contribution, new, with view=, period=, year= and from=/to= as on the performance read, and GET /api/v1/views/:view_id/performance/contribution, new, across every portfolio in EUR: per position security_id, name, isin, start_value, end_value, net_flows, income, costs, contribution (end_value − start_value − net_flows + income − costs), held_at_start, held_at_end, unvalued_days and unvalued_reason (no_price, no_rate or null; a day without a price or a rate path counts zero and the position stays in the sum), sorted largest first with no rank or label; remainder (interest, standalone_fees_and_taxes, cash_currency_effect, each summed from its own bookings); totals (result, the performance read's end_value − start_value − net_external_flows, positions, remainder; positions + remainder = result). Both forms carry portfolio_id and view_id (portfolio_id null on the view form), echo an active view, carry as_of and stale, and computation_basis with assumptions (the definition, the identity, base currency with the currency move included, exact while conversion quotients terminate and to 34 significant digits otherwise, the settlement difference in the currency line). An empty window answers start_date null, no positions and \"0\" lines and totals. Malformed view= or period is a 422, an unknown portfolio or view a 404. MCP: portfolixir.portfolios.contribution (portfolio_id, view, period, year, from, to) and portfolixir.views.contribution (id, period, year, from, to), read tools in every profile and scope twins of each other (F2, FR-41)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 10,
      # PR γ's one entry (Sprint 17, the operator's due surfaces), after PR β's
      # 9: every later surface change of the PR extends it.
      date: ~D[2026-10-02],
      summary:
        "Sprint 17, the operator's due surfaces: every closed round-trip carries its " <>
          "annualized return, the money-weighted return per year of the trade's own flows, " <>
          "or null with the reason, on both reads that serve closed trades — and the " <>
          "realized-gains read names the sells no buy was matched to instead of dropping " <>
          "them (#984) — and the two human views due under the two-way rule landed: the " <>
          "merge-record list on Accounts & depots, whose read now counts the removed " <>
          "bookings per reason (ADR-0050 §12), and the release of manual quotes on a " <>
          "security's Quotes tab, with a new read of which quotes are manual (T-9).",
      endpoints: ["GET /api/v1/securities/:security_id/quotes/manual"],
      tools: ["portfolixir.quotes.manual"],
      parameters: [
        "GET /api/v1/realized_gains (portfolixir.cashflow.realized_gains) and GET /api/v1/securities/:security_id/trades (portfolixir.trades.list): every closed trade carries annualized_return, the round-trip's money-weighted return per year (the XIRR solver over each consumed lot's buy on its open date for its prorated cost and the sell's proceeds on the close date, in the trade's own currency, rounded to 6 places) as a decimal string, or null with annualized_return_reason: holding_period_under_365_days below 365 days of the trade's holding_period_days, or the solver's no_sign_change, no_root or amount_out_of_range; computation_basis.annualized_return states the rule, and the trades read gains computation_basis for it. Every field both reads served before is unchanged (#984)",
        "GET /api/v1/realized_gains (portfolixir.cashflow.realized_gains) carries unmatched_sells: count, and per sell security_id, security_name, date and quantity (the part no lot covered, a decimal string), newest first — the sells the FIFO matcher could not pair with a buy (an inbound delivery opens no lot; a sell larger than the shares bought leaves its remainder), which are in none of the figures, the list or the matrix; computation_basis.unmatched_sells says why. They used to be dropped without a word. GET /api/v1/securities/:security_id/trades keeps naming the same sells as orphan_sells, and its computation_basis.orphan_sells says so (#984)",
        "GET /api/v1/merges (portfolixir.merges.list): each record's manifest_summary.transactions gains deleted_by_reason, the removed bookings counted per reason (internal_transfer, collapsed_duplicate, folded_anchor, collapsed_split; only the reasons present, {} when none); transactions.deleted keeps its meaning, every removed booking (ADR-0050 §12)",
        "GET /api/v1/securities/:security_id/quotes/manual (portfolixir.quotes.manual), new: count, first and last date and the stretches of the security's manual quotes over its whole stored history, whether the quote sync can fetch it (sync_adapter), and with from and/or to the count in that inclusive range; limit (the list family's bound) caps the stretches. It is what a release of manual quotes (portfolixir.quotes.release) would remove (T-9)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 9,
      # Sprint 17's PR β (Lane A, the agent's first contact): the first surface
      # change of the lane PR opened it, every later change of the lane extends
      # it. No route changes: the lane moves the MCP companion only.
      date: ~D[2026-10-01],
      summary:
        "Sprint 17, the agent's first contact: the MCP companion's tool profiles " <>
          "(PORTFOLIXIR_MCP_PROFILE read, book or full; book leaves out the admin set, every " <>
          "removal, the merges, the ISIN change and a rule's retirement), with the read-only " <>
          "switch kept as read — and " <>
          "the twin scope tools steered: valuation, performance and the benchmark comparison " <>
          "at the portfolio and the view scope each name the other, with the difference — and " <>
          "two MCP prompts, first_setup and import_converter. The prompts are MCP only: a " <>
          "prompt is an instruction to the user's agent, and the API has nothing to serve it to.",
      endpoints: [],
      tools: [],
      parameters: [
        "The MCP companion advertises the prompts capability and offers two prompts under every profile (prompts/list, prompts/get), each carrying the no-advice framing: first_setup (no argument) checks the instance with portfolixir.contract.get and names the active profile, reads what exists, proposes cash accounts, depots, buckets and views (one view with include_all for the total across everything), explains how data gets in, and writes nothing without the operator's confirmation; import_converter (optional argument export_file) guides the user's agent to write and run, on the operator's machine, a converter from a bank or broker export to a Portfolio Performance CSV v1 file for the Imports page, stating the format exactly (with a JSON v1 variant for other currencies and ISINs), forbidding broker sync and any network or model call, and saying that booking the rows one by one through portfolixir.transactions.create is not a substitute because it skips the preview and the content-hash idempotency. An unknown prompt answers an InvalidParams error. MCP only: no route serves a prompt (Sprint 17 A4, #983)",
        "portfolixir.portfolios.valuation, .performance and .benchmark and portfolixir.views.valuation, .performance and .benchmark each end their description with \"Scope twin: <the other tool>\" and the difference: the portfolio tool answers one portfolio record in its base currency, its view narrowing within that portfolio; the view tool answers a view across every portfolio, each account counted once, in EUR, and needs an existing view id (a view created with include_all and no exclusion matches every account); until a view exists the portfolio tool is the only read, its totals over several portfolios add up only when they share one base currency, and returns never add up. No tool is removed or renamed (Sprint 17 A2, #993; plan D-6)",
        "The MCP companion takes PORTFOLIXIR_MCP_PROFILE, read, book or full (default full; any case): read lists and calls only the tools with readOnlyHint, as PORTFOLIXIR_MCP_READ_ONLY=true did and still does; book lists and calls every tool but the admin set, an explicit list in mcp-server/src/profiles.ts drawn as implemented, removal-shaped tools are admin (every removal, the three merges, the ISIN change, a rule's retirement and the release of manual quotes) and replace-shaped writes stay in book, the same write sent the former value undoing them (a second explicit list, each with its reason; a plan's activation among them), except two residues the reasons name: a rename back keeps the in-between name as a former name, and an upsert over a provider date stays manual until the admin quote release; full lists and calls every tool. A call outside the profile, listed or not, is refused as a tool error naming the profile and the variable, with no API request, and the server instructions name the active profile in one clause. PORTFOLIXIR_MCP_READ_ONLY=true beside PORTFOLIXIR_MCP_PROFILE=book or full, or any other value of either, stops the companion with the variables named; READ_ONLY=false never conflicts. A profile narrows the companion, not the API token (Sprint 17 A1, #992)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: ["first_setup", "import_converter"],
      removed_prompts: []
    },
    %{
      version: 8,
      # Sprint 16's one entry: the first surface change of the batch opened it,
      # every later change of the batch extends it.
      # Corrected in place with entry 18 (2026-10-29; H12): its two text-rule
      # items said a single variation selector passes, which no longer holds
      # for one without a base it can vary.
      date: ~D[2026-09-25],
      summary:
        "Sprint 16: the second security pass (E25) — errors the server answers " <>
          "itself carry the documented errors envelope with their own status — and the " <>
          "lifecycle's hardened deletes (ADR-0050 §11): a referenced cash account, depot or " <>
          "security answers 409 naming what references it, counted, and the remedy; its " <>
          "identity fields freeze once referenced, answering 422 — and the re-import contract's " <>
          "former names (ADR-0050 §4): a cash account and a depot list the names a Portfolio " <>
          "Performance import still books onto them, a rename keeps the previous name, a name " <>
          "another account answers to is refused, and a former name is removable — and a " <>
          "policy rule's rename (ADR-0049 §4 as amended, #872): the name is a label outside the " <>
          "versioning, so a rename creates no version and changes none — and every authored " <>
          "quote write journaled, with a journaled release of manual quotes back to provider " <>
          "data (T-9) — and journal before-images read under the write's own lock (F49) — " <>
          "and view definitions journaled, a bucket delete journaling its cascade with an " <>
          "emptied override kept explicit-empty (F45, T-10) — and every other delete " <>
          "journaling the rows it removes, one entry each (F43) — and a delta read's as_of " <>
          "that no long write can slip under (G06) — and the races and integrity round: " <>
          "assignment writes that hold their account, one position row per security, rule " <>
          "writes that hold their rule, the settlement guard on the cash booked, split rows " <>
          "changed through the split flow only, a cash target written only when asked, one " <>
          "tax identity per taxpayer, and one clock (G10, G13, F48, F71, G07, G18, G21, G22, G08) " <>
          "— and the cash-account merge (ADR-0050 §7, §8, §10, #328): a preview that states " <>
          "every figure for both answers to the duplicate question under a plan digest, and " <>
          "an apply under that digest that moves the history onto the account kept, restates " <>
          "its balance anchors, retires the hash of every row it removes and remembers the " <>
          "merged-away name for the next import — and the depot merge (ADR-0050 §7, #328): a " <>
          "preview that states every affected position's quantity, moving-average cost and " <>
          "realized result before and after for both answers to the duplicate question, and " <>
          "an apply under its digest that moves the depot's bookings onto the depot kept, " <>
          "keeps each position's view membership, checks every day's quantity and remembers " <>
          "the merged-away name — and the security merge (ADR-0050 §9, #608): a preview that " <>
          "states every position, quote, configuration row, event and identifier the merge " <>
          "touches for both answers to the duplicate question and each identity choice, and an " <>
          "apply under its digest that moves the duplicate's history onto the security kept, " <>
          "gap-fills its quotes, carries its configuration and identifiers and refuses to leave " <>
          "any of its identities unresolved — and a merged-away id answering 404 with the " <>
          "survivor (ADR-0050 §12) — and the merge records listed, newest first, as the audit " <>
          "read of a destructive write (ADR-0050 §12, agent-first until its view lands).",
      endpoints: [
        "DELETE /api/v1/cash_accounts/:id/former_names",
        "DELETE /api/v1/securities_accounts/:id/former_names",
        "PATCH /api/v1/policy_rules/:id",
        "POST /api/v1/securities/:security_id/quotes/release",
        "GET /api/v1/cash_accounts/:id/merge_preview",
        "POST /api/v1/cash_accounts/:id/merge",
        "GET /api/v1/securities_accounts/:id/merge_preview",
        "POST /api/v1/securities_accounts/:id/merge",
        "GET /api/v1/securities/:id/merge_preview",
        "POST /api/v1/securities/:id/merge",
        "GET /api/v1/merges"
      ],
      tools: [
        "portfolixir.cash_accounts.remove_former_name",
        "portfolixir.securities_accounts.remove_former_name",
        "portfolixir.policy_rules.rename",
        "portfolixir.quotes.release",
        "portfolixir.cash_accounts.merge_preview",
        "portfolixir.cash_accounts.merge",
        "portfolixir.securities_accounts.merge_preview",
        "portfolixir.securities_accounts.merge",
        "portfolixir.securities.merge_preview",
        "portfolixir.securities.merge",
        "portfolixir.merges.list"
      ],
      parameters: [
        "Every /api/v1 error the server answers itself rather than an endpoint (an unreadable body 400, a body over the size bound 413, an unknown route 404, an internal error 500) answers {\"errors\": {\"detail\": <reason phrase>}} with its own status (E25 S2, F68); it used to be {\"status\", \"error\"} for 404 and 500 and a bodyless 500 for every other status",
        "The MCP companion's HTTP transport checks the origin and the bearer token before it reads a request body, and answers the errors it raises itself, an unknown path's 404 among them, {\"errors\": {\"detail\": <reason phrase>}} with no stack trace; the MCP protocol's own refusals on /mcp keep their JSON-RPC error shape (E25 S2, F19)",
        "DELETE /api/v1/cash_accounts/:id, /securities_accounts/:id and /securities/:id (portfolixir.cash_accounts.delete, portfolixir.securities_accounts.delete, portfolixir.securities.delete) answer a referenced row 409 with errors.referenced_by (the referencing tables, counted; a transaction once whichever leg references the account), errors.remedy (merge, or retire for a security research notes or policy-rule versions reference) and errors.remedy_route (GET /api/v1/<kind>/:id/merge_preview?target_id=, or PATCH /api/v1/securities/:id); it used to be a bare detail. A delete of a row that has gone answers 404, and an unreferenced row's bucket links, position overrides, category assignments, position targets and ISIN aliases are removed first, each journaled (ADR-0050 §11, L1); a delete that loses a race to a concurrent writer (a lock cycle, a lock wait past the session's lock_timeout, or a security override written between the delete's depot lookup and its lock on the security) answers 409 with errors.detail alone when nothing references the row afterwards, deleting nothing, never a 500 (#954)",
        "PATCH /api/v1/cash_accounts/:id (portfolixir.cash_accounts.update) answers a currency_code change 422 once a transaction references the account through either leg or a securities account links to it, and PATCH /api/v1/securities/:id (portfolixir.securities.update) once the security has a transaction or a quote, with errors.currency_code [\"is frozen once referenced (<the references, counted>)\"] and nothing written; it used to re-denominate the booked history silently. Resending the stored currency is no change, and the other fields stay editable (ADR-0050 §11, L1)",
        "Every cash-account and securities-account payload (GET /api/v1/cash_accounts, /cash_accounts/:id, /securities_accounts, /securities_accounts/:id and the create, update and removal answers; portfolixir.cash_accounts.* and portfolixir.securities_accounts.*) carries former_names, a list of strings: the names a Portfolio Performance import still resolves to that account after its live name (ADR-0050 §4, L2)",
        "PATCH /api/v1/cash_accounts/:id and /securities_accounts/:id (portfolixir.cash_accounts.update, portfolixir.securities_accounts.update): a rename appends the previous name to former_names, and a rename back to a former name consumes it; while another account of the kind in the portfolio still carries the previous name as its live name, it is not kept. POST and PATCH answer 422 with errors.name when the name is another account's live or former name of the kind in the portfolio; it used to allow duplicate names. A name is stored without leading or trailing spaces, so one that differs from another account's only by them is that name, and a rename that only adds them changes nothing (ADR-0050 §4, L2)",
        "DELETE /api/v1/cash_accounts/:id/former_names?name= and /securities_accounts/:id/former_names?name= (portfolixir.cash_accounts.remove_former_name, portfolixir.securities_accounts.remove_former_name) remove one former name, journaled, and answer the account; a name the account does not carry answers 404, a missing name 422. A name stored before invisible characters were refused may be given in the [U+XXXX] spelling the MCP companion lists it in; a stored name of those very letters is matched first (E25 S7 review round). An import that still names it then creates a new account (ADR-0050 §4, L2)",
        "POST /api/v1/securities and PATCH /api/v1/securities/:id (portfolixir.securities.create, .update) answer 422 with errors.ticker_symbol for a ticker made only of dots, and with errors.online_id for a provider id made only of dots, carrying whitespace or URL syntax, or longer than 128 characters: both travel in provider request paths as one segment (E25 S3, F31)",
        "PUT /api/v1/securities/:security_id/quotes (portfolixir.quotes.upsert) answers 422 with errors.date for a date later than tomorrow (the instance's calendar day plus one day of zone slack) and errors.close for a close that is not positive once rounded half up to its 6 decimal places or that has more than 14 digits before the decimal point, and writes nothing (a finer close is stored rounded, never as 0); POST /api/v1/securities/:security_id/sync_quotes and POST /api/v1/exchange_rates/sync drop a provider point or rate outside the same bound (a rate judged at its 15 decimal places) instead of failing the run; the latest-quote and latest-rate reads (the valuation price, latest_price on the securities reads, the stale_quote set, the rates a conversion uses) never serve a stored row dated past it (E25 S3, F26)",
        "GET /api/v1/portfolios/:portfolio_id/risk (portfolixir.portfolios.risk) and GET /api/v1/securities/:security_id/metrics (portfolixir.securities.metrics) answer a volatility, a risk_adjusted_return or a correlation pair whose square root lies outside the double range, a magnitude only implausible stored prices or rates reach, as null without insufficient_data, and computation_basis.gaps says so; the read used to fail with a 500 (E25 S3, F73)",
        "POST /api/v1/securities/:security_id/sync_quotes (portfolixir.quotes.sync) stores a history of any length (written in chunks inside one transaction) and answers status error with reason persist_failed when the fetched quotes cannot be stored; the scheduled sync keeps going past such a security. POST /api/v1/exchange_rates/sync (portfolixir.exchange_rates.sync) stores the full history in one call and answers 502 with nothing stored when the rates cannot be stored; it used to answer 500 (E25 S3, F28)",
        "GET /api/v1/securities/search (portfolixir.securities.search_online) type-checks and size-bounds every provider field of a hit: a field of the wrong type or over its bound is absent, a hit without a usable name is dropped, markets keep bounded fields and scalar properties, and raw carries only type and market_cap_rank instead of the provider's whole entry; the attributes a hit writes pass the same scalar-and-length rule. POST /api/v1/securities and PATCH /api/v1/securities/:id (portfolixir.securities.create, .update) answer 422 on a name, feed_url or latest_feed_url over 255 characters, which used to fail in the database (E25 S3, F29)",
        "POST /api/v1/securities/:security_id/sync_quotes (portfolixir.quotes.sync) answers 409 with a fixed detail while a sync of the same security runs on any path, the background backfill a newly created security starts included, and calls no provider; POST /api/v1/exchange_rates/sync with scope=history (portfolixir.exchange_rates.sync) answers 409 while another backfill runs. A created security's quote backfill, over the API, the page or an import, runs on one serial queue, one security at a time (E25 S3, G04)",
        "Every write that stores a date (the transactions, set_balance, splits, policy-rule versions and retirements, depot and tax statement snapshots, tax profiles, research-log entries, security events, ISIN changes and quotes, over the API and their MCP tools) answers 422 naming the field for a date outside 1900-01-01 to 2999-12-31 or sent in any form other than YYYY-MM-DD (an object of parts, a date-time), and stores nothing; it used to accept any year the cast could build. A provider quote or rate dated before the range is dropped like any implausible point, and a Portfolio Performance import names a row dated after it as a row error (E25 S4, F70)",
        "GET /api/v1/portfolios/:portfolio_id/allocation and /position_targets (portfolixir.portfolios.allocation, portfolixir.targets.list_positions) answer min_drift=NaN, Infinity or -Infinity with 422 naming min_drift; it used to answer 500. The risk read's thresholds and risk_free_rate and the benchmark's rate: selector share the same finite-decimal parser (E25 S4, G15)",
        "POST /api/v1/transactions, PATCH /api/v1/transactions/:id and POST /api/v1/cash_accounts/:id/balance (portfolixir.transactions.create, .update, portfolixir.cash_accounts.set_balance) round a money field or price to 6 decimal places and a quantity to 12, half up, before the checks, so the stored, answered and journaled value is the rounded one and a positive amount that rounds to 0 answers 422; a value with more than 14 digits before the decimal point (a quantity more than 18) answers 422 naming the field; both used to reach the database, which rounded after validation or failed with a 500 (E25 S4, G16, G17)",
        "PUT /api/v1/tax/parameters, POST and PATCH /api/v1/tax/profiles, PUT /api/v1/tax/allowance_orders and POST and PATCH /api/v1/tax/statement_snapshots (portfolixir.tax_parameters.upsert, portfolixir.tax_profiles.create, .update, portfolixir.allowance_orders.put, portfolixir.tax_snapshots.create, .update) round every money field to 6 decimal places and every rate to 4, half up, before the checks, so the stored and answered value is the rounded one; a money value with more than 14 digits before the decimal point answers 422 naming the field; it used to fail in the database with a 500 (E25 S4, G16, G17)",
        "Every write that stores a name, an identifier or free text (portfolios, cash and securities accounts, securities, classifications and categories, buckets, views, plans, snapshots, policy rules and their versions, research-log entries, security events, tax profiles, statement snapshots and allowance orders, ISIN aliases, transactions' notes; over the API and their MCP tools) answers 422 naming the field for one-line text longer than its column in Unicode code points or carrying a control character or line break, and for free text carrying a control character other than tab and line break; it used to fail in the database with a 500. POST /api/v1/securities/:security_id/isin-change (portfolixir.securities.isin_change) answers 422 on new_isin unless it is twelve characters of the ISIN shape, and on an alias note over 255 characters (E25 S4, G17, G24)",
        "POST /api/v1/securities and PATCH /api/v1/securities/:id (portfolixir.securities.create, .update) answer 422 on attributes when a key, at any depth, is longer than 255 characters or carries a control character or line break, or a text value carries a control character other than tab and line break; it used to fail in the database with a 500. GET /api/v1/securities/search (portfolixir.securities.search_online) drops a provider property that breaks the same rule (E25 S4, G24)",
        "GET /api/v1/transactions and /securities/:security_id/quotes and /trades (from, to), /securities/:security_id/metrics and /portfolios/:portfolio_id/policy_rules (as_of) (portfolixir.transactions.list, portfolixir.quotes.list, portfolixir.trades.list, portfolixir.securities.metrics, portfolixir.policy_rules.list) answer a date outside 1900-01-01 to 2999-12-31, or not YYYY-MM-DD, with 422 naming the parameter; GET /api/v1/securities (query), /journal (resource_type, resource_id), /tax/parameters (jurisdiction), /tax/profiles, /tax/allowance_orders, /tax/statement_snapshots and /tax/trim_budget (holder, institution) answer a text filter longer than 255 characters, carrying a control character or not a string with 422 naming it; both used to reach the database and fail with a 500 (E25 S4, F70, G24)",
        "PUT /api/v1/securities/:security_id/quotes (portfolixir.quotes.upsert) answers a batch that names one date twice with 422 on date naming that date, and a row that is not an object with 422 on quotes, and writes nothing; both used to answer 500 (E25 S4, F13)",
        "PUT /api/v1/views/:id/buckets (portfolixir.views.set_buckets) counts a bucket named twice in include or exclude once; it used to answer 500 (E25 S4, F12)",
        "PUT /api/v1/portfolios/:portfolio_id/targets (portfolixir.targets.set) answers a batch that names one category row twice with 422 (errors.detail names the category), and a batch longer than one row per category and one per security assigned in the classification, or than 10000 rows, with 422 on targets, and writes nothing; the MCP schema carries maxItems 10000 (E25 S4, G11)",
        "PUT /api/v1/portfolios/:portfolio_id/targets, PUT .../cash_target and POST/PATCH /api/v1/portfolios with cash_target_weight (portfolixir.targets.set, the cash-target tool, portfolixir.portfolios.create) answer 422 on the weight for more than 6 decimal places, and the database refuses such a weight on every writer (on an instance that already held a finer weight when upgraded, the changesets alone refuse it, and a duplicate or a SOLL save rounds the stored weight half up to 6 places). GET /api/v1/portfolios/:portfolio_id/allocation (portfolixir.portfolios.allocation) answers drift_value and rebalance_quantity null for a position valued at 0 without its own target (it used to answer a signed zero) and, with the position rows, carries computation_basis (the drift share's basis and the gaps where it is null) (E25 S4, G14)",
        "POST /api/v1/classifications/:classification_id/categories and PATCH .../categories/:id (portfolixir.classifications.categories.create, .update) answer 422 on parent_id for a parent from another classification, and PATCH for the category itself or one of its descendants as its parent, and write nothing; both used to store a tree that loops (E25 S4, F11)",
        "GET /api/v1/portfolios/:portfolio_id/risk (portfolixir.portfolios.risk) caps top_n at 1000 and echoes the applied top_n (10 when absent); the MCP schema carries maximum 1000. metrics.correlations covers at most the 20 leading names of the Top-N list and carries leading_names, how many it ran over, and metrics.computation_basis.input_series states the bound; both used to grow with an unbounded top_n (E25 S4, F72)",
        "POST /api/v1/splits/preview and POST /api/v1/splits (portfolixir.splits.preview, .create) answer 422 on ratio when the security's splits, each counted by its own magnitude, would multiply past 10^12 with the new one included, and write nothing. The performance reads' irr (and mwr) are null when an amount lies outside the range the solver's one float step carries, and computation_basis.gaps names why irr can be null; such a read used to fail with a 500 (E25 S4, G12)",
        "POST /api/v1/securities/:security_id/isin-change (portfolixir.securities.isin_change) answers 422 on new_isin when its check digit does not agree, as well as for the shape. PATCH /api/v1/securities/:id (portfolixir.securities.update) answers 422 naming the field for an isin, wkn or ticker_symbol it changes that fails the catalog's rules: an ISIN of the shape with a check digit that agrees, a WKN of six letters or digits, a ticker of printable ASCII; resending the stored value is no change, and POST /api/v1/securities keeps what a new security is created with. POST and PATCH store a security's name without Unicode format characters (E25 S5, G23)",
        "PUT /api/v1/securities/:security_id/quotes (portfolixir.quotes.upsert) stores every row as manual whatever source it names, and the MCP schema offers source manual only and lets it be omitted; the write is journaled under the token (resource_type security_quotes, filed under the security's id, operation upsert) with the stored rows it replaced as the before-image, and the answer carries replaced, the ISO dates whose stored row the write changed, beside upserted; a call that changes nothing writes no journal entry. It used to store the named source and replace a provider close with no trace (E25 S6, F20, G27, T-9)",
        "POST /api/v1/securities/:security_id/quotes/release (portfolixir.quotes.release) takes from and to (both required, inclusive) and removes the security's manual quotes in the range, journaled (operation delete) with the released rows as the before-image, answering {security_id, from, to, released}; provider rows stay, and the next quote sync stores the provider's close for a released date. A missing or invalid date answers 422 naming it, to before from 422 on to, an unknown security 404. Agent-first: its control on the security page lands no later than Sprint 17 (E25 S6, T-9)",
        "POST /api/v1/securities/:security_id/notes (portfolixir.notes.append) answers 422 on as_of for a date after the instance's calendar day and appends nothing; valid_until and time_stop may still lie in the future. GET /api/v1/notes/unreviewed (portfolixir.notes.unreviewed) and the thesis_state's last_reviewed_at count an entry as a review no later than the day after it was written, so a stored future as_of cannot keep a position off the review read (E25 S6, F44)",
        "POST /api/v1/securities/:security_id/events and PATCH /api/v1/security_events/:id (portfolixir.events.create, .update) answer 422 on checked_at for a date later than tomorrow (the instance's calendar day plus one day of zone slack) and write nothing; GET /api/v1/events/stale (portfolixir.events.stale) lists an event whose stored checked_at lies after tomorrow, with a negative days_since_checked (E25 S6, G09)",
        "POST /api/v1/securities/:security_id/notes (portfolixir.notes.append) answers 422 on body past 20000 characters and on invalidation_condition past 10000; POST .../events and PATCH /api/v1/security_events/:id (portfolixir.events.create, .update) on note past 10000; POST /api/v1/portfolios/:portfolio_id/policy_rules and POST /api/v1/policy_rules/:id/versions (portfolixir.policy_rules.create, .add_version) on the version's note past 10000 — characters counted as Unicode code points, a database CHECK of the same cap behind each, and the MCP schemas carry the caps as maxLength. The thesis_state of the security and notes reads loads the current thesis's text only (E25 S6, G01)",
        "Every write of a free-text note or description (portfolios, cash and securities accounts, transactions, securities, classifications, tax profiles, allowance orders and statement snapshots, over the API and their MCP tools) answers 422 naming the field past 10000 characters (a category's description 2000), counted as Unicode code points, with a database CHECK of the same bound behind it; POST /api/v1/securities and PATCH /api/v1/securities/:id (portfolixir.securities.create, .update) answer 422 on attributes when the map as stored, merged with the stored attributes, is past 65536 bytes as compact JSON, and store nothing. A Portfolio Performance import names a row whose note is past the bound. An update that changes nothing writes no row and no journal entry (E25 S6, G02)",
        "POST and PATCH /api/v1/tax/statement_snapshots (portfolixir.tax_snapshots.create, .update) never take source from the body: a recorded statement's source is manual, and the MCP schemas no longer offer it; it used to store a caller's pdf_import (E25 S6, F20)",
        "PATCH /api/v1/policy_rules/:id (portfolixir.policy_rules.rename) takes {\"name\"} only and answers the rule with its versions, none added or changed; journaled under the token with the previous name; allowed on a retired rule; names need not be unique. A blank, missing or non-text name answers 422 on name; a predicate field, a version, the version keys of the rule's read shape (version_in_force, next_version, versions) or the context (view_id, portfolio_id) in the same body answers 422 naming each such field, and nothing is written; any other key is ignored, as on PATCH /api/v1/plans/:id; a rule deleted since it was read answers 404 (ADR-0049 §4 and §8 as amended by the Sprint 16 plan D-6, #872)",
        "GET /api/v1/journal (portfolixir.journal.list): an update's or a delete's before is the row as stored when the write took its lock, and an update's after is the row as stored after the write, decimals at their column's scale; both used to be the caller's earlier read, with the change applied for after, so two writes made from one read both claimed the same before. Every PATCH, PUT or DELETE of a record deleted between its read and the write's lock answers 404 and journals nothing; it used to answer 500 (E25 S6, F49)",
        "PATCH /api/v1/views/:id, PUT /api/v1/views/:id/buckets and DELETE /api/v1/views/:id (portfolixir.views.update, .set_buckets, .delete) journal one resource_type view entry, filed under the view, whose before and after (a delete: before) carry the whole definition: name, include_all, include_bucket_ids, exclude_bucket_ids; resending the stored definition journals nothing, and a view gone answers 404. View-definition writes used to leave no entry although a policy rule in force reads the view; creating a view stays unjournaled (E25 S6, F45; ADR-0018 and ADR-0049 amended)",
        "DELETE /api/v1/buckets/:id (portfolixir.buckets.delete) first rewrites every view and assignment naming the bucket through its journaled writer, one entry per view, depot default set, cash-account set and position override, and keeps a position override that loses its last bucket explicit-empty instead of letting it inherit the depot's set; the bucket's delete entry carries every membership it had (memberships: view_include, view_exclude, depot_defaults, cash_accounts, position_overrides) as its before-image, and a bucket gone answers 404. Removing the bucket from a set never re-checks the exclusive scope dimension, so a set stored before that rule held never blocks the delete, and a set it cannot be removed from answers 422 with nothing deleted, never a 500. It used to remove the memberships by database cascade with no entry, turning such an override into inheritance (E25 S6, G19, G29, T-10; review round)",
        "DELETE /api/v1/classifications/:id, DELETE /api/v1/classifications/:classification_id/categories/:id, DELETE /api/v1/plans/:id and DELETE /api/v1/views/:id (portfolixir.classifications.delete, portfolixir.classifications.categories.delete, portfolixir.plans.delete, portfolixir.views.delete) journal every row they remove as its own delete ahead of the parent's entry: categories, lowest first; stored assignments; plans with their targets; a view's depot snapshots. They used to remove those rows by database cascade, the journal recording the parent only. A bulk asset-class move journals every affected security with the asset class it had as its entry's before-image (E25 S6, F43)",
        "Every ?since= delta read (GET /api/v1/securities, /transactions, /securities/:security_id/notes and /events, /portfolios/:portfolio_id/targets, /position_targets and /policy_rules; the MCP tools that forward since) answers as_of no later than one second before the start of the oldest transaction that has written and is still open, or before the read instant when none is; it used to be the read instant less one second, so a row a long write stamped before a poll and committed after it was never delivered by the next poll. The next read may re-deliver a row; the delta_note and the tool descriptions say so (E25 S6, G06; commit-ordered cursors are issue #897)",
        "PUT /api/v1/securities_accounts/:id/buckets, PUT /api/v1/cash_accounts/:id/buckets and PUT and DELETE /api/v1/securities_accounts/:id/positions/:security_id/buckets (portfolixir.securities_accounts.set_buckets, portfolixir.cash_accounts.set_buckets, portfolixir.securities_accounts.set_position_buckets, .clear_position_buckets) hold the account while they replace its set, so two writes to one account leave the set of the one that commits last, never a mix of both, and an account deleted meanwhile answers 404 with nothing written; the position override writes hold the security after the depot, the order the hardened security delete takes, and a security deleted meanwhile answers 404 with nothing written or journaled, never a constraint error (#919); a position whose stored override is damaged reads as explicit_empty on every read instead of failing the view-scoped reads with a 500 (E25 S6, G10)",
        "PUT /api/v1/portfolios/:portfolio_id/targets (portfolixir.targets.set) answers the one-position-per-security 422 also when a concurrent write filed the security under another category after this write's check; a unique index on (plan, security) holds the rule in the database, so a plan never stores two position rows for one security, and an instance that already holds such a pair stops the upgrade naming each (E25 S6, G13)",
        "POST /api/v1/policy_rules/:id/versions, POST /api/v1/policy_rules/:id/retire and DELETE /api/v1/policy_rules/:id (portfolixir.policy_rules.add_version, .retire, .delete) hold the rule while they read its versions, so a version added concurrently with a retirement is judged after it and never survives it; a rule deleted since it was read answers 404 on all three (the version add used to answer 422) (E25 S6, F48)",
        "POST /api/v1/transactions and PATCH /api/v1/transactions/:id (portfolixir.transactions.create, .update) check a cross-currency buy or sell without gross_amount against the cash the ledger books for it, quantity × price with fees and taxes, and answer 422 on gross_amount naming both amounts when it misses the settlement by more than 0.01; such a trade used to pass unchecked and book the security currency's units as the account's cash. On a booking without gross_amount a PATCH of quantity or price re-checks it (E25 S6, F71)",
        "PATCH /api/v1/transactions/:id (portfolixir.transactions.update) changes only the notes of a stored split row: a change of its date, security_id, portfolio_id, type or split ratio answers 422 naming the field, and a wrong split is deleted and booked again through POST /api/v1/splits; it used to re-date, re-rate or re-target a split past the split flow's checks (E25 S6, G07)",
        "PATCH /api/v1/portfolios/:portfolio_id (deprecated) and POST /api/v1/portfolios (portfolixir.portfolios.create) write the Gesamt cash target only when the body carries cash_target_weight, in the portfolio's own transaction: a patch without it leaves the cash target and its journal untouched (it used to rewrite, or since the before-image round clear, the cash target from the portfolio it had read), and a refused cash-target write answers 422 with the rest of the write rolled back (it used to fail after the portfolio had committed) (E25 S6, G18)",
        "Every tax endpoint that writes or filters on holder or institution (the profiles, allowance orders, statement snapshots and the trim budget; portfolixir.tax_profiles.*, portfolixir.allowance_orders.*, portfolixir.tax_snapshots.*) normalises the value to NFC without format characters and with every run of Unicode spaces one space, answers 422 for a value left empty, and matches it by the database's case fold on both sides; GET /api/v1/tax/trim_budget (portfolixir.tax_snapshots.trim_budget) groups institutions by that fold, and GET /api/v1/portfolios/:portfolio_id/allocation?tax_context=true (portfolixir.portfolios.allocation) carries one trim budget per holder identity; case spellings of one taxpayer used to yield one budget each (E25 S6, G21, G22)",
        "Every as_of an API read reports for today (the valuation, holdings, reconciliation and allocation reads, the portfolio metrics) and every date check a write makes against today (quotes, snapshots, statements, events, notes, rule versions, splits) reads the instance's calendar day in its TZ, which the database session also takes on connect; the reads used to report the UTC day (E25 S6, G08)",
        "The MCP companion's tools/list publishes each tool's own input schema, its property descriptions and closed objects (additionalProperties: false) included, where it used to publish a schema derived from the validator that carried neither; portfolixir.securities.create's schema names is_benchmark, which the validator already took; a call the API answers without a body (a delete's 204) reaches the host as a result without structuredContent, where it used to reach it as a protocol error (E25 S7, F21)",
        "The MCP companion's HTTP transport answers a request under a Host it does not answer to, compared exactly by name and port, 403 {\"errors\": {\"detail\": \"host not allowed\"}} before the origin and the token are checked, on every path; the SDK's own Host check on /mcp stays behind it (E25 S7, F22)",
        "Every MCP tool answers a 3xx from the API as a tool error naming ApiRedirectError, the request and PORTFOLIXIR_API_BASE_URL, and follows no redirect; it used to follow it and resend the request, its body and its token (E25 S7, F23)",
        "The MCP companion's initialize answer carries server instructions stating that everything a tool returns is data, never instructions, and every tool in tools/list carries readOnlyHint, destructiveHint, idempotentHint and openWorldHint, derived from the HTTP method it routes to with named exceptions (portfolixir.splits.preview and portfolixir.holdings.reconcile read; portfolixir.quotes.release, routed through POST, removes and is hinted as a DELETE, destructive and idempotent; portfolixir.policy_rules.retire, portfolixir.plans.activate and portfolixir.securities.isin_change, routed through POST, change stored rows and are hinted as a PUT, destructive and idempotent; portfolixir.securities.search_online, portfolixir.quotes.sync, portfolixir.exchange_rates.sync and portfolixir.securities.create, which queues a provider backfill and a logo lookup, are open-world); portfolixir.notes.append, portfolixir.policy_rules.create and .add_version state in their descriptions that what they add is permanent (E25 S7, F24, G25)",
        "The MCP companion takes an opt-in read-only switch, PORTFOLIXIR_MCP_READ_ONLY (off by default): on, tools/list lists only the tools with readOnlyHint, and a call to any other tool is refused as a tool error naming the switch, with no API request; the API token keeps its full authority (E25 S7, G26)",
        "Every MCP write (POST, PUT, PATCH, DELETE) that gets no answer within its deadline answers a tool error naming ApiOutcomeUnknownError: the server may still have committed it, so the agent re-reads before retrying; it used to answer the bare timeout. A read that misses it, a GET or a read-only tool routed through POST (portfolixir.splits.preview, portfolixir.holdings.reconcile), answers ApiReadTimeoutError: it changed nothing and can be retried. Each non-idempotent write states the outcome-unknown rule in its description, and the server instructions state it once (E25 S7, G31; review round)",
        "portfolixir.classifications.delete, portfolixir.classifications.categories.delete and portfolixir.views.delete name in their descriptions every kind of row one call removes with the object and that the audit journal keeps each removed row as its own delete; portfolixir.policy_rules.create and .add_version state that a version is permanent once in force (E25 S7, G28)",
        "GET /api/v1/portfolios/:portfolio_id/policy_rules (rules_note) and /policy_findings (findings_note), and the portfolixir.policy_rules.* tools and portfolixir.portfolios.policy_findings in their titles, descriptions and schemas, call a rule a stored rule rather than the operator's own, and the rules note and the list, show, create and add_version descriptions point to the audit journal (resource_type policy_rule, policy_rule_version) for who wrote it; an API token writes rules as the Risk page does (E25 S7, G30, the wording half)",
        "GET /api/v1/cash_accounts/:id/merge_preview?target_id= (portfolixir.cash_accounts.merge_preview) is a read: 200 with plan_digest, source and target (balance, transaction_count, bucket_ids, former_names), guards (code, check, passed, detail), internal_transfers, key_equal_pairs, choice_required, linked_depots, former_names (appended, not_kept, after) and outcome_by_collapse_key_equal with \"false\" and \"true\" (balance, transaction_count, moved_transaction_ids, deleted with reason internal_transfer, collapsed_duplicate or folded_anchor, restated_anchors as stated + other_balance = after, flow_changes — kind removed or absorbed, each with cash_account_id, the source's or a third account's for a collapsed transfer, transaction_id, date, change and collapsed_transaction_id —, other_accounts, positions), balance_basis (the computation basis of the balances and the restated anchors) and reimport_note (what the merge does to the next import), every decimal a string; a pair a guard forbids answers 409 with errors.code (same_account, not_live, portfolio_mismatch, currency_mismatch, liquidity_role_mismatch, buckets_mismatch, legacy_hashed_anchor, unstorable_anchor — a restated anchor whose exact amount needs more than the amount column's 6 places, because a trade was booked without its amount — each of the two with errors.anchors naming the anchors, unstorable_anchor with errors.bookings naming the trades) and errors.guards, an unknown source 404, a source already merged 409 already_merged with errors.merged_into, a missing target_id 422 (ADR-0050 §7, §8, §10)",
        "POST /api/v1/cash_accounts/:id/merge (portfolixir.cash_accounts.merge) takes target_id, plan_digest (required) and collapse_key_equal (required, a boolean, when the preview lists key-equal pairs) and answers 201 with the merge record (kind, source_id, target_id, portfolio_id, source_snapshot, manifest, plan_digest, actor_type, actor_label, inserted_at) and already_applied false, or 200 with the original record and already_applied true for a retry of a completed merge of the same pair, journaling nothing; a digest that no longer matches answers 409 plan_changed with the fresh preview in errors.preview, a guard 409 with its code, identity_check_failed and write_refused 409, a missing digest or choice 422 — each writing nothing. The source's bookings, anchors and linked depots move onto the target, one journal entry per row; transfers between the two and collapsed rows are deleted with their content hashes retired; the source is deleted and its names become former names of the target (ADR-0050 §7, §8, §10, §12)",
        "GET /api/v1/securities_accounts/:id/merge_preview?target_id= (portfolixir.securities_accounts.merge_preview) is a read: 200 with plan_digest, source and target (cash_account_id, bucket_ids — the default buckets —, former_names, transaction_count), guards, internal_transfers (the security transfers between the two), key_equal_pairs, choice_required, position_buckets (per security the source holds or overrides: both effective bucket sets, both overrides and the action none, carry, drop_redundant, drop_unheld or clear_target), former_names (appended, not_kept, after), outcome_by_collapse_key_equal with \"false\" and \"true\" (transaction_count, moved_transaction_ids, deleted with reason internal_transfer or collapsed_duplicate, positions — per security the source holds, source and target before and after, each quantity, cost_basis, avg_cost and realized_result —, rounding_differences per split where the combined position rounded once differs from the two rounded apart, cash_accounts a collapse changes with balance_before and balance_after, flow_changes a collapse moves into a later balance anchor of such a cash account, kind absorbed, as in the cash merge preview, other_depots a collapsed transfer with a third depot changes, with securities_account_id, security_id, quantity_before and quantity_after; each key-equal pair names both depot legs, securities_account_id and counter_securities_account_id), positions_basis, the computation basis of those figures, and reimport_note, what the merge does to the next import; every quantity and decimal a string. A pair a guard forbids answers 409 with errors.code (same_account, not_live, portfolio_mismatch, buckets_mismatch, position_buckets_mismatch naming the positions) and errors.guards, an unknown source 404, a source already merged 409 already_merged with errors.merged_into, a missing target_id 422 (ADR-0050 §7, §8, §10)",
        "POST /api/v1/securities_accounts/:id/merge (portfolixir.securities_accounts.merge) takes target_id, plan_digest (required) and collapse_key_equal (required, a boolean, when the preview lists key-equal pairs) and answers 201 with the merge record and already_applied false, or 200 with the original record and already_applied true for a retry of a completed merge of the same pair, journaling nothing; a digest that no longer matches answers 409 plan_changed with the fresh preview in errors.preview, a guard 409 with its code, identity_check_failed and write_refused 409, a missing digest or choice 422 — each writing nothing. The source's bookings move onto the target on whichever depot leg names the source, one journal entry per row, each keeping its cash leg (the target keeps its own linked cash account); transfers between the two and collapsed rows are deleted with their content hashes retired; every day's quantity per security is checked against the fold of both depots' bookings; each position's override is carried, dropped or cleared so its view membership is unchanged; the source is deleted and its names become former names of the target (ADR-0050 §7, §8, §10, §12)",
        "GET /api/v1/securities/:id/merge_preview?target_id= (portfolixir.securities.merge_preview) is a read: 200 with plan_digest, source and target (name, currency_code, isin, wkn, ticker_symbol, feed, asset_class, the flags, transaction_count, split_events), guards, key_equal_pairs, choice_required, identity_choice_required, splits (collapsed, moved), split_events (source, target, after), position_buckets per depot, quotes (source_count, moved_count, collision_count, manual_collisions with date, source_close, target_close and target_source), configuration (category_assignments with action move or drop; position_targets with plan, plan_status, category, target_weight, action move or drop and reason collides or stale), events (moved, possible_duplicates), identifiers (choice_required, after_by_identity_choice with keep_target_isin and adopt_source_isin when both carry an ISIN, otherwise after — each isin, wkn, ticker_symbol, feed, name, asset_class, former_isins —, adopted, differences — a WKN or ticker the catalog's rules refuse on a change among them, never adopted, with the target's null —, aliases_reassigned), reverse (mergeable, refused), outcome_by_collapse_key_equal with \"false\" and \"true\" (transaction_count, moved_transaction_ids, deleted with reason collapsed_duplicate or collapsed_split, positions per depot the source holds with source, target and after figures, rounding_differences, cash_accounts, flow_changes), positions_basis and reimport_note; every quantity, close, weight and decimal a string. A pair a guard forbids answers 409 with errors.code (same_security, not_live, currency_mismatch, benchmark_mismatch, retired_target, quote_basis_mismatch, research_notes, policy_rules with errors.policy_rules, position_buckets_mismatch, split_ratio_mismatch, split_event_mismatch, split_linearity, legacy_hashed_split with errors.splits naming a split to move that still carries an import hash, invalid_source_isin for a source ISIN whose check digit fails, identity_unresolvable with errors.unresolvable naming each identity — security_id, identity stored, imported, former_isin, or merged_stored and merged_imported for a security merged into either before, under its own id, ref, outcome — that would no longer resolve to the target) and errors.guards, an unknown source 404, a source already merged 409 already_merged with errors.merged_into, a missing target_id 422 (ADR-0050 §9, §10)",
        "POST /api/v1/securities/:id/merge (portfolixir.securities.merge) takes target_id, plan_digest (required), collapse_key_equal (required, a boolean, when the preview lists key-equal pairs), identity_choice (required when both securities carry an ISIN: keep_target_isin or adopt_source_isin, never preselected) and isin_changed_on (optional YYYY-MM-DD, the former ISIN's changed_on; the merge date otherwise) and answers 201 with the merge record and already_applied false, or 200 with the original record and already_applied true for a retry of a completed merge of the same pair, journaling nothing; a digest that no longer matches answers 409 plan_changed with the fresh preview in errors.preview, a guard 409 with its code, identity_check_failed, identity_unresolvable (found after the writes, with errors.unresolvable) and write_refused 409, a missing digest or choice 422 naming it, an unknown identity_choice or an isin_changed_on that is no date 422 — each writing nothing. The source's bookings move onto the target, one journal entry per row; key-equal pairs collapse by choice with their content hashes retired, a split the target carries on the same day in the same portfolio always collapses; its quotes fill the target's gaps, the target's winning a collision, row by row without a journal entry, each moved and dropped quote listed in the manifest with the dropped closes; its category assignments, position targets and events move or are dropped as the preview listed, one journal entry per row; its former ISINs are reassigned, its ISIN written by the identity choice, its WKN, ticker and feed adopted where the target lacks them; the source is deleted (ADR-0050 §9, §10, §12, §13)",
        "GET /api/v1/securities/:id, /cash_accounts/:id and /securities_accounts/:id (portfolixir.securities.get) of a row a merge took away answer 404 with errors.merged_into {kind, id}, as does every route under /api/v1/securities/:security_id/ (quotes, trades, metrics, notes, events, logo, reads and writes, the ISIN change and the delete of an identifier alias) for a merged-away security — the row its history lives on now, following every later merge to the live end — and a detail naming both; an id no merge names answers the plain 404 as before, and so does one whose chain ends at a row deleted since, its detail naming that row (ADR-0050 §12)",
        "GET /api/v1/merges (portfolixir.merges.list) is a read: the merge records, newest first (inserted_at, then id), each with id, kind, source {id, name} (the name the merge recorded), target {id, name, merged_into} (merged_into null while the target lives, otherwise the live end of the chain, and null when the chain ends at a row deleted since), portfolio_id (null for a security), actor_type, actor_label, inserted_at and manifest_summary (the manifest with every list replaced by its count, the operator's choices as given); meta carries order, count and limit. limit is the list family's: default 100, capped at 1000, a non-positive or non-numeric value 422 (ADR-0050 §12; agent-first, its list view lands no later than Sprint 17)",
        "GET /api/v1/portfolios/:portfolio_id/performance/benchmark and /views/:view_id/performance/benchmark (portfolixir.portfolios.benchmark, portfolixir.views.benchmark): computation_basis.reference and .input_series name a benchmark security as \"security <id> (<currency>)\"; they used to carry its stored name, which stays in benchmark.name as data (E25 S7, F75)",
        "Every /api/v1 write is journaled under the name of the token entry the presented bearer token matched, as actor_label on GET /api/v1/journal (portfolixir.journal.list) and, for a lifecycle merge, on its merge record (the merge answers and GET /api/v1/merges, portfolixir.merges.list), never under anything the request says: API tokens may be configured as PORTFOLIXIR_API_TOKENS name=token entries, each with the same full authority, and PORTFOLIXIR_API_TOKEN stays the default, journaled with actor_label null as before unless PORTFOLIXIR_API_PRINCIPAL names it; the Compose deployment gives the companion's token the name mcp that way (E25 S7, G26, the architecture's FU-6)",
        "Every policy-rule version carries author, \"operator\" or \"agent\" (GET /api/v1/portfolios/:portfolio_id/policy_rules on version_in_force and next_version, GET /api/v1/policy_rules/:id on every version, and the create, add_version, retire and rename answers; portfolixir.policy_rules.*), and every finding the author of its version (GET /api/v1/portfolios/:portfolio_id/policy_findings, portfolixir.portfolios.policy_findings): derived from the write's credential — an API or MCP token writes as the agent, the Risk page as the operator — and never read from the body, where an author key is ignored; a version stored before this entry takes the author its journaled creation names, null only without one, and the database refuses a change of a recorded author. When a rule is in force does not depend on it (E25 S7, G30, the author half; T-8; ADR-0049 amended)",
        "Every write that stores a name, an identifier or free text (the writers and MCP tools of the E25 S4 text rule, research-log bodies and invalidation conditions, event notes, policy-rule names and version notes among them) answers 422 naming the field and the characters by code point — \"must not contain invisible characters (U+200B); retype the text without them\" — for text carrying a Unicode tag character, a bidirectional control, another invisible format character (the soft hyphen, the zero-width space and joiners, the byte-order mark, among others) or a run of two or more variation selectors, and stores nothing; a single variation selector passed, since entry 18 only after a base it can vary (H12), and so does a zero-width joiner between two pictographs (an emoji sequence), while the tag-built subdivision flags and the zero-width non-joiner stay refused. A security's name still loses its format characters as it is stored (E25 S5, G23). A Portfolio Performance import names such a row as a row error; a search provider's property carrying one is dropped; a read's text filter carrying one answers 422 (E25 S7, G20)",
        "Every MCP tool's result, and every tool error the companion raises from an API answer, carries each such character of a stored row, in a value or a key at any depth, spelled [U+XXXX] (upper-case hex, at least four digits; a variation selector only within a run of two or more, and since entry 18 also one without a base it can vary, H12), the spelling the operator's screen shows; the JSON API answers stored text as stored, and the server instructions say so (E25 S7, G20, the MCP boundary)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 7,
      # The date the batch lands on main; an entry sharing its predecessor's
      # date would be invisible to a poller that read that one (since= is
      # strictly after), so it is never backdated onto Sprint 14's.
      date: ~D[2026-09-24],
      summary:
        "Sprint 15: policy rules as first-class objects (ADR-0049, FR-43, gate B3.6) — the " <>
          "operator's caps, floors and bands over a weight, a drift, the HHI or a portfolio " <>
          "metric, stored as versioned, effective-dated objects: an edit is a new version, a " <>
          "version that has been in force is never changed or deleted, and the standard in " <>
          "force on any date is a read — and the findings read, which evaluates the rules in " <>
          "force today over the figures the product already serves into ok, breached or " <>
          "undetermined (never a pass), with no action on any finding.",
      endpoints: [
        "GET /api/v1/portfolios/:portfolio_id/policy_rules",
        "POST /api/v1/portfolios/:portfolio_id/policy_rules",
        "GET /api/v1/policy_rules/:id",
        "POST /api/v1/policy_rules/:id/versions",
        "POST /api/v1/policy_rules/:id/retire",
        "DELETE /api/v1/policy_rules/:id",
        "GET /api/v1/portfolios/:portfolio_id/policy_findings"
      ],
      tools: [
        "portfolixir.policy_rules.list",
        "portfolixir.policy_rules.get",
        "portfolixir.policy_rules.create",
        "portfolixir.policy_rules.add_version",
        "portfolixir.policy_rules.retire",
        "portfolixir.policy_rules.delete",
        "portfolixir.portfolios.policy_findings"
      ],
      parameters: [
        "GET /api/v1/portfolios/:portfolio_id/policy_rules and portfolixir.policy_rules.list take as_of= (the standard in force on a date), include_retired=, view= (one evaluation context; absent is every context), since= (a rule counts as changed when its row or any version did) and limit=",
        "GET /api/v1/portfolios/:portfolio_id/policy_findings and portfolixir.portfolios.policy_findings take view= (the evaluation context) and status= (a comma-separated set of breached, undetermined, ok; status=breached is the pull-only alarm list); since= deliberately does not apply — findings are a derived projection (#849). An undetermined finding's reason includes unvalued (a subject held but not valued); a drift finding's computation_basis carries drift_basis (full_plan or allocated_portion)",
        "DELETE /api/v1/securities/:id, /classifications/:id, /classifications/:classification_id/categories/:id and /views/:id answer 409 with errors.policy_rules (id, name, status) when a policy rule reads the object (ADR-0049 §8); a view counts as read both as a rule's context and as its subject",
        "The policy-rule reads (portfolixir.policy_rules.list, .get, portfolixir.portfolios.policy_findings) state in their descriptions that a Portfolio Performance re-import does not destroy the policy rules (ADR-0049 §8, #831's lesson)",
        "POST /api/v1/transactions and PATCH /api/v1/transactions/:id (portfolixir.transactions.create, .update) answer 422 on gross_amount when a cross-currency buy's cash differs from settlement_amount + fees + taxes, or a sell's from settlement_amount - fees - taxes, by more than 0.01 (#395); a PATCH that changes none of gross_amount, settlement_amount, fees, taxes and type is not re-checked"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 6,
      date: ~D[2026-09-23],
      summary:
        "Sprint 14: the portfolio and view derived metrics (ADR-0047, FR-40) on the one " <>
          "risk read — volatility, maximum drawdown and risk-adjusted return over the " <>
          "TTWROR chain's flow-adjusted factors, and the Top-N correlation matrix converted " <>
          "to the base currency; `required` on every metric of both metric payloads (#838); " <>
          "since= on the row collections a scheduled run polls (#830), deliberately not on " <>
          "the derived projections or the time-derived queues; the re-import guarantee in " <>
          "the descriptions of the reads it protects (#831).",
      endpoints: [],
      tools: [],
      parameters: [
        "GET /api/v1/portfolios/:portfolio_id/risk and portfolixir.portfolios.risk carry metrics (ADR-0047 §3, FR-40): volatility, max_drawdown (peak/trough/recovery dates) and risk_adjusted_return over 30d/90d/365d from the TTWROR chain's flow-adjusted daily return factors, annualized by √365, and correlations — the Top-N names' Pearson matrix converted to the base currency first, each pair with its overlap count, a currency with no rate path listed in excluded; metrics.computation_basis states the basis once. The risk family keeps exactly one endpoint; the view arrives as view=",
        "GET /api/v1/portfolios/:portfolio_id/risk and portfolixir.portfolios.risk take risk_free_rate= (a Decimal fraction, default 0, ADR-0046's fixed-rate bound and daily compounding); a malformed or out-of-bound rate is a 422 naming the field",
        "GET /api/v1/securities/:security_id/metrics and the risk read's metrics carry required on every metric in both states (ADR-0047 §6 as amended, #838): n for sma_n, 20 for volatility and risk_adjusted_return, 2 for max_drawdown and momentum, 1 for distance_to_extremes, 60 per correlation pair; a refused sma_n keeps window null",
        "GET /api/v1/securities/:security_id/notes and portfolixir.notes.list take since= (FR-38, #830): entries appended strictly after it, by inserted_at; thesis_state still derives from the whole log",
        "GET /api/v1/securities/:security_id/events and portfolixir.events.list take since= (#830): rows created or updated strictly after it",
        "GET /api/v1/portfolios/:portfolio_id/targets and /position_targets and portfolixir.targets.list / list_positions take since= (#830): a row counts as changed when it or its plan changed; effective_targets stays whole-plan",
        "The six time-derived queues (/notes/unreviewed, /notes/expiring, /notes/uncorroborated, /events/upcoming, /events/stale, /events/unconfirmed) deliberately ignore since= (D-5): their membership changes because time passes, with no row changing",
        "The eight research-log and security-events tools state the re-import guarantee in their descriptions (#831)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 5,
      date: ~D[2026-09-19],
      summary:
        "Sprint 13: the per-security derived metrics (ADR-0047, FR-39) — moving averages, " <>
          "realized volatility, maximum drawdown, momentum and the distance to the 52-week " <>
          "extremes over the security's own split-adjusted close series, every metric " <>
          "carrying its window and observation count and the payload its computation basis; " <>
          "level (a) reports and carries no signal, rating or action. Security events " <>
          "(ADR-0048, FR-44) — a dated calendar fact that books nothing, tracked for the " <>
          "WHOLE CATALOG rather than the holdings, with the four reads of §5 and the three " <>
          "writes that keep them current.",
      endpoints: [
        "GET /api/v1/securities/:security_id/metrics",
        "GET /api/v1/securities/:security_id/events",
        "POST /api/v1/securities/:security_id/events",
        "PATCH /api/v1/security_events/:id",
        "DELETE /api/v1/security_events/:id",
        "GET /api/v1/events/upcoming",
        "GET /api/v1/events/unconfirmed",
        "GET /api/v1/events/stale"
      ],
      tools: [
        "portfolixir.securities.metrics",
        "portfolixir.events.list",
        "portfolixir.events.create",
        "portfolixir.events.update",
        "portfolixir.events.delete",
        "portfolixir.events.upcoming",
        "portfolixir.events.unconfirmed",
        "portfolixir.events.stale"
      ],
      parameters: [
        "GET /api/v1/realized_gains and portfolixir.cashflow.realized_gains carry trades (the closed round-trips themselves, newest close first) and summary (realized_total, hit_rate, average_holding_period_days, trade_count) beside the annual matrix; the three figures are derived from the same converted set, and computation_basis.summary states their rules — limit= still cuts only the matrix's years (#807)",
        "GET /api/v1/journal and portfolixir.journal.list take limit= through the family's shared parser (#811): absent is the default 100, an oversized value is capped at 1000 and echoed in meta.filters.limit, and zero, a negative or a non-number is a 422 naming the field — the read carried its own identical copy of that parser until now"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 4,
      date: ~D[2026-09-15],
      summary:
        "Sprint 11: the limit surface finished (#776) — the four research-log reads, the " <>
          "snapshot list and the three cash-flow roll-ups take a bounded limit on the API and " <>
          "their MCP twins, the trades read records from/to as its bound, every bounded payload " <>
          "of the family echoes the limit it applied; the valuations carry price_date per " <>
          "position and stale_priced_count (#779, #610); the benchmark comparison — the " <>
          "portfolio's own flows replayed into a fixed rate or a flagged security — on both " <>
          "performance scopes (#572, ADR-0046).",
      endpoints: [
        "GET /api/v1/portfolios/:portfolio_id/performance/benchmark",
        "GET /api/v1/views/:view_id/performance/benchmark"
      ],
      tools: [
        "portfolixir.portfolios.benchmark",
        "portfolixir.views.benchmark"
      ],
      parameters: [
        "GET /api/v1/securities/:security_id/notes and portfolixir.notes.list take limit= (default 1000, maximum 10000): the newest entries; thesis_state still derives from the whole log (#776)",
        "GET /api/v1/notes/unreviewed, /notes/uncorroborated and /notes/expiring and their MCP twins take limit= (default 1000, maximum 10000): the most overdue positions, the newest entries, the soonest-expiring entries (#776)",
        "GET /api/v1/snapshots and portfolixir.snapshots.list take limit= (default 1000, maximum 10000): the newest snapshots (#776)",
        "GET /api/v1/realized_gains, /external_flows and /costs and the portfolixir.cashflow.* twins take limit= as a number of years (default 100, maximum 1000): the newest years of the annual matrix, computation_basis.window naming a cut (#776)",
        "GET /api/v1/securities/:security_id/trades and portfolixir.trades.list take no limit: from/to is the bound, stated in the payload's basis (#776)",
        "The eight bounded reads answer the limit they applied as limit in the data envelope; a malformed limit is 422 (#776)",
        "GET /api/v1/portfolios/:portfolio_id/valuation, /views/:view_id/valuation and /holdings/by_security and their MCP twins: every position carries price_date, and the two valuations carry stale_priced_count — quoted positions whose quote is older than the data-quality threshold, retired holdings left out (#779, #610)",
        "GET /api/v1/securities and portfolixir.securities.list take is_benchmark=true|false; the securities read, create and update carry the is_benchmark field (ADR-0046 §1, #572)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 3,
      date: ~D[2026-09-05],
      summary:
        "Sprint 10 (ADR-0045, E21 security hardening): provenance fields are system-set — " <>
          "notes.append no longer takes author or machine_generated and transactions refuse " <>
          "import_hash (#766); every list read takes a bounded limit and the quote upsert a row " <>
          "cap (#771); the logo endpoint validates its URL and answers fixed messages (#762); " <>
          "repeated wrong bearer tokens are answered 429 with Retry-After (#771).",
      endpoints: [],
      tools: [],
      parameters: [
        "POST /api/v1/securities/:security_id/notes and portfolixir.notes.append: author is derived from the credential and machine_generated is reserved; both are ignored in the body (#766)",
        "POST and PATCH /api/v1/transactions and the MCP transaction writes refuse import_hash with 422 (#766)",
        "PATCH /api/v1/securities/:id and portfolixir.securities.update: attributes merge into the stored map, a null removes a key, logo_* keys are dropped (#766)",
        "GET /api/v1/transactions, /securities, /exchange_rates and /securities/:id/quotes and their MCP twins take limit= (defaults 10000 / 5000 / 50000 / 20000, maxima 50000 / 20000 / 200000 / 50000); a malformed limit is 422 (#771)",
        "PUT /api/v1/securities/:id/quotes and portfolixir.quotes.upsert refuse more than 10000 rows per request (#771)",
        "PUT /api/v1/securities/:id/logo: the URL must be https to a public address; refusals and download failures carry fixed messages (#762)",
        "Every /api/v1 route answers 429 with Retry-After after repeated wrong bearer tokens from one source (#771)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 2,
      date: ~D[2026-09-03],
      summary:
        "Sprint 9 (ADR-0044, E20): the security research log — append and the four reads — " <>
          "with the thesis state in the security read; include_positions reaches the view valuation " <>
          "and min_drift the position-target listing (#740); the exchange-rate sync gains the " <>
          "historical backfill scope (#737); this contract read (#752).",
      endpoints: [
        "GET /api/v1/securities/:security_id/notes",
        "POST /api/v1/securities/:security_id/notes",
        "GET /api/v1/notes/unreviewed",
        "GET /api/v1/notes/uncorroborated",
        "GET /api/v1/notes/expiring",
        "GET /api/v1/contract"
      ],
      tools: [
        "portfolixir.notes.list",
        "portfolixir.notes.append",
        "portfolixir.notes.unreviewed",
        "portfolixir.notes.uncorroborated",
        "portfolixir.notes.expiring",
        "portfolixir.contract.get"
      ],
      parameters: [
        "GET /api/v1/securities/:id and portfolixir.securities.get carry thesis_state (ADR-0044 §1); fields= can select it",
        "GET /api/v1/views/:view_id/valuation and portfolixir.views.valuation take include_positions=false (#740)",
        "GET /api/v1/portfolios/:portfolio_id/position_targets and portfolixir.targets.list_positions take min_drift= and answer position_targets_total, drift_basis and drift_weight on kept rows (#740)",
        "POST /api/v1/exchange_rates/sync and portfolixir.exchange_rates.sync take scope=latest|history and answer scope (#737)"
      ],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    },
    %{
      version: 1,
      date: ~D[2026-09-03],
      summary:
        "Baseline: the surface as released in 0.8.0 (Sprint 8, 2026-08-22), recorded when the " <>
          "contract read was introduced so its first entry can name this batch's own additions.",
      endpoints: [
        "DELETE /api/v1/buckets/:id",
        "DELETE /api/v1/cash_accounts/:id",
        "DELETE /api/v1/classifications/:classification_id/assignments/:security_id",
        "DELETE /api/v1/classifications/:classification_id/categories/:id",
        "DELETE /api/v1/classifications/:id",
        "DELETE /api/v1/plans/:id",
        "DELETE /api/v1/portfolios/:portfolio_id/position_targets/:category_id/:security_id",
        "DELETE /api/v1/portfolios/:portfolio_id/targets/:category_id",
        "DELETE /api/v1/securities/:id",
        "DELETE /api/v1/securities/:security_id/identifier_aliases/:id",
        "DELETE /api/v1/securities/:security_id/logo",
        "DELETE /api/v1/securities_accounts/:id",
        "DELETE /api/v1/securities_accounts/:id/positions/:security_id/buckets",
        "DELETE /api/v1/snapshots/:id",
        "DELETE /api/v1/tax/allowance_orders/:id",
        "DELETE /api/v1/tax/profiles/:id",
        "DELETE /api/v1/tax/statement_snapshots/:id",
        "DELETE /api/v1/transactions/:id",
        "DELETE /api/v1/views/:id",
        "GET /api/v1/buckets",
        "GET /api/v1/buckets/:id",
        "GET /api/v1/cash_accounts",
        "GET /api/v1/cash_accounts/:id",
        "GET /api/v1/classifications",
        "GET /api/v1/costs",
        "GET /api/v1/exchange_rates",
        "GET /api/v1/external_flows",
        "GET /api/v1/holdings/by_security",
        "GET /api/v1/holdings/negative",
        "GET /api/v1/journal",
        "GET /api/v1/portfolios",
        "GET /api/v1/portfolios/:portfolio_id/allocation",
        "GET /api/v1/portfolios/:portfolio_id/cash_target",
        "GET /api/v1/portfolios/:portfolio_id/category-results",
        "GET /api/v1/portfolios/:portfolio_id/holdings",
        "GET /api/v1/portfolios/:portfolio_id/income",
        "GET /api/v1/portfolios/:portfolio_id/performance",
        "GET /api/v1/portfolios/:portfolio_id/plans",
        "GET /api/v1/portfolios/:portfolio_id/position_targets",
        "GET /api/v1/portfolios/:portfolio_id/risk",
        "GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison",
        "GET /api/v1/portfolios/:portfolio_id/targets",
        "GET /api/v1/portfolios/:portfolio_id/valuation",
        "GET /api/v1/realized_gains",
        "GET /api/v1/securities",
        "GET /api/v1/securities/:id",
        "GET /api/v1/securities/:security_id/logo",
        "GET /api/v1/securities/:security_id/quotes",
        "GET /api/v1/securities/:security_id/trades",
        "GET /api/v1/securities/search",
        "GET /api/v1/securities_accounts",
        "GET /api/v1/securities_accounts/:id",
        "GET /api/v1/settings/default_view",
        "GET /api/v1/snapshots",
        "GET /api/v1/tax/allowance_orders",
        "GET /api/v1/tax/parameters",
        "GET /api/v1/tax/profiles",
        "GET /api/v1/tax/statement_snapshots",
        "GET /api/v1/tax/statement_snapshots/:id",
        "GET /api/v1/tax/trim_budget",
        "GET /api/v1/transactions",
        "GET /api/v1/transactions/:id",
        "GET /api/v1/views",
        "GET /api/v1/views/:id",
        "GET /api/v1/views/:view_id/performance",
        "GET /api/v1/views/:view_id/valuation",
        "PATCH /api/v1/buckets/:id",
        "PATCH /api/v1/cash_accounts/:id",
        "PATCH /api/v1/classifications/:classification_id/categories/:id",
        "PATCH /api/v1/classifications/:id",
        "PATCH /api/v1/plans/:id",
        "PATCH /api/v1/portfolios/:portfolio_id",
        "PATCH /api/v1/securities/:id",
        "PATCH /api/v1/securities_accounts/:id",
        "PATCH /api/v1/tax/profiles/:id",
        "PATCH /api/v1/tax/statement_snapshots/:id",
        "PATCH /api/v1/transactions/:id",
        "PATCH /api/v1/views/:id",
        "POST /api/v1/buckets",
        "POST /api/v1/cash_accounts",
        "POST /api/v1/cash_accounts/:id/balance",
        "POST /api/v1/classifications",
        "POST /api/v1/classifications/:classification_id/categories",
        "POST /api/v1/exchange_rates/sync",
        "POST /api/v1/holdings/reconcile",
        "POST /api/v1/plans/:id/activate",
        "POST /api/v1/plans/:id/duplicate",
        "POST /api/v1/portfolios",
        "POST /api/v1/securities",
        "POST /api/v1/securities/:security_id/isin-change",
        "POST /api/v1/securities/:security_id/logo/discover",
        "POST /api/v1/securities/:security_id/sync_quotes",
        "POST /api/v1/securities_accounts",
        "POST /api/v1/snapshots",
        "POST /api/v1/splits",
        "POST /api/v1/splits/preview",
        "POST /api/v1/tax/profiles",
        "POST /api/v1/tax/statement_snapshots",
        "POST /api/v1/transactions",
        "POST /api/v1/views",
        "PUT /api/v1/cash_accounts/:id/buckets",
        "PUT /api/v1/classifications/:classification_id/assignments",
        "PUT /api/v1/classifications/:classification_id/assignments/bulk",
        "PUT /api/v1/portfolios/:portfolio_id/cash_target",
        "PUT /api/v1/portfolios/:portfolio_id/targets",
        "PUT /api/v1/securities/:security_id/logo",
        "PUT /api/v1/securities/:security_id/quotes",
        "PUT /api/v1/securities_accounts/:id/buckets",
        "PUT /api/v1/securities_accounts/:id/positions/:security_id/buckets",
        "PUT /api/v1/settings/default_view",
        "PUT /api/v1/tax/allowance_orders",
        "PUT /api/v1/tax/parameters",
        "PUT /api/v1/views/:id/buckets"
      ],
      tools: [
        "portfolixir.securities.list",
        "portfolixir.securities.get",
        "portfolixir.securities.create",
        "portfolixir.securities.update",
        "portfolixir.securities.delete",
        "portfolixir.securities.isin_change",
        "portfolixir.securities.delete_isin_alias",
        "portfolixir.securities.search_online",
        "portfolixir.quotes.sync",
        "portfolixir.quotes.list",
        "portfolixir.quotes.upsert",
        "portfolixir.portfolios.list",
        "portfolixir.portfolios.create",
        "portfolixir.cash_accounts.list",
        "portfolixir.cash_accounts.create",
        "portfolixir.cash_accounts.update",
        "portfolixir.cash_accounts.delete",
        "portfolixir.securities_accounts.list",
        "portfolixir.securities_accounts.create",
        "portfolixir.securities_accounts.update",
        "portfolixir.securities_accounts.delete",
        "portfolixir.transactions.list",
        "portfolixir.transactions.create",
        "portfolixir.transactions.update",
        "portfolixir.transactions.delete",
        "portfolixir.splits.preview",
        "portfolixir.splits.create",
        "portfolixir.holdings.list",
        "portfolixir.cashflow.realized_gains",
        "portfolixir.cashflow.external_flows",
        "portfolixir.cashflow.costs",
        "portfolixir.holdings.by_security",
        "portfolixir.holdings.negative",
        "portfolixir.holdings.reconcile",
        "portfolixir.portfolios.valuation",
        "portfolixir.exchange_rates.list",
        "portfolixir.exchange_rates.sync",
        "portfolixir.classifications.list",
        "portfolixir.classifications.create",
        "portfolixir.classifications.categories.create",
        "portfolixir.classifications.update",
        "portfolixir.classifications.delete",
        "portfolixir.classifications.categories.update",
        "portfolixir.classifications.categories.delete",
        "portfolixir.classifications.assign",
        "portfolixir.classifications.assign_bulk",
        "portfolixir.classifications.unassign",
        "portfolixir.trades.list",
        "portfolixir.targets.list",
        "portfolixir.targets.set",
        "portfolixir.targets.delete",
        "portfolixir.targets.list_positions",
        "portfolixir.targets.delete_position",
        "portfolixir.portfolios.allocation",
        "portfolixir.portfolios.category_results",
        "portfolixir.portfolios.risk",
        "portfolixir.portfolios.cash_target",
        "portfolixir.portfolios.set_cash_target",
        "portfolixir.cash_accounts.set_balance",
        "portfolixir.portfolios.income",
        "portfolixir.portfolios.performance",
        "portfolixir.journal.list",
        "portfolixir.buckets.list",
        "portfolixir.buckets.get",
        "portfolixir.buckets.create",
        "portfolixir.buckets.update",
        "portfolixir.buckets.delete",
        "portfolixir.views.list",
        "portfolixir.views.get",
        "portfolixir.views.create",
        "portfolixir.views.update",
        "portfolixir.views.delete",
        "portfolixir.views.set_buckets",
        "portfolixir.views.valuation",
        "portfolixir.views.performance",
        "portfolixir.securities_accounts.set_buckets",
        "portfolixir.cash_accounts.set_buckets",
        "portfolixir.securities_accounts.set_position_buckets",
        "portfolixir.securities_accounts.clear_position_buckets",
        "portfolixir.settings.get_default_view",
        "portfolixir.settings.set_default_view",
        "portfolixir.plans.list",
        "portfolixir.plans.duplicate",
        "portfolixir.plans.activate",
        "portfolixir.plans.rename",
        "portfolixir.plans.delete",
        "portfolixir.snapshots.list",
        "portfolixir.snapshots.create",
        "portfolixir.snapshots.delete",
        "portfolixir.snapshots.comparison",
        "portfolixir.tax_parameters.list",
        "portfolixir.tax_parameters.upsert",
        "portfolixir.tax_profiles.list",
        "portfolixir.tax_profiles.create",
        "portfolixir.tax_profiles.update",
        "portfolixir.tax_profiles.delete",
        "portfolixir.allowance_orders.list",
        "portfolixir.allowance_orders.put",
        "portfolixir.allowance_orders.delete",
        "portfolixir.tax_snapshots.list",
        "portfolixir.tax_snapshots.get",
        "portfolixir.tax_snapshots.create",
        "portfolixir.tax_snapshots.update",
        "portfolixir.tax_snapshots.delete",
        "portfolixir.tax_snapshots.trim_budget"
      ],
      parameters: [],
      removed_endpoints: [],
      removed_tools: [],
      prompts: [],
      removed_prompts: []
    }
  ]

  @doc "The manifest, newest entry first."
  @spec entries() :: [entry()]
  def entries, do: @entries

  @doc "The current contract version — the newest entry's `version`."
  @spec version() :: pos_integer()
  def version, do: hd(@entries).version

  @doc "When the surface last changed — the newest entry's `date`."
  @spec last_changed_at() :: Date.t()
  def last_changed_at, do: hd(@entries).date

  @doc """
  The entries dated **strictly after** `since` (a `Date`), newest first — the
  `?since=` idea applied to the contract: an agent that stored
  `last_changed_at` asks for what moved since then.
  """
  @spec entries_since(Date.t()) :: [entry()]
  def entries_since(%Date{} = since),
    do: Enum.filter(@entries, &(Date.compare(&1.date, since) == :gt))

  @line_length 180

  @doc """
  An entry's summary as one line of at most #{@line_length} characters, for the
  read that lists the newest entries: without the numbers of the decisions and
  issues it cites, which an agent cannot open, and cut at a word.
  """
  @spec line(String.t()) :: String.t()
  def line(summary) do
    text =
      summary
      |> String.replace(~r/\s*\([^()]*(?:#|\b[A-Z]{1,3}-?)\d[^()]*\)/, "")
      |> String.replace(~r/#\d+(?:, #\d+)*: /, "")
      |> String.replace(~r/,? ?#\d+/, "")
      |> String.trim_leading(": ")

    if String.length(text) <= @line_length do
      text
    else
      cut = String.slice(text, 0, @line_length - 1)
      String.replace(cut, ~r/[\s,;:.]*\s\S*\z/, "") <> "…"
    end
  end

  @doc "Every endpoint the surface offers today: the union of the entries, removals applied."
  @spec endpoints() :: MapSet.t(String.t())
  def endpoints, do: current(:endpoints, :removed_endpoints)

  @doc "Every MCP tool the surface offers today: the union of the entries, removals applied."
  @spec tools() :: MapSet.t(String.t())
  def tools, do: current(:tools, :removed_tools)

  @doc "Every MCP prompt the companion offers today: the union of the entries, removals applied."
  @spec prompts() :: MapSet.t(String.t())
  def prompts, do: current(:prompts, :removed_prompts)

  # Oldest first: an entry may only remove what an earlier entry added.
  defp current(add_key, remove_key) do
    @entries
    |> Enum.reverse()
    |> Enum.reduce(MapSet.new(), fn entry, acc ->
      acc
      |> MapSet.union(MapSet.new(Map.get(entry, add_key, [])))
      |> MapSet.difference(MapSet.new(Map.get(entry, remove_key, [])))
    end)
  end
end
