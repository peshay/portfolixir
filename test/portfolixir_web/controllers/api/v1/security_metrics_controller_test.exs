defmodule PortfolixirWeb.Api.V1.SecurityMetricsControllerTest do
  # What each metric needs and how it is computed stands in
  # engines/price_metrics_test.exs; a malformed as_of in
  # api_v1_read_param_bounds_test.exs, an unknown security in
  # merged_away_reads_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quotes!: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  # The metrics on 2026-09-19 of a security closing at 100 on each of the
  # last `days` days up to then.
  defp metrics!(days) do
    security = create_security!(name: "API Metric Co", ticker: "AMC", currency: "USD")
    put_quotes!(security, for(ago <- 0..(days - 1), do: {Date.add(~D[2026-09-19], -ago), "100"}))
    {security, api_data("/api/v1/securities/#{security.id}/metrics?as_of=2026-09-19")}
  end

  # User story (FR-39, ADR-0047 §9):
  # As the operator's agent,
  # I want one security's derived metrics over the JSON API,
  # so that a research run reads them instead of recomputing them from the
  # quote history.
  #
  # Acceptance criteria:
  # - The read answers 200 with every §3 metric, each carrying its window and
  #   observation count, and the payload-level computation basis.
  # - Every financial decimal is serialized as a string (AGENTS.md).
  # - A drawdown of exactly 0 serves null peak, trough and recovery dates,
  #   and the computation basis says so (#1343).
  test "answers one security's metrics with their basis, decimals as strings" do
    {security, data} = metrics!(400)

    assert data["security_id"] == security.id
    assert data["currency_code"] == "USD"
    assert data["as_of"] == "2026-09-19"
    assert data["latest_close"] == %{"date" => "2026-09-19", "close" => "100"}

    assert data["computation_basis"]["input_series"] =~ "USD"
    assert data["computation_basis"]["reference"] == nil
    assert data["computation_basis"]["assumptions"] =~ "252"

    metrics = data["metrics"]

    assert metrics["sma_50"] == %{
             "value" => "100",
             "distance_pct" => "0",
             "observations" => 50,
             "required" => 50,
             "insufficient_data" => false,
             "window" => %{"start_date" => "2026-08-01", "end_date" => "2026-09-19"}
           }

    assert metrics["volatility"]["30d"]["value"] == "0"
    assert metrics["max_drawdown"]["365d"]["value"] == "0"

    # #1343: a drawdown of exactly 0 is no decline, so it names no dates.
    for window <- ~w(30d 90d 365d), key <- ~w(peak_date trough_date recovery_date) do
      assert Map.fetch!(metrics["max_drawdown"][window], key) == nil
    end

    assert data["computation_basis"]["gaps"] =~
             "A max_drawdown of exactly 0 carries null peak_date, trough_date and recovery_date"

    assert metrics["momentum"]["12m"]["observations"] == 2
    assert metrics["distance_to_extremes"]["high"]["close"] == "100"
  end

  # User story (#838, ADR-0047 §5 and §6 as amended 2026-09-19):
  # As the operator's agent reading a refused metric,
  # I want the payload to say what the metric needed beside what it got,
  # so that the threshold is on the metric and not only in the basis prose.
  #
  # Acceptance criteria:
  # - A window below its minimum answers null with insufficient_data and the
  #   observation count, at HTTP 200: never a number, never a 500. A refused
  #   sma_n has no window.
  # - `required` rides every metric, computed or refused.
  test "a thin series refuses what it cannot carry and says what each metric needs" do
    {_security, %{"metrics" => metrics}} = metrics!(5)

    # Five closes: four returns, too few for a volatility, enough for a drawdown.
    for {path, value, observations, required} <- [
          {~w(sma_50), nil, 5, 50},
          {~w(sma_200), nil, 5, 200},
          {~w(volatility 30d), nil, 4, 20},
          {~w(volatility 90d), nil, 4, 20},
          {~w(volatility 365d), nil, 4, 20},
          {~w(max_drawdown 30d), "0", 5, 2},
          {~w(max_drawdown 90d), "0", 5, 2},
          {~w(max_drawdown 365d), "0", 5, 2},
          {~w(momentum 3m), nil, 1, 2},
          {~w(momentum 6m), nil, 1, 2},
          {~w(momentum 12m), nil, 1, 2}
        ] do
      metric = get_in(metrics, path)

      assert {path, metric["value"], metric["observations"], metric["required"]} ==
               {path, value, observations, required}

      assert {path, metric["insufficient_data"]} == {path, value == nil}
    end

    assert metrics["sma_50"]["window"] == nil
    assert metrics["distance_to_extremes"]["required"] == 1
  end
end
