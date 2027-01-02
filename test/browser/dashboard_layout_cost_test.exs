defmodule PortfolixirWeb.Browser.DashboardLayoutCostTest do
  # What it costs to lay a dashboard out in a window of another width
  # (Sprint 46 W6), measured by `dashboard_layout_cost.js`: a folding phone
  # unfolded, turned, or its menu opened lays every widget out again. Before
  # Sprint 46 „Tops und Flops“ at M alone made that take seconds: a tile is a
  # subgrid over rows its content sizes, and a grid inside a grid inside it
  # multiplied the browser's passes.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_layout_cost.js", __DIR__)

  # Milliseconds of layout for the walk's four steps on one dashboard.
  @bound 800

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()

    pages =
      for {layout, nth} <- Enum.with_index(layouts(), 1) do
        %{id: id} = dashboard!("Every kind #{nth}", layout)
        %{path: "/dashboards/#{id}", widgets: length(layout)}
      end

    args = %{base_url: base_url, locales: locales(), bound: @bound, pages: pages}
    %{found: run!(@script, args), pages: pages}
  end

  # User story (the owner's unfolded phone is 951 px wide; Sprint 46 W6):
  # As the operator who unfolds the phone, or opens the menu beside a
  # dashboard,
  # I want the widgets in their new places at once,
  # so that the page does not stand still for seconds.
  #
  # Acceptance criteria:
  # - Every kind at M, at L and as „Zeile“, on dashboards as full as one may be,
  #   an M beside an L where the grid puts it: each taken from 1200 px to 951 px
  #   and back and to 834 px and back spends at most #{@bound} ms in layout over
  #   the four steps.
  # - The bound holds on a busy machine. What is counted is the processor time
  #   the page's thread spent in layout, so waiting for a processor is not in
  #   it. What a busy machine still adds, a shared cache and a lower clock, is a
  #   factor of two at most, and a page takes 190 to 400 ms on a quiet one. The
  #   fault took 1,550 to 3,080 ms there, so it is over the bound anywhere.
  test "a dashboard in a window of another width is laid out at once", context do
    %{found: found, pages: pages} = context
    assert found["ok"] == true, found["error"] || inspect(found)
    assert length(found["pages"]) == length(pages)

    assert Enum.map(found["pages"], & &1["widgets"]) == Enum.map(pages, & &1.widgets)

    over = Enum.filter(found["pages"], &(&1["cost"] > @bound))
    if over != [], do: flunk(report(over))
  end

  defp report(over) do
    """
    Over #{@bound} ms of layout, by the steps of the walk:
    #{Enum.map_join(over, "\n", &"  #{&1["path"]}: #{&1["cost"]} ms (#{Enum.join(&1["steps"], ", ")})")}
    Without one of these the first is less by:
    #{Enum.map_join(hd(over)["dearest"], "\n", &"  #{&1["spares"]} ms, #{&1["id"]}")}
    The usual cause is a list that wraps into columns, or a grid, inside a tile's
    rows while its content sizes them (DESIGN.md → What a tile costs to lay out).
    """
  end

  # User story (the story workflow's "a walk attacks itself"):
  # As the maintainer who trusts this walk,
  # I want „Tops und Flops“ laid out as it was before Sprint 46 to cost its page
  # twice the time and more,
  # so that a walk that measures nothing cannot pass for one.
  test "a list that wraps in a grid of a tile's rows costs its page", %{found: found} do
    assert [_page | _rest] = attacks = found["attacks"]
    assert Enum.any?(attacks, &(&1["cost"] > 2 * &1["was"])), inspect(attacks)
  end

  # Every registered kind at M, at L and as „Zeile“, dealt out to as many
  # dashboards as a layout's cap on widgets asks for.
  defp layouts do
    tiles =
      for size <- ~w(L M row), kind <- Widgets.kinds(), size in kind.sizes, do: {kind.key, size}

    pages = ceil(length(tiles) / Layout.max_items())

    for page <- 0..(pages - 1) do
      tiles |> Enum.drop(page) |> Enum.take_every(pages) |> Enum.reduce([], &place/2)
    end
  end

  # A „Zeile“ under all there is, another widget where the grid puts one that is
  # added: the first place it fits.
  defp place({kind, "row"}, layout), do: layout ++ [item(kind, "row", 1, under(layout))]

  defp place({kind, size}, layout) do
    {:ok, %{"col" => col, "row" => row}} = Layout.first_free(layout, size)
    layout ++ [item(kind, size, col, row)]
  end

  defp under(layout), do: layout |> Enum.map(&(&1["row"] + height(&1["size"]))) |> Enum.max()

  defp height("row"), do: 1

  defp height(size) do
    {:ok, {_width, height}} = Widgets.dimensions(size)
    height
  end
end
