defmodule PortfolixirWeb.Dashboard.Widgets.PositionsTest do
  # The module of the section „Positionen“, called without a page: Wealth and
  # the widget draw its one table. That table against the API's rows is
  # test/portfolixir_web/live/dashboard_holdings_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, text: 1]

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

  # One position as the read gives it, `changes` over a security at its cost.
  defp position(changes) do
    Map.merge(
      %{
        security_id: 1,
        security_name: "Level Test Works",
        securities_account_name: "Home Depot",
        twin_id: nil,
        isin: nil,
        wkn: "LTW002",
        currency_code: "EUR",
        quantity: Decimal.new("10"),
        avg_cost: Decimal.new("50"),
        latest_price: Decimal.new("50"),
        price_source: :quote,
        base_market_value: Decimal.new("500"),
        base_market_currency: "EUR",
        base_unvalued_reason: nil,
        unrealized_pnl_abs: Decimal.new("0"),
        unrealized_pnl_pct: Decimal.new("0")
      },
      changes
    )
  end

  defp table(rows, columns) do
    document(
      render_component(&Positions.table/1, rows: rows, columns: columns, base_currency: "EUR")
    )
  end

  # Each row's cells, as their text and their classes.
  defp cells(table) do
    for row <- Floki.find(table, "tbody [data-role='holdings-position']") do
      for cell <- Floki.find(row, "td"),
          do: {text(cell), cell |> Floki.attribute("class") |> List.first()}
    end
  end

  # User story (Sprint 32 closing act, PR 2, coverage):
  # As the operator who picks WKN, currency and the P&L columns,
  # I want each cell as the holdings read gives it, a loss in the loss
  # colour and a position at its cost unsigned,
  # so that the table reads alike in every column.
  #
  # Acceptance criteria:
  # - Each row's WKN and currency are the read's for that security.
  # - A position quoted below its cost reads its P&L and P&L % as a loss
  #   (`is-negative`), one above it as a gain (`is-positive`), one at its
  #   cost flat (`is-flat`), as the read's zero.
  # - With these five columns the table is rows under 820 px
  #   (`data-rows="wide"`).
  test "WKN, currency and the P&L columns read as the holdings read gives them" do
    loser =
      position(%{
        security_name: "Falling Test Works",
        wkn: "FTW001",
        currency_code: "USD",
        unrealized_pnl_abs: Decimal.new("-200"),
        unrealized_pnl_pct: Decimal.new("-0.2")
      })

    gainer =
      position(%{
        security_name: "Rising Test Works",
        wkn: nil,
        unrealized_pnl_abs: Decimal.new("50"),
        unrealized_pnl_pct: Decimal.new("0.1")
      })

    table =
      table(
        [loser, position(%{}), gainer],
        ~w(security wkn currency unrealized_pnl_abs unrealized_pnl_pct)
      )

    assert attribute(table, "table", "data-rows") == "wide"

    assert cells(table) == [
             [
               {"Falling Test Works", "cell-name"},
               {"FTW001", nil},
               {"USD", nil},
               {"-200.00 USD", "num is-negative"},
               {"-20.0%", "num is-negative"}
             ],
             [
               {"Level Test Works", "cell-name"},
               {"LTW002", nil},
               {"EUR", nil},
               {"0.00 EUR", "num is-flat"},
               {"0.0%", "num is-flat"}
             ],
             [
               {"Rising Test Works", "cell-name"},
               {"", nil},
               {"EUR", nil},
               {"+50.00 EUR", "num is-positive"},
               {"+10.0%", "num is-positive"}
             ]
           ]
  end

  # User story (#1366 line 7):
  # As the operator reading the positions,
  # I want a coupon such as „4,00 %“ kept on one line in the name column,
  # so that a name never breaks between the figure and its percent sign.
  #
  # Acceptance criteria:
  # - The table Wealth and the widget „Positionen“ draw binds „4,00“ to „%“
  #   with a no-break space; a percent sign after a word keeps its space.
  test "a percent in a security's name never breaks from its figure" do
    for {stored, drawn} <- [
          {"Larkspur Rail AG 4,00 % Anleihe 2031", "Larkspur Rail AG 4,00\u00A0% Anleihe 2031"},
          {"Hundert % Fonds", "Hundert % Fonds"}
        ] do
      table = table([position(%{security_name: stored})], ["security"])
      assert cells(table) == [[{drawn, "cell-name"}]]
    end
  end
end
