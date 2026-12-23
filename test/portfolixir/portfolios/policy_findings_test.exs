defmodule Portfolixir.Portfolios.PolicyFindingsTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.PolicyFindings
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.Risk
  alias Portfolixir.Portfolios.Targets

  defp today, do: Portfolixir.Clock.today()
  defp d(value), do: Decimal.new(value)

  # A young portfolio (five days of history, so every portfolio metric
  # refuses): 10 000 deposited, 1 000 in Alpha and 4 000 in Beta, 5 000 cash.
  # Risk basis (valued positions) 5 000 → Alpha 20 %, Beta 80 %, HHI 6 800.
  # Allocation basis (positions + deployable cash) 10 000 → cash 50 %.
  setup do
    world = base_world(name: "Findings")
    alpha = create_security!(name: "Alpha Timber AB", ticker: "ALP")
    beta = create_security!(name: "Beta Solar SE", ticker: "BET")
    start = Date.add(today(), -5)

    deposit!(world, "10000", start)
    buy!(world, alpha, quantity: "10", price: "100", date: start)
    buy!(world, beta, quantity: "40", price: "100", date: start)
    put_quote!(alpha, start, "100")
    put_quote!(beta, start, "100")

    {:ok, tree} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    {:ok, growth} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Growth"
      })

    {:ok, _} = Classifications.assign_security(Actor.owner_ui(), alpha.id, tree.id, growth.id)

    %{world: world, alpha: alpha, beta: beta, tree: tree, growth: growth}
  end

  defp rule!(world, name, version, opts \\ []) do
    {:ok, rule} =
      PolicyRules.create_rule(
        Actor.owner_ui(),
        %{
          portfolio_id: world.portfolio.id,
          view_id: Keyword.get(opts, :view_id),
          name: name,
          version: version
        },
        today: Keyword.get(opts, :today, today())
      )

    rule
  end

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
  test "evaluates weight, cash and HHI rules over the figures the reads serve",
       %{world: world, alpha: alpha, tree: tree, growth: growth} do
    single =
      rule!(world, "Single name at most 10 %", %{
        subject_type: "security",
        security_id: alpha.id,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "hard"
      })

    cash =
      rule!(world, "Cash floor", %{
        subject_type: "cash",
        measure: "weight",
        kind: "floor",
        threshold: "60",
        severity: "warn"
      })

    hhi =
      rule!(world, "HHI", %{
        subject_type: "basis",
        measure: "hhi",
        kind: "cap",
        threshold: "7000",
        severity: "warn"
      })

    growth_weight =
      rule!(world, "Growth at most 10 %", %{
        subject_type: "category",
        classification_id: tree.id,
        category_id: growth.id,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "warn"
      })

    result = PolicyFindings.for_portfolio(world.portfolio.id)

    risk = Risk.for_portfolio(world.portfolio.id, top_n: 10)
    alpha_weight = Enum.find(risk.top_holdings, &(&1.security_id == alpha.id)).weight

    assert %{state: :breached, value: value, distance: distance} = finding(result, single)
    assert Decimal.equal?(value, alpha_weight)
    assert Decimal.equal?(value, d("20"))
    assert Decimal.equal?(distance, d("10"))
    assert finding(result, single).computation_basis.source =~ "risk"

    assert %{state: :breached, value: cash_value} = finding(result, cash)
    assert Decimal.equal?(cash_value, d("50"))

    assert %{state: :ok, value: hhi_value} = finding(result, hhi)
    assert Decimal.equal?(hhi_value, risk.hhi.value)

    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id)
    row = Enum.find(allocation.categories, &(&1.category_id == growth.id))

    assert %{state: :ok, value: growth_value} = finding(result, growth_weight)
    assert Decimal.equal?(growth_value, Decimal.mult(row.actual_weight, 100))

    assert result.summary == %{breached: 2, undetermined: 0, ok: 2}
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
  #   (`no_active_plan`); one whose plan has no target for the subject is
  #   `undetermined` (`no_target`).
  # - Undetermined findings are in the default read, never filtered out and
  #   never counted as ok.
  test "a refused metric, a missing plan and a missing target are undetermined, never ok",
       %{world: world, alpha: alpha, beta: beta, tree: tree, growth: growth} do
    vol =
      rule!(world, "Volatility under 15 %", %{
        subject_type: "basis",
        measure: "volatility",
        window: "90d",
        kind: "cap",
        threshold: "15",
        severity: "warn"
      })

    drift =
      rule!(world, "Growth in band", %{
        subject_type: "category",
        classification_id: tree.id,
        category_id: growth.id,
        measure: "drift",
        kind: "band",
        lower: "-3",
        upper: "3",
        severity: "warn"
      })

    beta_drift =
      rule!(world, "Beta near target", %{
        subject_type: "security",
        security_id: beta.id,
        classification_id: tree.id,
        measure: "drift",
        kind: "band",
        lower: "-3",
        upper: "3",
        severity: "warn"
      })

    result = PolicyFindings.for_portfolio(world.portfolio.id)

    assert %{state: :undetermined, reason: :insufficient_data, required: 20, observations: n} =
             finding(result, vol)

    assert n < 20
    assert %{state: :undetermined, reason: :no_active_plan} = finding(result, drift)
    assert %{state: :undetermined, reason: :no_active_plan} = finding(result, beta_drift)
    assert result.summary.undetermined == 3
    assert result.summary.ok == 0

    # A plan now exists — but it carries a target for Alpha's position only.
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => growth.id, "security_id" => alpha.id, "target_weight" => "0.1"}
      ])

    result = PolicyFindings.for_portfolio(world.portfolio.id)

    # The category's effective target rolls up from its position (ADR-0030).
    assert %{state: state} = finding(result, drift)
    assert state in [:ok, :breached]
    assert %{state: :undetermined, reason: :no_target} = finding(result, beta_drift)

    # The pass list never carries an undetermined finding: `status=ok` is how
    # an agent asks "what passes", and undetermined is never a pass (§4).
    passing = PolicyFindings.for_portfolio(world.portfolio.id, status: [:ok])
    assert Enum.all?(passing.findings, &(&1.state == :ok))
    refute finding(passing, beta_drift)
    refute finding(passing, vol)
  end

  # User story (Sprint 37 A1; #1484, finding R-003; ADR-0040, amendment of
  # 2026-12-05, point 1):
  # As the operator who steers a parent category by its children,
  # I want a drift rule on that parent measured against the children's sum,
  # so that the rule is evaluated by the target the plan gives the parent
  # and is not `undetermined` over a plan that names it.
  #
  # Acceptance criteria:
  # - Growth is left blank over a child of 40 %, beside a root of 60 %: the
  #   plan sums to 100 %, Growth's target is 40 % from its children, and a
  #   drift rule on Growth reads its actual weight minus that, the figure
  #   the allocation read serves (50 % held − 40 % = +10 pp).
  test "a drift rule on a blank parent is measured against its children's sum",
       %{world: world, beta: beta, tree: tree, growth: growth} do
    {:ok, sub} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Growth sub",
        parent_id: growth.id
      })

    {:ok, rest} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Rest"
      })

    {:ok, _} = Classifications.assign_security(Actor.owner_ui(), beta.id, tree.id, sub.id)

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => sub.id, "target_weight" => "0.4"},
        %{"category_id" => rest.id, "target_weight" => "0.6"}
      ])

    drift =
      rule!(world, "Growth in band", %{
        subject_type: "category",
        classification_id: tree.id,
        category_id: growth.id,
        measure: "drift",
        kind: "band",
        lower: "-3",
        upper: "3",
        severity: "warn"
      })

    result = PolicyFindings.for_portfolio(world.portfolio.id)

    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id)
    row = Enum.find(allocation.categories, &(&1.category_id == growth.id))
    assert row.target_source == :children
    assert Decimal.equal?(allocation.top_level_target_sum, d("1"))

    # Alpha 1 000 and Beta 4 000 of 10 000 sit under Growth: 50 % against 40 %.
    assert %{state: :breached, value: value} = finding(result, drift)
    assert Decimal.equal?(value, d("10"))
    assert Decimal.equal?(value, Decimal.mult(row.drift_weight, 100))
  end

  # Acceptance criteria (ADR-0049 §4, found by the closing act's correctness
  # hunter):
  # - A position that is held but cannot be valued — a USD quote with no
  #   stored USD rate — has no weight to read. Its cap is `undetermined` with
  #   reason `unvalued`, never a 0 % that passes.
  # - The same for a category whose members are all held but unvalued.
  # - A security that is simply not held still weighs 0 % (a reading).
  test "a held position that cannot be valued is undetermined, never 0 %",
       %{world: world, tree: tree, beta: beta} do
    gamma = create_security!(name: "Gamma Unrated", ticker: "GAM", currency: "USD")
    buy!(world, gamma, quantity: "50", price: "100", date: Date.add(today(), -2))
    put_quote!(gamma, Date.add(today(), -2), "100")

    {:ok, foreign} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Foreign"
      })

    {:ok, _} = Classifications.assign_security(Actor.owner_ui(), gamma.id, tree.id, foreign.id)
    unheld = create_security!(name: "Delta Watchlist", ticker: "DLT")

    cap = fn name, subject ->
      rule!(
        world,
        name,
        Map.merge(%{measure: "weight", kind: "cap", threshold: "10", severity: "hard"}, subject)
      )
    end

    gamma_cap = cap.("Gamma at most 10 %", %{subject_type: "security", security_id: gamma.id})

    foreign_cap =
      cap.("Foreign at most 10 %", %{
        subject_type: "category",
        classification_id: tree.id,
        category_id: foreign.id
      })

    unheld_cap = cap.("Delta at most 10 %", %{subject_type: "security", security_id: unheld.id})
    _beta_cap = cap.("Beta at most 10 %", %{subject_type: "security", security_id: beta.id})

    result = PolicyFindings.for_portfolio(world.portfolio.id)

    assert %{state: :undetermined, reason: :unvalued, value: nil} = finding(result, gamma_cap)
    assert %{state: :undetermined, reason: :unvalued, value: nil} = finding(result, foreign_cap)
    assert %{state: :ok, value: value} = finding(result, unheld_cap)
    assert Decimal.equal?(value, d("0"))
  end

  # Acceptance criteria (ADR-0049 §2):
  # - A category without a target that an oversold holding takes below zero
  #   weighs what the allocation's row says, a negative weight, and not the
  #   0 % of a category that holds nothing.
  test "a category below zero weighs its negative share, not 0 %",
       %{world: world, tree: tree} do
    {:ok, satellites} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Satellites"
      })

    doomed = create_security!(name: "Doomed Co.", ticker: "DOOM")

    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), doomed.id, tree.id, satellites.id)

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        securities_account_id: world.depot.id,
        security_id: doomed.id,
        type: "outbound_delivery",
        date: Date.add(today(), -2),
        quantity: "20",
        currency_code: "EUR"
      })

    put_quote!(doomed, Date.add(today(), -2), "100")

    floor =
      rule!(world, "Satellites at least 0 %", %{
        subject_type: "category",
        classification_id: tree.id,
        category_id: satellites.id,
        measure: "weight",
        kind: "floor",
        threshold: "0",
        severity: "warn"
      })

    # −2 000 of 10 000 − 2 000.
    assert %{state: :breached, value: value} =
             world.portfolio.id |> PolicyFindings.for_portfolio() |> finding(floor)

    assert Decimal.equal?(value, d("-25"))
  end

  # Acceptance criteria (ADR-0049 §2):
  # - A drift rule reads the allocation's drift of the context's active
  #   plan, in percentage points (drift_weight × 100), for a category and for
  #   a security carrying a position target.
  test "reads drift off the active plan, in percentage points",
       %{world: world, alpha: alpha, tree: tree, growth: growth} do
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => growth.id, "target_weight" => "0.3"}
      ])

    drift =
      rule!(world, "Growth in band", %{
        subject_type: "category",
        classification_id: tree.id,
        category_id: growth.id,
        measure: "drift",
        kind: "band",
        lower: "-3",
        upper: "3",
        severity: "warn"
      })

    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id)
    row = Enum.find(allocation.categories, &(&1.category_id == growth.id))

    assert %{state: :breached, value: value, computation_basis: basis} =
             world.portfolio.id |> PolicyFindings.for_portfolio() |> finding(drift)

    assert Decimal.equal?(value, Decimal.mult(row.drift_weight, 100))

    # The plan covers 30 % of the portfolio: the allocation renormalises its
    # targets over the allocated portion, and the finding says so rather than
    # implying a plain actual − target (closing act, correctness hunter).
    assert allocation.drift_basis == "allocated_portion"
    assert basis.drift_basis == "allocated_portion"
    assert basis.source =~ "renormalised"

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => growth.id, "security_id" => alpha.id, "target_weight" => "0.1"}
      ])

    position =
      rule!(world, "Alpha near its target", %{
        subject_type: "security",
        security_id: alpha.id,
        classification_id: tree.id,
        measure: "drift",
        kind: "cap",
        threshold: "50",
        severity: "warn"
      })

    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, tree.id)

    entry =
      allocation.categories
      |> Enum.flat_map(& &1.positions)
      |> Enum.find(&(&1.security_id == alpha.id))

    assert %{state: :ok, value: position_value} =
             world.portfolio.id |> PolicyFindings.for_portfolio() |> finding(position)

    assert Decimal.equal?(position_value, Decimal.mult(entry.drift_weight, 100))
  end

  # User story (S37 A2, #1484; ADR-0040, amendment of 2026-12-05, point 5):
  # As the operator's agent reading a drift rule under a plan that is short
  # of 100 % and carries a cash target,
  # I want the finding measured as the allocation read measures the row,
  # and its basis to say how,
  # so that the rule and the allocation never name two drifts for one row.
  #
  # Acceptance criteria:
  # - The category's target fills what the cash target leaves: target ×
  #   (1 − cash target) / (sum − cash target), exact.
  # - The finding's computation basis names the cash target's part and the
  #   allocation read's drift_target_weight.
  test "a drift under a short plan with a cash target is measured beside the cash target",
       %{world: world, tree: tree, growth: growth} do
    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => growth.id, "target_weight" => "0.25"}
      ])

    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, d("0.5"))

    drift =
      rule!(world, "Growth in band", %{
        subject_type: "category",
        classification_id: tree.id,
        category_id: growth.id,
        measure: "drift",
        kind: "band",
        lower: "-3",
        upper: "3",
        severity: "warn"
      })

    assert %{state: :breached, value: value, computation_basis: basis} =
             world.portfolio.id |> PolicyFindings.for_portfolio() |> finding(drift)

    # Growth holds 10 % of the basis. The plan sums to 0.75, so its 0.25
    # counts as 0.25 × (1 − 0.5) / 0.25 = 0.5, and the drift is −40 pp. It
    # read 0.1 − 0.25 / 0.75, −23.3 pp, while the cash target was part of
    # the division.
    assert Decimal.equal?(value, d("-40"))

    assert basis.drift_basis == "allocated_portion"
    assert basis.source =~ "renormalised"
    assert basis.source =~ "(1 − cash target)"
    assert basis.source =~ "drift_target_weight"
  end

  # Closing act, A (F3): the stated formula has two exceptions, and a basis
  # that leaves them out does not reproduce the drift it stands beside.
  #
  # Acceptance criteria:
  # - On the currency tree, where cash is distributed into the categories,
  #   the cash target is no part of the sum: a drift there is measured
  #   against target / sum, and the basis says the cash target counts as 0.
  # - The basis also says a position target on an unassigned security is
  #   compared as stored.
  test "a drift's basis names the two shapes the formula does not hold for as written",
       %{world: world} do
    Classifications.ensure_builtins()
    currency = Classifications.get_classification_by_key("currency")
    eur = Enum.find(Classifications.list_categories(currency.id), &(&1.key == "EUR"))

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, currency.id, [
        %{"category_id" => eur.id, "target_weight" => "0.6"}
      ])

    :ok = Targets.set_cash_target(Actor.owner_ui(), world.portfolio.id, d("0.05"))

    drift =
      rule!(world, "EUR in band", %{
        subject_type: "category",
        classification_id: currency.id,
        category_id: eur.id,
        measure: "drift",
        kind: "band",
        lower: "-3",
        upper: "3",
        severity: "warn"
      })

    {:ok, allocation} = Allocation.for_portfolio(world.portfolio.id, currency.id)
    row = Enum.find(allocation.categories, &(&1.category_id == eur.id))

    # Everything is EUR, cash included: the sum is 0.6 without the cash
    # target, so 0.6 counts as 0.6 / 0.6 = 1 and the drift is 0. The formula
    # with the cash target, 0.6 × 0.95 / 0.55, would give −3.6 pp.
    assert allocation.cash.distributed
    assert Decimal.equal?(allocation.top_level_target_sum, d("0.6"))
    assert Decimal.equal?(row.drift_target_weight, d("1"))

    assert %{state: :ok, value: value, computation_basis: basis} =
             world.portfolio.id |> PolicyFindings.for_portfolio() |> finding(drift)

    assert Decimal.equal?(value, d("0"))
    assert basis.drift_basis == "allocated_portion"
    assert basis.source =~ "(1 − cash target)"

    assert basis.source =~
             "the cash target counts as 0 where cash is distributed into the categories, " <>
               "as on the currency tree"

    assert basis.source =~ "a position target on an unassigned security is compared as stored"
  end

  # Acceptance criteria (ADR-0049 §1, §2 — the bucket scope):
  # - A view subject's weight is its steerable basis over the context's.
  # - A rule in a view context is evaluated only in that context.
  test "a view subject is weighed against the context; a view context only in itself",
       %{world: world} do
    {:ok, everything} = Buckets.create_view(Actor.owner_ui(), %{name: "Alles hier"})

    whole =
      rule!(world, "Nothing is more than half", %{
        subject_type: "view",
        subject_view_id: everything.id,
        measure: "weight",
        kind: "cap",
        threshold: "50",
        severity: "hard"
      })

    scoped =
      rule!(
        world,
        "Only in the view",
        %{
          subject_type: "basis",
          measure: "hhi",
          kind: "cap",
          threshold: "10000",
          severity: "warn"
        },
        view_id: everything.id
      )

    result = PolicyFindings.for_portfolio(world.portfolio.id)
    assert %{state: :breached, value: value} = finding(result, whole)
    assert Decimal.equal?(value, d("100"))
    refute finding(result, scoped)

    in_view = PolicyFindings.for_portfolio(world.portfolio.id, view: everything.id)
    assert %{state: :ok} = finding(in_view, scoped)
    refute finding(in_view, whole)
  end

  # Acceptance criteria (ADR-0049 §2, found by the closing act's edge-case
  # hunter): in a view context a view subject is weighed within the context —
  # the part of the subject that lies inside it, over the context's basis —
  # so the weight stays on its 0–100 scale. A subject disjoint from the
  # context weighs 0; one that covers it weighs 100.
  test "a view subject inside a view context is weighed within the context",
       %{world: world, alpha: alpha, beta: beta} do
    {:ok, a} =
      Buckets.create_bucket(Actor.owner_ui(), %{name: "A #{System.unique_integer([:positive])}"})

    {:ok, b} =
      Buckets.create_bucket(Actor.owner_ui(), %{name: "B #{System.unique_integer([:positive])}"})

    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, alpha, [a.id])
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, beta, [b.id])

    # A view name of its own (#1018): view names are unique instance-wide.
    view_of = fn name, include ->
      {:ok, view} =
        Buckets.create_view(Actor.owner_ui(), %{
          name: "#{name} #{System.unique_integer([:positive])}",
          include_all: false
        })

      :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, include, [])
      view
    end

    only_a = view_of.("Only A", [a.id])
    only_b = view_of.("Only B", [b.id])
    both = view_of.("Both", [a.id, b.id])

    cap = fn name, subject_view ->
      rule!(
        world,
        name,
        %{
          subject_type: "view",
          subject_view_id: subject_view.id,
          measure: "weight",
          kind: "cap",
          threshold: "50",
          severity: "hard"
        },
        view_id: only_a.id
      )
    end

    disjoint = cap.("B inside A", only_b)
    covering = cap.("Both inside A", both)

    result = PolicyFindings.for_portfolio(world.portfolio.id, view: only_a.id)
    assert %{state: :ok, value: zero} = finding(result, disjoint)
    assert Decimal.equal?(zero, d("0"))
    assert %{state: :breached, value: hundred} = finding(result, covering)
    assert Decimal.equal?(hundred, d("100"))
  end

  # Acceptance criteria (ADR-0049 §5):
  # - The read is memoised under the portfolio basis AND the rules counter,
  #   so an edited cap is evaluated on the very next read.
  # - status= narrows the findings; the summary still counts them all.
  test "an edited rule is evaluated on the next read; status narrows",
       %{world: world, alpha: alpha} do
    rule =
      rule!(
        world,
        "Single name at most 10 %",
        %{
          subject_type: "security",
          security_id: alpha.id,
          measure: "weight",
          kind: "cap",
          threshold: "10",
          severity: "hard",
          valid_from: Date.add(today(), -3)
        },
        today: Date.add(today(), -3)
      )

    assert %{state: :breached} =
             world.portfolio.id |> PolicyFindings.for_portfolio() |> finding(rule)

    {:ok, _} =
      PolicyRules.add_version(Actor.owner_ui(), rule, %{
        subject_type: "security",
        security_id: alpha.id,
        measure: "weight",
        kind: "cap",
        threshold: "25",
        severity: "hard"
      })

    result = PolicyFindings.for_portfolio(world.portfolio.id)
    assert %{state: :ok, threshold: threshold} = finding(result, rule)
    assert Decimal.equal?(threshold, d("25"))

    narrowed = PolicyFindings.for_portfolio(world.portfolio.id, status: [:breached])
    assert narrowed.findings == []
    assert narrowed.summary == %{breached: 0, undetermined: 0, ok: 1}
  end
end
