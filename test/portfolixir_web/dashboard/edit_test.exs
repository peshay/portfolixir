defmodule PortfolixirWeb.Dashboard.EditTest do
  # The steps of the dashboard's edit mode, without a page
  # (`PortfolixirWeb.Dashboard.Edit`; ADR-0062 §7 and its amendment of
  # 2026-11-25, point 1): the layout a step leaves, the widgets it moved, the
  # sentence that says it and the widget it is said at. How widgets make room
  # and gaps close is test/portfolixir/dashboards/arrange_test.exs; the page
  # around the steps, its notes, focus and save, is
  # test/portfolixir_web/live/dashboard_edit_test.exs.
  use ExUnit.Case, async: true

  import Portfolixir.DashboardFixtures, only: [item: 4, item: 5]

  alias Portfolixir.Dashboards.Dashboard
  alias PortfolixirWeb.Dashboard.Edit

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  # A layout as the rows write it: a widget is `{kind, size, column, row}`,
  # and no kind stands in it twice, so its kind names it.
  defp dashboard(places, attrs \\ []),
    do:
      struct!(
        %Dashboard{id: 1, name: "Alpha", layout: Enum.map(places, &apply_item/1)},
        attrs
      )

  defp apply_item({kind, size, col, row}), do: item(kind, size, col, row)

  # The second of three in the menu.
  @menu {2, 3}

  defp edit(places), do: places |> dashboard() |> Edit.start(@menu)

  defp places(%Edit{layout: layout}),
    do: Enum.map(layout, &{&1["kind"], &1["size"], &1["col"], &1["row"]})

  defp key(edit, kind) do
    index = Enum.find_index(edit.layout, &(&1["kind"] == kind))
    index && Edit.key_at(edit, index)
  end

  defp kind(_edit, nil), do: nil

  defp kind(edit, key),
    do: Enum.at(edit.layout, Enum.find_index(edit.keys, &(&1 == key)))["kind"]

  defp step(edit, {:move, kind, direction}), do: Edit.move(edit, key(edit, kind), direction)
  defp step(edit, {:place, kind, col, row}), do: Edit.place(edit, key(edit, kind), col, row)
  defp step(edit, {:resize, kind, size}), do: Edit.resize(edit, key(edit, kind), size)

  defp step(edit, {:resize, kind, size, order}),
    do: Edit.resize(edit, key(edit, kind), size, order)

  defp step(edit, {:add, kind, size}), do: Edit.add(edit, kind, size)
  defp step(edit, {:remove, kind}), do: Edit.remove(edit, key(edit, kind))

  defp step(edit, {:reorder, kind, direction}),
    do: Edit.reorder(edit, key(edit, kind), direction)

  # What a taken step answers: the places after it, the widgets it moved
  # beside its own, its sentence and the widget that says it.
  defp taken(places, step) do
    {:ok, next, say, at} = places |> edit() |> step(step)

    {places(next), next.moved |> Enum.map(&kind(next, &1)) |> Enum.sort(), say, kind(next, at)}
  end

  # The rows whose answer is not the one written, by their name.
  defp wrong(rows, answer) do
    for {name, places, step, expected} <- rows,
        actual = answer.(places, step),
        actual != expected,
        do: {name, actual}
  end

  # „Wertentwicklung“ and „Tops und Flops“ beside each other, „Dips im
  # Vergleich“ under the first.
  @three [{"performance", "L", 1, 1}, {"movers", "L", 7, 1}, {"dips", "L", 1, 5}]

  # User story:
  # As the operator arranging a dashboard by keyboard, pointer or size
  # switch,
  # I want each step to take the place or the size I gave it, the others to
  # make room, and a sentence that says what happened,
  # so that I never delete a widget to make room and can follow the edit
  # without seeing the grid.
  #
  # Acceptance criteria:
  # - A move goes one column or row, a drop where it was let go, a size
  #   changes the widget at its place; the sentence names the widget, its
  #   place and how many made room, and stands at the widget; those that
  #   moved are marked, the widget itself never.
  # - A size says its column and row for a screen reader only.
  # - A widget removed closes its gap; the sentence stands at the next in
  #   reading order, at the one before it where it was the last, and nowhere
  #   where none is left.
  test "a step's layout, the widgets that made room and its sentence" do
    rows = [
      {"right", @three, {:move, "dips", :right},
       {[{"performance", "L", 1, 1}, {"movers", "L", 7, 1}, {"dips", "L", 2, 5}], [],
        "Dips im Vergleich nach rechts verschoben, Spalte 2, Zeile 5", "dips"}},
      {"left", [{"performance", "L", 1, 1}, {"dips", "L", 2, 5}], {:move, "dips", :left},
       {[{"performance", "L", 1, 1}, {"dips", "L", 1, 5}], [],
        "Dips im Vergleich nach links verschoben, Spalte 1, Zeile 5", "dips"}},
      {"down, onto another", @three, {:move, "performance", :down},
       {[{"performance", "L", 1, 2}, {"movers", "L", 7, 1}, {"dips", "L", 7, 5}], ["dips"],
        "Wertentwicklung nach unten verschoben, Spalte 1, Zeile 2 · 1 Widget ist nachgerückt",
        "performance"}},
      {"up", [{"performance", "L", 1, 2}, {"movers", "L", 7, 1}, {"dips", "L", 7, 5}],
       {:move, "performance", :up},
       {[{"performance", "L", 1, 1}, {"movers", "L", 7, 1}, {"dips", "L", 7, 5}], [],
        "Wertentwicklung nach oben verschoben, Spalte 1, Zeile 1", "performance"}},
      {"a drop on a free place", @three, {:place, "movers", 7, 9},
       {[{"performance", "L", 1, 1}, {"movers", "L", 7, 9}, {"dips", "L", 1, 5}], [],
        "Tops und Flops an Spalte 7, Zeile 9 gesetzt", "movers"}},
      {"a drop onto another", @three, {:place, "movers", 1, 5},
       {[{"performance", "L", 1, 1}, {"movers", "L", 1, 5}, {"dips", "L", 7, 1}], ["dips"],
        "Tops und Flops an Spalte 1, Zeile 5 gesetzt · 1 Widget ist nachgerückt", "movers"}},
      {"a smaller size, another floats up",
       [{"performance", "L", 1, 1}, {"movers", "L", 7, 1}, {"dips", "L", 7, 5}],
       {:resize, "movers", "S"},
       {[{"performance", "L", 1, 1}, {"movers", "S", 7, 1}, {"dips", "L", 7, 3}], ["dips"],
        [
          "Tops und Flops ist jetzt S",
          {:hidden, " · Spalte 7, Zeile 1"},
          " · 1 Widget ist nachgerückt"
        ], "movers"}},
      {"a larger size over two others", @three, {:resize, "performance", "XL"},
       {[{"performance", "XL", 1, 1}, {"movers", "L", 1, 5}, {"dips", "L", 7, 5}],
        ["dips", "movers"],
        [
          "Wertentwicklung ist jetzt XL",
          {:hidden, " · Spalte 1, Zeile 1"},
          " · 2 Widgets sind nachgerückt"
        ], "performance"}},
      {"a removal, the gap closes", @three, {:remove, "performance"},
       {[{"movers", "L", 7, 1}, {"dips", "L", 1, 1}], ["dips"],
        "Wertentwicklung entfernt · 1 Widget ist nachgerückt", "movers"}},
      {"the last in reading order removed", @three, {:remove, "dips"},
       {[{"performance", "L", 1, 1}, {"movers", "L", 7, 1}], [], "Dips im Vergleich entfernt",
        "movers"}},
      {"the only one removed", [{"performance", "L", 1, 1}], {:remove, "performance"},
       {[], [], "Wertentwicklung entfernt", nil}}
    ]

    assert wrong(rows, &taken/2) == []
  end

  # User story (ADR-0062's amendment of 2026-12-31, point 3):
  # As the operator who kept a view of „Wertentwicklung“ at „Zeile“,
  # I want to size the widget as any other,
  # so that the kept view, which no other size takes, never blocks the edit.
  #
  # Acceptance criteria:
  # - Another size, on the grid and off it, is taken: the widget loses `mode`
  #   and `level` and keeps its view and its pinned period.
  # - „Rückgängig“ brings the kept view back, and so does „Zeile“ again in the
  #   same edit, also after a move; a move and a size of another widget leave
  #   it. A widget that kept none gets none.
  test "a kept view goes with the size that takes it, and comes back with it" do
    pin = %{"period" => "max"}
    kept = Map.merge(pin, %{"mode" => "value", "level" => "category"})
    layout = [item("movers", "L", 1, 1), item("performance", "row", 1, 5, kept)]
    edit = Edit.start(%Dashboard{id: 1, name: "Alpha", layout: layout}, @menu)

    settings = fn {:ok, edit, _say, _at} ->
      Enum.find(edit.layout, &(&1["kind"] == "performance"))["settings"]
    end

    for order <- [:grid, :reading], size <- ~w(S L XL) do
      sized = step(edit, {:resize, "performance", size, order})
      assert {order, size, settings.(sized)} == {order, size, pin}
      {:ok, sized, _say, _at} = sized
      assert settings.(Edit.undo(sized)) == kept

      {:ok, moved, _say, _at} = step(sized, {:move, "performance", :down})
      back = step(moved, {:resize, "performance", "row", order})
      assert {order, size, settings.(back)} == {order, size, kept}
    end

    plain = List.replace_at(layout, 1, item("performance", "row", 1, 5, pin))
    edit_plain = Edit.start(%Dashboard{id: 1, name: "Alpha", layout: plain}, @menu)
    {:ok, sized, _say, _at} = step(edit_plain, {:resize, "performance", "L", :grid})
    assert settings.(step(sized, {:resize, "performance", "row", :grid})) == pin

    for step <- [
          {:move, "performance", :down},
          {:reorder, "performance", :up},
          {:resize, "movers", "S"}
        ],
        do: assert({step, settings.(step(edit, step))} == {step, kept})
  end

  # User story:
  # As the operator arranging a dashboard on a phone, where no grid shows,
  # I want ↑, ↓ and a size to keep the order I see,
  # so that no other widget jumps, and the desktop's grid keeps no hole that
  # the order does not need.
  #
  # Acceptance criteria:
  # - ↑ and ↓ exchange a widget with its neighbour in reading order, the gaps
  #   close, and the sentence says its new position.
  # - Where the two cannot take each other's place, the grid is laid out
  #   again in the new order, with the fewest empty cells that order allows
  #   (18, as before the step).
  # - A size chosen off the grid keeps every other widget in the order it
  #   had, and an L beside an M and an S before a full width leaves the six
  #   empty cells it cannot avoid, no band. On the grid the same size lets a
  #   widget float up beside another.
  test "↑, ↓ and a size off the grid keep the reading order and leave no hole" do
    small = [
      {"total_value", "S", 1, 1},
      {"due", "S", 4, 1},
      {"movers", "M", 7, 1},
      {"snapshots", "S", 1, 3},
      {"data_quality", "S", 4, 3}
    ]

    # The head of „Überblick“, then with „Abseits des Ziels“ at L, and with
    # that L in a band of its own.
    overview = [
      {"total_value", "M", 1, 1},
      {"data_quality", "S", 7, 1},
      {"off_target", "S", 10, 1},
      {"performance", "XL", 1, 3},
      {"allocation_drift", "L", 1, 7},
      {"movers", "L", 7, 7}
    ]

    enlarged = [
      {"total_value", "M", 1, 1},
      {"data_quality", "S", 1, 3},
      {"off_target", "L", 7, 1},
      {"performance", "XL", 1, 5},
      {"allocation_drift", "L", 1, 9},
      {"movers", "L", 7, 9}
    ]

    band = [
      {"total_value", "M", 1, 1},
      {"data_quality", "S", 7, 1},
      {"off_target", "L", 1, 3},
      {"performance", "XL", 1, 7},
      {"allocation_drift", "L", 1, 11},
      {"movers", "L", 7, 11}
    ]

    uneven = [
      {"total_value", "L", 1, 1},
      {"due", "S", 7, 1},
      {"movers", "M", 7, 3},
      {"snapshots", "S", 1, 5},
      {"dips", "L", 4, 5},
      {"data_quality", "S", 10, 5}
    ]

    now = fn title, size, col, n ->
      [
        "#{title} ist jetzt #{size}",
        {:hidden, " · Spalte #{col}, Zeile 1"},
        " · #{n} Widgets sind nachgerückt"
      ]
    end

    rows = [
      {"up", @three, {:reorder, "dips", :up},
       {[{"performance", "L", 1, 1}, {"movers", "L", 1, 5}, {"dips", "L", 7, 1}], ["movers"],
        "Dips im Vergleich nach oben verschoben, Position 2 von 3", "dips"}},
      {"down", @three, {:reorder, "performance", :down},
       {[{"performance", "L", 7, 1}, {"movers", "L", 1, 1}, {"dips", "L", 1, 5}], ["movers"],
        "Wertentwicklung nach unten verschoben, Position 2 von 3", "performance"}},
      {"a size off the grid, the last would float past others", small,
       {:resize, "total_value", "M", :reading},
       {[
          {"total_value", "M", 1, 1},
          {"due", "S", 7, 1},
          {"movers", "M", 1, 3},
          {"snapshots", "S", 7, 3},
          {"data_quality", "S", 10, 3}
        ], ~w(data_quality due movers snapshots), now.("Gesamtwert", "M", 1, 4), "total_value"}},
      {"the same size on the grid", small, {:resize, "total_value", "M", :grid},
       {[
          {"total_value", "M", 1, 1},
          {"due", "S", 7, 1},
          {"movers", "M", 1, 3},
          {"snapshots", "S", 7, 3},
          {"data_quality", "S", 10, 1}
        ], ~w(data_quality due movers snapshots), now.("Gesamtwert", "M", 1, 4), "total_value"}},
      {"a size off the grid beside a full width", overview,
       {:resize, "off_target", "L", :reading},
       {enlarged, ~w(allocation_drift data_quality movers performance),
        now.("Abseits des Ziels", "L", 7, 4), "off_target"}},
      {"up from there", enlarged, {:reorder, "off_target", :up},
       {[
          {"total_value", "M", 7, 1},
          {"data_quality", "S", 7, 3},
          {"off_target", "L", 1, 1},
          {"performance", "XL", 1, 5},
          {"allocation_drift", "L", 1, 9},
          {"movers", "L", 7, 9}
        ], ~w(data_quality total_value),
        "Abseits des Ziels nach oben verschoben, Position 1 von 6", "off_target"}},
      {"up from a band of its own", band, {:reorder, "off_target", :up},
       {enlarged, ~w(allocation_drift data_quality movers performance),
        "Abseits des Ziels nach oben verschoben, Position 2 von 6", "off_target"}},
      {"down where the two cannot take each other's place", uneven,
       {:reorder, "total_value", :down},
       {[
          {"total_value", "L", 7, 1},
          {"due", "S", 4, 1},
          {"movers", "M", 1, 3},
          {"snapshots", "S", 1, 5},
          {"dips", "L", 4, 5},
          {"data_quality", "S", 10, 5}
        ], ~w(due movers), "Gesamtwert nach unten verschoben, Position 2 von 6", "total_value"}}
    ]

    assert wrong(rows, &taken/2) == []
  end

  # User story:
  # As the operator whose step cannot be done,
  # I want one sentence that says which step and why,
  # so that I know nothing changed.
  #
  # Acceptance criteria:
  # - A step off the grid, a drop that leaves no room up to the grid's last
  #   row, ↑ on the first and ↓ on the last widget are refused at the widget.
  # - An item, a place, a size or a kind the edit does not hold is no step.
  test "a refused step says why, an unknown one is none" do
    deep = [{"performance", "XL", 1, 1}, {"movers", "L", 1, 200}]

    refused = fn places, step ->
      edit = edit(places)

      with {:refused, say, at} <- step(edit, step), do: {say, kind(edit, at)}
    end

    rows = [
      {"left off the grid", @three, {:move, "dips", :left},
       {"Dips im Vergleich kann nicht nach links: Es verließe das Raster.", "dips"}},
      {"up off the grid", @three, {:move, "performance", :up},
       {"Wertentwicklung kann nicht nach oben: Es verließe das Raster.", "performance"}},
      {"a drop off the grid", @three, {:place, "movers", 8, 9},
       {"Tops und Flops kann nicht an Spalte 8, Zeile 9: Es verließe das Raster.", "movers"}},
      {"a drop that leaves no room", deep, {:place, "performance", 1, 200},
       {"Wertentwicklung kann nicht an Spalte 1, Zeile 200: Das Raster hat keinen freien Platz.",
        "performance"}},
      {"the first up", @three, {:reorder, "performance", :up},
       {"Wertentwicklung steht schon an erster Stelle.", "performance"}},
      {"the last down", @three, {:reorder, "dips", :down},
       {"Dips im Vergleich steht schon an letzter Stelle.", "dips"}},
      {"a place that is no number", @three, {:place, "movers", nil, 1}, :error},
      {"a size its kind does not take", @three, {:resize, "dips", "M"}, :error}
    ]

    assert wrong(rows, refused) == []
    assert Edit.add(edit(@three), "nonsense", "S") == :error
    assert Edit.add(edit(@three), "movers", "XL") == :error
    assert Edit.add(edit(@three), "movers", "full") == :error

    keys = for raw <- [1, "3", 4, "999", "x", nil], do: Edit.key(edit(@three), raw)
    assert keys == [1, 3, nil, nil, nil, nil]
  end

  # User story:
  # As the operator who continued an edit after another write,
  # I want „Zurücksetzen“ and „Fertig“ to go by the version stored now, the
  # one the edit continues on,
  # so that neither undoes the other write unseen.
  #
  # Acceptance criteria:
  # - An edit counts as changed by its layout, its name, trimmed, or its place
  #   in the menu, against what it read; only a place that differs is sent.
  # - „Zurücksetzen“ brings back the layout, the name and the place as read,
  #   with nothing to take back.
  # - After „Weiter bearbeiten“ all read the version stored meanwhile: the
  #   edit is changed where it differs from that, and a reset draws it. A
  #   name typed and a place chosen are kept, the place at most the menu's
  #   last; an untouched one follows the stored one.
  test "a reset and a save go by the version the edit continues on" do
    mine = dashboard(@three)
    theirs = List.replace_at(@three, 1, {"movers", "S", 7, 1})
    stored = dashboard(theirs, name: "Agent's", lock_version: 2)

    started = Edit.start(mine, @menu)
    {:ok, moved, _say, _at} = step(started, {:move, "dips", :right})
    typed = Edit.rename(started, "Beta")
    placed = Edit.put_place(started, 3)

    changed = [
      {"as read", started, false},
      {"moved", moved, true},
      {"named", typed, true},
      {"its own name with a space", Edit.rename(started, "Alpha "), false},
      {"placed", placed, true},
      {"at its own place", Edit.put_place(placed, 2), false},
      {"at no place", Edit.put_place(started, nil), false},
      {"moved, then reset", Edit.reset(moved), false},
      {"named, then reset", Edit.reset(typed), false},
      {"placed, then reset", Edit.reset(placed), false}
    ]

    assert for({row, edit, expected} <- changed, Edit.changed?(edit) != expected, do: row) == []

    assert %{layout: layout, name: "Alpha", moved: []} =
             reset = Edit.reset(%{moved | name: "Beta"})

    assert layout == mine.layout
    refute Edit.undoable?(reset)

    assert {Edit.new_place(started), Edit.new_place(placed)} == {nil, 3}

    continued = moved |> Edit.stale(stored) |> Edit.rebase({1, 2})
    assert %{stale: nil, name: "Agent's", dashboard: ^stored} = continued
    assert places(continued) == places(moved)

    # Stepped back to the layout read before the stale save: still not the
    # one stored now.
    {:ok, back, _say, _at} = step(continued, {:move, "dips", :left})
    assert places(back) == @three
    assert Edit.changed?(back)

    assert %{layout: layout, name: "Agent's"} = reset = Edit.reset(back)
    assert layout == stored.layout
    refute Edit.changed?(reset)

    assert (typed |> Edit.stale(stored) |> Edit.rebase({1, 2})).name == "Beta"

    assert {continued.place, continued.places, Edit.new_place(continued)} == {1, 2, nil}
    assert Edit.new_place(placed |> Edit.stale(stored) |> Edit.rebase({1, 2})) == 2
  end

  # User story:
  # As the operator who took a step I did not want,
  # I want it taken back, once,
  # so that I can try a step without counting how to return.
  #
  # Acceptance criteria:
  # - „Rückgängig“ brings back the layout before the last step, a widget
  #   removed too, says so at the widget that step acted on (nowhere where
  #   that one was the step's own addition) and marks the others it moves
  #   back.
  # - One step only: a second „Rückgängig“ is none.
  test "the last step is taken back once" do
    rows = [
      {"a size", @three, {:resize, "performance", "XL"},
       {@three, ["dips", "movers"], "performance"}},
      {"a removal", @three, {:remove, "performance"}, {@three, ["dips"], "performance"}},
      {"an addition", @three, {:add, "snapshots", "S"}, {@three, [], nil}}
    ]

    undone = fn places, step ->
      {:ok, next, _say, _at} = places |> edit() |> step(step)
      assert Edit.undoable?(next)
      {:ok, back, "Letzter Schritt rückgängig gemacht", at} = Edit.undo(next)
      assert Edit.undo(back) == :error
      {places(back), back.moved |> Enum.map(&kind(back, &1)) |> Enum.sort(), kind(back, at)}
    end

    assert wrong(rows, undone) == []
  end
end
