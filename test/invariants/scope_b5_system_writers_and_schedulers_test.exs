defmodule Portfolixir.Invariants.ScopeB5SystemWritersAndSchedulersTest do
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Actor
  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases
  alias Portfolixir.SourceValues

  # NFR-9 backstop B5 (Sprint 16 Lane N, #885). The gates it backs, as
  # registered in scope_b7_gate_registry_test.exs:
  #   gate:nongoal.automated_trading_or_payment
  #   gate:gated.level_d_backtesting
  #   gate:gated.b3_3_data_acquisition
  #   gate:gated.b3_7_push_delivery
  #   gate:gated.phase3_readonly_sync
  #
  # User story:
  # As the operator whose instance prepares decisions and never acts,
  # I want every module that writes the books as the system itself, and every
  # process that wakes itself up, to be listed by name with its reason, the
  # dormant what-if marker of the audit journal to stay unwritten, and the
  # date line of a policy rule to be out of the web layer's reach,
  # so that automation (a sync, a push, a trading loop), a persisted what-if
  # scenario, or a rule backdated into the history it is judged against
  # cannot arrive without a reviewer reading its registry entry first.
  #
  # Acceptance criteria:
  # - Every `system_job` actor built in lib/ is registered by module and label
  #   with a reason, whatever name the module gives Portfolixir.Actor; a new one
  #   fails until registered, and a registered one that no longer exists fails
  #   as stale. So is a module that names the type otherwise, or builds an actor
  #   of a type it does not spell out.
  # - Portfolixir.Actor builds a system actor in the one function named for it,
  #   its public functions are these and no more, no module imports it, and none
  #   hands a system actor out to another.
  # - Every module in lib/ that schedules its own wake-up (a timer message, an
  #   interval, a sleep loop, a GenServer timeout, a `receive ... after`, a
  #   cron library) is registered with a reason, under the same two-way rule.
  # - The audit journal's `scenario_id` (ADR-0017's marker for persisted
  #   what-if writes, FR-27, level (d)) stays dormant: only the registered
  #   modules name it, no call passes it, no table is named for a scenario and
  #   nothing references the column.
  # - No web module moves a policy rule's as-of line: none passes options to a
  #   rules function that reads "today" from them, none passes `today:` at all,
  #   and none builds a rule version outside `Portfolixir.Portfolios.PolicyRules`.
  # - Each matcher catches a synthetic violation, so a clean tree cannot pass
  #   vacuously.

  # `{module, system_job label} => reason`; `:named` for a module that names the
  # type and builds no actor of it, `:any_type` for an actor whose type is read
  # at run time.
  @system_writers %{
    {"Portfolixir.Catalog", "logo"} =>
      "logo bookkeeping on a security (#766): presentation metadata, journaled under " <>
        "the fixed logo actor; it books nothing",
    # --- Sprint 28 Q3 (#1415) begin ---
    {"Portfolixir.Catalog.QuoteSync", "quote_sync"} =>
      "records on a security the currency its quote provider stated at a sync, a refused " <>
        "answer's too (#1411, #1415): provider_currency and the time it was read, written " <>
        "only when it differs from the stored one, journaled under its own label; it fetches " <>
        "nothing itself, stores no quote and books nothing",
    # --- Sprint 28 Q3 (#1415) end ---
    {"Portfolixir.Catalog", "logo_reconcile"} =>
      "marks a stored logo whose file is gone from the logo directory, and unmarks it " <>
        "when the file is back (#933): presentation metadata on a security, a compare-and-set " <>
        "under the row lock, journaled under its own label so a reader tells it from " <>
        "discovery; it never clears a path and books nothing",
    {"Portfolixir.Classifications", "builtin_seed"} =>
      "seeds the built-in asset-class and currency trees at boot (#529), derived " <>
        "from the catalog's own data",
    {"Mix.Tasks.Portfolixir.BackfillSettlementLegs", "settlement_backfill"} =>
      "an operator-run, one-shot repair of settlement legs from recorded transactions",
    {"Portfolixir.Fx.RateSync", "settlement_backfill"} =>
      "the same settlement-leg repair, run as the last step of a history backfill that " <>
        "stored rates (#1196, ADR-0015's amendment of 2026-10-09): it derives the legs of " <>
        "imported trades from those stored rates, journaled per row; it fetches nothing",
    {"Mix.Tasks.Portfolixir.SeedScopeBuckets", "portfolio_scope_seed"} =>
      "an operator-run seed turning portfolios into scope buckets and views (ADR-0024)",
    {"Mix.Tasks.Portfolixir.Derived.Measure", "derived_measure"} =>
      "a developer-run synthetic ledger for timing the derived values (ADR-0039 §2), " <>
        "refused beside an existing portfolio unless asked for (K04)",
    # --- Sprint 27 N3 (ADR-0056 B7) --------------------------------------
    {"Portfolixir.News.Fetcher", "news_fetch"} =>
      "the news fetcher (ADR-0056 §5, B7): writes a fetched feed's items, its day " <>
        "counters and its health columns, a staging area retention empties, unjournaled " <>
        "(Journal.Allowlist); it books nothing and changes no feed's registration",
    # --- end Sprint 27 N3 ------------------------------------------------
    # --- Sprint 27 N6 (ADR-0056 §12, B7) ---------------------------------
    {"Portfolixir.News.Retention", "news_retention"} =>
      "the news retention run (ADR-0056 §12, B7): deletes items first seen more than 90 " <>
        "days ago unless promoted or linked to a note, the stories they leave empty, and " <>
        "day counters older than 30 days, and recomputes the stories that lost members; a " <>
        "staging area, unjournaled (Journal.Allowlist); it books nothing",
    # --- end Sprint 27 N6 ------------------------------------------------
    # --- Sprint 29 H3 (ADR-0059 §10) -------------------------------------
    {"Portfolixir.Chains.Reader", "chain_read"} =>
      "the chain reader (ADR-0059 §5, §6; ADR-0048's amendment of 2026-11-12, item 4): the " <>
        "only writer of halving events on a security bound to a chain with a source, each " <>
        "write journaled under this label; past halvings from the chain's blocks, the next " <>
        "one as an unconfirmed window at most once a day; it books nothing and writes no " <>
        "other event kind",
    # --- end Sprint 29 H3 ------------------------------------------------
    # --- Sprint 32 S3 (ADR-0062's amendment of 2026-11-25, point 5) -------
    {"Portfolixir.Dashboards.Starters", "dashboard_starters"} =>
      "stores each starter dashboard once, at boot, as a copy of its template, and " <>
        "records its key so a deleted starter is never stored again; journaled under " <>
        "this label; a dashboard is arrangement, it holds no figure and books nothing",
    # --- end Sprint 32 S3 ------------------------------------------------
    {"PortfolixirWeb.JournalLive", :named} =>
      "the journal page's filter by author offers the instance's own writes; it reads",
    {"Portfolixir.Tax.AuthorBackfill", :named} =>
      "leaves the instance's own journal entries out when it looks for a tax row's " <>
        "author; it compares the type and builds no actor of it",
    {"Portfolixir.Tax.AuthorBackfill", :any_type} =>
      "asks Actor.author/1 which hand a journaled write came from; the actor is handed " <>
        "to no writer",
    {"Portfolixir.Portfolios.PolicyRuleAuthorBackfill", :any_type} =>
      "asks which hand a rule's journaled write came from; the actor is handed to no writer",
    {"Portfolixir.Portfolios.PolicyRuleNameAuthorBackfill", :any_type} =>
      "asks which hand a rule's journaled name came from; the actor is handed to no writer"
  }

  # The functions of Portfolixir.Actor. A new one that builds an actor is a new
  # way to write, so it is read here first.
  @actor_functions [
    __struct__: 0,
    __struct__: 1,
    api_token_ro: 0,
    api_token_ro: 1,
    api_token_rw: 0,
    api_token_rw: 1,
    author: 1,
    import_session: 0,
    import_session: 1,
    new: 1,
    new: 2,
    owner_ui: 0,
    system_job: 0,
    system_job: 1,
    to_columns: 1,
    types: 0
  ]

  # `module => reason`.
  @self_scheduling %{
    "Portfolixir.Catalog.QuoteSync" =>
      "the periodic quote sync — quotes sit inside the line B3.3 draws (ADR-0005)",
    "Portfolixir.Fx.RateSync" =>
      "the periodic ECB rate sync, and after its boot sync the one-shot history " <>
        "backfill when a booking predates its currency's rates (#1120) — FX sits " <>
        "inside the line B3.3 draws (ADR-0007)",
    "Portfolixir.Catalog.LogoDiscovery" =>
      "drains the missing-logo queue and rescans it periodically; fetches images, " <>
        "writes presentation metadata only",
    "Portfolixir.Derived.Refresher" =>
      "debounces the rebuild of durable derived values after a write (ADR-0039)",
    "Portfolixir.Derived.PostCommit" =>
      "bumps a data version once more after the commit of the write that marked it " <>
        "pending (E25 S6, F47), and on its interval compacts the version log to the " <>
        "newest settled event per basis (H10); it writes derived bookkeeping only",
    "Portfolixir.Portfolios.Performance.Warmup" =>
      "re-warms the performance basis at the local day rollover (ADR-0039 amendment)",
    "Portfolixir.Auth.Throttle" =>
      "sweeps expired login-throttle entries from its ETS table (ADR-0045)",
    "Portfolixir.Imports.PreviewStore" =>
      "sweeps expired import previews; the preview itself waits for a confirm",
    "PortfolixirWeb.PortfolioLive" =>
      "clears the FX-sync success flash three seconds after it shows; dies with the page",
    "PortfolixirWeb.ImportsLive" =>
      "shows the recount's cue once the dry run has run half a second (#1180); " <>
        "writes nothing, dies with the page",
    "PortfolixirWeb.LiveUiAuth" =>
      "re-checks an open page's UI login when its lifetime runs out (H19) and sends the " <>
        "page to the login; writes nothing, dies with the page",
    # --- Sprint 27 N3 (ADR-0056 §5, B7) ----------------------------------
    "Portfolixir.News.Fetcher" =>
      "waits for its slot on sec.gov's pace (at most 10 requests a second, ADR-0056 §5) " <>
        "inside the one feed's fetch task; it sends nothing on a schedule of its own",
    "Portfolixir.News.Scheduler" =>
      "the news scheduler (ADR-0056 §5, B6): ticks every minute and fetches the enabled " <>
        "feeds that are due, each in its own task; it runs exactly where the quote sync runs " <>
        "(production, development with PORTFOLIXIR_BACKGROUND_FETCH, never in tests), and " <>
        "with no enabled feed it requests nothing; the first tick of each server day also " <>
        "runs the news retention (News.Retention, N6) after its fetches, in the same task",
    # --- end Sprint 27 N3 ------------------------------------------------
    # --- Sprint 29 H3 (ADR-0059 §10) -------------------------------------
    "Portfolixir.Chains.Reader" =>
      "the chain reader (ADR-0059 §10): a minute after boot and then every 6 hours it reads " <>
        "Bitcoin's tip and a few blocks over the Esplora adapter, in a task of its own; it " <>
        "runs exactly where the quote sync runs (production, development with " <>
        "PORTFOLIXIR_BACKGROUND_FETCH, never in tests), and with no security bound to a " <>
        "chain with a source it requests nothing"
    # --- end Sprint 29 H3 ------------------------------------------------
  }

  # Modules allowed to name the journal's `scenario_id` at all: the writer
  # seam that stores it (defaulting to nil), the schema, the API read-out, and
  # a reader that filters on it to leave what-if entries out.
  @scenario_modules %{
    "Portfolixir.Journal" => "the journal's writer seam; nothing passes the option",
    "Portfolixir.Journal.Entry" => "the audit-journal schema carrying the dormant column",
    "PortfolixirWeb.Api.V1.JSON" => "serializes the column on the journal read (always nil)",
    "Portfolixir.Lifecycle.FormerNamesBackfill" =>
      "reads the column only in an is_nil filter, so the former-name backfill " <>
        "(ADR-0050 §4) never replays a what-if rename; it writes no scenario_id"
  }

  @scheduler_calls %{
    Process: ~w(send_after sleep)a,
    erlang: ~w(send_after start_timer)a,
    timer: ~w(send_after send_interval apply_after apply_interval apply_repeatedly sleep)a
  }

  @lib Path.wildcard("lib/**/*.ex")
  @web Path.wildcard("lib/portfolixir_web/**/*.ex")

  describe "the registries" do
    test "every system_job writer is registered with a reason" do
      found =
        @lib |> naming(~w(Actor system_job)) |> Enum.flat_map(&system_writers/1) |> MapSet.new()

      assert MapSet.size(found) > 0, "the system-writer scan found nothing"

      assert_registry(found, @system_writers, "system_job writers")
    end

    test "a system actor comes from its own constructor alone, and no module hands one out" do
      assert Actor.__info__(:functions) == @actor_functions

      for build <- [&Actor.owner_ui/0, &Actor.api_token_rw/0, &Actor.api_token_ro/0] do
        refute build.().type == :system_job, inspect(build)
      end

      refute Actor.import_session("system_job").type == :system_job

      shared = Enum.flat_map(@lib, &shared_actors(LibSource.read!(&1), &1))

      assert shared == [],
             "Every module that writes as the system builds its own actor, which the registry " <>
               "above names (NFR-9 B5):\n" <> Enum.join(shared, "\n")
    end

    test "every self-scheduling process is registered with a reason" do
      found = @lib |> Enum.flat_map(&self_scheduling(LibSource.read!(&1))) |> MapSet.new()

      assert MapSet.size(found) > 0, "the scheduler scan found nothing"

      assert_registry(found, @self_scheduling, "self-scheduling modules")
    end
  end

  describe "the dormant scenario marker" do
    test "only the registered modules name scenario_id, and no call passes it" do
      named = @lib |> naming("scenario_id") |> Enum.flat_map(&scenario_mentions/1) |> MapSet.new()

      assert_registry(named, @scenario_modules, "modules naming scenario_id")

      passed = Enum.flat_map(@lib, &scenario_writes(LibSource.read!(&1), &1))

      assert passed == [],
             "A persisted what-if write is FR-27, behind the level-(d) gate:\n" <>
               Enum.join(passed, "\n")
    end

    test "no table is named for a scenario and nothing references the column" do
      %{rows: tables} =
        Repo.query!("""
        SELECT table_name FROM information_schema.tables
        WHERE table_schema = current_schema() AND table_name LIKE '%scenario%'
        """)

      assert tables == []

      %{rows: [[column]]} =
        Repo.query!("""
        SELECT count(*) FROM information_schema.columns
        WHERE table_schema = current_schema()
          AND table_name = 'audit_journal' AND column_name = 'scenario_id'
        """)

      assert column == 1, "the scan did not find audit_journal.scenario_id"

      %{rows: [[foreign_keys]]} =
        Repo.query!("""
        SELECT count(*)
        FROM information_schema.key_column_usage k
        JOIN information_schema.table_constraints c
          ON c.constraint_name = k.constraint_name AND c.table_schema = k.table_schema
        WHERE k.table_schema = current_schema()
          AND k.table_name = 'audit_journal' AND k.column_name = 'scenario_id'
          AND c.constraint_type = 'FOREIGN KEY'
        """)

      assert foreign_keys == 0
    end
  end

  describe "the policy rules' as-of line" do
    test "no web module moves it" do
      line_movers = line_movers(LibSource.read!("lib/portfolixir/portfolios/policy_rules.ex"))

      assert Map.has_key?(line_movers, :add_version),
             "the versioning edit no longer reads today from its options; the scan is broken"

      offenders = Enum.flat_map(@web, &as_of_violations(LibSource.read!(&1), &1, line_movers))

      assert offenders == [],
             "The web layer must not move a policy rule's as-of line (NFR-9 B5, " <>
               "level (d)):\n" <> Enum.join(offenders, "\n")
    end
  end

  describe "the matchers (self-test: a clean tree cannot pass vacuously)" do
    test "a synthetic system writer is found and fails the registry" do
      source = """
      defmodule Portfolixir.SyntheticSync do
        alias Portfolixir.Actor

        def run, do: write(Actor.system_job("account_sync"))
        def other, do: write(Actor.new(:system_job, "night_run"))
        def raw, do: write(%Actor{type: :system_job})
        def owner, do: write(Actor.owner_ui())
      end
      """

      found = MapSet.new(system_writers(source))

      assert found ==
               MapSet.new([
                 {"Portfolixir.SyntheticSync", "account_sync"},
                 {"Portfolixir.SyntheticSync", "night_run"},
                 {"Portfolixir.SyntheticSync", nil}
               ])

      assert unregistered(found, @system_writers) == found
    end

    test "a system actor is found under any name, and read where it is only matched" do
      source = """
      defmodule Portfolixir.SyntheticRenamed do
        alias Portfolixir.Actor, as: Who

        def run(actor \\\\ Who.system_job("renamed")), do: write(actor)
        def task, do: Enum.map(["queue"], &Who.system_job/1)
        def literal, do: write(%Who{type: :system_job, label: "literal"})
      end

      defmodule Portfolixir.SyntheticImported do
        import Portfolixir.Actor

        def run, do: write(system_job("imported"))
      end

      defmodule Portfolixir.SyntheticNamed do
        def updated(actor), do: write(%{actor | type: :system_job})
      end

      defmodule Portfolixir.SyntheticApplied do
        def applied, do: apply(Portfolixir.Actor, :system_job, ["applied"])
      end

      defmodule Portfolixir.SyntheticText do
        def read, do: write(Portfolixir.Actor.new(String.to_existing_atom("system_job")))
      end

      defmodule Portfolixir.SyntheticReader do
        alias Portfolixir.Actor

        def name(:system_job), do: "System"
        def name(%Actor{type: type}), do: type
      end
      """

      assert MapSet.new(system_writers(source)) ==
               MapSet.new([
                 {"Portfolixir.SyntheticRenamed", "renamed"},
                 {"Portfolixir.SyntheticRenamed", nil},
                 {"Portfolixir.SyntheticRenamed", "literal"},
                 {"Portfolixir.SyntheticImported", "imported"},
                 {"Portfolixir.SyntheticNamed", :named},
                 {"Portfolixir.SyntheticApplied", :named},
                 {"Portfolixir.SyntheticText", :any_type},
                 {"Portfolixir.SyntheticText", :named}
               ])
    end

    test "a system actor another module could take is found, and so is an import" do
      source = """
      defmodule Portfolixir.SyntheticShared do
        alias Portfolixir.Actor

        def actor, do: job()
        def written, do: write(job())
        defp job, do: Actor.system_job("logo")
      end
      """

      assert ["synthetic.ex: actor hands out a system actor"] =
               shared_actors(source, "synthetic.ex")

      assert ["synthetic.ex: imports Portfolixir.Actor"] =
               shared_actors(
                 "defmodule A do\n  import Portfolixir.Actor, only: [new: 2]\nend",
                 "synthetic.ex"
               )
    end

    test "a synthetic self-scheduling process is found, a duration helper is not" do
      source = """
      defmodule Portfolixir.SyntheticPoller do
        use GenServer

        @interval :timer.hours(6)

        def init(state) do
          :timer.send_interval(@interval, :poll)
          {:ok, state}
        end

        def handle_info(:poll, state) do
          Process.send_after(self(), :poll, @interval)
          {:noreply, state}
        end

        defmodule Loop do
          def run, do: Process.sleep(1_000)
        end
      end

      defmodule Portfolixir.SyntheticPure do
        def window, do: :timer.minutes(5)
      end

      defmodule Portfolixir.SyntheticShort do
        alias Process, as: P
        def poll, do: P.send_after(self(), :poll, 1_000)
      end

      defmodule Portfolixir.SyntheticImport do
        import Process, only: [send_after: 3]
        def poll, do: send_after(self(), :poll, 1_000)
      end
      """

      assert MapSet.new(self_scheduling(source)) ==
               MapSet.new([
                 "Portfolixir.SyntheticPoller",
                 "Portfolixir.SyntheticPoller.Loop",
                 "Portfolixir.SyntheticShort",
                 "Portfolixir.SyntheticImport"
               ])
    end

    test "a process that wakes itself by timeout, receive-after or a cron library is found" do
      source = """
      defmodule Portfolixir.SyntheticTimeout do
        use GenServer
        @interval 3_600_000
        def init(state), do: {:ok, state, 3_600_000}
        def handle_info(:timeout, state), do: {:noreply, state, @interval}
      end

      defmodule Portfolixir.SyntheticReplyTimeout do
        def handle_call(:x, _from, state), do: {:reply, :ok, state, :timer.hours(1)}
      end

      defmodule Portfolixir.SyntheticLoop do
        def loop do
          receive do
            :stop -> :ok
          after
            60_000 -> loop()
          end
        end
      end

      defmodule Portfolixir.SyntheticCron do
        use Quantum, otp_app: :portfolixir
      end

      defmodule Portfolixir.SyntheticObanCron do
        def plugins, do: [{Oban.Plugins.Cron, crontab: [{"@daily", Worker}]}]
      end

      defmodule Portfolixir.SyntheticDrain do
        def drain do
          receive do
            _message -> drain()
          after
            0 -> :ok
          end
        end
      end

      defmodule Portfolixir.SyntheticHibernate do
        def init(state), do: {:ok, state, :hibernate}
        def handle_info(:x, state), do: {:noreply, state, {:continue, :more}}
        def fetch(id), do: {:ok, id, "label"}
      end
      """

      assert MapSet.new(self_scheduling(source)) ==
               MapSet.new([
                 "Portfolixir.SyntheticTimeout",
                 "Portfolixir.SyntheticReplyTimeout",
                 "Portfolixir.SyntheticLoop",
                 "Portfolixir.SyntheticCron",
                 "Portfolixir.SyntheticObanCron"
               ])
    end

    test "a synthetic scenario write is caught" do
      source = """
      defmodule Portfolixir.SyntheticWhatIf do
        alias Portfolixir.Journal

        def record(multi, actor),
          do: Journal.record(multi, actor, resource_type: "transaction", scenario_id: 7)
      end
      """

      assert scenario_mentions(source) == ["Portfolixir.SyntheticWhatIf"]
      assert [hit] = scenario_writes(source, "synthetic.ex")
      assert hit =~ "Journal.record"
    end

    test "synthetic as-of moves from the web layer are caught, a plain call is not" do
      context = """
      defmodule Portfolixir.Portfolios.PolicyRules do
        def add_version(actor, rule, attrs, opts \\\\ []) do
          today = today(opts)
          {actor, rule, attrs, today}
        end

        def list_rules(portfolio_id, opts \\\\ []), do: {portfolio_id, opts}

        defp today(opts), do: Keyword.get(opts, :today)
      end
      """

      movers = line_movers(context)

      assert movers == %{add_version: 3}

      web = """
      defmodule PortfolixirWeb.SyntheticRuleLive do
        alias Portfolixir.Portfolios.PolicyRules
        alias Portfolixir.Portfolios.PolicyRules, as: Rules
        alias Portfolixir.Portfolios.PolicyRuleVersion

        def a(actor, rule, attrs), do: PolicyRules.add_version(actor, rule, attrs, today: ~D[2020-01-01])
        def b(actor, rule, attrs, opts), do: Rules.add_version(actor, rule, attrs, opts)
        def c(id), do: PolicyRules.list_rules(id, today: ~D[2020-01-01])
        def d(attrs), do: PolicyRuleVersion.changeset(%PolicyRuleVersion{}, attrs)
        import PolicyRules, only: [add_version: 4]
        def ok(actor, rule, attrs), do: PolicyRules.add_version(actor, rule, attrs)
        def read(id), do: PolicyRules.list_rules(id, as_of: ~D[2020-01-01])
      end
      """

      offenders = as_of_violations(web, "synthetic.ex", movers)

      assert length(offenders) == 5, Enum.join(offenders, "\n")
      assert Enum.any?(offenders, &(&1 =~ "PolicyRuleVersion.changeset"))
    end
  end

  # The sources that name one of `words` at all: the others need no reading.
  defp naming(paths, words),
    do: paths |> Enum.map(&LibSource.read!/1) |> Enum.filter(&String.contains?(&1, words))

  # --- registry assertion --------------------------------------------------

  defp assert_registry(found, registry, label) do
    for {entry, reason} <- registry do
      assert is_binary(reason) and String.length(reason) > 20,
             "#{label}: #{inspect(entry)} needs a written reason"
    end

    missing = unregistered(found, registry)
    stale = registry |> Map.keys() |> MapSet.new() |> MapSet.difference(found)

    assert MapSet.size(missing) == 0,
           "Unregistered #{label} (NFR-9 B5) — register each with its reason:\n" <>
             Enum.map_join(missing, "\n", &inspect/1)

    assert MapSet.size(stale) == 0,
           "Stale #{label} registry entries — remove them:\n" <>
             Enum.map_join(stale, "\n", &inspect/1)
  end

  defp unregistered(found, registry),
    do: MapSet.reject(found, &Map.has_key?(registry, &1))

  # --- matchers ------------------------------------------------------------

  # `{module, label}` for every system_job actor a module builds: through
  # `Actor.system_job/0,1`, `Actor.new(:system_job, _)` or a struct literal, under
  # any name the module gives Actor, or by an import. `:any_type` where the type
  # is read at run time, `:named` for any other mention of it; a function's head
  # reads an actor and builds none.
  defp system_writers(source) do
    source
    |> tree()
    |> Macro.prewalk(&(&1 |> without_patterns() |> mark_actor()))
    |> walk([], fn
      {:built_actor, _, [label | _]} -> [label]
      :system_job -> [:named]
      "system_job" -> [:named]
      _node -> []
    end)
    |> Enum.reject(&match?({"Portfolixir.Actor", _label}, &1))
    |> Enum.uniq()
  end

  # A function with its head's defaults, which run, and none of its patterns.
  defp without_patterns({kind, meta, [{_name, _, _} = head | body]}) when kind in [:def, :defp] do
    {_head, defaults} =
      Macro.prewalk(head, [], fn
        {:\\, _, [_pattern, default]}, defaults -> {nil, [default | defaults]}
        node, defaults -> {node, defaults}
      end)

    {:function, meta, [defaults, body]}
  end

  defp without_patterns(node), do: node

  defp mark_actor({{:., _, [_module, :system_job]}, _, args}), do: built(label(args))

  defp mark_actor({:system_job, _, args}) when is_list(args), do: built(label(args))

  defp mark_actor({{:., _, [{:__aliases__, _, [:Portfolixir, :Actor]}, :new]}, _, args}),
    do: built_of_type(args)

  defp mark_actor({:%, _, [{:__aliases__, _, [:Portfolixir, :Actor]}, {:%{}, _, fields}]} = node) do
    if fields[:type], do: built_of_type([fields[:type], fields[:label]]), else: node
  end

  defp mark_actor(node), do: node

  defp built_of_type([:system_job | args]), do: built(label(args))
  defp built_of_type([type | _args]) when is_atom(type), do: :another_actor
  defp built_of_type(args), do: {:built_actor, [], [:any_type | args]}

  defp built(label), do: {:built_actor, [], [label]}

  # Public functions of a source that answer a system actor, and imports of
  # Portfolixir.Actor.
  defp shared_actors(source, path) do
    if String.contains?(source, ~w(Actor system_job)) do
      tree = tree(source)

      {_tree, {public, imports}} =
        Macro.prewalk(tree, {[], []}, fn
          {:def, _, [head, [{:do, _} | _] = body]} = node, {public, imports} ->
            {node, {[{head, body} | public], imports}}

          {:import, _, [{:__aliases__, _, [:Portfolixir, :Actor]} | _]} = node,
          {public, imports} ->
            {node, {public, ["#{path}: imports Portfolixir.Actor" | imports]}}

          node, found ->
            {node, found}
        end)

      handed_out =
        for {name, head, body} = function <- LibSource.defs(tree),
            path != "lib/portfolixir/actor.ex" and source =~ "system_job",
            {head, body} in public,
            {:built_actor, _, _} <-
              body[:do]
              |> SourceValues.of(function, tree)
              |> Enum.map(fn {value, _function} -> mark_actor(value) end),
            uniq: true,
            do: "#{path}: #{name} hands out a system actor"

      imports ++ handed_out
    else
      []
    end
  end

  defp label([]), do: nil
  defp label([nil | _]), do: nil
  defp label([label | _]) when is_binary(label), do: label
  defp label(_computed), do: :computed

  # Every module that schedules its own wake-up: a timer call, a GenServer
  # callback returning a timeout (`{:ok, state, 3_600_000}`), a `receive` with
  # a non-zero `after`, or a cron library (`use Quantum`, Oban's cron plugin).
  defp self_scheduling(source) do
    source
    |> module_hits(fn
      {{:., _, [{:__aliases__, _, [:Process]}, fun]}, _, _} ->
        if fun in @scheduler_calls[:Process], do: [:scheduler], else: []

      {{:., _, [module, fun]}, _, _} when module in [:erlang, :timer] ->
        if fun in @scheduler_calls[module], do: [:scheduler], else: []

      # Imported, their functions stand without the module's name.
      {:import, _, [module | _]} when module in [:erlang, :timer] ->
        [:scheduler]

      {:import, _, [{:__aliases__, _, [:Process]} | _]} ->
        [:scheduler]

      {kind, _, [head, body]} when kind in [:def, :defp] ->
        if callback?(head) and returns_timeout?(body), do: [:timeout], else: []

      {:receive, _, [clauses]} when is_list(clauses) ->
        if wakes_after?(Keyword.get(clauses, :after)), do: [:receive_after], else: []

      {:use, _, [{:__aliases__, _, [:Quantum | _]} | _]} ->
        [:cron]

      {:__aliases__, _, [:Oban, :Plugins, :Cron]} ->
        [:cron]

      _node ->
        []
    end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.uniq()
  end

  # A GenServer callback's name — `{:ok, 0, 0}` elsewhere is a count, not a
  # timeout.
  defp callback?({:when, _, [head | _guards]}), do: callback?(head)

  defp callback?({name, _, _args}),
    do: name in [:init, :handle_call, :handle_cast, :handle_info, :handle_continue]

  defp callback?(_head), do: false

  defp returns_timeout?(body) do
    {_ast, found} =
      Macro.prewalk(body, false, fn
        {:{}, _, [tag, _state, timeout]} = node, acc when tag in [:ok, :noreply] ->
          {node, acc or timeout?(timeout)}

        {:{}, _, [:reply, _reply, _state, timeout]} = node, acc ->
          {node, acc or timeout?(timeout)}

        node, acc ->
          {node, acc}
      end)

    found
  end

  # A GenServer timeout: an integer, a module attribute or a `:timer` duration
  # — never `:hibernate` or `{:continue, _}`.
  defp timeout?(timeout) when is_integer(timeout), do: true
  defp timeout?({:@, _, [{name, _, _}]}) when is_atom(name), do: true
  defp timeout?({{:., _, [:timer, _fun]}, _, _args}), do: true
  defp timeout?(_other), do: false

  # `after 0` drains a mailbox without waiting; any other `after` wakes the
  # process when nothing arrived.
  defp wakes_after?([{:->, _, [[0], _body]}]), do: false
  defp wakes_after?([_clause | _]), do: true
  defp wakes_after?(_none), do: false

  defp scenario_mentions(source) do
    source
    |> module_hits(fn
      :scenario_id -> [:mention]
      _node -> []
    end)
    |> Enum.map(&elem(&1, 0))
    |> Enum.uniq()
  end

  # Any call into a `Journal` module that hands it a `scenario_id:` option.
  defp scenario_writes(source, path) do
    source
    |> module_hits(fn
      {{:., _, [{:__aliases__, _, segments}, fun]}, _, args} ->
        if List.last(segments) == :Journal and Enum.any?(args, &keyword_with?(&1, :scenario_id)),
          do: ["#{path}: Journal.#{fun}/#{length(args)} passes scenario_id:"],
          else: []

      _node ->
        []
    end)
    |> Enum.map(&elem(&1, 1))
  end

  # `%{function => arity without options}` for every public rules function
  # that takes defaulted options and reads "today" from them — the seam a
  # caller could use to move the no-backdating line.
  defp line_movers(source) do
    {_ast, movers} =
      source
      |> LibSource.parse!()
      |> Macro.prewalk(%{}, fn
        {:def, _, [head, body]} = node, acc ->
          {name, params} = head_parts(head)

          if (name && Enum.any?(params, &default?/1)) and reads_today?(body),
            do: {node, Map.put_new(acc, name, Enum.count(params, &(not default?(&1))))},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    movers
  end

  defp head_parts({:when, _, [head | _]}), do: head_parts(head)
  defp head_parts({name, _, params}) when is_atom(name) and is_list(params), do: {name, params}
  defp head_parts(_head), do: {nil, []}

  defp default?({:\\, _, _}), do: true
  defp default?(_param), do: false

  # A local `today(opts)` helper, or `Keyword.get(opts, :today)` /
  # `opts[:today]` read directly. `Clock.today()` alone is the host's date and
  # moves nothing; a read-side `as_of:` is a reading date, not the line.
  defp reads_today?(body) do
    {_ast, found} =
      Macro.prewalk(body, false, fn
        {:today, _, [_opts]} = node, _acc -> {node, true}
        {{:., _, [_module, :get]}, _, [_opts, :today | _]} = node, _acc -> {node, true}
        node, acc -> {node, acc}
      end)

    found
  end

  defp as_of_violations(source, path, line_movers) do
    source
    |> module_hits(fn
      {{:., _, [{:__aliases__, _, segments}, fun]}, _, args} ->
        name = List.last(segments)
        arity = length(args)

        cond do
          name == :PolicyRules and Map.has_key?(line_movers, fun) and arity > line_movers[fun] ->
            ["#{path}: PolicyRules.#{fun}/#{arity} hands over options, which carry today"]

          name == :PolicyRules and Enum.any?(args, &keyword_with?(&1, :today)) ->
            ["#{path}: PolicyRules.#{fun}/#{arity} passes today:"]

          name == :PolicyRuleVersion and fun in [:changeset, :close_changeset] ->
            ["#{path}: PolicyRuleVersion.#{fun}/#{arity} builds a version outside PolicyRules"]

          true ->
            []
        end

      # Imported, their calls stand without the module's name.
      {:import, _, [{:__aliases__, _, segments} | _]} ->
        if List.last(segments) in [:PolicyRules, :PolicyRuleVersion],
          do: ["#{path}: imports #{List.last(segments)}"],
          else: []

      _node ->
        []
    end)
    |> Enum.map(&elem(&1, 1))
  end

  defp keyword_with?(list, key) when is_list(list),
    do: Enum.any?(list, &match?({^key, _}, &1))

  defp keyword_with?(_arg, _key), do: false

  # --- AST walk --------------------------------------------------------------

  # `[{module, hit}]`: `matcher` applied to every node and leaf, each hit
  # attributed to the innermost `defmodule` around it.
  defp module_hits(source, matcher), do: source |> tree() |> walk([], matcher)

  # A source with every module's name written out, whatever the file calls it,
  # and pipes read as calls, so `rule |> PolicyRules.add_version(attrs, opts)`
  # counts its piped argument.
  defp tree(source), do: source |> SourceAliases.resolve() |> Macro.prewalk(&LibSource.unpipe/1)

  defp walk({:defmodule, _, [{:__aliases__, _, segments}, body]}, outer, matcher),
    do: walk(body, outer ++ segments, matcher)

  defp walk({form, _meta, args} = node, module, matcher) do
    Enum.map(matcher.(node), &{Enum.join(module, "."), &1}) ++
      walk(form, module, matcher) ++ walk(args, module, matcher)
  end

  defp walk({left, right}, module, matcher),
    do: walk(left, module, matcher) ++ walk(right, module, matcher)

  defp walk(list, module, matcher) when is_list(list),
    do: Enum.flat_map(list, &walk(&1, module, matcher))

  defp walk(leaf, module, matcher),
    do: Enum.map(matcher.(leaf), &{Enum.join(module, "."), &1})
end
