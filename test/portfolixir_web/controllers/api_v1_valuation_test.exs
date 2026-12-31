defmodule PortfolixirWeb.ApiV1ValuationTest do
  # The valuation of a portfolio, of a view and of everything over the API: its
  # figures as text, what it counted and what it left out. The arithmetic is
  # held by valuation_test.exs and view_valuation_test.exs of
  # test/portfolixir/portfolios, the read without position rows by
  # api_v1_read_ergonomics_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      cash!: 2,
      cash!: 3,
      create_security!: 1,
      deliver_untraded!: 3,
      deposit!: 3,
      put_quote!: 3,
      view!: 2,
      view_over!: 2
    ]

  import Portfolixir.MergeWorlds, only: [stated_balance!: 3]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Clock

  # User story (#406, FR-13):
  # As an API client (and the LLM behind it),
  # I want a live portfolio valuation that says what it counted, what the cash
  # holds and why a position has no value,
  # so that I read the current weights and the same honest states the UI shows.
  #
  # Acceptance criteria:
  # - The totals, the values and the weights are decimal strings.
  # - The answer names its read date, its base currency and, in
  #   valuation_note, how it converts and how it says what is unvalued.
  # - A position without any price is unvalued as "no_price", one whose price
  #   has no rate into the base as "missing_fx", with its native price.
  # - A price names its source and its day (ADR-0010).
  # - The cash is counted per account, as the accounts read states it.
  # - The total with cash is the end value the performance read states today.
  # - An unknown portfolio is the normal 404.
  test "a portfolio's valuation states values, weights, cash and why a position has none" do
    world = base_world()
    deposit!(world, "1000", ~D[2026-01-01])

    priced = create_security!(name: "Synthetic ETF", ticker: "SYN")
    buy!(world, priced, quantity: "4", price: "10")
    put_quote!(priced, ~D[2026-06-01], "25")

    dollar = create_security!(name: "US Co.", ticker: "USCO", currency: "USD")
    put_quote!(dollar, ~D[2026-06-01], "120")
    dark = create_security!(name: "Dark Co.", ticker: "DARK")
    for security <- [dollar, dark], do: deliver_untraded!(world, security, "5")

    valuation = api_data("/api/v1/portfolios/#{world.portfolio.id}/valuation")
    today = Date.to_iso8601(Date.utc_today())
    cash_id = world.cash.id

    assert %{
             "as_of" => ^today,
             "base_currency" => "EUR",
             "total_value" => "100",
             "unvalued_count" => 2,
             "total_cash" => "960",
             "cash_balances" => [
               %{"cash_account_id" => ^cash_id, "balance" => "960", "valued" => true}
             ]
           } = valuation

    for part <- [
          "base_currency",
          "EUR hub",
          "Price: the newest close or booked price of any portfolio (ADR-0010)",
          "price_source",
          "valued",
          "unvalued_reason"
        ],
        do: assert(valuation["valuation_note"] =~ part, part)

    positions = Map.new(valuation["positions"], &{&1["security_id"], &1})
    assert map_size(positions) == 3

    assert %{
             "market_value" => "100",
             "weight" => "1",
             "valued" => true,
             "unvalued_reason" => nil,
             "price_source" => "quote",
             "price_date" => "2026-06-01"
           } = positions[priced.id]

    assert %{
             "valued" => false,
             "unvalued_reason" => "missing_fx",
             "latest_price" => "120",
             "price_currency" => "USD"
           } = positions[dollar.id]

    assert %{"valued" => false, "unvalued_reason" => "no_price", "latest_price" => nil} =
             positions[dark.id]

    performance = api_data("/api/v1/portfolios/#{world.portfolio.id}/performance")
    assert {valuation["total_with_cash"], performance["end_value"]} == {"1060", "1060"}

    # 1,000 paid in less the 40 of the buy.
    assert [%{"id" => ^cash_id, "balance" => "960"}] = api_data("/api/v1/cash_accounts")

    assert api_conn() |> get("/api/v1/portfolios/999999/valuation") |> json_response(404) ==
             %{"errors" => %{"detail" => "not found"}}
  end

  # User story (#779, #610 and #798; ADR-0010, amendment of 2026-06-10):
  # As the operating agent reading a valuation,
  # I want each position's price_date and price_source, the counts of
  # stale-quoted and of trade-priced positions and the newest quote's date in
  # the payload, on the portfolio, the view and the total alike, and each
  # price's date and source on the by-security read,
  # so that "the total is current" is something I can check rather than
  # assume.
  #
  # Acceptance criteria:
  # - A position valued at its own last trade says so and is counted, apart
  #   from the stale-quoted ones.
  # - The valuation_note names the fields a stale price shows in.
  test "the valuation reads carry the date and the source of their prices" do
    world = base_world()
    today = Clock.today()
    stale_day = Date.add(today, -(DataQuality.stale_days() + 5))
    trade_day = Date.add(today, -50)

    [stale, unquoted, unquoted_too] =
      for name <- ["Stale", "Unquoted", "Unquoted Too"],
          do: create_security!(name: "#{name} Co", ticker: nil)

    deposit!(world, "1000", Date.add(today, -100))

    for security <- [stale, unquoted, unquoted_too],
        do: buy!(world, security, quantity: "1", price: "10", date: trade_day)

    put_quote!(stale, stale_day, "9")

    quoted_on = Date.to_iso8601(stale_day)
    traded = {"trade", Date.to_iso8601(trade_day)}
    prices = %{stale.id => {"quote", quoted_on}, unquoted.id => traded, unquoted_too.id => traded}

    for path <- [
          "/api/v1/portfolios/#{world.portfolio.id}/valuation",
          "/api/v1/views/#{view!("Everything", :all).id}/valuation",
          "/api/v1/valuation"
        ] do
      assert %{
               "stale_priced_count" => 1,
               "trade_priced_count" => 2,
               "newest_quote_date" => ^quoted_on,
               "positions" => positions,
               "valuation_note" => note
             } = api_data(path),
             path

      assert {path, prices(positions)} == {path, prices}

      for field <- ~w(price_date stale_priced_count newest_quote_date),
          do: assert(note =~ field, "#{path}: #{field}")
    end

    assert prices(api_data("/api/v1/holdings/by_security")["holdings"]) == prices
  end

  defp prices(rows),
    do: Map.new(rows, &{&1["security_id"], {&1["price_source"], &1["price_date"]}})

  # Alpha holds 100 in shares and 200 in cash, Beta 50 and 400, and a further
  # account of Alpha's 50 in cash.
  defp two_portfolios! do
    alpha = base_world(name: "Alpha")
    beta = base_world(name: "Beta")
    apart = %{alpha | cash: cash!(alpha.portfolio, "Set Apart")}
    security = create_security!(name: "World Co.")
    put_quote!(security, ~D[2026-06-01], "10")

    deposit!(alpha, "300", ~D[2026-01-01])
    buy!(alpha, security, quantity: "10", price: "10")
    deposit!(beta, "500", ~D[2026-01-01])
    buy!(beta, security, quantity: "5", price: "20")
    deposit!(apart, "50", ~D[2026-01-01])

    %{alpha: alpha, beta: beta, apart: apart}
  end

  # What a valuation holds: each position by its depot, each account's balance.
  defp positions(valuation),
    do: Map.new(valuation["positions"], &{&1["securities_account_id"], &1["market_value"]})

  defp balances(valuation),
    do: Map.new(valuation["cash_balances"], &{&1["cash_account_id"], &1["balance"]})

  # User story (ADR-0024):
  # As an API client (and the LLM I connect over MCP),
  # I want a view's total wealth across all portfolios from one endpoint,
  # so that views are the trustworthy aggregation scope without client-side
  # summing over portfolios.
  #
  # Acceptance criteria:
  # - The answer counts the view's accounts over every portfolio, one in two of
  #   its buckets once, and no account outside it; decimals are strings.
  # - It names those in two buckets under `overlap`, for a badge, and echoes
  #   the view.
  # - An unknown view is a 404, and so is an id that is none.
  test "a view's valuation counts each of its accounts once, over every portfolio" do
    %{alpha: alpha, beta: beta} = two_portfolios!()
    [mine, household] = for name <- ["Mine", "Household"], do: bucket!(name)

    for {world, buckets} <- [{alpha, [mine.id, household.id]}, {beta, [household.id]}] do
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, buckets)
      :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), world.cash, buckets)
    end

    view = view!("Both", [mine, household])
    valuation = api_data("/api/v1/views/#{view.id}/valuation")
    today = Date.to_iso8601(Date.utc_today())

    assert %{
             "as_of" => ^today,
             "base_currency" => "EUR",
             "total_value" => "150",
             "total_cash" => "600",
             "total_with_cash" => "750",
             "matches_no_accounts" => false
           } = valuation

    assert positions(valuation) == %{alpha.depot.id => "100", beta.depot.id => "50"}
    assert balances(valuation) == %{alpha.cash.id => "200", beta.cash.id => "400"}

    assert valuation["overlap"] == %{
             "overlapping" => true,
             "securities_account_ids" => [alpha.depot.id],
             "cash_account_ids" => [alpha.cash.id]
           }

    assert {valuation["view_id"], valuation["view"]} ==
             {view.id, %{"id" => view.id, "name" => view.name}}

    assert valuation["valuation_note"] =~
             "each account matching the view counts exactly once, however many included buckets"

    for id <- [view.id + 1_000_000, "abc"] do
      assert api_conn() |> get("/api/v1/views/#{id}/valuation") |> json_response(404) ==
               %{"errors" => %{"detail" => "not found"}}
    end
  end

  # User story (#1007; Sprint 18 plan D-5):
  # As the agent meeting a fresh instance,
  # I want the total across every portfolio in one read,
  # so that my first answer does not need a structural write (a catch-all
  # view) or a client-side sum of portfolios.
  #
  # Acceptance criteria:
  # - GET /api/v1/valuation answers every account of every portfolio, each
  #   counted once, in EUR, without any view existing.
  # - It has the view valuation's shape with view_id null and no view echo,
  #   financial decimals as strings, and a valuation_note naming the scope.
  # - The note claims the dashboard's figure only under the conditions that
  #   make it true (PR beta review): the dashboard values its card in the
  #   first portfolio's base currency and follows the default view, while
  #   this read is always EUR over every account.
  # - A view that narrows nothing answers the same figures.
  test "the valuation without a view is the total across every portfolio" do
    %{alpha: alpha, beta: beta, apart: apart} = two_portfolios!()
    assert Buckets.list_views() == []

    total = api_data("/api/v1/valuation")
    today = Date.to_iso8601(Date.utc_today())

    assert %{
             "as_of" => ^today,
             "base_currency" => "EUR",
             "view_id" => nil,
             "total_value" => "150",
             "total_cash" => "650",
             "counting_cash" => "650",
             "total_with_cash" => "800",
             "cash_quote" => "0.8125",
             "matches_no_accounts" => false
           } = total

    refute Map.has_key?(total, "view")
    assert positions(total) == %{alpha.depot.id => "100", beta.depot.id => "50"}

    assert balances(total) ==
             %{alpha.cash.id => "200", apart.cash.id => "50", beta.cash.id => "400"}

    for sentence <- [
          "across ALL portfolios and every account, each counted once, with no view",
          "It equals the dashboard's total when the first portfolio's base currency " <>
            "is EUR and no default view is set."
        ],
        do: assert(total["valuation_note"] =~ sentence)

    scope = ~w(view view_id valuation_note)
    everything = api_data("/api/v1/views/#{view!("Everything", :all).id}/valuation")
    assert Map.drop(everything, scope) == Map.drop(total, scope)
  end

  # User story (ADR-0062, amendment of 2026-12-31, points 2 and 6):
  # As the agent asked what the wealth consists of,
  # I want the value and the share of each asset class and of the cash in the
  # valuation I read anyway,
  # so that I quote the composition the operator's dashboard draws and sum no
  # positions myself.
  #
  # Acceptance criteria:
  # - A view and everything answer by_asset_class: the classes, the largest
  #   first, with their value, their share of total_with_cash and their number
  #   of positions, then the cash, then the positions no part holds; decimals
  #   are strings, a class nobody gave is null.
  # - It is there without the position rows too.
  # - Its computation_basis says what a share is a part of and what no part
  #   holds.
  test "a view's and everything's valuation say what the total consists of" do
    world = base_world()
    deposit!(world, "1000", ~D[2026-01-01])
    coin = create_security!(name: "Synthetic Coin", ticker: nil, asset_class: "crypto")
    fund = create_security!(name: "Synthetic Fund", ticker: nil, asset_class: "fund")
    unnamed = create_security!(name: "Part 98", ticker: nil, asset_class: nil)
    dark = create_security!(name: "Part 99", ticker: nil, asset_class: "fund")

    buy!(world, coin, quantity: "1", price: "100")
    buy!(world, fund, quantity: "2", price: "250")
    buy!(world, unnamed, quantity: "1", price: "50")
    deliver_untraded!(world, dark, "5")

    for path <- ["/api/v1/valuation", "/api/v1/views/#{view!("Everything", :all).id}/valuation"],
        query <- ["", "?include_positions=false"] do
      form = path <> query
      {basis, parts} = Map.pop(api_data(form)["by_asset_class"], "computation_basis")

      assert {form, parts} ==
               {form,
                %{
                  "classes" => [
                    %{
                      "asset_class" => "fund",
                      "value" => "500",
                      "share" => "0.5",
                      "position_count" => 1
                    },
                    %{
                      "asset_class" => "crypto",
                      "value" => "100",
                      "share" => "0.1",
                      "position_count" => 1
                    },
                    %{
                      "asset_class" => nil,
                      "value" => "50",
                      "share" => "0.05",
                      "position_count" => 1
                    }
                  ],
                  "cash" => %{"value" => "350", "share" => "0.35"},
                  "unvalued_position_count" => 1
                }}

      assert basis["share"] =~ "value / total_with_cash"
      assert Enum.any?(basis["gaps"], &(&1 =~ "unvalued_position_count counts such securities"))
    end
  end

  # User story (ADR-0003):
  # As the agent quoting what the positions are worth,
  # I want a total that is their sum, no digit rounded away,
  # so that it is the figure anyone gets who adds the positions up.
  #
  # Acceptance criteria:
  # - 3 at 10.1234 and 1 at 0.0011 are worth 30.3713 in every form.
  test "a total keeps every digit of its positions, in every form" do
    world = base_world()

    for {name, shares, close} <- [{"Fine Co.", "3", "10.1234"}, {"Penny Co.", "1", "0.0011"}] do
      security = create_security!(name: name)
      deliver_untraded!(world, security, shares)
      put_quote!(security, ~D[2026-06-01], close)
    end

    for path <- [
          "/api/v1/portfolios/#{world.portfolio.id}/valuation",
          "/api/v1/views/#{view!("Everything", :all).id}/valuation",
          "/api/v1/valuation"
        ] do
      data = api_data(path)
      values = data["positions"] |> Enum.map(& &1["market_value"]) |> Enum.sort()

      assert {path, values, data["total_value"], data["total_with_cash"]} ==
               {path, ["0.0011", "30.3702"], "30.3713", "30.3713"}
    end
  end

  # User story (#1081, D-3, the agent's half):
  # As the agent reading the routine total with include_positions=false,
  # I want the valuation to say that unvalued cash is not in total_cash, and
  # how many accounts hold it,
  # so that the roll-up read does not hide the gap the Overview now names.
  #
  # Acceptance criteria:
  # - Every form, of a portfolio, of a view and of everything, carries
  #   unvalued_cash_count: the cash accounts in its scope with valued: false
  #   and a non-zero balance, with and without include_positions.
  # - An empty account with no rate is listed with valued: false and not
  #   counted.
  # - total_cash and total_with_cash hold no such account; each form's
  #   valuation_note states the rule.
  # - A view without such an account counts none.
  test "every form counts the cash it could not value and says it is not in the total" do
    world = base_world()
    security = create_security!(name: "World Co.")
    put_quote!(security, ~D[2026-06-01], "10")
    deposit!(world, "300", ~D[2026-01-01])
    buy!(world, security, quantity: "10", price: "10")

    # No rate from the dollar into the euro is stored.
    [settlement, broker, _empty] =
      for name <- ["Settlement", "Broker", "Empty"], do: cash!(world.portfolio, name, "USD")

    stated_balance!(settlement, "1850", ~D[2026-01-05])
    stated_balance!(broker, "60", ~D[2026-01-05])

    everything = view!("Everything", :all)
    in_euros = view_over!([world.depot], [world.cash])
    dollars = [{"Broker", "60"}, {"Empty", "0"}, {"Settlement", "1850"}]

    for {path, count, unvalued} <- [
          {"/api/v1/portfolios/#{world.portfolio.id}/valuation", 2, dollars},
          {"/api/v1/views/#{everything.id}/valuation", 2, dollars},
          {"/api/v1/valuation", 2, dollars},
          {"/api/v1/views/#{in_euros.id}/valuation", 0, []}
        ],
        query <- ["", "?include_positions=false"] do
      form = path <> query
      valuation = api_data(form)

      assert {form, valuation["unvalued_cash_count"]} == {form, count}

      left_out =
        for balance <- valuation["cash_balances"],
            not balance["valued"],
            do: {balance["name"], balance["balance"]}

      assert {form, Enum.sort(left_out)} == {form, unvalued}

      # 300 paid in less the 100 of the buy, and the shares worth 100.
      assert {valuation["total_cash"], valuation["total_with_cash"]} == {"200", "300"}, form

      for sentence <- [
            "is left out of total_cash and total_with_cash",
            "unvalued_cash_count counts such accounts in scope that hold a non-zero balance",
            "lists each with valued: false"
          ],
          do: assert(valuation["valuation_note"] =~ sentence, form)
    end
  end
end
