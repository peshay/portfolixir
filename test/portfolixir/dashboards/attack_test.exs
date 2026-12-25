defmodule Portfolixir.Dashboards.AttackTest do
  # Sprint 31 D1's attack lens (ADR-0062 §2, §3; the plan's D-8 point 10): the
  # journal's one entry per write and none per refusal, a stale lock_version
  # after a rename or a reposition, and the template never stored. Written by
  # a reviewer who did not write the context, to break it.
  #
  # group: :dashboards -- a create takes the transaction advisory lock that
  # counts the dashboards (`Portfolixir.LockTable` row 30). Every name is
  # synthetic.
  use Portfolixir.DataCase, async: true, group: :dashboards

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Journal

  defp agent, do: Actor.api_token_rw("mcp")

  defp item(kind, size, col, row, extra \\ %{}),
    do: Map.merge(%{"kind" => kind, "size" => size, "col" => col, "row" => row}, extra)

  defp entries, do: Journal.list_entries(resource_type: "dashboard", order: :asc)

  defp create!(name, layout \\ []) do
    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => name, "layout" => layout})

    dashboard
  end

  # User story:
  # As the operator who deleted a view a dashboard named,
  # I want a new save that names the deleted view refused,
  # so that no layout is written naming a view that is gone.
  #
  # Acceptance criteria:
  # - A layout naming a live view is stored; once the view is deleted, the
  #   stored layout keeps its id (no cascade rewrites a layout, §2).
  # - A rename and a reposition of that dashboard still pass: they do not
  #   resend the layout.
  test "a deleted view leaves the stored id dangling; a rename still passes" do
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{"name" => "Synthetic Short"})
    pinned = item("movers", "L", 1, 1, %{"settings" => %{"view_id" => view.id}})
    dashboard = create!("With a view", [pinned])

    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), view)

    assert %Dashboard{layout: [%{"settings" => %{"view_id" => stale}}]} =
             Dashboards.get_dashboard(dashboard.id)

    assert stale == view.id

    assert {:error, %{index: 0, field: "settings.view_id", reason: :unknown_view}} =
             Layout.validate([pinned])

    assert {:ok, %Dashboard{lock_version: 2}} =
             Dashboards.rename_dashboard(agent(), dashboard.id, "Renamed")

    assert {:ok, %Dashboard{lock_version: 3}} =
             Dashboards.reposition_dashboard(agent(), dashboard.id, 7)
  end

  # User story:
  # As the operator whose dashboard my agent renames,
  # I want a replace built on the lock_version I read before the rename
  # refused, with the renamed dashboard,
  # so that my replace never silently sets back the agent's rename.
  #
  # Acceptance criteria:
  # - A rename and a reposition each raise lock_version by one; a replace
  #   on the lock_version read before either is stale, answering the stored
  #   dashboard with the new name and position.
  # - The stale replace writes and journals nothing.
  # - An unchanged rename writes and journals nothing, and leaves the
  #   lock_version.
  test "a replace read before a rename or a reposition is stale" do
    dashboard = create!("Original", [item("due", "S", 1, 1)])
    replace = %{"name" => "Original", "layout" => [item("due", "S", 4, 1)], "lock_version" => 1}

    assert {:ok, %Dashboard{lock_version: 2}} =
             Dashboards.rename_dashboard(agent(), dashboard.id, "Agent's name")

    before = length(entries())

    assert {:error, :stale, %Dashboard{name: "Agent's name", lock_version: 2}} =
             Dashboards.replace_dashboard(Actor.owner_ui(), dashboard.id, replace)

    assert {:ok, %Dashboard{lock_version: 3, position: 9}} =
             Dashboards.reposition_dashboard(agent(), dashboard.id, 9)

    assert {:error, :stale, %Dashboard{position: 9, lock_version: 3}} =
             Dashboards.replace_dashboard(
               Actor.owner_ui(),
               dashboard.id,
               Map.put(replace, "lock_version", 2)
             )

    assert length(entries()) == before + 1

    assert %Dashboard{name: "Agent's name", layout: [%{"col" => 1}]} =
             Dashboards.get_dashboard(dashboard.id)

    assert {:ok, %Dashboard{lock_version: 3}} =
             Dashboards.rename_dashboard(agent(), dashboard.id, " Agent's name ")

    assert length(entries()) == before + 1
  end

  # User story:
  # As the operator reading the journal,
  # I want exactly one entry per stored write, under the writer who made
  # it, and none for a write that was refused,
  # so that the journal says who changed a dashboard, and only when one
  # changed.
  #
  # Acceptance criteria:
  # - A template's copy, a create, a replace, a rename, a reposition and a
  #   delete, each by a different actor, journal one entry each under it.
  # - A refused create (name, layout), template copy, replace (stale, a bad
  #   lock_version of any type, a missing field), rename, reposition (0,
  #   negative, past the cap, a string, a float, nil) and a delete's dry run
  #   journal nothing and leave the row as it was.
  test "one journal entry per write under its actor, none per refusal" do
    owner = Actor.owner_ui()
    rw = agent()
    other = Actor.api_token_rw("second")

    {:ok, copy} = Dashboards.copy_template(owner, "overview", %{})
    {:ok, made} = Dashboards.create_dashboard(rw, %{"name" => "Made"})

    {:ok, made} =
      Dashboards.replace_dashboard(other, made.id, %{
        "name" => "Made",
        "layout" => [item("due", "S", 1, 1)],
        "lock_version" => 1
      })

    {:ok, made} = Dashboards.rename_dashboard(owner, made.id, "Renamed")
    {:ok, made} = Dashboards.reposition_dashboard(rw, made.id, 5)
    {:ok, _} = Dashboards.delete_dashboard(other, copy.id)

    assert Enum.map(entries(), &{&1.operation, &1.actor_type, &1.actor_label}) == [
             {:create, :owner_ui, nil},
             {:create, :api_token_rw, "mcp"},
             {:update, :api_token_rw, "second"},
             {:update, :owner_ui, nil},
             {:update, :api_token_rw, "mcp"},
             {:delete, :api_token_rw, "second"}
           ]

    counted = length(entries())
    stored = Dashboards.get_dashboard(made.id)

    refused = [
      fn -> Dashboards.create_dashboard(rw, %{"name" => ""}) end,
      fn -> Dashboards.create_dashboard(rw, %{"name" => "X", "layout" => [%{}]}) end,
      fn -> Dashboards.copy_template(rw, "overview", %{"name" => String.duplicate("x", 61)}) end,
      fn -> Dashboards.copy_template(rw, "overview", %{"layout" => []}) end,
      fn -> Dashboards.copy_template(rw, "no-such-template", %{}) end,
      fn -> Dashboards.rename_dashboard(rw, made.id, "Bad\u0000") end,
      fn -> Dashboards.rename_dashboard(rw, made.id, nil) end,
      fn -> Dashboards.rename_dashboard(rw, made.id + 1_000, "Gone") end
    ]

    replaces =
      for version <- [1, 2, 0, -1, "4", 4.0, nil, 10 ** 30] do
        fn ->
          Dashboards.replace_dashboard(rw, made.id, %{
            "name" => "Other",
            "layout" => [],
            "lock_version" => version
          })
        end
      end

    missing = fn ->
      Dashboards.replace_dashboard(rw, made.id, %{"name" => "Other", "layout" => []})
    end

    positions =
      for position <- [0, -1, Dashboard.max_position() + 1, "2", 2.0, nil, 10 ** 30] do
        fn -> Dashboards.reposition_dashboard(rw, made.id, position) end
      end

    for write <- refused ++ replaces ++ [missing | positions] do
      assert refused?(write.())
    end

    assert {:ok, %{dashboards: %{count: 1}}} = Dashboards.dry_run_delete_dashboard(rw, made.id)

    assert length(entries()) == counted
    assert Dashboards.get_dashboard(made.id) == stored
  end

  # {:error, :stale, stored} is a refusal of three elements; every other
  # refusal is a pair.
  defp refused?({:error, _reason}), do: true
  defp refused?({:error, _reason, _detail}), do: true
  defp refused?(_written), do: false

  # User story:
  # As the operator,
  # I want the template „Überblick“ to stay as shipped whatever I do with
  # my copy,
  # so that „Anpassen“ always starts from the curated layout.
  #
  # Acceptance criteria:
  # - Copying it stores a dashboard; replacing, renaming and deleting the
  #   copy leave the template's layout unchanged, and the template is never
  #   a row of its own.
  # - An unknown, a differently cased or a non-string key is not found,
  #   and writes nothing.
  # - A copy takes a name only; a stray key is refused by name.
  test "the template is never stored and never changed by its copy" do
    {:ok, shipped} = Dashboards.fetch_template("overview")

    {:ok, copy} = Dashboards.copy_template(agent(), "overview", %{"name" => "Mine"})

    {:ok, copy} =
      Dashboards.replace_dashboard(agent(), copy.id, %{
        "name" => "Mine",
        "layout" => [item("due", "S", 1, 1)],
        "lock_version" => copy.lock_version
      })

    {:ok, _} = Dashboards.delete_dashboard(agent(), copy.id)

    assert Dashboards.fetch_template("overview") == {:ok, shipped}
    assert hd(Templates.templates()) == shipped
    assert Dashboards.list_dashboards() == []

    for key <- ["Overview", "overview ", :overview, nil, 1, ""] do
      assert Dashboards.copy_template(agent(), key, %{}) == {:error, :not_found}
    end

    assert {:error, {:unknown_fields, %{"position" => [_]}}} =
             Dashboards.copy_template(agent(), "overview", %{"position" => 1})

    assert Dashboards.list_dashboards() == []
  end

  # User story:
  # As the operator ordering the menu,
  # I want a new dashboard placed after the last one however the menu was
  # reordered and thinned,
  # so that a create never lands in the middle or on a taken place.
  #
  # Acceptance criteria:
  # - After deletes leave gaps, a create takes one past the highest stored
  #   position.
  # - A reposition to the cap is accepted; one past it, 0 or a negative
  #   number is refused and moves nothing.
  # - Two dashboards may share a position; the menu then reads by id.
  test "a create goes one past the highest position, across gaps" do
    [a, b, c] = for name <- ~w(A B C), do: create!(name)
    {:ok, _} = Dashboards.delete_dashboard(agent(), b.id)
    {:ok, _} = Dashboards.reposition_dashboard(agent(), a.id, 40)

    d = create!("D")
    assert d.position == 41

    {:ok, _} = Dashboards.reposition_dashboard(agent(), c.id, 41)
    assert Enum.map(Dashboards.list_dashboards(), & &1.name) == ["A", "C", "D"]

    assert {:ok, %Dashboard{position: max}} =
             Dashboards.reposition_dashboard(agent(), c.id, Dashboard.max_position())

    assert max == Dashboard.max_position()

    for position <- [0, -5, Dashboard.max_position() + 1] do
      assert {:error, %Ecto.Changeset{}} =
               Dashboards.reposition_dashboard(agent(), c.id, position)
    end

    assert Dashboards.get_dashboard(c.id).position == Dashboard.max_position()
  end
end
