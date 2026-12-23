defmodule Portfolixir.LedgerHoldingsForPortfolioTest do
  # A portfolio's positions with their cost, value and result
  # (`Ledger.holdings_for_portfolio/2`). The quantities alone are
  # projection_test; positions at no cost are zero_cost_basis_test.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      delivery!: 5,
      security_transfer!: 6,
      sell!: 3
    ]

  alias Portfolixir.Ledger

  setup do
    first = base_world(depot_name: "One")

    %{
      first: first,
      second: Map.merge(first, add_depot(first.portfolio, cash_name: "Two", depot_name: "Two"))
    }
  end

  # To four places, without trailing zeros.
  defp plain(nil), do: nil

  defp plain(figure),
    do: figure |> Decimal.round(4) |> Decimal.normalize() |> Decimal.to_string(:normal)

  defp figures(row, keys), do: Enum.map(keys, &plain(Map.fetch!(row, &1)))

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want each portfolio holding to carry its cost basis and unrealized
  # result,
  # so that I can value a position without re-deriving its average cost myself.
  #
  # Acceptance criteria:
  # - One row per depot and security, each with the moving average of its own
  #   depot's buys; a closed position has none.
  # - It is valued at the latest price, and without a quote at the last own
  #   trade's, and names which (ADR-0010; #1316, #1332).
  test "each depot's position carries its cost, its value and its result", world do
    %{first: first, second: second} = world

    [quoted, unquoted, sold] =
      for name <- ["Quoted", "Unquoted", "Sold"], do: create_security!(name: name, ticker: nil)

    buy!(first, quoted, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(first, quoted, quantity: "10", price: "120", date: ~D[2026-02-02])
    sell!(first, quoted, quantity: "5", price: "150", date: ~D[2026-03-02])
    buy!(second, quoted, quantity: "3", price: "100", date: ~D[2026-01-10])
    buy!(first, unquoted, quantity: "4", price: "50", date: ~D[2026-01-05])
    buy!(first, sold, quantity: "5", price: "10", date: ~D[2026-01-06])
    sell!(first, sold, quantity: "5", price: "12", date: ~D[2026-02-06])

    rows =
      first.portfolio.id
      |> Ledger.holdings_for_portfolio(prices: %{quoted.id => Decimal.new("130")})
      |> Map.new(&{{&1.security_name, &1.securities_account_id}, &1})

    keys =
      ~w(quantity avg_cost cost_basis latest_price market_value unrealized_pnl_abs unrealized_pnl_pct)a

    # Quantity, average and total cost; price, value, result and its percent.
    # The first two buys cost 110 on average, which the sale leaves.
    assert Map.new(rows, fn {key, row} -> {key, figures(row, keys)} end) == %{
             {"Quoted", first.depot.id} => ~w(15 110 1650 130 1950 300 0.1818),
             {"Quoted", second.depot.id} => ~w(3 100 300 130 390 90 0.3),
             {"Unquoted", first.depot.id} => ~w(4 50 200 50 200 0 0)
           }

    assert %{price_source: :quote, currency_code: "EUR", security_id: id} =
             rows[{"Quoted", first.depot.id}]

    assert id == quoted.id

    assert %{price_source: :trade, price_date: ~D[2026-01-05]} =
             rows[{"Unquoted", first.depot.id}]
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the cost to follow the shares through deliveries and depot
  # transfers,
  # so that a position that left by a corporate action does not linger, and a
  # result is always held against the money spent on the shares still there.
  #
  # Acceptance criteria:
  # - Shares delivered out take their cost with them, all of them the row; the
  #   next buy starts anew. A transfer carries the cost to the other depot.
  # - Shares delivered in without a price add no cost, and share the average
  #   from then on.
  # - A position below zero costs nothing and has no percentage, and a buy
  #   that covers it costs what is held above zero.
  test "the cost follows the shares through deliveries and transfers", world do
    %{first: first, second: second} = world
    {one, two} = {first.depot.id, second.depot.id}

    # The bookings, one a day; each depot's quantity, average and total cost,
    # and at a price of 120 its result and percent.
    rows = [
      {"all delivered out", [buy: {"615", "17.50"}, out: "615"], %{}},
      {"part delivered out", [buy: {"100", "10"}, out: "40"], %{one => ~w(60 10 600 6600 11)}},
      {"delivered in", [in: "50"], %{one => ["50", "0", "0", "6000", nil]}},
      {"moved in part", [buy: {"10", "20"}, move: "4"],
       %{one => ~w(6 20 120 600 5), two => ~w(4 20 80 400 5)}},
      {"bought again after all left", [buy: {"10", "100"}, out: "10", buy: {"5", "200"}],
       %{one => ~w(5 200 1000 -400 -0.4)}},
      {"bought, delivered in, part delivered out", [buy: {"5", "100"}, in: "10", out: "3"],
       %{one => ~w(12 33.3333 400 1040 2.6)}},
      {"sold in full, then delivered in", [buy: {"10", "100"}, sell: {"10", "110"}, in: "5"],
       %{one => ["5", "0", "0", "600", nil]}},
      {"more delivered out than held", [buy: {"10", "100"}, out: "15"],
       %{one => ["-5", "0", "0", "-600", nil]}},
      {"a buy that covers half a position below zero", [out: "6", buy: {"3", "100"}],
       %{one => ["-3", "0", "0", "-360", nil]}},
      {"a buy over a position below zero", [out: "5", buy: {"8", "100"}],
       %{one => ~w(3 100 300 60 0.2)}}
    ]

    for {name, bookings, held} <- rows do
      security = create_security!(name: name, ticker: nil)

      for {booking, day} <- Enum.zip(bookings, Date.range(~D[2026-01-02], ~D[2026-01-10])),
          do: book(booking, first, second, security, day)

      found =
        first.portfolio.id
        |> Ledger.holdings_for_portfolio(prices: %{security.id => Decimal.new("120")})
        |> Enum.filter(&(&1.security_id == security.id))

      keys = ~w(quantity avg_cost cost_basis unrealized_pnl_abs unrealized_pnl_pct)a

      assert {name, Map.new(found, &{&1.securities_account_id, figures(&1, keys)})} ==
               {name, held}
    end
  end

  defp book({:buy, {quantity, price}}, first, _second, security, day),
    do: buy!(first, security, quantity: quantity, price: price, date: day)

  defp book({:sell, {quantity, price}}, first, _second, security, day),
    do: sell!(first, security, quantity: quantity, price: price, date: day)

  defp book({:in, quantity}, first, _second, security, day),
    do: delivery!(first, "inbound_delivery", security, quantity, day)

  defp book({:out, quantity}, first, _second, security, day),
    do: delivery!(first, "outbound_delivery", security, quantity, day)

  defp book({:move, quantity}, first, second, security, day),
    do: security_transfer!(first, first.depot, second.depot, security, quantity, day)
end
