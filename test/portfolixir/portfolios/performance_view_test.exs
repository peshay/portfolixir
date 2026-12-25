defmodule Portfolixir.Portfolios.PerformanceViewTest do
  # The performance of a view across all portfolios (#577).
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1, digits: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book_cash!: 4,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      sell!: 3,
      view!: 2,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance

  @today ~D[2026-01-10]

  # A portfolio, its accounts filed in a bucket of its own, with 1000 paid in on
  # `date` and put into 10 units at 100, which close at `close` today.
  defp portfolio!(name, date, close) do
    world = base_world(name: name)
    fund = create_security!(name: "Fund #{name}", ticker: nil)
    deposit!(world, "1000", date)
    buy!(world, fund, quantity: "10", price: "100", date: date)
    put_quotes!(fund, [{date, "100"}, {@today, close}])

    bucket = bucket!(name)
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, [bucket.id])
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), world.cash, [bucket.id])
    Map.merge(world, %{bucket: bucket, fund: fund})
  end

  defp performance!(view_id, opts \\ []) do
    {:ok, result} = Performance.for_view(view_id, [today: @today] ++ opts)
    result
  end

  defp figures(result), do: result |> MemoProbe.figures() |> Map.delete(:view_id)

  # User story (#577):
  # As a local portfolio maintainer with more than one internal portfolio,
  # I want the TTWROR and IRR of a view to cover exactly the accounts the
  # view's header total covers, across all portfolios, each account counted
  # once,
  # so that the performance figures never silently cover only the first
  # portfolio next to an all-accounts total.
  #
  # Acceptance criteria:
  # - Two portfolios in one view chain as one series: each day's value and flow
  #   is the sum of theirs.
  # - No view, and a view that includes everything, cover every portfolio and
  #   read the same figures, basis included.
  # - The read answers what `summarise/2` makes of the view's stored walk, and
  #   refuses an unknown period.
  test "a view over two portfolios chains one combined series" do
    alpha = portfolio!("Alpha", ~D[2026-01-01], "120")
    beta = portfolio!("Beta", ~D[2026-01-01], "110")
    both = view!("Both", [alpha.bucket, beta.bucket])

    result = performance!(both.id)

    # 2000 in, 1200 and 1100 at the end.
    assert {result.view_id, result.portfolio_id, result.base_currency} == {both.id, nil, "EUR"}
    assert digits(result.ttwror, 6) == "0.15"
    assert_decimal(result.net_external_flows, "2000")
    assert_decimal(result.end_value, "2300")

    analysis = Performance.view_analysis(both.id, today: @today)
    [a, b] = for w <- [alpha, beta], do: Performance.analysis(w.portfolio.id, today: @today).daily

    assert for(day <- analysis.daily, do: {day.date, digits(day.value), digits(day.flow)}) ==
             for(
               {x, y} <- Enum.zip(a, b),
               do:
                 {x.date, digits(Decimal.add(x.value, y.value)),
                  digits(Decimal.add(x.flow, y.flow))}
             )

    for {name, view_id} <- [{"no view", nil}, {"everything", view!("Everything", :all).id}] do
      other = performance!(view_id)
      assert {name, other.view_id} == {name, view_id}
      assert {name, figures(other)} == {name, figures(result)}
    end

    for period <- ["ytd", {:range, ~D[2026-01-05], ~D[2026-01-08]}] do
      {:ok, summary} = Performance.summarise(analysis, period)
      assert figures(performance!(both.id, period: period)) == figures(summary)
    end

    assert Performance.for_view(both.id, period: "2w") == {:error, :invalid_period}
  end

  # User story (#577):
  # As a maintainer whose view holds one of two portfolios,
  # I want it to read what that portfolio's own walk reads,
  # so that an older portfolio outside the view lends it no days, no start date
  # and no year without data.
  test "a view of one portfolio equals its own walk, whatever stands outside" do
    portfolio!("Alpha", ~D[2025-06-01], "120")
    beta = portfolio!("Beta", ~D[2026-01-01], "110")
    view = view!("Only Beta", [beta.bucket])

    across = Performance.view_analysis(view.id, today: @today)
    own = Performance.analysis(beta.portfolio.id, view: view.id, today: @today)

    [across_days, own_days] =
      for walk <- [across, own] do
        for day <- walk.daily,
            do: {day.date, digits(day.value), digits(day.flow), digits(day.basis)}
      end

    assert across.first_date == ~D[2026-01-01]
    assert across.first_date == own.first_date
    assert length(across_days) == 10
    assert across_days == own_days

    for walk <- [across, own] do
      {:ok, result} = Performance.summarise(walk, "max")
      assert digits(result.ttwror, 6) == "0.1"
      assert_decimal(result.end_value, "1100")
      assert_decimal(result.net_external_flows, "1000")
    end
  end

  # User story (ADR-0019):
  # As a maintainer who moved money from one portfolio to another,
  # I want it read as a flow only by a view that holds one of the two,
  # so that a move inside the view is neither a deposit nor a loss.
  test "money moved between portfolios is a flow where the view holds one of them" do
    alpha = portfolio!("Alpha", ~D[2026-01-01], "120")
    beta = portfolio!("Beta", ~D[2026-01-01], "110")
    deposit!(alpha, "300", ~D[2026-01-02])
    book_cash!(alpha, "removal", "300", ~D[2026-01-05])
    deposit!(beta, "300", ~D[2026-01-05])

    # The flow of the day it moved, the flows of the period and the return.
    table = [
      # 2300 becomes 2600.
      {"both", [alpha, beta], {"0", "2300", "0.130435"}},
      {"the one it left", [alpha], {"-300", "1000", "0.2"}},
      # 1300 becomes 1400.
      {"the one it reached", [beta], {"300", "1300", "0.076923"}}
    ]

    read =
      for {name, worlds, _figures} <- table do
        result = performance!(view!("Moved", Enum.map(worlds, & &1.bucket)).id)
        moved = Enum.find(result.series, &(&1.date == ~D[2026-01-05]))
        {name, {digits(moved.flow), digits(result.net_external_flows), digits(result.ttwror, 6)}}
      end

    assert read == for({name, _worlds, figures} <- table, do: {name, figures})
  end

  # User story (#1706; ADR-0010, amendment of 2026-12-25):
  # As a maintainer whose view holds the depots of two portfolios and no cash,
  # I want a day's flows netted over both,
  # so that shares sold in one and bought in the other read what they earned.
  #
  # Each depot holds ten shares at 100. On the last day all of Alpha's are sold
  # at 120; Beta's stay at 100.
  test "a day's flows are netted over every portfolio of the view" do
    # The units Beta buys and sells again at 110, then the day's flow, value and
    # return.
    table = [
      # 1,000 held and 1,200 out, of 2,000.
      {"a sale", nil, nil, {"-1200", "1000", "0.1"}},
      # 1,600 held and 600 out, of 2,000: not 1,600 and 1,200 of 2,600.
      {"a sale beside a purchase in the other", "6", nil, {"-600", "1600", "0.1"}},
      # Of 4,000 the 1,200 pay for a part and the 1,100 for Beta's ten of the open
      # for another, the 4,400 for the forty for none: 4,400 out, of 2,000 and 1,700.
      {"beside units bought and sold in the other", "40", "50", {"-2700", "0", "0.189189"}}
    ]

    read =
      for {name, bought, sold, _figures} <- table do
        alpha = portfolio!("Alpha", ~D[2026-01-01], "120")
        beta = portfolio!("Beta", ~D[2026-01-01], "100")
        view = view_over!([alpha.depot, beta.depot], [])

        sell!(alpha, alpha.fund, quantity: "10", price: "120", date: @today)
        bought && buy!(beta, beta.fund, quantity: bought, price: "100", date: @today)
        sold && sell!(beta, beta.fund, quantity: sold, price: "110", date: @today)

        result = performance!(view.id)
        last = List.last(result.series)
        {name, {digits(last.flow), digits(last.value), digits(result.ttwror, 6)}}
      end

    assert read == for({name, _bought, _sold, figures} <- table, do: {name, figures})
  end

  # User story (#577):
  # As the operator's agent reading a view I have since deleted,
  # I want to hear that it is gone,
  # so that I never take the figures of another scope for those of that view.
  test "a deleted view is not found" do
    view = view!("Vanishing", :all)
    {:ok, _deleted} = Buckets.delete_view(Actor.owner_ui(), view)

    assert Performance.view_analysis(view.id, today: @today) == {:error, :view_not_found}
    assert Performance.for_view(view.id, today: @today) == {:error, :view_not_found}
  end
end
