defmodule PortfolixirWeb.Dashboard.Widgets.KeyFiguresTest do
  # The module of the section „Kennzahlen“, drawn without a page from a
  # valuation and a performance as the reads give them. Its figures against
  # the API's and Wealth's are
  # test/portfolixir_web/live/dashboard_holdings_widgets_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.KeyFigures
  alias PortfolixirWeb.PrivacyMode

  # „Kennzahlen“ at `size` over a year, its figures replaced by `changes`.
  defp draw(size, changes) do
    [item] = Widget.items([item("wealth_key_figures", size, 1, 1)], nil, [])
    today = Clock.today()

    card = %{
      valuation: %{
        total_with_cash: Decimal.new("10000"),
        total_value: Decimal.new("4000"),
        total_cash: Decimal.new("6000"),
        cash_quote: Decimal.new("0.2"),
        base_currency: "EUR"
      },
      performance:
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
    }

    document(render_component(&KeyFigures.widget/1, item: item, period: "1y", card: card))
  end

  # User story (Sprint 32 closing act, PR 2, the correctness lens):
  # As the operator who reads the total's split beside a reserve,
  # I want the percentage after the cash named as the cash quote,
  # so that 20 % of deployable cash is not read as the share of the
  # 6,000 the legend names.
  #
  # Acceptance criteria:
  # - At S and in the „Zeile“ the split names the securities, the cash every
  #   valued account sums, and after it the cash quote by its name.
  test "the split names its percentage the cash quote, apart from the cash it sums" do
    for size <- ~w(S row) do
      page = draw(size, %{})
      assert text(page, "[data-role='kf-securities']") == "Securities 4,000.00", size
      assert text(page, "[data-role='kf-cash']") == "Cash 6,000.00 · Cash quote 20.0 %", size
    end
  end

  # User story:
  # As the operator who trusts the bridge to add up,
  # I want a bridge whose rounded figures do not add up to say so,
  # so that a cent is never moved from one figure to another to hide it.
  #
  # Acceptance criteria:
  # - Figures that each round up (1.005 + 0 + 1.005 = 2.01) read as they
  #   round, 1.01 + 0.00 + 1.01 = 2.01, and the bridge says the gap −0.01;
  #   nothing is adjusted.
  # - Figures that add up say no gap.
  test "a bridge whose rounded figures do not add up shows the gap, never a fudged figure" do
    bridge = "[data-role='key-figures-bridge']"

    for {start_value, end_value, result, figures, gap} <- [
          {"1.005", "2.01", "1.005", ["1.01", "0.00", "+1.01", "2.01"],
           ["⚠ rounding gap -0.01: each figure is rounded to the cent, none is changed"]},
          {"1.00", "2.50", "1.50", ["1.00", "0.00", "+1.50", "2.50"], []}
        ] do
      page =
        draw("row", %{
          start_value: Decimal.new(start_value),
          end_value: Decimal.new(end_value),
          result: Decimal.new(result)
        })

      assert texts(page, bridge <> " b.num") == figures
      assert texts(page, bridge <> " [data-role='bridge-gap']") == gap
    end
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
          {364, "MWR · 1Y +0.4%", "MWR · 1Y +0.4% money-weighted, not annualized"},
          {365, "IRR · 1Y +0.8%", "IRR · 1Y +0.8% money-weighted, p. a."}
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
  # - The „Zeile“ says it under the dash; both sizes say the rule behind the
  #   widget's ⓘ, in English and in German.
  # - A period with a figure says neither, nor does one of a year or more,
  #   whose figure is the IRR.
  test "a period with days without money says why it states no MWR" do
    under_a_year = %{start_date: Date.add(Clock.today(), -200)}
    none = %{mwr: nil, mwr_reason: :days_without_money}
    short = "[data-role='kf-irr'] .widget-figure__sub"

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
        assert text(tile, "[data-role='kf-irr'] dd") == "—"
        assert text(tile, "[data-role='section-info']") =~ rule

        for {changes, name} <- [{under_a_year, "a figure"}, {Map.put(none, :irr, nil), "a year"}] do
          other = draw("row", changes)
          refute text(other, short) == words, name
          refute text(other, "[data-role='section-info']") =~ rule, name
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
  test "TTWROR and IRR are coloured by the percent as displayed" do
    colours = fn page, role ->
      page
      |> Floki.find("[data-role='#{role}'] dd span, [data-role='#{role}'] .widget-figure__value")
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
  end
end
