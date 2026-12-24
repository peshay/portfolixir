defmodule Portfolixir.Invariants.ScopeB5SystemWritersAndSchedulersTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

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
  # date line of a policy rule to be out of every caller's reach,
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
  #   interval, a stream of ticks, a sleep loop, a GenServer timeout wherever it
  #   comes from, a `receive ... after`, a cron library) is registered with a
  #   reason, under the same two-way rule.
  # - The audit journal's `scenario_id` (ADR-0017's marker for persisted
  #   what-if writes, FR-27, level (d)) stays dormant: only the registered
  #   modules name it, no call passes it, no table is named for a scenario and
  #   nothing references the column.
  # - No module moves a policy rule's as-of line: the functions of
  #   `Portfolixir.Portfolios.PolicyRules` that the rest of lib/ calls are
  #   registered with their number of arguments and the day they go by, so
  #   neither an option that carries `today` nor a day of the caller's reaches
  #   one; no call passes `today:` and no other module builds a rule version.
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

  # `{function, arguments} => the day it goes by`, as the rest of lib/ calls
  # Portfolixir.Portfolios.PolicyRules. One more argument is a caller's day.
  @rule_calls %{
    {:create_rule, 2} => "writes; the first version starts on the host's day or later",
    {:add_version, 3} => "writes; the version starts on the host's day or later",
    {:rename_rule, 3} => "writes the name, which has no day",
    {:rename_and_add_version, 4} => "writes both; the version starts on the host's day or later",
    {:retire_rule, 3} => "writes; the rule ends on the host's yesterday or later",
    {:delete_rule, 2} => "deletes a rule that has not started by the host's day",
    {:get_rule, 1} => "reads a rule with its status on the host's day",
    {:list_rules, 2} => "reads the rules; `as_of:` is the day read, it moves no rule",
    {:in_force, 3} => "reads the versions in force on the day of the findings asked for",
    {:referencing, 2} => "reads the rules that name an object, whatever their day",
    {:changed_at, 1} => "reads when a rule was last written",
    {:started?, 2} => "compares a version's start with a day, writes nothing"
  }

  @scheduler_calls %{
    Process: ~w(send_after sleep)a,
    Stream: ~w(interval timer)a,
    erlang: ~w(send_after start_timer)a,
    timer: ~w(send_after send_interval apply_after apply_interval apply_repeatedly sleep)a
  }

  @rules [:Portfolixir, :Portfolios, :PolicyRules]
  @rule_version [:Portfolixir, :Portfolios, :PolicyRuleVersion]

  @lib Path.wildcard("lib/**/*.ex")
  @rules_context ~w(policy_rules policy_rule_version)
                 |> Enum.map(&"lib/portfolixir/portfolios/#{&1}.ex")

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
    test "no module moves it" do
      sources = (@lib -- @rules_context) |> naming("PolicyRule")

      assert_registry(
        Enum.flat_map(sources, &rule_calls/1),
        @rule_calls,
        "calls of PolicyRules, as {function, arguments}"
      )

      offenders = Enum.flat_map(sources, &as_of_violations/1)

      assert offenders == [],
             "No caller moves a policy rule's as-of line (NFR-9 B5, level (d)):\n" <>
               Enum.join(offenders, "\n")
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

      assert MapSet.disjoint?(found, MapSet.new(Map.keys(@system_writers)))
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

    test "a process that wakes itself is found in each form, a pure helper is not" do
      for {body, wakes?} <- [
            {"def init(state), do: :timer.send_interval(@interval, :poll)", true},
            {"def poll, do: Process.send_after(self(), :poll, @interval)", true},
            {"def run, do: Process.sleep(1_000)", true},
            {"alias Process, as: P\n  def poll, do: P.send_after(self(), :poll, 1_000)", true},
            {"import Process, only: [send_after: 3]\n  def poll, do: send_after(self(), :poll, 1)",
             true},
            {"def init(state), do: {:ok, state, 3_600_000}", true},
            {"def handle_info(:timeout, state), do: {:noreply, state, @interval}", true},
            {"def handle_call(:x, _from, s), do: {:reply, :ok, s, :timer.hours(1)}", true},
            {"def loop do\n receive do\n :stop -> :ok\n after\n 60_000 -> loop()\n end\n end",
             true},
            {"def init(opts), do: {:ok, opts, opts[:interval]}", true},
            {"def handle_info(:tick, state), do: {:noreply, state, state.interval}", true},
            {"def handle_cast(:x, s), do: answer(s)\n  defp answer(s), do: {:noreply, s, s.wait}",
             true},
            {"def handle_info(:timeout, state), do: work(state)", true},
            {"def run, do: 1_000 |> Stream.interval() |> Enum.each(&poll/1)", true},
            {"def update(assigns, socket), do: send_update_after(Tile, [id: 1], 1_000)", true},
            {"use Quantum, otp_app: :portfolixir", true},
            {~s|def plugins, do: [{Oban.Plugins.Cron, crontab: [{"@daily", Worker}]}]|, true},
            {"def window, do: :timer.minutes(5)", false},
            {"def drain do\n receive do\n _message -> drain()\n after\n 0 -> :ok\n end\n end",
             false},
            {"def init(state), do: {:ok, state, :hibernate}", false},
            {"def handle_info(:x, state), do: {:noreply, state, {:continue, :more}}", false},
            {"def handle_info(:x, state), do: {:noreply, state, :infinity}", false},
            {~s|def fetch(id), do: {:ok, id, "label"}|, false}
          ] do
        source = "defmodule Synthetic do\n  @interval 3_600_000\n  #{body}\nend"
        assert self_scheduling(source) == if(wakes?, do: ["Synthetic"], else: []), body
      end

      # Each module of a file answers for itself, a nested one by its full name.
      nested = """
      defmodule Synthetic do
        defmodule Loop do
          def run, do: Process.sleep(1_000)
        end
      end
      """

      assert self_scheduling(nested) == ["Synthetic.Loop"]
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

    test "a day handed to a rules function is found, a plain call is registered" do
      web = fn body ->
        """
        defmodule PortfolixirWeb.SyntheticRuleLive do
          alias Portfolixir.Portfolios.PolicyRules
          alias Portfolixir.Portfolios.PolicyRules, as: Rules
          alias Portfolixir.Portfolios.PolicyRuleVersion

          def ok(actor, rule, attrs), do: PolicyRules.add_version(actor, rule, attrs)
          def read(id), do: id |> PolicyRules.list_rules(as_of: ~D[2020-01-01])
          #{body}
        end
        """
      end

      for {body, called} <- [
            {"def a(a, r, v), do: PolicyRules.add_version(a, r, v, today: ~D[2020-01-01])",
             {:add_version, 4}},
            {"def b(actor, rule, attrs, opts), do: Rules.add_version(actor, rule, attrs, opts)",
             {:add_version, 4}},
            {"def c(a, r, n, v), do: Rules.rename_and_add_version(a, r, n, v, today: v.day)",
             {:rename_and_add_version, 5}},
            {"def d(a, r, v, day), do: PolicyRules.add_version_on(a, r, v, day)",
             {:add_version_on, 4}},
            {"import PolicyRules, only: [add_version: 4]", :module},
            {"def e(args), do: apply(PolicyRules, :add_version, args)", :module},
            {"defdelegate add_version(actor, rule, attrs, opts), to: Rules", :module}
          ] do
        assert rule_calls(web.(body)) == [{:add_version, 3}, {:list_rules, 2}, called], body
        refute Map.has_key?(@rule_calls, called), body
      end

      for body <- [
            "def f(id), do: PolicyRules.list_rules(id, today: ~D[2020-01-01])",
            "def g(attrs), do: PolicyRuleVersion.changeset(%PolicyRuleVersion{}, attrs)"
          ] do
        assert [_violation] = as_of_violations(web.(body)), body
      end

      assert as_of_violations(web.("")) == []
    end
  end

  # The sources that name one of `words` at all: the others need no reading.
  defp naming(paths, words),
    do: paths |> Enum.map(&LibSource.read!/1) |> Enum.filter(&String.contains?(&1, words))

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
  # that answers with a timeout (`{:ok, state, interval}`) or hears one, a
  # `receive` with a non-zero `after`, or a cron library (`use Quantum`, Oban's
  # cron plugin).
  defp self_scheduling(source) do
    source
    |> module_hits(fn
      {{:., _, [{:__aliases__, _, [module]}, fun]}, _, _} when module in [:Process, :Stream] ->
        if fun in @scheduler_calls[module], do: [:scheduler], else: []

      # LiveView's own, which a page imports.
      {:send_update_after, _, _} ->
        [:scheduler]

      {{:., _, [_module, :send_update_after]}, _, _} ->
        [:scheduler]

      {{:., _, [module, fun]}, _, _} when module in [:erlang, :timer] ->
        if fun in @scheduler_calls[module], do: [:scheduler], else: []

      # Imported, their functions stand without the module's name.
      {:import, _, [module | _]} when module in [:erlang, :timer] ->
        [:scheduler]

      {:import, _, [{:__aliases__, _, [module]} | _]} when module in [:Process, :Stream] ->
        [:scheduler]

      {:handle_info, _, [:timeout, _state]} ->
        [:timeout]

      {:def, _, [head, body]} ->
        if name(head) == :init and Enum.any?(LibSource.nodes(body), &starts_with_timeout?/1),
          do: [:timeout],
          else: []

      {:{}, _, [:noreply, _state, timeout]} ->
        if timeout?(timeout), do: [:timeout], else: []

      {:{}, _, [:reply, _reply, _state, timeout]} ->
        if timeout?(timeout), do: [:timeout], else: []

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

  defp name({:when, _, [head | _guards]}), do: name(head)
  defp name({name, _, _args}), do: name

  # Only from `init` a timeout: `{:ok, 0, 0}` elsewhere is a count.
  defp starts_with_timeout?({:{}, _, [:ok, _state, timeout]}), do: timeout?(timeout)
  defp starts_with_timeout?(_node), do: false

  # The last place of a callback's answer: a wait, wherever it is read from,
  # unless it says that there is none.
  defp timeout?(none) when none in [:hibernate, :infinity], do: false
  defp timeout?({:continue, _more}), do: false
  defp timeout?(_wait), do: true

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

  # `{function, number of arguments}` for each call of a PolicyRules function,
  # and `:module` where a source names the module and calls nothing on it: an
  # import, a delegate, `apply/3`.
  defp rule_calls(source) do
    source
    |> tree()
    |> Macro.prewalk(fn
      {{:., _, [{:__aliases__, _, @rules}, fun]}, _, args} -> {:rule_call, fun, args}
      node -> node
    end)
    |> LibSource.nodes()
    |> Enum.flat_map(fn
      {:rule_call, fun, args} -> [{fun, length(args)}]
      {:__aliases__, _, @rules} -> [:module]
      _node -> []
    end)
  end

  defp as_of_violations(source) do
    source
    |> module_hits(fn
      {{:., _, [{:__aliases__, _, @rules}, fun]}, _, args} ->
        if Enum.any?(args, &keyword_with?(&1, :today)),
          do: ["PolicyRules.#{fun} is passed today:"],
          else: []

      {{:., _, [{:__aliases__, _, @rule_version}, fun]}, _, _}
      when fun in [:changeset, :close_changeset] ->
        ["PolicyRuleVersion.#{fun} builds a version outside PolicyRules"]

      {:import, _, [{:__aliases__, _, @rule_version} | _]} ->
        ["imports PolicyRuleVersion"]

      _node ->
        []
    end)
    |> Enum.map(fn {module, violation} -> "#{module}: #{violation}" end)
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
