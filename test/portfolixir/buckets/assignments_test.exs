defmodule Portfolixir.Buckets.AssignmentsTest do
  # The buckets an account or a position carries: a depot's default set, a
  # cash account's set, and the position's own override of its depot's. The
  # algebra over them stands in engines/bucket_resolution_test.exs, a
  # bucket's delete in buckets_test.exs, the views in buckets/views_test.exs.
  use Portfolixir.DataCase, async: true

  import ExUnit.CaptureLog

  import Portfolixir.DatabaseProbe,
    only: [capture_queries: 1, entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Buckets.PositionBucketOverride
  alias Portfolixir.Catalog
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Portfolios

  # No bucket has it: the ids start at 1.
  @unknown 0

  setup do
    security = create_security!(name: "Harbor Light Utilities SE", ticker: nil)
    Map.put(base_world(), :security, security)
  end

  defp set_depot(depot, ids), do: Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, ids)
  defp set_cash(cash, ids), do: Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, ids)

  defp set_override(depot, security, ids),
    do: Buckets.set_position_override(Actor.owner_ui(), depot, security, ids)

  defp clear_override(depot, security),
    do: Buckets.clear_position_override(Actor.owner_ui(), depot, security)

  # The entries after `mark`, each as its type, its operation and the bucket
  # set before and after it: `nil` where the entry has no image.
  defp changes_since(mark) do
    for entry <- entries_since(mark),
        do:
          {entry.resource_type, entry.operation, entry.before["bucket_ids"],
           entry.after["bucket_ids"]}
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to give a depot a default bucket set and a position its own, with
  # "explicit-empty" distinct from "inherit",
  # so that a position can deliberately have no buckets instead of silently
  # inheriting its depot's (ADR-0018).
  #
  # Acceptance criteria:
  # - Each row: what was written for the position, the override it reads as,
  #   and the buckets the position then has. Its depot's default is one other
  #   bucket.
  # - A bucket named twice counts once.
  test "a position's own buckets win over its depot's, no buckets included", world do
    %{depot: depot, security: security} = world
    [standard, one, two] = for name <- ["Core", "Krypto", "Tactical"], do: bucket!(name).id
    :ok = set_depot(depot, [standard, standard])

    for {what, writes, override, effective} <- [
          {"nothing", [], :inherit, [standard]},
          {"one", [[one]], {:explicit, [one]}, [one]},
          {"several", [[two, one]], {:explicit, [one, two]}, [one, two]},
          {"one twice", [[one, one]], {:explicit, [one]}, [one]},
          {"none", [[]], :explicit_empty, []},
          {"one, cleared", [[one], :clear], :inherit, [standard]},
          {"none, cleared", [[], :clear], :inherit, [standard]}
        ] do
      :ok = clear_override(depot, security)

      for write <- writes do
        :ok =
          if write == :clear,
            do: clear_override(depot, security),
            else: set_override(depot, security, write)
      end

      assert {what, Buckets.position_override(depot.id, security.id),
              Buckets.effective_position_buckets(depot.id, security.id)} ==
               {what, override, effective}
    end
  end

  # User story (#802):
  # As the Views page composing each bucket's "where it is used" line,
  # I want the instance-wide assignment maps in one read,
  # so that usage is derived from the same data the scope resolution uses.
  test "the assignment maps cover every portfolio", world do
    %{depot: depot, cash: cash, security: security} = world
    other = base_world()
    [core, tag] = for name <- ["Core", "Tag"], do: bucket!(name).id
    :ok = set_depot(depot, [core])
    :ok = set_depot(other.depot, [tag])
    :ok = set_cash(cash, [core, tag, core])
    :ok = set_cash(other.cash, [core])
    :ok = set_override(depot, security, [tag])
    :ok = set_override(other.depot, security, [])

    maps = Buckets.global_assignments()

    assert maps.depot_defaults == %{depot.id => [core], other.depot.id => [tag]}

    assert Map.new(maps.cash, fn {id, ids} -> {id, Enum.sort(ids)} end) ==
             %{cash.id => [core, tag], other.cash.id => [core]}

    assert maps.overrides == %{
             {depot.id, security.id} => {:explicit, [tag]},
             {other.depot.id, security.id} => :explicit_empty
           }
  end

  # User story:
  # As a local maintainer (or an LLM over MCP),
  # I want an assignment or view write that names a bucket which does not
  # exist refused by name,
  # so that it answers a 422 and writes nothing, instead of crashing.
  test "every writer refuses a bucket that does not exist", world do
    %{depot: depot, cash: cash, security: security} = world
    known = bucket!("Core")
    view = view!("Strategy", [known])
    named = [known.id, @unknown]
    set_view = &Buckets.set_view_buckets(Actor.owner_ui(), view, &1, &2)
    mark = journal_mark()

    for {what, answer} <- [
          {"a depot's default", set_depot(depot, named)},
          {"a cash account's set", set_cash(cash, named)},
          {"a position's override", set_override(depot, security, named)},
          {"a view's include set", set_view.(named, [])},
          {"a view's exclude set", set_view.([], named)}
        ] do
      assert {what, answer} == {what, {:error, :bucket_ids}}
    end

    assert entries_since(mark) == []
    assert Buckets.position_override(depot.id, security.id) == :inherit
    assert Buckets.view_filter(view.id) == {:ok, %{include: [known.id], exclude: []}}
  end

  # User story (ADR-0024 modification 2, epic story 2):
  # As a local portfolio maintainer,
  # I want a depot, a cash account and a position to carry at most one bucket
  # of the exclusive "scope" dimension,
  # so that scoped totals keep adding up while free tag buckets overlap.
  #
  # Acceptance criteria:
  # - A second scope bucket is refused, and nothing is written: a position
  #   that inherited still inherits.
  # - One scope bucket beside any number of tags is stored.
  test "one scope bucket an owner, tags beside it", world do
    %{depot: depot, cash: cash, security: security} = world
    [one, two] = for name <- ["Main", "Family"], do: bucket!(name, "scope").id
    tags = for name <- ["Krypto", "Liquidity"], do: bucket!(name).id

    for {what, write, stored, none, full} <- [
          {"depot", &set_depot(depot, &1), fn -> Buckets.depot_default_bucket_ids(depot.id) end,
           [], [one | tags]},
          {"cash account", &set_cash(cash, &1),
           fn -> Buckets.cash_account_bucket_ids(cash.id) end, [], [one | tags]},
          {"position", &set_override(depot, security, &1),
           fn -> Buckets.position_override(depot.id, security.id) end, :inherit,
           {:explicit, [one | tags]}}
        ] do
      assert {what, write.([one, two]), stored.()} ==
               {what, {:error, :exclusive_bucket_conflict}, none}

      assert {what, write.([one | tags]), stored.()} == {what, :ok, full}
    end
  end

  # User story (#953):
  # As the operator auditing who changed an account's buckets,
  # I want each change of a depot's or a cash account's bucket set journaled
  # with the set before and after it, and a resent set journaled not at all,
  # so that the journal says what each set was changed from, and an agent
  # resending the stored set leaves no entry that changed nothing.
  #
  # Acceptance criteria:
  # - A first set is journaled with an empty set before it; a change carries
  #   the stored set before and the stored set after, in id order.
  # - Resending the stored set, in any order, journals nothing.
  # - A bucket delete that releases the bucket journals the set it held.
  test "an account's set is journaled with the set before it, a resent one not at all", world do
    %{depot: depot, cash: cash} = world
    core = bucket!("Core").id

    for {type, owner_key, owner_id, write} <- [
          {"depot_bucket_assignment", "securities_account_id", depot.id, &set_depot(depot, &1)},
          {"cash_account_bucket_assignment", "cash_account_id", cash.id, &set_cash(cash, &1)}
        ] do
      %{id: other} = leaving = bucket!("Satellite")
      mark = journal_mark()

      for ids <- [[core], [other, core], [other, core], [core, other, core]],
          do: :ok = write.(ids)

      {:ok, _} = Buckets.delete_bucket(Actor.owner_ui(), leaving)

      assert changes_since(mark) == [
               {type, :update, [], [core]},
               {type, :update, [core], [core, other]},
               {type, :update, [core, other], [core]},
               {"bucket", :delete, nil, nil}
             ]

      owners =
        for entry <- entries_since(mark),
            entry.resource_type == type,
            image <- [entry.before, entry.after],
            do: image[owner_key]

      assert {type, Enum.uniq(owners)} == {type, [owner_id]}
    end
  end

  # User story (#953):
  # As the operator auditing a position's own buckets,
  # I want each change of a position override journaled with the override
  # before it, and a resent override journaled not at all,
  # so that the journal tells inheriting, "no buckets" and a specific set
  # apart on both sides of each change.
  #
  # Acceptance criteria:
  # - The first override of an inheriting position has no before-image; a
  #   change carries the stored override before (an empty set for "no
  #   buckets") and the stored one after, in id order.
  # - Resending the stored override, explicit-empty included, journals
  #   nothing.
  # - Clearing it journals a delete whose before-image is what it removed.
  test "an override is journaled with the one before it, a resent one not at all", world do
    %{depot: depot, security: security} = world
    [core, satellite] = for name <- ["Core", "Satellite"], do: bucket!(name).id
    mark = journal_mark()

    for ids <- [[core], [satellite, core], [core, satellite], [], []],
        do: :ok = set_override(depot, security, ids)

    :ok = clear_override(depot, security)

    type = "position_bucket_override"

    assert changes_since(mark) == [
             {type, :update, nil, [core]},
             {type, :update, [core], [core, satellite]},
             {type, :update, [core, satellite], []},
             {type, :delete, [], nil}
           ]

    owners =
      for entry <- entries_since(mark),
          image = entry.after || entry.before,
          do: {image["securities_account_id"], image["security_id"]}

    assert Enum.uniq(owners) == [{depot.id, security.id}]
  end

  # User story (#953, the clear's half):
  # As the operator auditing a position's own buckets,
  # I want clearing the override of a position that already inherits its
  # depot's buckets to leave no journal entry and to invalidate nothing,
  # so that the journal holds no delete that removed nothing (ADR-0017, G02).
  test "clearing an override that is not there journals nothing and bumps nothing", world do
    %{portfolio: portfolio, depot: depot, security: security} = world
    core = bucket!("Core").id
    version = fn -> DataVersion.current(DataVersion.portfolio_basis(portfolio.id)) end

    clear = fn ->
      {mark, before} = {journal_mark(), version.()}
      :ok = clear_override(depot, security)
      {changes_since(mark), version.() > before}
    end

    assert clear.() == {[], false}
    :ok = set_override(depot, security, [core])
    assert clear.() == {[{"position_bucket_override", :delete, [core], nil}], true}
    assert clear.() == {[], false}
  end

  # User story:
  # As the agent writing a bucket set while the operator deletes its account
  # or the position's security,
  # I want the write to answer that it is gone,
  # so that it neither crashes nor journals a set for a row that no longer
  # exists.
  test "a write for an account or a security deleted meanwhile answers not found", world do
    %{portfolio: portfolio, cash: used, depot: kept, security: security} = world
    tag = bucket!("Gone").id
    depot = depot!(portfolio, used, "Spare Depot")
    cash = cash!(portfolio, "Spare Cash")
    deleted = create_security!(name: "Kestrel Industrial Group NV", ticker: nil)

    {:ok, _} = Portfolios.delete_securities_account(Actor.owner_ui(), depot)
    {:ok, _} = Portfolios.delete_cash_account(Actor.owner_ui(), cash)
    {:ok, _} = Catalog.delete_security(Actor.owner_ui(), deleted)
    mark = journal_mark()

    for {what, answer} <- [
          {"a gone depot's default", set_depot(depot, [tag])},
          {"a gone cash account's set", set_cash(cash, [])},
          {"an override in a gone depot", set_override(depot, security, [tag])},
          {"a clear in a gone depot", clear_override(depot, security)},
          {"an override for a gone security", set_override(kept, deleted, [tag])},
          {"no buckets for a gone security", set_override(kept, deleted, [])},
          {"a clear for a gone security", clear_override(kept, deleted)}
        ] do
      assert {what, answer} == {what, {:error, :not_found}}
    end

    assert entries_since(mark) == []
    assert Repo.aggregate(PositionBucketOverride, :count) == 0
  end

  # User story:
  # As the operator opening a view-scoped page,
  # I want a position whose stored override is inconsistent to be logged and
  # kept out of the views its buckets would reach,
  # so that one damaged row neither crashes every scoped read nor widens a
  # view.
  #
  # Acceptance criteria:
  # - An override holding the explicit-empty marker next to a bucket row is
  #   read as explicit-empty, with a warning in the log.
  # - The portfolio scope and the instance scope load without raising, and
  #   the position is outside a view that includes its bucket.
  test "an override with the marker beside a bucket reads as no buckets, and is logged", world do
    %{portfolio: portfolio, depot: depot, security: security} = world
    bucket = bucket!("Mixed")
    view = view!("Mixed", [bucket])
    row = %{securities_account_id: depot.id, security_id: security.id}

    Repo.insert_all(
      PositionBucketOverride,
      for(id <- [nil, bucket.id], do: Map.put(row, :bucket_id, id))
    )

    log =
      capture_log(fn ->
        assert Buckets.position_override(depot.id, security.id) == :explicit_empty

        assert Buckets.global_assignments().overrides ==
                 %{{depot.id, security.id} => :explicit_empty}

        for scope <- [
              Buckets.load_scope(portfolio.id, view.id),
              Buckets.load_global_scope(view.id)
            ],
            do: refute(Buckets.position_in_scope?(scope, depot.id, security.id))
      end)

    assert log =~ "position_bucket_overrides"
    assert log =~ "explicit-empty marker next to bucket rows"
  end

  # User story (E25 S6, G10):
  # As the operator and the agent tagging the same account at the same time,
  # I want each assignment write to hold the account while it replaces the
  # set,
  # so that two writes end with exactly one request's set and never the
  # union of both.
  #
  # Acceptance criteria:
  # - Each of the four assignment writers (depot default set, cash-account
  #   set, position override, override clear) locks the owning depot or cash
  #   account row before it touches the assignment rows, and that lock is
  #   the transaction's first read.
  test "each assignment writer locks its owning account before it replaces the set", world do
    %{depot: depot, cash: cash, security: security} = world
    bucket = bucket!("Lock")

    writes = [
      {"securities_accounts", "securities_account_buckets",
       fn -> set_depot(depot, [bucket.id]) end},
      {"cash_accounts", "cash_account_buckets", fn -> set_cash(cash, [bucket.id]) end},
      {"securities_accounts", "position_bucket_overrides",
       fn -> set_override(depot, security, [bucket.id]) end},
      {"securities_accounts", "position_bucket_overrides",
       fn -> clear_override(depot, security) end}
    ]

    for {owner_table, set_table, write} <- writes do
      queries = sql(fn -> assert :ok = write.() end)

      lock = Enum.find_index(queries, &(&1 =~ ~r/FROM "#{owner_table}".*FOR (NO KEY )?UPDATE/s))
      clear = Enum.find_index(queries, &(&1 =~ ~r/^DELETE FROM "#{set_table}"/))

      assert lock, "no lock on #{owner_table} before writing #{set_table}"
      assert clear, "no delete of #{set_table}"
      assert lock < clear

      # Between the transaction's begin and the lock only the journal's
      # actor setting runs: no row is read before the owner is held.
      preamble =
        queries
        |> Enum.take(lock)
        |> Enum.reverse()
        |> Enum.take_while(&(&1 != "begin"))

      assert Enum.all?(preamble, &(&1 =~ ~r/^SELECT set_config/)),
             "the lock on #{owner_table} is not the first read of the #{set_table} write"
    end
  end

  # User story (#919):
  # As the agent writing a position override while the operator deletes the
  # position's security,
  # I want the write to hold the depot, then the security: the order the
  # hardened security delete and the security merge take (ADR-0050 §10,
  # #954),
  # so that the race ends in a refusal, never a constraint error.
  test "an override's writer holds the depot, then the security", world do
    bucket = bucket!("Held")
    queries = sql(fn -> assert :ok = set_override(world.depot, world.security, [bucket.id]) end)

    depot_lock =
      Enum.find_index(queries, &(&1 =~ ~r/FROM "securities_accounts".*FOR NO KEY UPDATE/s))

    security_lock = Enum.find_index(queries, &(&1 =~ ~r/FROM "securities".*FOR KEY SHARE/s))
    insert = Enum.find_index(queries, &(&1 =~ ~r/^INSERT INTO "position_bucket_overrides"/))

    assert depot_lock, "the override writer does not hold the depot"
    assert security_lock, "the override writer does not hold the security"
    assert depot_lock < security_lock and security_lock < insert
  end

  defp sql(write) do
    {_answer, queries} = capture_queries(write)
    Enum.map(queries, & &1.query)
  end
end
