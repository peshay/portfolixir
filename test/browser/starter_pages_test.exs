defmodule PortfolixirWeb.Browser.StarterPagesTest do
  # The starters „Snapshots“ (Sprint 32 W3) and „Risiko“ (W4) against the
  # pages that still draw their sections beside a form, /snapshots and /risk, in
  # a real browser (I57; ADR-0062's amendment of 2026-11-25, points 3 and 5;
  # plan D-7: a section widget moves code, never figures; board
  # ux-design-2026-11-25-sprint32/02). LiveViewTest compares each widget's
  # figures with its route's; this walk compares what the browser draws: each
  # starter's widgets in order, and each section's parts as the dashboard draws
  # them with the page's, on the review seed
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

  @script Path.expand("starter_pages.js", __DIR__)

  # Each starter's widgets in the page's order: the kind, the section's root
  # on the page, and the parts compared.
  @starters [
    %{
      key: "snapshots",
      page: "/snapshots",
      sections: [
        %{
          kind: "snapshot_comparison",
          page_root: "[data-role='snapshot-comparison']",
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
          page_root: "[data-role='snapshot-list']",
          parts: ["all:[data-role='snapshot-row'] td:not(.row-actions)"]
        }
      ]
    },
    # --- S32 W4 begin ---
    %{
      key: "risk",
      page: "/risk",
      sections: [
        %{
          kind: "own_rules",
          page_root: "#policy-rules",
          parts: [
            "[data-role='measured'] tbody",
            "[data-role='policy-rules-basis']"
          ]
        },
        %{
          kind: "key_figures",
          page_root: "#risk-metrics",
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
          page_root: ".crash-section",
          # On the dashboard the list and the universe stand in the widget's
          # ⋯ menu, the window's select alone in its body (Sprint 46 P7);
          # each is compared, wherever it stands. The window's line is a grid
          # of figures there, so the basis of the list is compared instead, and
          # of a row, which each place draws its own way, its data: the rank,
          # the security and the return.
          parts: [
            "all:select[name='crash'] option",
            "all:[data-list]:not(table)",
            "data:tr[data-rank]",
            "all:[data-universe]",
            "[data-role='crash-basis']"
          ]
        },
        %{
          kind: "top_holdings",
          page_root: "#risk-top-holdings",
          parts: ["table tbody"]
        },
        %{
          kind: "concentration",
          page_root: "[data-role='risk-hhi']",
          parts: ["[data-role='risk-hhi']"]
        },
        %{
          kind: "asset_class_limits",
          page_root: "[data-role='risk-caps']",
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
  # As the operator who reads Snapshots and Risk as dashboards,
  # I want each starter to show its page's sections in the page's order,
  # each drawing what the page draws,
  # so that the dashboard is the page, changeable piece by piece.
  #
  # Acceptance criteria:
  # - Each starter's widgets stand in the board's order, each a „Zeile“, and
  #   the page's sections in the same order.
  # - Each compared part reads the same, letter for letter, on the
  #   dashboard and on the page, in German at 1200 px; none is missing or
  #   empty.
  # - At 393 px each finding of „Eigene Regeln“ names its line once, in its
  #   own column, on the dashboard as on the page.
  # - The page's way back to its dashboard starts where the page's headings
  #   start, at 393 and at 1200 px, not at the edge of the window.
  # - In a rule's dialog each version is numbered once, by its label: the
  #   list draws no marker and no indent (#910, pick H8.1).
  test "each starter draws its page's sections, in order, as the page draws them", %{
    found: %{"starters" => found, "broken" => broken}
  } do
    assert broken == []

    for starter <- @starters do
      read = found[starter.key]

      assert read["drawn"] ==
               Enum.map(starter.sections, &%{"kind" => &1.kind, "size" => "row"}),
             starter.key

      assert read["ordered"], "#{starter.key}: the page's sections in another order"

      assert read["back"] == [0, 0],
             "#{starter.key}: the way back stands #{inspect(read["back"])}"

      for text <- List.flatten(Enum.map(read["widgets"], & &1["texts"])) do
        assert is_binary(text) and text != "",
               "#{starter.key}: a part is missing: #{inspect(read)}"
      end

      differ = mismatches(starter, read["widgets"], read["page"])

      assert differ == [],
             "#{starter.key}: #{inspect(differ)}: #{inspect({read["widgets"], read["page"]}, printable_limit: :infinity)}"
    end

    %{"lines" => %{"widget" => widget, "page" => page}, "versions" => versions} = found["risk"]

    assert widget != []
    assert Enum.map(widget, & &1["line"]) == Enum.map(page, & &1["line"])
    for %{"line" => line, "seen" => seen} <- widget ++ page, do: assert(seen == [line])

    assert Enum.uniq(versions["markers"]) == ["none"]
    assert versions["indent"] == "0px"
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the comparison,
  # I want a section that reads differently on the page seen caught,
  # so that a comparison that compares nothing cannot pass for one.
  #
  # Acceptance criteria:
  # - With the first part of each page's first section changed in the
  #   browser, the comparison names that part for every starter.
  test "a part that reads differently on the page is named", %{found: %{"starters" => found}} do
    for starter <- @starters do
      %{"widgets" => widgets, "page" => [_first | rest], "changed" => changed} =
        found[starter.key]

      %{kind: kind, parts: [part | _]} = hd(starter.sections)
      assert {kind, part} in mismatches(starter, widgets, [changed | rest]), starter.key
    end
  end

  # The parts that read differently on the dashboard and on the page, each
  # as `{kind, part}`.
  defp mismatches(starter, widgets, page) do
    for {section, widget, mine} <- Enum.zip([starter.sections, widgets, page]),
        {part, drawn, wanted} <- Enum.zip([section.parts, widget["texts"], mine["texts"]]),
        drawn != wanted,
        do: {section.kind, part}
  end
end
