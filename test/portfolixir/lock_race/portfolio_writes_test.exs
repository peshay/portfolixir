defmodule Portfolixir.LockRace.PortfolioWritesTest do
  # The writers of a portfolio's buckets and of its target plans, raced on
  # two real connections by the lock-order harness (#996). Each race holds
  # one writer inside its transaction; the other must wait for it, and both
  # must end as if they had come one after the other. A security's delete
  # against the clear of its override stands in
  # security_delete_candidates_order_test.exs.
  #
  # The bucket writers' locks are row 11 of `Portfolixir.LockTable`.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name and figure is synthetic.
  use ExUnit.Case, async: false

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      bucket!: 1,
      cash!: 2,
      category!: 2,
      create_security!: 1,
      portfolio!: 1,
      put_targets!: 2,
      stored_targets: 2,
      tree!: 1,
      unique: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Lifecycle.CashMerge
  alias Portfolixir.LockRace
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Repo

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  defp owner, do: Actor.owner_ui()

  # A row's race, the first writer held after its first lock unless the row
  # says where; its failure names the row.
  defp race!(db, row, first, second, pause_after? \\ &LockRace.lock?/1) do
    LockRace.race!(db, {first, pause_after?}, second)
  rescue
    error in ExUnit.AssertionError ->
      reraise ExUnit.AssertionError, [message: "#{row}: #{error.message}"], __STACKTRACE__
  end

  # What a writer answered: a refusal as it is, anything written as `:ok`.
  defp verdict({:ok, _written}), do: :ok
  defp verdict(answer), do: answer

  # User story (E25 S6, G10):
  # As the operator and the agent tagging the same account at the same time,
  # I want each assignment write to hold the account while it replaces the
  # set,
  # so that two writes end with exactly one request's set and never the
  # union of both.
  #
  # Acceptance criteria:
  # - Each of the four assignment writers (depot default set, cash-account
  #   set, position override, override clear) holds the owning depot or cash
  #   account before it reads the set, so the later write waits, is stored
  #   whole, and is journaled with the earlier one's set before it.
  test "two writes of one bucket set take turns", %{db: db} do
    world = base_world(name: "Bucket Race")
    security = create_security!(name: "Harbor Race Utilities SE", ticker: nil)
    [old, one, two] = for name <- ~w(Old One Two), do: bucket!(name).id

    depot = &Buckets.set_depot_default_buckets(owner(), world.depot, &1)
    cash = &Buckets.set_cash_account_buckets(owner(), world.cash, &1)
    override = &Buckets.set_position_override(owner(), world.depot, security, &1)
    clear = fn -> Buckets.clear_position_override(owner(), world.depot, security) end

    depot_set = fn -> Buckets.depot_default_bucket_ids(world.depot.id) end
    cash_set = fn -> Buckets.cash_account_bucket_ids(world.cash.id) end
    own = fn -> Buckets.position_override(world.depot.id, security.id) end

    for {row, seed, first, second, read, stored, journaled} <- [
          {"a depot's default", depot, fn -> depot.([one]) end, fn -> depot.([two]) end,
           depot_set, [two], [{[old], [one]}, {[one], [two]}]},
          {"a cash account's set", cash, fn -> cash.([one]) end, fn -> cash.([two]) end, cash_set,
           [two], [{[old], [one]}, {[one], [two]}]},
          {"a position's override", override, fn -> override.([one]) end,
           fn -> override.([two]) end, own, {:explicit, [two]}, [{[old], [one]}, {[one], [two]}]},
          {"an override, then its clear", override, fn -> override.([one]) end, clear, own,
           :inherit, [{[old], [one]}, {[one], nil}]},
          {"a clear, then an override", override, clear, fn -> override.([two]) end, own,
           {:explicit, [two]}, [{[old], nil}, {nil, [two]}]}
        ] do
      :ok = seed.([old])
      mark = journal_mark()

      assert {row, race!(db, row, first, second), read.()} == {row, {:ok, :ok}, stored}

      images =
        for entry <- entries_since(mark),
            do: {entry.before["bucket_ids"], entry.after["bucket_ids"]}

      assert {row, images} == {row, journaled}
    end
  end

  # User story (#1694):
  # As the operator tagging a depot and its cash account at once, while the
  # agent's own write to the cash account has not landed yet,
  # I want my tag added to the set the agent leaves,
  # so that neither of us undoes the other.
  #
  # Acceptance criteria:
  # - The tag's write waits for the other writer, and reads the cash
  #   account's set after it: both tags stand there, the depot has one.
  test "a tag on a pair waits for the other writer's set and adds to it", %{db: db} do
    world = base_world(name: "Pair Race")
    [theirs, mine] = for name <- ~w(Theirs Mine), do: bucket!(name).id

    agent = fn -> Buckets.set_cash_account_buckets(owner(), world.cash, [theirs]) end
    pair = [world.depot, world.cash]
    operator = fn -> Buckets.change_account_buckets(owner(), pair, {:add, mine}) end

    assert race!(db, "a pair's tag", agent, operator) == {:ok, :ok}
    assert Buckets.cash_account_bucket_ids(world.cash.id) == [theirs, mine]
    assert Buckets.depot_default_bucket_ids(world.depot.id) == [mine]
  end

  # User story (#1694):
  # As the operator tagging a depot and its cash account at once, or deleting
  # a bucket both carry, while the agent merges that cash account away,
  # I want each write to take the cash account before the depot, as the
  # merge does,
  # so that one waits for the other and none is aborted by a deadlock.
  #
  # Acceptance criteria:
  # - The merge first: the tag finds the cash account gone and leaves the
  #   depot its set; the delete takes its bucket off the depot.
  # - The tag and the delete, in either order: both accounts are left with
  #   the tag alone.
  test "a pair's tag, a bucket's delete and the cash account's merge take turns", %{db: db} do
    for {row, first, second, answers, sets} <- [
          {"the merge, then the tag", :merge, :tag, {:ok, {:error, :not_found}}, {[:old], []}},
          {"the merge, then the delete", :merge, :delete, {:ok, :ok}, {[], []}},
          {"the tag, then the delete", :tag, :delete, {:ok, :ok}, {[:tag], [:tag]}},
          {"the delete, then the tag", :delete, :tag, {:ok, :ok}, {[:tag], [:tag]}}
        ] do
      world = base_world(name: unique("Turns"))
      target = cash!(world.portfolio, unique("Target"))
      old = bucket!(unique("Old"))
      tag = bucket!(unique("Tag"))
      :ok = Buckets.set_depot_default_buckets(owner(), world.depot, [old.id])

      # A merge takes two accounts of one bucket set only.
      for cash <- [world.cash, target],
          do: :ok = Buckets.set_cash_account_buckets(owner(), cash, [old.id])

      {:ok, %{plan_digest: digest}} = CashMerge.preview(world.cash.id, target.id)

      writers = %{
        merge: fn ->
          {:ok, _record, :applied} =
            CashMerge.apply(owner(), world.cash.id, target.id, %{plan_digest: digest})

          :ok
        end,
        tag: fn ->
          with {:error, {_account, reason}} <-
                 Buckets.change_account_buckets(
                   owner(),
                   [world.depot, world.cash],
                   {:add, tag.id}
                 ),
               do: {:error, reason}
        end,
        delete: fn -> owner() |> Buckets.delete_bucket(old) |> verdict() end
      }

      # Held once it has the cash account, the first lock two of them share.
      on_cash = LockRace.query?(~s(FROM "cash_accounts"))
      pause_after? = &(on_cash.(&1) and LockRace.lock?(&1))

      assert {row, race!(db, row, writers[first], writers[second], pause_after?)} ==
               {row, answers}

      named = %{old.id => :old, tag.id => :tag}

      stored =
        {Enum.map(Buckets.depot_default_bucket_ids(world.depot.id), &named[&1]),
         Enum.map(Buckets.cash_account_bucket_ids(world.cash.id), &named[&1])}

      assert {row, stored} == {row, sets}
    end
  end

  # User story (E25 S6, #891):
  # As the operator deleting a bucket while the agent writes a set that
  # names it,
  # I want the delete to hold every owner of the bucket before the bucket
  # itself, the order the set's writer takes them in,
  # so that the later of the two sees what the earlier one left, and neither
  # is aborted by a deadlock.
  #
  # Acceptance criteria:
  # - The delete first: the write waits, and is refused for the bucket that
  #   is gone.
  # - The write first: the delete waits, and takes the bucket out of the set
  #   just written.
  test "a bucket's delete and the write of a set that names it take turns", %{db: db} do
    world = base_world(name: "Bucket Delete Race")
    view = view!("Race View", [])
    kept = bucket!("Kept").id
    delete = &(owner() |> Buckets.delete_bucket(&1) |> verdict())

    included = fn ->
      {:ok, %{include: ids}} = Buckets.view_filter(view.id)
      ids
    end

    for {row, write, read} <- [
          {"a depot", &Buckets.set_depot_default_buckets(owner(), world.depot, &1),
           fn -> Buckets.depot_default_bucket_ids(world.depot.id) end},
          {"a cash account", &Buckets.set_cash_account_buckets(owner(), world.cash, &1),
           fn -> Buckets.cash_account_bucket_ids(world.cash.id) end},
          {"a view", &Buckets.set_view_buckets(owner(), view, &1, []), included}
        ] do
      [one, two] = for _ <- 1..2, do: bucket!(unique("Doomed"))

      :ok = write.([one.id])
      delete_one = fn -> delete.(one) end
      answers = race!(db, "#{row}, deleted first", delete_one, fn -> write.([kept, one.id]) end)
      assert {row, answers, read.()} == {row, {:ok, {:error, :bucket_ids}}, []}

      :ok = write.([two.id])
      delete_two = fn -> delete.(two) end
      answers = race!(db, "#{row}, written first", fn -> write.([kept, two.id]) end, delete_two)
      assert {row, answers, read.()} == {row, {:ok, :ok}, [kept]}
    end
  end

  # User story (#919):
  # As the agent writing a position override while the operator deletes the
  # position's security,
  # I want the write to hold the depot, then the security: the order the
  # hardened security delete and the security merge take (ADR-0050 §10,
  # #954),
  # so that the race ends in a refusal, never a constraint error or a
  # deadlock.
  #
  # Acceptance criteria:
  # - A security with an override: its delete holds the depot, and the write
  #   waits there.
  # - One without: its delete holds the security alone, and the write waits
  #   on the security.
  # - Either way the write finds the security gone and stores nothing.
  test "an override's write waits for the delete of its security, then finds none", %{db: db} do
    world = base_world(name: "Override Race")
    bucket = bucket!("Held").id

    for {row, stored, pause_after?} <- [
          {"met at the depot", [[]], &LockRace.lock?/1},
          {"met at the security", [], LockRace.locks?("securities")}
        ] do
      security = create_security!(name: "Kestrel Race Group NV", ticker: nil)
      override = &Buckets.set_position_override(owner(), world.depot, security, &1)
      for set <- stored, do: :ok = override.(set)
      delete = fn -> Catalog.delete_security(owner(), security) end

      {deleted, written} = race!(db, row, delete, fn -> override.([bucket]) end, pause_after?)

      assert {row, verdict(deleted), written} == {row, :ok, {:error, :not_found}}
      assert {row, Buckets.position_override(world.depot.id, security.id)} == {row, :inherit}
    end
  end

  # A tree whose active plan holds Core at 50 % and one position of it at
  # 20 %, and a draft of the plan.
  defp plan_world do
    tree = tree!(unique("Strategy"))
    core = category!(tree, "Core")
    security = create_security!(name: unique("Plan Race Fund"), ticker: nil)
    assign!(security, core)
    world = %{portfolio: portfolio!(unique("Plan Race")), tree: tree, core: core}
    [%{plan_id: id} | _] = put_targets!(world, [{core, "0.5"}, {core, security, "0.2"}])
    {:ok, plan} = Targets.fetch_plan(id)
    Map.merge(world, %{security: security, plan: plan, draft: copy!(plan, "Draft")})
  end

  defp copy!(plan, name) do
    {:ok, copy} = Targets.duplicate_plan(owner(), plan, %{name: name})
    copy
  end

  defp activate(plan), do: Targets.activate_plan(owner(), plan.id)

  # The versions of the world's tree by name: the status, and the targets,
  # the category's own and the position's.
  defp versions(%{portfolio: portfolio, tree: tree}) do
    for plan <- Targets.list_plans(portfolio.id, classification_id: tree.id), into: %{} do
      weights = for {_, _, weight} <- stored_targets(portfolio, plan: plan.id), do: weight
      {plan.name, {plan.status, weights}}
    end
  end

  # User story (review of the γ6 range, S1, #1187):
  # As the agent writing into the active plan version while the operator
  # activates another one,
  # I want the write to hold the version it names until it is done,
  # so that nothing is ever written into an archived version.
  #
  # Acceptance criteria:
  # - A write that names its version by `plan:` (a batch, a save, a
  #   category's delete, a position's) reads its status under a lock its
  #   transaction keeps: the activation that archives the version waits.
  # - With the activation first, the write waits, is refused and leaves the
  #   archived version as it was.
  test "a write into a version and the activation that archives it take turns", %{db: db} do
    weight = Decimal.new("0.4")

    for {row, write, written} <- [
          {"a batch",
           fn %{core: core} = world, opts ->
             entries = [%{category_id: core.id, target_weight: weight}]
             Targets.set_targets(owner(), world.portfolio.id, world.tree.id, entries, opts)
           end, ["0.4", "0.2"]},
          {"a save that clears the position",
           fn %{core: core, security: security} = world, opts ->
             form = %{positions: %{{core.id, security.id} => nil}}
             Targets.edit_plan(owner(), world.portfolio.id, world.tree.id, form, opts)
           end, []},
          {"a category's delete",
           fn world, opts ->
             Targets.delete_target(owner(), world.portfolio.id, world.core.id, opts)
           end, ["0.2"]},
          {"a position's delete",
           fn %{core: core, security: security} = world, opts ->
             Targets.delete_position_target(
               owner(),
               world.portfolio.id,
               core.id,
               security.id,
               opts
             )
           end, ["0.5"]}
        ] do
      %{plan: plan, draft: draft} = world = plan_world()
      write_first = fn -> write.(world, plan: plan.id) end
      {wrote, activated} = race!(db, "#{row} first", write_first, fn -> activate(draft) end)

      assert {row, verdict(wrote), verdict(activated), versions(world)} ==
               {row, :ok, :ok,
                %{"Plan" => {"archived", written}, "Draft" => {"active", ["0.5", "0.2"]}}}

      %{plan: plan, draft: draft} = world = plan_world()
      activate_first = fn -> activate(draft) end
      write_second = fn -> write.(world, plan: plan.id) end
      archived = LockRace.updates?("portfolio_target_plans")

      {activated, wrote} =
        race!(db, "#{row} second", activate_first, write_second, archived)

      assert {row, verdict(activated), wrote, versions(world)} ==
               {row, :ok, {:error, :plan_archived},
                %{
                  "Plan" => {"archived", ["0.5", "0.2"]},
                  "Draft" => {"active", ["0.5", "0.2"]}
                }}
    end
  end

  # User story (S37 L2, #1533, R-029; ADR-0027, note of 2026-12-05):
  # As the operator deleting the version I see while another tab activates or
  # deletes one,
  # I want the check of its status and the delete to be one step under the
  # version's lock,
  # so that I never delete a version that changed after I was shown it.
  test "a version's delete takes turns with its activation and with another delete", %{db: db} do
    delete = fn plan, shown ->
      Targets.delete_plan_version(owner(), plan.id, expect_status: shown)
    end

    kept = ["0.5", "0.2"]

    for {row, first, pause_after?, second, answers, left} <- [
          {"archived by an activation, then deleted", fn world -> activate(world.draft) end,
           LockRace.updates?("portfolio_target_plans"),
           fn world -> delete.(world.plan, "active") end, {:ok, {:error, :plan_archived}},
           %{"Plan" => {"archived", kept}, "Draft" => {"active", kept}}},
          {"deleted, then activated", fn world -> delete.(world.draft, "draft") end,
           &LockRace.lock?/1, fn world -> activate(world.draft) end, {:ok, {:error, :not_found}},
           %{"Plan" => {"active", kept}}},
          {"deleted twice", fn world -> delete.(world.draft, "draft") end, &LockRace.lock?/1,
           fn world -> delete.(world.draft, "draft") end, {:ok, {:error, :not_found}},
           %{"Plan" => {"active", kept}}}
        ] do
      world = plan_world()

      {one, two} =
        race!(db, row, fn -> first.(world) end, fn -> second.(world) end, pause_after?)

      assert {row, {verdict(one), verdict(two)}, versions(world)} == {row, answers, left}
    end
  end

  # User story (E25 S6 review round, G18):
  # As the agent setting a portfolio's first cash target over the deprecated
  # update while the operator saves the portfolio's first plan,
  # I want the two writes to take turns creating the plan,
  # so that neither fails because the other created it first — a failure the
  # portfolio write's own transaction could not retry.
  #
  # Acceptance criteria:
  # - A write that creates a scope's active plan holds the portfolio before
  #   it checks whether the plan exists, so of two first writers the later
  #   one finds the earlier one's plan and writes into it.
  # - An activation holds the portfolio before it reads the scope's active
  #   plan, so it archives the plan a first writer has just created, and a
  #   first writer finds the plan it activated.
  test "two writers that make a scope's plan active take turns", %{db: db} do
    save = fn world, weight ->
      entries = [%{category_id: world.core.id, target_weight: weight}]
      Targets.set_targets(owner(), world.portfolio.id, world.tree.id, entries)
    end

    ensure = &Targets.ensure_plan(owner(), &1.portfolio.id, &1.tree.id)
    activation = &activate(&1.draft)

    for {row, first, second, left} <- [
          {"a first save, then an empty plan", &save.(&1, "0.6"), ensure,
           %{"Plan" => {"active", ["0.6"]}, "Draft" => {"draft", ["0.5", "0.2"]}}},
          {"an empty plan, then a first save", ensure, &save.(&1, "0.6"),
           %{"Plan" => {"active", ["0.6"]}, "Draft" => {"draft", ["0.5", "0.2"]}}},
          {"a first save, then an activation", &save.(&1, "0.6"), activation,
           %{"Plan" => {"archived", ["0.6"]}, "Draft" => {"active", ["0.5", "0.2"]}}},
          {"an activation, then a first save", activation, &save.(&1, "0.6"),
           %{"Draft" => {"active", ["0.6", "0.2"]}}}
        ] do
      # The draft is left alone in its scope.
      world = plan_world()
      {:ok, _plan} = Targets.delete_plan_version(owner(), world.plan.id)

      {one, two} = race!(db, row, fn -> first.(world) end, fn -> second.(world) end)
      assert {row, verdict(one), verdict(two), versions(world)} == {row, :ok, :ok, left}
    end

    cash = &Targets.set_cash_target(owner(), &1.id, Decimal.new(&2))
    update = &Portfolios.update_portfolio(owner(), &1, %{cash_target_weight: &2})

    for {row, first, second} <- [
          {"a first cash target, then the portfolio's write", cash, update},
          {"the portfolio's write, then a first cash target", update, cash},
          {"two first cash targets", cash, cash}
        ] do
      portfolio = portfolio!(unique("Cash Race"))

      {one, two} =
        race!(db, row, fn -> first.(portfolio, "0.2") end, fn -> second.(portfolio, "0.3") end)

      assert {row, verdict(one), verdict(two)} == {row, :ok, :ok}

      assert [%TargetPlan{status: "active", classification_id: nil} = plan] =
               Targets.list_plans(portfolio.id)

      assert {row, digits(plan.cash_target_weight)} == {row, "0.3"}
    end
  end
end
