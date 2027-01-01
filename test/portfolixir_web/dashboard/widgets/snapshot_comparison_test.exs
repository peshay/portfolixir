defmodule PortfolixirWeb.Dashboard.Widgets.SnapshotComparisonTest do
  # The comparison against a snapshot, rendered from a plain map, as the tab
  # „Snapshots“ and a dashboard draw it. The figures and the recovery's state
  # are test/portfolixir/portfolios/snapshot_comparison_test; the comparison on
  # its page is live/snapshots_live_test.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [classes: 2, text: 2, texts: 2]

  alias PortfolixirWeb.Dashboard.Widgets.SnapshotComparison

  # A comparison in which something was paid and nothing left out, two weeks
  # after its snapshot; `overrides` are the fields a test is about.
  defp body(overrides, locale \\ "en") do
    comparison =
      Map.merge(
        %{
          as_of: ~D[2026-02-15],
          base_currency: "EUR",
          as_of_value: Decimal.new("500"),
          current_value: Decimal.new("500.02"),
          snapshot_return: Decimal.new("0.00004"),
          real_ttwror: Decimal.new("0.00004"),
          real_ttwror_before_costs: Decimal.new("0.00004"),
          transaction_costs: Decimal.new("9.9"),
          cost_recovery: %{state: :recovered, outstanding: Decimal.new("0")},
          gaps: %{unvalued_securities: []},
          series: [point(~D[2026-02-15], "1"), point(~D[2026-03-01], "1.00004")]
        },
        overrides
      )

    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      render_component(&SnapshotComparison.body/1, comparison: comparison)
    end)
  end

  defp point(date, indexed) do
    indexed = indexed && Decimal.new(indexed)
    value = Decimal.mult(500, indexed || 0)
    %{date: date, snapshot_value: value, snapshot_indexed: indexed, real_indexed: indexed}
  end

  # User story (#1149):
  # As the operator comparing a snapshot with what really happened,
  # I want each return in the tone of the figure it prints,
  # so that the comparison does not call a flat hold a gain.
  test "the comparison's returns are toned by the figure as it reads" do
    for {return, printed, tone} <- [
          {"0.00004", "0.0%", "is-flat"},
          {"-0.00004", "0.0%", "is-flat"},
          {"0.031", "+3.1%", "is-positive"},
          {"-0.031", "−3.1%", "is-negative"}
        ] do
      fraction = Decimal.new(return)

      html =
        body(%{
          snapshot_return: fraction,
          real_ttwror: fraction,
          real_ttwror_before_costs: fraction
        })

      for figure <- [
            "[data-role='kpi-real'] strong",
            "[data-role='kpi-frozen'] strong",
            "strong[data-role='pre-cost-return']"
          ] do
        assert {figure, return, text(html, figure), classes(html, figure)} ==
                 {figure, return, printed, [tone]}
      end
    end
  end

  # User story (#708, ADR-0027 amendment of 2026-08-15 §3 and §4):
  # As a maintainer who restructured a depot,
  # I want the page to say in words whether the trades' costs are earned back,
  # so that "not yet" is told apart from "the changes were wrong".
  #
  # Acceptance criteria:
  # - Each of the four states has its sentence, the costs beside it; the one
  #   where only the costs are missing names the gap.
  # - A snapshot frozen while all was cash has no return to compare with: the
  #   costs are drawn all the same, and the sentence says so.
  test "the costs say whether they are earned back" do
    frozen_cash = %{snapshot_return: nil, as_of_value: Decimal.new(0), series: []}

    for {state, outstanding, other_fields, english, german} <- [
          {:recovered, "0", %{}, "Yes", "Ja"},
          {:partly_recovered, "0.0331", %{}, "Not yet — 3.3 percentage points to go",
           "Noch nicht — 3,3 Prozentpunkte fehlen"},
          {:not_recovered, "0.0331", %{}, "Behind even before costs", "Auch vor Kosten zurück"},
          {:not_comparable, nil, frozen_cash, "No comparable frozen value at the snapshot date",
           "Kein vergleichbarer eingefrorener Wert zum Snapshot-Datum"}
        ],
        {locale, sentence, costs} <- [
          {"en", "Earned back? " <> english, "9.90 EUR"},
          {"de", "Wieder eingespielt? " <> german, "9,90 EUR"}
        ] do
      recovery = %{state: state, outstanding: outstanding && Decimal.new(outstanding)}
      html = body(Map.put(other_fields, :cost_recovery, recovery), locale)
      group = "#comparison-costs[role='group'] "

      assert {state, text(html, group <> "[data-role='cost-recovery']"),
              text(html, group <> "[data-role='transaction-costs']"),
              text(html, group <> "[data-role='pre-cost-return']")} ==
               {state, sentence, costs, if(locale == "de", do: "0,0\u00A0%", else: "0.0%")}
    end
  end

  # Acceptance criteria (#708, ADR-0027 amendment of 2026-08-15 §4):
  # - With nothing paid the group is absent: the return before costs is the
  #   real return, and a second equal figure beside it would say nothing.
  # - It is absent too where the return before the costs cannot be computed.
  test "without costs, or a return before them, their group is absent" do
    for {row, fields} <- [
          {"nothing paid", %{transaction_costs: Decimal.new("0.00")}},
          {"no return before the costs", %{real_ttwror_before_costs: nil}}
        ] do
      html = body(fields)

      assert texts(html, "#comparison-costs, [data-role='cost-recovery']") == [], row
      assert text(html, "[data-role='kpi-real'] strong") == "0.0%", row
      assert text(html, "[data-role='comparison-basis']") =~ "since 2026-02-15", row
    end
  end

  # User story (#671):
  # As a local portfolio maintainer reading the counterfactual comparison,
  # I want the positions it leaves out named with the weight of a finding,
  # so that an incomplete comparison is never read as a whole one.
  #
  # Acceptance criteria:
  # - The note is of severity attention, glyph and word; the count leads, then
  #   every name.
  # - With nothing left out there is no note, but the status region it stands in.
  test "the positions left out are counted and named in an attention note" do
    note = ".comparison-notes[role='status'] > [data-role='comparison-gaps']"

    for {names, english, german} <- [
          {["Unquoted Alpha"],
           "Not included: 1 position with no usable quote or exchange rate at the as-of date — Unquoted Alpha",
           "Nicht enthalten: 1 Position ohne verwendbaren Kurs oder Wechselkurs zum Stichtag — Unquoted Alpha"},
          {["Unquoted Alpha", "Unquoted Beta"],
           "Not included: 2 positions with no usable quote or exchange rate at the as-of date — Unquoted Alpha, Unquoted Beta",
           "Nicht enthalten: 2 Positionen ohne verwendbaren Kurs oder Wechselkurs zum Stichtag — Unquoted Alpha, Unquoted Beta"}
        ],
        {locale, word, sentence} <- [{"en", "Attention", english}, {"de", "Achtung", german}] do
      gaps = %{unvalued_securities: Enum.map(names, &%{security_name: &1})}
      html = body(%{gaps: gaps}, locale)

      assert "data-note--attention" in classes(html, note)
      assert text(html, note <> " .data-note__word") == word
      assert text(html, note <> " .data-note__text") == sentence
    end

    assert texts(body(%{}), note) == []
    assert text(body(%{}), ".comparison-notes[role='status']") == ""
  end

  # Acceptance criteria (#671):
  # - A return that cannot be computed is a quiet dash, never at the weight of
  #   a figure; the other return stands.
  # - Without a frozen value there is nothing to index against: a line says so
  #   where the chart, its basis line and its table would stand.
  test "a missing return is a quiet dash, and without a frozen value nothing is compared" do
    no_value = [point(~D[2026-02-15], nil), point(~D[2026-03-01], nil)]

    # What is left out, the real return, the series, and how the real return
    # is drawn: the figures and the dashes of its card.
    for {row, real, series, drawn} <- [
          {"every position without a quote", Decimal.new("0.00004"), no_value, {["0.0%"], []}},
          {"no position, no return either", nil, [], {[], ["—"]}}
        ] do
      fields = %{real_ttwror: real, snapshot_return: nil, series: series}
      html = body(fields)

      card = fn role ->
        {texts(html, "[data-role='#{role}'] > strong"),
         texts(html, "[data-role='#{role}'] > .stat-empty")}
      end

      assert {row, card.("kpi-frozen"), card.("kpi-real")} == {row, {[], ["—"]}, drawn}

      assert text(html, "[data-role='comparison-empty']") ==
               "No valuable holdings at the as-of date — nothing to compare yet."

      assert text(body(fields, "de"), "[data-role='comparison-empty']") ==
               "Keine bewertbaren Bestände zum Stichtag — noch nichts zu vergleichen."

      for role <- ~w(comparison-chart comparison-legend comparison-basis comparison-disclosure),
          do: assert(texts(html, "[data-role='#{role}']") == [], "#{row}, #{role}")
    end

    assert texts(body(%{}), "[data-role='comparison-empty']") == []
    assert [_chart] = texts(body(%{}), "[data-role='comparison-chart']")
  end
end
