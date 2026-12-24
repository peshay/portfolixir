defmodule PortfolixirWeb.Browser.ChartLanguageTest do
  # The chart language measured in a real browser (ADR-0062's amendment of
  # 2026-12-08, point 1; board 02 A of
  # `design-language/mockups/ux-design-2026-12-08-sprint38/`; Sprint 38 K1
  # and the plan's D-1). LiveViewTest applies no CSS, so the plots are
  # measured here: the test boots the endpoint on a free loopback port,
  # seeds the review seed (priv/demo/finding_surfaces_seed.exs), stores a
  # fresh copy of every starter dashboard and the gallery's dashboards
  # (every kind in every grid size it takes, from the registry), and drives
  # Chromium through `chart_language.js` with Playwright.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import ExUnit.CaptureIO
  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Repo
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Components.SecurityChart

  @moduletag :browser
  @moduletag timeout: 900_000

  @script Path.expand("chart_language.js", __DIR__)
  @seed "priv/demo/finding_surfaces_seed.exs"

  # The tiles whose plots a later story of Sprint 38 rebuilds on the
  # language, measured and not yet failed (the walk's `pending`: a kind,
  # or a kind and its size). Each story takes its tiles off as it rebuilds
  # them; the sprint ends with the list empty (the plan's D-1, exit
  # criterion 1).
  @pending []

  setup %{sandbox_owner: owner} do
    # The seed and the walk hold the shared connection for longer than the
    # sandbox's two-minute ownership timeout: a fresh owner with room for
    # both replaces the case's.
    Portfolixir.DataCase.stop_sandbox(owner)
    long_owner = Sandbox.start_owner!(Repo, shared: true, ownership_timeout: 1_800_000)
    on_exit(fn -> Portfolixir.DataCase.stop_sandbox(long_owner) end)

    server =
      PortfolixirWeb.TestListener.start!(
        {Bandit,
         plug: PortfolixirWeb.Endpoint,
         scheme: :http,
         ip: {127, 0, 0, 1},
         port: 0,
         startup_log: false}
      )

    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    seed!()

    starters =
      for template <- Templates.starters() do
        {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), template.key, %{})
        dashboard.id
      end

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", ids: starters ++ every_kind!()}
  end

  # User story (board 02 A; the plan's D-1, exit criteria 1 and 3):
  # As the operator who reads a dashboard's tiles as one product,
  # I want every plot drawn in one language — its type the interface's at
  # 12 px or more, beside the plot and never across a line, the plot
  # filling its slot, no opaque block and one weight for a course,
  # so that no tile draws a chart of its own idiom.
  #
  # Acceptance criteria:
  # - On every starter dashboard and the gallery's dashboards (every kind
  #   in every grid size), light and dark, at 1200, 834, 760, 700, 360
  #   and 393 px, in Inter and in DejaVu Sans: every plot's text at 12 px or
  #   more, in the interface's type, inside its plot and across no rule;
  #   every plot at least 95 % of its slot's height; no filled shape over a
  #   twentieth of a plot at an opacity of 0.5 or more; one stroke width
  #   for a course.
  # - Off the grid (700 and 393 px, a dashboard under 720 px), the plot of
  #   an L or an XL is 56 % of its tile's width high, 160 to 280 px
  #   (ADR-0062's amendment of 2026-12-10, point 2; Sprint 39 W2), and
  #   the rule measured a plot at each of the two widths. In a tile under
  #   440 px nothing stands beside a plot and the plot stands inside its
  #   tile (point 4).
  # - The page sections' charts on „Bestände“ and „Snapshots“
  #   („Wertentwicklung“'s return chart, the snapshot comparison; Sprint 39
  #   A1, #1594) are measured at every window, by the same rules: their
  #   type the interface's at 12 px, their values and dates beside the
  #   plot, never on it, and no text over another.
  # - In those sections' charts, two neighbouring values of the gutter
  #   keep a gap of at least half a line (7.5 px at 12 px type), so their
  #   centres stand one and a half lines apart, and the rule measured both
  #   sections' values at 360 and 393 px (the closing act's design critic:
  #   at 360 px they overlapped by 0.7 px, at 393 px 2 px apart).
  # - The day's mark, which the cycle's legend names, stands at 3:1 or more
  #   against its ground, and so does its swatch; a box's name is set in
  #   proportional figures.
  # - `@pending` is the build's own and empty at the sprint's end.
  test "every plot on the starter dashboards and the gallery speaks the chart language", %{
    base_url: base_url,
    ids: ids
  } do
    result = run!(%{base_url: base_url, ids: ids, mode: "walk", pending: @pending})
    assert result["ok"] == true, result["error"] || inspect(result)

    measured = Map.delete(result["measured"], "failures")
    plots = measured |> Enum.map(fn {_key, m} -> m["plots"] end) |> Enum.sum()
    off_grid = measured |> Enum.map(fn {_key, m} -> m["off_grid"] end) |> Enum.sum()

    assert plots > 0, "the walk measured no plot"
    assert off_grid > 0, "the walk measured #{plots} plots, none off the grid"

    # The height rule off the grid measured a plot at each narrow width
    # (Sprint 39 W2): a rule that finds no L or XL there checks nothing.
    for width <- ["393", "700"] do
      at_width =
        measured
        |> Enum.filter(fn {key, _m} -> String.split(key, " ") |> Enum.at(2) == width end)
        |> Enum.map(fn {_key, m} -> m["off_grid"] end)
        |> Enum.sum()

      assert at_width > 0,
             "the height rule off the grid measured no plot at #{width} px " <>
               "(#{plots} plots in all, #{off_grid} off the grid)"
    end

    # The day's mark and the boxes' names, in both themes: the cycle's plot
    # draws them.
    for theme <- ~w(light dark), what <- ~w(today notes) do
      found = for {key, m} <- measured, key =~ " #{theme} ", do: m[what]
      assert Enum.sum(found) > 0, "the walk measured no #{what} in the #{theme} theme"
    end

    # Both page sections' charts at every window (Sprint 39 A1): a walk
    # that finds neither checks nothing of them.
    values = measured |> Enum.map(fn {_key, m} -> m["values"] end) |> Enum.sum()
    assert values > 0, "the walk measured no axis value against its plot"

    for width <- ~w(1200 834 760 700 360 393) do
      kinds =
        measured
        |> Enum.filter(fn {key, _m} -> String.split(key, " ") |> Enum.at(2) == width end)
        |> Enum.flat_map(fn {_key, m} -> m["sections"] end)

      for kind <- ~w(performance snapshot_comparison) do
        assert kind in kinds,
               "the walk measured no chart of the section #{kind} at #{width} px " <>
                 "(#{length(kinds)} section charts there; #{values} axis values in all)"
      end
    end

    # The gutter's gap rule measured both sections' values on a phone (the
    # closing act): a rule that finds no value there checks nothing.
    for width <- ~w(360 393), kind <- ~w(performance snapshot_comparison) do
      gutter_values =
        measured
        |> Enum.filter(fn {key, _m} -> String.split(key, " ") |> Enum.at(2) == width end)
        |> Enum.map(fn {_key, m} -> Map.get(m["gutters"], kind, 0) end)
        |> Enum.sum()

      assert gutter_values > 1,
             "the gap rule measured #{gutter_values} gutter values of the section " <>
               "#{kind} at #{width} px, no two neighbours"
    end
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the walk,
  # I want each break it guards drawn on a plot and seen caught,
  # so that a check that measures nothing cannot pass for one.
  #
  # Acceptance criteria:
  # - On the plot the component draws: a value's type at 10 px, a value in
  #   monospace, a date moved across a hairline, the plot at half its
  #   slot's height, an opaque block over it, a course at 3 px beside
  #   one at 2 px and the last value's dot past the plot's edge: each
  #   named, in Inter and in DejaVu Sans.
  # - A legend under a plot's own slot that leaves the body is named (the
  #   closing act: the cycle's legend fell below a short body).
  # - A plot in a „Zeile“ item is measured too: an opaque block in one is
  #   named (the closing act; the allocation's ring went unmeasured).
  # - Off the grid at 393 px, a plot drawn into an L tile at 120 px, not
  #   56 % of its tile's width, is named, and so is a legend beside it in
  #   a tile under 440 px (Sprint 39 W2).
  # - A page section's chart in a „Zeile“ item, its axis in the gutter: a
  #   value moved onto the plot, a value laid over another and one in
  #   monospace are named (Sprint 39 A1), and so is a value 2 px under
  #   its neighbour (the closing act).
  test "the walk names small type, a foreign face, a label across a rule, a short plot, a block, a second weight and a plot off its height off the grid",
       %{base_url: base_url, ids: [first | _more]} do
    result =
      run!(%{
        base_url: base_url,
        ids: [first],
        mode: "attack",
        attack_html: attack_html(),
        attack_section_html: attack_section_html()
      })

    assert result["ok"] == true, result["error"] || inspect(result)

    faults =
      result["measured"]
      |> Map.delete("failures")
      |> Enum.flat_map(fn {_key, measured} -> measured["faults"] end)

    for named <- [
          "type under 12 px",
          "type not in the interface's type",
          "type across a rule",
          "plot fills 50 % of its slot",
          "an opaque block: attack-block",
          "a course drawn at 3.0 px beside another weight",
          ~r/the day's mark at 1\.\d+:1, under 3:1/,
          "a box's name in tabular-nums: Top - Band",
          "the last value's dot leaves its plot",
          "its legend leaves its body: attack-legend",
          "row: an opaque block: attack-row-block",
          "plot 120 px high off the grid",
          "stands beside its plot in a tile of 359 px: attack-beside",
          "row: a value on the plot",
          "row: type over type",
          ~r/row: type not in the interface's type: [^:]+ in monospace/,
          ~r/row: a gap of [12]\.\d px between gutter values, under half a line \(7\.5 px\)/
        ] do
      assert Enum.any?(faults, &(&1 =~ named)), inspect(named) <> ": " <> inspect(faults)
    end
  end

  # The component's own markup, as a tile would draw it: a year of a
  # synthetic course with a span, in German.
  defp attack_html do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    points =
      for day <- 0..364 do
        value = Decimal.add(Decimal.new(80_000), Decimal.new(rem(day * 37, 900) + day * 20))
        %{date: Date.add(~D[2025-12-04], day), value: value}
      end

    assigns = %{points: points}

    rendered_to_string(~H"""
    <ChartPlot.course
      id="attack-plot"
      label="Synthetischer Verlauf"
      points={@points}
      unit={{:money, "EUR"}}
      spans={[%{from: ~D[2026-06-01], to: ~D[2026-07-15]}]}
    />
    """)
  end

  # A page section's chart as the section draws it (Sprint 39 A1): the
  # shared chart with its axis in the gutter, a year of a synthetic return
  # in percent with its zero line.
  defp attack_section_html do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    quotes =
      for day <- 0..364 do
        %{date: Date.add(~D[2025-12-04], day), close: Decimal.new(rem(day * 37, 900) - 300)}
      end

    assigns = %{quotes: quotes}

    rendered_to_string(~H"""
    <SecurityChart.chart
      quotes={@quotes}
      value_mode={:percent_values}
      zero_line?={true}
      show_transactions?={false}
      axis={:gutter}
      aria_label="Synthetische Rendite"
    />
    """)
  end

  defp run!(args) do
    {output, status} =
      System.cmd("node", [@script, Jason.encode!(args)], stderr_to_stdout: true)

    assert status == 0, "the browser run failed:\n" <> output

    output
    |> String.split("\n", trim: true)
    |> List.last()
    |> Jason.decode!()
  end

  # Every kind in every grid size it takes, one under the other, split at
  # the layout's item cap (as widget_anatomy_test.exs stores them).
  defp every_kind! do
    Widgets.kinds()
    |> Enum.flat_map(fn kind ->
      for size <- kind.sizes, match?({:ok, _}, Widgets.dimensions(size)), do: {kind.key, size}
    end)
    |> Enum.chunk_every(Layout.max_items())
    |> Enum.with_index(1)
    |> Enum.map(fn {items, n} ->
      {layout, _row} =
        Enum.map_reduce(items, 1, fn {kind, size}, row ->
          {:ok, {_w, h}} = Widgets.dimensions(size)

          {%{"kind" => kind, "size" => size, "col" => 1, "row" => row, "settings" => %{}},
           row + h}
        end)

      {:ok, dashboard} =
        Dashboards.create_dashboard(Actor.owner_ui(), %{
          "name" => "Galerie #{n}",
          "layout" => layout
        })

      dashboard.id
    end)
  end

  defp seed! do
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      capture_io(fn -> Code.eval_file(@seed) end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end
  end
end
