defmodule Portfolixir.Derived.PerformanceFreshnessTest do
  use Portfolixir.DataCase, async: false

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, base_world: 1, buy!: 3, create_security!: 0]

  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Portfolios.Performance

  @today ~D[2024-06-30]

  # User story (ADR-0039 C4, FR-1 binding property 3):
  # As a local portfolio maintainer and as the agent reading over API/MCP,
  # I want every served performance summary to carry `as_of` and an explicit
  # `stale` flag, plus the metric's computation basis,
  # so that a materialized figure is never silent about its freshness and
  # never ambiguous about what was computed.
  #
  # Acceptance criteria:
  # - Every summary, of a portfolio, of an empty one and across portfolios,
  #   carries `as_of` (the instant its walk was computed at), `stale` and the
  #   computation basis (AGENTS.md analytics rule): the input series are the
  #   recorded transactions, the stored quotes and the stored exchange rates;
  #   the window; no reference; and of the gaps, that what no conversion path
  #   reaches contributes zero.
  # - A summary made from a superseded walk says `stale: true` and keeps the
  #   instant of that walk.

  setup do
    Memo.reset()
    DerivedConfig.enable!(lifetimes: [performance_analysis: :durable])
    world = base_world()
    security = create_security!()
    buy!(world, security, date: ~D[2024-01-10], quantity: "10")
    %{world: world, security: security}
  end

  test "every summary states its instant, its freshness and its computation basis", %{
    world: world
  } do
    empty = base_world(name: "Empty")

    for {read, walk, start_date} <- [
          {"a portfolio", Performance.analysis(world.portfolio.id, today: @today),
           ~D[2024-01-10]},
          {"an empty portfolio", Performance.analysis(empty.portfolio.id, today: @today), nil},
          {"every portfolio", Performance.view_analysis(nil, today: @today), ~D[2024-01-10]}
        ] do
      {:ok, summary} = Performance.summarise(walk, "max")

      assert summary.stale == false, read
      assert %DateTime{} = summary.as_of, read
      assert summary.as_of == walk.basis.computed_at, read
      assert summary.start_date == start_date, read

      assert %{input_series: input, window: window, reference: nil, gaps: gaps} =
               summary.computation_basis,
             read

      for source <- ["recorded transactions", "stored quotes", "exchange rates"] do
        assert input =~ source, "#{read}: the input series do not name the #{source}"
      end

      assert gaps =~ "a missing conversion path contributes zero", read
      assert window == %{start_date: start_date, end_date: summary.end_date}, read
    end
  end

  test "a summary made from a superseded walk says so", %{world: world, security: security} do
    walk = Performance.analysis(world.portfolio.id, today: @today)

    # A booking supersedes the stored walk; until a new one replaces it, it is
    # what a page renders while the new one computes (ADR-0032 §6).
    buy!(world, security, date: ~D[2024-04-02], quantity: "10")
    superseded = Performance.previous_analysis(world.portfolio.id, today: @today)

    {:ok, summary} = Performance.summarise(superseded, "max")
    assert {walk.stale, superseded.stale, summary.stale} == {false, true, true}
    assert summary.as_of == walk.basis.computed_at
  end
end
