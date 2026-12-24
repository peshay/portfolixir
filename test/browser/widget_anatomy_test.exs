defmodule PortfolixirWeb.Browser.WidgetAnatomyTest do
  # The widget anatomy and the one surface measured in a real browser
  # (Sprint 32 L1; board ux-design-2026-11-25-sprint32/07 ② and 10 D;
  # D-12, D-14; DESIGN.md → "The widget anatomy and the one surface").
  # LiveViewTest applies no CSS, so
  # test/portfolixir_web/live/dashboard_anatomy_test.exs checks the markup
  # the anatomy's components draw and this test measures what the browser
  # draws of it, through `widget_anatomy.js` with Playwright, on a
  # dashboard holding every kind in every grid size it takes, filled by the
  # review seed (priv/demo/finding_surfaces_seed.exs).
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

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]

  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.BrowserWalk
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 600_000

  @script Path.expand("widget_anatomy.js", __DIR__)

  setup %{sandbox_owner: owner} do
    # The seed and the walk hold the shared connection for longer than the
    # sandbox's two-minute ownership timeout.
    BrowserWalk.hold_sandbox!(owner, 900_000)
    base_url = BrowserWalk.serve!()
    ReviewSeedBoard.load_seed!()
    %{base_url: base_url, dashboards: every_kind!()}
  end

  # User story (board 07 ②, 1, 2 and 6; board 10 D):
  # As the operator reading a dashboard on the desk, a tablet or a phone,
  # I want every widget built the same way — its head on one line, its
  # figures never cut, a warning as one line instead of a box — on one
  # surface with hairlines between the widgets,
  # so that the dashboard reads as one calm page, not as eleven designs.
  #
  # Acceptance criteria:
  # - At 1200, 834 and 393 px, in Inter and in DejaVu Sans, every kind in
  #   every grid size it takes: at 1200 px the title one line and its ⓘ,
  #   the period mark, the widget's switch and ⋯ on the title's line; at
  #   834 px (the grid since 2026-12-02, narrower than the desk's) and 393
  #   px (the compact forms) the title never cut, and nowhere a word of a
  #   title broken across two lines; no
  #   headline or row figure cut sideways; no boxed data note in a widget.
  # - At 1200 px each headline figure at the size its kind has at that size
  #   (`HEADLINES` in the script: 28 or 24 px at S, 34 px over a picture or
  #   companions), so the figures of a row read alike.
  # - The S32 closing act (PR 2's design critic): no figure cell of a
  #   table (`td.num`, a figure in a cell) cut sideways either; no card
  #   inside a widget (a shadow, a colour strip, a frame filled or
  #   rounded), and a `.stat` figure the tabs share set in the anatomy's
  #   sizes; at 393 px the footer whole or wrapped, never cut;
  #   no chart's SVG in a widget draws text under 12 CSS px (the cycle
  #   chart of „Bitcoin-Zyklus“ XL once did; since Sprint 38 every SVG
  #   is measured); no table's head cell cut (the coverage pass: „BENCH…“).
  # - The S32 closing act's UAT, at 393 px: a warning line's
  #   sentence at the line's whole width, not wrapped beside its link
  #   (finding 3); no text under 12 px in a widget, a chart's text drawn
  #   to its CSS pixels (finding 4); no table running past its widget
  #   unless a box scrolls it (finding 6); at 393 px every widget the
  #   full width, an S too (the owner's word of 2026-12-02).
  # - Sprint 32 L2 and L3: at 1200 and 834 px no title cut either (each kind's
  #   title fits its smallest tile), and no tile cuts a row of its body
  #   or its footer: a fixed tile shows what fits.
  # - „Datenqualität“'s catalogue count, "(im Katalog 27)", on one line at
  #   every width.
  # - The grid one frame of 1 px with a 16 px corner; no widget with a card
  #   border, a corner of its own or a shadow but the hairline round it; at
  #   1200 px neighbours 1 px apart; a widget's content 16 px from the
  #   hairline above and below it, 18 px at its sides.
  # - A headline figure at the size its kind asks for: 28, 34 or 24 px, on
  #   the phone 28, 30 or 22 px. The bar under comparable figures drawn at
  #   every width, on the phone too (the owner's word of 2026-11-25), its fill
  #   as wide as its share.
  # - In the edit mode at 1200 and 834 px every widget's outline dashed and its
  #   handle, × and size switch inside its cell.
  test "every widget in every size keeps the anatomy on one surface", %{
    base_url: base_url,
    dashboards: dashboards
  } do
    # The kinds in their sizes outgrew one layout's 40 items (Sprint 32
    # W1): each dashboard is walked, and together they hold every one.
    results =
      for dashboard <- dashboards do
        result = run!(base_url, dashboard, "walk")
        assert result["ok"] == true, result["error"] || inspect(result)
        result
      end

    count = length(grid_items()) + 1

    for width <- ~w(1200 393) do
      drawn = fn what -> results |> Enum.map(& &1["measured"][width][what]) |> Enum.sum() end

      assert drawn.("widgets") == count
      assert drawn.("bars") > 20 and drawn.("headlines") > 20
    end
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the walk,
  # I want each break it guards drawn on the page and seen caught,
  # so that a check that measures nothing cannot pass for one.
  #
  # Acceptance criteria:
  # - At 1200 px a title drawn over several lines: named as wrapping; a
  #   period mark set on a line of its own: the head named as wrapping.
  # - At 393 px a title cut: named as cut; at 1200 px a title too long
  #   for its tile: named as wrapping (it wraps between its words since
  #   2026-12-02, never cut).
  # - At 1200 px a list's body cut through a row: the tile named as
  #   cutting a row (Sprint 32 L3).
  # - A row's figure drawn wider than its box: named as clipped.
  # - A boxed data note in a widget: named as a warning box.
  # - A card border on a widget: named.
  # - The S32 closing act: a figure cell cut by its fixed column, in
  #   Inter and in DejaVu Sans: named as clipped; a card with a shadow
  #   inside a widget: named, and its 31 px figure named as off the
  #   anatomy's sizes; at 393 px a footer cut with an ellipsis: named; a
  #   widget's chart label drawn at 9 CSS px: named; a table's head cell
  #   cut with an ellipsis: named.
  # - At 393 px a warning wrapped in a 60 px column, an 11 px line, a
  #   table wider than its widget, a fit table that scrolls and an S at
  #   half the width: each
  #   named (the S32 closing act's UAT).
  # - A headline at 31 px: named as off its kind's size.
  # - A catalogue count free to break, at 1200 px in both fonts: named.
  # - A 12 px gap in the wide grid: named as not the hairline.
  # - The handle drawn above its cell in the edit mode: named.
  # - A widget without its hairline, one with 8 px inside, a headline figure
  #   at 31 px, a hidden bar and a bar whose fill is hidden: each named.
  test "the walk names a wrapped head, a cut figure, a warning box, a card border, a gap and a handle outside its cell",
       %{base_url: base_url, dashboards: [dashboard | _more]} do
    result = run!(base_url, dashboard, "attack")
    assert result["ok"] == true, result["error"] || inspect(result)

    wide = result["measured"]["1200"]["caught"]
    narrow = result["measured"]["393"]["caught"]

    assert Enum.any?(wide, &(&1 =~ "title wraps")), inspect(wide)
    assert Enum.any?(wide, &(&1 =~ "head wraps: widget-period")), inspect(wide)
    assert Enum.any?(narrow, &(&1 =~ "title is cut")), inspect(narrow)

    for caught <- [wide, narrow] do
      assert Enum.any?(caught, &(&1 =~ "clips a figure")), inspect(caught)
      assert Enum.any?(caught, &(&1 =~ "carries a warning box")), inspect(caught)
      assert Enum.any?(caught, &(&1 =~ "draws a card border")), inspect(caught)
      assert Enum.any?(caught, &(&1 =~ "carries a card: stat with a shadow")), inspect(caught)

      assert Enum.any?(caught, &(&1 =~ "off the anatomy's sizes: +1,0 % at 31 px")),
             inspect(caught)

      assert Enum.any?(caught, &(&1 =~ "chart text under 12 px: Top-Band 4.500 USD at 9.0 px")),
             inspect(caught)

      assert Enum.any?(caught, &(&1 =~ "cuts a table head: Benchmark und noch mehr")),
             inspect(caught)

      for broken <- [
            "draws no hairline",
            "'s content stands 8px 8px 8px 8px from its edge",
            "sets its s figure at 31 px",
            "hides the bar under a figure",
            "hides the bar under a figure: Balken ohne Füllung"
          ] do
        assert Enum.any?(caught, &(&1 =~ broken)), broken <> ": " <> inspect(caught)
      end

      for font <- ["Inter", "DejaVu Sans"] do
        assert Enum.any?(caught, &(&1 =~ font <> ": " and &1 =~ "clips a figure: Zelle")),
               inspect(caught)
      end
    end

    assert Enum.any?(narrow, &(&1 =~ "footer is cut: Ansicht Alles")), inspect(narrow)

    for caught <- [
          "wraps its warning in a narrow column: Nicht in der Summe",
          "draws text under 12 px: Elf Pixel at 11.0 px",
          "table runs past the widget: Breite Tabelle",
          "table runs past the widget: risk-fit-table scrolls by",
          "is not the full width"
        ] do
      assert Enum.any?(narrow, &(&1 =~ caught)), caught <> ": " <> inspect(narrow)
    end

    assert Enum.any?(wide, &(&1 =~ "sets its headline at 31 px, not")), inspect(wide)
    assert Enum.any?(wide, &(&1 =~ "not the hairline")), inspect(wide)

    for font <- ["Inter", "DejaVu Sans"] do
      assert Enum.any?(wide, &(&1 =~ font <> ": data_quality L breaks a count")), inspect(wide)
    end

    # A title too long for its tile wraps between its words since
    # 2026-12-02 (never cut, never inside a word): at 1200 px it is named
    # as wrapping, beside the first widget's.
    wrapped =
      for line <- wide,
          [_, name] <- [Regex.run(~r/: (.+)'s title wraps/, line)],
          uniq: true,
          do: name

    assert length(wrapped) >= 2, inspect(wide)
    assert Enum.any?(wide, &(&1 =~ "tile cuts a row")), inspect(wide)
    assert Enum.any?(wide, &(&1 =~ "handle stands outside its cell")), inspect(wide)
  end

  defp run!(base_url, dashboard, mode),
    do: BrowserWalk.run!(@script, %{base_url: base_url, id: dashboard.id, mode: mode})

  # Every kind in every grid size it takes, one under the other in the
  # registry's order (board 07's contact sheets).
  defp grid_items do
    Widgets.kinds()
    |> Enum.flat_map(fn kind ->
      for size <- kind.sizes, match?({:ok, _}, Widgets.dimensions(size)), do: {kind.key, size}
    end)
  end

  # And „Tops und Flops“ at L pinned to 1W, as „Rücksetzer“ holds it: the
  # longest head — a pinned mark that reads another window, and the
  # switch (Sprint 32 L2).
  # Split at the layout's item cap (Sprint 32 W1: the section widgets took
  # the list past 40), the pinned „Tops und Flops“ on the first, each
  # dashboard's items one under the other.
  defp every_kind! do
    pinned = {"movers", "L", %{"period" => "1w"}}

    [pinned | Enum.map(grid_items(), fn {kind, size} -> {kind, size, %{}} end)]
    |> Enum.chunk_every(Layout.max_items())
    |> Enum.with_index(1)
    |> Enum.map(fn {items, n} ->
      {layout, _row} =
        Enum.map_reduce(items, 1, fn {kind, size, settings}, row ->
          {:ok, {_w, h}} = Widgets.dimensions(size)
          {item(kind, size, 1, row, settings), row + h}
        end)

      dashboard!("Anatomie #{n}", layout)
    end)
  end
end
