defmodule PortfolixirWeb.ApiV1ValuationTest do
  # A portfolio's valuation over the API: its figures as text, the cash beside
  # them, and why a position has no value. The arithmetic is held by
  # test/portfolixir/portfolios/valuation_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 3,
      deposit!: 3,
      put_quote!: 3,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1]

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
  # - The cash is counted per account, as the accounts read states it.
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

    for part <- ["base_currency", "EUR hub", "price_source", "valued", "unvalued_reason"],
        do: assert(valuation["valuation_note"] =~ part, part)

    positions = Map.new(valuation["positions"], &{&1["security_id"], &1})
    assert map_size(positions) == 3

    assert %{"market_value" => "100", "weight" => "1", "valued" => true, "unvalued_reason" => nil} =
             positions[priced.id]

    assert %{
             "valued" => false,
             "unvalued_reason" => "missing_fx",
             "latest_price" => "120",
             "price_currency" => "USD"
           } = positions[dollar.id]

    assert %{"valued" => false, "unvalued_reason" => "no_price", "latest_price" => nil} =
             positions[dark.id]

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
end
