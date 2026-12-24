defmodule Portfolixir.Portfolios.PerformanceMemoTest do
  # The daily walk under ADR-0039's memo, with the derived layer ON (the test
  # config keeps it off, so the async engine suite never sees a hit). The memo
  # table is global, hence async: false.
  use Portfolixir.DataCase, async: false

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      put_rate!: 3,
      view_over!: 2
    ]

  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance

  @today ~D[2026-06-30]

  setup do
    Memo.reset()
    on_exit(&Memo.reset/0)
    DerivedConfig.enable!(lifetimes: [])
    :ok
  end

  # User story (ADR-0039 §3, #444, ADR-0024):
  # As the operator who switches between views, and the agent that asks about
  # an earlier day,
  # I want each walk remembered for its own view and its own day,
  # so that no figure is the walk of another view or of another day.
  #
  # Acceptance criteria, for a portfolio and across portfolios:
  # - The walks of today, of the day before, of a view of the depot alone and
  #   of a view of the cash account alone, and across portfolios the walk in
  #   another base currency, are entries of their own: the first read of each
  #   is computed, never another's answer, and the repeated read is the
  #   remembered one.
  test "a walk is remembered for its own view and its own day" do
    world = base_world(name: "Memo", cash_name: "Cash", depot_name: "Depot")
    fund = create_security!(name: "Memo Fund")
    deposit!(world, "1000", ~D[2026-06-01])
    buy!(world, fund, quantity: "5", price: "100", date: ~D[2026-06-01])
    put_quotes!(fund, [{~D[2026-06-01], "100"}, {~D[2026-06-30], "110"}])
    put_rate!("USD", ~D[2026-01-02], "1.25")

    walks = [
      [today: @today],
      [today: ~D[2026-06-29]],
      [today: @today, view: view_over!([world.depot], []).id],
      [today: @today, view: view_over!([], [world.cash]).id]
    ]

    for {analytic, read, walks} <- [
          {:performance_analysis, &Performance.analysis(world.portfolio.id, &1), walks},
          {:performance_view_analysis, &Performance.view_analysis(&1[:view], &1),
           walks ++ [[today: @today, base_currency: "USD"]]}
        ] do
      for walk <- walks do
        label = "#{analytic} #{inspect(walk)}"
        computed = read.(walk)
        refute MemoProbe.marked?(computed), "#{label}: another walk's answer"
        MemoProbe.mark!()
        again = read.(walk)
        assert MemoProbe.marked?(again), "#{label}: walked again"
        assert MemoProbe.unmarked(again) == computed, label
      end

      assert MemoProbe.entries()[analytic] == length(walks),
             "#{analytic}: an entry too many or few"
    end
  end
end
