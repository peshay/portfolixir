defmodule Portfolixir.Invariants.CascadeRemovalsTest do
  # E25 S6 (#891), F43 (risk-tier: audit, ADR-0036). A database cascade
  # removes rows the journal never sees: the entry records the parent only.
  # This test reads the real foreign keys from pg_constraint, so a cascading
  # key added later cannot slip past `Portfolixir.Journal.Cascades`; it runs
  # every delete the list names over a world with a row under each key; and it
  # reads the source for a delete the list does not know.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]
  import Portfolixir.StoredRows, only: [under_actor!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      bucket!: 1,
      category!: 2,
      category!: 3,
      create_security!: 1,
      put_targets!: 3,
      tree!: 1,
      unique: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.ForeignKeyCatalog
  alias Portfolixir.Journal.Cascades
  alias Portfolixir.LibSource
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.SourceAliases
  alias Portfolixir.SourceValues

  # Each table a cascading key references: the journal's type of its rows, and
  # the functions that write the entry of a deleted one. A second function
  # would be a delete the list does not name; no function deletes a portfolio.
  @parents %{
    "buckets" => {"bucket", [{"lib/portfolixir/buckets.ex", :delete_bucket_row}]},
    "views" => {"view", [{"lib/portfolixir/buckets.ex", :delete_view_row}]},
    "portfolio_target_plans" =>
      {"target_plan", [{"lib/portfolixir/portfolios/targets.ex", :journaled_delete}]},
    "classification_categories" =>
      {"category", [{"lib/portfolixir/classifications.ex", :delete_category_row}]},
    "classifications" =>
      {"classification", [{"lib/portfolixir/classifications.ex", :delete_classification_row}]},
    "portfolios" => {"portfolio", []}
  }

  # Every function that deletes more than it writes delete entries for, and
  # what it deletes. A row other rows go with has no place here, but at the
  # rollback of the migration that made it.
  @without_entry %{
    {"lib/portfolixir/buckets.ex", :write_depot_default_buckets} =>
      "a depot's bucket set, rewritten: the set's update entry holds both sets",
    {"lib/portfolixir/buckets.ex", :write_cash_account_buckets} =>
      "a cash account's bucket set, rewritten: the set's update entry holds both sets",
    {"lib/portfolixir/buckets.ex", :write_position_override} =>
      "a position's bucket set, rewritten: the set's update entry holds both sets",
    {"lib/portfolixir/buckets.ex", :set_view_buckets} =>
      "a view's two bucket sets, rewritten: the view's update entry holds them",
    {"lib/portfolixir/buckets/scope_seed.ex", :rollback} =>
      "at a rollback, the buckets the seed made, each entered in SQL, and its views",
    {"lib/portfolixir/buckets/scope_seed.ex", :forget_notice} =>
      "at a rollback, the setting that the seed's notice was dismissed",
    {"lib/portfolixir/tax/builtin_seed.ex", :rollback} =>
      "at a rollback, the parameters the seed made, each entered in SQL",
    {"lib/portfolixir/catalog/quotes.ex", :drop_quote} =>
      "a close of a merged security, market data (Journal.Allowlist)",
    {"lib/portfolixir/derived.ex", :rebuild} => "derived values, computed again from the ledger",
    {"lib/portfolixir/derived.ex", :prune} =>
      "derived values of days gone by, which nobody asks for again",
    {"lib/portfolixir/derived/data_version.ex", :compact} =>
      "versions of the derived layer a newer one replaced",
    {"lib/portfolixir/derived/data_version.ex", :compact_settled} =>
      "versions of the derived layer a newer one replaced",
    {"lib/portfolixir/news.ex", :delete_feed} =>
      "a feed's day counters, tombstones and dropped items, beside the feed's own entry",
    {"lib/portfolixir/news/retention.ex", :run} => "expired news items (Journal.Allowlist)",
    {"lib/portfolixir/news/retention.ex", :prune_tombstones} =>
      "the marks of removed news items (Journal.Allowlist)",
    {"lib/portfolixir/news/retention.ex", :prune_consumers} =>
      "digest readers gone for ninety days (Journal.Allowlist)",
    {"lib/portfolixir/news/retention.ex", :prune_days} =>
      "a feed's counters of old days (Journal.Allowlist)",
    {"lib/portfolixir/news/retier.ex", :remove} => "blocked news items (Journal.Allowlist)",
    {"lib/portfolixir/news/stories.ex", :remove_locked} => "news items (Journal.Allowlist)",
    {"lib/portfolixir/news/stories.ex", :detach_locked} =>
      "news stories left without an item (Journal.Allowlist)",
    {"lib/portfolixir/news/stories.ex", :write} =>
      "news stories merged into another (Journal.Allowlist)",
    {"lib/portfolixir/settings.ex", :delete} =>
      "the setting that a notice was dismissed, so that the notice shows again"
  }

  # User story:
  # As the maintainer of the audit journal,
  # I want every foreign key that deletes or rewrites rows on its own to be
  # listed with the context delete that removes those rows per row, journaled,
  # before the parent goes,
  # so that no delete path records only the parent while the database removes
  # the children silently.
  #
  # Acceptance criteria:
  # - The cascading foreign keys (ON DELETE CASCADE, SET NULL or SET
  #   DEFAULT) are enumerated from pg_constraint, never from a hand-kept list.
  # - Each one, into a journal-armed table or into a scope table (ADR-0018 §5)
  #   whose writers journal, is listed exactly once in
  #   Portfolixir.Journal.Cascades with its table, columns and parent; a
  #   missing, a stale or a reshaped one fails, naming it.
  # - The delete a key is listed with leaves an entry for each row under the
  #   key: it is called, and an entry of its call holds the row.
  # - No code deletes a portfolio, the parent listed as never deleted, and no
  #   other delete of a parent stands beside the listed ones.
  test "every cascading foreign key is listed once, with its shape, and none is stale" do
    keys = Map.filter(ForeignKeyCatalog.all(), fn {_name, key} -> key.on_delete in ~w(c n d) end)

    ForeignKeyCatalog.assert_declared(
      keys,
      Cascades.cascades(),
      "cascading foreign keys without a per-row journaled removal in " <>
        "Portfolixir.Journal.Cascades (E25 S6, F43)"
    )

    parents = for {_name, key} <- keys, uniq: true, do: key.references
    assert Enum.sort(parents) == @parents |> Map.keys() |> Enum.sort()

    never = for %{removed_by: :no_delete_path} = key <- Cascades.cascades(), do: key.references
    assert Enum.uniq(never) == for({table, {_type, []}} <- @parents, do: table)

    # The two actions the list is about are read as what they are.
    assert keys["portfolio_targets_plan_id_fkey"].on_delete == "c"
    assert keys["buckets_source_portfolio_id_fkey"].on_delete == "n"
  end

  test "each listed delete leaves an entry for every row its keys reach" do
    silent =
      for {{references, removed_by}, cascades} <- listed_deletes(),
          line <- without_entry(cascades, world(), references, &delete(removed_by, &1)),
          do: line

    assert silent == [],
           "rows a listed delete takes without a journal entry:\n" <> Enum.join(silent, "\n")

    unbased = for cascade <- Cascades.cascades(), cascade.basis in [nil, ""], do: cascade
    assert unbased == []
  end

  # What the case above sees when a delete was never taught the rows below it:
  # the view goes, the database takes its sets, plans and snapshots.
  test "a delete that leaves its rows to the cascade is found, and a key without a row" do
    delete_view = {Buckets, :delete_view, 2}
    cascades = Map.fetch!(listed_deletes(), {"views", delete_view})

    alone = fn view -> {:ok, under_actor!(fn -> Repo.delete!(view) end)} end
    silent = without_entry(cascades, world(), "views", alone)
    assert length(silent) == length(cascades)
    assert Enum.all?(silent, &(&1 =~ "has no entry"))

    bare = %{"views" => view!("Bare", :all)}
    unseen = without_entry(cascades, bare, "views", &delete(delete_view, &1))
    assert length(unseen) == length(cascades)
    assert Enum.all?(unseen, &(&1 =~ "holds no row under it"))
  end

  # A row a journaled write removes needs an actor in the database
  # (test/portfolixir/journal/), so a delete either writes its own entry or
  # borrows the actor of another; the two registers above hold the one and the
  # other.
  test "no code deletes a portfolio, and no second delete of a parent stands beside the list" do
    deletes =
      for path <- Path.wildcard("lib/**/*.ex"),
          source = LibSource.read!(path),
          source =~ ~r/delete|truncate/i,
          delete <- deletes(path, source),
          do: delete

    for {table, {type, listed}} <- @parents do
      assert parent_deletes(deletes, type) == listed,
             "a delete of a row of #{table} takes other rows with it: list what it removes " <>
               "per row first in Portfolixir.Journal.Cascades"
    end

    unread = for {:entry, path, name, nil} <- deletes, do: {path, name}
    assert unread == [], "deletes whose entry's type the source does not show: #{inspect(unread)}"

    assert_registry(
      for({:without_entry, path, name} <- deletes, do: {path, name}),
      @without_entry,
      "deletes without a journal entry of their own"
    )
  end

  test "a portfolio's delete is found under any name" do
    sample = """
    defmodule Sample do
      alias Ecto.Multi
      alias Portfolixir.{Journal, Repo}
      alias Portfolixir.Journal, as: Log
      @types %{Portfolio => "portfolio", View => "view"}

      def remove_portfolio(actor, portfolio),
        do: Multi.new() |> Multi.delete(:row, portfolio) |> Log.record(actor, resource_type: "portfolio", operation: :delete, source: :row)

      def merge(actor, source, target) do
        Multi.new()
        |> Multi.delete(:source, source)
        |> Journal.record(actor, resource_type: "merge_record", operation: :create, source: :target)
      end

      def generic(actor, %schema{} = row),
        do: Multi.new() |> Multi.delete(:row, row) |> Journal.record(actor, resource_type: Map.fetch!(@types, schema), operation: :delete, source: :row)

      def by_helper(actor, row), do: Multi.new() |> Multi.delete(:row, row) |> log(actor, :delete, "portfolio")
      def kept(actor, row), do: Multi.new() |> Multi.update(:row, row) |> log(actor, :update, "portfolio")
      defp log(multi, actor, operation, type),
        do: Journal.record(multi, actor, resource_type: type, operation: operation, source: :row)

      def two(actor, view, portfolio) do
        Multi.new()
        |> Multi.delete(:portfolio, portfolio)
        |> Multi.delete(:view, view)
        |> Journal.record(actor, resource_type: "view", operation: :delete, source: :view)
      end

      def handed_in(actor, row, type),
        do: Multi.new() |> Multi.delete(:row, row) |> Journal.record(actor, resource_type: type, operation: :delete, source: :row)

      def by_map(actor, row, types),
        do: Multi.new() |> Multi.delete(:row, row) |> Journal.record(actor, resource_type: Map.fetch!(types, row.kind), operation: :delete, source: :row)

      def direct(portfolio), do: portfolio |> Repo.delete!()
      def all, do: Repo.delete_all("portfolios")
      def in_transaction(repo, row), do: repo.delete(row)
      def sql(repo), do: repo.query!("DELETE\\nFROM portfolios")
      def emptied(repo), do: repo.query!("truncate portfolios cascade")
      def read(map), do: Map.delete(map, :portfolio)
    end
    """

    found = deletes("sample.ex", sample)

    assert for({_path, name} <- parent_deletes(found, "portfolio"), do: name) ==
             ~w(remove_portfolio generic log)a

    assert for({_path, name} <- parent_deletes(found, "view"), do: name) == ~w(generic two)a

    assert for({:entry, _path, name, nil} <- found, do: name) == [:handed_in, :by_map]

    assert for({:without_entry, _path, name} <- found, do: name) ==
             ~w(merge two direct all in_transaction sql emptied)a
  end

  # The listed deletes with the keys each answers for, by the table it deletes from.
  defp listed_deletes do
    Cascades.cascades()
    |> Enum.reject(&(&1.removed_by == :no_delete_path))
    |> Enum.group_by(&{&1.references, &1.removed_by})
  end

  defp delete({module, function, 2}, parent),
    do: apply(module, function, [Actor.owner_ui(), parent])

  # A row of each listed delete's own, and under it a row for every key.
  defp world do
    %{depot: depot, cash: cash} = world = base_world(name: "Cascade Portfolio")
    security = create_security!(name: "Harbor Light Utilities SE")
    owner = Actor.owner_ui()

    tree = tree!(unique("Strategy"))
    root = category!(tree, "Growth")
    _child = category!(tree, "Growth income", parent_id: root.id)
    assign!(security, root)
    put_targets!(world, [{root, "0.4"}], [])
    [plan] = Targets.list_plans(world.portfolio.id, classification_id: tree.id)

    [bucket, other] = [bucket!("Core"), bucket!("Satellite")]
    view = view!("Strategy", [bucket])
    :ok = Buckets.set_view_buckets(owner, view, [bucket.id], [other.id])
    :ok = Buckets.set_view_buckets(owner, view!("Rest", :all), [], [bucket.id])
    :ok = Buckets.set_depot_default_buckets(owner, depot, [bucket.id, other.id])
    :ok = Buckets.set_cash_account_buckets(owner, cash, [bucket.id])
    :ok = Buckets.set_position_override(owner, depot, security, [bucket.id])
    put_targets!(world, [{root, "0.5"}], view: view)

    {:ok, _snapshot} =
      Snapshots.create_snapshot(owner, %{name: "Before", view_id: view.id, as_of: ~D[2026-07-01]})

    %{
      "buckets" => bucket,
      "views" => view,
      "portfolio_target_plans" => plan,
      "classification_categories" => root,
      "classifications" => tree
    }
  end

  # What `delete`, called with the row of `references` in `world`, takes from
  # under it without an entry that holds it, and the keys the world has no row
  # under.
  defp without_entry(cascades, world, references, delete) do
    parent = Map.fetch!(world, references)
    rows = Map.new(cascades, &{&1.constraint, rows_under(&1, parent.id)})
    mark = journal_mark()
    assert {:ok, _deleted} = delete.(parent)
    entries = entries_since(mark)

    Enum.flat_map(cascades, fn %{constraint: name, table: table} ->
      silent = Enum.reject(rows[name], fn row -> Enum.any?(entries, &holds?(&1, table, row)) end)

      cond do
        rows[name] == [] -> ["#{name}: the world holds no row under it; add one to world/0"]
        silent != [] -> ["#{name}: #{inspect(silent)} has no entry"]
        true -> []
      end
    end)
  end

  defp rows_under(%{table: table, columns: [column]}, parent_id) do
    %{rows: rows} =
      Repo.query!(~s|SELECT to_jsonb(t) FROM "#{table}" t WHERE "#{column}" = $1|, [parent_id])

    List.flatten(rows)
  end

  # A bucket set is one entry: its owner's, with the buckets the set had.
  defp holds?(entry, "view_include_buckets", row), do: holds_member?(entry, row, "include")
  defp holds?(entry, "view_exclude_buckets", row), do: holds_member?(entry, row, "exclude")

  defp holds?(entry, table, row)
       when table in ~w(securities_account_buckets cash_account_buckets position_bucket_overrides) do
    owner = Map.drop(row, ["id", "bucket_id"])
    before = entry.before || %{}

    Map.take(before, Map.keys(owner)) == owner and
      row["bucket_id"] in List.wrap(before["bucket_ids"])
  end

  defp holds?(entry, _table, row) do
    named = Map.filter(row, fn {column, _value} -> column == "id" or column =~ ~r/_id$/ end)
    entry.operation == :delete and Map.take(entry.before, Map.keys(named)) == named
  end

  defp holds_member?(%{resource_type: "view", before: %{"id" => id} = before}, row, set),
    do: id == row["view_id"] and row["bucket_id"] in before["#{set}_bucket_ids"]

  defp holds_member?(_entry, _row, _set), do: false

  defp parent_deletes(deletes, type),
    do: for({:entry, path, name, ^type} <- deletes, do: {path, name})

  # What a source deletes: `{:entry, path, function, type}` for each delete
  # entry a function writes, `type` nil where the source does not show it, and
  # `{:without_entry, path, function}` where a function deletes more often than
  # it writes such an entry, itself or through a function of its module.
  defp deletes(path, source) do
    tree = source |> SourceAliases.resolve() |> Macro.prewalk(&LibSource.unpipe/1)
    functions = LibSource.defs(tree)

    entries =
      for {name, _head, body} = function <- functions,
          node <- LibSource.nodes(body),
          type <- entry_types(node, function, tree),
          uniq: true,
          do: {:entry, path, name, type}

    writers = for {:entry, _path, name, _type} <- entries, do: name

    silent =
      for {name, _head, body} = function <- functions,
          nodes = LibSource.nodes(body),
          deletes = Enum.count(nodes, &delete?/1),
          deletes >
            Enum.count(nodes, &(entry_types(&1, function, tree) != [] or calls?(&1, writers))),
          uniq: true,
          do: {:without_entry, path, name}

    entries ++ silent
  end

  defp delete?(text) when is_binary(text), do: text =~ ~r/\b(delete\s+from|truncate)\b/i
  defp delete?(node), do: LibSource.repo_call?(node, ~w(delete delete! delete_all)a)

  defp calls?({name, _meta, arguments}, names) when is_list(arguments), do: name in names
  defp calls?(_node, _names), do: false

  # The types of the entries a call of `Journal.record/3` can write of a delete.
  defp entry_types(
         {{:., _, [{:__aliases__, _, [:Portfolixir, :Journal]}, :record]}, _, arguments},
         function,
         tree
       ) do
    for {options, function} <- SourceValues.of(List.last(arguments), function, tree),
        deletes?(options, function, tree),
        type <- types(options, function, tree),
        do: type
  end

  defp entry_types(_node, _function, _tree), do: []

  defp deletes?(options, function, tree) do
    not Keyword.keyword?(options) or
      Enum.any?(SourceValues.of(options[:operation], function, tree), fn {operation, _function} ->
        operation == :delete or not is_atom(operation)
      end)
  end

  defp types(options, function, tree) do
    if Keyword.keyword?(options) do
      for {value, function} <- SourceValues.of(options[:resource_type], function, tree),
          type <- type(value, function, tree),
          do: type
    else
      [nil]
    end
  end

  defp type(type, _function, _tree) when is_binary(type), do: [type]

  defp type({{:., _, [{:__aliases__, _, [:Map]}, :fetch!]}, _, [map, _key]}, function, tree) do
    Enum.flat_map(SourceValues.of(map, function, tree), fn
      {{:%{}, _, pairs}, _function} -> Enum.map(pairs, &map_value/1)
      _unread -> [nil]
    end)
  end

  defp type(_unread, _function, _tree), do: [nil]

  defp map_value({_key, type}) when is_binary(type), do: type
  defp map_value(_pair), do: nil
end
