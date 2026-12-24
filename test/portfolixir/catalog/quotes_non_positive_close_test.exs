defmodule Portfolixir.Catalog.QuotesNonPositiveCloseTest do
  # #1473, ADR-0051's amendment of 2026-11-21, item 1: "One rule for every
  # price read in the app." What the securities list makes of such a close
  # is in quotes_metrics_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [store_close!: 3]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Catalog.Quotes

  # User story (#1473):
  # As the code that prices a day from the stored closes,
  # I want a read of the positive ones to compare the stored decimal and to
  # count its limit after the filter,
  # so that neither the smallest price is lost nor a placeholder uses up the
  # limit.
  test "a positive read skips every close of 0 or below, then counts its limit" do
    fund = create_security!(name: "Edge Fund", ticker: nil)
    to = ~D[2026-11-12]

    for {date, close} <- [
          {~D[2026-11-08], "0.000001"},
          {~D[2026-11-09], "-0.000001"},
          {~D[2026-11-10], "0.000000"},
          {~D[2026-11-11], "0"}
        ],
        do: store_close!(fund, date, close)

    days = fn opts -> Enum.map(Quotes.range(fund.id, ~D[2026-11-01], to, opts), & &1.date.day) end

    assert days.(positive: true) == [8]
    assert days.(positive: true, limit: 1) == [8]
    assert days.([]) == [8, 9, 10, 11]

    assert Quotes.at_or_before(fund.id, to, positive: true).date == ~D[2026-11-08]
    assert Quotes.at_or_before(fund.id, to).date == ~D[2026-11-11]
  end
end
