defmodule PortfolixirWeb.Api.V1.PeriodResultUnpricedPositionTest do
  # Sprint 40 closing act (lens P, S3): the performance read's `result`
  # takes in an unpriced holding's first price as money result. The
  # contribution read, whose totals.result `assumptions` says `result`
  # equals, names the position (unvalued_reason no_price) and states the
  # zero; the performance read's basis states it too (AGENTS.md: every
  # metric states its treatment of gaps in its payload).
  use PortfolixirWeb.ConnCase

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, create_security!: 1, deposit!: 3, deliver_untraded!: 4, put_quotes!: 2]

  alias Portfolixir.Clock

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  test "result's basis states what an unpriced holding contributes" do
    today = Clock.today()
    world = base_world(name: "Unpriced", cash_name: "Cash", depot_name: "Depot")
    gamma = create_security!(name: "Gamma Unpriced", ticker: "GUP")
    deposit!(world, "1000", Date.add(today, -600))
    deliver_untraded!(world, gamma, "4", date: Date.add(today, -600))
    put_quotes!(gamma, [{Date.add(today, -100), "50"}])

    pid = world.portfolio.id
    perf = api("/api/v1/portfolios/#{pid}/performance?period=1y")
    contrib = api("/api/v1/portfolios/#{pid}/performance/contribution?period=1y")

    # The figures agree: 200 of result is the first price arriving.
    assert perf["result"] == "200"
    assert contrib["totals"]["result"] == "200"
    assert [%{"unvalued_reason" => "no_price"}] = contrib["positions"]
    assert contrib["computation_basis"]["gaps"] =~ "has no price"

    # The performance read: no field names the position, and its basis
    # does not say a held position without a price counts zero.
    basis = perf["computation_basis"]
    text = basis["gaps"] <> " " <> basis["assumptions"]

    assert text =~ ~r/no price|without a price|unpriced/,
           "result = #{perf["result"]}; the performance basis is silent on an unpriced holding"
  end
end
