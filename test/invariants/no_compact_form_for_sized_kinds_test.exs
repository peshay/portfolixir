defmodule Portfolixir.Invariants.NoCompactFormForSizedKindsTest do
  # One form per sized tile (ADR-0062's amendment of 2026-12-08, point 3,
  # and of 2026-12-10, point 7; the Sprint 39 plan, D-1's exit criterion
  # 1, row W6). A size decides its content and the width only its
  # arrangement, so a sized tile (S, M, L, XL) draws its one form in every
  # width class and no kind keeps a second, compact design for it. A
  # section („Zeile“) keeps its narrow form until the pass that adds
  # widgets (point 7), so its compact slot stays.
  #
  # `Widget.frame/1` draws a kind's `:compact` slot wherever the kind
  # hands one over; the kinds hand it over for a section only. This check
  # renders every registered kind in every size that decides its content,
  # through the registry, so a kind registered later is held with no
  # change here, and reads the stylesheet for a rule that would style a
  # compact form inside a sized tile. Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets

  @css_path "priv/static/app.css"
  @sources ["lib/**/*.ex", "lib/**/*.heex", "priv/static/**/*.js"]

  # The class of the frame's compact form, and the sizes of a section.
  @compact ".widget__compact"
  @sections ~w(.widget--row .widget--full)

  # A portfolio with cash, a security bought and a dollar account without
  # a rate, so the kinds draw their figures and their notes, not only
  # their empty states (as `dashboard_dom_ids_test.exs` seeds it).
  defp seed do
    today = Clock.today()
    home = base_world(name: "Home", cash_name: "Home Cash", depot_name: "Home Depot")
    deposit!(home, "12000.25", Date.add(today, -400))
    security = create_security!(name: "Alpha Werke")
    put_quotes!(security, [{Date.add(today, -390), "100"}, {today, "112.5"}])
    buy!(home, security, quantity: "40", price: "100", date: Date.add(today, -390))

    dollars =
      add_depot(home.portfolio,
        cash_currency: "USD",
        cash_name: "Dollar Cash",
        depot_name: "Dollar Depot"
      )

    deposit!(%{portfolio: home.portfolio, cash: dollars.cash}, "250", Date.add(today, -10),
      currency: "USD"
    )
  end

  # Every kind in every size that decides its content, in the registry's
  # order.
  defp sized_items do
    for kind <- Widgets.kinds(), size <- kind.sizes, Widgets.family(size), do: {kind.key, size}
  end

  # The items one under the other, on as many dashboards as the layout's
  # item and row caps need.
  defp layouts(items) do
    Enum.chunk_while(
      items,
      {[], 1},
      fn {kind, size}, {acc, row} ->
        {:ok, {_w, h}} = Widgets.dimensions(size)
        item = %{"kind" => kind, "size" => size, "col" => 1, "row" => row}

        if length(acc) < Layout.max_items() and row + h - 1 <= Layout.max_row() do
          {:cont, {[item | acc], row + h}}
        else
          {:cont, Enum.reverse(acc), {[%{item | "row" => 1}], 1 + h}}
        end
      end,
      fn {acc, _row} -> {:cont, Enum.reverse(acc), {[], 1}} end
    )
  end

  defp page(conn, n, layout) do
    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Alle #{n}", "layout" => layout})

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}")
    render_async(view)
    view |> render() |> Floki.parse_document!()
  end

  # The sized tiles of a page, and of them those that draw a compact form,
  # each named by its kind and size.
  defp sized_tiles(doc) do
    for tile <- Floki.find(doc, "section[data-widget-kind]"),
        [size] = Floki.attribute(tile, "data-size"),
        Widgets.family(size),
        do: tile
  end

  defp compact_in_sized(doc) do
    for tile <- sized_tiles(doc),
        Floki.find(tile, "[data-form='compact']") != [],
        do:
          "#{hd(Floki.attribute(tile, "data-widget-kind"))} #{hd(Floki.attribute(tile, "data-size"))}"
  end

  # User story (the amendment of 2026-12-08, point 3):
  # As the operator who reads a dashboard on a phone and on a folding one,
  # I want every sized tile to draw the one form its size gives,
  # so that a kind carries one design per size, not a second one for
  # narrow screens, and a new kind cannot bring one back.
  #
  # Acceptance criteria:
  # - Every registered kind in every size S, M, L and XL it takes, on
  #   stored dashboards, draws no compact form (`data-form="compact"`).
  # - The check names how many tiles it read: every one of them drawn.
  test "no kind draws a compact form in a sized tile", %{conn: conn} do
    seed()

    docs =
      sized_items()
      |> layouts()
      |> Enum.with_index(1)
      |> Enum.map(fn {layout, n} -> page(conn, n, layout) end)

    tiles = Enum.flat_map(docs, &sized_tiles/1)
    assert length(tiles) == length(sized_items()), "read #{length(tiles)} sized tiles"
    assert length(tiles) > 30

    assert Enum.flat_map(docs, &compact_in_sized/1) == []
  end

  # The attack: the check sees a compact form in a sized tile, and leaves
  # a section's alone.
  test "the check names a sized tile that draws a compact form" do
    doc =
      Floki.parse_document!("""
      <section data-widget-kind="movers" data-size="L">
        <div class="widget__wide" data-form="wide"></div>
        <div class="widget__compact" data-form="compact"><p>Höchste</p></div>
      </section>
      <section data-widget-kind="positions" data-size="row">
        <div class="widget__compact" data-form="compact"></div>
      </section>
      <section data-widget-kind="total_value" data-size="S">
        <div class="widget__wide" data-form="wide"></div>
      </section>
      """)

    assert length(sized_tiles(doc)) == 2
    assert compact_in_sized(doc) == ["movers L"]
  end

  # User story (the plan's row W6):
  # As the maintainer reading the stylesheet,
  # I want no rule that styles a compact form inside a sized tile, and no
  # class of a compact form that nothing draws,
  # so that what the stylesheet says of compact forms is what a section
  # draws.
  #
  # Acceptance criteria:
  # - A selector that names the frame's compact form (`.widget__compact`)
  #   is the frame's own rule (the class alone) or names a section
  #   (`.widget--row`, `.widget--full`).
  # - Every class in app.css whose name says „compact“ is drawn by a
  #   template or a script.
  test "no rule in app.css selects a compact form inside a sized tile" do
    css = File.read!(@css_path)

    selectors = compact_selectors(css)
    assert ".widget__compact" in selectors, "the check read no rule of the compact form"

    assert unscoped(selectors) == []
  end

  test "every class in app.css named for a compact form is drawn" do
    classes = compact_classes(File.read!(@css_path))
    assert "widget__compact" in classes, "the check read no class of a compact form"

    assert undrawn(classes, sources()) == []
  end

  test "the checks name a compact rule of a sized kind and a class nothing draws" do
    css = """
    .widget__compact { display: grid; }
    .widget__wide, .widget__compact { gap: 8px; }
    .widget--row > .widget__compact h3 { font-size: 13px; }
    :is(.widget--row, .widget--full) > .widget__compact .widget-row { min-height: 44px; }
    .movers > .widget__compact { container: movers / inline-size; }
    .widget__compact h3 { font-size: 13px; }
    @container dashboard (width >= 720px) { .widget__compact { display: none; } }
    .movers-compact__switch { display: grid; }
    """

    assert unscoped(compact_selectors(css)) == [
             ".movers > .widget__compact",
             ".widget__compact h3"
           ]

    assert undrawn(compact_classes(css), [~s(<div class="widget__compact">)]) == [
             "movers-compact__switch"
           ]
  end

  # Every selector of the stylesheet that names the compact form, one per
  # entry of a selector list, without comments.
  defp compact_selectors(css) do
    css
    |> String.replace(~r{/\*.*?\*/}s, "")
    |> then(&Regex.scan(~r/([^{}@;]+)\{[^{}]*\}/, &1, capture: :all_but_first))
    |> Enum.flat_map(fn [selector] -> split_selectors(selector) end)
    |> Enum.filter(&String.contains?(&1, @compact))
    |> Enum.uniq()
  end

  # A selector list split at its top-level commas (a comma inside `:is()`
  # or `:not()` stays).
  defp split_selectors(selector) do
    selector
    |> String.graphemes()
    |> Enum.reduce({[""], 0}, fn
      ",", {[current | done], 0} -> {["", current | done], 0}
      "(", {[current | done], depth} -> {[current <> "(" | done], depth + 1}
      ")", {[current | done], depth} -> {[current <> ")" | done], depth - 1}
      char, {[current | done], depth} -> {[current <> char | done], depth}
    end)
    |> elem(0)
    |> Enum.map(&(&1 |> String.trim() |> String.replace(~r/\s+/, " ")))
    |> Enum.reject(&(&1 == ""))
    |> Enum.reverse()
  end

  defp unscoped(selectors) do
    Enum.reject(selectors, fn selector ->
      selector == @compact or String.contains?(selector, @sections)
    end)
  end

  defp compact_classes(css) do
    css
    |> String.replace(~r{/\*.*?\*/}s, "")
    |> then(&Regex.scan(~r/\.(-?[A-Za-z_][\w-]*compact[\w-]*)/, &1, capture: :all_but_first))
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp sources, do: @sources |> Enum.flat_map(&Path.wildcard/1) |> Enum.map(&File.read!/1)

  defp undrawn(classes, sources) do
    Enum.reject(classes, fn class ->
      pattern = ~r/(?<![\w-])#{Regex.escape(class)}(?![\w-])/
      Enum.any?(sources, &(&1 =~ pattern))
    end)
  end
end
