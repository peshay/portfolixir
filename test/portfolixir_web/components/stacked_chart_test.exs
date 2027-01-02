defmodule PortfolixirWeb.Portfolio.StackedChartTest do
  # What the stacked chart draws from a `Bands` answer: its bar, the stack,
  # the TTWROR lines, their legends, the axis and the basis line, in both
  # languages and in the privacy mode (I23, FR-53, FR-56, FR-57; #1366,
  # #1426, #1433; issue 1435). What the browser makes of the markup is
  # measured by test/browser/stacked_parts_test.exs, chart_language_test.exs
  # and control_bar_test.exs; that a dashboard hands over the answer
  # of its period, by test/portfolixir_web/live/dashboard_stacked_chart_live_test.exs.
  # Every name and figure is synthetic.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      heard: 2,
      node!: 2,
      path_points: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias PortfolixirWeb.Portfolio.StackedChart
  alias PortfolixirWeb.PrivacyMode

  # -- the answers ----------------------------------------------------------------

  # Every answer spans these five days.
  @dates Enum.to_list(Date.range(~D[2026-06-01], ~D[2026-06-05]))
  @income %{id: 2, name: "Income"}

  # A `Bands` answer; its bands stand in the answer's order, the largest
  # first.
  defp answer(bands, fields \\ []) do
    Map.merge(
      %{
        level: :category,
        sort: :size,
        category_id: nil,
        category: nil,
        classification: %{id: 7, name: "Strategy"},
        base_currency: "EUR",
        as_of: ~U[2026-06-05 08:30:00Z],
        dates: @dates,
        start_date: hd(@dates),
        end_date: List.last(@dates),
        bands: bands,
        parent: nil
      },
      Map.new(fields)
    )
  end

  # The answer under the filter on the category Income.
  defp in_income(bands, fields \\ []),
    do: answer(bands, [category_id: @income.id, category: @income] ++ fields)

  # A band of the value scale: its five daily closes, its share and its
  # change without flows.
  defp band(key, name, closes, share \\ "0.3", change \\ "0.05") do
    values = Enum.map(closes, &Decimal.new/1)

    key
    |> identity(name)
    |> Map.merge(%{
      values: values,
      end_value: List.last(values),
      share: Decimal.new(share),
      change: Decimal.new(change)
    })
  end

  # A line of the TTWROR scale: its daily returns, nil where it has none.
  defp line(key, name, returns) do
    returns = Enum.map(returns, &(&1 && Decimal.new(&1)))

    key
    |> identity(name)
    |> Map.merge(%{returns: returns, ttwror: List.last(returns)})
  end

  @kinds %{
    "total" => :total,
    "category" => :category,
    "direct" => :direct,
    "security" => :security,
    "cash" => :cash,
    "unclassified" => :unclassified,
    "other" => :other
  }

  defp identity(key, name) do
    {kind, id} =
      case String.split(key, ":") do
        [kind] -> {kind, nil}
        [kind, id] -> {kind, String.to_integer(id)}
      end

    %{key: key, kind: Map.fetch!(@kinds, kind), id: id, name: name}
  end

  # Two categories and a cash account overdrawn on the second and the third
  # day.
  defp overdrawn do
    answer([
      band("category:1", "Growth", [30_000, 31_000, 30_500, 32_000, 33_000], "0.7", "0.1"),
      band("category:2", "Income", [12_000, 12_000, 12_500, 12_000, 12_500], "0.27", "0.042"),
      band("cash", nil, [2_000, -5_000, -2_500, 1_000, 1_500], "0.03", "0")
    ])
  end

  @colors %{"category:1" => "#2563eb", "category:2" => "#0d9488", "cash" => "#0ea5e9"}

  # -- the markup -------------------------------------------------------------------

  defp stack(answer, assigns \\ []), do: draw(&StackedChart.figure/1, answer, assigns)
  defp lines(answer, assigns \\ []), do: draw(&StackedChart.lines/1, answer, assigns)

  defp draw(component, answer, assigns) do
    assigns = Map.merge(%{result: answer, colors: %{}}, Map.new(assigns))
    component |> render_component(assigns) |> Floki.parse_fragment!()
  end

  defp in_privacy_mode(render) do
    PrivacyMode.put(true)
    render.()
  after
    PrivacyMode.put(false)
  end

  defp in_german(render), do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", render)

  defp attributes(doc, selector, name), do: doc |> Floki.find(selector) |> Floki.attribute(name)

  defp legend_keys(doc), do: attributes(doc, "#stack-legend tbody tr", "data-band")

  defp ticks(doc), do: texts(doc, "[data-role='plot-value']")

  # The value at a height of the plot, read off two of its labelled ticks as
  # a reader does: the axis is linear.
  defp value_at(doc) do
    [{v1, y1}, {v2, y2} | _] =
      for tick <- Floki.find(doc, "[data-role='plot-value']") do
        {number(text(tick)), tick |> Floki.attribute("data-y") |> hd() |> String.to_float()}
      end

    fn y -> v1 + (y - y1) * (v2 - v1) / (y2 - y1) end
  end

  # "10,000", "−2.5" and "25%" as a number.
  defp number(text),
    do: text |> String.replace(",", "") |> String.replace("−", "-") |> Float.parse() |> elem(0)

  # What the stack draws, in the order it draws it: `{band, part, days}`,
  # each day the amounts its area reaches from and to, read off the axis and
  # rounded to `to`.
  defp areas(doc, to) do
    points = doc |> attribute("svg.chart-plot__svg", "data-points") |> String.to_integer()
    value = value_at(doc)

    for path <- Floki.find(doc, "path.stack-band") do
      [d] = Floki.attribute(path, "d")
      ys = for {_x, y} <- path_points(d), do: round(value.(y) / to) * to
      {upper, lower} = Enum.split(ys, points)
      part = path |> Floki.attribute("data-part") |> List.first("positive")
      {hd(Floki.attribute(path, "data-band")), part, Enum.zip(Enum.reverse(lower), upper)}
    end
  end

  # -- the stack --------------------------------------------------------------------

  # User story (board 02 ②, variant A; rule 2):
  # As the operator reading what my wealth is made of,
  # I want each band a wash of its category's colour with its outer edge
  # in the full colour, and the legend's swatch in the full colour,
  # so that neighbouring bands stay apart while the areas read light.
  #
  # Acceptance criteria:
  # - Every band's area (`path.stack-band`) is filled in its colour; its
  #   strength is the stylesheet's token, so the path carries no opacity
  #   of its own.
  # - Each area has one edge (`path.stack-band__edge`, `data-edge` its
  #   band's key) in its colour, with
  #   no fill: along its upper edge for a part above zero, along its lower
  #   edge for a part below it (the edge away from the zero line).
  # - The legend's swatch is the band's colour, unweakened.
  test "each band is a wash in its colour with a full-colour edge, its swatch the full colour" do
    doc = stack(overdrawn(), colors: @colors)
    points = doc |> attribute("svg[data-points]", "data-points") |> String.to_integer()

    bands = Floki.find(doc, "path.stack-band")
    assert length(bands) == 4

    for band <- bands do
      [key] = Floki.attribute(band, "data-band")
      part = band |> Floki.attribute("data-part") |> List.first("positive")
      color = Map.fetch!(@colors, key)

      assert Floki.attribute(band, "fill") == [color]
      assert Floki.attribute(band, "fill-opacity") == []
      assert Floki.attribute(band, "opacity") == []

      selector =
        "path.stack-band__edge[data-edge='#{key}']" <>
          if(part == "negative", do: "[data-part='negative']", else: ":not([data-part])")

      assert [edge] = Floki.find(doc, selector), "#{key} #{part} has no edge"
      assert Floki.attribute(edge, "stroke") == [color]
      assert Floki.attribute(edge, "fill") == ["none"]

      [area] = Floki.attribute(band, "d")
      [drawn] = Floki.attribute(edge, "d")
      {upper, lower} = area |> path_points() |> Enum.split(points)
      expected = if part == "negative", do: Enum.reverse(lower), else: upper
      assert path_points(drawn) == expected
      refute drawn =~ "Z"
    end

    for {key, color} <- @colors do
      assert attribute(doc, "#stack-legend tr[data-band='#{key}'] .entries__swatch", "style") ==
               "background: #{color}"
    end
  end

  # User story (#1358's open line; board 02 ② and rule 4, rule 5):
  # As the operator reading the stack on any screen,
  # I want its values beside the plot in the interface's type and its
  # dates under it,
  # so that no value's box ever stands on a band.
  #
  # Acceptance criteria:
  # - The plot is the chart language's (`figure[data-chart='parts']`),
  #   named for a screen reader; the stack draws no SVG text at all.
  # - The values are text in the plot's gutter, the zero line of a stack
  #   that reaches below zero its own rule; the dates stand under the plot.
  test "its values stand in a gutter beside the plot, its dates under it, no text on a band" do
    doc = in_german(fn -> stack(overdrawn(), colors: @colors) end)

    plot = node!(doc, "figure[data-chart='parts']")
    assert Floki.attribute(plot, "role") == ["img"]
    assert Floki.attribute(plot, "aria-label") == ["Wert je Kategorie im Zeitverlauf"]
    assert Floki.find(doc, "svg text") == []

    assert Floki.find(doc, ".chart-plot__y [data-role='plot-value']") != []
    assert [_zero] = Floki.find(doc, "svg line.chart-plot__rule.is-zero")
    assert Floki.find(doc, ".chart-plot__x [data-role='plot-date']") != []
  end

  # User story (#1426; board 02 ⑤ and ⑥):
  # As the operator whose cash account was overdrawn for two days (a buy
  # booked before the money that pays it),
  # I want the cash band drawn next to the zero line, its negative part as
  # a separate, lighter area under it,
  # so that the stack does not read as a crash of every position between.
  #
  # Acceptance criteria:
  # - A band that changes sign is drawn first, whatever its place in the
  #   answer: its positive part stands on the zero line and its negative
  #   part hangs from it, a separate path (`data-part="negative"`) with the
  #   lighter class. Every other band stands on the one below it, so no two
  #   areas cross or overlap on any day.
  # - The legend reads like the stack, the top band first (the closing
  #   act's design critic, D1).
  test "a band that changes sign sits next to the zero line and crosses no other band" do
    doc = stack(overdrawn())

    assert areas(doc, 500) == [
             {"cash", "positive", [{0, 2_000}, {0, 0}, {0, 0}, {0, 1_000}, {0, 1_500}]},
             {"cash", "negative", [{0, 0}, {-5_000, 0}, {-2_500, 0}, {0, 0}, {0, 0}]},
             {"category:1", "positive",
              [{2_000, 32_000}, {0, 31_000}, {0, 30_500}, {1_000, 33_000}, {1_500, 34_500}]},
             {"category:2", "positive",
              [
                {32_000, 44_000},
                {31_000, 43_000},
                {30_500, 43_000},
                {33_000, 45_000},
                {34_500, 47_000}
              ]}
           ]

    assert attributes(doc, "path.stack-band--negative", "data-band") == ["cash"]
    assert legend_keys(doc) == ["category:2", "category:1", "cash"]
  end

  # User story (board 02 ③ and ⑥, 06 ②; the closing act's design critic, D2;
  # #1366, the UAT persona on #1436):
  # As the operator reading the stack's height, or the depth of an
  # overdrawn day,
  # I want the axis in round steps, 0 on the zero line and a step below the
  # lowest day, in money and in the privacy mode's percent,
  # so that I read both without dividing an odd range by four.
  #
  # Acceptance criteria:
  # - The labels are equal steps of 1, 2, 2.5 or 5 times a power of ten, in
  #   millions from steps of 100,000 on, which the line over the chart names; in
  #   the privacy mode whole percents of the first day's total.
  # - A stack that reaches below zero has 0 on the zero line and a label at
  #   or below its lowest day, also where the dip is shallower than a step.
  test "the axis reads round steps, 0 on the zero line and one step below the lowest day" do
    for {name, closes, cash, money, percent} <- [
          {"above zero throughout", [8_000, 8_500, 9_000, 9_500, 9_000], [2_000, 0, 0, 500, 0],
           ["0", "2,500", "5,000", "7,500", "10,000"], ["0%", "25%", "50%", "75%", "100%"]},
          {"below one unit", ["0.8", "0.8", "0.8", "0.8", "0.8"], ["0.2", "0", "0", "0.2", "0"],
           ["0", "0.25", "0.50", "0.75", "1.00"], ["0%", "25%", "50%", "75%", "100%"]},
          {"from steps of 100,000 on in millions",
           [1_100_000, 1_150_000, 1_200_000, 1_250_000, 1_300_000],
           [400_000, 400_000, 400_000, 400_000, 400_000], ["0.0", "0.5", "1.0", "1.5"],
           ["0%", "25%", "50%", "75%", "100%"]},
          {"two days of −300 under 1,860", [1_000, 1_800, 1_820, 1_840, 1_860],
           [500, -300, -300, 0, 0], ["−500", "0", "500", "1,000", "1,500"],
           ["−50%", "0%", "50%", "100%"]},
          {"a dip shallower than one step", [30_000, 31_000, 45_000, 47_000, 47_500],
           [2_000, -500, 0, 0, 0], ["−20,000", "0", "20,000", "40,000"],
           ["−50%", "0%", "50%", "100%", "150%"]}
        ] do
      answer = answer([band("category:1", "Growth", closes), band("cash", nil, cash)])
      plain = stack(answer)
      masked = in_privacy_mode(fn -> stack(answer) end)

      assert {name, ticks(plain)} == {name, money}
      assert {name, ticks(masked)} == {name, percent}

      below_zero? = Enum.any?(cash, &(is_integer(&1) and &1 < 0))

      for {doc, zero} <- [{plain, hd(Enum.filter(money, &(&1 in ["0", "0.0"])))}, {masked, "0%"}] do
        on_zero_line =
          for y <- attributes(doc, "line.chart-plot__rule.is-zero", "y1"),
              tick <- Floki.find(doc, "[data-role='plot-value'][data-y='#{y}']"),
              do: text(tick)

        assert on_zero_line == if(below_zero?, do: [zero], else: []), name
      end
    end
  end

  # User story (I23, board 01 A; the closing act's design critic, D4):
  # As the operator reading a stack of many positions,
  # I want "Other" always on top of the stack, the legend's first row,
  # so that the rest never sits at the base where the largest band belongs.
  #
  # Acceptance criteria:
  # - "Other", the answer's last band, is drawn last and is the legend's
  #   first row, also where it changes sign, which takes every other band
  #   to the zero line.
  # - It is drawn in the neutral token, not in a colour, and the ⓘ says that
  #   it always sits on top; without one the ⓘ does not name it.
  test "Other sits on top of the stack, in the neutral token" do
    for {name, closes} <- [
          {"above zero", [200, 200, 200, 200, 200]},
          {"changing sign", [200, -100, 200, 200, 200]}
        ] do
      answer =
        answer([
          band("security:1", "Alpha Synthetic AG", [900, 900, 900, 900, 900]),
          band("security:2", "Beta Synthetic SE", [800, 800, 800, 800, 800]),
          band("other", nil, closes)
        ])

      doc = stack(answer, colors: %{"security:1" => "#2563eb", "other" => :other})

      assert legend_keys(doc) == ["other", "security:2", "security:1"], name
      assert doc |> attributes("path.stack-band", "data-band") |> List.last() == "other", name
      assert Floki.find(doc, "path.stack-band--other[data-band='other']") != [], name
      assert attributes(doc, "path[data-band='other']", "fill") == [], name
      assert Floki.find(doc, "tr[data-band='other'] .stack-swatch--other") != [], name
      assert method(doc) =~ "“Other”, which always sits on top", name
    end

    refute method(stack(overdrawn())) =~ "Other"
  end

  # -- the privacy mode ---------------------------------------------------------------

  # An amount as the pages print one ("1,234.00"); a percentage is none.
  @amount ~r/\d{1,3}(?:,\d{3})*\.\d{2}(?!\d|%)/

  # User story (#1433, D-A2, board 06; FR-53 amended):
  # As the operator sharing my screen with the privacy mode on,
  # I want the stacked chart to look as it does without the mode, only
  # without amounts,
  # so that I still see how my wealth and each band grew, while nobody can
  # tell 10,000 from 10 million.
  #
  # Acceptance criteria:
  # - Every area and edge is drawn on the same coordinates as without the
  #   mode, also where a band changes sign.
  # - Each tick reads the amount at its height in percent of the bands'
  #   total on the window's first day, and the ⓘ says so.
  # - The legend drops the value and keeps the answer's share, a net share
  #   that can lie above 100 % or below zero, and the change.
  # - No tick, cell, tooltip or attribute names an amount.
  test "in the privacy mode the stack keeps its picture and names no amount" do
    for {name, first_day, answer, shares} <- [
          {"an overdrawn cash account", 44_000, overdrawn(),
           %{"category:1" => "70.0", "category:2" => "27.0", "cash" => "3.0"}},
          {"cash below zero at the end", 100,
           answer([
             band("security:1", "Alpha Synthetic AG", [100, 300, 300, 300, 300], "3"),
             band("cash", nil, [0, -200, -200, -200, -200], "-2")
           ]), %{"security:1" => "300.0", "cash" => "−200.0"}},
          {"a category's sub-categories", 2_000,
           in_income([
             band("category:3", "Dividends", [1_000, 1_000, 1_020, 1_040, 1_050], "0.54"),
             band("direct:2", "Income", [1_000, 960, 940, 920, 900], "0.46")
           ]), %{"category:3" => "54.0", "direct:2" => "46.0"}}
        ] do
      plain = stack(answer)
      masked = in_privacy_mode(fn -> stack(answer) end)

      drawn = fn doc -> attributes(doc, "path[data-band], path[data-edge]", "d") end
      assert drawn.(masked) == drawn.(plain), name

      amount = value_at(plain)

      for tick <- Floki.find(masked, "[data-role='plot-value']") do
        [y] = Floki.attribute(tick, "data-y")
        assert text(tick) =~ ~r/^−?\d+%$/u, name

        assert_in_delta number(text(tick)),
                        amount.(String.to_float(y)) / first_day * 100,
                        0.51,
                        name
      end

      assert method(masked) =~
               "In the privacy mode the axis reads in percent of the bands’ total on the window’s first day (100%)"

      for {key, share} <- shares, doc <- [plain, masked] do
        assert text(doc, "tr[data-band='#{key}'] [data-role='stack-share']") == share, name
      end

      assert texts(plain, "#stack-legend thead th") |> Enum.drop(1) ==
               ["Course, own scale", "EUR", "Share %", "Change %"]

      assert texts(masked, "#stack-legend thead th") |> Enum.drop(1) ==
               ["Course, own scale", "Share %", "Change %"],
             name

      assert texts(masked, "[data-role='stack-change']") ==
               texts(plain, "[data-role='stack-change']"),
             name

      assert attributes(plain, "tr", "data-end-value") != [], name
      assert text(plain) =~ @amount, name
      assert_no_amount(masked, name)
    end
  end

  defp assert_no_amount(doc, name) do
    # The text of a parsed page leaves out the SVG's tooltips.
    shown = text(doc) <> " " <> Enum.join(texts(doc, "title"), " ")
    assert Regex.scan(@amount, shown) == [], name
    refute shown =~ PrivacyMode.text(), name
    assert attributes(doc, "[data-end-value]", "data-end-value") == [], name
  end

  # User story (#1433, D-A2; the edges the amendment left open):
  # As the operator whose window starts on a day the bands add up to zero
  # (a buy booked before the money that pays it), or whose bands add up to
  # more than zero on no day at all,
  # I want the axis indexed to the first day whose total is above zero and
  # told so, and no label where there is none,
  # so that no axis divides by zero, turns upside down or invents a scale.
  #
  # Acceptance criteria:
  # - The labels read in percent of the first total above zero and the ⓘ
  #   names that day; with none the hairlines and bands stay, the labels go
  #   and the ⓘ says why.
  test "in the privacy mode 100 % is the first day whose total is above zero" do
    for {name, security, cash, labels, note} <- [
          {"the third day", [300, 300, 300, 300, 300], [-300, -300, 200, 200, 200],
           ["−100%", "−50%", "0%", "50%", "100%"],
           "the bands’ total on 2026-06-03, the first day it is above zero (100%)"},
          {"no day", [300, 300, 290, 280, 270], [-300, -300, -300, -300, -300], [],
           "the axis has no labels: the bands’ total is above zero on no day of the window"}
        ] do
      answer = answer([band("category:1", "Growth", security), band("cash", nil, cash)])
      doc = in_privacy_mode(fn -> stack(answer) end)

      assert ticks(doc) == labels, name
      assert method(doc) =~ "In the privacy mode", name
      assert method(doc) =~ note, name
      assert length(Floki.find(doc, "line.chart-plot__rule")) >= 2, name
      assert Floki.find(doc, "path.stack-band") != [], name
      assert_no_amount(doc, name)
    end
  end

  # -- the TTWROR lines ---------------------------------------------------------------

  # Income's own line and its two parts: Dividends bought on the third day,
  # „Income (direct)“ held throughout.
  defp income_lines do
    parent = line("category:2", "Income", ["0", "-0.01", "0", "0.01", "0.02"])

    in_income(
      [
        line("category:3", "Dividends", [nil, nil, "0", "0.03", "0.05"]),
        line("direct:2", "Income", ["0", "-0.01", "-0.04", "-0.08", "-0.1"])
      ],
      parent: parent
    )
  end

  # User story (FR-57, I28; board 03 ① and ②; I22: percentages stay):
  # As the operator comparing the parts of a category by their return, with
  # the privacy mode on or off,
  # I want one line per band, the category's own bold and first in the
  # legend, and a line that starts late marked,
  # so that I see which part earned what, and since when.
  #
  # Acceptance criteria:
  # - The legend lists the bold line first, then the lines in the answer's
  #   order, each with its TTWROR only; the bold line is drawn last, on top.
  # - A line whose band had no value on the first day starts at a dot, and
  #   the legend says from which day each line runs; where all run through the
  #   window it has no such column.
  # - The privacy mode changes nothing: no amount is in either picture.
  test "the TTWROR lines stand under the bold line, a late one starts at a dot" do
    doc = lines(income_lines(), colors: %{"category:3" => "#2563eb", "direct:2" => "#0d9488"})

    assert for(row <- Floki.find(doc, "#lines-legend tbody tr"), do: text(row)) == [
             "Income (bold) 2026-06-01 +2.0",
             "Dividends 2026-06-03 +5.0",
             "Income (direct) 2026-06-01 −10.0"
           ]

    assert texts(doc, "#lines-legend thead th") == ["Subcategory", "Since", "TTWROR %"]

    throughout = in_income([line("direct:2", "Income", ["0", "0", "0", "0", "0"])])
    assert texts(lines(throughout), "#lines-legend thead th") == ["Subcategory", "TTWROR %"]

    assert attributes(doc, "g.stack-line", "data-band") == [
             "direct:2",
             "category:3",
             "category:2"
           ]

    for bold <- ["g.stack-line--bold", "#lines-legend tr.is-strong"],
        do: assert(attributes(doc, bold, "data-band") == ["category:2"], bold)

    assert attributes(doc, ".stack-line-start", "data-band") == ["category:3"]
    assert_no_amount(doc, "without the mode")

    masked =
      in_privacy_mode(fn ->
        lines(income_lines(), colors: %{"category:3" => "#2563eb", "direct:2" => "#0d9488"})
      end)

    assert masked == doc
  end

  # User story (#1620; the chart language's rules 4, 5 and 8):
  # As the operator reading the lines on a phone,
  # I want their values beside the plot and their dates under it, in the size
  # of the interface, as the stack has them,
  # so that no two values lie on each other where the chart is narrow.
  #
  # Acceptance criteria:
  # - The plot is the chart language's, named for a screen reader, and draws
  #   no SVG text, which would shrink with the chart.
  # - Its values are round steps in percent, 0 % on the zero line; its dates
  #   stand under it.
  # - A line that starts late starts on the zero line.
  test "the lines' values stand in a gutter beside the plot, 0 % on the zero line" do
    doc = lines(income_lines())

    plot = node!(doc, "figure[data-chart='lines']")
    assert Floki.attribute(plot, "role") == ["img"]
    assert Floki.attribute(plot, "aria-label") == ["TTWROR per category over time"]
    assert Floki.find(doc, "svg text") == []

    assert ticks(doc) == ["−10%", "−5%", "0%", "+5%"]
    assert texts(doc, ".chart-plot__x [data-role='plot-date']") != []

    [zero] = attributes(doc, "line.chart-plot__rule.is-zero", "y1")
    assert text(doc, "[data-role='plot-value'][data-y='#{zero}']") == "0%"

    [{_x, start} | _] = doc |> attribute(".stack-line-start", "d") |> path_points()
    assert start == String.to_float(zero)
  end

  # User story (#1620):
  # As the operator whose ledger is still empty, or whose period holds one day,
  # I want the chart's place to say so,
  # so that the page stands instead of failing.
  #
  # Acceptance criterion: an answer without a day, and one of a single day,
  # draw a sentence and no plot, in both series.
  test "a period without two days draws a sentence, in both series" do
    none = answer([], dates: [], start_date: nil, end_date: nil)
    one = [hd(@dates)]

    bands = [
      Map.merge(
        band("category:2", "Income", [100]),
        line("category:2", "Income", ["0"])
      )
    ]

    total = Map.merge(hd(bands), %{kind: :total, returns: [], ttwror: nil})

    for {draw, empty} <- [{&stack/1, none}, {&lines/1, none}, {&lines/1, %{none | parent: total}}] do
      doc = draw.(empty)
      assert text(doc, "[data-role='stack-empty']") == "No values in this period."
      assert Floki.find(doc, "[data-chart]") == []

      doc = draw.(answer(bands, dates: one, start_date: hd(one), end_date: hd(one)))
      assert Floki.find(doc, "[data-chart]") == []
      assert Floki.find(doc, "[data-role='stack-empty']") == []
    end
  end

  # -- the words --------------------------------------------------------------------

  # The method behind the ⓘ at the basis line's end.
  defp method(doc), do: text(doc, "[data-role='stack-basis'] [data-role='section-info'] p")

  # The bands and lines of each request: a value answer draws its closes, a
  # TTWROR answer its returns.
  defp both_scales(keys) do
    for {key, name} <- keys do
      Map.merge(
        band(key, name, [100, 100, 100, 100, 100]),
        line(key, name, ["0", "0", "0", "0", "0"])
      )
    end
  end

  # User story (#1351, #1366, amendment D-A4, board 07 ① to ③; FR-56, boards
  # 02 ② and 03 ②; the closing act's design critic, D3):
  # As the operator reading the stack or the TTWROR lines,
  # I want one line over them that says what they show and in which unit, one
  # under them with the window and when it was computed, and the legend's head
  # to name its rows,
  # so that I read „Dividends“ as a part of „Income“, not as a category
  # beside it, and the chart is not followed by five open sentences.
  #
  # Acceptance criteria:
  # - The line over the chart names the classification, or the filter under
  #   one, and the unit its axis reads in: the currency, its millions from
  #   steps of 100,000 on, or a percent.
  # - The head reads "Subcategory" only where the rows are a filtered
  #   category's sub-categories, else "Category", and "Security" at that
  #   level.
  # - The ⓘ says what the bands leave out.
  test "the basis line and the legend's head name what each request shows" do
    dividends = {"category:3", "Dividends"}
    income = {"category:2", "Income"}
    alpha = {"security:1", "Alpha Synthetic AG"}
    filter = [category_id: @income.id, category: @income]

    for {name, fields, keys, head, value, ttwror, holds} <- [
          {"the categories", [], [income], "Category", "Market value per category of “Strategy”",
           "TTWROR per category of “Strategy”",
           "Cash and the unassigned rest are bands of their own."},
          {"the securities", [level: :security], [alpha], "Security",
           "Market value per security and the cash", "TTWROR per security",
           "Cash is a band of its own."},
          {"a category's parts", filter, [dividends, {"direct:2", "Income"}], "Subcategory",
           "Market value of “Income” by sub-category", "TTWROR of “Income” by sub-category",
           "“Income (direct)” the securities filed in “Income” itself"},
          {"a category without securities of its own", filter, [dividends], "Subcategory",
           "Market value of “Income” by sub-category", "TTWROR of “Income” by sub-category",
           "Each sub-category over its whole subtree; no cash, no unassigned rest."},
          {"a category without parts", filter, [income], "Category", "Market value of “Income”",
           "TTWROR of “Income”", "Without cash and the unassigned rest"},
          {"a category's securities", [level: :security] ++ filter, [alpha], "Security",
           "Market value per security of “Income”", "TTWROR per security of “Income”",
           "Without cash and the unassigned rest"},
          {"a category's total", [level: :total] ++ filter, [income], "Category",
           "Market value of “Income”", "TTWROR of “Income”",
           "Without cash and the unassigned rest"},
          {"the unassigned rest", [category_id: :unclassified], [{"unclassified", nil}],
           "Category", "Market value of what “Strategy” files nowhere",
           "TTWROR of what “Strategy” files nowhere", "Without cash and the unassigned rest"}
        ] do
      answer = keys |> both_scales() |> answer(fields)
      window = "2026-06-01 – 2026-06-05 · computed 2026-06-05 08:30 UTC"
      {stack, lines} = {stack(answer), lines(answer)}

      assert StackedChart.caption(answer, :value) == value <> ", EUR", name
      assert StackedChart.caption(answer, :ttwror) == ttwror <> ", %", name
      assert text(stack, "[data-role='stack-basis-line']") == window, name
      assert text(lines, "[data-role='stack-basis-line']") == window, name
      assert text(stack, "#stack-legend thead th:first-child") == head, name
      assert text(lines, "#lines-legend thead th:first-child") == head, name
      assert method(stack) =~ holds, name
    end

    wealth = answer([band("category:1", "Growth", List.duplicate(1_200_000, 5))])
    shown = "Market value per category of “Strategy”, "
    assert StackedChart.caption(wealth, :value) == shown <> "million EUR"
    assert in_privacy_mode(fn -> StackedChart.caption(wealth, :value) end) == shown <> "%"
  end

  # User story (ADR-0062's third amendment of 2027-01-01, point 2; board
  # ux-design-2027-01-01-sprint46/01 ②):
  # As the operator reading what each part of my wealth did,
  # I want the legend as a table with the units in its head, and where there is
  # room the course of each part on its own scale,
  # so that I compare two figures by eye and see what a small part did, whose
  # course in the stack is a straight edge.
  #
  # Acceptance criteria:
  # - A row holds the band's value without cents, the exact one to hear, its
  #   share and its change, which alone is coloured.
  # - Its course stands in a column for wide places, in the privacy mode too,
  #   and names no amount; a period without two days has none.
  test "the legend is a table, each band's course on its own scale" do
    doc = stack(overdrawn(), colors: @colors)

    assert for(row <- Floki.find(doc, "#stack-legend tbody tr"), do: hd(heard(row, "tr"))) == [
             "Income 12,500.00 27.0 +4.2",
             "Growth 33,000.00 70.0 +10.0",
             "Cash 1,500.00 3.0 0.0"
           ]

    assert texts(doc, ".whole-amount__brief") == ["12,500", "33,000", "1,500"]

    for role <- ["stack-value", "stack-share"],
        do: assert(Floki.find(doc, "[data-role='#{role}']:is(.is-positive, .is-negative)") == [])

    change = Floki.find(doc, "[data-role='stack-change']")

    assert Enum.map(change, &classes(&1, "td")) == [
             ~w(num is-positive),
             ~w(num is-positive),
             ~w(num)
           ]

    masked = in_privacy_mode(fn -> stack(overdrawn(), colors: @colors) end)

    courses =
      &attributes(&1, "td[data-wide][data-role='stack-course'] .widget-spark__course", "d")

    assert length(Enum.uniq(courses.(doc))) == 3
    assert courses.(masked) == courses.(doc)

    day = answer([band("cash", nil, [100])], dates: [hd(@dates)], end_date: hd(@dates))
    assert courses.(stack(day)) == []
  end

  # User story (#1366, amendment D-A4; I1; FR-57):
  # As the operator reading the stack or the TTWROR lines,
  # I want the method behind the ⓘ at the basis line's end, in short
  # sentences that hold for what is drawn,
  # so that I know how a band is measured before I compare two.
  #
  # Acceptance criteria:
  # - The stack: its currency, the change without flows, the order, the part
  #   below zero where there is one, and what a click does where one does
  #   something.
  # - The lines: each band's own time-weighted return; its flows; no
  #   dividend; the start of a late one; a day opening below zero (ML1); how
  #   many are shown; their order; which line is bold, and that the view's
  #   counts its flows as the bands do and holds the fees and taxes of trades
  #   besides (#1706).
  test "the ⓘ holds the method of what is drawn" do
    view = line("total", nil, ["0", "0", "0", "0", "0"])
    flat = answer([band("category:1", "Growth", [100, 100, 100, 100, 100])])
    drill = [item: "", filters: %{"category:1" => 1}]
    categories = answer([line("category:1", "Growth", ["0", "0", "0", "0", "0"])], parent: view)

    click = "A click on a category filters the stack to it and keeps the level"
    click_line = "A click on a category filters the lines to it and keeps the level"
    below_zero = "Below zero a band is drawn under the zero line"
    view_flows = "The view's line counts its flows the same way."

    for {name, doc, says, silent} <- [
          {"a stack by size", stack(flat, drill),
           [
             "Market value at each day's close, in EUR.",
             "Change without deposits and withdrawals.",
             "The largest band at the bottom; the legend reads like the stack, top band first.",
             click
           ], [below_zero, "largest change", "privacy mode"]},
          {"a stack by change in USD", stack(%{flat | sort: :change, base_currency: "USD"}),
           ["in USD.", "The band with the largest change at the bottom"],
           ["The largest band", click]},
          {"an overdrawn stack", stack(overdrawn()), [below_zero], [click]},
          {"the view's lines", lines(categories, drill),
           [
             "Each band's own time-weighted return over the window (TTWROR), not stacked",
             "A band's flows are its buys, sells and deliveries: an inflow at the day's start, an outflow at its end.",
             "Dividends and interest are no flow",
             "starts at 0% on that day, at a dot",
             "A day on which a band opens at or below zero, a short, adds no return",
             "At most eight lines, the largest by value at the window's end; none for the cash or the unassigned rest.",
             "then the lines by value at the window's end",
             "The bold line is the view's own TTWROR.",
             view_flows <>
               " It also contains the fees and taxes of trades, which no band's line does.",
             click_line
           ], ["by TTWROR, largest first"]},
          {"a filter's lines by change", lines(%{income_lines() | sort: :change}),
           [
             "At most eight lines, the largest by value at the window's end.",
             "then the lines by TTWROR, largest first",
             "The bold line is “Income”, the filter's."
           ], [view_flows, click_line, "none for the cash"]}
        ] do
      for sentence <- says, do: assert(method(doc) =~ sentence, "#{name}: #{sentence}")
      for sentence <- silent, do: refute(method(doc) =~ sentence, "#{name}: #{sentence}")
    end
  end

  # User story (I23, board 01 A; FR-56, board 02: „‹Name› (direkt)“; FR-57;
  # the closing act's design critic, D3):
  # As the operator reading the stack in my language,
  # I want each fixed band and column named in it, the change by one word,
  # so that one word names one figure.
  #
  # Acceptance criteria:
  # - In German the sort reads „Veränderung“ and the legend's column its
  #   short form, where the rest of the app says „Änderung“.
  # - The API names a band of kind direct by the category's plain name; the
  #   screen adds "(direct)", in German „(direkt)“.
  test "the fixed words follow the language" do
    legend = fn key, name ->
      fn ->
        [band(key, name, [1, 1, 1, 1, 1])] |> answer() |> stack() |> text("tbody th")
      end
    end

    total = line("total", nil, ["0", "0", "0", "0", "0"])

    for {name, read, english, german} <- [
          {"the sort by change", fn -> text(bar(sort: "size"), "[data-sort='change']") end,
           "Change", "Veränderung"},
          {"the axis' label", fn -> text(bar(axis: "zero"), "#stack-axis-label-2") end, "Axis",
           "Achse"},
          {"the axis' choices", fn -> text(bar(axis: "zero"), "[data-role='stack-axis']") end,
           "Window From 0", "Ausschnitt ab 0"},
          {"the legend's change", fn -> text(stack(overdrawn()), "thead th:last-child") end,
           "Change %", "Veränd. %"},
          {"the basis on the change", fn -> method(stack(overdrawn())) end,
           "Change without deposits", "Veränderung ohne Ein- und Auszahlungen"},
          {"a category's own securities", legend.("direct:2", "Income"), "Income (direct)",
           "Income (direkt)"},
          {"the cash", legend.("cash", nil), "Cash", "Cash"},
          {"the unassigned rest", legend.("unclassified", nil), "Unassigned", "Nicht zugeordnet"},
          {"the rest of many", legend.("other", nil), "Other", "Sonstige"},
          {"a category's parts",
           fn -> text(lines(income_lines()), "#lines-legend thead th:first-child") end,
           "Subcategory", "Unterkategorie"},
          {"the view's line",
           fn -> text(lines(answer([], parent: total)), "#lines-legend tbody th") end,
           "View (bold)", "Ansicht (fett)"}
        ] do
      assert read.() =~ english, name
      assert in_german(read) =~ german, name
    end
  end

  # -- the bar -----------------------------------------------------------------------

  @classifications [%{id: 7, key: nil, name: "Strategy"}, %{id: 8, key: "asset_class", name: "x"}]

  # The bar of the section `-2`, as the page gives it its parts.
  defp bar(parts) do
    (&StackedChart.controls/1)
    |> render_component(Keyword.merge([item: "-2", id_suffix: "-2"], parts))
    |> Floki.parse_fragment!()
  end

  # The path of the same section.
  defp path(crumbs) do
    (&StackedChart.path/1)
    |> render_component(item: "-2", id_suffix: "-2", crumbs: crumbs)
    |> Floki.parse_fragment!()
  end

  # A segmented control's options: `{text, the choice it sends, chosen?}`.
  defp options(doc, choice) do
    for button <- Floki.find(doc, "[data-role='stack-#{choice}'] button") do
      chosen? = attribute(button, "button", "aria-pressed") == "true"
      assert "is-active" in classes(button, "button") == chosen?

      assert press(button) |> Map.take(~w(phx-click phx-value-item)) == %{
               "phx-click" => "stack_view",
               "phx-value-item" => "-2"
             }

      {text(button), press(button)["phx-value-#{choice}"], chosen?}
    end
  end

  # What a press on the one element sends.
  defp press(element) do
    [{_tag, attributes, _children}] = List.wrap(element)
    for {"phx-" <> _ = name, value} <- attributes, into: %{}, do: {name, value}
  end

  # User story (I23, FR-53; issue 1435; board 01 A; ADR-0062's amendment of
  # 2027-01-01, point 6):
  # As the operator choosing the chart's classification, order and axis, by
  # pointer, keyboard or screen reader,
  # I want each control named, the chosen option marked, and the path to the
  # filter I am in over the chart,
  # so that I know what I am looking at and how to step back.
  #
  # Acceptance criteria:
  # - Under a filter, and only there, the path is a navigation named "Stack": each step
  #   up sets its filter, the last one is the place shown
  #   (`aria-current="location"`), which a script can focus.
  # - Order and axis are groups named by their labels; a press names the
  #   section and the option, the chosen one is `aria-pressed`.
  # - The classification is a select with its label; a built-in tree reads
  #   in the page's language. Its change names the section too.
  # - Every id carries the section's suffix.
  test "the bar names its groups and its section, and marks the chosen options" do
    doc = bar(sort: "change", axis: "window", trees: @classifications, tree: 7)
    path = path([{"All categories", ""}, {"Income", "3"}, {"Dividends", "5"}])
    assert path([]) == []

    assert attribute(path, "[data-role='stack-crumbs']", "aria-label") == "Stack"
    assert text(path, "nav[data-role='stack-crumbs']") == "All categories › Income › Dividends"

    assert for(step <- Floki.find(path, "[data-role='stack-crumbs'] button"), do: press(step)) ==
             for(
               filter <- ["", "3"],
               do: %{
                 "phx-click" => "stack_view",
                 "phx-value-item" => "-2",
                 "phx-value-filter" => filter
               }
             )

    assert text(path, "#stack-crumbs-current-2[aria-current='location'][tabindex='-1']") ==
             "Dividends"

    assert options(doc, "sort") == [{"Size", "size", false}, {"Change", "change", true}]
    assert options(doc, "axis") == [{"Window", "window", true}, {"From 0", "zero", false}]

    for {role, name} <- [{"stack-axis", "Axis"}, {"stack-sort", "Sort"}] do
      assert attribute(doc, "[data-role='#{role}']", "role") == "group"
      assert text(doc, "#" <> attribute(doc, "[data-role='#{role}']", "aria-labelledby")) == name
    end

    form = node!(doc, "form#stack-classification-form-2")
    assert Floki.attribute(form, "phx-change") == ["stack_view"]
    assert attribute(form, "input[type='hidden'][name='item']", "value") == "-2"
    assert text(form, "label[for='stack-classification-2']") == "Classification"
    assert attribute(form, "select#stack-classification-2", "name") == "tree"

    assert for(
             option <- Floki.find(form, "option"),
             do: {hd(Floki.attribute(option, "value")), text(option)}
           ) ==
             [{"7", "Strategy"}, {"8", "Asset class"}]

    assert attribute(form, "option[selected]", "value") == "7"
  end

  # User story (I23, plan D-4; I43, Sprint 30 W1; the owner's report of
  # 2026-11-11):
  # As the operator switching the level,
  # I want the bar to hold only the controls that do something there,
  # so that none of them is dead.
  #
  # Acceptance criteria:
  # - Each control stands where its choice is given and nowhere else; with
  #   none there is no bar. Which level gives which is
  #   test/portfolixir_web/live/dashboard_stacked_chart_live_test.exs.
  test "the bar holds the controls it is given, and is absent without one" do
    for {name, parts, groups} <- [
          {"an axis", [axis: "zero"], ["Axis"]},
          {"an order", [sort: "size"], ["Sort"]},
          {"a classification", [trees: @classifications], ["Classification"]},
          {"all three", [axis: "zero", sort: "size", trees: @classifications],
           ["Axis", "Classification", "Sort"]}
        ] do
      assert {name, texts(bar(parts), ".control-bar__label")} == {name, groups}
    end

    assert bar([]) == []
  end

  # User story (FR-56; ADR-0062's amendment of 2027-01-01, point 6):
  # As the operator pressing a band, or its name beside the chart,
  # I want the section filtered to it, where it is a category,
  # so that I look into a category without leaving the page, and nothing
  # that looks like a filter does nothing.
  #
  # Acceptance criteria:
  # - At „Kategorien“ a category and the unassigned rest are filters; cash,
  #   "Other" and the filter's own "(direct)" band are none, nor is any band
  #   at another level.
  # - A press on the band and one on its row's name send the same filter; a
  #   band that is none, and a figure without a section, send nothing.
  test "a category's band is a filter, every other band is not" do
    bands = [
      band("category:1", "Growth", [300, 310, 320, 330, 340]),
      band("unclassified", nil, [50, 50, 50, 50, 40]),
      band("cash", nil, [20, 20, 20, 20, 21]),
      band("other", nil, [10, 10, 10, 10, 9])
    ]

    result = %{answer(bands) | level: :category}
    filters = %{"category:1" => 1, "unclassified" => :unclassified}
    assert StackedChart.filters(result) == filters
    assert StackedChart.filters(%{result | level: :security}) == %{}
    assert StackedChart.filters(%{result | category_id: 1}) == %{}

    doc = stack(result, item: "-2", filters: filters)

    for {key, filter} <- %{"category:1" => "1", "unclassified" => "unclassified"},
        pressed <- ["path.stack-band[data-band='#{key}']", "tr[data-band='#{key}'] button"] do
      assert {pressed, doc |> Floki.find(pressed) |> Enum.take(1) |> press()} ==
               {pressed,
                %{
                  "phx-click" => "stack_view",
                  "phx-value-item" => "-2",
                  "phx-value-filter" => filter
                }}
    end

    for key <- ["cash", "other"] do
      assert Floki.find(doc, "[data-band='#{key}'][phx-click], [data-band='#{key}'] button") == []
    end

    assert Floki.find(stack(result, filters: filters), "[phx-click]") == []
  end
end
