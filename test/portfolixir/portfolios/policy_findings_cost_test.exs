defmodule Portfolixir.Portfolios.PolicyFindingsCostTest do
  # The findings read values the evaluation context once and derives every
  # total and membership from it (#889). Not async: the valuations are counted
  # by a call trace, whose pattern holds for the whole VM.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      policy_rule!: 4,
      put_quote!: 3,
      tree!: 1,
      view!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios.PolicyFindings
  alias Portfolixir.Portfolios.Valuation

  # Counts the portfolio valuations `fun` runs in this process, collected by
  # a separate tracer process (a process's own call trace does not reach it).
  defp valuations(fun) do
    mfa = {Valuation, :for_portfolio, 2}
    Code.ensure_loaded!(Valuation)
    collector = spawn_link(fn -> collect(0) end)
    :erlang.trace_pattern(mfa, true, [:global])
    :erlang.trace(self(), true, [:call, {:tracer, collector}])

    result =
      try do
        fun.()
      after
        :erlang.trace(self(), false, [:call])
        :erlang.trace_pattern(mfa, false, [:global])
      end

    send(collector, {:count, self()})

    receive do
      {:valuations, count} -> {result, count}
    after
      5_000 -> flunk("the tracer did not answer")
    end
  end

  defp collect(count) do
    receive do
      {:trace, _pid, :call, {Valuation, :for_portfolio, _args}} -> collect(count + 1)
      {:count, from} -> send(from, {:valuations, count})
    end
  end

  # User story:
  # As the operator whose agent reads the findings on a schedule,
  # I want the read's cost to grow by one valuation per rule subject that
  # needs its own, not by two,
  # so that many rules cost what they must and nothing more.
  #
  # Acceptance criteria:
  # - With security, category and view-weight rules in one view context, the
  #   read runs one valuation of the context plus one per subject view.
  # - The findings keep their values.
  test "findings over many subjects run one context valuation plus one per subject" do
    world = base_world(name: "Findings Cost")
    deposit!(world, "10000", day(-5))

    # 1 000 in Alpha, 4 000 in Beta, each filed in a bucket of its own.
    [{alpha, a}, {_beta, b}] =
      for {name, quantity} <- [{"Alpha Timber AB", "10"}, {"Beta Solar SE", "40"}] do
        security = create_security!(name: name, ticker: nil)
        buy!(world, security, quantity: quantity, price: "100", date: day(-5))
        put_quote!(security, day(-5), "100")
        bucket = bucket!(name)

        :ok =
          Buckets.set_position_override(Actor.owner_ui(), world.depot, security, [bucket.id])

        {security, bucket}
      end

    context = view!("Both", [a, b])
    growth = category!(tree!("Strategy"), "Growth")
    assign!(alpha, growth)

    cap! = fn subject ->
      version = Map.merge(%{measure: "weight", kind: "cap", threshold: "50"}, subject)
      version = Map.put(version, :severity, "hard")
      policy_rule!(world, "At most half", version, view_id: context.id).id
    end

    in_view = fn view -> cap!.(%{subject_type: "view", subject_view_id: view.id}) end

    expected = %{
      cap!.(%{subject_type: "security", security_id: alpha.id}) => "20",
      cap!.(%{
        subject_type: "category",
        classification_id: growth.classification_id,
        category_id: growth.id
      }) => "20",
      in_view.(view!("Subject 1", [a])) => "20",
      in_view.(view!("Subject 2", [b])) => "80",
      in_view.(view!("Subject 3", [a])) => "20",
      in_view.(view!("Subject 4", [b])) => "80"
    }

    {result, count} =
      valuations(fn -> PolicyFindings.for_portfolio(world.portfolio.id, view: context.id) end)

    assert count == 1 + 4
    values = Map.new(result.findings, &{&1.rule_id, digits(&1.value)})
    assert Map.take(values, Map.keys(expected)) == expected
  end
end
