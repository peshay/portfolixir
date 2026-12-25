defmodule Portfolixir.ClassificationsTest do
  # The trees that sort the securities: the two built-in ones, derived from a
  # security's class and currency, and the operator's own. The parent rules
  # stand in classifications/category_parent_test.exs, what a write or a seed
  # leaves in the journal in journal/classifications_journal_test.exs.
  #
  # group: :builtin_classifications -- the async modules that seed the
  # built-in trees never run at the same time (#1047). The seed inserts the
  # "asset_class" and "currency" classifications, whose key is unique
  # (classifications_key_index), and a sandboxed test never commits: a
  # module seeding beside another one waited on the other's uncommitted row
  # until that test ended. The key is the seed's, so no fixture of a test's
  # own avoids it. ExUnit starts a group once every ungrouped async module has
  # been dispatched: the group's modules run one at a time near the end of
  # the async phase, beside the async modules still running then, where
  # `async: false` would run each after the async phase, alone.
  use Portfolixir.DataCase, async: true, group: :builtin_classifications

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [assign!: 2, category!: 2, category!: 3, create_security!: 1, tree!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Category
  alias Portfolixir.Classifications.Classification
  alias Portfolixir.Interleave

  defp security!(name, class \\ "equity"),
    do: create_security!(name: name, ticker: nil, currency: "USD", asset_class: class)

  # Where a tree files each security: `{security id, category}`, the category
  # by its key or, in a tree of the operator's own, by its name.
  defp filed(%{id: tree_id}) do
    tree = Enum.find(Classifications.list_trees(), &(&1.classification.id == tree_id))
    names = Map.new(tree.categories, &{&1.id, &1.key || &1.name})
    Enum.sort(for row <- tree.assignments, do: {row.security_id, names[row.category_id]})
  end

  # User story:
  # As a portfolio maintainer (and the LLM over MCP),
  # I want the asset-class and the currency tree there from the start and
  # filled from what each security says of itself,
  # so that I can organise holdings like folders without hand-maintaining the
  # groupings I can already derive.
  #
  # Acceptance criteria:
  # - Each security is filed by its class and by its currency.
  # - Every class a security can have is in the tree, and nothing else but the
  #   two groups. The certificates and the leverage products stand under a
  #   group each; every other class is a root.
  # - Every class has a colour of its own.
  # - A second seed changes nothing.
  test "the built-in trees file each security by its class and its currency" do
    :ok = Classifications.ensure_builtins()
    share = security!("Arbolia")
    trees = Classifications.list_trees()

    assert [
             %{classification: %{key: "asset_class", name: "Asset class", built_in: true}},
             %{classification: %{key: "currency", built_in: true}}
           ] = trees

    [classes, currencies] = trees
    assert filed(classes.classification) == [{share.id, "equity"}]
    assert filed(currencies.classification) == [{share.id, "USD"}]

    keys = Map.new(classes.categories, &{&1.id, &1.key})

    assert Enum.group_by(classes.categories, &keys[&1.parent_id], & &1.key) == %{
             nil =>
               ~w(equity etf fund government_bond bond crypto commodity index leverage_products
                  investment_products other),
             "leverage_products" => ~w(warrant knock_out factor_certificate),
             "investment_products" =>
               ~w(discount_certificate bonus_certificate express_certificate reverse_convertible)
           }

    groups = ~w(leverage_products investment_products)
    assert Enum.sort(Map.values(keys) -- groups) == Enum.sort(AssetClasses.codes())

    colors = Map.new(classes.categories, &{&1.key, &1.color})
    assert colors["equity"] == "#2563eb"
    assert length(Enum.uniq(Map.values(colors))) == map_size(colors)
    refute nil in Map.values(colors)

    :ok = Classifications.ensure_builtins()
    assert Classifications.list_trees() == trees
  end

  # User story:
  # As a portfolio maintainer,
  # I want the shape of a built-in tree and what it files locked,
  # so that no edit contradicts what the securities say of themselves.
  test "a built-in tree refuses every write but a colour" do
    :ok = Classifications.ensure_builtins()
    share = security!("Arbolia")
    tree = Classifications.get_classification_by_key("asset_class")
    bond = Repo.get_by!(Category, key: "bond")
    before = Classifications.list_trees()

    writers = [
      {"rename the tree", &Classifications.update_classification(&1, tree, %{name: "X"})},
      {"delete the tree", &Classifications.delete_classification(&1, tree)},
      {"add a category",
       &Classifications.create_category(&1, %{classification_id: tree.id, name: "X"})},
      {"rename a category", &Classifications.update_category(&1, bond, %{name: "X"})},
      {"delete a category", &Classifications.delete_category(&1, bond)},
      {"assign a security", &Classifications.assign_security(&1, share.id, tree.id, bond.id)},
      {"assign several", &Classifications.assign_securities(&1, [share.id], tree.id, bond.id)}
    ]

    answers = for {name, write} <- writers, do: {name, write.(Actor.owner_ui())}
    assert answers == for({name, _write} <- writers, do: {name, {:error, :builtin_locked}})
    assert Classifications.list_trees() == before
  end

  # User story:
  # As a portfolio maintainer,
  # I want a colour of my own on a built-in category,
  # so that the charts read as I like them, and stay so.
  test "a built-in category keeps the colour chosen for it" do
    :ok = Classifications.ensure_builtins()
    equity = Repo.get_by!(Category, key: "equity")

    assert {:ok, %{color: "#123abc"}} =
             Classifications.recolor_category(Actor.owner_ui(), equity, "#123abc")

    :ok = Classifications.ensure_builtins()
    assert Repo.reload!(equity).color == "#123abc"
  end

  # User story (E25 S6 review round, M5):
  # As the operator recolouring a built-in category while the built-in seed
  # backfills default colours,
  # I want my colour kept,
  # so that the backfill never overwrites a colour it read as unset before
  # I chose one.
  #
  # Acceptance criteria:
  # - The backfill decides on the category as stored under the write's lock:
  #   a colour set after the seed read the tree stays, and the backfill
  #   journals nothing for that category.
  test "the colour backfill never overwrites a colour chosen after it read the tree" do
    :ok = Classifications.ensure_builtins()
    equity = overwrite!(Repo.get_by!(Category, key: "equity"), color: nil)
    mark = journal_mark()

    tree_read? = fn
      %{source: "classification_categories", query: query} -> not (query =~ "FOR")
      _metadata -> false
    end

    assert {:ok, %{color: "#123abc"}} =
             Interleave.run(
               tree_read?,
               fn -> overwrite!(equity, color: "#123abc") end,
               &Classifications.ensure_builtins/0
             )

    assert Repo.reload!(equity).color == "#123abc"
    assert entries_since(mark) == []
  end

  # User story:
  # As a portfolio maintainer,
  # I want a security in one category of each tree of my own, and to move it,
  # so that a tree never counts a holding twice.
  #
  # Acceptance criteria:
  # - A second assignment replaces the first: the same row, moved.
  # - Each of the three writes journals one entry under its actor, the move
  #   with the category before it.
  test "a tree of one's own files a security once, and moves it" do
    tree = tree!("My Strategy")
    [core, satellite] = Enum.map(["Core", "Satellite"], &category!(tree, &1))
    %{id: id} = security!("Arbolia")
    agent = Actor.api_token_rw("assign-token")
    mark = journal_mark()

    assert {:ok, assignment} = Classifications.assign_security(agent, id, tree.id, core.id)
    assert filed(tree) == [{id, "Core"}]

    assert {:ok, moved} =
             Classifications.assign_security(Actor.owner_ui(), id, tree.id, satellite.id)

    assert moved.id == assignment.id
    assert filed(tree) == [{id, "Satellite"}]

    assert {:ok, 1} = Classifications.unassign_security(Actor.owner_ui(), id, tree.id)
    assert filed(tree) == []

    entries = entries_since(mark)

    assert Enum.map(entries, &{&1.operation, &1.actor_type, &1.actor_label}) == [
             {:create, :api_token_rw, "assign-token"},
             {:update, :owner_ui, nil},
             {:delete, :owner_ui, nil}
           ]

    assert Enum.map(entries, &{&1.before["category_id"], &1.after["category_id"]}) == [
             {nil, core.id},
             {core.id, satellite.id},
             {satellite.id, nil}
           ]

    assert Enum.uniq(Enum.map(entries, &{&1.resource_type, &1.resource_id})) ==
             [{"security_category_assignment", to_string(assignment.id)}]
  end

  # User story:
  # As a portfolio maintainer sorting a list of securities,
  # I want the ones I ticked filed or taken out together,
  # so that I do not open each of them.
  #
  # Acceptance criteria:
  # - A security already filed moves, it is not filed twice; one that is not
  #   named stays where it is.
  # - Each security has an entry of its own in the journal.
  test "many securities are filed, moved and taken out at once" do
    tree = tree!("Strategy")
    [core, satellite] = Enum.map(["Core", "Satellite"], &category!(tree, &1))
    [one, two, three] = for name <- ["One", "Two", "Three"], do: security!(name).id
    mark = journal_mark()

    assign = &Classifications.assign_securities(Actor.owner_ui(), &1, tree.id, &2.id)

    assert assign.([one, two, three], core) == {:ok, 3}
    assert filed(tree) == [{one, "Core"}, {two, "Core"}, {three, "Core"}]

    assert assign.([one, two], satellite) == {:ok, 2}
    assert filed(tree) == [{one, "Satellite"}, {two, "Satellite"}, {three, "Core"}]

    assert Classifications.unassign_securities(Actor.owner_ui(), [one, three], tree.id) ==
             {:ok, 2}

    assert filed(tree) == [{two, "Satellite"}]

    assert Enum.map(entries_since(mark), & &1.operation) ==
             List.duplicate(:create, 3) ++
               List.duplicate(:update, 2) ++ List.duplicate(:delete, 2)
  end

  # User story:
  # As the operator reading the audit journal,
  # I want filing a security where it already is to leave it as it stands,
  # so that the journal shows the moves and nothing else.
  #
  # Acceptance criteria:
  # - The answer is the stored assignment, its `updated_at` as before, and
  #   no entry is written.
  # - A batch over a security already in the category, one in another and a
  #   new one answers the three it was given, and journals the move and the
  #   new assignment alone.
  test "a security filed where it already is leaves no entry, alone and in a batch" do
    tree = tree!("Strategy")
    [core, satellite] = Enum.map(["Core", "Satellite"], &category!(tree, &1))
    [there, elsewhere, new] = for name <- ["There", "Elsewhere", "New"], do: security!(name)
    # Stored a day earlier, so that a rewritten row shows in `updated_at`.
    stored = overwrite!(assign!(there, core), updated_at: ~N[2026-02-01 09:00:00])
    assign!(elsewhere, satellite)
    row = &Map.take(&1, [:id, :security_id, :classification_id, :category_id])
    mark = journal_mark()

    assert {:ok, answer} =
             Classifications.assign_security(Actor.owner_ui(), there.id, tree.id, core.id)

    assert row.(answer) == row.(stored)
    assert Classifications.get_assignment(there.id, tree.id) == stored
    assert entries_since(mark) == []

    ids = [there.id, elsewhere.id, new.id]
    assert {:ok, 3} = Classifications.assign_securities(Actor.owner_ui(), ids, tree.id, core.id)
    assert Classifications.get_assignment(there.id, tree.id) == stored

    assert Enum.sort(for e <- entries_since(mark), do: {e.operation, e.after["security_id"]}) ==
             [create: new.id, update: elsewhere.id]
  end

  test "a category of another tree is refused" do
    tree = tree!("A")
    foreign = category!(tree!("B"), "B1")
    %{id: id} = security!("Arbolia")

    assert Classifications.assign_security(Actor.owner_ui(), id, tree.id, foreign.id) ==
             {:error, :category_mismatch}

    assert Classifications.assign_securities(Actor.owner_ui(), [id], tree.id, foreign.id) ==
             {:error, :category_mismatch}

    assert filed(tree) == []
  end

  # User story (#1494, N-06 of the security review of 2026-11-11; H62 of the
  # one of 2026-10-12):
  # As a maintainer fixing asset classes,
  # I want a move in the built-in asset-class tree to set the security's
  # class, a move onto a group node ("Leverage products", "Investment
  # products") refused, and each change journaled under who made it,
  # so that wrong or missing classes are correctable, no security stores a
  # group's key as its class, and an agent's move is not read as mine.
  #
  # Acceptance criteria:
  # - Each step: where the security is moved, the answer, and the class it has
  #   then, which is where the tree files it. A refused move changes nothing.
  # - "Unsorted" resets the class to the one read off the name, here none.
  # - Each change that landed journals one entry under the actor given.
  test "a move in the asset-class tree sets the security's class" do
    :ok = Classifications.ensure_builtins()
    tree = Classifications.get_classification_by_key("asset_class")
    %{id: id} = security!("Opaque Holding XYZ", nil)
    agent = Actor.api_token_rw("synthetic")
    mark = journal_mark()

    steps = [
      {"etf", {:ok, 1}, "etf"},
      {"leverage_products", {:error, :not_an_asset_class}, "etf"},
      {"investment_products", {:error, :not_an_asset_class}, "etf"},
      {"USD", {:error, :not_reclassifiable}, "etf"},
      {"knock_out", {:ok, 1}, "knock_out"},
      {:unsorted, {:ok, 1}, nil}
    ]

    taken =
      for {target, _answer, _class} <- steps do
        answer =
          if target == :unsorted do
            Classifications.reset_asset_class(agent, [id])
          else
            category = Repo.get_by!(Category, key: target)
            Classifications.reclassify_securities(agent, [id], category.id)
          end

        class = Catalog.get_security(id).asset_class
        assert filed(tree) == if(class, do: [{id, class}], else: [])
        {target, answer, class}
      end

    assert taken == steps

    entries = entries_since(mark)

    assert Enum.map(entries, & &1.after["asset_class"]) == ["etf", "knock_out", nil]

    assert Enum.uniq(
             for entry <- entries,
                 do:
                   {entry.resource_type, entry.actor_type, entry.actor_label,
                    entry.after["security_ids"]}
           ) == [{"security", :api_token_rw, "synthetic", [id]}]
  end

  # User story (#565):
  # As a local portfolio maintainer,
  # I want each classification tree to expose per-level column data,
  # so that the securities table can show the assigned category of any tree
  # and level as a configurable column, like Portfolio Performance does.
  #
  # Acceptance criteria:
  # - `column_specs/0` lists every classification with its level count.
  # - `security_level_names/3` maps each assigned security to the category
  #   name on the requested level (an ancestor for deeper assignments), in a
  #   tree of one's own and in a built-in one.
  # - A security assigned above the requested level has no entry.
  test "exposes classification trees as per-level column data" do
    :ok = Classifications.ensure_builtins()
    strategy = tree!("Strategy")
    growth = category!(strategy, "Growth")
    tech = category!(strategy, "Tech", parent_id: growth.id)
    stability = category!(strategy, "Stability")

    %{id: deep} = security!("Deep Corp")
    %{id: shallow} = security!("Shallow Corp")
    %{id: unsorted} = security!("Unsorted Corp")
    %{id: warrant} = security!("Warrant Co", "warrant")
    assign!(deep, tech)
    assign!(shallow, stability)

    classes = Classifications.get_classification_by_key("asset_class")

    assert for(
             spec <- Classifications.column_specs(),
             do: {spec.classification.name, spec.levels}
           ) ==
             [{"Asset class", 2}, {"Currency", 1}, {"Strategy", 2}]

    table = [
      {strategy, 1, %{deep => "Growth", shallow => "Stability"}},
      {strategy, 2, %{deep => "Tech"}},
      {classes, 1,
       %{
         deep => "Equity",
         shallow => "Equity",
         unsorted => "Equity",
         warrant => "Leverage products"
       }},
      {classes, 2, %{warrant => "Warrant"}}
    ]

    for {tree, level, names} <- table do
      assert {tree.name, level, Classifications.security_level_names(tree.id, level)} ==
               {tree.name, level, {:ok, names}}
    end

    # An unknown tree is an explicit error, never a crash.
    assert Classifications.security_level_names(-1, 1) == {:error, :not_found}
  end

  # User story:
  # As the operator steering by a tree of my own beside the built-in ones,
  # I want every screen that opens on one tree to open on mine,
  # so that a plan on it is never missed because the built-ins were there
  # first.
  #
  # Acceptance criteria:
  # - Each row: the trees in their order, and the default: the first of the
  #   operator's own, else the asset classes, else the first there is.
  # - Without a list, the stored trees are asked.
  test "the default tree is the first of the operator's own, else the asset classes" do
    built_in = &%Classification{built_in: true, key: &1, name: &1}
    own = &%Classification{built_in: false, name: &1}

    for {trees, default} <- [
          {[], nil},
          {[built_in.("currency"), built_in.("asset_class")], "asset_class"},
          {[built_in.("currency")], "currency"},
          {[built_in.("asset_class"), built_in.("currency"), own.("Strategy")], "Strategy"},
          {[built_in.("asset_class"), own.("Strategy"), own.("Regions")], "Strategy"}
        ] do
      chosen = Classifications.default_classification(trees)
      assert (chosen && chosen.name) == default
    end

    assert Classifications.default_classification() == nil
    :ok = Classifications.ensure_builtins()
    assert Classifications.default_classification().key == "asset_class"

    stored = tree!("Strategy")
    assert Classifications.default_classification().id == stored.id
  end

  # E25 S6, F49 (#884): every classification writer re-reads the row it writes
  # under its lock, so a row another writer removed after the caller read it
  # answers not_found, never a stale-entry error, a 500. The other writer runs
  # at the exact point of the window (`Portfolixir.Interleave`).

  # User story:
  # As the operator renaming, recolouring or moving a category another tab
  # deleted a moment ago,
  # I want a not-found answer,
  # so that the page reloads the tree instead of failing.
  #
  # Acceptance criteria:
  # - An update, a recolour of a deleted category, and a reassignment of a
  #   deleted assignment answer {:error, :not_found} and journal nothing.
  test "a write on a deleted category or assignment answers not_found" do
    tree = tree!("Style")
    [growth, value] = Enum.map(["Growth", "Value"], &category!(tree, &1))
    fund = security!("Style Fund")
    other = security!("Style Fund B")
    assignment = assign!(fund, growth)

    {:ok, 1} = Classifications.unassign_security(Actor.owner_ui(), fund.id, tree.id)
    {:ok, _} = Classifications.delete_category(Actor.owner_ui(), value)
    mark = journal_mark()

    writers = [
      {"rename", &Classifications.update_category(&1, value, %{name: "Deep value"})},
      {"recolour", &Classifications.recolor_category(&1, value, "#123456")},
      {"reassign", &Classifications.reassign_assignment(&1, assignment, other.id)}
    ]

    answers = for {name, write} <- writers, do: {name, write.(Actor.owner_ui())}
    assert answers == for({name, _write} <- writers, do: {name, {:error, :not_found}})
    assert entries_since(mark) == []
  end

  # User story:
  # As the operator filing a new security while my agent files it too,
  # I want the journal to read as if one of us had come after the other,
  # so that no move is recorded as a second creation.
  #
  # Acceptance criteria:
  # - The agent files the security between the operator's read, which finds
  #   no assignment, and the operator's write. The operator's category
  #   stands, alone or in a batch.
  # - One create is journaled, the agent's. For another category the
  #   operator's entry is an update with the agent's category before; for
  #   the same category there is none.
  test "of two first assignments the later one is a move, or nothing" do
    tree = tree!("Strategy")
    [core, satellite] = Enum.map(["Core", "Satellite"], &category!(tree, &1))
    agent = Actor.api_token_rw("synthetic-agent")
    read? = &match?(%{source: "security_category_assignments"}, &1)
    alone = &Classifications.assign_security(Actor.owner_ui(), &1, tree.id, &2)
    batch = &Classifications.assign_securities(Actor.owner_ui(), [&1], tree.id, &2)
    created = {:create, :api_token_rw, nil, core.id}
    moved = {:update, :owner_ui, core.id, satellite.id}

    rows = [
      {"another category", alone, satellite, [created, moved]},
      {"another category, in a batch", batch, satellite, [created, moved]},
      {"the same category", alone, core, [created]},
      {"the same category, in a batch", batch, core, [created]}
    ]

    read =
      for {name, file, category, _journaled} <- rows do
        %{id: id} = security!(name)
        mark = journal_mark()

        {answer, {:ok, first}} =
          Interleave.run(
            read?,
            fn -> Classifications.assign_security(agent, id, tree.id, core.id) end,
            fn -> file.(id, category.id) end
          )

        stored = Classifications.get_assignment(id, tree.id)

        entries =
          for e <- entries_since(mark),
              do: {e.operation, e.actor_type, e.before["category_id"], e.after["category_id"]}

        {name, elem(answer, 0), stored.id == first.id, stored.category_id, entries}
      end

    assert read ==
             for(
               {name, _, category, journaled} <- rows,
               do: {name, :ok, true, category.id, journaled}
             )
  end

  # User story:
  # As the operator removing a security from a category while an agent
  # removes the same assignment,
  # I want the second removal to answer that nothing was left to remove,
  # so that neither of us sees an error for a state we both wanted.
  #
  # Acceptance criteria:
  # - The assignment is deleted between the removal's read and its delete:
  #   the removal answers {:ok, 0}; the assignment is gone, with one journal
  #   entry, the other writer's.
  test "an assignment another writer removed first is already gone" do
    tree = tree!("Style")
    fund = security!("Style Fund")
    assign!(fund, category!(tree, "Growth"))
    remove = &Classifications.unassign_security(&1, fund.id, tree.id)
    mark = journal_mark()

    assignment_read? = fn
      %{source: "security_category_assignments", query: query} -> not (query =~ "FOR")
      _metadata -> false
    end

    assert {{:ok, 0}, {:ok, 1}} =
             Interleave.run(
               assignment_read?,
               fn -> remove.(Actor.api_token_rw("synthetic")) end,
               fn -> remove.(Actor.owner_ui()) end
             )

    assert filed(tree) == []
    assert [%{operation: :delete, actor_type: :api_token_rw}] = entries_since(mark)
  end

  # User story:
  # As the operator deleting a category while another tab deletes its whole
  # classification,
  # I want a not-found answer,
  # so that the page reloads instead of failing on a tree that is gone.
  #
  # Acceptance criteria:
  # - The classification is deleted between the category delete's check and
  #   its tree lock: the delete answers {:error, :not_found} and writes
  #   nothing more.
  test "a category whose classification another writer deleted answers not_found" do
    tree = tree!("Style")
    growth = category!(tree, "Growth")

    tree_read? = fn
      %{source: "classifications", query: query} -> not (query =~ "FOR")
      _metadata -> false
    end

    {result, mark} =
      Interleave.run(
        tree_read?,
        fn ->
          {:ok, _} = Classifications.delete_classification(Actor.owner_ui(), tree)
          journal_mark()
        end,
        fn -> Classifications.delete_category(Actor.owner_ui(), growth) end
      )

    assert result == {:error, :not_found}
    assert entries_since(mark) == []
    refute Classifications.get_category(growth.id)
  end
end
