defmodule PortfolixirWeb.ApiV1HoldingsTest do
  # The holdings of a portfolio over the API,
  # GET /api/v1/portfolios/:portfolio_id/holdings: each row's cost, value and
  # gain as the answer writes them, and the rules it states beside them. The
  # arithmetic is held by position_costs_test.exs, zero_cost_basis_test.exs and
  # pnl_fx_decomposition_test.exs of test/portfolixir/ledger; fields= and the
  # filters by api_v1_read_ergonomics_test.exs and
  # api_v1_read_param_bounds_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      account_trade!: 5,
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      cross_trade!: 3,
      deliver_untraded!: 3,
      put_quote!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog

  defp path(world), do: "/api/v1/portfolios/#{world.portfolio.id}/holdings"
  defp read(path), do: api_conn() |> get(path) |> json_response(200)

  # The whole row of `security`: what its table row states, over what every row
  # of the world has in common.
  defp row(world, security, stated) do
    Map.merge(
      %{
        "portfolio_id" => world.portfolio.id,
        "securities_account_id" => world.depot.id,
        "security_id" => security.id,
        "security_name" => security.name,
        "isin" => nil,
        "wkn" => nil,
        "currency_code" => security.currency_code,
        "base_currency" => "EUR",
        "decomposed" => true,
        "undecomposed_reason" => nil
      },
      stated
    )
  end

  defp assert_rows(answer, rows) do
    served = Map.new(answer["data"], &{&1["security_name"], &1})
    expected = Map.new(rows, &{&1["security_name"], &1})
    assert served == expected
  end

  # User story (FR-13; #1142, #1212, #1316, #1332; ADR-0010):
  # As the operating LLM agent reconciling a portfolio against its broker,
  # I want every holding with its identifiers, cost, value and gain, the source
  # of its price, and the rules these figures follow,
  # so that I match and value each position without deriving anything, and no
  # row disagrees with the portfolio's total.
  #
  # Acceptance criteria:
  # - Financial values are decimal strings, in the security's own currency.
  # - The cost leaves out the buys' fees and taxes: 15 of 20 left of a buy at 49
  #   with 20 of costs cost 735.
  # - A holding without a quote is valued at its last trade's price, named as
  #   such with its day; one that nothing priced has no value, not a value of 0.
  # - Shares that cost nothing have their gain and no percentage.
  # - An ISIN and a WKN are null where the security has none.
  # - The rows' values add up to the valuation's total.
  # - The rules are the same on a narrowed answer.
  # - An unknown portfolio is the normal 404: an empty list is a portfolio that
  #   holds nothing.
  test "a holding states its cost, value and gain, and where its price comes from" do
    world = base_world()

    {:ok, quoted} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Wrenfield Gardens AG",
        isin: "DEEXMPL70048",
        wkn: "IDENT7",
        currency_code: "EUR",
        asset_class: "equity"
      })

    buy!(world, quoted, quantity: "20", price: "49", fees: "16", taxes: "4")
    sell!(world, quoted, quantity: "5", price: "60", fees: "1", date: ~D[2026-02-02])
    put_quote!(quoted, ~D[2026-04-02], "58.80")

    traded = create_security!(name: "Helios Example SE", ticker: "HLX")
    buy!(world, traded, quantity: "10", price: "16", date: ~D[2025-02-12])
    buy!(world, traded, quantity: "10", price: "24", date: ~D[2025-03-14])

    [free, dark] =
      for name <- ["Fennwick Labs AG", "Dark Bond"], do: create_security!(name: name, ticker: nil)

    deliver_untraded!(world, free, "15")
    put_quote!(free, ~D[2026-04-01], "22.40")
    deliver_untraded!(world, dark, "5")

    answer = read(path(world))
    assert answer["currency_basis"] == "security_currency"
    assert answer["as_of"] == Date.to_iso8601(Date.utc_today())

    assert_rows(answer, [
      row(world, quoted, %{
        "isin" => "DEEXMPL70048",
        "wkn" => "IDENT7",
        "quantity" => "15",
        "avg_cost" => "49",
        "cost_basis" => "735",
        "latest_price" => "58.8",
        "price_source" => "quote",
        "price_date" => "2026-04-02",
        "market_value" => "882",
        "unrealized_pnl_abs" => "147",
        "unrealized_pnl_pct" => "0.2",
        "base_cost" => "735",
        "price_return_abs" => "147",
        "price_return_pct" => "0.2",
        "currency_return_abs" => "0",
        "currency_return_pct" => "0",
        "total_return_base_abs" => "147",
        "total_return_base_pct" => "0.2"
      }),
      row(world, traded, %{
        "quantity" => "20",
        "avg_cost" => "20",
        "cost_basis" => "400",
        "latest_price" => "24",
        "price_source" => "trade",
        "price_date" => "2025-03-14",
        "market_value" => "480",
        "unrealized_pnl_abs" => "80",
        "unrealized_pnl_pct" => "0.2",
        "base_cost" => "400",
        "price_return_abs" => "80",
        "price_return_pct" => "0.2",
        "currency_return_abs" => "0",
        "currency_return_pct" => "0",
        "total_return_base_abs" => "80",
        "total_return_base_pct" => "0.2"
      }),
      row(world, free, %{
        "quantity" => "15",
        "avg_cost" => "0",
        "cost_basis" => "0",
        "latest_price" => "22.4",
        "price_source" => "quote",
        "price_date" => "2026-04-01",
        "market_value" => "336",
        "unrealized_pnl_abs" => "336",
        "unrealized_pnl_pct" => nil,
        "base_cost" => "0",
        "price_return_abs" => "336",
        "price_return_pct" => nil,
        "currency_return_abs" => "0",
        "currency_return_pct" => nil,
        "total_return_base_abs" => "336",
        "total_return_base_pct" => nil
      }),
      row(world, dark, %{
        "quantity" => "5",
        "avg_cost" => "0",
        "cost_basis" => "0",
        "latest_price" => nil,
        "price_source" => nil,
        "price_date" => nil,
        "market_value" => nil,
        "unrealized_pnl_abs" => nil,
        "unrealized_pnl_pct" => nil,
        "base_cost" => "0",
        "price_return_abs" => nil,
        "price_return_pct" => nil,
        "currency_return_abs" => nil,
        "currency_return_pct" => nil,
        "total_return_base_abs" => nil,
        "total_return_base_pct" => nil,
        "decomposed" => false,
        "undecomposed_reason" => "no_price"
      })
    ])

    # 882 + 480 + 336.
    total = api_data("/api/v1/portfolios/#{world.portfolio.id}/valuation")["total_value"]
    assert total == "1698"

    for {key, sentences} <- %{
          "latest_price" => ["the newest close or booked price of any portfolio"],
          "unrealized_pnl_pct" => ["null, never 0, where that cost is 0"],
          "decomposition_pct" => ["null, never 0, where base_cost is 0"],
          "fees_and_taxes_in_figures" => [
            "cost_basis (quantity x price), avg_cost (cost_basis per share) and base_cost " <>
              "are without the buys' fees and taxes",
            "unrealized_pnl_* and the decomposition",
            "a closed trade's basis counts them"
          ]
        },
        sentence <- sentences,
        do: assert(answer["computation_basis"][key] =~ sentence, key)

    narrowed = read("#{path(world)}?security_id=#{free.id}&fields=security_id,unrealized_pnl_pct")
    assert narrowed["data"] == [%{"security_id" => free.id, "unrealized_pnl_pct" => nil}]
    assert narrowed["computation_basis"] == answer["computation_basis"]

    assert api_conn() |> get("/api/v1/portfolios/999999/holdings") |> json_response(404) ==
             %{"errors" => %{"detail" => "not found"}}
  end

  # User story (ADR-0033, #569):
  # As an API client (and the LLM I connect over MCP),
  # I want a foreign holding's gain in the base currency split into what the
  # price and what the currency made, or the reason why it cannot be,
  # so that I attribute a currency's effect without deriving a rate, and never
  # read an unavailable figure as a zero.
  #
  # Acceptance criteria (10 bought at 100 USD for 640 EUR and 6 of costs, now at
  # 110 USD, a dollar worth 0.80 EUR):
  # - The price made 100 USD, 80 EUR; the currency 1000 USD x 0.80 - 640 = 160
  #   EUR; together 240, each over a cost of 640, its fees and taxes left out.
  # - A buy an import booked in euros without a rate has its cost in euros only:
  #   no cost, gain or split in dollars, the reason named, its value kept.
  # - The answer says which figure is in which currency.
  test "a foreign holding splits its gain into price and currency, or says why it cannot" do
    world = base_world()
    put_rate!("USD", ~D[2026-05-17], "1.25")

    [split, legless] =
      for name <- ["Arbolia Inc.", "Harborline Inc."] do
        security = create_security!(name: name, ticker: nil, currency: "USD")
        put_quote!(security, ~D[2026-04-02], "110")
        security
      end

    cross_trade!(world, split,
      quantity: "10",
      price: "100",
      settled: "640",
      fees: "5",
      taxes: "1",
      gross: "646",
      date: ~D[2026-01-15]
    )

    booked = [quantity: "10", price: "64", gross_amount: "640"]
    account_trade!(world, "buy", legless, ~D[2026-01-15], booked)

    answer = read(path(world))

    priced = %{
      "quantity" => "10",
      "latest_price" => "110",
      "price_source" => "quote",
      "price_date" => "2026-04-02",
      "market_value" => "1100",
      "base_cost" => "640"
    }

    assert_rows(answer, [
      row(
        world,
        split,
        Map.merge(priced, %{
          "avg_cost" => "100",
          "cost_basis" => "1000",
          "unrealized_pnl_abs" => "100",
          "unrealized_pnl_pct" => "0.1",
          "price_return_abs" => "80",
          "price_return_pct" => "0.125",
          "currency_return_abs" => "160",
          "currency_return_pct" => "0.25",
          "total_return_base_abs" => "240",
          "total_return_base_pct" => "0.375"
        })
      ),
      row(
        world,
        legless,
        Map.merge(priced, %{
          "avg_cost" => nil,
          "cost_basis" => nil,
          "unrealized_pnl_abs" => nil,
          "unrealized_pnl_pct" => nil,
          "price_return_abs" => nil,
          "price_return_pct" => nil,
          "currency_return_abs" => nil,
          "currency_return_pct" => nil,
          "total_return_base_abs" => nil,
          "total_return_base_pct" => nil,
          "decomposed" => false,
          "undecomposed_reason" => "missing_native_cost"
        })
      )
    ])

    assert answer["currency_basis"] == "security_currency"

    for sentence <- [
          "are in each security's own currency (currency_code)",
          "base_cost is the settlement-leg amount actually paid",
          "missing_native_cost | missing_base_cost | missing_fx | no_price"
        ],
        do: assert(answer["currency_basis_note"] =~ sentence)
  end
end
