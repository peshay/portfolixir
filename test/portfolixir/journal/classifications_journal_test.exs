defmodule Portfolixir.ClassificationsJournalTest do
  # What the writes to a classification tree leave in the audit journal
  # (ADR-0017, FR-28). What an assignment, a bulk one and a move leave there
  # stands beside what they do, in classifications_test.exs; that the database
  # refuses a write without an actor in write_actor_test.exs and
  # append_only_test.exs.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use Portfolixir.DataCase, async: true, group: :builtin_classifications

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import Portfolixir.WorldFixtures, only: [category!: 2, create_security!: 1, tree!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Category

  # An entry as a row reads it: what was done to what, by whom, and `field`
  # before and after.
  defp read(entry, field) do
    {entry.operation, entry.resource_type, {entry.actor_type, entry.actor_label},
     {entry.before[field], entry.after[field]}}
  end

  # User story:
  # As an operator who organises securities into classification trees,
  # I want every change to a tree or a category recorded in the append-only
  # journal under who made it,
  # so that the taxonomy's history is attributable (FR-28 / NFR-2, ADR-0017).
  #
  # Acceptance criteria:
  # - A tree created, renamed and deleted leaves an entry each, on that tree,
  #   with the name before and after.
  # - So does a category created and recoloured.
  test "a tree's life is journaled under the actor of each write" do
    agent = Actor.api_token_rw("cls-token")
    mark = journal_mark()

    {:ok, tree} = Classifications.create_classification(agent, %{name: "Before"})

    {:ok, renamed} =
      Classifications.update_classification(Actor.owner_ui(), tree, %{name: "After"})

    {:ok, _} = Classifications.delete_classification(agent, renamed)
    entries = entries_since(mark)

    assert Enum.map(entries, &read(&1, "name")) == [
             {:create, "classification", {:api_token_rw, "cls-token"}, {nil, "Before"}},
             {:update, "classification", {:owner_ui, nil}, {"Before", "After"}},
             {:delete, "classification", {:api_token_rw, "cls-token"}, {"After", nil}}
           ]

    assert Enum.uniq(Enum.map(entries, & &1.resource_id)) == [to_string(tree.id)]
  end

  test "a category's creation and its colour are journaled under the actor of each write" do
    tree = tree!("Strategy")
    agent = Actor.api_token_rw("cls-token")
    mark = journal_mark()

    {:ok, category} =
      Classifications.create_category(agent, %{classification_id: tree.id, name: "Core"})

    {:ok, _} = Classifications.recolor_category(Actor.owner_ui(), category, "#123abc")
    entries = entries_since(mark)

    assert Enum.map(entries, &read(&1, "color")) == [
             {:create, "category", {:api_token_rw, "cls-token"}, {nil, nil}},
             {:update, "category", {:owner_ui, nil}, {nil, "#123abc"}}
           ]

    assert Enum.uniq(Enum.map(entries, & &1.resource_id)) == [to_string(category.id)]
  end

  # User story:
  # As an operator reading the journal,
  # I want a write that was refused, or had nothing to do, to leave no entry,
  # so that every entry is a change that happened.
  #
  # Acceptance criteria:
  # - A tree or a category without a name, and a security that is not filed
  #   taken out.
  # - A bulk assignment in which one security does not exist: the ones before
  #   it are not filed either.
  test "a write that changes nothing journals nothing" do
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    %{id: id} = create_security!(name: "One", ticker: "ONE")

    writers = [
      {"a tree without a name", &Classifications.create_classification(&1, %{name: ""})},
      {"a category without a name",
       &Classifications.create_category(&1, %{classification_id: tree.id, name: ""})},
      {"a bulk with an unknown security",
       &Classifications.assign_securities(&1, [id, 999_999_999], tree.id, core.id)}
    ]

    for {name, write} <- writers do
      mark = journal_mark()
      answer = write.(Actor.owner_ui())
      assert {name, match?({:error, %Ecto.Changeset{}}, answer)} == {name, true}
      assert {name, entries_since(mark)} == {name, []}
    end

    assert Classifications.get_assignment(id, tree.id) == nil

    mark = journal_mark()
    assert Classifications.unassign_security(Actor.owner_ui(), id, tree.id) == {:ok, 0}
    assert entries_since(mark) == []
  end

  # User story:
  # As an operator reading the journal,
  # I want the built-in trees journaled once, as the system's own write,
  # so that the seed that runs at every start never spams the audit trail.
  #
  # Acceptance criteria:
  # - The first seed journals each tree and each category under the seed's
  #   `system_job`; the second journals nothing.
  # - A built-in category without a colour gets its default back, journaled
  #   the same way.
  test "the seed journals what it writes under its own job, and only that" do
    seed = {:system_job, "builtin_seed"}
    mark = journal_mark()
    :ok = Classifications.ensure_builtins()

    categories = Repo.aggregate(Category, :count)

    assert Enum.frequencies_by(
             entries_since(mark),
             &{&1.operation, &1.resource_type, {&1.actor_type, &1.actor_label}}
           ) == %{
             {:create, "classification", seed} => 2,
             {:create, "category", seed} => categories
           }

    mark = journal_mark()
    :ok = Classifications.ensure_builtins()
    assert entries_since(mark) == []

    overwrite!(Repo.get_by!(Category, key: "equity"), color: nil)
    :ok = Classifications.ensure_builtins()

    assert Enum.map(entries_since(mark), &read(&1, "color")) ==
             [{:update, "category", seed, {nil, "#2563eb"}}]

    assert Repo.get_by!(Category, key: "equity").color == "#2563eb"
  end

  # The setting is the application's, but only its start reads it (#529), so a
  # change of it reaches no other test.
  test "the seed at the start runs only where its setting is on" do
    original = Application.get_env(:portfolixir, :seed_builtins_on_boot)
    on_exit(fn -> Application.put_env(:portfolixir, :seed_builtins_on_boot, original) end)
    seeded = fn -> Enum.map(Classifications.list_classifications(), & &1.key) end

    Application.put_env(:portfolixir, :seed_builtins_on_boot, false)
    assert :ok = Classifications.seed_builtins_on_boot()
    assert seeded.() == []

    Application.put_env(:portfolixir, :seed_builtins_on_boot, true)
    assert :ok = Classifications.seed_builtins_on_boot()
    assert seeded.() == ["asset_class", "currency"]
  end
end
