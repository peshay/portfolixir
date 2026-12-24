defmodule PortfolixirWeb.ApiV1HoldingsBySecurityTest do
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      deliver_untraded!: 3,
      deposit!: 3,
      put_quote!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  alias Portfolixir.Clock

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want each held security's global quantity and EUR-hub market value from
  # one endpoint, and each unvalued row to say why it is unvalued,
  # so that the cross-portfolio per-security valuation is reachable without a
  # LiveView, and automation can tell import gaps from missing exchange rates.
  #
  # Acceptance criteria:
  # - GET /api/v1/holdings/by_security returns one row per held security, its
  #   financial values as Decimal strings, its security_id an integer.
  # - A security with no price at all is valued: false with unvalued_reason
  #   "no_price"; one with a known price in a currency without a stored rate
  #   keeps its latest_price and price_currency, with "missing_fx".
  # - The response is self-describing: currency "EUR", a read-date as_of and a
  #   hub-conversion note.
  test "returns the global per-security EUR valuation, each unvalued row with its reason" do
    world = base_world()
    quoted = create_security!(name: "Arbolia Inc.", ticker: "ARBL", asset_class: "equity")
    unpriced = create_security!(name: "Delivered Co.", ticker: "DLVR", asset_class: "equity")

    rateless =
      create_security!(name: "US Co.", ticker: "USCO", currency: "USD", asset_class: "equity")

    deposit!(world, "10000", ~D[2026-01-01])
    buy!(world, quoted, quantity: "10", price: "80")
    deliver_untraded!(world, unpriced, "7")
    deliver_untraded!(world, rateless, "5")
    put_quote!(quoted, ~D[2026-06-01], "100")
    put_quote!(rateless, ~D[2026-06-01], "120")

    data = api_data("/api/v1/holdings/by_security")

    assert data["currency"] == "EUR"
    assert data["as_of"] == Date.to_iso8601(Clock.today())
    assert data["note"] =~ "EUR"

    assert Map.new(data["holdings"], &{&1["security_id"], Map.delete(&1, "security_id")}) == %{
             quoted.id => %{
               "quantity" => "10",
               "latest_price" => "100",
               "price_currency" => "EUR",
               "price_source" => "quote",
               "price_date" => "2026-06-01",
               "market_value" => "1000",
               "valued" => true,
               "unvalued_reason" => nil
             },
             unpriced.id => %{
               "quantity" => "7",
               "latest_price" => nil,
               "price_currency" => "EUR",
               "price_source" => nil,
               "price_date" => nil,
               "market_value" => nil,
               "valued" => false,
               "unvalued_reason" => "no_price"
             },
             rateless.id => %{
               "quantity" => "5",
               "latest_price" => "120",
               "price_currency" => "USD",
               "price_source" => "quote",
               "price_date" => "2026-06-01",
               "market_value" => nil,
               "valued" => false,
               "unvalued_reason" => "missing_fx"
             }
           }
  end
end
