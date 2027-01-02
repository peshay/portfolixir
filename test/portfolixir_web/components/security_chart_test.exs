defmodule PortfolixirWeb.Components.SecurityChartTest do
  # The shared line chart (ADR-0022): where it places a series and its trades,
  # what its axes print and where they start, and the payload it hands to the
  # crosshair hook. What the hook does with it is
  # test/browser/security_page_test.exs, the gutter's layout
  # test/browser/chart_language_test.exs. Every date and figure is invented.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, chart_lines: 2, document: 1, node!: 2, text: 2, texts: 2]

  alias PortfolixirWeb.Components.SecurityChart
  alias PortfolixirWeb.PrivacyMode

  # The plot of the axis in the SVG, in units of its viewBox.
  @left 56.0
  @right 936.0
  @top 16.0
  @foot 292.0

  # `closes` on consecutive days, or `{date, close}` pairs.
  defp series(closes) do
    for {close, number} <- Enum.with_index(closes) do
      case close do
        {%Date{} = date, close} -> %{date: date, close: Decimal.new(close)}
        close -> %{date: Date.add(~D[2026-03-02], number), close: Decimal.new(close)}
      end
    end
  end

  defp chart(closes, opts \\ []) do
    assigns = %{quotes: series(closes), transactions: [], currency_code: "EUR"}
    render_component(&SecurityChart.chart/1, Map.merge(assigns, Map.new(opts)))
  end

  defp trade(type, date, quantity, price),
    do: %{type: type, date: date, quantity: Decimal.new(quantity), price: Decimal.new(price)}

  defp in_locale(locale, fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, fun)

  defp payload(html) do
    html |> node!("script[data-chart-payload]") |> Floki.text(js: true) |> Jason.decode!()
  end

  # What the tooltip reads for each point, and what for each trade.
  defp shown(html), do: for(point <- payload(html)["points"], do: Enum.at(point, 1))
  defp trades(html), do: for(trade <- payload(html)["txs"], do: trade["label"])

  # The points of the one line of `class`.
  defp line(html, class) do
    [line] = chart_lines(html, class)
    line
  end

  # The corners of each trade's triangle, its apex first.
  defp markers(html) do
    for path <- html |> document() |> Floki.attribute("path.tx-marker", "d") do
      for [_, x, y] <- Regex.scan(~r/([\d.]+),([\d.]+)/, path),
          do: {String.to_float(x), String.to_float(y)}
    end
  end

  defp values(html), do: texts(html, "g.chart-axis-labels text.chart-axis-y")
  defp dates(html), do: texts(html, "g.chart-axis-labels text.chart-axis-x")

  # Two renders differ in the chart's random id alone.
  defp without_id(html), do: String.replace(html, ~r/chart-[0-9a-f]{12}/, "chart-ID")

  describe "the series" do
    # User story:
    # As a local portfolio maintainer,
    # I want a day to stand at one place of the chart, for the price line, the
    # crosshair and a trade's marker alike,
    # so that weekends and holidays in the quote history do not make the chart
    # lie.
    #
    # Acceptance criteria (a row each):
    # - Friday, Monday and Tuesday span four days: Monday stands at three
    #   quarters of the plot.
    # - A single day stands at the plot's left end.
    # - The area under the line closes at the plot's foot.
    test "a day stands at one place, on the line, for the crosshair and under a trade" do
      monday = ~D[2026-05-11]
      three_quarters = @left + 0.75 * (@right - @left)

      for {row, closes, xs, trade_x} <- [
            {"over a weekend",
             [{~D[2026-05-08], "100"}, {monday, "104"}, {~D[2026-05-12], "108"}],
             [@left, three_quarters, @right], three_quarters},
            {"a single day", [{monday, "104"}], [@left], @left}
          ] do
        html = chart(closes, transactions: [trade("buy", monday, "1", "104")])
        line = line(html, "quote-line")

        assert for({x, _y} <- line, do: x) == xs, row

        assert for([_iso, _shown, x, y, _date] <- payload(html)["points"], do: {x, y}) == line,
               row

        assert [[{^trade_x, _apex}, _, _]] = markers(html)
        assert [%{"x" => ^trade_x}] = payload(html)["txs"]

        area = attribute(html, "path.quote-area", "d")
        assert String.ends_with?(area, " L#{List.last(xs)},#{@foot} L#{@left},#{@foot} Z"), row
      end
    end

    # User story:
    # As the operator reading a price over years,
    # I want the logarithmic scale to draw equal factors as equal steps,
    # so that a doubling looks the same at 10 and at 1,000.
    test "on the logarithmic scale ten times the price is one step" do
      assert [{_, ten}, {_, hundred}, {_, thousand}] =
               ["10", "100", "1000"] |> chart(log_scale?: true) |> line("quote-line")

      assert_in_delta ten - hundred, hundred - thousand, 0.02
      assert ten - hundred > 80
    end

    # User story (S35 closing act, on F1's surface):
    # As the operator whose average cost lies below every quote of the range,
    # I want the value axis to reach down to it,
    # so that the line I switched on is inside the chart.
    test "a line below every quote widens the value axis and stays inside the plot" do
      cost = %{
        class: "chart-cost-basis",
        label: "Cost basis",
        points: [%{date: ~D[2026-03-02], value: 40.0}, %{date: ~D[2026-03-04], value: 40.0}]
      }

      html = chart(["60", "65", "70"], overlays: [cost], overlays_extend_range?: true)

      [{_, lowest_close} | _] = line(html, "quote-line")
      assert [{@left, level}, {@right, level}] = line(html, "chart-cost-basis")
      assert level > lowest_close and level <= @foot
    end

    # User story:
    # As a local portfolio maintainer,
    # I want the chart to draw a close or a trade that reaches it as a plain
    # number,
    # so that a stale or imported row cannot crash the page.
    #
    # Acceptance criteria:
    # - The chart of plain numbers is the chart of the same decimals.
    test "plain numbers are drawn as decimals are" do
      day = ~D[2026-03-03]
      quotes = [%{date: ~D[2026-03-02], close: 99.5}, %{date: day, close: 100}]
      numbers = %{date: day, type: "buy", quantity: 1, price: 100.25}

      assert without_id(chart([], quotes: quotes, transactions: [numbers])) ==
               without_id(
                 chart(["99.5", "100"], transactions: [trade("buy", day, "1", "100.25")])
               )
    end

    # User story (#640):
    # As a maintainer opening a security without quotes, also in German,
    # I want the chart to say so in the page's language,
    # so that no raw English string stands on a German page.
    #
    # Acceptance criteria:
    # - The empty state and the chart's name read in the page's language; no
    #   line is drawn, also not the cost basis.
    # - The crosshair's frame stands with an empty payload, so the hook has
    #   nothing to do.
    test "a chart without quotes says so and gives the crosshair nothing" do
      cost = %{
        class: "chart-cost-basis",
        label: "",
        points: [%{date: ~D[2026-03-02], value: 1.0}]
      }

      for {locale, words, name} <- [
            {"en", "No price history yet.", "Price chart"},
            {"de", "Noch keine Kurshistorie.", "Kurschart"}
          ] do
        html = in_locale(locale, fn -> chart([], overlays: [cost]) end)

        assert text(html, "svg .no-quotes") == words
        assert attribute(html, "svg.security-chart", "aria-label") == name
        assert html |> document() |> Floki.find("polyline") == []
        assert attribute(html, ".chart-frame", "phx-hook") == "ChartCrosshair"
        assert %{"points" => [], "txs" => []} = payload(html)
      end
    end
  end

  describe "a trade" do
    # User story (UX-DR7, #645):
    # As a portfolio maintainer who cannot rely on hue,
    # I want a buy and a sale marked as an upward and a downward triangle,
    # so that a trade's direction stays readable without the colour.
    #
    # Acceptance criteria (a row each):
    # - The triangle stands over and under the day's close, a buy's apex above
    #   its base, a sale's below.
    # - A dividend, which has no quantity and no price, has no marker and does
    #   not stop the chart.
    test "a buy's marker points up, a sale's down, a dividend has none" do
      for {type, figures, classes, points} <- [
            {"buy", {Decimal.new(1), Decimal.new(100)}, ["tx-marker tx-buy"], :up},
            {"sell", {Decimal.new(1), Decimal.new(100)}, ["tx-marker tx-sell"], :down},
            {"dividend", {nil, nil}, [], nil}
          ] do
        {quantity, price} = figures
        booking = %{type: type, date: ~D[2026-03-02], quantity: quantity, price: price}
        html = chart(["100", "100"], transactions: [booking])
        [{_, close} | _] = line(html, "quote-line")

        assert html |> document() |> Floki.attribute(".tx-marker", "class") == classes, type

        direction =
          for [{_, apex}, {_, base}, {_, base}] <- markers(html) do
            assert min(apex, base) < close and close < max(apex, base), type
            if apex < base, do: :up, else: :down
          end

        assert direction == List.wrap(points), type
      end
    end

    # User story (#1163, Sprint 21 γ2; board 02, ⑥):
    # As the operator reading a security's chart in German,
    # I want a trade to read "Kauf 12 zu 41,12 USD" in the tooltip and "Kauf
    # am 15.05.2026 zu 41,12 USD" on its marker,
    # so that the last chart strings in ISO, raw decimals and English read in
    # the page's language like every other date and figure.
    #
    # Acceptance criteria (a row each):
    # - Kind, date and price in the page's language, the booking's currency; a
    #   trade that names none takes the chart's.
    # - The raw date, quantity and price stay in the payload beside them.
    test "a trade reads in the page's language, in its own or the chart's currency" do
      for {locale, trade_currency, tooltip, title} <- [
            {"en", %{currency_code: "USD"}, "Buy 12 at 41.12 USD",
             "Buy on 2026-05-15 at 41.12 USD"},
            {"de", %{currency_code: "USD"}, "Kauf 12 zu 41,12 USD",
             "Kauf am 15.05.2026 zu 41,12 USD"},
            {"de", %{}, "Kauf 12 zu 41,12 EUR", "Kauf am 15.05.2026 zu 41,12 EUR"}
          ] do
        buy = Map.merge(trade("buy", ~D[2026-05-15], "12", "41.12"), trade_currency)
        closes = [{~D[2026-05-14], "40.9"}, {~D[2026-05-15], "41.4"}]
        html = in_locale(locale, fn -> chart(closes, transactions: [buy]) end)

        assert trades(html) == [tooltip]
        assert text(html, "path.tx-marker title") == title

        assert [
                 %{
                   "date" => "2026-05-15",
                   "type" => "buy",
                   "quantity" => "12",
                   "price" => "41.12"
                 }
               ] =
                 payload(html)["txs"]
      end
    end

    # User story:
    # As the operator who switched the transactions off,
    # I want no trade drawn and none named by the tooltip,
    # so that the switch means what it says.
    test "with the transactions hidden no trade is drawn or named" do
      buy = trade("buy", ~D[2026-03-02], "1", "100")
      html = chart(["100", "101"], transactions: [buy], show_transactions?: false)

      assert markers(html) == []
      assert trades(html) == []
    end
  end

  describe "the crosshair's payload" do
    # User story:
    # As a local portfolio maintainer,
    # I want to hover or touch the price chart and see the exact date and
    # close under my cursor,
    # so I can read individual data points without an external chart library.
    #
    # Acceptance criteria:
    # - The frame carries the crosshair's hook, and it and its data one id.
    # - The data hold every point (its ISO date, the shown close, its place in
    #   the view box, the shown date) and the view box.
    test "the frame hands the hook every point and the view box" do
      html = chart(["100", "110", "120"], currency_code: "USD")
      id = attribute(html, ".chart-frame", "id")

      assert id =~ ~r/^chart-[0-9a-f]{12}$/
      assert attribute(html, ".chart-frame[phx-hook='ChartCrosshair']", "data-chart-id") == id
      assert attribute(html, "script[data-chart-payload]", "data-chart-id") == id

      assert %{
               "points" => [
                 ["2026-03-02", "100.00 USD", @left, _, "2026-03-02"],
                 ["2026-03-03", "110.00 USD", _, _, "2026-03-03"],
                 ["2026-03-04", "120.00 USD", @right, _, "2026-03-04"]
               ],
               "view" => %{"width" => 960, "height" => 320}
             } = payload(html)
    end

    # User story (#1163, Sprint 21 γ2; board 02, ⑥; the review of γ2, S2):
    # As the operator hovering a chart,
    # I want a point to read as the axis does, in the page's language, and a
    # chart's own label once,
    # so that the hovered point reads "+10,0%" and never "… EUR EUR".
    #
    # Acceptance criteria (a row each): a close at two places with the chart's
    # currency, or without one where the chart has none; in the percent view
    # the signed percent against the first close; of a series in percent its
    # value; a point's own label as it stands, whatever the chart. Whatever
    # the language, a point's first field is its ISO date: a drag over the
    # chart sends it back as the custom range, which takes no other form.
    test "a point reads as its axis does, or as its own label" do
      labelled = fn label ->
        [%{date: ~D[2026-05-15], close: Decimal.new("83281.47"), label: label}]
      end

      for {row, locale, quotes, opts, shown, date} <- [
            {"a price", "en", series(["41.4"]), [currency_code: "USD"], ["41.40 USD"],
             "2026-03-02"},
            {"a price in German", "de", series(["1041.4"]), [], ["1.041,40 EUR"], "02.03.2026"},
            {"no currency", "en", series(["7"]), [currency_code: ""], ["7.00"], "2026-03-02"},
            {"the percent view", "de", series(["100", "110", "95"]), [percent_mode?: true],
             ["0,0\u00A0%", "+10,0\u00A0%", "−5,0\u00A0%"], "02.03.2026"},
            {"a series in percent", "en", series(["8"]), [value_mode: :percent_values], ["+8.0%"],
             "2026-03-02"},
            {"a label on amounts", "en", labelled.("+8.0% · 83,281.47 EUR"), [],
             ["+8.0% · 83,281.47 EUR"], "2026-05-15"},
            {"a label on percents", "de", labelled.("+8,0\u00A0% · 1.080,00 EUR"),
             [value_mode: :percent_values], ["+8,0\u00A0% · 1.080,00 EUR"], "15.05.2026"}
          ] do
        html = in_locale(locale, fn -> chart([], [quotes: quotes] ++ opts) end)

        assert shown(html) == shown, row

        [%{date: day} | _] = quotes
        [iso | _] = first = hd(payload(html)["points"])
        assert {iso, List.last(first)} == {Date.to_iso8601(day), date}, row
      end
    end
  end

  describe "the axes' labels" do
    # User story (Sprint 19 PR γ U3, #1088; board 05, pick J5 A):
    # As a portfolio maintainer reading a chart in English or in German,
    # I want its axis to print dates and figures the way the KPI band above
    # it does,
    # so that "2025-10-04" and "+10.4 %" stop standing under "+8,9%".
    #
    # Acceptance criteria (a row each): the five values and the two dates in
    # the page's language.
    # - A value's places follow its size, whatever its sign: none from 1,000,
    #   two from 1, four below; thousands are grouped.
    # - A percent has one decimal, its sign and "%" glued on; one that reads
    #   zero has no sign.
    # - A price's axis does not go below 0, where the pad would take it.
    # - A percent axis in round steps prints the places of its step.
    test "values, percents and dates read in the page's language" do
      percent = [value_mode: :percent_values]

      for {locale, closes, opts, values} <- [
            {"de", ["10000", "20000"], [], ~w(9.500 12.250 15.000 17.750 20.500)},
            {"en", ["10000", "20000"], [], ~w(9,500 12,250 15,000 17,750 20,500)},
            {"de", ["-20000", "-10000"], [], ~w(−20.500 −17.750 −15.000 −12.250 −9.500)},
            {"de", ["100", "120"], [], ~w(99,00 104,50 110,00 115,50 121,00)},
            {"de", ["0.4", "0.6"], [], ~w(0,3900 0,4450 0,5000 0,5550 0,6100)},
            {"en", ["0", "10"], [price_axis?: true], ~w(0.0000 2.63 5.25 7.88 10.50)},
            {"de", ["-1.4", "15.2"], percent ++ [round_axis?: true],
             ~w(−5\u00A0% 0\u00A0% +5\u00A0% +10\u00A0% +15\u00A0% +20\u00A0%)},
            {"en", ["0", "0.9"], percent ++ [round_axis?: true],
             ["0.00%", "+0.25%", "+0.50%", "+0.75%", "+1.00%"]},
            {"de", ["0", "8"], percent,
             ~w(−0,4\u00A0% +1,8\u00A0% +4,0\u00A0% +6,2\u00A0% +8,4\u00A0%)},
            {"en", ["0", "8"], percent, ~w(−0.4% +1.8% +4.0% +6.2% +8.4%)},
            {"de", ["-1", "1"], percent,
             ~w(−1,1\u00A0% −0,6\u00A0% 0,0\u00A0% +0,6\u00A0% +1,1\u00A0%)}
          ] do
        html = in_locale(locale, fn -> chart(closes, opts) end)
        row = "#{locale} #{inspect(closes)}"

        assert values(html) == values, row

        assert dates(html) ==
                 if(locale == "de",
                   do: ["02.03.2026", "03.03.2026"],
                   else: ["2026-03-02", "2026-03-03"]
                 ),
               row
      end
    end

    # User story (J5 A, rule ③):
    # As a portfolio maintainer reading a chart on a phone,
    # I want the axis values inside the plot where the gutter is too narrow,
    # each legible over the line and the fill,
    # so that the axis keeps its five values at a size I can read.
    #
    # Acceptance criteria:
    # - The labels come after the area and the line, so a label's halo paints
    #   over the series; the top value alone is marked as such.
    test "the labels are painted over the series, the top value marked as such" do
      html = chart(["10000", "20000"])

      painted =
        for class <- html |> node!("svg") |> Floki.children() |> Floki.attribute("class"),
            class in ["quote-area", "quote-line", "chart-axis-labels"],
            do: class

      assert painted == ["quote-area", "quote-line", "chart-axis-labels"]
      assert texts(html, "g.chart-axis-labels text.chart-axis-y.is-top") == ["20,500"]
    end

    # User story (Sprint 28 S6 lens, the closing act's privacy lens):
    # As the operator showing a value chart in the privacy mode,
    # I want its percent axis based on the first day the value is above zero,
    # so that a window that opens at zero or below prints no amount as a
    # percentage and draws no inverted axis.
    #
    # Acceptance criteria (a row each):
    # - A window that opens at 0 or below reads in percent of its first value
    #   above zero, on the axis and in the tooltip.
    # - A security's price axis stops at -100 %, a price of 0 (Sprint 29's
    #   closing act, board 07 ⑨ item 2); a value line keeps its pad.
    # - With no value above zero the line is drawn, no value stands beside it
    #   and the tooltip names none.
    test "in the privacy mode a window that starts at or below zero has a base above it" do
      PrivacyMode.put(true)

      for {closes, opts, values, shown} <- [
            {["0", "5000", "5500", "6000"], [], ~w(−106.0% −73.0% −40.0% −7.0% +26.0%),
             ~w(−100.0% 0.0% +10.0% +20.0%)},
            {["0", "5000", "5500", "6000"], [price_axis?: true],
             ~w(−100.0% −68.5% −37.0% −5.5% +26.0%), ~w(−100.0% 0.0% +10.0% +20.0%)},
            {["-200", "5000", "6000"], [], ~w(−110.2% −76.1% −42.0% −7.9% +26.2%),
             ~w(−104.0% 0.0% +20.0%)},
            {["0", "-25", "-10"], [], [], ~w(— — —)}
          ] do
        html = chart(closes, opts)
        row = inspect({closes, opts})

        assert values(html) == values, row
        assert shown(html) == shown, row
        assert length(line(html, "quote-line")) == length(closes), row
        assert length(dates(html)) == 2, row
      end
    end
  end

  # I43 (Sprint 30 W1; board `ux-design-2026-11-15-sprint30/01-axis-start`,
  # answer C; plan D-6).
  describe "where the axis starts" do
    # The mark beside the chart's name, which says the same in words.
    defp break(html) do
      {html |> document() |> Floki.find("svg g.chart-axis-break") |> length(),
       attribute(html, "svg.security-chart", "aria-label")}
    end

    # User story (I43; board 01 ② ④ ⑥, answer C):
    # As the operator reading a price or a value line whose axis is cut, also
    # with my amounts hidden,
    # I want a mark at the axis' foot wherever it does not start at 0,
    # so that a dent does not read as a crash.
    #
    # Acceptance criteria (a row each):
    # - An axis of amounts above 0 has the mark and says so in the chart's
    #   name; one that reaches 0, the logarithmic scale, which has no 0, and a
    #   series in percent do not.
    # - In the percent view of an amount, the privacy mode's included, 0 is
    #   -100 %: a floor above it has the mark and is named in percent.
    # - The name says it in the page's language.
    test "the mark stands exactly where an axis of amounts does not start at 0" do
      price = [price_axis?: true]
      wealth = [aria_label: "Value over time"]

      for {row, privacy?, closes, opts, break} <- [
            {"a price above 0", false, ["100", "110", "120"], price,
             {1, "Price chart · axis from 99.00, not from 0"}},
            {"a value above 0", false, ["76618", "80000", "88307"], wealth,
             {1, "Value over time · axis from 76,034, not from 0"}},
            {"a price that reaches 0", false, ["0", "5", "10"], price, {0, "Price chart"}},
            {"a value below 0", false, ["-50", "100"], [], {0, "Price chart"}},
            {"the logarithmic scale", false, ["100", "110", "120"], [log_scale?: true],
             {0, "Price chart"}},
            {"a series in percent", false, ["5", "8", "10"],
             [value_mode: :percent_values, zero_line?: true], {0, "Price chart"}},
            {"the percent view", false, ["100", "110", "120"], [percent_mode?: true],
             {1, "Price chart · axis from −1.0%, not from 0"}},
            {"the privacy mode", true, ["100", "110", "120"], [],
             {1, "Price chart · axis from −1.0%, not from 0"}},
            {"the privacy mode from a price of 0", true, ["0", "5000", "6000"], price,
             {0, "Price chart"}}
          ] do
        PrivacyMode.put(privacy?)
        assert break(chart(closes, opts)) == break, row
      end

      PrivacyMode.put(false)

      german =
        in_locale("de", fn ->
          chart(["76618", "80000", "88307"], aria_label: "Wert im Zeitverlauf")
        end)

      assert break(german) == {1, "Wert im Zeitverlauf · Achse ab 76.034, nicht ab 0"}
    end

    # Acceptance criteria:
    # - The mark stands at the plot's lower left corner; it is decoration, so
    #   a screen reader passes over it, and the lowest value's label stays.
    test "the mark stands at the plot's lower left corner, beside the lowest value" do
      html = chart(["100", "110", "120"], price_axis?: true)

      assert attribute(html, "g.chart-axis-break", "transform") == "translate(56 292)"
      assert attribute(html, "g.chart-axis-break", "aria-hidden") == "true"
      assert ["99.00" | _] = values(html)
    end

    # User story (I43; board 01 ③ and ④, „ab 0“):
    # As the operator comparing Total with the stack at Kategorien,
    # I want the line drawn from 0 on the stack's axis,
    # so that it reads like the stack's top edge.
    #
    # Acceptance criteria:
    # - `axis_start: :zero` spans the axis from 0 to the highest value plus
    #   5 % and labels the stack's round steps, each on its grid line; the
    #   chart keeps its own name and has no mark.
    # - A series in percent, the logarithmic scale and the privacy mode's
    #   chart are drawn as they are without it.
    test "axis_start :zero draws the line on the stack's axis" do
      closes = ["76618", "80000", "88307"]
      zero = chart(closes, axis_start: :zero, aria_label: "Value over time")
      height = fn value -> @foot - (@foot - @top) * value / (88_307 * 1.05) end

      assert values(zero) == ["0", "20,000", "40,000", "60,000", "80,000"]
      assert break(zero) == {0, "Value over time"}

      grid = zero |> document() |> Floki.attribute("g.chart-axes line", "y1")
      assert length(grid) == 5

      for {y, value} <- Enum.zip(grid, [0, 20_000, 40_000, 60_000, 80_000]),
          do: assert_in_delta(String.to_float(y), height.(value), 0.01)

      assert {_x, y} = zero |> line("quote-line") |> List.last()
      assert_in_delta y, height.(88_307), 0.01

      for {row, privacy?, opts} <- [
            {"a series in percent", false, [value_mode: :percent_values]},
            {"the logarithmic scale", false, [log_scale?: true]},
            {"the privacy mode", true, []}
          ] do
        PrivacyMode.put(privacy?)

        assert without_id(chart(closes, opts ++ [axis_start: :zero])) ==
                 without_id(chart(closes, opts)),
               row
      end
    end

    # User story (I43):
    # As the operator reading „Gesamt“ at „ab 0“ in a window whose stack
    # reaches below 0,
    # I want the area under the line to stand on 0, not on the axis' floor,
    # so that the shaded area reads as the amount and nothing is shaded
    # below 0 where the total never went.
    #
    # Acceptance criteria (a row each):
    # - On the stack's axis, one step below 0, the area closes at the height
    #   of the „0“ tick.
    # - On an axis that is cut it closes at the plot's foot, the lowest
    #   tick's height.
    test "the area under the line closes at 0, or at the foot of an axis without it" do
      for {row, closes, opts, tick} <- [
            {"the stack's axis below 0", ["5000", "8000"],
             [axis_start: :zero, zero_axis: {-2000.0, 9000.0, 2000.0}], "0"},
            {"a cut axis", ["76618", "88307"], [], "76,034"}
          ] do
        html = chart(closes, opts)
        grid = html |> document() |> Floki.attribute("g.chart-axes line", "y1")
        heights = Map.new(Enum.zip(values(html), grid))
        area = attribute(html, "path.quote-area", "d")

        # The path's last two vertices, before its `Z`.
        foot = for [_vertex, y] <- Regex.scan(~r/L[\d.]+,([\d.]+)/, area), do: String.to_float(y)

        for y <- Enum.take(foot, -2),
            do: assert_in_delta(y, String.to_float(heights[tick]), 0.01, row)
      end
    end
  end

  # Sprint 39 A1, #1594; ADR-0062's amendment of 2026-12-08, point 1, rules 4
  # and 5.
  describe "the axis in the gutter" do
    # A course on a percent scale with a zero line, or one of amounts.
    defp course(axis),
      do: chart(~w(-0.4 1.2 2.5 4.1 9.2), axis: axis, value_mode: :percent_values)

    # User story:
    # As the operator reading a page section on a phone,
    # I want its axis in the interface's type beside the plot,
    # so that no value lies on the course or over a date.
    #
    # Acceptance criteria:
    # - The gutter prints the values and dates the SVG axis prints; the SVG,
    #   stretched to its area, then draws no text.
    # - The axis in the SVG stays the default, the security page's.
    test "the gutter prints the SVG axis' values and dates as HTML beside the plot" do
      svg = course(:svg)
      gutter = course(:gutter)

      assert texts(gutter, "[data-role='plot-value']") == values(svg)
      assert length(values(svg)) == 5
      assert texts(gutter, "[data-role='plot-date']") == dates(svg)

      stretched = ".chart-frame.is-gutter svg.security-chart[preserveaspectratio='none']"
      assert text(gutter, stretched) == ""

      assert attribute(chart(["1", "2"]), ".chart-frame", "class") == "chart-frame"
    end

    test "each value stands at its hairline's height, the dates at the plot's ends" do
      gutter = course(:gutter)

      place = fn selector, side ->
        for style <- gutter |> document() |> Floki.attribute(selector, "style") do
          [_, at] = Regex.run(~r/^#{side}: ([\d.]+)%$/, style)
          String.to_float(at)
        end
      end

      hairlines =
        for y <- gutter |> document() |> Floki.attribute("g.chart-axes line", "y1"),
            do: String.to_float(y) / 320 * 100

      heights = place.("[data-role='plot-value']", "top")
      assert length(heights) == length(hairlines)

      for {height, hairline} <- Enum.zip(heights, hairlines),
          do: assert_in_delta(height, hairline, 0.01)

      assert [first] = place.(".chart-plot__date.is-start", "left")
      assert [last] = place.(".chart-plot__date.is-end", "left")
      assert first < 1 and last > 99
    end

    test "the axis-break mark is HTML at the plot's foot, never in the stretched SVG" do
      gutter = chart(~w(76033 78000 81000 79500 84000), axis: :gutter)

      assert length(document(gutter) |> Floki.find(".chart-frame__break.chart-axis-break")) == 1
      assert document(gutter) |> Floki.find("svg.security-chart .chart-axis-break") == []
    end
  end
end
