defmodule PortfolixirWeb.Dashboard.Widgets.KeyFiguresTest do
  # The module of the section „Kennzahlen“, drawn without a page from a
  # valuation and a performance as the reads give them. Its figures against
  # the API's are
  # test/portfolixir_web/live/dashboard_holdings_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DashboardFixtures, only: [item: 4]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, heard: 2, text: 1, text: 2, texts: 2]

  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Composition
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.KeyFigures
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.Portfolio.CategoryColors
  alias PortfolixirWeb.PrivacyMode

  @colors %{"etf" => "#0891b2", "equity" => "#112233", "crypto" => "#f59e0b"}

  # What a valuation of `cash` and a holding per `{class, value}` answers, a
  # value of nil for one nothing prices.
  defp valuation(held, cash) do
    positions =
      for {{class, value}, id} <- Enum.with_index(held) do
        value = value && Decimal.new(value)
        %{asset_class: class, security_id: id, valued: value != nil, market_value: value}
      end

    cash = Decimal.new(cash)

    securities =
      for(%{market_value: %Decimal{} = value} <- positions, do: value)
      |> Enum.reduce(Decimal.new(0), &Decimal.add/2)

    total = Decimal.add(securities, cash)

    %{
      total_with_cash: total,
      total_value: securities,
      total_cash: cash,
      unvalued_cash_count: 0,
      cash_quote: Decimal.new("0.2"),
      base_currency: "EUR",
      by_asset_class: Composition.by_asset_class(positions, cash, total)
    }
  end

  # „Kennzahlen“ at `size` over a year, its performance's figures replaced by
  # `changes`.
  defp draw(size, changes, valuation \\ valuation([{"etf", "4000"}], "6000")) do
    [item] = Widget.items([item("wealth_key_figures", size, 1, 1)], nil, [])
    today = Clock.today()

    card = %{
      valuation: valuation,
      class_colors: @colors,
      performance: performance(changes, today)
    }

    scope = Gettext.dgettext(PortfolixirWeb.Gettext, "default", "View %{view}", view: "Alles")

    document(
      render_component(&KeyFigures.widget/1,
        item: item,
        period: "1y",
        card: card,
        scope_label: scope
      )
    )
  end

  # The performance as the read answers it, or the refusal it can answer.
  defp performance(:refused, _today), do: :error

  defp performance(changes, today) do
    Map.merge(
      %{
        start_value: Decimal.new("9990"),
        end_value: Decimal.new("10000"),
        net_external_flows: Decimal.new("0"),
        result: Decimal.new("10"),
        ttwror: Decimal.new("0.004"),
        irr: Decimal.new("0.004"),
        mwr: Decimal.new("0.004"),
        start_date: Date.add(today, -400),
        end_date: today,
        base_currency: "EUR",
        wealth_multiple: nil
      },
      changes
    )
  end

  # The legend as it reads, a line each: {part, its name and its share}. The
  # „Zeile“ writes the share's unit once, over its column.
  defp legend(page) do
    for line <- Floki.find(page, "[data-role='kf-part']") do
      words =
        case Floki.find(line, "[data-role='kf-share']") do
          [] -> text(line)
          [cell] -> text(line, "th") <> " " <> text(cell) <> attribute(cell, "td", "data-label")
        end

      {hd(Floki.attribute(line, "data-part")), String.replace(words, "—%", "—")}
    end
  end

  # The bar's segments in their order: {part, its share of the bar, colour}.
  defp segments(page) do
    for segment <- Floki.find(page, "[data-role='kf-segment']") do
      [style] = Floki.attribute(segment, "style")
      [_, share, color] = Regex.run(~r/\Aflex-grow: ([\d.]+); background: (#\w{6})\z/, style)
      {hd(Floki.attribute(segment, "data-part")), digits(Decimal.new(share)), color}
    end
  end

  # User story (ADR-0062, amendment of 2026-12-31, points 1 and 2):
  # As the operator who has the total in „Gesamtwert“,
  # I want „Kennzahlen“ to show what the wealth consists of,
  # so that a dashboard that holds both tells me two things, not one twice.
  #
  # Acceptance criteria:
  # - A line for every class the valuation answers, its name and its share, the
  #   largest first, and the cash last; the bar a segment for each, as wide as
  #   its share, in its class's colour, a class nobody gave in the grey of the
  #   unclassified.
  # - S lists four classes, and of more the three largest and the others as one
  #   line with their number and their share together; M lists seven, and of
  #   more the six largest so. The „Zeile“, as tall as its content, lists all.
  # - A class below zero, an overdrawn cash too, has its line with its sign and
  #   no segment.
  # - Where the total is not above zero no part has a share: the widget says so
  #   in place of the bar.
  test "a line and a segment for each part of the wealth, the cash last" do
    {unclassified, others, cash} =
      {CategoryColors.unassigned(), CategoryColors.others(), CategoryColors.cash()}

    four = [{"etf", "46"}, {"equity", "24"}, {nil, "12"}, {"crypto", "6"}]

    four_lines = [
      {"etf", "ETF 46.0%"},
      {"equity", "Equity 24.0%"},
      {"none", "Unclassified 12.0%"},
      {"crypto", "Cryptocurrency 6.0%"},
      {"cash", "Cash 12.0%"}
    ]

    four_segments = [
      {"etf", "0.46", "#0891b2"},
      {"equity", "0.24", "#112233"},
      {"none", "0.12", unclassified},
      {"crypto", "0.06", "#f59e0b"},
      {"cash", "0.12", cash}
    ]

    eight = [
      {"etf", "20"},
      {"equity", "18"},
      {"crypto", "16"},
      {"bond", "14"},
      {"fund", "12"},
      {"index", "10"},
      {"other", "8"},
      {"warrant", "6"}
    ]

    three_lines = [
      {"etf", "ETF 20.0%"},
      {"equity", "Equity 18.0%"},
      {"crypto", "Cryptocurrency 16.0%"}
    ]

    three_segments = [
      {"etf", "0.2", "#0891b2"},
      {"equity", "0.18", "#112233"},
      {"crypto", "0.16", "#f59e0b"}
    ]

    three_more = [{"bond", "Bond 14.0%"}, {"fund", "Fund 12.0%"}, {"index", "Index 10.0%"}]

    in_grey =
      for {class, share} <- [bond: "0.14", fund: "0.12", index: "0.1"],
          do: {"#{class}", share, unclassified}

    rows =
      for(
        size <- ~w(S M row),
        do: {{size, "four classes"}, four, "12", four_lines, four_segments}
      ) ++
        [
          {{"S", "eight classes, the cash below zero"}, eight, "-4",
           three_lines ++ [{"others", "5 more classes 50.0%"}, {"cash", "Cash −4.0%"}],
           three_segments ++ [{"others", "0.5", others}]},
          {{"M", "eight classes, the cash below zero"}, eight, "-4",
           three_lines ++
             three_more ++ [{"others", "2 more classes 14.0%"}, {"cash", "Cash −4.0%"}],
           three_segments ++ in_grey ++ [{"others", "0.14", others}]},
          {{"row", "eight classes, the cash below zero"}, eight, "-4",
           three_lines ++
             three_more ++
             [{"other", "Other 8.0%"}, {"warrant", "Warrant 6.0%"}, {"cash", "Cash −4.0%"}],
           three_segments ++
             in_grey ++ [{"other", "0.08", unclassified}, {"warrant", "0.06", unclassified}]},
          {{"S", "a class below zero"}, [{"etf", "70"}, {"warrant", "-20"}], "50",
           [{"etf", "ETF 70.0%"}, {"warrant", "Warrant −20.0%"}, {"cash", "Cash 50.0%"}],
           [{"etf", "0.7", "#0891b2"}, {"cash", "0.5", cash}]},
          {{"M", "a total of zero"}, [{"etf", "30"}], "-30",
           [{"etf", "ETF —"}, {"cash", "Cash —"}], []}
        ]

    for {{size, _name} = row, held, cash_total, lines, drawn} <- rows do
      page = draw(size, %{}, valuation(held, cash_total))
      assert {row, legend(page)} == {row, lines}
      assert {row, segments(page)} == {row, drawn}

      assert {row, texts(page, "[data-role='kf-no-shares']")} ==
               {row, if(drawn == [], do: ["No shares: the total is not above zero."], else: [])}
    end
  end

  # User story (ADR-0062, amendment of 2026-12-31, points 1 and 2):
  # As the operator reading the dashboard beside someone, in either language,
  # I want the parts' shares shown and no amount given away,
  # so that the privacy mode hides what it hid before and nothing more.
  #
  # Acceptance criteria:
  # - S and M print neither the total nor the cash quote, nor the amounts of
  #   the securities and the cash; the „Zeile“, whose bridge adds up to the
  #   total, prints all of them.
  # - A position without a value is counted in the footer's warning line;
  #   none, no line.
  # - With the privacy mode on, each share stays and each amount is the mask.
  # - The classes, the line for the others and what the shares are of read
  #   German in German.
  test "S and M print no total and no cash quote, and a share is never hidden" do
    held = [
      {"etf", "4000"},
      {"equity", "2000"},
      {"crypto", "1500"},
      {"bond", "700"},
      {nil, "300"},
      {"fund", nil}
    ]

    worth = valuation(held, "1500")
    figures = ["10,000.00", "8,500.00", "1,500.00", "Cash quote 20.0%"]

    for {size, printed} <- [{"S", []}, {"M", []}, {"row", figures}] do
      page = draw(size, %{}, worth)
      words = page |> Floki.filter_out(".widget__head") |> text()

      assert {size, Enum.filter(figures, &(words =~ &1))} == {size, printed}

      assert text(page, "[data-role='kf-unvalued']") =~ "1 position without a value", size

      assert Floki.find(draw(size, %{}), "[data-role='kf-unvalued']") == []

      # A cash account without an exchange rate is in no part either (Sprint
      # 43, lens 1); „Gesamtwert“ beside it says so too.
      for {left_out, count, words} <- [
            {worth, 1, "1 position, 1 cash account without a value"},
            {valuation([{"etf", "4000"}], "6000"), 2, "2 cash accounts without a value"}
          ] do
        page = draw(size, %{}, %{left_out | unvalued_cash_count: count})
        # At S the line is as brief as the one „Gesamtwert“ shows beside it,
        # the counts its tooltip and a screen reader's.
        brief = if size == "S", do: "Not all in the total ", else: ""
        assert {size, text(page, "[data-role='kf-unvalued']")} == {size, "⚠ " <> brief <> words}

        assert {size,
                page
                |> Floki.find("[data-role='kf-unvalued'] [title]")
                |> Floki.attribute("title")} ==
                 {size, if(size == "S", do: [words], else: [])}
      end

      PrivacyMode.put(true)
      hidden = draw(size, %{}, worth)
      PrivacyMode.put(false)

      assert {size, legend(hidden)} == {size, legend(page)}
      refute hidden |> Floki.filter_out(".widget__head") |> text() =~ ~r/\d,\d{3}|10\.00/
      refute Floki.raw_html(hidden) =~ ~r/10,?000|8,?500/
    end

    Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
      page = draw("S", %{}, worth)

      assert Enum.map(legend(page), &elem(&1, 1)) == [
               "ETF 40,0\u00A0%",
               "Aktie 20,0\u00A0%",
               "Kryptowährung 15,0\u00A0%",
               "2 weitere Klassen 10,0\u00A0%",
               "Cash 15,0\u00A0%"
             ]

      assert text(page, "[data-role='kf-unvalued']") =~ "1 Position ohne Wert"

      assert text(
               draw("S", %{}, %{worth | unvalued_cash_count: 1}),
               "[data-role='kf-unvalued']"
             ) =~ "1 Position, 1 Verrechnungskonto ohne Wert"

      assert text(page, "[data-role='widget-scope']") == "Ansicht Alles"

      assert for(size <- ~w(S M row), do: text(draw(size, %{}), "[data-role='widget-scope']")) ==
               [
                 "Ansicht Alles Anteil am Gesamtwert",
                 "Ansicht Alles · Anteil am Gesamtwert",
                 "Ansicht Alles"
               ]
    end)
  end

  # User story (Sprint 46 W1; ADR-0062's third amendment of 2027-01-01, point
  # 2; board ux-design-2027-01-01-sprint46/01 ①):
  # As the operator who asks where the money is,
  # I want the asset classes as a table under their bar, the securities summed
  # and the cash last,
  # so that I read each amount with its share at one edge, not in two lines of
  # text.
  #
  # Acceptance criteria:
  # - At „Zeile“ a row per class with its name, its amount and its share, the
  #   units in the head; then „Wertpapiere“, the valuation's own total of them,
  #   as their sum; then the cash. Nothing else stands between.
  # - The amounts are without cents, each exact one in its tooltip.
  # - Under the table the cash quote, which counts deployable cash only, by its
  #   name.
  # - Where the total is not above zero the sum has no share either.
  test "at „Zeile“ the classes are a table with the securities as their sum" do
    page = draw("row", %{}, valuation([{"etf", "4000.5"}, {"equity", "2000"}], "1999.5"))
    table = Floki.find(page, "#dashboard-wealth-key-figures-classes")

    assert texts(table, "thead th") == ["Asset class", "EUR", "%"]

    rows =
      for row <- Floki.find(table, "tbody tr"),
          do: [text(row, "th") | heard(row, "td")]

    assert rows == [
             ["ETF", "4,000.50", "50.0"],
             ["Equity", "2,000.00", "25.0"],
             ["Securities", "6,000.50", "75.0"],
             ["Cash", "1,999.50", "25.0"]
           ]

    assert texts(table, "tr.is-strong th") == ["Securities"]
    assert attribute(table, "[data-part='etf'] .whole-amount", "title") == "4,000.50"
    assert texts(table, "[data-part='etf'] .whole-amount__brief") == ["4,001"]
    assert text(page, "[data-role='kf-cash-quote']") == "Cash quote 20.0%"

    none = draw("row", %{}, valuation([{"etf", "30"}], "-30"))
    assert heard(none, "[data-role='kf-securities'] td") == ["30.00", "—"]
  end

  # User story (Sprint 46 W1; board 01 ①):
  # As the operator who asks how the start became today's value,
  # I want the bridge as a small waterfall, a line per step,
  # so that I see at a glance whether money came in or was earned.
  #
  # Acceptance criteria:
  # - Four steps on one scale: the start from zero, the net flows from where
  #   the start ends, the result from where the flows end, today from zero.
  # - Money paid in or taken out is neutral, the result a gain or a loss.
  # - A start below zero, a debt, runs to the left of zero.
  # - Each step has its name and its figure; the end is the strong one.
  # - A bridge of zeros draws no bar.
  test "the bridge is a waterfall on one scale" do
    steps = fn start_value, flows, result, end_value ->
      page =
        draw("row", %{
          start_value: Decimal.new(start_value),
          net_external_flows: Decimal.new(flows),
          result: Decimal.new(result),
          end_value: Decimal.new(end_value)
        })

      for step <- Floki.find(page, "[data-role='key-figures-bridge'] [data-step]") do
        bar = Floki.find(step, "i")
        classes = bar |> Floki.attribute("class") |> Enum.flat_map(&String.split/1)
        {Floki.attribute(bar, "style"), classes, heard(step, "dd:not([aria-hidden])")}
      end
    end

    assert steps.("1000", "500", "-250", "1250") == [
             {["left: 0%; width: 66.67%"], ["waterfall__bar"], ["1,000.00"]},
             {["left: 66.67%; width: 33.33%"], ["waterfall__bar", "is-flow"], ["+500.00"]},
             {["left: 83.33%; width: 16.67%"], ["waterfall__bar", "is-negative"],
              [Format.signed_decimal(Decimal.new("-250"), 2)]},
             {["left: 0%; width: 83.33%"], ["waterfall__bar"], ["1,250.00"]}
           ]

    assert [{["left: 0%; width: 33.33%"], _, _}, {["left: 0%; width: 100%"], _, _}, _, _] =
             steps.("-500", "1500", "0", "1000")

    assert Enum.map(steps.("0", "0", "0", "0"), &elem(&1, 0)) == [[], [], [], []]

    page = draw("row", %{})
    start = Date.add(Clock.today(), -400)

    assert texts(page, "[data-role='key-figures-bridge'] dt") ==
             [Format.date(start), "Net flows", "Result", "Today"]

    assert attribute(page, "[data-role='bridge-start'] dt", "title") ==
             "Start " <> Format.date(start)

    assert texts(page, "[data-role='key-figures-bridge'] .is-strong dt") == ["Today"]
  end

  # User story (Sprint 46 W1; board 01 ①; the amendment's point 2):
  # As the operator who reads the total and what it earned,
  # I want the result, the TTWROR and the IRR under it in three even columns,
  # so that no figure hangs alone in a line and none has cents.
  #
  # Acceptance criteria:
  # - At „Zeile“ and at M each stands under its name, without the period, which
  #   the head marks; at „Zeile“ a line says what it is.
  # - The amounts are without cents, each exact one in its tooltip.
  # - A return says its sign by its colour, as it is displayed: one that reads
  #   0,0 has none.
  # - Where the performance read refused, three dashes.
  # - The result and the total read the same in the columns and in the bridge,
  #   also where the amount to the cent ends on half a unit.
  test "the result and the two returns stand in even columns" do
    changes = %{result: Decimal.new("-1234.56"), ttwror: Decimal.new("0.0004")}
    page = draw("row", changes)

    assert texts(page, ".figure-grid dt") == ["Result", "TTWROR", "IRR"]

    assert heard(page, ".figure-grid dd[data-figure]") ==
             [Format.signed_decimal(Decimal.new("-1234.56"), 2), "0.0%", "+0.4%"]

    assert texts(page, ".figure-grid__line") ==
             ["after inflows and outflows", "time-weighted", "money-weighted, p. a."]

    assert texts(page, ".figure-grid .is-negative .whole-amount__brief") ==
             [Format.signed_whole_money(Decimal.new("-1234.56"))]

    assert texts(page, ".figure-grid .is-positive") == ["+0.4%"]

    tile = draw("M", changes)
    assert texts(tile, ".widget-companions dt") == ["Result", "TTWROR", "IRR"]
    assert text(tile, "[data-role='kf-result'] .whole-amount__brief") =~ ~r/\A−1,235\z/u
    assert attribute(tile, "[data-role='kf-result'] .whole-amount", "title") =~ "1,234.56"

    refused = draw("row", :refused)
    assert texts(refused, ".figure-grid dd[data-figure]") == ["—", "—", "—"]
    assert Floki.find(refused, "[data-role='key-figures-bridge']") == []

    half =
      draw(
        "row",
        %{result: Decimal.new("0.497"), end_value: Decimal.new("1000.497")},
        valuation([{"etf", "400"}], "600.497")
      )

    brief = &text(half, "[data-role='#{&1}'] .whole-amount__brief")

    assert {brief.("kf-total"), brief.("kf-result-value")} ==
             {brief.("bridge-end"), brief.("bridge-result")}
  end

  # User story (#1358, „Kennzahlen“: the legend's „3 weitere Klassen“ is cut on
  # a tile of about 200 px):
  # As the operator with a narrow tile,
  # I want a name that gives way to its share whole in its tooltip,
  # so that I can still learn what the part is.
  test "a part's name is whole in its tooltip at every size" do
    held = for {class, value} <- [{"crypto", "5"}, {nil, "3"}], do: {class, value}

    for size <- ~w(S M row) do
      page = draw(size, %{}, valuation(held, "2"))

      titles =
        for part <- Floki.find(page, "[data-role='kf-part'] [title]"),
            [title] = Floki.attribute(part, "title"),
            title =~ ~r/\A\D/,
            do: title

      assert {size, titles} == {size, ["Cryptocurrency", "Unclassified", "Cash"]}
    end
  end

  # User story:
  # As the operator who trusts the bridge to add up,
  # I want a bridge whose rounded figures do not add up to say so,
  # so that a cent is never moved from one figure to another to hide it.
  #
  # Acceptance criteria:
  # - Figures that each round up (1.005 + 0 + 1.005 = 2.01) read to the cent as
  #   they round, 1.01 + 0.00 + 1.01 = 2.01, and the bridge says the gap −0.01;
  #   nothing is adjusted.
  # - Figures that add up say no gap.
  # - The bridge ends with the wealth multiple; where nothing is invested there
  #   is none, and it names none (ADR-0034 §3).
  test "a bridge whose rounded figures do not add up shows the gap, never a fudged figure" do
    bridge = "[data-role='key-figures-bridge']"

    for {start_value, end_value, result, figures, gap} <- [
          {"1.005", "2.01", "1.005", ["1.01", "0.00", "+1.01", "2.01"],
           ["⚠ rounding gap −0.01: each figure is rounded to the cent, none is changed"]},
          {"1.00", "2.50", "1.50", ["1.00", "0.00", "+1.50", "2.50"], []}
        ] do
      page =
        draw("row", %{
          start_value: Decimal.new(start_value),
          end_value: Decimal.new(end_value),
          result: Decimal.new(result)
        })

      assert heard(page, bridge <> " [data-step] dd.num") == figures
      assert texts(page, bridge <> " [data-role='bridge-gap']") == gap
    end

    multiple = fn value ->
      texts(draw("row", %{wealth_multiple: value}), bridge <> " [data-role='bridge-multiple']")
    end

    assert {multiple.(Decimal.new("1.08")), multiple.(nil)} == {["Multiple ×1.08"], []}
  end

  # User story (ADR-0034 section 2):
  # As the operator who reads what my money earned over a window,
  # I want a window shorter than a year shown as the period's MWR and any
  # other as the annualised IRR, each under its own name,
  # so that the gain of a few months is never blown up to a year's rate.
  #
  # Acceptance criteria:
  # - The first and the last day both count: 364 days are under a year, 365
  #   days are one.
  test "a window of 364 days reads the period's MWR, one of 365 days the IRR" do
    today = Clock.today()

    for {days, at_m, in_row} <- [
          {364, "MWR +0.4%", "MWR +0.4% money-weighted, not annualized"},
          {365, "IRR +0.8%", "IRR +0.8% money-weighted, p. a."}
        ] do
      window = %{
        start_date: Date.add(today, 1 - days),
        mwr: Decimal.new("0.004"),
        irr: Decimal.new("0.008")
      }

      for {size, words} <- [{"M", at_m}, {"row", in_row}] do
        shown = size |> draw(window) |> text("[data-role='kf-irr']")
        assert {days, size, shown} == {days, size, words}
      end
    end
  end

  # User story (#1670, ADR-0034, amendment of 2026-12-24):
  # As the operator who reads „Kennzahlen“ over a period whose money was there
  # for a few days,
  # I want the missing MWR explained in words,
  # so that I neither take the dash for a fault nor for a zero.
  #
  # Acceptance criteria:
  # - Both sizes say it with the dash, and the rule behind the widget's ⓘ, in
  #   English and in German.
  # - A period with a figure says neither, nor does one of a year or more,
  #   whose figure is the IRR.
  test "a period with days without money says why it states no MWR" do
    under_a_year = %{start_date: Date.add(Clock.today(), -200)}
    none = %{mwr: nil, mwr_reason: :days_without_money}
    short = "[data-role='kf-irr'] .figure-grid__line"

    for {language, words, rule} <- [
          {"en", "no figure, days without money",
           "held no money on more than one in twenty of its days"},
          {"de", "keine Angabe, Tage ohne Geld",
           "an mehr als einem von zwanzig Tagen kein Geld lag"}
        ] do
      Gettext.with_locale(PortfolixirWeb.Gettext, language, fn ->
        row = draw("row", Map.merge(under_a_year, none))
        assert {language, text(row, "[data-role='kf-irr-value']")} == {language, "—"}
        assert text(row, short) == words
        assert text(row, "[data-role='section-info']") =~ rule

        tile = draw("M", Map.merge(under_a_year, none))
        assert text(tile, "[data-role='kf-irr'] dd") == "— " <> words
        assert text(tile, "[data-role='section-info']") =~ rule

        for {changes, name} <- [{under_a_year, "a figure"}, {Map.put(none, :irr, nil), "a year"}] do
          other = draw("row", changes)
          refute text(other, short) == words, name
          refute text(other, "[data-role='section-info']") =~ rule, name
        end

        assert text(draw("row", Map.put(none, :irr, nil)), "[data-role='kf-irr-value']") == "—"
      end)
    end
  end

  # User story (the owner's report of 2027-01-01):
  # As the operator who reads „Kennzahlen“ with YTD on 1 January,
  # I want the dash under „MWR“ explained,
  # so that a period of one day does not read as a figure that failed.
  #
  # Acceptance criteria:
  # - Both sizes say it with the dash, in English and in German.
  # - A longer period says it neither with a figure nor without one.
  test "a period of one day says why it states no MWR" do
    today = Clock.today()
    none = %{mwr: nil, irr: nil, mwr_reason: :single_date}
    under = "[data-role='kf-irr'] .figure-grid__line"

    for {language, words} <- [
          {"en", "no figure, one day only"},
          {"de", "keine Angabe, nur ein Tag"}
        ] do
      Gettext.with_locale(PortfolixirWeb.Gettext, language, fn ->
        one_day = draw("row", Map.put(none, :start_date, today))
        assert {language, text(one_day, "[data-role='kf-irr-value']")} == {language, "—"}
        assert text(one_day, under) == words

        tile = draw("M", Map.put(none, :start_date, today))
        assert text(tile, "[data-role='kf-irr'] dd") == "— " <> words

        for changes <- [%{}, none] do
          longer = draw("row", Map.put(changes, :start_date, Date.add(today, -1)))
          refute text(longer, under) == words

          tile = draw("M", Map.put(changes, :start_date, Date.add(today, -1)))
          refute text(tile, "[data-role='kf-irr']") =~ words
        end
      end)
    end
  end

  # User story (#1690; ADR-0034, amendment of 2026-12-24):
  # As the operator who reads „Kennzahlen“ over a period in which a currency
  # got its first exchange rate,
  # I want the ⓘ to say what came in with it,
  # so that a result beside a return of nothing does not look like a fault.
  #
  # Acceptance criteria:
  # - The „Zeile“, which draws the bridge to the result, says the amount and
  #   the rule behind its ⓘ, in English and in German; the amount is masked in
  #   the privacy mode, as every amount is.
  # - A period in which none came in or went out says neither.
  test "a period with value without an exchange rate says so behind the ⓘ" do
    info = "[data-role='section-info']"

    for {language, amount, rule} <- [
          {"en", "Value without an exchange rate in the period: +2,500.00 EUR",
           "It is in the result but in no return"},
          {"de", "Wert ohne Wechselkurs im Zeitraum: +2.500,00 EUR",
           "Er steht im Ergebnis, aber in keiner Rendite"}
        ] do
      Gettext.with_locale(PortfolixirWeb.Gettext, language, fn ->
        entered = %{unrated_value: Decimal.new("2500")}
        page = draw("row", entered)
        assert text(page, info) =~ amount
        assert text(page, info) =~ rule

        PrivacyMode.put(true)
        hidden = text(draw("row", entered), info)
        PrivacyMode.put(false)
        assert hidden =~ rule
        refute hidden =~ "500"

        for none <- [%{}, %{unrated_value: Decimal.new("0")}],
            do: refute(text(draw("row", none), info) =~ rule)
      end)
    end
  end

  # User story (ADR-0024, modification 2; #1620: the badge left „Vermögen“):
  # As the operator whose view reads two buckets that share an account,
  # I want „Kennzahlen“ to say that the total counts the account once,
  # so that I do not add the buckets' own figures up to a larger one.
  #
  # Acceptance criteria:
  # - The „Zeile“ says so under the total, the rule behind its ⓘ; a view whose
  #   buckets share nothing, and Everything, say neither.
  # - S and M draw no total, so they say neither.
  test "the total of a view whose buckets overlap says that each account counts once" do
    note = "[data-role='overlap-badge']"
    rule = "may overlap and must not be summed"
    held = valuation([{"etf", "4000"}], "6000")

    for {size, overlap, said} <- [
          {"row", true, ["Overlapping buckets: accounts counted once"]},
          {"row", false, []},
          {"M", true, []},
          {"S", true, []}
        ] do
      page = draw(size, %{}, Map.put(held, :overlap, %{overlapping?: overlap}))

      assert {size, overlap, texts(page, note)} == {size, overlap, said}
      assert text(page, "[data-role='section-info']") =~ rule == (said != []), size
    end
  end

  # User story (Sprint 34 closing act, correctness lens, finding 3; #1149's
  # rule; Sprint 41 N4 for the „Zeile“):
  # As the operator who reads „Kennzahlen“ at M or as a „Zeile“,
  # I want TTWROR and IRR coloured by the percent as it is displayed,
  # so that a „+0.4%“ is a gain in colour too, as „Gesamtwert“ draws it, and
  # a „0.0%“ is neither.
  #
  # Acceptance criteria:
  # - 0.004 („+0.4%“) is a gain, −0.003 („−0.3%“) a loss; 0.0004 and −0.0004,
  #   displayed as zero, stay uncoloured, in both returns and at both sizes.
  # - The result beside them wears its own sign's colour; the total, which is
  #   merely large, none (UX-DR7, issue 637).
  # - The ⓘ says whose return the two are: the base currency's, exchange rates
  #   included (ADR-0034).
  test "the returns and the result are coloured by what is displayed, in the base currency" do
    colours = fn page, role ->
      page
      |> Floki.find(
        Enum.map_join(
          ["dd", "dd span", ".widget-figure__value"],
          ", ",
          &"[data-role='#{role}'] #{&1}"
        )
      )
      |> Floki.attribute("class")
      |> Enum.flat_map(&String.split/1)
      |> Enum.filter(&String.starts_with?(&1, "is-"))
    end

    rows =
      for size <- ~w(M row),
          {value, colour} <- [
            {"0.004", ["is-positive"]},
            {"-0.003", ["is-negative"]},
            {"0.0004", []},
            {"-0.0004", []}
          ],
          return <- [:ttwror, :irr] do
        page = draw(size, %{return => Decimal.new(value)})
        {{size, return, value, colour}, colours.(page, "kf-#{return}")}
      end

    assert for({{_, _, _, colour} = row, drawn} <- rows, drawn != colour, do: {row, drawn}) == []

    for {result, colour} <- [{"12.34", ["is-positive"]}, {"-12.34", ["is-negative"]}, {"0", []}],
        size <- ~w(M row) do
      page = draw(size, %{result: Decimal.new(result)})
      assert {size, result, colours.(page, "kf-result")} == {size, result, colour}
    end

    assert colours.(draw("row", %{}), "kf-total") == []

    for size <- ~w(M row) do
      assert text(draw(size, %{}), "[data-role='section-info']") =~
               "Both returns are in the base currency, exchange-rate changes included."
    end
  end
end
