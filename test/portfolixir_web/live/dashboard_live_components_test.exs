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
      {"one against its bookings", [implausible_quote: 1],
       ["one held security whose quotes do not match its bookings"],
       ["ein gehaltenes Wertpapier, dessen Kurse nicht zu seinen Buchungen passen"]},
      {"several against their bookings", [implausible_quote: 2],
       ["2 held securities whose quotes do not match their bookings"],
       ["2 gehaltene Wertpapiere, deren Kurse nicht zu ihren Buchungen passen"]},
      {"one class outside the set", [asset_class_outside_set: 1],
       ["one held security whose stored asset class is none of the classes"],
       [
         "ein gehaltenes Wertpapier, dessen gespeicherte Anlageklasse keine der Klassen ist"
       ]},
      {"several classes outside the set", [asset_class_outside_set: 2],
       ["2 held securities whose stored asset class is none of the classes"],
       [
         "2 gehaltene Wertpapiere, deren gespeicherte Anlageklasse keine der Klassen ist"
       ]},
      {"one booking of each ledger check",
       [
         cash_mismatch: 1,
         rate_only: 1,
         incomplete_split: 1,
         cross_currency_transfer: 1,
         dated_ahead: 1
       ],
       [
         "one booking whose amount misses its quantity × price, fees and taxes",
         "one cross-currency buy or sell with a rate and no cash amount",
         "one split missing a portfolio that held the security",
         "one cash transfer between accounts of two currencies",
         "one booking dated after today"
       ],
       [
         "eine Buchung, deren Betrag nicht zu Menge × Preis, Gebühren und Steuern passt",
         "ein Kauf oder Verkauf in Fremdwährung mit Wechselkurs, aber ohne Betrag",
         "ein Split, dem ein Portfolio fehlt, das das Wertpapier hielt",
         "eine Umbuchung zwischen Konten zweier Währungen",
         "eine Buchung mit Datum nach heute"
       ]},
      {"several bookings of each ledger check",
       [
         cash_mismatch: 2,
         rate_only: 3,
         incomplete_split: 4,
         cross_currency_transfer: 5,
         dated_ahead: 6
       ],
       [
         "2 bookings whose amount misses their quantity × price, fees and taxes",
         "3 cross-currency buys or sells with a rate and no cash amount",
         "4 splits each missing a portfolio that held the security",
         "5 cash transfers between accounts of two currencies",
         "6 bookings dated after today"
       ],
       [
         "2 Buchungen, deren Betrag nicht zu Menge × Preis, Gebühren und Steuern passt",
         "3 Käufe oder Verkäufe in Fremdwährung mit Wechselkurs, aber ohne Betrag",
         "4 Splits, denen je ein Portfolio fehlt, das das Wertpapier hielt",
         "5 Umbuchungen zwischen Konten zweier Währungen",
         "6 Buchungen mit Datum nach heute"
       ]},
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
      currency_mismatch: {"1 quote currency in doubt", "2 quote currencies in doubt"},
      implausible_quote:
        {"1 quote series against its bookings", "2 quote series against their bookings"},
      asset_class_outside_set:
        {"1 security with an asset class outside the set",
         "2 securities with an asset class outside the set"},
      cash_mismatch: {"1 booking with mismatched cash", "2 bookings with mismatched cash"},
      rate_only: {"1 booking with a rate and no cash", "2 bookings with a rate and no cash"},
      incomplete_split: {"1 incomplete split", "2 incomplete splits"},
      cross_currency_transfer:
        {"1 transfer across two currencies", "2 transfers across two currencies"},
      dated_ahead: {"1 booking dated ahead", "2 bookings dated ahead"}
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
  # - The two scales, the currency and the quotes against the bookings say
  #   their effect on the total, without "if held": every security they count
  #   is in it. A class outside the set says what the allocation does with it,
  #   a ledger check what the ledger does with the booking; a quote, a class
  #   and a logo say nothing.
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
      {[implausible_quote: 1], "— so its value in the total above, or its cost, is wrong",
       "— sein Wert in der Summe oben oder sein Einstand ist daher falsch"},
      {[implausible_quote: 2], "— so their value in the total above, or their cost, is wrong",
       "— ihr Wert in der Summe oben oder ihr Einstand ist daher falsch"},
      {[asset_class_outside_set: 1], "— the allocation by asset class files it under no class",
       "— die Aufteilung nach Anlageklasse ordnet es keiner Klasse zu"},
      {[asset_class_outside_set: 2], "— the allocation by asset class files them under no class",
       "— die Aufteilung nach Anlageklasse ordnet sie keiner Klasse zu"},
      {[cash_mismatch: 1], "— so the cash balance and the cost read different amounts",
       "— Kontostand und Einstand lesen daher verschiedene Beträge"},
      {[rate_only: 1], "— it books quantity × price to the account unconverted",
       "— er bucht Menge × Preis ohne Umrechnung aufs Konto"},
      {[rate_only: 2], "— they book quantity × price to the account unconverted",
       "— sie buchen Menge × Preis ohne Umrechnung aufs Konto"},
      {[incomplete_split: 1], "— there the lots are split and the holding is not",
       "— dort sind die Lots geteilt, der Bestand nicht"},
      {[cross_currency_transfer: 1], "— it moves one amount in two currencies",
       "— sie bewegt einen Betrag in zwei Währungen"},
      {[cross_currency_transfer: 2], "— they move one amount in two currencies",
       "— sie bewegen einen Betrag in zwei Währungen"},
      {[dated_ahead: 1], "— it counts from its date", "— sie zählt ab ihrem Datum"},
      {[dated_ahead: 2], "— they count from their dates", "— sie zählen ab ihrem Datum"},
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
