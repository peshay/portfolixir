defmodule PortfolixirWeb.Portfolio.ContributionTableComponentTest do
  # FR-41, ADR-0051 §12: the contribution table's states and words, rendered
  # from engine-shaped results the walk produces only on worlds a page test
  # would have to contort (a failed walk, a nameless security, a tie at the
  # tenth place). Invented figures only.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Portfolio.ContributionTable

  defp d(value), do: Decimal.new(value)

  defp position(id, contribution, overrides \\ %{}) do
    Map.merge(
      %{
        security_id: id,
        name: "Position #{id}",
        isin: nil,
        start_value: d("100"),
        net_flows: d("0"),
        income: d("0"),
        costs: d("0"),
        end_value: Decimal.add(d("100"), d(contribution)),
        contribution: d(contribution),
        held_at_start: true,
        held_at_end: true,
        unvalued_days: 0,
        unvalued_reason: nil
      },
      overrides
    )
  end

  defp result(positions, accounts \\ []) do
    total = Enum.reduce(positions, d("0"), &Decimal.add(&1.contribution, &2))

    %{
      start_date: ~D[2026-01-01],
      end_date: ~D[2026-06-30],
      base_currency: "EUR",
      positions: positions,
      remainder: %{
        interest: d("0"),
        standalone_fees_and_taxes: d("0"),
        cash_currency_effect: d("0")
      },
      totals: %{result: total, positions: total, remainder: d("0")},
      unvalued_cash_accounts: accounts
    }
  end

  defp account(id, name, overrides \\ %{}) do
    Map.merge(
      %{
        cash_account_id: id,
        name: name,
        currency_code: "CHF",
        balance: d("2000"),
        unvalued_days: 18,
        unvalued_reason: :no_rate,
        unvalued_through_end: false,
        first_rate_date: ~D[2026-03-02]
      },
      overrides
    )
  end

  defp render_table(contribution, opts \\ []) do
    render_component(&ContributionTable.table/1,
      contribution: contribution,
      failed?: Keyword.get(opts, :failed?, false),
      show_all?: false,
      period_label: "YTD",
      view_name: "Everything"
    )
  end

  defp text(html, selector) do
    html
    |> Floki.parse_fragment!()
    |> Floki.find(selector)
    |> Floki.text(sep: " ")
    |> String.split()
    |> Enum.join(" ")
  end

  # The note as it reads: the test DOM's separator also lands between a
  # closing tag and the full stop after it.
  defp sentence(html, selector),
    do: html |> text(selector) |> String.replace(" .", ".") |> String.replace(" ,", ",")

  # User story (FR-41, ADR-0051 §12, board pick A):
  # As a local portfolio maintainer whose contribution walk failed,
  # I want the table to say so instead of computing forever,
  # so that I know a reload is the remedy.
  #
  # Acceptance criteria:
  # - A failed walk renders the problem note "Computation failed. Reload
  #   retries." and no table, whatever result the page still holds.
  test "a failed walk is the problem note, never a table" do
    html = render_table(result([position(1, "5")]), failed?: true)

    assert text(html, "[data-role='contribution-failed']") =~
             "Computation failed. Reload retries."

    assert Floki.find(Floki.parse_fragment!(html), "#contribution-table") == []
  end

  # User story (FR-41, ADR-0051 §10 and §12):
  # As a local portfolio maintainer reading the table's rows,
  # I want every row named and every unvalued reason in words,
  # so that a security stored without a name, a position sold out inside the
  # period and a missing exchange rate each read for what they are.
  #
  # Acceptance criteria:
  # - A position without a name reads as its ISIN; without either, as "—".
  # - A position held at the start but not at the end says "no longer held
  #   at the end" under its name.
  # - A position that counted zero for lack of a rate is named in the note
  #   with "no exchange rate stored".
  test "rows name a nameless security, a sold-out position and a missing rate" do
    positions = [
      position(1, "30", %{name: nil, isin: "XSEXMPL40072"}),
      position(2, "20", %{name: nil}),
      position(3, "-10", %{held_at_end: false, end_value: d("0")}),
      position(4, "-15", %{unvalued_days: 12, unvalued_reason: :no_rate})
    ]

    html = render_table(result(positions))

    assert text(html, "#contribution-table tr[data-security-id='1'] td:first-child") ==
             "XSEXMPL40072"

    assert text(html, "#contribution-table tr[data-security-id='2'] td:first-child") == "—"

    assert text(html, "#contribution-table tr[data-security-id='3'] td:first-child") ==
             "Position 3 no longer held at the end"

    assert text(html, "[data-role='contribution-unvalued']") =~
             "Position 4 (12 days, no exchange rate stored)"
  end

  # User story (#1055, ADR-0051 §10, board J2 A):
  # As a local portfolio maintainer whose CHF account held money before the
  # instance had a CHF rate,
  # I want the note under the table to name the account the way it names a
  # position, and the currency-effect row to carry the account's marker,
  # so that the jump in that row reads as a deposit that became visible, not
  # as a currency gain.
  #
  # Acceptance criteria:
  # - One account: "One cash account counted zero on some days of the
  #   period: Tagesgeld CHF (2,000.00 CHF, 18 days, no exchange rate
  #   stored)." and, when its first rate arrived inside the period, "With the
  #   first exchange rate on 2026-03-02, its whole balance entered the
  #   “Currency effect on cash”, and so the result — that is no currency
  #   gain." (dates ISO in
  #   English); an account emptied before its rate gets the first sentence
  #   only.
  # - An account still at zero on the period's last day reads "One cash
  #   account counts zero until the end of the period: …" (board J2 A, pin
  #   a2), "… zählt bis zum Ende des Zeitraums null" in German.
  # - A negative balance reads "— that is no currency loss"; balances of
  #   both signs "— that is neither a currency gain nor a currency loss".
  # - The note names the positions first and the accounts after them, in one
  #   note; with accounts only, the note still renders.
  # - Several accounts: the plural sentences, and one sentence naming each
  #   account whose first rate arrived, with its date.
  # - A balance below a cent keeps its digits: "0.004 CHF", never "0.00".
  # - An empty window that still held an account at zero shows the
  #   empty-state sentence and the note.
  # - The currency-effect row carries `.contribution-unvalued-mark` per
  #   account, "Tagesgeld CHF: 18 days at zero", and so does the phone
  #   remainder row; the other two lines carry none.
  test "an account that counted zero is named in the note and marked on the currency row" do
    html =
      render_table(
        result([position(4, "-15", %{unvalued_days: 12, unvalued_reason: :no_rate})], [
          account(7, "Tagesgeld CHF")
        ])
      )

    note = sentence(html, "[data-role='contribution-unvalued']")

    assert note =~
             "One position counted zero on some days of the period: Position 4 (12 days, " <>
               "no exchange rate stored). It stays in the sum, as in the result above. " <>
               "One cash account counted zero on some days of the period: Tagesgeld CHF " <>
               "(2,000.00 CHF, 18 days, no exchange rate stored). With the first exchange " <>
               "rate on 2026-03-02, its whole balance entered the “Currency effect on cash”, " <>
               "and so the result — that is no currency gain."

    assert text(
             html,
             "#contribution-table tr[data-line='cash_currency_effect'] .contribution-unvalued-mark"
           ) ==
             "Tagesgeld CHF: 18 days at zero"

    for line <- ["interest", "standalone_fees_and_taxes"] do
      assert text(html, "#contribution-table tr[data-line='#{line}'] .contribution-unvalued-mark") ==
               ""
    end

    assert text(html, "[data-role='contribution-phone-rest'] .phone-row__ids") ==
             "Interest 0.00 · Fees/taxes 0.00 · Currency 0.00 · Tagesgeld CHF: 18 days at zero"

    # Still at zero on the last day: pin a2's sentence. No position and no
    # line moved: the empty-state sentence, and the account still named.
    through_end = account(7, "Tagesgeld CHF", %{unvalued_through_end: true, first_rate_date: nil})
    alone = render_table(result([], [through_end]))
    assert text(alone, "[data-role='contribution-empty']") =~ "Nothing to break down"

    assert sentence(alone, "[data-role='contribution-unvalued']") ==
             "Attention One cash account counts zero until the end of the period: Tagesgeld " <>
               "CHF (2,000.00 CHF, 18 days, no exchange rate stored)."

    # Emptied before its rate came: the first sentence only.
    emptied = render_table(result([], [account(7, "Leer CHF", %{first_rate_date: nil})]))

    assert sentence(emptied, "[data-role='contribution-unvalued']") ==
             "Attention One cash account counted zero on some days of the period: Leer CHF " <>
               "(2,000.00 CHF, 18 days, no exchange rate stored)."

    # An overdraft: its rate brought a loss into the line, which is none.
    overdraft = render_table(result([], [account(7, "Konto CHF", %{balance: d("-500")})]))

    assert sentence(overdraft, "[data-role='contribution-unvalued']") =~
             "(-500.00 CHF, 18 days, no exchange rate stored). With the first exchange rate on " <>
               "2026-03-02, its whole balance entered the “Currency effect on cash”, and so the " <>
               "result — that is no currency loss."

    # Three accounts: two whose rate came, of both signs, one still at zero.
    three =
      render_table(
        result([position(1, "5")], [
          account(8, "Sparkonto CHF", %{balance: d("400"), unvalued_days: 11}),
          account(9, "Overdraft CHF", %{balance: d("-0.004")}),
          account(10, "USD Settlement", %{
            currency_code: "USD",
            balance: d("1850"),
            unvalued_days: 30,
            unvalued_through_end: true,
            first_rate_date: nil
          })
        ])
      )

    note = sentence(three, "[data-role='contribution-unvalued']")

    assert note ==
             "Attention 2 cash accounts counted zero on some days of the period: Sparkonto CHF " <>
               "(400.00 CHF, 11 days, no exchange rate stored), Overdraft CHF (-0.004 CHF, 18 " <>
               "days, no exchange rate stored). With their first exchange rates, the whole " <>
               "balances of Sparkonto CHF (2026-03-02), Overdraft CHF (2026-03-02) entered the " <>
               "“Currency effect on cash”, and so the result — that is neither a currency gain " <>
               "nor a currency loss. One cash account counts zero until the end of the period: USD " <>
               "Settlement (1,850.00 USD, 30 days, no exchange rate stored)."

    assert text(
             three,
             "#contribution-table tr[data-line='cash_currency_effect'] .contribution-unvalued-mark"
           ) ==
             "Sparkonto CHF: 11 days at zero Overdraft CHF: 18 days at zero " <>
               "USD Settlement: 30 days at zero"

    # Every balance valued: no note, no marker.
    none = render_table(result([position(1, "5")]))
    assert text(none, "[data-role='contribution-unvalued']") == ""
    assert text(none, ".contribution-unvalued-mark") == ""
  end

  # User story (#1055, board J2 A):
  # As a local portfolio maintainer with several cash accounts whose rate has
  # not come yet,
  # I want the note to name each of them and to say nothing about a first
  # rate that has not arrived,
  # so that the note never claims a jump the period does not hold.
  #
  # Acceptance criteria:
  # - Two accounts, neither with a first rate inside the period: both are
  #   named, and no first-rate sentence follows.
  # - An account whose name the walk could not read is named "—".
  test "accounts without a first rate in the period get no rate sentence" do
    html =
      render_table(
        result([], [
          account(7, "Tagesgeld CHF", %{first_rate_date: nil, unvalued_through_end: true}),
          account(8, nil, %{first_rate_date: nil, unvalued_through_end: true})
        ])
      )

    note = sentence(html, "[data-role='contribution-unvalued']")

    assert note =~ "Tagesgeld CHF"
    assert note =~ "—"
    refute note =~ "first exchange rate"

    # Both emptied before their rate came: the "some days" group, still
    # without a rate sentence.
    emptied =
      render_table(
        result([], [
          account(7, "Leer CHF", %{first_rate_date: nil}),
          account(8, "Alt CHF", %{first_rate_date: nil, balance: d("150")})
        ])
      )

    assert sentence(emptied, "[data-role='contribution-unvalued']") ==
             "Attention 2 cash accounts counted zero on some days of the period: Leer CHF " <>
               "(2,000.00 CHF, 18 days, no exchange rate stored), Alt CHF (150.00 CHF, 18 days, " <>
               "no exchange rate stored)."
  end

  # User story (#1055, board J2 A, pin a2):
  # As a local portfolio maintainer reading German,
  # I want the account sentences in the board's words,
  # so that "Kurs" keeps meaning a security's price and a balance still at
  # zero reads as one.
  #
  # Acceptance criteria:
  # - A balance whose first exchange rate came: "Mit dem ersten Wechselkurs
  #   am 02.03.2026 kam sein ganzer Saldo in den „Währungseffekt auf
  #   Bargeld“ und damit ins Ergebnis — das ist kein Währungsgewinn."; an
  #   overdraft "— das ist kein Währungsverlust"; two such balances "Mit
  #   ihren ersten Wechselkursen kamen die ganzen Salden von … in den
  #   „Währungseffekt auf Bargeld“ und damit ins Ergebnis — …" (closing act,
  #   UAT: the jump is in the period's result).
  # - A balance still at zero on the last day: "Ein Verrechnungskonto zählt
  #   bis zum Ende des Zeitraums null: …"; two: "2 Verrechnungskonten zählen
  #   bis zum Ende des Zeitraums null: …".
  test "the account sentences in German" do
    previous = Gettext.get_locale(PortfolixirWeb.Gettext)

    try do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      gain = render_table(result([], [account(7, "Tagesgeld CHF")]))

      assert sentence(gain, "[data-role='contribution-unvalued']") ==
               "Achtung Ein Verrechnungskonto zählte an einigen Tagen des Zeitraums null: " <>
                 "Tagesgeld CHF (2.000,00 CHF, 18 Tage, kein Wechselkurs gespeichert). Mit dem " <>
                 "ersten Wechselkurs am 02.03.2026 kam sein ganzer Saldo in den „Währungseffekt " <>
                 "auf Bargeld“ und damit ins Ergebnis — das ist kein Währungsgewinn."

      loss = render_table(result([], [account(7, "Konto CHF", %{balance: d("-500")})]))

      assert sentence(loss, "[data-role='contribution-unvalued']") =~
               "— das ist kein Währungsverlust."

      both = render_table(result([], [account(7, "Tagesgeld CHF"), account(8, "Sparkonto CHF")]))

      assert sentence(both, "[data-role='contribution-unvalued']") =~
               "Mit ihren ersten Wechselkursen kamen die ganzen Salden von Tagesgeld CHF " <>
                 "(02.03.2026), Sparkonto CHF (02.03.2026) in den „Währungseffekt auf Bargeld“ " <>
                 "und damit ins Ergebnis — das ist kein Währungsgewinn."

      still = %{unvalued_through_end: true, first_rate_date: nil}

      one = render_table(result([], [account(7, "Tagesgeld CHF", still)]))

      assert sentence(one, "[data-role='contribution-unvalued']") ==
               "Achtung Ein Verrechnungskonto zählt bis zum Ende des Zeitraums null: " <>
                 "Tagesgeld CHF (2.000,00 CHF, 18 Tage, kein Wechselkurs gespeichert)."

      two =
        render_table(
          result([], [account(7, "Tagesgeld CHF", still), account(8, "Sparkonto CHF", still)])
        )

      assert sentence(two, "[data-role='contribution-unvalued']") =~
               "Achtung 2 Verrechnungskonten zählen bis zum Ende des Zeitraums null: "
    after
      Gettext.put_locale(PortfolixirWeb.Gettext, previous)
    end
  end

  # User story (FR-41, board pick A):
  # As a local portfolio maintainer with more than ten positions,
  # I want the ten largest by absolute amount, ties kept in the table's
  # order,
  # so that the shown rows do not change between two renders of one result.
  #
  # Acceptance criteria:
  # - Two positions of equal absolute contribution at the tenth place: the
  #   one earlier in the table's order is shown, the later one hidden.
  test "a tie at the tenth place keeps the table's order" do
    # Nine clear leaders, then +5 (id 10) and -5 (id 11) tie on amount, then
    # a smaller one (id 12).
    leaders = for id <- 1..9, do: position(id, Integer.to_string(100 - id))
    positions = leaders ++ [position(10, "5"), position(12, "1"), position(11, "-5")]

    shown = ContributionTable.shown_positions(positions, false)

    assert Enum.map(shown, & &1.security_id) == Enum.to_list(1..10)
  end

  # User story (#928, Sprint 21 α4; board 09 ④, ADR-0051's amendment of
  # 2026-10-09, point 5):
  # As a local portfolio maintainer whose bond's coupon is now that bond's
  # income,
  # I want the note under the interest line to say what the line still
  # holds,
  # so that I do not look for my coupon there, and know why an older one may
  # still be there.
  #
  # Acceptance criteria:
  # - English: "Interest bookings that name no security: account interest,
  #   and coupons stored without their bond".
  # - German: "Zinsbuchungen ohne Wertpapier: Kontozinsen und Kupons, die
  #   ohne ihre Anleihe gebucht sind".
  # - The note names no release date.
  test "the interest line's note says it holds the interest naming no security" do
    note = fn html ->
      sentence(html, "[data-role='contribution-remainder'][data-line='interest'] small")
    end

    assert note.(render_table(result([position(1, "10")]))) ==
             "Interest bookings that name no security: account interest, and coupons " <>
               "stored without their bond"

    previous = Gettext.get_locale(PortfolixirWeb.Gettext)

    try do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      assert note.(render_table(result([position(1, "10")]))) ==
               "Zinsbuchungen ohne Wertpapier: Kontozinsen und Kupons, die ohne ihre " <>
                 "Anleihe gebucht sind"
    after
      Gettext.put_locale(PortfolixirWeb.Gettext, previous)
    end
  end

  # User story (#1123, Sprint 21 γ4; board ux-design-2026-10-09/04-wealth-income
  # ②):
  # As the operator reading the contribution table on a phone,
  # I want a position's phone row to name its costs where they are not zero,
  # so that a position whose fees and taxes explain its contribution
  # reconciles at 390 px as it does in the desktop "Costs" column.
  #
  # Acceptance criteria:
  # - The second line ends with "costs 10.00" ("Kosten 10,00") after the
  #   flow and the income, the desktop column's figure, unsigned.
  # - A position with no costs names none.
  test "a position's phone row names its costs where they are not zero" do
    positions = [
      position(1, "32.50", %{
        name: "Larkspur Rail AG",
        held_at_start: false,
        start_value: d("0"),
        net_flows: d("920"),
        costs: d("10"),
        end_value: d("962.50")
      }),
      position(2, "8", %{name: "Wrenfield Gardens AG", income: d("96"), costs: d("14.4")}),
      position(3, "5", %{name: "Arbolia Inc."})
    ]

    line = fn html, id ->
      sentence(
        html,
        "#contribution-phone-rows li[data-role='contribution-row'][data-security-id='#{id}'] .phone-row__ids"
      )
    end

    html = render_table(result(positions))

    assert line.(html, 1) ==
             "not held at the start · inflow into the position 920.00 · costs 10.00"

    assert line.(html, 2) == "100.00 → 108.00 · income 96.00 · costs 14.40"
    assert line.(html, 3) == "100.00 → 105.00"

    previous = Gettext.get_locale(PortfolixirWeb.Gettext)

    try do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")
      html = render_table(result(positions))

      assert line.(html, 1) ==
               "zu Beginn nicht im Bestand · Zufluss in die Position 920,00 · Kosten 10,00"
    after
      Gettext.put_locale(PortfolixirWeb.Gettext, previous)
    end
  end

  # User story (#1123/#1149, Sprint 21 γ4; the γ closing act, G4):
  # As the operator reading the contribution table on a phone,
  # I want a flow, an income or a cost that rounds to zero to be left out of
  # the phone row,
  # so that the row never names "inflow into the position 0.00" or
  # "costs 0.00": a clause is there when its figure reads not zero, the
  # displayed sign's rule (#1149), not the stored figure's.
  #
  # Acceptance criteria:
  # - Flows 0.004, income 0.003 and costs 0.004 name no clause: the line is
  #   the two ends alone.
  # - Flows −0.004 name no "outflow from the position 0.00".
  # - Flows 0.005 still read "inflow into the position 0.01".
  test "a sub-cent flow, income or cost names no clause on the phone row" do
    positions = [
      position(1, "5", %{net_flows: d("0.004"), income: d("0.003"), costs: d("0.004")}),
      position(2, "5", %{net_flows: d("-0.004")}),
      position(3, "5", %{net_flows: d("0.005")})
    ]

    line = fn html, id ->
      sentence(
        html,
        "#contribution-phone-rows li[data-role='contribution-row'][data-security-id='#{id}'] .phone-row__ids"
      )
    end

    html = render_table(result(positions))

    assert line.(html, 1) == "100.00 → 105.00"
    assert line.(html, 2) == "100.00 → 105.00"
    assert line.(html, 3) == "100.00 → 105.00 · inflow into the position 0.01"
  end

  # User story (#1149, Sprint 21 γ4; board 04 ②):
  # As the operator reading what each position added to the period,
  # I want a contribution in the tone of the figure it prints,
  # so that one that reads zero is neither a gain nor a loss.
  #
  # Acceptance criteria:
  # - The position's row, its phone row, the sum and the phone's sum carry
  #   the same figure and tone; the bar is on the figure's side, and there is
  #   none beside a figure that reads zero.
  test "a contribution is toned by the figure as it reads, at both widths" do
    for {contribution, printed, tone, bar} <- [
          {"0.004", "0.00", [], []},
          {"-0.004", "0.00", [], []},
          {"12.5", "+12.50", ["is-positive"], ["drift-bar__fill is-over"]},
          {"-12.5", "-12.50", ["is-negative"], ["drift-bar__fill is-under"]}
        ] do
      table = render_table(result([position(1, contribution)]))
      row = "#contribution-table [data-role='contribution-row']"
      doc = Floki.parse_fragment!(table)

      for {selector, figure} <- [
            {"#{row} .contribution-table__figure > span:first-child", printed},
            {"#contribution-table [data-role='contribution-sum-figure'] > span", printed},
            {"#contribution-phone-rows [data-role='contribution-row'] .phone-row__figure",
             printed},
            {"[data-role='contribution-phone-sum'] .phone-row__figure", printed <> " EUR"}
          ] do
        [node] = Floki.find(doc, selector)

        classes =
          node
          |> Floki.attribute("class")
          |> Enum.flat_map(&String.split/1)
          |> List.delete("phone-row__figure")

        assert {contribution, selector, text(table, selector), classes} ==
                 {contribution, selector, figure, tone}
      end

      assert {contribution, Floki.attribute(doc, "#{row} .drift-bar__fill", "class")} ==
               {contribution, bar}
    end
  end

  # User story (#1351, board ux-design-2026-11-01-sprint22/01-i1 ① ② ③ on
  # Wealth; idea I1, variant R):
  # As the operator reading "Contribution by position",
  # I want the formula and the method behind one ⓘ at the heading and only
  # the basis under the table,
  # so that the table is followed by what it is computed in, and the
  # formula is one tap away.
  #
  # Acceptance criteria:
  # - The heading sits in `.section-title` with the section's ⓘ ("About
  #   this section") beside it; its panel holds, one per line, "Contribution
  #   = end value − start value − flows + income − costs", "start value: the
  #   close of the day before the period" and "positions and remainder lines
  #   add up to exactly the result in the period; deposits and removals are
  #   no result".
  # - The basis line under the table keeps the basis clause alone: "per
  #   position in EUR, currency move included".
  # - The unvalued note names rows the sum counted at zero: it clamps
  #   (`#contribution-unvalued-note`), and nothing folds it.
  test "the contribution's method sits in the heading's ⓘ and its basis stays" do
    html =
      render_table(result([position(4, "-15", %{unvalued_days: 12, unvalued_reason: :no_rate})]))

    head = "#performance-contribution .contribution__head .section-title"
    assert text(html, head <> " > h3#contribution-title") == "Contribution by position"

    tip =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(
        head <> " > details.metric-tooltip--section > summary[aria-label='About this section']"
      )

    assert Enum.count(tip) == 1

    lines =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.query(head <> " details.metric-tooltip--section p[role='tooltip']")
      |> LazyHTML.to_html()
      |> String.split(~r/<br\s*\/?>/)
      |> Enum.map(
        &(&1
          |> LazyHTML.from_fragment()
          |> LazyHTML.text()
          |> String.split()
          |> Enum.join(" "))
      )

    assert lines == [
             "Contribution = end value − start value − flows + income − costs",
             "start value: the close of the day before the period",
             "positions and remainder lines add up to exactly the result in the period; deposits and removals are no result"
           ]

    assert text(html, "[data-role='contribution-basis']") ==
             "per position in EUR, currency move included"

    assert Floki.find(
             Floki.parse_fragment!(html),
             "#contribution-unvalued-note.data-note--clamped[data-role='contribution-unvalued']"
           ) != []
  end
end
