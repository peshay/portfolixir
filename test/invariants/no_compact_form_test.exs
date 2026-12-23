defmodule Portfolixir.Invariants.NoCompactFormTest do
  # One form per tile (ADR-0062's amendment of 2026-12-08, point 3, of
  # 2026-12-10, and of 2026-12-13, point 1; the Sprint 39 plan's row W6;
  # the Sprint 41 plan's row N5). A size decides its content and the width
  # only its arrangement, so a sized tile (S, M, L, XL) draws its one form
  # in every width class; since Sprint 41 a section („Zeile“, „Ganz“) does
  # too, and no kind keeps a second, compact design for a narrow screen.
  #
  # `Widget.frame/1` has no compact slot. This check renders every
  # registered kind in every size it takes, through the registry, so a kind
  # registered later is held with no change here; it reads the kinds'
  # sources for a compact slot handed to the frame and the stylesheet for a
  # rule that styles a compact form. On the same pages it holds that no DOM
  # id stands twice, nor is drawn by two kinds (the S32 closing act: Wealth's
  # „Kennzahlen“ and Risk's drew one id, and the page could not be patched).
  # Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.WorldFixtures
  import PortfolixirWeb.PageHelpers

  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets

  @css_path "priv/static/app.css"
  @sources ["lib/**/*.ex", "lib/**/*.heex", "priv/static/**/*.js"]
  @web "lib/portfolixir_web/**/*.{ex,heex}"

  # The frame's compact form, by its class and by its form's name.
  @compact [".widget__compact", ~s([data-form="compact"]), "[data-form='compact']"]

  # A portfolio with cash, a security bought and a dollar account without
  # a rate, so the kinds draw their figures and their notes, not only
  # their empty states.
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

  # Every kind in every size a layout may take (`full` is none), in the
  # registry's order: the grid sizes and the section („Zeile“).
  defp sized_items do
    for kind <- Widgets.kinds(),
        size <- kind.sizes,
        match?({:ok, _}, Widgets.dimensions(size)),
        do: {kind.key, size}
  end

  # The items one under the other, on as many dashboards as the layout's
  # item and row caps need.
  defp layouts(items) do
    Enum.chunk_while(
      items,
      {[], 1},
      fn {kind, size}, {acc, row} ->
        {:ok, {_w, h}} = Widgets.dimensions(size)
        item = item(kind, size, 1, row)

        if length(acc) < Layout.max_items() and row + h - 1 <= Layout.max_row() do
          {:cont, {[item | acc], row + h}}
        else
          {:cont, Enum.reverse(acc), {[%{item | "row" => 1}], 1 + h}}
        end
      end,
      fn {acc, _row} -> {:cont, Enum.reverse(acc), {[], 1}} end
    )
  end

  defp page(conn, n, layout),
    do: conn |> open("/dashboards/#{dashboard!("Alle #{n}", layout).id}") |> document()

  # The tiles of a page, and of them those that draw a compact form, each
  # named by its kind and size.
  defp sized_tiles(doc), do: Floki.find(doc, "section[data-widget-kind]")

  defp compact_in_sized(doc) do
    for tile <- sized_tiles(doc),
        Floki.find(tile, "[data-form='compact']") != [],
        do:
          "#{hd(Floki.attribute(tile, "data-widget-kind"))} #{hd(Floki.attribute(tile, "data-size"))}"
  end

  # The ids that stand twice on a page, and those two kinds draw, on any of
  # the pages: a dashboard may hold both.
  defp repeated_ids(doc) do
    ids = doc |> Floki.find("[id]") |> Floki.attribute("id")
    Enum.uniq(ids -- Enum.uniq(ids))
  end

  defp ids_of_two_kinds(docs) do
    owners =
      for tile <- Enum.flat_map(docs, &sized_tiles/1),
          kind <- Floki.attribute(tile, "data-widget-kind"),
          id <- Floki.attribute([tile], "id") ++ ids_inside(tile),
          uniq: true,
          do: {id, kind}

    ids = Enum.map(owners, &elem(&1, 0))
    Enum.uniq(ids -- Enum.uniq(ids))
  end

  defp ids_inside({_tag, _attrs, children}),
    do: children |> Floki.find("[id]") |> Floki.attribute("id")

  # User story (the amendment of 2026-12-08, point 3; of 2026-12-13,
  # point 1, Sprint 41 N5):
  # As the operator who reads a dashboard on a phone and on a folding one,
  # I want every tile, a section's too, to draw the one form its size
  # gives,
  # so that a kind carries one design per size, not a second one for
  # narrow screens, and a new kind cannot bring one back.
  # As the operator who composes a dashboard from any kinds,
  # I want every widget's ids to stay its own,
  # so that any two of them draw and update side by side.
  #
  # Acceptance criteria:
  # - Every registered kind in every size it takes (S, M, L, XL and
  #   „Zeile“), on stored dashboards, draws no compact form
  #   (`data-form="compact"`).
  # - The check names how many tiles it read: every one of them drawn,
  #   the sections among them.
  # - No id stands twice on a page, and none is drawn by two kinds on any of
  #   the pages.
  test "every kind in every size draws one form, under ids of its own", %{conn: conn} do
    seed()

    docs =
      sized_items()
      |> layouts()
      |> Enum.with_index(1)
      |> Enum.map(fn {layout, n} -> page(conn, n, layout) end)

    tiles = Enum.flat_map(docs, &sized_tiles/1)
    assert length(tiles) == length(sized_items()), "read #{length(tiles)} tiles"
    assert length(tiles) > 30
    assert Enum.count(tiles, &(Floki.attribute(&1, "data-size") == ["row"])) > 15

    assert Enum.flat_map(docs, &compact_in_sized/1) == []
    assert Enum.map(docs, &repeated_ids/1) == Enum.map(docs, fn _page -> [] end)
    assert ids_of_two_kinds(docs) == []
  end

  # The attack: the checks see an id repeated on a page, one that two kinds
  # draw on two pages, and none in a second widget of the same kind on
  # another page.
  test "the checks name an id that stands twice and one two kinds draw" do
    page = fn kind, ids ->
      inner = Enum.map_join(ids, &~s(<p id="#{&1}"></p>))
      document(~s(<section id="#{hd(ids)}-frame" data-widget-kind="#{kind}">#{inner}</section>))
    end

    twice = page.("movers", ~w(list list row))
    assert repeated_ids(twice) == ["list"]
    assert repeated_ids(page.("movers", ~w(list row))) == []

    assert ids_of_two_kinds([twice, page.("movers", ~w(list))]) == []
    assert ids_of_two_kinds([twice, page.("due", ~w(row other))]) == ["row"]
    assert ids_of_two_kinds([twice, page.("due", ~w(list))]) == ["list-frame", "list"]
  end

  # The attack: the check sees a compact form in a sized tile and in a
  # section.
  test "the check names a tile that draws a compact form" do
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

    assert length(sized_tiles(doc)) == 3
    assert compact_in_sized(doc) == ["movers L", "positions row"]
  end

  # User story (Sprint 41 N5):
  # As the maintainer reading a kind's source,
  # I want no kind to hand the frame a compact slot,
  # so that a section's second design cannot come back through a kind the
  # rendering check holds no data for.
  #
  # Acceptance criteria:
  # - No file of the web layer passes a `:compact` slot (`<:compact`).
  test "no file of the web layer hands the frame a compact slot" do
    files = Path.wildcard(@web)
    assert length(files) > 100

    assert compact_slots(Enum.map(files, &{&1, File.read!(&1)})) == []
  end

  test "the check names a file that hands over a compact slot" do
    sources = [
      {"lib/a.ex", "<Widget.frame>\n  <:compact :if={@item.size == \"row\"}>\n  </:compact>"},
      {"lib/b.ex", "<Widget.frame><:shared></:shared></Widget.frame>"},
      {"lib/c.ex", "<:compact>x</:compact>"}
    ]

    assert compact_slots(sources) == ["lib/a.ex", "lib/c.ex"]
  end

  defp compact_slots(sources),
    do: for({path, source} <- sources, source =~ ~r/<:compact[\s>]/, do: path)

  # User story (the plan's row W6; Sprint 41 N5):
  # As the maintainer reading the stylesheet,
  # I want no rule that styles a compact form, a section's included, and
  # no class of a compact form that nothing draws,
  # so that the stylesheet keeps no second design nothing draws.
  #
  # Acceptance criteria:
  # - No selector names the frame's compact form (`.widget__compact`,
  #   `[data-form="compact"]`); the check reads the stylesheet's rules
  #   (it names how many selectors it read).
  # - Every class in app.css whose name says „compact“ is drawn by a
  #   template or a script.
  test "no rule in app.css selects a compact form" do
    css = File.read!(@css_path)
    assert length(selectors(css)) > 1000

    assert compact_selectors(css) == []
  end

  test "every class in app.css named for a compact form is drawn" do
    assert undrawn(compact_classes(File.read!(@css_path)), sources()) == []
  end

  test "the checks name a rule of a compact form and a class nothing draws" do
    css = """
    .widget__wide { display: grid; }
    .widget__wide, .widget__compact { gap: 8px; }
    .widget--row > .widget__compact h3 { font-size: 13px; }
    @container dashboard (width >= 720px) { .widget--row [data-form="compact"] { display: none; } }
    .stat--compact strong { font-size: 13px; }
    .movers-compact__switch { display: grid; }
    """

    assert compact_selectors(css) == [
             ".widget__compact",
             ".widget--row > .widget__compact h3",
             ~s(.widget--row [data-form="compact"])
           ]

    assert undrawn(compact_classes(css), [~s(<div class="stat--compact">)]) == [
             "movers-compact__switch",
             "widget__compact"
           ]
  end

  # Every selector of the stylesheet, one per entry of a selector list,
  # without comments; and of them those that name the compact form.
  defp selectors(css) do
    css
    |> String.replace(~r{/\*.*?\*/}s, "")
    |> then(&Regex.scan(~r/([^{}@;]+)\{[^{}]*\}/, &1, capture: :all_but_first))
    |> Enum.flat_map(fn [selector] -> split_selectors(selector) end)
  end

  defp compact_selectors(css) do
    css
    |> selectors()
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
