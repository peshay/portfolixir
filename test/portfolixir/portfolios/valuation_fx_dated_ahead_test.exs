defmodule Portfolixir.Portfolios.ValuationFxDatedAheadTest do
  # Risk-tier (ADR-0036, money): Sprint 33 closing act, lane D, finding 3.
  # The market-data bounds store a rate dated tomorrow (today + 1, for a
  # provider ahead of the server's time zone); the walk converts each day
  # at the rates dated on or before it, and the valuation must convert
  # today's figure at the same rates, so the Wealth total and the walk's
  # end value state one amount (D-1, exit criterion 1). Every figure is
  # synthetic and exact.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures

  alias Portfolixir.Clock
  alias Portfolixir.Fx
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Valuation

  defp ahead(days), do: Date.add(Clock.today(), days)

  defp usd_rates!(points) do
    rows =
      Enum.map(points, fn {date, rate} ->
        %{base_currency: "EUR", quote_currency: "USD", date: date, rate: rate, source: "manual"}
      end)

    {:ok, _count} = Fx.upsert_many(rows)
  end

  defp end_value(world) do
    {:ok, result} = Performance.for_portfolio(world.portfolio.id)
    result.end_value
  end

  defp total_with_cash(world), do: Valuation.for_portfolio(world.portfolio.id).total_with_cash

  # User story (Sprint 33 closing act, lane D, finding 3; ADR-0004's
  # amendment of 2026-12-03 with ADR-0010's of the same day):
  # As the operator reading the Wealth page (and the agent reading the
  # valuation and the performance over the API and MCP),
  # I want today's figure converted at the newest rate dated on or before
  # today,
  # so that a rate stored for tomorrow moves neither the Wealth total nor
  # the walk's end value until its day.
  #
  # Acceptance criteria:
  # - An EUR portfolio, a deposit of 1,000.00 EUR, a buy of 10 of a USD
  #   security at 100 USD settled at 1,000.00 EUR, a rate of 1 USD per EUR
  #   dated ten days ago and one of 2 dated tomorrow: the valuation's
  #   total_with_cash and the walk's end_value are both 1,000.00 (10 x 100
  #   USD at 1, and 0.00 cash).
  test "a rate dated tomorrow moves neither a foreign position's value nor the total" do
    world = base_world(name: "FX Ahead", cash_name: "FXA Cash", depot_name: "FXA Depot")
    security = create_security!(name: "FX Ahead Co", ticker: "FXA", currency: "USD")
    usd_rates!([{ahead(-10), "1"}, {ahead(1), "2"}])
    deposit!(world, "1000.00", ahead(-10))

    cross_trade!(world, security,
      quantity: "10",
      price: "100",
      settled: "1000.00",
      gross: "1000.00",
      date: ahead(-5)
    )

    put_quote!(security, ahead(-1), "100")

    assert Decimal.equal?(end_value(world), Decimal.new("1000.00"))
    assert Decimal.equal?(total_with_cash(world), Decimal.new("1000.00"))
  end

  # User story (finding 3, the cash side): as above, for a cash account in
  # a foreign currency.
  #
  # Acceptance criteria:
  # - A USD cash account of an EUR portfolio holding 500.00 USD, a rate of
  #   1 dated ten days ago and one of 2 dated tomorrow: the valuation's
  #   total_with_cash and the walk's end_value are both 500.00.
  test "a rate dated tomorrow moves neither a foreign cash balance nor the total" do
    world =
      base_world(
        name: "FX Ahead Cash",
        cash_name: "FXC Cash",
        depot_name: "FXC Depot",
        cash_currency: "USD"
      )

    usd_rates!([{ahead(-10), "1"}, {ahead(1), "2"}])
    deposit!(world, "500.00", ahead(-5), currency: "USD")

    assert Decimal.equal?(end_value(world), Decimal.new("500.00"))
    assert Decimal.equal?(total_with_cash(world), Decimal.new("500.00"))
  end
end
