defmodule Portfolixir.Portfolios.TargetsTest do
  # The targets of a plan as they are written, read and deleted one by one.
  # One save of the plan editor stands in targets_edit_plan_test.exs, a plan
  # and its versions in plan_versions_test.exs, the race for a security's
  # one position target in position_target_unique_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      category!: 2,
      category!: 3,
      create_security!: 1,
      portfolio!: 1,
      stored_targets: 1,
      stored_targets: 2,
      tree!: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Target
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Portfolios.Targets

  # No row has it: the ids start at 1.
  @unknown 0

  setup do
    tree = tree!("Strategy")
    core = category!(tree, "Core")

    %{
      portfolio: portfolio!("Local Portfolio"),
      tree: tree,
      core: core,
      tech: category!(tree, "Tech", parent_id: core.id),
      satellite: category!(tree, "Satellite")
    }
  end

  defp owner, do: Actor.owner_ui()

  # A security filed under `category`, or nowhere for `nil`.
  defp security!(category, name) do
    security = create_security!(name: name, ticker: nil)
    if category, do: assign!(security, category)
    security
  end

  defp entry(category, weight), do: %{category_id: category.id, target_weight: weight}

  defp entry(category, security, weight),
    do: category |> entry(weight) |> Map.put(:security_id, security.id)

  defp set(%{portfolio: portfolio, tree: tree}, entries, opts \\ []),
    do: Targets.set_targets(owner(), portfolio.id, tree.id, entries, opts)

  defp refusal({:error, %Ecto.Changeset{} = changeset}), do: errors_on(changeset)
  defp refusal({:error, reason}), do: reason
  defp refusal(accepted), do: accepted

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want to store my target weights per strategy category in Portfolixir,
  # so that the single source of truth carries my SOLL allocation instead of an
  # external document I have to keep in sync by hand.
  test "targets are listed for the portfolio, and for one of its trees", world do
    %{portfolio: portfolio, tree: tree, core: core, satellite: satellite} = world
    regions = tree!("Regions")
    europe = category!(regions, "Europe")

    assert {:ok, [_, _]} = set(world, [entry(satellite, "0.4"), entry(core, "0.6")])
    assert {:ok, [_]} = set(%{world | tree: regions}, [entry(europe, "0.9")])

    strategy = [{core.id, nil, "0.6"}, {satellite.id, nil, "0.4"}]
    assert stored_targets(portfolio) == strategy ++ [{europe.id, nil, "0.9"}]
    assert stored_targets(portfolio, classification_id: tree.id) == strategy
    assert stored_targets(portfolio, classification_id: @unknown) == []
    assert stored_targets(portfolio!("Another")) == []
  end

  # User story (FR-38, issue #830, D-5):
  # As the operating LLM agent on a scheduled drift check,
  # I want a target counted as changed when it or its plan changed,
  # so that activating another plan version, which swaps the steering rows
  # without touching one of them, does not hide from my delta read.
  #
  # Acceptance criteria:
  # - A cut before the activation answers every row of the plan now in force,
  #   its position rows too, although none of them changed since.
  # - The cut is strict: one on the activation's own second answers none.
  # - A row written later is in the delta alone.
  test "changed_since: reads a row as changed when its plan is", world do
    %{portfolio: portfolio, core: core, satellite: satellite} = world
    alpha = security!(core, "Alpha")

    assert {:ok, [_, _]} = set(world, [entry(core, "0.6"), entry(core, alpha, "0.6")])
    [active] = Targets.list_plans(portfolio.id)
    {:ok, draft} = Targets.duplicate_plan(owner(), active, %{name: "Draft"})
    more = [entry(core, "0.9"), entry(core, alpha, "0.9")]
    assert {:ok, [_, _]} = set(world, more, plan: draft.id)

    # Both plans and all their rows last changed long before the cut.
    january = ~N[2026-01-02 08:00:00]
    cut = ~N[2026-06-01 00:00:00]

    for schema <- [Target, TargetPlan],
        row <- Repo.all(schema),
        do: overwrite!(row, updated_at: january)

    changed = &stored_targets(portfolio, changed_since: &1)
    assert changed.(cut) == []

    # The activation touches the plans, never a target row.
    {:ok, activated} = Targets.activate_plan(owner(), draft.id)
    assert changed.(cut) == [{core.id, nil, "0.9"}, {core.id, alpha.id, "0.9"}]
    assert changed.(activated.updated_at) == []

    overwrite!(activated, updated_at: january)
    assert {:ok, _} = set(world, [entry(satellite, "0.1")])
    assert changed.(cut) == [{satellite.id, nil, "0.1"}]
  end

  # User story:
  # As a maintainer (or the MCP client) writing a batch of targets,
  # I want a batch with one bad entry refused as a whole and with its reason,
  # so that the SOLL plan never holds half of what I sent, a weight filed
  # wrongly, or an empty plan that flips the Wealth page into SOLL mode.
  #
  # Acceptance criteria:
  # - A weight is a fraction from 0 to 1 with at most six decimal places.
  # - An entry names a category of the tree written, and once a batch; an id
  #   sent as text is judged as the number it spells.
  # - A batch holds at most a row per category and per security filed in the
  #   tree, and never more than the fixed maximum, which is judged before
  #   anything is read.
  # - Nothing of a refused batch is stored: no target, no plan, no journal
  #   entry.
  test "a batch with a bad entry is refused whole", world do
    %{portfolio: portfolio, tree: tree, core: core, tech: tech, satellite: satellite} = world
    alpha = security!(core, "Alpha")
    europe = category!(tree!("Regions"), "Europe")

    good = entry(core, "0.5")
    # Three categories and one filed security.
    full = [good, entry(tech, "0.4"), entry(satellite, "0.4"), entry(core, alpha, "0.1")]
    many = &for(id <- 1..&1, do: %{category_id: id, target_weight: "0.1"})
    most = Targets.max_batch()

    refused = [
      # what is wrong, the tree written, the batch, the answer
      {"a weight above 1", tree.id, [good, entry(satellite, "1.5")],
       %{target_weight: ["must be less than or equal to 1"]}},
      {"a weight below 0", tree.id, [good, entry(satellite, "-0.1")],
       %{target_weight: ["must be greater than or equal to 0"]}},
      {"a seventh decimal", tree.id, [good, entry(satellite, "0.1234567")],
       %{target_weight: ["must have at most 6 decimal places"]}},
      {"no weight", tree.id, [good, entry(satellite, nil)], %{target_weight: ["can't be blank"]}},
      {"no category", tree.id, [good, %{target_weight: "0.4"}],
       %{category_id: ["can't be blank"]}},
      {"no map", tree.id, [good, 1], :invalid_entry},
      {"another tree's category", tree.id, [good, entry(europe, "0.4")], :category_mismatch},
      {"the same, its id as text", tree.id,
       [good, %{category_id: "#{europe.id}", target_weight: "0.4"}], :category_mismatch},
      {"a category twice", tree.id, [good, entry(core, "0.4")], {:duplicate_category, core.id}},
      {"a category twice, once as text", tree.id,
       [good, %{category_id: "#{core.id}", target_weight: "0.4"}],
       {:duplicate_category, core.id}},
      {"more rows than the tree has", tree.id, full ++ [entry(core, alpha, "0.1")],
       {:too_many_targets, 4}},
      {"the most rows of any batch", tree.id, many.(most), {:too_many_targets, 4}},
      {"one more, for no tree", @unknown, many.(most + 1), {:too_many_targets, most}},
      {"no such tree", @unknown, [good], :not_found},
      {"no such tree, no entry", @unknown, [], :not_found},
      {"no such tree, no map", @unknown, [1], :not_found}
    ]

    mark = journal_mark()

    left = fn ->
      {Repo.aggregate(Target, :count), Targets.list_plans(portfolio.id), entries_since(mark)}
    end

    answers =
      for {what, tree_id, entries, answer} <- refused do
        got = refusal(Targets.set_targets(owner(), portfolio.id, tree_id, entries))
        {what, {got, left.()}, {answer, {0, [], []}}}
      end

    assert Enum.reject(answers, fn {_what, got, expected} -> got == expected end) == []
    assert {:ok, [_, _, _, _]} = set(world, full)
  end

  test "a refused cash target stores nothing either", %{portfolio: portfolio} do
    refused = [
      {"1.5", "must be less than or equal to 1"},
      {"-0.1", "must be greater than or equal to 0"},
      {"0.0500001", "must have at most 6 decimal places"}
    ]

    for {weight, message} <- refused do
      answer = Targets.set_cash_target(owner(), portfolio.id, Decimal.new(weight))

      assert {weight, refusal(answer), Targets.list_plans(portfolio.id)} ==
               {weight, %{cash_target_weight: [message]}, []}
    end
  end

  # The writers above bound a weight; the database refuses a finer one on
  # every writer that goes past them (E25 S4, G14).
  test "a raw write of a weight finer than six decimal places violates the check", world do
    {:ok, [target]} = set(world, [entry(world.core, "0.123456")])
    plan = Repo.get!(TargetPlan, target.plan_id)

    assert_raise Postgrex.Error, ~r/portfolio_targets_target_weight_scale_check/, fn ->
      overwrite!(target, target_weight: Decimal.new("0.1234567"))
    end

    assert_raise Postgrex.Error, ~r/portfolio_target_plans_cash_target_weight_scale_check/, fn ->
      overwrite!(plan, cash_target_weight: Decimal.new("0.0500001"))
    end

    assert stored_targets(world.portfolio) == [{world.core.id, nil, "0.123456"}]
  end

  # User story:
  # As a local portfolio maintainer who steers per individual position (#481),
  # I want to store SOLL weights down to the individual security under a
  # category, with the category's effective target rolling up from its
  # positions,
  # so that categories become a derived pivot over positions instead of a
  # figure I have to hand-maintain (ADR-0030).
  #
  # Acceptance criteria:
  # - A position's target is stored to the last decimal and journaled with
  #   its security (ADR-0017).
  # - The categories' reads never show a position's target.
  test "a position's target stands apart from the categories'", world do
    %{portfolio: portfolio, core: core, satellite: satellite} = world
    [alpha, beta] = for name <- ["Alpha", "Beta"], do: security!(core, name)
    mark = journal_mark()

    assert {:ok, [target, _]} =
             set(world, [entry(core, alpha, "0.123456"), entry(core, beta, "0.2")])

    assert {target.category_id, target.security_id} == {core.id, alpha.id}

    assert for(
             %{resource_type: "target"} = entry <- entries_since(mark),
             do: {entry.after["security_id"], entry.after["target_weight"], entry.before}
           ) == [{alpha.id, "0.123456", nil}, {beta.id, "0.2", nil}]

    assert Targets.list_targets(portfolio.id) == []
    assert Targets.get_target(portfolio.id, core.id) == nil

    assert for(
             row <- Targets.list_position_targets(portfolio.id),
             do: {row.security.name, digits(row.target_weight)}
           ) == [{"Alpha", "0.123456"}, {"Beta", "0.2"}]

    assert digits(Targets.get_position_target(portfolio.id, core.id, alpha.id).target_weight) ==
             "0.123456"

    assert Targets.get_position_target(portfolio.id, satellite.id, alpha.id) == nil
  end

  test "setting a target again replaces it, a category's and a position's apart", world do
    %{portfolio: portfolio, core: core} = world
    alpha = security!(core, "Alpha")

    assert {:ok, [_, _]} = set(world, [entry(core, "0.6"), entry(core, alpha, "0.3")])
    mark = journal_mark()

    assert {:ok, [_]} = set(world, [entry(core, "0.7")])
    assert stored_targets(portfolio) == [{core.id, nil, "0.7"}, {core.id, alpha.id, "0.3"}]

    assert {:ok, [_]} = set(world, [entry(core, alpha, "0.4")])
    assert stored_targets(portfolio) == [{core.id, nil, "0.7"}, {core.id, alpha.id, "0.4"}]

    assert for(
             entry <- entries_since(mark),
             do: {entry.operation, entry.before["target_weight"], entry.after["target_weight"]}
           ) == [{:upsert, "0.6", "0.7"}, {:upsert, "0.3", "0.4"}]
  end

  test "an id sent as text is the id it spells", world do
    %{portfolio: portfolio, core: core} = world
    alpha = security!(core, "Alpha")

    assert {:ok, [_, _]} =
             set(world, [
               %{"category_id" => "#{core.id}", "target_weight" => "0.5"},
               %{
                 "category_id" => "#{core.id}",
                 "security_id" => "#{alpha.id}",
                 "target_weight" => "0.4"
               }
             ])

    assert stored_targets(portfolio) == [{core.id, nil, "0.5"}, {core.id, alpha.id, "0.4"}]
  end

  # User story:
  # As a local portfolio maintainer steering per position (#481 fix round),
  # I want an entry whose security_id is present but garbage to be rejected,
  # so that a typo can never be silently coerced into a category-level write
  # that overwrites my category target.
  #
  # Acceptance criteria:
  # - A present security_id that does not normalize to a positive integer
  #   (non-numeric string, float, boolean, zero, negative) rejects the batch,
  #   and the category's target stays.
  # - An explicit nil security_id (JSON null) stays a category write.
  test "a security_id that is none is refused, and null is the category's own row", world do
    %{portfolio: portfolio, core: core} = world
    assert {:ok, [_]} = set(world, [entry(core, "0.6")])
    write = &set(world, [core |> entry("0.3") |> Map.put(:security_id, &1)])

    for bad <- ["abc", "12x", 12.5, 12.0, true, 0, -3, "-3"] do
      assert {bad, write.(bad)} == {bad, {:error, :invalid_security_id}}
    end

    assert stored_targets(portfolio) == [{core.id, nil, "0.6"}]

    assert {:ok, [_]} = write.(nil)
    assert stored_targets(portfolio) == [{core.id, nil, "0.3"}]
  end

  # Acceptance criteria (ADR-0030, #481 slice 1):
  # - A position's target names a category its security sits under: the one it
  #   is filed in or one above it. The refusal names the pair.
  test "a position's target names a category its security sits under", world do
    %{portfolio: portfolio, core: core, tech: tech, satellite: satellite} = world

    placed = [
      # where the security is filed, the category named, taken
      {"in it", tech, tech, true},
      {"below it", tech, core, true},
      {"above it", core, tech, false},
      {"beside it", satellite, core, false},
      {"nowhere", nil, core, false}
    ]

    for {where, filed_under, named, taken?} <- placed do
      security = security!(filed_under, "Filed #{where}")
      before = stored_targets(portfolio)
      row = {named.id, security.id, "0.1"}

      {answer, rows} =
        if taken?,
          do: {:ok, before ++ [row]},
          else: {{:security_category_mismatch, security.id, named.id}, before}

      got =
        case set(world, [entry(named, security, "0.1")]) do
          {:ok, [_target]} -> :ok
          refused -> refusal(refused)
        end

      assert {where, got, Enum.sort(stored_targets(portfolio))} ==
               {where, answer, Enum.sort(rows)}
    end
  end

  # User story:
  # As a local portfolio maintainer steering per position (#481 fix round),
  # I want a plan to carry at most one position row per security,
  # so that a security can never steer two categories at once and the roll-up
  # stays interpretable.
  #
  # Acceptance criteria:
  # - A batch that names a security twice is refused, never last-wins, under
  #   one category and under two that would each take it.
  # - A security with a row under one category is refused under another of
  #   the same plan; its own row can still change.
  test "a batch names a security once", world do
    %{portfolio: portfolio, core: core, tech: tech} = world
    alpha = security!(tech, "Alpha")

    for {where, second} <- [{"the same category", tech}, {"the one above it", core}] do
      batch = [entry(tech, alpha, "0.3"), entry(second, alpha, "0.2")]

      assert {where, set(world, batch), stored_targets(portfolio)} ==
               {where, {:error, {:duplicate_position, alpha.id}}, []}
    end
  end

  test "a security with a position's target gets no second under another category", world do
    %{portfolio: portfolio, core: core, tech: tech} = world
    alpha = security!(tech, "Alpha")
    assert {:ok, [_]} = set(world, [entry(tech, alpha, "0.3")])

    assert set(world, [entry(core, alpha, "0.2")]) ==
             {:error, {:duplicate_position, alpha.id}}

    assert stored_targets(portfolio) == [{tech.id, alpha.id, "0.3"}]

    assert {:ok, [_]} = set(world, [entry(tech, alpha, "0.4")])
    assert stored_targets(portfolio) == [{tech.id, alpha.id, "0.4"}]
  end

  # Acceptance criteria (ADR-0030, #481 slice 1):
  # - A category steers by the sum of its positions' targets, by its own
  #   without one.
  # - Where the two disagree both stay stored, the positions' sum steers and
  #   the conflict is shown.
  test "a category's effective target is its positions' sum, or its own weight", world do
    %{core: core} = world
    [alpha, beta] = for name <- ["Alpha", "Beta"], do: security!(core, name)
    positions = [entry(core, alpha, "0.3"), entry(core, beta, "0.2")]

    plans = [
      # the targets, own weight, positions' sum, what steers, a conflict
      {"none", [], nil},
      {"its own", [entry(core, "0.6")], {"0.6", nil, "0.6", false}},
      {"its positions'", positions, {nil, "0.5", "0.5", false}},
      {"both alike", [entry(core, "0.5") | positions], {"0.5", "0.5", "0.5", false}},
      {"both, apart", [entry(core, "0.6") | positions], {"0.6", "0.5", "0.5", true}}
    ]

    for {name, entries, effective} <- plans do
      portfolio = portfolio!(name)
      if entries != [], do: {:ok, _} = set(%{world | portfolio: portfolio}, entries)

      target = Targets.effective_target(portfolio.id, core.id)

      got =
        target &&
          {digits(target.explicit), digits(target.position_sum), digits(target.effective),
           target.conflict}

      assert {name, got} == {name, effective}
      assert {name, length(stored_targets(portfolio))} == {name, length(entries)}

      # The read of the whole plan lists the categories with positions only.
      listed = if target && target.position_sum, do: [target], else: []
      assert {name, Targets.effective_targets(portfolio.id)} == {name, listed}
    end
  end

  # User story:
  # As a local portfolio maintainer reclassifying securities (#481 fix round),
  # I want a position row whose security no longer sits under its stored
  # category to be flagged as stale,
  # so that the "never silently dropped" promise holds: the row keeps counting
  # where it was filed, and I see that re-filing it is my move.
  test "a position's target goes stale once its security leaves the category", world do
    %{portfolio: portfolio, tree: tree, core: core, tech: tech, satellite: satellite} = world
    [alpha, beta] = for name <- ["Alpha", "Beta"], do: security!(core, name)
    assert {:ok, [_, _]} = set(world, [entry(core, alpha, "0.3"), entry(core, beta, "0.2")])

    # Alpha's flag, Beta's, the category's, and the sum both still count in.
    read = fn ->
      [alpha, beta] = Targets.list_position_targets(portfolio.id)
      effective = Targets.effective_target(portfolio.id, core.id)
      {alpha.stale, beta.stale, effective.has_stale, digits(effective.position_sum)}
    end

    assert read.() == {false, false, false, "0.5"}

    assign!(alpha, satellite)
    assert read.() == {true, false, true, "0.5"}

    # Back below the category the row names.
    assign!(alpha, tech)
    assert read.() == {false, false, false, "0.5"}

    {:ok, _} = Classifications.unassign_security(owner(), beta.id, tree.id)
    assert read.() == {false, true, true, "0.5"}
  end

  # User story:
  # As a local portfolio maintainer who runs more than one coherent strategy,
  # I want each view to carry its own SOLL target plan per classification (or
  # none), with the portfolio-wide "Gesamt" plan as the default,
  # so that I can steer a stock view and a crypto view to 100% each on the same
  # classification without their targets colliding into a ~200% Σ (ADR-0020).
  #
  # Acceptance criteria:
  # - A write and a read without a view, or with `view: nil`, address the
  #   whole portfolio's plan; one with a view that view's, named by its id or
  #   its struct.
  test "each view has a plan of its own beside the whole portfolio's", world do
    %{portfolio: portfolio, core: core, satellite: satellite} = world
    [stocks, crypto, empty] = for name <- ["Stocks", "Crypto", "Empty"], do: view!(name, :all)

    assert {:ok, [_]} = set(world, [entry(core, "0.3")], view: stocks.id)
    assert {:ok, [_]} = set(world, [entry(satellite, "1")], view: crypto)
    assert stored_targets(portfolio) == []
    assert {:ok, [_]} = set(world, [entry(core, "0.6")])

    reads = [
      # the plan read, Core's target, Satellite's
      {"no view", [], "0.6", nil},
      {"view nil", [view: nil], "0.6", nil},
      {"a view by its id", [view: stocks.id], "0.3", nil},
      {"by its struct", [view: stocks], "0.3", nil},
      {"another view", [view: crypto.id], nil, "1"},
      {"a view without a plan", [view: empty.id], nil, nil}
    ]

    for {name, opts, of_core, of_satellite} <- reads do
      target = fn category ->
        found = Targets.get_target(portfolio.id, category.id, opts)
        found && digits(found.target_weight)
      end

      listed =
        for {category, weight} <- [{core, of_core}, {satellite, of_satellite}],
            weight,
            do: {category.id, nil, weight}

      assert {name, stored_targets(portfolio, opts), target.(core), target.(satellite)} ==
               {name, listed, of_core, of_satellite}
    end
  end

  # User story:
  # As a maintainer steering a cash quote per view,
  # I want the cash target to be the view's,
  # so that each view carries its own coherent cash steering (ADR-0020;
  # ADR-0027, note of 2026-12-05).
  #
  # Acceptance criteria:
  # - One is set, read and cleared for the whole portfolio or for one view;
  #   the other scope keeps its own.
  test "each view has a cash target of its own beside the whole portfolio's", world do
    %{portfolio: portfolio} = world
    view = view!("Stocks", :all)

    # The whole portfolio's cash target, the view's.
    read = fn ->
      {digits(Targets.get_cash_target(portfolio.id)),
       digits(Targets.get_cash_target(portfolio.id, view: view))}
    end

    for {step, weight, opts, both} <- [
          {"the whole portfolio's set", "0.05", [], {"0.05", nil}},
          {"the view's set", "0.1", [view: view.id], {"0.05", "0.1"}},
          {"the view's cleared", nil, [view: view], {"0.05", nil}},
          {"the view's set again", "0.2", [view: view], {"0.05", "0.2"}},
          {"the whole portfolio's cleared", nil, [], {nil, "0.2"}}
        ] do
      weight = weight && Decimal.new(weight)
      written = Targets.set_cash_target(owner(), portfolio.id, weight, opts)
      assert {step, written, read.()} == {step, :ok, both}
    end
  end

  # User story (Sprint 37 L1, R-136):
  # As a maintainer of the targets context,
  # I want the cash target's read and write to take a view and nothing else,
  # so that no caller can store or read a cash target on a plan version.
  #
  # Acceptance criteria:
  # - `plan:` and `classification_id:` are refused on both functions.
  test "the cash target is addressed by its view only", world do
    %{portfolio: portfolio, tree: tree, core: core} = world
    assert {:ok, [_]} = set(world, [entry(core, "0.6")])
    [plan] = Targets.list_plans(portfolio.id)

    for opts <- [[plan: plan.id], [classification_id: tree.id]] do
      assert_raise ArgumentError, fn ->
        Targets.set_cash_target(owner(), portfolio.id, Decimal.new("0.1"), opts)
      end

      assert_raise ArgumentError, fn -> Targets.get_cash_target(portfolio.id, opts) end
    end

    assert Targets.list_plans(portfolio.id) == [plan]
    assert {plan.cash_target_weight, Targets.get_cash_target(portfolio.id)} == {nil, nil}
  end

  # Acceptance criteria:
  # - A delete takes one row of the plan addressed: the whole portfolio's
  #   without a word, a view's by `view:`, a version's by `plan:`. The other
  #   row of the category and the other plans keep theirs.
  # - It answers how many rows it took: 1, and 0 for the same delete again.
  test "a delete takes one target of the plan it addresses", world do
    %{portfolio: portfolio, tree: tree, core: core} = world
    alpha = security!(core, "Alpha")
    view = view!("Stocks", :all)

    assert {:ok, [_, _]} = set(world, [entry(core, "0.6"), entry(core, alpha, "0.5")])
    [active] = Targets.list_plans(portfolio.id, classification_id: tree.id)
    {:ok, draft} = Targets.duplicate_plan(owner(), active, %{name: "Draft"})

    assert {:ok, [_, _]} =
             set(world, [entry(core, "0.4"), entry(core, alpha, "0.3")], view: view)

    # Core's own target and Alpha's: the whole portfolio's, the view's, the
    # draft's.
    read = fn ->
      for opts <- [[], [view: view], [plan: draft]] do
        own = Targets.get_target(portfolio.id, core.id, opts)
        position = Targets.get_position_target(portfolio.id, core.id, alpha.id, opts)
        {own && digits(own.target_weight), position && digits(position.target_weight)}
      end
    end

    own = &Targets.delete_target(owner(), portfolio.id, core.id, &1)
    position = &Targets.delete_position_target(owner(), portfolio.id, core.id, alpha.id, &1)

    assert read.() == [{"0.6", "0.5"}, {"0.4", "0.3"}, {"0.6", "0.5"}]

    for {what, delete, opts, rest} <- [
          {"the draft's own", own, [plan: draft.id],
           [{"0.6", "0.5"}, {"0.4", "0.3"}, {nil, "0.5"}]},
          {"the view's position", position, [view: view.id],
           [{"0.6", "0.5"}, {"0.4", nil}, {nil, "0.5"}]},
          {"the position", position, [], [{"0.6", nil}, {"0.4", nil}, {nil, "0.5"}]},
          {"the view's own", own, [view: view], [{"0.6", nil}, {nil, nil}, {nil, "0.5"}]},
          {"its own", own, [], [{nil, nil}, {nil, nil}, {nil, "0.5"}]},
          {"the draft's position", position, [plan: draft], [{nil, nil}, {nil, nil}, {nil, nil}]}
        ] do
      assert {what, delete.(opts), read.()} == {what, {:ok, 1}, rest}
      assert {what, delete.(opts), read.()} == {what, {:ok, 0}, rest}
    end
  end

  # User story:
  # As a local portfolio maintainer auditing my SOLL history (#481 fix round),
  # I want deleting a security to remove its position-target rows explicitly and
  # journaled, in every plan version,
  # so that the audit journal shows why a SOLL row vanished instead of a silent
  # FK cascade.
  test "a security's delete takes its targets out of every plan, journaled", world do
    %{portfolio: portfolio, tree: tree, core: core} = world
    [alpha, beta] = for name <- ["Alpha", "Beta"], do: security!(core, name)

    assert {:ok, [_, _]} = set(world, [entry(core, alpha, "0.3"), entry(core, beta, "0.2")])

    # The copy activated, the first plan is archived: Alpha has a row in each.
    [archived] = Targets.list_plans(portfolio.id, classification_id: tree.id)
    {:ok, active} = Targets.duplicate_plan(owner(), archived)
    {:ok, _} = Targets.activate_plan(owner(), active)

    rows = fn plan -> stored_targets(portfolio, plan: plan.id) end
    both = [{core.id, alpha.id, "0.3"}, {core.id, beta.id, "0.2"}]
    assert {rows.(archived), rows.(active)} == {both, both}
    mark = journal_mark()

    assert {:ok, _} = Catalog.delete_security(owner(), alpha)

    left = [{core.id, beta.id, "0.2"}]
    assert {rows.(archived), rows.(active)} == {left, left}

    deleted =
      for %{resource_type: "target"} = entry <- entries_since(mark),
          do: {entry.operation, entry.before["plan_id"], entry.before["security_id"]}

    assert Enum.sort(deleted) ==
             Enum.sort(for plan <- [archived, active], do: {:delete, plan.id, alpha.id})
  end
end
