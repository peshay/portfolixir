defmodule PortfolixirWeb.Dashboard.Widgets.PositionsTest do
  # The module of the section „Positionen“, called without a page. Its table
  # against Wealth's and the API's is
  # test/portfolixir_web/live/dashboard_holdings_widgets_test.exs.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.Dashboard.Widgets.Positions

  # User story:
  # As the operator who picks more of the positions' columns,
  # I want the table to turn to its rows on every tile the picked columns do
  # not fit,
  # so that it scrolls sideways at no width.
  #
  # Acceptance criteria:
  # - Up to three columns the table is rows under 440 px (`""`), four to six
  #   under 820 px (`"wide"`), seven to eleven, every column the picker has,
  #   under 1340 px (`"wider"`): the widths the columns take in the wider of
  #   the page's two fonts.
  test "the table turns to rows on a wider tile the more columns are picked" do
    every =
      Positions.choose(
        ~w(depot security isin wkn currency quantity avg_cost latest_price market_value
           unrealized_pnl_abs unrealized_pnl_pct)
      )

    classes = for n <- 1..length(every), do: {n, Positions.rows_class(Enum.take(every, n))}

    assert classes ==
             Enum.map(1..3, &{&1, ""}) ++
               Enum.map(4..6, &{&1, "wide"}) ++ Enum.map(7..11, &{&1, "wider"})
  end
end
