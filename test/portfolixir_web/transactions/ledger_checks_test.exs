defmodule PortfolixirWeb.Transactions.LedgerChecksTest do
  # What the history says under a ledger check's filter: the note above the
  # rows and a row's second line. Which rows a check lists stands in
  # test/portfolixir/ledger/, that the history shows them in
  # ledger_checks_live_test.exs, the Overview's findings in
  # dashboard_live_components_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, text: 2]

  alias PortfolixirWeb.Transactions.LedgerChecks

  # The note of `check` over `rows`, as a page in `locale` draws it.
  defp note(check, count, rows, locale \\ "en") do
    in_locale(locale, fn ->
      render_component(&LedgerChecks.filter_note/1,
        filter: %{check: check, count: count, rows: rows}
      )
    end)
  end

  defp in_locale(locale, draw), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, draw)

  defp said(note), do: text(note, "#transaction-dq-note-text")

  # Each action's words and where it leads.
  defp actions(note) do
    for action <- note |> document() |> Floki.find(".data-note__actions a"),
        [href] = Floki.attribute(action, "href"),
        do: {Floki.text(action), href}
  end

  # User story (Sprint 23 V1; #1371, #1290, #1292; #1490, N-02; #1509, R-002):
  # As the operator who followed a finding into the history,
  # I want the note above the rows to count them, to say what is wrong with
  # them and how I correct them,
  # so that I repair a booking without the agent's read at hand.
  #
  # Acceptance criteria:
  # - Each row: a check, its count's sentence for one and for several, and the
  #   remedy after it, in both languages.
  # - A booking dated ahead may be right as it stands, so its note asks for
  #   attention; every other check lists what is wrong and is a problem.
  # - A check that lists nothing any more says so in a note.
  # - Every note leads back to the whole history.
  test "the note counts the bookings and says how each is corrected" do
    rows = [
      {"cash_mismatch", "problem",
       {"Filtered: 1 buy or sell whose amount misses its quantity × price, fees and taxes",
        "Filtered: 2 buys or sells whose amount misses their quantity × price, fees and taxes",
        "so the cash balance and the cost read different amounts. State the amount in the " <>
          "booking form (Edit): the one settled, or the one the figures give. Nothing is " <>
          "changed automatically."},
       {"Gefiltert: 1 Kauf oder Verkauf, dessen Betrag nicht zu Menge × Preis, Gebühren und " <>
          "Steuern passt",
        "Gefiltert: 2 Käufe oder Verkäufe, deren Betrag nicht zu Menge × Preis, Gebühren und " <>
          "Steuern passt",
        "Kontostand und Einstand lesen daher verschiedene Beträge. Den Betrag im " <>
          "Buchungsformular angeben (Bearbeiten): den abgerechneten, oder den, den die Zahlen " <>
          "ergeben. Nichts wird automatisch geändert."}},
      {"rate_only", "problem",
       {"Filtered: 1 cross-currency buy or sell with a rate and no cash amount",
        "Filtered: 2 cross-currency buys or sells with a rate and no cash amount",
        "the ledger books quantity × price with fees and taxes, in the security's currency, as " <>
          "the account's cash, and never applies the rate. Enter the settlement amount in the " <>
          "booking form (Edit): the amount before fees and taxes, from which the form books the " <>
          "cash; backfilling rates does not change these bookings. Nothing is changed " <>
          "automatically."},
       {"Gefiltert: 1 Kauf oder Verkauf in Fremdwährung mit Wechselkurs, aber ohne Betrag",
        "Gefiltert: 2 Käufe oder Verkäufe in Fremdwährung mit Wechselkurs, aber ohne Betrag",
        "das Hauptbuch bucht Menge × Preis mit Gebühren und Steuern in der Währung des " <>
          "Wertpapiers als Bargeld des Kontos und wendet den Kurs nie an. Den " <>
          "Abrechnungsbetrag im Buchungsformular eintragen (Bearbeiten): den Betrag vor " <>
          "Gebühren und Steuern, aus dem das Formular das Bargeld bucht; das Nachladen der " <>
          "Wechselkurse ändert diese Buchungen nicht. Nichts wird automatisch geändert."}},
      {"incomplete_split", "problem",
       {"Filtered: 1 split missing a portfolio", "Filtered: 2 splits each missing a portfolio",
        "There the FIFO lots are split and the holding is not. Record the split again with the " <>
          "same date and ratio (“Record split” on the security): it adds only the missing " <>
          "rows. If the split is wrong, delete the whole split. Nothing is changed " <>
          "automatically."},
       {"Gefiltert: 1 Split, dem ein Portfolio fehlt",
        "Gefiltert: 2 Splits, denen je ein Portfolio fehlt",
        "Dort sind die FIFO-Lots geteilt, der Bestand nicht. Den Split mit demselben Datum und " <>
          "Verhältnis erneut erfassen („Split erfassen“ beim Wertpapier): Er ergänzt nur die " <>
          "fehlenden Zeilen. Ist der Split falsch, den ganzen Split löschen. Nichts wird " <>
          "automatisch geändert."}},
      {"cross_currency_transfer", "problem",
       {"Filtered: 1 cash transfer between accounts of two currencies",
        "Filtered: 2 cash transfers between accounts of two currencies",
        "the ledger moves the one amount out of the sending account and into the receiving one, " <>
          "each in that account's currency, and never applies a rate, so the total changes with " <>
          "no deposit or removal. Correct each one yourself: delete the transfer and record " <>
          "what happened, for example a removal and a deposit, each in its account's currency. " <>
          "Nothing is changed automatically."},
       {"Gefiltert: 1 Umbuchung zwischen Konten zweier Währungen",
        "Gefiltert: 2 Umbuchungen zwischen Konten zweier Währungen",
        "das Hauptbuch bucht den einen Betrag vom sendenden Konto ab und dem empfangenden gut, " <>
          "jeweils in dessen Währung, und wendet nie einen Kurs an; so ändert sich der " <>
          "Gesamtwert ohne Einlage oder Entnahme. Jede selbst korrigieren: die Umbuchung " <>
          "löschen und erfassen, was geschah, etwa eine Entnahme und eine Einlage, jede in der " <>
          "Währung ihres Kontos. Nichts wird automatisch geändert."}},
      {"dated_ahead", "attention",
       {"Filtered: 1 booking dated after today", "Filtered: 2 bookings dated after today",
        "each counts from its date: until then it is in no balance, holding or total, as the " <>
          "performance applies it only on its day. A value-dated booking is correct as it " <>
          "stands; correct a mistyped date yourself (Edit). Today is the server's day in its " <>
          "time zone, the day in UTC with TZ empty. Nothing is changed automatically."},
       {"Gefiltert: 1 Buchung mit Datum nach heute",
        "Gefiltert: 2 Buchungen mit Datum nach heute",
        "jede zählt ab ihrem Datum: bis dahin steht sie in keinem Saldo, keinem Bestand und " <>
          "keiner Summe, wie die Performance sie erst an ihrem Tag bucht. Eine valutierte " <>
          "Buchung ist so richtig; ein vertipptes Datum selbst korrigieren (Bearbeiten). Heute " <>
          "ist der Tag des Servers in seiner Zeitzone, mit leerem TZ der Tag in UTC. Nichts " <>
          "wird automatisch geändert."}}
    ]

    for {check, severity, english, german} <- rows,
        {locale, {one, several, remedy}} <- [{"en", english}, {"de", german}],
        {count, lead} <- [{1, one}, {2, several}] do
      note = note(check, count, [], locale)
      assert {check, said(note)} == {check, lead <> " — " <> remedy}

      assert {check, "data-note--#{severity}" in classes(note, "#transaction-dq-note")} ==
               {check, true}
    end

    for {locale, sentence, back} <- [
          {"en", "Filtered by a data-quality check that lists no booking now.",
           "Show all bookings"},
          {"de", "Gefiltert nach einer Datenqualitätsprüfung, die jetzt keine Buchung nennt.",
           "Alle Buchungen zeigen"}
        ] do
      cleared = note("cash_mismatch", 0, [], locale)
      assert said(cleared) == sentence
      assert "data-note--note" in classes(cleared, "#transaction-dq-note")

      assert [actions(cleared), actions(note("rate_only", 1, [], locale))] ==
               List.duplicate([{back, "/transactions"}], 2)
    end
  end

  # User story (Sprint 23 V1; #1292):
  # As the operator whose split did not reach every portfolio,
  # I want the note to name what is missing and to lead to the security whose
  # page repairs it,
  # so that I record the split again without searching for it.
  #
  # Acceptance criteria:
  # - Each event names its security, its ratio, its date, the portfolio it
  #   misses (one without a name by its number) and the shares held before.
  # - „Record split“ stands on one security's page, so it is offered when the
  #   events name one security, and not when they name two.
  test "a split's note names what is missing and leads to its security" do
    event = %{
      security_id: 11,
      security_name: "Wexmoor Instruments AG",
      ratio_numerator: 2,
      ratio_denominator: 1,
      date: ~D[2026-04-16],
      missing_portfolios: [
        %{
          portfolio_id: 7,
          portfolio_name: "Family Depot",
          quantity_before: Decimal.new("1200.5")
        },
        %{portfolio_id: 8, portfolio_name: nil, quantity_before: Decimal.new("3")}
      ]
    }

    one = note("incomplete_split", 1, [event])

    assert said(one) =~
             "a portfolio — Wexmoor Instruments AG · 2:1 · 2026-04-16: “Family Depot”, which " <>
               "held 1,200.5 shares before, is missing. Wexmoor Instruments AG · 2:1 · " <>
               "2026-04-16: “#8”, which held 3 shares before, is missing. There the FIFO lots"

    assert actions(one) == [
             {"Record split", "/securities/11"},
             {"Show all bookings", "/transactions"}
           ]

    german = note("incomplete_split", 1, [event], "de")

    assert said(german) =~
             "ein Portfolio fehlt — Wexmoor Instruments AG · 2:1 · 16.04.2026: es fehlt " <>
               "„Family Depot“, das vorher 1.200,5 Stück hielt. "

    assert actions(german) == [
             {"Split erfassen", "/securities/11"},
             {"Alle Buchungen zeigen", "/transactions"}
           ]

    same = note("incomplete_split", 2, [event, %{event | date: ~D[2026-05-04]}])
    assert actions(same) == actions(one)

    other = %{event | security_id: 12, security_name: "Arbolia Inc."}

    assert actions(note("incomplete_split", 2, [event, other])) ==
             [{"Show all bookings", "/transactions"}]
  end

  # User story (Sprint 33 closing act, lane D, finding 4):
  # As the operator reading the bookings dated ahead,
  # I want the note to say how a split among them is corrected,
  # so that I do not try „Bearbeiten“ on a row that refuses it.
  #
  # Acceptance criteria:
  # - With a split among the bookings the note ends in the split's own
  #   remedy, in both languages; without one it ends as the table above says.
  test "a split dated ahead adds its own correction to the note" do
    rows = [%{type: "deposit"}, %{type: "split"}]

    assert said(note("dated_ahead", 2, rows)) =~
             ~r/automatically\. A split refuses the edit: delete it whole \(Delete split\) and record it again with its date \(Record split\)\.$/

    assert said(note("dated_ahead", 2, rows, "de")) =~
             ~r/geändert\. Ein Split lehnt die Bearbeitung ab: ihn ganz löschen \(Split löschen\) und mit seinem Datum neu erfassen \(Split erfassen\)\.$/

    refute said(note("dated_ahead", 1, [%{type: "deposit"}])) =~ "A split"
  end

  # User story (Sprint 23 V1, board 01 ①a; #1490; #1509):
  # As the operator reading a row a check lists,
  # I want its second line to give what the check compares with the row,
  # so that I see what is wrong without working it out.
  #
  # Acceptance criteria:
  # - Each row: the check's figure and the line, in both languages: the cash and
  #   the security amount the figures give, those that miss, the cash with its
  #   account's currency where the price is in another one (#1698, #1700);
  #   the settlement amount at the booking's own rate, the
  #   rate with every digit it was stored with; the two currencies of a
  #   transfer; the day a booking counts from.
  test "a row's second line gives what the check compares" do
    rows = [
      {{:derived, {Decimal.new("1816"), nil}, {nil, "EUR"}}, "from its figures: 1,816.00",
       "aus den Zahlen: 1.816,00"},
      {{:derived, {Decimal.new("909.09"), "EUR"}, {nil, "USD"}}, "from its figures: 909.09 EUR",
       "aus den Zahlen: 909,09 EUR"},
      {{:derived, {nil, "EUR"}, {Decimal.new("1000"), "USD"}},
       "settlement amount from its figures: 1,000.00 USD",
       "Abrechnungsbetrag aus den Zahlen: 1.000,00 USD"},
      {{:derived, {Decimal.new("816"), nil}, {Decimal.new("810"), "EUR"}},
       "from its figures: 816.00 · settlement amount from its figures: 810.00 EUR",
       "aus den Zahlen: 816,00 · Abrechnungsbetrag aus den Zahlen: 810,00 EUR"},
      {{:own_rate, Decimal.new("0.930125"), Decimal.new("1860.25"), "EUR"},
       "settlement amount at its own rate 0.930125: 1,860.25 EUR",
       "Abrechnungsbetrag zum eigenen Kurs 0,930125: 1.860,25 EUR"},
      {{:two_currencies, "USD", "EUR"}, "leaves in USD, arrives in EUR",
       "abgebucht in USD, gutgeschrieben in EUR"},
      {{:counts_from, ~D[2026-04-06]}, "counts from 2026-04-06", "zählt ab 06.04.2026"}
    ]

    said =
      for {figure, _english, _german} <- rows do
        text = &in_locale(&1, fn -> LedgerChecks.figure_text(figure) end)
        {figure, text.("en"), text.("de")}
      end

    assert said == rows
  end
end
