defmodule PortfolixirWeb.Dashboard.Widgets.MonthlyReturnsTest do
  # The module of the widget „Rendite je Monat“, drawn without a page: every
  # figure against GET /api/v1/performance?calendar=true, and the shade, the
  # marks and the words a cell and the foot carry. The switch on a page is
  # test/portfolixir_web/live/dashboard_monthly_returns_test.exs; the widths and
  # the contrast of every shade are test/browser/dashboard_months_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_days!: 3,
      create_security!: 1,
      deposit!: 4,
      put_rate!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.KeyFigures
  alias PortfolixirWeb.Dashboard.Widgets.MonthlyReturns
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  # A text of this sprint, whose German the catalogue gets with the sprint's last
  # commit.
  defp said(msgid, bindings),
    do: Gettext.gettext(PortfolixirWeb.Gettext, msgid, bindings)

  defp tile("full"), do: Map.put(tile("row"), :full, true)
  defp tile(size), do: [item("monthly_returns", size, 1, 1)] |> Widget.items(nil, []) |> hd()

  defp draw(card, size, unit) do
    document(render_component(&MonthlyReturns.widget/1, item: tile(size), card: card, unit: unit))
  end

  # The years an L holds.
  @years_l 6

  # Invented figures over seven calendar years: a fund bought in the middle of a
  # November, sold and paid out in a February, bought again in an October.
  defp invested! do
    world = base_world()
    fund = create_security!(ticker: nil)
    year = Clock.today().year
    on = fn back, month, day -> Date.new!(year - back, month, day) end

    book_days!(world, fund, [
      {on.(6, 11, 15), deposit: "1000", buy: {"10", "100"}, close: "100"},
      {on.(5, 12, 30), close: "112.5"},
      {on.(4, 6, 30), close: "97"},
      {on.(3, 3, 31), close: "131.4"},
      {on.(1, 1, 31), close: "128"},
      {on.(1, 2, 14), sell: {"10", "126"}},
      {on.(1, 10, 6), deposit: "900", buy: {"7.5", "120"}, close: "120"},
      {on.(1, 12, 30), close: "124.05"}
    ])

    book_cash!(world, "removal", "1260", on.(1, 2, 14))
    world
  end

  # A row as the eye reads it: the year, its twelve cells, its own figure.
  defp rows(drawn) do
    for row <- Floki.find(drawn, "[data-role='months-table'] tbody tr") do
      shown = Floki.filter_out(row, ".visually-hidden")

      {text(shown, "[data-role='months-year']"), texts(shown, "[data-role='months-figure']"),
       text(shown, "[data-role='months-total']")}
    end
  end

  defp decimal(nil), do: nil
  defp decimal(amount), do: Decimal.new(amount)

  # What the API answers for a month or a year, as a cell writes it.
  defp figure(%{"return" => nil}, "percent"), do: "–"
  defp figure(%{"return" => return}, "percent"), do: Format.signed_percent(decimal(return))
  defp figure(%{"result" => nil}, "money"), do: "–"
  defp figure(%{"result" => result}, "money"), do: Format.signed_decimal(decimal(result), 0)

  defp expected(calendar, unit) do
    [from, to] = for key <- ~w(start_date end_date), do: Date.from_iso8601!(calendar[key])

    for %{"year" => year, "months" => months} = whole <- calendar["years"] do
      cells =
        for month <- 1..12 do
          first = Date.new!(year, month, 1)

          if Date.after?(first, to) or Date.before?(Date.end_of_month(first), from),
            do: "",
            else: figure(months["#{month}"], unit)
        end

      {"#{year}", cells, figure(whole, unit)}
    end
  end

  # User story (ADR-0063 §1; board ux-design-2027-01-01-sprint46/01 ⑦):
  # As the operator asking how my months went,
  # I want each month and each year of my performance in one table, in per cent
  # or in money,
  # so that the good and the bad ones stand side by side, with the figures my
  # agent reads.
  #
  # Acceptance criteria:
  # - Each cell is the month's return or result of GET /api/v1/performance with
  #   calendar=true, and the year's figure the year's; the newest year first.
  # - The head of the years' figures names their unit, and no figure repeats it.
  # - „Zeile“ draws every year, an L the newest six, and its foot counts the
  #   others.
  # - A month in which nothing was held reads „–“; one before the first booking
  #   or after today is empty.
  test "every figure is the performance's, a cell a month" do
    invested!()
    calendar = api_data("/api/v1/performance", calendar: "true")["calendar"]
    card = MonthlyReturns.read(nil)
    assert length(calendar["years"]) == 7

    for {unit, sign} <- [{"percent", "%"}, {"money", "€"}],
        {size, years} <- [{"row", 7}, {"full", 7}, {"L", @years_l}] do
      drawn = draw(card, size, unit)
      answer = calendar |> expected(unit) |> Enum.take(years)

      assert {size, unit, rows(drawn)} == {size, unit, answer}
      assert text(drawn, "[data-role='months-total-head']") == "Jahr " <> sign

      assert {size, text(drawn, "[data-role='months-foot']") =~ "frühere"} ==
               {size, years < 7}
    end

    gap = for {_year, cells, _total} <- expected(calendar, "percent"), "–" <- cells, do: :gap
    assert length(gap) == 7
  end

  defp months(given) do
    gap = %{return: nil, result: nil, partial: nil}

    for month <- 1..12, into: %{} do
      case given[month] do
        nil ->
          {month, gap}

        {return, result} ->
          {month, %{gap | return: decimal(return), result: decimal(result)}}

        {return, result, days} ->
          {month,
           %{
             return: decimal(return),
             result: decimal(result),
             partial: %{days: days, days_in_month: 31}
           }}
      end
    end
  end

  # A card of one year, 2025, with the months given as `{return, result}`.
  defp card(given, opts \\ []) do
    %{
      start_date: Keyword.get(opts, :from, ~D[2025-01-01]),
      end_date: Keyword.get(opts, :to, ~D[2025-12-31]),
      base_currency: Keyword.get(opts, :currency, "EUR"),
      years: [
        %{year: 2025, return: decimal("0.1"), result: decimal("10"), months: months(given)}
      ]
    }
  end

  defp steps(drawn), do: Floki.attribute(drawn, "[data-role='months-cell']", "data-step")

  # Acceptance criteria (ADR-0063 §1, „fixed steps“; board ①, the shade):
  # - The shade follows the month's return as displayed, in six steps: up to 1,
  #   2, 4, 6 and 10 %, and above. A figure displayed as 0 has none.
  # - In money the steps stay; the colour follows the sign of the amount in whole
  #   units, also where the table stands in thousands or millions and the month
  #   reads 0,0 there: in a tile under 600 px the shade is all a month shows.
  # - A result without a return has no shade.
  # - The year has none.
  test "a shade is the return's step, its colour the sign of the figure shown" do
    # Month by month: the return, the result, the step in per cent and in money.
    table = [
      {"0.0004", "4", nil, nil},
      {"0.0005", "5", "rise-1", "rise-1"},
      {"0.0104", "9", "rise-1", "rise-1"},
      {"0.0105", "9", "rise-2", "rise-2"},
      {"-0.02", "-9", "fall-2", "fall-2"},
      {"-0.0206", "-9", "fall-3", "fall-3"},
      {"0.041", "9", "rise-4", "rise-4"},
      {"-0.061", "-9", "fall-5", "fall-5"},
      {"-0.101", "-9", "fall-6", "fall-6"},
      # Money paid in between: the return and the result of one month may differ.
      {"0.03", "-9", "rise-3", "fall-3"},
      {"0.03", "0.4", "rise-3", nil},
      {nil, "-9", nil, nil}
    ]

    card =
      table
      |> Enum.with_index(1)
      |> Map.new(fn {{return, result, _percent, _money}, month} -> {month, {return, result}} end)
      |> card()

    for {unit, at} <- [{"percent", 2}, {"money", 3}] do
      drawn = draw(card, "L", unit)
      wanted = for row <- table, step = elem(row, at), do: step

      assert {unit, steps(drawn)} == {unit, wanted}
      assert attribute(drawn, "[data-role='months-total']", "data-step") == nil
    end

    millions = card(%{1 => {"0.05", "1700000"}, 2 => {"-0.009", "-40040"}, 3 => {"0.016", "0.4"}})
    drawn = draw(millions, "L", "money")
    figures = drawn |> texts("[data-role='months-figure']") |> Enum.take(3)
    assert {figures, steps(drawn)} == {["+1,7", "0,0", "0,0"], ["rise-4", "fall-1"]}
  end

  # Acceptance criteria (ADR-0063 §1, „partial months“):
  # - A month the walk covers in part is named under the table and says its days
  #   to a screen reader and in its tooltip; without one nothing stands there.
  # - The tooltip holds both figures of the month, the money to the cent.
  # - The foot says that the years are whole, whatever period stands above.
  test "a month in part is named, and every cell says both figures" do
    drawn =
      %{3 => {"0.021", "204.5", 17}, 4 => {"-0.004", "-41.26"}}
      |> card(from: ~D[2025-03-15], to: ~D[2025-04-30])
      |> draw("L", "percent")

    [march, april] =
      for month <- [3, 4],
          do: Floki.find(drawn, "[data-role='months-cell'][data-month='#{month}']")

    assert text(march) == "#{signed("2.1")} angebrochener Monat, 17 von 31 Tagen"
    assert text(april) == signed("-0.4")

    assert attribute(march, "td", "title") ==
             "03.2025: #{Format.in_percent(signed("2.1"))}, +204,50 EUR, 17 von 31 Tagen"

    assert attribute(april, "td", "title") ==
             "04.2025: #{Format.in_percent(signed("-0.4"))}, #{amount("-41.26")} EUR"

    named = &text(&1, "[data-role='months-partial']")
    assert named.(drawn) == said("Month in part: %{month}.", month: "Mär 2025")
    assert text(drawn, "[data-role='months-foot']") == "ganze Jahre"

    both =
      %{3 => {"0.021", "204.5", 17}, 4 => {"0.01", "9"}, 5 => {"0.01", "9", 2}}
      |> card(from: ~D[2025-03-15], to: ~D[2025-05-02])
      |> draw("L", "percent")

    assert named.(both) ==
             said("Months in part: %{first} and %{last}.", first: "Mär 2025", last: "Mai 2025")

    whole = %{3 => {"0.021", "204.5"}} |> card() |> draw("L", "percent")
    assert Floki.find(whole, "[data-role='months-partial']") == []
  end

  defp signed(percent),
    do: percent |> Decimal.new() |> Decimal.div(100) |> Format.signed_percent()

  defp amount(value), do: value |> Decimal.new() |> Format.signed_decimal(2)

  # User story (Sprint 46 W7; board ux-design-2027-01-01-sprint46/01 ⑦):
  # As the operator whose phone shows a year's months as twelve fields of
  # colour,
  # I want one month read under them, the newest whole one until I choose,
  # so that the colour leads me to a month and the figure stands right there.
  #
  # Acceptance criteria:
  # - The month read is the newest the days cover whole; with none whole, the
  #   newest of all. It is the one marked cell, and the table's one stop of the
  #   Tab key; every other month can have the focus, one outside the days can
  #   not.
  # - It reads the month's name, then its return, or its result to the cent, as
  #   the switch stands; a month in part its days; one without a figure why.
  # - Every cell carries the words it is read with, which the page puts there.
  test "one month is read under the table, the newest whole one at first" do
    reading = fn drawn ->
      {text(drawn, "[data-role='months-reading'] [data-read='name']"),
       text(drawn, "[data-role='months-reading'] [data-read='figure']")}
    end

    given = %{
      3 => {"0.021", "204.5", 17},
      4 => {"-0.004", "-41.26"},
      6 => {nil, "3"},
      7 => {"0.05", "1234.5", 2}
    }

    card = card(given, from: ~D[2025-03-15], to: ~D[2025-07-02])
    percent = draw(card, "L", "percent")
    money = draw(card, "L", "money")

    assert reading.(percent) ==
             {"Jun 2025", "keine Rendite: nichts Angelegtes, an dem sie sich messen ließe"}

    assert reading.(money) == {"Jun 2025", "+3,00 EUR"}

    cells = Floki.find(percent, "[data-role='months-cell']")
    words = &hd(Floki.attribute([&1], &2) ++ [nil])

    assert for(cell <- cells, do: {words.(cell, "tabindex"), words.(cell, "aria-selected")}) ==
             List.duplicate({nil, nil}, 2) ++
               List.duplicate({"-1", "false"}, 3) ++
               [{"0", "true"}, {"-1", "false"}] ++ List.duplicate({nil, nil}, 5)

    assert for(
             cell <- Enum.slice(cells, 2..6),
             do: {words.(cell, "data-name"), words.(cell, "data-read")}
           ) == [
             {"Mär 2025, 17 von 31 Tagen", Format.in_percent(signed("2.1"))},
             {"Apr 2025", Format.in_percent(signed("-0.4"))},
             {"Mai 2025", "nichts gehalten"},
             {"Jun 2025", "keine Rendite: nichts Angelegtes, an dem sie sich messen ließe"},
             {"Jul 2025, 2 von 31 Tagen", Format.in_percent(signed("5"))}
           ]

    only = card(%{7 => {"0.05", "1234.5", 2}}, from: ~D[2025-07-30], to: ~D[2025-07-31])
    assert reading.(draw(only, "L", "money")) == {"Jul 2025, 2 von 31 Tagen", "+1.234,50 EUR"}
  end

  # Acceptance criteria (ADR-0063 §1; Sprint 46 W7):
  # - A cell of a row of twelve holds five characters. Where the largest month has
  #   more, every amount of the table stands in thousands, or in millions, the
  #   year's too, and the switch names them so, in either unit; the tooltips and
  #   the month that is read stay as they are.
  test "amounts too long for a cell stand in thousands, and the switch says so" do
    # The largest month, a small one beside it, the year's sum of 10; what each
    # reads, and what the switch offers.
    thousand = said("thousand %{currency}", currency: "€")

    table = [
      {"-999.4", ["−999", "+205", "+10"], "€"},
      {"-999.5", ["−1,0", "+0,2", "0,0"], thousand},
      {"-99949", ["−99,9", "+0,2", "0,0"], thousand},
      {"-99950", ["−100", "0", "0"], thousand},
      {"-999500", ["−1,0", "0,0", "0,0"], said("million %{currency}", currency: "€")}
    ]

    drawn =
      for {largest, _figures, words} <- table do
        card = card(%{1 => {"-0.5", largest}, 2 => {"0.011", "204.5"}})
        page = draw(card, "L", "money")
        figures = page |> texts("[data-role='months-figure']") |> Enum.take(2)
        switch = "[data-role='tile-switch'] button"

        for unit <- MonthlyReturns.choices(),
            do: assert(["%", ^words] = texts(draw(card, "L", unit), switch))

        assert text(page, "[data-role='months-total-head']") == "Jahr " <> words

        shown = figures ++ [text(page, "[data-role='months-total']")]
        {largest, shown, words}
      end

    assert drawn == table
  end

  # Acceptance criteria:
  # - With nothing ever held the widget says so, and a read that failed says that.
  # - An account in a currency without any rate is held: the same sentence is
  #   true of it, since it names the currency nothing has a value in.
  # - An amount in another base currency is named by its code.
  test "an empty and a failed read say so, and the switch names the currency" do
    empty = %{start_date: nil, end_date: ~D[2025-04-30], base_currency: "EUR", years: []}
    world = base_world(currency: "EUR", cash_currency: "USD")
    deposit!(world, "1000", Date.add(Clock.today(), -90), currency: "USD")

    for {card, words} <- [
          {empty, "Noch nichts gehalten, das einen Wert in EUR hat."},
          {MonthlyReturns.read(nil), "Noch nichts gehalten, das einen Wert in EUR hat."},
          {:error, "Die Renditen konnten nicht geladen werden."}
        ] do
      drawn = draw(card, "L", "percent")
      assert text(drawn, "[data-role='months-empty']") == words
      assert Floki.find(drawn, "[data-role='months-table']") == []
    end

    assert nil |> draw("L", "percent") |> Floki.find("[data-role='months-skeleton']") != []

    for {currency, label} <- [{"EUR", "€"}, {"CHF", "CHF"}] do
      drawn = %{1 => {"0.01", "10"}} |> card(currency: currency) |> draw("L", "money")
      assert texts(drawn, "[data-role='tile-switch'] button") == ["%", label]
      assert text(drawn, "[data-role='tile-switch'] [aria-pressed='true']") == label
    end
  end

  # User story (ADR-0010, amendment of 2026-12-24; ADR-0063 §1):
  # As the operator whose dollar account was imported with a history older than
  # its stored rates,
  # I want the months to say that a month's money holds what came into the
  # total with the first rate,
  # so that I do not read my own balance as a gain of that month.
  #
  # Acceptance criteria:
  # - With value that crossed for want of a rate, the ⓘ holds the sentence
  #   „Kennzahlen“ and „Wertentwicklung“ give such a result; without
  #   any it does not.
  # - The foot then warns with the words „Gesamtwert“ has for it, in either
  #   unit, since the two can have opposite signs.
  test "a month's money that came in with a currency's first rate is explained" do
    rule = KeyFigures.unrated_value_rule()
    world = base_world(currency: "EUR", cash_currency: "USD")
    year = Clock.today().year - 1
    deposit!(world, "1000", Date.new!(year, 2, 3), currency: "USD")

    put_rate!("USD", Date.new!(year, 5, 6), "1.25")
    drawn = draw(MonthlyReturns.read(nil), "L", "money")
    assert [{_running, _months, _sum}, {_year, months, _total}] = rows(drawn)
    assert Enum.at(months, 4) == "+800"
    assert text(drawn, ".metric-tooltip") =~ rule

    for unit <- MonthlyReturns.choices() do
      drawn = draw(MonthlyReturns.read(nil), "L", unit)
      assert text(drawn, "[data-role='months-unrated']") =~ "Nicht alles enthalten"
    end

    put_rate!("USD", Date.new!(year, 2, 3), "1.25")
    drawn = draw(MonthlyReturns.read(nil), "L", "money")
    refute text(drawn, ".metric-tooltip") =~ rule
    assert Floki.find(drawn, "[data-role='months-unrated']") == []
  end

  # User story (Sprint 26 I22):
  # As the operator showing my screen to someone,
  # I want my months' money hidden and their per cent kept,
  # so that I can show how it went without showing how much it is.
  #
  # Acceptance criteria:
  # - Neither a figure, a tooltip nor the month that is read holds an amount, and
  #   no thousands on the switch tell their size. What is read has the bar in
  #   its place, as every other.
  # - The per cent of a month and of a year, which stands without its sign, is
  #   marked as a ratio and its money is not, so the privacy walk tells them
  #   apart.
  test "the privacy mode hides the money and keeps the per cent" do
    on_exit(fn -> PrivacyMode.put(false) end)
    card = card(%{1 => {"0.021", "204.5"}, 2 => {"-0.004", "-41.26"}})
    open = draw(card, "L", "percent")
    large = card(%{1 => {"0.021", "20450"}})
    switch = fn -> large |> draw("L", "money") |> texts("[data-role='tile-switch'] button") end
    assert switch.() == ["%", said("thousand %{currency}", currency: "€")]
    PrivacyMode.put(true)

    assert switch.() == ["%", "€"]
    hidden = draw(card, "L", "percent")
    assert rows(hidden) == rows(open)

    money = draw(card, "L", "money")
    assert [{"2025", ["", "" | _gaps], total}] = rows(money)
    assert total == ""
    assert text(money, "[data-role='months-reading'] [data-read='figure']") == "EUR"
    assert length(Floki.find(money, "[data-role='months-reading'] .pf-mask")) == 1
    assert length(Floki.find(money, "[data-role='months-figure'] .pf-mask")) == 2

    ratios = &length(Floki.find(&1, "td [data-figure='ratio'], td[data-figure='ratio']"))
    assert {ratios.(hidden), ratios.(money)} == {13, 0}

    for drawn <- [hidden, money] do
      refute Floki.raw_html(drawn) =~ "204"

      assert attribute(hd(Floki.find(drawn, "td[title]")), "td", "title") ==
               "01.2025: #{Format.in_percent(signed("2.1"))}, •••• EUR"
    end
  end
end
