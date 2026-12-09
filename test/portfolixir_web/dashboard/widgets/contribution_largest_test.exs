defmodule PortfolixirWeb.Dashboard.Widgets.ContributionLargestTest do
  # Sprint 38's closing act (the D1 lens; the code is Sprint 36's, C3's
  # diff reaches it): „Beitrag je Position“ scales every signed bar against
  # the largest amount listed, which fills 45 % of its track. A Decimal is
  # a struct, and `Enum.max/2` without the Decimal module compares structs
  # by their fields (coefficient first), so 400.00 (coefficient 40000)
  # beat 1916.5 (coefficient 19165) and every bar but one overflowed its
  # track. The review seed's amounts all carry two places, which hid it.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.Dashboard.Widgets.Contribution

  # User story: as the operator reading „Beitrag je Position“, I want the
  # longest bar to belong to the largest contribution, so that the bars
  # compare the amounts I read beside them.
  #
  # Acceptance criteria:
  # - The largest is taken by value, whatever places each amount carries,
  #   and a loss counts by its amount.
  # - No row gives nil.
  test "the largest contribution is the largest by value, not by its fields" do
    rows =
      Enum.map(~w(400.00 1916.5 -2100 12.345), &%{contribution: Decimal.new(&1)})

    assert Decimal.equal?(Contribution.largest(rows), Decimal.new("2100"))
    assert Decimal.equal?(Contribution.largest(Enum.take(rows, 2)), Decimal.new("1916.5"))
    assert Contribution.largest([]) == nil
  end
end
