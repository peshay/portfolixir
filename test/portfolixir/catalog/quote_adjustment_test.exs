defmodule Portfolixir.Catalog.QuoteAdjustmentTest do
  # The split adjustment of stored closes as a pure rule (AR-2: engines
  # compute, the shell loads). What the database reads hand to it is in
  # `quotes_split_adjustment_test.exs`.
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Catalog.Quote
  alias Portfolixir.Catalog.QuoteAdjustment
  alias Portfolixir.Catalog.Security

  # Ten new shares for one old, and a month later one new for three old.
  @split %{date: ~D[2026-02-01], ratio: {10, 1}}
  @reverse %{date: ~D[2026-03-01], ratio: {1, 3}}

  # User story (ADR-0028 §2, issue #590):
  # As a local portfolio maintainer,
  # I want every stored quote source mapped to an explicit basis — raw or
  # provider mirror — with no catch-all clause,
  # so that adding a quote source without declaring its basis fails tests
  # instead of silently guessing (the double-adjustment trap, AR-7 spirit).
  #
  # Acceptance criteria:
  # - A manual close and the trade-price fallback are raw; a synced close
  #   mirrors the provider, which adjusts its own history.
  # - A security set to treat its quotes as raw makes every source raw.
  # - Every source a quote may have has a basis; another one raises.
  test "the basis follows from the source and the security's own setting" do
    mirror = :provider_mirror

    rows = [
      {"manual", :raw, :raw},
      {:trade, :raw, :raw},
      {"auto", mirror, :raw},
      {"coingecko", mirror, :raw},
      {"portfolio_performance", mirror, :raw}
    ]

    bases =
      for {source, _basis, _forced} <- rows do
        {source, QuoteAdjustment.basis(source, %Security{}),
         QuoteAdjustment.basis(source, %Security{treat_quotes_as_raw: true})}
      end

    assert bases == rows
  end

  test "every source a quote may have has a basis" do
    for source <- Quote.sources() do
      assert {source, QuoteAdjustment.basis(source, %Security{}) in [:raw, :provider_mirror]} ==
               {source, true}
    end
  end

  test "an undeclared source raises instead of guessing a basis" do
    assert_raise FunctionClauseError, fn ->
      QuoteAdjustment.basis("new_provider", %Security{})
    end
  end

  # User story (ADR-0028 §2/§5, issue #590):
  # As a local portfolio maintainer whose security split,
  # I want raw stored closes displayed divided by the cumulative ratio of all
  # strictly-later splits while provider closes pass through unchanged,
  # so that the chart is continuous on every basis and no series is ever
  # double-adjusted — with the stored values untouched (NFR-2).
  #
  # Acceptance criteria:
  # - A raw close before a split is divided by its ratio; one of the split's
  #   own day is already in the new shares.
  # - Several later splits compound exactly, as one pair of integers; a
  #   reverse split multiplies earlier closes up.
  # - A provider close stays the stored value itself, digit for digit, and so
  #   does a raw one no split follows.
  test "a raw close is divided by the splits after it, a provider's never" do
    rows = [
      {"raw, before the split", "100.00", ~D[2026-01-31], :raw, [@split], "10"},
      {"raw, on its day", "10.00", ~D[2026-02-01], :raw, [@split], :as_stored},
      {"raw, after it", "10.50", ~D[2026-02-02], :raw, [@split], :as_stored},
      {"raw, before both", "100", ~D[2026-01-15], :raw, [@split, @reverse], "30"},
      {"raw, between the two", "10", ~D[2026-02-15], :raw, [@split, @reverse], "30"},
      {"a provider's, before it", "10.00", ~D[2026-01-31], :provider_mirror, [@split], :as_stored}
    ]

    shown =
      for {name, close, day, basis, events, _shown} <- rows do
        display = QuoteAdjustment.display_close(Decimal.new(close), day, basis, events)
        {name, close, day, basis, events, value(display, close)}
      end

    assert shown == rows
  end

  test "a series keeps its stored closes and adjusts each row by its own basis" do
    split = [%{@split | ratio: {2, 1}}]

    # Rows as {day, stored close, source}, answers as {close, basis, adjusted}.
    rows = [
      {"both sources around the split", split,
       [
         {~D[2026-01-30], "100", "manual"},
         {~D[2026-01-31], "50", "coingecko"},
         {~D[2026-02-01], "50", "coingecko"},
         {~D[2026-02-02], "51", "manual"}
       ],
       [
         {"50", :raw, true},
         {"50", :provider_mirror, false},
         {"50", :provider_mirror, false},
         {"51", :raw, false}
       ]},
      {"a manual row between a provider's", split,
       [
         {~D[2026-01-20], "50", "coingecko"},
         {~D[2026-01-25], "101", "manual"},
         {~D[2026-01-31], "51", "coingecko"}
       ],
       [
         {"50", :provider_mirror, false},
         {"50.5", :raw, true},
         {"51", :provider_mirror, false}
       ]},
      {"no split", [], [{~D[2026-01-30], "100", "manual"}], [{"100", :raw, false}]}
    ]

    for {name, events, stored, shown} <- rows do
      quotes =
        for {day, close, source} <- stored,
            do: %{date: day, close: Decimal.new(close), source: source}

      series = QuoteAdjustment.adjust_series(quotes, events, %Security{})

      assert {name, Enum.map(series, &{&1.date, &1.stored_close, &1.source})} ==
               {name, Enum.map(quotes, &{&1.date, &1.close, &1.source})}

      assert {name, Enum.map(series, &{digits(&1.close), &1.basis, &1.adjusted?})} ==
               {name, shown}
    end
  end

  # User story (ADR-0028 §2, issue #590):
  # As a consumer of the valuation and performance walks,
  # I want the price a close had on its own day, and a carried price moved
  # across the splits it passes,
  # so that a daily walk values every day in that day's own number of shares,
  # whichever source priced it.
  #
  # Acceptance criteria:
  # - A provider close before a split is multiplied back to the price traded
  #   that day; a raw close already is that price, digit for digit.
  # - A price carried from one day to another is divided by every split after
  #   the first day, up to and including the second.
  test "the price traded on a close's own day" do
    rows = [
      {"a provider's, before the split", "10", ~D[2026-01-31], :provider_mirror, "100"},
      {"a provider's, on its day", "10.00", ~D[2026-02-01], :provider_mirror, :as_stored},
      {"raw, before the split", "100.00", ~D[2026-01-31], :raw, :as_stored}
    ]

    traded =
      for {name, close, day, basis, _traded} <- rows do
        raw = QuoteAdjustment.raw_close(Decimal.new(close), day, basis, [@split])
        {name, close, day, basis, value(raw, close)}
      end

    assert traded == rows
  end

  test "a carried price is divided by the splits it passes" do
    carry =
      &(Decimal.new("100")
        |> QuoteAdjustment.rebase_close(&1, &2, [@split, @reverse])
        |> value("100"))

    assert carry.(~D[2026-01-31], ~D[2026-03-01]) == "30"
    assert carry.(~D[2026-01-31], ~D[2026-02-28]) == "10"
    assert carry.(~D[2026-02-01], ~D[2026-02-28]) == :as_stored
  end

  # User story (ADR-0028 §2 trade-price-fallback era, issue #590):
  # As a local portfolio maintainer whose security has no quotes,
  # I want the latest-own-trade-price fallback treated as raw basis and
  # divided by the cumulative ratio of splits effective after the trade date,
  # so that a pre-split trade price never values a post-split position at the
  # unsplit price.
  test "a trade price is divided by the splits after the trade" do
    rows = [
      {"before the split", "100", ~D[2026-01-15], "10"},
      {"on its day", "10.00", ~D[2026-02-01], :as_stored}
    ]

    shown =
      for {name, price, day, _shown} <- rows do
        display = QuoteAdjustment.display_trade_price(Decimal.new(price), day, [@split])
        {name, price, day, value(display, price)}
      end

    assert shown == rows
  end

  # User story (ADR-0028 §2 UX-DR11, issue #590):
  # As a user reading the security chart and its chart-as-table,
  # I want the series' basis stated,
  # so that I know whether I look at split-adjusted raw rows, a
  # provider-adjusted mirror, or a mix.
  test "a series is labelled raw, the provider's, mixed or empty" do
    raw = [%{basis: :raw}, %{basis: :raw}]
    provider = [%{basis: :provider_mirror}]

    assert QuoteAdjustment.series_basis(raw) == :raw
    assert QuoteAdjustment.series_basis(provider) == :provider_mirror
    assert QuoteAdjustment.series_basis(raw ++ provider) == :mixed
    assert QuoteAdjustment.series_basis([]) == :empty
  end

  # User story (ADR-0028 §2 misclassification guard, issue #590; E17
  # closing-act review, finding 9):
  # As a maintainer about to book a split,
  # I want the preview to check the stored closes around the effective date
  # against the basis their source implies,
  # so that a contradiction warns me before a silent double adjustment, and
  # closes that can tell nothing say so instead of implying a clean check.
  #
  # Acceptance criteria:
  # - Raw closes that jump by the ratio, and a provider's that do not, are
  #   consistent; the other two contradict their basis. A reverse split jumps
  #   the other way.
  # - The nearest close before the day and the nearest from it on are
  #   compared, each at most 14 days away.
  # - A missing close, or one of zero, on either side gives no verdict.
  test "the closes around a split confirm or contradict their basis" do
    consistent = &%{status: :consistent, expected_basis: &1, observed: &2}
    contradiction = &%{status: :contradiction, expected_basis: &1, observed: &2}
    insufficient = &%{status: :insufficient_quotes, expected_basis: &1, observed: nil}
    mirror = :provider_mirror

    # Closes as {days after the split's day, close}.
    rows = [
      {"raw with a jump", "manual", {10, 1}, [{-2, "100"}, {0, "10"}], consistent.(:raw, :jump)},
      {"raw without one", "manual", {10, 1}, [{-2, "10"}, {0, "10.2"}],
       contradiction.(:raw, :continuous)},
      {"a provider's without one", "coingecko", {10, 1}, [{-2, "10"}, {0, "10.2"}],
       consistent.(mirror, :continuous)},
      {"a provider's with a jump", "coingecko", {10, 1}, [{-2, "100"}, {0, "10"}],
       contradiction.(mirror, :jump)},
      {"raw with a reverse jump", "manual", {1, 3}, [{-2, "30"}, {0, "90"}],
       consistent.(:raw, :jump)},
      {"a provider's without a reverse one", "coingecko", {1, 3}, [{-2, "30"}, {0, "31"}],
       consistent.(mirror, :continuous)},
      {"several, the nearest count", "manual", {10, 1},
       [{-9, "10"}, {-1, "100"}, {1, "10"}, {9, "100"}], consistent.(:raw, :jump)},
      {"each 14 days away", "manual", {10, 1}, [{-14, "100"}, {14, "10"}],
       consistent.(:raw, :jump)},
      {"one 15 days before", "manual", {10, 1}, [{-15, "100"}, {0, "10"}], insufficient.(nil)},
      {"one 15 days after", "manual", {10, 1}, [{-1, "100"}, {15, "10"}], insufficient.(nil)},
      {"a zero before", "manual", {10, 1}, [{-2, "0"}, {0, "10"}], insufficient.(:raw)},
      {"a zero after", "manual", {10, 1}, [{-2, "100"}, {0, "0"}], insufficient.(:raw)},
      {"none after", "manual", {10, 1}, [{-2, "100"}], insufficient.(nil)},
      {"none before", "manual", {10, 1}, [{0, "10"}], insufficient.(nil)},
      {"none at all", "manual", {10, 1}, [], insufficient.(nil)}
    ]

    verdicts =
      for {name, source, ratio, closes, _verdict} <- rows do
        quotes =
          for {days, close} <- closes do
            %{date: Date.add(@split.date, days), close: Decimal.new(close), source: source}
          end

        {name, source, ratio, closes,
         QuoteAdjustment.basis_check(quotes, @split.date, ratio, %Security{})}
      end

    assert verdicts == rows
  end

  # `:as_stored` for the stored value itself, its digits for one worked out:
  # a value that is equal but written anew is the second.
  defp value(result, stored),
    do: if(result == Decimal.new(stored), do: :as_stored, else: digits(result))
end
