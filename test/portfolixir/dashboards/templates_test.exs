defmodule Portfolixir.Dashboards.TemplatesTest do
  # `Dashboards.Templates`: the layouts shipped in code (ADR-0062 §3 and its
  # amendments of 2026-11-25, point 5, 2026-12-03, point 4, 2026-12-13,
  # point 2, and the second of 2027-01-01, point 1). The starters are the
  # screens they took the place of, the themes are boards 03, 09 and 11 of
  # ux-design-2026-11-25-sprint32. Storing a starter at boot is
  # starters_test.exs; copying one is writes_test.exs.
  use ExUnit.Case, async: true

  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Templates

  # {key, group, asks for a scope, title, subtitle, places}; a title and a
  # subtitle in English and in German, a place with its settings where it has
  # any.
  @templates [
    # Board 04 of ux-design-2026-12-03-sprint33-i63: no cell stays empty.
    {"overview", "starter", false, {"Overview", "Überblick"},
     {"as today's start page", "wie heute „/“"},
     [
       {"total_value", "M", 1, 1},
       {"data_quality", "S", 7, 1},
       {"off_target", "S", 10, 1},
       {"performance", "XL", 1, 3},
       {"allocation_drift", "L", 1, 7},
       {"movers", "L", 7, 7},
       {"dips", "L", 1, 11},
       {"bitcoin_cycle", "L", 7, 11},
       {"sale_review", "L", 1, 15},
       {"due", "M", 7, 15},
       {"snapshots", "M", 7, 17}
     ]},
    {"holdings", "starter", false, {"Holdings", "Bestände"},
     {"key figures, performance, positions, cash accounts",
      "Kennzahlen, Performance, Positionen, Verrechnungskonten"},
     [
       {"wealth_key_figures", "row", 1, 1},
       {"data_notes", "row", 1, 2},
       {"performance", "row", 1, 3},
       {"contribution", "row", 1, 4},
       {"positions", "row", 1, 5},
       {"cash_accounts", "row", 1, 6}
     ]},
    {"allocation_targets", "starter", false, {"Allocation & targets", "Allokation & Ziele"},
     {"the actual weights beside the target plan", "die Ist-Gewichte neben dem Soll-Plan"},
     [{"wealth_key_figures", "row", 1, 1, %{"form" => "line"}}, {"allocation", "row", 1, 2}]},
    {"snapshots", "starter", false, {"Snapshots", "Snapshots"},
     {"the comparison with a snapshot, every snapshot",
      "der Vergleich mit einem Snapshot, alle Snapshots"},
     [{"snapshot_comparison", "row", 1, 1}, {"snapshot_list", "row", 1, 2}]},
    {"risk", "starter", false, {"Risk", "Risiko"},
     {"own rules, risk figures, crashes, concentration",
      "eigene Regeln, Risiko-Kennzahlen, Crashes, Konzentration"},
     [
       {"own_rules", "row", 1, 1},
       {"key_figures", "row", 1, 2},
       {"crash_section", "row", 1, 3},
       {"top_holdings", "row", 1, 4},
       {"concentration", "row", 1, 5},
       {"asset_class_limits", "row", 1, 6}
     ]},
    {"taxes", "starter", false, {"Taxes", "Steuern"},
     {"tax-free trim budget, recorded statements",
      "steuerfreier Verkaufsspielraum, erfasste Abrechnungen"},
     [{"tax_budget", "row", 1, 1}, {"tax_statements", "row", 1, 2}]},
    {"predictions", "starter", false, {"Predictions", "Prognosen"},
     {"the calibration, every prediction", "die Kalibrierung, alle Prognosen"},
     [{"prediction_calibration", "row", 1, 1}, {"prediction_list", "row", 1, 2}]},
    # Board 02 of ux-design-2027-01-01-sprint45: what came in, what was paid
    # in and out, what it cost, then the trades and what followed a sale.
    {"cashflow", "starter", false, {"Cash flow", "Cashflow"},
     {"income, deposits & withdrawals, costs, trades",
      "Erträge, Ein- & Auszahlungen, Kosten, Trades"},
     [
       {"income", "row", 1, 1},
       {"external_flows", "row", 1, 2},
       {"costs", "row", 1, 3},
       {"realized_gains", "row", 1, 4},
       {"sale_hindsight", "row", 1, 5}
     ]},
    # Board 03's four small figures, then the course, the months, the tops and
    # flops and the contributions. The period above the dashboard is the
    # course's, so no small figure repeats the one it starts with (1Y).
    {"performance", "theme", false, {"Performance", "Performance"},
     {"the return over every period", "die Rendite in allen Zeiträumen"},
     [
       {"performance", "S", 1, 1, %{"period" => "1m"}},
       {"performance", "S", 4, 1, %{"period" => "ytd"}},
       {"performance", "S", 7, 1, %{"period" => "3y"}},
       {"performance", "S", 10, 1, %{"period" => "max"}},
       {"performance", "L", 1, 3},
       {"monthly_returns", "L", 7, 3},
       {"movers", "L", 1, 7},
       {"contribution", "L", 7, 7}
     ]},
    {"krypto_lover", "theme", true, {"Crypto Lover", "Krypto Lover"},
     {"cycle, halving, a crypto view", "Zyklus, Halving, Krypto-Ansicht"},
     [
       {"bitcoin_cycle", "XL", 1, 1},
       {"performance", "L", 1, 5},
       {"movers", "L", 7, 5},
       {"distance_to_high", "L", 1, 9},
       {"dips", "L", 7, 9}
     ]},
    {"pullbacks", "theme", false, {"Pullbacks", "Rücksetzer"},
     {"the falls and the recoveries compared, short tops and flops",
      "Rückgänge und Erholungen im Vergleich, kurze Tops und Flops"},
     [
       {"crash_chart", "XL", 1, 1},
       {"crash_chart", "L", 1, 5, %{"period" => "1m"}},
       {"dips", "L", 7, 5},
       {"movers", "L", 1, 9, %{"period" => "1w"}},
       {"movers", "L", 7, 9, %{"period" => "1m"}},
       {"dips", "XL", 1, 13, %{"mode" => "recovery"}}
     ]},
    {"income_tax", "theme", false, {"Income & tax", "Einkommen & Steuer"},
     {"what comes in and what goes out", "was hereinkommt und was abgeht"},
     [
       {"income", "row", 1, 1},
       {"costs", "row", 1, 2},
       {"tax_budget", "row", 1, 3},
       {"trading_activity", "row", 1, 4}
     ]}
  ]

  # A template as the table writes it.
  defp row(%{key: key} = template) do
    {key, Templates.group(template), template.asks_scope, in_both(fn -> Templates.title(key) end),
     in_both(fn -> Templates.subtitle(key) end), Enum.map(template.layout, &place/1)}
  end

  defp place(%{
         "kind" => kind,
         "size" => size,
         "col" => col,
         "row" => row,
         "settings" => settings
       })
       when settings == %{},
       do: {kind, size, col, row}

  defp place(%{
         "kind" => kind,
         "size" => size,
         "col" => col,
         "row" => row,
         "settings" => settings
       }),
       do: {kind, size, col, row, settings}

  defp in_both(read),
    do:
      {Gettext.with_locale(PortfolixirWeb.Gettext, "en", read),
       Gettext.with_locale(PortfolixirWeb.Gettext, "de", read)}

  # User story:
  # As the operator starting a dashboard from the gallery,
  # I want each of today's screens as a starter with its sections in the
  # screen's order, and the themes as their boards draw them,
  # so that what I start from is what I know, or what the board shows.
  #
  # Acceptance criteria:
  # - The gallery offers the templates of the table in its order, the starters
  #   before the themes, each with its group, its title and its line in the
  #   page's language; only „Krypto Lover“ asks for a scope.
  # - Each layout holds exactly its widgets, pinned periods and the view „Dips
  #   im Vergleich“ opens with included, and
  #   passes the validation unchanged, so its copy saves.
  # - A template is found by its key as a string and by nothing else.
  test "each template holds its widgets, its group and its words" do
    templates = Templates.templates()
    assert Enum.map(templates, &row/1) == @templates
    assert Templates.starters() == Enum.take(templates, 8)

    for {template, {key, group, _scope, {title, _german}, _subtitle, _places}} <-
          Enum.zip(templates, @templates) do
      # What the boot stores is the title in the source's language.
      assert {template.title, template.starter} == {title, group == "starter"}, key
      assert Layout.validate(template.layout) == {:ok, template.layout}, key
      assert Templates.fetch(key) == {:ok, template}, key
    end

    for unknown <- ["heatmap", :overview, nil] do
      assert Templates.fetch(unknown) == :error, inspect(unknown)
    end
  end

  # User story:
  # As the operator choosing a template,
  # I want only templates whose widgets all exist offered,
  # so that nothing I pick draws an empty place.
  test "a template is offered only when all its kinds exist" do
    shipped = Templates.templates()
    [overview | _others] = shipped
    built = Map.put(hd(overview.layout), "kind", "performance")
    unbuilt = %{overview | layout: [built, %{built | "kind" => "heatmap"}]}

    assert Templates.offered([%{overview | layout: [built]}]) != []
    assert Templates.offered([unbuilt | shipped]) == shipped
  end
end
