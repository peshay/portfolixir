defmodule Portfolixir.Dashboards.LayoutTest do
  # `Dashboards.Layout`: what a layout may hold (ADR-0062 §2, §4, §11). It is
  # input from the screen and from the API, so it is bounded, its keys are
  # matched as strings, and a refusal names its first bad item; nothing is
  # repaired silently. What a save drops from a stored layout is
  # writes_test.exs, how the others make room is arrange_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DashboardFixtures, only: [item: 4, item: 5]
  import Portfolixir.WorldFixtures, only: [view!: 2]

  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets

  @messages %{
    not_a_list: "must be a list of widgets",
    too_many_items: "must hold at most 40 widgets",
    not_an_object: "must be an object",
    unknown_key: "is not a key a widget takes",
    missing: "can't be blank",
    unknown_kind: "is not a registered widget kind",
    replaced_kind:
      "was replaced by another widget kind: crashes is dips, rebounders is dips with " <>
        "settings.mode recovery, and summary_line is wealth_key_figures at row with " <>
        "settings.form line",
    unsupported_size:
      "is not a size this widget kind takes: the sizes are the families S, M, L and XL, and row",
    not_an_integer: "must be a whole number",
    off_grid: "is off the grid",
    overlap: "overlaps another widget",
    unknown_setting: "is not a setting a widget takes",
    unknown_view: "names no view",
    no_view: "this widget kind takes no view",
    no_period: "this widget kind takes no period",
    unsupported_period: "is not a period this widget kind takes",
    unsupported_value:
      "is not a value this setting takes: on performance mode is ttwror or value and level is " <>
        "total, category or security; on dips mode is fall or recovery and depth is dip or " <>
        "crash; on wealth_key_figures form is full or line",
    unknown_period: "names no own period"
  }

  # Each row is {what is sent, the layout, the answer}: :ok, or the first bad
  # item's {index, field, reason}, with the index of the earlier item for an
  # overlap. A refusal carries its reason's message.
  defp assert_answers(rows) do
    for {sent, layout, answer} <- rows do
      assert {sent, answer(Layout.validate(layout))} == {sent, answer}
    end
  end

  defp answer({:ok, _normalized}), do: :ok

  defp answer({:error, %{index: index, field: field, reason: reason} = refusal}) do
    assert refusal.message == @messages[reason], inspect(refusal)

    case refusal do
      %{other: other} -> {index, field, reason, other}
      _refusal -> {index, field, reason}
    end
  end

  defp movers(settings), do: [item("movers", "L", 1, 1, settings)]

  # User story:
  # As the operator, or the agent I run, saving a dashboard,
  # I want a layout of registered widgets on the grid to be stored as sent,
  # so that the screen and the agent read back exactly what was saved.
  #
  # Acceptance criteria:
  # - A valid layout comes back normalized: each item's kind, size, col, row
  #   and settings (an empty map when none or null was sent), in the order
  #   sent.
  # - Atom keys from code are read as their strings; no item is moved.
  test "a valid layout is accepted and normalized, in the order sent" do
    view = view!("Synthetic Growth", :all)
    settings = %{"period" => "3m", "view_id" => view.id}

    sent = [
      item("movers", "L", 7, 1, settings),
      %{kind: "total_value", size: "S", col: 1, row: 1, settings: %{period: "max"}},
      Map.delete(item("allocation_drift", "L", 1, 3), "settings"),
      item("due", "S", 10, 5, nil)
    ]

    assert Layout.validate(sent) ==
             {:ok,
              [
                item("movers", "L", 7, 1, settings),
                item("total_value", "S", 1, 1, %{"period" => "max"}),
                item("allocation_drift", "L", 1, 3, %{}),
                item("due", "S", 10, 5, %{})
              ]}

    assert Layout.validate([]) == {:ok, []}
  end

  # User story:
  # As the operator, or the agent I run,
  # I want a layout the server cannot draw refused with the first bad item
  # named,
  # so that I can correct it instead of finding a widget silently moved or
  # dropped.
  #
  # Acceptance criteria (ADR-0062 §2), here and in the tables below: a refusal
  # names the item's index (0-based), the field and the reason, and says in
  # English what is wrong.
  test "a kind that is unknown or missing is refused" do
    assert_answers([
      {"an unknown kind behind a good item", [item("due", "S", 1, 1), item("nope", "S", 4, 1)],
       {1, "kind", :unknown_kind}},
      {"a number", [item(7, "S", 1, 1)], {0, "kind", :unknown_kind}},
      {"none", [Map.delete(item("due", "S", 1, 1), "kind")], {0, "kind", :missing}}
    ])
  end

  # User story (ADR-0062's amendment of 2027-01-01, point 4, and its third of
  # that day, point 8):
  # As the agent the operator runs, sending a layout I kept since before „Dips
  # im Vergleich“ took over „Crashes im Vergleich“ and „Erholer nach Crashes“,
  # or „Kennzahlen“ the line of key figures,
  # I want it refused by a message that names the new kind,
  # so that I send the tile under its new name, and none goes missing.
  #
  # Acceptance criteria:
  # - `crashes`, `rebounders` and `summary_line` are refused with
  #   `replaced_kind`, on a create and on a write over a dashboard, also one
  #   that still stores the kind: it is not dropped like an item of a kind that
  #   is gone.
  # - The message names `dips` and, for the recoveries, the setting, and
  #   `wealth_key_figures` with the line's.
  test "a kind another took over is refused by the new one's name, never dropped" do
    for {kind, size} <- [{"crashes", "L"}, {"rebounders", "L"}, {"summary_line", "row"}] do
      sent = [item("due", "S", 1, 1), item(kind, size, 1, 3)]
      refused = {1, "kind", :replaced_kind}

      assert {kind, answer(Layout.validate(sent))} == {kind, refused}
      assert {kind, answer(Layout.validate(sent, stored: sent))} == {kind, refused}
    end
  end

  # The sizes a kind takes are widgets_test.exs; „full“ opens a widget as a
  # page and is never a size on the grid; W and T are the older grid's.
  test "a size that is missing or none of the kind's is refused" do
    of_the_kind =
      [{"due", "L"}, {"movers", "XL"}, {"due", "row"}, {"snapshots", "W"}] ++
        [{"allocation_drift", "T"}] ++
        for(kind <- Widgets.kinds(), "full" in kind.sizes, do: {kind.key, "full"}) ++
        for(size <- ["s", " S", "S ", "", 3, nil], do: {"due", size})

    refused =
      for {kind, size} <- of_the_kind do
        {"#{kind} as #{inspect(size)}", [item(kind, size, 1, 1)], {0, "size", :unsupported_size}}
      end

    assert_answers([
      {"none", [Map.delete(item("due", "S", 1, 1), "size")], {0, "size", :missing}} | refused
    ])
  end

  # The grid has 12 columns and 200 rows; an S is 3 columns wide, an XL and a
  # „Zeile“ 12, and an L may reach below the last row.
  test "the grid's edges are judged to the cell, a position is a whole number" do
    on_grid = [
      {"due", "S", 10, 1},
      {"performance", "XL", 1, 1},
      {"sale_review", "row", 1, 1},
      {"allocation_drift", "L", 1, 200}
    ]

    beside =
      for(col <- [11, 12, 13, 0, -1, -12, 10 ** 40, -(10 ** 40)], do: {"due", "S", col, 1}) ++
        [{"performance", "XL", 2, 1}, {"sale_review", "row", 2, 1}]

    above_or_below = for row <- [0, -1, -3, 201, 10 ** 40], do: {"due", "S", 1, row}
    not_whole = [1.0, 1.5, "1", true, nil, [1], %{"n" => 1}]

    rows = fn places, answer ->
      for {kind, size, col, row} = place <- places,
          do: {place, [item(kind, size, col, row)], answer}
    end

    assert_answers(
      rows.(on_grid, :ok) ++
        rows.(beside, {0, "col", :off_grid}) ++
        rows.(above_or_below, {0, "row", :off_grid}) ++
        rows.(for(col <- not_whole, do: {"due", "S", col, 1}), {0, "col", :not_an_integer}) ++
        rows.(for(row <- not_whole, do: {"due", "S", 1, row}), {0, "row", :not_an_integer}) ++
        for(
          field <- ~w(col row),
          do: {"no #{field}", [Map.delete(item("due", "S", 1, 1), field)], {0, field, :missing}}
        )
    )
  end

  # User story:
  # As the operator arranging widgets edge to edge,
  # I want two widgets that touch accepted and two that share one cell
  # refused,
  # so that the grid holds what I placed and never two widgets on one cell.
  #
  # Acceptance criteria:
  # - An S (3 × 2) beside an M (6 × 2) at column 4, row 4 is accepted where it
  #   touches it, at any side or corner, and refused where it shares a cell.
  # - The refusal names the later item and the earlier one it meets, wherever
  #   that stands.
  # - An L is 4 rows high, a „Zeile“ one, whatever its content.
  test "touching widgets are accepted, one shared cell is an overlap" do
    medium = item("snapshots", "M", 4, 4)
    large = item("allocation_drift", "L", 7, 1)
    line = item("sale_review", "row", 1, 2)

    touching = [{1, 4}, {10, 4}, {1, 5}, {10, 5}, {4, 2}, {7, 2}, {4, 6}, {7, 6}, {1, 2}, {10, 6}]
    # Together they lie on each of the M's cells.
    sharing = [{2, 3}, {4, 3}, {7, 3}, {9, 3}, {2, 5}, {4, 5}, {7, 5}, {9, 5}]
    beside = fn {col, row} -> [medium, item("due", "S", col, row)] end

    assert_answers(
      for(place <- touching, do: {{"touching", place}, beside.(place), :ok}) ++
        for(
          place <- sharing,
          do: {{"sharing a cell", place}, beside.(place), {1, "col", :overlap, 0}}
        ) ++
        [
          {"an L's fourth row", [large, item("due", "S", 10, 4)], {1, "col", :overlap, 0}},
          {"below an L", [large, item("due", "S", 10, 5)], :ok},
          {"a line's only row", [item("due", "S", 10, 1), line], {1, "col", :overlap, 0}},
          {"below a line", [line, item("due", "S", 10, 3)], :ok},
          {"the same item twice", [medium, medium], {1, "col", :overlap, 0}},
          {"the first of three", [large, item("due", "S", 1, 1), item("due", "S", 7, 4)],
           {2, "col", :overlap, 0}}
        ]
    )
  end

  # What a widget reads is the registry's to say (ADR-0062 §11): a layout names
  # no route, function or address of its own.
  test "an item and its settings are objects of the known keys" do
    unknown = ~w(colour source title route routes function url)
    in_item = fn key -> [Map.put(item("due", "S", 1, 1), key, "/api/v1/journal")] end

    assert_answers(
      for(
        raw <- ["due", 1, nil, [item("due", "S", 1, 1)]],
        do: {raw, [item("due", "S", 7, 1), raw], {1, nil, :not_an_object}}
      ) ++
        for(key <- unknown, do: {key, in_item.(key), {0, key, :unknown_key}}) ++
        [{"a key that is no text", in_item.(7), {0, nil, :unknown_key}}] ++
        for(
          raw <- [[], ["period"], "view", 1, [%{"view_id" => 1}]],
          do: {{"settings", raw}, movers(raw), {0, "settings", :not_an_object}}
        ) ++
        for(
          key <- ["view", "nested" | unknown],
          do:
            {{"settings", key}, movers(%{"period" => "1y", key => %{"deep" => [1, 2]}}),
             {0, "settings." <> key, :unknown_setting}}
        ) ++
        [
          {"a setting's key that is no text", movers(%{1 => "x"}),
           {0, "settings", :unknown_setting}}
        ]
    )
  end

  # User story:
  # As the operator, whose layout an agent writes,
  # I want a widget to name only a view of mine that exists, and only where it
  # reads one,
  # so that no widget carries a view it does not show.
  test "a view_id names an existing view, on a kind that takes one" do
    view = view!("Synthetic Income", :all)
    own = fn kind, size -> [item(kind, size, 1, 1, %{"view_id" => view.id})] end

    # The last is beyond bigint: refused, never sent to the database.
    none =
      [view.id + 1_000, "#{view.id}", "x", 0, -view.id, view.id * 1.0, true, nil] ++
        [[view.id], %{"id" => view.id}, 9_223_372_036_854_775_808]

    assert_answers(
      [{"a view", own.("movers", "L"), :ok}] ++
        for(
          id <- none,
          do: {id, movers(%{"view_id" => id}), {0, "settings.view_id", :unknown_view}}
        ) ++
        for(
          {kind, size} <- [{"due", "S"}, {"snapshots", "S"}],
          do: {kind, own.(kind, size), {0, "settings.view_id", :no_view}}
        )
    )
  end

  # The periods a kind takes are widgets_test.exs; that a stored own period
  # may be pinned is period_controller_test.exs.
  test "a pinned period is one the kind takes, matched exactly" do
    pin = fn kind, size, period ->
      [item(kind, size, 1, 1, %{"period" => period})]
    end

    taken = [
      {"movers", "L", "max"},
      {"movers", "L", "5y"},
      {"movers", "L", "year:2024"},
      {"performance", "XL", "1d"},
      {"performance", "L", "prev_quarter"},
      {"total_value", "S", "max"}
    ]

    refused = [
      {:no_period, [{"dips", "L", "1y"}, {"due", "S", "max"}]},
      {:unsupported_period,
       for(
         period <-
           ["6y", "year:24", "quarter", "1Y", " 1y", "1y ", "1J", "", nil, 1, 1.0, ["1y"]],
         do: {"movers", "L", period}
       )},
      {:unknown_period, [{"movers", "L", "saved:9223372036854775807"}]}
    ]

    assert_answers(
      for({kind, size, period} = row <- taken, do: {row, pin.(kind, size, period), :ok}) ++
        for(
          {reason, rows} <- refused,
          {kind, size, period} = row <- rows,
          do: {row, pin.(kind, size, period), {0, "settings.period", reason}}
        )
    )
  end

  # User story (ADR-0062's amendments of 2026-12-31 and 2027-01-01, point 3 of
  # each):
  # As the operator, or the agent I run,
  # I want the section „Wertentwicklung“, „Dips im Vergleich“ and „Kennzahlen“
  # to hold the view they open with,
  # so that each opens as it was kept, on every device.
  #
  # Acceptance criteria:
  # - `performance` at „Zeile“ takes `mode` and `level`, `dips` at L and XL
  #   `mode` and `depth`, `wealth_key_figures` at „Zeile“ `form` (the third
  #   amendment of 2027-01-01, point 8), all or one, beside a view and a
  #   period, each a value its own switch offers, stored as sent.
  # - Any other value is refused, the other kind's `mode` too, and so is each
  #   setting at another size and on every other kind, with the item's index.
  # - The refusal of a value names every value the switches offer, by kind.
  test "a widget keeps the view its switches offer, no other widget does" do
    view = view!("Synthetic Growth", :all)
    dips = %{"mode" => ~w(fall recovery), "depth" => ~w(dip crash)}

    kept = %{
      {"performance", "row"} => %{
        "mode" => ~w(ttwror value),
        "level" => ~w(total category security)
      },
      {"dips", "L"} => dips,
      {"dips", "XL"} => dips,
      {"wealth_key_figures", "row"} => %{"form" => ~w(full line)}
    }

    one = fn {kind, size}, settings -> [item(kind, size, 1, 1, settings)] end
    row = {"performance", "row"}
    shown = %{"mode" => "value", "level" => "category"}

    for {place, settings} <- [
          {row, shown},
          {row, Map.merge(shown, %{"view_id" => view.id, "period" => "max"})},
          {{"dips", "L"}, %{"mode" => "recovery", "depth" => "crash", "view_id" => view.id}},
          {{"dips", "XL"}, %{"depth" => "crash"}},
          {{"wealth_key_figures", "row"}, %{"form" => "line", "period" => "3m"}}
        ] do
      assert Layout.validate(one.(place, settings)) == {:ok, one.(place, settings)}
    end

    assert Layout.validate(one.(row, %{mode: "value", level: "category"})) ==
             {:ok, one.(row, shown)}

    places =
      for kind <- Widgets.kinds(),
          size <- kind.sizes,
          {:ok, _dimensions} <- [Widgets.dimensions(size)],
          do: {kind.key, size}

    assert Map.keys(kept) -- places == []
    assert [row, {"performance", "XL"}, {"contribution", "row"}] -- places == []

    values = %{
      "mode" => ~w(ttwror value fall recovery),
      "level" => ~w(total category security),
      "depth" => ~w(dip crash),
      "form" => ~w(full line)
    }

    never = ["irr", "Value", "value ", "group", "", nil, 1, true, ["value"], %{}]

    assert_answers(
      for {kind, size} = place <- places,
          {name, known} <- values,
          offered = get_in(kept, [place, name]),
          value <- if(offered, do: known ++ never, else: [hd(known)]) do
        answer =
          cond do
            is_nil(offered) -> {1, "settings." <> name, :unknown_setting}
            value in offered -> :ok
            true -> {1, "settings." <> name, :unsupported_value}
          end

        {{place, name, value}, [item("due", "S", 1, 1), item(kind, size, 1, 3, %{name => value})],
         answer}
      end
    )

    for {{kind, _size}, settings} <- kept,
        {name, offered} <- settings,
        word <- [kind, name | offered],
        do: assert(Layout.message(:unsupported_value) =~ word)
  end

  test "a layout is a list of at most 40 items, refused as a whole" do
    forty = for n <- 0..39, do: item("due", "S", rem(n, 4) * 3 + 1, div(n, 4) * 2 + 1)
    whole = for sent <- [%{"0" => hd(forty)}, "[]", 1, true, nil], do: {sent, sent}

    assert Layout.max_items() == 40

    assert_answers(
      [
        {"40 items", forty, :ok},
        {"41 items", forty ++ [item("due", "S", 1, 21)], {40, nil, :too_many_items}},
        {"41 items, the first a bad one", ["junk" | forty], {40, nil, :too_many_items}}
      ] ++ for({sent, layout} <- whole, do: {sent, layout, {nil, nil, :not_a_list}})
    )
  end

  # User story:
  # As the agent fixing a refused layout,
  # I want the refusal to name the first bad item whatever is wrong with the
  # later ones,
  # so that I fix the layout in the order it is read.
  test "of two bad items the earlier one is named, whatever their reasons" do
    good = item("due", "S", 1, 1)
    pinned = item("due", "S", 4, 1, %{"period" => "1y"})

    rows = [
      {item("nope", "S", 4, 1), good, {1, "kind", :unknown_kind}},
      {item("due", "L", 4, 1), item("nope", "S", 1, 3), {1, "size", :unsupported_size}},
      {item("due", "S", 0, 2), item("nope", "S", 1, 3), {1, "col", :off_grid}},
      {good, item("due", "S", 0, 3), {1, "col", :overlap, 0}},
      {pinned, "junk", {1, "settings.period", :no_period}},
      {Map.put(item("due", "S", 4, 1), "x", 1), item("nope", "S", 1, 3), {1, "x", :unknown_key}}
    ]

    assert_answers(
      for {first, second, answer} <- rows, do: {answer, [good, first, second], answer}
    )
  end

  # User story (Sprint 46, the design critic's finding on „Widget hinzufügen“):
  # As the operator adding a widget from its preview,
  # I want the item added to be the one I looked at,
  # so that it stands on the dashboard as I saw it.
  #
  # Acceptance criteria:
  # - A new item has the kind, the size, the place and the settings its kind
  #   begins with at that size, none for most.
  # - The validation takes every one as it is.
  test "a new item begins with the settings of its kind and size" do
    place = %{"col" => 1, "row" => 7}

    for kind <- Widgets.kinds(),
        size <- kind.sizes,
        {:ok, _dimensions} <- [Widgets.dimensions(size)] do
      item = Layout.new_item(kind.key, size, place)
      settings = Widgets.begins_with(kind.key, size)

      assert item == %{
               "kind" => kind.key,
               "size" => size,
               "col" => 1,
               "row" => 7,
               "settings" => settings
             }

      assert Layout.validate([item]) == {:ok, [item]}
    end

    assert Layout.new_item("due", "M", place)["settings"] == %{}
    assert Layout.new_item("crash_chart", "row", place)["settings"] == %{"period" => "max"}
  end

  # User story:
  # As the operator adding a widget from the catalogue to a dashboard,
  # I want it placed at the first place on the grid where it fits,
  # so that it lands where I will see it and never on another widget.
  #
  # Acceptance criteria:
  # - An empty layout places any size at column 1, row 1.
  # - The scan reads row by row, left to right; a widget too wide for a gap
  #   goes below it, and a tall widget's rows count as taken.
  # - An item of a size registered no more holds no cell.
  test "the first free place is found row by row, left to right" do
    # An L beside an S: columns 1 to 6 of rows 1 to 4, 7 to 9 of rows 1 and 2.
    layout = [item("movers", "L", 1, 1), item("due", "S", 7, 1)]

    rows = [
      {[], "S", {1, 1}},
      {[], "XL", {1, 1}},
      {[item("due", "gone", 1, 1)], "S", {1, 1}},
      {layout, "S", {10, 1}},
      {layout, "M", {7, 3}},
      {layout, "L", {7, 3}},
      {layout, "XL", {1, 5}},
      {layout, "row", {1, 5}}
    ]

    for {layout, size, {col, row}} <- rows do
      assert {size, Layout.first_free(layout, size)} ==
               {size, {:ok, %{"col" => col, "row" => row}}}
    end
  end

  # User story:
  # As the operator adding a widget to a full dashboard,
  # I want to be told it does not fit, not to see it dropped or stacked,
  # so that nothing is placed where the grid has no room.
  test "a full dashboard, a full grid and what is no grid size have no place" do
    forty = for n <- 1..40, do: item("due", "S", 1, 2 * n - 1)
    # Three free rows between two L, down to row 200: none holds an XL.
    gaps = for n <- 0..28, do: item("movers", "L", 1, 4 + 7 * n)

    assert Layout.first_free(forty, "S") == {:error, :too_many_items}
    assert Layout.first_free(gaps, "XL") == {:error, :no_room}
    assert Layout.first_free(gaps, "M") == {:ok, %{"col" => 1, "row" => 1}}

    for size <- ["full", "W", nil],
        do: assert(Layout.first_free([], size) == {:error, :unsupported_size}, inspect(size))
  end
end
