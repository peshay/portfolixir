defmodule PortfolixirWeb.Portfolio.ContributionTableTest do
  # What „Beitrag je Position“ draws from an answer of
  # `Portfolixir.Portfolios.Performance.Contribution`: its table, the rows a
  # phone shows instead, the note under them and what stands there while no
  # answer does (FR-41, ADR-0051 §10 and §12; #1055, #1057, #1123, #1149).
  # That Wealth hands over the answer of its period and its view is
  # test/portfolixir_web/live/performance_contribution_live_test.exs; what the
  # stylesheet makes of the markup is measured by
  # test/browser/wealth_test.exs. Every name and figure is synthetic.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      lines: 2,
      node!: 2,
      text: 1,
      text: 2,
      text: 3,
      texts: 2,
      texts: 3
    ]

  alias PortfolixirWeb.Portfolio.ContributionTable

  # -- the answers ------------------------------------------------------------------

  defp d(value), do: Decimal.new(value)

  # A position of the answer, worth 100 at the start and its contribution more
  # at the end.
  defp position(id, contribution, fields \\ %{}) do
    Map.merge(
      %{
        security_id: id,
        name: "Position #{id}",
        isin: nil,
        wkn: nil,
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
      Map.new(fields)
    )
  end

  # The CHF account that held 2,000 for 18 days before its first rate came.
  defp account(id, name, fields \\ %{}) do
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
      Map.new(fields)
    )
  end

  defp answer(positions, fields \\ []) do
    remainder =
      Map.merge(
        %{
          interest: d("0"),
          standalone_fees_and_taxes: d("0"),
          cash_currency_effect: d("0"),
          unrated_value: d("0")
        },
        Map.new(fields[:remainder] || [])
      )

    of_positions = positions |> Enum.map(& &1.contribution) |> sum()
    of_lines = remainder |> Map.values() |> sum()

    %{
      start_date: Keyword.get(fields, :start_date, ~D[2026-01-01]),
      end_date: ~D[2026-06-30],
      base_currency: "EUR",
      positions: positions,
      remainder: remainder,
      totals: %{
        result: Decimal.add(of_positions, of_lines),
        positions: of_positions,
        remainder: of_lines
      },
      unvalued_cash_accounts: Keyword.get(fields, :accounts, [])
    }
  end

  defp sum(decimals), do: Enum.reduce(decimals, d("0"), &Decimal.add/2)

  # -- the markup --------------------------------------------------------------------

  defp draw(answer, assigns \\ []) do
    assigns =
      Map.merge(
        %{contribution: answer, period_label: "YTD", view_name: "Everything"},
        Map.new(assigns)
      )

    (&ContributionTable.table/1) |> render_component(assigns) |> Floki.parse_fragment!()
  end

  defp draw_in(language, answer),
    do: Gettext.with_locale(PortfolixirWeb.Gettext, language, fn -> draw(answer) end)

  @row "#contribution-table tr[data-role='contribution-row']"
  @phone_row "#contribution-phone-rows li[data-role='contribution-row']"
  @unrated_row "#contribution-table tr[data-line='unrated_value']"

  defp ids(html, rows), do: html |> Floki.find(rows) |> Floki.attribute("data-security-id")

  # A table's row, each cell as it reads.
  defp cells(html, row),
    do: html |> node!(row) |> Floki.find("td") |> Enum.map(&text/1)

  # The note's sentences, without the word of its severity.
  defp note(html), do: text(html, "#contribution-unvalued-note .data-note__body", sep: "")

  # -- what stands while there is no table ------------------------------------------

  # User story (Sprint 18 PR β design critic, R7b):
  # As a local portfolio maintainer using a screen reader,
  # I want the contribution table's placeholder to say it is busy,
  # so that "computing" is announced as a region still loading, not as its
  # content.
  #
  # Acceptance criteria:
  # - While the contribution computes, the block's skeleton is a status
  #   region with `aria-busy="true"`.
  test "while the walk runs a busy status region says so" do
    html = draw(nil)
    skeleton = "[data-role='contribution-skeleton']"

    assert text(html, skeleton) == "computing"

    assert {attribute(html, skeleton, "role"), attribute(html, skeleton, "aria-busy")} ==
             {"status", "true"}
  end

  # User story (FR-41, ADR-0051 §12, board pick A):
  # As a local portfolio maintainer whose contribution walk failed,
  # I want the table to say so instead of computing forever,
  # so that I know a reload is the remedy.
  #
  # Acceptance criteria:
  # - A failed walk renders the problem note "Computation failed. Reload
  #   retries." and no table, whatever result the page still holds.
  test "a failed walk is the problem note, never a table" do
    html = draw(answer([position(1, "5")]), failed?: true)

    assert text(html, "[data-role='contribution-failed']") =~
             "Computation failed. Reload retries."

    assert Floki.find(html, "#contribution-table, #contribution-phone-rows") == []
  end

  # User story (FR-41, ADR-0051 §4; design critic R7a, board
  # ux-review-2026-10-03/01-contribution-repairs):
  # As a local portfolio maintainer picking a period with nothing in it,
  # I want the section to say so in a sentence,
  # so that an empty period never reads as a table of zeros.
  #
  # Acceptance criteria:
  # - A window without a walked day, and one in which no position was held and
  #   no line moved, show the sentence and no table, rows, sum or basis.
  # - The scope line names the period and the view but no order: nothing is
  #   listed to be sorted.
  # - A line that moved without a position is a table.
  test "a period with nothing in it is a sentence, never a table of zeros" do
    table = [
      {"no walked day", answer([], start_date: nil), true},
      {"nothing held, no line moved", answer([]), true},
      {"interest alone", answer([], remainder: [interest: d("12")]), false},
      {"value that left for a currency without a rate alone",
       answer([], remainder: [unrated_value: d("-400")]), false}
    ]

    for {row, answer, empty?} <- table do
      html = draw(answer)
      sentences = texts(html, "p.empty-state[data-role='contribution-empty']")

      assert {row, length(sentences)} == {row, if(empty?, do: 1, else: 0)}
      for sentence <- sentences, do: assert(sentence =~ "Nothing to break down in this period")

      parts = "#contribution-table, #contribution-phone-rows, [data-role='contribution-basis']"
      assert {row, length(Floki.find(html, parts))} == {row, if(empty?, do: 0, else: 3)}

      order = if empty?, do: "", else: " · sorted by contribution"

      assert {row, text(html, "[data-role='contribution-scope']")} ==
               {row, "YTD · View Everything" <> order}
    end
  end

  # -- the table ---------------------------------------------------------------------

  # User story (FR-41, ADR-0051 §1–§3, board pick A; UX-DR27; #928, ADR-0051's
  # amendment of 2026-10-09, point 5):
  # As a local portfolio maintainer reading the contribution in English or in
  # German, on a wide window or on a phone,
  # I want each position's terms, then what no position owns under its own
  # head, then the sum, in my language's words and figures,
  # so that I can check every figure and know where a coupon stands.
  #
  # Acceptance criteria:
  # - A row names the position, where it was held only at one end or at
  #   neither, and its start value, flows, income, costs, end value and
  #   contribution; flows, income and contribution carry their sign.
  # - The three remainder lines say what they hold: the interest line the
  #   interest that names no security, and coupons stored without their bond.
  # - The sum row adds up each column over the positions and the contribution
  #   over the positions and the lines, with the currency.
  # - The phone's rows carry the same positions, the remainder and the sum.
  test "the table and the phone's rows read in the reader's language" do
    answer =
      answer(
        [
          position(1, "195", %{
            name: "Alpha Industrial AG",
            held_at_start: false,
            start_value: d("0"),
            net_flows: d("1000"),
            costs: d("5"),
            end_value: d("1200")
          }),
          position(2, "95", %{
            name: "Gamma Robotics NV",
            held_at_start: false,
            held_at_end: false,
            start_value: d("0"),
            net_flows: d("-100"),
            costs: d("5"),
            end_value: d("0")
          }),
          position(3, "-1070", %{
            name: "Beta Utilities SE",
            start_value: d("2000"),
            income: d("30"),
            end_value: d("900")
          })
        ],
        remainder: [interest: d("1012.5"), standalone_fees_and_taxes: d("-7")]
      )

    table = %{
      "en" => %{
        title: "Contribution by position",
        heads: [
          "Security",
          "Start value",
          "Flows in/out",
          "Income",
          "Costs",
          "End value",
          "Contribution"
        ],
        rows: [
          [
            "Alpha Industrial AG not held at the start",
            "0.00",
            "+1,000.00",
            "0.00",
            "5.00",
            "1,200.00",
            "+195.00"
          ],
          [
            "Gamma Robotics NV held at neither end",
            "0.00",
            "-100.00",
            "0.00",
            "5.00",
            "0.00",
            "+95.00"
          ],
          ["Beta Utilities SE", "2,000.00", "0.00", "+30.00", "0.00", "900.00", "-1,070.00"]
        ],
        rest: "Not attributed to a position",
        lines: [
          {"Interest Interest bookings that name no security: account interest, and coupons " <>
             "stored without their bond", "+1,012.50"},
          {"Standalone fees and taxes Not part of a trade, even when one names a security",
           "-7.00"},
          {"Currency effect on cash Foreign-currency balances and the settlement differences of " <>
             "buys and sells", "0.00"}
        ],
        sum: [
          "Sum = result in the period",
          "2,000.00",
          "+900.00",
          "+30.00",
          "10.00",
          "2,100.00",
          "+225.50 EUR"
        ],
        phone: [
          "Alpha Industrial AG not held at the start · inflow into the position 1,000.00 · costs 5.00 +195.00",
          "Gamma Robotics NV held at neither end · outflow from the position 100.00 · costs 5.00 +95.00",
          "Beta Utilities SE 2,000.00 → 900.00 · income 30.00 -1,070.00",
          "Not attributed to a position Interest +1,012.50 · Fees/taxes -7.00 · Currency 0.00 +1,005.50",
          "Sum = result in the period positions and remainder lines +225.50 EUR"
        ],
        basis: "per position in EUR, currency move included"
      },
      "de" => %{
        title: "Beitrag je Position",
        heads: [
          "Wertpapier",
          "Anfangswert",
          "Zu-/Abflüsse",
          "Erträge",
          "Kosten",
          "Endwert",
          "Beitrag"
        ],
        rows: [
          [
            "Alpha Industrial AG zu Beginn nicht im Bestand",
            "0,00",
            "+1.000,00",
            "0,00",
            "5,00",
            "1.200,00",
            "+195,00"
          ],
          [
            "Gamma Robotics NV weder zu Beginn noch am Ende im Bestand",
            "0,00",
            "-100,00",
            "0,00",
            "5,00",
            "0,00",
            "+95,00"
          ],
          ["Beta Utilities SE", "2.000,00", "0,00", "+30,00", "0,00", "900,00", "-1.070,00"]
        ],
        rest: "Keiner Position zugeordnet",
        lines: [
          {"Zinsen Zinsbuchungen ohne Wertpapier: Kontozinsen und Kupons, die ohne ihre Anleihe " <>
             "gebucht sind", "+1.012,50"},
          {"Einzelne Gebühren und Steuern Ohne Handelsbezug, auch mit Wertpapier", "-7,00"},
          {"Währungseffekt auf Bargeld Fremdwährungskonten und Abrechnungsdifferenzen von Käufen " <>
             "und Verkäufen", "0,00"}
        ],
        sum: [
          "Summe = Ergebnis im Zeitraum",
          "2.000,00",
          "+900,00",
          "+30,00",
          "10,00",
          "2.100,00",
          "+225,50 EUR"
        ],
        phone: [
          "Alpha Industrial AG zu Beginn nicht im Bestand · Zufluss in die Position 1.000,00 · Kosten 5,00 +195,00",
          "Gamma Robotics NV weder zu Beginn noch am Ende im Bestand · Abfluss aus der Position 100,00 · Kosten 5,00 +95,00",
          "Beta Utilities SE 2.000,00 → 900,00 · Erträge 30,00 -1.070,00",
          "Keiner Position zugeordnet Zinsen +1.012,50 · Gebühren/Steuern -7,00 · Währung 0,00 +1.005,50",
          "Summe = Ergebnis im Zeitraum Positionen und Restposten +225,50 EUR"
        ],
        basis: "je Position in EUR, einschließlich der Währungsbewegung"
      }
    }

    for {language, reads} <- table do
      html = draw_in(language, answer)

      assert text(html, "h3#contribution-title") == reads.title
      assert texts(html, "#contribution-table thead th") == reads.heads
      assert Enum.map(1..3, &cells(html, "#{@row}[data-security-id='#{&1}']")) == reads.rows
      assert text(html, "#contribution-table [data-role='contribution-rest-head']") == reads.rest

      lines =
        for line <- ~w(interest standalone_fees_and_taxes cash_currency_effect) do
          assert [label, "—", "—", "—", "—", "—", figure] =
                   cells(html, "#contribution-table tr[data-line='#{line}']")

          {label, figure}
        end

      assert lines == reads.lines
      assert cells(html, "#contribution-table tr[data-role='contribution-sum']") == reads.sum
      assert texts(html, "#contribution-phone-rows > li") == reads.phone
      assert text(html, "[data-role='contribution-basis']") == reads.basis
    end
  end

  # User story (#1690; ADR-0051 §3, amendment of 2026-12-24):
  # As a local portfolio maintainer whose dollar shares count from the
  # dollar's first exchange rate on,
  # I want what came in with that rate to stand on a line of its own that
  # says it is no return,
  # so that I look for it neither in a position nor in the currency effect,
  # and see no such line where every currency always had a rate.
  #
  # Acceptance criteria:
  # - The line is the last of the remainder: its name, its note and its
  #   figure, in the page's language; the phone's row names it after the
  #   three.
  # - It is drawn where value came in or went out, also in a window that held
  #   no position, and where an account that counted zero is named; beside the
  #   three lines alone it is not.
  test "value without an exchange rate has its own line, where there is any" do
    three = ~w(interest standalone_fees_and_taxes cash_currency_effect)
    four = three ++ ["unrated_value"]
    held = [position(1, "5")]
    francs = [account(7, "Tagesgeld CHF")]

    note =
      " Came into the total with a currency's first exchange rate, or left it for a currency " <>
        "without one; in no return"

    german =
      " Kam mit dem ersten Wechselkurs einer Währung in die Summe oder verließ sie in eine " <>
        "Währung ohne Kurs; in keiner Rendite"

    table = [
      {"none", "en", {held, "0", []}, three, [],
       "Interest 0.00 · Fees/taxes 0.00 · Currency 0.00"},
      {"some came in", "en", {held, "480", []}, four,
       ["Value without an exchange rate" <> note, "+480.00"],
       "Interest 0.00 · Fees/taxes 0.00 · Currency 0.00 · Without a rate +480.00"},
      {"some came in", "de", {held, "480", []}, four,
       ["Wert ohne Wechselkurs" <> german, "+480,00"],
       "Zinsen 0,00 · Gebühren/Steuern 0,00 · Währung 0,00 · Ohne Kurs +480,00"},
      {"some left, nothing held", "en", {[], "-400", []}, four,
       ["Value without an exchange rate" <> note, "-400.00"],
       "Interest 0.00 · Fees/taxes 0.00 · Currency 0.00 · Without a rate -400.00"},
      {"an account counted zero", "en", {held, "0", francs}, four,
       ["Value without an exchange rate Tagesgeld CHF: 18 days at zero" <> note, "0.00"],
       "Interest 0.00 · Fees/taxes 0.00 · Currency 0.00 · Without a rate 0.00 · " <>
         "Tagesgeld CHF: 18 days at zero"}
    ]

    for {row, language, {positions, unrated, accounts}, lines, line, phone} <- table do
      remainder = [unrated_value: d(unrated)]
      html = draw_in(language, answer(positions, remainder: remainder, accounts: accounts))
      drawn = Floki.find(html, "#contribution-table tr[data-role='contribution-remainder']")

      assert {row, language, Floki.attribute(drawn, "data-line")} == {row, language, lines}

      assert {row, language, texts(html, "#{@unrated_row} td") -- List.duplicate("—", 5)} ==
               {row, language, line}

      assert {row, language, text(html, "[data-role='contribution-phone-rest'] .phone-row__ids")} ==
               {row, language, phone}
    end
  end

  # User story (FR-41, ADR-0051 §10 as amended 2026-11-19 and §12; #1472):
  # As a local portfolio maintainer reading the table's rows,
  # I want every row named, and one that counted zero marked with its days
  # and named in the note with the reason,
  # so that a security stored without a name, a position sold out inside the
  # period and a missing price or rate each read for what they are.
  #
  # Acceptance criteria:
  # - A position without a name reads as its ISIN; without either, as "—".
  # - A position held at one end or at neither says so under its name.
  # - One that counted zero, be it for the one day of the start value, carries
  #   its days, and the note gives them with "no price stored" or "no exchange
  #   rate stored"; any other row carries neither.
  test "a row names its position, where it was held and the days it counted zero" do
    counted = "One position counted zero on some days of the period: "
    stays = " It stays in the sum, as in the result above."

    table = [
      {"held throughout", %{name: "Fund"}, "Fund", []},
      {"no name", %{name: nil, isin: "XSEXMPL40072"}, "XSEXMPL40072", []},
      {"neither name nor ISIN", %{name: nil}, "—", []},
      {"bought inside", %{name: "Fund", held_at_start: false}, "Fund not held at the start", []},
      {"sold out", %{name: "Fund", held_at_end: false}, "Fund no longer held at the end", []},
      {"bought and sold inside", %{name: "Fund", held_at_start: false, held_at_end: false},
       "Fund held at neither end", []},
      {"no rate on twelve days", %{name: "Fund", unvalued_days: 12, unvalued_reason: :no_rate},
       "Fund 12 days at zero", [counted <> "Fund (12 days, no exchange rate stored)." <> stays]},
      {"no price at the start value's close",
       %{name: "Fund", unvalued_days: 1, unvalued_reason: :no_price}, "Fund 1 day at zero",
       [counted <> "Fund (1 day, no price stored)." <> stays]}
    ]

    for {row, fields, name, note} <- table do
      html = draw(answer([position(1, "30", fields)]))
      assert {row, hd(cells(html, @row))} == {row, name}

      marks = if String.contains?(name, "at zero"), do: 1, else: 0

      assert {row, length(Floki.find(html, "#{@row} .contribution-unvalued-mark"))} ==
               {row, marks}

      assert {row, texts(html, "#contribution-unvalued-note .data-note__body", sep: "")} ==
               {row, note}
    end
  end

  # User story (FR-41, board pick A; UX-DR7; #1149, review SF-1):
  # As a local portfolio maintainer scanning the contribution column,
  # I want each figure in its sign's colour over a bar as long as its share
  # of the largest,
  # so that the rows compare at a glance while the figure stays what is read.
  #
  # Acceptance criteria:
  # - The bar is decoration (`aria-hidden`); the largest amount, a loss too,
  #   fills 45 % of its track, on its sign's side.
  # - A figure that reads zero, from above or from below, has no sign, no
  #   colour and no bar.
  # - The sum carries the colour of the figure it prints, in the table and in
  #   the phone's rows.
  test "a contribution carries its sign's colour and a bar scaled to the largest" do
    html =
      draw(
        answer([
          position(1, "70"),
          position(2, "0.004"),
          position(3, "-195"),
          position(4, "-0.004")
        ])
      )

    table = [
      # 70 / 195 × 45 = 16.15
      {1, "+70.00", ["is-positive"], ["drift-bar__fill is-over"], ["width: 16.2%"]},
      {2, "0.00", [], [], []},
      {3, "-195.00", ["is-negative"], ["drift-bar__fill is-under"], ["width: 45.0%"]},
      {4, "0.00", [], [], []}
    ]

    for {id, figure, colour, side, width} <- table do
      cell = "#{@row}[data-security-id='#{id}'] td.contribution-table__figure"
      fill = html |> Floki.find("#{cell} > .drift-bar[aria-hidden='true'] > span")

      assert {id, text(html, cell), classes(html, cell <> " > span:first-child")} ==
               {id, figure, colour}

      assert {id, Floki.attribute(fill, "class"), Floki.attribute(fill, "style")} ==
               {id, side, width}

      phone = "#{@phone_row}[data-security-id='#{id}'] .phone-row__figure"

      assert {id, text(html, phone), classes(html, phone) -- ["phone-row__figure"]} ==
               {id, figure, colour}
    end

    sums = [
      {["0.004"], "0.00", []},
      {["-0.004"], "0.00", []},
      {["12.5"], "+12.50", ["is-positive"]},
      {["70", "-195"], "-125.00", ["is-negative"]}
    ]

    for {contributions, figure, colour} <- sums do
      positions = for {amount, id} <- Enum.with_index(contributions, 1), do: position(id, amount)
      html = draw(answer(positions))
      cell = "#contribution-table [data-role='contribution-sum-figure'] > span"
      phone = "[data-role='contribution-phone-sum'] .phone-row__figure"

      assert {text(html, cell), classes(html, cell)} == {figure, colour}

      assert {text(html, phone), classes(html, phone) -- ["phone-row__figure"]} ==
               {figure <> " EUR", colour}
    end
  end

  # User story (#1123, board ux-design-2026-10-09/04-wealth-income ②; #1149,
  # the γ closing act, G4):
  # As the operator reading the contribution table on a phone,
  # I want a position's row to name its flow, its income and its costs where
  # they read not zero,
  # so that the row reconciles at 390 px as the table's columns do and never
  # says "costs 0.00".
  #
  # Acceptance criteria:
  # - The line gives the two ends, or where the position was held, then the
  #   flow and its side, the income, the costs, unsigned, and the days at zero.
  # - An amount that rounds to 0.00 names no clause; 0.005 reads 0.01.
  test "a phone's row names the terms that read not zero" do
    table = [
      {"no term", %{}, "100.00 → 105.00"},
      {"a bought position", %{held_at_start: false, net_flows: d("920"), costs: d("10")},
       "not held at the start · inflow into the position 920.00 · costs 10.00"},
      {"a partial sale", %{net_flows: d("-1420")},
       "100.00 → 105.00 · outflow from the position 1,420.00"},
      {"income and costs", %{income: d("96"), costs: d("14.4")},
       "100.00 → 105.00 · income 96.00 · costs 14.40"},
      {"days at zero", %{unvalued_days: 12, unvalued_reason: :no_price},
       "100.00 → 105.00 · 12 days at zero"},
      {"terms below a cent", %{net_flows: d("0.004"), income: d("0.003"), costs: d("0.004")},
       "100.00 → 105.00"},
      {"an outflow below a cent", %{net_flows: d("-0.004")}, "100.00 → 105.00"},
      {"half a cent", %{net_flows: d("0.005")}, "100.00 → 105.00 · inflow into the position 0.01"}
    ]

    for {row, fields, line} <- table do
      html = draw(answer([position(1, "5", fields)]))
      assert {row, text(html, "#{@phone_row} .phone-row__ids")} == {row, line}
    end
  end

  # User story (FR-41, ADR-0051 §12, board pick A):
  # As a local portfolio maintainer with more than ten positions,
  # I want the ten largest by absolute amount, ties kept in the table's
  # order, and a control that says how many there are,
  # so that the table stays readable, its sum never leaves one out, and the
  # rows shown do not change between two renders of one result.
  #
  # Acceptance criteria:
  # - Of two equal amounts at the tenth place the one earlier in the table's
  #   order is shown.
  # - The table and the phone's rows show the same positions, say how many
  #   smaller ones are hidden, and offer "Show all N"; opened, every position
  #   and "Show the ten largest". Up to ten positions there is no control.
  # - Each column of the sum row covers every position, shown or not.
  test "more than ten positions show the ten largest and a control for the rest" do
    # Nine clear leaders, a tie of +5 and -5, and a smaller one between them.
    leaders = for id <- 1..9, do: {id, 100 - id}

    # 10 flowed in, 1 of income, 2 of costs: worth 111 and its contribution more
    # at the end.
    twelve =
      for {id, contribution} <- leaders ++ [{10, 5}, {12, 1}, {11, -5}] do
        position(id, "#{contribution}",
          net_flows: d("10"),
          income: d("1"),
          costs: d("2"),
          end_value: d("#{111 + contribution}")
        )
      end

    ten = Enum.map(1..10, &Integer.to_string/1)
    all = ten ++ ["12", "11"]
    of_twelve = ["1,200.00", "+120.00", "+12.00", "24.00", "2,188.00", "+856.00 EUR"]

    table = [
      {"ten positions", Enum.take(twelve, 10), false, ten, nil, [],
       ["1,000.00", "+100.00", "+10.00", "20.00", "1,970.00", "+860.00 EUR"]},
      {"eleven", Enum.take(twelve, 11), false, ten, {"Show all 11", "false"},
       ["1 smaller position is not shown; the sum includes it."],
       ["1,100.00", "+110.00", "+11.00", "22.00", "2,082.00", "+861.00 EUR"]},
      {"twelve", twelve, false, ten, {"Show all 12", "false"},
       ["2 smaller positions are not shown; the sum includes them."], of_twelve},
      {"twelve opened", twelve, true, all, {"Show the ten largest", "true"}, [], of_twelve}
    ]

    for {row, positions, open?, shown, control, sentence, sum} <- table do
      html = draw(answer(positions), show_all?: open?)
      assert {row, ids(html, @row), ids(html, @phone_row)} == {row, shown, shown}

      for {surface, hidden} <- [
            {"#contribution-table", "[data-role='contribution-more'] > span"},
            {"#contribution-phone-rows", ".contribution-phone-rows__more .phone-row__ids"}
          ] do
        buttons =
          for button <- Floki.find(html, "#{surface} button[data-role='contribution-show-all']"),
              do: {text(button), button |> Floki.attribute("aria-expanded") |> hd()}

        assert {row, surface, buttons} == {row, surface, List.wrap(control)}
        assert {row, surface, texts(html, "#{surface} #{hidden}")} == {row, surface, sentence}
      end

      assert ["Sum = result in the period" | columns] =
               cells(html, "#contribution-table tr[data-role='contribution-sum']")

      assert {row, columns} == {row, sum}
    end
  end

  # User story (#1057, board 06 pick J6.2 A; #1154; design Part 6: "checked
  # over the whole payload"):
  # As the operator reading which position made my period's result,
  # I want two positions of one name told apart, at both widths,
  # so that two identical rows never hide which security earned what.
  #
  # Acceptance criteria:
  # - Twins carry their ISIN, else their WKN, else their number; a name of its
  #   own is bare.
  # - The collision is decided over every position: a shown twin keeps its
  #   identifier when its sibling is among the hidden rows.
  test "two positions of one name carry their identifier at both widths" do
    positions =
      [
        position(1, "90", %{name: "Juniper Rail AG", isin: "XSCONTRB0011"}),
        position(2, "80", %{name: "Juniper Rail AG", isin: "XSCONTRB0029"}),
        position(3, "70", %{name: "Pinecrest Utilities SA", wkn: "CONTR1"}),
        position(4, "60", %{name: "Pinecrest Utilities SA", wkn: "CONTR2"}),
        position(5, "50", %{name: "Nordwind Industrie AG", isin: "XSCONTRB0037"}),
        position(6, "40", %{name: "Orchid Bay plc"})
      ] ++
        for(id <- 7..10, do: position(id, "30")) ++ [position(11, "1", %{name: "Orchid Bay plc"})]

    html = draw(answer(positions))

    names = [
      "Juniper Rail AG ISIN XSCONTRB0011",
      "Juniper Rail AG ISIN XSCONTRB0029",
      "Pinecrest Utilities SA WKN CONTR1",
      "Pinecrest Utilities SA WKN CONTR2",
      "Nordwind Industrie AG",
      "Orchid Bay plc no. 6",
      "Position 7",
      "Position 8",
      "Position 9",
      "Position 10"
    ]

    assert texts(html, "#{@row} .contribution-table__name", sep: "") == names
    assert texts(html, "#{@phone_row} .phone-row__name", sep: "") == names
  end

  # -- the note and the marks --------------------------------------------------------

  # User story (#1055, ADR-0051 §10, board J2 A with pin a2):
  # As a local portfolio maintainer whose CHF account held money before the
  # instance had a CHF rate,
  # I want the note under the table to name the account the way it names a
  # position, and to say what its first rate did to the result,
  # so that what stands in the line of value without an exchange rate reads
  # as a deposit that became visible, not as a currency gain (#1690).
  #
  # Acceptance criteria:
  # - The positions first, the accounts after them, in one note; each account
  #   with its balance in its own currency, its days and the reason; one the
  #   walk could not name as "—"; a balance below a cent keeps its digits.
  # - An account whose first rate came inside the period: the day it came, and
  #   that its whole balance entered the line “Value without an exchange rate”
  #   and the result, "that is no currency gain", for an overdraft "no
  #   currency loss", for both signs neither. An account emptied before its
  #   rate came: no such sentence, so the note never claims a balance the
  #   period does not hold.
  # - An account still at zero on the last day counts zero "until the end of
  #   the period"; an empty window names it too.
  # - In German a rate is a "Wechselkurs": "Kurs" is a security's price.
  test "the note names what counted zero and what its first rate did" do
    still = [unvalued_through_end: true, first_rate_date: nil]
    emptied = [first_rate_date: nil]
    no_rate = [unvalued_days: 12, unvalued_reason: :no_rate]

    table = [
      {"a position and an account", "en",
       {[position(4, "-15", no_rate)], [account(7, "Tagesgeld CHF")]},
       "One position counted zero on some days of the period: Position 4 (12 days, no exchange " <>
         "rate stored). It stays in the sum, as in the result above. One cash account counted " <>
         "zero on some days of the period: Tagesgeld CHF (2,000.00 CHF, 18 days, no exchange " <>
         "rate stored). With the first exchange rate on 2026-03-02, its whole balance entered " <>
         "the line “Value without an exchange rate”, and so the result — that is no currency " <>
         "gain."},
      {"two positions", "en", {[position(4, "-15", no_rate), position(5, "-20", no_rate)], []},
       "2 positions counted zero on some days of the period: Position 4 (12 days, no exchange " <>
         "rate stored), Position 5 (12 days, no exchange rate stored). They stay in the sum, as " <>
         "in the result above."},
      {"an account still at zero", "en", {[], [account(7, "Tagesgeld CHF", still)]},
       "One cash account counts zero until the end of the period: Tagesgeld CHF (2,000.00 CHF, " <>
         "18 days, no exchange rate stored)."},
      {"two still at zero, one unnamed", "en",
       {[], [account(7, "Tagesgeld CHF", still), account(8, nil, still)]},
       "2 cash accounts count zero until the end of the period: Tagesgeld CHF (2,000.00 CHF, 18 " <>
         "days, no exchange rate stored), — (2,000.00 CHF, 18 days, no exchange rate stored)."},
      {"an account emptied before its rate", "en", {[], [account(7, "Leer CHF", emptied)]},
       "One cash account counted zero on some days of the period: Leer CHF (2,000.00 CHF, 18 " <>
         "days, no exchange rate stored)."},
      {"two emptied", "en",
       {[],
        [account(7, "Leer CHF", emptied), account(8, "Alt CHF", [balance: d("150")] ++ emptied)]},
       "2 cash accounts counted zero on some days of the period: Leer CHF (2,000.00 CHF, 18 " <>
         "days, no exchange rate stored), Alt CHF (150.00 CHF, 18 days, no exchange rate stored)."},
      {"an overdraft", "en", {[], [account(7, "Konto CHF", balance: d("-500"))]},
       "One cash account counted zero on some days of the period: Konto CHF (-500.00 CHF, 18 " <>
         "days, no exchange rate stored). With the first exchange rate on 2026-03-02, its whole " <>
         "balance entered the line “Value without an exchange rate”, and so the result — that " <>
         "is no currency loss."},
      {"one rate came, one account was emptied", "en",
       {[], [account(7, "Tagesgeld CHF"), account(8, "Leer CHF", emptied)]},
       "2 cash accounts counted zero on some days of the period: Tagesgeld CHF (2,000.00 CHF, 18 " <>
         "days, no exchange rate stored), Leer CHF (2,000.00 CHF, 18 days, no exchange rate " <>
         "stored). With its first exchange rate, the whole balance of Tagesgeld CHF (2026-03-02) " <>
         "entered the line “Value without an exchange rate”, and so the result — that is no " <>
         "currency gain."},
      {"both signs, and one still at zero", "en",
       {[position(1, "5")],
        [
          account(8, "Sparkonto CHF", balance: d("400"), unvalued_days: 11),
          account(9, "Overdraft CHF", balance: d("-0.004")),
          account(
            10,
            "USD Settlement",
            [currency_code: "USD", balance: d("1850"), unvalued_days: 30] ++ still
          )
        ]},
       "2 cash accounts counted zero on some days of the period: Sparkonto CHF (400.00 CHF, 11 " <>
         "days, no exchange rate stored), Overdraft CHF (-0.004 CHF, 18 days, no exchange rate " <>
         "stored). With their first exchange rates, the whole balances of Sparkonto CHF " <>
         "(2026-03-02), Overdraft CHF (2026-03-02) entered the line “Value without an exchange " <>
         "rate”, and so the result — that is neither a currency gain nor a currency loss. One cash account " <>
         "counts zero until the end of the period: USD Settlement (1,850.00 USD, 30 days, no " <>
         "exchange rate stored)."},
      {"a gain", "de", {[], [account(7, "Tagesgeld CHF")]},
       "Ein Verrechnungskonto zählte an einigen Tagen des Zeitraums null: Tagesgeld CHF " <>
         "(2.000,00 CHF, 18 Tage, kein Wechselkurs gespeichert). Mit dem ersten Wechselkurs am " <>
         "02.03.2026 kam sein ganzer Saldo in den Posten „Wert ohne Wechselkurs“ und damit ins " <>
         "Ergebnis — das ist kein Währungsgewinn."},
      {"an overdraft", "de", {[], [account(7, "Konto CHF", balance: d("-500"))]},
       "Ein Verrechnungskonto zählte an einigen Tagen des Zeitraums null: Konto CHF (-500,00 " <>
         "CHF, 18 Tage, kein Wechselkurs gespeichert). Mit dem ersten Wechselkurs am 02.03.2026 " <>
         "kam sein ganzer Saldo in den Posten „Wert ohne Wechselkurs“ und damit ins Ergebnis — " <>
         "das ist kein Währungsverlust."},
      {"two rates came", "de", {[], [account(7, "Tagesgeld CHF"), account(8, "Sparkonto CHF")]},
       "2 Verrechnungskonten zählten an einigen Tagen des Zeitraums null: Tagesgeld CHF " <>
         "(2.000,00 CHF, 18 Tage, kein Wechselkurs gespeichert), Sparkonto CHF (2.000,00 CHF, 18 " <>
         "Tage, kein Wechselkurs gespeichert). Mit ihren ersten Wechselkursen kamen die ganzen " <>
         "Salden von Tagesgeld CHF (02.03.2026), Sparkonto CHF (02.03.2026) in den " <>
         "Posten „Wert ohne Wechselkurs“ und damit ins Ergebnis — das ist kein Währungsgewinn."},
      {"an account still at zero", "de", {[], [account(7, "Tagesgeld CHF", still)]},
       "Ein Verrechnungskonto zählt bis zum Ende des Zeitraums null: Tagesgeld CHF (2.000,00 " <>
         "CHF, 18 Tage, kein Wechselkurs gespeichert)."},
      {"two still at zero", "de",
       {[], [account(7, "Tagesgeld CHF", still), account(8, "Sparkonto CHF", still)]},
       "2 Verrechnungskonten zählen bis zum Ende des Zeitraums null: Tagesgeld CHF (2.000,00 " <>
         "CHF, 18 Tage, kein Wechselkurs gespeichert), Sparkonto CHF (2.000,00 CHF, 18 Tage, " <>
         "kein Wechselkurs gespeichert)."}
    ]

    for {row, language, {positions, accounts}, sentences} <- table do
      html = draw_in(language, answer(positions, accounts: accounts))
      assert {row, language, note(html)} == {row, language, sentences}
    end

    assert Floki.find(draw(answer([position(1, "5")])), "[data-role='contribution-unvalued']") ==
             []
  end

  # User story (#1055, board J2 A; the α closing act's UAT):
  # As a local portfolio maintainer reading the line of value without an
  # exchange rate (#1690),
  # I want each account that counted zero marked on it, in words,
  # so that the line its balance came in on says whose balance it is.
  #
  # Acceptance criteria:
  # - That line carries a mark per account, "Tagesgeld CHF: 18 days at zero",
  #   "… 18 Tage mit 0 bewertet"; the other three carry none.
  # - The phone's remainder names the same accounts after its four lines.
  test "the line of value without a rate marks each account that counted zero" do
    accounts = [account(7, "Tagesgeld CHF"), account(8, "USD Settlement", unvalued_days: 1)]
    answer = answer([position(1, "5")], accounts: accounts)

    table = [
      {"en", ["Tagesgeld CHF: 18 days at zero", "USD Settlement: 1 day at zero"],
       "Interest 0.00 · Fees/taxes 0.00 · Currency 0.00 · Without a rate 0.00"},
      {"de", ["Tagesgeld CHF: 18 Tage mit 0 bewertet", "USD Settlement: 1 Tag mit 0 bewertet"],
       "Zinsen 0,00 · Gebühren/Steuern 0,00 · Währung 0,00 · Ohne Kurs 0,00"}
    ]

    for {language, marks, lines} <- table do
      html = draw_in(language, answer)
      mark = ".contribution-unvalued-mark"
      line = @unrated_row <> " "

      assert texts(html, line <> mark) == marks
      assert texts(html, "#contribution-table #{mark}") == marks

      assert html |> Floki.find(line <> mark) |> Floki.attribute("data-cash-account-id") == [
               "7",
               "8"
             ]

      assert text(html, "[data-role='contribution-phone-rest'] .phone-row__ids") ==
               Enum.join([lines | marks], " · ")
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
  #   this section") beside it; its panel holds the formula, the start
  #   value's day and what adds up to the result, one per line.
  # - The unvalued note names rows the sum counted at zero: it clamps, and
  #   nothing folds it.
  test "the method sits in the heading's ⓘ" do
    html = draw(answer([position(4, "-15", unvalued_days: 12, unvalued_reason: :no_rate)]))

    title = "#performance-contribution .contribution__head > .section-title"
    assert text(html, title <> " > h3#contribution-title") == "Contribution by position"

    tip = title <> " > details.metric-tooltip--section"
    assert attribute(html, tip <> " > summary", "aria-label") == "About this section"

    assert lines(html, tip <> " p[role='tooltip']") == [
             "Contribution = end value − start value − flows + income − costs",
             "start value: the close of the day before the period",
             "positions and remainder lines add up to exactly the result in the period; deposits and removals are no result"
           ]

    assert "data-note--clamped" in classes(html, "#contribution-unvalued-note")
  end
end
