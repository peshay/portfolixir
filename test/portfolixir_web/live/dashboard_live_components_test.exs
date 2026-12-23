defmodule PortfolixirWeb.DashboardLiveComponentsTest do
  # What `PortfolixirWeb.DashboardLive` words and draws of a read by itself,
  # called without a page: a finding of „Datenqualität“ (`dq_findings/1`) and
  # a period's change (`change_figure/1`). Which securities a finding counts
  # is test/portfolixir/catalog/data_quality_test.exs; what the widget draws
  # of the findings, and the lists they open, dashboard_data_quality_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [classes: 2, text: 1]

  alias PortfolixirWeb.DashboardLive

  @nothing_open %{
    without_quote: 0,
    without_class: 0,
    without_logo: 0,
    two_scales: 0,
    implausible_quote: 0,
    currency_mismatch: 0,
    asset_class_outside_set: 0,
    cash_mismatch: 0,
    rate_only: 0,
    incomplete_split: 0,
    cross_currency_transfer: 0,
    dated_ahead: 0,
    catalog: %{}
  }

  # The findings of a report that holds these counts alone, as a page in
  # `locale` words them.
  defp findings(counts, locale \\ "en") do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      @nothing_open |> Map.merge(Map.new(counts)) |> DashboardLive.dq_findings()
    end)
  end

  # User story (#1081; issue 1417):
  # As the reader of „Datenqualität“,
  # I want each finding counted in words that say what it counts,
  # so that the list reads as sentences in my language, not as labels with
  # figures.
  #
  # Acceptance criteria:
  # - Each row: the counts, and the sentences they are told in, in the line's
  #   order. The first finding carries its noun; a class or a logo after it
  #   keeps the short form, one in German a numeral ("1 ohne Logo").
  test "a finding's sentence, by its count and its place in the line" do
    rows = [
      {"one of each", [without_quote: 1, without_class: 1, without_logo: 1, two_scales: 1],
       [
         "one held security without a quote in 7 days",
         "one without an asset class",
         "one without a logo",
         "one held bond priced on two scales"
       ],
       [
         "ein gehaltenes Wertpapier ohne Kurs seit 7 Tagen",
         "1 ohne Anlageklasse",
         "1 ohne Logo",
         "eine gehaltene Anleihe auf zwei Skalen bepreist"
       ]},
      {"several of each", [without_quote: 2, without_class: 3, without_logo: 4, two_scales: 5],
       [
         "2 held securities without a quote in 7 days",
         "3 without an asset class",
         "4 without a logo",
         "5 held bonds priced on two scales"
       ],
       [
         "2 gehaltene Wertpapiere ohne Kurs seit 7 Tagen",
         "3 ohne Anlageklasse",
         "4 ohne Logo",
         "5 gehaltene Anleihen auf zwei Skalen bepreist"
       ]},
      {"one class first", [without_class: 1, without_logo: 5],
       ["one held security without an asset class", "5 without a logo"],
       ["ein gehaltenes Wertpapier ohne Anlageklasse", "5 ohne Logo"]},
      {"several classes first", [without_class: 4], ["4 held securities without an asset class"],
       ["4 gehaltene Wertpapiere ohne Anlageklasse"]},
      {"one logo first", [without_logo: 1], ["one held security without a logo"],
       ["ein gehaltenes Wertpapier ohne Logo"]},
      {"several logos first", [without_logo: 5], ["5 held securities without a logo"],
       ["5 gehaltene Wertpapiere ohne Logo"]},
      {"one currency", [currency_mismatch: 1],
       ["one held security whose provider reports another currency than its own"],
       [
         "ein gehaltenes Wertpapier, dessen Anbieter eine andere Währung meldet als seine eigene"
       ]},
      {"several currencies", [currency_mismatch: 2],
       ["2 held securities whose provider reports another currency than their own"],
       ["2 gehaltene Wertpapiere, deren Anbieter eine andere Währung meldet als ihre eigene"]},
      {"nothing", [], [], []}
    ]

    wrong =
      for {name, counts, english, german} <- rows,
          {locale, expected} <- [{"en", english}, {"de", german}],
          said = counts |> findings(locale) |> Enum.map(& &1.text),
          said != expected,
          do: {name, locale, said}

    assert wrong == []
    assert DashboardLive.dq_findings(nil) == []
  end

  # User story (Sprint 31 D4, board ①; Sprint 34 C2):
  # As the operator glancing at „Datenqualität“ at S,
  # I want its line to be one short counted clause,
  # so that it fits the tile and still says what it counts.
  #
  # Acceptance criteria:
  # - Each row: a finding, its short line for one and for several.
  test "a finding's short line, by its count" do
    rows = [
      without_quote: {"1 quote older than 7 days", "2 quotes older than 7 days"},
      without_class: {"1 security without an asset class", "2 securities without an asset class"},
      without_logo: {"1 security without a logo", "2 securities without a logo"},
      two_scales: {"1 bond on two price scales", "2 bonds on two price scales"},
      currency_mismatch: {"1 quote currency in doubt", "2 quote currencies in doubt"}
    ]

    said =
      for {finding, _lines} <- rows do
        [one] = findings([{finding, 1}])
        [several] = findings([{finding, 2}])
        {finding, {one.short, several.short}}
      end

    assert said == rows
  end

  # User story (#1121, board 01 ③; issue 1417, board 04 ②):
  # As the operator reading the total above the findings,
  # I want each finding that is in the total to say what it does to it, and
  # each set of securities the catalogue's count where that is another one,
  # so that I know which findings make the figure wrong, and by how much.
  #
  # Acceptance criteria:
  # - The two scales and the currency say their effect, without "if held":
  #   every security they count is in the total. A quote, a class and a logo
  #   say none.
  # - The catalogue's count and its list stand with a finding whose held count
  #   differs from it, and with no other.
  test "what a finding does to the total, and the catalogue's count beside it" do
    rows = [
      {[two_scales: 1], "— it counts a hundredfold too high or too low in the total above",
       "— sie zählt in der Summe oben hundertfach zu hoch oder zu niedrig"},
      {[two_scales: 2], "— each counts a hundredfold too high or too low in the total above",
       "— jede zählt in der Summe oben hundertfach zu hoch oder zu niedrig"},
      {[currency_mismatch: 1],
       "— its quotes may be stored in the wrong currency, so its value in the total above is wrong",
       "— seine Kurse sind womöglich in der falschen Währung gespeichert; sein Wert in der Summe oben ist daher falsch"},
      {[currency_mismatch: 2],
       "— their quotes may be stored in the wrong currency, so their value in the total above is wrong",
       "— ihre Kurse sind womöglich in der falschen Währung gespeichert; ihr Wert in der Summe oben ist daher falsch"},
      {[without_quote: 1], nil, nil},
      {[without_class: 1], nil, nil},
      {[without_logo: 1], nil, nil}
    ]

    for {counts, english, german} <- rows,
        {locale, effect} <- [{"en", english}, {"de", german}] do
      [finding] = findings(counts, locale)
      assert {counts, finding[:effect]} == {counts, effect}
    end

    wider = %{count: 3, href: "/securities?dq=stale_quote"}
    same = %{count: 2, href: "/securities?dq=missing_logo"}

    beside =
      [without_quote: 1, without_logo: 2, rate_only: 1, catalog: %{quotes: wider, logo: same}]
      |> findings()
      |> Enum.map(&{&1.role, &1[:catalog]})

    assert beside == [{"dq-quotes", wider}, {"dq-logo", nil}, {"dq-rate-only", nil}]
  end

  # User story (UX-DR7, #637):
  # As the operator glancing at a period's change,
  # I want it coloured by its sign as it reads,
  # so that a losing year shows without reading the digits.
  #
  # Acceptance criteria:
  # - A plus, a minus and what reads as zero each carry their class; while the
  #   read runs the figure's place is held, and a failed one reads "—".
  test "a period's change is coloured by the sign it reads as" do
    change = fn read -> render_component(&DashboardLive.change_figure/1, read: read) end

    for {ttwror, class, figure} <- [
          {"0.0837", "is-positive", "+8.4%"},
          {"-0.021", "is-negative", "-2.1%"},
          {"0", "is-flat", "0.0%"},
          {"-0.0004", "is-flat", "0.0%"}
        ] do
      drawn = change.(%{result: %{ttwror: Decimal.new(ttwror)}})
      assert {ttwror, classes(drawn, "span"), text(drawn)} == {ttwror, [class], figure}
    end

    assert classes(change.(nil), "span") == ["value-skeleton"]
    assert text(change.(:error)) == "—"
  end
end
