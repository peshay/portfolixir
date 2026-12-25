defmodule Portfolixir.Portfolios.RiskTest do
  # The concentration lens (FR8 to FR10): one world, whose steerable basis is
  # 1000. The route's parameters stand in api_v1_risk_test.exs, the portfolio
  # metrics in risk_metrics_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, bucket!: 1, buy!: 3, create_security!: 1, deposit!: 3, view!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios.Risk
  alias Portfolixir.Portfolios.RiskMetrics

  # User story:
  # As a local portfolio maintainer (and the LLM I connect over MCP),
  # I want one call that surfaces my single-name and asset-class concentration
  # over the steerable basis,
  # so that a position growing past a safe threshold (or an asset class over its
  # cap) is flagged before it hurts, instead of staying hidden behind the
  # per-position weights.
  #
  # Acceptance criteria:
  # - Single-name Top-N comes back largest first, default N = 10, overridable.
  # - Each entry carries its percentage weight (share of the steerable basis) and
  #   a severity (ok/warn/hard) from the instrument-type-aware thresholds.
  # - HHI is Sigma weight^2 on the 0-10000 scale with a low/moderate/concentrated
  #   band.
  # - Asset-class caps are opt-in; only classes over cap come back, with the
  #   overage in percentage points.
  # - A holding tagged into a bucket excluded from the active view is kept out of
  #   the steerable basis (view scoping, ADR-0018).

  # A world whose steerable basis is exactly 1000 EUR:
  #   stock_big 600 (60%), stock_mid 90 (9%), stock_small 50 (5%), big_etf 260 (26%).
  # `read` is the lens over it at those prices, `names` turns ids into the keys.
  defp risk_world do
    world = base_world()
    deposit!(world, "2000", ~D[2026-01-01])

    positions =
      for {key, asset_class, quantity, price} <- [
            {:stock_big, "equity", "6", "100"},
            {:stock_mid, "equity", "9", "10"},
            {:stock_small, "equity", "5", "10"},
            {:big_etf, "etf", "26", "10"}
          ] do
        security =
          create_security!(name: "Synthetic #{key}", ticker: nil, asset_class: asset_class)

        buy!(world, security, quantity: quantity, price: price)
        {key, security, Decimal.new(price)}
      end

    prices = Map.new(positions, fn {_key, security, price} -> {security.id, price} end)

    Map.merge(world, %{
      securities: Map.new(positions, fn {key, security, _price} -> {key, security} end),
      names: Map.new(positions, fn {key, security, _price} -> {security.id, key} end),
      read: &Risk.for_portfolio(world.portfolio.id, [{:prices, prices} | &1])
    })
  end

  defp top(world, risk),
    do:
      Enum.map(risk.top_holdings, &{world.names[&1.security_id], digits(&1.weight), &1.severity})

  test "weights, severities and HHI over the steerable basis, largest first" do
    world = risk_world()
    risk = world.read.([])

    # 600 + 90 + 50 + 260.
    assert digits(risk.steerable_basis) == "1000"

    # An equity warns above 7 and is hard above 10, an ETF warns above 25 and
    # is never hard. Four names, under the default of 10.
    assert top(world, risk) == [
             {:stock_big, "60", "hard"},
             {:big_etf, "26", "warn"},
             {:stock_mid, "9", "warn"},
             {:stock_small, "5", "ok"}
           ]

    assert risk.top_n == 10

    # 60² + 9² + 5² + 26² = 3600 + 81 + 25 + 676, above the shipped 2500.
    assert {digits(risk.hhi.value), risk.hhi.band} == {"4382", "concentrated"}

    # No cap is shipped, so none is exceeded.
    assert {risk.asset_class_caps, risk.asset_class_violations} == {%{}, []}
  end

  test "Top-N, the HHI bands and the asset-class caps are the caller's to set" do
    world = risk_world()
    default = world.read.([])
    bands = %{low: Decimal.new("1500"), high: Decimal.new("5000")}
    caps = %{"equity" => Decimal.new("50"), "etf" => Decimal.new("30")}

    for {option, changed} <- [
          {{:top_n, 2}, %{top_n: 2, top_holdings: Enum.take(default.top_holdings, 2)}},
          {{:hhi_bands, bands}, %{hhi: %{default.hhi | band: "moderate"}}},
          # Equity 60 + 9 + 5 = 74, 24 points over its 50; the ETF's 26 is
          # within its 30.
          {{:asset_class_caps, caps},
           %{
             asset_class_caps: caps,
             asset_class_violations: [
               %{
                 asset_class: "equity",
                 current_weight: Decimal.new("74"),
                 cap: Decimal.new("50"),
                 overage: Decimal.new("24")
               }
             ]
           }}
        ] do
      # The option changes its own figures; every other one stays the default's.
      assert {option, normalized(world.read.([option, metrics: false]))} ==
               {option, default |> Map.delete(:metrics) |> Map.merge(changed) |> normalized()}
    end
  end

  # The same map with each Decimal as its digits, so 74.0 is 74.
  defp normalized(%Decimal{} = number), do: digits(number)
  defp normalized(list) when is_list(list), do: Enum.map(list, &normalized/1)
  defp normalized(%{} = map), do: Map.new(map, fn {key, value} -> {key, normalized(value)} end)
  defp normalized(other), do: other

  # User story (E25 S4, F72, #889):
  # As the agent reading a portfolio's risk,
  # I want an oversized Top-N cut to a ceiling, the number applied stated, and
  # the correlations bounded to a stated number of the leading names,
  # so that one read costs a bounded amount of work and says what it covered.
  #
  # Acceptance criteria:
  # - A Top-N up to the ceiling of 1000 is taken as it is, one above it is the
  #   ceiling; the answer states which.
  # - The correlations cover the first 20 names of the list, however long it
  #   is, and the basis says so.
  test "Top-N stops at a ceiling, which the answer states" do
    world = risk_world()

    for {asked, applied} <- [{1_000, 1_000}, {1_001, 1_000}, {1_000_000, 1_000}] do
      assert {asked, world.read.(top_n: asked, metrics: false).top_n} == {asked, applied}
    end

    assert Risk.max_top_n() == 1_000
  end

  test "the correlations cover a fixed number of the leading names" do
    world = base_world()
    ids = for n <- 1..22, do: create_security!(name: "Name #{n}", ticker: nil).id

    metrics = RiskMetrics.for_portfolio(world.portfolio.id, ids, as_of: ~D[2026-01-05])

    assert RiskMetrics.max_correlated_names() == 20
    assert metrics.correlations.leading_names == 20
    assert metrics.correlations.security_ids == Enum.take(ids, 20)
    assert metrics.computation_basis.input_series =~ "at most the 20 leading names"
  end

  # User story:
  # As a local portfolio maintainer,
  # I want risk to optionally scope to a view, while no view stays my whole
  # steerable basis, so that I can read concentration for a slice of my wealth
  # (#444).
  test "a view scopes the lens: a position it excludes leaves the basis" do
    world = risk_world()
    dropped = bucket!("Drop")
    view = view!("Without the mid stock", :all)
    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [], [dropped.id])

    :ok =
      Buckets.set_position_override(
        Actor.owner_ui(),
        world.depot,
        world.securities.stock_mid,
        [dropped.id]
      )

    scoped = world.read.(view: view.id)

    # 1000 less the mid stock's 90.
    assert digits(scoped.steerable_basis) == "910"

    assert Enum.map(top(world, scoped), &elem(&1, 0)) == [:stock_big, :big_etf, :stock_small]
    assert digits(world.read.([]).steerable_basis) == "1000"
  end

  test "an empty portfolio yields a zero basis and no holdings or violations" do
    risk =
      Risk.for_portfolio(base_world().portfolio.id,
        asset_class_caps: %{"equity" => Decimal.new("10")}
      )

    assert digits(risk.steerable_basis) == "0"
    assert {risk.top_holdings, risk.asset_class_violations} == {[], []}
    assert {digits(risk.hhi.value), risk.hhi.band} == {"0", "low"}
  end
end
