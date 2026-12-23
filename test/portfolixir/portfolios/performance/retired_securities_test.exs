defmodule Portfolixir.Portfolios.Performance.RetiredSecuritiesTest do
  # The daily walk on securities whose quotes have stopped: a delivery that
  # carries a booked price (#779) and a retired security's stale quote (#610).
  # Every figure is derived by hand.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_days!: 3, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Contribution

  @today ~D[2026-01-21]
  @day ~D[2026-01-10]

  # 1000 paid in and 10 units bought at 100, once without a quote and once
  # quoted at 100 that day.
  @unquoted {~D[2026-01-01], deposit: "1000", buy: {"10", "100"}}
  @quoted {~D[2026-01-01], deposit: "1000", buy: {"10", "100"}, close: "100"}

  defp booked!(days) do
    world = base_world()
    security = create_security!(ticker: nil)
    book_days!(world, security, days)
    Map.put(world, :security, security)
  end

  defp retire!(world) do
    {:ok, _retired} =
      Catalog.update_security(Actor.owner_ui(), world.security, %{is_retired: true})
  end

  defp performance!(world) do
    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: @today)
    result
  end

  defp on_the_day(result), do: Enum.find(result.series, &(&1.date == @day))

  defp six(decimal), do: decimal |> Decimal.round(6) |> digits()

  # User story (#779):
  # As a local portfolio maintainer whose failed holding was booked out of the
  # depot as an outbound delivery at price 0,
  # I want that total loss to enter the period's TTWROR,
  # so that the write-off is a loss in the figure and not a withdrawal at the
  # last stale quote.
  #
  # Acceptance criteria:
  # - A delivery that carries a booked price is a flow at that price, out and in
  #   (ADR-0034 §1); the gap to the market value is the day's return and the
  #   position's contribution.
  # - Without a price the day's quote values it, so the same write-off empties
  #   the return base and the day reads flat.
  test "a delivery is a flow at its booked price, else at the day's quote" do
    # The day's flow; the return, flows and end value of the period; the
    # position's start value, end value, flows and contribution on the day.
    table = [
      {"10 out at 0", {:deliver_out, {"10", "0"}}, {"0", "-1", "1000", "0"}, ~w(1000 0 0 -1000)},
      {"10 out without a price", {:deliver_out, {"10", nil}}, {"-1000", "0", "0", "0"},
       ~w(1000 0 -1000 0)},
      # 1500 against 1000 and 400.
      {"5 in at 80", {:deliver_in, {"5", "80"}}, {"400", "0.071429", "1400", "1500"},
       ~w(1000 1500 400 100)}
    ]

    read =
      for {name, delivery, _figures, _position} <- table do
        world = booked!([@quoted, {@day, [delivery]}])
        result = performance!(world)

        {:ok, %{positions: [row]}} =
          Contribution.for_portfolio(world.portfolio.id,
            period: {:range, @day, @day},
            today: @today
          )

        {name,
         {digits(on_the_day(result).flow), six(result.ttwror), digits(result.net_external_flows),
          digits(result.end_value)},
         Enum.map([row.start_value, row.end_value, row.net_flows, row.contribution], &digits/1)}
      end

    assert read ==
             for({name, _delivery, figures, position} <- table, do: {name, figures, position})
  end

  # User story (issue #545, #779):
  # As a local portfolio maintainer who moves a part of an unquoted position on
  # the day a trade re-prices the rest,
  # I want the delivered units to leave at their booked price as a sale would,
  # or, without one, to carry the day's step as the units I keep do,
  # so that a removal that produced no cash cannot show up as return, and the
  # day's flow and its basis step never disagree about the same units.
  #
  # Acceptance criteria:
  # - Units booked out at the old price earn nothing; at 0 their loss is
  #   return, the step of the units kept being the same.
  # - Units that leave or arrive without a price do so at the day's price.
  # - With a sale on the same day, the sold units alone earn.
  test "deliveries on the day of a basis step earn nothing of their own" do
    # The day's flow and basis step, the return and the end value.
    table = [
      # 6 units from 100 to 500.
      {"4 out at 100, 1 bought at 500", [deliver_out: {"4", "100"}, buy: {"1", "500"}],
       {"-400", "2400", "0", "3000"}},
      # 3000 against 1000 and 2400.
      {"4 out at 0, 1 bought at 500", [deliver_out: {"4", "0"}, buy: {"1", "500"}],
       {"0", "2400", "-0.117647", "3000"}},
      {"4 out without a price, 1 bought at 500", [deliver_out: {"4", nil}, buy: {"1", "500"}],
       {"-2000", "4000", "0", "3000"}},
      # 1400 against 1000, -600 and 800.
      {"2 sold at 200, 3 out without a price", [sell: {"2", "200"}, deliver_out: {"3", nil}],
       {"-600", "800", "0.166667", "1400"}},
      {"5 in without a price, 2 sold at 500", [deliver_in: {"5", nil}, sell: {"2", "500"}],
       {"2500", "4000", "0", "7500"}}
    ]

    read =
      for {name, bookings, _figures} <- table do
        result = performance!(booked!([@unquoted, {@day, bookings}]))
        day = on_the_day(result)

        {name,
         {digits(day.flow), digits(day.basis), six(result.ttwror), digits(result.end_value)}}
      end

    assert read == for({name, _bookings, figures} <- table, do: {name, figures})
  end

  # User story (#610):
  # As a local portfolio maintainer whose delisted holding keeps its last
  # quote for months,
  # I want a trade that re-prices the retired position to restate the basis
  # instead of booking the difference to a stale quote as return,
  # so that the gap between the feed's last close and the next booking shows
  # zero return, the rule #545 applies to never-quoted positions.
  #
  # Acceptance criteria:
  # - A retired security without a newer quote: a trade and a priced delivery
  #   restate the units held; what is sold earns its gain or loss.
  # - Of a security that is not retired, and of a retired one with a quote after
  #   the trade, the old quote is a measurement: the re-pricing is return.
  test "a retired security's stale quote is no measurement" do
    # The day's value, flow and basis step, the return and the end value.
    table = [
      # 550 is 1000 and 50 less 10 times 50.
      {"a buy at 50", :retired, [{@day, deposit: "50", buy: {"1", "50"}}],
       {"550", "50", "-500", "0", "550"}},
      # 500 against 1000 less 8 times 50.
      {"2 of 10 sold at 50", :retired, [{@day, sell: {"2", "50"}}],
       {"500", "0", "-400", "-0.166667", "500"}},
      # 1200 is 1000 and 400 less 10 times 20.
      {"5 in at 80", :retired, [{@day, deliver_in: {"5", "80"}}],
       {"1200", "400", "-200", "0", "1200"}},
      # 550 against 1050.
      {"a buy at 50, not retired", :listed, [{@day, deposit: "50", buy: {"1", "50"}}],
       {"550", "50", "0", "-0.47619", "550"}},
      # The same, then 50 to 60.
      {"a buy at 50 and a later quote", :retired,
       [{@day, deposit: "50", buy: {"1", "50"}}, {~D[2026-01-20], close: "60"}],
       {"550", "50", "0", "-0.371429", "660"}},
      # The quote comes the day after the last unit went.
      {"a buy at 50, all sold, a quote the day after", :retired,
       [
         {@day, deposit: "50", buy: {"1", "50"}},
         {~D[2026-01-20], sell: {"11", "50"}},
         {~D[2026-01-21], close: "60"}
       ], {"550", "50", "0", "-0.47619", "550"}}
    ]

    read =
      for {name, listing, days, _figures} <- table do
        world = booked!([@quoted | days])
        if listing == :retired, do: retire!(world)
        result = performance!(world)
        day = on_the_day(result)

        {name,
         {digits(day.value), digits(day.flow), digits(day.basis), six(result.ttwror),
          digits(result.end_value)}}
      end

    assert read == for({name, _listing, _days, figures} <- table, do: {name, figures})
  end

  # User story (#1102, retiring to clear the catalog findings):
  # As the operator's agent retiring a sold-out security so it leaves the
  # stale_quote, missing_quote and missing_logo sets,
  # I want the retire to leave the walk alone for a security quoted after
  # its last trade,
  # so that tidying such a security does not move its performance figures.
  test "retiring a sold-out security quoted after its last trade leaves the walk identical" do
    world =
      booked!([
        @quoted,
        {@day, close: "110"},
        {~D[2026-01-15], sell: {"10", "120"}},
        {~D[2026-01-20], close: "130"}
      ])

    before = performance!(world)
    retire!(world)

    # `as_of` is the second each read was computed in, no figure (#722).
    assert Map.delete(performance!(world), :as_of) == Map.delete(before, :as_of)
    # The sale's gain is in it: no empty walk compared with itself.
    assert_decimal(before.end_value, "1200")
  end

  # User story (#779):
  # As a local portfolio maintainer whose security arrives by a priced delivery
  # before any quote of it is stored,
  # I want it valued at the price it was booked at,
  # so that its day does not read as a total loss that never recovers.
  test "a priced delivery prices a security that has no price yet" do
    # The day's value and flow, the return, the end value and the capital.
    table = [
      # The first quote at the same 80 moves nothing.
      {"after a deposit, quoted later",
       [
         {~D[2026-01-01], deposit: "1000"},
         {@day, deliver_in: {"5", "80"}},
         {~D[2026-01-20], close: "80"}
       ], {"1400", "400", "0", "1400", "1400"}},
      {"as the first booking, never quoted", [{@day, deliver_in: {"5", "80"}}],
       {"400", "400", "0", "400", "400"}}
    ]

    read =
      for {name, days, _figures} <- table do
        result = performance!(booked!(days))
        day = on_the_day(result)

        {name,
         {digits(day.value), digits(day.flow), digits(result.ttwror), digits(result.end_value),
          digits(result.invested_capital)}}
      end

    assert read == for({name, _days, figures} <- table, do: {name, figures})
  end
end
