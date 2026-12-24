defmodule Portfolixir.WriteActorTest do
  use Portfolixir.DataCase, async: true
  @moduletag :sweep

  alias Portfolixir.Actor
  alias Portfolixir.Journal.Allowlist
  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  # User story:
  # As the maintainer of the audit journal,
  # I want a mechanical gate that fails when a public function that writes
  # takes no `Actor` first, unless it stands in one of the classes below with
  # its reason,
  # so that no write path can bypass attribution
  # (P2, ADR-0017, architecture amendment 1).
  #
  # Acceptance criteria:
  # - Held are the public functions of every module directly under
  #   `Portfolixir`, and whatever deeper function the pages, the API or a Mix
  #   task call.
  # - A function writes when it, or any function of `lib/` it reaches through
  #   whatever modules, calls a write of the repo or of a `Multi`, or carries
  #   a statement that writes.
  # - Behind the gate stands the per-table guard trigger, at runtime (see
  #   append_only_test.exs).

  # The public writers that take no actor, by class, each with the actors it
  # and everything it reaches write under, and its reason. Both are held to
  # below: an entry that no longer writes, or writes under another actor,
  # fails.
  @without_actor %{
    # Data backfills of immutable migrations, which run before the table is
    # armed: their arity is locked, so they cannot take an actor.
    migration: %{
      {Portfolixir.Catalog, :backfill_inferred_asset_classes, 0} =>
        {[], "the asset classes of the securities stored before the column"}
    },
    # Writes no person or token asks for (#1269): a job has no requester whose
    # actor it could take. No page and no request may call one, or it would
    # write under the job's identity instead of its own.
    job: %{
      {Portfolixir.Application, :start, 2} => {[:system_job], "the application's start"},
      {Portfolixir.Application, :after_start, 0} =>
        {[:system_job], "the boot steps: the built-in trees, the starters, the logos"},
      {Portfolixir.Catalog, :put_logo_attributes, 2} =>
        {[:system_job], "the background logo discovery's write"},
      {Portfolixir.Catalog, :put_logo_file_mark, 3} =>
        {[:system_job], "the logo reconciliation's compare-and-set"},
      {Portfolixir.Catalog, :reconcile_logos, 0} =>
        {[:system_job], "the logo reconciliation, which marks a file gone or found again"},
      {Portfolixir.Catalog, :reconcile_logos_on_boot, 0} =>
        {[:system_job], "the application start's config-gated call of reconcile_logos/0"},
      {Portfolixir.Classifications, :ensure_builtins, 0} =>
        {[:system_job], "the idempotent seed of the built-in trees"},
      {Portfolixir.Classifications, :seed_builtins_on_boot, 0} =>
        {[:system_job], "the application start's config-gated call of ensure_builtins/0"}
    },
    # A run of an outside source, on its schedule or asked for by a page or a
    # request. What it stores is what the source said, in tables that are
    # never journaled (`Allowlist.non_journaled_tables/0`); what it changes in
    # a journaled table it changes as the job.
    source: %{
      {Portfolixir.Fx, :upsert_many, 1} => {[], "exchange rates"},
      {Portfolixir.Fx.RateSync, :sync, 0} => {[], "the day's exchange rates"},
      {Portfolixir.Fx.RateSync, :backfill, 0} =>
        {[:system_job], "past exchange rates, and the settlement legs they make derivable"},
      {Portfolixir.Catalog.QuoteSync, :sync_all, 0} =>
        {[:system_job], "every security's quotes, and the currency their provider states"},
      {Portfolixir.Catalog.QuoteSync, :sync_security, 1} =>
        {[:system_job], "one security's quotes, and the currency their provider states"},
      {Portfolixir.Chains, :refresh, 2} =>
        {[:system_job], "a chain's state, and the halvings it has passed"},
      {Portfolixir.News, :fetch_due, 2} =>
        {[:system_job], "the due feeds' items, and the domains they name as sources"},
      {Portfolixir.News, :fetch_now, 2} =>
        {[:system_job], "one feed's items, and the domains they name as sources"}
    },
    # What follows from the news items stored, in the same staging tables
    # (ADR-0056 B7), and each digest reader's bookmark.
    news: %{
      {Portfolixir.News, :assign_aggregator_items, 2} =>
        {[], "the securities the items name, and their stories"},
      {Portfolixir.News, :rematch_recent, 1} => {[], "the same again, after an alias changed"},
      {Portfolixir.News, :forget_security, 2} =>
        {[], "a security taken out of the items, inside its journaled delete"},
      {Portfolixir.News, :digest_consumer, 4} => {[], "a digest reader's confirmed position"}
    },
    # The Portfolio Performance import journals every record it creates under
    # `Actor.import_session/0`, the actor ADR-0017 gives bulk imports, whichever
    # page started it.
    import: %{
      {Portfolixir.Imports, :apply, 2} =>
        {[:import_session, :system_job],
         "the import's records; the rates it then lacks are fetched by the job"}
    },
    # The import run inside a transaction that is always rolled back: they
    # leave nothing written.
    dry_run: %{
      {Portfolixir.Imports, :reimport_counts, 2} =>
        {[:import_session], "what the import would book"},
      {Portfolixir.Imports, :cash_corrections, 2} =>
        {[:import_session, :owner_ui],
         "the bookings to correct, a correction told from an edit by its actor"}
    },
    # Fixed keys of the `settings` table, an unarmed scope table whose instance
    # state the instance writes without an actor by design (#1272, H61;
    # `Portfolixir.Journal.Allowlist`). The keys that are the operator's choice
    # are written by actor-first functions, and none of these reaches the
    # default view's (checked below).
    instance_state: %{
      {Portfolixir.Settings, :dismiss_migration_notice, 0} =>
        {[], "the one-time portfolio-migration notice's dismissal"},
      {Portfolixir.Settings, :reset_migration_notice, 0} =>
        {[], "the seed rollback's reset of that dismissal"},
      {Portfolixir.Settings, :add_fx_history_sought, 1} =>
        {[], "the currencies a completed FX history backfill sought (#1120)"}
    },
    # The journal itself.
    journal: %{
      {Portfolixir.Journal, :record, 3} =>
        {[], "takes the actor second, after the `Multi` it adds the entry to"}
    }
  }

  # Functions outside the web layer that name the operator or a token as the
  # actor, each with its reason.
  @names_the_operator %{
    {Portfolixir.Imports, :correction_actor, 0} =>
      "writes nothing: the Imports page hands it to `correct_listed_cash/4`"
  }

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

  # `Repo.transaction` is deliberately NOT a write: a read-only transaction
  # writes nothing. A writing one is seen by the writes it contains.
  @writes ~w(insert insert! update update! delete delete! insert_all update_all
             delete_all insert_or_update insert_or_update!)a
  @writing_statement ~r/\b(insert\s+into|update\s+\w+\s+(as\s+\w+\s+)?set|delete\s+from)\b/i

  # The compiled functions of `lib/` and those among them that write, read
  # once for every case.
  setup_all do
    functions = lib_functions()
    %{functions: functions, writers: writers(functions)}
  end

  test "every public writer takes an Actor first or stands in a class", context do
    unnamed = without_actor(context) -- Map.keys(exempt())

    assert unnamed == [],
           "public functions that write and take no Actor first (P2, FR-28); make them " <>
             "actor-first, or name them in a class with a reason:\n#{lines(unnamed)}"
  end

  test "every exempt writer still writes, under the actors of its entry alone", context do
    unattributed = without_actor(context)

    wrong =
      for {writer, {actors, _reason}} <- exempt(),
          found <- [if(writer in unattributed, do: context |> reached(writer) |> named_actors())],
          found != actors,
          do: {writer, found}

    assert wrong == [],
           "write under other actors (named last) than their entry says, or, with nil, " <>
             "no longer write without one:\n#{lines(wrong)}"
  end

  # The caller knows who asked. A function of the domain that names the
  # operator, or a token, journals another's write as theirs.
  test "only the web layer names the operator or a token as the actor", %{functions: functions} do
    named =
      for {{module, _name, _arity} = function, read} <- functions,
          domain?(module) and module != Actor,
          Enum.any?(read.actors, &(&1 in [:owner_ui, :api_token_rw, :api_token_ro])),
          do: function

    assert Enum.sort(named) == Enum.sort(Map.keys(@names_the_operator))
  end

  # An import's entry allows the job, which fetches the rates the import then
  # lacks. What the import itself creates is the import's.
  test "no module of the import names the job as the actor", %{functions: functions} do
    named =
      for {{module, _name, _arity} = function, read} <- functions,
          match?(["Portfolixir", "Imports" | _], Module.split(module)),
          :system_job in read.actors,
          do: function

    assert named == [],
           "journal an import's records as a job's (ADR-0017):\n#{lines(named)}"
  end

  # The default view is the operator's choice, journaled by `set_default_view/2`.
  test "no instance-state writer reaches the default-view key (#1272)", context do
    key =
      "lib/portfolixir/settings.ex"
      |> File.read!()
      |> Code.string_to_quoted!()
      |> LibSource.attributes()
      |> Map.fetch!(:default_view_key)

    bad =
      for {writer, _entry} <- @without_actor.instance_state,
          context |> reached(writer) |> Enum.any?(&(key in &1.strings)),
          do: writer

    assert bad == []
  end

  test "no page, request or Mix task calls a job's or a migration's writer", context do
    whole = &whole(context.functions, &1)
    barred = Enum.map(Map.keys(@without_actor.job) ++ Map.keys(@without_actor.migration), whole)

    callers =
      for {{module, _name, _arity} = caller, read} <- context.functions,
          not domain?(module),
          call <- read.calls,
          whole.(call) in barred,
          do: {caller, call}

    assert callers == [],
           "a write asked for by a person or a token goes through an actor-first " <>
             "writer:\n#{lines(callers)}"
  end

  # The reading once kept only the last call of a body and so saw 7 writers
  # instead of 62 (#1269). It saw 175 when this was written: far fewer means
  # it stopped seeing them.
  test "the reading sees the public writers", context do
    assert length(public_writers(context)) >= 150
  end

  # User story (#1269; the Sprint 22 closing act, security lens):
  # As the maintainer of the audit journal,
  # I want a function called a writer whichever way it comes to write,
  # so that the gate checks every public writer instead of those written the
  # usual way.
  {:module, store, store_beam, _} =
    defmodule Store do
      @compile {:debug_info, true}

      def put(actor, attrs), do: {actor, Repo.insert(attrs)}
      def store(attrs), do: Repo.insert(attrs)
      def fetch(id), do: Repo.get(Portfolixir.Buckets.Bucket, id)
    end

  {:module, sample, sample_beam, _} =
    defmodule Sample do
      @compile {:debug_info, true}

      alias Ecto.Multi
      alias Portfolixir.WriteActorTest.Store

      # Each of these writes and takes no actor.
      def not_the_last_call(row) do
        {:ok, stored} = Repo.update(row)
        send(self(), {:stored, stored})
      end

      def in_a_multi(row), do: Multi.new() |> Multi.insert(:row, row) |> Repo.transaction()

      def with_the_repo_of_a_step(rows) do
        Multi.new()
        |> Multi.run(:rows, fn repo, _changes -> {:ok, repo.delete_all(rows)} end)
        |> Repo.transaction()
      end

      def as_a_statement(id), do: Repo.query!("DELETE FROM buckets WHERE id = $1", [id])
      def through_a_helper(row), do: {:ok, helper(row)}
      def through_a_capture(rows), do: Enum.each(rows, &helper/1)
      def through_another_module(row), do: Store.store(row)
      def under_an_actor_of_its_own(row), do: Store.put(Actor.owner_ui(), row)
      defdelegate through_a_delegate(row), to: Store, as: :store
      def a_default_for_the_actor(actor \\ Actor.owner_ui(), row), do: Store.put(actor, row)

      # Each of these takes the actor first.
      def struct_first(%Actor{} = actor, row), do: Store.put(actor, row)
      def name_first(actor, row, opts \\ []), do: {opts, Store.put(actor, row)}
      defdelegate put(actor, row), to: Store

      # Neither writes: a read, and a field that has a write's name.
      def reads(id), do: Store.fetch(id)
      def field(change), do: change.delete

      defp helper(row) do
        Repo.delete!(row)
        :ok
      end
    end

  @sample sample
  @samples [{store, store_beam}, {sample, sample_beam}]

  test "a write is seen in every spelling, and only a write" do
    functions = @samples |> Enum.flat_map(fn {_module, beam} -> functions(beam) end) |> linked()
    writers = writers(functions)

    unattributed =
      for {{@sample, name, arity} = function, %{public?: true, actor_first?: false}} <- functions,
          function in writers,
          do: {name, arity}

    assert Enum.sort(unattributed) == [
             a_default_for_the_actor: 1,
             as_a_statement: 1,
             in_a_multi: 1,
             not_the_last_call: 1,
             through_a_capture: 1,
             through_a_delegate: 1,
             through_a_helper: 1,
             through_another_module: 1,
             under_an_actor_of_its_own: 1,
             with_the_repo_of_a_step: 1
           ]

    assert named_actors([functions[{@sample, :under_an_actor_of_its_own, 1}]]) == [:owner_ui]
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
          {"alias Portfolixir.Actor\ndef a(c, type), do: Ledger.b(%Actor{type: type})", true},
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
  # one of their tables would refuse it. A guard counts when it is enabled and
  # fires before each inserted, changed and deleted row.
  test "exactly the journaled tables are guard-armed" do
    armed = armed_tables_in_db()

    unarmed = Enum.sort(MapSet.difference(@armed_tables, armed))
    unlisted = Enum.sort(MapSet.difference(armed, @armed_tables))

    assert unarmed == [], "journaled tables without the journal-actor guard:\n#{lines(unarmed)}"

    assert unlisted == [],
           "tables that carry the journal-actor guard and are not listed as journaled:\n" <>
             lines(unlisted)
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

  # -- The public writers ----------------------------------------------------

  defp exempt,
    do: Enum.reduce(@without_actor, %{}, fn {_class, of}, all -> Map.merge(all, of) end)

  defp lines(found), do: Enum.map_join(found, "\n", &inspect/1)

  # A function and its shorter form, with an argument left to its default, are
  # named once, by the whole function.
  defp without_actor(%{functions: functions} = context) do
    found = context |> public_writers() |> Enum.reject(&functions[&1].actor_first?)

    found
    |> Enum.reject(&(whole(functions, &1) != &1 and whole(functions, &1) in found))
    |> Enum.sort()
  end

  # The writers a caller outside the domain can reach by name: those of a
  # module directly under `Portfolixir`, and those a page, a request or a Mix
  # task calls.
  defp public_writers(%{functions: functions, writers: writers}) do
    called =
      for {{module, _name, _arity}, read} <- functions,
          not domain?(module),
          call <- read.calls,
          into: MapSet.new(),
          do: call

    for {module, _name, _arity} = writer <- writers,
        domain?(module) and functions[writer].public?,
        match?([_, _], Module.split(module)) or writer in called,
        do: writer
  end

  defp domain?(module), do: match?(["Portfolixir" | _], Module.split(module))

  # The functions that write, by themselves or through one they call. The
  # derived layer's are left out: what it stores is rebuilt from the ledger at
  # any time, and is neither journaled nor armed (`@derived_tables`), so a read
  # that keeps its answer there is no write. The repo is what they call.
  defp writers(functions) do
    followed =
      Map.reject(functions, fn {{module, _name, _arity}, _read} ->
        module == Repo or match?(["Portfolixir", "Derived" | _], Module.split(module))
      end)

    callers =
      for {function, read} <- followed, call <- read.calls, reduce: %{} do
        callers -> Map.update(callers, call, [function], &[function | &1])
      end

    direct = for {function, read} <- followed, writes?(read), do: function
    grow(MapSet.new(direct), direct, &Map.get(callers, &1, []))
  end

  defp writes?(read) do
    Enum.any?(read.calls, &write?/1) or Enum.any?(read.strings, &(&1 =~ @writing_statement))
  end

  defp write?({module, name, _arity}) when module in [Repo, Ecto.Multi], do: name in @writes
  # The repo that a step of a `Multi` is handed, or any other value.
  defp write?({:value, name, arity}), do: name in @writes and arity > 0
  defp write?(_call), do: false

  # `function` and every function it reaches.
  defp reached(%{functions: functions}, function) do
    MapSet.new([function])
    |> grow([function], &Enum.filter(functions[&1].calls, fn call -> functions[call] end))
    |> Enum.map(&functions[&1])
  end

  defp grow(seen, [], _next), do: seen

  defp grow(seen, [function | rest], next) do
    new = function |> next.() |> Enum.reject(&(&1 in seen)) |> Enum.uniq()
    grow(Enum.into(new, seen), new ++ rest, next)
  end

  defp named_actors(reads), do: reads |> Enum.flat_map(& &1.actors) |> Enum.uniq() |> Enum.sort()

  # -- The compiled functions ------------------------------------------------
  #
  # Read from what the compiler kept of `lib/`, not from its text: there every
  # alias, import, delegate, pipe and capture is the call it stands for.

  defp lib_functions do
    :portfolixir
    |> Application.app_dir("ebin/*.beam")
    |> Path.wildcard()
    |> Task.async_stream(&(&1 |> String.to_charlist() |> functions() |> of_lib()),
      ordered: false,
      timeout: :infinity
    )
    |> Enum.flat_map(fn {:ok, functions} -> functions end)
    |> linked()
  end

  # `test/support` is compiled beside `lib/`.
  defp of_lib([{_function, %{file: file}} | _] = functions),
    do: if(String.starts_with?(Path.relative_to_cwd(file), "lib/"), do: functions, else: [])

  defp of_lib([]), do: []

  # A module's functions, `{{module, name, arity}, read}`, from its file's name
  # or its compiled code.
  defp functions(beam) do
    {:ok, {module, [debug_info: {:debug_info_v1, backend, data}]}} =
      :beam_lib.chunks(beam, [:debug_info])

    {:ok, compiled} = backend.debug_info(:elixir_v1, module, data, [])

    domain? = domain?(module)

    for {{name, arity}, kind, _meta, clauses} <- compiled.definitions do
      nodes = clauses |> Enum.map(fn {_, _, _, body} -> body end) |> nodes()

      {{module, name, arity},
       %{
         file: compiled.file,
         public?: kind == :def,
         actor_first?: Enum.all?(clauses, fn {_, args, _, _} -> actor?(List.first(args)) end),
         default: default(clauses, module),
         calls: nodes |> Enum.map(&call(&1, module)) |> Enum.reject(&is_nil/1) |> Enum.uniq(),
         # No statement stands in a page, and its words are many.
         strings: if(domain?, do: Enum.filter(nodes, &is_binary/1), else: []),
         actors: if(module == Actor or generated?(name), do: [], else: named(nodes))
       }}
    end
  end

  defp nodes(tree) do
    {_tree, nodes} = Macro.prewalk(tree, [], &{&1, [&1 | &2]})
    nodes
  end

  defp actor?({name, _, context}) when name in [:actor, :_actor] and is_atom(context), do: true
  defp actor?(pattern), do: LibSource.found?(pattern, &match?({:%, _, [Actor, _]}, &1))

  # The types of actor a body names, as `Actor.owner_ui()` or as `:owner_ui`.
  defp named(nodes), do: nodes |> Enum.filter(&(&1 in Actor.types())) |> Enum.uniq()

  # `__schema__/2` and its like list the values an `Ecto.Enum` field takes.
  defp generated?(name), do: name |> Atom.to_string() |> String.starts_with?("__")

  # The clause the compiler writes for an argument's default hands on to the
  # function with every argument.
  defp default([{_, args, _, {:super, meta, handed_on}}], module) do
    if meta[:default] do
      {_kind, name} = meta[:super]
      %{of: {module, name, length(handed_on)}, first?: variable(args) == variable(handed_on)}
    end
  end

  defp default(_clauses, _module), do: nil

  defp variable([{name, _, context} | _]) when is_atom(context), do: name
  defp variable(_none_or_a_value), do: nil

  # The clause for an argument left out takes the actor first when it hands its
  # own first argument on to a function that does.
  defp linked(functions) do
    functions = Map.new(functions)

    Map.new(functions, fn
      {function, %{default: %{} = default} = read} ->
        first? = default.first? and functions[default.of].actor_first?
        {function, %{read | actor_first?: first?}}

      function ->
        function
    end)
  end

  defp whole(functions, function) do
    case functions[function] do
      %{default: %{of: whole}} -> whole
      _no_default -> function
    end
  end

  defp call({:super, meta, args}, module) when is_list(args) do
    {_kind, name} = meta[:super]
    {module, name, length(args)}
  end

  defp call({:&, _, [{:/, _, [{{:., _, [receiver, name]}, _, _}, arity]}]}, _module),
    do: {receiver(receiver), name, arity}

  defp call({:&, _, [{:/, _, [{name, _, context}, arity]}]}, module)
       when is_atom(name) and is_atom(context),
       do: {module, name, arity}

  defp call({{:., _, [receiver, name]}, _, args}, _module) when is_atom(name),
    do: {receiver(receiver), name, length(args)}

  defp call({name, _, args}, module) when is_atom(name) and is_list(args),
    do: {module, name, length(args)}

  defp call(_node, _module), do: nil

  defp receiver(module) when is_atom(module), do: module
  defp receiver(_value), do: :value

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
        AND t.tgenabled IN ('O', 'A')
      GROUP BY c.relname
      -- row (1), before (2), insert (4), delete (8), update (16)
      HAVING bit_or(t.tgtype::int) & 31 = 31
      """)

    rows |> Enum.map(fn [name] -> name end) |> MapSet.new()
  end
end
