defmodule Portfolixir.Portfolios.Performance.SplitBasisTest do
  # The walk across a split (ADR-0028 §2, §5): each day is valued in the basis
  # its quote was stored in, as traded or adjusted by the provider. Every figure
  # is derived by hand.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_days!: 3,
      create_security!: 1,
      put_quote!: 4,
      split!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Portfolios.Performance

  # The walk's end values and the return chained up to each day.
  defp series(world, today, opts \\ []) do
    {:ok, walk} = Performance.for_portfolio(world.portfolio.id, [today: today] ++ opts)

    {Enum.map(walk.series, &digits(&1.value)),
     Enum.map(walk.series, &digits(&1.cumulative_ttwror)), digits(walk.net_external_flows)}
  end

  # User story (ADR-0028 §2, §5; issue #590):
  # As a maintainer of a security that split in the real world,
  # I want every day valued in the basis of the quote that prices it,
  # so that booking the split leaves no jump in the series, whoever stored the
  # closes.
  #
  # Acceptance criteria:
  # - A provider's closes are divided by the later split already; a manual one
  #   stands as traded, also between them. Both read the same series.
  # - A close carried across the split's day is rebased with the quantity.
  test "a split leaves no jump, whoever stored the closes" do
    # 10 units at 100 become 100 at 10; 5 % up on the last day.
    risen = {~w(1000 1000 1000 1050), ~w(0 0 0 0.05), "1000"}

    table = [
      {"a provider's, adjusted",
       [coingecko: "10", coingecko: "10", coingecko: "10", coingecko: "10.5"], risen},
      {"manual ones, as traded", [manual: "100", manual: "100", manual: "10", manual: "10.5"],
       risen},
      {"a manual one among a provider's", [auto: "10", manual: "100", auto: "10", auto: "10.5"],
       risen},
      {"a manual one, carried", [manual: "100"], {~w(1000 1000 1000 1000), ~w(0 0 0 0), "1000"}}
    ]

    read =
      for {name, closes, _series} <- table do
        world = base_world()
        security = create_security!(ticker: nil)
        book_days!(world, security, [{~D[2026-01-05], deposit: "1000", buy: {"10", "100"}}])

        for {{source, close}, day} <- Enum.with_index(closes),
            do: put_quote!(security, Date.add(~D[2026-01-05], day), close, to_string(source))

        split!(security, ~D[2026-01-07], {10, 1})
        {name, series(world, ~D[2026-01-08])}
      end

    assert read == for({name, _closes, series} <- table, do: {name, series})
  end

  # User story (ADR-0028 §2, issue #590):
  # As a maintainer whose portfolio sold out of a security before another
  # portfolio's split was booked,
  # I want the security-level split events to drive the pricing basis even
  # without a split row in this portfolio's own ledger,
  # so that the held era's valuation is not halved by the provider's later
  # back-adjustment.
  test "a portfolio without a split row of its own still prices the days it held as traded" do
    held = base_world()
    sold = base_world(name: "Sold")
    security = create_security!(ticker: nil)

    book_days!(held, security, [{~D[2026-01-05], buy: {"10", "100"}}])

    book_days!(sold, security, [
      {~D[2026-01-05], deposit: "1000", buy: {"10", "100"}},
      {~D[2026-01-07], sell: {"10", "110"}}
    ])

    for {day, close} <- [{~D[2026-01-05], "50"}, {~D[2026-01-06], "50"}, {~D[2026-01-07], "55"}],
        do: put_quote!(security, day, close, "auto")

    rows = split!(security, ~D[2026-01-09], {2, 1})
    assert Enum.map(rows, & &1.portfolio_id) == [held.portfolio.id]

    assert {~w(1000 1000 1100), _returns, _flows} = series(sold, ~D[2026-01-07])
  end

  # User story (ADR-0028, ADR-0019):
  # As a maintainer who reads a view of the cash alone, or books a full sale
  # after the split that followed it,
  # I want the split to leave what does not hold the security as it is,
  # so that a split elsewhere never costs me the read.
  test "a split moves nothing where no unit is held" do
    # 1000 of 2000 go into 10 units on the 5th; the split is of the 7th.
    booked = fn ->
      world = base_world()
      security = create_security!(ticker: nil)
      book_days!(world, security, [{~D[2026-01-05], deposit: "2000", buy: {"10", "100"}}])
      split!(security, ~D[2026-01-07], {2, 1})
      Map.put(world, :security, security)
    end

    world = booked.()
    cash_alone = view_over!([], [world.cash])

    assert {~w(1000 1000 1000 1000), ~w(0 0 0 0), "1000"} ==
             series(world, ~D[2026-01-08], view: cash_alone.id)

    late = booked.()
    book_days!(late, late.security, [{~D[2026-01-06], sell: {"10", "110"}}])

    assert {~w(2000 2100 2100 2100), ~w(0 0.05 0.05 0.05), "2000"} ==
             series(late, ~D[2026-01-08])
  end
end
