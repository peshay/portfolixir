defmodule Portfolixir.Portfolios.Performance.ContributionMemoTest do
  # The contribution under ADR-0039's memo, with the derived layer ON (the
  # test config keeps it off, so the async engine suite never sees a hit).
  # The memo table is global, hence async: false.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [assert_decimal: 3]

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
  alias Portfolixir.Derived.Registry
  alias Portfolixir.DerivedConfig
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance.Contribution

  @today ~D[2026-06-30]

  setup do
    Memo.reset()
    on_exit(&Memo.reset/0)
    DerivedConfig.enable!(lifetimes: [])
    :ok
  end

  # User story (FR-41, ADR-0051 §12, ADR-0039):
  # As a local portfolio maintainer switching periods on the Wealth page,
  # I want the contribution served as its own derived value per scope and
  # period, and recomputed after any write,
  # so that switching back to a period is cheap and the table is never older
  # than my ledger.
  #
  # Acceptance criteria, for a portfolio and across portfolios:
  # - `performance_contribution` and `performance_view_contribution` live
  #   for the request.
  # - A fixed-period read is remembered under its own entry per walk end
  #   date, period and view, and per base currency across portfolios: the
  #   first read of each is computed, never another's answer, another view's
  #   included, and the repeated read is the remembered one.
  # - A ledger write is in the next read: one more share at 105, the newest
  #   price, so 6 x 105 - 605 = 25 after 5 x 110 - 500 = 50.
  # - A custom range is computed on every read and never remembered (the
  #   memo budget's rule, E25 S4 G03).
  # - The contribution's walk is never stored as a walk analytic.
  test "a period read again is remembered per scope and period, until the next write" do
    world = base_world(name: "Memo", cash_name: "Cash", depot_name: "Depot")
    fund = create_security!(name: "Memo Fund")
    deposit!(world, "1000", ~D[2026-01-05])
    buy!(world, fund, quantity: "5", price: "100", date: ~D[2026-01-05])
    put_quotes!(fund, [{~D[2026-01-05], "100"}, {~D[2026-03-02], "110"}])

    put_rate!("USD", ~D[2026-01-02], "1.25")
    depot_alone = view_over!([world.depot], [])
    cash_alone = view_over!([], [world.cash])

    ytd = [period: "ytd", today: @today]

    requests = [
      ytd,
      [period: "max", today: @today],
      [period: {:year, 2026}, today: @today],
      [period: "ytd", today: ~D[2026-06-29]],
      [period: "ytd", today: @today, view: depot_alone.id],
      [period: "ytd", today: @today, view: cash_alone.id]
    ]

    scopes = [
      {:performance_contribution, &Contribution.for_portfolio(world.portfolio.id, &1), requests},
      {:performance_view_contribution, &Contribution.for_view(&1[:view], &1),
       requests ++ [ytd ++ [base_currency: "USD"]]}
    ]

    for {analytic, read, requests} <- scopes do
      for request <- requests do
        label = "#{analytic} #{inspect(request)}"
        {:ok, computed} = read.(request)
        refute MemoProbe.marked?(computed), "#{label}: another request's answer"
        MemoProbe.mark!()
        {:ok, again} = read.(request)
        assert MemoProbe.marked?(again), "#{label}: computed again"
        assert MemoProbe.unmarked(again) == computed, label
      end

      {:ok, computed} = read.(ytd)
      assert_decimal(contribution(computed), "50", analytic)

      range = [period: {:range, ~D[2026-02-01], ~D[2026-05-31]}, today: @today]
      {:ok, %{start_date: ~D[2026-02-01]}} = read.(range)
      assert MemoProbe.entries()[analytic] == length(requests), "#{analytic}: a range is kept"
      assert Registry.lifetime(analytic) == :request
    end

    assert Enum.sort(Map.keys(MemoProbe.entries())) == Enum.map(scopes, &elem(&1, 0))

    buy!(world, fund, quantity: "1", price: "105", date: ~D[2026-04-01])

    for {analytic, read, _requests} <- scopes do
      {:ok, later} = read.(ytd)
      refute MemoProbe.marked?(later), "#{analytic}: a remembered answer outlived the write"
      assert_decimal(contribution(later), "25", analytic)
    end
  end

  defp contribution(%{positions: [position]}), do: position.contribution
end
