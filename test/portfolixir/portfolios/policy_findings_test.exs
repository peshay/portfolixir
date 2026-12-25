defmodule Portfolixir.Portfolios.PolicyFindingsTest do
  # ADR-0049 §§2-5: the operator's rules evaluated over the figures the other
  # reads serve. The derived layer is off here; that an answer kept in it is
  # never an old one is policy_findings_memo_test.exs.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use Portfolixir.DataCase, async: true, group: :builtin_classifications

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      delivery!: 5,
      policy_rule!: 4,
      put_quote!: 3,
      put_quotes!: 2,
      put_targets!: 2,
      tree!: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.PolicyFindings
  alias Portfolixir.Portfolios.Risk
  alias Portfolixir.Portfolios.RiskMetrics
  alias Portfolixir.Portfolios.Targets

  # A young portfolio (five days of history, so every portfolio metric
  # refuses): 10 000 deposited, 1 000 in Alpha and 4 000 in Beta, 5 000 cash.
  # Risk basis (valued positions) 5 000 → Alpha 20 %, Beta 80 %, HHI 6 800.
  # Allocation basis (positions + deployable cash) 10 000 → cash 50 %.
  # Alpha is filed under Growth, Beta nowhere.
  defp findings_world! do
    world = base_world(name: "Findings")
    alpha = create_security!(name: "Alpha Timber AB", ticker: "ALP")
    beta = create_security!(name: "Beta Solar SE", ticker: "BET")

    deposit!(world, "10000", day(-5))

    for {security, quantity} <- [{alpha, "10"}, {beta, "40"}] do
      buy!(world, security, quantity: quantity, price: "100", date: day(-5))
      put_quote!(security, day(-5), "100")
    end

    tree = tree!("Strategy")
    growth = category!(tree, "Growth")
    assign!(alpha, growth)

    %{world: world, alpha: alpha, beta: beta, tree: tree, growth: growth}
  end

  setup do
    findings_world!()
  end

  defp rule!(world, subject, measure, line, opts \\ []) do
    version = Map.merge(%{measure: measure, severity: "hard"}, Map.merge(subject, line))
    policy_rule!(world, "A line of the operator", version, opts)
  end

  defp security(%{id: id}), do: %{subject_type: "security", security_id: id}
  defp view(%{id: id}), do: %{subject_type: "view", subject_view_id: id}

  defp category(%{id: id, classification_id: tree_id}),
    do: %{subject_type: "category", classification_id: tree_id, category_id: id}

  defp at_most(threshold), do: %{kind: "cap", threshold: threshold}
  defp at_least(threshold), do: %{kind: "floor", threshold: threshold}
  defp near_target, do: %{kind: "band", lower: "-3", upper: "3"}

  defp findings(world, opts \\ []), do: PolicyFindings.for_portfolio(world.portfolio.id, opts)
  defp finding(result, rule), do: Enum.find(result.findings, &(&1.rule_id == rule.id))

  # User story (FR-43, ADR-0049 §2, §5):
  # As the operator's agent on a scheduled run,
  # I want one read that tells me which of the operator's rules hold,
  # so that "am I inside my limits?" is answered from the figures the
  # instance already serves and not from my own arithmetic.
  #
  # Acceptance criteria:
  # - Each measure is the figure an existing read already produces, on the
  #   rule's scale: the risk lens's merged single-name weight and HHI, the
  #   allocation's category and cash weight (fractions × 100).
  # - A cap strictly above, a floor strictly below, is breached; on the line
  #   is ok.
  # - Each finding carries its computation basis naming the source read.
  # - status= narrows the findings; the summary still counts them all.
  test "evaluates weight, cash and HHI rules over the figures the reads serve",
       %{world: world, alpha: alpha, tree: tree, growth: growth} do
    single = rule!(world, security(alpha), "weight", at_most("10"))
    cash = rule!(world, %{subject_type: "cash"}, "weight", at_least("60"))
    hhi = rule!(world, %{subject_type: "basis"}, "hhi", at_most("7000"))
    growth_weight = rule!(world, category(growth), "weight", at_most("10"))

    result = findings(world)

    risk = Risk.for_portfolio(world.portfolio.id, top_n: 10)
    alpha_weight = Enum.find(risk.top_holdings, &(&1.security_id == alpha.id)).weight
    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id)
    row = Enum.find(allocation.categories, &(&1.category_id == growth.id))

    rows = [
      {"single name", single, :breached, "20", "10", alpha_weight, "risk lens"},
      {"cash", cash, :breached, "50", "-10", nil, "allocation breakdown"},
      {"HHI", hhi, :ok, "6800", "-200", risk.hhi.value, "risk lens"},
      {"category", growth_weight, :ok, "10", "0", Decimal.mult(row.actual_weight, 100),
       "allocation breakdown"}
    ]

    for {name, rule, state, value, distance, served, source} <- rows do
      finding = finding(result, rule)

      assert {name, finding.state, digits(finding.value), digits(finding.distance)} ==
               {name, state, value, distance}

      assert served == nil or digits(served) == value, name
      assert finding.computation_basis.source =~ source, name
    end

    counts = %{breached: 2, undetermined: 0, ok: 2}
    assert result.summary == counts

    narrowed = findings(world, status: [:breached])
    assert Enum.map(narrowed.findings, & &1.rule_id) |> Enum.sort() == [single.id, cash.id]
    assert narrowed.summary == counts
  end

  # User story (ADR-0049 §3 — the invariant the record exists for):
  # As the operator,
  # I want a rule whose figure cannot be read to say so,
  # so that a rule set never reads green because its inputs were missing.
  #
  # Acceptance criteria:
  # - A rule over a refused portfolio metric is `undetermined` with reason
  #   `insufficient_data`, and carries ADR-0047's `required` and the
  #   observations it had.
  # - A drift rule whose context has no active plan is `undetermined`
  #   (`no_active_plan`); one whose plan has no target for the subject, a
  #   security or a category, is `undetermined` (`no_target`).
  # - Undetermined findings are in the default read, never filtered out and
  #   never counted as ok.
  test "a refused metric, a missing plan and a missing target are undetermined, never ok",
       %{world: world, alpha: alpha, beta: beta, tree: tree, growth: growth} do
    basis = %{subject_type: "basis", window: "90d"}
    beta_target = Map.put(security(beta), :classification_id, tree.id)

    vol = rule!(world, basis, "volatility", at_most("15"))
    drift = rule!(world, category(growth), "drift", near_target())
    beta_drift = rule!(world, beta_target, "drift", near_target())
    income_drift = rule!(world, category(category!(tree, "Income")), "drift", near_target())

    result = findings(world)

    assert %{state: :undetermined, reason: :insufficient_data, required: 20, observations: n} =
             finding(result, vol)

    assert n < 20

    for rule <- [drift, beta_drift, income_drift],
        do: assert(%{state: :undetermined, reason: :no_active_plan} = finding(result, rule))

    assert result.summary == %{breached: 0, undetermined: 4, ok: 0}

    # A plan now exists, with a target for Alpha's position only. The
    # category's effective target rolls up from it (ADR-0030).
    put_targets!(world, [{growth, alpha, "0.1"}])
    result = findings(world)
    assert %{state: :breached} = finding(result, drift)
    assert %{state: :undetermined, reason: :no_target} = finding(result, beta_drift)
    assert %{state: :undetermined, reason: :no_target} = finding(result, income_drift)

    # The pass list never carries an undetermined finding: `status=ok` is how
    # an agent asks "what passes", and undetermined is never a pass (§4).
    assert findings(world, status: [:ok]).findings == []
  end

  # User story (ADR-0049 §2, §4):
  # As the operator whose portfolio holds nothing yet, or nothing any more,
  # I want a rule over it to say that there was nothing to measure,
  # so that no limit reads as kept where no share of anything exists.
  #
  # Acceptance criteria:
  # - Over a portfolio without a booking every weight, the HHI and a drift are
  #   `undetermined` with reason `empty_basis`, none 0 % and `ok`; the summary
  #   counts no `ok`.
  test "over an empty portfolio every share is undetermined",
       %{alpha: alpha, tree: tree, growth: growth} do
    empty = base_world(name: "Empty")
    alpha_target = Map.put(security(alpha), :classification_id, tree.id)

    rows = [
      {"a security's weight", security(alpha), "weight", at_most("10")},
      {"a category's weight", category(growth), "weight", at_most("10")},
      {"the cash weight", %{subject_type: "cash"}, "weight", at_least("5")},
      {"a view's weight", view(view!("Everything", :all)), "weight", at_most("50")},
      {"the HHI", %{subject_type: "basis"}, "hhi", at_most("2000")},
      {"a category's drift", category(growth), "drift", near_target()},
      {"a security's drift", alpha_target, "drift", near_target()}
    ]

    rules =
      for {name, subject, measure, line} <- rows,
          do: {name, rule!(empty, subject, measure, line)}

    result = findings(empty)

    for {name, rule} <- rules do
      finding = finding(result, rule)

      assert {name, finding.state, finding[:reason], finding.value} ==
               {name, :undetermined, :empty_basis, nil}
    end

    assert result.summary == %{breached: 0, undetermined: length(rows), ok: 0}
  end

  # User story (ADR-0049 §2; ADR-0047):
  # As the operator with a limit on how far my portfolio may swing,
  # I want the rule to compare the figure the risk read shows, in percent,
  # so that a portfolio at 95 % volatility is not taken for one at 0.95 %.
  #
  # Acceptance criteria:
  # - A security closing at 100 and 110 in turn on 40 days, held alone: its
  #   30-day volatility is above a cap of 15, its 30-day drawdown, from 110 to
  #   100, below a floor of -5; both are breached.
  # - Each value is the risk read's ratio × 100, the drawdown negative.
  test "a volatility and a drawdown rule compare the risk read's figure in percent" do
    world = base_world(name: "Swinging")
    swinging = create_security!(name: "Swing Pendulum SA", ticker: "SWP")
    deposit!(world, "1000", day(-40))
    buy!(world, swinging, quantity: "10", price: "100", date: day(-40))

    put_quotes!(
      swinging,
      for(offset <- -40..0, do: {day(offset), if(rem(offset, 2) == 0, do: "100", else: "110")})
    )

    basis = %{subject_type: "basis", window: "30d"}
    volatility = rule!(world, basis, "volatility", at_most("15"))
    drawdown = rule!(world, basis, "max_drawdown", at_least("-5"))

    result = findings(world)
    metrics = RiskMetrics.for_portfolio(world.portfolio.id, [], as_of: day(0))

    for {name, rule, served} <- [
          {"volatility", volatility, metrics.volatility["30d"].value},
          {"drawdown", drawdown, metrics.max_drawdown["30d"].value}
        ] do
      finding = finding(result, rule)

      assert {name, finding.state, digits(finding.value)} ==
               {name, :breached, digits(Decimal.mult(served, 100))}
    end

    # 100 / 110 − 1, at the metric's scale 6.
    assert digits(finding(result, drawdown).value) == "-9.0909"
  end

  # User story (ADR-0049 §2; ADR-0040, amendment of 2026-12-05, points 1 and
  # 5):
  # As the operator's agent reading a drift rule,
  # I want the finding measured as the allocation read measures the row,
  # whatever the shape of the plan, and its basis to say how,
  # so that the rule and the allocation never name two drifts for one row.
  #
  # Acceptance criteria:
  # - A drift is the allocation's drift of the context's active plan, in
  #   percentage points (drift_weight × 100), for a category and for a
  #   security carrying a position target.
  # - A category left blank over its children is measured against their sum,
  #   and is not `undetermined` over a plan that names it.
  # - Under a plan short of 100 % a target fills what the cash target leaves:
  #   target × (1 − cash target) / (sum − cash target). On the currency tree,
  #   where cash is distributed into the categories, the cash target is no
  #   part of the sum.
  # - The basis then names that formula, the allocation read's
  #   drift_target_weight, and the two shapes it does not hold for as
  #   written.
  describe "a drift is the allocation read's" do
    test "under a plan short of 100 %, with and without a cash target",
         %{world: world, growth: growth} do
      # Growth holds 10 % and is the only category of the plan.
      rule = rule!(world, category(growth), "drift", near_target())

      for {weight, cash, target, drift} <- [
            # 0.3 × 1 / 0.3
            {"0.3", nil, "1", "-90"},
            # 0.25 × (1 − 0.5) / 0.25
            {"0.25", "0.5", "0.5", "-40"}
          ] do
        put_targets!(world, [{growth, weight}])
        put_cash_target!(world, cash)

        assert_drift(world, rule, growth, &category_row(&1, growth), %{
          basis: "allocated_portion",
          target: target,
          drift: drift
        })
      end
    end

    test "for a category left blank over its children",
         %{world: world, beta: beta, tree: tree, growth: growth} do
      sub = category!(tree, "Growth sub", parent_id: growth.id)
      assign!(beta, sub)
      put_targets!(world, [{sub, "0.4"}, {category!(tree, "Rest"), "0.6"}])
      rule = rule!(world, category(growth), "drift", near_target())

      # Alpha 10 % and Beta 40 % sit under Growth, against its child's 40 %.
      assert_drift(world, rule, growth, &category_row(&1, growth), %{
        basis: "full_plan",
        target: "0.4",
        drift: "10"
      })
    end

    test "on the currency tree, where cash is in the categories", %{world: world} do
      Classifications.ensure_builtins()
      currency = Classifications.get_classification_by_key("currency")
      eur = Enum.find(Classifications.list_categories(currency.id), &(&1.key == "EUR"))
      put_targets!(world, [{eur, "0.6"}])
      put_cash_target!(world, "0.05")
      rule = rule!(world, category(eur), "drift", near_target())

      # Everything is EUR, cash included, and 0.6 / 0.6 = 1. With the cash
      # target in the formula, 0.6 × 0.95 / 0.55, it would drift by −3.6 pp.
      assert_drift(world, rule, eur, &category_row(&1, eur), %{
        basis: "allocated_portion",
        target: "1",
        drift: "0"
      })
    end

    test "for a position with a target of its own",
         %{world: world, alpha: alpha, beta: beta, growth: growth} do
      assign!(beta, growth)
      put_targets!(world, [{growth, alpha, "0.1"}, {growth, beta, "0.3"}])
      subject = Map.put(security(alpha), :classification_id, growth.classification_id)
      rule = rule!(world, subject, "drift", near_target())

      position = fn allocation ->
        growth_row = category_row(allocation, growth)
        Enum.find(growth_row.positions, &(&1.security_id == alpha.id))
      end

      # Alpha's 0.1 of the plan's 0.4 counts as 0.25, and it holds 10 %.
      assert_drift(world, rule, growth, position, %{
        basis: "allocated_portion",
        target: "0.25",
        drift: "-15"
      })
    end
  end

  defp put_cash_target!(world, weight) do
    weight = weight && Decimal.new(weight)
    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, weight)
  end

  defp category_row(allocation, %{id: id}),
    do: Enum.find(allocation.categories, &(&1.category_id == id))

  # `rule`'s finding is the drift of the row `row` finds in the allocation read
  # of the tree of `category`, and both are the expected one.
  defp assert_drift(world, rule, category, row, expected) do
    %{basis: basis, target: target, drift: drift} = expected
    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, category.classification_id)
    row = row.(allocation)
    finding = world |> findings() |> finding(rule)

    assert {digits(row.drift_target_weight), digits(Decimal.mult(row.drift_weight, 100))} ==
             {target, drift}

    assert {digits(finding.value), finding.state} ==
             {drift, if(drift == "0", do: :ok, else: :breached)}

    assert {allocation.drift_basis, finding.computation_basis.drift_basis} == {basis, basis}
    assert_states_formula(finding.computation_basis)
  end

  defp assert_states_formula(%{drift_basis: "full_plan", source: source}),
    do: refute(source =~ "renormalised")

  defp assert_states_formula(%{source: source}) do
    for part <- [
          "renormalised",
          "target × (1 − cash target) / (Σ targets − cash target)",
          "drift_target_weight",
          "the cash target counts as 0 where cash is distributed into the categories, " <>
            "as on the currency tree",
          "a position target on an unassigned security is compared as stored"
        ],
        do: assert(source =~ part)
  end

  # Acceptance criteria (ADR-0049 §4):
  # - A position that is held but cannot be valued — a USD quote with no
  #   stored USD rate — has no weight to read. Its cap is `undetermined` with
  #   reason `unvalued`, never a 0 % that passes.
  # - The same for a category whose members are all held but unvalued.
  # - A security that is simply not held still weighs 0 % (a reading).
  test "a held position that cannot be valued is undetermined, never 0 %",
       %{world: world, tree: tree, beta: beta} do
    gamma = create_security!(name: "Gamma Unrated", ticker: "GAM", currency: "USD")
    buy!(world, gamma, quantity: "50", price: "100", date: day(-2))
    put_quote!(gamma, day(-2), "100")
    foreign = category!(tree, "Foreign")
    assign!(gamma, foreign)
    unheld = create_security!(name: "Delta Watchlist", ticker: "DLT")

    [gamma_cap, foreign_cap, unheld_cap, _beta_cap] =
      for subject <- [security(gamma), category(foreign), security(unheld), security(beta)],
          do: rule!(world, subject, "weight", at_most("10"))

    result = findings(world)
    assert %{state: :undetermined, reason: :unvalued, value: nil} = finding(result, gamma_cap)
    assert %{state: :undetermined, reason: :unvalued, value: nil} = finding(result, foreign_cap)
    assert %{state: :ok, value: value} = finding(result, unheld_cap)
    assert_decimal(value, "0")
  end

  # Acceptance criteria (ADR-0049 §2):
  # - A category without a target that an oversold holding takes below zero
  #   weighs what the allocation's row says, a negative weight, and not the
  #   0 % of a category that holds nothing.
  test "a category below zero weighs its negative share, not 0 %", %{world: world, tree: tree} do
    satellites = category!(tree, "Satellites")
    doomed = create_security!(name: "Doomed Co.", ticker: "DOOM")
    assign!(doomed, satellites)
    delivery!(world, "outbound_delivery", doomed, "20", day(-2))
    put_quote!(doomed, day(-2), "100")

    rule = rule!(world, category(satellites), "weight", at_least("0"))

    # −2 000 of 10 000 − 2 000.
    assert %{state: :breached, value: value} = world |> findings() |> finding(rule)
    assert_decimal(value, "-25")
  end

  # Acceptance criteria (ADR-0049 §1, §2 — the bucket scope):
  # - A view subject's weight is its steerable basis over the context's.
  # - A rule in a view context is evaluated only in that context.
  test "a view subject is weighed against the context; a view context only in itself",
       %{world: world} do
    everything = view!("Alles hier", :all)
    whole = rule!(world, view(everything), "weight", at_most("50"))

    scoped =
      rule!(world, %{subject_type: "basis"}, "hhi", at_most("10000"), view_id: everything.id)

    result = findings(world)
    assert %{state: :breached, value: value} = finding(result, whole)
    assert_decimal(value, "100")
    refute finding(result, scoped)

    in_view = findings(world, view: everything.id)
    assert %{state: :ok} = finding(in_view, scoped)
    refute finding(in_view, whole)
  end

  # Acceptance criteria (ADR-0049 §2):
  # - In a view context a view subject is weighed within the context — the
  #   part of the subject that lies inside it, over the context's basis — so
  #   the weight stays on its 0–100 scale. A subject disjoint from the
  #   context weighs 0; one that covers it weighs 100.
  test "a view subject inside a view context is weighed within the context",
       %{world: world, alpha: alpha, beta: beta} do
    [a, b] = for name <- ["A", "B"], do: bucket!(name)

    for {security, bucket} <- [{alpha, a}, {beta, b}] do
      :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, security, [bucket.id])
    end

    only_a = view!("Only A", [a])

    [disjoint, covering] =
      for subject <- [view!("Only B", [b]), view!("Both", [a, b])],
          do: rule!(world, view(subject), "weight", at_most("50"), view_id: only_a.id)

    result = findings(world, view: only_a.id)
    assert %{state: :ok, value: none} = finding(result, disjoint)
    assert_decimal(none, "0")
    assert %{state: :breached, value: all} = finding(result, covering)
    assert_decimal(all, "100")
  end
end
