defmodule Portfolixir.Dashboards.ArrangeTest do
  # `Dashboards.Arrange` (ADR-0062's amendment of 2026-11-25, point 1; I58): a
  # resize, a move or an add never asks the operator to delete anything. The
  # widget acted on keeps the place it was given, what it covers makes room,
  # then every other widget floats up. A pure function of the layout and the
  # action: the screen, a test and an agent get the same answer.
  use ExUnit.Case, async: true
  use ExUnitProperties

  import Portfolixir.DashboardFixtures, only: [item: 4]

  alias Portfolixir.Dashboards.Arrange
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets

  # The arrangement reads a size only through its dimensions, so the tables
  # name their own: the planning board's case (ux-design-2026-11-25-sprint32/01
  # ②) is drawn on a grid whose S, M, T and L were these. `"Z"` is as wide as
  # the grid and one row high, as „Zeile“ (`row`) is.
  @sizes %{
    "S" => {3, 1},
    "W" => {6, 1},
    "M" => {6, 2},
    "T" => {4, 3},
    "L" => {8, 3},
    "Z" => {12, 1}
  }

  # Where every widget stands after `action` and the ones that moved, or the
  # refusal.
  defp arrange(places, action) do
    layout = for {name, size, col, row} <- places, do: item(name, size, col, row)

    with {:ok, arranged} <-
           Arrange.arrange(layout, action, dimensions: &Map.fetch(@sizes, &1)),
         do: {places(arranged), Arrange.moved(layout, arranged)}
  end

  defp places(layout), do: Enum.map(layout, &{&1["kind"], &1["size"], &1["col"], &1["row"]})

  # User story:
  # As the operator arranging my dashboard,
  # I want the widgets a step would cover to make room and the gaps to close,
  # so that I never have to delete something to make a widget larger.
  #
  # Acceptance criteria:
  # - The widget acted on keeps the place it was given, moved left where its
  #   new size would leave the grid; the list keeps its order.
  # - What it covers moves on to the first free place after its own in reading
  #   order, which may cover the next, and none is lost.
  # - Then what nothing stops floats up, but not the widget acted on.
  # - A full-width item moves as any other does.
  # - The widgets whose place changed are named, what the edit mode marks.
  test "a step's places: the widget acted on, what it covers, then the gaps" do
    steps = [
      # {step, the places before, the action, {the places after, the moved ones}}
      {"the board's case: S to M at the start of a full row",
       [
         {"total_value", "S", 1, 1},
         {"data_quality", "S", 4, 1},
         {"due", "S", 7, 1},
         {"off_target", "S", 10, 1},
         {"performance", "L", 1, 2},
         {"allocation_drift", "T", 9, 2},
         {"movers", "M", 1, 5},
         {"crashes", "M", 7, 5}
       ], {:resize, 0, "M"},
       {[
          {"total_value", "M", 1, 1},
          {"data_quality", "S", 7, 1},
          {"due", "S", 10, 1},
          {"off_target", "S", 7, 2},
          {"performance", "L", 1, 3},
          {"allocation_drift", "T", 9, 3},
          {"movers", "M", 1, 6},
          {"crashes", "M", 7, 6}
        ], [1, 2, 3, 4, 5, 6, 7]}},
      {"the last of four moved to the first row, a chain of three",
       [{"a", "Z", 1, 1}, {"b", "Z", 1, 2}, {"c", "Z", 1, 3}, {"d", "Z", 1, 4}],
       {:move, 3, {1, 1}},
       {[{"a", "Z", 1, 2}, {"b", "Z", 1, 3}, {"c", "Z", 1, 4}, {"d", "Z", 1, 1}], [0, 1, 2, 3]}},
      # „a“ covers columns 7 and 8 of „b“ and row 3 of „c“ and „d“.
      {"a growth over three widgets in two rows",
       [{"a", "M", 1, 1}, {"b", "M", 7, 1}, {"c", "W", 1, 3}, {"d", "W", 7, 3}],
       {:resize, 0, "L"},
       {[{"a", "L", 1, 1}, {"b", "M", 1, 4}, {"c", "W", 7, 4}, {"d", "W", 7, 5}], [1, 2, 3]}},
      {"a shrink, the others float up",
       [{"a", "L", 1, 1}, {"b", "M", 1, 4}, {"c", "W", 7, 4}, {"d", "W", 7, 5}],
       {:resize, 0, "S"},
       {[{"a", "S", 1, 1}, {"b", "M", 1, 2}, {"c", "W", 7, 1}, {"d", "W", 7, 2}], [1, 2, 3]}},
      {"a growth over a full-width item", [{"a", "S", 1, 1}, {"z", "Z", 1, 2}, {"b", "M", 1, 3}],
       {:resize, 0, "M"}, {[{"a", "M", 1, 1}, {"z", "Z", 1, 3}, {"b", "M", 1, 4}], [1, 2]}},
      {"a move onto a full-width item", [{"a", "S", 1, 1}, {"z", "Z", 1, 2}, {"b", "M", 1, 3}],
       {:move, 2, {1, 2}}, {[{"a", "S", 1, 1}, {"z", "Z", 1, 4}, {"b", "M", 1, 2}], [1, 2]}},
      {"a full-width item moved over the first row",
       [{"z", "Z", 1, 3}, {"a", "S", 1, 1}, {"b", "S", 4, 1}], {:move, 0, {1, 1}},
       {[{"z", "Z", 1, 1}, {"a", "S", 1, 2}, {"b", "S", 4, 2}], [0, 1, 2]}},
      {"a resize to the full width, the empty row above it left",
       [{"a", "S", 1, 1}, {"b", "S", 4, 1}, {"c", "M", 7, 3}], {:resize, 2, "Z"},
       {[{"a", "S", 1, 1}, {"b", "S", 4, 1}, {"c", "Z", 1, 3}], [2]}},
      {"a resize past the right edge, left as far as it needs",
       [{"a", "S", 10, 1}, {"b", "S", 1, 1}], {:resize, 0, "L"},
       {[{"a", "L", 5, 1}, {"b", "S", 1, 1}], [0]}},
      {"an add between two", [{"a", "W", 1, 1}, {"b", "W", 7, 1}], {:add, item("c", "S", 4, 1)},
       {[{"a", "W", 7, 1}, {"b", "W", 1, 2}, {"c", "S", 4, 1}], [0, 1]}}
    ]

    taken =
      for {step, before, action, _answer} <- steps,
          do: {step, before, action, arrange(before, action)}

    assert taken == steps
  end

  # User story:
  # As the operator arranging my dashboard,
  # I want a step with no answer refused with its reason,
  # so that no widget is stored off the grid or lost.
  #
  # Acceptance criteria:
  # - When no place is left up to row 200 for what must move, the step is
  #   refused; so is a place off the grid, an item the layout does not hold and
  #   a size with no dimensions.
  # - The 41st widget is refused.
  test "a step that has no answer is refused with its reason" do
    two = [{"a", "Z", 1, 1}, {"b", "Z", 1, 200}]
    forty = for n <- 0..39, do: {"x#{n}", "S", 1 + rem(n, 4) * 3, 1 + div(n, 4)}

    refusals = [
      {"what it covers finds no place up to row 200", two, {:move, 0, {1, 200}},
       {:error, :no_room}},
      {"a column too far right for its width", two, {:move, 0, {2, 1}}, {:error, :off_grid}},
      {"row 201", two, {:move, 0, {1, 201}}, {:error, :off_grid}},
      {"row 0", two, {:move, 0, {1, 0}}, {:error, :off_grid}},
      {"an index past the last item", two, {:move, 2, {1, 1}}, {:error, :not_found}},
      {"a resize to full", two, {:resize, 0, "full"}, {:error, :unsupported_size}},
      {"an add at full", two, {:add, item("c", "full", 1, 1)}, {:error, :unsupported_size}},
      {"the 41st widget", forty, {:add, item("y", "S", 1, 20)}, {:error, :too_many_items}}
    ]

    answers =
      for {step, before, action, _reason} <- refusals,
          do: {step, before, action, arrange(before, action)}

    assert answers == refusals
  end

  # --- the property ----------------------------------------------------------

  # Acceptance criteria (over generated layouts of registered kinds, at the
  # registry's sizes):
  # - every step answers a layout that validates (`Layout.validate/2`),
  #   with no two items overlapping;
  # - no item but the one acted on could float a row higher;
  # - the item acted on stands where it was put, at the size it was given;
  # - no item is lost or added beyond the one an add brings.
  property "every arrangement validates, closes its gaps, keeps its items and the acted one" do
    check all(
            layout <- layout_gen(),
            action <- action_gen(layout),
            max_runs: 300
          ) do
      {:ok, layout} = Layout.validate(layout)

      case Arrange.arrange(layout, action) do
        {:ok, arranged} ->
          assert {:ok, _} = Layout.validate(arranged)
          assert no_overlap?(arranged)

          expected_count =
            if match?({:add, _}, action), do: length(layout) + 1, else: length(layout)

          assert length(arranged) == expected_count

          # Every item keeps its kind, in the order sent.
          kinds = Enum.map(layout, & &1["kind"])
          assert Enum.take(Enum.map(arranged, & &1["kind"]), length(layout)) == kinds

          {acted, expected} = acted(layout, action)
          assert Enum.at(arranged, acted) |> Map.take(~w(size col row)) == expected

          for {other, index} <- Enum.with_index(arranged), index != acted, other["row"] > 1 do
            raised = %{other | "row" => other["row"] - 1}
            rest = List.delete_at(arranged, index)

            assert Enum.any?(rest, &overlap?(raised, &1)),
                   "item #{index} could float higher: #{inspect(places(arranged))}"
          end

        {:error, reason} ->
          # Rows stay low in the generator, so only an action off the grid
          # (a move the generator places too far right for its width) may
          # be refused.
          assert reason == :off_grid
      end
    end
  end

  defp acted(layout, {:resize, index, size}) do
    {:ok, {width, _}} = Widgets.dimensions(size)
    item = Enum.at(layout, index)

    {index,
     %{
       "size" => size,
       "col" => min(item["col"], Layout.columns() - width + 1),
       "row" => item["row"]
     }}
  end

  defp acted(layout, {:move, index, {col, row}}),
    do: {index, %{"size" => Enum.at(layout, index)["size"], "col" => col, "row" => row}}

  defp acted(layout, {:add, item}), do: {length(layout), Map.take(item, ~w(size col row))}

  defp grid_kinds do
    for kind <- Widgets.kinds(),
        sizes = Enum.filter(kind.sizes, &match?({:ok, _}, Widgets.dimensions(&1))),
        sizes != [],
        do: {kind.key, sizes}
  end

  defp kind_size_gen do
    StreamData.bind(StreamData.member_of(grid_kinds()), fn {kind, sizes} ->
      StreamData.tuple({StreamData.constant(kind), StreamData.member_of(sizes)})
    end)
  end

  # A layout: up to 14 items at random places in the top rows, each kept
  # only where it fits beside the ones before it.
  defp layout_gen do
    StreamData.list_of(
      StreamData.tuple({kind_size_gen(), StreamData.integer(1..12), StreamData.integer(1..12)}),
      max_length: 14
    )
    |> StreamData.map(fn raws ->
      Enum.reduce(raws, [], fn {{kind, size}, col, row}, acc ->
        {:ok, {width, _}} = Widgets.dimensions(size)
        candidate = item(kind, size, min(col, Layout.columns() - width + 1), row)

        if Enum.any?(acc, &overlap?(candidate, &1)),
          do: acc,
          else: acc ++ [candidate]
      end)
    end)
  end

  defp add_gen do
    StreamData.map(
      StreamData.tuple({kind_size_gen(), StreamData.integer(1..12), StreamData.integer(1..14)}),
      fn {{kind, size}, col, row} ->
        {:ok, {width, _}} = Widgets.dimensions(size)
        {:add, item(kind, size, min(col, Layout.columns() - width + 1), row)}
      end
    )
  end

  # An action on the generated layout: an add, a move of one of its items
  # anywhere in the top rows, or a resize to a size its kind takes.
  defp action_gen([]), do: add_gen()

  defp action_gen(layout) do
    count = length(layout)

    StreamData.one_of([
      add_gen(),
      StreamData.tuple(
        {StreamData.constant(:move), StreamData.integer(0..(count - 1)),
         StreamData.tuple({StreamData.integer(1..12), StreamData.integer(1..14)})}
      ),
      StreamData.bind(StreamData.integer(0..(count - 1)), fn index ->
        {:ok, kind} = Widgets.fetch(Enum.at(layout, index)["kind"])
        sizes = Enum.filter(kind.sizes, &match?({:ok, _}, Widgets.dimensions(&1)))
        StreamData.map(StreamData.member_of(sizes), &{:resize, index, &1})
      end)
    ])
  end

  defp no_overlap?(layout) do
    pairs =
      for {a, i} <- Enum.with_index(layout), {b, j} <- Enum.with_index(layout), i < j, do: {a, b}

    Enum.all?(pairs, fn {a, b} -> not overlap?(a, b) end)
  end

  defp overlap?(a, b) do
    {:ok, {wa, ha}} = Widgets.dimensions(a["size"])
    {:ok, {wb, hb}} = Widgets.dimensions(b["size"])

    a["col"] < b["col"] + wb and b["col"] < a["col"] + wa and a["row"] < b["row"] + hb and
      b["row"] < a["row"] + ha
  end
end
