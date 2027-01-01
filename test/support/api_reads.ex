defmodule PortfolixirWeb.ApiReads do
  @moduledoc """
  Every read of the API as a walk asks it: the GET routes from the router, the
  path each is asked at, a world with a row for every one of them, and the
  worlds in which the metric reads answer every shape they have. What a walk
  holds them to stands with the walk.
  """
  import ExUnit.Assertions
  import Phoenix.ConnTest, only: [get: 2, json_response: 2]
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

  @endpoint PortfolixirWeb.Endpoint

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
    "/tax/profiles" => "holder=:holder",
    "/tax/trim_budget" => "holder=:holder&tax_year=:tax_year",
    "/views/:view_id/category-results" => "classification_id=:classification_id",
    "/views/:view_id/performance/benchmark" => "benchmark=rate:0.02"
  }

  @doc "Every GET route of the API, without its /api/v1."
  @spec routes() :: [String.t()]
  def routes do
    for route <- Phoenix.Router.routes(PortfolixirWeb.Router),
        route.verb == :get,
        "/api/v1" <> read <- [route.path],
        uniq: true,
        do: read
  end

  @doc "The route a path of the API is served by, without its /api/v1."
  @spec route(String.t()) :: String.t()
  def route(path) do
    %{path: path} = URI.parse(path)
    "/api/v1" <> route = Phoenix.Router.route_info(PortfolixirWeb.Router, "GET", path, "").route
    route
  end

  @doc """
  The path a route is asked at, with a further `query` if one is given. `rows`
  holds a row's id by the name of the path's segment, by the segment before a
  plain `:id`, or for one route alone.
  """
  @spec address(String.t(), map(), String.t() | nil) :: String.t()
  def address(route, rows, query \\ nil) do
    resource = Regex.run(~r"(\w+)/:id\b", route, capture: :all_but_first) || []
    own = rows[route] || rows[List.first(resource)]
    asked = [@queries[route], query] |> Enum.reject(&is_nil/1) |> Enum.join("&")

    ("/api/v1" <> route <> if(asked == "", do: "", else: "?" <> asked))
    |> String.replace(~r/:[a-z_]+/, fn
      ":id" -> to_string(own)
      name -> to_string(Map.fetch!(rows, name))
    end)
    |> URI.encode()
  end

  @doc """
  A world with a row for every read to answer with, by the name `address/2`
  takes it. A second one in the same test differs by its `:currency` (default
  `"EUR"`), its `:close`s (100), the `:days` since its first booking (50) and
  the `:holder` of its tax statement.
  """
  @spec every_read!(keyword()) :: map()
  def every_read!(opts \\ []) do
    owner = Actor.owner_ui()
    agent = Actor.api_token_rw("synthetic-reader")
    today = Clock.today()
    currency = Keyword.get(opts, :currency, "EUR")
    close = Keyword.get(opts, :close, 100)
    opened = Date.add(today, -Keyword.get(opts, :days, 50))
    holder = Keyword.get(opts, :holder, "Synthetic Reader")
    paid = [price: to_string(close), currency: currency]
    world = base_world(currency: currency)

    [held, other, merged, survivor, twin, other_twin] =
      for name <- ~w(Held Other Merged Merged Twin Twin),
          do: create_security!(name: "Synthetic Read #{name}", ticker: nil, currency: currency)

    for security <- [held, other], do: seed_series!(security, List.duplicate(close, 60), today)
    deposit!(world, "5000", opened, currency: currency)
    buy = buy!(world, held, paid ++ [quantity: "10", fees: "5", date: opened])

    sell!(world, held,
      price: "110",
      currency: currency,
      quantity: "2",
      date: Date.add(today, -20)
    )

    buy!(world, other, paid ++ [quantity: "3", date: Date.add(today, -40)])
    sell!(world, other, paid ++ [quantity: "5", date: Date.add(today, -10)])

    book_cash!(world, "dividend", "12", Date.add(today, -5),
      security_id: held.id,
      currency_code: currency
    )

    deposit!(world, "10", Date.add(today, 5), currency: currency)
    merge_security!(merged, survivor)

    second =
      add_depot(world.portfolio,
        cash_name: "Second Cash",
        depot_name: "Second Depot",
        currency: currency
      )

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
      Tax.create_profile(owner, %{holder: holder, valid_from: ~D[2025-01-01]})

    # Of this year, whose statement the allocation reads.
    allowance_order!(holder, "Example Bank", today.year, "500.00")

    statement =
      statement!(holder, "Example Bank", today, %{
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
      ":holder" => holder,
      "predictions" => prediction.id,
      "stories" => story.id,
      "items" => Repo.get_by!(Item, cluster_id: story.id).id
    }
  end

  @doc "The whole answer a path gives."
  @spec answer(String.t()) :: map()
  def answer(path), do: api_conn() |> get(path) |> json_response(200)

  @doc "The routes `address/2` asks with a query."
  @spec asked() :: [String.t()]
  def asked, do: Map.keys(@queries)

  @doc """
  A metric read in every shape it answers, over a world of its own: each path
  with its `data`.
  """
  @spec payloads(atom()) :: [{String.t(), map()}]
  # A series with every window filled, and one of two closes: gap markers.
  def payloads(:security_metrics) do
    rich = create_security!(name: "Synthetic Rich")
    thin = create_security!(name: "Synthetic Thin")
    seed_series!(rich, List.duplicate(100, 400), ~D[2026-09-19])
    seed_series!(thin, [100, 110], ~D[2026-09-19])

    for security <- [rich, thin],
        do: read("/api/v1/securities/#{security.id}/metrics?as_of=2026-09-19")
  end

  def payloads(:risk) do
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

  def payloads(:trades) do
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
  def payloads(:hindsight) do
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
  def payloads(:contribution) do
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
  def payloads(:bands) do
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
  def payloads(:crashes) do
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
  def payloads(:cycles) do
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
  def payloads(:movers) do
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
  def payloads(:widgets) do
    [
      read("/api/v1/widgets")
      | for(%{key: key} <- Dashboards.templates(), do: read("/api/v1/dashboards/template:#{key}"))
    ]
  end

  # What a path answers under `data`; a metric read answers nothing beside it.
  defp read(path) do
    assert %{"data" => data} = answer = answer(path)
    assert map_size(answer) == 1, path
    {path, data}
  end

  @doc "One close a day, the last on `last`."
  def seed_series!(security, closes, last) do
    first = Date.add(last, 1 - length(closes))
    put_quotes!(security, Enum.with_index(closes, &{Date.add(first, &2), to_string(&1)}))
  end
end
