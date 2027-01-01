defmodule Portfolixir.Portfolios.BookingRatesTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book_cash!: 5,
      buy!: 3,
      create_security!: 1,
      deposit!: 4,
      put_rate!: 3,
      sell!: 3
    ]

  alias Portfolixir.Portfolios.Costs
  alias Portfolixir.Portfolios.ExternalFlows
  alias Portfolixir.Portfolios.Income
  alias Portfolixir.Portfolios.RealizedGains

  @first ~D[2002-03-04]

  # User story (#1611, ADR-0035; Sprint 45's closing act):
  # As an operator whose first portfolio is not in euros, with 15 years of
  # bookings,
  # I want the sections of „Cashflow“ to read the exchange rates of all
  # bookings at once,
  # so that the dashboard does not ask the database twice for every booking:
  # 10,000 of them were 30,000 queries and three seconds.
  #
  # Acceptance criteria:
  # - Income, costs, deposits and withdrawals, and the closed trades, the
  #   newest ones alone included, send as many queries for nine days of
  #   bookings as for two.
  # - The sums are the bookings' own at each day's rate.
  test "a read over more bookings sends no more queries" do
    world = base_world(currency: "CHF", cash_currency: "USD")
    security = create_security!(currency: "USD")
    buy!(world, security, quantity: "9", price: "10", currency: "USD", date: Date.add(@first, -9))

    book_days!(world, security, 0..1)
    few = read_all()
    book_days!(world, security, 2..8)
    many = read_all()

    assert counts(many) == counts(few)

    # Each day: 1.25 USD and 1.5 CHF a euro, so a dollar is 1.20 francs.
    assert_decimal(total(many.income), "108")
    assert_decimal(total(many.costs), "10.8")
    assert_decimal(hd(many.external_flows.answer.annual).net_total, "1080")
    assert_decimal(total(many.realized_gains), "43.2")
  end

  defp book_days!(world, security, days) do
    for offset <- days do
      day = Date.add(@first, offset)
      put_rate!("USD", day, "1.25")
      put_rate!("CHF", day, "1.5")
      deposit!(world, "100", day, currency: "USD")
      book_cash!(world, "dividend", "10", day, security_id: security.id, currency_code: "USD")
      sell!(world, security, quantity: "1", price: "15", fees: "1", currency: "USD", date: day)
    end
  end

  defp read_all do
    for {name, read} <- [
          income: fn -> Income.report() end,
          costs: fn -> Costs.report() end,
          external_flows: fn -> ExternalFlows.report() end,
          realized_gains: fn -> RealizedGains.report() end,
          newest_trades: fn -> RealizedGains.newest_trades(5) end
        ],
        into: %{} do
      {answer, queries} = capture_queries(read)
      {name, %{answer: answer, queries: length(queries)}}
    end
  end

  defp counts(reads), do: Map.new(reads, fn {name, read} -> {name, read.queries} end)

  defp total(%{answer: %{annual: [year]}}), do: year.total
end
