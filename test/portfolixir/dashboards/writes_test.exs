defmodule Portfolixir.Dashboards.WritesTest do
  # The context's writes of a dashboard (FR-60; ADR-0062 §2, §3, §8): a create,
  # a template's copy, a replace, an update of the name or the place in the
  # menu, a delete. Each is one journal entry under its actor; a write built on
  # an older lock_version is refused with the stored dashboard; at most 50
  # dashboards; a delete deletes nothing else. What a layout may hold is
  # layout_test.exs, a dashboard's own view own_scope_test.exs.
  #
  # group: :dashboards -- a create takes the transaction advisory lock that
  # counts the dashboards (`Portfolixir.LockTable` row 30), and a sandboxed
  # test never commits: two modules creating at once would wait on each other's
  # lock until the test ended. Every module that creates a dashboard joins this
  # group.
  use Portfolixir.DataCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, fill_menu!: 1, item: 4, item: 5]
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [view!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Derived.BlastRadius
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios

  defp owner, do: Actor.owner_ui()
  defp agent, do: Actor.api_token_rw("mcp")

  defp entries, do: Journal.list_entries(resource_type: "dashboard", order: :asc)

  # The menu as it reads: each name with its position.
  defp menu, do: Enum.map(Dashboards.list_dashboards(), &{&1.name, &1.position})

  # The replace a caller sends who read `dashboard`, with `more` beside it.
  defp replace(dashboard, layout, more \\ %{}, actor \\ agent()),
    do: Dashboards.replace_dashboard(actor, dashboard.id, replacement(dashboard, layout, more))

  defp replacement(dashboard, layout, more) do
    read = %{"name" => dashboard.name, "lock_version" => dashboard.lock_version}
    read |> Map.put("layout", layout) |> Map.merge(more)
  end

  # The operator's save of `dashboard` as it is stored, with `more` beside it,
  # at `place` in the menu.
  defp save_at(dashboard, place, more \\ %{}) do
    stored = Dashboards.get_dashboard(dashboard.id)
    attrs = replacement(stored, stored.layout, more)
    Dashboards.replace_dashboard(owner(), stored.id, attrs, place: place)
  end

  defp patch(dashboard, attrs), do: Dashboards.update_dashboard(agent(), dashboard.id, attrs)

  # What a refusal names: the stored dashboard's version when the write was
  # built on an older one, the fields it does not take or lacks, the bad item
  # of a layout with its reason, the field of a value, or the reason alone.
  defp refusal({:error, :stale, %Dashboard{lock_version: version}}), do: {:stale, version}
  defp refusal({:error, {kind, %{} = fields}}), do: {kind, Enum.sort(Map.keys(fields))}

  defp refusal({:error, %Ecto.Changeset{errors: [layout: {_message, meta}]}}),
    do: {:layout, meta[:index], meta[:reason]}

  defp refusal({:error, %Ecto.Changeset{errors: [{field, _message}]}}), do: field
  defp refusal({:error, reason}) when is_atom(reason), do: reason

  # User story:
  # As the operator, or the agent I run,
  # I want a dashboard I create stored with its layout at the end of the menu,
  # so that the menu shows it where I look for a new one.
  #
  # Acceptance criteria:
  # - A create stores the name (trimmed) and the normalized layout, one past
  #   the last position, lock_version 1.
  # - The menu's entries are the stored dashboards by position, with no
  #   template once one is stored.
  test "a create is stored at the end of the menu" do
    sent = Map.delete(item("due", "S", 1, 1), "settings")

    assert {:ok, %Dashboard{} = first} =
             Dashboards.create_dashboard(agent(), %{name: " Kurzfristig ", layout: [sent]})

    assert {first.name, first.position, first.lock_version, first.layout} ==
             {"Kurzfristig", 1, 1, [item("due", "S", 1, 1)]}

    second = dashboard!("Langfristig", [])

    assert Dashboards.list_dashboards() == [first, second]

    assert Dashboards.entries() ==
             for(dashboard <- [first, second], do: %{type: :dashboard, dashboard: dashboard})
  end

  # User story:
  # As the operator ordering the menu,
  # I want a new dashboard placed after the last one however the menu was
  # reordered and thinned,
  # so that a create never lands in the middle or on a taken place, and never
  # stores a position a move would refuse.
  #
  # Acceptance criteria:
  # - A create takes one past the highest position, across the gaps deletes
  #   leave, and at most the highest a move takes.
  # - Two dashboards may share a position; the menu then reads by id.
  test "a create goes one past the highest position, across gaps, up to the last" do
    [a, b, c] = for name <- ~w(A B C), do: dashboard!(name, [])
    assert menu() == [{"A", 1}, {"B", 2}, {"C", 3}]

    {:ok, _deleted} = Dashboards.delete_dashboard(owner(), b.id)
    {:ok, _moved} = patch(a, %{"position" => 40})
    dashboard!("D", [])
    assert menu() == [{"C", 3}, {"A", 40}, {"D", 41}]

    {:ok, _moved} = patch(c, %{"position" => 41})
    assert menu() == [{"A", 40}, {"C", 41}, {"D", 41}]

    {:ok, _moved} = patch(a, %{"position" => 10_000})
    dashboard!("E", [])
    assert menu() == [{"C", 41}, {"D", 41}, {"A", 10_000}, {"E", 10_000}]
  end

  # User story:
  # As the operator,
  # I want a limit of 50 dashboards,
  # so that a runaway agent cannot fill the menu without end.
  #
  # Acceptance criteria:
  # - The 50th create is stored; the 51st is refused and writes nothing,
  #   copies of a template included.
  test "a 51st dashboard is refused" do
    fill_menu!(49)
    dashboard!("The last", [])
    journaled = length(entries())

    for refused <- [
          Dashboards.create_dashboard(agent(), %{"name" => "One too many"}),
          Dashboards.copy_template(agent(), "overview", %{"name" => "Mein Überblick"})
        ],
        do: assert(refusal(refused) == :too_many_dashboards)

    assert length(Dashboards.list_dashboards()) == 50
    assert length(entries()) == journaled
  end

  # User story:
  # As the operator,
  # I want „Anpassen“ to copy a template into a dashboard of my own, and the
  # template to stay as shipped whatever I do with my copy,
  # so that „Anpassen“ always starts from the curated layout.
  #
  # Acceptance criteria:
  # - The copy stores the template's layout under the name given, or the
  #   template's title when none is given, and the template's key.
  # - Replacing and deleting the copies leaves the template unchanged, and it
  #   is never a row of its own.
  test "a template's copy is a dashboard of its own, the template stays as shipped" do
    {:ok, overview} = Templates.fetch("overview")

    copies =
      for {attrs, name} <- [{%{"name" => "Mein Überblick"}, "Mein Überblick"}, {%{}, "Overview"}] do
        assert {:ok, copy} = Dashboards.copy_template(owner(), "overview", attrs)
        assert {copy.name, copy.layout, copy.template_key} == {name, overview.layout, "overview"}
        {:ok, changed} = replace(copy, [item("due", "S", 1, 1)])
        changed
      end

    assert Dashboards.list_dashboards() == copies
    for copy <- copies, do: {:ok, _deleted} = Dashboards.delete_dashboard(owner(), copy.id)

    assert Dashboards.list_dashboards() == []
    assert Dashboards.fetch_template("overview") == {:ok, overview}
    assert hd(Dashboards.templates()) == overview
  end

  # User story (ADR-0062 §8):
  # As the agent the operator runs,
  # I want to rename a dashboard and move it in the menu, in one write or in
  # two, with or without the lock_version I read,
  # so that the menu reads as the operator wants it.
  #
  # Acceptance criteria:
  # - The name, trimmed, or the position, or both are stored; the other stays;
  #   lock_version rises by one.
  # - Without lock_version the write applies to the row as stored.
  # - An update that changes nothing, a name that differs by its padding alone
  #   among them, leaves the dashboard as it is.
  test "an update stores the name and the place in the menu, either or both" do
    dashboard = dashboard!("Erstes", [item("due", "S", 1, 1)])

    # {what is sent, the name, position and lock_version stored}, one after
    # the other.
    rows = [
      {%{"name" => " Kurz ", "position" => 5, "lock_version" => 1}, {"Kurz", 5, 2}},
      {%{name: "Lang"}, {"Lang", 5, 3}},
      {%{"position" => 1}, {"Lang", 1, 4}},
      {%{"position" => 10_000, "lock_version" => 4}, {"Lang", 10_000, 5}},
      {%{"name" => "Lang"}, {"Lang", 10_000, 5}},
      {%{"name" => " Lang "}, {"Lang", 10_000, 5}},
      {%{"position" => 10_000}, {"Lang", 10_000, 5}}
    ]

    for {sent, {name, position, lock_version}} <- rows do
      assert {:ok, updated} = patch(dashboard, sent)

      assert {sent, updated.name, updated.position, updated.lock_version} ==
               {sent, name, position, lock_version}

      assert updated.layout == dashboard.layout
      assert Dashboards.get_dashboard(dashboard.id) == updated
    end
  end

  # User story:
  # As the operator whose starters share one position,
  # I want a save to put my dashboard at the place in the menu I chose,
  # so that the one I read most comes first and `/` opens it.
  #
  # Acceptance criteria:
  # - With `place:` a replace puts the dashboard there in the menu's order
  #   (position, then id), from the last place to the first too, the others in
  #   their order after it; the menu is numbered from 1, no position twice.
  # - Only a dashboard whose position changes is written: one journal entry
  #   under the actor and a lock_version one higher each. The saved one's entry
  #   holds its name and its layout too.
  # - The place it already has, or none, writes and journals nothing, not even
  #   where two share a position.
  # - A save refused for its name, or as stale, moves nothing.
  test "a save puts the dashboard at its place in the menu and writes only what moves" do
    # As the starters' boot leaves the menu: three at position 1, and a gap
    # before the last.
    [_a, b, _c, d, e] =
      for {name, position} <- [{"A", 1}, {"B", 1}, {"C", 1}, {"D", 2}, {"E", 7}],
          do: overwrite!(dashboard!(name, []), position: position)

    tied = [{"A", 1}, {"B", 1}, {"C", 1}, {"D", 2}, {"E", 7}]
    created = length(entries())

    # The position each write since the last look moved a dashboard from and to.
    written = fn seen ->
      for entry <- Enum.drop(entries(), seen) do
        assert {entry.operation, entry.actor_type} == {:update, :owner_ui}
        assert entry.after["lock_version"] == entry.before["lock_version"] + 1
        {entry.after["name"], entry.before["position"], entry.after["position"]}
      end
    end

    assert {:ok, ^b} = save_at(b, 2)
    assert {:ok, ^b} = save_at(b, nil)
    assert refusal(save_at(e, 1, %{"name" => ""})) == :name
    assert refusal(save_at(e, 1, %{"lock_version" => 9})) == {:stale, 1}
    assert menu() == tied
    assert {Dashboards.menu_place(b.id), Dashboards.menu_place(e.id)} == {{2, 5}, {5, 5}}
    assert written.(created) == []

    layout = [item("due", "S", 1, 1)]
    assert {:ok, first} = save_at(e, 1, %{"name" => "First", "layout" => layout})
    assert {first.name, first.layout, first.position} == {"First", layout, 1}
    assert Dashboards.get_dashboard(e.id) == first
    assert menu() == [{"First", 1}, {"A", 2}, {"B", 3}, {"C", 4}, {"D", 5}]

    assert Enum.sort(written.(created)) ==
             [{"A", 1, 2}, {"B", 1, 3}, {"C", 1, 4}, {"D", 2, 5}, {"First", 7, 1}]

    journaled = length(entries())
    assert {:ok, %{position: 4}} = save_at(d, 4)
    assert menu() == [{"First", 1}, {"A", 2}, {"B", 3}, {"D", 4}, {"C", 5}]
    assert Enum.sort(written.(journaled)) == [{"C", 4, 5}, {"D", 5, 4}]
  end

  # User story:
  # As the operator editing a dashboard while my agent edits it too,
  # I want a write built on an older read refused with what is stored,
  # so that neither my edit nor the agent's is lost unseen (ADR-0062 §2).
  #
  # Acceptance criteria:
  # - A replace stores the name and the layout and raises lock_version by one.
  # - A replace, or an update that names one, on a lock_version read before
  #   another replace, a rename or a move answers {:error, :stale, stored}, the
  #   dashboard as that write left it; it writes and journals nothing.
  test "a write built on an older lock_version is refused with the stored dashboard" do
    read = dashboard!("Mine", [item("due", "S", 1, 1)])

    # Each write is the one the next caller did not see.
    writes = [
      fn stored -> replace(stored, [item("due", "S", 4, 2)], %{"name" => "Moved"}, owner()) end,
      fn stored -> patch(stored, %{"name" => "Renamed"}) end,
      fn stored -> patch(stored, %{"position" => 9}) end
    ]

    last =
      Enum.reduce(writes, read, fn write, before ->
        assert {:ok, stored} = write.(before)
        assert stored.lock_version == before.lock_version + 1
        journaled = length(entries())

        assert replace(before, [item("due", "S", 7, 3)]) == {:error, :stale, stored}

        assert patch(before, %{"name" => "Lost", "lock_version" => before.lock_version}) ==
                 {:error, :stale, stored}

        assert Dashboards.get_dashboard(read.id) == stored
        assert length(entries()) == journaled
        stored
      end)

    assert {last.name, last.position, last.layout} == {"Renamed", 9, [item("due", "S", 4, 2)]}
  end

  # User story:
  # As the operator reading the journal,
  # I want exactly one entry per stored write, under the writer who made it,
  # so that the journal says who changed a dashboard, and only when one changed.
  #
  # Acceptance criteria:
  # - A template's copy, a create, a replace, a rename, a move and a delete,
  #   each by another actor than the one before, journal one entry each, with
  #   the row before and after it.
  # - A replace and an update that change nothing journal nothing.
  test "one journal entry per write under its actor, none for one that changes nothing" do
    other = Actor.api_token_rw("second")
    layout = [item("due", "S", 1, 1)]

    {:ok, copy} = Dashboards.copy_template(owner(), "overview", %{})
    {:ok, made} = Dashboards.create_dashboard(agent(), %{"name" => "Made"})
    {:ok, made} = replace(made, layout, %{"name" => "Changed"}, other)
    {:ok, made} = Dashboards.update_dashboard(owner(), made.id, %{"name" => "Renamed"})
    {:ok, made} = Dashboards.update_dashboard(agent(), made.id, %{"position" => 5})
    {:ok, ^made} = replace(made, layout)
    {:ok, ^made} = patch(made, %{"name" => "Renamed"})
    {:ok, _deleted} = Dashboards.delete_dashboard(other, copy.id)

    seen = fn row -> row && {row["name"], row["position"], row["lock_version"]} end

    assert Enum.map(
             entries(),
             &{&1.operation, &1.actor_type, &1.actor_label, &1.resource_id, seen.(&1.before),
              seen.(&1.after)}
           ) == [
             {:create, :owner_ui, nil, "#{copy.id}", nil, {"Overview", 1, 1}},
             {:create, :api_token_rw, "mcp", "#{made.id}", nil, {"Made", 2, 1}},
             {:update, :api_token_rw, "second", "#{made.id}", {"Made", 2, 1}, {"Changed", 2, 2}},
             {:update, :owner_ui, nil, "#{made.id}", {"Changed", 2, 2}, {"Renamed", 2, 3}},
             {:update, :api_token_rw, "mcp", "#{made.id}", {"Renamed", 2, 3}, {"Renamed", 5, 4}},
             {:delete, :api_token_rw, "second", "#{copy.id}", {"Overview", 1, 1}, nil}
           ]

    assert Enum.at(entries(), 2).before["layout"] == []
    assert Enum.at(entries(), 2).after["layout"] == layout
  end

  # User story:
  # As the operator, or the agent I run, correcting a write,
  # I want a refused one to name what is wrong with it and to change nothing,
  # so that I can send it again.
  #
  # Acceptance criteria:
  # - A key a write does not take and a field it lacks are named; so are a bad
  #   name, layout, position and lock_version, and a place in the menu that is
  #   none of the stored dashboards' (here 1 alone).
  # - A dashboard and a template that do not exist are not found.
  # - No refused write leaves a row, a change or a journal entry.
  test "a refused write names what is wrong with it and writes nothing" do
    stored = dashboard!("Mine", [item("due", "S", 1, 1)])
    journaled = length(entries())

    create = &Dashboards.create_dashboard(agent(), &1)
    copy = &Dashboards.copy_template(agent(), &1, &2)
    layout = [item("due", "S", 4, 1)]
    overlap = [item("due", "S", 1, 1), item("due", "S", 2, 1)]
    unknown_kind = [item("due", "S", 1, 1), item("nope", "S", 4, 1)]
    gone = %{stored | id: stored.id + 1_000}
    no_position = [0, -1, 10_001, 10 ** 30, "2", 2.0, 1.5, nil]
    no_version = [0, -1, "1", 1.0, nil, 9_223_372_036_854_775_808, 10 ** 30]

    rows =
      [
        {"create, long name", create.(%{"name" => String.duplicate("x", 61)}), :name},
        {"create, no name", create.(%{"name" => ""}), :name},
        {"create, bad item", create.(%{"name" => "X", "layout" => unknown_kind}),
         {:layout, 1, :unknown_kind}},
        {"create, position", create.(%{"name" => "X", "position" => 1}),
         {:unknown_fields, ["position"]}},
        {"create, version", create.(%{"name" => "X", "lock_version" => 9}),
         {:unknown_fields, ["lock_version"]}},
        {"copy, long name", copy.("overview", %{"name" => String.duplicate("x", 61)}), :name},
        {"copy, layout", copy.("overview", %{"layout" => []}), {:unknown_fields, ["layout"]}},
        {"copy, position", copy.("overview", %{"position" => 1}),
         {:unknown_fields, ["position"]}},
        {"replace, overlap", replace(stored, overlap), {:layout, 1, :overlap}},
        {"replace, position", replace(stored, layout, %{"position" => 4}),
         {:unknown_fields, ["position"]}},
        {"replace, name alone",
         Dashboards.replace_dashboard(agent(), stored.id, %{"name" => "X"}),
         {:missing_fields, ["layout", "lock_version"]}},
        {"replace, place among the fields", replace(stored, layout, %{"place" => 1}),
         {:unknown_fields, ["place"]}},
        {"replace, no such", replace(gone, layout), :not_found},
        {"update, nothing", patch(stored, %{"lock_version" => 1}),
         {:missing_fields, ["name", "position", "view_id"]}},
        {"update, layout", patch(stored, %{"name" => "X", "layout" => []}),
         {:unknown_fields, ["layout"]}},
        {"update, one of two bad", patch(stored, %{"name" => "X", "position" => 0}), :position},
        {"update, no such", patch(gone, %{"name" => "X"}), :not_found},
        {"delete, no such", Dashboards.delete_dashboard(agent(), gone.id), :not_found},
        {"dry run, no such", Dashboards.dry_run_delete_dashboard(agent(), gone.id), :not_found}
      ] ++
        for(
          key <- ["performance", "Overview", "overview ", :overview, nil, 1, ""],
          do: {{"copy", key}, copy.(key, %{}), :not_found}
        ) ++
        for(
          name <- ["", nil, "Two\nlines", "Nul\0"],
          do: {{"update, name", name}, patch(stored, %{"name" => name}), :name}
        ) ++
        for(
          position <- no_position,
          do: {{"update", position}, patch(stored, %{"position" => position}), :position}
        ) ++
        for(
          place <- [0, -1, 2, 10 ** 30, "1", 1.0],
          do:
            {{"replace, place", place}, save_at(stored, place, %{"layout" => layout}),
             {:invalid_fields, ["place"]}}
        ) ++
        for(
          version <- no_version,
          write <- [
            replace(stored, layout, %{"lock_version" => version}),
            patch(stored, %{"name" => "X", "lock_version" => version})
          ],
          do: {{"version", version}, write, :lock_version}
        )

    for {what, answer, named} <- rows, do: assert({what, refusal(answer)} == {what, named})

    assert Dashboards.list_dashboards() == [stored]
    assert length(entries()) == journaled
  end

  # User story:
  # As the operator removing a dashboard,
  # I want its dry run to say that nothing else is deleted, and the delete to
  # keep that word,
  # so that I know a dashboard takes no figure, view or other dashboard with
  # it (ADR-0062 §8).
  #
  # Acceptance criteria:
  # - The dry run names one row of one kind, the dashboard, and writes and
  #   journals nothing.
  # - The delete removes the row; the other dashboard stays.
  test "a delete deletes the dashboard alone, and its dry run says so" do
    keep = dashboard!("Keep", [])
    gone = dashboard!("Gone", [item("due", "S", 1, 1)])

    assert Dashboards.dry_run_delete_dashboard(agent(), gone.id) ==
             {:ok, %{dashboards: %{count: 1, ids: [gone.id]}}}

    assert Dashboards.list_dashboards() == [keep, gone]
    assert length(entries()) == 2

    assert {:ok, %Dashboard{id: id}} = Dashboards.delete_dashboard(agent(), gone.id)
    assert id == gone.id
    assert Dashboards.list_dashboards() == [keep]
  end

  # User story (ADR-0062 §2, "the next save drops the stale id"; the
  # reconciliation with "nothing is repaired silently"):
  # As the operator who deleted a view a dashboard's widget named,
  # I want my next save of that dashboard to go through and drop the id
  # that went stale, while an id that never named a view is still refused,
  # so that a deleted view does not lock the dashboard against every edit.
  #
  # Acceptance criteria:
  # - The view's delete rewrites no layout, and a rename, which sends none,
  #   leaves the stale id where it is.
  # - A replace that resends the item, alone or beside another it moves, stores
  #   it without its view_id.
  # - A replace naming a view_id that is not in the stored layout and names
  #   no view is refused, naming the item; a create naming one is refused.
  test "a stale view_id already stored is dropped on the next save; a new unknown one is refused" do
    view = view!("Synthetic Short", :all)
    pinned = item("movers", "L", 1, 1, %{"view_id" => view.id, "period" => "1m"})
    dropped = item("movers", "L", 1, 1, %{"period" => "1m"})
    dashboard = dashboard!("Pinned", [pinned, item("due", "S", 7, 1)])
    alone = dashboard!("Alone", [pinned])
    {:ok, _deleted} = Buckets.delete_view(owner(), view)

    assert {:ok, renamed} = patch(dashboard, %{"name" => "Renamed"})
    assert renamed.layout == dashboard.layout

    assert {:ok, saved} = replace(renamed, [pinned, item("due", "S", 10, 1)])
    assert saved.layout == [dropped, item("due", "S", 10, 1)]
    assert Dashboards.get_dashboard(dashboard.id) == saved

    assert {:ok, %{layout: [^dropped]}} = replace(alone, [pinned])

    never = item("movers", "L", 1, 1, %{"view_id" => view.id + 1_000})
    unknown = &{:layout, &1, :unknown_view}

    assert refusal(replace(saved, [item("due", "S", 7, 1), never])) == unknown.(1)
    # The save dropped the id, so it is no longer one the dashboard holds.
    assert refusal(replace(saved, [pinned])) == unknown.(0)

    assert refusal(Dashboards.create_dashboard(agent(), %{"name" => "New", "layout" => [pinned]})) ==
             unknown.(0)
  end

  # User story (ADR-0062 §2):
  # As the operator whose dashboard holds a widget a later release no
  # longer registers,
  # I want my next pin, catalogue add or save to go through and drop that
  # widget, as a deleted view's id is dropped, while a kind I send that was
  # never stored is still refused,
  # so that one retired kind does not lock the dashboard against every
  # edit.
  #
  # Acceptance criteria:
  # - A replace resending the stored layout with one item changed (a pin)
  #   stores it without the unregistered item.
  # - The catalogue's add (the stored layout plus one item, placed where
  #   the dropped item stood) goes through: the dropped item meets no
  #   overlap.
  # - A later bad item's refusal still names its place in the list sent.
  # - A replace naming an unregistered kind the stored layout does not hold
  #   is refused (unknown_kind, its index); a create naming one is refused.
  test "a stored item whose kind is no longer registered is dropped on the next save" do
    movers = item("movers", "L", 1, 1)
    pinned = item("movers", "L", 1, 1, %{"period" => "1w"})
    gone = item("gone_kind", "S", 7, 1)
    added = item("due", "S", 7, 1)

    # As a later release finds a layout this one stored.
    holding = fn name -> overwrite!(dashboard!(name, []), layout: [movers, gone]) end

    # {what is sent, the layout sent, the layout stored or the refusal}
    rows = [
      {"a pin", [pinned, gone], [pinned]},
      {"an add in its place", [movers, gone, added], [movers, added]},
      {"a bad item behind it", [movers, gone, %{added | "size" => "L"}],
       {:layout, 2, :unsupported_size}},
      {"a kind never stored", [movers, %{gone | "kind" => "never_kind"}],
       {:layout, 1, :unknown_kind}}
    ]

    for {what, sent, answer} <- rows do
      result =
        case replace(holding.(what), sent) do
          {:ok, saved} -> saved.layout
          refused -> refusal(refused)
        end

      assert {what, result} == {what, answer}
    end

    assert refusal(Dashboards.create_dashboard(agent(), %{"name" => "New", "layout" => [gone]})) ==
             {:layout, 0, :unknown_kind}
  end

  # User story (ADR-0062's amendment of 2026-11-25, point 2):
  # As the agent asking the server to make room on a dashboard that still
  # holds a widget of a retired kind,
  # I want `arranged_index` to name the item in the layout I send, the
  # retired one before it counted as I sent it,
  # so that the arrangement holds the widget I changed, not its neighbour.
  #
  # Acceptance criteria:
  # - With the retired item first, `arranged_index: 1` arranges around the
  #   item sent at index 1, as the same request does without the retired item
  #   at index 0, and the retired item is dropped.
  # - An `arranged_index` naming the retired item, first or last, is refused
  #   naming the field, and nothing is written.
  test "the arranged index counts a retired item before it; naming a retired one is refused" do
    gone = item("gone_kind", "S", 1, 9)
    movers = item("movers", "L", 7, 1)
    crashes = item("crashes", "L", 1, 5)
    # Tops und Flops dropped onto Crashes im Vergleich, which moves on.
    moved = item("movers", "L", 1, 5)
    arranged = [moved, item("crashes", "L", 7, 1)]

    holding = fn name, layout -> overwrite!(dashboard!(name, []), layout: layout) end
    push = fn index -> %{"arrange" => "push", "arranged_index" => index} end

    first = holding.("Retired first", [gone, movers, crashes])
    last = holding.("Retired last", [movers, crashes, gone])

    for {dashboard, sent, index} <- [
          {first, [gone, moved, crashes], 0},
          {last, [moved, crashes, gone], 2}
        ] do
      assert {:error, {:invalid_fields, %{"arranged_index" => [message]}}} =
               replace(dashboard, sent, push.(index))

      assert message =~ "retired kind"
      assert Dashboards.get_dashboard(dashboard.id) == dashboard
    end

    twin = dashboard!("Twin", [movers, crashes])
    assert {:ok, %{layout: ^arranged}} = replace(twin, [moved, crashes], push.(0))
    assert {:ok, %{layout: ^arranged}} = replace(first, [gone, moved, crashes], push.(1))
  end

  # User story (ADR-0062's amendment of 2026-11-25, point 2; I58):
  # As the agent asking the server to make room for the item I changed,
  # I want the arrangement to move only what I sent well, when I asked for it,
  # so that no layout is rearranged I did not ask for and none is repaired.
  #
  # Acceptance criteria:
  # - Without `arrange` an overlap is refused as ever.
  # - `arrange` other than "push", one of the two keys without the other, and
  #   an index that names no item of the layout sent are refused by field.
  # - A bad item is refused at its own index, as without `arrange`.
  # - A layout with no place up to row 200 for what must move is refused at
  #   the item arranged.
  test "an arrangement asked for wrongly, or without room, is refused" do
    # Snapshots, widened to M, moved down onto Tops und Flops.
    sent = [item("snapshots", "M", 1, 3), item("movers", "L", 1, 3), item("crashes", "L", 7, 3)]
    last_row = [item("performance", "XL", 1, 200), item("movers", "L", 1, 200)]
    stored = dashboard!("Arranged", [])
    push = %{"arrange" => "push", "arranged_index" => 0}

    rows =
      [
        {sent, %{}, {:layout, 1, :overlap}},
        {sent, %{push | "arrange" => "always"}, {:invalid_fields, ["arrange"]}},
        {sent, %{push | "arrange" => true}, {:invalid_fields, ["arrange"]}},
        {sent, %{"arranged_index" => 0}, {:invalid_fields, ["arrange"]}},
        {sent, %{"arrange" => "push"}, {:invalid_fields, ["arranged_index"]}},
        {sent ++ [item("nonsense", "S", 1, 9)], push, {:layout, 3, :unknown_kind}},
        {last_row, push, {:layout, 0, :no_room}}
      ] ++
        for(
          index <- [3, -1, "0"],
          do: {sent, %{push | "arranged_index" => index}, {:invalid_fields, ["arranged_index"]}}
        )

    for {layout, asked, named} <- rows,
        do: assert({asked, refusal(replace(stored, layout, asked))} == {asked, named})

    assert Dashboards.list_dashboards() == [stored]
    assert length(entries()) == 1
  end

  # User story (ADR-0062 §2, "a dashboard is arrangement, not data"):
  # As the operator pinning a widget's period, saving an edit, or the agent
  # putting a layout,
  # I want the write to leave every derived basis where it was,
  # so that the remembered walks, bands and comparisons the default period
  # was warmed with are still served after it, not discarded and
  # recomputed for a write no figure reads.
  #
  # Acceptance criteria:
  # - A dashboard's radius is :none, a write that bumps no basis: not the
  #   empty list, which bumps the global basis (a setting such as the crash
  #   benchmark still needs that); its securities radius is [].
  # - A create, a template's copy, a replace (a pin), an update and a delete
  #   leave the global basis and a portfolio's basis unchanged, each still
  #   journaled.
  test "a dashboard's write moves no derived figure and bumps no basis" do
    assert BlastRadius.for_write("dashboard", %Dashboard{}) == :none
    assert BlastRadius.securities_for_write("dashboard", %Dashboard{}) == []

    {:ok, portfolio} =
      Portfolios.create_portfolio(owner(), %{name: "Synthetic Basis", base_currency_code: "EUR"})

    bases = fn ->
      for basis <- [DataVersion.global_basis(), DataVersion.portfolio_basis(portfolio.id)],
          do: DataVersion.current(basis)
    end

    before = bases.()

    dashboard = dashboard!("Basis", [item("movers", "L", 1, 1)])
    {:ok, copy} = Dashboards.copy_template(agent(), "overview", %{})
    {:ok, pinned} = replace(dashboard, [item("movers", "L", 1, 1, %{"period" => "1w"})])
    {:ok, _updated} = patch(pinned, %{"name" => "Renamed", "position" => 5})
    {:ok, _deleted} = Dashboards.delete_dashboard(agent(), copy.id)

    assert bases.() == before
    assert length(entries()) == 5
  end
end
