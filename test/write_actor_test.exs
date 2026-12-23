defmodule Portfolixir.WriteActorTest do
  use Portfolixir.DataCase, async: true
  @moduletag :sweep

  alias Portfolixir.Journal.Allowlist
  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  # User story:
  # As the maintainer of the audit journal,
  # I want a mechanical gate that fails when a public context write function
  # gains a Repo write without taking an `Actor` first argument, unless it
  # stands in one of the exclusion classes below with its reason,
  # so that no write path can bypass attribution
  # (P2, ADR-0017, architecture amendment 1).
  #
  # Scope: the classifier inspects each context's PUBLIC API module. Writers in
  # internal sub-modules reached through the context API are backstopped at
  # runtime by the per-table guard trigger (see append_only_test.exs).

  @context_files %{
    Portfolixir.Catalog => "lib/portfolixir/catalog.ex",
    Portfolixir.Fx => "lib/portfolixir/fx.ex",
    Portfolixir.Ledger => "lib/portfolixir/ledger.ex",
    Portfolixir.Portfolios => "lib/portfolixir/portfolios.ex",
    Portfolixir.Classifications => "lib/portfolixir/classifications.ex",
    Portfolixir.Imports => "lib/portfolixir/imports.ex",
    Portfolixir.Buckets => "lib/portfolixir/buckets.ex",
    Portfolixir.Tax => "lib/portfolixir/tax.ex",
    Portfolixir.Knowledge => "lib/portfolixir/knowledge.ex",
    Portfolixir.Lifecycle => "lib/portfolixir/lifecycle.ex",
    # ADR-0055: predictions, born actor-first, their table armed at creation.
    Portfolixir.Predictions => "lib/portfolixir/predictions.ex",
    # #1272: the preference store, whose default-view key is journaled (H61).
    Portfolixir.Settings => "lib/portfolixir/settings.ex",
    # ADR-0062 §2 (Sprint 31 D1): dashboards, born actor-first, their table
    # armed at creation.
    Portfolixir.Dashboards => "lib/portfolixir/dashboards.ex",
    # ADR-0062's amendment of 2026-11-25, point 6 (Sprint 32 T2): the stored
    # periods, born actor-first, their table armed at creation.
    Portfolixir.Periods => "lib/portfolixir/periods.ex"
  }

  # Migration-only data backfills: arity locked by immutable migrations (which run
  # before the table is armed), so they cannot take an actor.
  @migration_helpers MapSet.new([{Portfolixir.Catalog, :backfill_inferred_asset_classes, 0}])

  # Writers of allowlisted market-data tables (never journaled, ADR-0017).
  @allowlisted_writers MapSet.new([{Portfolixir.Fx, :upsert_many, 1}])

  # System-job writers (#1269): writes no person or token asks for — the boot
  # seed of the built-in trees and the two background logo jobs. Each journals
  # under a fixed `Actor.system_job/1` inside its own body, because a job has
  # no requester whose actor it could take. Held to that class below: no
  # web-layer module (the pages, the JSON API the MCP companion calls) may
  # call one, or a request would write under the job's identity instead of its
  # own, and each entry must still be a writer whose only actor is
  # `Actor.system_job/1`.
  @system_job_writers %{
    {Portfolixir.Catalog, :put_logo_attributes, 2} =>
      "the background logo discovery's write, journaled as system_job logo",
    {Portfolixir.Catalog, :put_logo_file_mark, 3} =>
      "the logo reconciliation's compare-and-set, journaled as system_job logo_reconcile",
    {Portfolixir.Classifications, :ensure_builtins, 0} =>
      "the idempotent seed of the built-in trees, journaled as system_job builtin_seed",
    {Portfolixir.Classifications, :seed_builtins_on_boot, 0} =>
      "the application start's config-gated call of ensure_builtins/0"
  }

  # Import-session writers (Sprint 22's closing act): the Portfolio
  # Performance import journals every record it creates under the fixed
  # `Actor.import_session/0`, the actor ADR-0017 gives bulk imports
  # ("Bulk imports journal per-record entries … with actor
  # import_session"), whichever page or token started it. The classifier
  # reads `Imports.apply/2` as a writer since it follows `defdelegate` to
  # `Imports.Applier`. Held to that class below: each entry must still be a
  # writer whose only actor is `Actor.import_session/0`.
  @import_session_writers %{
    {Portfolixir.Imports, :apply, 2} =>
      "the Portfolio Performance import's apply, journaled per record as import_session"
  }

  # Instance-state writers of the preference store (#1272): each writes one
  # fixed key of the `settings` table, an unarmed scope table whose instance
  # state the instance writes without an actor by design
  # (`Portfolixir.Journal.Allowlist`, H61). The one key that is not instance
  # state, the default view, is written only by the actor-first
  # `set_default_view/2`; the raw `put/2` and `delete/1` are private, and the
  # check below fails if an entry reaches `@default_view_key`.
  @instance_state_writers %{
    {Portfolixir.Settings, :dismiss_migration_notice, 0} =>
      "the one-time portfolio-migration notice's dismissal",
    {Portfolixir.Settings, :reset_migration_notice, 0} =>
      "the seed rollback's reset of that dismissal",
    {Portfolixir.Settings, :add_fx_history_sought, 1} =>
      "the currencies a completed FX history backfill sought (#1120)"
  }

  # The classifier must not pass vacuously (#1269): it once kept only the
  # last call it visited in a body and so read 7 writers instead of 62 (66
  # with the preference store, #1272; 71 once it follows `defdelegate` and
  # local captures, Sprint 22's closing act; 72 with the predictions write,
  # ADR-0055; 89, the count it reads with ADR-0062's seven dashboard writes,
  # Sprint 31 D1; 93 with the writes of a stored period, Sprint 32
  # T2). A
  # count below this floor means it stopped seeing writers; raise the floor
  # when writers are added, never lower it to make a red run pass.
  @writer_floor 93

  # The journaled tables, each guard-armed by a migration of its own. `buckets`
  # is the root tag table of the born-actor-first Buckets context (ADR-0018). Its
  # assignment join tables stay un-armed as ADR-0018 §5 scope tables
  # (`Portfolixir.Journal.Allowlist.unarmed_scope_tables/0`): their writers journal
  # one aggregate entry per account or position. Since ADR-0050 §11 their foreign
  # keys onto accounts, depots and securities RESTRICT instead of cascading, so
  # the database refuses to delete a row that still carries a membership — but
  # with no guard trigger, that a membership removal is journaled rests on the
  # Buckets context writers (ADR-0050 §13), not on the database.
  @armed_tables MapSet.new([
                  "securities",
                  "security_identifier_aliases",
                  "buckets",
                  "portfolios",
                  "cash_accounts",
                  "securities_accounts",
                  "transactions",
                  "classifications",
                  "classification_categories",
                  "security_category_assignments",
                  "portfolio_target_plans",
                  "portfolio_targets",
                  "tax_parameters",
                  "tax_profiles",
                  "allowance_orders",
                  "tax_statement_snapshots",
                  # ADR-0044 §5: the research log is armed in the migration
                  # that creates it (a signed clause), so the agent's write
                  # path adds nothing to the rollout debt.
                  "security_notes",
                  # ADR-0048 §4: security events, armed in their first
                  # migration for the same reason — an agent writes these
                  # rows. Unlike the research log this table is MUTABLE, so
                  # the guard covers UPDATE and DELETE in earnest rather than
                  # as a precaution: the journal IS the change history.
                  "security_events",
                  # ADR-0049 §4: policy rules and their versions, armed in
                  # their first migration — an agent writes these rows, and
                  # the journal records WHO changed a standard while the
                  # versions record WHAT it was.
                  "policy_rules",
                  "policy_rule_versions",
                  # ADR-0050 §3, §12: the merge records and the retired import
                  # hashes, append-only and armed in the migrations that create
                  # them — the journal records who merged and who retired.
                  "merge_records",
                  "retired_import_hashes",
                  # ADR-0055 §2: predictions, append-only and armed in the
                  # migration that creates them — an agent writes these rows.
                  "predictions",
                  # ADR-0056 B7: feeds and sources are journaled master data,
                  # armed in the migration that creates them (a feed's guard
                  # leaves the fetcher's health columns out).
                  "news_feeds",
                  "news_sources",
                  # --- S28 N1 begin ---
                  # ADR-0056 §7, §14 item 6: an outside model's labels,
                  # armed in the migration that creates them, so every label
                  # is journaled under the token that wrote it.
                  "news_labels",
                  # --- S28 N1 end ---
                  # --- S29 C3 begin ---
                  # ADR-0058 §3, §4: the names of detected crash windows and
                  # the manual windows, armed in the migrations that create
                  # them, so every write is journaled under its token.
                  "crash_window_names",
                  "crash_manual_windows",
                  # --- S29 C3 end ---
                  # ADR-0062 §2 (Sprint 31 D1): the stored dashboards, armed
                  # in the migration that creates them, so every write — the
                  # screen's or an agent's — is journaled under its actor.
                  "dashboards",
                  # Sprint 32 T2 (ADR-0062's amendment, point 6): the stored
                  # periods, armed in the migration that creates them.
                  "saved_periods",
                  # Sprint 32 S3 (ADR-0062's amendment of 2026-11-25, point
                  # 5): the starters' seed records, armed in the migration
                  # that creates them, each journaled under the boot's
                  # system actor.
                  "dashboard_seeds"
                ])

  # Derived-value tables (ADR-0039): materializations of ledger-derived reads,
  # rebuildable at any time. A derived-value write is NOT a financial write and
  # is deliberately neither journaled nor guard-armed — this list makes that
  # table class EXPLICIT, because implicit non-coverage is how the journal gate
  # would be bypassed rather than weakened (ADR-0039 §5, sign-off condition).
  @derived_tables MapSet.new(["derived_values", "derived_data_version_events"])

  # The two tables outside every class: Ecto's migration ledger and the
  # journal itself, which the guard exists to feed.
  @bookkeeping_tables MapSet.new(["schema_migrations", "audit_journal"])

  # `Repo.transaction` is deliberately NOT a write marker: a read-only
  # transaction is not a write. Writing transactions are detected through the
  # `Multi.*` / `Repo.*` write calls they contain.
  @repo_writes ~w(insert insert! update update! delete delete! insert_all update_all
                  delete_all insert_or_update insert_or_update!)a
  @multi_writes ~w(insert update delete insert_all update_all delete_all insert_or_update)a

  # Writers named one by one, because the classifier below follows only
  # same-file calls and does not see a write made through another module (a
  # store, a sibling context). Each was found writing under a fixed actor
  # (security review 2026-10-12, decision T-16): every clause takes the
  # actor first.
  @pinned_actor_first %{
    {Portfolixir.Catalog, :set_logo_override} => "lib/portfolixir/catalog.ex",
    {Portfolixir.Catalog, :remove_logo} => "lib/portfolixir/catalog.ex",
    {Portfolixir.Catalog, :rediscover_logo} => "lib/portfolixir/catalog.ex",
    {Portfolixir.Classifications, :reclassify_securities} => "lib/portfolixir/classifications.ex",
    {Portfolixir.Classifications, :reset_asset_class} => "lib/portfolixir/classifications.ex",
    {Portfolixir.Settings, :set_default_view} => "lib/portfolixir/settings.ex",
    {Portfolixir.Catalog.LogoStore, :store_manual_bytes} =>
      "lib/portfolixir/catalog/logo_store.ex"
  }

  # Each context's public writers, as `{name, arity, actor_first?}`, read once
  # for every case.
  setup_all do
    %{
      writers:
        Map.new(@context_files, fn {module, file} ->
          {module, writers_in(LibSource.read!(file))}
        end)
    }
  end

  test "every pinned writer takes an Actor first in every clause" do
    violations =
      for {{module, name}, file} <- @pinned_actor_first,
          clauses = file |> LibSource.read!() |> LibSource.parse!() |> collect_defs(),
          named = Enum.filter(clauses, &(&1.kind == :def and &1.name == name)),
          named == [] or not Enum.all?(named, &actor_first?(&1.args)) do
        {module, name, Enum.map(named, & &1.arity)}
      end

    assert violations == [],
           "pinned writers missing (or not taking) an Actor first argument:\n" <>
             Enum.map_join(violations, "\n", &inspect/1)
  end

  test "every public context writer is actor-first or excluded by class", %{writers: writers} do
    violations =
      for {module, found} <- writers,
          {name, arity, false} <- found,
          not excluded?({module, name, arity}) do
        {module, name, arity}
      end

    assert violations == [],
           "public context writers missing an Actor first argument (P2/FR-28). " <>
             "Make them actor-first or name them in an exclusion class with a reason:\n" <>
             Enum.map_join(violations, "\n", &inspect/1)
  end

  test "the classifier reads at least the known number of public writers", %{writers: writers} do
    count = writers |> Map.values() |> List.flatten() |> length()

    assert count >= @writer_floor,
           "the classifier found #{count} public context writers, fewer than the " <>
             "#{@writer_floor} known — it stopped seeing writers (#1269)"
  end

  test "every writer excluded for its fixed actor still writes under that actor alone", %{
    writers: writers
  } do
    classes = [
      {"system job", @system_job_writers, :system_job},
      {"import session", @import_session_writers, :import_session}
    ]

    bad =
      for {class, entries, fixed} <- classes,
          {{module, name, _arity} = entry, _reason} <- entries,
          actors = @context_files |> Map.fetch!(module) |> LibSource.read!() |> own_actors(name),
          not writes_without_actor?(writers, entry) or actors != [fixed] do
        {class, entry, actors}
      end

    assert bad == [],
           "excluded writers that no longer write without an actor argument, or whose own " <>
             "actors (last) are not the one of their class — remove or fix them:\n" <>
             Enum.map_join(bad, "\n", &inspect/1)
  end

  test "no instance-state writer reaches the default-view key (#1272)", %{writers: writers} do
    bad =
      for {{module, name, _arity} = entry, _reason} <- @instance_state_writers,
          not writes_without_actor?(writers, entry) or
            @context_files
            |> Map.fetch!(module)
            |> LibSource.read!()
            |> LibSource.parse!()
            |> reachable_clauses(name)
            |> Enum.any?(&mentions_attribute?(&1.body, :default_view_key)),
          do: entry

    assert bad == [],
           "instance-state entries that no longer write without an actor, or that " <>
             "reach the default-view key the journaled set_default_view/2 owns:\n" <>
             Enum.map_join(bad, "\n", &inspect/1)
  end

  test "no web-layer module calls a system-job writer" do
    names =
      MapSet.new(@system_job_writers, fn {{module, name, _}, _} -> {short(module), name} end)

    callers =
      for file <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          call <- file |> LibSource.read!() |> LibSource.parse!() |> remote_calls(),
          MapSet.member?(names, call),
          do: {file, call}

    assert callers == [],
           "a web-layer module calls a system-job writer directly (matched by the " <>
             "module's last alias segment and the function name; a call through " <>
             "another module is not seen here) — route the request through an " <>
             "actor-first writer:\n" <>
             Enum.map_join(callers, "\n", &inspect/1)
  end

  # User story (FR-14, FR-28):
  # As an operator who reads in the journal which token wrote,
  # I want no API controller to write under an actor it made itself,
  # so that a write the agent sent never stands in the journal as mine.
  #
  # Acceptance criteria:
  # - PortfolixirWeb.ApiAuthPlug makes the request's actor from the token's
  #   entry; no module under controllers/api makes one, by a function of
  #   Portfolixir.Actor or as a struct, under whatever alias.
  # - Reading an actor (its types, its author, a pattern in a function's head)
  #   is no write and passes.
  test "no API controller makes an actor of its own" do
    files = Path.wildcard("lib/portfolixir_web/controllers/api/**/*.ex")
    assert length(files) > 50

    assert for(file <- files, makes_an_actor?(LibSource.read!(file)), do: file) == []
  end

  test "an actor made in a controller is found, however it is written" do
    for {source, made?} <- [
          {"def a(c, t), do: Ledger.delete(Portfolixir.Actor.owner_ui(), t)", true},
          {"alias Portfolixir.Actor\ndef a(c), do: Ledger.b(Actor.system_job(\"x\"))", true},
          {"alias Portfolixir.Actor, as: Who\ndef a(c), do: Who.new(:owner_ui)", true},
          {"import Portfolixir.Actor\ndef a(c), do: Ledger.b(owner_ui())", true},
          {"alias Portfolixir.{Actor, Ledger}\n@me Actor.owner_ui()", true},
          {"alias Portfolixir.Actor\ndef a(c, who \\\\ Actor.owner_ui()), do: who", true},
          {"alias Portfolixir.Actor\ndef a(c), do: Ledger.b(%Actor{type: :owner_ui})", true},
          {"def a(c), do: Ledger.b(apply(Portfolixir.Actor, :owner_ui, []))", true},
          {"def a(c), do: Ledger.b(c.assigns.actor)", false},
          {"alias Portfolixir.Actor\ndef a, do: Actor.types()", false},
          {"alias Portfolixir.Actor\ndef a(%Actor{type: :owner_ui}), do: 1", false},
          {"def a(c), do: MapSet.new(c)", false}
        ] do
      assert makes_an_actor?(source) == made?, source
    end
  end

  # What Portfolixir.Actor answers about an actor; every other function of it
  # makes one.
  @actor_readers ~w(types author to_columns)a

  defp makes_an_actor?(source) do
    makers = Keyword.keys(Portfolixir.Actor.__info__(:functions)) -- @actor_readers

    [:Portfolixir, :Actor] in SourceAliases.references(source) and
      source
      |> LibSource.parse!()
      |> without_head_patterns()
      |> LibSource.found?(fn
        {:%, _meta, [_name, {:%{}, _, fields}]} -> Keyword.has_key?(fields, :type)
        {name, _meta, args} when is_atom(name) and is_list(args) -> name in makers
        node -> node in makers
      end)
  end

  # A struct in a function's head is a pattern, read and not made.
  defp without_head_patterns(tree) do
    Macro.prewalk(tree, fn
      {kind, meta, [head | body]} when kind in [:def, :defp] ->
        head = Macro.prewalk(head, &if(match?({:%, _, _}, &1), do: :pattern, else: &1))
        {kind, meta, [head | body]}

      node ->
        node
    end)
  end

  # A scope, market-data or derived-value write carries no actor, so a guard on
  # one of their tables would refuse it.
  test "exactly the journaled tables are guard-armed" do
    armed = armed_tables_in_db()

    assert Enum.sort(MapSet.difference(@armed_tables, armed)) == [],
           "journaled tables without the journal-actor guard"

    assert Enum.sort(MapSet.difference(armed, @armed_tables)) == [],
           "tables that carry the journal-actor guard and are not listed as journaled"
  end

  # User story (E25 S6, F52):
  # As the maintainer of the audit journal,
  # I want every table in the database to sit in exactly one classification —
  # armed, unarmed scope, non-journaled market data or derived,
  # so that a table added without a decision on its journaling fails the
  # build by name instead of passing every guard-coverage test unnoticed.
  #
  # Acceptance criteria:
  # - The database's tables, minus the migration ledger and the journal, are
  #   the disjoint union of the four classification sets.
  # - A table in none of them is named, and so are a table in two of them and
  #   a listed table that the database does not have.
  test "every database table is classified exactly once" do
    gaps = classification_gaps(tables_in_db())

    assert gaps.unclassified == [],
           "tables in no journal classification (armed, unarmed scope, non-journaled " <>
             "or derived) — decide and list each one:\n" <> Enum.join(gaps.unclassified, "\n")

    assert gaps.overlapping == [],
           "tables in more than one journal classification:\n" <>
             Enum.join(gaps.overlapping, "\n")

    assert gaps.absent == [],
           "classified tables that the database does not have:\n" <>
             Enum.join(gaps.absent, "\n")
  end

  # The classification must not pass vacuously.
  test "an unlisted, a doubly listed and an absent table are each named" do
    tables = tables_in_db()

    assert classification_gaps(MapSet.put(tables, "an_unclassified_table")).unclassified ==
             ["an_unclassified_table"]

    listed = MapSet.new(["securities", "an_absent_table"])
    gaps = classification_gaps(tables, [listed])
    assert gaps.overlapping == ["securities"]
    assert gaps.absent == ["an_absent_table"]
  end

  # User story (#1269):
  # As the maintainer of the audit journal,
  # I want the classifier to call a function a writer when ANY node of its
  # body is a Repo/Multi write, not only when the last node it visits is,
  # so that the gate checks every public writer instead of the few whose
  # final call happens to write.
  #
  # Acceptance criteria:
  # - A write followed by a non-write call (a return value, a broadcast) is
  #   still classified as a write, directly and through a local helper.
  # - A function with no write anywhere is not a writer.
  test "the classifier sees a write that is not the last call of a body" do
    source = """
    defmodule Synthetic do
      def write_then_ok(attrs) do
        Repo.insert!(attrs)
        :ok
      end

      def write_then_call(attrs) do
        {:ok, row} = Repo.update(attrs)
        Phoenix.PubSub.broadcast(:pubsub, "topic", row)
      end

      def multi_then_commit(attrs) do
        Multi.new() |> Multi.insert(:row, attrs) |> Repo.transaction()
      end

      def via_helper(attrs), do: helper(attrs) |> Enum.count()

      def reader(id), do: Repo.get(Thing, id)

      defp helper(attrs) do
        Repo.delete_all(attrs)
        Logger.info("deleted")
      end
    end
    """

    names = source |> writers_in() |> Enum.map(fn {name, _arity, _actor?} -> name end)

    assert Enum.sort(names) == [:multi_then_commit, :via_helper, :write_then_call, :write_then_ok]
  end

  # User story (the Sprint 22 closing act, security lens):
  # As the maintainer of the audit journal,
  # I want the classifier to follow a `defdelegate` to its target and to see
  # a local capture (`&helper/1`) as a call,
  # so that a writer reached only through either is still checked.
  #
  # Acceptance criteria:
  # - A public delegate to a writer of another module is a writer, actor-first
  #   by its own head; a delegate to a reader is not.
  # - A function that passes a writing helper as `&helper/1` is a writer.
  test "the classifier follows a defdelegate and sees a local capture" do
    target = """
    defmodule Synthetic.Store do
      def put(actor, attrs), do: Repo.insert(attrs) && actor
      def store(attrs), do: Repo.insert(attrs)
      def fetch(id), do: Repo.get(Thing, id)
    end
    """

    source = """
    defmodule Synthetic do
      alias Synthetic.Store

      defdelegate put(actor, attrs), to: Store
      defdelegate save(attrs), to: Store, as: :store
      defdelegate fetch(id), to: Store

      def each_row(rows), do: Enum.each(rows, &write_row/1)

      defp write_row(row), do: Repo.insert!(row)
    end
    """

    resolve = fn
      Synthetic.Store -> target
      _other -> nil
    end

    assert source |> writers_in(resolve) |> Enum.sort() == [
             {:each_row, 1, false},
             {:put, 2, true},
             {:save, 1, false}
           ]
  end

  defp classification_gaps(tables, extra_sets \\ []) do
    sets =
      [
        @armed_tables,
        MapSet.new(Allowlist.unarmed_scope_tables()),
        MapSet.new(Allowlist.non_journaled_tables()),
        @derived_tables
      ] ++ extra_sets

    counts = sets |> Enum.flat_map(&MapSet.to_list/1) |> Enum.frequencies()
    classified = MapSet.new(Map.keys(counts))

    %{
      unclassified:
        tables
        |> MapSet.difference(@bookkeeping_tables)
        |> MapSet.difference(classified)
        |> Enum.sort(),
      overlapping: for({table, count} <- counts, count > 1, do: table) |> Enum.sort(),
      absent: classified |> MapSet.difference(tables) |> Enum.sort()
    }
  end

  # -- AST classifier --------------------------------------------------------

  defp excluded?(key) do
    MapSet.member?(@migration_helpers, key) or MapSet.member?(@allowlisted_writers, key) or
      Map.has_key?(@system_job_writers, key) or Map.has_key?(@instance_state_writers, key) or
      Map.has_key?(@import_session_writers, key)
  end

  defp short(module), do: module |> Module.split() |> List.last() |> String.to_existing_atom()

  # {last alias segment, function} of every remote call in `ast`.
  defp remote_calls(ast) do
    {_, calls} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, segs}, fun]}, _, _args} = node, acc when is_atom(fun) ->
          {node, [{List.last(segs), fun} | acc]}

        node, acc ->
          {node, acc}
      end)

    calls
  end

  defp writes_without_actor?(writers, {module, name, arity}) do
    {name, arity, false} in Map.fetch!(writers, module)
  end

  # The actors `name` in `source` takes by itself: every `Actor.<fun>` called
  # in its own body, in the same-file functions it reaches, or behind the
  # target of its `defdelegate`.
  defp own_actors(source, name) do
    ast = LibSource.parse!(source)

    case Enum.find(collect_delegates(ast), &(&1.name == name)) do
      %{target: target, as: as} ->
        case module_source(target) do
          nil -> []
          target_source -> own_actors(target_source, as)
        end

      nil ->
        for clause <- reachable_clauses(ast, name),
            {:Actor, fun} <- remote_calls(clause.body),
            uniq: true,
            do: fun
    end
  end

  # The clauses of `name` in `ast` and of every same-file function it reaches.
  defp reachable_clauses(ast, name) do
    clauses = collect_defs(ast)
    defined = clauses |> Enum.map(& &1.name) |> MapSet.new()
    reachable = reach(MapSet.new([name]), [name], Enum.group_by(clauses, & &1.name), defined)
    Enum.filter(clauses, &MapSet.member?(reachable, &1.name))
  end

  defp mentions_attribute?(body, attribute) do
    {_, found} =
      Macro.prewalk(body, false, fn
        {:@, _, [{^attribute, _, _}]} = node, _acc -> {node, true}
        node, acc -> {node, acc}
      end)

    found
  end

  defp reach(seen, [], _by_name, _defined), do: seen

  defp reach(seen, [name | rest], by_name, defined) do
    new =
      by_name
      |> Map.get(name, [])
      |> Enum.flat_map(&collect_local_calls(&1.body, defined))
      |> Enum.reject(&MapSet.member?(seen, &1))
      |> Enum.uniq()

    reach(Enum.into(new, seen), new ++ rest, by_name, defined)
  end

  # Returns [{name, arity, actor_first?}] for every public function of `source`
  # that transitively reaches a Repo/Multi write.
  #
  # A delegate (`defdelegate`) is judged by its target (Sprint 22's closing
  # act): it writes when the function it names writes, and is actor-first by
  # its own head. `resolve` answers a target module's source, or nil.
  defp writers_in(source, resolve \\ &module_source/1) do
    ast = LibSource.parse!(source)
    clauses = collect_defs(ast)
    delegates = collect_delegates(ast)

    delegate_writers =
      for delegate <- delegates, delegate_writes?(delegate, resolve), into: MapSet.new() do
        delegate.name
      end

    defined_names =
      clauses
      |> Enum.map(& &1.name)
      |> Enum.concat(Enum.map(delegates, & &1.name))
      |> MapSet.new()

    direct =
      clauses
      |> Enum.group_by(& &1.name)
      |> Map.new(fn {name, cls} -> {name, Enum.any?(cls, &has_write_call?(&1.body))} end)
      |> Map.merge(Map.new(delegate_writers, &{&1, true}))

    local_calls =
      clauses
      |> Enum.group_by(& &1.name)
      |> Map.new(fn {name, cls} ->
        calls = cls |> Enum.flat_map(&collect_local_calls(&1.body, defined_names)) |> MapSet.new()
        {name, calls}
      end)

    writer_names = fixpoint(MapSet.new(), direct, local_calls)

    clauses
    |> Enum.concat(delegates)
    |> Enum.filter(&(&1.kind == :def and MapSet.member?(writer_names, &1.name)))
    |> Enum.group_by(&{&1.name, &1.arity})
    |> Enum.map(fn {{name, arity}, cls} ->
      {name, arity, Enum.all?(cls, &actor_first?(&1.args))}
    end)
  end

  defp delegate_writes?(%{target: target, as: as, arity: arity}, resolve) do
    case resolve.(target) do
      nil -> false
      source -> source |> writers_in(resolve) |> Enum.any?(&match?({^as, ^arity, _}, &1))
    end
  end

  # A compiled module's own source file, for a delegate's target.
  defp module_source(module) do
    with {:module, ^module} <- Code.ensure_loaded(module),
         source when is_list(source) <- module.module_info(:compile)[:source] do
      File.read!(List.to_string(source))
    else
      _not_found -> nil
    end
  end

  # Every `defdelegate` of `ast` as a public clause naming its target: the
  # module its `to:` names (through the file's aliases) and the function
  # (`as:`, else its own name).
  defp collect_delegates(ast) do
    aliases = collect_aliases(ast)

    {_, delegates} =
      Macro.prewalk(ast, [], fn
        {:defdelegate, _meta, [head, opts]} = node, acc when is_list(opts) ->
          {name, args} = head_name_args(head)
          {:__aliases__, _, segs} = Keyword.fetch!(opts, :to)
          target = Map.get(aliases, segs, Module.concat(segs))

          delegate = %{
            kind: :def,
            name: name,
            arity: length(args),
            args: args,
            target: target,
            as: Keyword.get(opts, :as, name)
          }

          {node, [delegate | acc]}

        node, acc ->
          {node, acc}
      end)

    delegates
  end

  # `alias A.B.C` maps [:C] to A.B.C.
  defp collect_aliases(ast) do
    {_, aliases} =
      Macro.prewalk(ast, %{}, fn
        {:alias, _meta, [{:__aliases__, _, segs}]} = node, acc ->
          {node, Map.put(acc, [List.last(segs)], Module.concat(segs))}

        node, acc ->
          {node, acc}
      end)

    aliases
  end

  defp fixpoint(acc, direct, local_calls) do
    next =
      Enum.reduce(direct, acc, fn {name, writes?}, set ->
        if writes? or reaches_writer?(local_calls[name] || MapSet.new(), set) do
          MapSet.put(set, name)
        else
          set
        end
      end)

    if MapSet.equal?(next, acc), do: next, else: fixpoint(next, direct, local_calls)
  end

  defp reaches_writer?(calls, writers), do: Enum.any?(calls, &MapSet.member?(writers, &1))

  defp collect_defs(ast) do
    {_, defs} =
      Macro.prewalk(ast, [], fn
        {kind, _meta, [head | rest]} = node, acc when kind in [:def, :defp] ->
          {name, args} = head_name_args(head)
          body = rest |> List.first() |> body_of()
          {node, [%{kind: kind, name: name, arity: length(args), args: args, body: body} | acc]}

        node, acc ->
          {node, acc}
      end)

    defs
  end

  defp head_name_args({:when, _, [call, _guard]}), do: head_name_args(call)
  defp head_name_args({name, _, args}) when is_atom(name) and is_list(args), do: {name, args}
  defp head_name_args({name, _, nil}) when is_atom(name), do: {name, []}

  defp body_of(kw) when is_list(kw), do: Keyword.get(kw, :do)
  defp body_of(_), do: nil

  defp has_write_call?(nil), do: false

  defp has_write_call?(body) do
    {_, found} =
      Macro.prewalk(body, false, fn
        {{:., _, [{:__aliases__, _, segs}, fun]}, _, _args} = node, acc when is_atom(fun) ->
          {node, acc or write_call?(List.last(segs), fun)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  defp write_call?(:Repo, fun), do: fun in @repo_writes
  defp write_call?(:Multi, fun), do: fun in @multi_writes
  defp write_call?(_mod, _fun), do: false

  defp collect_local_calls(nil, _defined), do: []

  defp collect_local_calls(body, defined) do
    {_, calls} =
      Macro.prewalk(body, [], fn
        # A local capture, `&helper/1`, is a call of `helper`.
        {:&, _, [{:/, _, [{name, _, context}, arity]}]} = node, acc
        when is_atom(name) and is_atom(context) and is_integer(arity) ->
          if MapSet.member?(defined, name), do: {node, [name | acc]}, else: {node, acc}

        {name, _meta, args} = node, acc when is_atom(name) and is_list(args) ->
          if MapSet.member?(defined, name), do: {node, [name | acc]}, else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    calls
  end

  defp actor_first?([]), do: false

  defp actor_first?([first | _]) do
    str = Macro.to_string(first)
    String.contains?(str, "Actor") or str in ["actor", "_actor"]
  end

  defp tables_in_db do
    %{rows: rows} =
      Repo.query!("SELECT tablename FROM pg_tables WHERE schemaname = 'public'")

    rows |> Enum.map(fn [name] -> name end) |> MapSet.new()
  end

  defp armed_tables_in_db do
    %{rows: rows} =
      Repo.query!("""
      SELECT c.relname
      FROM pg_trigger t
      JOIN pg_class c ON c.oid = t.tgrelid
      JOIN pg_proc p ON p.oid = t.tgfoid
      WHERE p.proname = 'portfolixir_require_journal_actor'
        AND NOT t.tgisinternal
      """)

    rows |> Enum.map(fn [name] -> name end) |> MapSet.new()
  end
end
