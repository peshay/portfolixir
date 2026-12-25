defmodule PortfolixirWeb.Browser.WealthStartersTest do
  # The starters of Wealth's tabs „Bestände“ (Sprint 32 W1), „Allokation &
  # Ziele“ (W2), „Snapshots“ (W3) and „Risiko“ (W4) against the tabs, in a
  # real browser (I57; ADR-0062's amendment of 2026-11-25, points 3 and 5;
  # plan D-7: a section widget moves code, never figures; board
  # ux-design-2026-11-25-sprint32/02). LiveViewTest compares each widget's
  # figures with its route's (dashboard_holdings_widgets_test.exs,
  # dashboard_allocation_widgets_test.exs); this walk compares what the
  # browser draws: each starter's widgets in order, and each section's
  # parts as the dashboard draws them with the tab's, on the review seed
  # (priv/demo/finding_surfaces_seed.exs), synthetic all the way down.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds.
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import PortfolixirWeb.BrowserWalk,
    only: [hold_sandbox!: 2, keep_derived!: 0, run!: 2, serve!: 0]

  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 600_000

  @script Path.expand("wealth_starters.js", __DIR__)

  # Each starter's widgets in the tab's order: the kind, the section's root
  # on the tab, and the parts compared, `[widget, tab]` where the two draw
  # a figure in markup of their own.
  @starters [
    %{
      key: "holdings",
      wealth: "/portfolio",
      sections: [
        %{
          kind: "wealth_key_figures",
          wealth_root: "#portfolio-kpis",
          parts: [["[data-role='kf-total'] .widget-figure__value", "#kpi-total strong"]]
        },
        # The notes by their finding: the remedy beside a note is Wealth's
        # control on the tab and a link to it on the dashboard.
        %{
          kind: "data_notes",
          wealth_root: "#portfolio-data-quality",
          parts: [
            ["role@[data-form='wide'] .data-note[data-role]", "role@.data-note[data-role]"]
          ]
        },
        %{
          kind: "performance",
          wealth_root: "#portfolio-performance",
          parts: [
            ["[data-form='wide'] [data-role='period-badge']", "[data-role='period-badge']"]
          ]
        },
        %{
          kind: "contribution",
          wealth_root: "#performance-contribution",
          parts: ["all:[data-role='contribution-sum-figure']"]
        },
        %{
          kind: "positions",
          wealth_root: "#portfolio-positions",
          parts: [
            [
              "all:table [data-role='holdings-position']",
              "all:#holdings-positions-table [data-role='holdings-position']"
            ]
          ]
        },
        %{
          kind: "cash_accounts",
          wealth_root: "#portfolio-cash",
          parts: [
            [
              "all:[data-form='wide'] [data-role='cash-account']",
              "all:[data-role='cash-account']"
            ]
          ]
        }
      ]
    },
    %{
      key: "allocation_targets",
      wealth: "/portfolio?tab=allocation",
      sections: [
        %{
          kind: "summary_line",
          wealth_root: "[data-role='kpi-summary']",
          parts: ["[data-role='kpi-summary']"]
        },
        %{
          kind: "allocation",
          wealth_root: "#portfolio-allocation",
          parts: [
            "[data-role='allocation-basis']",
            ".segmented-control",
            ".donut-legend",
            "table.drift-table"
          ]
        }
      ]
    },
    %{
      key: "snapshots",
      wealth: "/snapshots",
      sections: [
        %{
          kind: "snapshot_comparison",
          wealth_root: "[data-role='snapshot-comparison']",
          parts: [
            "[data-role='kpi-real']",
            "[data-role='kpi-frozen']",
            "[data-role='comparison-legend']",
            "[data-role='comparison-basis']",
            "[data-role='comparison-table']"
          ]
        },
        %{
          kind: "snapshot_list",
          wealth_root: "[data-role='snapshot-list']",
          parts: ["all:[data-role='snapshot-row'] td:not(.row-actions)"]
        }
      ]
    },
    # --- S32 W4 begin ---
    %{
      key: "risk",
      wealth: "/risk",
      sections: [
        %{
          kind: "own_rules",
          wealth_root: "#policy-rules",
          parts: [
            # The counts without the „·“ that follows the tab's title (the
            # S32 closing act: the widget's line starts with its count).
            "[data-role='policy-rules-counts']",
            "table.policy-findings-table tbody",
            "[data-role='policy-rules-basis']"
          ]
        },
        %{
          kind: "key_figures",
          wealth_root: "#risk-metrics",
          parts: [
            "[data-role='risk-metric-volatility']",
            "[data-role='risk-metric-max-drawdown']",
            "[data-role='risk-metric-risk-adjusted-return']",
            "[data-role='risk-metric-correlations']",
            "[data-role='risk-basis']"
          ]
        },
        %{
          kind: "crash_section",
          wealth_root: ".crash-section",
          # The S32 closing act: on the dashboard the list and the
          # universe stand in the widget's head, the window's select in
          # its body; each is compared, wherever it stands.
          parts: [
            "all:select[name='crash'] option",
            "all:[data-list]",
            "all:[data-universe]",
            "[data-role='crash-window']"
          ]
        },
        %{
          kind: "top_holdings",
          wealth_root: "#risk-top-holdings",
          parts: ["table.risk-top-table tbody"]
        },
        %{
          kind: "concentration",
          wealth_root: "[data-role='risk-hhi']",
          parts: ["[data-role='risk-hhi']"]
        },
        %{
          kind: "asset_class_limits",
          wealth_root: "[data-role='risk-caps']",
          parts: [".empty-state", "details.perf-table-disclosure"]
        }
      ]
    }
    # --- S32 W4 end ---
  ]

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()

    # The starters as the boot stores them.
    {:ok, %{stored: _stored}} = Starters.seed()
    ids = Map.new(Dashboards.list_dashboards(), &{&1.template_key, &1.id})
    starters = for starter <- @starters, do: Map.put(starter, :id, Map.fetch!(ids, starter.key))

    keep_derived!()
    %{found: run!(@script, %{base_url: base_url, starters: starters})}
  end

  # User story (board 02 ②; D-7):
  # As the operator who keeps Wealth's tabs as dashboards,
  # I want each starter to show the tab's sections in the tab's order,
  # each drawing what the tab draws,
  # so that the dashboard is the tab, changeable piece by piece.
  #
  # Acceptance criteria:
  # - Each starter's widgets stand in the board's order, each a „Zeile“, and
  #   the tab's sections in the same order.
  # - Each compared part reads the same, letter for letter, on the
  #   dashboard and on the tab, in German at 1200 px, the total as its
  #   amount; none is missing or empty.
  # - At 393 px each finding of „Eigene Regeln“ names its line once: in its
  #   own pair on the dashboard, under the measured figure on the tab, whose
  #   column „Grenze“ steps aside there.
  # - In a rule's dialog each version is numbered once, by its label: the
  #   list draws no marker and no indent (#910, pick H8.1).
  test "each starter draws the tab's sections, in order, as the tab draws them", %{
    found: %{"starters" => found, "broken" => broken}
  } do
    assert broken == []

    for starter <- @starters do
      read = found[starter.key]

      assert read["drawn"] ==
               Enum.map(starter.sections, &%{"kind" => &1.kind, "size" => "row"}),
             starter.key

      assert read["ordered"], "#{starter.key}: the tab's sections in another order"

      for text <- List.flatten(Enum.map(read["widgets"], & &1["texts"])) do
        assert is_binary(text) and text != "",
               "#{starter.key}: a part is missing: #{inspect(read)}"
      end

      assert mismatches(starter, read["widgets"], read["wealth"]) == [],
             "#{starter.key}: #{inspect(read)}"
    end

    %{"lines" => %{"widget" => widget, "tab" => tab}, "versions" => versions} = found["risk"]

    assert widget != []
    assert Enum.map(widget, & &1["line"]) == Enum.map(tab, & &1["line"])
    for %{"line" => line, "seen" => seen} <- widget, do: assert(seen == [line])
    for %{"line" => line, "seen" => seen} <- tab, do: assert(seen == ["Grenze " <> line])

    assert Enum.uniq(versions["markers"]) == ["none"]
    assert versions["indent"] == "0px"
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the comparison,
  # I want a section that reads differently on the tab seen caught,
  # so that a comparison that compares nothing cannot pass for one.
  #
  # Acceptance criteria:
  # - With the first part of each tab's first section changed in the
  #   browser, the comparison names that part for every starter.
  test "a part that reads differently on the tab is named", %{found: %{"starters" => found}} do
    for starter <- @starters do
      %{"widgets" => widgets, "wealth" => [_first | rest], "changed" => changed} =
        found[starter.key]

      %{kind: kind, parts: [part | _]} = hd(starter.sections)
      assert {kind, part} in mismatches(starter, widgets, [changed | rest]), starter.key
    end
  end

  # The parts that read differently on the dashboard and on the tab, each
  # as `{kind, part}`.
  defp mismatches(starter, widgets, wealth) do
    for {section, widget, tab} <- Enum.zip([starter.sections, widgets, wealth]),
        {part, mine, theirs} <- Enum.zip([section.parts, widget["texts"], tab["texts"]]),
        figure(section.kind, mine) != figure(section.kind, theirs),
        do: {section.kind, part}
  end

  # The total is compared as its amount; Wealth's card carries its currency
  # and its composition beside it.
  defp figure("wealth_key_figures", text) when is_binary(text),
    do: Regex.run(~r/[\d.]+,\d{2}/, text)

  defp figure(_kind, text), do: text
end
