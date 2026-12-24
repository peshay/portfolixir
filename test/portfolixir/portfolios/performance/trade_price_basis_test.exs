defmodule Portfolixir.Portfolios.Performance.TradePriceBasisTest do
  # A day whose trade re-prices a position no quote measures: a step of the
  # valuation basis, not a return (issue #545, ADR-0010). Every figure is derived
  # by hand.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1, digits: 2]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, base_world: 1, book_days!: 3, create_security!: 1, put_rate!: 3]

  alias Portfolixir.Portfolios.Performance

  @day ~D[2026-01-10]

  # `paid_in` on the first day and 10 units bought at 100.
  defp opened(paid_in), do: {~D[2026-01-01], deposit: paid_in, buy: {"10", "100"}}

  defp performance!(world, today) do
    {:ok, result} = Performance.for_portfolio(world.portfolio.id, today: today)
    result
  end

  # Rows of `{name, days, figures}`, each booked in a portfolio of its own: the
  # return, the basis step of 10 January, the end value and the net flows.
  defp assert_figures(table, opts \\ []) do
    read =
      for {name, days, _figures} <- table do
        world = base_world(opts)
        security = create_security!(ticker: nil, currency: world.cash.currency_code)
        book_days!(world, security, days)

        result = performance!(world, ~D[2026-01-12])
        step = Enum.find(result.series, &(&1.date == @day))

        {name,
         {digits(result.ttwror, 6), digits(step.basis), digits(result.end_value),
          digits(result.net_external_flows)}}
      end

    assert read == for({name, _days, figures} <- table, do: {name, figures})
  end

  # User story (issue #545):
  # As a local portfolio maintainer holding a security without quote history,
  # I want the day a new trade re-prices my existing position to be treated as
  # a valuation-basis step rather than a one-day market return,
  # so that my headline TTWROR degrades gracefully into "no measurable market
  # return" instead of exploding into a four-digit percentage.
  #
  # Acceptance criteria:
  # - Later buys at any price restate the units already held and are no return;
  #   the end value and the flows stay the money facts.
  # - The day's whole re-pricing is restated, not a net of its quantities, so
  #   several bookings on one day neither invent nor destroy a return.
  # - A round trip within the day earns what it realised, and only that.
  test "a trade that re-prices an unquoted position is no return" do
    assert_figures([
      # 11 units from 1000 to 8000 on the day; read as return, 26.675 fold.
      {"buys at ten and at eighty times the price",
       [
         opened("1000"),
         {~D[2026-01-05], deposit: "1000", buy: {"1", "1000"}},
         {@day, deposit: "9000", buy: {"1", "8000"}}
       ], {"0", "77000", "97000", "11000"}},
      # 10 units from 100 and 10 from 150, all to 250.
      {"two buys at two prices on one day",
       [opened("5000"), {@day, buy: {"10", "150"}, buy: {"10", "250"}}],
       {"0", "2500", "7500", "5000"}},
      # 3000 of units against an overdraft of 2000.
      {"sold out and bought back higher on one day",
       [opened("1000"), {@day, sell: {"10", "100"}, buy: {"10", "300"}}],
       {"0", "0", "1000", "1000"}},
      # 5 units gain 100 each on 3000 and a step of 10 times 200.
      {"bought and sold higher on one day",
       [opened("3000"), {@day, buy: {"5", "200"}, sell: {"5", "300"}}],
       {"0.1", "2000", "5500", "3000"}}
    ])
  end

  # User story (issue #545, over-neutralisation guard):
  # As a local portfolio maintainer who finally sells an unquoted holding,
  # I want the sale to convert the position into real cash at the sale price
  # and count as return,
  # so that neutralising the mark-to-model step never swallows a realised gain.
  #
  # Acceptance criteria:
  # - What is sold earns its gain or its loss, the sale is no external flow, and
  #   only the units still held at the day's end are restated.
  # - So a write-off of part of a position and one of all of it read different
  #   percentages: ADR-0010 records it instead of making a price of 0 special.
  test "a sale of an unquoted position is return" do
    assert_figures([
      {"all of it at ten times the price", [opened("1000"), {@day, sell: {"10", "1000"}}],
       {"9", "0", "10000", "1000"}},
      # 10,000 against 1000 and a step of 6 times 900.
      {"a part of it", [opened("1000"), {@day, sell: {"4", "1000"}}],
       {"0.5625", "5400", "10000", "1000"}},
      # 1000 against 2000 and a step of 6 times -100.
      {"a part of it at 0", [opened("2000"), {@day, sell: {"4", "0"}}],
       {"-0.285714", "-600", "1000", "2000"}},
      {"all of it at 0", [opened("2000"), {@day, sell: {"10", "0"}}],
       {"-0.5", "0", "1000", "2000"}}
    ])
  end

  # User story (issue #545):
  # As a local portfolio maintainer whose ledger contains a short (or an
  # oversell, which the ledger does not currently reject),
  # I want the basis step to follow the sign of what is actually held,
  # so that a negative position neither fabricates return nor swallows a real
  # loss.
  #
  # Acceptance criteria:
  # - Selling more than is held realises the units held and nothing else.
  # - Buying back a part of the short at a higher price books that loss.
  # - Opening a short creates no step.
  test "a short position's basis step has the sign of what is held" do
    assert_figures([
      # 10 units doubled, 5 short.
      {"15 of 10 units sold", [opened("1000"), {@day, sell: {"15", "200"}}],
       {"1", "0", "2000", "1000"}},
      # Doubled first; then 600 lost against 2000 and a step of -2 times 200.
      {"3 of 5 short units bought back at double the price",
       [opened("1000"), {~D[2026-01-05], sell: {"15", "200"}}, {@day, buy: {"3", "400"}}],
       {"0.25", "-400", "1000", "1000"}},
      {"10 units sold without holding any",
       [{~D[2026-01-01], deposit: "1000"}, {@day, sell: {"10", "50"}}],
       {"0", "0", "1000", "1000"}}
    ])
  end

  # User story (issue #545):
  # As a local portfolio maintainer holding an unquoted foreign-currency
  # position,
  # I want the currency move of the retained sleeve to stay in my return,
  # so that neutralising a fabricated price step cannot silently neutralise a
  # real exchange-rate move with it.
  #
  # Acceptance criteria:
  # - Dollars that halve against the euro read -50 %, whether the trade that
  #   re-prices the position falls on the same day or on the next one: its step
  #   is converted at the rate of the day before.
  test "a rate that moves on the day of a basis step stays return" do
    put_rate!("USD", ~D[2025-12-03], "1")
    put_rate!("USD", @day, "2")

    # 10 units restated by 100 dollars each, at one euro a dollar.
    assert_figures(
      [
        {"on the same day", [opened("10000"), {@day, buy: {"1", "200"}}],
         {"-0.5", "1000", "5500", "10000"}},
        {"a day later", [opened("10000"), {~D[2026-01-11], buy: {"1", "200"}}],
         {"-0.5", "0", "5500", "10000"}}
      ],
      cash_currency: "USD"
    )
  end

  # User story (ADR-0010, amendment of 2026-07-24, "Currency"):
  # As a local portfolio maintainer whose first booking in dollars falls on the
  # day of the first dollar rate stored,
  # I want that day's basis step converted at that rate, as there is none of the
  # day before,
  # so that the step does not collapse to zero and read as return.
  test "a basis step on the day of a currency's first rate is converted at it" do
    put_rate!("USD", @day, "1.25")

    # Bought at 1000 dollars, worth 1200 at the close: 800 and 960 euros.
    assert_figures(
      [
        {"bought and first quoted that day",
         [{@day, deposit: "1000", buy: {"10", "100"}, close: "120"}], {"0", "160", "960", "800"}}
      ],
      cash_currency: "USD"
    )
  end

  # User story (issue #545):
  # As a local portfolio maintainer who follows the documented remedy and loads
  # quote history for an unquoted holding,
  # I want the arrival of the first quote to restate the fabricated basis, not
  # to discharge years of it as one day of return,
  # so that the recommended fix does not reproduce the explosion #545 removed.
  #
  # Acceptance criteria:
  # - The first quote ever is a basis step, long after the buys and on the day
  #   of a trade alike; the trade alone had priced the position.
  # - A security quoted before is measured: a later quote's move is return, also
  #   where the earlier quote is older than the first booking.
  test "the first quote of a position priced by its trades is no return" do
    assert_figures([
      {"a quote long after the buy", [opened("1000"), {@day, close: "5000"}],
       {"0", "49000", "50000", "1000"}},
      # 10 units from 100 and one from 300, all to 400.
      {"a quote on the day of a trade", [opened("2000"), {@day, buy: {"1", "300"}, close: "400"}],
       {"0", "3100", "5100", "2000"}},
      {"a second quote",
       [
         {~D[2026-01-01], deposit: "1000", buy: {"10", "100"}, close: "100"},
         {@day, close: "5000"}
       ], {"49", "0", "50000", "1000"}},
      # Paid 90 for what closes at 100: 100 on 1000.
      {"a quote before the first buy and one on its day",
       [
         {~D[2026-01-01], deposit: "1000"},
         {~D[2026-01-02], close: "100"},
         {@day, buy: {"10", "90"}, close: "100"}
       ], {"0.1", "0", "1100", "1000"}}
    ])
  end

  # User story (issue #545 AC 3):
  # As a local portfolio maintainer whose portfolio mixes quoted and unquoted
  # holdings,
  # I want only the unquoted re-pricing steps neutralised,
  # so that the real market move of my quoted position still shows up in the
  # headline figure.
  test "beside an unquoted position a quoted one keeps its move as return" do
    world = base_world()
    quoted = create_security!(name: "Quoted Co", ticker: nil)
    unquoted = create_security!(name: "Unquoted Co", ticker: nil)

    book_days!(world, quoted, [opened("2000"), {~D[2026-01-01], close: "100"}])
    book_days!(world, unquoted, [{~D[2026-01-01], buy: {"10", "100"}}])
    book_days!(world, quoted, [{@day, close: "120"}])
    book_days!(world, unquoted, [{~D[2026-01-20], deposit: "1000", buy: {"1", "1000"}}])

    result = performance!(world, ~D[2026-01-31])

    # 2000 became 2200 on 10 January; the step of 9000 ten days later is none.
    assert_decimal(result.ttwror, "0.1")
    assert_decimal(result.end_value, "12200")
    assert_decimal(result.net_external_flows, "3000")
  end

  # User story (issue #545 AC 2):
  # As a local portfolio maintainer holding a security with quote history,
  # I want the trade-price basis rule to leave my TTWROR untouched,
  # so that hardening the unquoted case never silently rewrites a figure that
  # was already derived from real market data.
  #
  # Acceptance criteria:
  # - Buys and sells on days without a quote re-price the position from the last
  #   known market price, and that is return.
  test "a quoted position's trades on days without a quote are return" do
    world = base_world()
    security = create_security!(ticker: nil)

    book_days!(world, security, [
      {~D[2026-01-01], close: "100", deposit: "1000", buy: {"10", "100"}},
      {~D[2026-01-05], deposit: "1000", buy: {"5", "200"}},
      {~D[2026-01-10], close: "240"},
      {~D[2026-01-20], sell: {"5", "300"}},
      {~D[2026-01-31], close: "390"}
    ])

    result = performance!(world, ~D[2026-01-31])

    # 1.5 x 1.2 x 1.25 x 1.2 = 2.7, and not a digit beside it.
    assert_decimal(result.ttwror, "1.7")
    assert_decimal(result.end_value, "5400")
    assert_decimal(result.net_external_flows, "2000")
  end

  # User story (issue #545 with ADR-0028 §2 and §3):
  # As a local portfolio maintainer whose unquoted holding was split,
  # I want the trade-price basis step measured in the day's own post-split
  # basis,
  # so that the split rescale and the re-pricing neutralisation cannot
  # double-count or fight each other.
  #
  # Acceptance criteria:
  # - The split day carries no basis step and no return: the price falls as the
  #   quantity grows.
  # - A later buy, or one on the split's own day, compares its price with the
  #   rescaled one, so the step is that of the units after the split.
  test "an unquoted position stays flat across splits and the buys after them" do
    world = base_world()
    security = create_security!(ticker: nil)

    # 100 units carried at 10, the buy observes 20; then 202 carried at 10, and
    # 20 again.
    book_days!(world, security, [
      {~D[2026-01-05], deposit: "1000", buy: {"10", "100"}},
      {~D[2026-01-07], split: {10, 1}},
      {~D[2026-01-09], deposit: "20", buy: {"1", "20"}},
      {~D[2026-01-10], deposit: "20", split: {2, 1}, buy: {"1", "20"}}
    ])

    result = performance!(world, ~D[2026-01-10])

    assert for(day <- result.series, do: {day.date.day, digits(day.basis)}) ==
             [{5, "0"}, {6, "0"}, {7, "0"}, {8, "0"}, {9, "1000"}, {10, "2020"}]

    assert_decimal(result.ttwror, "0")
    assert_decimal(result.end_value, "4060")
    assert_decimal(result.net_external_flows, "1040")
  end
end
