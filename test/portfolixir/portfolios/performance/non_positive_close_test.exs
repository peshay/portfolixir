defmodule Portfolixir.Portfolios.Performance.NonPositiveCloseTest do
  # The walk reads a stored close of 0 or below as no price, as it reads a
  # day without a close (#1473, ADR-0051's amendment of 2026-11-21). Every
  # expected figure was recomputed in Python's `decimal` at 34 digits.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StoredRows, only: [store_close!: 3, store_close!: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      delivery!: 6,
      deposit!: 3,
      put_quote!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      split!: 3,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Bands
  alias Portfolixir.Portfolios.Performance.Contribution
  alias Portfolixir.Portfolios.Performance.Movers
  alias Portfolixir.Portfolios.RiskMetrics

  @today ~D[2026-11-12]
  @one_day {:range, @today, @today}
  @two_days {:range, ~D[2026-11-11], @today}

  # A fund named after its row, held since October. No price comes with the
  # delivery unless the row books one.
  defp held!(world, name, row) do
    fund = create_security!(name: name, ticker: nil, currency: row[:currency] || "EUR")
    booked = if row[:booked_at], do: [price: row[:booked_at]], else: []
    delivery!(world, "inbound_delivery", fund, row[:units] || "1", ~D[2026-10-01], booked)

    for {date, close} <- row[:closes] || [],
        do: put_quote!(fund, date, close, row[:source] || "manual")

    fund
  end

  defp contribution!(portfolio_id, period) do
    {:ok, read} = Contribution.for_portfolio(portfolio_id, period: period, today: @today)
    read
  end

  # Contribution, start value, end value, unvalued days, their reason, valued
  # days, by the fund's name.
  defp rows(read) do
    Map.new(read.positions, fn row ->
      {row.name,
       {digits(row.contribution), digits(row.start_value), digits(row.end_value),
        row.unvalued_days, row.unvalued_reason, row.valued_days}}
    end)
  end

  # Every read the walk feeds, for each period, without the instant it was
  # computed at.
  defp reads(portfolio_id, periods) do
    walk = Performance.analysis(portfolio_id, today: @today)

    per_period =
      for period <- periods do
        opts = [period: period, today: @today]
        {:ok, performance} = Performance.for_portfolio(portfolio_id, opts)
        {:ok, contribution} = Contribution.for_portfolio(portfolio_id, opts)
        {:ok, bands} = Bands.for_portfolio(portfolio_id, [level: :security] ++ opts)

        for {name, read} <- [performance: performance, contribution: contribution, bands: bands],
            do: {name, period, MemoProbe.figures(read)}
      end

    [{:walk, MemoProbe.figures(walk)} | per_period]
  end

  # User story (#1473, ADR-0051's amendment of 2026-11-21):
  # As the operator reading a contribution row,
  # I want a stored close of 0 or below read as no price, wherever it stands,
  # so that a feed's placeholder never reads as a total loss.
  #
  # Acceptance criteria:
  # - The last close above 0 carries over it, rebased where a split follows;
  #   without one the day has no price.
  # - Every read the walk feeds is what it was before the placeholder landed.
  test "a placeholder close moves no figure of any read" do
    table = [
      {"on the window's last day",
       closes: [{~D[2026-11-10], "10"}, {~D[2026-11-11], "12"}],
       placeholder: {~D[2026-11-12], "0"},
       read: @two_days,
       row: {"2", "10", "12", 0, nil, 2}},
      {"below 0, between two closes",
       closes: [{~D[2026-11-10], "10"}, {~D[2026-11-12], "11"}],
       placeholder: {~D[2026-11-11], "-5"},
       read: @two_days,
       row: {"1", "10", "11", 0, nil, 2}},
      # The day before the window is the start value's day.
      {"on the start value's day",
       closes: [{~D[2026-11-10], "10"}, {~D[2026-11-12], "11"}],
       placeholder: {~D[2026-11-11], "0"},
       read: @one_day,
       row: {"1", "10", "11", 0, nil, 1}},
      # A window's walk starts on that day; its last close is looked up apart,
      # after the first booking and before it.
      {"before the start value's day",
       closes: [{~D[2026-11-08], "10"}, {~D[2026-11-12], "11"}],
       placeholder: {~D[2026-11-10], "0"},
       read: @one_day,
       row: {"1", "10", "11", 0, nil, 1}},
      {"before the first booking",
       closes: [{~D[2026-09-08], "10"}, {~D[2026-11-12], "11"}],
       placeholder: {~D[2026-09-10], "0"},
       read: @one_day,
       row: {"1", "10", "11", 0, nil, 1}},
      # Nothing prices 10 November, the start value's day.
      {"the only close before the window",
       closes: [{~D[2026-11-11], "10"}, {~D[2026-11-12], "11"}],
       placeholder: {~D[2026-11-05], "0"},
       read: @two_days,
       row: {"11", "0", "11", 1, :no_price, 2}},
      # 10 / 2 = 5 carries: 4 x 5.5 - 2 x 10 = 2.
      {"on the day of a split",
       units: "2",
       closes: [{~D[2026-11-10], "10"}, {~D[2026-11-12], "5.5"}],
       split: ~D[2026-11-11],
       placeholder: {~D[2026-11-11], "0"},
       read: @two_days,
       row: {"2", "20", "22", 0, nil, 2}},
      {"on the start value's day, before a split",
       units: "2",
       closes: [{~D[2026-11-09], "10"}, {~D[2026-11-12], "5.5"}],
       split: ~D[2026-11-12],
       placeholder: {~D[2026-11-11], "0"},
       read: @one_day,
       row: {"2", "20", "22", 0, nil, 1}},
      # A provider's 5 is already adjusted for the split, a raw 10.
      {"on the start value's day, before a split, from a provider",
       units: "2",
       source: "auto",
       closes: [{~D[2026-11-09], "5"}, {~D[2026-11-12], "5.5"}],
       split: ~D[2026-11-12],
       placeholder: {~D[2026-11-11], "0"},
       read: @one_day,
       row: {"2", "20", "22", 0, nil, 1}}
    ]

    world = base_world()

    funds =
      for {name, row} <- table do
        fund = held!(world, name, row)
        if row[:split], do: split!(fund, row[:split], {2, 1})
        {fund, row}
      end

    periods = [@one_day, @two_days, "max"]
    before = reads(world.portfolio.id, periods)

    for {fund, row} <- funds do
      {date, close} = row[:placeholder]
      store_close!(fund, date, close, row[:source] || "manual")
    end

    read = Map.new([@one_day, @two_days], &{&1, rows(contribution!(world.portfolio.id, &1))})

    assert for({name, row} <- table, do: {name, read[row[:read]][name]}) ==
             for({name, row} <- table, do: {name, row[:row]})

    assert reads(world.portfolio.id, periods) == before
  end

  # A retired security's carried close is no measurement while no newer
  # close is stored (#610); a 0 after its sale is no newer close.
  test "a 0 after a retired security's sale is no close beyond it" do
    world = base_world()
    fund = create_security!(name: "Retired Fund", ticker: nil)
    deposit!(world, "100", ~D[2026-10-01])
    buy!(world, fund, quantity: "2", price: "10", date: ~D[2026-10-02])
    put_quotes!(fund, [{~D[2026-10-05], "11"}])
    # A buy after the feed stopped: its price replaces the carried close.
    buy!(world, fund, quantity: "1", price: "15", date: ~D[2026-11-03])
    sell!(world, fund, quantity: "3", price: "14", date: ~D[2026-11-05])
    {:ok, _retired} = Catalog.update_security(Actor.owner_ui(), fund, %{is_retired: true})

    periods = ["max", {:range, ~D[2026-11-01], @today}]
    before = reads(world.portfolio.id, periods)
    store_close!(fund, ~D[2026-11-10], "0")
    assert reads(world.portfolio.id, periods) == before
  end

  # User story (#1473, ADR-0051 §10):
  # As the operator reading a contribution row,
  # I want the days on which nothing above 0 prices a position counted and
  # named,
  # so that a position the walk cannot value is never read as valued.
  #
  # Acceptance criteria:
  # - Read for 11 and 12 November; the start value's day, the 10th, counts
  #   among the unvalued days.
  # - No price comes before no rate; a close above 0 without a rate is
  #   no_rate, also with a 0 stored after it, and the position contributes
  #   from its currency's first rate on.
  # - An acquisition booked at 0 is no price; a sale at 0, a write-off, is one
  #   and values the units kept at 0 (ADR-0010). Both keep the mark until the
  #   first close.
  # - The read of a view agrees with the portfolio's.
  test "the days without a price above 0 are counted by their reason" do
    table = [
      {"its only close is 0", placeholder: ~D[2026-11-11], row: {"0", "0", "0", 3, :no_price, 0}},
      {"its only close is 0, in a currency without a rate",
       currency: "USD", placeholder: ~D[2026-11-11], row: {"0", "0", "0", 3, :no_price, 0}},
      {"a close and then a 0, in a currency without a rate",
       currency: "USD",
       closes: [{~D[2026-11-09], "10"}],
       placeholder: ~D[2026-11-11],
       row: {"0", "0", "0", 3, :no_rate, 0}},
      # 10 HKD / 2 = 5 EUR on the 12th, which enter with the rate (#1690).
      {"a close and then a 0, before the currency's first rate",
       currency: "HKD",
       closes: [{~D[2026-11-09], "10"}],
       placeholder: ~D[2026-11-11],
       row: {"0", "0", "5", 2, :no_rate, 1}},
      {"booked at 0 until its first close",
       booked_at: "0", closes: [{~D[2026-11-12], "10"}], row: {"10", "0", "10", 2, :no_price, 1}},
      # 6 of 10 units are kept.
      {"4 written off at 0 until its first close",
       units: "10",
       booked_at: "100",
       written_off: "4",
       closes: [{~D[2026-11-12], "10"}],
       row: {"60", "0", "60", 2, :no_price, 1}}
    ]

    world = base_world()

    for {name, row} <- table do
      fund = held!(world, name, row)
      if row[:placeholder], do: store_close!(fund, row[:placeholder], "0")

      if row[:written_off],
        do: sell!(world, fund, quantity: row[:written_off], price: "0", date: ~D[2026-11-02])
    end

    put_rate!("HKD", ~D[2026-11-12], "2")

    {:ok, in_view} =
      Contribution.for_view(view!("All", :all).id, period: @two_days, today: @today)

    for {scope, read} <- [
          portfolio: contribution!(world.portfolio.id, @two_days),
          view: in_view
        ] do
      assert {scope, rows(read)} ==
               {scope, Map.new(table, fn {name, row} -> {name, row[:row]} end)}
    end

    # What the walk counts for the unvalued days is 0: 5 + 10 + 60 on the 12th
    # alone.
    walk = Performance.analysis(world.portfolio.id, today: @today)
    assert walk.daily |> Enum.take(-3) |> Enum.map(&digits(&1.value)) == ~w(0 0 75)
  end

  # User story (AGENTS.md, "Every metric … must state its computation basis",
  # the treatment of gaps):
  # As the agent checking a figure the walk feeds,
  # I want its basis to say what is no price and which observation is the
  # day's price,
  # so that I can tell why such a day carries the close before it.
  test "every basis read from the walk says what prices a day" do
    world = base_world()
    held!(world, "Basis Fund", closes: [{~D[2026-11-10], "10"}, {~D[2026-11-12], "11"}])
    pid = world.portfolio.id
    opts = [period: @two_days, today: @today]

    {:ok, performance} = Performance.for_portfolio(pid, opts)
    {:ok, bands} = Bands.for_portfolio(pid, [level: :security] ++ opts)
    {:ok, ttwror_bands} = Bands.for_portfolio(pid, [level: :security, scale: :ttwror] ++ opts)
    {:ok, movers} = Movers.read(view!("All", :all).id, "day", today: @today)
    risk = RiskMetrics.for_portfolio(pid, [], as_of: @today)

    no_price = "a stored close of 0 or below is not a price"
    newest = "a security's price on a day is its newest observation"
    bookings = "a priced buy or sell of the walked portfolio"

    for {name, read, sentences} <- [
          {"performance", performance, [no_price, newest, bookings]},
          {"contribution", contribution!(pid, @two_days), [no_price, newest, bookings]},
          {"bands", bands, [no_price, newest, bookings]},
          {"movers", movers.contribution, [no_price, newest, bookings]},
          {"bands on the ttwror scale", ttwror_bands, [no_price]},
          {"risk metrics", risk, [no_price]}
        ],
        sentence <- sentences do
      assert read.computation_basis.gaps =~ sentence, "#{name}: #{sentence}"
    end
  end
end
