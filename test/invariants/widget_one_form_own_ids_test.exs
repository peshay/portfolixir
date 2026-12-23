defmodule Portfolixir.Invariants.WidgetOneFormOwnIdsTest do
  # Two rules of every registered widget kind in every size it takes, drawn
  # through the registry, so a kind registered later is held with no change
  # here:
  #
  # - One form per tile (ADR-0062's amendment of 2026-12-08, point 3, of
  #   2026-12-10, and of 2026-12-13, point 1). A size decides its content and
  #   the width only its arrangement, so a sized tile (S, M, L, XL) and a
  #   section („Zeile“, „Ganz“) draw their one form in every width class, and
  #   no kind keeps a second, compact design for a narrow screen.
  #   `Widget.frame/1` has no compact slot. What no data here draws,
  #   css_unused_rules_test.exs reads from the sources: no template and no
  #   rule of the stylesheet names a compact form.
  # - Ids of its own: no DOM id stands twice on a page, nor is drawn by two
  #   kinds, since a page that draws one id twice cannot be patched (Wealth's
  #   „Kennzahlen“ and Risk's once drew the same).
  #
  # Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      deposit!: 4,
      put_quotes!: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2]

  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets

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

  # User story:
  # As the operator who composes a dashboard from any kinds and reads it on a
  # phone and on a desk,
  # I want every tile, a section's too, to draw the one form its size gives,
  # under ids of its own,
  # so that a kind carries one design per size, and any two of them draw and
  # update side by side.
  #
  # Acceptance criteria:
  # - Every registered kind in every size it takes (S, M, L, XL and
  #   „Zeile“), on stored dashboards, draws no compact form
  #   (`data-form="compact"`).
  # - The check names how many tiles it read: every one of them drawn,
  #   the sections among them.
  # - No id stands twice on a page, and none is drawn by two kinds on any of
  #   the pages.
  # - A size draws its own form: the band of „Kennzahlen“ stands at „Zeile“
  #   only.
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

    band = Enum.filter(tiles, &(Floki.find(&1, ".key-figures") != []))
    assert Enum.flat_map(band, &Floki.attribute(&1, "data-size")) == ["row"]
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
end
