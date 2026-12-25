defmodule Portfolixir.Portfolios.PolicyFindingsMemoTest do
  # The derived layer is off in config/test.exs, so every other findings test
  # reads through `compute` and none of them exercises the memo's key. This
  # file switches it on, as production runs it. Not async: the layer's switch
  # and its memo are the VM's.
  use Portfolixir.DataCase, async: false

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      deposit!: 4,
      policy_rule!: 4,
      put_quote!: 3,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Fx
  alias Portfolixir.Portfolios.PolicyFindings
  alias Portfolixir.Portfolios.PolicyRules

  defp today, do: Portfolixir.Clock.today()

  setup do
    Memo.reset()
    DerivedConfig.enable!()

    world = base_world(name: "Memo")
    alpha = create_security!(name: "Alpha Timber AB", ticker: "ALP")
    beta = create_security!(name: "Beta Solar SE", ticker: "BET")
    start = Date.add(today(), -5)

    deposit!(world, "10000", start)
    buy!(world, alpha, quantity: "10", price: "100", date: start)
    buy!(world, beta, quantity: "40", price: "100", date: start)
    put_quote!(alpha, start, "100")
    put_quote!(beta, start, "100")

    {:ok, only_alpha} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Only Alpha"})
    :ok = Buckets.set_position_override(Actor.owner_ui(), world.depot, alpha, [only_alpha.id])

    %{world: world, alpha: alpha, only_alpha: only_alpha}
  end

  # User story (ADR-0049 §5, ADR-0039):
  # As the operator's agent reading the findings on a schedule,
  # I want a changed view definition to change the findings read,
  # so that a memoised answer never says "ok" for a rule the new definition
  # breaches.
  #
  # Acceptance criteria:
  # - With the derived layer on, narrowing a view (include_all off, its
  #   buckets set) is visible on the next findings read — for a rule whose
  #   subject is the view and for a rule whose context is the view.
  test "a view's changed definition is read at once, never from the memo",
       %{world: world, only_alpha: only_alpha} do
    {:ok, view} = Buckets.create_view(Actor.owner_ui(), %{name: "Subject"})

    {:ok, subject_rule} =
      PolicyRules.create_rule(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        name: "The view at most 50 %",
        version: %{
          subject_type: "view",
          subject_view_id: view.id,
          measure: "weight",
          kind: "cap",
          threshold: "50",
          severity: "hard"
        }
      })

    before = PolicyFindings.for_portfolio(world.portfolio.id)
    assert %{state: :breached} = Enum.find(before.findings, &(&1.rule_id == subject_rule.id))

    {:ok, view} = Buckets.update_view(Actor.owner_ui(), view, %{include_all: false})
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [only_alpha.id], [])

    after_edit = PolicyFindings.for_portfolio(world.portfolio.id)

    assert %{state: :ok, value: value} =
             Enum.find(after_edit.findings, &(&1.rule_id == subject_rule.id))

    assert Decimal.equal?(value, Decimal.new("20"))

    # The view as a context: Alpha is 20 % of the whole, 100 % of the view.
    {:ok, context_rule} =
      PolicyRules.create_rule(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        view_id: view.id,
        name: "Nothing above 50 % in the view",
        version: %{
          subject_type: "basis",
          measure: "hhi",
          kind: "cap",
          threshold: "9000",
          severity: "warn"
        }
      })

    in_view = PolicyFindings.for_portfolio(world.portfolio.id, view: view.id)
    assert %{state: :breached} = Enum.find(in_view.findings, &(&1.rule_id == context_rule.id))

    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [], [])
    {:ok, _view} = Buckets.update_view(Actor.owner_ui(), view, %{include_all: true})

    widened = PolicyFindings.for_portfolio(world.portfolio.id, view: view.id)
    assert %{state: :ok} = Enum.find(widened.findings, &(&1.rule_id == context_rule.id))
  end

  # User story (ADR-0049 §5):
  # As the operator raising a cap,
  # I want the next findings read to evaluate the new line,
  # so that no answer kept from before the edit calls it breached.
  #
  # Acceptance criteria:
  # - With the derived layer on, a cap raised from 10 % to 25 % is evaluated
  #   on the very next read (Alpha is 20 %).
  test "an edited rule is evaluated on the next read, never from the memo",
       %{world: world, alpha: alpha} do
    cap = fn threshold, from ->
      %{
        subject_type: "security",
        security_id: alpha.id,
        measure: "weight",
        kind: "cap",
        threshold: threshold,
        severity: "hard",
        valid_from: from
      }
    end

    three_days_ago = Date.add(today(), -3)

    rule =
      policy_rule!(world, "Single name at most 10 %", cap.("10", three_days_ago),
        today: three_days_ago
      )

    assert %{state: :breached} = finding(world.portfolio.id, rule)

    {:ok, _raised} = PolicyRules.add_version(Actor.owner_ui(), rule, cap.("25", today()))

    assert %{state: :ok, threshold: threshold} = finding(world.portfolio.id, rule)
    assert Decimal.equal?(threshold, Decimal.new("25"))
  end

  # User story (ADR-0049 §1, §5):
  # As the operator's agent reading the findings before and after midnight, for
  # the portfolio and for a view of it,
  # I want each day and each context to be answered for itself,
  # so that a rule that starts tomorrow counts tomorrow, and no context is
  # answered with another one's rules.
  #
  # Acceptance criteria (nothing is written between the reads):
  # - A cap in force from tomorrow is in tomorrow's findings and not in
  #   today's, and today's again without it.
  # - The portfolio-wide read lists the portfolio's rule, the view's read the
  #   view's, whichever was read before.
  test "each day and each context is answered for itself, never by another's kept answer",
       %{world: world, alpha: alpha} do
    cap = %{
      subject_type: "security",
      security_id: alpha.id,
      measure: "weight",
      kind: "cap",
      threshold: "10",
      severity: "hard"
    }

    tomorrow = Date.add(today(), 1)
    view = view!("Everything", :all)
    policy_rule!(world, "From today", cap, [])
    policy_rule!(world, "From tomorrow", Map.put(cap, :valid_from, tomorrow), [])
    policy_rule!(world, "In the view", cap, view_id: view.id)

    names = fn opts ->
      findings = PolicyFindings.for_portfolio(world.portfolio.id, opts).findings
      findings |> Enum.map(& &1.rule_name) |> Enum.sort()
    end

    for {read, opts, rules} <- [
          {"today", [], ["From today"]},
          {"tomorrow", [today: tomorrow], ["From today", "From tomorrow"]},
          {"today in the view", [view: view.id], ["In the view"]},
          {"today again", [], ["From today"]}
        ] do
      assert {read, names.(opts)} == {read, rules}
    end
  end

  # A holder portfolio: Gamma, never quoted, bought once at 100, beside Delta,
  # quoted, at 400. The valuation prices Gamma at the newest trade on the
  # whole instance (#406), so Gamma is 20 % of the holder's valued positions
  # until a trade elsewhere moves its price.
  defp holder_with_gamma_cap(threshold) do
    holder = base_world(name: "Holder")
    gamma = create_security!(name: "Gamma Rail NV", ticker: "GAM")
    delta = create_security!(name: "Delta Grid SA", ticker: "DLT")
    start = Date.add(today(), -5)

    deposit!(holder, "1000", start)
    buy!(holder, gamma, quantity: "1", price: "100", date: start)
    buy!(holder, delta, quantity: "4", price: "100", date: start)
    put_quote!(delta, start, "100")

    {:ok, rule} =
      PolicyRules.create_rule(Actor.owner_ui(), %{
        portfolio_id: holder.portfolio.id,
        name: "Gamma at most #{threshold} %",
        version: %{
          subject_type: "security",
          security_id: gamma.id,
          measure: "weight",
          kind: "cap",
          threshold: threshold,
          severity: "hard"
        }
      })

    %{holder: holder, gamma: gamma, rule: rule, start: start}
  end

  defp finding(portfolio_id, rule) do
    portfolio_id
    |> PolicyFindings.for_portfolio()
    |> Map.fetch!(:findings)
    |> Enum.find(&(&1.rule_id == rule.id))
  end

  defp rebuilt(portfolio_id, rule),
    do: DerivedConfig.with_layer_off(fn -> finding(portfolio_id, rule) end)

  # User story (ADR-0049, amendment of 2026-12-03; ADR-0039 I1; R-007, #1513):
  # As the operator's agent reading the alarm list on a schedule,
  # I want a trade in another portfolio that reprices a security my portfolio
  # holds to reach the findings read at once,
  # so that the list never says "ok" for a cap the holding now breaches.
  #
  # Acceptance criteria:
  # - With the derived layer on, a buy of the same unquoted security in a
  #   second portfolio, dated after the holder's own trade, moves the
  #   holder's served finding: Gamma's weight 20 % (ok under a 30 % cap)
  #   becomes 50 % (breached), exactly the finding its rebuild with the layer
  #   off answers.
  test "a trade in a second portfolio leaves the served finding equal to its rebuild" do
    %{holder: holder, gamma: gamma, rule: rule, start: start} = holder_with_gamma_cap("30")

    before = finding(holder.portfolio.id, rule)
    assert %{state: :ok} = before
    assert Decimal.equal?(before.value, Decimal.new("20"))

    other = base_world(name: "Other")
    deposit!(other, "1000", start)
    buy!(other, gamma, quantity: "1", price: "400", date: Date.add(start, 1))

    served = finding(holder.portfolio.id, rule)

    assert served == rebuilt(holder.portfolio.id, rule)
    assert %{state: :breached} = served
    assert Decimal.equal?(served.value, Decimal.new("50"))
  end

  # User story (ADR-0049, amendment of 2026-12-03; ADR-0039 I1; R-007, #1513):
  # As the operator's agent reading the alarm list on a schedule,
  # I want a rate write in the currency of the trade that prices my holding
  # to reach the findings read at once,
  # so that a finding never outlives the rate it was converted at.
  #
  # Acceptance criteria:
  # - The holder is EUR-only, so a rate write does not reach its own basis;
  #   Gamma is priced at a second portfolio's trade of 500 USD.
  # - At 1 EUR = 1.25 USD Gamma is 400 EUR, 50 % (ok under a 60 % cap); a
  #   rate write of 0.3125 makes it 1600 EUR, 80 % (breached), exactly the
  #   finding its rebuild with the layer off answers.
  test "a rate write in the pricing trade's currency leaves the served finding equal to its rebuild" do
    %{holder: holder, gamma: gamma, rule: rule, start: start} = holder_with_gamma_cap("60")

    rate! = fn rate ->
      {:ok, _} =
        Fx.upsert_many([
          %{
            base_currency: "EUR",
            quote_currency: "USD",
            date: start,
            rate: rate,
            source: "manual"
          }
        ])
    end

    rate!.("1.25")
    other = base_world(name: "Other", cash_currency: "USD")
    deposit!(other, "1000", start, currency: "USD")
    buy!(other, gamma, quantity: "1", price: "500", date: Date.add(start, 1), currency: "USD")

    before = finding(holder.portfolio.id, rule)
    assert %{state: :ok} = before
    assert Decimal.equal?(before.value, Decimal.new("50"))

    rate!.("0.3125")

    served = finding(holder.portfolio.id, rule)

    assert served == rebuilt(holder.portfolio.id, rule)
    assert %{state: :breached} = served
    assert Decimal.equal?(served.value, Decimal.new("80"))
  end
end
