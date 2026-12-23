defmodule PortfolixirWeb.Dashboard.MoversCardTest do
  # The widget „Tops und Flops“ drawn from literal reads, without a page:
  # its words, dates, counts and marks (DESIGN.md → the card „Tops und
  # Flops“; ADR-0061 §9; ADR-0062). The rows, their order and their figures
  # against GET /api/v1/movers are
  # test/portfolixir_web/live/dashboard_lists_l_test.exs; S and M on the
  # review seed dashboard_anatomy_kinds_test.exs; the period that picks the
  # window dashboard_period_test.exs; the card on the default view
  # dashboard_test.exs; a read that fails dashboard_section_failure_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, text: 1, text: 2, text: 3, texts: 2]

  alias PortfolixirWeb.Dashboard.MoversCard
  alias PortfolixirWeb.Dashboard.Widget

  @start_on ~D[2026-03-31]
  @end_on ~D[2026-04-30]

  # A ranked security: its price return over two closes.
  defp price(id, name, return, start_date \\ @start_on, end_date \\ @end_on),
    do: %{
      security: %{id: id, name: name},
      return: Decimal.new(return),
      start: %{date: start_date},
      end: %{date: end_date}
    }

  # A ranked position: its contribution, held at the window's end and valued
  # on each day unless `marks` say otherwise.
  defp contribution(id, name, amount, marks \\ []),
    do:
      Enum.into(marks, %{
        security: %{id: id, name: name},
        contribution: Decimal.new(amount),
        held_at_end: true,
        unvalued_days: 0
      })

  # One side of a read as `Movers.read/3` answers it; `answered` counts the
  # listed rows unless more are ranked than listed.
  defp ranking(highest, lowest, unanswered \\ %{}, answered \\ nil),
    do: %{
      answered: answered || length(highest) + length(lowest),
      highest: highest,
      lowest: lowest,
      unanswered: unanswered
    }

  # A read of the month over Everything with one row a half, each part
  # replaced by `parts`.
  defp read(parts \\ []) do
    %{
      window: "month",
      start_on: @start_on,
      end_on: @end_on,
      view_id: nil,
      price_return:
        ranking([price(1, "Synthetic Climber", "0.125")], [price(2, "Synthetic Share", "-0.031")]),
      contribution:
        Map.merge(
          %{from: ~D[2026-04-01], to: @end_on},
          ranking(
            [contribution(1, "Synthetic Climber", "1250.5")],
            [contribution(2, "Synthetic Share", "-31")]
          )
        )
    }
    |> Map.merge(Map.new(parts))
  end

  defp contributions(ranking, days \\ %{from: ~D[2026-04-01], to: @end_on}),
    do: Map.merge(days, ranking)

  # The card at `size` over `result`, as the page draws it.
  defp card(result, opts \\ []) do
    {size, opts} = Keyword.pop(opts, :size, "L")
    {view_name, opts} = Keyword.pop(opts, :view_name)
    [item] = Widget.items([item("movers", size, 1, 1)], nil, [])
    loaded = if is_map(result), do: %{result: result, view_name: view_name}, else: result

    assigns = %{item: item, window: "month", card: loaded}
    (&MoversCard.card/1) |> render_component(Map.merge(assigns, Map.new(opts))) |> document()
  end

  defp role(name), do: "[data-role='movers-#{name}']"

  # User story:
  # As the operator reading what moved,
  # I want each row to say which closes it compares where that is not plain,
  # and one line to count what has no figure and why,
  # so that no security is missing without a word.
  #
  # Acceptance criteria:
  # - On „Day“ a price row names its two closes; on another window it names
  #   its last close where that is before the window's end, else nothing.
  # - Under the price returns one line counts the securities without one,
  #   with each reason that occurs; under the contributions one line a
  #   reason, „on its day“ on „Day“ and „in the period“ elsewhere. With
  #   nothing unanswered there is no line.
  test "a window's rows name their closes, its lines count what has no figure" do
    friday = ~D[2026-04-24]
    monday = ~D[2026-04-27]
    reasons = %{no_close_at_start: 1, no_close_at_end: 2, no_fx_rate: 1, one_close_only: 3}

    rows = [
      {"day", {friday, monday}, %{no_close_at_end: 1}, %{no_valuation: 1, zero_contribution: 2},
       "2026-04-24 → 2026-04-27", ["1 without a price return: 1 without a recent close"],
       [
         "1 position not valued on any day of the period",
         "2 positions without a contribution on their day"
       ]},
      {"day", {friday, monday}, %{}, %{zero_contribution: 1}, "2026-04-24 → 2026-04-27", [],
       ["1 position without a contribution on its day"]},
      {"month", {@start_on, @end_on}, reasons, %{no_valuation: 2, zero_contribution: 1}, "",
       [
         "7 without a price return: 1 without a close at the start, " <>
           "2 without a recent close, 1 without an exchange rate, 3 with one close only"
       ],
       [
         "2 positions not valued on any day of the period",
         "1 position without a contribution in the period"
       ]},
      {"1y", {@start_on, monday}, %{no_fx_rate: 0}, %{no_valuation: 0, zero_contribution: 3},
       "last close 2026-04-27", [], ["3 positions without a contribution in the period"]}
    ]

    for {window, {first, last}, price_reasons, money_reasons, dates, price_lines, money_lines} <-
          rows do
      page =
        card(
          read(
            window: window,
            price_return:
              ranking([price(1, "Synthetic Climber", "0.1", first, last)], [], price_reasons),
            contribution:
              contributions(
                ranking([contribution(1, "Synthetic Climber", "10")], [], money_reasons)
              )
          )
        )

      assert {window, dates, price_lines, money_lines} ==
               {window, page |> texts(role("dates")) |> Enum.join(),
                texts(page, role("return-count")), texts(page, role("contribution-count"))}
    end
  end

  # User story:
  # As the operator handing somebody a figure of the card,
  # I want its ⓘ to name the view, the window with its dates and the
  # currency,
  # so that the figure can be found again.
  #
  # Acceptance criteria:
  # - A window names the close before it and its last day; „Day“ says that
  #   each security counts from its own previous close and on which day the
  #   contribution falls, or leaves the day out where no position has one.
  # - The view's name stands in it, „Everything“ without a view.
  test "the basis names the view, the window with its dates and the currency" do
    day = %{from: ~D[2026-04-30], to: ~D[2026-04-30]}
    none = %{from: nil, to: nil}
    only = ranking([contribution(1, "Synthetic Climber", "10")], [])

    for {window, days, view_name, basis} <- [
          {"month", day, nil,
           "View Everything · Month: close 2026-03-31 to 2026-04-30 · in EUR, from stored closes and bookings"},
          {"quarter", day, "Synthetic Default View",
           "View Synthetic Default View · Quarter: close 2026-03-31 to 2026-04-30 · in EUR, from stored closes and bookings"},
          {"day", day, nil,
           "View Everything · Day: since each security's previous close, the dates at the row; contribution on 2026-04-30 · in EUR"},
          {"day", none, "Synthetic Default View",
           "View Synthetic Default View · Day: since each security's previous close, the dates at the row · in EUR"}
        ] do
      page =
        card(read(window: window, contribution: contributions(only, days)), view_name: view_name)

      assert text(page, role("basis")) == basis
    end

    assert Enum.map(~w(day week month quarter ytd 1y decade), &MoversCard.window_label/1) ==
             ["Day", "Week", "Month", "Quarter", "YTD", "1Y", nil]
  end

  # User story (DESIGN.md → the privacy mode):
  # As the operator with the privacy mode on,
  # I want the card to keep its percentages, its order and its bars and hide
  # every amount,
  # so that the glance stays useful on a screen others can see.
  #
  # Acceptance criteria:
  # - Every contribution is the app's mask, no digit of it on the page; the
  #   order, its sign's class and its bar's width (against the largest
  #   listed, which fills 45 %) stay.
  # - The price returns and the count lines read as without the mode.
  test "the privacy mode hides the amounts and keeps the order, the bars and the percentages" do
    rows = [
      {"Synthetic Climber", "1250.5", "is-positive", "width: 45.0%"},
      {"Synthetic Steady", "312.63", "is-positive", "width: 11.3%"},
      {"Synthetic Share", "-625.25", "is-negative", "width: 22.5%"}
    ]

    [first, second, third] =
      for {{name, amount, _class, _bar}, id} <- Enum.with_index(rows, 1),
          do: contribution(id, name, amount)

    result =
      read(contribution: contributions(ranking([first, second], [third], %{no_valuation: 1})))

    PortfolixirWeb.PrivacyMode.put(true)
    page = card(result, privacy_mode: true)
    masked = Floki.find(page, "#{role("contribution")} #{role("row")}")

    assert Enum.map(masked, fn row ->
             {text(row, "[data-name-slot]"), attribute(row, role("figure"), "class"),
              attribute(row, ".widget-bar__fill", "style")}
           end) == for({name, _amount, class, bar} <- rows, do: {name, class, bar})

    for row <- masked do
      assert [_mask] = Floki.find(row, "#{role("figure")} .pf-mask")
      refute text(row, role("figure")) =~ ~r/\d/
    end

    assert texts(page, "#{role("return")} #{role("figure")}") == ["+12.5%", "-3.1%"]

    assert texts(page, role("contribution-count")) == [
             "1 position not valued on any day of the period"
           ]
  end

  # User story:
  # As the operator whose view holds nothing yet, or whose window has no
  # figure,
  # I want the card to keep its frame and say so in one sentence,
  # so that an empty list is not mistaken for a quiet market.
  #
  # Acceptance criteria:
  # - While the read runs the body is its skeleton, marked busy.
  # - A read that holds nothing says „No holdings in this view.“; one whose
  #   securities all lack a figure says „No figure in this period.“ and why,
  #   on each side at L and once at S and M.
  # - Neither draws a row, a half or the switch.
  test "a card that reads, holds nothing or has no figure says so" do
    nothing = ranking([], [])
    without = ranking([], [], %{no_fx_rate: 2})

    empty = read(price_return: nothing, contribution: contributions(nothing))

    no_figure =
      read(
        price_return: without,
        contribution: contributions(ranking([], [], %{no_valuation: 2}))
      )

    for size <- ~w(S M L) do
      loading = card(nil, size: size)
      assert attribute(loading, role("skeleton"), "aria-busy") == "true"

      assert empty |> card(size: size) |> texts("#{role("empty")}, #{role("none")}") ==
               ["No holdings in this view."]

      assert no_figure |> card(size: size) |> texts("#{role("empty")}, #{role("none")}") ==
               List.duplicate("No figure in this period.", if(size == "L", do: 2, else: 1))

      for page <- [loading, card(empty, size: size), card(no_figure, size: size)] do
        assert text(page, "h2") == "Tops and flops"
        assert Floki.find(page, "#{role("row")}, [data-half]") == []
      end

      assert Floki.find(card(empty, size: size), role("switch")) == []
    end

    assert no_figure |> card() |> texts(role("rest")) == [
             "2 without a price return: 2 without an exchange rate",
             "2 positions not valued on any day of the period"
           ]
  end

  # User story:
  # As the operator reading the app in German,
  # I want the card in German and one ranking at a time, switched in its
  # head,
  # so that it reads like the rest of the Overview and fits its tile.
  #
  # Acceptance criteria:
  # - Its title, its two rankings, their halves (the contribution's with
  #   the currency its amounts leave out), „verkauft“ and the days at zero
  #   are German.
  # - The switch holds „Kursrendite“, checked, and „Beitrag“, two radio
  #   buttons under one name of this widget's.
  # - On „Tag“ the first close leaves out its year where both closes are of
  #   one year, and keeps it across a turn of the year.
  test "the card reads in German, its rankings behind the head's switch" do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    page =
      card(
        read(
          window: "day",
          price_return:
            ranking(
              [price(1, "Synthetic Climber", "0.125", ~D[2026-04-24], ~D[2026-04-27])],
              [price(2, "Synthetic Share", "-0.031", ~D[2025-12-30], ~D[2026-01-02])]
            ),
          contribution:
            contributions(
              ranking(
                [
                  contribution(1, "Synthetic Climber", "1250.5",
                    held_at_end: false,
                    unvalued_days: 1
                  )
                ],
                [contribution(2, "Synthetic Share", "-31", unvalued_days: 12)]
              )
            )
        )
      )

    assert text(page, "h2") == "Tops und Flops"
    assert texts(page, "h3") == ["Kursrendite", "Beitrag"]

    assert texts(page, "h4") == [
             "Höchste",
             "Niedrigste",
             "Höchste · in EUR",
             "Niedrigste · in EUR"
           ]

    assert texts(page, role("dates")) == ["24.04. → 27.04.2026", "30.12.2025 → 02.01.2026"]
    assert texts(page, role("sold")) == ["verkauft"]
    assert texts(page, role("unvalued-mark")) == ["1 Tag mit 0", "12 Tage mit 0"]

    switch = node!(page, ".widget__head #{role("switch")}")
    assert text(switch) == "Kursrendite Beitrag"

    assert for(
             input <- Floki.find(switch, "input[type='radio']"),
             do:
               {hd(Floki.attribute(input, "name")), hd(Floki.attribute(input, "value")),
                Floki.attribute(input, "checked") != []}
           ) == [{"movers-side", "return", true}, {"movers-side", "contribution", false}]
  end

  # User story:
  # As the operator who opens Wealth after reading the card,
  # I want the card to say when Wealth is on another view than the one it
  # ranks,
  # so that I do not compare two views' contributions and wonder why they
  # differ.
  #
  # Acceptance criteria:
  # - Where the view Wealth remembers is not the card's, one sentence behind
  #   ⓘ names both, each name set apart from the sentence (`<bdi>`); where
  #   it is the card's, or the window has no day of contributions, there is
  #   none.
  # - No link leaves the card but its rows' links to their securities.
  test "the card names Wealth's view where it is another" do
    chosen = %{id: 7, name: "Synthetic Chosen View"}
    default = %{id: 8, name: "Synthetic Default View"}
    undated = Map.merge(read().contribution, %{from: nil, to: nil})

    for {remembered, view, parts, names} <- [
          {chosen, nil, [], ["Synthetic Chosen View", "Everything"]},
          {nil, default, [], ["Everything", "Synthetic Default View"]},
          {default, default, [], nil},
          {nil, nil, [], nil},
          {chosen, nil, [contribution: undated], nil}
        ] do
      page =
        card(read([view_id: view && view.id] ++ parts),
          active_view: remembered,
          view_name: view && view.name
        )

      case names do
        nil ->
          assert Floki.find(page, role("wealth-view")) == []

        [wealth, card] ->
          assert text(page, role("wealth-view"), sep: "") ==
                   "Wealth is currently scoped to the view “#{wealth}”; this card shows “#{card}”."

          assert texts(page, "#{role("wealth-view")} bdi") == names
      end

      assert page |> Floki.attribute("a", "href") |> Enum.uniq() == [
               "/securities/1",
               "/securities/2"
             ]
    end
  end

  # User story:
  # As the operator reading the card at L,
  # I want as many rows a half as the tile holds whole and a line for the
  # rest,
  # so that no row is cut and none is dropped without a word.
  #
  # Acceptance criteria:
  # - A half has room for seven rows without a second line. A row's dates
  #   take half a row more, „sold“ and the days at zero half a row each, on
  #   lines of their own; the first row that does not fit ends the half.
  # - The line under the ranking counts what is ranked and not drawn, first
  #   of its parts; where every ranked row is drawn it says no „more“.
  test "a half draws the rows that fit, and a line counts the rest" do
    sold = [held_at_end: false]
    zero = [unvalued_days: 12]
    late = ~D[2026-04-29]

    money = fn marks ->
      for {m, id} <- Enum.with_index(marks, 1), do: contribution(id, "S", "10", m)
    end

    prices = fn ends ->
      for {e, id} <- Enum.with_index(ends, 1), do: price(id, "S", "0.1", @start_on, e)
    end

    times = &List.duplicate/2

    for {name, side, rows, window, drawn} <- [
          {"five plain", :contribution, money.(times.([], 5)), "month", 5},
          {"nine plain", :contribution, money.(times.([], 9)), "month", 7},
          {"four sold, then plain", :contribution, money.(times.(sold, 4) ++ times.([], 5)),
           "month", 5},
          {"sold with days at zero", :contribution, money.(times.(sold ++ zero, 4)), "month", 3},
          {"days at zero alone", :contribution, money.(times.(zero, 9)), "month", 4},
          {"nine at the window's end", :price, prices.(times.(@end_on, 9)), "month", 7},
          {"nine with an earlier close", :price, prices.(times.(late, 9)), "month", 4},
          {"nine on Day", :price, prices.(times.(@end_on, 9)), "day", 4}
        ] do
      ranked = ranking(rows, Enum.take(rows, 1), %{}, length(rows) + 1)

      {part, role, more} =
        case side do
          :price ->
            {[price_return: ranked], "return", "with a price return"}

          :contribution ->
            {[contribution: contributions(ranked)], "contribution", "with a contribution"}
        end

      page = card(read([window: window] ++ part))
      half = "[data-role='movers-#{role}'] [data-half='highest'] li"
      rest = length(rows) - drawn

      assert {name, length(texts(page, half <> " " <> role("row"))), length(texts(page, half))} ==
               {name, drawn, drawn}

      assert {name, texts(page, "[data-role='movers-#{role}'] #{role("rest")}")} ==
               {name, if(rest > 0, do: ["#{rest} more #{more}"], else: [])}
    end

    assert MoversCard.limit() == 7
  end

  # User story:
  # As the operator whose fund had no price for days of the window, or who
  # sold a position in it,
  # I want the row to say so beside its figure,
  # so that I read a gain as made of days at zero and a sold position as
  # sold, neither hidden.
  #
  # Acceptance criteria:
  # - A position sold in the window is marked „sold“, one valued at zero on
  #   some days with their number; a plain row has no mark, and a price row
  #   neither.
  # - Each row links to its security and has its whole name in its tooltip;
  #   its figure is signed, in its sign's colour as it reads (an amount that
  #   rounds to zero has none), its bar as long as its amount against the
  #   largest listed, which fills 45 %.
  test "a row marks a sold position and its days at zero, its figure and bar signed" do
    rows = [
      {contribution(1, "Synthetic Late Fund", "400.00", unvalued_days: 363),
       {"+400.00", "is-positive", ["width: 9.4%"], [], ["363 days at zero"]}},
      {contribution(2, "Synthetic Sold Fund", "200", held_at_end: false, unvalued_days: 1),
       {"+200.00", "is-positive", ["width: 4.7%"], ["sold"], ["1 day at zero"]}},
      {contribution(3, "Synthetic Still Fund", "0.004"), {"0.00", "", [], [], []}},
      {contribution(4, "Synthetic Share", "-1916.5"),
       {"-1,916.50", "is-negative", ["width: 45.0%"], [], []}}
    ]

    {highest, lowest} = rows |> Enum.map(&elem(&1, 0)) |> Enum.split(3)
    page = card(read(contribution: contributions(ranking(highest, lowest))))
    drawn = Floki.find(page, "#{role("contribution")} #{role("row")}")
    assert length(drawn) == 4

    for {row, {entry, {figure, class, bar, sold, zero}}} <- Enum.zip(drawn, rows) do
      assert Floki.attribute(row, "href") == ["/securities/#{entry.security.id}"]
      assert Floki.attribute(row, "[title]:not([data-role])", "title") == [entry.security.name]

      assert {text(row, "[data-name-slot]"), text(row, role("figure")),
              to_string(attribute(row, role("figure"), "class")),
              Floki.attribute(row, ".widget-bar__fill", "style"), texts(row, role("sold")),
              texts(row, role("unvalued-mark"))} ==
               {entry.security.name, figure, class, bar, sold, zero}
    end

    prices = Floki.find(page, "#{role("return")} #{role("row")}")

    assert Enum.map(prices, &attribute(&1, role("figure"), "class")) == [
             "num is-positive",
             "num is-negative"
           ]

    assert Enum.map(prices, &attribute(&1, ".widget-bar__fill", "style")) == [
             "width: 45.0%",
             "width: 11.2%"
           ]

    assert texts(
             page,
             "#{role("return")} #{role("sold")}, #{role("return")} #{role("unvalued-mark")}"
           ) == []
  end
end
