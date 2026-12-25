defmodule Portfolixir.Buckets.PortfolioSeedTest do
  @moduledoc """
  The ADR-0024 portfolio scope seed: one bucket and one view per portfolio,
  every account tagged. It stands twice. `seed_scope_buckets_at_head/1` is
  today's, which the `portfolixir.seed_scope_buckets` task runs.
  `seed_portfolio_scope_buckets/1` and `rollback_portfolio_scope_seed/1` are
  the migration's own pair, frozen in `Portfolixir.Buckets.ScopeSeed` at
  20260712130000's schema (#1042). The migration runs that pair at its own
  version in `test/portfolixir/seeded_upgrade/app_code_migrations_test.exs`.

  The cases here run the frozen pair against today's schema. A later
  migration that adds a NOT NULL column to `audit_journal` or to a table the
  seed writes can turn them red while every upgrade is fine. If that happens,
  move them into a seeded case at 20260712130000 (`Portfolixir.SeededUpgrade`)
  instead of changing `ScopeSeed`, whose moduledoc says why it never changes.
  """
  # group: :settings -- the dismissed notice is one row for the instance, which
  # a sandboxed test holds until it ends (see view_scope_test.exs).
  use Portfolixir.DataCase, async: true, group: :settings

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      bucket!: 1,
      bucket!: 2,
      buy!: 3,
      create_security!: 1,
      deposit!: 4,
      put_rate!: 3,
      unique: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Buckets.Bucket
  alias Portfolixir.Buckets.ScopeSeed
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Journal.Serializer
  alias Portfolixir.LibSource
  alias Portfolixir.Portfolios.Valuation
  alias Portfolixir.Settings
  alias Portfolixir.SourceAliases

  # A repo that delegates to `Portfolixir.Repo` and makes the database refuse
  # the bucket insert of the portfolio the test names in its process
  # dictionary, with a real statement error, as a constraint would.
  defmodule RefusingRepo do
    @moduledoc false
    alias Portfolixir.Repo

    def transaction(fun), do: Repo.transaction(fun)
    def rollback(value), do: Repo.rollback(value)

    def query!(sql, params \\ []) do
      if sql =~ ~r/^\s*INSERT INTO buckets/ and
           Enum.at(params, 2) == Process.get(:refuse_portfolio) do
        Repo.query!("SELECT 1 / 0")
      else
        Repo.query!(sql, params)
      end
    end
  end

  @seed_actor Actor.system_job("portfolio_scope_seed")

  @seeds [
    {"the migration's frozen seed", :seed_portfolio_scope_buckets},
    {"the head seed", :seed_scope_buckets_at_head}
  ]

  defp run(seed), do: apply(Buckets, seed, [@seed_actor])

  # User story (ADR-0024 modifications 2 + 6, epic story 2):
  # As a local portfolio maintainer upgrading to the buckets/views model,
  # I want my existing portfolios converted into one exclusive scope bucket
  # plus one editable view each, with every depot and cash account assigned,
  # so that nothing I grouped is lost.
  #
  # Acceptance criteria:
  # - Per portfolio: one scope-dimension bucket (same name) and one view (same
  #   name, include_all false, including exactly that bucket) are created,
  #   both marked with the portfolio id as seed linkage.
  # - Every depot and cash account of the portfolio is assigned to its bucket;
  #   pre-existing tag buckets on an account are kept, not replaced.
  # - Seeded buckets and assignments produce audit-journal entries under the
  #   seeding actor (ADR-0017); views stay unjournaled (ADR-0018 §5).
  # - Re-running the seed is a no-op (no new records, no new journal entries).
  # - The migration's frozen seed and the head seed do all of this alike
  #   (#1042), the re-run included.
  for {label, seed} <- @seeds do
    test "#{label}: one scope bucket and one view per portfolio, its accounts tagged, once" do
      alpha_name = unique("Alpha")
      beta_name = unique("Beta")
      alpha = base_world(name: alpha_name)
      beta = base_world(name: beta_name)

      # A tag of the operator's on one depot survives the seeding.
      krypto = bucket!("Krypto")
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), alpha.depot, [krypto.id])
      mark = journal_mark()

      assert {:ok, %{buckets_created: 2, views_created: 2, accounts_tagged: 4}} =
               run(unquote(seed))

      seeded = Buckets.migration_summary()
      %{buckets: [alpha_bucket, beta_bucket], views: [alpha_view, beta_view]} = seeded

      assert %{name: ^alpha_name, dimension: "scope"} = alpha_bucket
      assert %{name: ^beta_name, dimension: "scope"} = beta_bucket
      assert %{name: ^alpha_name, include_all: false} = alpha_view
      assert %{name: ^beta_name, include_all: false} = beta_view

      for row <- [alpha_bucket, alpha_view],
          do: assert(row.source_portfolio_id == alpha.portfolio.id)

      for row <- [beta_bucket, beta_view],
          do: assert(row.source_portfolio_id == beta.portfolio.id)

      assert Buckets.view_filter(alpha_view.id) ==
               {:ok, %{include: [alpha_bucket.id], exclude: []}}

      assert Enum.sort(Buckets.depot_default_bucket_ids(alpha.depot.id)) ==
               Enum.sort([krypto.id, alpha_bucket.id])

      assert Buckets.cash_account_bucket_ids(alpha.cash.id) == [alpha_bucket.id]
      assert Buckets.depot_default_bucket_ids(beta.depot.id) == [beta_bucket.id]
      assert Buckets.cash_account_bucket_ids(beta.cash.id) == [beta_bucket.id]

      # One create per bucket, one update per tagged account, no view.
      journaled = entries_since(mark)

      assert Enum.frequencies_by(journaled, &{&1.resource_type, &1.operation}) == %{
               {"bucket", :create} => 2,
               {"depot_bucket_assignment", :update} => 2,
               {"cash_account_bucket_assignment", :update} => 2
             }

      assert journaled |> Enum.map(&{&1.actor_type, &1.actor_label}) |> Enum.uniq() ==
               [{:system_job, "portfolio_scope_seed"}]

      # The second run creates nothing and journals nothing.
      mark = journal_mark()

      assert {:ok, %{buckets_created: 0, views_created: 0, accounts_tagged: 0}} =
               run(unquote(seed))

      assert entries_since(mark) == []
      assert Buckets.migration_summary() == seeded
    end
  end

  # User story (#1042, Sprint 19 B1; ADR-0024 modification 6; #1378):
  # As a local portfolio maintainer who upgrades and reverts the upgrade,
  # I want the migration's seed journaled as the context's writers journaled
  # at its version, and its rollback to remove only what the seed created,
  # so that the journal says what both did and my own buckets, views and
  # assignments survive a downgrade.
  #
  # Acceptance criteria:
  # - A bucket's create carries the row as the journal's serializer images
  #   it; an account's assignment carries its new set, no id and no
  #   before-image; a view has no entry.
  # - The rollback deletes the seeded bucket and view with their links and
  #   assignments. The delete carries the bucket's row as before and null
  #   after (ADR-0017, amendment of 2026-11-04).
  # - The rollback forgets a dismissed migration notice, so a later seed is
  #   announced again on the Wealth page.
  # - Seeding again restores the seeded shape.
  test "the migration's pair journals what it writes and removes, and leaves the operator's rows" do
    world = base_world(name: unique("Alpha"))
    tag = bucket!("Krypto")
    own_view = view!("Strategie", [tag])
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, [tag.id])
    mark = journal_mark()

    assert {:ok, _summary} = run(:seed_portfolio_scope_buckets)

    assert %{migrated?: true, buckets: [seeded], views: [_seeded_view]} =
             Buckets.migration_summary()

    image = Serializer.snapshot(Repo.get!(Bucket, seeded.id))
    id = Integer.to_string(seeded.id)

    depot_set = %{
      "id" => nil,
      "securities_account_id" => world.depot.id,
      "bucket_ids" => [tag.id, seeded.id]
    }

    cash_set = %{"id" => nil, "cash_account_id" => world.cash.id, "bucket_ids" => [seeded.id]}

    assert images(entries_since(mark)) == [
             {"bucket", :create, id, nil, image},
             {"depot_bucket_assignment", :update, nil, nil, depot_set},
             {"cash_account_bucket_assignment", :update, nil, nil, cash_set}
           ]

    :ok = Settings.dismiss_migration_notice()
    assert Settings.migration_notice_dismissed?()
    mark = journal_mark()

    assert :ok = Buckets.rollback_portfolio_scope_seed(@seed_actor)

    assert images(entries_since(mark)) == [{"bucket", :delete, id, image, nil}]
    assert Buckets.migration_summary() == %{migrated?: false, buckets: [], views: []}
    assert Enum.map(Buckets.list_buckets(), & &1.id) == [tag.id]
    assert Enum.map(Buckets.list_views(), & &1.id) == [own_view.id]
    assert Buckets.view_filter(own_view.id) == {:ok, %{include: [tag.id], exclude: []}}
    assert Buckets.depot_default_bucket_ids(world.depot.id) == [tag.id]
    assert Buckets.cash_account_bucket_ids(world.cash.id) == []
    refute Settings.migration_notice_dismissed?()

    assert {:ok, %{buckets_created: 1, views_created: 1, accounts_tagged: 2}} =
             run(:seed_portfolio_scope_buckets)

    assert %{migrated?: true, buckets: [again], views: [_view]} = Buckets.migration_summary()

    assert Enum.sort(Buckets.depot_default_bucket_ids(world.depot.id)) ==
             Enum.sort([tag.id, again.id])
  end

  # User story (#953, #1042; ADR-0039 §5):
  # As the operator who restored data into a migrated instance and seeds it
  # on demand,
  # I want the head seed to write as every write of today does, not as the
  # migration's frozen seed did at its version,
  # so that the journal says what each account carried before, and no stored
  # figure outlives the seed.
  #
  # Acceptance criteria:
  # - An account's assignment carries its set before and after: the
  #   operator's tag of a tagged depot, the empty set of an untagged cash
  #   account. (The frozen seed's entries, above, carry no before-image.)
  # - The portfolio's data version rises, so its stored figures are stale.
  test "the head seed journals the set each account had before, and marks stored figures stale" do
    world = base_world(name: unique("Alpha"))
    tag = bucket!("Krypto")
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, [tag.id])
    version = fn -> DataVersion.current(DataVersion.portfolio_basis(world.portfolio.id)) end
    {mark, version_before} = {journal_mark(), version.()}

    assert {:ok, _summary} = run(:seed_scope_buckets_at_head)

    %{buckets: [seeded]} = Buckets.migration_summary()
    depot_set = &%{"id" => nil, "securities_account_id" => world.depot.id, "bucket_ids" => &1}
    cash_set = &%{"id" => nil, "cash_account_id" => world.cash.id, "bucket_ids" => &1}

    assert images(entries_since(mark)) == [
             {"bucket", :create, Integer.to_string(seeded.id), nil,
              Serializer.snapshot(Repo.get!(Bucket, seeded.id))},
             {"depot_bucket_assignment", :update, nil, depot_set.([tag.id]),
              depot_set.([tag.id, seeded.id])},
             {"cash_account_bucket_assignment", :update, nil, cash_set.([]),
              cash_set.([seeded.id])}
           ]

    assert version.() > version_before
  end

  defp images(entries) do
    Enum.map(entries, &{&1.resource_type, &1.operation, &1.resource_id, &1.before, &1.after})
  end

  # User story (fix round, seed naming robustness; #1042, review pass 1):
  # As a local portfolio maintainer whose portfolio names clash with each
  # other or with my buckets and views, or are longer than a bucket name may
  # be,
  # I want the seed to number a fallback name until a free one exists and to
  # cut the name to the bound, for the bucket and its view alike,
  # so that the seed never stops on a name and the pair reads as one unit.
  #
  # Acceptance criteria:
  # - A name is free when no bucket and no view holds it; the fallbacks are
  #   "<name> (Portfolio)", "<name> (Portfolio 2)" and so on.
  # - The bound is 100 code points, the unit the database counts, the suffix
  #   included; a cut splits no grapheme and leaves no trailing space.
  # - The migration's frozen seed and the head seed name alike.
  for {label, seed} <- @seeds do
    test "#{label}: a taken or overlong portfolio name becomes the next free name in bounds" do
      held = unique("Held")
      viewed = unique("Viewed")
      twin = unique("Twin")
      numbered = unique("Numbered")
      long = String.pad_trailing(unique("Long"), 120, "x")
      spaced = String.pad_trailing(unique("Spaced"), 99, "x")
      cut = String.pad_trailing(unique("Cut"), 120, "x")
      marked = String.pad_trailing(unique("Marked"), 20, "x")
      # One grapheme, three code points.
      mark = "e\u0301\u0301"

      worlds =
        for {row, portfolios, buckets, views, names} <- [
              # row, portfolios, names a bucket and a view hold, seeded names
              {"held by a bucket and a view", [held], [held], [held], ["#{held} (Portfolio)"]},
              {"held by a view alone", [viewed], [], [viewed], ["#{viewed} (Portfolio)"]},
              {"three portfolios of one name", [twin, twin, twin], [], [],
               [twin, "#{twin} (Portfolio)", "#{twin} (Portfolio 2)"]},
              {"the first fallback held too", [numbered], [numbered, "#{numbered} (Portfolio)"],
               [], ["#{numbered} (Portfolio 2)"]},
              {"past the bound", [long], [], [], [String.slice(long, 0, 100)]},
              {"cut at a space", [spaced <> " tail end"], [], [], [spaced]},
              {"its cut held", [cut], [String.slice(cut, 0, 100)], [],
               [String.slice(cut, 0, 88) <> " (Portfolio)"]},
              {"20 letters and 40 marks of three code points",
               [marked <> String.duplicate(mark, 40)], [], [],
               [marked <> String.duplicate(mark, 26)]}
            ] do
          for name <- buckets,
              do: {:ok, _} = Buckets.create_bucket(Actor.owner_ui(), %{name: name})

          for name <- views, do: {:ok, _} = Buckets.create_view(Actor.owner_ui(), %{name: name})
          {row, Enum.map(portfolios, &base_world(name: &1).portfolio.id), names}
        end

      assert {:ok, %{buckets_created: 10, views_created: 10, accounts_tagged: 20}} =
               run(unquote(seed))

      %{buckets: buckets, views: views} = Buckets.migration_summary()

      for {table, rows} <- [buckets: buckets, views: views] do
        name_of = Map.new(rows, &{&1.source_portfolio_id, &1.name})

        assert for({row, ids, _names} <- worlds, do: {table, row, Enum.map(ids, &name_of[&1])}) ==
                 for({row, _ids, names} <- worlds, do: {table, row, names})
      end
    end
  end

  # User story (#1042, Sprint 19 B1):
  # As the operator installing a fresh instance,
  # I want the portfolio scope seed to find nothing and write nothing,
  # so that a database migrated from empty holds no bucket, view or journal
  # entry it did not ask for.
  test "either seed over no portfolio writes no bucket, no view and no journal entry" do
    nothing = %{
      buckets_created: 0,
      views_created: 0,
      accounts_tagged: 0,
      skipped_existing_scope: 0
    }

    for {label, seed} <- @seeds do
      mark = journal_mark()
      assert {label, run(seed)} == {label, {:ok, nothing}}

      assert {label, Buckets.list_buckets(), Buckets.list_views(), entries_since(mark)} ==
               {label, [], [], []}
    end
  end

  # User story (fix round, re-seed tolerance):
  # As a local portfolio maintainer who assigned my own scope bucket to an
  # account after a rollback,
  # I want a re-seed to skip that account instead of crashing,
  # so that my scope decision wins and the summary tells me what was skipped.
  #
  # Acceptance criteria:
  # - The account keeps its existing scope bucket; the seed counts it under
  #   `skipped_existing_scope`. (The frozen seed does the same in the
  #   migration's own case.)
  test "re-seed skips accounts that already carry a different scope bucket" do
    world = base_world(name: unique("Alpha"))
    own_scope = bucket!("Eigene Scope", "scope")
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, [own_scope.id])

    assert {:ok,
            %{
              buckets_created: 1,
              views_created: 1,
              accounts_tagged: 1,
              skipped_existing_scope: 1
            }} = run(:seed_scope_buckets_at_head)

    assert Buckets.depot_default_bucket_ids(world.depot.id) == [own_scope.id]

    %{buckets: [seeded_bucket]} = Buckets.migration_summary()
    assert Buckets.cash_account_bucket_ids(world.cash.id) == [seeded_bucket.id]
  end

  # User story (#1042, Sprint 19 B1):
  # As the operator upgrading an instance from before the buckets-and-views
  # model,
  # I want the seed its migration calls to run against the schema that
  # migration had,
  # so that a column a later migration adds to an account, a bucket or the
  # journal never stops the upgrade at this migration.
  #
  # Acceptance criteria:
  # - The code the immutable migration calls names no schema and no
  #   application module but `Portfolixir.Actor`: its columns, its naming
  #   rule and its journal write are frozen into `Portfolixir.Buckets.ScopeSeed`.
  # - The context's two functions the migration names delegate to it, and the
  #   migration names the two.
  test "the seed the migration calls names no schema and no application module but Actor" do
    migration =
      resolved("priv/repo/migrations/20260712130000_seed_portfolio_scope_buckets.exs")

    assert calls?(migration, [:Portfolixir, :Buckets], :seed_portfolio_scope_buckets)
    assert calls?(migration, [:Portfolixir, :Buckets], :rollback_portfolio_scope_seed)

    named = SourceAliases.references(File.read!("lib/portfolixir/buckets/scope_seed.ex"))

    assert named |> Enum.filter(&match?([:Portfolixir | _], &1)) |> Enum.sort() == [
             [:Portfolixir, :Actor],
             [:Portfolixir, :Buckets, :ScopeSeed]
           ]

    buckets = resolved("lib/portfolixir/buckets.ex")
    scope_seed = [:Portfolixir, :Buckets, :ScopeSeed]
    assert calls?(body(buckets, :seed_portfolio_scope_buckets), scope_seed, :seed)
    assert calls?(body(buckets, :rollback_portfolio_scope_seed), scope_seed, :rollback)
  end

  # The syntax tree with every module name written out.
  defp resolved(path), do: path |> File.read!() |> SourceAliases.resolve()

  defp body(tree, name) do
    [body] = for {^name, _head, body} <- LibSource.defs(tree), do: body
    body
  end

  defp calls?(tree, module, fun) do
    LibSource.found?(tree, &match?({{:., _, [{:__aliases__, _, ^module}, ^fun]}, _, _args}, &1))
  end

  # The guard's setting for an actor without a label is its type alone, and
  # the journal stores no label for it (the Wealth page tests seed as the
  # owner).
  test "a seed under an actor without a label journals its type and no label" do
    base_world(name: unique("Owner"))
    mark = journal_mark()

    assert {:ok, %{buckets_created: 1, accounts_tagged: 2}} =
             Buckets.seed_portfolio_scope_buckets(Actor.owner_ui())

    assert Enum.map(entries_since(mark), &{&1.actor_type, &1.actor_label}) ==
             List.duplicate({:owner_ui, nil}, 3)
  end

  # User story (#1042, review pass 1):
  # As the operator whose upgrade stops at the portfolio scope seed,
  # I want the failure to name the portfolio and leave nothing half seeded,
  # so that the upgrade can be retried over the database as it was.
  #
  # Acceptance criteria:
  # - A statement the database refuses at the second portfolio answers
  #   `{:error, %{portfolio_id, portfolio_name, reason}}` naming that
  #   portfolio, with the database's error as the reason.
  # - Nothing of the first portfolio's seed remains: no seeded bucket or
  #   view, no assignment and no journal entry.
  test "a statement the database refuses stops the seed at its portfolio and writes nothing" do
    first = base_world(name: unique("First"))
    second = base_world(name: unique("Second"))
    mark = journal_mark()

    Process.put(:refuse_portfolio, second.portfolio.id)

    assert {:error, %{portfolio_id: id, portfolio_name: name, reason: %Postgrex.Error{}}} =
             ScopeSeed.seed(RefusingRepo, @seed_actor)

    assert {id, name} == {second.portfolio.id, second.portfolio.name}
    assert Buckets.migration_summary() == %{migrated?: false, buckets: [], views: []}
    assert Buckets.depot_default_bucket_ids(first.depot.id) == []
    assert Buckets.cash_account_bucket_ids(first.cash.id) == []
    assert entries_since(mark) == []
  end

  # User story (ADR-0024 kill criterion / epic story 2 equivalence proof):
  # As a local portfolio maintainer,
  # I want each seeded view's total to be Decimal-identical to its portfolio's
  # total,
  # so that the migration changes presentation, never a single number.
  #
  # Acceptance criteria:
  # - After seeding, `Valuation.for_view/2` of each seeded view (in the
  #   portfolio's base currency) equals `Valuation.for_portfolio/2` —
  #   Decimal-identical totals, same pricing fallbacks, same EUR-hub FX.
  # - The seeded views' totals add up to the "everything" total (exclusivity
  #   preserves additivity).
  test "each seeded view's valuation total is Decimal-identical to its portfolio's" do
    alpha = base_world(name: unique("Alpha"), cash_name: "Alpha Cash", depot_name: "Alpha Depot")

    alpha_usd =
      add_depot(alpha.portfolio,
        currency: "USD",
        cash_name: "Alpha USD Cash",
        depot_name: "Alpha USD Depot"
      )

    alpha_usd_world = %{portfolio: alpha.portfolio, depot: alpha_usd.depot, cash: alpha_usd.cash}

    beta = base_world(name: unique("Beta"), cash_name: "Beta Cash", depot_name: "Beta Depot")

    eur_sec = create_security!(name: "Euro Co.", ticker: "EURC", asset_class: "equity")

    usd_sec =
      create_security!(name: "US Co.", ticker: "USCO", currency: "USD", asset_class: "equity")

    # No quote and no price override: valued via the latest-trade-price fallback.
    trade_sec = create_security!(name: "Trade-Priced Co.", ticker: "TRDP", asset_class: "equity")

    # A rate day of this module's own, or another async module storing the
    # same day would wait for this test's row (#1018).
    put_rate!("USD", ~D[2026-05-07], "1.25")

    deposit!(alpha, "1000", ~D[2026-01-01], [])
    buy!(alpha, eur_sec, quantity: "3", price: "111.11")
    deposit!(alpha_usd_world, "1500", ~D[2026-01-01], currency: "USD")
    buy!(alpha_usd_world, usd_sec, quantity: "10", price: "100", currency: "USD")
    deposit!(beta, "300", ~D[2026-01-01], [])
    buy!(beta, trade_sec, quantity: "4", price: "25")

    prices = %{eur_sec.id => Decimal.new("111.11"), usd_sec.id => Decimal.new("100")}

    assert {:ok, _} = run(:seed_scope_buckets_at_head)

    %{views: views} = Buckets.migration_summary()

    totals =
      for portfolio <- [alpha.portfolio, beta.portfolio] do
        view = Enum.find(views, &(&1.source_portfolio_id == portfolio.id))
        today = Valuation.for_portfolio(portfolio.id, prices: prices)

        seeded =
          Valuation.for_view(view.id,
            prices: prices,
            base_currency: portfolio.base_currency_code
          )

        assert Decimal.equal?(seeded.total_value, today.total_value)
        assert Decimal.equal?(seeded.total_cash, today.total_cash)
        assert Decimal.equal?(seeded.total_with_cash, today.total_with_cash)
        assert seeded.unvalued_count == today.unvalued_count
        assert seeded.trade_priced_count == today.trade_priced_count

        # Scoped by its own view the portfolio's valuation is the same, figure
        # by figure; by another portfolio's view it is empty.
        assert Valuation.for_portfolio(portfolio.id, prices: prices, view: view.id) == today

        for other <- views, other.id != view.id do
          foreign = Valuation.for_portfolio(portfolio.id, prices: prices, view: other.id)
          assert {foreign.positions, Decimal.equal?(foreign.total_with_cash, 0)} == {[], true}
        end

        # The exclusive dimension never overlaps.
        assert seeded.overlap.overlapping? == false

        seeded.total_with_cash
      end

    # Alpha: 333.33 + 800 positions, 666.67 + 400 cash; Beta: 100 + 200.
    [alpha_total, beta_total] = totals
    assert Decimal.equal?(alpha_total, Decimal.new("2200"))
    assert Decimal.equal?(beta_total, Decimal.new("300"))

    # Additivity: the seeded views sum to the everything total.
    everything = Valuation.for_view(nil, prices: prices)

    summed = Enum.reduce(totals, Decimal.new("0"), &Decimal.add(&2, &1))
    assert Decimal.equal?(summed, everything.total_with_cash)
    assert Decimal.equal?(summed, Decimal.new("2500"))
  end
end
