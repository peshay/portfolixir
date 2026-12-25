defmodule PortfolixirWeb.ApiV1TradeReturnsTest do
  # A security's trades and the realized gains over the API,
  # GET /api/v1/securities/:security_id/trades and GET /api/v1/realized_gains:
  # each closed trade and open lot as the answers write it, and the rules they
  # state. The matching and the arithmetic are held by trade_matcher_test.exs,
  # trade_return_test.exs, closed_trade_currency_test.exs,
  # zero_cost_basis_test.exs and open_lots_trade_price_test.exs of
  # test/portfolixir/ledger and by realized_gains_test.exs of
  # test/portfolixir/portfolios.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      put_quote!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1]

  # An import books a trade in its euro account's currency; the legs state its
  # worth in dollars.
  @legs [security_amount: "1000", settlement_amount: "800", settlement_fx_rate: "0.8"]

  defp trades(security), do: api_data("/api/v1/securities/#{security.id}/trades")
  defp share!(name, currency), do: create_security!(name: name, ticker: nil, currency: currency)

  # User story (#984, #1108, #1142, #1198, #1310; ADR-0015, ADR-0034 §2):
  # As the operating LLM agent asked whether a trade was worth it,
  # I want each closed trade's costs, result and annual return, or why it has
  # none, the same on the security's trades and on the realized gains,
  # so that every figure I quote adds up, and none is a guess.
  #
  # Acceptance criteria:
  # - Basis and proceeds count the buy's and the sell's fees and taxes, the
  #   buy's by the share sold: 5 of 20 bought at 49 with 20 of costs.
  # - 1005 made 1495 in 545 days: (1495 / 1005)^(365 / 545) - 1 a year; held
  #   under 365 days a trade has no annual return, with the reason.
  # - Shares that cost nothing have a gain and no percentage.
  # - A lot an import booked in euros and sold in dollars is in dollars, its
  #   fees at its own rate; its result in euros is the cash it moved, a path
  #   that needs no stored rate.
  # - A lot without a leg in the sale's currency leaves every figure it enters
  #   null, named with its reason; the realized gains name the security apart,
  #   in no total.
  test "both reads state a closed trade's figures, or why it has none" do
    world = base_world()

    long = share!("Longhold Industries", "EUR")
    buy!(world, long, quantity: "10", price: "100", fees: "5", date: ~D[2024-01-02])
    sell!(world, long, quantity: "10", price: "150", fees: "5", date: ~D[2025-06-30])

    part = share!("Wrenfield Gardens AG", "EUR")
    costs = [fees: "16", taxes: "4"]
    buy!(world, part, [quantity: "20", price: "49", date: ~D[2025-03-01]] ++ costs)
    costs = [fees: "8", taxes: "2"]
    sell!(world, part, [quantity: "5", price: "47", date: ~D[2025-03-31]] ++ costs)

    free = share!("Larkspur Rail AG", "EUR")
    buy!(world, free, quantity: "12", price: "0", date: ~D[2025-03-03])
    sell!(world, free, quantity: "8", price: "41.25", date: ~D[2025-03-13])

    [imported, legless] = for name <- ["Arbolia Inc.", "Harborline Inc."], do: share!(name, "USD")
    booked = [quantity: "10", price: "80", fees: "5", taxes: "1", gross_amount: "806"]
    account_trade!(world, "buy", imported, ~D[2025-04-01], booked ++ @legs)
    account_trade!(world, "buy", legless, ~D[2025-04-01], booked)

    for security <- [imported, legless] do
      cross_trade!(world, security,
        type: "sell",
        quantity: "10",
        price: "120",
        settled: "960",
        fees: "3",
        gross: "957",
        date: ~D[2025-05-02]
      )
    end

    available = %{"unavailable_reason" => nil, "lots_missing_leg" => []}

    under_a_year = %{
      "annualized_return" => nil,
      "annualized_return_reason" => "holding_period_under_365_days"
    }

    sold_in_dollars = %{
      "open_date" => "2025-04-01",
      "close_date" => "2025-05-02",
      "quantity" => "10",
      "avg_sell_price" => "120",
      "sell_fees" => "3.75",
      "sell_taxes" => "0",
      "proceeds" => "1196.25",
      "holding_period_days" => 31,
      "currency_code" => "USD"
    }

    # Each security's closed trade, and its result in euros with its source.
    rows = [
      {long,
       Map.merge(available, %{
         "open_date" => "2024-01-02",
         "close_date" => "2025-06-30",
         "quantity" => "10",
         "avg_buy_price" => "100",
         "avg_sell_price" => "150",
         "buy_fees" => "5",
         "buy_taxes" => "0",
         "sell_fees" => "5",
         "sell_taxes" => "0",
         "basis" => "1005",
         "proceeds" => "1495",
         "realized_pnl_abs" => "490",
         # 490 / 1005.
         "realized_pnl_pct" => "0.4875621890547263681592039800995025",
         "holding_period_days" => 545,
         "currency_code" => "EUR",
         "annualized_return" => "0.304701",
         "annualized_return_reason" => nil
       }), {"490", "close_date_rate"}},
      {part,
       available
       |> Map.merge(under_a_year)
       |> Map.merge(%{
         "open_date" => "2025-03-01",
         "close_date" => "2025-03-31",
         "quantity" => "5",
         "avg_buy_price" => "49",
         "avg_sell_price" => "47",
         "buy_fees" => "4",
         "buy_taxes" => "1",
         "sell_fees" => "8",
         "sell_taxes" => "2",
         "basis" => "250",
         "proceeds" => "225",
         "realized_pnl_abs" => "-25",
         "realized_pnl_pct" => "-0.1",
         "holding_period_days" => 30,
         "currency_code" => "EUR"
       }), {"-25", "close_date_rate"}},
      {free,
       Map.merge(available, %{
         "open_date" => "2025-03-03",
         "close_date" => "2025-03-13",
         "quantity" => "8",
         "avg_buy_price" => "0",
         "avg_sell_price" => "41.25",
         "buy_fees" => "0",
         "buy_taxes" => "0",
         "sell_fees" => "0",
         "sell_taxes" => "0",
         "basis" => "0",
         "proceeds" => "330",
         "realized_pnl_abs" => "330",
         "realized_pnl_pct" => nil,
         "holding_period_days" => 10,
         "currency_code" => "EUR",
         "annualized_return" => nil,
         "annualized_return_reason" => "no_cost_basis"
       }), {"330", "close_date_rate"}},
      {imported,
       [available, under_a_year, sold_in_dollars]
       |> Enum.reduce(&Map.merge/2)
       |> Map.merge(%{
         "avg_buy_price" => "100",
         "buy_fees" => "6.25",
         "buy_taxes" => "1.25",
         "basis" => "1007.5",
         "realized_pnl_abs" => "188.75",
         # 188.75 / 1007.50.
         "realized_pnl_pct" => "0.1873449131513647642679900744416873"
       }), {"151", "settlement_legs"}},
      {legless,
       Map.merge(sold_in_dollars, %{
         "avg_buy_price" => nil,
         "buy_fees" => nil,
         "buy_taxes" => nil,
         "basis" => nil,
         "realized_pnl_abs" => nil,
         "realized_pnl_pct" => nil,
         "annualized_return" => nil,
         "annualized_return_reason" => "missing_settlement_leg",
         "unavailable_reason" => "missing_settlement_leg",
         "lots_missing_leg" => [
           %{
             "open_date" => "2025-04-01",
             "currency_code" => "EUR",
             "reason" => "missing_settlement_leg"
           }
         ]
       }), :excluded}
    ]

    for {security, closed, _realized} <- rows,
        do:
          assert({security.name, trades(security)["closed_trades"]} == {security.name, [closed]})

    # A realized gain is the closed trade without its prices and costs.
    own = ~w(avg_buy_price avg_sell_price buy_fees buy_taxes sell_fees sell_taxes
             unavailable_reason lots_missing_leg)

    expected =
      for {security, closed, {euros, source}} <- rows, into: %{} do
        {security.id,
         closed
         |> Map.drop(own)
         |> Map.merge(%{
           "security_id" => security.id,
           "security_name" => security.name,
           "realized_base" => euros,
           "realized_base_source" => source
         })}
      end

    gains = api_data("/api/v1/realized_gains")
    assert Map.new(gains["trades"], &{&1["security_id"], &1}) == expected

    # Newest first.
    assert Enum.map(gains["trades"], & &1["close_date"]) ==
             ~w(2025-06-30 2025-05-02 2025-03-31 2025-03-13)

    # 490 - 25 + 330 + 151; three of four won; (545 + 30 + 10 + 31) / 4 days.
    assert gains["summary"] == %{
             "realized_total" => "946",
             "hit_rate" => "0.75",
             "average_holding_period_days" => 154,
             "trade_count" => 4
           }

    none = %{"count" => 0, "securities" => []}
    left_out = %{"count" => 1, "securities" => ["Harborline Inc."]}

    assert gains["excluded"] ==
             Map.put(left_out, "by_reason", %{
               "no_rate" => none,
               "missing_settlement_leg" => left_out,
               "third_currency" => none,
               "other_account_currency" => none,
               "zero_amount" => none
             })
  end

  # User story (#1212, #1369; ADR-0010, ADR-0033):
  # As the operating LLM agent reading what a security's open lots stand at,
  # I want each lot's cost, the price it is valued at with its source, and its
  # gain in the security's currency and in euros,
  # so that a lot states the figure its holding states.
  #
  # Acceptance criteria:
  # - The part left of a buy keeps the whole buy's quantity, fees and taxes; its
  #   gain leaves them out.
  # - Lots without a quote stand at the last trade's price, named with its day.
  # - A lot that cost nothing has its gain and no percentage.
  # - A lot booked in euros keeps that price beside its cost in dollars; its gain
  #   is split into what the price and what the currency made.
  test "an open lot states its cost, its price with the source and its gain" do
    world = base_world()
    put_rate!("USD", ~D[2026-05-23], "1.25")

    part = share!("Wrenfield Gardens AG", "EUR")
    costs = [fees: "16", taxes: "4"]
    buy!(world, part, [quantity: "20", price: "49", date: ~D[2025-03-01]] ++ costs)
    sell!(world, part, quantity: "5", price: "47", date: ~D[2025-03-31])
    put_quote!(part, ~D[2025-06-30], "58.80")

    traded = share!("Helios Example SE", "EUR")
    buy!(world, traded, quantity: "10", price: "16", date: ~D[2025-02-12])
    buy!(world, traded, quantity: "10", price: "24", date: ~D[2025-03-14])

    free = share!("Larkspur Rail AG", "EUR")
    buy!(world, free, quantity: "4", price: "0", date: ~D[2025-03-03])
    put_quote!(free, ~D[2025-06-30], "41.80")

    dollar = share!("Arbolia Inc.", "USD")

    account_trade!(world, "buy", dollar, ~D[2025-04-01],
      quantity: "10",
      price: "64",
      security_amount: "1000",
      settlement_amount: "640",
      settlement_fx_rate: "0.64"
    )

    put_quote!(dollar, ~D[2025-06-30], "110")

    lot = %{
      "buy_fees" => "0",
      "buy_taxes" => "0",
      "price_source" => "quote",
      "price_date" => "2025-06-30",
      "currency_code" => "EUR",
      "base_currency" => "EUR",
      "currency_return_abs" => "0",
      "currency_return_pct" => "0",
      "decomposed" => true,
      "undecomposed_reason" => nil
    }

    at_last_trade = %{
      "quantity" => "10",
      "original_quantity" => "10",
      "latest_price" => "24",
      "price_source" => "trade",
      "price_date" => "2025-03-14"
    }

    for {security, lots} <- [
          {part,
           [
             %{
               "open_date" => "2025-03-01",
               "quantity" => "15",
               "original_quantity" => "20",
               "buy_price" => "49",
               "buy_price_native" => "49",
               "buy_fees" => "16",
               "buy_taxes" => "4",
               "latest_price" => "58.8",
               "unrealized_pnl_abs" => "147",
               "unrealized_pnl_pct" => "0.2",
               "base_cost" => "735",
               "price_return_abs" => "147",
               "price_return_pct" => "0.2",
               "total_return_base_abs" => "147",
               "total_return_base_pct" => "0.2"
             }
           ]},
          {traded,
           [
             Map.merge(at_last_trade, %{
               "open_date" => "2025-02-12",
               "buy_price" => "16",
               "buy_price_native" => "16",
               "unrealized_pnl_abs" => "80",
               "unrealized_pnl_pct" => "0.5",
               "base_cost" => "160",
               "price_return_abs" => "80",
               "price_return_pct" => "0.5",
               "total_return_base_abs" => "80",
               "total_return_base_pct" => "0.5"
             }),
             Map.merge(at_last_trade, %{
               "open_date" => "2025-03-14",
               "buy_price" => "24",
               "buy_price_native" => "24",
               "unrealized_pnl_abs" => "0",
               "unrealized_pnl_pct" => "0",
               "base_cost" => "240",
               "price_return_abs" => "0",
               "price_return_pct" => "0",
               "total_return_base_abs" => "0",
               "total_return_base_pct" => "0"
             })
           ]},
          {free,
           [
             %{
               "open_date" => "2025-03-03",
               "quantity" => "4",
               "original_quantity" => "4",
               "buy_price" => "0",
               "buy_price_native" => "0",
               "latest_price" => "41.8",
               "unrealized_pnl_abs" => "167.2",
               "unrealized_pnl_pct" => nil,
               "base_cost" => "0",
               "price_return_abs" => "167.2",
               "price_return_pct" => nil,
               "currency_return_pct" => nil,
               "total_return_base_abs" => "167.2",
               "total_return_base_pct" => nil
             }
           ]},
          {dollar,
           [
             # 100 USD x 0.80 from the price, 1000 USD x 0.80 - 640 from the
             # dollar, each over the 640 EUR paid.
             %{
               "open_date" => "2025-04-01",
               "quantity" => "10",
               "original_quantity" => "10",
               "buy_price" => "64",
               "buy_price_native" => "100",
               "latest_price" => "110",
               "unrealized_pnl_abs" => "100",
               "unrealized_pnl_pct" => "0.1",
               "base_cost" => "640",
               "price_return_abs" => "80",
               "price_return_pct" => "0.125",
               "currency_return_abs" => "160",
               "currency_return_pct" => "0.25",
               "total_return_base_abs" => "240",
               "total_return_base_pct" => "0.375"
             }
           ]}
        ] do
      expected = Enum.map(lots, &Map.merge(lot, &1))
      assert {security.name, trades(security)["open_lots"]} == {security.name, expected}
    end
  end

  # User story:
  # As a non-browser client (or the MCP companion),
  # I want to request the FIFO-matched trades for a security, also of a time,
  # so that I can show realised P&L and open exposure outside the UI.
  #
  # Acceptance criteria:
  # - GET /api/v1/securities/:id/trades returns the open lot, the closed trade
  #   and the orphan sells, decimal financial values as strings.
  # - from and to keep an open lot by its open date and a closed trade by its
  #   close date; a malformed day is refused by its name.
  # - An unknown and a non-numeric id are the normal 404.
  test "GET /api/v1/securities/:id/trades narrows the trades to a time" do
    world = base_world(currency: "USD")
    security = share!("Arbolia Inc.", "USD")

    for {book, quantity, price, date} <- [
          {&buy!/3, "10", "100", ~D[2026-01-10]},
          {&sell!/3, "4", "150", ~D[2026-04-10]}
        ],
        do: book.(world, security, quantity: quantity, price: price, date: date, currency: "USD")

    path = "/api/v1/securities/#{security.id}/trades"

    assert %{
             "method" => "fifo",
             "open_lots" => [%{"quantity" => "6"}],
             "closed_trades" => [
               %{"quantity" => "4", "realized_pnl_abs" => "200", "holding_period_days" => 90}
             ],
             "orphan_sells" => []
           } = api_data(path)

    assert %{"open_lots" => [_], "closed_trades" => [], "orphan_sells" => []} =
             api_data(path <> "?from=2026-01-01&to=2026-02-01")

    for {query, field} <- [{"from=not-a-date", "from"}, {"to=2026-13-99", "to"}],
        do: assert(api_errors("#{path}?#{query}") == %{field => ["is invalid"]}, query)

    for id <- ["999999", "not-a-number"] do
      assert api_conn() |> get("/api/v1/securities/#{id}/trades") |> json_response(404) ==
               %{"errors" => %{"detail" => "not found"}}
    end
  end

  # User story (#984, #1142, #1198, #1212, #1310, #1317, #1369; the metric rule,
  # AGENTS.md):
  # As the operating LLM agent quoting a trade's figures,
  # I want both answers to say which currency a trade is in, how its lots, fees
  # and taxes enter it, and what each code beside a missing figure means,
  # so that I can say what a figure counts and what fixes one that is missing.
  #
  # Acceptance criteria:
  # - Both reads name every reason a closed trade can be unavailable for, and
  #   state the currency its costs are read in and the rate that converts them.
  # - The trades read says which figures hold the fees and taxes; the realized
  #   gains name both sources of a result in euros.
  test "both reads state the rules of their figures" do
    of_a_security = trades(share!("Untraded AG", "EUR"))["computation_basis"]
    gains = api_data("/api/v1/realized_gains")["computation_basis"]

    both = %{
      "annualized_return" => ["XIRR", "own currency", "holding_period_under_365_days"],
      "realized_pnl_pct" => [
        "in the trade's currency_code, for every trade",
        "null, never 0, where basis is 0",
        "no_cost_basis"
      ],
      "fees_and_taxes" => [
        "are read in its cash account's currency",
        "at its own stored settlement_fx_rate",
        "A closed trade is in its sell's currency_code",
        "through the lot's own stored settlement legs, never through a rate",
        "lots_missing_leg names each",
        "third_currency where the sell or a lot is priced in neither",
        "other_account_currency where a lot was paid through an account",
        "zero_amount where a lot of zero amount",
        "else missing_settlement_leg (a rate for",
        "proceeds, sell_fees and sell_taxes are null too",
        "all in currency_code for every available trade",
        "the EUR hub rate stored for its booking date (ADR-0033)"
      ]
    }

    for {read, basis, stated} <- [
          {"trades", of_a_security, both},
          {"realized gains", gains, both},
          {"trades", of_a_security,
           %{
             "latest_price" => ["the newest close or booked price of any portfolio"],
             "unrealized_pnl_pct" => ["null, never 0, where that cost is 0"],
             "decomposition_pct" => ["null, never 0, where base_cost is 0"],
             "fees_and_taxes_in_figures" => [
               "An open lot's buy_price, buy_price_native, base_cost and unrealized_pnl_* are " <>
                 "without the buy's fees and taxes.",
               "Its buy_fees and buy_taxes are the whole buy's, for original_quantity, the " <>
                 "quantity the lot opened with (split-adjusted); the share already in a closed " <>
                 "trade's basis is in that trade's buy_fees and buy_taxes.",
               "A closed trade's basis includes the buy fees and taxes of the lots it closes",
               "proceeds are net of the sell's fees and taxes",
               "prorated by the quantity it closes where the sell is larger than the shares bought",
               "realized_pnl_abs, proceeds - basis, is after all four"
             ]
           }},
          {"realized gains", gains,
           %{
             "series" => ["per FIFO-matched closed trade"],
             "window" => ["full ledger history, grouped by each trade's close date"],
             "realized_base" => ["settlement_legs", "close_date_rate"],
             "reference" => [
               "close_date_rate: the EUR hub rate stored on each trade's close date, never a " <>
                 "neighbouring day's",
               "settlement_legs: no rate, the trade's own stored settlement legs"
             ],
             "gaps" => [
               "a sale read on the settlement_legs path needs no close-date rate",
               "by_reason.no_rate",
               "by_reason.missing_settlement_leg",
               "by_reason.third_currency",
               "by_reason.other_account_currency",
               "by_reason.zero_amount"
             ]
           }}
        ],
        {key, sentences} <- stated,
        sentence <- sentences,
        do: assert(basis[key] =~ sentence, "#{read}, #{key}: #{sentence}")
  end
end
