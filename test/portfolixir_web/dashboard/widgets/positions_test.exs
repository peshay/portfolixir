defmodule PortfolixirWeb.Dashboard.Widgets.PositionsTest do
  # The module of the section „Positionen“, called without a page. Its list against the API's rows is
  # test/portfolixir_web/live/dashboard_holdings_widgets_test.exs; what a browser
  # makes of it is measured by test/browser/dashboard_widths_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, text: 1, text: 2]

  alias PortfolixirWeb.Dashboard.Widgets.Positions
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # One position as the read gives it, `changes` over a security at its cost.
  defp position(changes) do
    Map.merge(
      %{
        security_id: 1,
        security_name: "Level Test Works",
        securities_account_id: 7,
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
        base_weight: Decimal.new("0.25"),
        base_unvalued_reason: nil,
        unrealized_pnl_abs: Decimal.new("0"),
        unrealized_pnl_pct: Decimal.new("0")
      },
      changes
    )
  end

  defp list(rows, columns) do
    document(
      render_component(&Positions.table/1,
        rows: rows,
        columns: Positions.columns(columns, rows),
        base_currency: "EUR"
      )
    )
  end

  defp texts(doc, selector), do: doc |> Floki.find(selector) |> Enum.map(&text/1)

  # An entry's figures, as the eye reads them and with the colour they have.
  defp cells(list, entry) do
    for cell <- Floki.find(list, "tbody tr[id$='-#{entry}'] td") do
      tone = cell |> attribute_of("class") |> String.split() |> Enum.find(&(&1 =~ "is-"))
      {cell |> Floki.filter_out(".whole-amount__exact") |> text(), tone}
    end
  end

  defp attribute_of(node, name), do: node |> Floki.attribute(name) |> List.first("")

  # User story (ADR-0062, third amendment of 2027-01-01, point 10; board
  # ux-design-2027-01-01-sprint46/03 ①):
  # As the operator who opens „Positionen“ for the first time,
  # I want each position's value and share, then its quantity and its result,
  # so that I see what weighs most without choosing a column first.
  #
  # Acceptance criteria:
  # - Before a pick the columns are value, share, quantity, result and result
  #   in percent; where the positions lie in several depots each is named, and
  #   in one depot none is.
  # - A pick is shown as it is, in the picker's order, and so is one stored
  #   before these columns; a name is no choice, because every position has it.
  # - A pick of nothing, and one of no known column, is no pick.
  test "before a pick the list shows value, share, quantity and result" do
    here = position(%{})
    there = position(%{securities_account_id: 8, securities_account_name: "Other Depot"})

    first = ~w(market_value weight quantity unrealized_pnl_abs unrealized_pnl_pct)
    assert Positions.columns(nil, [here, here]) == first
    assert Positions.columns(nil, [here, there]) == first ++ ["depot"]
    assert Positions.columns(nil, []) == first

    for {stored, chosen} <- [
          {~w(depot security quantity), ~w(quantity depot)},
          {~w(wkn market_value), ~w(market_value wkn)},
          {["security"], nil},
          {["nothing", ""], nil},
          {[], nil}
        ] do
      assert {stored, Positions.choose(stored)} == {stored, chosen}
      assert Positions.columns(chosen, [here, there]) == (chosen || first ++ ["depot"])
    end

    list = list([here], nil)

    assert texts(list, "thead th") ==
             ["Position", "Value EUR", "Share %", "Quantity", "Result EUR", "Result %"]

    assert cells(list, "7-1") == [
             {"500", nil},
             {"25.0", nil},
             {"10", nil},
             {"0", nil},
             {"0.0", nil}
           ]

    assert texts(list, ".entries__note") == []
  end

  # User story (the amendment's point 3; plan D-9):
  # As the operator who reads the list down,
  # I want the largest position first and what has no value last,
  # so that the order says what the first figure says.
  test "the largest value stands first, what has none last, then by name" do
    rows =
      for {name, value, id} <- [
            {"Cobalt", "10", 1},
            {"Birch", nil, 2},
            {"Delta", "900", 3},
            {"Alder", nil, 4},
            {"Ember", "10", 5}
          ],
          do:
            position(%{
              security_id: id,
              security_name: name,
              base_market_value: value && Decimal.new(value)
            })

    assert for(row <- Positions.sort(rows), do: row.security_name) ==
             ~w(Delta Cobalt Ember Alder Birch)
  end

  # User story:
  # As the operator on a phone, whose list shows one figure an entry,
  # I want that figure to be the value, or the next that says how much,
  # so that a list in my own columns still leads with what weighs.
  test "the value leads, without it the share, then the quantity, then the first column" do
    for {columns, lead} <- [
          {~w(quantity weight market_value isin), "Value EUR"},
          {~w(quantity weight isin), "Share %"},
          {~w(unrealized_pnl_abs quantity), "Quantity"},
          {~w(wkn isin), "ISIN"},
          {~w(depot), "Value EUR"}
        ] do
      list = list([position(%{isin: "XSWPOSTE0018"})], columns)
      assert {columns, attribute(list, "tbody td[data-lead]", "data-label")} == {columns, lead}
    end
  end

  # User story:
  # As the operator who picks more of the positions' columns,
  # I want the list to become a table only in a tile that holds them,
  # so that it scrolls sideways at no width and no figure is cut.
  #
  # Acceptance criteria:
  # - The columns before a pick are a table from a tile of 600 px, with the
  #   figures of a depot of seven digits.
  # - Each further column, a longer figure and a currency beside each result
  #   move that width up, so that they fit it in the wider of the page's two
  #   fonts; a depot stands under the name and moves nothing.
  # - In the privacy mode every amount and quantity takes what the bar over it
  #   takes, so the width tells no figure's length; the columns still count.
  test "the table begins at a wider tile the more its columns take" do
    first = Positions.columns(nil, [])

    from = fn rows, columns ->
      [style] =
        rows |> list(columns) |> Floki.find("[data-role='entries']") |> Floki.attribute("style")

      [_all, width] = Regex.run(~r/--entries-table-from: (\d+)/, style)
      String.to_integer(width)
    end

    usual =
      position(%{
        base_market_value: Decimal.new("1364836.71"),
        quantity: Decimal.new("1630.628"),
        unrealized_pnl_abs: Decimal.new("185886.74"),
        unrealized_pnl_pct: Decimal.new("10.288")
      })

    assert from.([usual], first) == 600
    assert from.([usual], first ++ ["depot"]) == 600

    steps =
      for n <- 5..10,
          do: from.([usual], Enum.take(first ++ ~w(avg_cost latest_price currency isin wkn), n))

    assert steps == Enum.sort(steps) and hd(steps) == 600 and List.last(steps) > 800

    abroad = position(%{security_id: 2, currency_code: "USD"})
    long = position(%{security_id: 3, quantity: Decimal.new("123456789.12345678")})
    all = first ++ ["avg_cost"]
    assert from.([usual, abroad], all) > from.([usual], all)
    assert from.([usual, long], first) > 600

    PrivacyMode.put(true)
    assert from.([usual, long], all) == from.([usual], all)
    assert from.([usual], first) == 600
    assert from.([usual], all ++ ~w(latest_price isin wkn)) > 600
  after
    PrivacyMode.put(false)
  end

  # User story (Sprint 32 closing act, PR 2, coverage; the amendment's point 2):
  # As the operator who picks WKN, currency and the result,
  # I want each figure as the holdings read gives it, its unit once, and a
  # loss in the loss colour,
  # so that the list reads alike in every column.
  #
  # Acceptance criteria:
  # - A column's unit stands in its head where every position has the same;
  #   where the securities' currencies differ each price and result names its
  #   own, and the value, which is in the base currency, does not.
  # - A result is whole with its sign and its colour, one of zero has neither;
  #   the exact amount is its tooltip.
  test "a unit stands once in the head, or beside each figure where they differ" do
    loser =
      position(%{
        security_id: 2,
        wkn: "FTW001",
        currency_code: "USD",
        unrealized_pnl_abs: Decimal.new("-200.4"),
        unrealized_pnl_pct: Decimal.new("-0.2")
      })

    gainer =
      position(%{
        security_id: 3,
        wkn: nil,
        unrealized_pnl_abs: Decimal.new("50"),
        unrealized_pnl_pct: Decimal.new("0.1")
      })

    columns = ~w(market_value latest_price unrealized_pnl_abs unrealized_pnl_pct currency wkn)
    mixed = list([loser, position(%{}), gainer], columns)

    assert texts(mixed, "thead th") ==
             ["Position", "Value EUR", "Result", "Result %", "Latest price", "Currency", "WKN"]

    assert cells(mixed, "7-2") == [
             {"500", nil},
             {Format.signed_whole_money(Decimal.new("-200")) <> " USD", "is-negative"},
             {Format.signed_percent(Decimal.new("-0.2")), "is-negative"},
             {"50.00 USD", nil},
             {"USD", nil},
             {"FTW001", nil}
           ]

    assert cells(mixed, "7-1") == [
             {"500", nil},
             {"0 EUR", nil},
             {"0.0", nil},
             {"50.00 EUR", nil},
             {"EUR", nil},
             {"LTW002", nil}
           ]

    assert cells(mixed, "7-3") == [
             {"500", nil},
             {"+50 EUR", "is-positive"},
             {"+10.0", "is-positive"},
             {"50.00 EUR", nil},
             {"EUR", nil},
             {"—", nil}
           ]

    assert Format.signed_decimal(Decimal.new("-200.4"), 2) in titles(mixed)

    one = list([position(%{}), gainer], columns)

    assert texts(one, "thead th") ==
             [
               "Position",
               "Value EUR",
               "Result EUR",
               "Result %",
               "Latest price EUR",
               "Currency",
               "WKN"
             ]

    assert {"+50", "is-positive"} in cells(one, "7-3")
  end

  defp titles(list), do: list |> Floki.find("td [title]") |> Floki.attribute("title")

  # User story (#1332, board 02 ① of 2026-11-02; the S22 closing act, S3):
  # As the operator whose total leaves a position out,
  # I want the reason where its value would stand, and a price that is no
  # quote named,
  # so that I learn why without opening another page.
  #
  # Acceptance criteria:
  # - A position without a price and one without an exchange rate say so in
  #   the value's place and, whole in the tooltip, that they are in no total.
  # - A trade's price has its date under it.
  # - A position on no cost has a dash for its result in percent, whose reason
  #   a tooltip and a screen reader have.
  test "a missing figure says why, and a trade's price says it is one" do
    unpriced =
      position(%{
        latest_price: nil,
        base_market_value: nil,
        base_weight: nil,
        unrealized_pnl_abs: nil,
        unrealized_pnl_pct: nil
      })

    columns = ~w(market_value weight latest_price unrealized_pnl_abs unrealized_pnl_pct)
    list = list([unpriced], columns)

    assert cells(list, "7-1") ==
             [
               {"no price", nil},
               {"—", nil},
               {"—", nil},
               {"—", nil},
               {"no price", nil}
             ]

    assert "no price · not in the total" in titles(list)

    abroad =
      position(%{base_market_value: nil, base_weight: nil, base_unvalued_reason: :missing_fx})

    assert [{"no exchange rate", nil}, {"—", nil}] =
             cells(list([abroad], ~w(market_value weight)), "7-1")

    traded =
      position(%{
        price_source: :trade,
        price_date: ~D[2025-03-14],
        unrealized_pnl_abs: Decimal.new("5"),
        unrealized_pnl_pct: nil
      })

    list = list([traded], ~w(market_value latest_price unrealized_pnl_pct))
    assert texts(list, "td .entries__line") == ["Trade price · 2025-03-14"]
    assert "No return: no cost basis" in titles(list)
    assert text(list, "td [title='No return: no cost basis']") == "— no return, no cost basis"
  end

  # User story (#1366 line 7; #1057, pick J6.2 A):
  # As the operator reading the positions,
  # I want a coupon such as „4,00 %“ kept whole in a name, and what tells two
  # securities of one name apart after it, whole,
  # so that no name breaks between a figure and its sign, and a phone's
  # ellipsis does not cut the one thing that differs.
  test "a name keeps its percent, and its twin's identifier stands after it" do
    for {stored, drawn} <- [
          {"Larkspur Rail AG 4,00 % Anleihe 2031", "Larkspur Rail AG 4,00\u00A0% Anleihe 2031"},
          {"Hundert % Fonds", "Hundert % Fonds"}
        ] do
      list = list([position(%{security_name: stored})], ["market_value", "quantity"])
      assert texts(list, "tbody th button [data-name-slot]") == [drawn]
      assert texts(list, ".entries__note") == []
    end

    twin = position(%{twin_id: {:isin, "XSWPOSTE0018"}})

    for {columns, depot} <- [
          {~w(market_value quantity), []},
          {~w(market_value quantity depot), ["Home Depot"]}
        ] do
      list = list([twin], columns)
      assert texts(list, "tbody th button .twin-id") == ["ISIN XSWPOSTE0018"]
      assert texts(list, "tbody .entries__note") == depot
    end
  end
end
