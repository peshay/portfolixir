defmodule Portfolixir.Buckets.AssignmentsTest do
  # The buckets an account or a position carries: a depot's default set, a
  # cash account's set, and the position's own override of its depot's. The
  # algebra over them stands in engines/bucket_resolution_test.exs, a
  # bucket's delete in buckets_test.exs, the views in buckets/views_test.exs,
  # two writers at once in lock_race/portfolio_writes_test.exs.
  use Portfolixir.DataCase, async: true

  import ExUnit.CaptureLog

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      bucket!: 1,
      bucket!: 2,
      cash!: 2,
      create_security!: 1,
      depot!: 3,
      view!: 2
    ]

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

  # User story (#1694):
  # As the operator putting a tag on a depot and its cash account at once,
  # while an agent tags one of the two,
  # I want that one tag to change on each account's own stored set,
  # so that my click takes no tag away that I did not touch.
  #
  # Acceptance criteria:
  # - The bucket is added to, or taken from, the set each account stores now;
  #   every other bucket of either stays. An account the change leaves as it
  #   was is not journaled, the other one is, with the set before and after.
  # - A change one account refuses (a second scope bucket, a bucket deleted
  #   meanwhile, an account deleted meanwhile) is written on neither, and
  #   names the account and the reason.
  test "one bucket changes on each account's own set, or on neither", world do
    %{portfolio: portfolio, depot: depot, cash: cash} = world
    [shared, own, tag] = for name <- ~w(Shared Own Tag), do: bucket!(name).id
    [mine, other] = for name <- ~w(Mine Other), do: bucket!(name, "scope").id
    gone = cash!(portfolio, "Closed")
    {:ok, _} = Portfolios.delete_cash_account(Actor.owner_ui(), gone)
    on_depot = &{"depot_bucket_assignment", :update, &1, &2}
    on_cash = &{"cash_account_bucket_assignment", :update, &1, &2}

    # The sets stored before, the change; the sets after and what is
    # journaled, or the account that refuses and its reason.
    for {row, before, accounts, change, expected} <- [
          {"added to equal sets", {[shared], [shared]}, [depot, cash], {:add, tag},
           {{[shared, tag], [shared, tag]},
            [on_depot.([shared], [shared, tag]), on_cash.([shared], [shared, tag])]}},
          {"added beside another's tag", {[shared], [shared, own]}, [depot, cash], {:add, tag},
           {{[shared, tag], [shared, own, tag]},
            [on_depot.([shared], [shared, tag]), on_cash.([shared, own], [shared, own, tag])]}},
          {"added where one has it", {[], [tag]}, [depot, cash], {:add, tag},
           {{[tag], [tag]}, [on_depot.([], [tag])]}},
          {"taken off beside another's tag", {[shared, tag], [shared, own, tag]}, [depot, cash],
           {:remove, tag},
           {{[shared], [shared, own]},
            [on_depot.([shared, tag], [shared]), on_cash.([shared, own, tag], [shared, own])]}},
          {"taken off where neither has it", {[shared], [own]}, [depot, cash], {:remove, tag},
           {{[shared], [own]}, []}},
          {"one account alone", {[shared], [own]}, [cash], {:add, tag},
           {{[shared], [own, tag]}, [on_cash.([own], [own, tag])]}},
          {"a second scope bucket", {[], [mine]}, [depot, cash], {:add, other},
           {:error, {cash.id, :exclusive_bucket_conflict}}},
          {"a bucket deleted meanwhile", {[shared], [own]}, [depot, cash], {:add, @unknown},
           {:error, {depot.id, :bucket_ids}}},
          {"an account deleted meanwhile", {[shared], [own]}, [depot, gone], {:add, tag},
           {:error, {gone.id, :not_found}}}
        ] do
      :ok = set_depot(depot, elem(before, 0))
      :ok = set_cash(cash, elem(before, 1))
      mark = journal_mark()

      answer = Buckets.change_account_buckets(Actor.owner_ui(), accounts, change)

      stored =
        {Buckets.depot_default_bucket_ids(depot.id), Buckets.cash_account_bucket_ids(cash.id)}

      case expected do
        {:error, {id, reason}} ->
          assert {row, {:error, {%{id: ^id}, ^reason}}} = {row, answer}
          assert {row, stored, changes_since(mark)} == {row, before, []}

        {sets, journaled} ->
          assert {row, answer, stored, changes_since(mark)} == {row, :ok, sets, journaled}
      end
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
end
