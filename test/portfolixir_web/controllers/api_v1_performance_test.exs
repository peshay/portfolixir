defmodule PortfolixirWeb.ApiV1PerformanceTest do
  # A portfolio's performance over the API. How the figures are computed stands
  # in performance_test, which periods the route takes in
  # api_v1_period_keys_test.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_cash!: 4, book_days!: 3, create_security!: 1, deposit!: 3]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_data: 2]

  alias Portfolixir.Clock

  defp path(world), do: "/api/v1/portfolios/#{world.portfolio.id}/performance"

  # User story (with #568, ADR-0034):
  # As an API client (and the LLM I connect over MCP),
  # I want the portfolio's return over a chosen period from one endpoint, the
  # time-weighted beside the money-weighted one,
  # so that performance no longer requires a manual look into Portfolio
  # Performance, and the two compare without a second tool.
  #
  # Acceptance criteria:
  # - Every figure is a Decimal string: ttwror, irr, mwr, the end value, the net
  #   flows, the invested capital and the wealth multiple, and the value
  #   without an exchange rate (#1690), "0" where every currency has a rate.
  # - The period is named as asked; the series comes only when requested.
  test "answers a period's returns and totals, the series on request" do
    today = Clock.today()
    start = Date.add(today, -365)
    world = base_world()

    book_days!(world, create_security!(ticker: nil), [
      {start, deposit: "1000", buy: {"10", "100"}, close: "100"},
      {today, close: "110"}
    ])

    # 1000 became 1100 in a year.
    figures = %{
      "ttwror" => "0.1",
      "irr" => "0.1",
      "mwr" => "0.1",
      "end_value" => "1100",
      "net_external_flows" => "1000",
      "unrated_value" => "0",
      "invested_capital" => "1000",
      "wealth_multiple" => "1.1"
    }

    whole = api_data(path(world))
    assert Map.take(whole, Map.keys(figures)) == figures
    assert whole["period"] == "max"
    refute Map.has_key?(whole, "series")

    range = api_data(path(world), from: "#{start}", to: "#{today}", series: "true")
    assert Map.take(range, Map.keys(figures)) == figures
    assert range["period"] == "#{start}..#{today}"
    assert length(range["series"]) == 366
    assert List.last(range["series"])["cumulative_ttwror"] == "0.1"

    assert api_data(path(world), year: "#{start.year}")["period"] == "#{start.year}"
  end

  # User story (ADR-0063 §1 and §3):
  # As the operator's agent asked which months were good,
  # I want the return and the result of each calendar month beside the period's,
  # so that I read them from one call instead of asking for every month, and
  # never add up returns that multiply.
  #
  # Acceptance criteria:
  # - calendar=true adds the years, the newest first, each with its product, its
  #   sum and twelve months; every figure is a Decimal string, a month without
  #   holdings null, a month covered in part with its days.
  # - The months are the whole history's, whatever period was asked for, and the
  #   answer without them is unchanged.
  # - A calendar= that is neither true nor false is refused by name.
  test "calendar=true answers every month and year of the history" do
    world = base_world()

    book_days!(world, create_security!(ticker: nil), [
      {~D[2024-11-15], deposit: "1000", buy: {"10", "100"}, close: "100"},
      {~D[2024-11-29], close: "110"},
      {~D[2024-12-31], close: "121"}
    ])

    asked = api_data(path(world), year: "2025", calendar: "true")
    assert asked["period"] == "2025"
    plain = api_data(path(world), year: "2025", calendar: "false")
    assert Map.delete(plain, "as_of") == asked |> Map.delete("calendar") |> Map.delete("as_of")

    calendar = asked["calendar"]
    assert calendar["start_date"] == "2024-11-15"
    assert calendar["end_date"] == "#{Clock.today()}"
    years = for year <- calendar["years"], do: year["year"]
    assert years == Enum.to_list(Clock.today().year..2024//-1)

    first = List.last(calendar["years"])
    none = %{"return" => nil, "result" => nil, "partial" => nil}
    assert Map.take(first, ~w(return result)) == %{"return" => "0.21", "result" => "210"}

    assert Map.keys(first["months"]) |> Enum.sort_by(&String.to_integer/1) ==
             ~w(1 2 3 4 5 6 7 8 9 10 11 12)

    assert first["months"]["10"] == none

    assert first["months"]["11"] == %{
             "return" => "0.1",
             "result" => "100",
             "partial" => %{"days" => 16, "days_in_month" => 30}
           }

    assert first["months"]["12"] == %{"return" => "0.1", "result" => "110", "partial" => nil}

    answer = api_conn() |> get(path(world) <> "?calendar=yes") |> json_response(422)
    assert answer == %{"errors" => %{"calendar" => ["is invalid: true or false"]}}
  end

  # User story:
  # As an API client (and the LLM I connect over MCP),
  # I want a two-day window to serve its money-weighted return,
  # so that I never tell the operator that no rate solves a plain gain.
  #
  # Acceptance criteria (ADR-0034 §2):
  # - 1000 deposited on 1 January and 20 of interest on 2 January, read over
  #   those two days: mwr "0.02" beside ttwror "0.02".
  # - irr is null, because a year at that pace lies above 1000 (100,000 %),
  #   and computation_basis.gaps says so; it no longer says that no rate
  #   solves the flows.
  # - A flow pattern that several rates solve is named as its own null reason.
  test "a two-day window serves its mwr and says why irr is null" do
    world = base_world()
    deposit!(world, "1000", ~D[2025-01-01])
    book_cash!(world, "interest", "20", ~D[2025-01-02])

    data = api_data(path(world), from: "2025-01-01", to: "2025-01-02")
    assert {data["ttwror"], data["mwr"], data["irr"]} == {"0.02", "0.02", nil}
    assert data["mwr_reason"] == nil

    gaps = data["computation_basis"]["gaps"]
    refute gaps =~ "no rate solves"
    assert gaps =~ "irr alone is null when the year's rate lies above 1000"
    assert gaps =~ "several rates"
  end

  # User story (#1670, ADR-0034, amendment of 2026-12-24):
  # As an API client (and the LLM I connect over MCP),
  # I want a window whose money was there for three days to say so,
  # so that I tell the operator why there is no money-weighted return instead
  # of +10.5 % for a month.
  #
  # Acceptance criteria:
  # - 1000 in on 1 January, 10 of interest and all of it out by the 4th, read
  #   over January: result "10" and ttwror "0.01" beside mwr null and
  #   mwr_reason "days_without_money".
  # - The benchmark read of the window names the reason on both sides.
  test "a window with days without money says why its mwr is null" do
    world = base_world()
    deposit!(world, "1000", ~D[2025-01-01])
    book_cash!(world, "interest", "10", ~D[2025-01-03])
    book_cash!(world, "removal", "1010", ~D[2025-01-04])

    january = [from: "2025-01-01", to: "2025-01-31"]
    data = api_data(path(world), january)

    assert Map.take(data, ~w(result ttwror irr mwr mwr_reason)) == %{
             "result" => "10",
             "ttwror" => "0.01",
             "irr" => "2.355576",
             "mwr" => nil,
             "mwr_reason" => "days_without_money"
           }

    assert data["computation_basis"]["gaps"] =~
             "mwr alone is null, with mwr_reason days_without_money, in a window under a year"

    plan =
      api_data("#{path(world)}/benchmark", [benchmark: "rate:0.02"] ++ january)["savings_plan"]

    assert Map.take(
             plan,
             ~w(portfolio_mwr portfolio_mwr_reason benchmark_mwr benchmark_mwr_reason)
           ) ==
             %{
               "portfolio_mwr" => nil,
               "portfolio_mwr_reason" => "days_without_money",
               "benchmark_mwr" => nil,
               "benchmark_mwr_reason" => "days_without_money"
             }
  end

  # User story (ADR-0039 C4, FR-1 binding property 3; #568, #1055):
  # As an API client (and the LLM I connect over MCP),
  # I want an answer without a figure to say so, and every answer to state when
  # and from what it was computed,
  # so that a stored figure is never silent about its freshness, nor a missing
  # one read as zero.
  #
  # Acceptance criteria:
  # - Without a flow to weight, irr and mwr are null; with nothing invested the
  #   multiple is null, never negative.
  # - as_of, stale, computation_basis and unvalued_cash_accounts are there for an
  #   empty portfolio too.
  # - The basis says when a day's flows count (#1706; ADR-0010, amendment of
  #   2026-12-25), and what a day and a window that open below zero read (#1710).
  test "an empty portfolio's answer has no rates and still states its basis" do
    data = api_data(path(base_world()))

    assert Map.take(data, ~w(irr mwr wealth_multiple invested_capital)) ==
             %{"irr" => nil, "mwr" => nil, "wealth_multiple" => nil, "invested_capital" => "0"}

    assert {data["stale"], data["unvalued_cash_accounts"], data["suspect_dates"]} ==
             {false, [], []}

    assert {:ok, %DateTime{}, _offset} = DateTime.from_iso8601(data["as_of"])

    assert %{
             "input_series" => input_series,
             "window" => %{"start_date" => _, "end_date" => _},
             "reference" => nil,
             "gaps" => gaps,
             "assumptions" => assumptions
           } = data["computation_basis"]

    assert is_binary(input_series)
    assert gaps =~ "unvalued_cash_accounts"
    assert assumptions =~ "1 + r = (V + out + L) / (V_prev + in + B + E)"

    assert assumptions =~
             "netted first; in, what comes in less what goes out and never below zero"

    assert assumptions =~ "units that came in and went out on one day"
    assert assumptions =~ "nor does one that opens below zero, V_prev + B + E"
    assert gaps =~ "A start_value below zero is money received on the first day"
  end

  # User story (#563):
  # As an API client (and the LLM I connect over MCP),
  # I want a period that is none, and a portfolio that is none, refused,
  # so that I never quote another period's figure as the one I asked for.
  test "a period that is none is refused, an unknown portfolio is not found" do
    world = base_world()

    for query <- [
          "period=2w",
          "year=20xx",
          "year=1969",
          "from=2026-02-01&to=2026-01-01",
          "from=2026-02-01&to=today",
          "from=2026-02-01"
        ] do
      answer = api_conn() |> get(path(world) <> "?" <> query) |> json_response(422)
      assert {query, answer} == {query, %{"errors" => %{"period" => ["is invalid"]}}}
    end

    unknown = "/api/v1/portfolios/#{world.portfolio.id + 1000}/performance"

    assert api_conn() |> get(unknown) |> json_response(404) ==
             %{"errors" => %{"detail" => "not found"}}
  end
end
