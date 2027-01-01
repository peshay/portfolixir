defmodule Portfolixir.Invariants.MetricsCarryNoVerdictTest do
  @moduledoc """
  ADR-0047 §7 and identity **I6**: no metric payload carries a signal, a
  recommendation, a rating, a score or an action, and no widget draws one.

  This is the level (a)/(d) boundary made **mechanical** rather than
  remembered. Level (a) reports what the series did — an SMA-50 above an
  SMA-200 is two numbers and a distance. The *rule* that reads a cross-over is
  FR-43, gated at B3.6; scoring whether such a rule works is level (c), and
  replaying it over a history that did not have it is level (d), which is out.

  The check walks the **rendered** payload, not the source, because the
  payload is what a reviewer and an agent both read. The basis is walked like
  everything else: a verdict added as a key of it is one on the payload.
  """
  # The gate it backs, as registered in scope_b7_gate_registry_test.exs:
  #   gate:nongoal.advice
  #
  # group: :crash_benchmark -- the async modules that choose the crash
  # benchmark never run at the same time (the closing act of Sprint 29). The
  # choice is one settings row for the instance (settings_key_index), taken
  # under an advisory lock on its key, and a sandboxed test never commits: a
  # module choosing beside another one waited on the other's lock and row
  # until that test ended, into the 15 s query timeout under load. The key
  # is the setting's, so no fixture of a test's own avoids it.
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.CycleFixtures, only: [synthetic_cycle_coin!: 1]
  import Portfolixir.NewsFixtures, only: [story!: 1]
  import Portfolixir.StoredRows, only: [under_actor!: 1]
  import Portfolixir.TaxFixtures, only: [allowance_order!: 4, statement!: 4]
  import Portfolixir.WorldFixtures
  import PortfolixirWeb.ConnCase, only: [api_conn: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Crashes.Rankings
  alias Portfolixir.Dashboards
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.News.Item
  alias Portfolixir.Periods.SavedPeriod
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.Predictions
  alias Portfolixir.Repo
  alias Portfolixir.Settings
  alias Portfolixir.Tax
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.DistanceToHigh
  alias PortfolixirWeb.Dashboard.Widgets.OwnRules
  alias PortfolixirWeb.Dashboard.Widgets.RiskLens
  alias PortfolixirWeb.Risk.CrashSection

  # The five words ADR-0047 §7 names, plus the two the neighbouring gates use
  # for the same thing (B3.6 rules, B3.7 push delivery). Matched as substrings
  # of a key, so `signal_strength` or `buy_score` cannot slip in under a
  # compound name.
  @forbidden ~w(signal recommend rating score action alert verdict advice)

  # Words that tell the operator what to do with a price, in the two
  # languages the screen speaks (AGENTS.md, „no advice“; board 05: „ohne
  # ‚günstig‘ oder ‚Kaufchance‘“). Matched case-folded as substrings.
  @verdict_words ~w(buy sell cheap bargain opportunity kauf verkauf günstig chance schnäppchen
                    empfehl) ++ @forbidden

  # What advice is said in (AGENTS.md, „Advice“). A booking's own fields hold
  # two of them, so a key with one is registered at its read.
  @advice_verbs ~w(buy sell hold wait)

  # {the read, its routes under /api/v1, the world it is walked over
  # (`payloads/1`), keys the walk must meet, so that a block renamed or missing
  # cannot pass empty, what it holds of the words above for a booking or in its
  # own prose: a key, or `key: value` with the value's first 40 characters}
  @reads [
    {"a security's metrics", ["/securities/:security_id/metrics"], :security_metrics,
     ~w(computation_basis insufficient_data), []},
    {"a portfolio's risk", ["/portfolios/:portfolio_id/risk"], :risk,
     ~w(metrics volatility correlations pairs excluded hhi), []},
    {"the trade reads", ["/realized_gains", "/securities/:security_id/trades"], :trades,
     ~w(annualized_return annualized_return_reason),
     ~w(avg_buy_price avg_sell_price buy_fees buy_taxes sell_fees sell_taxes) ++
       ["bound: from/to: each leg is filtered by its own"]},
    {"what a sale missed", ["/sales/hindsight"], :hindsight,
     ~w(spans status reinvestment benchmark),
     ~w(buy_id days_to_first_buy share_of_buy) ++ ["reason: no_buy_within_30_days"]},
    {"performance and contribution",
     for(
       form <- ["", "/portfolios/:portfolio_id", "/views/:view_id"],
       read <- ["/performance", "/performance/contribution"],
       do: form <> read
     ), :contribution,
     ~w(positions unvalued_reason remainder unvalued_cash_accounts unvalued_days gaps calendar
        months partial), []},
    {"the bands",
     for(
       form <- ["", "/portfolios/:portfolio_id", "/views/:view_id"],
       do: form <> "/performance/bands"
     ), :bands, ~w(bands computation_basis), []},
    {"the crash windows and rankings",
     ["/crashes", "/crashes/comparison", "/crashes/:key/rankings"], :crashes,
     ~w(entries unanswered_entries rows cells), []},
    {"the halving cycles and their band", ["/securities/:security_id/cycles"], :cycles,
     ~w(cycles intervals low_to_top aligned points reason projection not_a_forecast band agree
        state window_ended parts anchor factors_used cones apex low_so_far high_so_far
        provisional_anchor chain_source), []},
    {"tops and flops", ["/movers", "/views/:view_id/movers"], :movers,
     ~w(price_return contribution highest lowest unanswered_entries), []},
    {"the widget catalogue and the starters", ["/widgets", "/dashboards/:id"], :widgets,
     ~w(widgets title_key sizes source routes function period periods param values ranges
        translated scope compact full_form groups grid max_items layout settings name subtitle),
     []}
  ]

  # What reads of one resource say alike in their own prose: a holding, an
  # action denied.
  @log_notes [
    "basis: Derived from the security's research log",
    "log_note: Entries are append-only: never updated, "
  ]
  @result_note ["basis_note: Invested, current value and result over "]
  @rules_note ["rules_note: A rule is a stored standard over a figur"]
  # How many were booked of each.
  @trade_counts ~w(buy_count sell_count)

  # Every other GET route of the API, walked over `every_read!/0`, each with
  # what it holds of the words above, as in @reads; a route without a row holds
  # none. The Brier score is the measure of the operator's own predictions, and
  # a merge's `action` what becomes of a position's buckets.
  @rest %{
    "/category-results" => @result_note,
    "/portfolios/:portfolio_id/category-results" => @result_note,
    "/views/:view_id/category-results" => @result_note,
    "/holdings/negative" => ["note: Positions whose derived holding quantity"],
    "/journal" => ["type: buy", "type: sell"],
    "/notes/unreviewed" => ["basis: Held securities (net quantity <> 0 acros"],
    "/policy_rules/:id" => @rules_note,
    "/portfolios/:portfolio_id/allocation" => ["activity_kinds: sell"],
    "/portfolios/:portfolio_id/policy_findings" => [
      "findings_note: A finding is a stored rule applied to a "
    ],
    "/portfolios/:portfolio_id/policy_rules" => @rules_note,
    "/portfolios/:portfolio_id/trading_activity" => @trade_counts,
    "/views/:view_id/trading_activity" => @trade_counts,
    "/trading_activity" => @trade_counts,
    "/portfolios/:portfolio_id/snapshots/:id/comparison" => [
      "costs_scope: the fees and taxes on the buys and sells",
      "method: buy_and_hold_vs_ttwror"
    ],
    "/predictions/calibration" => ["brier_score", "score"],
    "/securities/:id" => ["basis: Derived from the security's research log"],
    "/securities/:id/dossier" => @log_notes,
    "/securities/:id/merge_preview" => [
      "fifo_basis: fifo_realized: the realized gains the ap",
      "flow_basis: flow_changes: what collapsing the key-eq"
    ],
    "/securities/:security_id/notes" => @log_notes,
    "/securities_accounts/:id/merge_preview" => [
      "action",
      "flow_basis: flow_changes: what collapsing the key-eq"
    ],
    "/tax/statement_snapshots" => ["activity_kinds: sell"],
    "/tax/statement_snapshots/:id" => ["activity_kinds: sell"],
    "/tax/trim_budget" => ["activity_kinds: sell"],
    "/transactions" => ["type: buy", "type: sell"],
    "/transactions/:id" => ["type: buy"],
    "/transactions/cash_mismatch" => ["note: Stored buys and sells with an amount tha"],
    "/transactions/cross_currency_transfer" => [
      "remedy: Correct each one yourself: delete the tr"
    ],
    "/transactions/dated_ahead" => ["remedy: Correct a mistyped date yourself (PATCH "],
    "/transactions/rate_only" => ["remedy: Record the cash the broker settled as th"]
  }

  # What such a read is asked beside its path.
  @queries %{
    "/cash_accounts/:id/merge_preview" => "target_id=:other_cash_account_id",
    "/category-results" => "classification_id=:classification_id",
    "/news/stories" => "security_id=:security_id",
    "/news/unlabeled" => "prompt_version=v2",
    "/performance/benchmark" => "benchmark=rate:0.02",
    "/portfolios/:portfolio_id/allocation" =>
      "classification_id=:classification_id&tax_context=true",
    "/portfolios/:portfolio_id/category-results" => "classification_id=:classification_id",
    "/portfolios/:portfolio_id/performance/benchmark" => "benchmark=rate:0.02",
    "/securities/:id/merge_preview" => "target_id=:other_twin_id",
    "/securities/search" => "query=arbolia",
    "/securities_accounts/:id/merge_preview" => "target_id=:other_securities_account_id",
    "/tax/profiles" => "holder=Synthetic Reader",
    "/tax/trim_budget" => "holder=Synthetic Reader&tax_year=:tax_year",
    "/views/:view_id/category-results" => "classification_id=:classification_id",
    "/views/:view_id/performance/benchmark" => "benchmark=rate:0.02"
  }

  # The reads of bookings only an older version could store. They answer no row
  # here; api_v1_ledger_data_quality_test pins a row of each key by key.
  @rowless ~w(/splits/incomplete /transactions/cash_mismatch
              /transactions/cross_currency_transfer /transactions/rate_only)

  # {the source, its read, keys the walk must meet, the widgets drawn from it:
  # function, kind, size and a word each draws}
  @widgets [
    {"„Abstand zum Hoch“", DistanceToHigh,
     ~w(rows security_id name currency high high_date distance drawdown)a,
     [{:widget, "distance_to_high", "L", "Synthetic Heavy"}]},
    {"the risk lens", RiskLens, ~w(top_holdings hhi metrics severity band)a,
     [
       {:key_figures_widget, "key_figures", "row", ""},
       {:key_figures_widget, "key_figures", "M", ""},
       {:top_holdings_widget, "top_holdings", "row", "Synthetic Heavy"},
       {:concentration_widget, "concentration", "row", ""},
       {:concentration_widget, "concentration", "S", ""},
       {:asset_class_limits_widget, "asset_class_limits", "row", "Synthetic Heavy"}
     ]},
    {"„Eigene Regeln“", OwnRules, ~w(findings summary state)a,
     [{:widget, "own_rules", "row", "Synthetic Heavy"}]}
  ]

  # User story (ADR-0047 §7, identity I6):
  # As the maintainer holding the scope ladder,
  # I want the key set of every metric read checked by the build,
  # so that a figure, a decomposition, a ranking or a band stays what it is,
  # and a verdict cannot be added to it by anyone who did not read the record.
  #
  # Acceptance criteria:
  # - No key of a rendered payload contains signal, recommend, rating, score,
  #   action, alert, verdict or advice.
  # - No word of a key is buy, sell, hold or wait, and no text outside the
  #   computation basis holds a verdict word, but for what @reads registers.
  # - Each read is walked in every shape it answers: with figures and with the
  #   reason why one is missing, empty and filled, whatever its parameters add.
  for {read, routes, world, met, booked} <- @reads do
    test "#{read}: no key and no text carries a verdict" do
      payloads = payloads(unquote(world))

      assert payloads
             |> Enum.map(fn {path, _data} -> route(path) end)
             |> Enum.uniq()
             |> Enum.sort() ==
               Enum.sort(unquote(routes))

      walked = Enum.flat_map(payloads, fn {_path, data} -> keys(data) end)

      assert unquote(met) -- walked == [], "the walk misses keys"
      assert for({path, data} <- payloads, key <- offenders(data), do: {path, key}) == []

      said = for {_path, data} <- payloads, said <- said(data), uniq: true, do: said
      assert Enum.sort(said) == Enum.sort(unquote(booked))
    end
  end

  # User story:
  # As the maintainer who adds a read to the API,
  # I want it walked from the router, without anyone listing it here,
  # so that a verdict cannot reach the agent through the one read nobody
  # thought of.
  #
  # Acceptance criteria:
  # - Every GET route of /api/v1 that no case above walks answers over a world
  #   that gives it rows; no key and no text of the answer carries a verdict but
  #   for what @rest registers.
  test "every other read of the API: no key and no text carries a verdict" do
    rest = api_reads() -- Enum.flat_map(@reads, &elem(&1, 1))
    assert Enum.reject(Map.keys(@rest) ++ Map.keys(@queries) ++ @rowless, &(&1 in rest)) == []

    rows = every_read!()
    answers = for route <- rest, do: {route, route |> address(rows) |> answer()}

    misread =
      for {route, answer} <- answers,
          booked = Map.get(@rest, route, []),
          held = held(route, answer),
          Enum.sort(held) != Enum.sort(booked),
          do: "#{route}: #{inspect(held)}, registered #{inspect(booked)}"

    assert misread == [], Enum.join(misread, "\n")

    assert Enum.sort(for({route, answer} <- answers, rowless?(answer["data"]), do: route)) ==
             @rowless
  end

  # What an answer holds of the words above. The contract's change log tells in
  # prose what each read's fields are, so only its keys are walked.
  defp held("/contract", answer), do: offenders(answer)
  defp held(_route, answer), do: Enum.uniq(offenders(answer) ++ said(answer))

  defp rowless?(data) when is_list(data), do: data == []

  defp rowless?(data),
    do: Enum.any?(~w(rows entries events positions transactions), &(data[&1] == []))

  defp api_reads do
    for route <- Phoenix.Router.routes(PortfolixirWeb.Router),
        route.verb == :get,
        "/api/v1" <> read <- [route.path],
        uniq: true,
        do: read
  end

  # The route a path of the API is served by, without its /api/v1.
  defp route(path) do
    %{path: path} = URI.parse(path)
    "/api/v1" <> route = Phoenix.Router.route_info(PortfolixirWeb.Router, "GET", path, "").route
    route
  end

  # The path a route is asked at. `rows` holds a row's id by the name of the
  # path's segment, by the segment before a plain `:id`, or for one route alone.
  defp address(route, rows) do
    resource = Regex.run(~r"(\w+)/:id\b", route, capture: :all_but_first) || []
    own = rows[route] || rows[List.first(resource)]
    query = if query = @queries[route], do: "?" <> query, else: ""

    ("/api/v1" <> route <> query)
    |> String.replace(~r/:[a-z_]+/, fn
      ":id" -> to_string(own)
      name -> to_string(Map.fetch!(rows, name))
    end)
    |> URI.encode()
  end

  # A row for every read to answer with, by the name an address of @rest gives it.
  defp every_read! do
    owner = Actor.owner_ui()
    agent = Actor.api_token_rw("synthetic-reader")
    today = Clock.today()
    world = base_world()

    [held, other, merged, survivor, twin, other_twin] =
      for name <- ~w(Held Other Merged Merged Twin Twin),
          do: create_security!(name: "Synthetic Read #{name}", ticker: nil)

    for security <- [held, other], do: seed_series!(security, List.duplicate(100, 60), today)
    deposit!(world, "5000", Date.add(today, -50))
    buy = buy!(world, held, quantity: "10", fees: "5", date: Date.add(today, -50))
    sell!(world, held, quantity: "2", price: "110", date: Date.add(today, -20))
    buy!(world, other, quantity: "3", date: Date.add(today, -40))
    sell!(world, other, quantity: "5", date: Date.add(today, -10))
    book_cash!(world, "dividend", "12", Date.add(today, -5), security_id: held.id)
    deposit!(world, "10", Date.add(today, 5))
    merge_security!(merged, survivor)
    second = add_depot(world.portfolio, cash_name: "Second Cash", depot_name: "Second Depot")
    put_rate!("USD", ~D[2019-03-05], "1.13")

    tree = tree!("Synthetic Reads")
    category = category!(tree, "Synthetic Group")
    assign!(held, category)
    put_targets!(world, [{category, "0.5"}, {category, held, "0.4"}])

    rule =
      policy_rule!(world, "Synthetic read cap", %{
        subject_type: "security",
        security_id: held.id,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "hard"
      })

    {:ok, snapshot} =
      Snapshots.create_snapshot(owner, %{name: unique("Synthetic"), as_of: Date.add(today, -10)})

    {:ok, _profile} =
      Tax.create_profile(owner, %{holder: "Synthetic Reader", valid_from: ~D[2025-01-01]})

    # Of this year, whose statement the allocation reads.
    allowance_order!("Synthetic Reader", "Example Bank", today.year, "500.00")

    statement =
      statement!("Synthetic Reader", "Example Bank", today, %{
        allowance_granted: "500.00",
        allowance_used: "100.00"
      })

    {:ok, _note} =
      Knowledge.append_note(owner, %{
        security_id: held.id,
        author: :operator,
        kind: :thesis,
        body: "Synthetic thesis",
        source_quality: :unverified,
        as_of: today,
        valid_until: Date.add(today, 7),
        invalidation_condition: "Synthetic condition"
      })

    for {days, timing} <- [{7, "exact"}, {-7, "estimated"}] do
      {:ok, _event} =
        Events.create_event(owner, %{
          security_id: held.id,
          kind: "earnings",
          date: Date.add(today, days),
          timing: timing,
          source_quality: "primary"
        })
    end

    # The row itself: a create would hold the lock that counts the periods
    # (`Portfolixir.LockTable` row 31) for the whole walk.
    period = %SavedPeriod{name: unique("Synthetic"), from: ~D[2026-01-01]}
    under_actor!(fn -> Repo.insert!(period) end)

    {:ok, prediction} =
      Predictions.create_prediction(agent, %{
        "security_id" => held.id,
        "direction" => "outperform",
        "probability" => "0.60",
        "benchmark" => "rate:0.02",
        "resolves_on" => Date.to_iso8601(Date.add(today, 30)),
        "model" => "example-model-1"
      })

    story = story!(held)
    view = view_over!([world.depot, second.depot], [world.cash, second.cash])

    %{
      ":portfolio_id" => world.portfolio.id,
      ":view_id" => view.id,
      "views" => view.id,
      ":security_id" => held.id,
      "securities" => held.id,
      "/securities/:id/merge_preview" => twin.id,
      ":other_twin_id" => other_twin.id,
      ":classification_id" => tree.id,
      "buckets" => hd(Buckets.list_buckets()).id,
      "cash_accounts" => world.cash.id,
      ":other_cash_account_id" => second.cash.id,
      "securities_accounts" => world.depot.id,
      ":other_securities_account_id" => second.depot.id,
      "transactions" => buy.id,
      "policy_rules" => rule.id,
      "snapshots" => snapshot.id,
      "statement_snapshots" => statement.id,
      ":tax_year" => statement.tax_year,
      "predictions" => prediction.id,
      "stories" => story.id,
      "items" => Repo.get_by!(Item, cluster_id: story.id).id
    }
  end

  # A series with every window filled, and one of two closes: gap markers.
  defp payloads(:security_metrics) do
    rich = create_security!(name: "Synthetic Rich")
    thin = create_security!(name: "Synthetic Thin")
    seed_series!(rich, List.duplicate(100, 400), ~D[2026-09-19])
    seed_series!(thin, [100, 110], ~D[2026-09-19])

    for security <- [rich, thin],
        do: read("/api/v1/securities/#{security.id}/metrics?as_of=2026-09-19")
  end

  defp payloads(:risk) do
    today = Clock.today()
    rich = base_world()
    deposit!(rich, "5000", Date.add(today, -200))

    for {name, close} <- [
          {"Synthetic Alpha", &(100 + rem(&1, 7))},
          {"Synthetic Beta", &(100 - rem(&1, 5))}
        ] do
      security = create_security!(name: name)
      buy!(rich, security, quantity: "10", date: Date.add(today, -200))
      seed_series!(security, Enum.map(0..200, close), today)
    end

    [{_path, figures} | _empty] =
      payloads =
      for world <- [rich, base_world()], do: read("/api/v1/portfolios/#{world.portfolio.id}/risk")

    refute figures["metrics"]["volatility"]["90d"]["insufficient_data"]
    refute hd(figures["metrics"]["correlations"]["pairs"])["insufficient_data"]
    payloads
  end

  defp payloads(:trades) do
    world = base_world()
    long = create_security!(name: "Synthetic Longhold")
    short = create_security!(name: "Synthetic Quickturn")
    deposit!(world, "10000", ~D[2024-01-01])
    buy!(world, long, quantity: "10", date: ~D[2024-01-02])
    sell!(world, long, quantity: "10", price: "120", date: ~D[2025-06-30])
    buy!(world, short, quantity: "10", date: ~D[2025-03-01])
    sell!(world, short, quantity: "10", price: "90", date: ~D[2025-03-31])

    {_path, %{"trades" => trades}} = realized = read("/api/v1/realized_gains")
    assert Enum.any?(trades, &is_binary(&1["annualized_return"]))
    assert Enum.any?(trades, &is_binary(&1["annualized_return_reason"]))

    [
      realized
      | for(security <- [long, short], do: read("/api/v1/securities/#{security.id}/trades"))
    ]
  end

  # A sale whose spans ended, one whose spans still run, and a buy within
  # thirty days of the first (ADR-0057 §5).
  defp payloads(:hindsight) do
    world = base_world()
    sold = create_security!(name: "Synthetic Sold")
    bought = create_security!(name: "Synthetic Bought")
    seed_series!(sold, Enum.map(0..400, &(100 + rem(&1, 9))), ~D[2026-02-27])
    seed_series!(bought, Enum.map(0..400, &(50 + rem(&1, 7))), ~D[2026-02-27])
    sell!(world, sold, date: ~D[2025-02-03])
    sell!(world, sold, date: Date.add(Clock.today(), -2))
    buy!(world, bought, price: "50", date: ~D[2025-02-10])

    payloads =
      for query <- ["", "?benchmark=rate:0.02", "?include=reinvestment&benchmark=rate:0.02"],
          do: read("/api/v1/sales/hindsight" <> query)

    for {path, data} <- payloads do
      statuses = for row <- data["rows"], span <- row["spans"], uniq: true, do: span["status"]
      assert Enum.sort(statuses) == ["complete", "incomplete", "pending"], path
    end

    {_path, switched} = List.last(payloads)
    blocks = Enum.map(switched["rows"], & &1["reinvestment"]["status"])
    assert Enum.sort(blocks) == ["matched", "no_match"]
    payloads
  end

  # A gain, a loss, a holding without a price and a cash account without a
  # rate, over the year and over a window that holds nothing.
  defp payloads(:contribution) do
    world = base_world()
    gain = create_security!(name: "Synthetic Gainer")
    loss = create_security!(name: "Synthetic Loser")
    unpriced = create_security!(name: "Synthetic Unpriced")
    franc = %{world | cash: cash!(world.portfolio, "Synthetic Franc", "CHF")}
    deposit!(world, "5000", ~D[2025-01-02])
    deposit!(franc, "300", ~D[2025-02-03], currency: "CHF")
    buy!(world, gain, quantity: "10", date: ~D[2025-01-02])
    buy!(world, loss, quantity: "10", date: ~D[2025-01-02])
    sell!(world, loss, quantity: "10", price: "80", date: ~D[2025-06-02])
    deliver_untraded!(world, unpriced, "2", date: ~D[2025-03-03])
    seed_series!(gain, [100, 120], ~D[2025-12-31])
    view = view_over!([world.depot], [world.cash, franc.cash])

    portfolio = "/api/v1/portfolios/#{world.portfolio.id}/performance"
    across = "/api/v1/views/#{view.id}/performance"

    year =
      for path <- [
            "#{portfolio}/contribution?year=2025",
            "#{portfolio}/contribution?year=2025&view=#{view.id}",
            "#{across}/contribution?year=2025",
            "#{portfolio}?year=2025&calendar=true",
            "#{across}?year=2025&calendar=true",
            "/api/v1/performance/contribution?year=2025",
            "/api/v1/performance?year=2025&calendar=true"
          ],
          do: read(path)

    empty =
      for form <- [portfolio, across],
          do: read("#{form}/contribution?from=2001-01-01&to=2001-12-31")

    {_path, table} = hd(year)
    assert Enum.count(table["positions"]) == 3
    assert Enum.any?(table["positions"], &(&1["unvalued_reason"] == "no_price"))

    for {path, data} <- year, do: assert([_franc] = data["unvalued_cash_accounts"], path)
    for {path, data} <- empty, do: assert(data["positions"] == [], path)

    # Every basis says where an account without a rate is named (#1055).
    for {path, data} <- year ++ empty,
        do: assert(data["computation_basis"]["gaps"] =~ "unvalued_cash_accounts", path)

    year ++ empty
  end

  # Every level of one form, more holdings than bands so that the rest merges
  # into one, an empty window, and the read's two other forms.
  defp payloads(:bands) do
    world = base_world()
    deposit!(world, "5000", ~D[2025-01-02])

    for index <- 1..9 do
      security = create_security!(name: "Synthetic Band #{index}")
      buy!(world, security, price: "#{index * 10}", date: ~D[2025-01-02])
    end

    view = view_over!([world.depot], [])
    portfolio = "/api/v1/portfolios/#{world.portfolio.id}/performance/bands"

    [{_path, merged}, {_path2, empty} | _rest] =
      payloads =
      for path <- [
            "#{portfolio}?year=2025&level=security&sort=change",
            "#{portfolio}?from=2001-01-01&to=2001-12-31",
            "#{portfolio}?year=2025&level=total",
            "#{portfolio}?year=2025&level=category",
            "/api/v1/views/#{view.id}/performance/bands?year=2025&level=security",
            "/api/v1/performance/bands?year=2025&level=security"
          ],
          do: read(path)

    assert "other" in Enum.map(merged["bands"], & &1["key"])
    assert empty["bands"] == []
    payloads
  end

  # Every list, slim and full, against no benchmark and against one; each
  # answer holds an entry and one that has no answer.
  defp payloads(:crashes) do
    [index, stock, young] =
      for name <- ~w(Index Stock Young), do: create_security!(name: "Synthetic Crash #{name}")

    put_quotes!(index, [{~D[2020-02-19], "100"}, {~D[2020-03-23], "70"}])

    # A close at the recovery span's end, so the rebounders list holds an entry.
    put_quotes!(stock, [
      {~D[2020-02-19], "50"},
      {~D[2020-03-23], "40"},
      {~D[2020-06-23], "45"}
    ])

    put_quotes!(young, [{~D[2020-03-20], "50"}])

    {:ok, window} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic Crash",
        "start" => "2020-02-19",
        "trough" => "2020-03-23"
      })

    rankings = "/api/v1/crashes/m:#{window.id}/rankings?include_unanswered=true"

    Enum.flat_map([nil, index.id], fn benchmark ->
      {:ok, _setting} = Settings.set_crash_benchmark(Actor.owner_ui(), benchmark)

      lists =
        for list <- Rankings.lists(), projection <- ~w(slim full) do
          {path, data} = read = read("#{rankings}&list=#{list}&projection=#{projection}")
          assert [_entry | _rest] = data["entries"], path
          assert [_unanswered | _rest] = data["unanswered_entries"], path
          read
        end

      {path, data} = compared = read("/api/v1/crashes/comparison?include_manual=true")
      assert [%{"cells" => [_cell | _rest]} | _rows] = data["rows"], path
      [read("/api/v1/crashes?min_depth=dip"), compared | lists]
    end)
  end

  # A coin with cycles, both bands and their cones, its cycles aligned, and a
  # coin without a chain (ADR-0060 §8).
  defp payloads(:cycles) do
    coin = synthetic_cycle_coin!(name: "Synthetic Cycle")
    bare = create_security!(name: "Synthetic Bare", asset_class: "crypto")

    [{_path, cycles}, {_path2, aligned}, {_path3, without}] =
      payloads =
      for path <- ["#{coin.id}/cycles", "#{coin.id}/cycles?include=aligned", "#{bare.id}/cycles"],
          do: read("/api/v1/securities/" <> path)

    assert cycles["intervals"]["low_to_top"]["n"] > 0
    assert cycles["projection"]["next_low"]["agree"] != nil
    assert cycles["projection"]["next_top"]["band"] != nil
    assert [%{"points" => [_ | _]} | _] = aligned["aligned"]
    assert without["reason"] == "no_halving_chain"
    payloads
  end

  # Both forms over a day and over a year; movers_test.exs walks every window of
  # the read behind them.
  defp payloads(:movers) do
    today = Clock.today()
    world = base_world()
    deposit!(world, "5000", Date.add(today, -60))

    [rising, falling, _unpriced] =
      for name <- ~w(Rising Falling Unpriced) do
        security = create_security!(name: "Synthetic #{name}")
        buy!(world, security, quantity: "2", price: "500", date: Date.add(today, -30))
        security
      end

    for {security, step} <- [{rising, 2}, {falling, -1}],
        do: seed_series!(security, Enum.map(0..400, &(500 + step * &1)), today)

    view = view!("Synthetic movers", :all)

    for form <- ["/api/v1/views/#{view.id}/movers", "/api/v1/movers"], window <- ~w(day 1y) do
      {path, data} = read = read("#{form}?window=#{window}&include_unanswered=true")

      for side <- ~w(price_return contribution),
          half <- ~w(highest lowest),
          do: assert([_entry | _rest] = data[side][half], "#{path} #{side}")

      assert [_unanswered | _rest] = data["price_return"]["unanswered_entries"], path
      read
    end
  end

  # The catalogue and every starter, each item with its source (ADR-0062 §1).
  defp payloads(:widgets) do
    [
      read("/api/v1/widgets")
      | for(%{key: key} <- Dashboards.templates(), do: read("/api/v1/dashboards/template:#{key}"))
    ]
  end

  # User story (Sprint 32 S5 and W4; I57, I61; boards 02 ② and 05):
  # As the maintainer holding the scope ladder, where a distance to a high and
  # a risk stand closest to advice,
  # I want the widgets walked as a metric payload is — the keys of their read
  # and the words they draw, in English and German,
  # so that a distance, a breached rule or a band never reads as what to do.
  #
  # Acceptance criteria:
  # - No key of the read contains a forbidden word.
  # - No widget drawn from it holds a verdict word outside its ⓘ, whose method
  #   lines name what the widget does not say.
  for {source, module, met, drawn} <- @widgets do
    test "#{source}: no key and no drawn word carries a verdict" do
      held_and_capped!()
      read = unquote(module).read(nil)
      assert read.state == :ok
      assert unquote(met) -- keys(read) == [], "the walk misses keys"
      assert offenders(read) == []

      for {fun, kind, size, shown} <- unquote(Macro.escape(drawn)), locale <- ~w(en de) do
        text =
          words(Function.capture(unquote(module), fun, 1), locale,
            item: item(kind, size),
            card: read
          )

        assert text =~ shown, "#{kind} #{size}: #{text}"
        assert verdict_words(text) == [], "#{locale} #{kind} #{size}: #{text}"
      end
    end
  end

  test "the crash section embedded in a dashboard draws no verdict word" do
    for locale <- ~w(en de) do
      text =
        words(CrashSection, locale,
          id: "crashes",
          params: %{},
          view_id: nil,
          base_currency: "EUR",
          embedded: true
        )

      assert text =~ ~r/\w/
      assert verdict_words(text) == [], "#{locale}: #{text}"
    end
  end

  # The attack: a verdict as a key at any depth, as a text and as a drawn word.
  test "the walks name a verdict, and leave the basis' prose and the ⓘ out" do
    assert offenders(%{"rows" => [%{"basis" => %{"buy_signal" => 1}}]}) == ["buy_signal"]

    assert said(%{
             "hold" => true,
             "sma" => [%{"buy_zone" => false, "stance" => "Hold", "trend" => ["up", "buy"]}],
             "holding_period_days" => 3,
             "computation_basis" => %{"gaps" => "a trade's buy date without a close"}
           }) == ["hold", "buy_zone", "stance: Hold", "trend: buy"]

    assert verdict_words("Eine Kaufchance") == ["kauf", "chance"]

    draw = fn assigns ->
      ~H"""
      <p>Jetzt Verkaufen</p>
      <p data-role="section-info">Kein Signal</p>
      """
    end

    assert draw |> words("de", []) |> verdict_words() == ["kauf", "verkauf"]
  end

  # The data a path answers with; what stands beside it holds no such word.
  defp read(path) do
    {data, beside} = path |> answer() |> Map.pop!("data")
    assert offenders(beside) ++ said(beside) == [], path
    {path, data}
  end

  defp answer(path), do: api_conn() |> get(path) |> json_response(200)

  defp keys(%{} = map) when not is_struct(map),
    do: Map.keys(map) ++ Enum.flat_map(map, fn {_key, value} -> keys(value) end)

  defp keys(list) when is_list(list), do: Enum.flat_map(list, &keys/1)
  defp keys(_value), do: []

  defp offenders(data) do
    data
    |> keys()
    |> Enum.uniq()
    |> Enum.filter(&(&1 |> without_transaction() |> String.contains?(@forbidden)))
  end

  # A transaction is no action.
  defp without_transaction(key),
    do: key |> to_string() |> String.downcase() |> String.replace("transaction", "")

  # Each key that has a verb of advice for a word, and, under its key, each text
  # with a verdict word or that is such a verb, the computation basis left out.
  defp said(%{} = map) do
    Enum.flat_map(map, fn
      {"computation_basis", _basis} -> []
      {key, value} -> if(advises?(key), do: [key], else: []) ++ said(key, value)
    end)
  end

  # A transaction is no action.
  defp said(key, text) when is_binary(text) do
    if advises?(text) or text |> String.replace("transaction", "") |> verdict_words() != [],
      do: ["#{key}: #{String.slice(text, 0, 40)}"],
      else: []
  end

  defp said(key, list) when is_list(list), do: Enum.flat_map(list, &said(key, &1))
  defp said(_key, %{} = map), do: said(map)
  defp said(_key, _value), do: []

  defp advises?(text),
    do: text |> String.downcase() |> String.split("_") |> Enum.any?(&(&1 in @advice_verbs))

  defp verdict_words(text) do
    folded = String.downcase(text)
    Enum.filter(@verdict_words, &String.contains?(folded, &1))
  end

  # The words a widget draws, its ⓘ left out.
  defp words(widget, locale, assigns) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      widget
      |> render_component(assigns)
      |> Floki.parse_document!()
      |> Floki.filter_out("[data-role='section-info']")
      |> Floki.text(sep: " ")
    end)
  end

  defp item(kind, size) do
    [%{"kind" => kind, "size" => size, "col" => 1, "row" => 1}]
    |> Widget.items(nil, [])
    |> hd()
    |> Widget.with_period("1y", true)
  end

  # Two holdings, the heavier past the cap of a rule of its own.
  defp held_and_capped! do
    today = Clock.today()
    bought = Date.add(today, -399)
    world = base_world()
    heavy = create_security!(name: "Synthetic Heavy")
    light = create_security!(name: "Synthetic Light")
    deposit!(world, "20000", bought)
    buy!(world, heavy, quantity: "100", date: bought)
    buy!(world, light, quantity: "10", price: "40", date: bought)
    seed_series!(heavy, Enum.map(1..400, &(100 + rem(&1, 13))), today)
    seed_series!(light, Enum.map(1..400, &(40 + rem(&1, 7))), today)

    policy_rule!(
      world,
      "Heavy cap",
      %{
        subject_type: "security",
        security_id: heavy.id,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "hard"
      },
      today: today
    )
  end

  # One close a day, the last on `last`.
  defp seed_series!(security, closes, last) do
    first = Date.add(last, 1 - length(closes))
    put_quotes!(security, Enum.with_index(closes, &{Date.add(first, &2), to_string(&1)}))
  end
end
